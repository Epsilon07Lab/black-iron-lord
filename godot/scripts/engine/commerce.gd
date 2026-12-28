extends RefCounted

# 独立行商不参加常规势力的征兵、外交、胜负和扩张循环。
const Lore = preload("../content/world_lore.gd")
const C = preload("constants.gd")
const H = preload("hex_map.gd")
const W = preload("war.gd")
const T = preload("territory.gd")
const ControlSea = preload("sea_control.gd")
const GOODS = ["coal","horses","steel","parts","mithril","cores","food","wood","stone","ironOre","metal","tools","weapons","manaCrystal","herbs"]
const NAMES = ["驼铃集","银帆埠","白鹿驿","星砂市","青松栈","赤岩集"]
const BUNDLE = {"coal":16,"horses":4,"steel":5,"parts":3,"mithril":2,"cores":1,"food":25,"wood":12,"stone":10,"ironOre":15,"metal":8,"tools":6,"weapons":4,"manaCrystal":5,"herbs":8}
const WEIGHT = {"coal":2,"stone":3,"wood":2,"ironOre":2,"horses":3}

static func _post(h: Dictionary, merchant: bool) -> Dictionary:
	return {"hexId":h.id,"neutral":merchant,"stock":BUNDLE.duplicate() if merchant else {},
		"cash":300 if merchant else 0,"index":{},"volume":0,"flow":{}}

static func setup(s: Dictionary) -> void:
	s["commerce"] = {"posts":{},"orders":{},"used":{},"leader":"","members":[],"primary":"","reports":[]}
	var posts: Dictionary = s.commerce.posts
	var tiles := T.hex_index(s)
	var avoid := {}
	for unit in s.legions + s.scouts:
		avoid[unit.get("hexId","")] = true
	for warning in s.raidWarnings:
		if warning is Dictionary: avoid[warning.get("spawnHexId","")] = true
	var origin: Dictionary = tiles.get(s.districts[0].hexId,{}) if not s.districts.is_empty() else {}
	var count := C.WORLD_SIZE_ORDER.find(str(s.worldSize)) + 3
	var choices := []
	for h in s.hexes:
		if h.ownerId == null and h.terrain != "ocean" and h.nodeType == "none" and int(h.garrisonPower) == 0 and not h.get("explored",false) and not h.get("outpost") and not avoid.has(h.id) and not h.get("hasRoad",false):
			choices.append(h)
	# 第一站靠近开局，之后按最大间距布点，不改变世界随机序列。
	for i in count:
		var best := {}
		var top := -100000
		for h in choices:
			var score := -H.hex_distance(h,origin) if i == 0 and not origin.is_empty() else 1000
			for p in posts.values():
				score = mini(score,H.hex_distance(h,tiles[p.hexId]))
			if score > top:
				top = score
				best = h
		if best.is_empty() or (i > 0 and top < 4): break
		choices.erase(best)
		var id := "caravan-" + str(i)
		best.ownerId = id
		best.name = NAMES[i]
		posts[id] = _post(best,true)
		posts[id].stock[GOODS[i]] *= 3
	_sync_nations(s,tiles)
	_produce(s,tiles,true)

static func _sync_nations(s: Dictionary, tiles: Dictionary) -> void:
	var c: Dictionary = s.commerce
	for f in s.factions:
		if f.alive and tiles.has(f.capitalHexId):
			if not c.posts.has(f.id):
				c.posts[f.id] = _post(tiles[f.capitalHexId],false)
				# 叛军等新国家先有空库存，当月贸易才能读到
				for k in GOODS: c.posts[f.id].stock[k] = 0
			c.posts[f.id].hexId = f.capitalHexId
		else:
			c.posts.erase(f.id)
		if not f.alive or f.atWarWithPlayer:
			if c.leader == f.id:
				c.leader = ""
				c.members.clear()
			c.members.erase(f.id)

