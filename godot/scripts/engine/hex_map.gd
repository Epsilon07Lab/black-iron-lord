class_name HexMapEngine
extends RefCounted

const C = preload("constants.gd")
const MAP_COLS: int = 20
const MAP_ROWS: int = 24
# 0.5.2 扩大为 24 行 × 20 列偏移格；玩家起点及周边坐标与旧版一致（轴坐标 3,3）。
const COAST: Array = [
	"...NNNN..NNNNN......",
	".NNNNNNNNNNNNNN.....",
	".NNNNNNNNNNNNNN.....",
	"..NNNNNNNNNNNNN.....",
	"..NNNNNNNNNNNN......",
	"..NNNNNNNNNNN...II..",
	"...NNNNNNNNN...IIII.",
	"....NNNN.NNN...III..",
	".....CCC..N....I.I..",
	"......CCC.....II....",
	".......CC...III.....",
	".......CSSSI........",
	"......SSSSSSSS......",
	"......SSSSSSSSSS....",
	".....SSSSSSSSSSSS...",
	"......SSSSSSSSSSS...",
	"......SSSSSSSSSS....",
	".......SSSSSSSSS....",
	".......SSSSSSSS.....",
	"........SSSSSS......",
	"........SSSSS.......",
	".........SSS........",
	"........SS..........",
	"...................."
]

const NODES: Array = [
	"forest_grove",
	"farmland",
	"iron_mine",
	"village",
	"gold_mine",
	"stone_quarry",
	"silver_mine",
	"mana_crystal",
	"spice_estate",
	"ancient_ruin",
	"fortress",
	"port",
	"city"
]

const ZONES = {"N":"north_continent","C":"central_isthmus","S":"south_continent","I":"islands",".":"ocean"}
const COVER_TERRAINS: Array = ["forest", "mountain", "swamp"]
# Row-major order is also the tie breaker for retreat and pathfinding.
const OFFSETS = [[0,-1],[1,-1],[-1,0],[1,0],[-1,1],[0,1]]

static func hex_id(q: int, r: int) -> String:
	return "%d,%d" % [q,r]

static func hex_distance(a: Dictionary, b: Dictionary) -> int:
	var q = int(a.q) - int(b.q)
	var r = int(a.r) - int(b.r)
	return max(abs(q),abs(r),abs(q+r))

static func get_neighbor_ids(q: int, r: int) -> Array:
	var ids = []
	for pair in OFFSETS: ids.append(hex_id(q+pair[0],r+pair[1]))
	return ids

static func find_hex(hexes: Array, target_id: String) -> Variant:
	var h = C.lookup(hexes,target_id)
	return h if h else null

static func reveal(hexes, center, radius = 2):
	for h in hexes:
		if hex_distance(h,center) <= radius: h.explored = true

static func is_scout_legion(legion: Dictionary, state: Dictionary) -> bool:
	var cmd_id = legion.get("commanderId", null)
	if cmd_id != null and str(cmd_id) == "egg_char_suethekitten":
		var officer := C.lookup(state.get("roster", []), "egg_char_suethekitten")
		if not officer.is_empty() and int(officer.get("injuredMonthsLeft", 0)) == 0:
			return true
	var total := maxi(1, int(legion.get("size", 0)))
	var cav := int(legion.get("units", {}).get("cavalry", 0))
	return int(legion.get("size", 0)) > 0 and cav * 10 >= total * 3

static func compute_player_vision(state: Dictionary) -> Dictionary:
	var hexes: Array = state.get("hexes", [])
	var visible := {}
	var pierced := {}
	var hex_by_id := {}
	for h_var in hexes:
		var h: Dictionary = h_var
		hex_by_id[str(h.get("id", ""))] = h

	var district_by_id := {}
	for d_var in state.get("districts", []):
		var d: Dictionary = d_var
		district_by_id[str(d.get("id", ""))] = d

	var friendly_owners := {}
	for f_var in state.get("factions", []):
		var f: Dictionary = f_var
		if bool(f.get("alive", false)) and (bool(f.get("hasAlliance", false)) or bool(f.get("isVassalOfPlayer", false))):
			friendly_owners[str(f.get("id", ""))] = true

	var sources: Array = []
	for h_var in hexes:
		var h: Dictionary = h_var
		var owner := str(h.get("ownerId", "")) if h.get("ownerId", null) != null else ""
		if owner == "player":
			var r := 1
			var pierce_r := 0
			var did = h.get("districtId", null)
			if did != null and district_by_id.has(str(did)):
				var d: Dictionary = district_by_id[str(did)]
				for b_var in d.get("buildings", []):
					var b: Dictionary = b_var
					if int(b.get("activeLevel", 0)) > 0 and str(b.get("type", "")) in ["city_wall", "arcane_spire", "manor_hall"]:
						r = 2
						pierce_r = 1
						break
			if str(h.get("nodeType", "")) == "fortress":
				r = 2
				pierce_r = 1
			sources.append({"hex": h, "radius": r, "pierce": pierce_r})
		elif friendly_owners.has(owner):
			sources.append({"hex": h, "radius": 1, "pierce": 1})

	for l_var in state.get("legions", []):
		var l: Dictionary = l_var
		if str(l.get("ownerId", "")) != "player" or int(l.get("size", 0)) <= 0:
			continue
		var lhex: Dictionary = hex_by_id.get(str(l.get("hexId", "")), {})
		if lhex.is_empty():
			continue
		var r := 1
		var pierce_r := 0
		var cmd_id = l.get("commanderId", null)
		var sue_active := false
		if cmd_id != null and str(cmd_id) == "egg_char_suethekitten":
			var officer := C.lookup(state.get("roster", []), "egg_char_suethekitten")
			sue_active = not officer.is_empty() and int(officer.get("injuredMonthsLeft", 0)) == 0
		if sue_active:
			r = 3
			pierce_r = 3
		elif is_scout_legion(l, state):
			r = 2
			pierce_r = 2
		sources.append({"hex": lhex, "radius": r, "pierce": pierce_r})

	for h_var in hexes:
		var h: Dictionary = h_var
		var hid := str(h.get("id", ""))
		for src in sources:
			var dist := hex_distance(h, src.hex)
			if dist <= int(src.radius):
				visible[hid] = true
			if dist <= int(src.pierce):
				pierced[hid] = true
		if visible.has(hid):
			var owner := str(h.get("ownerId", "")) if h.get("ownerId", null) != null else ""
			if owner != "player" and str(h.get("terrain", "")) in COVER_TERRAINS and not pierced.has(hid):
				visible.erase(hid)

	return {"visible": visible, "pierced": pierced}

