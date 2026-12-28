extends SceneTree

const T = preload("res://scripts/engine/turn_engine.gd")
const C = preload("res://scripts/engine/constants.gd")
const H = preload("res://scripts/engine/hex_map.gd")
const E = preload("res://scripts/engine/economy.gd")
const M = preload("res://scripts/engine/military.gd")
const N = preload("res://scripts/engine/navy.gd")
const F = preload("res://scripts/engine/factions.gd")
const Events = preload("res://scripts/content/events_data.gd")
const Lore = preload("res://scripts/content/world_lore.gd")
const History = preload("res://scripts/content/chronicle_templates.gd")
const L = preload("res://scripts/content/battle_report_lore.gd")
const P = preload("res://scripts/engine/action_preview.gd")
const TR = preload("res://scripts/engine/territory.gd")
const W = preload("res://scripts/engine/war.gd")
const Tech = preload("res://scripts/engine/tech.gd")
const Interactions = preload("res://scripts/content/character_interactions.gd")
const AiService = preload("res://scripts/services/ai_chronicler.gd")
var checks = 0
var failures = 0
var actions = {}

func _initialize():
	quit(1)
	for suite in [_calendar,_tech_tree,_research_queues,_tech_effects,_tech_saves,_race_roster,_reequip,_nation_research,_training_limits,_muster_and_gear,_tech_path,_economy,_world,_military,_stages,_governance,_events,_intel,_previews,_limits_fog_raids,_vision_index,_territory,_colonies,_war_goals,_targeted_territorial_claims,_press_claim_revalidation,_industrial_routes,_regional_trade,_maritime_and_empires,_joint_and_march,_planned_routes,_march_waypoints,_ck3_terrains_and_movement,_air_force,_character_interactions,_scouts_and_envoys,_vassal_contract_and_auto_trade,_data_and_mods,_ai_key_security,_replay,_saves]:
		_check(suite.call()==true,suite.get_method())
	print("Engine tests: %d checks, %d failures, %d action types" % [checks,failures,actions.size()])
	quit(1 if failures else 0)

func _check(condition,label):
	checks += 1
	if not condition:
		failures += 1
		push_error(str(label))

func _game(race="human",initial_seed=42,world_size="large"):
	return T.create_new_game({"race":race,"seed":initial_seed,"worldSize":world_size,"manorName":"星河","lordName":"山岚","registerHeir":false,"heirName":""})

func _start_id(s) -> String:
	return str(s.districts[0].hexId)

func _village_id(s) -> String:
	return str(s.districts[1].hexId)

func _adj_lands(s, hid: String) -> Array:
	var h = H.find_hex(s.hexes, hid)
	var out: Array = []
	if h == null:
		return out
	for nb_id in H.get_neighbor_ids(int(h.q), int(h.r)):
		var nb: Variant = H.find_hex(s.hexes, str(nb_id))
		if nb != null and str(nb.terrain) != "ocean":
			out.append(nb)
	return out

func _adj_neutral(s, hid: String) -> Dictionary:
	for nb in _adj_lands(s, hid):
		if nb.ownerId == null:
			return nb
	return {}

func _find_node_near(s, node_type: String, origin_id: String) -> Dictionary:
	var orig = H.find_hex(s.hexes, origin_id)
	var best: Dictionary = {}
	var best_d := 9999
	for h in s.hexes:
		if str(h.get("nodeType", "")) == node_type:
			var d := H.hex_distance(h, orig)
			if d < best_d:
				best_d = d
				best = h
	return best

func _find_coastal_near(s, origin_id: String, with_sea_route_to: String = "") -> Dictionary:
	var orig = H.find_hex(s.hexes, origin_id)
	var best: Dictionary = {}
	var best_d := 9999
	for h in s.hexes:
		if str(h.get("terrain", "")) != "ocean" and str(h.id) != origin_id and H.is_coastal_hex(h, s.hexes):
			if not with_sea_route_to.is_empty() and not H.has_sea_route(s.hexes, str(h.id), with_sea_route_to):
				continue
			var d := H.hex_distance(h, orig)
			if d < best_d:
				best_d = d
				best = h
	return best

func _make_plain_chain(s, start_id: String, length: int) -> Array:
	var queue: Array = [[start_id]]
	var seen := {start_id: true}
	var idx := 0
	while idx < queue.size():
		var path: Array = queue[idx]
		idx += 1
		if path.size() == length + 1:
			return path
		var cur_id := str(path.back())
		for nb in _adj_lands(s, cur_id):
			var nbid := str(nb.id)
			if not seen.has(nbid) and not str(nb.ownerId).begins_with("caravan-"):
				seen[nbid] = true
				var next_p := path.duplicate()
				next_p.append(nbid)
				queue.append(next_p)
	return []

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
	# 排序后的月度快照回放。0.16.0 纳入舰队、载荷、商路、海盗、海军将领与各国的海上行动，并含小凛与魔导并行智库彩蛋事件池。
	# 保留最新账本与待决事件，忽略战报和已计入前月的旧编年史。
	# 0.17.0 回放含四灵招募文案及入册后的简介。
	var expected = "76f94f4385a676bbecf22cf7d12b09567d58494583a7365fbc916f3fc21e91a5"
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
		var snapshot = s.duplicate(true)
		snapshot.erase("battleReports")
		snapshot["chronicles"] = [s.chronicles[0].ledger]
		trace.update(JSON.stringify(snapshot).to_utf8_buffer())
		if i==60: s = T.deserialize_game_state(T.serialize_game_state(s))
	var digest = trace.finish().hex_encode()
	_check(digest==expected,"120-month replay: "+digest)
	return s.year==1962 and s.month==3 and not s.ending

func _rich():
	var s = _game()
	for k in s.resources: s.resources[k] = 10000
	_learn_unlocks(s)
	return s

# 只给没有国家加成的科技，数值断言不受影响
func _learn_unlocks(s):
	s.tech.known = C.TECH_DEFS.keys().filter(func(id): return C.TECH_DEFS[id].effects.is_empty())
	s.tech.known.append_array(["general_staff","standing_army"])

func _empire():
	var s = _rich()
	s.stage = "emperor"
	s.empire.established = true
	return s

func _production_plans():
	var s = _game()
	for kind in ["forge", "workshop", "smelter"]: _active(s, kind)
	s.resources.metal = 20
	s.resources.wood = 300
	s.resources.ironOre = 300
	s.resources.tools = 30
	var before = T.serialize_game_state(s)
	var view = E.production_outlook(s)
	_check(view.workers == 30 and view.firstStop.metal.offset == 5 and T.serialize_game_state(s) == before, "metal stops in month six; outlook is pure")
	s.resources.metal = 5
	var plan = {"type":"SET_PRODUCTION", "districtId":"manor", "buildingId":"test-workshop", "priority":2, "mode":"normal"}
	_fail(s, plan.merged({"priority":3}, true))
	_fail(s, plan.merged({"mode":"limited","low":100,"high":60}, true))
	s = _run(s, plan)
	view = E.production_outlook(s)
	_check(view.ledger.income.tools == 5 and view.ledger.consumption.metal == 3 and view.fullDemand.metal == 8, "priority and unmet demand")
	var paused = _run(s, plan.merged({"mode":"paused"}, true))
	_check(paused.previewLedger.income.weapons == 6 and E.calculate_district_bonuses(paused).typeUpkeep.workshop == 1, "idle factory releases resources and pays standby upkeep")
	s = _run(s, plan.merged({"mode":"limited","high":30,"low":20}, true))
	s = _month(s)
	s = T.deserialize_game_state(T.serialize_game_state(s))
	_check(s.resources.tools < 30 and s.previewLedger.income.tools == 0, "limit holds after reload")
	s.resources.tools = 20
	_check(E.compute_preview_ledger(s).income.tools == 5, "restart at lower bound")
	s = _game()
	_active(s, "market")
	_check(not s.resources.has("gems") and not C.TRADABLE_RESOURCES.has("gems") and E.calculate_district_bonuses(s).typeBuildingGold.market > 0,"market earns taxes without gems")
	var old = s.duplicate(true)
	old.resources.gems = 2
	old.market.gems = 100
	old.commerce.orders.gems = {"mode":"buy"}
	old.districts[0].buildings.back().production = {"mode":"paused","priority":1}
	var restored = T.deserialize_game_state(T.serialize_game_state(old))
	_check(restored.resources.gold == s.resources.gold + 24 and not restored.resources.has("gems") and not restored.market.has("gems") and not restored.commerce.orders.has("gems") and not restored.districts[0].buildings.back().has("production"), "old gems redeemed and obsolete orders removed")
	return true

func _active(s,kind):
	s.districts[0].buildings.append({"id":"test-"+kind,"type":kind,"activeLevel":1,"level":1,"monthsLeft":0})

func _move(s,id):
	return _run(s,{"type":"MOVE_OR_ATTACK_LEGION","legionId":"private","targetHexId":id})

func _build(s,kind):
	return _run(s,{"type":"BUILD_BUILDING","districtId":"manor","buildingType":kind})

# ---------------- 科技与研究院 ----------------

func _tech_tree():
	var s = _game()
	_check(s.tech == {"known":[],"current":"","progress":{},"carry":0} and s.districts.all(func(d): return d.literacy == 10),"new game starts without techs")
	# 数据自洽：前置不高于自身层级，每个解锁条件都存在，每项科技都有用处
	for id in C.TECH_DEFS:
		var info = C.TECH_DEFS[id]
		_check(info.page in C.TECH_PAGES and info.requires.all(func(k): return C.TECH_DEFS.has(k) and C.TECH_DEFS[k].tier <= info.tier),"tech prerequisites " + id)
		_check(not Tech.describe(id,"human").is_empty() and info.effects.keys().all(func(k): return Tech.EFFECT_TEXT.has(k)),"tech has a described use " + id)
	for table in [C.BUILDING_DEFS,C.UNIT_DEFS]:
		for kind in table:
			var need = str(table[kind].get("requiredTech",""))
			_check(need.is_empty() or (C.TECH_DEFS.has(need) and table[kind].requiredStage == "manor_lord"),"tech replaces rank " + kind)
	# 晋升所需建筑都不受科技限制，避免卡死
	for stage in C.STAGE_ORDER:
		var need = C.STAGE_DEFS[stage].get("nextRequirements")
		if need: _check(not C.BUILDING_DEFS.get(need.get("requiredBuilding",""),{}).has("requiredTech"),"promotion never needs tech " + stage)
	_check(["council_hall","royal_palace","imperial_senate"].all(func(k): return not C.BUILDING_DEFS[k].has("requiredTech")),"political buildings stay on rank")
	# 基础科技无需研究院，更高层不能提前
	_check(C.TECH_DEFS.size() == 61 and Tech.available(s).size() == 14 and Tech.available(s).all(func(id): return C.TECH_DEFS[id].tier == 0),"tier zero is open at start")
	_fail(s,{"type":"SET_RESEARCH","tech":"academia"})
	_fail(s,{"type":"SET_RESEARCH","tech":"blast_furnace"})
	_fail(s,{"type":"SET_RESEARCH","tech":"nonsense"})
	_check(P.collect_end_month_reminders(s).any(func(r): return r.id == "no_research" and r.tab == "research"),"idle research reminder")
	var idle = _month(s)
	_check(idle.tech.progress.is_empty() and idle.tech.carry == 0,"no research selected, nothing accrues")
	s = _run(s,{"type":"SET_RESEARCH","tech":"household_registry"})
	_check(not P.collect_end_month_reminders(s).any(func(r): return r.id == "no_research"),"reminder clears")
	_check(Tech.points(s,"household_registry").total == 15 and Tech.months_left(s,"household_registry") == 1,"base research speed")
	s = _run(s,{"type":"SET_RESEARCH","tech":"coal_mining"})
	var parallel = _run(s,{"type":"SET_RESEARCH","tech":"conscription"})
	_check(T.deserialize_game_state(T.serialize_game_state(parallel)) == parallel,"three research tracks round trip")
	var together = parallel.duplicate(true)
	together.tech.progress = {"household_registry":5, "coal_mining":15, "conscription":15}
	together.tech.carry = 3
	together = _quiet_month(together)
	_check(together.tech.known.size() == 3 and Tech.active(together.tech).is_empty() and together.tech.carry == 18,"simultaneous completions share overflow only once")
	parallel = _quiet_month(parallel)
	_check(parallel.tech.progress == {"coal_mining":15,"conscription":15} and parallel.tech.known == ["household_registry"],"independent monthly research")
	parallel = _quiet_month(_run(parallel,{"type":"SET_RESEARCH","tech":"alchemy"}))
	_check(parallel.tech.progress.coal_mining == 15 and parallel.tech.progress.alchemy == 15 and parallel.tech.known.has("conscription"),"switching only pauses one discipline")
	s = _quiet_month(s)
	_check(s.tech.known == ["household_registry"] and s.tech.current == "coal_mining" and s.tech.progress.coal_mining == 15 and not s.tech.progress.has("household_registry"),"research completes")
	_check(s.chronicles[0].ledger.actionsTaken.any(func(n): return n.begins_with("研究完成：户籍登记")),"completion is reported")
	_fail(s,{"type":"SET_RESEARCH","tech":"household_registry"})
	s = _quiet_month(s)
	_check(s.tech.known.has("coal_mining") and s.tech.carry == 5,"overflow is carried")
	s = _quiet_month(_run(s,{"type":"SET_RESEARCH","tech":"academia"}))
	_check(s.tech.progress.academia == 20 and s.tech.carry == 0,"overflow feeds next tech")
	# 学术圈 → 研究院 → 第 1 层
	for k in s.resources: s.resources[k] = 10000
	var build = {"type":"BUILD_BUILDING","districtId":"manor","buildingType":"institute"}
	_fail(s,build)
	s.tech.known.append("academia")
	s.tech.current = ""
	s.tech.progress.erase("academia")
	_check("研究院" in Tech.research_lock(s,"civil_service"),"academia alone does not open tier one")
	_fail(s,build.merged({"districtId":"village"},true))
	s = _run(s,build)
	_fail(s,build)
	_check(Tech.institute_level(s) == 0,"institute under construction is idle")
	s = _quiet_month(_quiet_month(s))
	_check(Tech.institute_level(s) == 1 and Tech.points(s,"civil_service").institute == 10,"institute opens")
	_fail(s,build)
	_check(Tech.research_lock(s,"civil_service").is_empty() and "二级" in Tech.research_lock(_know(s,["civil_service"]),"local_autonomy"),"institute level gates each tier")
	s = _run(s,{"type":"SET_RESEARCH","tech":"civil_service"})
	s = _quiet_month(s)
	var banked = s.tech.progress.civil_service
	# 首都被占领：高阶研究暂停，进度保留，基础科技照常
	C.lookup(s.hexes,_start_id(s)).occupierId = "green"
	_check(Tech.institute_level(s) == 0 and P.collect_end_month_reminders(s).any(func(r): return r.id == "research_paused"),"occupied institute pauses research")
	Tech.step_month(s)
	_check(s.tech.progress.civil_service == banked and s.tech.current == "civil_service" and Tech.research_lock(s,"trade_contracts").is_empty(),"paused progress is kept")
	C.lookup(s.hexes,_start_id(s)).occupierId = null
	Tech.step_month(s)
	_check(s.tech.progress.civil_service > banked,"research resumes")
	# 拆除研究院后已学会的科技保留
	var slot = C.lookup(C.lookup(s.districts,"manor").buildings,"institute","type")
	var razed = _run(s,{"type":"DEMOLISH_BUILDING","districtId":"manor","buildingId":slot.id})
	_check(Tech.has_tech(razed,"academia") and Tech.institute_level(razed) == 0,"known techs survive losing the institute")
	return true

func _research_queues():
	var s = _game()
	var plan = {"type":"SET_RESEARCH","mode":"plan","tech":"siege_shell"}
	_fail(s,plan.merged({"mode":"invalid"},true))
	_fail(s,plan.merged({"tech":"arcane_aviation"},true))
	s = _run(s,plan)
	_check(Tech.active(s.tech).has("militia_drill") and Tech.active(s.tech).has("crop_rotation"),"跨科补前置并行开研")
	_check(Tech.queue_for(s.tech,"production") == ["horse_breeding","coal_mining","blast_furnace","mechanics"],"前置去重并按依赖排序")
	_fail(s,plan)
	s = _run(s,plan.merged({"tech":"academia"},true))
	_check(T.deserialize_game_state(T.serialize_game_state(s)) == s,"跨科队列读档")
	s = _quiet_month(s)
	_check(Tech.active(s.tech).has("coal_mining") and Tech.active(s.tech).has("academia") and not Tech.active(s.tech).has("cannon_casting"),"等待研究院时自动跳过并在月末接续")
	_check(s.tech.progress.is_empty(),"接续项目下月起算")
	s = _quiet_month(s)
	var cancel = {"type":"SET_RESEARCH","mode":"cancel","tech":"coal_mining"}
	s = _run(s,cancel)
	_check(s.tech.progress.coal_mining == 15 and not Tech.planned(s.tech,"coal_mining"),"取消保留进度")
	_fail(s,cancel)
	s = _run(s,plan)
	_check(Tech.active(s.tech).has("coal_mining"),"再次规划补齐缺失前置")
	s = _quiet_month(s)
	_check(Tech.active(s.tech).is_empty() and s.tech.known.has("academia"),"研究院未建，计划等待")
	_active(s,"institute")
	Tech.step_month(s)
	_check(Tech.active(s.tech).has("cannon_casting") and Tech.active(s.tech).has("horse_breeding"),"研究院落成后自动恢复")
	var dirty = s.duplicate(true)
	dirty.tech.queues.social = ["academia","civil_service","missing","civil_service","coal_mining",3,"market_stalls","public_education","securities","public_health","labor_law"]
	var clean = T.deserialize_game_state(T.serialize_game_state(dirty))
	_check(Tech.queue_for(clean.tech,"social") == ["civil_service","market_stalls","public_education","securities","public_health"],"读档清理重复、错科和超长队列")
	return true

func _quiet_month(s):
	s.pendingEvent = null
	return _month(s)

func _know(s,ids):
	var out = s.duplicate(true)
	for id in ids:
		if not out.tech.known.has(id): out.tech.known.append(id)
	return out

func _tech_effects():
	var s = _game()
	var fx = func(id): return _know(s,[id])
	_check(TR.empire_capacity(fx.call("household_registry")).cap == TR.empire_capacity(s).cap+1 and TR.empire_capacity(fx.call("local_autonomy")).cap == TR.empire_capacity(s).cap+2,"capacity techs")
	_check(TR.governor_cap(fx.call("local_autonomy")) == TR.governor_cap(s)+1 and E.get_company_cap(fx.call("company_law")) == E.get_company_cap(s)+1,"governor and company caps")
	var rise = func(x):
		var h = C.lookup(x.hexes,_start_id(x))
		h.control = 40
		TR.step_control_month(x)
		return int(h.control)-40
	_check(rise.call(s.duplicate(true)) == C.CONTROL_RISE_PER_MONTH and rise.call(fx.call("civil_service")) == C.CONTROL_RISE_PER_MONTH+1,"control recovery tech")
	var home = C.lookup(s.hexes,_start_id(s))
	_check(W.unrest_delta(fx.call("labor_law"),home,false) == W.unrest_delta(s,home,false)-2,"labor law calms unrest")
	_check(E.compute_preview_ledger(fx.call("public_health")).populationGrowth > E.compute_preview_ledger(s).populationGrowth and E.compute_preview_ledger(fx.call("conscription")).populationGrowth <= E.compute_preview_ledger(s).populationGrowth,"growth techs")
	var harvest = E.compute_preview_ledger(fx.call("crop_rotation")).income.food-E.compute_preview_ledger(s).income.food
	_check(harvest >= 2 and harvest <= 3,"crop rotation adds 5% of the farm only")
	var crowd = s.duplicate(true)
	crowd.population.civilians = 1000
	_check(M.get_force_limit(_know(crowd,["conscription"])).softCap == roundi(M.get_force_limit(crowd).softCap*1.1),"conscription raises force limit")
	crowd.legions[0].units.light_infantry = 300
	crowd.legions[0].merge(M.recalculate_legion(crowd.legions[0],crowd),true)
	_check(E.compute_preview_ledger(_know(crowd,["standing_army"])).goldBreakdown.expenses.army < E.compute_preview_ledger(crowd).goldBreakdown.expenses.army,"standing army cuts pay")
	var tired = s.duplicate(true)
	tired.legions[0].organization = 20
	_check(_quiet_month(_know(tired,["general_staff"])).legions[0].organization == _quiet_month(tired.duplicate(true)).legions[0].organization+5,"general staff restores organization")
	_check(M.battle_org_loss({"light_infantry":100},{"light_infantry":50},-10) < M.battle_org_loss({"light_infantry":100},{"light_infantry":50}) and M.battle_org_loss({"spearman":100},{"spearman":50},-10) == M.battle_org_loss({"spearman":100},{"spearman":50}),"drill helps light infantry only")
	# 操练经实际作战生效，且不影响敌方
	var lost = {}
	for drilled in [false,true]:
		var war = _know(s,["militia_drill"]) if drilled else s.duplicate(true)
		var target = _adj_neutral(war,_start_id(war))
		target.garrisonPower = 400
		F.invade(war,war.legions[0],target,func(): return 0.5)
		lost[drilled] = 100-int(war.legions[0].organization)
	_check(lost[true] < lost[false],"drill applies in real battles")
	# 劳工法：同样人手能开动的工厂变少
	var hands = s.duplicate(true)
	_active(hands,"smelter")
	hands.resources.ironOre = 100
	hands.resources.tools = 100
	hands.population.civilians = 11
	_check(E.calculate_district_bonuses(hands).workers == 10 and E.calculate_district_bonuses(_know(hands,["labor_law"])).workers == 0,"labor law needs more workers")
	# 总督金币代价
	var ruled = s.duplicate(true)
	ruled.roster = [ruled.tavernCandidates[0].duplicate(true)]
	ruled.empire.governors = [{"districtId":"manor","characterId":ruled.roster[0].id,"policy":"balanced","autonomy":50}]
	_check(E.compute_preview_ledger(_know(ruled,["local_autonomy"])).income.gold < E.compute_preview_ledger(ruled).income.gold,"autonomy costs governed gold")
	_check(E.compute_preview_ledger(fx.call("homestead_plots")).populationCap == E.compute_preview_ledger(s).populationCap + 5,"宅地丈量增加民居容量")
	var furnace = C.BUILDING_DEFS.smelter
	_check(E.tech_recipe(fx.call("heat_recovery"),furnace).produces.metal == furnace.produces.metal + 1,"余热冶炼不修改全局配方")
	var wall = C.BUILDING_DEFS.city_wall
	_check(E.tech_recipe(fx.call("bastions"),wall).defenseBonus > wall.defenseBonus,"棱堡提高城墙防御")
	_check(M.stats(s.legions[0],fx.call("shield_wall"),false).defense > M.stats(s.legions[0],s,false).defense,"盾墙提高步兵防御")
	# 识字率
	_check(Tech.literacy_target(s,s.districts[0]) == 20 and Tech.literacy_target(s,s.districts[1]) == 10,"housing raises literacy")
	_active(s,"institute")
	_check(Tech.literacy_target(s,s.districts[0]) == 30 and Tech.literacy_target(_know(s,["public_education"]),s.districts[0]) == 50,"literacy cap and target techs")
	Tech.step_month(s)
	_check(s.districts[0].literacy == 12 and s.districts[1].literacy == 10 and s.districts[0].literacy is int,"literacy drifts by two")
	C.lookup(s.hexes,_start_id(s)).occupierId = "green"
	Tech.step_month(s)
	_check(s.districts[0].literacy == 9,"occupation erodes literacy")
	C.lookup(s.hexes,_start_id(s)).occupierId = null
	for d in s.districts: d.literacy = 50
	_check(Tech.points(s,"coal_mining").total == roundi(25*1.1),"literacy speeds research")
	# 种族倾向
	_check(Tech.points(_game("elf"),"alchemy").total == 18 and Tech.points(_game("elf"),"coal_mining").total == 12 and Tech.points(_game("giant"),"coal_mining").total == 18 and Tech.points(_game("undead"),"trade_contracts").total == 14,"race research tilt")
	# 兵种与补员同样受科技限制，爵位不再是条件
	s = _game()
	for k in s.resources: s.resources[k] = 10000
	for kind in ["archery_range","barracks","stable"]: _active(s,kind)
	var cavalry = {"type":"RECRUIT_UNITS","legionId":"private","unitType":"cavalry","count":5}
	_fail(s,cavalry)
	s.legions[0]["autoReplenish"] = true
	s.legions[0]["autoReplenishTarget"] = {"cavalry":5}
	_check(_quiet_month(s.duplicate(true)).legions[0].units.cavalry == 0,"auto replenish respects tech")
	s = _run(_know(s,["standing_army"]),cavalry)
	_check(s.stage == "manor_lord" and s.legions[0].units.cavalry == 5,"tech replaces rank for units")
	# Mod 可改费用与加成，坏数据会被修正
	var mod = C.apply_balance_overrides({"techDefs":{"coal_mining":{"cost":-5,"tier":9},"crop_rotation":{"effects":{"farmFoodPct":20},"requires":["crop_rotation","ghost"]}},"buildingDefs":{"coal_mine":{"requiredTech":"ghost"}}})
	_check("techDefs" in mod.appliedKeys and C.TECH_DEFS.coal_mining.cost == 1 and C.TECH_DEFS.coal_mining.tier == 3 and C.TECH_DEFS.crop_rotation.requires.is_empty() and Tech.bonus(_know(_game(),["crop_rotation"]),"farmFoodPct") == 20 and C.BUILDING_DEFS.coal_mine.requiredTech == "coal_mining","mods can tune techs safely")
	C.reset_balance_overrides()
	_check(C.TECH_DEFS.coal_mining.cost == 25,"tech overrides reset")
	return true

func _tech_saves():
	var s = _run(_game(),{"type":"SET_RESEARCH","tech":"alchemy"})
	s = _quiet_month(s)
	_check(T.deserialize_game_state(T.serialize_game_state(s)) == s,"tech state round trips")
	# 旧版存档不再读取，但能识别出来；坏文件不算旧档
	for version in [2,5,7]:
		var old = T.serialize_game_state(s.merged({"version":version},true))
		_check(T.deserialize_game_state(old) == null and T.is_outdated_save(old),"version %d save is refused" % version)
	_check(not T.is_outdated_save(T.serialize_game_state(s)) and not T.is_outdated_save("[]") and not T.is_outdated_save("{") and not T.is_outdated_save("{}"),"current and broken files are not outdated")
	for part in ["battleReports","raidWarnings","wars","claims","commerce","scouts","pendingEnvoys"]:
		var holed = s.duplicate(true)
		holed.erase(part)
		_check(T.deserialize_game_state(T.serialize_game_state(holed)) == null,"missing %s is refused" % part)
	# 损坏或未知的科技数据被清理，不会让存档作废
	var dirty = s.duplicate(true)
	dirty.tech = {"known":["academia","academia","removed_mod_tech",7],"current":"academia","progress":{"alchemy":12,"ghost":3,"coal_mining":-4},"carry":-2}
	var clean = T.deserialize_game_state(T.serialize_game_state(dirty))
	_check(clean.tech == {"known":["academia"],"current":"","progress":{"alchemy":12},"carry":0},"tech data is sanitized")
	dirty.tech = "broken"
	_check(T.deserialize_game_state(T.serialize_game_state(dirty)).tech == Tech.default_state(),"broken tech data resets")
	dirty = s.duplicate(true)
	dirty.factions[0].tech = 5
	_check(T.deserialize_game_state(T.serialize_game_state(dirty)).factions[0].tech == Tech.default_state(),"faction tech is sanitized")
	return true

func _race_roster():
	# 通用兵种四族数值相同，只有名称不同；专属空军与近卫除外
	for race in C.RACE_MODIFIERS:
		var names := {}
		for k in C.UNIT_TYPES:
			var u = C.unit_def(k,race)
			names[u.name] = true
			if k not in ["griffin_rider","special"]: _check(u.attack == C.UNIT_DEFS[k].attack and u.defense == C.UNIT_DEFS[k].defense and u.mobility == C.UNIT_DEFS[k].mobility,"shared stats %s %s" % [race,k])
		_check(names.size() == C.UNIT_TYPES.size(),"unique names " + race)
		_check(not C.RACE_LACKING_UNITS.get(race,[]).any(func(k): return k not in C.UNIT_TYPES),"lacking list " + race)
		# 每一项可研究的科技都能研究到：前置不会卡在不适用的科技上
		var known := {}
		var ids = Tech.ids_for(race)
		for _i in ids.size():
			for id in ids:
				if Tech.requires_for(id,race).all(func(n): return known.has(n)): known[id] = true
		_check(known.size() == ids.size(),"tech tree completes for " + race)
	_check(Tech.ids_for("human").size() == C.TECH_DEFS.size() and not Tech.applies("horse_breeding","giant") and not Tech.applies("jager_tactics","giant") and not Tech.applies("siege_shell","elf") and not Tech.applies("canister_shot","elf") and not Tech.applies("jager_tactics","undead") and Tech.applies("horse_breeding","elf"),"useless techs are skipped")
	_check(Tech.requires_for("light_carriage","giant") == ["cannon_casting","crop_rotation"] and Tech.requires_for("entrenchment","undead") == ["volley_fire"],"skipped techs pass on their prerequisites")
	var g = _game("giant")
	_fail(g,{"type":"SET_RESEARCH","tech":"horse_breeding"})
	# 没有的兵种和建筑
	g.tech.known = C.TECH_DEFS.keys()
	for k in g.resources: g.resources[k] = 10000
	for kind in ["archery_range","barracks","forge","academy"]: _active(g,kind)
	for k in C.RACE_LACKING_UNITS.giant: _fail(g,{"type":"RECRUIT_UNITS","legionId":"private","unitType":k,"count":1})
	_fail(g,{"type":"BUILD_BUILDING","districtId":"manor","buildingType":"academy"})
	var horses = int(g.resources.horses)
	g = _run(g,{"type":"RECRUIT_UNITS","legionId":"private","unitType":"horse_gun","count":5})
	_check(int(g.resources.horses) == horses,"giants carry their guns without horses")
	# 种族专长只作用于对应兵种
	var base = _game()
	var power = func(race,k):
		var x = base.duplicate(true)
		x.race = race
		return float(M.recalculate_legion(M.new_legion("t","t","player",_start_id(x),{k:100}),x).attack)/(100.0*C.unit_def(k,race).attack*C.RACE_MODIFIERS[race].attack)
	for row in [["human","volley_infantry",1.1],["human","field_gun",1.1],["human","heavy_infantry",1.0],["elf","volley_infantry",0.85],["elf","jager",1.15],["undead","cavalry",1.15],["undead","lancer",1.15],["human","dragoon",1.1]]:
		_check(absf(power.call(row[0],row[1])-row[2]) < 0.02,"specialty %s" % str(row))
	# 巨人：步兵追击、骑兵克制减半、雪鸮侦察
	_check(M._pursuit({"heavy_infantry":50},2,"plains","giant") > 0.0 and M._pursuit({"heavy_infantry":50},2,"plains","human") == 0.0,"giant infantry pursues")
	_check(M._pursuit({"cavalry":50},4) == M._pursuit({"lancer":50},4) and is_equal_approx(M._pursuit({"dragoon":50},4)*2.0,M._pursuit({"cavalry":50},4)),"pursuit by horse type")
	var cav = C.empty_units().merged({"cavalry":50},true)
	var bows = C.empty_units().merged({"archer":50},true)
	_check(is_equal_approx((float(M._advantage(cav,bows,"human","giant"))-1.0)*2.0,float(M._advantage(cav,bows,"human","human"))-1.0) and float(M._advantage(bows,cav,"giant","human")) > float(M._advantage(bows,cav,"human","human")),"giants shrug off cavalry")
	var scouts = _game("giant")
	scouts.legions[0].units = C.empty_units().merged({"griffin_rider":3,"light_infantry":7},true)
	scouts.legions[0].size = 10
	_check(H.is_scout_legion(scouts.legions[0],scouts),"owls scout for giants")
	scouts.race = "human"
	_check(not H.is_scout_legion(scouts.legions[0],scouts),"griffins are no substitute where cavalry exists")
	# 同类型号不重复算混编；重炮也能削弱工事
	_check(M.combined_arms_summary({"light_infantry":30,"volley_infantry":30,"jager":30}).pct == 0 and M.combined_arms_summary({"volley_infantry":30,"field_gun":20,"horse_gun":20}).pct == 5,"variants of one arm count once")
	var fort = {"units":C.empty_units().merged({"heavy_infantry":50},true),"attack":200,"defense":300,"morale":80,"organization":100}
	var siege = {}
	for k in ["artillery","canister_gun"]:
		var a = M.new_legion("a","a","player",_start_id(base),{k:50,"heavy_infantry":100})
		a.merge(M.recalculate_legion(a,base),true)
		siege[k] = int(M.resolve_combat(a,fort,"plains",60.0,func(): return 0.5).airshipSiegeBreakPct)
	_check(siege.artillery > 0 and siege.canister_gun == 0,"only siege guns break walls")
	# 名称：战报、文案按种族取名，Mod 改名仍生效
	const Lore = preload("res://scripts/content/world_lore.gd")
	_check(L.unit_name("light_infantry","undead") == "骸骨战士" and L.unit_name("light_infantry") == "征召民兵" and Lore.unit_name("special","elf") == "巡岭古木","race names")
	Lore.apply_lore_overrides({"unitLore":{"light_infantry":{"name":"乡勇"}}})
	_check(Lore.unit_name("light_infantry","elf") == "乡勇","lore override wins")
	Lore.reset_lore_overrides()
	return true