static func _produce(s: Dictionary, tiles: Dictionary, initial := false) -> void:
	var posts: Dictionary = s.commerce.posts
	var output := {}
	for id in posts:
		if not posts[id].neutral: output[id] = {"food":3}
	for h in tiles.values():
		if not output.has(h.ownerId) or h.get("occupierId") != null: continue
		var k := H.strategic_resource(h)
		if k.is_empty():
			k = str({"forest":"wood","mountain":"stone","plains":"food"}.get(h.terrain,"food"))
		var row: Dictionary = output[h.ownerId]
		row[k] = int(row.get(k,0)) + int(BUNDLE[k])
	for id in posts:
		var p: Dictionary = posts[id]
		var stock: Dictionary = p.stock
		if p.neutral:
			# 每季一批小额补给，售罄后必须等待；其他来源为真实转售。
			if not initial and int(s.turn) % 3 == 0:
				for k in GOODS:
					if int(stock[k]) < int(BUNDLE[k]): stock[k] += maxi(1,int(BUNDLE[k]) / 2)
			continue
		if not initial and int(s.turn) % 3 == 0:
			for key in ["horses","tools","weapons","parts","cores","herbs","metal"]:
				stock[key] = maxi(0,int(stock.get(key,0))-1)
		var flow: Dictionary = output[id]
		for k in GOODS:
			stock[k] = maxi(0,int(stock.get(k,0)) + int(flow.get(k,0)) * (2 if initial else 1) - (2 if k == "food" else 0))
		# 依库存选择产业，缺原料时保留进口需求。
		for recipe in [["ironOre",4,"coal",2,"steel",2],["steel",2,"wood",2,"parts",1],["mithril",1,"manaCrystal",2,"cores",1],["ironOre",2,"wood",1,"tools",1]]:
			if stock[recipe[0]] >= recipe[1] and stock[recipe[2]] >= recipe[3] and stock[recipe[4]] < 12:
				stock[recipe[0]] -= recipe[1]
				stock[recipe[2]] -= recipe[3]
				stock[recipe[4]] += recipe[5]
		p["flow"] = flow
		if not initial and int(s.turn)%3 == 0:
			# 本地采购结算，库存达到一个储备周期后才产生军需收入。
			for key in ["tools","parts","cores"]:
				if int(stock[key]) >= int(BUNDLE[key]):
					stock[key] -= 1
					_pay(s,id,int(C.RESOURCE_MARKET_PRICES[key]))

static func centers(s: Dictionary) -> Array:
	var result := []
	for d in s.districts:
		var h := C.lookup(s.hexes,d.hexId)
		if h.get("ownerId") != "player" or h.get("occupierId") != null: continue
		for b in d.buildings:
			if b.type == "trade_center" and int(b.activeLevel) > 0:
				var site := {"id":d.hexId,"name":d.name,"cap":100 * int(b.activeLevel)}
				if d.hexId == s.commerce.primary: result.push_front(site)
				else: result.append(site)
	return result

static func known(s: Dictionary, id: String) -> bool:
	var p: Dictionary = s.commerce.posts.get(id,{})
	if p.is_empty(): return false
	if p.neutral: return bool(C.lookup(s.hexes,p.hexId).get("explored",false))
	var f := C.lookup(s.factions,id)
	return bool(f.get("alive",false)) and bool(f.get("discovered",false))

static func title(s: Dictionary, id: String) -> String:
	if id == "player": return str(s.manorName)
	var p: Dictionary = s.commerce.posts.get(id,{})
	if p.get("neutral",false): return str(C.lookup(s.hexes,p.hexId).name)
	return str(C.lookup(s.factions,id).get("name","失联"))

# 每次撮合共享一份路网。经过的道路、港口和两端中心分别扣减当月余量。
static func network(s: Dictionary) -> Dictionary:
	var tiles := T.hex_index(s)
	var ports := {}
	var hubs := {}
	for d in s.districts:
		for b in d.buildings:
			if b.type == "trade_port" and int(b.activeLevel) > 0: ports[d.hexId] = true
	for h in s.hexes:
		if h.get("colony") == "sea" and h.ownerId == "player" and h.get("occupierId") == null: ports[h.id] = true
		if h.nodeType == "port" and h.ownerId != null and h.ownerId != "player": ports[h.id] = true
	for id in s.commerce.posts:
		var p: Dictionary = s.commerce.posts[id]
		hubs[p.hexId] = 60 if p.neutral else 100
		if H.is_coastal_hex(tiles[p.hexId],tiles): ports[p.hexId] = true
	var sites := centers(s)
	for site in sites: hubs[site.id] = site.cap
	return {"regions":T.enclaves(s),"tiles":tiles,"ports":ports,"hubs":hubs,"sites":sites,"neighbors":{},"paths":{},
		"embargoes":ControlSea.embargoes(s, "", tiles)}

