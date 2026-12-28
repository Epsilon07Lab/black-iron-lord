extends SceneTree
## 用临时战役检查探索、遮挡、翻阅与看海。实窗运行，可在 -- 后传截图目录。
const Layout = preload("res://scripts/map/sea_chart_layout.gd")
const Art = preload("res://scripts/map/sea_chart_art.gd")
const Lore = preload("res://scripts/map/sea_chart_lore.gd")
var failed := false
var view: HexMapView


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> bool:
	if not ok:
		failed = true
		push_error(why)
	return ok


func _shot(file: String) -> void:
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	if not OS.get_cmdline_user_args().is_empty():
		var path := OS.get_cmdline_user_args()[0].path_join(file + ".png")
		_check(root.get_texture().get_image().save_png(path) == OK, "截图失败 " + file)


func _click(at: Vector2) -> void:
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = at
		click.global_position = at
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		root.push_input(click, true)


func _verify_layout(state: Dictionary) -> void:
	var plan := Layout.build(state.seed, state.hexes)
	var reverse: Array = state.hexes.duplicate()
	reverse.reverse()
	_check(plan == Layout.build(state.seed, reverse), "海图落点依赖数组顺序")
	var tiles := HexMapEngine.index_hexes(state.hexes)
	var unique := {}
	for qr: Vector2i in plan:
		var item: Dictionary = plan[qr]
		_check(tiles[HexMapEngine.hex_id(qr.x, qr.y)].terrain == "ocean", "插画上岸")
		_check(Layout.HABITATS.has(item.region) and item.sprite < Lore.ENTRIES.size(), "未登记的插画")
		if Art.is_legend(item.sprite):
			_check(not unique.has(item.sprite), "同一只传说海兽出现两次")
			unique[item.sprite] = true
	_check(unique.size() in [1, 2, 3], "标准战役未出现适量传说海兽")
	for sprite in Lore.ENTRIES.size():
		var rect := Art.region(sprite)
		_check(Rect2(Vector2.ZERO, Art.sheet(sprite).get_size()).encloses(rect), "取图越界 " + str(sprite))
		_check(not Lore.ENTRIES[sprite].story.is_empty(), "缺少见闻 " + str(sprite))


func _campaign() -> void:
	var state := TurnEngine.create_new_game({"seed":75, "worldSize":"small"})
	var original := hash(state)
	_verify_layout(state)
	view.update_view(state, state.districts[0].hexId, true)
	var canvas := view._canvas
	var sea := canvas.art.sea
	await _shot("coast")
	if not _check(not sea.marks.is_empty(), "沿岸样本没有可探索的插画"): return
	var water := {}
	for h: Dictionary in state.hexes:
		if h.terrain != "ocean": continue
		if h.explored or canvas.vision_visible.has(h.id):
			water[Vector2i(h.q, h.r)] = h.id
		else:
			_check(sea.entry(h.id).is_empty(), "未探索海格泄露见闻")
	var qr: Vector2i = sea.marks.keys()[0]
	var id: String = water[qr]
	var initial: Dictionary = sea.marks.duplicate(true)
	var item: Dictionary = sea.entry(id)
	var entry: Dictionary = Lore.ENTRIES[item.sprite]
	var mock := {"vision_visible":{}, "legions_by_hex":{}, "merchants_by_hex":{}, "map_seed":state.seed}
	sea.update_chart(mock, water, {id:true})
	_check(sea.marks == initial, "迷雾中敌船改变图案")
	mock.merchants_by_hex[id] = [{}]
	sea.update_chart(mock, water)
	_check(not sea.marks.has(qr), "己方商船旗号下仍有插画")
	mock.merchants_by_hex.clear()
	mock.vision_visible[id] = true
	sea.update_chart(mock, water, {id:true})
	_check(not sea.marks.has(qr) and sea.entry(id) == item, "舰船未遮住插画或抹去已有见闻")
	sea.update_chart(canvas, water)
	_check(sea.marks == initial, "船只离开后未归位")
	canvas.center_on_hex(canvas.hex_by_id[id])
	await _shot("near")
	var point := canvas.focus_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	_check(entry.name in view._tile_hover_summary.text and not view._tile_hover_detail.visible, "初次悬停应只显示图名")
	await create_timer(1.65).timeout
	await _shot("hover")
	_check(entry.story in view._tile_hover_detail.text and "补给影响" in view._tile_hover_detail.text, "海图详情缺少传说或补给说明")
	_check(canvas.focus_rect().encloses(view._tile_hover_panel.get_global_rect()), "海图提示超出舆图")
	_click(point)
	await _shot("note")
	_check(view._selected_hex_id == id, "插画截获了选格")
	var open := view._drawer_body.find_child("BrowseSeaChart", true, false) as Button
	if not _check(open != null and open.is_visible_in_tree(), "海格缺少图文入口"): return
	_click(open.get_global_rect().get_center())
	await _shot("journal")
	var book := view.find_child("SeaChartBook", true, false)
	if not _check(book != null and book.is_visible_in_tree(), "见闻册没有打开"): return
	_check(book.find_children("SeaStamp_*", "Button", true, false).size() == sea.discoveries().size(), "图鉴显示了未探索物种或重复条目")
	_check(book.find_child("SeaChartStory", true, false).text == entry.story, "未打开选中图样的见闻")
	var close: Button = book.find_child("CloseSeaChart", true, false)
	_click(close.get_global_rect().get_center())
	_check(not book.is_visible_in_tree() and view._selected_hex_id == id, "合上图鉴改变当前选格")
	sea.update_chart(mock, {})
	view._view_menu.get_popup().id_pressed.emit(6)
	await _shot("empty")
	book = view.find_child("SeaChartBook", true, false)
	_check(book.find_children("SeaStamp_*", "Button", true, false).is_empty() and not book.find_child("LocateSeaChart", true, false), "空白海图仍能定位")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	_check(not book.is_visible_in_tree(), "Esc 未合上空白海图")
	sea.update_chart(canvas, water)
	view._set_map_layer("resource")
	await process_frame
	_check(not canvas.art.visible and not view._drawer_body.find_child("SeaChartNote", true, false), "专题层残留海图插画")
	view._set_map_layer("terrain")
	_check(sea.marks == initial and hash(state) == original, "浏览海图改写了战役或改变落点")
	var voyage := TurnEngine.create_new_game({"worldSize":"medium", "seed":1851})
	view.update_view(voyage, voyage.districts[0].hexId, true)
	view._view_menu.get_popup().id_pressed.emit(6)
	book = view.find_child("SeaChartBook", true, false)
	_check(not sea.discoveries().has(Art.WHITE_WHALE) and not book.find_child("Doubloon", true, false), "未探索白鲸海域时泄露了彩蛋")
	view._hide_unit_reference()