func _reequip():
	var s = _rich()
	for kind in ["barracks","archery_range","forge"]: _active(s,kind)
	var act = {"type":"REEQUIP_UNITS","legionId":"private","unitType":"light_infantry","toType":"volley_infantry","count":10}
	_fail(_game(),act)
	for bad in [{"count":31},{"count":0},{"toType":"jager"},{"toType":"nonsense"},{"unitType":"archer"}]: _fail(s,act.merged(bad,true))
	var r = _run(s,act)
	var l = r.legions[0]
	var price = T.reequip_cost(C.UNIT_DEFS.light_infantry,C.UNIT_DEFS.volley_infantry)
	_check(l.units.light_infantry == 20 and l.units.volley_infantry == 10 and l.size == s.legions[0].size and r.population == s.population,"reequip swaps in place")
	_check(price.keys().all(func(k): return is_equal_approx(float(s.resources[k])-float(r.resources[k]),float(price[k])*10.0)) and price.weapons == 1,"pays the difference")
	_check(l.movesLeft == 0 and l.organization == 100-C.REEQUIP_ORG_COST and l.attack > s.legions[0].attack,"retraining costs time and order")
	r = _run(r,act)
	_check(r.legions[0].organization == 100-C.REEQUIP_ORG_COST,"organization is charged once a month")
	_check(T.deserialize_game_state(T.serialize_game_state(r)) == r,"reequip round trips")
	# 自动补员目标随之改变，不会把旧型号补回来
	var auto = _run(_run(s,{"type":"SET_LEGION_AUTO_REPLENISH","legionId":"private","enabled":true}),act)
	_check(auto.legions[0].autoReplenishTarget.light_infantry == 20 and auto.legions[0].autoReplenishTarget.volley_infantry == 10,"replenish target follows")
	auto = _quiet_month(auto)
	_check(auto.legions[0].units.light_infantry == 20 and auto.legions[0].units.volley_infantry == 10 and auto.legions[0].movesLeft > 0,"no old models come back")
	# 须在国内、付得起
	var poor = s.duplicate(true)
	poor.resources.weapons = 9
	_fail(poor,act)
	var abroad = s.duplicate(true)
	abroad.legions[0].hexId = C.lookup(abroad.factions,"green").capitalHexId
	_fail(abroad,act)
	_check(T.reequip_options(s,"light_infantry") == ["volley_infantry"] and T.reequip_options(_game(),"light_infantry").is_empty(),"options list")
	return true

func _tech_path():
	var s = _game()
	s.race = "human"
	s.tech.known = ["militia_drill"]
	_check(Tech.missing_path(s,"militia_drill").is_empty() and Tech.missing_path(s,"academia") == ["household_registry","academia"],"path stops at known techs")
	var path = Tech.missing_path(s,"siege_shell")
	_check(path == ["cannon_casting","crop_rotation","horse_breeding","light_carriage","coal_mining","blast_furnace","mechanics","siege_shell"],"path is ordered and free of repeats")
	s.race = "giant"
	_check(not Tech.missing_path(s,"siege_shell").has("horse_breeding"),"path skips techs the race lacks")
	return true

func _training_limits():
	var s = _rich()
	s.stage = "regional_lord"
	var build = {"type":"BUILD_BUILDING", "districtId":"village"}
	_fail(s, build.merged({"buildingType":"manor_hall"}))
	for kind in ["tavern", "council_hall"]:
		var started = _build(s, kind)
		_fail(started, build.merged({"buildingType":kind}))
		_fail(_quiet_month(_quiet_month(started)), build.merged({"buildingType":kind}))
	_active(s, "archery_range")
	_check(T.unit_lock(s,C.UNIT_DEFS.archer).is_empty() and not T.unit_lock(s,C.UNIT_DEFS.cavalry).is_empty(), "range trains archers only")
	_active(s, "stable")
	_check(T.unit_lock(s,C.UNIT_DEFS.cavalry).is_empty(), "stables train cavalry")
	_active(s, "barracks")
	s.population.civilians = 500
	var action = {"type":"RECRUIT_UNITS","legionId":"private","unitType":"heavy_infantry","count":30}
	s = _run(s, action)
	s = _run(s, action.merged({"unitType":"spearman"},true))
	s = _run(s,{"type":"CREATE_LEGION","name":"北军","hexId":_start_id(s)})
	_fail(s, action.merged({"legionId":s.legions.back().id,"count":1},true))
	var second = s.legions.back()
	second.autoReplenish = true
	second.autoReplenishTarget = {"heavy_infantry":5}
	_check(_quiet_month(s).legions.back().units.heavy_infantry == 0, "automatic recruitment respects national slots")
	var barracks = s.districts[0].buildings.back()
	for level in [1,2,3]:
		barracks.level = level
		barracks.activeLevel = level
		_check(M.unit_limit(s,C.UNIT_DEFS.heavy_infantry).free == [0,0,20,50][level], "independent capacity by active level")
	s.districts[1].buildings.append({"type":"barracks","level":2,"activeLevel":1})
	_check(M.unit_limit(s,C.UNIT_DEFS.spearman).cap == 110,"districts stack, upgrade uses active level")
	H.find_hex(s.hexes, _start_id(s)).occupierId = "fritz"
	_check(M.unit_limit(s,C.UNIT_DEFS.spearman).cap == 30,"occupied districts stop providing slots")
	return true

func _muster_and_gear():
	var s = _rich()
	for kind in ["barracks","archery_range"]: _active(s,kind)
	var add = func(st,kind,n): return _run(st,{"type":"RECRUIT_UNITS","legionId":"private","unitType":kind,"count":n})
	var drop = func(st,kind,n): return _run(st,{"type":"DISBAND_UNITS","legionId":"private","unitType":kind,"count":n})
	# 误点可撤回：当月新兵全额退款，老兵不退，连续点击只留一条政令
	var a = add.call(add.call(add.call(s,"volley_infantry",1),"volley_infantry",5),"volley_infantry",10)
	_check(a.turnActions.size() == 1 and "招募16名" in a.turnActions[0] and T.refundable(a,a.legions[0],"volley_infantry") == 16,"clicks merge into one entry")
	_check(T.deserialize_game_state(T.serialize_game_state(a)) == a,"muster log round trips")
	var b = drop.call(a,"volley_infantry",16)
	_check(b.resources == s.resources and b.population.civilians == s.population.civilians and b.turnActions.is_empty(),"undo restores everything")
	b = drop.call(add.call(s,"light_infantry",5),"light_infantry",12)
	_check(b.resources.gold == s.resources.gold and b.legions[0].units.light_infantry == 23 and "遣散7名" in b.turnActions[0],"veterans give no refund")
	b = _quiet_month(a)
	_check(not b.has("muster") and T.refundable(b,b.legions[0],"volley_infantry") == 0,"refund ends with the month")
	# 换装后，原型号的可退人数不会超过剩余人数
	b = add.call(s,"light_infantry",10)
	_fail(b,{"type":"REEQUIP_UNITS","legionId":"private","unitType":"light_infantry","toType":"volley_infantry","count":38})
	b.districts[0].buildings[2].level = 2
	b.districts[0].buildings[2].activeLevel = 2
	b = _run(b,{"type":"REEQUIP_UNITS","legionId":"private","unitType":"light_infantry","toType":"volley_infantry","count":38})
	_check(T.refundable(b,b.legions[0],"light_infantry") == 2 and T.refundable(b,b.legions[0],"volley_infantry") == 0,"reequip trims refunds")
	_check(T.max_recruit(s,s.legions[0],C.UNIT_DEFS.volley_infantry) >= 1 and T.max_recruit(s,s.legions[0],C.UNIT_DEFS.volley_infantry,3) == 3 and T._recruit_issue(s,s.legions[0],C.UNIT_DEFS.volley_infantry,T.max_recruit(s,s.legions[0],C.UNIT_DEFS.volley_infantry)+1) != "","max recruit is exact")
	# 默认兵种
	var fresh = _game()
	_check(T.default_unit(fresh,"infantry") == "light_infantry" and T.default_unit(fresh,"artillery") == "","fallback default")
	_fail(fresh,{"type":"SET_DEFAULT_UNIT","category":"infantry","unitType":"volley_infantry"})
	_fail(s,{"type":"SET_DEFAULT_UNIT","category":"cavalry","unitType":"volley_infantry"})
	_fail(s,{"type":"SET_DEFAULT_UNIT","category":"nonsense","unitType":"volley_infantry"})
	b = _run(s,{"type":"SET_DEFAULT_UNIT","category":"infantry","unitType":"volley_infantry"})
	_check(T.default_unit(b,"infantry") == "volley_infantry" and T.deserialize_game_state(T.serialize_game_state(b)) == b,"default unit is kept")
	var grouped = []
	for list in C.UNIT_CATEGORIES.values(): grouped.append_array(list)
	_check(grouped.size() == C.UNIT_TYPES.size() and C.UNIT_TYPES.all(func(k): return k in grouped),"every unit has one category")
	# 逐兵种补员目标
	var goal = {"type":"SET_REPLENISH_TARGET","legionId":"private","unitType":"volley_infantry","count":20}
	_fail(s,goal)
	b = _run(s,{"type":"SET_LEGION_AUTO_REPLENISH","legionId":"private","enabled":true})
	for bad in [{"count":-1},{"count":2.5},{"count":999},{"unitType":"nonsense"},{"unitType":"artillery"},{"unitType":"light_infantry","count":29}]: _fail(b,goal.merged(bad,true))
	b = _run(b,goal)
	_check(b.legions[0].autoReplenishTarget.volley_infantry == 20,"target set")
	_check(int(_quiet_month(b).legions[0].units.volley_infantry) > 0,"target is filled over time")
	# 装备消耗：合计后取整，零星部队不计
	_check(M.gear_need([{"units":{"volley_infantry":20}}],"human").is_empty() and M.gear_need([{"units":{"volley_infantry":20}},{"units":{"volley_infantry":30}}],"human") == {"weapons":1} and M.gear_need([{"units":{"light_infantry":500,"archer":500}}],"human").is_empty(),"gear need is pooled")
	_check(M.gear_need([{"units":{"artillery":100}}],"human") == {"steel":6,"parts":2} and not M.gear_need([{"units":{"horse_gun":100}}],"giant").has("horses"),"gear by unit and race")
	# 越高级的步兵和火炮，维护越贵
	var bill = func(k):
		var u = C.UNIT_DEFS[k]
		var sum = float(u.upkeepGold)+float(u.upkeepFood)*C.RESOURCE_MARKET_PRICES.food
		for g in u.upkeepGoods: sum += float(u.upkeepGoods[g])*C.RESOURCE_MARKET_PRICES[g]
		return sum
	for line in [["light_infantry","volley_infantry","jager","trench_grenadier"],["cavalry","dragoon","lancer"],["field_gun","horse_gun","canister_gun","artillery"]]:
		for i in line.size()-1: _check(bill.call(line[i]) < bill.call(line[i+1]),"upkeep rises %s < %s" % [line[i],line[i+1]])
	var war = _rich()
	war.population.civilians = 400
	war.legions[0].units.merge({"volley_infantry":100,"light_infantry":0,"archer":0},true)
	T._refresh(war)
	var full = int(war.legions[0].attack)
	_check(war.previewLedger.consumption.weapons == 2 and war.previewLedger.gear == {"need":{"weapons":2},"paidPct":{"weapons":100}},"ledger shows gear")
	var paid = _quiet_month(war)
	_check(paid.resources.weapons == war.resources.weapons-2 and not paid.has("gear"),"gear is paid monthly")
	war.resources.weapons = 0
	T._refresh(war)
	_check(war.previewLedger.gear.paidPct.weapons == 0 and P.collect_end_month_reminders(war).any(func(r): return r.id == "gear_shortage") and war.previewLedger.alerts.any(func(t): return "装备不足" in t),"shortage is announced")
	var steps = []
	for _i in 4:
		war.resources.weapons = 0
		war = _quiet_month(war)
		steps.append(int(war.gear.weapons))
	_check(steps == [65,30,0,0] and int(war.legions[0].units.volley_infantry) == 100,"shortage bites step by step and kills nobody")
	_check(absf(float(war.legions[0].attack)/full-0.7) < 0.02,"at most 30% weaker")
	_check(T.deserialize_game_state(T.serialize_game_state(war)) == war,"gear state round trips")
	war.resources.weapons = 100
	for _i in 3: war = _quiet_month(war)
	_check(not war.has("gear") and int(war.legions[0].attack) == full,"supply restores strength")
	# 坏数据
	var dirty = s.duplicate(true)
	dirty.merge({"muster":{"x":3,"a|b":{"net":1,"fresh":-2,"line":""}},"defaultUnits":{"infantry":"ghost"},"gear":{"weapons":-4,"ghost":3,"steel":40}},true)
	dirty.factions[0]["gear"] = "broken"
	var clean = T.deserialize_game_state(T.serialize_game_state(dirty))
	_check(not clean.has("muster") and not clean.has("defaultUnits") and clean.gear == {"steel":40} and not clean.factions[0].has("gear"),"army prefs are sanitized")
	# 电脑国家：装备折成金币，付不起时同样变弱
	var f = _game().factions[0]
	var army = {"units":C.empty_units().merged({"volley_infantry":300},true)}
	f.treasury = 100
	F._npc_pay_gear(f,[army])
	_check(f.treasury == 70 and not f.has("gear"),"nations pay for gear")
	f.treasury = 0
	F._npc_pay_gear(f,[army])
	_check(f.treasury == 0 and f.gear == {"weapons":65},"broke nations run short")
	return true

func _nation_research():
	var s = _game()
	for f in s.factions:
		var need = {"empire":true,"kingdom":false,"duchy":false}.get(f.tier,false)
		_check(f.tech.known.has("volley_fire") == need,"only empires start with volley fire " + f.id)
		for id in f.tech.known: _check(C.TECH_DEFS[id].requires.all(func(n): return f.tech.known.has(n)),"start techs are coherent " + id)
	var fields = func(st):
		for l in st.legions:
			var f = C.lookup(st.factions,l.ownerId)
			if f.is_empty(): continue
			for k in l.units:
				if int(l.units[k]) > 0 and not Tech.npc_can_field(f,k): return "%s %s" % [f.id,k]
		return ""
	_check(fields.call(s) == "","opening armies obey tech and race: " + fields.call(s))
	_check(s.legions.any(func(l): return C.lookup(s.factions,l.ownerId).get("tier","") == "empire" and int(l.units.volley_infantry) > 0),"empires field volley infantry at start")
	var start = {}
	for f in s.factions: start[f.id] = f.tech.known.size()
	for _i in 72: s = _quiet_month(s)
	_check(fields.call(s) == "","armies still obey tech after six years: " + fields.call(s))
	for f in s.factions:
		if not f.alive or not start.has(f.id): continue
		_check(f.tech.known.size() > start[f.id],"nation advances " + f.id)
		_check(f.tech.known.all(func(id): return Tech.applies(id,f.race)) and f.tech.known.has("academia"),"nation tech is sensible " + f.id)
	var veterans = s.legions.filter(func(l): return C.lookup(s.factions,l.ownerId).get("tier","") == "empire")
	_check(veterans.is_empty() or veterans.any(func(l): return int(l.units.volley_infantry) > int(l.units.light_infantry)),"empires modernize")
	# 首都失守降低虚拟研究院等级
	var emp = s.factions.filter(func(f): return f.alive and f.tier in ["empire","kingdom"])[0]
	var level = Tech.npc_institute(s,emp)
	C.lookup(s.hexes,emp.capitalHexId).occupierId = "player"
	_check(Tech.npc_institute(s,emp) == level-1,"losing the capital slows research")
	# 学术交流：学会学术圈后，友好国家已掌握的科技更便宜
	var x = _game()
	var friends = x.factions.filter(func(f): return f.tech.known.has("coal_mining"))
	_check(friends.size() >= 2,"enough learned nations")
	for f in friends: f.hasTradePact = true
	_check(Tech.exchange_pct(x,"coal_mining") == 0,"no exchange before academia")
	x.tech.known.append_array(["household_registry","academia"])
	_check(Tech.exchange_pct(x,"coal_mining") == mini(30,friends.size()*10) and Tech.exchange_pct(x,"steam_power") == 0,"exchange discount")
	x.tech.current = "coal_mining"
	x.tech.progress = {"coal_mining":Tech.cost(x,"coal_mining")-1}
	Tech.step_month(x)
	_check(x.tech.known.has("coal_mining"),"discounted cost completes research")
	return true

func _calendar():
	var games = {}
	for race in C.RACE_MODIFIERS:
		games[race] = _game(race)
		_check(games[race].population.civilians==(40 if race=="giant" else 120),race)
	var s = games.human
	_check(s.version==T.SAVE_VERSION and s.resources.ironOre==C.STARTING_RESOURCES.ironOre and s.wars.is_empty() and s.claims.is_empty() and s.turn==1 and s.year==1952 and s.month==3 and s.stage=="manor_lord" and not s.has("ap"),"start")
	_check(s.districts.size()==2 and s.districts[0].buildings.map(func(b): return b.type)==["manor_hall","housing"],"manor")
	_check(s.districts[1].buildings[0].type=="farm" and s.previewLedger.populationGrowth==7,"village")
	_check(s.population.military==40 and s.legions[0].units.archer==10 and s.legions[0].units.light_infantry==30,"guard")
	_check(s.rngState>0 and s.tavernCandidates.size()==3,"LCG")
	_check(games.undead.previewLedger.consumption.food==0 and games.undead.legions[0].upkeepGold<s.legions[0].upkeepGold,"undead")
	_check(games.elf.legions[0].attack>s.legions[0].attack and games.giant.legions[0].defense>s.legions[0].defense,"race stats")
	s.resources.tools = 0
	for i in 12:
		var season = ["winter","winter","spring","spring","spring","summer","summer","summer","autumn","autumn","autumn","winter"][s.month-1]
		_check(s.season==season and s.legions[0].mobility==(2 if season=="winter" else 3),season)
		_check(s.legions[0].upkeepFood==ceili(8*C.SEASON_EFFECTS[season].supplyCostMult*C.UPKEEP_SUPPLY_DOMESTIC_MULT-1e-9),"upkeep")
		var preview = E.compute_preview_ledger(s)
		_check(preview.income.food==roundi(64*C.SEASON_EFFECTS[season].foodMult),"harvest")
		s.pendingEvent = null
		s.legions[0].movesLeft = 0
		s = _month(s)
		_check(s.legions.all(func(l): return l.movesLeft==l.mobility),"reset")
		var entry = s.chronicles[0]
		_check(entry.month==preview.month and entry.ledger.net==preview.net and entry.body.length()>20,"chronicle")
	return s.turn==13 and s.year==1953 and s.month==3 and s.chronicles.size()==12

func _district_projects():
	var s = _build(_rich(),"city_wall")
	var farm = {"type":"BUILD_BUILDING","districtId":"manor","buildingType":"farm"}
	var upgrade = {"type":"UPGRADE_BUILDING","districtId":"manor","buildingId":"housing"}
	var expand = {"type":"EXPAND_BUILDING_SLOTS","districtId":"manor"}
	_check(T.CONSTRUCTION_COST.size() == C.BUILDING_DEFS.size() and C.BUILDING_DEFS.keys().all(func(k): return T.construction_cost(k) in [2,3,4,6,8]),"每种建筑有明确的建造力成本")
	_check(T.construction_cost("barracks",2) == 3 and T.construction_cost("institute",3) == 8,"建造力按目标等级向上取整")
	for i in C.STAGE_ORDER.size():
		var rank = C.STAGE_ORDER[i]
		var rate = [6,9,12,16,20][i]
		_check(T.construction_power({"stage":rank}) == {"current":rate,"monthly":rate,"cap":2*rate},"旧档按爵位补足一个月 " + rank)
	var prev = P.preview_building(s,"manor","farm")
	_check(s.constructionPower == 2 and prev.powerCost == 2 and prev.powerAfter == 0,"城墙加农场耗尽首月建造力")
	var cross = _run(s, farm.merged({"districtId":"village"}, true))
	_fail(cross,upgrade)
	s = _run(s, farm)
	_check(s.constructionPower == 0 and s.districts[0].buildings.size() == 4,"同区同月并行开工")
	_fail(s, farm)
	_fail(s, upgrade)
	var rushed = s.duplicate(true)
	T._rush_buildings_by_one_month(rushed)
	T._rush_buildings_by_one_month(rushed)
	_fail(T.deserialize_game_state(T.serialize_game_state(rushed)), upgrade)
	var removed = _run(s, {"type":"DEMOLISH_BUILDING","districtId":"manor","buildingId":s.districts[0].buildings[2].id})
	_fail(removed, farm)
	var old = s.duplicate(true)
	old.erase("constructionPower")
	old.districts[0].startedTurn = old.turn
	old = T.deserialize_game_state(T.serialize_game_state(old))
	_check(old.constructionPower == 6 and not old.districts[0].has("startedTurn"),"旧施工名额迁移")
	_check(_run(old,upgrade).constructionPower == 4,"旧档并行施工")
	for invalid in [-1,13,"6"]:
		_check(T.deserialize_game_state(T.serialize_game_state(s.merged({"constructionPower":invalid},true))) == null,"拒绝无效建造力")
	s = _quiet_month(s)
	s.pendingEvent = null
	_check(s.constructionPower == 6 and _run(s,upgrade).districts[0].buildings[1].level == 2,"跨月恢复且可在施工中升级其他建筑")
	C.lookup(s.hexes,_start_id(s)).occupierId = "green"
	_fail(s,upgrade)
	_fail(s,farm)
	C.lookup(s.hexes,_start_id(s)).occupierId = null
	s = _quiet_month(_quiet_month(s))
	_check(s.constructionPower == 12,"最多积存两个月")
	s = _rich()
	for kind in ["farm","quarry","housing","market"]: _active(s,kind)
	_fail(s, expand)
	s.stage = "king"
	s.constructionPower = 16
	C.lookup(s.hexes,s.districts[0].hexId).control = 100
	s.districts[1].maxBuildings = 8
	s = _run(s,expand)
	_check(s.constructionPower == 8,"第七槽消耗 8 点")
	_fail(s,expand)
	s = _run(s,upgrade)
	_check(s.constructionPower == 6,"扩建期间可以升级")
	_fail(s,upgrade)
	var saved = T.deserialize_game_state(T.serialize_game_state(s))
	_check(T.expansion_quota(saved) == {"used":2,"pending":1,"limit":3},"扩建额度预占与读档")
	for i in 3:
		saved.pendingEvent = null
		saved = _month(saved)
	saved.pendingEvent = null
	_check(saved.districts[0].maxBuildings == 7,"第七槽竣工")
	_active(saved,"lumber_camp")
	_fail(saved,expand)
	saved.stage = "emperor"
	saved.empire.established = true
	var before = saved.constructionPower
	saved = _run(saved,expand)
	_check(saved.constructionPower == before - 12,"第八槽消耗 12 点")
	for i in 5: T._rush_buildings_by_one_month(saved)
	_check(saved.districts[0].maxBuildings == 8 and T.expansion_quota(saved).used == 4,"称帝沿用额度")
	_fail(saved,expand)
	saved.districts[0].maxBuildings = 9
	_check(T.deserialize_game_state(T.serialize_game_state(saved)) == null,"拒绝第九槽")