static func _capacity(net: Dictionary, h: Dictionary) -> int:
	if net.hubs.has(h.id): return int(net.hubs[h.id])
	if net.ports.has(h.id) or h.terrain == "ocean": return 200
	return 60 if h.get("hasRoad",false) else 20

static func _barrier(s: Dictionary, net: Dictionary, here: Dictionary, h: Dictionary, buyer: String, seller: String, blocked: Dictionary) -> String:
	if h.get("occupierId") != null: return "occupied"
	if h.ownerId == "raiders": return "raiders"
	if (here.terrain == "ocean") != (h.terrain == "ocean"):
		var port: String = here.id if h.terrain == "ocean" else h.id
		if net.embargoes.has(port): return "blockade"
		if not net.ports.has(port): return "port"
	if h.ownerId != null and h.ownerId not in [buyer,seller] and not str(h.ownerId).begins_with("caravan-"):
		if h.ownerId == "player" or blocked.has(h.ownerId): return "war"
	if s.commerce.used.has(h.id) and int(s.commerce.used[h.id]) >= _capacity(net,h): return "capacity"
	return ""

static func _path(s: Dictionary, net: Dictionary, origin: String, dest: String, buyer: String, seller: String) -> Array:
	var key := origin + "/" + dest
	if net.paths.has(key):
		var cached: Array = net.paths[key]
		if cached.all(func(hid): return int(s.commerce.used.get(hid,0)) < _capacity(net,net.tiles[hid])): return cached
	var tiles: Dictionary = net.tiles
	var blocked := W.enemies_of(s,buyer)
	blocked.merge(W.enemies_of(s,seller))
	var todo := [origin]
	var prev := {origin:""}
	var i := 0
	while i < todo.size() and not prev.has(dest):
		var here: Dictionary = tiles[todo[i]]
		i += 1
		if not net.neighbors.has(here.id): net.neighbors[here.id] = H.get_neighbor_ids(here.q,here.r)
		for hid in net.neighbors[here.id]:
			if prev.has(hid) or not tiles.has(hid): continue
			if not _barrier(s,net,here,tiles[hid],buyer,seller,blocked).is_empty(): continue
			prev[hid] = here.id
			todo.append(hid)
	var path := []
	if prev.has(dest):
		var cur := dest
		while cur != "":
			path.push_front(cur)
			cur = prev[cur]
	net.paths[key] = path
	return path

static func _report_block(s: Dictionary, net: Dictionary, issue: Dictionary) -> Dictionary:
	var h: Dictionary = net.tiles[issue.id]
	var vision := H.compute_player_vision(s)
	if H.get_hex_visibility(h,vision) != "visible" or (issue.has("sea") and H.get_hex_visibility(net.tiles[issue.sea],vision) == "unexplored"):
		return {"error":"商路中断，沿途视野不足。请派斥候查明路况。"}
	var reason := ""
	match issue.kind:
		"occupied": reason = "地块被占领，解除占领后才能恢复通行。"
		"raiders": reason = "劫掠者封锁道路，须先清剿。"
		"war": reason = "途经交战方领土，商队无法借道。"
		"blockade": reason = "港口遭到封锁，须先解围或换用其他通航港口。"
		"port":
			reason = "沿岸缺少可用港口。"
			reason += "请在当地建成贸易港。" if h.ownerId == "player" else "请接通设有港口的海岸。"
		"capacity":
			var cap := _capacity(net,h)
			reason = "本月运力已用尽（%d/%d），下月恢复。" % [int(s.commerce.used[h.id]),cap]
			if cap == 20 and h.ownerId == "player": reason += "修筑官道可提高运力。"
	return {"error":"%s（%s）· %s" % [h.name,h.id,reason],"blockedHexId":h.id}

