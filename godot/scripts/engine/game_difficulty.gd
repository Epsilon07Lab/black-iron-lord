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


# 电脑国家对玩家的容忍度。friction 每月边境摩擦，floor 摩擦下限，claimOpinion 好感高于此值不索地，
# truce 与玩家的停战月数，suspicion 视玩家为威胁的程度，coalition 是否结盟共御玩家，goodwill 遣使提议的好感修正。
# 宽容档的摩擦下限高于索地线：只有玩家主动得罪对方才会被索地
const TOLERANCE := {
	"low": {"friction": 2, "floor": -60, "claimOpinion": -10, "truce": 12, "suspicion": 0.8, "coalition": true, "goodwill": -15},
	"standard": {"friction": 1, "floor": -45, "claimOpinion": -20, "truce": 24, "suspicion": 0.5, "coalition": true, "goodwill": 0},
	"high": {"friction": 1, "floor": -25, "claimOpinion": -40, "truce": 36, "suspicion": 0.25, "coalition": false, "goodwill": 10},
}

# 扩张意愿。capacity 疆域上限倍率，influence 每月影响力增减，war 宣战概率倍率，drive 方略中扩张与征服的权重
const EXPANSION := {
	"low": {"capacity": 0.75, "influence": -1, "war": 0.5, "drive": 0.75},
	"standard": {"capacity": 1.0, "influence": 0, "war": 1.0, "drive": 1.0},
	"high": {"capacity": 1.3, "influence": 1, "war": 1.6, "drive": 1.25},
}


static func sanitize_level(value: Variant) -> String:
	return value if value is String and TOLERANCE.has(value) else "standard"


static func tolerance(s: Dictionary) -> Dictionary:
	return TOLERANCE[sanitize_level(s.get("npcTolerance"))]


static func expansion(s: Dictionary) -> Dictionary:
	return EXPANSION[sanitize_level(s.get("npcExpansion"))]
