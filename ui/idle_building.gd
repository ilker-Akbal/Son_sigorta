extends Control
## Local neighbourhood artwork. All clocks here are purely decorative.

const FRAME := Vector2(188, 122)
const INK := Color("#142541")
const NAVY := Color("#293959")
const PLUM := Color("#633657")
const WOOD := Color("#9d4c40")
const TILE := Color("#db553b")
const CORAL := Color("#ff8950")
const GOLD := Color("#ffbe46")
const SUN := Color("#ffe691")
const CREAM := Color("#fff4cf")
const TEAL := Color("#278483")
const JADE := Color("#5cc49c")
const LEAF := Color("#a6d980")
const BLUE := Color("#6994c5")
const GLASS := Color("#46628c")
const BONE := Color("#b4d2e1")
const SHADOW := Color("#14254170")

var _building := ""
var _stage := 0
var _lit := false
var _english := false
var _time := 0.0
var _update_in := 0.0
var _scale := Vector2.ONE


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func present(id: String, stage: int, lit: bool, still: bool, language: String) -> void:
	var moving := lit and not still
	var english := language.to_lower().begins_with("en")
	var level := clampi(stage, 1, 3) if lit else 0
	if _building == id and _stage == level and _english == english and is_processing() == moving:
		return
	_building = id
	_stage = level
	_lit = lit
	_english = english
	set_process(moving)
	if not moving:
		_time = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_update_in -= delta
	if _update_in <= 0.0:
		_update_in = 1.0 / 12.0
		queue_redraw()


func _draw() -> void:
	_scale = size / FRAME
	draw_set_transform(Vector2.ZERO, 0.0, _scale)
	_oval(95, 112, 86, 8, Color("#0d1b385c"))
	_oval(94, 113, 71, 5, SHADOW)
	if _lit:
		_oval(90, 111, 78, 9, Color("#ffd0652c"))
	match _building:
		"bakery": _bakery()
		"apartment": _apartment()
		"grocery": _grocery()
		"tea": _tea_garden()
		"workshop": _workshop()
		"tram": _station()


# Keep the unpowered silhouette legible in blue moonlight.
func _paint(color: Color) -> Color:
	if _lit or color.a < 1.0 or color == INK:
		return color
	return Color("#1a2942").lerp(Color("#7697cc"), color.get_luminance())


func _box(x: float, y: float, w: float, h: float, color: Color, edge := 0.0) -> void:
	var rect := Rect2(x, y, w, h)
	draw_rect(rect, _paint(color))
	if edge > 0:
		draw_rect(rect, INK, false, edge, true)


func _line(x: float, y: float, xx: float, yy: float, color: Color, width := 1.5) -> void:
	draw_line(Vector2(x, y), Vector2(xx, yy), _paint(color), width, true)


func _poly(coords: Array, color: Color, edge := 0.0) -> void:
	var points := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		points.append(Vector2(coords[i], coords[i + 1]))
	draw_colored_polygon(points, _paint(color))
	if edge > 0:
		points.append(points[0])
		draw_polyline(points, INK, edge, true)


func _disc(x: float, y: float, r: float, color: Color, edge := 0.0) -> void:
	draw_circle(Vector2(x, y), r, _paint(color), true, -1, true)
	if edge > 0:
		draw_circle(Vector2(x, y), r, INK, false, edge, true)


func _oval(x: float, y: float, rx: float, ry: float, color: Color) -> void:
	# Antialiasing happens before the transform. Keep one axis at native scale.
	var r := maxf(rx, ry)
	draw_set_transform(Vector2(x, y) * _scale, 0, Vector2(rx, ry) * _scale / r)
	draw_circle(Vector2.ZERO, r, _paint(color), true, -1, true)
	draw_set_transform(Vector2.ZERO, 0, _scale)


func _glow(x: float, y: float, r: float) -> void:
	if _lit:
		_disc(x, y, r, Color("#ffc34d12"))
		_disc(x, y, r * 0.7, Color("#ffdd6321"))
		_disc(x, y, r * 0.45, Color("#fff39e35"))