# 只有玩家的所有正常商路均失败时才诊断。按阻断数分层，从所有可选起点扩散，
# 标出一条所需修复最少的通路上首个断点。诊断结果绝不写入可交易路径缓存。
static func _diagnose(s: Dictionary, net: Dictionary, sites: Array, seller: String) -> Dictionary:
	var dest: String = s.commerce.posts[seller].hexId
	var blocked := W.enemies_of(s,"player")
	blocked.merge(W.enemies_of(s,seller))
	var wave := {}
	var pending := {}
	var seen := {}
	for site in sites:
		var h: Dictionary = net.tiles[site.id]
		var kind := _barrier(s,net,h,h,"player",seller,blocked)
		if kind.is_empty(): wave[h.id] = {}
		else: pending[h.id] = {"id":h.id,"kind":kind}
	while not wave.is_empty() or not pending.is_empty():
		if wave.is_empty():
			wave = pending
			pending = {}
		var todo := wave.keys()
		var i := 0
		while i < todo.size():
			var here: Dictionary = net.tiles[todo[i]]
			i += 1
			seen[here.id] = true
			var first: Dictionary = wave[here.id]
			if here.id == dest and not first.is_empty(): return _report_block(s,net,first)
			for hid in H.get_neighbor_ids(here.q,here.r):
				if seen.has(hid) or wave.has(hid) or not net.tiles.has(hid): continue
				var h: Dictionary = net.tiles[hid]
				var kind := _barrier(s,net,here,h,"player",seller,blocked)
				if kind.is_empty():
					pending.erase(hid)
					wave[hid] = first
					todo.append(hid)
				elif not pending.has(hid):
					var issue := {"id":hid,"kind":kind}
					if kind in ["port", "blockade"]:
						issue.id = here.id if h.terrain == "ocean" else hid
						issue["sea"] = hid if h.terrain == "ocean" else here.id
					pending[hid] = issue if first.is_empty() else first
		wave = {}
	return {"error":"商路不通，请检查贸易中心与目标市场之间的陆路和海港。"}

static func route(s: Dictionary, net: Dictionary, id: String, source := "player") -> Dictionary:
	var c: Dictionary = s.commerce
	if not c.posts.has(id) or (source == "player" and not known(s,id)): return {"error":"尚未发现该市场"}
	var p: Dictionary = c.posts[id]
	if W.at_war(s,source,id) or (source == "player" and C.lookup(s.factions,id).get("atWarWithPlayer",false)): return {"error":"交战中，商路关闭"}
	var sites: Array = net.sites
	var basic := false
	if source != "player":
		sites = [{"id":c.posts[source].hexId,"name":source}]
	elif sites.is_empty():
		if not p.neutral:
			for d in s.districts:
				var h: Dictionary = net.tiles[d.hexId]
				if h.get("occupierId") != null and d.buildings.any(func(b): return b.type == "trade_center" and b.activeLevel > 0):
					return _report_block(s,net,{"id":d.hexId,"kind":"occupied"})
			return {"error":"须建成贸易中心才能开通国家商路"}
		basic = true
		if not s.districts.is_empty(): sites = [{"id":s.districts[0].hexId,"name":"行商接驳"}]
	for site in sites:
		if net.tiles[site.id].get("occupierId") != null: continue
		var path := _path(s,net,site.id,p.hexId,source,id)
		if path.is_empty(): continue
		var left := 10000
		var sea := false
		var distance := 0.0
		var transit := {}
		for hid in path:
			var h: Dictionary = net.tiles[hid]
			left = mini(left,_capacity(net,h)-int(c.used.get(hid,0)))
			if h.terrain == "ocean": sea = true
			if h.ownerId != null and h.ownerId not in [id,source] and not str(h.ownerId).begins_with("caravan-") and not (source == "player" and h.ownerId in c.members):
				transit[h.ownerId] = true
			distance += 0.3 if h.terrain == "ocean" else (0.5 if h.get("hasRoad",false) else 1.0)
		if left > 0:
			var extra := int(T.ENCLAVE_FREIGHT.get(net.regions.get(site.id, ""), 0))
			return {"path":path,"left":left,"from":site.name,"enclaveFee":extra,"sea":sea,"transit":transit.keys(),"basic":basic,"distance":distance}
	if source == "player": return _diagnose(s,net,sites,id)
	return {"error":"没有可用商路，检查占领、港口与本月运力"}

static func _cash(s: Dictionary, id: String) -> int:
	if id == "player": return int(s.resources.gold)
	if s.commerce.posts[id].neutral: return int(s.commerce.posts[id].cash)
	return int(C.lookup(s.factions,id).treasury)

static func _pay(s: Dictionary, id: String, delta: int) -> void:
	if id == "player": s.resources.gold += delta
	elif s.commerce.posts[id].neutral: s.commerce.posts[id].cash += delta
	else:
		var f := C.lookup(s.factions,id)
		f.treasury += delta

static func _reserve(p: Dictionary, k: String) -> int:
	if p.neutral: return 0
	return maxi(1,int(BUNDLE[k])/3)