func _economy():
	_district_projects()
	var s = _rich()
	for kind in ["forge","housing","workshop","barracks"]:
		s = _month(_build(s,kind))
		s.pendingEvent = null
	_fail(s,{"type":"BUILD_BUILDING","districtId":"manor","buildingType":"farm"})
	_fail(s,{"type":"DEMOLISH_BUILDING","districtId":"manor","buildingId":"manor_hall"})
	var old = s.resources
	s = _run(s,{"type":"DEMOLISH_BUILDING","districtId":"manor","buildingId":s.districts[0].buildings[2].id})
	_check(s.resources==E.add_resources(old.duplicate(),{"wood":6,"stone":8,"metal":3}),"refund")
	s = _build(s,"farm")
	s = _game()
	for i in 4: s = _run(s,{"type":"RECRUIT_UNITS","legionId":"private","unitType":"light_infantry","count":5})
	for i in 4: s = _move(s,s.districts[(i+1)%2].hexId)
	_check(s.turn==1 and s.legions[0].size==60 and int(s.legions[0].movesLeft)==0 and int(s.legions[0].domesticMovesLeft)==0,"no AP")
	_fail(s,{"type":"MOVE_OR_ATTACK_LEGION","legionId":"private","targetHexId":_start_id(s)})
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
	s.stage = "regional_lord"
	# 模拟 0.7 的并行在建档案，保留所有待竣工建筑。
	for kind in ["forge","workshop","alchemy_lab","market"]:
		_active(s,kind)
		s.districts[0].buildings[-1].monthsLeft = 1
		s.districts[0].buildings[-1].activeLevel = 0
	s = T.deserialize_game_state(T.serialize_game_state(s))
	_check(_run(s,upgrade).districts[0].buildings[1].level == 2,"旧档多个工程不阻止升级")
	s = _month(s)
	var costs = s.previewLedger.consumption
	_check(costs.wood==5 and costs.metal==8 and costs.magicMaterials==2 and costs.herbs==4 and not costs.has("gems"),"inputs")
	s.pendingEvent = null
	s = _month(s)
	# 工坊 +5，锻造厂与炼金室各耗 1 工具维护
	_check(s.resources.tools==4+5-2*C.INDUSTRY_TOOL_UPKEEP and s.legions[0].morale==84,"alchemy")
	s.resources.tools = 2
	s.resources.metal = 5
	var scarce = E.compute_preview_ledger(s)
	_check(scarce.income.food<s.previewLedger.income.food and scarce.income.weapons==6 and scarce.income.tools==0,"scarcity")
	_check(scarce.consumption.metal==5 and "工坊" in str(scarce.alerts),"batch")
	# 产业链：冶炼厂以铁矿石与木材炼金属并耗工具维护，缺矿、缺工具、缺人手均停工
	s = _game()
	_active(s,"smelter")
	var chain = E.compute_preview_ledger(s)
	_check(chain.consumption.ironOre==10 and chain.consumption.tools==C.INDUSTRY_TOOL_UPKEEP and chain.income.metal==5,"smelter")
	var no_ore = s.duplicate(true)
	no_ore.resources.ironOre = 0
	chain = E.compute_preview_ledger(no_ore)
	_check(chain.income.metal==0 and "冶炼厂原料不足" in str(chain.alerts),"smelter needs ore")
	var no_tools = s.duplicate(true)
	no_tools.resources.tools = 0
	chain = E.compute_preview_ledger(no_tools)
	_check(chain.income.metal==0 and "缺少工具" in str(chain.alerts),"smelter needs tools")
	var no_hands = s.duplicate(true)
	no_hands.population.civilians = C.INDUSTRY_WORKERS_PER_LEVEL-1
	chain = E.compute_preview_ledger(no_hands)
	_check(chain.income.metal==0 and "人手不足" in str(chain.alerts),"smelter needs workers")
	_check(_production_plans(), "production plans")
	# 炼金室后移至地方领主，魔能精炼坊可在庄园领主直接修建（无前置）
	_fail(_game(),{"type":"BUILD_BUILDING","districtId":"manor","buildingType":"alchemy_lab"})
	s = _game()
	s.resources.manaCrystal = 12
	s = _build(s,"mana_refinery")
	s.districts[0].buildings[-1].activeLevel = 1
	chain = E.compute_preview_ledger(s)
	_check(chain.consumption.manaCrystal==6 and chain.income.magicMaterials==3,"mana refinery")
	_active(s,"market")
	_check(E.get_market_trade_access(s,"ironOre","buy").ok and not E.get_market_trade_access(s,"manaCrystal","buy").ok,"raw ore market tier")
	_active(s,"stock_exchange")
	_check(E.get_market_trade_access(s,"manaCrystal","buy").ok,"manaCrystal opens at stock exchange lv1")
	s = _rich()
	s.stage = "regional_lord"
	s = _build(s,"alchemy_lab")
	_check(s.districts[0].buildings.any(func(b): return b.type == "alchemy_lab"),"alchemy_lab builds at regional_lord")
	s = _game()
	_active(s,"market")
	_active(s,"stock_exchange")
	var buy = {"type":"MARKET_TRADE","resource":"metal","mode":"buy","amount":3}
	_fail(_game(),buy)
	var mkt_only = _game()
	_active(mkt_only,"market")
	_fail(mkt_only,buy)
	s = _run(s,buy)
	_check(s.resources.gold==245 and s.resources.metal==35,"buy")
	s = _run(s,buy.merged({"mode":"sell"},true))
	for n in [-2,0,1.2,INF,99999]: _fail(s,buy.merged({"amount":n},true))
	# 动态物价：连续抛售贬值、买涨卖跌无套利、月度回归均衡、金币收支明细与通商递减
	var mkt_s = _rich()
	_fail(mkt_s,{"type":"MARKET_TRADE","resource":"food","mode":"sell","amount":50})
	_active(mkt_s,"market")
	mkt_s.resources.food = 1000
	var sell1_prev = mkt_s.resources.gold
	mkt_s = _run(mkt_s,{"type":"MARKET_TRADE","resource":"food","mode":"sell","amount":50})
	var sell1_gain = mkt_s.resources.gold - sell1_prev
	var idx_after_sell1 = int(mkt_s.market.food)
	var sell2_prev = mkt_s.resources.gold
	mkt_s = _run(mkt_s,{"type":"MARKET_TRADE","resource":"food","mode":"sell","amount":50})
	var sell2_gain = mkt_s.resources.gold - sell2_prev
	_check(idx_after_sell1 < 100 and int(mkt_s.market.food) < idx_after_sell1 and sell2_gain < sell1_gain,"repeated selling depresses price")
	for _i in 6: mkt_s = _run(mkt_s,{"type":"MARKET_TRADE","resource":"food","mode":"sell","amount":50})
	_check(int(mkt_s.market.food) >= C.MARKET_MIN_INDEX,"market index floor")
	var arb_s = _rich()
	_active(arb_s,"market")
	var arb_gold0 = arb_s.resources.gold
	arb_s = _run(arb_s,{"type":"MARKET_TRADE","resource":"wood","mode":"buy","amount":50})
	arb_s = _run(arb_s,{"type":"MARKET_TRADE","resource":"wood","mode":"sell","amount":50})
	_check(arb_s.resources.gold < arb_gold0,"no buy-sell arbitrage")
	# 分级开市：魔材须交易所 3 级；购入魔材另需持证建筑并受月度限额
	var tier_s = _rich()
	_active(tier_s,"market")
	_active(tier_s,"stock_exchange")
	var magic_buy = {"type":"MARKET_TRADE","resource":"magicMaterials","mode":"buy","amount":5}
	_fail(tier_s,{"type":"MARKET_TRADE","resource":"gems","mode":"sell","amount":10})
	tier_s.districts[0].buildings[-1].activeLevel = 3
	_fail(tier_s,{"type":"MARKET_TRADE","resource":"gems","mode":"sell","amount":10})
	tier_s = _run(tier_s,{"type":"MARKET_TRADE","resource":"magicMaterials","mode":"sell","amount":10})
	_fail(tier_s,magic_buy)
	_active(tier_s,"arcane_spire")
	_fail(tier_s,magic_buy.merged({"amount":6},true))
	tier_s = _run(tier_s,magic_buy)
	_check(int(tier_s.magicPurchasedThisMonth) == 5 and E.get_magic_buy_quota_left(tier_s) == 0,"magic buy quota consumed")
	_fail(tier_s,magic_buy.merged({"amount":1},true))
	tier_s.pendingEvent = null
	tier_s = _month(tier_s)
	_check(int(tier_s.magicPurchasedThisMonth) == 0 and E.get_magic_buy_quota_left(tier_s) == 5,"magic buy quota resets monthly")
	var before_rev = int(mkt_s.market.food)
	mkt_s.pendingEvent = null
	mkt_s = _month(mkt_s)
	_check(int(mkt_s.market.food) > before_rev,"market reverts toward equilibrium monthly")
	_check(E.get_market_equilibrium(mkt_s.merged({"season":"winter"},true),"food") > E.get_market_equilibrium(mkt_s.merged({"season":"autumn"},true),"food"),"winter food eq > autumn")
	var gb = mkt_s.previewLedger.goldBreakdown
	var gb_inc_sum = int(gb.income.territory) + int(gb.income.buildings) + int(gb.income.industry) + int(gb.income.tradePacts) + int(gb.income.tribute)
	var gb_exp_sum = int(gb.expenses.buildings) + int(gb.expenses.officers) + int(gb.expenses.army) + int(gb.expenses.admin) + int(gb.expenses.interest)
	_check(gb_inc_sum == int(mkt_s.previewLedger.income.gold) and gb_exp_sum == int(mkt_s.previewLedger.consumption.gold),"goldBreakdown sums match ledger")
	var tp_s = _rich()
	for i in 5:
		tp_s.factions[i].hasTradePact = true
	var tp_det = E.compute_trade_pact_details(tp_s)
	_check(tp_det.count == 5 and int(tp_det.items[4].gold) < int(tp_det.items[0].gold) and is_equal_approx(E.get_market_depth_factor(tp_s), 0.60),"trade pact diminishing returns & depth")
	# 黑铁交易所、行为驱动股市、季末分红与税政/战争税/臣民态度
	var ex_s = _rich()
	ex_s.stage = "regional_lord"
	_fail(ex_s,{"type":"TRADE_STOCK","stockId":"iron_arms","mode":"buy","shares":10})
	_active(ex_s,"market")
	_active(ex_s,"stock_exchange")
	_check("老实赚钱，很枯燥吧。" in WorldLore.BUILDING_LORE.stock_exchange,"stock exchange lore text")
	var ex_g0 = ex_s.resources.gold
	ex_s = _run(ex_s,{"type":"TRADE_STOCK","stockId":"iron_arms","mode":"buy","shares":20})
	ex_s = _run(ex_s,{"type":"TRADE_STOCK","stockId":"iron_arms","mode":"sell","shares":20})
	_check(ex_s.resources.gold < ex_g0,"stock roundtrip fee prevents arbitrage")
	ex_s = _run(ex_s,{"type":"TRADE_STOCK","stockId":"iron_arms","mode":"buy","shares":20})
	var arms_before = int(ex_s.stocks.iron_arms.price)
	var trade_before = int(ex_s.stocks.maritime_trade.price)
	C.lookup(ex_s.factions, "fritz").discovered = true
	var arms_target := _adj_neutral(ex_s, _start_id(ex_s))
	arms_target.ownerId = "fritz"
	ex_s.claims.append({"factionId":"fritz","kind":"conquest","hexIds":[arms_target.id],"monthsLeft":0})
	ex_s = _run(ex_s,{"type":"PRESS_CLAIM","factionId":"fritz"})
	ex_s.pendingEvent = null
	ex_s = _month(ex_s)
	_check(int(ex_s.stocks.iron_arms.price) > arms_before and int(ex_s.stocks.maritime_trade.price) < trade_before,"war boosts arms & hurts maritime stock")
	_check(int(ex_s.stocks.iron_arms.history.back()) == arms_before and int(ex_s.stocks.maritime_trade.history.back()) == trade_before,"stock history records month close")
	var hist_s = _rich()
	for _m in range(C.STOCK_HISTORY_MONTHS + 2):
		hist_s.pendingEvent = null
		hist_s = _month(hist_s)
	_check(hist_s.stocks.iron_arms.history.size() == C.STOCK_HISTORY_MONTHS,"stock history capped")
	var calm_moving := true
	for sid in C.STOCK_ORDER:
		var distinct := {}
		for v in hist_s.stocks[sid].history: distinct[int(v)] = true
		if distinct.size() < 3: calm_moving = false
	_check(calm_moving,"peacetime sector cycles keep every stock moving")
	# 玩家公司：创办、私营利润、上市募资、回购退市
	var co_s = _rich()
	_fail(co_s,{"type":"FOUND_COMPANY","sector":"grain"})
	_active(co_s,"stock_exchange")
	_fail(co_s,{"type":"FOUND_COMPANY","sector":"bogus"})
	var co_g0 = int(co_s.resources.gold)
	var pre_led = E.compute_preview_ledger(co_s)
	var co_cost = E.company_found_cost(co_s, "grain")
	_check(co_cost == C.COMPANY_FOUND_COST + C.COMPANY_FOUND_COST_PER_LEVEL * E.company_sector_levels(co_s, "grain") and co_cost > C.COMPANY_FOUND_COST,"found cost scales with sector buildings")
	co_s = _run(co_s,{"type":"FOUND_COMPANY","sector":"grain","name":"丰禾商号"})
	_fail(co_s,{"type":"FOUND_COMPANY","sector":"grain"})
	_fail(co_s,{"type":"FOUND_COMPANY","sector":"trade"})
	var cap_s = co_s.duplicate(true)
	cap_s.stage = "emperor"
	cap_s = _run(cap_s,{"type":"FOUND_COMPANY","sector":"trade"})
	cap_s = _run(cap_s,{"type":"FOUND_COMPANY","sector":"mining"})
	_fail(cap_s,{"type":"FOUND_COMPANY","sector":"arms"})
	var co = co_s.companies[0]
	var co_fin = E.company_finance(co_s, co)
	_check(int(co_s.resources.gold) == co_g0 - co_cost and int(co.capital) == co_cost and co.name == "丰禾商号" and not co.listed and int(co_fin.fundedLevels) > 0,"found company")
	var co_led = E.compute_preview_ledger(co_s)
	_check(int(co_fin.tax) == roundi(float(maxi(0, int(co_fin.profit))) * C.COMPANY_TAX_PCT / 100.0) and int(co_fin.netProfit) == int(co_fin.profit) - int(co_fin.tax),"corporate tax on positive profit")
	_check(int(co_led.goldBreakdown.income.companies) == maxi(0, int(co_fin.netProfit)) + int(co_fin.tax),"private company pays tax + full net profit, losses stay inside company")
	_check(int(co_fin.transferUpkeep) > 0 and int(pre_led.goldBreakdown.expenses.buildings) - int(co_led.goldBreakdown.expenses.buildings) == int(co_fin.transferUpkeep),"company takes over sector upkeep instead of double counting")
	_check(int(co_fin.rampPct) < 100 and int(E.company_finance(co_s, co, {}, true).premium) > int(co_fin.premium),"new company ramps up commercial revenue")
	var bk_s = co_s.duplicate(true)
	bk_s.companies[0].capital = 1
	bk_s.stocks.grain_guild.price = int(C.STOCK_DEFS.grain_guild.minPrice)
	bk_s.pendingEvent = null
	bk_s = _month(bk_s)
	_check(bk_s.companies.is_empty() and int(bk_s.exchange.creditBanUntil) > int(bk_s.turn),"loss-making company goes bankrupt when net assets run out, exchange credit banned")
	_fail(bk_s,{"type":"FOUND_COMPANY","sector":"grain"})
	_fail(co_s,{"type":"EXPAND_COMPANY","companyId":co.id})
	co_s.companies[0].fundedLevels = int(co_s.companies[0].fundedLevels) - 1
	var exp_g0 = int(co_s.resources.gold)
	co_s = _run(co_s,{"type":"EXPAND_COMPANY","companyId":co.id})
	co = co_s.companies[0]
	_check(int(co_s.resources.gold) == exp_g0 - C.COMPANY_FOUND_COST_PER_LEVEL and int(co.capital) == co_cost + C.COMPANY_FOUND_COST_PER_LEVEL and int(co.fundedLevels) == E.company_sector_levels(co_s, "grain"),"capital increase merges new sector levels")
	co_s.companies[0].capital = co_cost
	co = co_s.companies[0]
	_check(int(co.price) == co_cost,"new company valued at paid-in capital only")
	_fail(co_s,{"type":"IPO_COMPANY","companyId":co.id,"pct":25})
	co_s.companies[0].foundedTurn = int(co_s.turn) - C.COMPANY_IPO_MIN_MONTHS
	co = co_s.companies[0]
	_check(E.company_fair_price(co_s, co) == co_cost + int(E.company_finance(co_s, co).netProfit) * C.COMPANY_PE_RAMP_PER_MONTH * C.COMPANY_IPO_MIN_MONTHS,"company valuation grows with operating months")
	var pay_s = co_s.duplicate(true)
	_fail(pay_s,{"type":"SET_COMPANY_PAYOUT","companyId":co.id,"pct":33})
	pay_s = _run(pay_s,{"type":"SET_COMPANY_PAYOUT","companyId":co.id,"pct":0})
	var pay_fin = E.company_finance(pay_s, pay_s.companies[0])
	_check(int(pay_fin.netProfit) > 0 and int(E.compute_preview_ledger(pay_s).goldBreakdown.income.companies) == int(pay_fin.tax),"zero payout keeps only corporate tax in treasury")
	var pay_cap0 = int(pay_s.companies[0].capital)
	pay_s.pendingEvent = null
	pay_s = _month(pay_s)
	_check(int(pay_s.companies[0].capital) > pay_cap0,"retained earnings grow net assets")
	co.price = E.company_fair_price(co_s, co)
	_fail(co_s,{"type":"IPO_COMPANY","companyId":co.id,"pct":60})
	_fail(co_s,{"type":"TRADE_COMPANY","companyId":co.id,"mode":"sell","pct":5})
	var ipo_g0 = int(co_s.resources.gold)
	co_s = _run(co_s,{"type":"IPO_COMPANY","companyId":co.id,"pct":25})
	co = co_s.companies[0]
	_check(co.listed and int(co.publicPct) == 25 and int(co_s.resources.gold) > ipo_g0,"IPO raises gold")
	var lst_fin = E.company_finance(co_s, co)
	_check(int(E.compute_preview_ledger(co_s).goldBreakdown.income.companies) == roundi(float(int(lst_fin.netProfit)) * 0.75) + int(lst_fin.tax),"listed company shares net profit with public")
	_fail(co_s,{"type":"TRADE_COMPANY","companyId":co.id,"mode":"sell","pct":30})
	co_s.pendingEvent = null
	co_s.month = 6
	co_s.season = "summer"
	co_s.companies[0].reportedProfit = 0
	co_s.companies[0].foreignHolders = {"fritz": 10}
	_at_war(co_s,"fritz")
	co_s = _month(co_s)
	var co_notes: Array = co_s.chronicles[0].ledger.actionsTaken
	_check(co_s.companies[0].history.size() == 1,"company price history recorded")
	_check(co_notes.any(func(n): return "季报超预期" in str(n)) and co_s.companies[0].has("reportedProfit") and int(co_s.companies[0].quarterProfit) == 0,"quarterly report beats expectation")
	_check(not co_s.companies[0].foreignHolders.has("fritz") and co_notes.any(func(n): return "撤资" in str(n)),"foreign holder dumps shares at war")
	co_s.companies[0].foreignHolders = {str(co_s.factions[1].id): 10}
	co_s = _run(co_s,{"type":"TRADE_COMPANY","companyId":co.id,"mode":"buyback","pct":25})
	_check(not co_s.companies[0].listed and int(co_s.companies[0].publicPct) == 0 and co_s.companies[0].foreignHolders.is_empty(),"full buyback delists company and clears foreign stakes")
	# 股市深化：市场情绪、条件委托、融资强平、内幕交易成交记录
	var sm_s = _rich()
	_active(sm_s,"market")
	_active(sm_s,"stock_exchange")
	sm_s = _run(sm_s,{"type":"TRADE_STOCK","stockId":"grain_guild","mode":"buy","shares":40})
	_check(int(sm_s.exchange.monthTrades.grain_guild) == 40,"manual trade recorded for insider review")
	var gp = int(sm_s.stocks.grain_guild.price)
	_fail(sm_s,{"type":"SET_STOCK_ORDER","stockId":"grain_guild","takeProfit":gp,"stopLoss":0,"dca":0})
	sm_s = _run(sm_s,{"type":"SET_STOCK_ORDER","stockId":"grain_guild","takeProfit":0,"stopLoss":gp - 1,"dca":0})
	sm_s = _run(sm_s,{"type":"SET_STOCK_ORDER","stockId":"iron_mining","takeProfit":0,"stopLoss":0,"dca":5})
	sm_s.exchange.orders.grain_guild.stopLoss = int(C.STOCK_DEFS.grain_guild.maxPrice)
	var room = E.margin_capacity(sm_s)
	_fail(sm_s,{"type":"MARGIN_LOAN","mode":"borrow","amount":room + 1})
	var mg0 = int(sm_s.resources.gold)
	sm_s = _run(sm_s,{"type":"MARGIN_LOAN","mode":"borrow","amount":room})
	_check(int(sm_s.resources.gold) == mg0 + room and int(sm_s.previewLedger.goldBreakdown.expenses.interest) == E.margin_interest(sm_s),"margin loan adds gold and monthly interest")
	sm_s = _run(sm_s,{"type":"MARGIN_LOAN","mode":"repay","amount":room})
	_check(int(sm_s.exchange.marginDebt) == 0,"margin repaid")
	sm_s = _run(sm_s,{"type":"TRADE_STOCK","stockId":"maritime_trade","mode":"buy","shares":60})
	sm_s.exchange.marginDebt = E.stock_holdings_value(sm_s)
	var debt0 = int(sm_s.exchange.marginDebt)
	sm_s.pendingEvent = null
	sm_s = _month(sm_s)
	var sentv = int(sm_s.exchange.sentiment)
	_check(sentv >= -100 and sentv <= 100,"market sentiment tracked")
	_check(int(sm_s.stocks.grain_guild.shares) == 0 and not sm_s.exchange.orders.has("grain_guild"),"stop-loss order sells holding at month end")
	_check((sm_s.chronicles[0].ledger.actionsTaken as Array).any(func(x): return "定投买入" in str(x)) and sm_s.exchange.orders.has("iron_mining"),"monthly DCA order buys shares and stays active")
	_check(int(sm_s.exchange.marginDebt) < debt0 and int(sm_s.stocks.maritime_trade.shares) < 60,"margin call force-liquidates holdings")
	_check(int(sm_s.exchange.lastMonthTrades.grain_guild) == 40 and sm_s.exchange.monthTrades.is_empty(),"insider review window rolls monthly")
	ex_s.month = 6
	ex_s.season = "summer"
	ex_s.stocks.iron_arms.dividendEligible = true
	var div_ledger = E.compute_preview_ledger(ex_s)
	_check(int(div_ledger.goldBreakdown.income.dividends) > 0,"quarter-end dividend paid")
	var div_gb = div_ledger.goldBreakdown
	_check(int(div_gb.income.territory) + int(div_gb.income.buildings) + int(div_gb.income.industry) + int(div_gb.income.tradePacts) + int(div_gb.income.tribute) + int(div_gb.income.warTax) + int(div_gb.income.dividends) == int(div_ledger.income.gold),"goldBreakdown with warTax & dividends matches income")
	var tax_s = _rich()
	_fail(tax_s,{"type":"SET_TAX_POLICY","level":"normal","warTax":true})
	var norm_l = E.compute_preview_ledger(tax_s)
	tax_s = _run(tax_s,{"type":"SET_TAX_POLICY","level":"extortion","warTax":false})
	_check(int(tax_s.previewLedger.income.gold) > int(norm_l.income.gold) and int(tax_s.previewLedger.orderDelta) < int(norm_l.orderDelta),"extortion tax raises gold & hurts order")
	tax_s.factions[3].discovered = true
	_at_war(tax_s,"fritz")
	tax_s = _run(tax_s,{"type":"SET_TAX_POLICY","level":"normal","warTax":true})
	_check(bool(tax_s.previewLedger.goldBreakdown.warTaxActive) and int(tax_s.previewLedger.goldBreakdown.income.warTax) > 0 and int(tax_s.previewLedger.goldBreakdown.expenses.army) < int(norm_l.goldBreakdown.expenses.army),"war tax adds revenue & cuts army gold upkeep")
	tax_s = _run(tax_s,{"type":"PEACE_DEAL","mode":"white_peace","factionId":"fritz"})
	tax_s.pendingEvent = null
	tax_s = _month(tax_s)
	_check(not bool(tax_s.taxPolicy.warTax),"war tax auto-clears after peace")
	tax_s.population.order = 20
	var reb_l = E.compute_preview_ledger(tax_s)
	_check(str(reb_l.goldBreakdown.attitudeId) == "rebellious" and int(reb_l.goldBreakdown.taxEffPct) == 70,"low order triggers rebellious attitude & tax penalty")
	return s.resources.metal==32 and s.resources.gold==256

func _world():
	# 1. 四档世界规模（小/中/大/超大）与势力数量、连通性、跨海航线
	var expected_sizes := {"small": [547, 6], "medium": [1027, 8], "large": [1657, 10], "huge": [2269, 12]}
	for ws in C.WORLD_SIZE_ORDER:
		var wg = _game("human", 42, ws)
		var exp_arr: Array = expected_sizes[ws]
		_check(wg.worldSize == ws and wg.hexes.size() == int(exp_arr[0]), ws + " hex count")
		_check(wg.factions.size() == int(exp_arr[1]), ws + " faction count")
		var w_land: Array = wg.hexes.filter(func(h): return h.terrain != "ocean")
		var w_main: Array = w_land.filter(func(h): return h.zone != "islands")
		var w_queue := [_start_id(wg)]
		var wi := 0
		while wi < w_queue.size():
			var wh = H.find_hex(w_main, w_queue[wi])
			for id in H.get_neighbor_ids(wh.q, wh.r):
				if id not in w_queue and H.find_hex(w_main, id): w_queue.append(id)
			wi += 1
		_check(w_queue.size() == w_main.size(), ws + " connected mainland")
		var coast_v := _find_coastal_near(wg, _start_id(wg), C.lookup(wg.factions, "isles").capitalHexId)
		_check(w_land.any(func(h): return h.zone == "islands") and not coast_v.is_empty(), ws + " islands & sea route")

	# 2. 真随机性与确定性：同种子一致，不同种子地形/出生点/势力布局不同
	var s = _game()
	var s_same = _game()
	var s_diff = _game("human", 1337)
	_check(_start_id(s) == _start_id(s_same) and s.factions == s_same.factions, "same seed deterministic")
	_check(_start_id(s) != _start_id(s_diff) or s.factions[0].capitalHexId != s_diff.factions[0].capitalHexId, "different seed varies map & factions")

	# 3. 玩家周边保底一产分散（互不相邻，间距 >= 2）
	var start_h = H.find_hex(s.hexes, _start_id(s))
	var guar_types := ["farmland", "forest_grove", "stone_quarry", "iron_mine", "mana_crystal"]
	var guar_hexes: Array = []
	for gt in guar_types:
		var gh := _find_node_near(s, gt, _start_id(s))
		_check(not gh.is_empty() and H.hex_distance(gh, start_h) <= 6, "guaranteed " + gt + " near player")
		guar_hexes.append(gh)
	for gi in range(guar_hexes.size()):
		for gj in range(gi + 1, guar_hexes.size()):
			_check(H.hex_distance(guar_hexes[gi], guar_hexes[gj]) >= 2, "primary nodes separated (dist >= 2)")

	var land = s.hexes.filter(func(h): return h.terrain!="ocean")
	var blanks = land.filter(func(h): return h.nodeType=="none")
	_check(blanks.size()*100 >= land.size()*45 and blanks.size()*100 <= land.size()*72,"blank wilds ratio")
	var near = land.filter(func(h): return H.hex_distance(h,start_h)==1)
	_check(near.size()==6 and near.all(func(h): return h.explored) and near.filter(func(h): return not h.ownerId).size()==5,"vision")
	_check(s.factions.size()==10 and land.any(func(h): return not h.explored),"fog")

	var iron_h := _find_node_near(s, "iron_mine", _start_id(s))
	if H.hex_distance(iron_h, start_h) > 1:
		# 确保测试用例可将相邻无主铁矿用于哨站/建区验证
		var nb_n := _adj_neutral(s, _start_id(s))
		nb_n.nodeType = "iron_mine"
		nb_n.terrain = "mountain"
		nb_n.garrisonPower = 18
		iron_h = nb_n
	var iron_id := str(iron_h.id)
	var expand = {"type":"EXPAND_DISTRICT","hexId":iron_id}
	_fail(s,expand)
	_fail(s,{"type":"MOVE_OR_ATTACK_LEGION","legionId":"private","targetHexId":s.factions[0].capitalHexId})
	var outpost = {"type":"BUILD_OUTPOST","hexId":iron_id}
	_fail(s,outpost)
	s = _move(s,iron_id)
	var mine_h = H.find_hex(s.hexes,iron_id)
	_check(mine_h.ownerId == null and int(mine_h.garrisonPower) == 0,"clearing a neutral hex keeps it unowned")
	var inf0 = int(s.influence)
	s = _run(s,outpost)
	_check(int(s.influence) == inf0 - int(TR.outpost_cost(_game(),"player").influence) and H.find_hex(s.hexes,iron_id).outpost.ownerId == "player","outpost costs influence")
	_fail(s,outpost)
	_fail(s,expand)
	s = _month(s)
	s.pendingEvent = null
	mine_h = H.find_hex(s.hexes,iron_id)
	_check(mine_h.ownerId == "player" and mine_h.get("outpost") == null and int(mine_h.control) == C.CONTROL_START_OUTPOST + C.CONTROL_RISE_PER_MONTH,"outpost completes with low control")
	_fail(s,expand)
	mine_h.control = 100
	_check(E.compute_preview_ledger(s).income.ironOre>=16 and E.compute_preview_ledger(s).income.metal==0,"mine yields raw ore")
	s = _run(s,expand)
	_fail(s,expand)
	s = _month(s)
	s.pendingEvent = null

	var second_nb := _adj_neutral(s, _start_id(s))
	second_nb.garrisonPower = 0
	if H.hex_distance(H.find_hex(s.hexes, iron_id), second_nb) > 1:
		s = _move(s, _start_id(s))
	s = _move(s, str(second_nb.id))
	_fail(s,{"type":"EXPAND_DISTRICT","hexId":str(second_nb.id)})

	var blank_adj = _game()
	var blank_nb := _adj_neutral(blank_adj, _start_id(blank_adj))
	blank_nb.nodeType = "none"
	blank_nb.garrisonPower = 0
	blank_adj = _move(blank_adj, str(blank_nb.id))
	_fail(blank_adj,{"type":"EXPAND_DISTRICT","hexId":str(blank_nb.id)})

	var ruin_s = _game()
	var ruin_nb := _adj_neutral(ruin_s, _start_id(ruin_s))
	ruin_nb.nodeType = "ancient_ruin"
	ruin_nb.garrisonPower = 0
	ruin_s = _move(ruin_s, str(ruin_nb.id))
	_check(ruin_s.resources.relics==1,"ruin")

	var prog_s = _run(_game(),{"type":"RECRUIT_UNITS","unitType":"light_infantry","count":30,"legionId":"private"})
	var prog_nbs := _adj_lands(prog_s, _start_id(prog_s)).filter(func(h): return h.ownerId == null)
	var p1: Dictionary = prog_nbs[0]
	# Hex map shape changes seed 42 geography; choose an adjacent pair rather than relying on row order.
	var p2: Dictionary = prog_nbs.filter(func(h): return H.hex_distance(p1, h) == 1)[0]
	p1.nodeType = "stone_quarry"
	p1.garrisonPower = 0
	p2.nodeType = "iron_mine"
	p2.garrisonPower = 0
	prog_s = _run(_move(prog_s, str(p1.id)),{"type":"BUILD_OUTPOST","hexId":str(p1.id)})
	prog_s = _month(prog_s)
	prog_s.pendingEvent = null
	prog_s = _run(_move(prog_s, str(p2.id)),{"type":"BUILD_OUTPOST","hexId":str(p2.id)})
	for _i in 5:
		prog_s = _month(prog_s)
		prog_s.pendingEvent = null
	prog_s = _run(prog_s,{"type":"EXPAND_DISTRICT","hexId":str(p1.id)})
	prog_s = _run(prog_s,{"type":"ADVANCE_STAGE"})
	_check(prog_s.stage=="regional_lord","natural progression")

	var w_s = _game()
	w_s.factions[3].discovered = true
	s = w_s.duplicate(true)
	_at_war(s,"fritz")
	var npc = s.duplicate(true)
	F.step_factions_month(npc,func(): return 0.3)
	_check(C.lookup(npc.legions,"fritz","ownerId").hexId!=s.factions[3].capitalHexId and s.factions[3].powerRating==50,"war")
	_check(npc.factions.any(func(f): return "遣使" in f.lastMoveNote) and npc.factions.any(func(f): return f.powerRating>50),"NPC")
	s = _run(s,{"type":"PEACE_DEAL","mode":"white_peace","factionId":"fritz"})
	_check(not C.lookup(s.factions,"fritz").atWarWithPlayer and s.wars.is_empty(),"white peace ends war")
	var before = s.legions.map(func(l): return l.hexId)
	s = _month(s)
	_check(s.legions.map(func(l): return l.hexId)!=before and s.lastWorldMoves.size() in [2,3,4,5,6],"NPC moves")
	_check(s.chronicles[0].ledger.worldChanges==s.lastWorldMoves,"world news")
	for l in s.legions:
		var lh = H.find_hex(s.hexes,l.hexId)
		_check(l.size==M.size_of(l.units) and (lh.ownerId==l.ownerId or lh.ownerId==null or lh.get("occupierId")==l.ownerId),l.id)
	return s.resources.values().all(func(n): return n is int and n>=0)

func _fight(s,a,b,power,wall=0,morale=80):
	var l = M.new_legion("test","test","player",_start_id(s),{a:40})
	l.morale = morale
	return M.resolve_combat(M.recalculate_legion(l,s),{"units":{b:40},"power":power},"plains",wall,func(): return 0.5)

# 步炮协同：掩护、加权伤亡与会战组织度
func _gun_screening(s):
	_check(M.gun_screen({"heavy_infantry":30}) == 1.0 and M.gun_screen({"artillery":10}) == 0.0,"screen needs guns and foot")
	_check(is_equal_approx(M.gun_screen({"artillery":20,"spearman":20}),0.5) and M.gun_screen({"artillery":20,"archer":80}) == 0.0,"only line troops screen guns")
	var bare = M.gun_screen_summary({"artillery":20})
	_check(is_equal_approx(bare.attackMult,0.6) and is_equal_approx(bare.defenseMult,0.6),"unscreened guns fight at 60%")
	var full = M.gun_screen_summary({"artillery":20,"heavy_infantry":40})
	_check(full.attackMult == 1.0 and full.defenseMult == 1.0,"two screens per gun restore full power")
	# 总伤亡不变，任何比例下都不会超过实有人数
	for units in [{"artillery":33,"heavy_infantry":67},{"light_infantry":7,"archer":90,"artillery":3},{"golem":1,"mage":2,"artillery":1},{"light_infantry":40}]:
		for step in 21:
			var rate = step / 20.0
			var lost = M.combat_losses(units,rate)
			_check(M.size_of(lost) == roundi(M.size_of(units)*rate) and units.keys().all(func(k): return lost[k] >= 0 and lost[k] <= units[k]),"weighted losses %s at %s" % [units,rate])
	var mixed_loss = M.combat_losses({"artillery":30,"heavy_infantry":70},0.3)
	_check(mixed_loss.heavy_infantry / 70.0 > 2.0 * mixed_loss.artillery / 30.0,"screen absorbs casualties for guns")
	_check(M.battle_org_loss({"cavalry":100},{"cavalry":0}) == 10 and M.battle_org_loss({"cavalry":100},{"cavalry":60}) == 25,"organization loss range")
	_check(M.battle_org_loss({"spearman":50,"cavalry":50},{"cavalry":60}) == 15,"foot troops steady the ranks")
	# 相近花费下，步炮混编攻守都胜过纯炮兵
	var guns = M.recalculate_legion(M.new_legion("guns","炮兵","player",_start_id(s),{"artillery":50}),s)
	var combined = M.recalculate_legion(M.new_legion("mixed","步炮","player",_start_id(s),{"heavy_infantry":67,"artillery":33}),s)
	var mid = func(): return 0.5
	var push = M.resolve_combat(combined,guns,"plains",0.0,mid)
	_check(push.won and push.defenderScreenPct == -40 and push.attackerScreenPct == 0,"combined arms beats massed guns on attack")
	_check(not M.resolve_combat(guns,combined,"plains",0.0,mid).won,"combined arms holds against massed guns")
	_check(push.defenderOrgLoss > push.attackerOrgLoss and push.attackerOrgLoss > 0,"loser is more disorganized")
	var worn = combined.duplicate(true)
	M.apply_losses(worn,push.attackerLosses,push.attackerMoraleDelta,push.attackerOrgLoss)
	_check(worn.organization == 100-push.attackerOrgLoss,"battle lowers organization")
	worn.organization = 3
	M.apply_losses(worn,C.empty_units(),0,25)
	_check(worn.organization == 0,"organization never goes negative")
	var lines = "\n".join(L.modifier_lines({"modifiers":[{"key":"attackerScreen","value":-40},{"key":"defenderScreen","value":-12}]}))
	_check("攻方火炮缺少步兵掩护" in lines and "守方火炮缺少步兵掩护" in lines and "-40%" in lines,"screen wording")
	_check(not "组织度" in L.engagement_power_line({"won":true}) and "攻方 -9、守方 -25" in L.engagement_power_line({"won":true,"attackerOrgLoss":9,"defenderOrgLoss":25}),"organization wording keeps old reports")

func _military():
	var s = _game()
	_fail(s,{"type":"RECRUIT_UNITS","unitType":"special","count":1,"legionId":"private"})
	_fail(s,{"type":"BUILD_BUILDING","buildingType":"council_hall","districtId":"manor"})
	var s_sid := _start_id(s)
	_fail(s,{"type":"MOVE_OR_ATTACK_LEGION","legionId":s.legions[1].id,"targetHexId":s_sid})
	var create = {"type":"CREATE_LEGION","name":"近卫","hexId":s_sid,"isImperial":true}
	_fail(s,create)
	s = _empire()
	s.population.civilians = 400 # 扩充兵种后，全兵种征募测试需要相应的动员上限
	for kind in ["barracks","archery_range","stable","arcane_spire","griffin_aerie","workshop","tavern","academy","machine_works","rune_works","forge","steelworks"]: _active(s,kind)
	s = _run(s,create)
	var id = s.legions.back().id
	for k in C.UNIT_TYPES:
		s = _run(s,{"type":"RECRUIT_UNITS","legionId":id,"unitType":k,"count":5})
		_check(not C.UNIT_DEFS[k].counters.is_empty() and not C.UNIT_DEFS[k].counteredBy.is_empty(),k+" symmetric non-empty")
		for target in C.UNIT_DEFS[k].counters: _check(k in C.UNIT_DEFS[target].counteredBy,k)
		for foe in C.UNIT_DEFS[k].counteredBy: _check(k in C.UNIT_DEFS[foe].counters,k)
	var army = s.legions.back()
	_check(army.size==5*C.UNIT_TYPES.size() and army.mobility==1 and army.morale==80 and army.organization==100 and not army.forcedMarch and min(army.attack,army.defense,army.upkeepGold,army.upkeepFood,army.upkeepMagic)>0,"imperial")
	_check(M.recalculate_legion(army,s.merged({"season":"winter"},true)).mobility==1,"winter speed")
	var person = s.tavernCandidates[0].id
	s = _run(s,{"type":"HIRE_CHARACTER","characterId":person})
	s = _run(s,{"type":"ASSIGN_COMMANDER","characterId":person,"legionId":id})
	_check(s.legions.back().attack>army.attack,"command")
	_fail(s,{"type":"ASSIGN_GOVERNOR","districtId":"manor","characterId":person})
	s = _run(s,{"type":"DISBAND_UNITS","legionId":id,"unitType":"special","count":5})
	_check(s.population.military==40+5*C.UNIT_TYPES.size()-5,"disband")
	var win = _fight(s,"spearman","cavalry",200)
	_check(win.won and win.attackerMoraleDelta>0 and M.size_of(win.attackerLosses)>0,"counter")
	_check(not _fight(s,"spearman","light_infantry",200).won and not _fight(s,"spearman","cavalry",200,80).won,"wall")
	_check(not _fight(s,"spearman","cavalry",200,0,5).won and _fight(s,"mage","heavy_armor",400).won,"morale")
	# 兵种互克与地形克制
	_check("spearman" in C.UNIT_DEFS.special.counteredBy and "archer" in C.UNIT_DEFS.special.counteredBy,"special has counters")
	_check(M.terrain_unit_summary({"cavalry":50},"plains").pct == 25,"cavalry strong on plains")
	for bad_t in ["forest","hills","mountain","swamp","desert","tundra"]:
		_check(M.terrain_unit_summary({"cavalry":50},bad_t).pct < 0,"cavalry penalized on "+bad_t)
	_check(M._pursuit({"cavalry":50},4,"plains") > 0.0 and M._pursuit({"cavalry":50},4,"mountain") == 0.0 and M._pursuit({"cavalry":50},4,"swamp") == 0.0,"terrain pursuit")
	# 混编协同与防白嫖校验
	_check(M.combined_arms_summary({"light_infantry":50}).pct == 0,"single unit no synergy")
	_check(M.combined_arms_summary({"light_infantry":95,"archer":5}).pct == 0,"<10% filler no synergy")
	_check(M.combined_arms_summary({"light_infantry":40,"archer":20}).pct == 5,"2-unit synergy")
	_check(M.combined_arms_summary({"light_infantry":20,"archer":20,"spearman":20}).pct == 10,"3-unit synergy")
	_gun_screening(s)
	# 种族地形长短板
	_check(M.race_terrain_mult("elf","forest") > 1.0 and M.race_terrain_mult("elf","plains") < 1.0,"elf terrain trait")
	_check(M.race_terrain_mult("giant","mountain") > 1.0 and M.race_terrain_mult("giant","swamp") < 1.0,"giant terrain trait")
	_check(M.race_terrain_mult("undead","swamp") > 1.0 and M.race_terrain_mult("undead","desert") < 1.0,"undead terrain trait")
	# 急行军机制：+2 机动、按种族扣组织度、不可重复、低组织度拒绝、遇伏/遇袭惩罚与月末恢复
	var fm_s = _game("human")
	var fm_before_moves = int(fm_s.legions[0].movesLeft)
	fm_s = _run(fm_s,{"type":"FORCED_MARCH","legionId":"private"})
	_check(fm_s.legions[0].forcedMarch and fm_s.legions[0].movesLeft == fm_before_moves + 2 and fm_s.legions[0].organization == 75,"forced march stats")
	_fail(fm_s,{"type":"FORCED_MARCH","legionId":"private"})
	var fm_low = fm_s.duplicate(true)
	fm_low.legions[0].organization = 10
	fm_low.legions[0].forcedMarch = false
	_fail(fm_low,{"type":"FORCED_MARCH","legionId":"private"})
	var fm_amb = M.resolve_combat(fm_s.legions[0],{"units":{"light_infantry":30},"ambush":true},"forest",0.0,func(): return 0.5)
	_check(int(fm_amb.ambushPenaltyPct) == 30,"forced march ambush penalty 30%")
	var fm_def = M.resolve_combat(M.recalculate_legion(M.new_legion("att","att","green",_start_id(fm_s),{"light_infantry":40}),fm_s),fm_s.legions[0],"plains",0.0,func(): return 0.5)
	_check(bool(fm_def.defenderForcedMarch),"forced march defender penalty flag")
	fm_s.pendingEvent = null
	fm_s = _month(fm_s)
	_check(not fm_s.legions[0].forcedMarch and fm_s.legions[0].organization == 75,"forced march resets next month without same-month recovery")
	fm_s.pendingEvent = null
	fm_s = _month(fm_s)
	_check(fm_s.legions[0].organization == 100,"organization recovers on rest month")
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
			if h.terrain!="ocean" and not h.ownerId and C.NODE_YIELDS[h.nodeType].canExpandDistrict:
				h.ownerId = "player"
				owned.append(h)
		for h in owned:
			if s.districts.size()>=target[1]: break
			if not h.districtId and C.NODE_YIELDS[h.nodeType].canExpandDistrict: s = _run(s,{"type":"EXPAND_DISTRICT","hexId":h.id})
		s.reputation = target[3]
		s.legions[0].units.light_infantry = mini(target[2],400)-10
		if i==1: _active(s,"council_hall")
		if i==2: _active(s,"royal_palace")
		if i==3:
			_active(s,"market")
			# 原先靠出售宝石达标，现由二级市场征收商业税。
			s = _run(s,{"type":"UPGRADE_BUILDING","districtId":"manor","buildingId":"test-market"})
			s = _run(s,{"type":"CREATE_LEGION","name":"北军","hexId":_start_id(s)})
			s.legions.back().units.light_infantry = 150
			_check("盟友" in T.dispatch_action(s,advance).error,"ally required")
			s.factions[1].discovered = true
			s.factions[1].contacted = true
			for j in 3:
				s = _dip(s,"improve")
				s.pendingEvent = null
				s = _month(s)
			var tp_before = int(s.previewLedger.goldBreakdown.income.tradePacts)
			s = _dip(s,"trade")
			s.pendingEvent = null
			s = _month(s)
			_check(int(s.previewLedger.goldBreakdown.income.tradePacts) > tp_before,"trade pact")
			s = _dip(s,"alliance")
			s.pendingEvent = null
			s = _month(s)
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
	_check(s.empire.established and s.empire.empireName=="黑铁帝国" and s.empire.establishedYear==1952 and s.empire.establishedMonth==8,"empire")
	_check(T.can_advance_stage(s).nextStage==null and s.districts[0].kind=="capital","capital")
	s.constructionPower = 7
	_fail(s,{"type":"BUILD_PRIVY_COUNCIL"})
	s.constructionPower = 16
	s = _run(s,{"type":"BUILD_PRIVY_COUNCIL"})
	_check(s.constructionPower == 8,"枢密院快捷入口也扣建造力")
	_fail(s,{"type":"BUILD_PRIVY_COUNCIL"})
	for i in 3:
		s.pendingEvent = null
		s = _month(s)
	return s.empire.hasPrivyCouncil and s.turn==9 and not s.ending

