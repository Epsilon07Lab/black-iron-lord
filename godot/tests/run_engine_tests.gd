extends SceneTree

const T = preload("res://scripts/engine/turn_engine.gd")
const C = preload("res://scripts/engine/constants.gd")
const H = preload("res://scripts/engine/hex_map.gd")
const E = preload("res://scripts/engine/economy.gd")
const M = preload("res://scripts/engine/military.gd")
const F = preload("res://scripts/engine/factions.gd")
const Events = preload("res://scripts/content/events_data.gd")
const History = preload("res://scripts/content/chronicle_templates.gd")
var checks = 0
var failures = 0
var actions = {}

func _initialize():
	quit(1)
	for suite in [_calendar,_economy,_world,_military,_stages,_governance,_events,_replay,_saves]:
		_check(suite.call()==true,suite.get_method())
	print("Engine tests: %d checks, %d failures, %d action types" % [checks,failures,actions.size()])
	quit(1 if failures else 0)

func _check(condition,label):
	checks += 1
	if not condition:
		failures += 1
		push_error(str(label))

func _game(race="human",initial_seed=42):
	return T.create_new_game({"race":race,"seed":initial_seed,"manorName":"星河","lordName":"山岚","registerHeir":false,"heirName":""})

func _run(s,a):
	var result = T.dispatch_action(s,a)
	_check(result.ok and not is_same(s,result.state),str(a)+result.error)
	if result.ok: actions[a.type] = true
	return result.state

func _fail(s,a):
	var before = T.serialize_game_state(s)
	var result = T.dispatch_action(s,a)
	_check(not result.ok and result.error and is_same(s,result.state) and before==T.serialize_game_state(s),str(a))

func _month(s):
	return _run(s,{"type":"END_MONTH"})

func _replay():
	# SHA-256 of sorted compact JSON accumulated monthly (current engine + hidden event chains + easter eggs baseline).
	# Keep the latest ledger and omit prose and previous ledgers (already hashed).
	var expected = "40680c8ad81c6822ee979d554f7c9110a2040ec404519ac6918b51beccd6ac6e"
	var trace = HashingContext.new()
	trace.start(HashingContext.HASH_SHA256)
	var s = _game("elf",75)
	for i in range(1,121):
		if s.pendingEvent:
			for c in s.pendingEvent.choices:
				if c.get("requiresMinArmySize",0)>s.population.military or not E.has_resources(s.resources,c.get("cost",{})): continue
				if c.outcome.get("assassinationRisk"): s = _run(s,{"type":"REGISTER_HEIR","name":"新月","title":"少主"})
				s = _run(s,{"type":"RESOLVE_EVENT","choiceId":c.id})
				break
		s = _month(s)
		var snapshot = s.merged({"chronicles":[s.chronicles[0].ledger]},true)
		trace.update(JSON.stringify(snapshot).to_utf8_buffer())
		if i==60: s = T.deserialize_game_state(T.serialize_game_state(s))
	var digest = trace.finish().hex_encode()
	_check(digest==expected,"120-month replay: "+digest)
	return s.year==1962 and s.month==3 and not s.ending

func _rich():
	var s = _game()
	for k in s.resources: s.resources[k] = 10000
	return s

func _empire():
	var s = _rich()
	s.stage = "emperor"
	s.empire.established = true
	return s

func _active(s,kind):
	s.districts[0].buildings.append({"id":"test-"+kind,"type":kind,"activeLevel":1,"level":1,"monthsLeft":0})

func _move(s,id):
	return _run(s,{"type":"MOVE_OR_ATTACK_LEGION","legionId":"private","targetHexId":id})

func _build(s,kind):
	return _run(s,{"type":"BUILD_BUILDING","districtId":"manor","buildingType":kind})

