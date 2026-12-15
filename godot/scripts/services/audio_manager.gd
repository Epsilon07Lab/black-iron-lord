class_name AudioManager
extends Node

# ============================================================================
# 《黑铁领主》V0.5.0 音频总线与多通道播放器
# - 动态创建 BGM / Ambient / SFX 三条总线并路由至 Master
# - 主题曲与四季环境音双播放器交叉淡化无缝循环
# - 优先加载 user://audio/ 外部替换文件，回退至 res://assets/audio/ 内嵌素材
# ============================================================================

const BUS_MASTER := "Master"
const BUS_BGM := "BGM"
const BUS_AMBIENT := "Ambient"
const BUS_SFX := "SFX"

const BGM_TRACKS: Dictionary = {
	"title": "bgm/theme_title.ogg",
	"campaign": "bgm/theme_campaign.ogg",
}

const SEASON_TRACKS: Dictionary = {
	"spring": "ambient/spring.ogg",
	"summer": "ambient/summer.ogg",
	"autumn": "ambient/autumn.ogg",
	"winter": "ambient/winter.ogg",
}

const SFX_TRACKS: Dictionary = {
	"ui_click": "sfx/ui_click.wav",
	"ui_error": "sfx/ui_error.wav",
	"build": "sfx/build.wav",
	"recruit": "sfx/recruit.wav",
	"march": "sfx/march.wav",
	"battle": "sfx/battle.wav",
	"victory": "sfx/victory.wav",
	"defeat": "sfx/defeat.wav",
	"coin": "sfx/coin.wav",
	"turn_end": "sfx/turn_end.wav",
	"event": "sfx/event.wav",
	"fanfare": "sfx/fanfare.wav",
}

var _bgm_players: Array[AudioStreamPlayer] = []
var _bgm_active_idx: int = 0
var _bgm_context: String = ""
var _bgm_tween: Tween

var _ambient_players: Array[AudioStreamPlayer] = []
var _ambient_active_idx: int = 0
var _ambient_season: String = ""
var _ambient_tween: Tween

var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _stream_cache: Dictionary = {}
var _last_click_msec: int = 0
var _is_headless: bool = false


func _ready() -> void:
	_is_headless = DisplayServer.get_name() == "headless"
	_ensure_buses()

	for _i in range(2):
		var bp := AudioStreamPlayer.new()
		bp.bus = BUS_BGM
		add_child(bp)
		_bgm_players.append(bp)

		var ap := AudioStreamPlayer.new()
		ap.bus = BUS_AMBIENT
		add_child(ap)
		_ambient_players.append(ap)

	for _i in range(6):
		var sp := AudioStreamPlayer.new()
		sp.bus = BUS_SFX
		add_child(sp)
		_sfx_players.append(sp)

	if not _is_headless and get_tree() != null:
		get_tree().node_added.connect(_on_tree_node_added)
		_hook_buttons_recursive(get_tree().root)


func _ensure_buses() -> void:
	for bus_name in [BUS_BGM, BUS_AMBIENT, BUS_SFX]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, BUS_MASTER)


func _hook_buttons_recursive(node: Node) -> void:
	if node == null:
		return
	if node is BaseButton:
		_attach_button_click(node as BaseButton)
	for child in node.get_children():
		_hook_buttons_recursive(child)


func _on_tree_node_added(node: Node) -> void:
	if node is BaseButton:
		_attach_button_click(node as BaseButton)


func _attach_button_click(btn: BaseButton) -> void:
	if btn == null or btn.has_meta("_iron_click_hooked"):
		return
	btn.set_meta("_iron_click_hooked", true)
	btn.pressed.connect(func() -> void:
		var now := Time.get_ticks_msec()
		if now - _last_click_msec < 45:
			return
		_last_click_msec = now
		play_sfx("ui_click")
	)


func apply_settings(settings: Dictionary) -> void:
	var clean := UserSettings.sanitize_settings(settings)
	var muted := bool(clean.get("muted", false))
	_set_bus_level(BUS_MASTER, float(clean.get("masterVolume", 0.85)), muted)
	_set_bus_level(BUS_BGM, float(clean.get("bgmVolume", 0.65)), false)
	_set_bus_level(BUS_AMBIENT, float(clean.get("ambientVolume", 0.55)), false)
	_set_bus_level(BUS_SFX, float(clean.get("sfxVolume", 0.80)), false)


