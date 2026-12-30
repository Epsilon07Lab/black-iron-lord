extends SceneTree

const SETTINGS = preload("res://scripts/services/user_settings.gd")
var checks := 0
var failures := 0


func _test(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _initialize() -> void:
	quit(1)
	var defaults := SETTINGS.default_sidebars()
	_test(defaults.size() == 11 and not defaults.mapLabels and defaults.rightArmies and defaults.rightMode == "auto" and defaults.leftVisible and defaults.rightChronicle and not defaults.rightCompact, "sidebar defaults")
	var legacy := SETTINGS.sanitize_settings({"fontSize": "large", "masterVolume": 0.2})
	_test(legacy.sidebars == defaults and legacy.fontSize == "large" and is_equal_approx(legacy.masterVolume, 0.2), "legacy settings preserve existing values")
	_test(SETTINGS.sanitize_sidebars(["show"]) == defaults, "non-dictionary sidebar data falls back")
	var malformed := SETTINGS.sanitize_sidebars({"rightMode": false, "leftVisible": "false", "leftCompact": 1, "rightIntel": false, "unknown": true})
	_test(malformed.rightMode == "auto" and malformed.leftVisible and not malformed.leftCompact and not malformed.rightIntel and not malformed.has("unknown"), "strict boolean and enum inputs")
	for mode in ["auto", "show", "hide"]:
		_test(SETTINGS.sanitize_sidebars({"rightMode": mode}).rightMode == mode, "right mode " + mode)
	var expected := defaults.duplicate()
	expected.merge({"leftVisible": false, "mapLabels": true, "rightMode": "show", "rightIntel": false, "rightCompact": true, "rightArmies": false}, true)
	var original := SETTINGS.default_settings()
	original.sidebars = expected
	original.bgmVolume = 0.42
	# Require explicit test isolation; never write over the user's actual preferences.
	var appdata := OS.get_environment("APPDATA")
	if not "black-iron-sidebar-test-" in appdata or not "black-iron-sidebar-test-" in ProjectSettings.globalize_path(SETTINGS.CONFIG_PATH):
		push_error("Set APPDATA to a fresh directory containing black-iron-sidebar-test- before running this test.")
		return
	var service := SETTINGS.new()
	var saved := service.save_settings(original)
	var loaded := service.load_settings()
	_test(saved.ok and loaded.sidebars == expected and is_equal_approx(loaded.bgmVolume, 0.42), "save/load roundtrip retains sidebars and sound")
	saved = service.save_settings({"sidebars": {"rightMode": 5, "leftAdvice": false}})
	loaded = service.load_settings()
	_test(saved.ok and loaded.sidebars.rightMode == "auto" and not loaded.sidebars.leftAdvice and loaded.sidebars.rightDetails, "atomic replacement saves cleansed preferences")
	print("Sidebar settings: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