func _calendar():
	var games = {}
	for race in C.RACE_MODIFIERS:
		games[race] = _game(race)
		_check(games[race].population.civilians==(40 if race=="giant" else 120),race)
	var s = games.human
	_check(s.version==2 and s.turn==1 and s.year==1952 and s.month==3 and s.stage=="manor_lord" and not s.has("ap"),"start")
	_check(s.districts.size()==2 and s.districts[0].buildings.map(func(b): return b.type)==["manor_hall","housing"],"manor")
	_check(s.districts[1].buildings[0].type=="farm" and s.previewLedger.populationGrowth==7,"village")
	_check(s.population.military==40 and s.legions[0].units.archer==10 and s.legions[0].units.light_infantry==30,"guard")
	_check(s.rngState==3208500598 and s.tavernCandidates.size()==3,"LCG")
	_check(games.undead.previewLedger.consumption.food==0 and games.undead.legions[0].upkeepGold<s.legions[0].upkeepGold,"undead")
	_check(games.elf.legions[0].attack>s.legions[0].attack and games.giant.legions[0].defense>s.legions[0].defense,"race stats")
	s.resources.tools = 0
	for i in 12:
		var season = ["winter","winter","spring","spring","spring","summer","summer","summer","autumn","autumn","autumn","winter"][s.month-1]
		_check(s.season==season and s.legions[0].mobility==(2 if season=="winter" else 3),season)
		_check(s.legions[0].upkeepFood==ceili(8*C.SEASON_EFFECTS[season].supplyCostMult),"upkeep")
		var preview = E.compute_preview_ledger(s)
		_check(preview.income.food==roundi(64*C.SEASON_EFFECTS[season].foodMult),"harvest")
		s.pendingEvent = null
		s.legions[0].movesLeft = 0
		s = _month(s)
		_check(s.legions.all(func(l): return l.movesLeft==l.mobility),"reset")
		var entry = s.chronicles[0]
		_check(entry.month==preview.month and entry.ledger.net==preview.net and entry.body.length()>20,"chronicle")
	return s.turn==13 and s.year==1953 and s.month==3 and s.chronicles.size()==12

func _economy():
	var s = _game()
	for kind in ["forge","housing","workshop","barracks"]: s = _build(s,kind)
	_fail(s,{"type":"BUILD_BUILDING","districtId":"manor","buildingType":"farm"})
	_fail(s,{"type":"DEMOLISH_BUILDING","districtId":"manor","buildingId":"manor_hall"})
	var old = s.resources
	s = _run(s,{"type":"DEMOLISH_BUILDING","districtId":"manor","buildingId":s.districts[0].buildings[2].id})
	_check(s.resources==E.add_resources(old.duplicate(),{"wood":6,"stone":8,"metal":3}),"refund")
	s = _build(s,"farm")
	for i in 4: s = _run(s,{"type":"RECRUIT_UNITS","legionId":"private","unitType":"light_infantry","count":5})
	for i in 3: s = _move(s,s.districts[(i+1)%2].hexId)
	_check(s.turn==1 and s.legions[0].size==60 and s.legions[0].movesLeft==0,"no AP")
	_fail(s,{"type":"MOVE_OR_ATTACK_LEGION","legionId":"private","targetHexId":"3,3"})
	s = _month(_game())
	_check(s.population.civilians==127 and s.population.capacity==200,"population")
	var upgrade = {"type":"UPGRADE_BUILDING","districtId":"manor","buildingId":"housing"}
	for level in [2,3]:
		s = _run(s,upgrade)
		_fail(s,upgrade)
		_check(s.previewLedger.populationGrowth==(7 if level==2 else 11),"old level")
		for i in range(level-1):
			s.pendingEvent = null
			s = _month(s)
		_check(s.population.capacity==(235 if level==2 else 280) and s.previewLedger.populationGrowth==(11 if level==2 else 16),"housing")
	_fail(s,upgrade)
	s.population.civilians = 279
	_check(E.compute_preview_ledger(s).populationGrowth==1,"cap")
	s.resources.food = 0
	s.districts[1].buildings = []
	_check(E.compute_preview_ledger(s).populationGrowth<0,"starvation")
	s = _month(_build(_game(),"housing"))
	_check(s.population.lastGrowth==7 and s.previewLedger.populationGrowth==12,"new housing")
	s = _run(s,{"type":"DEMOLISH_BUILDING","districtId":"manor","buildingId":s.districts[0].buildings[2].id})
	_check(s.previewLedger.populationGrowth==7,"demolition")
	s = _game()
	for kind in ["forge","workshop","alchemy_lab","market"]: s = _build(s,kind)
	s = _month(s)
	var costs = s.previewLedger.consumption
	_check(costs.wood==5 and costs.metal==8 and costs.magicMaterials==2 and costs.herbs==4 and costs.gems==2,"inputs")
	s.pendingEvent = null
	s = _month(s)
	_check(s.resources.tools==9 and s.legions[0].morale==84,"alchemy")
	s.resources.tools = 0
	s.resources.metal = 5
	var scarce = E.compute_preview_ledger(s)
	_check(scarce.income.food<s.previewLedger.income.food and scarce.income.weapons==6 and scarce.income.tools==0,"scarcity")
	_check(scarce.consumption.metal==5 and "工坊" in str(scarce.alerts),"batch")
	var buy = {"type":"MARKET_TRADE","resource":"metal","mode":"buy","amount":3}
	s = _run(_game(),buy)
	_check(s.resources.gold==245 and s.resources.metal==35,"buy")
	s = _run(s,buy.merged({"mode":"sell"},true))
	for n in [-2,0,1.2,INF,99999]: _fail(s,buy.merged({"amount":n},true))
	return s.resources.metal==32 and s.resources.gold==256