static func _offer(p: Dictionary, k: String) -> int:
	var n := int(p.stock[k])
	if p.neutral: return n
	var target := int(BUNDLE[k])
	var surplus := int(p.flow.get(k,0)) - (2 if k == "food" else 0)
	return clampi(surplus + ceili((n-target)*0.25),0,maxi(0,n-_reserve(p,k)))

static func quote(s: Dictionary, id: String, k: String, mode: String, lane: Dictionary, source := "player") -> Dictionary:
	if lane.has("error"): return lane
	var c: Dictionary = s.commerce
	var p: Dictionary = c.posts[id]
	var buy: bool = mode == "buy"
	var weight := int(WEIGHT.get(k,1))
	var member: bool = id in c.members and (source == "player" or source in c.members)
	var pact: bool = source == "player" and C.lookup(s.factions,id).get("hasTradePact",false)
	var base := int(C.RESOURCE_MARKET_PRICES[k])
	var index := int(p.index.get(k,100))
	var ratio := float(p.stock[k])/float(BUNDLE[k])
	var factor := clampf(1.15 - 0.15*ratio,0.75,1.4)
	var price := maxi(1,roundi(base*index*0.01*factor))
	var freight := ceili(float(lane.distance)*0.055*weight) + int(lane.basic) + int(lane.get("enclaveFee", 0))
	var tariff := 0 if member or pact else ceili(0.10*price)
	var fees: int = freight + tariff + lane.transit.size()
	var unit: int = price + fees if buy else price - fees
	var n := mini(int(lane.left)/weight,_offer(p,k) if buy else maxi(0,int(BUNDLE[k])*3-int(p.stock[k])))
	if buy:
		n = mini(n,_cash(s,source)/unit)
	else:
		n = mini(n,mini(int(s.resources[k]),_cash(s,id)/price))
	if unit <= 0: n = 0
	return {"max":n,"price":price,"fees":fees,"tariff":tariff,"unit":unit,"weight":weight,"index":index,"member":member}

static func _fill(s: Dictionary, id: String, k: String, mode: String, n: int, lane: Dictionary, q: Dictionary, source := "player") -> void:
	var c: Dictionary = s.commerce
	var p: Dictionary = c.posts[id]
	var home: Dictionary = s.resources if source == "player" else c.posts[source].stock
	var sign_n := n if mode == "buy" else -n
	home[k] += sign_n
	p.stock[k] -= sign_n
	_pay(s,source,-sign_n*int(q.unit))
	_pay(s,id,sign_n*int(q.price))
	for through in lane.transit:
		_pay(s,through,n)
	if q.member:
		var fee := int(q.price)*n/100
		_pay(s,id if mode == "buy" else source,-fee)
		_pay(s,c.leader,fee)
	for hid in lane.path:
		c.used[hid] = int(c.used.get(hid,0)) + n*int(q.weight)
	p.volume += n

static func _number(v: Variant) -> bool:
	return v is int and v >= 0 and v <= 1000000

static func _order_ok(a: Dictionary) -> bool:
	for key in ["low","high","maxPrice","minPrice","budget","amount"]:
		if not _number(a.get(key)): return false
	return a.amount > 0 and a.high >= a.low and a.mode in ["buy","sell"] and a.partner is String