func _sign(x: float, y: float, w: float, tr: String, en: String, backing := NAVY) -> void:
	var copy := en if _english else tr
	_box(x + 2, y + 3, w, 19, SHADOW)
	_box(x, y, w, 18, backing, 2.0)
	_box(x + 2, y + 1, w - 4, 1, GOLD)
	_box(x + 2, y + 16, w - 4, 1, GOLD)
	var font := ThemeDB.fallback_font
	var height := 13
	while height > 9 and font.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x > w - 6:
		height -= 1
	var origin := Vector2(x, y + 9 + height * 0.36)
	draw_string_outline(font, origin, copy, HORIZONTAL_ALIGNMENT_CENTER, w, height, 1, _paint(GOLD))
	draw_string(font, origin, copy, HORIZONTAL_ALIGNMENT_CENTER, w, height, _paint(CREAM))


func _bulb(x: float, y: float, radius := 3.0) -> void:
	_glow(x, y, radius * 4.1)
	_disc(x, y, radius, GOLD if _lit else GLASS, 1.0)
	_disc(x, y - radius * 0.15, radius * 0.68, CREAM if _lit else BLUE)


func _garland(x: float, y: float, w: float, sag: float, count: int) -> void:
	var last := Vector2(x, y)
	for i in count + 1:
		var u := float(i) / count
		var p := Vector2(x + w * u, y + sag * 4 * u * (1.0 - u))
		if i:
			_line(last.x, last.y, p.x, p.y, INK)
		if i and i < count:
			_bulb(p.x, p.y + 2, 1.9 + 0.3 * sin(_time * 2 + i))
		last = p


func _pot(x: float, y: float, flowers := false) -> void:
	_oval(x + 1, y, 10, 2, SHADOW)
	_poly([x-6,y-9, x+6,y-9, x+4,y, x-4,y], TILE, 1.4)
	_box(x - 6, y - 9, 12, 2, CORAL)
	_disc(x - 4, y - 12, 5, TEAL, 1.2)
	_disc(x + 3, y - 13, 5, JADE, 1.2)
	_disc(x - 1, y - 16, 5, JADE, 1.2)
	_disc(x - 2, y - 18, 2.5, LEAF)
	if flowers:
		_disc(x + 3, y - 14, 2, GOLD)
		_disc(x - 5, y - 12, 2, CORAL)


func _window(x: float, y: float, w: float, h: float, on := true) -> void:
	var warm := on and _lit
	_box(x - 2, y - 2, w + 4, h + 5, SHADOW)
	_box(x, y, w, h, GOLD if warm else GLASS, 2.0)
	_box(x + 1, y + 1, w - 2, h * 0.56, SUN if warm else NAVY)
	_poly([x+1,y+1, x+w*0.52,y+1, x+1,y+h*0.58], CREAM if warm else BLUE)
	_box(x + w * 0.5 - 1, y, 2, h, WOOD if warm else INK)
	_box(x, y + h * 0.32, w, 1.5, WOOD if warm else INK)
	_box(x - 2, y + h, w + 4, 2.5, CREAM, 1.2)
	if warm:
		_glow(x + w / 2, y + h / 2, minf(w * 0.72, h * 0.8))


func _door(x: float, y: float, w: float, h: float, color: Color) -> void:
	if _lit:
		_poly([x,y+h, x+w,y+h, x+w+4,y+h+5, x-13,y+h+5], Color("#ffda7b5c"))
	_box(x, y, w, h, color, 2.1)
	_box(x + 3, y + 3, w - 6, h * 0.56, SUN if _lit else GLASS, 1.5)
	_poly([x+4,y+4, x+w-4,y+4, x+4,y+h*0.5], CREAM if _lit else BLUE)
	_box(x + 3, y + h * 0.72, w - 6, h * 0.19, SHADOW)
	_disc(x + w - 3.5, y + h * 0.65, 1.4, GOLD)
	_box(x - 3, y + h - 2, w + 6, 4, BONE, 1.5)