func _decree(s,kind):
	return _run(s,{"type":"SET_IMPERIAL_DECREE","decree":kind})

func _governance():
	var asked = _game()
	asked["npcOffers"] = [{"factionId":"green","kind":"trade","expires":9}]
	for faction in asked.factions: faction.discovered = true
	asked = _run(asked,{"type":"RESPOND_OFFER","factionId":"green","accept":true})
	_check(C.lookup(asked.factions,"green").hasTradePact,"accepted offer signs the pact")
	var s = _empire()
	var c = s.tavernCandidates.pop_front()
	s.roster.append(c)
	var governor = {"type":"ASSIGN_GOVERNOR","districtId":"manor","characterId":c.id,"policy":"tax_focus"}
	_active(s,"forge")
	_active(s,"arcane_spire")
	H.find_hex(s.hexes,_village_id(s)).nodeType = "mana_crystal"
	var base = E.compute_preview_ledger(s).income
	s = _run(s,governor)
	_check(s.previewLedger.income.gold>base.gold and s.empire.governors[0].autonomy>0,"tax")
	s = _run(s,governor.merged({"policy":"frontier_defense"},true))
	_check(E.calculate_district_bonuses(s).defenseByHex[_start_id(s)]>25,"defense")
	_check(_decree(s,"pax_cultivation").previewLedger.income.food>base.food,"pax")
	var iron = _decree(s,"iron_mobilization")
	_check(iron.previewLedger.income.weapons>base.weapons and iron.legions[0].attack>s.legions[0].attack,"iron")
	_check(_decree(s,"mercantile_charter").previewLedger.income.gold>base.gold,"charter")
	var arc = _decree(s,"arcane_inquisition").previewLedger.income
	_check(arc.magicMaterials+arc.manaCrystal>base.magicMaterials+base.manaCrystal,"arcane")
	s.legions[0].isImperial = true
	s.legions[0].units.light_infantry = 180
	s.factions[1].discovered = true
	s.factions[1].contacted = true
	s.factions[1].opinion = C.VASSAL_DEMAND_OPINION - 1
	_fail(s,{"type":"DIPLOMACY_ACTION","kind":"demand_vassal","factionId":"kyria"})
	s.factions[1].opinion = C.VASSAL_DEMAND_OPINION
	s = _dip(s,"demand_vassal")
	s.pendingEvent = null
	s = _month(s)
	_check(s.factions[1].isVassalOfPlayer and int(s.factions[1].tributeGold) == C.VASSAL_START_TRIBUTE,"peaceful vassalage")
	var tribute = s.previewLedger.income.gold
	s = _decree(s,"vassal_levy")
	_check(s.previewLedger.income.gold==tribute+roundi(C.VASSAL_START_TRIBUTE*0.4),"tribute")
	var loy0 = int(s.factions[1].vassalLoyalty)
	s.pendingEvent = null
	s = _month(s)
	# 征调法令 -2，宗主兵力强盛 +1、好感高 +1
	_check(s.factions[1].vassalLoyalty==loy0,"loyalty")
	var integrate = {"type":"VASSAL_ACTION","factionId":"kyria","mode":"integrate"}
	_fail(s,integrate)
	s = _run(s,integrate.merged({"mode":"levy_troops"},true))
	_check(s.population.military==210,"levy")
	for i in 3: s = _run(s,integrate.merged({"mode":"pacify"},true))
	var duke_s = s.duplicate(true)
	duke_s.stage = "duke"
	_fail(duke_s,integrate)
	s = _run(s,integrate)
	_check(not s.factions[1].alive and not C.lookup(s.hexes,"kyria","ownerId"),"integration")
	s = _empire()
	s.roster.append(s.tavernCandidates.pop_front())
	s = _run(s,governor)
	var sid_g := _start_id(s)
	var vil_g = H.find_hex(s.hexes, _village_id(s))
	var frontier := _adj_neutral(s, sid_g)
	for nb in _adj_lands(s, sid_g):
		if nb.ownerId == null and H.hex_distance(nb, vil_g) > 1:
			frontier = nb
			break
	frontier.ownerId = "green"
	s.legions = s.legions.filter(func(l): return l.ownerId != "green" or l.id == "army-green")
	var ag = C.lookup(s.legions, "army-green")
	ag.hexId = frontier.id
	ag.units.heavy_armor = 350
	_at_war(s,"green")
	s = _month(s)
	var manor = H.find_hex(s.hexes,sid_g)
	_check(manor.ownerId=="player" and manor.occupierId=="green" and "占领星河" in str(s.lastWorldMoves),"invasion")
	_check(s.districts.any(func(d): return d.hexId==sid_g) and W.score_for(s,W.player_war_with(s,"green"),"green") >= C.WAR_SCORE_CAPITAL and not s.ending,"occupation keeps districts until peace")
	_check(TR.control_output_mult(manor) == 0.0,"occupied land stops producing")
	return T.deserialize_game_state(T.serialize_game_state(s))==s

func _events():
	var s = _game("human",12) # 32x36 扩图后该种子前 10 个月抽到黄昏修道院

	for i in 10:
		if s.pendingEvent: break
		s = _month(s)
	var event = s.pendingEvent
	_check(event != null and event.choices.size() > 0,"seeded event")
	_fail(s,{"type":"END_MONTH"})
	_fail(s,{"type":"RESOLVE_EVENT","choiceId":"missing"})
	for k in s.resources: s.resources[k] = 10000
	for c in event.choices:
		if not c.get("requiresMinArmySize"):
			s = _run(s,{"type":"RESOLVE_EVENT","choiceId":c.id})
			_check(event.id in s.seenEventIds and c.outcome.summaryText in str(_month(s).chronicles[0].ledger.eventSummaries),"event log")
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
		["小凛", "egg_xiaolin_snow_shrine", "recruit_xiaolin_free", "egg_char_xiaolin"],
		["魔导并行智库", "egg_four_spirits_council", "recruit_four_spirits_free", "egg_char_four_spirits"],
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
	var xl_only_s = base_s.duplicate(true)
	xl_only_s.roster = [C.lookup(egg_pool_state.roster, "egg_char_xiaolin").duplicate(true)]
	xl_only_s.season = "winter"
	var xl_base_w = base_s.duplicate(true)
	xl_base_w.season = "winter"
	var xl_base_ledger = E.compute_preview_ledger(xl_base_w)
	var xl_ledger = E.compute_preview_ledger(xl_only_s)
	_check(xl_ledger.income.herbs > xl_base_ledger.income.herbs and xl_ledger.orderDelta == xl_base_ledger.orderDelta + 2, "xiaolin herbs +20% and winter order +2")
	var fs_s = base_s.duplicate(true)
	fs_s.roster = [C.lookup(egg_pool_state.roster, "egg_char_four_spirits").duplicate(true)]
	_check(Tech.points(fs_s, "household_registry").total > Tech.points(base_s, "household_registry").total, "four spirits research +15%")
	_check(E.get_market_depth_factor(fs_s) < E.get_market_depth_factor(base_s), "four spirits market impact -15%")
	_check(buff_ledger.income.gold > base_ledger.income.gold, "aleketr trade pact +25%")
	_check(buff_ledger.populationGrowth > base_ledger.populationGrowth and buff_ledger.orderDelta == base_ledger.orderDelta + 2, "apxia growth & order")
	# 验证御桑天陌上工期 -1 月、阿普希娅士气 +3、Aleketr 外交赠礼 +8 与法师攻+20%/魔耗-30%、suethekitten 冬季机动+1与3格视野、小凛伤员加速恢复
	var op_s = _rich()
	op_s.roster = egg_pool_state.roster.duplicate(true)
	op_s.season = "winter"
	op_s.month = 1
	C.lookup(op_s.roster, "egg_char_aleketr")["injuredMonthsLeft"] = 3
	op_s = _run(op_s, {"type":"BUILD_BUILDING","districtId":"manor","buildingType":"city_wall"}) # 默认 2 月，御桑加速后下月竣工
	var prev_morale = op_s.legions[0].morale
	op_s.pendingEvent = null
	op_s = _month(op_s)
	_check(op_s.districts[0].buildings.back().activeLevel == 1, "yusang build speed -1")
	_check(op_s.legions[0].morale == mini(100, prev_morale + 3), "apxia monthly morale +3")
	_check(int(C.lookup(op_s.roster, "egg_char_aleketr").injuredMonthsLeft) == 1, "xiaolin extra monthly injury recovery")
	C.lookup(op_s.roster, "egg_char_aleketr")["injuredMonthsLeft"] = 0
	var before_op = op_s.factions[0].opinion
	op_s.factions[0].discovered = true
	op_s.factions[0].contacted = true
	op_s = _run(op_s, {"type":"DIPLOMACY_ACTION","kind":"improve","factionId":"green"})
	op_s.pendingEvent = null
	op_s = _month(op_s)
	_check(op_s.factions[0].opinion >= before_op + 15 + 10 + 8, "aleketr diplomacy +8")
	var op_sid := _start_id(op_s)
	var op_nb := str(_adj_neutral(op_s, op_sid).id)
	var m_leg = M.new_legion("m-test","法军","player",op_sid,{"mage":100})
	var m_base = M.recalculate_legion(m_leg, op_s)
	m_leg.commanderId = "egg_char_aleketr"
	var m_ale = M.recalculate_legion(m_leg, op_s)
	_check(m_ale.attack > m_base.attack and m_ale.upkeepMagic < m_base.upkeepMagic, "aleketr mage buff & magic cost -30%")
	var s_leg = M.new_legion("s-test","狐哨","player",op_sid,{"light_infantry":10})
	s_leg.commanderId = "egg_char_suethekitten"
	var s_sue = M.recalculate_legion(s_leg, op_s)
	s_sue.movesLeft = s_sue.mobility
	_check(s_sue.mobility == 4, "suethekitten winter ignore & +1 mobility")
	op_s.legions.append(s_sue)
	op_s = _run(op_s, {"type":"MOVE_OR_ATTACK_LEGION","legionId":"s-test","targetHexId":op_nb})
	var target_h = H.find_hex(op_s.hexes, op_nb)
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
		if f.tier in ["kingdom","empire"]: f.hasAlliance = true
	_check(_month(s).ending.type=="co_governance_victory","alliance")
	s = _game()
	for h in s.hexes:
		if h.ownerId=="player":
			h.ownerId = null
			h.districtId = null
	s.districts = []
	s.legions.pop_front()
	return _month(s).ending.type=="nameless_defeat"

func _at_war(s,fid,goal={"kind":"reparations","hexIds":[]}):
	C.lookup(s.factions,fid).discovered = true
	return W.start_war(s,"player",fid,goal,0)

func _war_hex(s,hex_id):
	var g = C.lookup(s.factions,"green")
	_at_war(s,g.id)
	g.discovered = true
	var h = H.find_hex(s.hexes,hex_id)
	h.ownerId = g.id
	h.garrisonPower = 0
	return h

func _place_legion(s,owner_id,hex_id,units,label=""):
	var l = C.lookup(s.legions,owner_id,"ownerId")
	if l.is_empty():
		l = M.new_legion("test-"+owner_id,label if label else owner_id+"军",owner_id,hex_id,units)
	else:
		l.hexId = hex_id
		l.units = C.empty_units().merged(units,true)
		if label: l.name = label
	l = M.recalculate_legion(l,s)
	l.movesLeft = l.mobility
	for i in range(s.legions.size()):
		if s.legions[i].id == l.id:
			s.legions[i] = l
			return l
	s.legions.append(l)
	return l

func _intel():
	# 1. 第二军团主动进攻：当月立即呈报、真实损失、定位战场而非撤退位置
	var s = _empire()
	var s_sid := _start_id(s)
	var t_id := str(_adj_neutral(s, s_sid).id)
	s = _run(s,{"type":"CREATE_LEGION","name":"第二军团","hexId":s_sid})
	var second = s.legions.back()
	second.units = C.empty_units()
	second.units.heavy_armor = 200
	second = M.recalculate_legion(second,s)
	second.movesLeft = second.mobility
	s.legions[s.legions.size()-1] = second
	var target = H.find_hex(s.hexes,t_id)
	var green = C.lookup(s.factions,"green")
	_at_war(s,"green")
	target.ownerId = green.id
	target.garrisonPower = 0
	var foe = M.recalculate_legion(M.new_legion("foe-green","绿林游骑",green.id,t_id,{"heavy_armor":80}),s)
	foe.movesLeft = foe.mobility
	s.legions.append(foe)
	var rng_before = int(s.rngState)
	var twin = s.duplicate(true)
	var result = T.dispatch_action(s,{"type":"MOVE_OR_ATTACK_LEGION","legionId":second.id,"targetHexId":t_id})
	_check(result.ok and result.state.battleReports.size()==1,"player attack recorded")
	var s2 = result.state
	var rec = s2.battleReports[0]
	_check(rec.year==1952 and rec.month==3 and rec.hexId==t_id and rec.hexName==target.name,"battle snapshot time/place")
	_check(rec.kind=="battle" and rec.playerInvolved and rec.attackerWon and rec.occupied,"battle outcome")
	_check(rec.attacker.legionName=="第二军团" and rec.attacker.startSize==200 and rec.attacker.isPlayer,"actual attacker snapshot")
	_check(rec.defenders.size()==1 and rec.defenders[0].legionName=="绿林游骑" and rec.defenders[0].startSize==80,"actual defender snapshot")
	var second_after = C.lookup(s2.legions,second.id)
	var second_left = int(second_after.get("size",0)) if not second_after.is_empty() else 0
	_check(rec.attacker.lossTotal==200-second_left and rec.attacker.lossTotal==M.size_of(rec.attacker.losses),"real attacker losses")
	var foe_after = C.lookup(s2.legions,"foe-green")
	_check(not foe_after.is_empty() and foe_after.hexId!=t_id and rec.hexId==t_id,"locate battlefield not retreat")
	_check(rec.defenders[0].lossTotal==80-int(foe_after.size) and rec.defenders[0].retreated and not rec.defenders[0].destroyed,"defender retreat losses")
	_check(rec.ownerBefore==green.id and rec.ownerAfter=="player" and rec.ownerBeforeName==green.name and rec.ownerAfterName==s2.manorName,"ownership change snapshot")
	var rs = rng_before
	for i in 2: rs = (1664525*rs+1013904223)&0xFFFFFFFF
	_check(int(s2.rngState)==rs,"recording consumes no extra rng")
	_check("第二军团" in L.summary_line(rec) and "进攻告捷" in L.summary_line(rec) and "占领" in L.summary_line(rec),"summary wording")
	_check("损失 %d 人"%rec.attacker.lossTotal in L.attacker_loss_line(rec) and rec.hexName in L.ownership_line(rec),"detail facts")
	var twin_result = T.dispatch_action(twin,{"type":"MOVE_OR_ATTACK_LEGION","legionId":second.id,"targetHexId":t_id})
	_check(twin_result.ok and twin_result.state.rngState==s2.rngState and twin_result.state.battleReports==s2.battleReports,"deterministic report")
	# 战时快照不随改名、改地名、覆灭或读档改变
	var old = rec.duplicate(true)
	var live = C.lookup(s2.legions,second.id)
	live.name = "改名军"
	H.find_hex(s2.hexes,t_id).name = "改名地"
	for i in range(s2.legions.size()-1,-1,-1):
		if s2.legions[i].ownerId==green.id: s2.legions.remove_at(i)
	var raw_old = T.serialize_game_state(s2)
	var loaded_old = T.deserialize_game_state(raw_old)
	_check(s2.battleReports[0]==old and loaded_old.battleReports[0]==old and T.serialize_game_state(loaded_old)==raw_old,"snapshot immutable")
	_check(T.deserialize_game_state(raw_old).battleReports.size()==1,"no duplicate on open")

	# 2. 无抵抗占领与本地守军
	var occ_game = _game()
	var occ_id := str(_adj_neutral(occ_game, _start_id(occ_game)).id)
	H.find_hex(occ_game.hexes,occ_id).garrisonPower = 0
	_check(_move(occ_game,occ_id).battleReports.is_empty(),"entering empty neutral land records nothing")
	_war_hex(occ_game,occ_id)
	var occ_state = _move(occ_game,occ_id)
	var occ = occ_state.battleReports[0]
	_check(occ.kind=="occupation" and occ.defenders.is_empty() and occ.engagements.is_empty() and occ.occupied,"unresisted occupation")
	_check(occ.attackerWon and occ.attacker.lossTotal==0 and occ.ownerBefore=="green" and occ.ownerAfter=="player","occupation facts")
	var occ_h = H.find_hex(occ_state.hexes,occ_id)
	_check(occ_h.ownerId == "green" and occ_h.occupierId == "player","occupation keeps ownership until peace")
	_check("无抵抗" in L.summary_line(occ) and str(L.outcome_badge(occ).text)=="占领" and "无守方" in str(L.defender_loss_lines(occ)),"occupation wording")
	var gs = _game()
	var gs_sid := _start_id(gs)
	var gt := _adj_neutral(gs, gs_sid)
	var gt_id := str(gt.id)
	gt.garrisonPower = 15
	_place_legion(gs,"player",gs_sid,{"light_infantry":80})
	var gs2 = _move(gs,gt_id)
	var grec = gs2.battleReports[0]
	_check(grec.kind=="battle" and grec.defenders.size()==1 and grec.defenders[0].type=="garrison","local garrison recorded")
	_check(grec.defenders[0].lossTotal==0 and grec.defenders[0].destroyed and grec.defenders[0].startSize==0,"garrison not counted as casualties")
	_check(grec.attackerWon and not grec.occupied and grec.ownerAfter == null and not grec.engagements.is_empty(),"garrison battle clears but does not claim")
	_check("肃清" in L.outcome_title(grec),"clearing wording")
	var garrison_mod = {}
	for m in grec.engagements[0].modifiers:
		if m.key=="garrison": garrison_mod = m
	_check(garrison_mod.get("value",0)==15,"garrison modifier snapshot")
	_check("不计入伤亡" in str(L.defender_loss_lines(grec)[0]) and "本地守军" in str(L.defender_loss_lines(grec)[0]),"garrison detail wording")

	# 3. NPC 月度来袭：守住与失守均记录，跨月保留，纯 NPC 不入军情
	var hs = _game()
	var hs_sid := _start_id(hs)
	var hs_vh = H.find_hex(hs.hexes, _village_id(hs))
	var hs_nb_h := _adj_neutral(hs, hs_sid)
	for nb in _adj_lands(hs, hs_sid):
		if nb.ownerId == null and H.hex_distance(nb, hs_vh) > 1:
			hs_nb_h = nb
			break
	var hs_nb := str(hs_nb_h.id)
	for f in hs.factions:
		if f.id!="green": f.alive = false
	_at_war(hs,"green")
	_place_legion(hs,"green",hs_nb,{"light_infantry":100})
	_place_legion(hs,"player",hs_sid,{"heavy_armor":200})
	hs.pendingEvent = null
	var hs2 = _month(hs)
	_check(hs2.month==4 and hs2.battleReports.size()==1,"held attack recorded once")
	var held = hs2.battleReports[0]
	_check(held.year==1952 and held.month==3 and held.hexId==hs_sid and held.kind=="battle","held report month/hex")
	_check(not held.attacker.isPlayer and held.attacker.ownerId=="green" and held.defenders[0].isPlayer and held.defenders[0].legionName=="庄园卫队","held participants")
	_check(not held.attackerWon and not held.occupied and held.ownerBefore=="player" and held.ownerAfter=="player","held owner unchanged")
	_check("防守成功" in L.summary_line(held) and "仍由我方控制" in L.summary_line(held),"held wording")
	var held_after = C.lookup(hs2.legions,held.attacker.legionId)
	var held_left = int(held_after.get("size",0)) if not held_after.is_empty() else 0
	_check(held.attacker.lossTotal==int(held.attacker.startSize)-held_left,"held loss math")

	var ls = _game()
	var ls_sid := _start_id(ls)
	var ls_vh = H.find_hex(ls.hexes, _village_id(ls))
	var ls_nb_h := _adj_neutral(ls, ls_sid)
	for nb in _adj_lands(ls, ls_sid):
		if nb.ownerId == null and H.hex_distance(nb, ls_vh) > 1:
			ls_nb_h = nb
			break
	var ls_nb := str(ls_nb_h.id)
	for f in ls.factions:
		if f.id!="green": f.alive = false
	_at_war(ls,"green")
	_place_legion(ls,"green",ls_nb,{"heavy_armor":350})
	_place_legion(ls,"player",ls_sid,{"light_infantry":15})
	ls.pendingEvent = null
	var ls2 = _month(ls)
	_check(ls2.month==4 and ls2.battleReports.size()==1,"lost attack recorded once")
	var lost = ls2.battleReports[0]
	_check(lost.month==3 and lost.hexId==ls_sid and lost.attackerWon and lost.occupied,"lost outcome")
	_check(lost.ownerBefore=="player" and lost.ownerAfter=="green" and lost.ownerBeforeName==ls.manorName and lost.ownerAfterName==C.lookup(ls.factions,"green").name,"lost ownership change")
	_check(lost.defenders[0].isPlayer and lost.defenders[0].type=="legion" and lost.defenders[0].legionName=="庄园卫队","lost defender snapshot")
	_check(H.find_hex(ls2.hexes,ls_sid).ownerId=="player" and H.find_hex(ls2.hexes,ls_sid).occupierId=="green" and lost.hexId==ls_sid,"lost hex occupied")
	_check("失守" in L.summary_line(lost) and "落入" in L.summary_line(lost),"lost wording")

	# 纯 NPC 交战只进世界动态，不进 battleReports
	var pure = _game()
	var pure_before = pure.battleReports.size()
	var npc_target := _adj_neutral(pure, _start_id(pure))
	npc_target.ownerId = pure.factions[1].id
	npc_target.garrisonPower = 5
	var npc_army = C.lookup(pure.legions,pure.factions[0].id,"ownerId")
	F.invade(pure,npc_army,npc_target,func(): return 0.5)
	_check(pure.battleReports.size()==pure_before,"pure NPC battle excluded")

	# 同月多场（玩家占领 + NPC 来袭）逐条保留
	var ms = _game()
	var ms_nbs := _adj_lands(ms, _start_id(ms)).filter(func(h): return h.ownerId == null)
	var ms_t := str(ms_nbs[0].id)
	var ms_atk := str(ms_nbs.filter(func(h): return H.hex_distance(h, ms_nbs[0]) > 1)[0].id)
	_war_hex(ms,ms_t)
	ms = _move(ms,ms_t)
	for f in ms.factions:
		if f.id!="green": f.alive = false
	_at_war(ms,"green")
	_place_legion(ms,"green",ms_atk,{"heavy_armor":350})
	# Guard both possible starting holdings; faction AI can pick either as the target on this terrain.
	for holding in ms.districts:
		ms.legions.append(M.recalculate_legion(M.new_legion("test-reserve-"+str(holding.id),"领地留守队","player",str(holding.hexId),{"light_infantry":8}),ms))
	ms.pendingEvent = null
	var ms2 = _month(ms)
	var march_reports = ms2.battleReports.filter(func(x): return int(x.year)==1952 and int(x.month)==3)
	_check(march_reports.size()==2 and ms2.month==4,"same month multiple kept")
	_check(march_reports.all(func(x): return bool(x.playerInvolved)) and march_reports[0].kind=="occupation" and march_reports[1].kind=="battle","mixed kind kept in order")

	# 4. 军团覆灭（攻方覆灭、守方覆灭）如实记录
	var astat = _empire()
	var ast_sid := _start_id(astat)
	var at := _adj_neutral(astat, ast_sid)
	var at_id := str(at.id)
	var green2 = C.lookup(astat.factions,"green")
	_at_war(astat,"green")
	at.ownerId = green2.id
	var strong = M.recalculate_legion(M.new_legion("foe-strong","铁壁重骑",green2.id,at_id,{"heavy_armor":500}),astat)
	strong.movesLeft = strong.mobility
	astat.legions.append(strong)
	_place_legion(astat,"player",ast_sid,{"light_infantry":10})
	var as2 = _run(astat,{"type":"MOVE_OR_ATTACK_LEGION","legionId":"private","targetHexId":at_id})
	var dead = as2.battleReports[0]
	_check(dead.attacker.legionName=="庄园卫队" and not dead.attacker.survived and not dead.attackerWon,"attacker destroyed recorded")
	_check(C.lookup(as2.legions,"private").is_empty() and dead.attacker.lossTotal==dead.attacker.startSize,"destroyed attacker removed")
	_check("全军覆没" in L.summary_line(dead) and "全军覆没" in L.attacker_loss_line(dead),"destroyed wording")

	var ds = _empire()
	var ds_sid := _start_id(ds)
	var dt := _adj_neutral(ds, ds_sid)
	var dt_id := str(dt.id)
	var green3 = C.lookup(ds.factions,"green")
	_at_war(ds,"green")
	for h in ds.hexes:
		if h.ownerId==green3.id: h.ownerId = null
	dt.ownerId = green3.id
	green3.capitalHexId = dt.id
	var tiny = M.recalculate_legion(M.new_legion("foe-tiny","残兵",green3.id,dt_id,{"light_infantry":6}),ds)
	tiny.movesLeft = tiny.mobility
	ds.legions.append(tiny)
	var ds_legion = _place_legion(ds,"player",ds_sid,{"heavy_armor":200})
	var ds2 = _run(ds,{"type":"MOVE_OR_ATTACK_LEGION","legionId":ds_legion.id,"targetHexId":dt_id})
	var killed = ds2.battleReports[0]
	_check(killed.attackerWon and killed.occupied and killed.defenders[0].legionName=="残兵","defender destroyed battle")
	_check(killed.defenders[0].destroyed and not killed.defenders[0].retreated and killed.defenders[0].lossTotal==6,"destroyed defender snapshot")
	_check(C.lookup(ds2.legions,"foe-tiny").is_empty() and "覆灭" in str(L.defender_loss_lines(killed)[0]),"defender destroyed wording")
	W.eliminate(ds2,C.lookup(ds2.factions,green3.id))
	_check(killed.ownerBeforeName==green3.name and ds2.battleReports[0].ownerBeforeName==green3.name and not C.lookup(ds2.factions,green3.id).alive,"record kept after faction eliminated")

	# 5. 战报历史存读一致
	var rt_raw = T.serialize_game_state(s2)
	var rt_loaded = T.deserialize_game_state(rt_raw)
	_check(rt_loaded==s2 and rt_loaded.battleReports==s2.battleReports and T.serialize_game_state(rt_loaded)==rt_raw,"save roundtrip history")

	# 6. 兵种克制、地形适应与骑兵追击写入战报快照（整数百分比，不消耗额外 rng，存读一致）
	var cs = _empire()
	var cs_sid := _start_id(cs)
	var ct := _adj_neutral(cs, cs_sid)
	var ct_id := str(ct.id)
	ct.terrain = "plains"
	var c_green = C.lookup(cs.factions,"green")
	_at_war(cs,"green")
	ct.ownerId = c_green.id
	ct.garrisonPower = 0
	var cav = M.recalculate_legion(M.new_legion("cav-test","奔袭铁骑","player",cs_sid,{"cavalry":120}),cs)
	cav.movesLeft = cav.mobility
	cs.legions.append(cav)
	var archers = M.recalculate_legion(M.new_legion("foe-arch","林间长弓",c_green.id,ct_id,{"archer":60}),cs)
	archers.movesLeft = archers.mobility
	cs.legions.append(archers)
	var c_rng_before = int(cs.rngState)
	var cs2 = _run(cs,{"type":"MOVE_OR_ATTACK_LEGION","legionId":"cav-test","targetHexId":ct_id})
	var c_rec = cs2.battleReports[0]
	var c_mods = c_rec.engagements[0].modifiers
	var has_counter = c_mods.any(func(m): return m.key == "attackerCounter" and m.value is int and m.value >= 1)
	var has_pursuit = c_mods.any(func(m): return m.key == "attackerPursuit" and m.value is int and m.value >= 1)
	var has_terrain_fit = c_mods.any(func(m): return m.key == "attackerTerrain" and m.value is int and m.value == 25)
	_check(has_counter and has_pursuit and has_terrain_fit,"counter, terrain fit and pursuit recorded in battle report")
	var c_rs = c_rng_before
	for i in 2: c_rs = (1664525*c_rs+1013904223)&0xFFFFFFFF
	_check(int(cs2.rngState)==c_rs,"counter modifiers consume no extra rng")
	var mod_text = "\n".join(L.modifier_lines(c_rec.engagements[0]))
	_check("攻方兵种克制" in mod_text and "骠骑兵克弓弩兵" in mod_text and "攻方追击" in mod_text and "攻方地形适应" in mod_text,"counter and terrain lore wording")
	_check("结算有效战力：" in L.engagement_power_line(c_rec.engagements[0]),"engagement power wording")
	var c_raw = T.serialize_game_state(cs2)
	var c_loaded = T.deserialize_game_state(c_raw)
	_check(c_loaded==cs2 and T.serialize_game_state(c_loaded)==c_raw,"counter battle report roundtrip")
	return true

func _previews():
	var s = _game()
	var prev_nb := str(_adj_neutral(s, _start_id(s)).id)
	H.find_hex(s.hexes, prev_nb).terrain = "plains"
	H.find_hex(s.hexes, prev_nb).garrisonPower = 18
	var before_json = T.serialize_game_state(s)
	var bp_farm = P.preview_building(s,"manor","farm","build")
	_check(bp_farm.netDelta.food > 0 and bp_farm.netDelta.gold < 0 and bp_farm.months == 1,"preview farm build")
	var bp_forge = P.preview_building(s,"manor","forge","build")
	_check(not bp_forge.risks.is_empty(),"preview forge scarcity risk")
	var bp_up = P.preview_building(s,"manor","housing","upgrade","housing")
	_check(bp_up.popGrowthDelta > 0 and bp_up.popCapDelta > 0,"preview housing upgrade")

	var rp_slow = P.preview_recruit(s,"private","heavy_armor",10)
	_check(rp_slow.mobilityDelta < 0 and rp_slow.risks.any(func(r): return "机动" in r),"preview slow unit mobility drop")
	var low_s = s.duplicate(true)
	low_s.resources.food = 0
	low_s.resources.gold = 0
	var rp_starve = P.preview_recruit(low_s,"private","heavy_armor",200)
	_check(rp_starve.risks.any(func(r): return "缺粮" in r or "亏空" in r or "负值" in r),"preview high recruit shortage risk")

	var cp_occ = P.preview_combat(s,"private",prev_nb)
	_check(cp_occ.kind in ["occupation","battle"] and not cp_occ.gains.is_empty(),"preview adjacent tile")
	var rem_base = P.collect_end_month_reminders(s)
	_check(rem_base.any(func(r): return r.id == "unregistered_heir") and rem_base.any(func(r): return r.id == "unused_mobility"),"end month reminders")
	_check(T.serialize_game_state(s)==before_json,"ActionPreview leaves state immutable")

	var war_s = s.duplicate(true)
	H.find_hex(war_s.hexes,prev_nb).ownerId = "green"
	var cp_war = P.preview_combat(war_s,"private",prev_nb)
	_check(cp_war.needsWarDeclaration and cp_war.risks.any(func(r): return "宣称" in r),"preview war declaration risk")
	var cav_mtn_s = _game()
	var cav_nb := str(_adj_neutral(cav_mtn_s, _start_id(cav_mtn_s)).id)
	cav_mtn_s.legions[0].units = C.empty_units().merged({"cavalry": 40}, true)
	cav_mtn_s.legions[0] = M.recalculate_legion(cav_mtn_s.legions[0], cav_mtn_s)
	H.find_hex(cav_mtn_s.hexes,cav_nb).terrain = "mountain"
	var cp_mtn = P.preview_combat(cav_mtn_s,"private",cav_nb)
	_check(cp_mtn.risks.any(func(r): return "受阻" in r) and cp_mtn.counterNotes.any(func(n): return "地形不利" in n),"preview cavalry mountain penalty")
	var fm_fog_s = _game()
	var fm_chain := _make_plain_chain(fm_fog_s, _start_id(fm_fog_s), 2)
	var fm_step := str(fm_chain[1])
	var fm_tgt := str(fm_chain[2])
	fm_fog_s.legions[0].forcedMarch = true
	fm_fog_s.legions[0].hexId = fm_step
	H.find_hex(fm_fog_s.hexes,fm_step).ownerId = "player"
	H.find_hex(fm_fog_s.hexes,fm_tgt).ownerId = "green"
	H.find_hex(fm_fog_s.hexes,fm_tgt).terrain = "forest"
	var cp_fm_fog = P.preview_combat(fm_fog_s,"private",fm_tgt)
	_check(cp_fm_fog.fogObscured and cp_fm_fog.risks.any(func(r): return "急行军" in r and "-30%" in r),"preview forced march fog ambush risk")
	return true

