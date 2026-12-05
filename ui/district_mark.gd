extends Control
## The harbor symbols on the offer and its working equipment share one drawing.

const Paint = preload("res://ui/palette.gd")
const TINTS := {
	"cinar": Color("#c7df9a"), "market": Color("#efba9a"), "pier": Color("#a8dfd3"),
	"industry": Color("#f2c181"), "ferry_crane": Color("#f2c181"),
	"ferry_ice": Color("#bcebea"), "ferry_depart": Color("#a8dfd3")
}

var icon := "cinar"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	draw_mark(self, size * 0.5, minf(size.x, size.y) * 0.47, icon)


static func draw_mark(canvas: CanvasItem, center: Vector2, radius: float, id: String) -> void:
	var tint: Color = TINTS.get(id, Paint.LIGHT)
	canvas.draw_circle(center, radius, Paint.NIGHT, true, -1, true)
	canvas.draw_circle(center, radius, tint, false, maxf(1, radius * 0.07), true)
	var unit := radius / 12.0
	match id:
		"cinar":
			canvas.draw_line(center + Vector2(0, -4) * unit, center + Vector2(0, 8) * unit, tint, unit * 2, true)
			for part in [Vector2(-4, -2), Vector2(5, -2), Vector2(1, -5)]:
				canvas.draw_circle(center + part * unit, 4.1 * unit, tint, true, -1, true)
		"market":
			_stroke(canvas, center, unit, [Vector2(-7, 6), Vector2(-7, -2), Vector2(7, -2), Vector2(7, 6)], tint)
			_stroke(canvas, center, unit, [Vector2(-9, -2), Vector2(-5, -6), Vector2(5, -6), Vector2(9, -2)], tint)
			_stroke(canvas, center, unit, [Vector2(-2, -6), Vector2(-3, -2)], tint)
			_stroke(canvas, center, unit, [Vector2(2, -6), Vector2(3, -2)], tint)
			_stroke(canvas, center, unit, [Vector2(-7, 5), Vector2(7, 5)], tint)
		"industry":
			_stroke(canvas, center, unit, [Vector2(-8, 6), Vector2(-8, -3), Vector2(-3, -3), Vector2(-3, -7), Vector2(0, -7), Vector2(0, 6), Vector2(-8, 6)], tint)
			_stroke(canvas, center, unit, [Vector2(2, 6), Vector2(2, -4), Vector2(8, -4), Vector2(8, 6)], tint)
			_stroke(canvas, center, unit, [Vector2(4, 0), Vector2(6, 0)], tint)
		"ferry_crane":
			_stroke(canvas, center, unit, [Vector2(-5, 7), Vector2(-5, -5), Vector2(8, -5), Vector2(8, -2)], tint)
			_stroke(canvas, center, unit, [Vector2(-8, 7), Vector2(-2, 7)], tint)
			_stroke(canvas, center, unit, [Vector2(4, -5), Vector2(4, 2), Vector2(1, 2), Vector2(1, 5), Vector2(7, 5), Vector2(7, 2), Vector2(4, 2)], tint)
		"ferry_ice":
			for index in range(6):
				var axis := Vector2.from_angle(index * TAU / 6.0)
				_stroke(canvas, center, unit, [Vector2.ZERO, axis * 7], tint)
				_stroke(canvas, center, unit, [axis * 4 + axis.orthogonal() * 2, axis * 6, axis * 4 - axis.orthogonal() * 2], tint)
		"pier", "ferry_depart":
			_stroke(canvas, center, unit, [Vector2(-9, 1), Vector2(8, 1), Vector2(5, 6), Vector2(-5, 6), Vector2(-9, 1)], tint)
			_stroke(canvas, center, unit, [Vector2(-4, 1), Vector2(-4, -4), Vector2(3, -4), Vector2(5, 1)], tint)
			_stroke(canvas, center, unit, [Vector2(5, 5), Vector2(9, 7)], tint)


static func _stroke(canvas: CanvasItem, center: Vector2, unit: float, points: Array, tint: Color) -> void:
	var path := PackedVector2Array()
	for point: Vector2 in points:
		path.append(center + point * unit)
	canvas.draw_polyline(path, tint, maxf(1.5, unit * 1.45), true)
