extends SceneTree

const D = preload("res://scripts/engine/game_difficulty.gd")
const T = preload("res://scripts/engine/turn_engine.gd")
const F = preload("res://scripts/engine/factions.gd")

var checks := 0
var failures := 0


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _initialize() -> void:
	quit(1)
	_check(D.sanitize_difficulty(null) == "standard" and D.sanitize_difficulty({}) == "standard", "invalid difficulty defaults")
	_check(D.sanitize_scaling(null) == "none" and D.sanitize_scaling("unknown") == "none", "invalid scaling defaults")
	for item in [["story", 0.8], ["standard", 1.0], ["hard", 1.25], ["very_hard", 1.5], ["extreme", 1.75]]:
		_check(is_equal_approx(D.treasury_multiplier(item[0], "none", 1), item[1]), "fixed rate: %s" % item[0])
	_check(is_equal_approx(D.treasury_multiplier("story", "mid", 1), 0.8), "story stays beginner-friendly")
	_check(is_equal_approx(D.treasury_multiplier("extreme", "mid", 1), 1.0), "mid starts at standard")
	_check(is_equal_approx(D.treasury_multiplier("extreme", "mid", 31), 1.375), "mid midpoint")
	_check(is_equal_approx(D.treasury_multiplier("extreme", "mid", 61), 1.75), "mid reaches target")
	_check(is_equal_approx(D.treasury_multiplier("extreme", "late", 61), 1.375), "late midpoint")
	_check(is_equal_approx(D.treasury_multiplier("extreme", "late", 121), 1.75), "late reaches target")
	_check(is_equal_approx(D.treasury_multiplier("extreme", "late", 500), 1.75), "late capped beyond target")
	_check_live_month()
	print("Difficulty tests: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check_live_month() -> void:
	var original := T.create_new_game({"race": "human", "seed": 42, "worldSize": "small", "manorName": "难度测试", "lordName": "测试", "registerHeir": false, "heirName": ""})
	var independent: Dictionary = original.factions[0]
	var vassal: Dictionary = original.factions[1]
	vassal.isVassalOfPlayer = true
	var base_income := 12
	for hex in original.hexes:
		if hex.ownerId == independent.id and hex.get("occupierId") == null:
			base_income += 4
	# At turn one all forces can recruit the same amount at every rate.
	var results := {}
	var vassal_gold := {}
	for level in ["legacy", "standard", "story", "hard", "very_hard", "extreme", "scaling"]:
		var s := original.duplicate(true)
		s.erase("difficulty")
		s.erase("difficultyScaling")
		if level != "legacy":
			s["difficulty"] = "extreme" if level == "scaling" else level
			s["difficultyScaling"] = "late" if level == "scaling" else "none"
		F.step_factions_month(s, func() -> float: return 0.8)
		results[level] = int(s.factions[0].treasury)
		vassal_gold[level] = int(s.factions[1].treasury)
	_check(results.legacy == results.standard, "legacy and standard treasury match")
	_check(results.scaling == results.standard, "scaled extreme starts at standard treasury")
	for level in ["story", "hard", "very_hard", "extreme"]:
		var expected := roundi(base_income * D.treasury_multiplier(level, "none", 1)) - base_income
		_check(results[level] - results.standard == expected, "real faction accrual: %s" % level)
		_check(vassal_gold[level] == vassal_gold.standard, "player vassal exempt: %s" % level)