func _observer() -> void:
	var state := TurnEngine.create_new_game({"worldSize":"huge", "seed":75, "observer":true})
	var original := hash(state)
	view.use_observer_layout()
	view.update_view(state, "", true)
	view.show_world()
	await _shot("world")
	var canvas := view._canvas
	var sea := canvas.art.sea
	_check(not sea._glints.is_processing(), "全图仍刷新远处的微小动效")
	_check(not sea.discoveries().has(Art.WHITE_WHALE), "普通种子不应固定出现白鲸")
	var legends := []
	for item: Dictionary in sea.marks.values():
		if Art.is_legend(item.sprite): legends.append(item)
	if not _check(legends.size() == 3, "看海大图缺少传奇海兽"): return
	for mark: Dictionary in legends:
		canvas.center_on_hex(canvas.hex_by_id[mark.id])
		canvas.adjust_zoom(2.45 * IronTheme.ui_scale / canvas.zoom_level)
		await _shot("legend_%d" % mark.sprite)
	# 海兽横跨数格。邻格预览也应淡出大图和动效，撤销后恢复。
	var tile: Dictionary = canvas.hex_by_id[legends.back().id]
	var neighbors := HexMapEngine.get_neighbor_ids(tile.q, tile.r)
	canvas.draft_route = [neighbors[0], neighbors[1]]
	canvas.queue_redraw()
	await _shot("route")
	_check(not sea.has_illustration(tile) and legends.back() not in sea._glints._nearby, "航线穿过大图边缘时插画没有避让")
	canvas.draft_route = []
	canvas.queue_redraw()
	await _shot("resumed")
	_check(sea.has_illustration(tile), "撤销航线后未恢复海图")
	_check(sea._glints.is_processing(), "近景中未启用动效")
	var popup := view._view_menu.get_popup()
	popup.id_pressed.emit(5)
	_check(not sea.motion_enabled and not sea._glints.is_visible_in_tree() and not sea._glints.is_processing(), "无法关闭海图动效")
	popup.id_pressed.emit(5)
	_check(sea.motion_enabled and sea._glints.is_processing(), "无法恢复海图动效")
	popup.id_pressed.emit(6)
	await _shot("gallery")
	var book := view.find_child("SeaChartBook", true, false)
	if not _check(book != null and book.is_visible_in_tree(), "看海无法翻阅"): return
	for mark: Dictionary in legends:
		var stamp: Button = book.find_child("SeaStamp_%d" % mark.sprite, true, false)
		_click(stamp.get_global_rect().get_center())
		_check(book.find_child("SeaChartName", true, false).text == Lore.ENTRIES[mark.sprite].name, "翻页没有更新标题")
	_check(root.get_visible_rect().encloses(book.get_global_rect()), "见闻超出窗口")
	_click(Vector2(8, 8))
	_check(not book.is_visible_in_tree() and hash(state) == original, "看海翻阅改动世界")
	view.show_world()
	var before := canvas.capture_view()
	var selection := view._selected_hex_id
	popup.id_pressed.emit(6)
	await _shot("catalog")
	book = view.find_child("SeaChartBook", true, false)
	var locate: Button = book.find_child("LocateSeaChart", true, false)
	var target: String = book._location
	_click(locate.get_global_rect().get_center())
	await _shot("located")
	_check(canvas._pick_hex_at(canvas.focus_rect().get_center()) == target, "定位未对准插画")
	_check(not book.is_visible_in_tree() and view._return_button.visible, "定位后没有返回入口")
	_click(view._return_button.get_global_rect().get_center())
	_check(canvas.capture_view() == before and view._selected_hex_id == selection and hash(state) == original, "返回原视角时丢失镜头、改变选格或世界")