func _facade(x: float, y: float, w: float, front: Color, side: Color) -> void:
	var r := x + w
	_poly([r,y, r+17,y-6, r+17,106, r,114], side, 2.5)
	_box(x, y, w, 114 - y, front, 2.5)
	_box(x + 2, y, 4, 112 - y, Color("#fff3c546"))
	_box(x + 1, y + 1, w - 2, 8, SHADOW)
	_box(x, 107, w, 7, NAVY, 1.6)
	_poly([r,107, r+17,99, r+17,106, r,114], INK)
	_box(x + 1, 107, w - 1, 2, BONE)


func _roof(x: float, y: float, w: float, h: float, base := TILE, edge := CORAL) -> void:
	var r := x + w
	_poly([r-19,y-h, r+2,y-h-2, r+21,y-8, r+21,y-3, r,y+5, r-5,y], PLUM, 2)
	_poly([x+17,y-h, r-17,y-h, r,y, x,y], base, 2.4)
	for i in range(1, 10):
		var t := float(i) / 10
		_line(x + 17 + (w - 34) * t, y - h + 1, x + w * t, y, SHADOW, 2)
	_line(x + 9, y - h * 0.48, r - 9, y - h * 0.48, edge, 1.7)
	_box(x, y, w, 5, WOOD, 2)
	_box(x + 1, y, w - 2, 2, edge)
	_line(x + 17, y - h, r + 2, y - h - 2, edge, 2.8)


func _awning(x: float, y: float, w: float, fabric: Color, count := 9) -> void:
	var stripe := w / count
	_box(x + 3, y + 9, w - 6, 9, SHADOW)
	_poly([x+5,y, x+w-5,y, x+w,y+10, x,y+10], CREAM, 2)
	_box(x, y + 9, w, 2, INK)
	for i in count:
		var a := x + stripe * i
		var b := x + 5 + (w - 10) / count * i
		var tone := fabric if i % 2 == 0 else CREAM
		if i % 2 == 0:
			_poly([b,y+0.5, b+(w-10)/count,y+0.5, a+stripe,y+10, a,y+10], tone)
		_oval(a + stripe / 2, y + 11, stripe / 2, 4.6, INK)
		_oval(a + stripe / 2, y + 10, stripe / 2 - 0.5, 4, tone.darkened(0.16))
	_line(x, y + 10, x + w, y + 10, SHADOW)


func _chimney(x: float, y: float, h: float) -> void:
	_box(x - 6, y, 12, h, WOOD, 2)
	_box(x - 5, y, 6, h, TILE)
	_box(x - 8, y - 3, 16, 6, CORAL, 2)
	if _lit:
		for i in 3:
			var t := fposmod(_time * 0.4 + i / 3.0, 1.0)
			var puff := Color("#f8e5d9")
			puff.a = (1.0 - t) * 0.66
			_disc(x + t * 12 + 2 * sin(t * TAU), y - 7 - t * (y - 16), 3 + t * 5, puff)


func _bread(x: float, y: float, s: float) -> void:
	_oval(x, y + s * 0.22, s * 2.1, s, PLUM)
	_oval(x, y, s * 2.1, s, INK)
	_oval(x, y, s * 1.92, s * 0.88, CORAL)
	_oval(x, y - s * 0.2, s * 1.8, s * 0.67, GOLD)
	for i in range(-1, 2):
		_line(x + s * (i - 0.23), y - s * 0.56, x + s * i, y + s * 0.18, CREAM, s * 0.34)