static func action(s: Dictionary, a: Dictionary):
	var c: Dictionary = s.commerce
	var id := str(a.get("partner",""))
	var k := str(a.get("resource",""))
	var mode := str(a.get("mode",""))
	if a.type == "MARKET_HUB":
		for site in centers(s):
			if site.id == id:
				c.primary = id
				return "主要贸易中心迁至" + str(site.name)
		return {"error":"该贸易中心尚未运行"}
	if a.type == "MARKET_UNION":
		if mode == "leave" and c.leader != "":
			c.leader = ""
			c.members.clear()
			return "退出共同市场"
		if centers(s).is_empty(): return {"error":"需要贸易中心"}
		if mode == "found":
			if c.leader != "" or s.stage not in ["king","emperor"]: return {"error":"独立王国或帝国才能建立贸易联盟"}
			c.leader = "player"
			return "建立贸易联盟，本国为共同市场主导国"
		if c.leader == "player" and mode == "remove" and id in c.members:
			c.members.erase(id)
			return "解除共同市场成员资格"
		var f := C.lookup(s.factions,id)
		if f.is_empty() or not known(s,id) or f.atWarWithPlayer or not (f.hasTradePact or f.hasAlliance or f.isVassalOfPlayer):
			return {"error":"须先签订通商、结盟或建立附庸关系"}
		if mode == "join" and c.leader == "" and f.tier in ["kingdom","empire"]:
			c.leader = id
		elif mode != "invite" or c.leader != "player" or id in c.members:
			return {"error":"只有创建国可邀请新成员"}
		c.members.append(id)
		return title(s,id) + "与我国组成共同市场"
	if k not in GOODS: return {"error":"无效商品"}
	if a.type == "REGIONAL_ORDER" and mode == "cancel":
		c.orders.erase(k)
		return "取消地区贸易订单"
	if mode not in ["buy","sell"] or not _number(a.get("amount")) or a.amount == 0:
		return {"error":"无效贸易方向或数量"}
	if not known(s,id): return {"error":"尚未发现该市场"}
	if a.type == "REGIONAL_ORDER":
		if not _order_ok(a): return {"error":"库存上下限、价格或预算无效"}
		c.orders[k] = {"partner":id,"mode":mode,"low":a.low,"high":a.high,"budget":a.budget,"amount":a.amount,"maxPrice":a.maxPrice,"minPrice":a.minPrice}
		if a.get("contract",false) == true:
			var f := C.lookup(s.factions,id)
			if mode != "buy" or not (id in c.members or f.get("hasTradePact",false)): return {"error":"长期采购须有通商条约或共同市场"}
			var q := quote(s,id,k,mode,route(s,network(s),id))
			if q.has("error"): return q
			if q.max < a.amount or q.unit > a.maxPrice or a.budget < a.amount*q.unit: return {"error":"合同数量、限价或预算超出当前可交付范围"}
			c.orders[k]["term"] = 12
			c.orders[k]["fixed"] = q.price
			return "已签订十二个月的定价采购合同，运费另计"
		return "已登记月末订单，交付后下月可用"
	var lane := route(s,network(s),id)
	var q := quote(s,id,k,mode,lane)
	if q.has("error"): return q
	if a.amount > q.max: return {"error":"库存、资金或运力不足，本次最多 %d" % q.max}
	_fill(s,id,k,mode,a.amount,lane,q)
	return "%s · %s %d 单位，结算 %d 金" % [title(s,id),"购入" if mode == "buy" else "售出",a.amount,a.amount*q.unit]

static func _auto(s: Dictionary, net: Dictionary, notes: Array) -> void:
	var keys: Array = s.commerce.orders.keys()
	keys.sort_custom(func(a,b): return s.commerce.orders[a].has("term") and not s.commerce.orders[b].has("term"))
	for k in keys:
		var label := str(Lore.RESOURCE_LORE[k].name)
		var o: Dictionary = s.commerce.orders[k]
		var fixed := o.has("term")
		if fixed:
			o.term -= 1
			if o.term == 0: s.commerce.orders.erase(k)
		var stock := int(s.resources[k])
		var buy: bool = o.mode == "buy"
		if (buy and not fixed and stock >= o.low) or (not buy and stock <= o.high): continue
		var lane := route(s,net,o.partner)
		if lane.has("error"):
			notes.append("%s 订单暂停 · %s" % [label,lane.error])
			continue
		var q := quote(s,o.partner,k,o.mode,lane)
		if fixed:
			q.price = o.fixed
			q.unit = o.fixed + q.fees
			q.max = mini(int(lane.left)/int(q.weight),mini(_offer(s.commerce.posts[o.partner],k),int(s.resources.gold)/int(q.unit)))
		var n := mini(q.max,o.amount if fixed else mini(o.amount,o.high-stock if buy else stock-o.high))
		if buy: n = mini(n,int(o.budget)/int(q.unit))
		if n <= 0 or (buy and q.unit > o.maxPrice) or (not buy and q.unit < o.minPrice):
			notes.append("%s 未成交 · 核对限价、预算、货源与运力" % label)
			continue
		_fill(s,o.partner,k,o.mode,n,lane,q)
		notes.append("%s · %s %s ×%d，%d 金" % [title(s,o.partner),"购入" if buy else "售出",label,n,n*q.unit])

