extends RefCounted
## 地精与血族各占一行聚落和一行港区设施。舆图与沙盘共用类型表。
const SHEET := preload("res://assets/illuminated/border_estates.png")
const RACES := ["goblin", "vampire"]
const SETTLEMENTS := ["city", "manor_seat", "fortress", "port", "village"]
const HARBOURS := ["trade_port", "shipyard", "naval_academy", "coastal_battery", "lighthouse"]
# 王都宽于庄园，灯塔与学院的尖顶伸到等分线以上。
const X := [5, 307, 561, 845, 1133, 1400]
const Y := [2, 281, 559, 819, 1120]


static func region(race: String, kind: String) -> Rect2:
	var row := RACES.find(race)
	if row < 0: return Rect2()
	var col := SETTLEMENTS.find(kind)
	if col < 0:
		col = HARBOURS.find(kind)
		if col < 0: return Rect2()
		row += 2
	return Rect2(X[col], Y[row], X[col + 1] - X[col], Y[row + 1] - Y[row]).grow(-1.0)