func _bakery() -> void:
	_chimney(128, 24, 28)
	_facade(30, 47, 108, Color("#f1ab6b"), WOOD)
	_roof(23, 44, 122, 20)
	_window(143, 64, 9, 22, _stage >= 2)
	_box(41, 76, 54, 29, WOOD, 2)
	_box(44, 77, 48, 23, GOLD if _lit else GLASS, 2)
	# The brick oven sits inside the front window.
	_disc(68, 90, 14, PLUM, 2)
	_box(54, 89, 28, 10, PLUM)
	_disc(68, 91, 10, INK)
	if _lit:
		for i in range(-1, 2):
			var x := 68 + i * 4
			var y := 84 + absf(i * 3) + 1.8 * sin(_time * 7.3 + i)
			_poly([x-4,97, x+sin(_time*5+i)*2,y, x+5,97], CORAL)
			_oval(x, 95, 3, 4, SUN)
		_glow(68, 90, 22)
		_bread(52, 98, 3.6)
		_bread(85, 98, 3.6)
	_box(38, 101, 60, 4, CREAM, 1.8)
	_door(104, 75, 22, 39, TEAL)
	_awning(25, 60, 116, TILE)
	_sign(49, 42, 68, "FIRIN", "BAKERY", PLUM)
	_bread(83, 28, 10)
	_bulb(36, 54, 3.7)
	_bulb(130, 54, 3.7)
	if _stage >= 2:
		_pot(136, 115, true)
		_box(17, 98, 23, 16, WOOD, 2)
		_box(17, 100, 23, 4, CORAL)
		_bread(28, 95, 5.5)
	if _stage >= 3:
		_garland(23, 33, 41, 5, 4)
		_garland(102, 33, 43, 5, 4)
		_pot(156, 111, true)


func _apartment() -> void:
	var top := 19 if _stage >= 2 else 39
	var floors := 4 if _stage >= 2 else 3
	_facade(39, top, 92, Color("#92b1df"), GLASS)
	_box(65, top, 38, 107 - top, Color("#e7c399"), 1.7)
	_box(67, top, 4, 107 - top, CREAM)
	# The added storey is built above the occupied floors.
	if _stage < 2:
		_line(56, top - 1, 56, top - 32, INK, 2)
		_line(48, top - 29, 64, top - 29, INK, 2)
		_line(51, top - 25, 61, top - 25, INK)
		_box(110, top - 23, 11, 18, TILE, 1.5)
	_roof(32, top - 3, 105, 11, Color("#be4352"))
	for i in floors:
		var y := 22 + (4 - floors + i) * 22
		_window(46, y, 13, 14, i != 1 or _stage >= 3)
		_window(111, y, 13, 14, _stage >= 2 or i == 1)
		_window(136, y - 3, 8, 13, i % 2 == 0 or _stage >= 3)
		if i == floors - 1:
			_door(74, y, 21, 26, WOOD)
			continue
		_window(74, y, 21, 17)
		# Iron rails in front of the projecting centre balconies.
		_box(63, y + 16, 43, 4, CREAM, 1.6)
		_box(65, y + 10, 39, 6, SHADOW)
		for j in 7:
			_box(65 + j * 6.3, y + 9, 1.7, 7, INK)
		_box(64, y + 8, 41, 2, NAVY)
		if _stage >= 2:
			_box(105, y + 12, 23, 4, WOOD, 1)
			for j in 4:
				_disc(108 + 5 * j, y + 11, 3, JADE if j % 2 == 0 else TEAL)
				_disc(109 + 5 * j, y + 10, 1.8, CORAL if j % 2 == 1 else GOLD)
	_bulb(68, 93)
	_bulb(101, 93)
	if _lit:
		# A cat's swinging tail in the window.
		_disc(53, 98, 3.4, NAVY)
		_poly([49,97, 50,92, 53,96, 56,92, 57,98], NAVY)
		_line(55, 100, 59 + 1.5 * sin(_time * 2), 97 + cos(_time * 2), NAVY, 2)
	if _stage >= 3:
		_garland(37, 13, 95, 6, 10)
		_pot(36, 113, true)
		_pot(134, 114, true)


