class_name GameDifficulty
extends RefCounted

const TREASURY_MULTIPLIERS := {
	"story": 0.8,
	"standard": 1.0,
	"hard": 1.25,
	"very_hard": 1.5,
	"extreme": 1.75,
}

const FULL_RATE_TURN := {"mid": 61, "late": 121}


static func sanitize_difficulty(value: Variant) -> String:
	if value is String and TREASURY_MULTIPLIERS.has(value):
		return value
	return "standard"


static func sanitize_scaling(value: Variant) -> String:
	if value is String and FULL_RATE_TURN.has(value):
		return value
	return "none"


static func treasury_multiplier(difficulty: Variant, scaling: Variant, turn: int) -> float:
	var target := float(TREASURY_MULTIPLIERS[sanitize_difficulty(difficulty)])
	var full_turn := int(FULL_RATE_TURN.get(sanitize_scaling(scaling), 1))
	if target <= 1.0 or full_turn == 1:
		return target
	var progress := float(clampi(turn, 1, full_turn) - 1) / float(full_turn - 1)
	return lerpf(1.0, target, progress)