func _limits_fog_raids():
	# 1. 部队容量软上限、统率加成与硬上限校验
	var s = _rich()
	var fl0 = M.get_force_limit(s)
	_check(fl0.softCap == 80 and fl0.hardCap == 100 and fl0.overCount == 0,"initial force limit")
	var base_cap = M.get_legion_capacity(s.legions[0], s)
	var gen = Events.get_tavern_character_pool()[7] # 奥兰多 command=10
	s.roster.append(gen)
	s.legions[0].commanderId = gen.id
	var cmd_cap = M.get_legion_capacity(s.legions[0], s)
	_check(cmd_cap == base_cap + gen.command * 15,"commander increases legion capacity")
	# 超过软上限 80 -> 95 (在硬上限 100 内)，触发维护倍增与治安扣减
	s = _run(s,{"type":"RECRUIT_UNITS","legionId":"private","unitType":"light_infantry","count":55})
	var fl_over = M.get_force_limit(s)
	_check(fl_over.overCount == 15 and fl_over.upkeepMult > 1.0 and fl_over.orderPenalty > 0,"soft cap penalty")
	_check("软上限" in str(s.previewLedger.alerts),"soft cap alert in ledger")
	# 超过硬上限 100 被拒绝且不改状态
	_fail(s,{"type":"RECRUIT_UNITS","legionId":"private","unitType":"light_infantry","count":10})

	# 2. 三态战争迷雾与隐蔽地形侦察（step2 距主城府邸 2 格，不受府邸近距破雾影响）
	var fs = _game()
	var f_chain := _make_plain_chain(fs, _start_id(fs), 2)
	var step_hex = H.find_hex(fs.hexes, str(f_chain[1]))
	step_hex.ownerId = "player"
	step_hex.terrain = "plains"
	fs.legions[0].hexId = str(step_hex.id)
	var forest_hex = H.find_hex(fs.hexes, str(f_chain[2]))
	forest_hex.terrain = "forest"
	forest_hex.ownerId = null
	var v_plain = H.compute_player_vision(fs)
	_check(H.get_hex_visibility(forest_hex, v_plain) != "visible","forest conceals without scout")
	forest_hex.garrisonPower = 0
	var empty_reach := H.compute_reachable_hexes(fs, fs.legions[0])
	_check(empty_reach.move.has(forest_hex.id), "未侦察的森林可尝试进入")
	var hidden_foe := M.recalculate_legion(M.new_legion("hidden", "伏兵", "raiders", forest_hex.id, {"light_infantry":30}), fs)
	fs.legions.append(hidden_foe)
	for explored in [false, true]:
		forest_hex.explored = explored
		_check(H.compute_reachable_hexes(fs, fs.legions[0]) == empty_reach, "未探索与已探索迷雾的行动范围均不透露伏兵")
	fs.legions.pop_back()
	forest_hex.garrisonPower = 30
	_check(H.compute_reachable_hexes(fs, fs.legions[0]) == empty_reach, "不可见的守军不改变行军提示")
	# 编入 >= 30% 骑兵成为斥候军团即可破雾
	fs.legions[0].units.cavalry = 20
	fs.legions[0] = M.recalculate_legion(fs.legions[0], fs)
	var v_scout = H.compute_player_vision(fs)
	_check(H.get_hex_visibility(forest_hex, v_scout) == "visible","cavalry scout pierces forest")

	_check(H.compute_reachable_hexes(fs, fs.legions[0]).attack.has(forest_hex.id), "破雾后恢复守军攻击提示")
	forest_hex.garrisonPower = 0
	fs.legions.append(hidden_foe)
	_check(H.compute_reachable_hexes(fs, fs.legions[0]).attack.has(forest_hex.id), "破雾后恢复军团攻击提示")

	# 3. 迷雾伏击惩罚与战报记录
	var amb_s = _empire()
	var amb_chain := _make_plain_chain(amb_s, _start_id(amb_s), 2)
	H.find_hex(amb_s.hexes, str(amb_chain[1])).ownerId = "player"
	amb_s.legions[0].hexId = str(amb_chain[1])
	var amb_hex = H.find_hex(amb_s.hexes, str(amb_chain[2]))
	amb_hex.terrain = "forest"
	amb_hex.ownerId = "green"
	_at_war(amb_s,"green")
	var amb_foe = M.recalculate_legion(M.new_legion("foe-amb","伏兵","green",str(amb_chain[2]),{"light_infantry":30}),amb_s)
	amb_s.legions.append(amb_foe)
	var amb_res = T.dispatch_action(amb_s,{"type":"MOVE_OR_ATTACK_LEGION","legionId":"private","targetHexId":str(amb_chain[2])})
	_check(amb_res.ok,"ambush attack executes")
	var amb_mods = amb_res.state.battleReports[0].engagements[0].modifiers
	_check(amb_mods.any(func(m): return m.key == "ambush" and int(m.value) == 15),"ambush modifier recorded")
	_check("迷雾伏击" in "\n".join(L.modifier_lines(amb_res.state.battleReports[0].engagements[0])),"ambush lore")

	# 4. NPC 加强：公国领土达标生成第2军团、帝国中后期生成第3军团
	var ns = _rich()
	var added := 0
	for h in ns.hexes:
		if h.terrain != "ocean" and h.ownerId == null and added < 3:
			h.ownerId = "kyria"
			added += 1
	ns.turn = 12
	ns.pendingEvent = null
	ns = _month(ns)
	var kyria_legions = ns.legions.filter(func(l): return l.ownerId == "kyria")
	var iron_legions = ns.legions.filter(func(l): return l.ownerId == "iron_crown")
	_check(kyria_legions.size() == 2 and iron_legions.size() == 3,"NPC spawns flank & imperial third legion")

	# 5. 动态游匪预警与旧档兼容
	var rs = _rich()
	var rs_sid := _start_id(rs)
	var rs_spawn := str(_adj_neutral(rs, rs_sid).id)
	rs.turn = 12
	rs.raidWarnings = [{"id":"warn-7","targetHexId":rs_sid,"spawnHexId":rs_spawn,"turnsLeft":1,"name":"黑林游匪","strength":32,"reason":"边境无人驻守"}]
	H.find_hex(rs.hexes,rs_spawn).ownerId = null
	rs.pendingEvent = null
	var rs2 = _month(rs)
	var raider_camps = rs2.hexes.filter(func(h): return h.ownerId == "raiders")
	var raider_legions = rs2.legions.filter(func(l): return l.ownerId == "raiders")
	_check(not raider_camps.is_empty() and not raider_legions.is_empty(),"raid warning spawns raider camp & legion")
	return true

func _vision_index():
	var tiles: Array = []
	var by_id := {}
	for r in range(-8, 9):
		for q in range(-8, 9):
			var id := H.hex_id(q, r)
			var tile := {"id": id, "q": q, "r": r, "ownerId": null, "terrain": "forest", "nodeType": "none"}
			tiles.append(tile)
			by_id[id] = tile
	by_id["0,0"].ownerId = "player"
	by_id["-4,0"].ownerId = "player"
	by_id["-4,0"].districtId = "wall"
	by_id["5,0"].ownerId = "ally"
	by_id["-5,6"].ownerId = "vassal"
	by_id["6,6"].ownerId = "former_ally"
	by_id["1,0"].terrain = "plains"
	var s := {
		"hexes": tiles,
		"districts": [{"id": "wall", "buildings": [{"type": "city_wall", "activeLevel": 1}]}],
		"factions": [
			{"id": "ally", "alive": true, "hasAlliance": true},
			{"id": "vassal", "alive": true, "isVassalOfPlayer": true},
			{"id": "former_ally", "alive": false, "hasAlliance": true},
		],
		"legions": [{"ownerId": "player", "hexId": "5,-4", "size": 10, "units": {"cavalry": 10}}],
		"scouts": [
			{"hexId": "0,5", "visionRadius": 3},
			{"hexId": "7,7", "visionRadius": 2, "restMonthsLeft": 1},
			{"hexId": "50,50", "visionRadius": 3},
		],
	}
	var sources: Array = [["0,0", 1, 0], ["-4,0", 2, 1], ["5,0", 1, 1], ["-5,6", 1, 1], ["5,-4", 2, 2], ["0,5", 3, 3]]
	for large in [false, true]:
		if large:
			s.scouts.append({"hexId": "-8,-8", "visionRadius": 16})
			sources.append(["-8,-8", 16, 16])
		var expected_visible: Array = []
		var expected_pierced: Array = []
		for h: Dictionary in tiles:
			var visible := false
			var pierced := false
			for src: Array in sources:
				var distance := H.hex_distance(h, by_id[src[0]])
				visible = visible or distance <= int(src[1])
				pierced = pierced or distance <= int(src[2])
			if visible and (pierced or h.ownerId == "player" or h.terrain not in H.COVER_TERRAINS):
				expected_visible.append(h.id)
			if pierced:
				expected_pierced.append(h.id)
		var actual := H.compute_player_vision(s)
		_check(actual.visible.keys() == expected_visible, "indexed vision matches full scan, large radius " + str(large))
		_check(actual.pierced.keys() == expected_pierced, "indexed piercing matches full scan, large radius " + str(large))
	return true

func _colonies():
	var s = _game("human", 75, "medium")
	var home := _start_id(s)
	var chain := _make_plain_chain(s, home, 4)
	var via := str(chain[1])
	var dest := str(chain[2])
	var tiles := TR.hex_index(s)
	for id in [via, dest]:
		tiles[id].ownerId = null
		tiles[id].garrisonPower = 0
		tiles[id].nodeType = "none"
		tiles[id].districtId = null
	var recruit := {"type":"RECRUIT_COLONISTS", "hexId":home}
	var found := {"type":"FOUND_COLONY"}
	var step := {"type":"MOVE_COLONISTS", "targetHexId":via}
	var land := {"type":"MOVE_COLONISTS", "targetHexId":dest}
	_fail(s, {"type":"RECRUIT_COLONISTS", "hexId":via})
	var people = s.population.civilians
	var gold = s.resources.gold
	s = _run(s, recruit)
	_check(s.population.civilians == people - 30 and s.resources.gold == gold - 40, "colonists pay once")
	_fail(s, recruit)
	_fail(s, found)
	_fail(s, land)
	var sea = s.duplicate(true)
	TR.hex_index(sea)[via].terrain = "ocean"
	var embark := {"type":"EMBARK_COLONISTS", "targetHexId":via}
	_fail(sea, step)
	_fail(sea, embark)
	TR.hex_index(sea)[home]["colony"] = "sea"
	_fail(sea, step)
	var purse: int = sea.resources.gold
	sea = _run(sea, embark)
	_check(sea.resources.gold == purse - 5 and sea.fleets.is_empty(), "hire one civilian boat at a port without a shipyard")
	_check(sea.colonists.people == 27 and sea.colonists.movesLeft == 0, "sea attrition")
	_fail(sea, land)
	_fail(sea, found)
	var invalid = sea.duplicate(true)
	invalid.colonists.movesLeft = 2
	_check(T.deserialize_game_state(T.serialize_game_state(invalid)) == null, "reject excess colonist movement in save")
	_check(T.deserialize_game_state(T.serialize_game_state(sea)) == sea, "colonists survive load at sea")
	sea = _month(sea)
	sea = _run(sea, land)
	_check(sea.colonists.people == 25 and sea.colonists.landed, "landing on coast")
	sea = _run(sea, found)
	_check(not sea.has("colonists") and TR.hex_index(sea)[dest].ownerId == null, "founding consumes expedition without instant ownership")
	_check(T.deserialize_game_state(T.serialize_game_state(sea)) == sea, "unfinished colony survives load")
	var blocked = sea.duplicate(true)
	TR.hex_index(blocked)[dest].garrisonPower = 10
	TR.step_outposts_month(blocked)
	_check(TR.hex_index(blocked)[dest].get("outpost") == null and TR.hex_index(blocked)[dest].ownerId == null, "guarded site must fail")
	for i in 2: TR.step_outposts_month(sea)
	_check(TR.hex_index(sea)[dest].ownerId == null and not N.port(sea, dest), "no early port or ownership")
	TR.step_outposts_month(sea)
	_check(TR.hex_index(sea)[dest].ownerId == "player" and N.port(sea, dest) and T.Commerce.network(sea).ports.has(dest), "port supports fleets and trade")
	_check(T.deserialize_game_state(T.serialize_game_state(sea)) == sea, "completed colony survives load")
	s = _run(s, step)
	_check(s.colonists.people == 28 and H.compute_player_vision(s).visible.has(dest), "land attrition and sight")
	s = _month(s)
	s = _run(s, land)
	var weak = s.duplicate(true)
	weak.colonists.people = 7
	_fail(weak, found)
	weak = _run(weak, {"type":"DISBAND_COLONISTS"})
	_check(not weak.has("colonists"), "spent expedition can be dismissed")
	s.colonists.people = 12
	s = _run(s, found)
	_check(TR.hex_index(s)[dest].outpost.monthsLeft == 7 and TR.colony_months(18) == 5, "thin expeditions take longer")
	for i in 7: TR.step_outposts_month(s)
	tiles = TR.hex_index(s)
	_check(TR.enclaves(s).get(dest) == "land" and TR.enclaves(sea).get(dest) == "sea", "land and sea enclaves")
	_fail(s, {"type":"RECRUIT_COLONISTS", "hexId":dest})
	tiles[dest].nodeType = "gold_mine"
	tiles[dest].control = 100
	# A trading center outside the homeland pays the surcharge in the actual quote.
	var post = s.commerce.posts["caravan-0"]
	tiles[post.hexId].explored = true
	var net = T.Commerce.network(s)
	net.sites = [{"id":dest, "name":"飞地商站"}]
	var lane = T.Commerce.route(s, net, "caravan-0")
	_check(lane.get("enclaveFee") == 1, "land enclave transfer fee")
	var offer = T.Commerce.quote(s, "caravan-0", "coal", "buy", lane)
	var direct = T.Commerce.quote(s, "caravan-0", "coal", "buy", lane.merged({"enclaveFee":0}, true))
	_check(offer.unit == direct.unit + 1, "trade quote includes enclave transfer fee")
	var isolated = E.calculate_district_bonuses(s).income.gold
	tiles[via].ownerId = "player"
	_check(not TR.enclaves(s).has(dest) and E.calculate_district_bonuses(s).income.gold > isolated, "land bridge restores delivery")
	return true


func _territory():
	# 1. 影响力收支与坏值修复
	var s = _game()
	_check(int(s.influence) == C.INFLUENCE_START and int(s.previewLedger.influence.net) == 3,"influence start and income")
	s = _month(s)
	_check(int(s.influence) == C.INFLUENCE_START + 3,"influence accrues monthly")
	var raw = JSON.parse_string(T.serialize_game_state(s))
	raw.erase("influence")
	_check(int(T.deserialize_game_state(JSON.stringify(raw)).influence) == C.INFLUENCE_START,"broken influence resets")
	# 2. 哨站校验：须相邻、已肃清、影响力充足、受同时筹建上限约束
	s = _game()
	var t_start_h = H.find_hex(s.hexes, _start_id(s))
	var far = s.hexes.filter(func(h): return h.ownerId == null and h.terrain != "ocean" and h.explored and int(h.garrisonPower) == 0 and H.hex_distance(h,t_start_h) >= 3)
	if not far.is_empty(): _fail(s,{"type":"BUILD_OUTPOST","hexId":far[0].id})
	var adj = s.hexes.filter(func(h): return h.ownerId == null and h.terrain != "ocean" and int(h.garrisonPower) == 0 and H.hex_distance(h,t_start_h) == 1)
	if adj.size() < 2:
		for nh in _adj_lands(s, _start_id(s)):
			if nh.ownerId == null:
				nh.garrisonPower = 0
		adj = s.hexes.filter(func(h): return h.ownerId == null and h.terrain != "ocean" and int(h.garrisonPower) == 0 and H.hex_distance(h,t_start_h) == 1)
	_check(adj.size() >= 2,"two clean neighbours for outposts")
	var poor = s.duplicate(true)
	poor.influence = 0
	_fail(poor,{"type":"BUILD_OUTPOST","hexId":adj[0].id})
	s = _run(s,{"type":"BUILD_OUTPOST","hexId":adj[0].id})
	_fail(s,{"type":"BUILD_OUTPOST","hexId":adj[1].id})
	_check(T.deserialize_game_state(T.serialize_game_state(s)) == s,"pending outpost survives save roundtrip")
	# 3. 帝国容量与超额惩罚、控制力影响产出
	var big = _rich()
	var big_start = H.find_hex(big.hexes, _start_id(big))
	var grabbed = 0
	for h in big.hexes:
		if grabbed < 10 and h.ownerId == null and h.terrain != "ocean" and H.hex_distance(h,big_start) <= 3:
			h.ownerId = "player"
			h.control = 100
			grabbed += 1
	var cap = TR.empire_capacity(big)
	_check(int(cap.cap) == 6 and int(cap.over) > 0,"capacity exceeded")
	var big_ledger = E.compute_preview_ledger(big)
	_check(int(big_ledger.goldBreakdown.expenses.admin) == int(cap.over) * C.ADMIN_GOLD_PER_OVER_HEX and int(big_ledger.influence.upkeep) > 0,"over capacity costs gold and influence")
	var tgt_big = TR.control_targets(big)
	var tgt_small = TR.control_targets(_game())
	_check(int(tgt_big[big.districts[1].hexId].target) < int(tgt_small[big.districts[1].hexId].target),"over capacity lowers control target")
	var lowc = _game()
	var food_full = int(E.compute_preview_ledger(lowc).income.food)
	H.find_hex(lowc.hexes,lowc.districts[1].hexId).control = 0
	_check(int(E.compute_preview_ledger(lowc).income.food) < food_full,"low control cuts output")
	# 4. 驻军与地方长官抬升控制力；地方长官自地方领主起开放并受人数上限
	var gs = _rich()
	_active(gs,"tavern")
	var cand = gs.tavernCandidates[0].id
	gs = _run(gs,{"type":"HIRE_CHARACTER","characterId":cand})
	var gov = {"type":"ASSIGN_GOVERNOR","districtId":"village","characterId":cand}
	_fail(gs,gov)
	gs.stage = "regional_lord"
	var cap_before = int(TR.empire_capacity(gs).cap)
	gs = _run(gs,gov)
	_check(int(TR.empire_capacity(gs).cap) == cap_before + C.CAPACITY_PER_GOVERNOR,"governor extends capacity")
	_check(int(TR.control_targets(gs)[gs.districts[1].hexId].governor) >= C.CONTROL_GOVERNOR_BASE,"governor raises control")
	_check(int(TR.control_targets(gs)[gs.districts[0].hexId].garrison) > 0,"garrison raises control")
	_check(TR.governor_cap(gs) == 1,"regional lord governor cap")
	# 5. NPC 打分扩张：按哨站规则占地，并受疆域软上限约束
	var w = _game()
	F.step_factions_month(w,C.roll.bind(w))
	var npc_ops = w.hexes.filter(func(h): return h.get("outpost") is Dictionary and str(h.outpost.ownerId) != "player")
	_check(not npc_ops.is_empty(),"NPCs plan outposts")
	var before_counts = {}
	for f in w.factions: before_counts[f.id] = TR.owned_land_count(w,f.id)
	w.pendingEvent = null
	w = _month(w)
	_check(w.factions.any(func(f): return TR.owned_land_count(w,f.id) > int(before_counts[f.id])),"NPC outposts complete")
	var capped = _game()
	var fz = C.lookup(capped.factions,"fritz")
	for h in capped.hexes:
		if TR.owned_land_count(capped,"fritz") >= int(C.NPC_CAPACITY_BY_TIER[fz.tier]): break
		if h.ownerId == null and h.terrain != "ocean": h.ownerId = "fritz"
	fz.treasury = 9999
	_check(TR.step_npc_expansion(capped,fz,TR.hex_index(capped)) == "","NPC respects capacity")
	var rich_f = C.lookup(_game().factions,"kyria")
	_check(TR.score_expansion_hex(rich_f,{"nodeType":"port","terrain":"plains","garrisonPower":0},0) > TR.score_expansion_hex(C.lookup(_game().factions,"fritz"),{"nodeType":"port","terrain":"plains","garrisonPower":0},0),"mercantile values ports")
	return true

func _targeted_territorial_claims():
	# Use a real campaign state, with four known foreign plots on the player's border.
	var s = _rich()
	const FID := "green"
	var fac := C.lookup(s.factions, FID)
	fac.discovered = true
	fac.hasAlliance = false
	fac.isVassalOfPlayer = false
	s.influence = 100
	var frontier: Array = []
	var seen := {}
	for home in s.hexes:
		if home.ownerId != "player":
			continue
		for nb in _adj_lands(s, str(home.id)):
			if nb.ownerId == null and not seen.has(nb.id):
				frontier.append(str(nb.id))
				seen[nb.id] = true
	if frontier.size() < 4:
		_check(false, "targeted claim fixture expects four neutral border tiles")
		return false
	var ids := frontier.slice(0, 4)
	for id in ids:
		H.find_hex(s.hexes, id).ownerId = FID
	var ranked := W.conquest_candidates(s, "player", FID)
	var clicked := str(ids[0]) if ranked[0] != ids[0] else str(ids[1])
	var claim := {"type":"FABRICATE_CLAIM","factionId":FID,"kind":"conquest","hexIds":[clicked]}

	# The selected border hex need not be the engine's default best candidate.
	var single = _run(s, claim)
	var expected_cost := W.claim_cost(fac, "conquest", 1)
	var expected: Dictionary = {
		"id": "claim-%d-%s" % [int(s.turn), FID], "factionId": FID, "kind": "conquest",
		"hexIds": [clicked], "monthsLeft": int(C.CLAIM_MONTHS.conquest)
	}
	_check(single.claims == [expected], "exact clicked hex becomes the sole claim target")
	_check(int(single.influence) == 100 - expected_cost and s.claims.is_empty() and s.influence == 100,
		"single target uses existing cost and leaves original state unchanged")
	var round_trip: Variant = T.deserialize_game_state(T.serialize_game_state(single))
	_check(round_trip is Dictionary and round_trip.version == s.version and round_trip.claims == [expected],
		"targeted claim survives the existing save format without a version change")
	_reject_territorial_claim(single, FID, [ids[2]], "持有宣称")

	# A multi-plot action stays valid up to the per-claim limit.
	var triple = _run(s, {"type":"FABRICATE_CLAIM","factionId":FID,"kind":"conquest","hexIds":ids.slice(0, 3)})
	_check(triple.claims.size() == 1 and triple.claims[0].hexIds == ids.slice(0, 3)
		and int(triple.influence) == 100 - W.claim_cost(fac, "conquest", 3), "three-plot claim remains valid")
	_reject_territorial_claim(s, FID, ids + ids.slice(0, 2), "最多 5 块")
	_reject_territorial_claim(s, FID, [clicked, clicked], "已在宣称之内")

	# Force a capital on the border, so the rejection cannot be due to distance.
	var capital_case: Dictionary = s.duplicate(true)
	C.lookup(capital_case.factions, FID).capitalHexId = clicked
	_reject_territorial_claim(capital_case, FID, [clicked], "首府不可宣称")
	_extend_and_withdraw_claims(s, FID, ids)

	for flag in ["hasAlliance", "isVassalOfPlayer"]:
		var protected_case: Dictionary = s.duplicate(true)
		C.lookup(protected_case.factions, FID)[flag] = true
		_reject_territorial_claim(protected_case, FID, [clicked], "盟友或臣属")
	for months: int in [0, C.PLAY_MONTHS]:
		var war_case: Dictionary = s.duplicate(true)
		W.start_war(war_case, "player", FID, {"kind": "conquest", "hexIds": [clicked]}, months)
		_reject_territorial_claim(war_case, FID, [clicked], "外交博弈或交战")
	var poor: Dictionary = s.duplicate(true)
	poor.influence = expected_cost - 1
	_reject_territorial_claim(poor, FID, [clicked], "影响力不足")
	poor.influence = expected_cost
	var exact = _run(poor, claim)
	_check(exact.influence == 0, "exact cost must suffice")
	return true


# 追加、撤回与非接壤地块：计价、顺延、上限，失败时状态不变
func _extend_and_withdraw_claims(base: Dictionary, fid: String, ids: Array) -> void:
	var s: Dictionary = base.duplicate(true)
	var by_range := {}
	var homes: Array = s.hexes.filter(func(h): return h.ownerId == "player")
	for h in s.hexes:
		if h.ownerId == null and h.terrain != "ocean":
			var gap: int = homes.map(func(home): return H.hex_distance(h, home)).min()
			if gap in [2, 3, 4] and not by_range.has(gap):
				by_range[gap] = str(h.id)
				h.ownerId = fid
	if by_range.size() < 3:
		_check(false, "remote claim fixture needs neutral land 2, 3 and 4 tiles away")
		return
	var far := str(by_range[3])
	_check(not W.conquest_candidates(s, "player", fid).has(far) and W.claimable_hexes(s, fid).has(far)
		and not W.claimable_hexes(s, fid).has(by_range[4]), "remote plots are claimable by the player without widening NPC candidates")
	_reject_territorial_claim(s, fid, [by_range[4]], "3 格以内")
	var remote = _run(s, {"type":"FABRICATE_CLAIM","factionId":fid,"kind":"conquest","hexIds":[far]})
	_check(100 - int(remote.influence) == C.CLAIM_CONQUEST_BASE + C.CLAIM_CONQUEST_PER_HEX * 2, "a remote plot costs double")

	var extend := func(hid) -> Dictionary: return {"type":"EXTEND_CLAIM","factionId":fid,"hexIds":[hid]}
	_fail(s, extend.call(ids[0]))
	var one = _run(s, {"type":"FABRICATE_CLAIM","factionId":fid,"kind":"conquest","hexIds":[ids[0]]})
	var opinion := int(C.lookup(one.factions, fid).opinion)
	var two = _run(one, extend.call(ids[1]))
	_check(two.claims[0].hexIds == ids.slice(0, 2) and one.claims[0].hexIds == [ids[0]]
		and int(one.influence) - int(two.influence) == C.CLAIM_CONQUEST_PER_HEX
		and int(two.claims[0].monthsLeft) == C.CLAIM_MONTHS.conquest + 1 and int(C.lookup(two.factions, fid).opinion) == opinion,
		"extending charges the plot only and delays readiness by one month")
	var three = _run(two, extend.call(far))
	_check(int(two.influence) - int(three.influence) == C.CLAIM_CONQUEST_PER_HEX * 2, "extending with a remote plot costs double")
	_fail(three, extend.call(ids[1]))
	_fail(three, extend.call(by_range[4]))
	_fail(three, extend.call(C.lookup(three.factions, fid).capitalHexId))
	three.influence = C.CLAIM_CONQUEST_PER_HEX - 1
	_fail(three, extend.call(ids[2]))
	three.influence = 100
	var full = _run(_run(three, extend.call(ids[2])), extend.call(ids[3]))
	_check(full.claims[0].hexIds.size() == C.CLAIM_CONQUEST_MAX_HEXES and T.deserialize_game_state(T.serialize_game_state(full)) == full, "a full claim survives saving")
	_fail(full, extend.call(by_range[2]))
	var ready: Dictionary = two.duplicate(true)
	ready.claims[0].monthsLeft = 0
	_fail(ready, extend.call(ids[2]))

	var withdraw := func(hid) -> Dictionary: return {"type":"WITHDRAW_CLAIM","factionId":fid,"hexId":hid}
	_fail(two, withdraw.call(ids[2]))
	var left = _run(two, withdraw.call(ids[0]))
	_check(left.claims[0].hexIds == [ids[1]] and left.influence == two.influence and left.claims[0].monthsLeft == two.claims[0].monthsLeft, "withdrawal refunds nothing")
	_check(_run(left, withdraw.call(ids[1])).claims.is_empty(), "withdrawing every plot voids the claim")


func _reject_territorial_claim(s: Dictionary, fid: String, ids: Array, reason: String) -> void:
	var before := T.serialize_game_state(s)
	var result := T.dispatch_action(s, {"type":"FABRICATE_CLAIM","factionId":fid,"kind":"conquest","hexIds":ids})
	_check(not result.ok and str(result.error).contains(reason) and is_same(s, result.state)
		and before == T.serialize_game_state(s), "claim rejection unchanged (%s): %s" % [reason, result.error])


func _press_claim_revalidation():
	var s: Dictionary = _rich()
	const FID := "green"
	var faction := C.lookup(s.factions, FID)
	faction.discovered = true
	faction.hasAlliance = false
	faction.isVassalOfPlayer = false
	var border: Array[String] = []
	for home in s.hexes:
		if home.ownerId != "player":
			continue
		for nb in _adj_lands(s, str(home.id)):
			var id := str(nb.id)
			if nb.ownerId == null and not border.has(id):
				border.append(id)
	if border.size() < 3:
		_check(false, "press claim fixture needs three adjacent neutral tiles")
		return false
	for id in border.slice(0, 3):
		H.find_hex(s.hexes, id).ownerId = FID
	s.influence = 100
	var wanted := [border[0], border[1]]
	var make := {"type":"FABRICATE_CLAIM","factionId":FID,"kind":"conquest","hexIds":wanted}
	var claimed := T.dispatch_action(s, make)
	if not claimed.ok:
		_check(false, "could not fabricate the two target fixture: " + str(claimed.error))
		return false
	s = claimed.state
	s.claims[0].monthsLeft = 0
	faction = C.lookup(s.factions, FID)
	faction.nonAggressionMonths = 7
	faction.hasTradePact = true
	faction.hasScoutTransit = true
	var press := {"type":"PRESS_CLAIM","factionId":FID}
	var replacement := {"type":"FABRICATE_CLAIM","factionId":FID,"kind":"conquest","hexIds":[border[2]]}

	# Real ownership transfer invalidates a target; occupation alone does not.
	H.find_hex(s.hexes, border[0]).ownerId = "fritz"
	H.find_hex(s.hexes, border[1]).occupierId = "fritz"
	var before := T.serialize_game_state(s)
	var partial := W.check_press_claim(s, FID)
	_check(partial.get("ok") and partial.get("hexIds") == [border[1]]
		and partial.get("invalidHexIds") == [border[0]] and before == T.serialize_game_state(s),
		"preflight keeps original-owner occupied tile, filters transferred tile, and does not mutate")
	var too_early := T.dispatch_action(s, replacement)
	_check(not too_early.ok and is_same(too_early.state, s) and T.serialize_game_state(s) == before,
		"a partially valid claim cannot be replaced and rejection leaves state unchanged")
	var pressed := T.dispatch_action(s, press)
	_check(pressed.ok and before == T.serialize_game_state(s), "partial press succeeds without mutating its input")
	if pressed.ok:
		var war := W.player_war_with(pressed.state, FID)
		_check(war.get("phase") == "play" and (war.get("goal", {}) as Dictionary).get("hexIds") == [border[1]]
			and pressed.state.claims.is_empty(), "partial press enters old diplomatic play with exactly the valid old target")

	# All ownership changes: no war, no treaty/reputation/claim/envoy/scout side effects.
	H.find_hex(s.hexes, border[1]).ownerId = "player"
	s.pendingEnvoys.append({"factionId":FID})
	s.scouts.append({"id":"audit-claim","hexId":border[2],"movesLeft":4,"restMonthsLeft":0})
	before = T.serialize_game_state(s)
	var invalid := W.check_press_claim(s, FID)
	_check(not invalid.get("ok") and invalid.get("hexIds", []).is_empty()
		and invalid.get("invalidHexIds") == wanted and not str(invalid.get("reason", "")).is_empty()
		and before == T.serialize_game_state(s), "all invalid targets are returned by pure preflight")
	var denied := T.dispatch_action(s, press)
	_check(not denied.ok and is_same(denied.state, s) and before == T.serialize_game_state(s),
		"all-stale press must leave claim, treaties, opinion, reputation, envoys, scouts and wars unchanged")
	var cost := W.claim_cost(faction, "conquest", 1)
	s.influence = cost - 1
	before = T.serialize_game_state(s)
	var poor := T.dispatch_action(s, replacement)
	_check(not poor.ok and is_same(poor.state, s) and before == T.serialize_game_state(s),
		"unaffordable replacement must leave old claim and state intact")
	s.influence = cost
	before = T.serialize_game_state(s)
	var replacement_check := W.check_claim(s, FID, "conquest", [border[2]])
	_check(replacement_check.get("ok") and replacement_check.get("replacesStaleClaim") and before == T.serialize_game_state(s),
		"successful replacement preflight reports the stale claim without mutating state")
	var swapped := T.dispatch_action(s, replacement)
	_check(swapped.ok and before == T.serialize_game_state(s), "a legal replacement succeeds without changing its input")
	if swapped.ok:
		_check(swapped.state.influence == 0 and swapped.state.claims.size() == 1
			and swapped.state.claims[0].hexIds == [border[2]]
			and int(swapped.state.claims[0].monthsLeft) == int(C.CLAIM_MONTHS.conquest),
			"replacement discards only the stale claim, costs the full normal price, and restarts normal preparation")
	var vassal: Dictionary = s.duplicate(true)
	vassal.claims[0].kind = "vassalize"
	vassal.claims[0].hexIds = []
	var before_vassal := T.serialize_game_state(vassal)
	var protected := T.dispatch_action(vassal, replacement)
	_check(not protected.ok and is_same(protected.state, vassal) and before_vassal == T.serialize_game_state(vassal),
		"a vassalization claim cannot be replaced by a territorial claim")
	# A formerly targeted plot can be outside vision without losing its owner.
	const HIDDEN_NAME := "验收用迷雾战目标真名"
	var hidden: Dictionary = {}
	var vision := H.compute_player_vision(s)
	for tile: Dictionary in s.hexes:
		if tile.ownerId == null and tile.terrain != "ocean" and H.get_hex_visibility(tile, vision) == "unexplored":
			hidden = tile
			break
	if hidden.is_empty():
		_check(false, "fogged war goal fixture needs non-ocean land outside current vision")
		return false
	hidden.ownerId = FID
	hidden.name = HIDDEN_NAME
	s.claims[0].hexIds = [hidden.id]
	var hidden_press := T.dispatch_action(s, press)
	_check(hidden_press.ok and str(hidden_press.notice).contains("未探明地块")
		and not str(hidden_press.notice).contains(HIDDEN_NAME) and not str(hidden_press.notice).contains(str(hidden.id)),
		"player-facing declaration toast masks an unexplored target's name and id")
	if hidden_press.ok:
		var hidden_war := W.player_war_with(hidden_press.state, FID)
		var display := W.goal_text(hidden_press.state, hidden_war)
		_check(display.contains("未探明地块") and not display.contains(HIDDEN_NAME) and not display.contains(str(hidden.id)),
			"shared war goal display must not unmask a hidden tile after pressing the claim")
	return true