func _doubloon() -> void:
	var state := TurnEngine.create_new_game({"worldSize":"medium", "seed":1851, "observer":true})
	var original := hash(state)
	view.update_view(state, "", true)
	view.show_world()
	var canvas := view._canvas
	var sea := canvas.art.sea
	var whales := sea.marks.values().filter(func(m: Dictionary) -> bool: return m.sprite == Art.WHITE_WHALE)
	if not _check(whales.size() == 1, "特殊种子应有且仅有一头白鲸"): return
	view._view_menu.get_popup().id_pressed.emit(6)
	await _shot("catalog_1851")
	var book := view.find_child("SeaChartBook", true, false)
	if not _check(book != null and book.is_visible_in_tree(), "特殊种子的见闻册没有打开"): return
	var coin := book.find_child("Doubloon", true, false) as TextureButton
	if not _check(coin != null and not coin.is_visible_in_tree(), "其他见闻提前显示金币"): return
	var whale := book.find_child("SeaStamp_%d" % Art.WHITE_WHALE, true, false) as Button
	if not _check(whale != null, "见闻册没有收录已发现的白鲸"): return
	_click(whale.get_global_rect().get_center())
	await _shot("doubloon")
	if not _check(coin.is_visible_in_tree(), "白鲸页缺少金币"): return
	var story := book.find_child("SeaChartStory", true, false) as Label
	var title := book.find_child("SeaChartName", true, false) as Label
	var entry: Dictionary = Lore.ENTRIES[Art.WHITE_WHALE]
	_click(coin.get_global_rect().get_center())
	await _shot("doubloon_back")
	_check(title.text == entry.reverse.name and story.text == entry.reverse.story, "金币背面没有隐藏见闻")
	_click(coin.get_global_rect().get_center())
	_check(title.text == entry.name and story.text == entry.story, "翻回金币后没有恢复原文")
	_click(coin.get_global_rect().get_center())
	var first := book.find_children("SeaStamp_*", "Button", true, false)[0] as Button
	_click(first.get_global_rect().get_center())
	_check(not coin.is_visible_in_tree(), "切页后残留金币")
	_click(whale.get_global_rect().get_center())
	_check(not coin.button_pressed and story.text == entry.story, "重新翻阅时未从正面开始")
	_click(book.find_child("LocateSeaChart", true, false).get_global_rect().get_center())
	await _shot("white_whale")
	_check(canvas._pick_hex_at(canvas.focus_rect().get_center()) == whales[0].id, "白鲸定位错误")
	_check(hash(state) == original, "金币改变了战役状态")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("请在 GL Compatibility 实窗验证海图")
		quit(1)
		return
	var retina := OS.get_environment("BLACK_IRON_CHART_RETINA") == "1"
	root.size = Vector2i(2560, 1440) if retina else Vector2i(1360, 860)
	root.position = Vector2i(-30000, -30000)
	view = HexMapView.new()
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	IronTheme.ui_scale = 2.0 if retina else 1.0
	var scaler := UiScaler.new()
	scaler.attach(view)
	scaler.refresh()
	await _campaign()
	await _observer()
	await _doubloon()
	view.queue_free()
	await process_frame
	print("万海奇谭 · 舆图、见闻、迷雾与看海 ", "失败" if failed else "通过")
	quit(1 if failed else 0)