func _produce(x: float, y: float, fruit: Color) -> void:
	_box(x - 11, y - 9, 22, 10, WOOD, 1.5)
	for i in 4:
		_disc(x - 7.5 + i * 5, y - 11, 3.5, fruit.darkened(0.15), 0.8)
	for i in 3:
		_disc(x - 5 + i * 5, y - 8, 3.7, fruit, 0.8)
		_disc(x - 6 + i * 5, y - 9, 1, SUN)
	_box(x - 11, y - 6, 22, 5, Color("#c67a48"), 1.4)
	_box(x - 10, y - 5, 20, 1, GOLD)


func _grocery() -> void:
	_facade(28, 48, 115, Color("#73bf9c"), TEAL)
	_roof(21, 45, 129, 17, TEAL, JADE)
	# Garden-fresh apple crest.
	_disc(76, 28, 10.5, TILE, 2)
	_disc(87, 28, 10.5, TILE, 2)
	_oval(81, 29, 11, 9, TILE)
	_oval(73, 24, 3.5, 2.5, CORAL)
	_line(81, 23, 84, 12, PLUM, 2.8)
	_poly([83,17, 85,11, 95,10, 92,16], LEAF, 1.5)
	_sign(45, 38, 77, "BAKKAL", "GROCERY", TEAL.darkened(0.35))
	_window(38, 72, 58, 27)
	for i in 7:
		_box(41 + i * 8, 84 + i % 2 * 3, 5, 9, [TILE, TEAL, WOOD][i % 3], 0.8)
		_box(41 + i * 8, 88 + i % 2 * 3, 5, 2, CREAM)
	_door(108, 71, 23, 43, TILE)
	_awning(22, 56, 126, TEAL, 11)
	_bulb(36, 51)
	_bulb(133, 51)
	_produce(47, 113, CORAL)
	_produce(71, 113, LEAF)
	_produce(95, 113, GOLD)
	# A loose price tag hanging from the awning.
	var sway := sin(_time * 1.9) * 2.1
	_line(137, 69, 137 + sway, 78, INK)
	_box(131 + sway, 77, 12, 9, CREAM, 1.4)
	_line(134 + sway, 81, 140 + sway, 81, TILE, 2)
	if _stage >= 2:
		_produce(23, 114, TILE)
		_produce(152, 111, LEAF)
		_produce(152, 98, CORAL)
	if _stage >= 3:
		_garland(22, 43, 45, -7, 5)
		_garland(99, 36, 54, 3, 6)
		_pot(172, 114, true)


func _customer(x: float, y: float, right: bool, shirt: Color) -> void:
	var facing := 1 if right else -1
	var nod := sin(_time * 2.4 + x) * 1.1
	_line(x - facing * 3, y - 7, x + facing * 4, y - 7, INK, 3.1)
	_line(x + facing * 4, y - 8, x + facing * 4, y, INK, 3.1)
	_box(x - 4, y - 17, 9, 10, shirt, 1.6)
	_disc(x + nod, y - 21, 5, Color("#f9bc83"), 1.5)
	_oval(x + nod - facing, y - 24, 5.3, 3.2, NAVY)
	_disc(x + nod + 2 * facing, y - 21, 0.8, INK)
	_line(x, y - 15, x + facing * 8, y - 13 + nod, shirt, 3.3)


func _tea_table(x: float, y: float, diners: int) -> void:
	_oval(x, y, 26, 3, SHADOW)
	for side in [-1, 1]:
		var chair: float = x + side * 17
		_box(chair - 5, y - 7, 10, 3, TILE, 1.3)
		_box(chair + side * 5 - 1, y - 17, 2.5, 17, WOOD, 1)
		_line(chair - side * 4, y - 6, chair - side * 5, y, INK, 2)
		if diners == 2 or (diners == 1 and side == -1):
			_customer(chair, y, side == -1, BLUE if side == -1 else CORAL)
	_box(x - 2, y - 11, 4, 10, WOOD, 1)
	_oval(x, y, 7, 1.8, INK)
	_oval(x, y - 11, 13, 4, INK)
	_oval(x, y - 12, 12, 3, CREAM)
	_box(x - 4, y - 17, 4, 5, TILE, 1)
	if diners > 0:
		var drift := sin(_time * 3.1 + x)
		_line(x - 2, y - 18, x - 2 + drift * 2, y - 23, Color("#ffffddaa"), 1)