static func _prices(s: Dictionary) -> void:
	var c: Dictionary = s.commerce
	for id in c.posts:
		var p: Dictionary = c.posts[id]
		for k in GOODS:
			var group: Array = c.members if id in c.members else [id]
			var supply := 0
			var demand := 0
			for peer in group:
				if not c.posts.has(peer): continue
				supply += int(c.posts[peer].stock[k])
				demand += int(BUNDLE[k])
			if id in c.members:
				var o: Dictionary = c.orders.get(k,{})
				if o.get("mode") == "buy" and s.resources[k] < o.low:
					demand += mini(o.amount,o.high-s.resources[k])
				if o.get("mode") == "sell": supply += maxi(0,mini(o.amount,s.resources[k]-o.high))
			var target := clampf(sqrt(float(demand)/maxi(1,supply))*100,40,400)
			p.index[k] = roundi(0.75*int(p.index.get(k,100))+0.25*target)

static func _npc_trade(s: Dictionary, net: Dictionary) -> void:
	var c: Dictionary = s.commerce
	var ids: Array = c.posts.keys()
	for i in ids.size():
		var buyer: String = ids[i]
		var p: Dictionary = c.posts[buyer]
		if p.neutral or _cash(s,buyer) <= 50: continue
		var need := ""
		for j in GOODS.size():
			var k: String = GOODS[(int(s.turn)+i+j)%GOODS.size()]
			if int(p.stock[k]) < _reserve(p,k):
				need = k
				break
		if need == "": continue
		var suppliers := []
		for id in ids:
			if id != buyer and _offer(c.posts[id],need)>0:
				var d := H.hex_distance(net.tiles[p.hexId],net.tiles[c.posts[id].hexId])
				var priority := 0 if buyer in c.members and id in c.members else 100
				suppliers.append({"id":id,"cost":priority+d+int(c.posts[id].index.get(need,100))/10})
		suppliers.sort_custom(func(a,b): return a.cost < b.cost)
		for entry in suppliers:
			var lane := route(s,net,entry.id,buyer)
			var q := quote(s,entry.id,need,"buy",lane,buyer)
			if q.has("error") or q.max < 1 or q.unit > _cash(s,buyer)-40: continue
			_fill(s,entry.id,need,"buy",1,lane,q,buyer)
			break

static func step(s: Dictionary) -> Array:
	var c: Dictionary = s.commerce
	_sync_nations(s,T.hex_index(s))
	var net := network(s)
	var notes := []
	_auto(s,net,notes)
	_npc_trade(s,net)
	_prices(s)
	_produce(s,net.tiles)
	c.used.clear()
	c.reports = notes
	return notes

static func valid(s: Dictionary) -> bool:
	var c: Variant = s.get("commerce")
	if not c is Dictionary or not c.has_all(["posts","orders","used","leader","members","primary","reports"]): return false
	if not (c.posts is Dictionary and c.orders is Dictionary and c.used is Dictionary and c.members is Array and c.reports is Array and c.primary is String): return false
	if c.leader not in ["","player"] and c.leader not in c.members: return false
	for id in c.members:
		if not c.posts.has(id) or C.lookup(s.factions,id).is_empty(): return false
	for v in c.used.values():
		if not _number(v): return false
	for k in c.orders:
		if k not in GOODS or not c.orders[k] is Dictionary or not c.orders[k].has_all(["partner","mode"]) or not _order_ok(c.orders[k]): return false
		var order: Dictionary = c.orders[k]
		if order.has("term") and (not _number(order.term) or order.term not in range(1,13) or not _number(order.get("fixed")) or order.fixed == 0 or order.mode != "buy"): return false
	for id in c.posts:
		var p: Variant = c.posts[id]
		if not p is Dictionary or not p.has_all(["neutral","stock","index","hexId","cash","volume"]): return false
		if not (p.stock is Dictionary and p.index is Dictionary and p.neutral is bool and p.hexId is String and p.cash is int and p.cash >= 0 and p.volume is int): return false
		var h := C.lookup(s.hexes,p.hexId)
		if h.is_empty(): return false
		if p.neutral:
			if not id.begins_with("caravan-") or h.ownerId != id or h.get("occupierId") != null or h.terrain == "ocean": return false
		elif not p.get("flow") is Dictionary or C.lookup(s.factions,id).is_empty(): return false
		for k in GOODS:
			if not p.stock.get(k) is int or p.stock[k] < 0 or not _number(p.index.get(k,100)) or not _number(p.get("flow",{}).get(k,0)): return false
	return true