func _war_goals():
	# 1. 制造宣称：花影响力、需时、须接壤；附庸战须爵位高于对方阶位
	var s = _rich()
	var wg_sid := _start_id(s)
	var wg_tid := str(_adj_neutral(s, wg_sid).id)
	var g = C.lookup(s.factions,"green")
	g.discovered = true
	g.personality = "zealot"
	var gh = H.find_hex(s.hexes,wg_tid)
	gh.ownerId = "green"
	gh.garrisonPower = 0
	s.influence = 100
	var press = {"type":"PRESS_CLAIM","factionId":"green"}
	_fail(s,press)
	_fail(s,{"type":"FABRICATE_CLAIM","factionId":"green","kind":"vassalize"})
	_fail(s,{"type":"FABRICATE_CLAIM","factionId":"green","kind":"conquest","hexIds":[g.capitalHexId]})
	s = _run(s,{"type":"FABRICATE_CLAIM","factionId":"green","kind":"conquest","hexIds":[wg_tid]})
	_check(int(s.influence) == 100 - W.claim_cost(g,"conquest",1) and int(s.claims[0].monthsLeft) == C.CLAIM_MONTHS.conquest,"claim costs influence and time")
	_fail(s,press)
	_fail(s,{"type":"FABRICATE_CLAIM","factionId":"green","kind":"conquest"})
	for _i in C.CLAIM_MONTHS.conquest:
		s.pendingEvent = null
		s = _month(s)
	# 2. 外交博弈：期间不可越境，期满开战
	s = _run(s,press)
	var war = W.player_war_with(s,"green")
	_check(war.phase == "play" and s.claims.is_empty() and not C.lookup(s.factions,"green").atWarWithPlayer,"press claim opens diplomatic play")
	s.legions = s.legions.filter(func(l): return l.ownerId != "green")
	_fail(s,{"type":"MOVE_OR_ATTACK_LEGION","legionId":"private","targetHexId":wg_tid})
	_fail(s,{"type":"PEACE_DEAL","factionId":"green","mode":"enforce"})
	for _i in C.PLAY_MONTHS:
		s.pendingEvent = null
		s = _month(s)
	war = W.player_war_with(s,"green")
	_check(war.phase == "war" and C.lookup(s.factions,"green").atWarWithPlayer,"play escalates to war")
	# 3. 占领累积战争分数，达标后和谈割地
	s.legions = s.legions.filter(func(l): return l.ownerId != "green")
	_fail(s,{"type":"PEACE_DEAL","factionId":"green","mode":"enforce"})
	s = _move(s,wg_tid)
	_check(H.find_hex(s.hexes,wg_tid).occupierId == "player" and W.score_for(s,W.player_war_with(s,"green"),"player") >= C.WAR_SCORE_GOAL_HEX,"occupation scores the war goal")
	var rep0 = int(s.reputation)
	s = _run(s,{"type":"PEACE_DEAL","factionId":"green","mode":"enforce"})
	gh = H.find_hex(s.hexes,wg_tid)
	_check(gh.ownerId == "player" and gh.occupierId == null and int(gh.control) == C.CONTROL_START_CONQUERED and s.wars.is_empty(),"peace enforces conquest")
	_check(int(s.reputation) == rep0 + 5 and not C.lookup(s.factions,"green").atWarWithPlayer,"victory peace")
	# 4. 附庸战：大公可对公国以下发动，兑现后纳为附庸
	var v = _rich()
	v.stage = "duke"
	v.influence = 100
	var fr = C.lookup(v.factions,"fritz")
	fr.discovered = true
	v = _run(v,{"type":"FABRICATE_CLAIM","factionId":"fritz","kind":"vassalize"})
	v.claims[0].monthsLeft = 0
	v = _run(v,{"type":"PRESS_CLAIM","factionId":"fritz"})
	var vw = W.player_war_with(v,"fritz")
	vw.phase = "war"
	W.sync_flags(v)
	vw.battleScore = -15
	_check(not W.check_peace(v,"fritz","white_peace").ok and not W.check_peace(v,"fritz","enforce").ok,"winning enemy refuses white peace")
	H.find_hex(v.hexes,fr.capitalHexId).occupierId = "player"
	vw.battleScore = C.WAR_SCORE_BATTLE_CAP
	v = _run(v,{"type":"PEACE_DEAL","factionId":"fritz","mode":"enforce"})
	fr = C.lookup(v.factions,"fritz")
	_check(fr.isVassalOfPlayer and int(fr.vassalLoyalty) == C.VASSAL_START_LOYALTY and H.find_hex(v.hexes,fr.capitalHexId).occupierId == null,"vassal war")
	_check(W.at_war(v,"fritz","player") == false and T.deserialize_game_state(T.serialize_game_state(v)) == v,"vassal war roundtrip")
	# 5. NPC 对玩家提出领土要求，玩家可在博弈期让步
	var n = _game()
	n.turn = C.NPC_WAR_ON_PLAYER_START_TURN
	var fz = C.lookup(n.factions,"fritz")
	fz.opinion = -60
	fz.influence = 100
	fz.powerRating = 999
	for f in n.factions:
		if f.id != "fritz": f.personality = "defensive"
	var border = H.find_hex(n.hexes,_village_id(n))
	border.ownerId = "player"
	var adj_fz := _adj_neutral(n, _village_id(n))
	adj_fz.ownerId = "fritz"
	var urgent = []
	W._npc_declare(n,func(): return 0.0,urgent,[])
	var nw = W.player_war_with(n,"fritz")
	_check(nw.attackerId == "fritz" and nw.phase == "play" and nw.goal.hexIds.has(str(border.id)) and not urgent.is_empty(),"NPC presses a claim on the player")
	n = _run(n,{"type":"PEACE_DEAL","factionId":"fritz","mode":"concede"})
	_check(H.find_hex(n.hexes,str(border.id)).ownerId == "fritz" and n.wars.is_empty(),"conceding cedes the claimed land")
	# 6. 民怨：低控制力累积，安抚可压低；满值连片起事，叛军发动独立战争
	var r = _rich()
	var rh := _adj_neutral(r, _start_id(r))
	var rh_id := str(rh.id)
	rh.ownerId = "player"
	rh.control = 0
	rh.unrest = 50
	r.legions = r.legions.filter(func(l): return l.hexId != rh_id)
	var gold0 = int(r.resources.gold)
	r = _run(r,{"type":"PACIFY_UNREST","hexId":rh_id})
	_check(int(H.find_hex(r.hexes,rh_id).unrest) == 50 - C.PACIFY_UNREST_AMOUNT and int(r.resources.gold) == gold0 - C.PACIFY_UNREST_GOLD,"pacify unrest")
	_check(W.unrest_delta(r,H.find_hex(r.hexes,rh_id),false) > 0 and W.unrest_delta(r,H.find_hex(r.hexes,r.districts[0].hexId),false) < 0,"low control breeds unrest")
	H.find_hex(r.hexes,rh_id).unrest = C.UNREST_OUTBREAK
	var notes = W.step_unrest_month(r,func(): return 0.99)
	var rebel = r.factions.back()
	_check(rebel.isRebel and H.find_hex(r.hexes,rh_id).ownerId == rebel.id and not notes.is_empty(),"rebels seize the restless land")
	var rw = W.player_war_with(r,rebel.id)
	_check(rw.goal.kind == "independence" and rw.phase == "war" and rebel.atWarWithPlayer and r.legions.any(func(l): return l.ownerId == rebel.id),"rebels declare independence war")
	_check(T.deserialize_game_state(T.serialize_game_state(r)) == r,"rebel faction roundtrip")
	_fail(r,{"type":"PEACE_DEAL","factionId":rebel.id,"mode":"white_peace"})
	H.find_hex(r.hexes,rh_id).occupierId = "player"
	rw.battleScore = -C.WAR_SCORE_BATTLE_CAP # 战争分数以进攻方（叛军）视角计
	r = _run(r,{"type":"PEACE_DEAL","factionId":rebel.id,"mode":"enforce"})
	_check(H.find_hex(r.hexes,rh_id).ownerId == "player" and not C.lookup(r.factions,rebel.id).alive and r.wars.is_empty(),"rebellion suppressed")
	# 7. 附庸离心：忠诚归零发动独立战争
	var vs = _game()
	var ky = C.lookup(vs.factions,"kyria")
	W._make_vassal(ky)
	ky.vassalLoyalty = 1
	ky.opinion = -50
	ky.powerRating = 999
	_check(not W.step_vassals_month(vs).is_empty() and W.player_war_with(vs,"kyria").goal.kind == "independence" and ky.atWarWithPlayer and not ky.isVassalOfPlayer,"vassal independence war")
	return true

func _industrial_routes():
	var s = _rich()
	s.stage = "king"
	var counts := {}
	for h in s.hexes:
		var special := H.strategic_resource(h)
		counts[special] = int(counts.get(special, 0)) + 1
	_check(counts.has_all(["coal", "horses", "mithril"]) and counts.mithril < counts.coal, "rare veins")
	_fail(s, {"type":"BUILD_BUILDING", "buildingType":"coal_mine", "districtId":"manor"})
	var near = s.hexes.filter(func(h): return H.strategic_resource(h) == "coal" and H.hex_distance(h, H.find_hex(s.hexes, _start_id(s))) <= 4 and h.ownerId == null)
	_check(not near.is_empty(), "coal near starting manor")
	near[0].ownerId = "player"
	var mine = _run(s, {"type":"EXPAND_DISTRICT","hexId":near[0].id})
	mine = _run(mine, {"type":"BUILD_BUILDING","buildingType":"coal_mine","districtId":mine.districts.back().id})
	mine = _quiet_month(_quiet_month(mine))
	_check(mine.previewLedger.income.coal > 0, "generated coal deposit supports production")
	_active(s, "coal_mine")
	_active(s, "steelworks")
	_active(s, "machine_works")
	s.resources.coal = 0
	s.resources.steel = 0
	var book = E.compute_preview_ledger(s)
	_check(book.income.coal >= 6 and book.income.steel == 5 and book.income.parts == 0, "use extracted fuel immediately but not new steel")
	s.resources.steel = 5
	_check(E.compute_preview_ledger(s).income.parts > 0, "machine parts")
	var a = _rich()
	a.stage = "king"
	_active(a, "mithril_foundry")
	_active(a, "rune_works")
	a.resources.mithril = 0
	book = E.compute_preview_ledger(a)
	_check(book.income.mithril > 0 and book.income.cores == 0, "arcane chain waits for ingots")
	a.resources.mithril = 2
	_check(E.compute_preview_ledger(a).income.cores > 0, "rune workshop")
	var recruit := {"type":"RECRUIT_UNITS","unitType":"arcane_airship","count":1,"legionId":"private"}
	a.resources.parts = 0
	_fail(a, recruit)
	a.resources.parts = 1
	var fleet = _run(a, recruit)
	_check(fleet.resources.parts == 0 and fleet.resources.cores == a.resources.cores - 1 and fleet.resources.steel == a.resources.steel - 2, "hybrid equipment")
	var steam = _rich()
	_active(steam, "iron_mine")
	var baseline = E.compute_preview_ledger(steam)
	_active(steam, "steam_plant")
	var boosted = E.compute_preview_ledger(steam)
	steam.resources.coal = 0
	var fallback = E.compute_preview_ledger(steam)
	_check(boosted.income.ironOre > baseline.income.ironOre and fallback.income.ironOre == baseline.income.ironOre, "mechanization and fuel cutoff")
	return true

func _maritime_and_empires():
	# 1. 既有大帝国开局即拥有多格疆域与多支常备军
	var s = _rich()
	var ic = C.lookup(s.factions, "iron_crown")
	var au = C.lookup(s.factions, "aurelia")
	_check(not ic.is_empty() and ic.tier == "empire" and not au.is_empty() and au.tier == "empire","two starting empires exist")
	var ic_hexes = s.hexes.filter(func(h): return h.ownerId == "iron_crown")
	var ic_legions = s.legions.filter(func(l): return l.ownerId == "iron_crown")
	_check(ic_hexes.size() >= 8 and ic_legions.size() == 2,"empire starts with multi-hex territory and 2 legions")

	# 2. 贸易港仅限沿海区块建造，且提升通商收益与市场深度
	_fail(s, {"type":"BUILD_BUILDING","districtId":"manor","buildingType":"trade_port"})
	var isles_cap := str(C.lookup(s.factions, "isles").capitalHexId)
	var coast_h := _find_coastal_near(s, _start_id(s), isles_cap)
	if coast_h.is_empty():
		coast_h = _find_coastal_near(s, _start_id(s))
	var coast_id := str(coast_h.id)
	coast_h.ownerId = "player"
	coast_h.nodeType = "port"
	s = _run(s, {"type":"EXPAND_DISTRICT","hexId":coast_id,"name":"西湾港"})
	var port_dist_id = H.find_hex(s.hexes,coast_id).districtId
	s.factions[1].hasTradePact = true
	var pact_before = E.compute_trade_pact_details(s).total
	var depth_before = E.get_market_depth_factor(s)
	s = _run(s, {"type":"BUILD_BUILDING","districtId":port_dist_id,"buildingType":"trade_port"})
	s.pendingEvent = null
	s = _month(s)
	s.pendingEvent = null
	s = _month(s)
	_check(E.get_total_trade_port_levels(s) == 1,"trade_port completes in 2 months")
	_check(E.compute_trade_pact_details(s).total > pact_before,"trade_port boosts trade pact income")
	_check(E.get_market_depth_factor(s) < depth_before,"trade_port deepens market liquidity")

	# 3. 同港建厂造船、编队、登船，靠岸后保留舰船。
	var sea_nb_id = ""
	for nb_id in H.get_neighbor_ids(int(coast_h.q), int(coast_h.r)):
		var nbh = H.find_hex(s.hexes, str(nb_id))
		if nbh != null and nbh.terrain == "ocean":
			sea_nb_id = str(nb_id)
			break
	_check(not sea_nb_id.is_empty(),"coastal hex has ocean neighbor")
	s.legions[0].hexId = coast_id
	s.legions[0].movesLeft = 3
	_fail(s, {"type":"MOVE_OR_ATTACK_LEGION","legionId":"private","targetHexId":sea_nb_id})
	_fail(s, {"type":"EMBARK_FLEET","legionId":"private"})
	_fail(s, {"type":"BUILD_SHIP", "hexId":coast_id, "shipType":"transport"})
	s = _run(s, {"type":"BUILD_BUILDING","districtId":port_dist_id,"buildingType":"shipyard"})
	for i in 2:
		s.pendingEvent = null
		s = _month(s)
	s = _run(s, {"type":"BUILD_BUILDING","districtId":port_dist_id,"buildingType":"naval_academy"})
	for kind in ["transport", "sloop"]:
		s = _run(s, {"type":"BUILD_SHIP", "hexId":coast_id, "shipType":kind})
		for i in N.SHIPS[kind].months:
			s.pendingEvent = null
			s = _month(s)
	var fleets: Array = s.fleets.filter(func(f): return f.ownerId == "player")
	_check(fleets.size() == 2 and s.previewLedger.goldBreakdown.expenses.navy == 3, "yard delivers two real ships with upkeep")
	var id: String = fleets[0].id
	s = _run(s, {"type":"TRAIN_ADMIRAL", "hexId":coast_id, "specialty":"guard"})
	s = _run(s, {"type":"ASSIGN_ADMIRAL", "fleetId":id, "admiralId":NavalAcademy.roster(s)[0].id})
	_check(NavalAcademy.bonus(s, C.lookup(s.fleets, id), "guard") == 8, "appointed guard protects the fleet")
	s = _run(s, {"type":"RELIEVE_ADMIRAL", "fleetId":id})
	_check(not C.lookup(s.fleets, id).has("admiralId"), "admiral returns to the reserve")
	var divided = _run(s, {"type":"SPLIT_AT_PORT","legionId":"private","unitType":"archer","count":5})
	var detachment: Dictionary = divided.legions.back()
	_check(detachment.size == 5 and detachment.hexId == coast_id and detachment.commanderId == null and divided.legions[0].size + 5 == s.legions[0].size, "port split keeps all soldiers and does not duplicate a commander")
	s = _run(s, {"type":"TRANSFER_SHIPS", "fleetId":fleets[1].id, "shipIds":[fleets[1].ships[0].id], "targetFleetId":id})
	s = _run(s, {"type":"RENAME_FLEET", "fleetId":id, "name":"西湾舰队"})
	s = _run(s, {"type":"FLEET_TACTIC", "fleetId":id, "tactic":"protect"})
	C.lookup(s.fleets, id).ships[0].hp = 80
	s = _run(s, {"type":"REPAIR_FLEET", "fleetId":id})
	var board := {"type":"BOARD_FLEET","legionId":"private","fleetId":id}
	s = _run(s, board)
	s = _run(s, {"type":"CANCEL_BOARD", "legionId":"private"})
	s.legions[0].movesLeft = 0
	s = _run(s, board)
	_check(s.legions[0].isEmbarked and s.legions[0].fleetId == id, "boarding uses fleet movement")
	_fail(s, {"type":"MOVE_OR_ATTACK_LEGION","legionId":"private","targetHexId":sea_nb_id})
	var escorted = s.duplicate(true)
	escorted["colonists"] = {"hexId":coast_id, "movesLeft":1, "people":30, "landed":false}
	escorted = _run(escorted, {"type":"ESCORT_COLONISTS", "fleetId":id})
	escorted = _run(escorted, {"type":"EMBARK_COLONISTS", "targetHexId":sea_nb_id})
	_check(escorted.colonists.hexId == C.lookup(escorted.fleets, id).hexId and escorted.legions[0].hexId == sea_nb_id, "same-tile escort moves passengers and colonists")
	s = _run(s, {"type":"SAIL_FLEET","fleetId":id,"targetHexId":sea_nb_id})
	_check(s.legions[0].hexId == sea_nb_id and bool(s.legions[0].isEmbarked),"fleet moves onto ocean")
	var saved_sea = T.deserialize_game_state(T.serialize_game_state(s))
	_check(saved_sea == s,"embarked fleet at sea survives save roundtrip")
	_fail(s, {"type":"CANCEL_BOARD", "legionId":"private"})
	_fail(s, {"type":"LAND_FLEET","fleetId":id,"targetHexId":coast_id})
	s = _run(s, {"type":"SAIL_FLEET","fleetId":id,"targetHexId":coast_id})
	s = _run(s, {"type":"LAND_FLEET","fleetId":id,"targetHexId":coast_id})
	_check(s.legions[0].hexId == coast_id and not s.legions[0].isEmbarked and C.lookup(s.fleets,id).ships.size() == 2, "dock and unload retains both hulls")
	_fail(s, board)

	# 4. 第二座贸易港与港口间跨海调兵
	s.stage = "regional_lord"
	var north_coast: Dictionary = {}
	for h in s.hexes:
		if str(h.terrain) != "ocean" and str(h.id) != coast_id and h.districtId == null and H.is_coastal_hex(h, s.hexes) and H.has_sea_route(s.hexes, coast_id, str(h.id)):
			north_coast = h
			break
	var nc_id := str(north_coast.id)
	north_coast.ownerId = "player"
	north_coast.nodeType = "port"
	s = _run(s, {"type":"EXPAND_DISTRICT","hexId":nc_id,"name":"北角港"})
	var d2_id = H.find_hex(s.hexes, nc_id).districtId
	C.lookup(s.districts, d2_id).buildings.append({"id":"tp2","type":"trade_port","level":1,"activeLevel":1,"monthsLeft":0})
	_sea_orders(s.duplicate(true), coast_id, nc_id, sea_nb_id, id)
	s.legions[0].movesLeft = 2
	_fail(s, {"type":"PORT_TRANSFER","legionId":"private","targetHexId":nc_id})
	s.pendingEvent = null
	s = _month(s)
	s = _run(s, board)
	var sail := {"type":"SAIL_FLEET","fleetId":id,"targetHexId":nc_id}
	C.lookup(s.fleets, id).movesLeft = 0
	s = _run(s, sail)
	_check(s.legions[0].hexId == coast_id and not C.lookup(s.fleets,id).march.is_empty(), "cross-port route waits for a real fleet")
	s = _run(s, {"type":"CANCEL_SAIL", "fleetId":id})
	s = _run(s, sail)
	for i in 60:
		if s.legions[0].hexId == nc_id: break
		s.pendingEvent = null
		s = _month(s)
	s = _run(s, {"type":"LAND_FLEET","fleetId":id,"targetHexId":nc_id})
	_check(s.legions[0].hexId == nc_id and s.legions[0].movesLeft == 0 and not s.legions[0].isEmbarked,"actual voyage moves legion across sea")
	return true


# 用上面实际造出的舰队和两港验证所有海上政令都经过统一派发。细分战斗与存档见海军专项。
func _sea_orders(s, origin: String, dest: String, sea: String, id: String):
	s = _run(s, {"type":"OPEN_SEA_ROUTE", "fromHexId":origin, "toHexId":dest})
	var route := C.lookup(s.seaRoutes, origin, "fromHexId")
	s = _run(s, {"type":"ESCORT_MERCHANT", "fleetId":id, "routeId":route.id})
	s = _run(s, {"type":"CLOSE_SEA_ROUTE", "routeId":route.id})
	_check(not C.lookup(s.fleets, id).has("escortRouteId"), "停运同时解除护商")
	var squadron := [{"id":"cutter", "type":"sloop", "hp":100, "cargo":{}}, {"id":"bow", "type":"ballista", "hp":100, "cargo":{}}]
	var sea_id: String = N._new_fleet(s, "player", sea, squadron).id
	var patrol = _run(s, {"type":"PATROL_FLEET", "fleetId":sea_id})
	_check(C.lookup(patrol.fleets, sea_id).patrolling, "海格巡逻")
	var den = s.duplicate(true)
	C.lookup(den.hexes, sea)["pirateLair"] = {"name":"湾口", "nextTurn":den.turn + 5}
	den = _run(den, {"type":"RAID_PIRATE_BASE", "fleetId":sea_id, "targetHexId":sea})
	_check(not C.lookup(den.hexes, sea).has("pirateLair"), "清剿巢穴")
	var enemy: String = s.factions[0].id
	W.start_war(s, "player", enemy, {"kind":"reparations", "hexIds":[]}, 0)
	var attack = s.duplicate(true)
	var port := C.lookup(attack.hexes, origin)
	port.ownerId = enemy
	port["npcPort"] = true
	attack = _run(attack, {"type":"BLOCKADE_PORT", "fleetId":sea_id, "targetHexId":origin})
	attack = _run(attack, {"type":"LIFT_BLOCKADE", "fleetId":sea_id})
	_check(not T.ControlSea.blocked(attack, origin, enemy), "主动撤销封锁")
	var guards := C.lookup(s.fleets, sea_id)
	guards.ownerId = enemy
	guards["blockadeHexId"] = origin
	C.lookup(s.fleets, id).movesLeft = 1
	s = _run(s, {"type":"BREAK_BLOCKADE", "fleetId":id, "targetFleetId":sea_id})
	_check(s.battleReports.back().kind == "naval", "突围发生海战")

func _planned_routes():
	var s = _rich()
	var start := _start_id(s)
	var chain := _make_plain_chain(s, start, 3)
	var target := str(chain.back())
	for id in chain:
		var h := C.lookup(s.hexes, id)
		h.ownerId = "player"
		h.garrisonPower = 0
		h.terrain = "plains"
	_active(s, "tavern")
	s = _run(s, {"type":"CREATE_SCOUT", "hexId":start})
	s = _run(s, {"type":"RECRUIT_COLONISTS", "hexId":start})
	s.scouts[0].movesLeft = 1
	var scout := {"type":"PLAN_MARCH", "unitKind":"scout", "unitId":s.scouts[0].id, "targetHexId":target}
	var settlers := {"type":"PLAN_MARCH", "unitKind":"colonists", "unitId":"colonists", "targetHexId":target}
	var before = T.serialize_game_state(s)
	var plan := T.preview_march(s, "colonists", "colonists", target)
	_check(plan.months == 3 and plan.people == 24 and plan.path.size() == 3 and T.serialize_game_state(s) == before, "planning predicts time and losses without mutation")
	var detour := T.preview_march(s, "colonists", "colonists", target, [chain[1]])
	_check(detour.path.find(chain[1]) == 0 and detour.people == 30 - 2 * detour.path.size() and detour.stops.size() == detour.path.size() and T.preview_march(s, "scout", s.scouts[0].id, target, [chain[1]]).has("path"), "settlers and scouts share waypoint planning")
	var weak = s.duplicate(true)
	weak.colonists.people = 13
	_fail(weak, settlers)
	s = _run(_run(s, settlers), scout)
	_check(s.colonists.people == 28 and s.colonists.march == plan.path.slice(1) and s.scouts[0].march.size() == 2, "each queue spends only current movement")
	_check(T.deserialize_game_state(T.serialize_game_state(s)) == s, "queues survive save")
	var bad = s.duplicate(true)
	bad.colonists.march = [target]
	_check(T.deserialize_game_state(T.serialize_game_state(bad)) == null, "reject nonadjacent march steps")
	var cancel = _run(s, {"type":"CANCEL_MARCH", "unitKind":"scout", "unitId":s.scouts[0].id})
	_check(not cancel.scouts[0].has("march") and cancel.colonists.has("march"), "cancel only selected queue")
	var blocked = s.duplicate(true)
	var stop: String = s.colonists.hexId
	var closure := C.lookup(blocked.hexes, blocked.colonists.march[0])
	closure.ownerId = null
	closure.garrisonPower = 500
	blocked = _month(blocked)
	_check(blocked.colonists.hexId == stop and blocked.colonists.people == 28 and not blocked.colonists.has("march") and "行军中止" in str(blocked.chronicles[0].ledger.marchNotices), "blocked route stops in place and notifies without attrition")
	s = _month(s)
	_check(s.scouts[0].hexId == target and not s.scouts[0].has("march") and s.colonists.people == 26 and "行军抵达" in str(s.chronicles[0].ledger.marchNotices), "automatic scout arrival and continued settlers")
	s.pendingEvent = null
	s = _month(s)
	_check(s.colonists.hexId == target and s.colonists.people == 24 and not s.colonists.has("march"), "settlers stop on arrival without founding")
	s.colonists.movesLeft = 1
	s = _run(s, {"type":"MOVE_COLONISTS", "targetHexId":plan.path[1]})
	s = _run(s, settlers)
	s.colonists.movesLeft = 1
	s = _run(s, {"type":"MOVE_COLONISTS", "targetHexId":plan.path[0]})
	_check(not s.colonists.has("march"), "manual movement cancels pending queue")
	s.legions[0].movesLeft = 0
	s.legions[0].domesticMovesLeft = 0
	s.legions[0].roadMovesLeft = 0
	s = _run(s, {"type":"PLAN_MARCH", "unitKind":"legion", "unitId":"private", "targetHexId":target})
	var enemy = s.legions[0].duplicate(true)
	enemy.id = "interrupt"
	enemy.ownerId = "raiders"
	enemy.hexId = s.legions[0].march[0]
	s.legions.append(enemy)
	var reports = s.battleReports.size()
	var ledger := {"actionsTaken":[]}
	s.legions[0].movesLeft = 4
	T._step_auto_marches(s, T._march_orders(s), ledger)
	_check(s.legions[0].hexId == start and not s.legions[0].has("march") and s.battleReports.size() == reports and "敌军" in str(ledger.marchNotices), "adjacent enemy halts legion without auto-attack")
	return true


func _march_waypoints():
	var s = _rich()
	var start := _start_id(s)
	var home := C.lookup(s.hexes, start)
	s.legions = s.legions.filter(func(l): return l.id == "private")
	var army = s.legions[0]
	army.movesLeft = 0
	army.domesticMovesLeft = 0
	army.roadMovesLeft = 0
	for h in s.hexes:
		if H.hex_distance(home, h) in range(1, 6) and not str(h.ownerId).begins_with("caravan-"):
			h.merge({"terrain":"plains", "garrisonPower":0, "explored":true}, true)
			if h.ownerId != "player": h.ownerId = null
	var at := func(dq: int, dr: int) -> String: return H.hex_id(int(home.q) + dq, int(home.r) + dr)
	var east: String = at.call(2, 0)
	var north: String = at.call(2, -3)
	var west: String = at.call(-2, 0)
	var before = T.serialize_game_state(s)
	var plan := T.preview_march(s, "legion", "private", west, [east, north])
	_check(plan == T.preview_march(s, "legion", "private", west, [east, north], H.build_nav_context(s)), "复用地图索引时，途经点、月末停驻和迷雾预警一致")
	var path: Array = plan.get("path", [])
	var unique := {start:true}
	for id in path: unique[id] = true
	_check(path.find(east) >= 0 and path.find(east) < path.find(north) and path.back() == west, "waypoints are visited in the chosen order")
	_check(unique.size() == path.size() + 1 and T.serialize_game_state(s) == before, "stitched route never repeats a tile and preview is pure")
	var swapped: Array = T.preview_march(s, "legion", "private", west, [north, east]).get("path", [])
	_check(swapped.find(north) >= 0 and swapped.find(north) < swapped.find(east), "waypoint order changes the route")
	# 逐月位置与总月数、实际推进一致
	_check(plan.stops.back() == {"hexId":west, "months":plan.months} and plan.stops[0].months == 2 and plan.months > 2, "month marks end at the estimated arrival")
	var order := {"type":"PLAN_MARCH", "unitKind":"legion", "unitId":"private", "targetHexId":west, "viaHexIds":[east, north]}
	var live = _run(s, order)
	_check(live.legions[0].march == path and live.version == s.version and not live.legions[0].has("viaHexIds") and T.deserialize_game_state(T.serialize_game_state(live)) == live, "waypoint route is saved as an ordinary march")
	for stop in plan.stops:
		live.pendingEvent = null
		live = _month(live)
		_check(live.legions[0].hexId == stop.hexId, "month mark %d matches the real march" % stop.months)
	_check(not live.legions[0].has("march"), "waypoint march finishes in the estimated month")
	# 旧存档里已走了一半的路线照常读取和推算
	var legacy = s.duplicate(true)
	legacy.legions[0].merge({"march":T.preview_march(s, "legion", "private", west).path, "marchTargetHexId":west}, true)
	legacy = T.deserialize_game_state(T.serialize_game_state(legacy))
	_check(legacy != null and T.March.stops(legacy, "legion", legacy.legions[0], legacy.legions[0].march, TR.hex_index(legacy)).back().hexId == west, "existing saved routes stay valid")
	# 途经点只有一个出入口，后段必须折返
	var blocked = s.duplicate(true)
	var trap := C.lookup(blocked.hexes, east)
	for id in H.get_neighbor_ids(trap.q, trap.r):
		if id != at.call(1, 0): C.lookup(blocked.hexes, id).terrain = "ocean"
	var refused := T.preview_march(blocked, "legion", "private", west, [east])
	_check("第 2 段" in str(refused.get("error", "")) and "重复经过" in refused.error, "dead-end waypoint names the failing leg")
	blocked = _run(blocked, {"type":"PLAN_MARCH", "unitKind":"legion", "unitId":"private", "targetHexId":west})
	order.viaHexIds = [east]
	_fail(blocked, order)
	order.viaHexIds = [start]
	_fail(blocked, order)
	order.viaHexIds = "bad"
	_fail(blocked, order)
	# 地形利弊取自会战修正，未探明地块不透露地形
	C.lookup(s.hexes, path[0]).terrain = "forest"
	C.lookup(s.hexes, path[1]).terrain = "swamp"
	C.lookup(s.hexes, path[1]).explored = false
	var notes := T.March.terrain_notes(s, army, path.slice(0, 2), TR.hex_index(s), {})
	_check(notes.unknown == 1 and notes.known.size() == 1 and notes.known[0].pct == M.terrain_unit_summary(army.units, "forest").pct, "terrain notes reuse combat modifiers without leaking fog")
	return true