func _world():
	var s = _game()
	var land = s.hexes.filter(func(h): return h.terrain!="ocean")
	var zones = {}
	var queue = ["3,3"]
	var i = 0
	while i<queue.size():
		var h = H.find_hex(land,queue[i])
		zones[h.zone] = true
		for id in H.get_neighbor_ids(h.q,h.r):
			if id not in queue and H.find_hex(land,id): queue.append(id)
		i += 1
	_check(s.hexes.size()==224 and land.size()>=75 and land.size()<=95 and zones.size()==4 and queue.size()==land.size(),"connected")
	var near = land.filter(func(h): return H.hex_distance(h,{"q":3,"r":3})==1)
	_check(near.size()==6 and near.all(func(h): return h.explored) and near.filter(func(h): return not h.ownerId).size()==5,"vision")
	_check(s.factions.size()==8 and land.any(func(h): return not h.explored),"fog")
	var expand = {"type":"EXPAND_DISTRICT","hexId":"4,2"}
	_fail(s,expand)
	_fail(s,{"type":"MOVE_OR_ATTACK_LEGION","legionId":"private","targetHexId":s.factions[0].capitalHexId})
	s = _move(s,"4,2")
	_check(s.previewLedger.income.metal>=16,"mine")
	s = _run(s,expand)
	_fail(s,expand)
	s = _move(s,"3,2")
	_fail(s,{"type":"EXPAND_DISTRICT","hexId":"3,2"})
	s = _move(_move(_move(_game(),"3,4"),"3,3"),"3,4")
	_check(s.resources.relics==1,"ruin")
	s = _run(_game(),{"type":"RECRUIT_UNITS","unitType":"light_infantry","count":30,"legionId":"private"})
	s = _run(_move(s,"3,2"),{"type":"EXPAND_DISTRICT","hexId":"3,2"})
	s = _run(_move(s,"4,2"),{"type":"ADVANCE_STAGE"})
	_check(s.stage=="regional_lord","natural progression")
	s = _run(_game(),{"type":"DIPLOMACY_ACTION","kind":"declare_war","factionId":"fritz"})
	var npc = s.duplicate(true)
	F.step_factions_month(npc,func(): return 0.3)
	_check(C.lookup(npc.legions,"fritz","ownerId").hexId!=s.factions[3].capitalHexId and s.factions[3].powerRating==50,"war")
	_check(npc.factions.any(func(f): return "遣使" in f.lastMoveNote) and npc.factions.any(func(f): return f.powerRating>50),"NPC")
	s = _run(s,{"type":"DIPLOMACY_ACTION","kind":"make_peace","factionId":"fritz"})
	var before = s.legions.map(func(l): return l.hexId)
	s = _month(s)
	_check(s.legions.map(func(l): return l.hexId)!=before and s.lastWorldMoves.size() in [2,3,4,5],"NPC moves")
	_check(s.chronicles[0].ledger.worldChanges==s.lastWorldMoves,"world news")
	for l in s.legions:
		_check(l.size==M.size_of(l.units) and H.find_hex(s.hexes,l.hexId).ownerId==l.ownerId,l.id)
	return s.resources.values().all(func(n): return n is int and n>=0)

