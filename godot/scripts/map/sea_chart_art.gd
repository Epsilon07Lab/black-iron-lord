extends RefCounted
## 海图与见闻共用取图区域。每幅插画保留透明留白，图集之间不共用格宽。
const BEASTS := preload("res://assets/illuminated/tide_beasts.png")
const LEGENDS := preload("res://assets/illuminated/tide_legends.png")
const SHOALS := preload("res://assets/illuminated/tide_shoals.png")
const RELICS := preload("res://assets/illuminated/tide_relics.png")
const MARITIME := preload("res://assets/illuminated/maritime.png")
const WHITE_WHALE = preload("res://scripts/map/sea_chart_layout.gd").WHITE_WHALE
const WHALE_PORTRAIT := preload("res://assets/illuminated/tide_whale.png")
const DOUBLOON := preload("res://assets/illuminated/tide_doubloon.png")


static func sheet(sprite: int) -> Texture2D:
	if sprite < 8: return BEASTS
	if sprite < 16: return LEGENDS
	if sprite < 28: return SHOALS
	if sprite < 36: return RELICS
	if sprite == WHITE_WHALE: return WHALE_PORTRAIT
	return MARITIME


static func region(sprite: int) -> Rect2:
	if sprite == WHITE_WHALE: return Rect2(Vector2.ZERO, WHALE_PORTRAIT.get_size())
	var rows := 2
	var index := sprite % 8
	if sprite >= 36:
		# 旧海图隔过帆船一行，只取海兽和鱼鸟。
		rows = 4
		index = sprite - 36 if sprite < 40 else sprite - 32
	elif sprite >= 28:
		index = sprite - 28
	elif sprite >= 16:
		index = sprite - 16
		rows = 3
	var cell := sheet(sprite).get_size() / Vector2(4, rows)
	var origin := Vector2(index % 4, floori(index / 4.0)) * cell
	var rect := Rect2(origin, cell).grow(-2.0)
	# 最后一排海鸟下方是罗盘尖顶，避免缩远后采到金色。
	if sprite >= 40: rect.size.y -= 25.0
	return rect


static func portrait(sprite: int) -> AtlasTexture:
	var stamp := AtlasTexture.new()
	stamp.atlas = sheet(sprite)
	stamp.region = region(sprite)
	stamp.filter_clip = true
	return stamp


static func doubloon_face(reverse: bool) -> AtlasTexture:
	var half := DOUBLOON.get_size() * Vector2(0.5, 1.0)
	var face := AtlasTexture.new()
	face.atlas = DOUBLOON
	face.region = Rect2(Vector2(half.x if reverse else 0.0, 0), half)
	face.filter_clip = true
	return face


static func is_legend(sprite: int) -> bool:
	return sprite >= 12 and sprite < 16


static func category(sprite: int) -> String:
	if is_legend(sprite): return "传说"
	if sprite >= 28 and sprite < 36: return "海景"
	if sprite < 12 or (sprite >= 36 and sprite < 40) or sprite == WHITE_WHALE: return "海兽"
	return "生灵"