func _joint_and_march():
	# 1. 多步寻路与跨回合自动行军（遇安全格推进、跨月自动抵达、遇敌停下、取消行军）
	var s = _rich()
	s.stage = "regional_lord"
	var chain := _make_plain_chain(s, _start_id(s), 5)
	for cid in chain:
		var ch = H.find_hex(s.hexes, str(cid))
		ch.ownerId = "player"
		ch.garrisonPower = 0
		ch.terrain = "plains"
	s.legions[0].hexId = str(chain[0])
	s.legions[0].movesLeft = 3
	s.legions[0]["domesticMovesLeft"] = 0
	s.legions[0]["roadMovesLeft"] = 0
	var path = H.find_march_path(s, s.legions[0], str(chain[5]))
	_check(path.size() == 5,"find_march_path returns 5-step route")
	var reach = H.compute_reachable_hexes(s, s.legions[0])
	_check(reach.move.has(str(chain[3])) and not reach.move.has(str(chain[4])),"compute_reachable_hexes respects movesLeft=3")
	s = _run(s, {"type":"MARCH_LEGIONS","legionIds":["private"],"targetHexId":str(chain[5])})
	_check(s.legions[0].hexId == str(chain[3]) and s.legions[0].marchTargetHexId == str(chain[5]),"march stops after 3 steps and schedules continuation")
	var march_saved = T.deserialize_game_state(T.serialize_game_state(s))
	_check(march_saved == s,"marchTargetHexId survives save roundtrip")
	s.pendingEvent = null
	s = _month(s)
	_check(s.legions[0].hexId == str(chain[5]) and s.legions[0].marchTargetHexId == null,"auto-march completes on next month")
	# 取消行军指令
	s.legions[0].movesLeft = 0
	s = _run(s, {"type":"MARCH_LEGIONS","legionIds":["private"],"targetHexId":str(chain[0])})
	_check(s.legions[0].marchTargetHexId == str(chain[0]),"queued march with 0 movesLeft")
	s = _run(s, {"type":"CANCEL_MARCH","legionIds":["private"]})
	_check(s.legions[0].marchTargetHexId == null,"CANCEL_MARCH clears marchTargetHexId")

	# 2. 联军总攻：多向夹击加成、上限3支拦截、伤亡守恒分摊、主攻进驻侧翼留守与战报
	var js = _empire()
	var js_sid := _start_id(js)
	var target_h := _adj_neutral(js, js_sid)
	var tid := str(target_h.id)
	var adj_around := _adj_lands(js, tid).filter(func(h): return str(h.id) != js_sid)
	var p2_id := str(adj_around[0].id)
	var p3_id := str(adj_around[1].id)
	var p4_id := str(adj_around[2].id)
	for pid in [js_sid, p2_id, p3_id, p4_id]:
		H.find_hex(js.hexes, pid).ownerId = "player"
	js.legions[0].hexId = js_sid
	js = _run(js, {"type":"CREATE_LEGION","name":"二团","hexId":p2_id})
	js = _run(js, {"type":"CREATE_LEGION","name":"三团","hexId":p3_id})
	js = _run(js, {"type":"CREATE_LEGION","name":"四团","hexId":p4_id})
	js.legions[0].units = C.empty_units().merged({"heavy_infantry": 60}, true)
	var l2 = C.lookup(js.legions, "二团", "name")
	var l3 = C.lookup(js.legions, "三团", "name")
	var l4 = C.lookup(js.legions, "四团", "name")
	l2.units = C.empty_units().merged({"archer": 40}, true)
	l3.units = C.empty_units().merged({"cavalry": 30}, true)
	l4.units = C.empty_units().merged({"light_infantry": 20}, true)
	for i in range(js.legions.size()):
		if js.legions[i].ownerId == "player":
			js.legions[i] = M.recalculate_legion(js.legions[i], js)
			js.legions[i].movesLeft = js.legions[i].mobility
	var green = C.lookup(js.factions, "green")
	_at_war(js,"green")
	target_h.ownerId = "green"
	target_h.garrisonPower = 0
	var jfoe = M.recalculate_legion(M.new_legion("jfoe","绿林主力","green",tid,{"heavy_infantry":70}), js)
	js.legions.append(jfoe)
	# 4 支军团超出上限 3，须拒绝
	_fail(js, {"type":"JOINT_ATTACK","legionIds":["private",l2.id,l3.id,l4.id],"targetHexId":tid})
	# 3 路夹击
	var jprev = P.preview_joint_combat(js, ["private", l2.id, l3.id], tid)
	_check(bool(jprev.get("isJoint", false)) and int(jprev.get("flankBonusPct", 0)) == 20,"preview_joint_combat shows 3-dir +20% flank bonus")
	var jres = _run(js, {"type":"JOINT_ATTACK","legionIds":["private", l2.id, l3.id],"targetHexId":tid})
	var jrep = jres.battleReports[0]
	_check(bool(jrep.attackerWon) and bool(jrep.attacker.get("isJoint", false)) and int(jrep.attacker.flankBonusPct) == 20,"joint attack wins with 20% flank bonus")
	_check(jrep.attacker.participatingLegions.size() == 3,"joint battle report lists 3 participating legions")
	var p_after = C.lookup(jres.legions, "private")
	var l2_after = C.lookup(jres.legions, l2.id)
	var l3_after = C.lookup(jres.legions, l3.id)
	_check(p_after.hexId == tid and l2_after.hexId == p2_id and l3_after.hexId == p3_id,"lead advances and flanks hold position")
	var dist_test = M.distribute_joint_losses([{"units":{"light_infantry":30}},{"units":{"light_infantry":20}}], {"light_infantry":11})
	_check(int(dist_test[0].light_infantry) + int(dist_test[1].light_infantry) == 11,"distribute_joint_losses conserves exact casualty sum")
	_check("多向夹击" in "\n".join(L.modifier_lines(jrep.engagements[0])),"flankBonus lore wording")
	return true

func _ck3_terrains_and_movement():
	var s: Dictionary = _game()
	var seen_terrains := {}
	for h in s.hexes:
		seen_terrains[str(h.terrain)] = true
	_check(seen_terrains.has("farmland") and seen_terrains.has("basin") and seen_terrains.has("urban"), "world generates farmland, basin, and urban terrains")
	for t in ["ocean", "plains", "farmland", "forest", "hills", "basin", "mountain", "tundra", "swamp", "desert", "urban"]:
		_check(Lore.TERRAIN_LABELS.has(t) and Lore.TERRAIN_SUMMARY.has(t), "terrain lore & summary exist for " + t)

	# 1. 地形防御与兵种地形系数
	_check(int(M.TERRAIN.get("urban", 0)) == 25 and int(M.TERRAIN.get("basin", 0)) == 15, "urban +25% and basin +15% defense")
	var cav_units := C.empty_units().merged({"cavalry": 20}, true)
	_check(int(M.terrain_unit_summary(cav_units, "farmland").pct) == 25, "cavalry +25% in farmland")
	_check(int(M.terrain_unit_summary(cav_units, "urban").pct) == -35, "cavalry -35% in urban")

	# 2. 农田 / 盆地 / 城镇经济加成与 goldBreakdown 守恒
	var es: Dictionary = _rich()
	var es_vid := _village_id(es)
	var h_farm: Dictionary = H.find_hex(es.hexes, es_vid)
	h_farm.ownerId = "player"
	h_farm.nodeType = "farmland"
	h_farm.terrain = "farmland"
	var l_farm := E.compute_preview_ledger(es)
	var h_plain: Dictionary = H.find_hex(es.hexes, es_vid)
	h_plain.terrain = "plains"
	var l_plain := E.compute_preview_ledger(es)
	_check(int(l_farm.income.food) > int(l_plain.income.food) and int(l_farm.populationCap) == int(l_plain.populationCap), "farmland boosts food income")

	var h_urban: Dictionary = H.find_hex(es.hexes, es_vid)
	h_urban.terrain = "urban"
	var l_urban := E.compute_preview_ledger(es)
	var ugb: Dictionary = l_urban.goldBreakdown
	_check(int(l_urban.income.gold) > int(l_plain.income.gold) and int(l_urban.populationCap) == int(l_plain.populationCap) + 40, "urban boosts gold and pop cap")
	_check(int(ugb.income.territory) + int(ugb.income.buildings) + int(ugb.income.industry) + int(ugb.income.tradePacts) + int(ugb.income.tribute) + int(ugb.income.warTax) + int(ugb.income.dividends) == int(l_urban.income.gold), "urban goldBreakdown matches total gold income")

	# 3. 地形移动消耗、满机动重装进山不卡死、Dijkstra 绕行低耗路线
	var ms: Dictionary = _rich()
	var ms_sid := _start_id(ms)
	var ms_nbs := _adj_lands(ms, ms_sid)
	var mtn_h: Dictionary = {}
	var goal_h: Dictionary = {}
	for nb in ms_nbs:
		var nb_adj := _adj_lands(ms, str(nb.id))
		for nb2 in nb_adj:
			if str(nb2.id) != ms_sid and nb2 in ms_nbs:
				mtn_h = nb
				goal_h = nb2
				break
		if not mtn_h.is_empty():
			break
	for mh in [mtn_h, goal_h]:
		mh.ownerId = "player"
		mh.garrisonPower = 0
		mh.terrain = "plains"
	var mtn_id := str(mtn_h.id)
	var goal_id := str(goal_h.id)
	# 备选 2 步绕行：从 goal_h 的另一个相邻格绕过 mtn_h（若经由 mtn_h 为 3 步或直走 mtn_h 耗时 3）
	# 设 ms_sid -> mtn_h (mountain, cost 3) -> goal_h; 绕行 ms_sid -> det1 (plains, cost 1) -> det2 (plains, cost 1) -> goal_h (plains, cost 1)
	# 简化：直接找 goal_h 和 ms_sid 共同的另一邻居 det1，使 ms_sid -> mtn_h 耗 3，而 ms_sid -> det1 -> goal_h 仅耗 2
	var det1: Dictionary = {}
	for nb in ms_nbs:
		if str(nb.id) != mtn_id and str(nb.id) != goal_id and H.hex_distance(nb, goal_h) == 1:
			det1 = nb
			break
	det1.ownerId = "player"
	det1.garrisonPower = 0
	det1.terrain = "plains"
	mtn_h.terrain = "mountain"
	ms.legions[0].hexId = ms_sid
	ms.legions[0].units = C.empty_units().merged({"light_infantry": 20}, true)
	ms.legions[0] = M.recalculate_legion(ms.legions[0], ms)
	ms.legions[0].movesLeft = 3
	var dijk_path := H.find_march_path(ms, ms.legions[0], goal_id)
	_check(not dijk_path.is_empty() and str(dijk_path[0]) != mtn_id, "Dijkstra detours around high-cost mountain")
	# 消耗验证：境外山脉耗 3 机动，本土无路山脉耗 2 机动，本土官道山脉耗 1 机动
	H.find_hex(ms.hexes, mtn_id).ownerId = null
	ms = _run(ms, {"type": "MOVE_OR_ATTACK_LEGION", "legionId": "private", "targetHexId": mtn_id})
	_check(ms.legions[0].hexId == mtn_id and int(ms.legions[0].movesLeft) == 0, "entering foreign mountain consumes 3 moves")
	# 本土无路山脉耗 2 机动
	ms.legions[0].hexId = ms_sid
	ms.legions[0].movesLeft = 3
	H.find_hex(ms.hexes, mtn_id).ownerId = "player"
	ms = _run(ms, {"type": "MOVE_OR_ATTACK_LEGION", "legionId": "private", "targetHexId": mtn_id})
	_check(ms.legions[0].hexId == mtn_id and int(ms.legions[0].movesLeft) == 1, "entering domestic unroaded mountain consumes 2 moves")
	# 修筑官道：加控制力目标且过境山脉仅耗 1 机动
	var road_gold := int(ms.resources.gold)
	ms = _run(ms, {"type": "BUILD_ROAD", "hexId": mtn_id})
	_fail(ms, {"type": "BUILD_ROAD", "hexId": mtn_id})
	_check(bool(H.find_hex(ms.hexes, mtn_id).get("hasRoad", false)) and int(ms.resources.gold) == road_gold - int(C.ROAD_BUILD_COST.gold), "BUILD_ROAD sets hasRoad and spends cost")
	_check(int(TR.control_targets(ms)[mtn_id].road) == C.ROAD_CONTROL_BONUS, "road boosts control target")
	ms.legions[0].hexId = ms_sid
	ms.legions[0].movesLeft = 3
	ms = _run(ms, {"type": "MOVE_OR_ATTACK_LEGION", "legionId": "private", "targetHexId": mtn_id})
	_check(ms.legions[0].hexId == mtn_id and int(ms.legions[0].movesLeft) == 2, "entering domestic roaded mountain consumes 1 move")
	# 内线机动防白嫖：耗尽基础机动后，剩余境内/官道机动不能踏出境外
	var anti_s = _rich()
	var anti_sid := _start_id(anti_s)
	var anti_vid := _village_id(anti_s)
	var anti_out := _adj_neutral(anti_s, anti_vid)
	anti_out.garrisonPower = 0
	anti_s.legions[0].hexId = anti_sid
	anti_s.legions[0].movesLeft = 1
	anti_s.legions[0]["domesticMovesLeft"] = 1
	anti_s.legions[0]["roadMovesLeft"] = 2
	anti_s = _run(anti_s, {"type": "MOVE_OR_ATTACK_LEGION", "legionId": "private", "targetHexId": anti_vid})
	_check(int(anti_s.legions[0].movesLeft) == 0 and int(anti_s.legions[0].domesticMovesLeft) == 1, "base moves spent first")
	_fail(anti_s, {"type": "MOVE_OR_ATTACK_LEGION", "legionId": "private", "targetHexId": str(anti_out.id)})
	# 补给区维护三档：本土 0.80 < 前沿 1.00 < 境外 1.40（魔材不变）
	var sup_s = _rich()
	var sup_leg = M.new_legion("sup", "补给团", "player", _start_id(sup_s), {"light_infantry": 40, "mage": 20})
	var sup_dom := M.recalculate_legion(sup_leg, sup_s)
	var front_h := _adj_neutral(sup_s, _start_id(sup_s))
	sup_leg.hexId = str(front_h.id)
	var sup_front := M.recalculate_legion(sup_leg, sup_s)
	front_h.ownerId = "green"
	var sup_for := M.recalculate_legion(sup_leg, sup_s)
	_check(sup_dom.upkeepGold < sup_front.upkeepGold and sup_front.upkeepGold < sup_for.upkeepGold, "supply zone scales gold upkeep")
	_check(sup_dom.upkeepFood < sup_front.upkeepFood and sup_front.upkeepFood < sup_for.upkeepFood, "supply zone scales food upkeep")
	_check(sup_dom.upkeepMagic == sup_front.upkeepMagic and sup_front.upkeepMagic == sup_for.upkeepMagic, "supply zone keeps magic upkeep unchanged")
	# 满机动重装（mobility=1）仍可跨入相邻山脉
	H.find_hex(ms.hexes, mtn_id).ownerId = null
	H.find_hex(ms.hexes, mtn_id).erase("hasRoad")
	ms.legions[0].hexId = ms_sid
	ms.legions[0].units = C.empty_units().merged({"heavy_armor": 10}, true)
	ms.legions[0] = M.recalculate_legion(ms.legions[0], ms)
	ms.legions[0].movesLeft = ms.legions[0].mobility
	_check(int(ms.legions[0].mobility) == 1 and H.can_legion_enter_step(ms.legions[0], H.find_hex(ms.hexes, mtn_id)), "full-mobility heavy armor can still enter adjacent mountain")
	var reach_ha := H.compute_reachable_hexes(ms, ms.legions[0])
	_check(reach_ha.move.has(mtn_id), "reachable hexes includes adjacent mountain for full-mobility heavy armor")
	ms = _run(ms, {"type": "MOVE_OR_ATTACK_LEGION", "legionId": "private", "targetHexId": mtn_id})
	_check(ms.legions[0].hexId == mtn_id and int(ms.legions[0].movesLeft) == 0, "heavy armor enters mountain and ends moves")
	return true


func _air_force():
	# 1. 空军招募门槛与种族风味、纯空免冬季减速
	var s: Dictionary = _rich()
	_fail(s, {"type": "RECRUIT_UNITS", "unitType": "griffin_rider", "count": 10, "legionId": "private"})
	s.stage = "duke"
	_active(s, "archery_range")
	_active(s, "workshop")
	_fail(s, {"type": "RECRUIT_UNITS", "unitType": "griffin_rider", "count": 10, "legionId": "private"})
	var aerie := {"type": "BUILD_BUILDING", "districtId": "village", "buildingType": "griffin_aerie"}
	_fail(s, aerie)
	_active(s, "arcane_spire")
	var untaught = s.duplicate(true)
	untaught.tech.known.erase("beast_taming")
	_fail(untaught, aerie)
	s.stage = "manor_lord"
	_check(_run(s, aerie).districts[1].buildings.any(func(b): return b.type == "griffin_aerie" and int(b.monthsLeft) == 3), "griffin aerie needs beast taming + arcane spire, not rank")
	_active(s, "griffin_aerie")
	s.stage = "duke"
	s = _run(s, {"type": "RECRUIT_UNITS", "unitType": "griffin_rider", "count": 10, "legionId": "private"})
	s = _run(s, {"type": "RECRUIT_UNITS", "unitType": "steam_airship", "count": 5, "legionId": "private"})
	_check(M.has_air_units(s.legions[0]) and not M.is_pure_air_legion(s.legions[0]), "mixed army has air units")

	var air_leg: Dictionary = M.new_legion("air1", "苍穹翼队", "player", _start_id(s), {"griffin_rider": 20})
	air_leg = M.recalculate_legion(air_leg, s)
	_check(M.is_pure_air_legion(air_leg) and int(air_leg.mobility) == 4, "pure air legion has full mobility")
	var winter_s: Dictionary = s.duplicate(true)
	winter_s.season = "winter"
	var winter_air := M.recalculate_legion(air_leg, winter_s)
	_check(int(winter_air.mobility) == 4, "pure air legion ignores winter mobility penalty")

	# 2. 纯空军山脉/海洋移耗恒为 1，直接飞越海洋不触发登船/风暴，跨海存档往返
	var m_hex: Dictionary = H.find_hex(s.hexes, _village_id(s))
	m_hex.terrain = "mountain"
	_check(H.get_step_move_cost(m_hex, air_leg) == 1, "pure air step move cost is 1 on mountain")
	var coast_h: Dictionary = _find_coastal_near(s, _start_id(s))
	var coast_id := str(coast_h.id)
	var sea_nb_id := ""
	for nb_id in H.get_neighbor_ids(int(coast_h.q), int(coast_h.r)):
		var nbh = H.find_hex(s.hexes, str(nb_id))
		if nbh != null and nbh.terrain == "ocean":
			sea_nb_id = str(nb_id)
			break
	_check(not sea_nb_id.is_empty(), "coastal hex has ocean neighbor for air test")
	s.legions.append(air_leg)
	air_leg.hexId = coast_id
	air_leg.movesLeft = 4
	s = _run(s, {"type": "MOVE_OR_ATTACK_LEGION", "legionId": "air1", "targetHexId": sea_nb_id})
	var air_now := C.lookup(s.legions, "air1")
	_check(air_now.hexId == sea_nb_id and not bool(air_now.isEmbarked) and int(air_now.movesLeft) == 3, "pure air flies over ocean without embark")
	_fail(s, {"type":"RECRUIT_UNITS","legionId":"air1","unitType":"light_infantry","count":1})
	var air_saved = T.deserialize_game_state(T.serialize_game_state(s))
	_check(air_saved == s, "pure air over ocean survives save roundtrip")

	# 3. 战斗机制：空军免疫地形惩罚、制空权 +10%、飞艇轰炸破城削减城防、对空克制
	var air_units := C.empty_units().merged({"griffin_rider": 20}, true)
	_check(float(M.terrain_unit_summary(air_units, "mountain").mult) >= 1.0, "air units immune to terrain combat penalties")
	var att_ship := M.recalculate_legion(M.new_legion("ship1", "黑铁舰队", "player", _start_id(s), {"steam_airship": 20, "griffin_rider": 10}), s)
	var def_garrison := {"units": C.empty_units().merged({"heavy_infantry": 20}, true), "defense": 100, "attack": 60, "morale": 80, "leadership": 1.0, "season": "spring"}
	var combat_res := M.resolve_combat(att_ship, def_garrison, "mountain", 60.0, func(): return 0.5)
	_check(int(combat_res.attackerAirSuperiorityPct) == 10 and int(combat_res.airshipSiegeBreakPct) > 0, "combat records air superiority and airship siege break")
	var arch_units := C.empty_units().merged({"archer": 30}, true)
	_check(float(M.counter_summary(arch_units, air_units).attackerMult) > 1.0, "archers counter air units")

	# 3b. 四族专属空军：狮鹫槽位按种族取名称、数值与克制，精灵攻击吃弓术，各族仍惧弓弩与魔法
	_check(str(C.unit_def("griffin_rider", "elf").name) == "月影风隼" and C.unit_def("griffin_rider", "raiders") == C.UNIT_DEFS.griffin_rider, "race air variant names and fallback")
	for race_k in ["human", "elf", "giant", "undead"]:
		_check(C.unit_def("griffin_rider", race_k).counteredBy == ["archer", "mage"] and int(C.unit_def("griffin_rider", race_k).mobility) == 4, "%s air keeps archer/mage weakness and mobility" % race_k)
	var cs_air := M.counter_summary(air_units, air_units, "human", "undead")
	_check(float(cs_air.attackerMult) > 1.0 and is_equal_approx(float(cs_air.defenderMult), 1.0), "human griffins counter enemy air, undead bats do not")
	var hi_units := C.empty_units().merged({"heavy_infantry": 20}, true)
	_check(float(M.counter_summary(air_units, hi_units, "giant").attackerMult) > float(M.counter_summary(air_units, hi_units, "human").attackerMult), "giant snow owls counter heavy infantry")
	var elf_s: Dictionary = s.duplicate(true)
	elf_s.race = "elf"
	_check(int(M.recalculate_legion(air_leg, elf_s).attack) == roundi(20 * 7 * float(C.RACE_MODIFIERS.elf.archery)), "elf moon hawks scale attack with race archery")
	var und_s: Dictionary = s.duplicate(true)
	und_s.race = "undead"
	# 外海的 20 骑与本土的 10 骑共用全国名额。
	_fail(und_s, {"type":"RECRUIT_UNITS","unitType":"griffin_rider","count":1,"legionId":"private"})
	var pen := C.lookup(und_s.districts[0].buildings, "griffin_aerie", "type")
	pen.level = 2
	pen.activeLevel = 2
	var und_gold := int(und_s.resources.gold)
	und_s = _run(und_s, {"type": "RECRUIT_UNITS", "unitType": "griffin_rider", "count": 10, "legionId": "private"})
	_check(und_gold - int(und_s.resources.gold) == 120, "undead bat riders recruit at race variant cost")
	C.apply_balance_overrides({"raceUnitVariants": {"elf": {"griffin_rider": {"attack": 10}}}})
	_check(int(C.unit_def("griffin_rider", "elf").attack) == 10, "mod overrides race unit variants")
	C.reset_balance_overrides()
	_check(int(C.unit_def("griffin_rider", "elf").attack) == 7, "reset restores race unit variants")
	var air_mods: Array = F._battle_modifiers({"terrain": "mountain", "nodeType": "fortress", "garrisonPower": 0}, 0, false, att_ship.units, def_garrison.units, combat_res, false)
	var mod_txt := "\n".join(L.modifier_lines({"modifiers": air_mods}))
	_check("制空权" in mod_txt and "飞艇或重炮轰击" in mod_txt, "battle report lore includes air superiority and airship bombardment")

	return true


func _data_and_mods():
	# 1. 内置 events.json 加载校验
	Events.reset_mod_overrides()
	var reg := Events.get_event_library()
	var hid := Events.get_hidden_event_library()
	var egg := Events.get_easter_egg_event_library()
	_check(reg.size() == 30 and hid.size() >= 10 and egg.size() >= 4, "events.json loads all 3 pools")
	var first_min_turn: Variant = (reg[0] as Dictionary).get("minTurn", 0)
	_check(typeof(first_min_turn) == TYPE_INT or typeof((reg[0] as Dictionary).get("event", {}).get("choices", [])[0].get("effects", {}).get("gold", 0)) == TYPE_INT, "events.json numbers normalized to int")

	# 2. balance 覆盖生效与无损还原
	var b_res := C.apply_balance_overrides({
		"startingResources": {"gold": 1250},
		"resourceMarketPrices": {"food": 9},
		"seasonEffects": {"winter": {"foodMult": 0.9}},
		"unknownKey": {"x": 1},
		"startingResourcesBad": "bad",
	})
	_check(b_res.appliedKeys.has("startingResources") and b_res.appliedKeys.has("resourceMarketPrices") and b_res.appliedKeys.has("seasonEffects"), "balance override keys applied")
	_check(b_res.warnings.size() >= 1, "balance override invalid keys produce warnings")
	_check(int(C.RESOURCE_MARKET_PRICES.food) == 9 and is_equal_approx(float(C.SEASON_EFFECTS.winter.foodMult), 0.9), "balance constants updated")
	var mod_game: Dictionary = _game()
	_check(int(mod_game.resources.gold) == 1250, "startingResources override affects create_new_game")
	C.reset_balance_overrides()
	_check(int(C.RESOURCE_MARKET_PRICES.food) == 2 and int(C.STARTING_RESOURCES.gold) == 260, "reset_balance_overrides restores vanilla")

	# 3. events 覆盖（追加 + 同 id 替换 + 简写兼容 + 坏项跳过）与无损还原
	var e_res := Events.apply_mod_overrides([
		{"id": "mod_short_evt", "title": "边陲异象", "body": "简写事件测试"},
		{"pool": "regular", "minTurn": 2, "event": {"id": "evt_spring_sowing", "category": "economy", "title": "改写春耕", "seasonTag": "春", "description": "覆盖原事件", "choices": [{"id": "ok", "label": "继续", "hint": "", "effects": {}, "chronicle": "ok"}]}},
		{"id": "bad_missing_title"},
	])
	_check(int(e_res.applied) == 1 and int(e_res.replaced) == 1 and e_res.warnings.size() == 1, "events override add/replace/warn")
	var mod_reg := Events.get_event_library()
	_check(mod_reg.size() == 31 and str((mod_reg[0] as Dictionary).event.title) == "改写春耕", "events pool reflects replacement and append")
	Events.reset_mod_overrides()
	_check(Events.get_event_library().size() == 30 and str((Events.get_event_library()[0] as Dictionary).event.title) == "初春开犁", "reset_mod_overrides restores vanilla")

	# 4. lore 覆盖（camelCase + monthLabels 整型键转换 + 坏类型容错）与无损还原
	var orig_human_name := str(Lore.RACE_LORE.human.name)
	var orig_m3 := str(Lore.MONTH_LABELS[3])
	var l_res := Lore.apply_lore_overrides({
		"raceLore": {"human": {"name": "铁民"}},
		"monthLabels": {"3": "三月·Mod春"},
		"SEASON_LABELS": {"spring": "Mod春"},
		"badLoreKey": 123,
	})
	_check(l_res.appliedKeys.size() == 3 and l_res.warnings.size() == 1, "lore override applied and warned")
	_check(str(Lore.RACE_LORE.human.name) == "铁民" and str(Lore.MONTH_LABELS[3]) == "三月·Mod春" and str(Lore.SEASON_LABELS.spring) == "Mod春", "lore values updated")
	Lore.reset_lore_overrides()
	_check(str(Lore.RACE_LORE.human.name) == orig_human_name and str(Lore.MONTH_LABELS[3]) == orig_m3, "reset_lore_overrides restores vanilla")

	# 5. 黑铁交易所杠杆提案事件（REQUEST_LEVERAGE）
	var ls: Dictionary = _rich()
	_fail(ls, {"type": "REQUEST_LEVERAGE"})
	_active(ls, "stock_exchange")
	ls = _run(ls, {"type": "REQUEST_LEVERAGE"})
	_check(ls.pendingEvent is Dictionary and str(ls.pendingEvent.id) == "evt_exchange_leverage_temptation", "REQUEST_LEVERAGE triggers leverage event")
	_check(ls.pendingEvent.choices.size() == 2 and str(ls.pendingEvent.choices[0].label) == "你们就是怕我好起来", "leverage event has fear_my_rise choice")
	var g_before := int(ls.resources.gold)
	var h_before := int(ls.resources.herbs)
	ls = _run(ls, {"type": "RESOLVE_EVENT", "choiceId": "fear_my_rise"})
	_check(int(ls.resources.gold) == g_before - 60 and int(ls.resources.herbs) == h_before + 3 and ls.seenEventIds.has("flag:leverage_yolo"), "fear_my_rise applies gold loss, herbs, and storyFlag")
	_fail(ls, {"type": "REQUEST_LEVERAGE"})
	return true


func _ai_key_security():
	var test_cfg_path := "user://_test_ai_config.json"
	var test_dpapi_path := "user://_test_ai_key.dpapi"
	var abs_cfg := ProjectSettings.globalize_path(test_cfg_path)
	var abs_dpapi := ProjectSettings.globalize_path(test_dpapi_path)
	if FileAccess.file_exists(abs_cfg):
		DirAccess.remove_absolute(abs_cfg)
	if FileAccess.file_exists(abs_dpapi):
		DirAccess.remove_absolute(abs_dpapi)

	# 1. session 模式：内存保留，磁盘绝不含 apiKey 或密钥原文
	var ai := AiService.new()
	ai.config_path = test_cfg_path
	ai.dpapi_key_path = test_dpapi_path
	var dummy_key := "sk-test-session-only-987654"
	var saved := ai.save_config({
		"enabled": true,
		"baseUrl": "https://api.deepseek.com/v1",
		"apiKey": dummy_key,
		"model": "deepseek-chat",
		"styleNote": "test",
		"keyStorageMode": "session",
	})
	_check(str(saved.get("apiKey", "")) == dummy_key and str(ai.api_key_source) == "session", "session mode keeps key in memory")
	var disk_text := FileAccess.get_file_as_string(abs_cfg)
	_check(not disk_text.contains("apiKey") and not disk_text.contains(dummy_key), "session mode never writes apiKey to disk")
	_check(not FileAccess.file_exists(abs_dpapi), "session mode creates no dpapi file")
	ai.free()

	# 2. 旧版明文自动迁移清除
	var f := FileAccess.open(abs_cfg, FileAccess.WRITE)
	f.store_string(JSON.stringify({
		"enabled": true,
		"baseUrl": "https://api.deepseek.com/v1",
		"apiKey": "sk-legacy-plaintext-111",
		"model": "deepseek-chat",
	}))
	f.close()
	var ai_mig := AiService.new()
	ai_mig.config_path = test_cfg_path
	ai_mig.dpapi_key_path = test_dpapi_path
	var loaded_mig := ai_mig.load_config()
	_check(str(loaded_mig.get("apiKey", "")) == "sk-legacy-plaintext-111" and ai_mig.migrated_legacy_plaintext, "legacy plaintext imported to session memory")
	var scrubbed_text := FileAccess.get_file_as_string(abs_cfg)
	_check(not scrubbed_text.contains("apiKey") and not scrubbed_text.contains("sk-legacy-plaintext-111"), "legacy plaintext scrubbed from disk")
	ai_mig.free()

	# 3. Windows DPAPI 隔离保存与清除
	if AiService.is_os_protected_supported():
		var ai_dpapi := AiService.new()
		ai_dpapi.config_path = test_cfg_path
		ai_dpapi.dpapi_key_path = test_dpapi_path
		var dpapi_secret := "sk-dpapi-isolated-secret-42"
		var dpapi_saved := ai_dpapi.save_config({
			"enabled": true,
			"baseUrl": "https://api.deepseek.com/v1",
			"apiKey": dpapi_secret,
			"model": "deepseek-chat",
			"keyStorageMode": "os_protected",
		})
		_check(str(dpapi_saved.get("keyStorageMode", "")) == "os_protected" and FileAccess.file_exists(abs_dpapi), "dpapi file written")
		_check(not FileAccess.get_file_as_string(abs_cfg).contains(dpapi_secret) and not FileAccess.get_file_as_string(abs_dpapi).contains(dpapi_secret), "dpapi secret not stored in plaintext")
		var ai_reload := AiService.new()
		ai_reload.config_path = test_cfg_path
		ai_reload.dpapi_key_path = test_dpapi_path
		var reloaded := ai_reload.load_config()
		_check(str(reloaded.get("apiKey", "")) == dpapi_secret and str(ai_reload.api_key_source) == "os_protected", "dpapi reloads secret cleanly")
		ai_reload.clear_api_key()
		_check(str(ai_reload.config.get("apiKey", "")).is_empty() and not FileAccess.file_exists(abs_dpapi), "clear_api_key removes memory and dpapi file")
		ai_dpapi.free()
		ai_reload.free()

	if FileAccess.file_exists(abs_cfg):
		DirAccess.remove_absolute(abs_cfg)
	if FileAccess.file_exists(abs_dpapi):
		DirAccess.remove_absolute(abs_dpapi)
	return true


func _spirit_mission(mid: String) -> Dictionary:
	return {"type": "CHARACTER_INTERACT", "characterId": "egg_char_four_spirits", "kind": "mission", "missionId": mid}


func _four_spirit_cooldowns(s: Dictionary) -> void:
	var cid := "egg_char_four_spirits"
	var turn := int(s.turn)
	var fish := _spirit_mission("egg_four_deepseek")
	var clerk := _spirit_mission("egg_four_claude")
	var cat := _spirit_mission("egg_four_gemini")
	var dragon := _spirit_mission("egg_four_gpt")
	var vent := _spirit_mission("egg_four_vent")
	var trade := _spirit_mission("role_merchant_intel")
	var old := s.duplicate(true)
	C.lookup(old.roster, cid)["missionCooldownUntil"] = turn + 1
	_fail(old, fish)
	old.turn += 1
	old = _run(old, fish)
	_run(old, cat)

	# 不同月点名应分批恢复。资源不足和重复指令均不得消耗名额。
	var first = _run(s, cat)
	_fail(first, cat)
	var staggered: Dictionary = first.duplicate(true)
	staggered.turn += 1
	for a in [clerk, dragon, fish]:
		staggered = _run(staggered, a)
	staggered.turn = turn + 3
	var st := Interactions.four_spirit_status(C.lookup(staggered.roster, cid), staggered.turn)
	_check(st.ready == 1 and st.assigned == 0 and st.overloadLeft == 0, "staggered spirits recover individually")
	_fail(staggered, fish)
	_run(staggered, cat)

	var group = _run(first, trade)
	_fail(group, trade)
	group = _run(group, fish)
	group = _run(group, clerk)
	var poor: Dictionary = group.duplicate(true)
	poor.resources.gold = 0
	_fail(poor, dragon)
	st = Interactions.four_spirit_status(C.lookup(group.roster, cid), turn)
	_check(st.ready == 1 and st.assigned == 3 and st.overloadLeft == 0, "trade does not count toward overload")
	_fail(group, vent)
	group.population.order = 60
	group = _run(group, dragon)
	var frozen = T.deserialize_game_state(T.serialize_game_state(group))
	_check(frozen == group and int(frozen.population.order) == 62, "fourth reward and overload survive save")
	st = Interactions.four_spirit_status(C.lookup(frozen.roster, cid), turn)
	_check(st.assigned == 4 and st.ready == 0 and st.overloadLeft == 4, "all four dispatched in one turn")
	var empty: Dictionary = frozen.duplicate(true)
	empty.resources.magicMaterials = 1
	_fail(empty, vent)
	var cooled = _run(frozen, vent)
	_check(cooled.resources.magicMaterials == frozen.resources.magicMaterials - 2, "vent cost")
	_fail(cooled, vent)
	_fail(cooled, dragon)
	cooled.turn = turn + 3
	_run(cooled, dragon)
	frozen.turn = turn + 3
	_fail(frozen, dragon)
	_run(frozen, trade)
	frozen.turn += 1
	_fail(frozen, vent)
	_run(frozen, dragon)