func _fight(s,a,b,power,wall=0,morale=80):
	var l = M.new_legion("test","test","player","3,3",{a:40})
	l.morale = morale
	return M.resolve_combat(M.recalculate_legion(l,s),{"units":{b:40},"power":power},"plains",wall,func(): return 0.5)

func _military():
	var s = _game()
	_fail(s,{"type":"RECRUIT_UNITS","unitType":"special","count":1,"legionId":"private"})
	_fail(s,{"type":"BUILD_BUILDING","buildingType":"council_hall","districtId":"manor"})
	_fail(s,{"type":"MOVE_OR_ATTACK_LEGION","legionId":s.legions[1].id,"targetHexId":"3,3"})
	var create = {"type":"CREATE_LEGION","name":"近卫","hexId":"3,3","isImperial":true}
	_fail(s,create)
	s = _empire()
	for kind in ["barracks","archery_range","arcane_spire","tavern"]: _active(s,kind)
	s = _run(s,create)
	var id = s.legions.back().id
	for k in C.UNIT_TYPES:
		s = _run(s,{"type":"RECRUIT_UNITS","legionId":id,"unitType":k,"count":5})
		for target in C.UNIT_DEFS[k].counters: _check(k in C.UNIT_DEFS[target].counteredBy,k)
	var army = s.legions.back()
	_check(army.size==40 and army.mobility==1 and army.morale==80 and min(army.attack,army.defense,army.upkeepGold,army.upkeepFood,army.upkeepMagic)>0,"imperial")
	_check(M.recalculate_legion(army,s.merged({"season":"winter"},true)).mobility==1,"winter speed")
	var person = s.tavernCandidates[0].id
	s = _run(s,{"type":"HIRE_CHARACTER","characterId":person})
	s = _run(s,{"type":"ASSIGN_COMMANDER","characterId":person,"legionId":id})
	_check(s.legions.back().attack>army.attack,"command")
	_fail(s,{"type":"ASSIGN_GOVERNOR","districtId":"manor","characterId":person})
	s = _run(s,{"type":"DISBAND_UNITS","legionId":id,"unitType":"special","count":5})
	_check(s.population.military==75,"disband")
	var win = _fight(s,"spearman","cavalry",200)
	_check(win.won and win.attackerMoraleDelta>0 and M.size_of(win.attackerLosses)>0,"counter")
	_check(not _fight(s,"spearman","light_infantry",200).won and not _fight(s,"spearman","cavalry",200,80).won,"wall")
	_check(not _fight(s,"spearman","cavalry",200,0,5).won and _fight(s,"mage","heavy_armor",400).won,"morale")
	return M.size_of(_fight(s,"cavalry","archer",180).defenderLosses)>M.size_of(_fight(s,"heavy_infantry","archer",180).defenderLosses)

func _dip(s,kind):
	return _run(s,{"type":"DIPLOMACY_ACTION","kind":kind,"factionId":"kyria"})