func _set_bus_level(bus_name: String, linear_vol: float, force_mute: bool) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var clamped := clampf(linear_vol, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, force_mute or clamped <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, 0.0001)))


func set_music_context(context: String) -> void:
	if context == _bgm_context:
		return
	_bgm_context = context
	var rel_path := str(BGM_TRACKS.get(context, ""))
	var stream: AudioStream = _load_stream(rel_path, true) if not rel_path.is_empty() else null
	_crossfade_channel(_bgm_players, true, stream, 0.85)


func set_season(season: String) -> void:
	if season == _ambient_season:
		return
	_ambient_season = season
	var rel_path := str(SEASON_TRACKS.get(season, ""))
	var stream: AudioStream = _load_stream(rel_path, true) if not rel_path.is_empty() else null
	_crossfade_channel(_ambient_players, false, stream, 1.0)


func play_sfx(sfx_id: String) -> void:
	if _is_headless or _sfx_players.is_empty():
		return
	var rel_path := str(SFX_TRACKS.get(sfx_id, ""))
	if rel_path.is_empty():
		return
	var stream := _load_stream(rel_path, false)
	if stream == null:
		stream = _build_fallback_click()
	if stream == null:
		return
	var player := _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	player.stream = stream
	player.volume_db = -3.5 if sfx_id == "ui_click" else 0.0
	player.play()


func _crossfade_channel(players: Array[AudioStreamPlayer], is_bgm: bool, next_stream: AudioStream, duration: float) -> void:
	if _is_headless or players.size() < 2:
		return
	var active_idx := _bgm_active_idx if is_bgm else _ambient_active_idx
	var cur_player := players[active_idx]
	var next_idx := 1 - active_idx
	var next_player := players[next_idx]

	if is_bgm:
		if _bgm_tween != null:
			_bgm_tween.kill()
	else:
		if _ambient_tween != null:
			_ambient_tween.kill()

	if next_stream == null:
		var tw_out := create_tween()
		tw_out.tween_property(cur_player, "volume_db", -45.0, duration * 0.6)
		tw_out.tween_callback(func() -> void: cur_player.stop())
		if is_bgm:
			_bgm_tween = tw_out
		else:
			_ambient_tween = tw_out
		return

	next_player.stream = next_stream
	next_player.volume_db = -38.0
	next_player.play()

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(next_player, "volume_db", 0.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if cur_player.playing:
		tw.tween_property(cur_player, "volume_db", -45.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(func() -> void: cur_player.stop())

	if is_bgm:
		_bgm_active_idx = next_idx
		_bgm_tween = tw
	else:
		_ambient_active_idx = next_idx
		_ambient_tween = tw


func _load_stream(rel_path: String, looping: bool) -> AudioStream:
	if rel_path.is_empty():
		return null
	var cache_key := "%s|%s" % [rel_path, str(looping)]
	if _stream_cache.has(cache_key):
		return _stream_cache[cache_key] as AudioStream

	var stream: AudioStream = null
	var user_path := "user://audio/" + rel_path
	if FileAccess.file_exists(user_path):
		if user_path.ends_with(".ogg"):
			stream = AudioStreamOggVorbis.load_from_file(user_path)
		elif user_path.ends_with(".wav") and ClassDB.class_has_method(&"AudioStreamWAV", &"load_from_file"):
			stream = AudioStreamWAV.load_from_file(user_path)

	if stream == null:
		var res_path := "res://assets/audio/" + rel_path
		if ResourceLoader.exists(res_path):
			stream = ResourceLoader.load(res_path) as AudioStream

	if stream != null and looping:
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		elif stream is AudioStreamWAV:
			var wav := stream as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_end = int(wav.get_length() * float(wav.mix_rate))

	if stream != null:
		_stream_cache[cache_key] = stream
	return stream


func _build_fallback_click() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var count := 660
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / 22050.0
		var sample := sin(TAU * 520.0 * t) * exp(-t * 60.0) * 0.35
		data.encode_s16(i * 2, clampi(int(sample * 32767.0), -32768, 32767))
	wav.data = data
	return wav