static func get_hex_visibility(hex: Dictionary, vision: Dictionary) -> String:
	var hid := str(hex.get("id", ""))
	if (vision.get("visible", {}) as Dictionary).has(hid):
		return "visible"
	if bool(hex.get("explored", false)):
		return "fog"
	return "unexplored"

static func _terrain(kind,r):
	if r == 0 or r >= COAST.size() - 2: return "tundra"
	match kind:
		"forest_grove": return "forest"
		"stone_quarry","iron_mine": return "mountain"
		"silver_mine","gold_mine","fortress": return "hills"
		"ancient_ruin": return "desert"
		"mana_crystal": return "swamp"
	return "plains"

static func _coastal(q,r):
	for pair in OFFSETS:
		var y = r + pair[1]
		var x = q + pair[0] + (y >> 1)
		if y < 0 or y >= COAST.size() or x < 0 or x >= COAST[y].length() or COAST[y][x] == ".": return true
	return false

static func _place(tiles,x,r,kind,label,owner=null,power=-1):
	var h = tiles[r*COAST[0].length()+x]
	h.nodeType = kind
	h.name = label
	h.ownerId = owner
	h.garrisonPower = C.NODE_YIELDS[kind].baseGarrison if power < 0 else power
	h.terrain = _terrain(kind,r)
	return h

static func generate_world_hexes(race: String, manor_name: String) -> Dictionary:
	return generate_seeded(race,manor_name,{"rngState":42})

static func generate_seeded(_race,manor_name,random):
	var tiles = []
	# COAST 为 MAP_ROWS 行 × MAP_COLS 列偏移格，存储时转为轴坐标。
	for r in COAST.size():
		for x in COAST[r].length():
			var q = x - (r >> 1)
			var zone = ZONES[COAST[r][x]]
			var sea = zone == "ocean"
			var kind = "none" if sea else NODES[floori(C.roll(random)*NODES.size())]
			if kind == "port" and not _coastal(q,r): kind = "farmland"
			var info = C.NODE_YIELDS[kind]
			tiles.append({"id":hex_id(q,r),"q":q,"r":r,"zone":zone,"nodeType":kind,
				"name":"外海" if sea else info.name+"·%d-%d" % [x+1,r+1],
				"terrain":"ocean" if sea else _terrain(kind,r),"ownerId":null,
				"explored":false,"garrisonPower":info.baseGarrison,"districtId":null})
	var start = _place(tiles,4,3,"manor_seat",manor_name,"player",0)
	var village = _place(tiles,5,3,"village","溪畔村","player",0)
	reveal(tiles,start)
	reveal(tiles,village)
	for point in [[4,2,"forest_grove"],[5,2,"iron_mine"],[6,2,"gold_mine"],[3,3,"stone_quarry"],
			[6,3,"mana_crystal"],[4,4,"spice_estate"],[5,4,"ancient_ruin"]]:
		var info = C.NODE_YIELDS[point[2]]
		_place(tiles,point[0],point[1],point[2],info.name,null,mini(20,info.baseGarrison))
	_place(tiles,9,13,"silver_mine","银脊矿场")
	_place(tiles,10,14,"farmland","南境沃土")
	_place(tiles,8,10,"fortress","地峡南关")
	var capitals = {}
	for seat in C.SEATS:
		var kind = "port" if seat[0] == "isles" else "city"
		capitals[seat[0]] = _place(tiles,seat[8],seat[9],kind,seat[1]+"首府",seat[0]).id
	return {"hexes":tiles,"playerStartHexId":start.id,"secondHexId":village.id,"factionCapitals":capitals}
