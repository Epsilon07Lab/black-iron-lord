extends SceneTree

# 在隔离的 APPDATA 下启动实际主场景，检查滚动区内外所有已经排版的中文标签。
var game: Node
var failures := 0
var checked := 0
var views := 0
var found := false
const EXPECTED := {"建设":"控制力 ≥","附庸":"该国已向我方称臣纳贡","离任":"确认礼送"}

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	if not "black-iron-wrap-" in ProjectSettings.globalize_path("user://"):
		push_error("Use an isolated profile containing black-iron-wrap-.")
		quit(2)
		return
	root.position = Vector2i(-30000,-30000)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await create_timer(0.4).timeout
	game._on_start_game({"seed":42,"worldSize":"small","enableTutorial":false,"manorName":"北境黑铁山麓贸易城"})
	var s: Dictionary = game._game_state
	s.stage = "king"
	s.month = 10
	s.season = "autumn"
	s.resources.food = 0
	s.resources.gold = 900
	s.resources.tools = 30
	for b in ["market","trade_center","smelter","tavern"]:
		s.districts[0].buildings.append({"id":b,"type":b,"activeLevel":1,"monthsLeft":0,"level":1})
	s.districts[0].buildings[4]["production"] = {"mode":"limited","low":20,"high":80,"priority":2}
	var officer: Dictionary = s.tavernCandidates[0]
	officer.injuredMonthsLeft = 2
	s.roster.append(officer)
	s.tavernCandidates.erase(officer)
	var id := "caravan-0"
	var h := GameConstants.lookup(s.hexes,s.commerce.posts[id].hexId)
	h.explored = true
	game._selected_hex_id = h.id
	for f in s.factions:
		f.discovered = true
		f.hasTradePact = true
	s.factions[1].isVassalOfPlayer = true
	s.commerce.leader = "player"
	s.commerce.members = [s.factions[0].id]
	game._sidebar_prefs.rightMode = "show"
	game._sidebar_prefs.leftVisible = true
	game._territory_panel._show_locked = true
	for width in [1360,1024,1280,1920]:
		root.size = Vector2i(width, 768 if width < 1360 else 860)
		await process_frame
		game._apply_responsive_layout()
		await create_timer(0.35).timeout
		for preset in ["normal","large"]:
			IronTheme.set_font_size_preset(preset)
			IronTheme.apply_font_size_recursive(game)
			game._territory_panel._production_open = false
			await _view("territory","建设")
			game._territory_panel._production_open = true
			await _view("territory","产业")
			game._exchange_panel.open_market(id)
			await _view("exchange","行商")
			game._exchange_panel.open_market(s.factions[0].id)
			await _view("exchange","联盟")
			game._exchange_panel._regional = false
			await _view("exchange","商栈")
			await _view("military","军团")
			await _view("map","地图")
			game._empire_panel._show_country_list()
			await _view("empire","外交")
			game._empire_panel.open_country(s.factions[1].id)
			await _inspect("附庸")
			game._modals.show_character(officer.id,s)
			game._modals._char_confirm_dismiss = true
			game._modals.refresh_character(s)
			await _inspect("离任")
			game._modals.hide_character()
			print("width=",root.size.x," font=",preset," cases=",views," labels=",checked," failures=",failures)
	print("Wrap checks: ",views," views, ",checked," labels, ",failures," failures")
	game.queue_free()
	await create_timer(0.15).timeout
	quit(1 if failures else 0)

func _view(tab: String, title: String) -> void:
	game._set_active_tab(tab)
	await _inspect(title)

func _inspect(title: String) -> void:
	for i in 5: await process_frame
	views += 1
	found = false
	_scan(game,title)
	if EXPECTED.has(title) and not found:
		failures += 1
		push_error("未显示待检查的提示：" + title)

func _scan(n: Node, title: String) -> void:
	if n is Control and not n.is_visible_in_tree(): return
	if n is Label and n.autowrap_mode != TextServer.AUTOWRAP_OFF and n.text.length() >= 5:
		checked += 1
		var fs: int = n.get_theme_font_size("font_size")
		var lines: int = n.get_line_count()
		if EXPECTED.has(title) and n.text.contains(EXPECTED[title]):
			found = true
			print(title," width=",n.size.x," lines=",lines)
		# 自动换行的标签在横向容器中可能只有 1 像素宽。跳过手写分行的短标题。
		if n.size.x < 4 * fs and lines >= 3 and not n.text.contains("\n"):
			failures += 1
			print(title," ",n.get_parent().get_class()," ",n.size," lines=",lines," ",n.text.left(55))
	for child in n.get_children(): _scan(child,title)