func _character_interactions():
	var s = _rich()
	_active(s, "tavern")
	var cand_id := str(s.tavernCandidates[0].id)
	s = _run(s, {"type": "HIRE_CHARACTER", "characterId": cand_id})

	# 1. 闲谈与同回合重复拦截
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": cand_id, "kind": "talk"})
	var officer = C.lookup(s.roster, cand_id)
	_check(Interactions.get_affinity(officer) == 54 and not str(officer.get("lastDialogue", "")).is_empty(), "talk raises affinity +4 and writes lastDialogue")
	_fail(s, {"type": "CHARACTER_INTERACT", "characterId": cand_id, "kind": "talk"})

	# 2. 赠礼（含偏好）
	var gifts := Interactions.get_gift_options(officer)
	_check(gifts.size() >= 2, "role gifts available")
	var fav_gift: Dictionary = gifts[1]
	var gold_before := int(s.resources.gold)
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": cand_id, "kind": "gift", "giftId": str(fav_gift.id)})
	officer = C.lookup(s.roster, cand_id)
	_check(Interactions.get_affinity(officer) == 54 + int(fav_gift.affinityGain), "gift adds affinity")
	_check(int(s.resources.gold) == gold_before - int((fav_gift.cost as Dictionary).get("gold", 0)), "gift spends gold")
	_fail(s, {"type": "CHARACTER_INTERACT", "characterId": cand_id, "kind": "gift", "giftId": str(fav_gift.id)})

	# 3. 通用职业差事 + 冷却拦截
	var missions := Interactions.get_mission_options(officer, s)
	_check(missions.size() >= 1, "role mission available")
	var m0: Dictionary = missions[0]
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": cand_id, "kind": "mission", "missionId": str(m0.id)})
	_fail(s, {"type": "CHARACTER_INTERACT", "characterId": cand_id, "kind": "mission", "missionId": str(m0.id)})

	# 4. 负伤疗伤与心腹加成
	officer = C.lookup(s.roster, cand_id)
	officer["injuredMonthsLeft"] = 3
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": cand_id, "kind": "heal"})
	_check(int(C.lookup(s.roster, cand_id).injuredMonthsLeft) == 1, "heal reduces injury by 2 months")
	C.lookup(s.roster, cand_id)["injuredMonthsLeft"] = 0
	C.lookup(s.roster, cand_id)["affinity"] = 75
	s = _run(s, {"type": "ASSIGN_COMMANDER", "legionId": s.legions[0].id, "characterId": cand_id})
	var lead_mult: float = M.leadership(s.legions[0], s)
	_check(absf(lead_mult - (1.0 + float(C.lookup(s.roster, cand_id).command) * 0.035 + 0.05)) < 0.001, "heart bond commander +5% leadership")

	# 5. 6 位彩蛋人物入队与专属互动
	var egg_ids := ["egg_char_apxia", "egg_char_aleketr", "egg_char_yusang", "egg_char_suethekitten", "egg_char_xiaolin", "egg_char_four_spirits"]
	var egg_roles := ["steward", "general", "engineer", "general", "priest", "merchant"]
	for i in range(egg_ids.size()):
		s.roster.append({
			"id": egg_ids[i], "name": egg_ids[i], "title": "彩蛋", "race": "human", "role": egg_roles[i],
			"command": 9, "stewardship": 10, "diplomacy": 10, "upkeepGold": 8, "hireCostGold": 110,
			"injuredMonthsLeft": 0, "bio": "bio", "trait": "trait",
		})
	# 阿普希娅巡街 + 家书
	var ord_before := int(s.population.order)
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": "egg_char_apxia", "kind": "mission", "missionId": "egg_apxia_lantern"})
	_check(int(s.population.order) == mini(100, ord_before + 4), "apxia lantern raises order")
	C.lookup(s.roster, "egg_char_apxia")["affinity"] = 85
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": "egg_char_apxia", "kind": "mission", "missionId": "egg_apxia_letter"})
	_check(s.seenEventIds.has("flag:apxia_blessing"), "apxia letter sets blessing flag")
	# Aleketr 润笔 + 手札
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": "egg_char_aleketr", "kind": "mission", "missionId": "egg_aleketr_diplomacy"})
	C.lookup(s.roster, "egg_char_aleketr")["affinity"] = 90
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": "egg_char_aleketr", "kind": "mission", "missionId": "egg_aleketr_notes"})
	_check(s.seenEventIds.has("flag:aleketr_dragon_notes"), "aleketr dragon notes milestone")
	# 御桑连催过载 + 续费
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": "egg_char_yusang", "kind": "mission", "missionId": "egg_yusang_claude"})
	s.pendingEvent = null
	s = _month(s)
	s.pendingEvent = null
	s = _month(s)
	s.pendingEvent = null
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": "egg_char_yusang", "kind": "mission", "missionId": "egg_yusang_codex"})
	_check(bool(Interactions.get_yusang_status(C.lookup(s.roster, "egg_char_yusang"), s)["overloaded"]), "yusang overload triggers on rapid rush")
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": "egg_char_yusang", "kind": "mission", "missionId": "egg_yusang_recharge"})
	_check(not bool(Interactions.get_yusang_status(C.lookup(s.roster, "egg_char_yusang"), s)["overloaded"]), "yusang recharge clears overload")
	# suethekitten 雪狐探雾 + 削弱游匪
	s.raidWarnings.append({"id": "w1", "targetHexId": s.hexes[0].id, "spawnHexId": s.hexes[1].id, "turnsLeft": 1, "name": "游匪", "strength": 40, "reason": "test"})
	var explored_before := 0
	for h in s.hexes:
		if bool(h.get("explored", false)):
			explored_before += 1
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": "egg_char_suethekitten", "kind": "mission", "missionId": "egg_sue_fox_scout"})
	var explored_after := 0
	for h in s.hexes:
		if bool(h.get("explored", false)):
			explored_after += 1
	_check(explored_after >= explored_before and int(s.raidWarnings[0].strength) == 30, "suethekitten fox scout explores fog and weakens raid")
	# 小凛霜花祈福、绣球护符与苏+小凛父女羁绊
	var fp_with_xl := Interactions.get_fox_compendium_progress(s)
	_check("小凛协绘" in str(fp_with_xl["summary"]), "xiaolin boosts fox compendium summary")
	C.lookup(s.roster, "egg_char_apxia")["injuredMonthsLeft"] = 2
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": "egg_char_xiaolin", "kind": "mission", "missionId": "egg_xiaolin_frost_prayer"})
	_check(int(C.lookup(s.roster, "egg_char_apxia")["injuredMonthsLeft"]) == 1, "xiaolin frost prayer reduces injury")
	C.lookup(s.roster, "egg_char_xiaolin")["affinity"] = 85
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": "egg_char_xiaolin", "kind": "mission", "missionId": "egg_xiaolin_hydrangea_charm"})
	_check(s.seenEventIds.has("flag:xiaolin_charm"), "xiaolin hydrangea charm milestone")
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": "egg_char_xiaolin", "kind": "mission", "missionId": "bond_sue_xiaolin_album"})
	_check(s.seenEventIds.has("flag:bond_sue_xiaolin_album"), "sue and xiaolin father-daughter bond milestone")
	# 魔导并行智库四小只点名差事与四灵圆桌
	_four_spirit_cooldowns(s)
	var carry_before := int(s.tech.get("carry", 0))
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": "egg_char_four_spirits", "kind": "mission", "missionId": "egg_four_gemini"})
	_check(int(s.tech.get("carry", 0)) == carry_before + 45, "four spirits gemini research carry +45")
	C.lookup(s.roster, "egg_char_four_spirits")["affinity"] = 85
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": "egg_char_four_spirits", "kind": "mission", "missionId": "egg_four_council"})
	_check(s.seenEventIds.has("flag:four_spirits_council") and int(s.tech.get("carry", 0)) == carry_before + 135, "four spirits council milestone")
	_fail(s, _spirit_mission("egg_four_council"))

	# 6. 奥兰多 + 塞德里克裂戒羁绊
	for eid in ["tavern_general_orlando", "evt_char_cedric_greyrose"]:
		s.roster.append({
			"id": eid, "name": eid, "title": "裂戒", "race": "human", "role": "general",
			"command": 10, "stewardship": 5, "diplomacy": 7, "upkeepGold": 16, "hireCostGold": 190,
			"injuredMonthsLeft": 0, "bio": "bio", "trait": "trait", "affinity": 75,
		})
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": "tavern_general_orlando", "kind": "mission", "missionId": "bond_split_ring"})
	_check(s.seenEventIds.has("flag:bond_split_ring_united"), "split ring bond milestone")

	# 7. 礼送离任清理将领与总督引用 + 存档往返
	s = _run(s, {"type": "CHARACTER_INTERACT", "characterId": cand_id, "kind": "dismiss"})
	_check(C.lookup(s.roster, cand_id).is_empty() and s.legions[0].commanderId == null, "dismiss removes officer and clears commander")
	var rt = T.deserialize_game_state(T.serialize_game_state(s))
	_check(rt is Dictionary and rt == s, "character interact save roundtrip")
	return true


func _scouts_and_envoys():
	# 1. 种族默认好感矩阵验证（同族加成、精灵巨人长冬血仇、亡灵教廷偏见）
	var g_elf = _game("elf")
	var g_giant = _game("giant")
	var g_undead = _game("undead")
	_check(int(C.lookup(g_elf.factions, "sylvan").opinion) > int(C.lookup(g_elf.factions, "highland").opinion), "elf likes sylvan more than highland")
	_check(int(C.lookup(g_giant.factions, "highland").opinion) > int(C.lookup(g_giant.factions, "sylvan").opinion), "giant likes highland more than sylvan")
	_check(int(C.lookup(g_undead.factions, "death").opinion) > int(C.lookup(g_undead.factions, "green").opinion), "undead likes death more than green")

	# 2. 酒馆招募斥候与上限校验
	var s = _rich()
	var sc_sid := _start_id(s)
	_fail(s, {"type": "CREATE_SCOUT", "hexId": sc_sid}) # 尚未建酒馆
	_active(s, "tavern")
	s = _run(s, {"type": "CREATE_SCOUT", "hexId": sc_sid})
	_check(s.scouts.size() == 1 and int(s.scouts[0].mobility) == C.SCOUT_BASE_MOBILITY, "tavern allows scout recruit")
	_fail(s, {"type": "CREATE_SCOUT", "hexId": sc_sid}) # manor_lord 上限为 1

	# 3. 斥候探图不占地、未签过境禁止进他国
	var sc_id := str(s.scouts[0].id)
	var reach := H.compute_scout_reachable(s, s.scouts[0])
	_check(not reach.is_empty(), "scout has reachable tiles")
	var wild_target := ""
	for hid_k in reach.keys():
		var hx: Variant = H.find_hex(s.hexes, str(hid_k))
		if hx != null and hx.get("ownerId", null) == null and str(hx.get("terrain", "")) != "ocean":
			wild_target = str(hid_k)
			break
	if not wild_target.is_empty():
		var routes := H.scout_routes(s, s.scouts[0], TR.hex_index(s))
		_check(H.scout_path(routes, wild_target) == H.find_scout_path(s, s.scouts[0], wild_target), "斥候可达范围与独立寻路的同分路线一致")
		s = _run(s, {"type": "MOVE_SCOUT", "scoutId": sc_id, "targetHexId": wild_target})
		_check(H.find_hex(s.hexes, wild_target).get("ownerId", null) == null, "scout does not capture neutral land")
	var fritz_cap := str(C.lookup(s.factions, "fritz").capitalHexId)
	_fail(s, {"type": "MOVE_SCOUT", "scoutId": sc_id, "targetHexId": fritz_cap}) # 未签过境禁止入他国

	# 4. 发现机制 + 特使建交 + 种族特使差异（亡灵免金/地精半价+25金）+ 名额上限 + 下月回奏
	C.lookup(s.factions, "isles")["discovered"] = true
	C.lookup(s.factions, "death")["discovered"] = true
	s.roster.append({
		"id": "test_goblin_envoy", "name": "测试地精", "title": "商使", "race": "goblin", "role": "merchant",
		"command": 2, "stewardship": 5, "diplomacy": 8, "upkeepGold": 4, "hireCostGold": 40,
		"injuredMonthsLeft": 0, "bio": "bio", "trait": "trait",
	})
	s.roster.append({
		"id": "test_undead_envoy", "name": "测试亡灵", "title": "执事", "race": "undead", "role": "priest",
		"command": 4, "stewardship": 6, "diplomacy": 4, "upkeepGold": 5, "hireCostGold": 55,
		"injuredMonthsLeft": 0, "bio": "bio", "trait": "trait",
	})
	_fail(s, {"type": "DIPLOMACY_ACTION", "kind": "improve", "factionId": "isles"}) # 未建交不可改善
	var g_before := int(s.resources.gold)
	s = _run(s, {"type": "DIPLOMACY_ACTION", "kind": "establish_contact", "factionId": "isles", "officerId": "test_goblin_envoy"})
	_check(int(s.resources.gold) == g_before - 10, "goblin envoy halves establish gold cost")
	_fail(s, {"type": "DIPLOMACY_ACTION", "kind": "establish_contact", "factionId": "death", "officerId": "test_undead_envoy"}) # manor_lord 特使上限 1
	s.pendingEvent = null
	s = _month(s)
	_check(bool(C.lookup(s.factions, "isles").contacted) and int(s.resources.gold) >= g_before - 10 + 25, "envoy resolves next month and goblin brings +25 gold")

	# 5. 过境协议、对口物资赠礼、互不侵犯条约、交换舆图、胜势议和
	s.stage = "regional_lord"
	s = _run(s, {"type": "DIPLOMACY_ACTION", "kind": "improve", "factionId": "isles", "giftMode": "preferred"})
	s.pendingEvent = null
	s = _month(s)
	s = _run(s, {"type": "DIPLOMACY_ACTION", "kind": "scout_transit", "factionId": "isles"})
	s.pendingEvent = null
	s = _month(s)
	_check(bool(C.lookup(s.factions, "isles").hasScoutTransit), "scout transit pact active")
	_check(H.can_scout_enter_hex(s, H.find_hex(s.hexes, str(C.lookup(s.factions, "isles").capitalHexId))), "scout can enter transit faction hex")
	_check(H.find_march_path(s, s.legions[0], str(C.lookup(s.factions, "isles").capitalHexId)).is_empty(), "army still cannot trespass transit faction")

	s = _run(s, {"type": "DIPLOMACY_ACTION", "kind": "non_aggression", "factionId": "isles"})
	s.pendingEvent = null
	s = _month(s)
	s = _run(s, {"type": "DIPLOMACY_ACTION", "kind": "exchange_maps", "factionId": "isles"})
	s.pendingEvent = null
	s = _month(s)
	_check(int(C.lookup(s.factions, "isles").nonAggressionMonths) == C.ENVOY_NAP_MONTHS - 2, "non-aggression pact active and ticks down")

	# 撕毁互不侵犯条约惩罚 + 胜势议和索赔
	s.claims.append({"factionId": "isles", "kind": "vassalize", "hexIds": [], "monthsLeft": 0})
	var rep_before := int(s.reputation)
	s = _run(s, {"type": "PRESS_CLAIM", "factionId": "isles"})
	_check(int(s.reputation) == rep_before - 20 and not bool(C.lookup(s.factions, "isles").hasScoutTransit), "breaking NAP costs -20 rep and clears transit")
	s = _run(s, {"type": "PEACE_DEAL", "mode": "concede", "factionId": "isles"})
	_check(s.wars.is_empty() and int(s.reputation) == rep_before - 20 - C.PLAY_BACK_DOWN_REPUTATION, "backing down in a diplomatic play costs reputation")

	# 6. 遣散斥候
	s = _run(s, {"type": "DISBAND_SCOUT", "scoutId": sc_id})
	_check(s.scouts.is_empty(), "disband scout")
	return true


func _vassal_contract_and_auto_trade():
	# 1. 附庸契约：宽松顺从 vs 严苛不满 + 资源进贡
	var s = _game()
	var vf = C.lookup(s.factions, "isles")
	W._make_vassal(vf)
	W.sync_flags(s)
	_fail(s, {"type": "VASSAL_ACTION", "factionId": "isles", "mode": "set_contract", "goldTribute": "bad_tier"})
	_fail(s, {"type": "VASSAL_ACTION", "factionId": "isles", "mode": "set_contract", "resourceFocus": "gold"})

	# 宽松契约：免税、免役、高度自治
	s = _run(s, {"type": "VASSAL_ACTION", "factionId": "isles", "mode": "set_contract", "goldTribute": "exempt", "resourceTribute": "none", "militaryObligation": "exempt", "autonomy": "charter"})
	vf = C.lookup(s.factions, "isles")
	var csum_lenient := W.vassal_contract_summary(vf)
	_check(int(csum_lenient.loyaltyDelta) == 5 and int(csum_lenient.opinionDelta) == 1 and str(csum_lenient.stanceLabel) == "宽松怀柔", "lenient contract boosts loyalty and opinion")
	var trib_lenient := E.compute_vassal_tribute_for(s, vf)
	_check(int(trib_lenient.gold) == 0, "exempt gold tribute yields 0 gold")
	_check(not W.side_ids(s, {"attackerId": "player", "defenderId": "kyria"}, "attacker").has("isles"), "exempt military vassal excluded from war side_ids")
	_fail(s, {"type": "VASSAL_ACTION", "factionId": "isles", "mode": "levy_troops"})
	s.stage = "king"
	_fail(s, {"type": "VASSAL_ACTION", "factionId": "isles", "mode": "integrate"})

	var loy_before_lenient := int(vf.vassalLoyalty)
	var op_before_lenient := int(vf.opinion)
	W.step_vassals_month(s)
	_check(int(vf.vassalLoyalty) > loy_before_lenient and int(vf.opinion) == op_before_lenient + 1, "lenient contract increases monthly vassal loyalty and opinion")

	# 收紧为严苛契约：立刻扣忠诚与好感，高额金币+全资源进贡
	var loy_pre_tight := int(vf.vassalLoyalty)
	var op_pre_tight := int(vf.opinion)
	s = _run(s, {"type": "VASSAL_ACTION", "factionId": "isles", "mode": "set_contract", "goldTribute": "heavy", "resourceTribute": "heavy", "resourceFocus": "all", "militaryObligation": "strict", "autonomy": "centralized"})
	vf = C.lookup(s.factions, "isles")
	_check(int(vf.vassalLoyalty) < loy_pre_tight and int(vf.opinion) < op_pre_tight, "tightening vassal contract immediately lowers loyalty and opinion")
	var csum_harsh := W.vassal_contract_summary(vf)
	_check(int(csum_harsh.loyaltyDelta) == -9 and int(csum_harsh.opinionDelta) == -1 and str(csum_harsh.stanceLabel) == "苛酷高压", "harsh contract has severe negative monthly loyalty delta")
	var trib_harsh := E.compute_vassal_tribute_for(s, vf)
	var led_harsh := E.compute_preview_ledger(s)
	_check(int(trib_harsh.gold) == roundi(float(C.VASSAL_START_TRIBUTE) * 1.6), "heavy gold tribute yields 1.6x gold")
	_check(int(led_harsh.vassalResources.food) > 0 and int(led_harsh.vassalResources.wood) > 0, "heavy resource tribute adds food and wood to ledger")

	# 单项偏向：集中征收粮食
	s = _run(s, {"type": "VASSAL_ACTION", "factionId": "isles", "mode": "set_contract", "resourceFocus": "food"})
	var led_food := E.compute_preview_ledger(s)
	_check(int(led_food.vassalResources.food) > int(led_harsh.vassalResources.food) and int(led_food.vassalResources.wood) == 0, "focused food tribute concentrates resource tribute into food")

	# 严役征召 35 人 + 放宽契约不刷忠诚
	var loy_pre_loose := int(vf.vassalLoyalty)
	s = _run(s, {"type": "VASSAL_ACTION", "factionId": "isles", "mode": "set_contract", "resourceTribute": "none"})
	_check(int(C.lookup(s.factions, "isles").vassalLoyalty) == loy_pre_loose, "loosening contract gives no instant loyalty exploit")
	s = _run(s, {"type": "VASSAL_ACTION", "factionId": "isles", "mode": "set_contract", "resourceTribute": "heavy"})
	s = _run(s, {"type": "VASSAL_ACTION", "factionId": "isles", "mode": "levy_troops"})
	_check(M.get_total_army_size(s) >= 75, "strict military obligation levies 35 troops")

	# 独立战争重置契约
	W.start_independence(s, C.lookup(s.factions, "isles"), "player")
	_check(C.lookup(s.factions, "isles").vassalContract == C.default_vassal_contract(), "independence resets vassalContract to default")

	# 强力集权降低整合门槛至 65 忠诚 / 150 金
	var s_int: Dictionary = _game()
	var vf2 = C.lookup(s_int.factions, "isles")
	W._make_vassal(vf2)
	W.sync_flags(s_int)
	s_int.stage = "king"
	s_int.resources.gold = 200
	s_int = _run(s_int, {"type": "VASSAL_ACTION", "factionId": "isles", "mode": "set_contract", "autonomy": "centralized"})
	C.lookup(s_int.factions, "isles")["vassalLoyalty"] = 66
	s_int = _run(s_int, {"type": "VASSAL_ACTION", "factionId": "isles", "mode": "integrate"})
	_check(not bool(C.lookup(s_int.factions, "isles").alive) and int(s_int.resources.gold) == 50, "centralized autonomy allows integration at loyalty 65 for 150 gold")

	# 2. 每回合固定自动买卖
	var s_at: Dictionary = _game()
	s_at.districts[0].buildings.append({"id": "b_mkt", "type": "market", "level": 1, "monthsLeft": 0, "activeLevel": 1})
	_fail(s_at, {"type": "SET_AUTO_TRADE", "resource": "bad_res", "mode": "buy", "amount": 10})
	_fail(s_at, {"type": "SET_AUTO_TRADE", "resource": "food", "mode": "buy", "amount": 0})
	_fail(s_at, {"type": "SET_AUTO_TRADE", "resource": "food", "mode": "buy", "amount": C.AUTO_TRADE_MAX_AMOUNT + 1})
	s_at = _run(s_at, {"type": "SET_AUTO_TRADE", "resource": "food", "mode": "buy", "amount": 20})
	s_at = _run(s_at, {"type": "SET_AUTO_TRADE", "resource": "wood", "mode": "sell", "amount": 15})
	var prev_at := E.preview_auto_trades(s_at)
	_check(prev_at.items.size() == 2, "preview_auto_trades lists 2 active orders")

	s_at.resources.gold = 500
	s_at.resources.wood = 80
	var food_before := int(s_at.resources.food)
	var wood_before := int(s_at.resources.wood)
	var led_at := E.compute_preview_ledger(s_at)
	s_at.pendingEvent = null
	s_at = _month(s_at)
	_check(int(s_at.resources.food) == food_before + int(led_at.net.food) + 20, "auto-trade buys 20 food at month end")
	_check(int(s_at.resources.wood) == wood_before + int(led_at.net.wood) - 15, "auto-trade sells 15 wood at month end")
	_check(int(s_at.market.food) > 100 and int(s_at.market.wood) < 100, "auto-trade moves market indices")
	var first_settlement: Dictionary = s_at.chronicles[0].ledger.autoTradeSettlement
	_check(first_settlement.orders.size() == 2 and int(first_settlement.orders[0].filled) == 20 and int(first_settlement.orders[1].filled) == 15, "auto-trade ledger records both fills")
	_check(first_settlement.net.food == 20 and first_settlement.net.wood == -15 and first_settlement.net.gold == first_settlement.orders[0].goldDelta + first_settlement.orders[1].goldDelta, "auto-trade ledger reconciles material and gold changes")
	_check(s_at.chronicles[0].ledger.net.food == led_at.net.food, "auto-trade ledger preserves operating net")
	var treasury: Dictionary = first_settlement.treasury
	_check(treasury.before == 500 and treasury.after == s_at.resources.gold and treasury.change == treasury.after - treasury.before, "auto-trade ledger records actual treasury opening, closing and change")

	# 金币不足跳过买入、库存不足部分卖出
	s_at = _run(s_at, {"type": "SET_AUTO_TRADE", "resource": "food", "mode": "buy", "amount": 100})
	s_at.resources.gold = 0
	s_at.resources.wood = 4
	s_at.pendingEvent = null
	var food_pre_skip := int(s_at.resources.food)
	var led_skip := E.compute_preview_ledger(s_at)
	var preview_skip := E.preview_auto_trades(s_at)
	s_at = _month(s_at)
	_check(int(s_at.resources.food) == maxi(0, food_pre_skip + int(led_skip.net.food)), "auto-trade buy skips safely when treasury lacks gold")
	_check(int(s_at.resources.wood) == 0, "auto-trade sell caps at available stock")
	var second_settlement: Dictionary = s_at.chronicles[0].ledger.autoTradeSettlement
	_check(second_settlement.orders[0].filled == 0 and second_settlement.orders[0].goldDelta == 0 and not second_settlement.orders[0].reason.is_empty(), "auto-trade ledger records unaffordable buy")
	_check(second_settlement.orders[1].filled > 0 and second_settlement.orders[1].filled < second_settlement.orders[1].requested and second_settlement.net.wood == -second_settlement.orders[1].filled, "auto-trade ledger records partial sale")
	_check(preview_skip.estGoldDelta == second_settlement.net.gold and not preview_skip.items[0].ok and preview_skip.items[1].amount == -second_settlement.net.wood, "预估按经营收支、库存和国库依次核算委托")
	var loaded_at: Dictionary = T.deserialize_game_state(T.serialize_game_state(s_at))
	_check(loaded_at.chronicles[0].ledger.autoTradeSettlement == second_settlement, "auto-trade ledger survives save round trip")

	s_at = _run(s_at, {"type": "SET_AUTO_TRADE", "resource": "food", "mode": "none", "amount": 0})
	_check(not s_at.autoTrades.has("food"), "SET_AUTO_TRADE mode none clears standing order")

	var magic := _rich() as Dictionary
	_active(magic, "arcane_spire")
	magic.districts[0].buildings.append({"id":"ex","type":"stock_exchange","level":3,"activeLevel":3,"monthsLeft":0})
	magic = _run(magic, {"type":"SET_AUTO_TRADE","resource":"magicMaterials","mode":"buy","amount":10})
	for bought in [0, 4, 5]:
		magic.magicPurchasedThisMonth = bought
		var before := T.serialize_game_state(magic)
		var estimate := E.preview_auto_trades(magic)
		_check(T.serialize_game_state(magic) == before, "预估不改变库存、行情或已使用额度")
		var settled: Dictionary = _month(magic).chronicles[0].ledger.autoTradeSettlement
		_check(estimate.items[0].amount == 5 - bought and estimate.items[0].amount == settled.orders[0].filled and estimate.estGoldDelta == settled.net.gold, "魔材自动购买按本月剩余额度预估")

	return true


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
	var hist_old = JSON.parse_string(raw)
	hist_old.stocks.iron_arms.erase("history")
	var hist_loaded = T.deserialize_game_state(JSON.stringify(hist_old))
	_check(hist_loaded is Dictionary and hist_loaded.stocks.iron_arms.history == [int(hist_old.stocks.iron_arms.prevPrice)],"legacy stock missing history backfills prevPrice")
	_check(actions.size()==88, "覆盖指令数应为 88，实测 %d" % actions.size())
	return actions.has_all(["EXTEND_CLAIM", "WITHDRAW_CLAIM", "RESPOND_OFFER", "PLAN_MARCH", "SET_PRODUCTION", "RECRUIT_COLONISTS", "MOVE_COLONISTS", "FOUND_COLONY", "DISBAND_COLONISTS", "SPLIT_AT_PORT",
		"BLOCKADE_PORT", "LIFT_BLOCKADE", "BREAK_BLOCKADE", "PATROL_FLEET", "OPEN_SEA_ROUTE", "CLOSE_SEA_ROUTE", "ESCORT_MERCHANT", "RAID_PIRATE_BASE",
		"TRAIN_ADMIRAL", "ASSIGN_ADMIRAL", "RELIEVE_ADMIRAL",
		"BUILD_SHIP", "TRANSFER_SHIPS", "RENAME_FLEET", "FLEET_TACTIC", "REPAIR_FLEET", "BOARD_FLEET", "CANCEL_BOARD", "SAIL_FLEET", "CANCEL_SAIL", "LAND_FLEET", "ESCORT_COLONISTS", "EMBARK_COLONISTS"])

func _regional_trade():
	var trade = T.Commerce
	var s = _game("human",42,"small")
	var id = "caravan-0"
	var p = s.commerce.posts[id]
	var h = C.lookup(s.hexes,p.hexId)
	var buy = {"type":"REGIONAL_TRADE","partner":id,"resource":"coal","mode":"buy","amount":1}
	_check(not h.explored and not trade.known(s,id),"商站须探索")
	_fail(s,buy)
	h.explored = true
	var lane = trade.route(s,trade.network(s),id)
	_check(lane.basic and lane.left == 20,"初始行商接驳")
	var offer = trade.quote(s,id,"coal","buy",lane)
	var paid = _run(s,buy)
	_check(paid.resources.coal == 1 and paid.resources.gold == s.resources.gold-offer.unit and paid.commerce.posts[id].stock.coal == p.stock.coal-1 and paid.commerce.posts[id].cash == p.cash + offer.price,"中立商站购入双边记账")
	_check(trade.route(paid,trade.network(paid),id).left == 18,"购买后沿线共享运力")
	_fail(paid,buy.merged({"amount":10},true))
	_fail(paid,buy.merged({"amount":-1},true))
	_fail(paid,buy.merged({"type":"MARKET_TRADE"},true))
	_check(T.deserialize_game_state(T.serialize_game_state(paid)) == paid,"商路读档保持库存与运力")
	var damaged = paid.duplicate(true)
	damaged.commerce.posts[id].stock.coal = -1
	_check(T.deserialize_game_state(T.serialize_game_state(damaged)) == null,"拒绝负数行商库存")
	var border = _adj_lands(s,h.id)
	s.legions[0].hexId = border.front().id
	_fail(s,{"type":"MOVE_OR_ATTACK_LEGION","legionId":"private","targetHexId":h.id})
	_fail(s,{"type":"JOINT_ATTACK","legionIds":["private","second"],"targetHexId":h.id})
	_fail(s,{"type":"BUILD_OUTPOST","hexId":h.id})
	_check(not H.compute_reachable_hexes(s,s.legions[0]).attack.has(h.id) and H.find_march_path(s,s.legions[0],h.id).is_empty(),"中立行商无攻击路径")
	var order = buy.merged({"type":"REGIONAL_ORDER","amount":5,"budget":offer.unit*2,"low":3,"high":8,"maxPrice":offer.unit,"minPrice":1},true)
	paid = _run(paid,order)
	paid = _month(paid)
	_check(paid.resources.coal == 3 and paid.commerce.used.is_empty(),"月末采购按预算部分交付")
	_check(paid.hexes.filter(func(tile):return tile.ownerId == id).size() == 1,"行商不扩张")
	var nation = paid.factions[0]
	nation.discovered = true
	nation.hasTradePact = true
	var partner = nation.id
	_fail(paid,buy.merged({"partner":partner},true))
	paid.stage = "king"
	_active(paid,"market")
	_active(paid,"trade_center")
	paid = _run(paid,{"type":"MARKET_HUB","partner":_start_id(paid)})
	paid = _run(paid,{"type":"MARKET_UNION","mode":"found"})
	paid = _run(paid,{"type":"MARKET_UNION","mode":"invite","partner":partner})
	_fail(paid,{"type":"MARKET_UNION","mode":"invite","partner":id})
	_check(paid.commerce.leader == "player" and paid.commerce.members == [partner],"联盟创建国主导，行商保持独立")
	var dest = C.lookup(paid.hexes,paid.commerce.posts[partner].hexId)
	dest.occupierId = "raiders"
	_check(trade.route(paid,trade.network(paid),partner).has("error"),"占领贸易中心阻断商路")
	dest.occupierId = null
	paid.commerce.posts[partner].stock.coal = 60
	var route = trade.route(paid,trade.network(paid),partner)
	_check(not route.has("error") and trade.quote(paid,partner,"coal","buy",route).tariff == 0,"共同市场内部免税")
	var contract = order.merged({"partner":partner,"contract":true,"amount":1,"maxPrice":100,"budget":100},true)
	paid = _run(paid,contract)
	paid.pendingEvent = null
	paid = _month(paid)
	_check(paid.resources.coal == 4 and paid.commerce.orders.coal.term == 11,"合同按月交付，不受补货线影响")
	paid = _run(paid,{"type":"REGIONAL_ORDER","resource":"coal","mode":"cancel"})
	paid = _run(paid,{"type":"MARKET_UNION","mode":"leave"})
	_check(paid.commerce.orders.is_empty() and paid.commerce.members.is_empty(),"解除订单与共同市场")
	return true
