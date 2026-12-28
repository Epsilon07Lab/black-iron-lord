extends Control
## 船厂和舆图共用透明图集。按每幅帆尖、船桨和船首的实际边界取图。
const SAILS := preload("res://assets/illuminated/fleet_sails.png")
const IRON := preload("res://assets/illuminated/fleet_iron.png")
const SPRITES := {
	"sloop": [SAILS, Rect2(62, 59, 306, 310)],
	"galley": [SAILS, Rect2(429, 45, 386, 351)],
	"ballista": [SAILS, Rect2(843, 78, 377, 291)],
	"heavy": [SAILS, Rect2(21, 451, 371, 337)],
	"transport": [SAILS, Rect2(429, 450, 396, 337)],
	"civilian": [SAILS, Rect2(863, 467, 364, 321)],
	"merchant": [SAILS, Rect2(25, 850, 370, 358)],
	"supply": [SAILS, Rect2(425, 860, 385, 345)],
	"large_transport": [SAILS, Rect2(838, 863, 399, 344)],
	"fireship": [IRON, Rect2(38, 41, 350, 324)],
	"ironclad": [IRON, Rect2(421, 118, 382, 237)],
	"steam_gunboat": [IRON, Rect2(846, 41, 379, 324)],
	"royal": [IRON, Rect2(31, 414, 390, 374)],
	"silvermoon": [IRON, Rect2(427, 415, 379, 366)],
	"wavebreaker": [IRON, Rect2(831, 422, 398, 377)],
	"ghost": [IRON, Rect2(40, 839, 380, 359)],
	"pirate_sloop": [IRON, Rect2(430, 841, 376, 362)],
	"pirate_galley": [IRON, Rect2(832, 856, 399, 350)],
}
var kind := "sloop"


func _draw() -> void:
	var mid := size * 0.5
	var field := Color("#173038")
	var gild := Color("#ae8e58")
	draw_rect(Rect2(Vector2.ZERO, size), field)
	draw_rect(Rect2(Vector2.ZERO, size), gild.darkened(0.43), false, 1.0)
	var r := minf(size.x, size.y) * 0.41
	for ring in [r, r + 4.0]:
		draw_arc(mid, ring, 0, TAU, 48, gild * Color(1, 1, 1, 0.38), 1.0, true)
	for i in 12:
		var ray := Vector2.RIGHT.rotated(i * TAU / 12.0)
		draw_line(mid + ray * (r + 4), mid + ray * (r - 4), gild, 1.0, true)
	paint(self, kind, mid, minf(size.x, size.y) * 0.97)


static func paint(canvas: CanvasItem, type: String, center: Vector2, span: float, tint := Color.WHITE, flip := false) -> void:
	var sprite: Array = SPRITES[type]
	var source: Rect2 = sprite[1]
	var extent := source.size * (span / maxf(source.size.x, source.size.y))
	var rect := Rect2(center - extent * 0.5, extent)
	if flip: rect.size.x *= -1.0
	canvas.draw_texture_rect_region(sprite[0], rect, source, tint)