func _tea_garden() -> void:
	# Small timber pavilion opens onto the garden.
	_box(47, 53, 76, 51, WOOD, 2)
	_window(53, 60, 63, 31)
	_box(43, 85, 85, 15, TEAL, 2)
	_box(41, 83, 89, 4, CREAM, 1.7)
	for x in [36, 129]:
		_box(x, 51, 7, 51, WOOD, 1.8)
		_box(x + 1, 54, 2, 46, CORAL)
	_roof(28, 51, 115, 25)
	_sign(62, 48, 47, "ÇAY", "TEA", TEAL.darkened(0.3))
	# The slender glass and saucer above the roof.
	_poly([73,12, 97,12, 93,23, 96,32, 92,36, 78,36, 74,32, 77,23], CREAM, 2)
	_poly([76,16, 94,16, 91,23, 93,32, 90,34, 79,34, 77,32, 79,23], TILE)
	_line(79, 23, 76, 16, TILE)
	_line(91, 23, 94, 16, TILE)
	_line(80, 17, 81, 22, GOLD, 2)
	_oval(85, 37, 18, 3.6, INK)
	_oval(85, 36, 17, 2.3, CREAM)
	_bulb(39, 61, 4)
	_bulb(132, 61, 4)
	if _stage >= 2:
		_box(160, 63, 3, 40, WOOD, 1)
		_poly([134,66, 143,55, 161,49, 178,55, 186,66], TILE, 2)
		_poly([144,65, 161,50, 152,65], CREAM)
		_poly([169,65, 161,50, 178,65], CREAM)
		_tea_table(155, 110, 2 if _stage == 3 else 1)
	else:
		_pot(151, 109)
	_tea_table(92, 114, 2 if _lit else 0)
	if _stage >= 3:
		_box(20, 60, 3, 42, WOOD, 1)
		_garland(21, 57, 38, 7, 5)
		_garland(110, 54, 42, 5, 5)
		_tea_table(31, 110, 2)
	else:
		_pot(32, 109, _lit)


func _gear(x: float, y: float, r: float, angle: float, color: Color) -> void:
	var teeth := PackedVector2Array()
	for i in 32:
		var tip := i % 4 == 1 or i % 4 == 2
		var ray := Vector2.from_angle(angle + TAU * i / 32.0)
		teeth.append(Vector2(x, y) + ray * r * (1.0 if tip else 0.76))
	draw_colored_polygon(teeth, _paint(color))
	teeth.append(teeth[0])
	draw_polyline(teeth, INK, 1.7, true)
	_disc(x, y, r * 0.36, NAVY, 1.4)
	_disc(x, y, r * 0.18, BONE)


func _workshop() -> void:
	_chimney(136, 23, 45)
	if _stage >= 2:
		_chimney(117, 31, 34)
	_facade(28, 53, 110, Color("#c37154"), WOOD)
	# North-light sawtooth roof.
	for i in 3:
		var x := 28 + 37 * i
		_poly([x,52, x+37,29, x+52,25, x+52,49, x+37,54], NAVY, 2)
		_poly([x,53, x+37,29, x+37,53], GLASS, 2)
		_poly([x+13,49, x+32,37, x+32,49], SUN if _lit else BLUE)
		_line(x-2, 53, x+39, 27, INK, 5)
		_line(x-2, 52, x+39, 26, JADE, 2.5)
	_box(25, 52, 117, 5, TEAL, 1.8)
	_box(28, 54, 111, 1, JADE)
	_box(37, 68, 57, 45, NAVY, 2)
	_box(40, 73, 51, 37, GLASS if _lit else NAVY)
	for i in 4:
		_box(40, 75 + 8 * i, 51, 2, SHADOW)
	_gear(62, 90, 17, _time * 0.86, GOLD)
	_gear(81, 102, 10, -_time * 0.86 - 0.14, BONE)
	_window(104, 72, 25, 21)
	_box(103, 100, 26, 5, WOOD, 1.5)
	_sign(39, 51, 88, "ATÖLYE", "WORKSHOP")
	_bulb(30, 65)
	_bulb(135, 65)
	if _stage >= 2:
		_box(105, 99, 28, 15, TILE, 1.8)
		for i in 3:
			_box(108, 102 + i * 4, 22, 1.5, WOOD)
			_box(116, 102 + i * 4, 6, 1.5, CREAM)
		_disc(144, 105, 9, NAVY, 2)
		_disc(144, 105, 5, BLUE, 2)
	if _stage >= 3:
		_gear(83, 35, 15, -_time * 0.53, GOLD)
		_box(13, 97, 22, 16, WOOD, 2)
		_line(14, 98, 34, 112, CORAL, 2)
		_line(14, 112, 34, 98, CORAL, 2)
		_box(13, 96, 22, 3, GOLD, 1)
		_bulb(151, 54, 4)


