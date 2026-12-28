extends SceneTree

const Trade = preload("../scripts/engine/commerce.gd")
var failures := 0
var located := ""

func _initialize() -> void:
	_verify.call_deferred()

func _check(value: bool, description: String) -> void:
	if not value:
		failures += 1
		push_error(description)

func _tile(q: int, r: int, owner = null) -> Dictionary:
	return {"q":q,"r":r,"id":HexMapEngine.hex_id(q,r),"ownerId":owner,"terrain":"plains",
		"explored":true,"name":"商道","nodeType":"none"}

func _lane(s: Dictionary) -> Dictionary:
	return Trade.route(s,Trade.network(s),"caravan-0")

func _verify() -> void:
	var home := _tile(0,0,"player")
	var pass_tile := _tile(1,0)
	var market := _tile(2,0,"caravan-0")
	var s := {"hexes":[home,pass_tile,market],"districts":[{"id":"home","hexId":home.id,"buildings":[]}],
		"factions":[],"stage":"manor_lord","commerce":{"posts":{"caravan-0":{"neutral":true,"hexId":market.id}},
		"used":{},"leader":"","orders":{},"reports":[],"members":[]}}
	_check(_lane(s).get("left") == 20,"普通陆路无需官道")
	home["hasRoad"] = true
	s.commerce.used[pass_tile.id] = 20
	var full := _lane(s)
	_check(full.get("blockedHexId") == pass_tile.id and "运力" in full.error,"定位本月运力用尽的地块")
	var panel := ExchangePanel.new()
	root.add_child(panel)
	panel.trade_block_requested.connect(func(id: String, reason: String):
		if reason == full.error: located = id)
	panel.open_market("caravan-0")
	panel.update_view(s)
	var locate := panel.find_child("LocateTradeBlock",true,false) as Button
	if locate != null: locate.pressed.emit()
	_check(located == pass_tile.id,"交易所发出地图定位请求")
	panel.queue_free()
	pass_tile["hasRoad"] = true
	_check(_lane(s).get("left") == 40,"官道提高运力后恢复商路")
	s.commerce.used.clear()
	pass_tile["occupierId"] = "raiders"
	var occupied := _lane(s)
	_check(occupied.get("blockedHexId") == pass_tile.id and "占领" in occupied.error,"占领阻断陆路")
	s.hexes.append_array([_tile(0,1),_tile(1,1)])
	_check(_lane(s).has("path"),"存在可通行绕路时不报错")
	s.hexes.resize(3)
	pass_tile.terrain = "forest"
	var fog := _lane(s)
	_check(not fog.has("blockedHexId") and "占领" not in fog.error,"迷雾中不泄露占领情报")
	pass_tile.occupierId = null
	pass_tile.terrain = "ocean"
	var coast := _lane(s)
	_check(coast.get("blockedHexId") == home.id and "港口" in coast.error,"缺港时指向陆地")
	home["colony"] = "sea"
	_check(_lane(s).get("sea") == true,"殖民港启用后可通航")
	s.factions.append({"id":"foe", "alive":true, "atWarWithPlayer":true})
	s["fleets"] = [{"ownerId":"foe", "hexId":pass_tile.id, "blockadeHexId":home.id,
		"ships":[{"type":"sloop", "hp":100}, {"type":"ballista", "hp":100}]}]
	var embargo := _lane(s)
	_check(embargo.get("blockedHexId") == home.id and "封锁" in embargo.get("error", ""), "海上封锁指向受阻的港口")
	s.hexes.append_array([_tile(0,1),_tile(1,1)])
	_check(_lane(s).get("sea") == false, "港口受阻时仍可由陆路绕行")
	s.hexes.resize(3)
	s.fleets.clear()
	_check(_lane(s).get("sea") == true, "解除封锁恢复海运")
	print("Trade block checks: ",failures," failures")
	quit(1 if failures else 0)
