extends Control
## Small landmarks sit on the empty verge beside each district trunk.
const SITES := {"cinar": Vector2(255, 356), "market": Vector2(999, 360),
	"pier": Vector2(264, 1201), "industry": Vector2(986, 1205)}
const INK := Color("#12203c")
const GOLD := Color("#ffce64")
const LIGHT := Color("#fff3ad")
const TEAL := Color("#46ddb5")
const BLUE := Color("#419dcc")
const COPPER := Color("#cc713c")
var district: String
var built := false
var _flash := 0.0


func _init(region: String) -> void:
	district = region
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(60, 96)
	position = SITES[region] - size * 0.5
	hide()


func show_stage(stage: int, still: bool) -> void:
	var light := visible and not built and stage == 2
	visible = stage > 0
	built = stage == 2
	if light and not still:
		create_tween().tween_method(_illuminate, 1.0, 0.0, 0.78)
	queue_redraw()


func _illuminate(value: float) -> void:
	_flash = value
	queue_redraw()


func _oval(y: float, radius: float, tone: Color) -> void:
	draw_set_transform(Vector2(30, y), 0, Vector2(1, 0.39))
	draw_circle(Vector2.ZERO, radius, tone, true, -1, true)
	draw_set_transform(Vector2.ZERO)


func _box(x: int, y: int, w: int, h: int, tone: Color) -> void:
	draw_rect(Rect2(x,y,w,h), tone)


func _disc(x: int, y: int, r: float, tone: Color) -> void:
	draw_circle(Vector2(x, y), r, tone, true, -1, true)


func _poly(points: Array, tone: Color) -> void:
	var shape := PackedVector2Array()
	for i in range(0, points.size(), 2):
		shape.append(Vector2(points[i], points[i + 1]))
	draw_colored_polygon(shape, tone)


func _draw() -> void:
	var accent: Color = {"cinar": GOLD, "market": TEAL, "pier": Color("#96deff"), "industry": Color("#ff9241")}[district]
	for r in [36, 30, 24]:
		_disc(30, 52, r, Color(accent, 0.07 if built else 0.04))
	_oval(81, 28, INK)
	_oval(77, 27, accent)
	_oval(75, 23, Color("#4b6179"))
	if not built:
		_box(14, 60, 32, 16, INK)
		for x in [16, 26, 36]:
			_poly([x,73, x+5,62, x+10,62, x+5,73], GOLD)
		_disc(30, 40, 22, INK)
		_disc(30, 40, 19, GOLD)
		_box(18, 37, 24, 6, INK)
		_box(27, 28, 6, 24, INK)
		return
	match district:
		"cinar":
			_box(14, 28, 32, 48, INK)
			_box(17, 34, 26, 40, COPPER)
			_box(33, 34, 9, 40, Color("#903c36"))
			for x in [20, 28, 36]:
				_box(x, 50, 4, 18, LIGHT)
			_box(9, 70, 42, 5, GOLD)
			_poly([7,27, 30,6, 53,27], INK)
			_poly([12,25, 30,9, 48,25], COPPER)
			_poly([12,25, 30,9, 24,25], GOLD)
			_disc(30, 7, 4, LIGHT)
			_disc(30, 34, 16, INK)
			_disc(30, 34, 13, GOLD)
			_disc(30, 34, 10, LIGHT)
			draw_polyline(PackedVector2Array([Vector2(30,26),Vector2(30,34),Vector2(36,37)]),INK,3,true)
		"market":
			_oval(70, 28, INK)
			_oval(67, 27, GOLD)
			_oval(66, 23, BLUE)
			_box(25, 34, 10, 31, TEAL)
			_oval(48, 19, INK)
			_oval(45, 18, GOLD)
			_oval(43, 16, TEAL)
			for side in [-1, 1]:
				for i in 20:
					var u := i / 19.0
					_disc(roundi(30 + side * (10 + u * 10)), roundi(43 + 22*u*u), 2.3, Color("#afffff"))
					_disc(roundi(30 + side * u * 16), roundi(31 - 38*u + 50*u*u), 1.6, TEAL)
			_poly([14,16, 24,23, 30,7, 36,23, 46,16, 40,35, 20,35], GOLD)
			_disc(30, 25, 5, INK)
			_disc(30, 25, 3, TEAL)
		"pier":
			_poly([10,75, 20,24, 40,24, 50,75], INK)
			_poly([14,72, 22,28, 38,28, 46,72], Color.WHITE)
			_poly([31,72, 32,28, 38,28, 46,72], Color("#aed9fc"))
			for y in [37, 56]:
				var x := 22 - roundi((y - 28) / 5.0)
				_poly([x,y, 60-x,y, 62-x,y+9, x-2,y+9], BLUE)
			_box(18, 13, 24, 17, INK)
			_box(21, 15, 18, 12, LIGHT)
			_box(13, 28, 34, 5, BLUE)
			_poly([12,15, 30,3, 48,15], INK)
			_disc(30, 21, 16, Color(LIGHT, 0.27))
			_box(26, 65, 8, 9, INK)
		"industry":
			_poly([11,74, 26,37, 34,37, 49,74], INK)
			_box(22, 55, 16, 18, Color("#98afc1"))
			_box(13, 71, 34, 5, accent)
			_disc(30, 34, 27, INK)
			_disc(30, 34, 24, accent)
			_disc(30, 34, 20, Color("#364e68"))
			for i in 8:
				draw_set_transform(Vector2(30,34), i*PI/4)
				_poly([0,0, -2,-18, 7,-16, 5,-9], Color("#d9ebef"))
			draw_set_transform(Vector2.ZERO)
			_disc(30,34,9,INK)
			_disc(30,34,6,accent)
			_disc(30,34,3,LIGHT)
	if _flash:
		_disc(30,45,43 * (1.1 - _flash) + 16,Color(LIGHT,_flash*0.7))