func _station() -> void:
	# Raised platform and recessed glazed waiting room, clear of the track.
	_poly([12,108, 28,99, 177,99, 164,109], BONE, 1.8)
	_box(12, 109, 152, 6, GLASS, 1.6)
	_poly([164,109, 177,99, 177,105, 164,115], NAVY, 1.6)
	_box(13, 109, 150, 2, GOLD)
	_box(34, 50, 116, 51, TEAL, 2.2)
	for i in 4:
		_window(40 + i * 27, 59, 22, 33, _stage >= 2 or i != 3)
	_box(35, 94, 115, 7, NAVY, 1.2)
	# Cast iron canopy brackets.
	for x in [26, 151]:
		_line(x - 9, 52, x + 3, 73, INK, 5)
		_line(x + 16, 52, x + 3, 73, INK, 5)
		_box(x, 52, 6, 54, TEAL, 1.7)
		_box(x + 1, 55, 1.5, 47, JADE)
		_box(x - 2, 99, 10, 8, NAVY, 1.2)
		_box(x - 2, 63, 10, 3, GOLD, 1)
	_poly([15,48, 24,37, 45,31, 137,31, 160,36, 176,45, 166,52, 15,52], TEAL, 2.5)
	_line(26, 38, 154, 38, JADE, 2.5)
	_box(14, 47, 154, 7, NAVY, 2)
	_box(16, 48, 150, 2, GOLD)
	_sign(59, 46, 65, "DURAK", "STOP")
	# The clock advances independently of the real economy.
	_disc(92, 28, 19, TEAL, 2.4)
	_disc(92, 28, 15.5, CREAM, 1.8)
	for i in 12:
		var hand := Vector2.from_angle(i * TAU / 12) * 12.7
		_disc(92 + hand.x, 28 + hand.y, 1.2 if i % 3 == 0 else 0.65, NAVY)
	_line(92, 28, 85, 23, NAVY, 2.6)
	_line(92, 28, 100, 21, NAVY, 2.1)
	var second := Vector2.from_angle(_time * 0.49 + 1.1) * 11.5
	_line(92, 28, 92 + second.x, 28 + second.y, TILE, 1.2)
	_disc(92, 28, 1.8, TILE)
	_bulb(48, 58, 4)
	_bulb(136, 58, 4)
	for x in [51, 97]:
		_box(x, 92, 4, 14, NAVY, 1)
	for i in 3:
		_box(45, 82 + i * 5, 62, 5, CORAL if i == 2 else WOOD, 1.5)
	if _stage >= 2:
		_box(116, 74, 22, 31, TILE, 2)
		_box(119, 78, 16, 10, SUN, 1.8)
		_box(121, 93, 12, 3, NAVY, 1)
		_disc(127, 101, 1.5, CREAM)
		_pot(169, 105, true)
	if _stage >= 3:
		_garland(16, 41, 56, 4, 6)
		_garland(111, 41, 55, 4, 6)
		_customer(76, 105, true, TEAL)
		_pot(13, 111, true)