func _stages():
	var s = _rich()
	var advance = {"type":"ADVANCE_STAGE","empireName":"黑铁帝国"}
	for i in 4:
		var target = [[4,3,60,0],[8,4,160,0],[14,6,320,10],[22,8,550,30]][i]
		_fail(s,advance)
		var owned = s.hexes.filter(func(h): return h.ownerId=="player")
		for h in s.hexes:
			if owned.size()>=target[0]: break
			if h.terrain!="ocean" and not h.ownerId:
				h.ownerId = "player"
				owned.append(h)
		for h in owned:
			if s.districts.size()>=target[1]: break
			if not h.districtId: s = _run(s,{"type":"EXPAND_DISTRICT","hexId":h.id})
		s.reputation = target[3]
		s.legions[0].units.light_infantry = mini(target[2],400)-10
		if i==1: _active(s,"council_hall")
		if i==2: _active(s,"royal_palace")
		if i==3:
			s = _run(s,{"type":"CREATE_LEGION","name":"北军","hexId":"3,3"})
			s.legions.back().units.light_infantry = 150
			_check("盟友" in T.dispatch_action(s,advance).error,"ally required")
			for j in 3: s = _dip(s,"improve")
			var gold = s.previewLedger.income.gold
			s = _dip(s,"trade")
			_check(s.previewLedger.income.gold>gold,"trade pact")
			s = _dip(s,"alliance")
			var poor = s.duplicate(true)
			for h in poor.hexes:
				if h.ownerId=="player": h.nodeType = "farmland"
			_check("月金收入" in T.dispatch_action(poor,advance).error,"income")
			var missing = s.duplicate(true)
			missing.districts[0].buildings.remove_at(2)
			_check("议事厅" in T.dispatch_action(missing,advance).error,"council")
		_check(T.can_advance_stage(s).ready,"stage checks")
		s = _run(s,advance)
		_check(s.stage==C.STAGE_ORDER[i+1],"promotion")
	_check(s.empire.established and s.empire.empireName=="黑铁帝国" and s.empire.establishedYear==1952 and s.empire.establishedMonth==3,"empire")
	_check(T.can_advance_stage(s).nextStage==null and s.districts[0].kind=="capital","capital")
	s = _run(s,{"type":"BUILD_PRIVY_COUNCIL"})
	_fail(s,{"type":"BUILD_PRIVY_COUNCIL"})
	for i in 3:
		s.pendingEvent = null
		s = _month(s)
	return s.empire.hasPrivyCouncil and s.turn==4 and not s.ending

func _decree(s,kind):
	return _run(s,{"type":"SET_IMPERIAL_DECREE","decree":kind})

func _governance():
	var s = _empire()
	var c = s.tavernCandidates.pop_front()
	s.roster.append(c)
	var governor = {"type":"ASSIGN_GOVERNOR","districtId":"manor","characterId":c.id,"policy":"tax_focus"}
	_active(s,"forge")
	_active(s,"arcane_spire")
	H.find_hex(s.hexes,"4,3").nodeType = "mana_crystal"
	var base = E.compute_preview_ledger(s).income
	s = _run(s,governor)
	_check(s.previewLedger.income.gold>base.gold and s.empire.governors[0].autonomy>0,"tax")
	s = _run(s,governor.merged({"policy":"frontier_defense"},true))
	_check(E.calculate_district_bonuses(s).defenseByHex["3,3"]>25,"defense")
	_check(_decree(s,"pax_cultivation").previewLedger.income.food>base.food,"pax")
	var iron = _decree(s,"iron_mobilization")
	_check(iron.previewLedger.income.weapons>base.weapons and iron.legions[0].attack>s.legions[0].attack,"iron")
	_check(_decree(s,"mercantile_charter").previewLedger.income.gold>base.gold,"charter")
	_check(_decree(s,"arcane_inquisition").previewLedger.income.magicMaterials>base.magicMaterials,"arcane")
	s.legions[0].units.light_infantry = 180
	s = _dip(s,"demand_vassal")
	var tribute = s.previewLedger.income.gold
	s = _decree(s,"vassal_levy")
	_check(s.previewLedger.income.gold==tribute+10,"tribute")
	s = _month(s)
	_check(s.factions[1].vassalLoyalty==58,"loyalty")
	var integrate = {"type":"VASSAL_ACTION","factionId":"kyria","mode":"integrate"}
	_fail(s,integrate)
	s = _run(s,integrate.merged({"mode":"levy_troops"},true))
	_check(s.population.military==210,"levy")
	for i in 2: s = _run(s,integrate.merged({"mode":"pacify"},true))
	s = _run(s,integrate)
	_check(not s.factions[1].alive and not C.lookup(s.hexes,"kyria","ownerId"),"integration")
	s = _empire()
	s.roster.append(s.tavernCandidates.pop_front())
	s = _run(s,governor)
	var frontier = H.find_hex(s.hexes,"2,3")
	frontier.ownerId = "green"
	s.legions[1].hexId = frontier.id
	s.legions[1].units.heavy_armor = 350
	s.factions[0].atWarWithPlayer = true
	s = _month(s)
	var manor = H.find_hex(s.hexes,"3,3")
	_check(manor.ownerId=="green" and manor.districtId==null and "占领星河" in str(s.lastWorldMoves),"invasion")
	_check(s.districts.size()==1 and s.districts[0].id=="village" and not s.empire.governors and not s.ending,"retreat")
	return T.deserialize_game_state(T.serialize_game_state(s))==s

