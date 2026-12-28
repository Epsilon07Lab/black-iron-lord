class_name AudioManager
extends Node

# ============================================================================
# 《黑铁领主》音频总线与多通道播放器
# - 动态创建 BGM / Ambient / SFX 三条总线并路由至 Master
# - 配乐与四季环境音各自使用一对播放器交叉淡化
# - 优先加载 user://audio/ 外部替换文件，回退至 res://assets/audio/ 内嵌素材
# ============================================================================

signal music_changed(title: String)

const BUS_MASTER := "Master"
const BUS_BGM := "BGM"
const BUS_AMBIENT := "Ambient"
const BUS_SFX := "SFX"

const MUSIC_FADE := 2.5
const ROTATION_FADE := 6.0
const CUE_SECONDS := 24.0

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
var _score := DynamicScore.new()
var _track := ""
var _rotate_at := 0.0
var _base_context := ""
var _settle_left := 0.0
var _cue := ""
var _cue_left := 0.0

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
	set_process(false)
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


## 持续场景与短时插曲分开记录。插曲结束时回到最新视角，切档、终局时清掉旧局的插曲。
func set_music_context(context: String, cue := "", reset := false) -> void:
	if not reset and context == _base_context and cue.is_empty():
		return
	if reset or context in ["", "title"]:
		_score = DynamicScore.new()
		_bgm_context = ""
	var immediate := reset or _base_context.is_empty() or context in ["", "title", "victory", "defeat", "feast", "coronation"]
	if immediate or (context == "war" and _base_context != "war"):
		_cue_left = 0.0
	if not cue.is_empty() and not immediate:
		_cue = cue
		_cue_left = CUE_SECONDS
	_base_context = context
	# 快速点选海陆地块、翻页或看海极速推演时，等视角稳定再切换。
	_settle_left = 0.0 if immediate or _cue_left > 0.0 or context == "war" else 1.25
	if _is_headless:
		return
	set_process(not context.is_empty())
	_update_music()


func _process(delta: float) -> void:
	_cue_left = maxf(0.0, _cue_left - delta)
	_settle_left = maxf(0.0, _settle_left - delta)
	_update_music()


func _update_music() -> void:
	var target := _cue if _cue_left > 0.0 else _base_context
	if target.is_empty():
		_bgm_context = ""
		_track = ""
		_crossfade_channel(_bgm_players, true, null, MUSIC_FADE)
		music_changed.emit("")
		return
	# 两条音轨重叠时保留最新请求，等旧声部淡出后再复用它。
	if _bgm_players[0].playing and _bgm_players[1].playing:
		return
	var current := _bgm_players[_bgm_active_idx]
	if target != _bgm_context and _settle_left <= 0.0:
		if current.playing and current.stream is AudioStreamMP3:
			_score.remember(_track, current.get_playback_position(), _rotate_at)
		_bgm_context = target
		_play_music(false)
	elif current.stream is AudioStreamMP3 and (not current.playing or current.get_playback_position() >= _rotate_at):
		_play_music(true)


func _play_music(rotate: bool) -> void:
	var legacy := "bgm/theme_title.ogg" if _bgm_context == "title" else "bgm/theme_campaign.ogg"
	var stream: AudioStream
	var id := legacy
	var title := "自定义配乐"
	var gain_db := 0.0
	var overlap := ROTATION_FADE
	# 保留原来按标题 / 战役整体替换的玩家曲目。缺少内置 MP3 时也可退回原主题。
	if FileAccess.file_exists("user://audio/" + legacy):
		stream = _load_stream(legacy, true)
	if stream == null:
		for i in DynamicScore.PLAYLISTS[_bgm_context].size():
			id = _score.draw(_bgm_context, _track)
			stream = _load_stream("bgm/%s.mp3" % id, false)
			if stream != null:
				var track: Dictionary = DynamicScore.TRACKS[id]
				if stream.resource_path.begins_with("res://"):
					title = track.title
					gain_db = track.db
					overlap = track.outro
				break
	if stream == null:
		id = legacy
		title = "原版主题曲"
		stream = _load_stream(legacy, true)
	if not rotate and id == _track and _bgm_players[_bgm_active_idx].playing:
		return
	_track = id
	if stream is AudioStreamMP3:
		_rotate_at = stream.get_length() - minf(overlap, stream.get_length() * 0.25)
	var offset := _score.start_at if stream is AudioStreamMP3 else 0.0
	_crossfade_channel(_bgm_players, true, stream, ROTATION_FADE if rotate else MUSIC_FADE, gain_db, offset)
	music_changed.emit(title if stream != null else "")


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


func _crossfade_channel(players: Array[AudioStreamPlayer], is_bgm: bool, next_stream: AudioStream, duration: float, gain_db := 0.0, offset := 0.0) -> void:
	if _is_headless or players.size() < 2:
		return
	var active_idx := _bgm_active_idx if is_bgm else _ambient_active_idx
	var next_idx := 1 - active_idx
	var previous := _bgm_tween if is_bgm else _ambient_tween
	if previous != null:
		previous.kill()
	if next_stream == null and not players[0].playing and not players[1].playing:
		return
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	# 在线性振幅上做正弦 / 余弦交叉淡化，避免在分贝上插值产生音量低谷。
	if next_stream != null:
		var incoming := players[next_idx]
		incoming.stream = next_stream
		incoming.volume_linear = 0.0
		incoming.play(offset)
		tw.tween_property(incoming, "volume_linear", db_to_linear(gain_db), duration).set_ease(Tween.EASE_OUT)
	for player in players:
		if player.playing and (next_stream == null or player == players[active_idx]):
			tw.tween_property(player, "volume_linear", 0.0, duration).set_ease(Tween.EASE_IN)
			tw.tween_callback(_release_player.bind(player)).set_delay(duration)

	if is_bgm:
		_bgm_active_idx = next_idx
		_bgm_tween = tw
	else:
		_ambient_active_idx = next_idx
		_ambient_tween = tw


func _release_player(player: AudioStreamPlayer) -> void:
	player.stop()
	player.stream = null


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
		elif user_path.ends_with(".mp3"):
			stream = AudioStreamMP3.load_from_file(user_path)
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

	# 长曲只由播放中的两个声部持有，淡出后即可释放。
	if stream != null and not stream is AudioStreamMP3:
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