func _events():
	var s = _game()
	for i in 10:
		if s.pendingEvent: break
		s = _month(s)
	var event = s.pendingEvent
	_check(event and event.id=="evt_dusk_monastery","seeded event")
	_fail(s,{"type":"END_MONTH"})
	_fail(s,{"type":"RESOLVE_EVENT","choiceId":"missing"})
	for k in s.resources: s.resources[k] = 10000
	for c in event.choices:
		if not c.get("requiresMinArmySize"):
			s = _run(s,{"type":"RESOLVE_EVENT","choiceId":c.id})
			_check(event.id in s.seenEventIds and "flag:dusk_sanctuary" in s.seenEventIds and c.outcome.summaryText in str(_month(s).chronicles[0].ledger.eventSummaries),"event log")
			break
	# 隐藏事件触发与断契移除人物回归断言
	var hs = _game()
	hs.turn = 10
	hs.roster.append(Events.get_tavern_character_pool()[7]) # 奥兰多·所罗门
	var h_picked = Events.pick_month_event(hs, func(): return 0.1)
	_check(h_picked != null and h_picked.id == "hid_split_ring_whisper", "hidden event trigger")
	var ds = _empire()
	var sebastian = null
	for ch in Events.get_tavern_character_pool():
		if ch.id == "tavern_general_sebastian":
			sebastian = ch
			break
	ds.roster.append(sebastian)
	ds.legions[0].commanderId = "tavern_general_sebastian"
	ds.districts[0].governorId = "tavern_general_sebastian"
	ds.empire.governors.append({"id":"gov-manor","districtId":"manor","characterId":"tavern_general_sebastian","policy":"balanced","autonomy":40})
	ds.pendingEvent = {"id":"hid_test_pact","title":"暗契","category":"politics","description":"","seasonTag":"",
		"choices":[{"id":"pact","label":"","hint":"","outcome":{"removeCharacterId":"tavern_general_sebastian","storyFlag":"flag:dark_pact","summaryText":"暗门开启"}}]}
	ds = _run(ds, {"type":"RESOLVE_EVENT","choiceId":"pact"})
	_check("flag:dark_pact" in ds.seenEventIds and ds.roster.is_empty() and ds.legions[0].commanderId == null and ds.districts[0].governorId == null and ds.empire.governors.is_empty(), "remove character cleanup")
	_check(T.deserialize_game_state(T.serialize_game_state(ds)) == ds, "hidden flag save compat")
	ds.turn = 6
	var marg = History.build_deterministic_chronicle(ds, ds.previewLedger)
	_check("卷末密注：" in marg.body, "hidden marginalia")
	ds.seenEventIds.append("flag:chain_dragon_covenant")
	var ep = History.build_ending_epilogue(ds, "world_hegemony_victory")
	_check("【密档补遗】" in ep.epilogue, "hidden epilogue addendum")
	# 开发组彩蛋双通道触发、专属特色能力与 v2 存档兼容
	var egg_cases = [
		["APXS", "egg_apxs_apxia_starlight", "welcome_apxia_tea", "egg_char_apxia"],
		["Aleketr", "egg_aleketr_dragon_watcher", "recruit_aleketr_invite", "egg_char_aleketr"],
		["御桑天陌上", "egg_yusang_three_agents", "recruit_yusang_coffee", "egg_char_yusang"],
		["suethekitten", "egg_suethekitten_white_fox", "recruit_suethekitten_free", "egg_char_suethekitten"],
	]
	var egg_pool_state = _rich()
	for ec in egg_cases:
		var es = _game()
		es.turn = 4
		es.lordName = ec[0]
		var ev = Events.pick_month_event(es, func(): return 0.1)
		_check(ev != null and ev.id == ec[1], "easter egg name trigger: " + ec[0])
		es.pendingEvent = ev
		es = _run(es, {"type":"RESOLVE_EVENT","choiceId":ec[2]})
		_check(C.lookup(es.roster, ec[3]).get("id") == ec[3], "easter egg recruit: " + ec[3])
		_check(T.deserialize_game_state(T.serialize_game_state(es)) == es, "easter egg save compat: " + ec[3])
		egg_pool_state.roster.append(C.lookup(es.roster, ec[3]).duplicate(true))
	# 检验 4 位彩蛋角色真实特色能力：
	var base_s = _rich()
	base_s.districts[0].buildings.append({"id":"t-forge","type":"forge","activeLevel":1,"level":1,"monthsLeft":0})
	base_s.districts[0].buildings.append({"id":"t-lumber","type":"lumber_camp","activeLevel":2,"level":2,"monthsLeft":0})
	base_s.factions[1].hasTradePact = true
	var base_ledger = E.compute_preview_ledger(base_s)
	var buff_s = base_s.duplicate(true)
	buff_s.roster = egg_pool_state.roster.duplicate(true)
	var buff_ledger = E.compute_preview_ledger(buff_s)
	_check(buff_ledger.income.weapons > base_ledger.income.weapons, "yusang industry +20%")
	_check(buff_ledger.income.wood > base_ledger.income.wood and buff_ledger.income.herbs > base_ledger.income.herbs, "suethekitten forest +25%")
	_check(buff_ledger.income.gold > base_ledger.income.gold, "aleketr trade pact +25%")
	_check(buff_ledger.populationGrowth > base_ledger.populationGrowth and buff_ledger.orderDelta == base_ledger.orderDelta + 2, "apxia growth & order")
	# 验证御桑天陌上工期 -1 月、阿普希娅士气 +3、Aleketr 外交赠礼 +8 与法师攻+20%/魔耗-30%、suethekitten 冬季机动+1与3格视野
	var op_s = _rich()
	op_s.roster = egg_pool_state.roster.duplicate(true)
	op_s.season = "winter"
	op_s.month = 1
	op_s = _run(op_s, {"type":"BUILD_BUILDING","districtId":"manor","buildingType":"city_wall"}) # 默认 2 月，御桑加速后下月竣工
	var prev_morale = op_s.legions[0].morale
	op_s.pendingEvent = null
	op_s = _month(op_s)
	_check(op_s.districts[0].buildings.back().activeLevel == 1, "yusang build speed -1")
	_check(op_s.legions[0].morale == mini(100, prev_morale + 3), "apxia monthly morale +3")
	var before_op = op_s.factions[0].opinion
	op_s = _run(op_s, {"type":"DIPLOMACY_ACTION","kind":"improve","factionId":"green"})
	_check(op_s.factions[0].opinion == before_op + 15 + 10 + 8, "aleketr diplomacy +8")
	var m_leg = M.new_legion("m-test","法军","player","3,3",{"mage":100})
	var m_base = M.recalculate_legion(m_leg, op_s)
	m_leg.commanderId = "egg_char_aleketr"
	var m_ale = M.recalculate_legion(m_leg, op_s)
	_check(m_ale.attack > m_base.attack and m_ale.upkeepMagic < m_base.upkeepMagic, "aleketr mage buff & magic cost -30%")
	var s_leg = M.new_legion("s-test","狐哨","player","3,3",{"light_infantry":10})
	s_leg.commanderId = "egg_char_suethekitten"
	var s_sue = M.recalculate_legion(s_leg, op_s)
	s_sue.movesLeft = s_sue.mobility
	_check(s_sue.mobility == 4, "suethekitten winter ignore & +1 mobility")
	op_s.legions.append(s_sue)
	op_s = _run(op_s, {"type":"MOVE_OR_ATTACK_LEGION","legionId":"s-test","targetHexId":"4,2"})
	var target_h = H.find_hex(op_s.hexes, "4,2")
	var far_explored = op_s.hexes.any(func(hx): return H.hex_distance(hx, target_h) == 3 and hx.explored)
	_check(far_explored, "suethekitten 3-hex reveal")
	op_s.turn = 6
	var egg_marg = History.build_deterministic_chronicle(op_s, op_s.previewLedger)
	_check("卷末密注：" in egg_marg.body, "easter egg marginalia")
	s = _game()
	s.pendingEvent = {"id":"risk","title":"遇刺","category":"politics","description":"","seasonTag":"",
		"choices":[{"id":"c","label":"","hint":"","cost":{"gold":20},"outcome":{"assassinationRisk":1,"summaryText":"领主遇刺"}}]}
	var resolve = {"type":"RESOLVE_EVENT","choiceId":"c"}
	_fail(s,{"type":"MARKET_TRADE","resource":"metal","mode":"buy","amount":50})
	_check(_run(s,resolve).ending.type=="halt_defeat","assassination")
	s = _run(_run(s,{"type":"REGISTER_HEIR","name":"阿云","title":"少主"}),resolve)
	_check(not s.ending and s.lordName=="阿云" and not s.heir.registered and s.resources.gold==240,"succession")
	s = _empire()
	s.turn = 101
	_check(not _month(s).ending,"no cutoff")
	for f in s.factions:
		f.isVassalOfPlayer = true
		f.vassalLoyalty = 90
	s = _month(s)
	_check(s.ending.type=="world_hegemony_victory","hegemony")
	_fail(s,{"type":"END_MONTH"})
	s = _game()
	s.stage = "king"
	for f in s.factions:
		if f.tier=="kingdom": f.hasAlliance = true
	_check(_month(s).ending.type=="co_governance_victory","alliance")
	s = _game()
	for h in s.hexes:
		if h.ownerId=="player":
			h.ownerId = null
			h.districtId = null
	s.districts = []
	s.legions.pop_front()
	return _month(s).ending.type=="nameless_defeat"

func _saves():
	var s = _game()
	var raw = T.serialize_game_state(s)
	var loaded = T.deserialize_game_state(raw)
	_check(loaded==s and _month(loaded)==_month(s) and T.serialize_game_state(s)==raw,"save replay")
	_check(T.deserialize_game_state(JSON.stringify({"savedAt":123,"state":s}))==s,"wrapped")
	for bad in ["[]","{"]:
		_check(T.deserialize_game_state(bad)==null,"invalid JSON")
	for delta in [{"version":1},{"resources":{"food":0}},{"month":1},{"rngState":-1},{"hexes":[]},{"population":null}]:
		_check(T.deserialize_game_state(JSON.stringify(s.merged(delta,true)))==null,str(delta))
	loaded.legions[0].units.archer = -1
	_check(T.deserialize_game_state(JSON.stringify(loaded))==null,"negative count")
	loaded = s.duplicate(true)
	loaded.districts[0].buildings[0].activeLevel = 2
	_check(T.deserialize_game_state(JSON.stringify(loaded))==null,"invalid level")
	for key in ["factions","legions","districts","roster","hexes","chronicles"]:
		_check(T.deserialize_game_state(JSON.stringify(s.merged({key:[null]},true)))==null,key)
	return actions.size()==20
