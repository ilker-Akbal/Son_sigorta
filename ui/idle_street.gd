extends Control
## Çınar is drawn in the same 480 × 600 space as the six business controls.
## Only the pedestrians and tram redraw while the economy is running.

const INK := Color("#142541")
const DARK := Color("#26395b")
const SHADOW := Color("#0b183774")
const LAMP := Color("#ffb347")
const LIGHT := Color("#fff3ae")
const MINT := Color("#8dd4b4")
const LEAF := Color("#448673")
const PINE := Color("#23585a")
const PINK := Color("#ec8e86")
const TILE := Color("#ba6860")
const STONE := Color("#6f8298")
const ROWS := [164, 336, 508]

var _stages := [0, 0, 0, 0, 0, 0]
var _theme_id := ""
var _still := true
var _time := 0.0
var _elapsed := 0.0
var _traffic := Node2D.new()
var _paper: CanvasItem


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_traffic.draw.connect(_draw_traffic)
	add_child(_traffic)
	set_process(not _still and _stages[0] > 0)


func present(stages: Array, still: bool, theme_id: String) -> void:
	if stages != _stages or theme_id != _theme_id:
		_stages = stages.duplicate()
		_theme_id = theme_id
		queue_redraw()
	elif still == _still:
		return
	_still = still
	set_process(not still and _stages[0] > 0)
	_traffic.queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_elapsed += delta
	if _elapsed >= 1.0 / 24:
		_elapsed = fmod(_elapsed, 1.0 / 24)
		_traffic.queue_redraw()


func _draw() -> void:
	_paper = self
	_sky()
	_streets()
	for row in 3:
		for side in 2:
			var index := row * 2 + side
			var x := 125 + side * 230
			var y: int = ROWS[row]
			if index > 1 and _stages[index - 1] == 0:
				_garden(x, y, index)
			else:
				_frontage(x, y, index)
		_connections(row)
	_tracks()


func _sky() -> void:
	var zenith := Color("#233358")
	var horizon := Color("#ffbb8c")
	var haze := Color("#896d91")
	if _theme_id == "night":
		zenith = Color("#111f46")
		haze = Color("#48588d")
		horizon = Color("#8ebad0")
	elif _theme_id == "copper":
		zenith = Color("#492f4a")
		haze = Color("#b15d6b")
		horizon = Color("#ffce83")
	for y in range(0, 82, 2):
		var t := y / 80.0
		_box(0, y, 480, 2, zenith.lerp(haze, t).lerp(horizon, t * t))
	for i in 32:
		var x := (57 * i + i * 3 * i + 31) % 475
		var y := 4 + (i * 43 + 21) % 35
		if absi(x - 379) > 22:
			_dot(x, y, 0.65 if i % 4 else 1, Color("#fff5cebf"))
	var moon := PackedVector2Array()
	for i in 25:
		var angle := PI * (i / 24.0 - 0.5)
		moon.append(Vector2(384, 22) + Vector2(-18 * cos(angle), 14 * sin(angle)).rotated(-0.63))
	for i in range(23, 0, -1):
		var angle := PI * (i / 24.0 - 0.5)
		moon.append(Vector2(384, 22) + Vector2(-10 * cos(angle), 14 * sin(angle)).rotated(-0.63))
	_glow(377, 24, 33)
	draw_colored_polygon(moon, LIGHT)
	draw_polyline(moon, LIGHT, 1, true)
	for point in [Vector2(64, 19), Vector2(332, 26), Vector2(405, 14), Vector2(195, 10)]:
		_line(point.x, point.y - 3, point.x, point.y + 3, LIGHT, 1)
		_line(point.x - 2, point.y, point.x + 2, point.y, LIGHT, 1)
	for cloud in [Vector2(44, 34), Vector2(127, 25), Vector2(296, 42), Vector2(455, 31)]:
		var mist := Color("#ffd3ba28")
		_oval(cloud.x, cloud.y, 35, 2, mist)
		_oval(cloud.x + 6, cloud.y - 3, 13, 2.6, mist)
		_oval(cloud.x + 23, cloud.y + 5, 19, 1, mist)
	var far := DARK.lerp(haze, 0.54)
	_shape([0,40, 86,59, 145,51, 227,73, 296,65, 358,44, 401,54, 480,38, 480,87, 0,87], far)
	for i in 38:
		var x := i * 13
		var y := 40.0 + sin(i * 0.23) * 6 + (i * 7) % 11 + 16 * sin(i * 0.085)
		_box(x, y, 14, 30, far)
		_box(x + 3, y + 4, 2, 2, Color("#ffdfa597"))
	var ridge := DARK.lerp(haze, 0.18)
	# A domed silhouette and two slender minarets on the distant hill.
	_dot(240, 63, 19, ridge)
	_box(218, 62, 44, 23, ridge)
	_line(240, 44, 240, 38, ridge, 1.8)
	_dot(240, 38, 1.4, LIGHT)
	for x in [212, 268]:
		_box(x - 2, 38, 4, 34, ridge)
		_box(x - 4, 44, 8, 3, ridge)
		_shape([x - 3,38, x,23, x + 3,38], ridge)
		_line(x - 2, 43, x + 2, 43, LAMP, 1.4)
	for i in 6:
		_box(226 + 5 * i, 58, 2, 4, Color("#efc392"))
	for i in 25:
		var x := i * 20 - 5
		var y := 65 + 5 * sin(i * 0.82) - (i * 5) % 9
		_box(x, y, 21, 31, DARK if i % 3 else ridge)
		_shape([x - 1,y, x + 10,y - 6, x + 22,y], ridge)
		for j in 3:
			if (i + j) % 3 != 0:
				_box(x + 3 + j * 6, y + 4, 2.7, 3.7, LIGHT if (j + i) % 4 else LAMP)
		_box(x + 14, y + 11, 3, 3, LAMP)


func _streets() -> void:
	var road := Color("#384f70")
	if _theme_id == "night":
		road = Color("#2d4168")
	elif _theme_id == "copper":
		road = Color("#594756")
	_box(0, 81, 480, 519, road)
	_box(0, 81, 480, 10, DARK)
	_box(0, 81, 480, 2, STONE)
	# Sunken cobbles in the central lane and at the cross streets.
	for i in 47:
		var y := 93 + i * 11
		for j in 18:
			var x := j * 28 - (i % 2) * 14
			if j < 7 or j > 10:
				if (y - 91) % 172 < 110 and y < 547:
					continue
			if (j + i * 3) % 5 < 3:
				_line(x, y, x + 18, y, Color("#a3bfd624"), 1.5)
				_line(x + 2, y - 5, x + 21, y - 5, Color("#0b183756"), 1)
	for row in 3:
		var y: int = ROWS[row]
		for x in [112, 368]:
			_lot(x, y, road)
			_lamp(18 if x == 112 else 462, y + 26, _stages[row * 2 + int(x > 112)] > 0)


func _lot(x: float, y: float, road: Color) -> void:
	var depth := 64 if y == ROWS[0] else 110
	var top := y - depth
	# Each lot is a raised garden with a bevel along the kerb.
	for edge in [[5, SHADOW], [2, INK], [0, STONE], [-3, road], [-7, PINE]]:
		var dy: int = edge[0]
		var tone: Color = edge[1]
		_shape([x - 105,top, x + 105,top, x + 112,top + 12, x + 112,y + 19 + dy,
			x + 96,y + 32 + dy, x - 96,y + 32 + dy, x - 112,y + 19 + dy,
			x - 112,top + 12], tone)
	_line(x - 99, y + 31, x + 95, y + 31, Color("#9aacba"), 1)
	for i in 9:
		_line(x - 85 + i * 21, y + 30, x - 84 + i * 21, y + 34, DARK, 1)
	_oval(x, top + depth * 0.65, 102, depth * 0.52, Color("#306766"))
	for i in 9:
		var px := x - 96 + i * 22 + fmod(i * 9 + x, 13)
		var py := top + 7 + fmod(i * 13 + y, 26)
		_line(px, py, px - 1, py - 3, LEAF, 1.5)
		_line(px, py, px + 2, py - 5, LEAF, 1.5)


func _frontage(x: int, y: int, index: int) -> void:
	var side := -1 if index % 2 == 0 else 1
	var stage: int = _stages[index]
	_cypress(x + side * 107, y - 18, 87)
	_cypress(x + side * 94, y - 20, 68)
	_tree(x + side * 103, y - 5, 0.85, stage >= 2)
	_oval(x, y + 6, 104, 18, SHADOW)
	if stage > 0:
		_oval(x, y + 3, 96, 18, Color("#ffb74835"))
	_bush(x - side * 86, y + 8, stage >= 1)
	_bush(x + side * 99, y + 11, stage >= 2)


func _garden(x: int, y: int, index: int) -> void:
	var sign_x := -1 if index % 2 else 1
	_oval(x, y - 21, 88, 38, Color("#427e70"))
	_oval(x, y - 13, 74, 29, Color("#677e83"))
	_oval(x, y - 10, 67, 24, Color("#507473"))
	for i in 3:
		_cypress(x - sign_x * (77 - i * 17), y - 33, 65 - (i % 2) * 20)
	_tree(x + sign_x * 60, y - 29, 0.88 if index % 2 else 1.12, index % 3 == 0)
	_bush(x - 8, y - 41, index % 2 == 0)
	match index:
		2:
			_fountain(x - 7, y - 8)
		3:
			_tree(x - 3, y - 12, 1.2, true)
			_bench(x + 4, y - 1)
		4:
			_bench(x - 25, y - 21)
			_bike(x + 15, y + 1)
		5:
			_pond(x + 3, y - 7)
	_tree(x - sign_x * 77, y + 9, 0.75 if index == 4 else 0.9, index == 4)
	for i in 5:
		_bush(x + sign_x * (95 - 16 * i), y + 7 + i * 3, i % 2 == 0)
	_bush(x - sign_x * 49, y + 17, false)
	_bush(x - sign_x * 68, y + 18, true)
	if _stages[0] > 0:
		_glow(x - sign_x * 41, y - 19, 9)
		_dot(x - sign_x * 41, y - 19, 1.5, LIGHT)


func _connections(row: int) -> void:
	var y: int = ROWS[row] - 77
	var active: bool = _stages[row * 2] > 0
	if row > 0 and _stages[row * 2 - 1] == 0:
		return
	if row < 2 and _stages[row * 2 + 1] > 0:
		_wire([240,y, 245,y + 47, 247,y + 88, 246,y + 127, 240,y + 172],
				_stages[row * 2 + 2] > 0)
	_oval(240, y + 64, 8, 3.5, SHADOW)
	_box(237, y, 6, 64, INK)
	_box(238, y, 1.8, 64, STONE)
	_box(234, y + 55, 12, 9, DARK)
	_box(229, y + 1, 22, 4, INK)
	for i in 2:
		var d := -1 if i == 0 else 1
		var on: bool = _stages[row * 2 + i] > 0
		if i == 0 or active or row == 0:
			_wire([240 + d * 8,y, 240 + d * 17,y + 7, 240 + d * 29,y + 11,
				240 + d * 38,y + 12, 240 + d * 54,y + 8, 240 + d * 77,y - 8], on)
		_dot(240 + d * 8, y, 2.4, LIGHT if on else STONE)
	_lantern(240, y + 15, active)


func _wire(path: Array, on: bool) -> void:
	var points := PackedVector2Array()
	for i in range(0, path.size(), 2):
		points.append(Vector2(path[i], path[i + 1]))
	draw_polyline(points, INK, 4.8, true)
	if on:
		draw_polyline(points, Color("#ffa74240"), 10, true)
		draw_polyline(points, LAMP, 3.3, true)
		draw_polyline(points, LIGHT, 1.5, true)


func _lamp(x: float, y: float, on: bool) -> void:
	_oval(x, y, 11, 4, SHADOW)
	_box(x - 2, y - 36, 4, 36, INK)
	_box(x - 5, y - 5, 10, 5, INK)
	if on:
		_oval(x, y, 22, 8, Color("#ffe59525"))
	_lantern(x, y - 38, on)


func _lantern(x: float, y: float, on: bool) -> void:
	if on:
		_glow(x, y, 29)
	_shape([x - 7,y - 7, x,y - 13, x + 7,y - 7, x + 4,y + 6, x - 4,y + 6], INK)
	_dot(x, y - 13, 1.8, LAMP if on else STONE)
	_shape([x - 4.5,y - 5, x + 4.5,y - 5, x + 2.6,y + 4, x - 2.6,y + 4],
			LIGHT if on else STONE)
	if on:
		_box(x - 1, y - 5, 2, 9, Color.WHITE)
		_line(x - 4, y + 6, x + 4, y + 6, LAMP, 1.5)


func _cypress(x: float, y: float, h: float) -> void:
	_box(x - 2, y - 22, 4, 22, INK)
	_oval(x, y - h * 0.51, h * 0.13, h * 0.45, INK)
	_oval(x - 1, y - h * 0.57, h * 0.1, h * 0.4, PINE)
	_oval(x - 2.5, y - h * 0.68, h * 0.051, h * 0.26, LEAF)


func _tree(x: float, y: float, s: float, fruit: bool) -> void:
	_oval(x, y, 23 * s, 6 * s, SHADOW)
	_line(x, y, x - 1, y - 44 * s, INK, 8 * s)
	_line(x - 2, y, x - 3, y - 43 * s, Color("#945552"), 3 * s)
	for d in [-1, 1]:
		_line(x, y - 12 * s, x + d * 16 * s, y - 36 * s, INK, 4 * s)
	var canopy := [Vector3(-13, 42, 16), Vector3(14, 46, 17), Vector3(0, 59, 20),
		Vector3(1, 37, 14), Vector3(-13, 57, 12)]
	var green := LEAF if int(x) % 3 else Color("#48847d")
	var lime := Color("#7eaf82") if int(x) % 3 else Color("#6daea1")
	var lean := 1 if int(x) % 4 else -1
	for point in canopy:
		_dot(x + point.x * s * lean, y - point.y * s, (point.z + 1.8) * s, INK)
	for point in canopy:
		var cx: float = x + point.x * s * lean
		var cy: float = y - point.y * s
		_dot(cx, cy, point.z * s, PINE)
		_dot(cx - s, cy - 4 * s, (point.z - 4) * s, green)
		if point.y > 40:
			_oval(cx - 5 * s, cy - (point.z - 6) * s, 4 * s, 2.1 * s, lime)
			_dot(cx + 2 * s, cy - (point.z - 5) * s, 1.6 * s, lime)
		if fruit and point.z != 12:
			_dot(cx + 4 * s, cy, 2.4 * s, Color("#f4ad5c"))
			_dot(cx + 8 * s, cy + 3, 1.6 * s, TILE)


func _bush(x: float, y: float, flowers: bool) -> void:
	_oval(x, y, 16, 4, SHADOW)
	for i in 3:
		var cx := x - 9 + i * 9
		var cy := y - 5 - i % 2 * 4
		_dot(cx, cy, 7.7, PINE)
		_dot(cx - 1, cy - 2, 6, LEAF)
		if flowers:
			_dot(cx - 3, cy - 4, 2.3, PINK)
			_dot(cx + 1, cy - 6, 1.4, LIGHT)


func _bench(x: float, y: float) -> void:
	_oval(x, y, 29, 5, SHADOW)
	for side in [-18, 18]:
		_box(x + side, y - 20, 3, 21, INK)
	for dy in [-19, -13, -7]:
		_box(x - 23, y + dy, 46, 5, INK)
		_box(x - 21, y + dy, 42, 3.8, TILE)
		_box(x - 21, y + dy, 42, 1.2, Color("#ecb380"))


func _bike(x: float, y: float) -> void:
	_oval(x, y, 23, 4, SHADOW)
	for cx in [x - 12, x + 12]:
		_dot(cx, y - 8, 9, INK)
		_dot(cx, y - 8, 6.7, PINE)
	_line(x - 12, y - 8, x - 5, y - 17, LAMP, 2)
	_line(x - 12, y - 8, x, y - 8, LAMP, 2)
	_line(x - 6, y - 19, x, y - 8, LAMP, 2)
	_line(x, y - 8, x + 9, y - 17, LAMP, 2)
	_line(x + 12, y - 8, x + 8, y - 22, LIGHT, 2)
	_box(x - 10, y - 21, 8, 3, INK)
	_box(x + 4, y - 23, 8, 3, INK)


func _fountain(x: float, y: float) -> void:
	_oval(x, y, 51, 17, SHADOW)
	_oval(x, y - 5, 45, 15, DARK)
	_oval(x, y - 9, 45, 15, STONE)
	_oval(x, y - 9, 40, 11, Color("#277593"))
	_oval(x, y - 8, 30, 7, Color("#459caa"))
	_box(x - 5, y - 34, 10, 28, DARK)
	_box(x - 5, y - 34, 4, 28, STONE)
	_oval(x, y - 30, 18, 6, DARK)
	_oval(x, y - 34, 20, 6, STONE)
	_oval(x, y - 34, 17, 4, MINT)
	for d in [-1, 1]:
		draw_arc(Vector2(x + 7 * d, y - 45), 7, PI, TAU, 14, MINT, 1.8, true)
		_line(x + 14 * d, y - 45, x + 14 * d, y - 35, MINT, 1.7)
		_line(x + 19 * d, y - 32, x + 21 * d, y - 11, MINT, 2)
		_oval(x + 21 * d, y - 9, 6, 1.5, MINT)
		_dot(x + 15 * d, y - 17, 1.3, LIGHT)
	_line(x, y - 35, x, y - 51, MINT, 2.5)
	_dot(x, y - 56, 2, MINT)


func _pond(x: float, y: float) -> void:
	_oval(x, y - 10, 54, 22, PINE)
	_oval(x, y - 11, 51, 19, Color("#316988"))
	_oval(x, y - 11, 43, 15, Color("#398695"))
	for i in 5:
		var cx := x - 32 + 15 * i
		var cy := y - 18 + i % 2 * 15
		_oval(cx, cy, 6, 2.2, LEAF)
		_dot(cx, cy - 2, 2.4, PINK)
		_line(cx + 2, cy + 4, cx + 9, cy + 4, MINT, 1.2)
	_oval(x + 5, y - 9, 11, 2, MINT)
	_oval(x + 5, y - 13, 9, 5, LIGHT)
	_dot(x, y - 20, 5, LIGHT)
	_dot(x - 1, y - 21, 1.2, INK)
	_box(x - 9, y - 19, 6, 2.5, LAMP)


func _tracks() -> void:
	_box(0, 549, 480, 51, DARK)
	for x in range(0, 480, 18):
		_line(x, 562, x - 6, 592, INK, 7)
		_line(x, 562, x - 6, 592, Color("#485069"), 4)
	for y in [567, 586]:
		_box(0, y, 480, 5, INK)
		_box(0, y, 480, 2.2, STONE)
	for y in [548, 597]:
		_box(0, y, 480, 3, STONE)
		_box(0, y + 2, 480, 1.5, INK)
	for side in [-1, 1]:
		var x: int = 240 + side * 207
		_bush(x, 557, _stages[5] > 0)
		_bush(x + side * 21, 561, true)
		_bush(x + side * 28, 592, false)
		if _stages[5] > 0:
			_lamp(x + side * 16, 555, true)


func _draw_traffic() -> void:
	_paper = _traffic
	var t := 0.0 if _still else _time
	for index in 6:
		if _stages[index] == 0:
			break
		var row := index >> 1
		var y: float = ROWS[row] + 61
		var direction := 1 if index % 2 == 0 else -1
		var phase := t * 0.49 + index * 0.28
		var center := 240 - direction * 108
		if row == 2:
			# The platform is narrow, between the name plates and the far rail.
			y = 564
		_walker(center + direction * sin(phase) * 78, y, Color("#ffbc5d") if direction > 0 else PINK,
				t, direction if cos(phase) >= 0 else -direction)
		if _stages[index] >= 2:
			_walker(center + direction * 76 * cos(phase), y + (2 if row == 2 else 5), MINT, t + 0.3,
					-direction if sin(phase) >= 0 else direction)
	if _stages[5] > 0:
		var phase := t * 0.48
		var pos := clampf(cos(phase) * 1.13, -1, 1)
		_tram(240 + 160 * pos, -1 if sin(phase) >= 0 else 1, t)


func _walker(x: float, y: float, coat: Color, t: float, facing: int) -> void:
	var stride := 2.7 * sin(t * 12)
	_oval(x, y, 7, 2.4, SHADOW)
	_line(x, y - 7, x - stride, y, INK, 3)
	_line(x, y - 7, x + stride, y, INK, 3)
	y -= absf(stride) * 0.4
	_dot(x, y - 10, 5.2, INK)
	_box(x - 4, y - 11, 8, 6, coat)
	_dot(x, y - 10, 4, coat)
	_dot(x, y - 16, 5, INK)
	_dot(x + facing * 0.9, y - 15.3, 3.6, Color("#ffc08a"))
	_oval(x - facing, y - 18, 4.5, 3, INK)
	_box(x + facing * 5 - 2, y - 8, 5, 5, Color("#da8561"))


func _tram(x: float, d: int, t: float) -> void:
	var red := Color("#c74440")
	var cream := Color("#ffe3a8")
	var nose := x + d * 45
	_oval(x, 587, 59, 7, SHADOW)
	for cx in [x - 30, x + 30]:
		_dot(cx, 581, 7, INK)
		_dot(cx, 581, 3.5, STONE)
	_box(x - 44, 578, 88, 5, INK)
	_box(x - 50, 549, 100, 31, INK)
	_box(x - 48, 550, 96, 28, red)
	_box(x - 48, 551, 96, 15, cream)
	_box(x - 48, 567, 96, 1.5, LAMP)
	for i in 8:
		var cx := x - 42 + i * 12
		_box(cx - 5, 552, 10, 13, DARK)
		_box(cx - 4, 553, 8, 10, LAMP)
		_box(cx - 4, 553, 8, 6, LIGHT)
		if i in [1, 3, 4, 6]:
			_dot(cx, 560, 2.5, TILE)
			_box(cx - 3, 562, 6, 2, TILE)
		if i == 1 or i == 6:
			_box(cx - 5, 565, 10, 13, DARK)
			_box(cx - 3, 565, 6, 9, TILE)
	_box(x - 53, 546, 106, 5, INK)
	_box(x - 50, 545, 100, 3, STONE)
	_box(x - 35, 543, 70, 3, DARK)
	_box(x - 46, 576, 92, 1.4, cream)
	_dot(x, 572, 3.2, cream)
	_dot(x, 572, 1.6, red)
	_glow(nose, 572, 16 + sin(t * 3))
	_dot(nose, 572, 3, LIGHT)
	_box(x - 51, 578, 102, 3, INK)


func _glow(x: float, y: float, r: float) -> void:
	for i in 4:
		_dot(x, y, r * (1 - i * 0.22), Color(1, 0.69, 0.2, 0.045 + 0.026 * i))


func _dot(x: float, y: float, radius: float, color: Color) -> void:
	_paper.draw_circle(Vector2(x, y), radius, color, true, -1, true)


func _oval(x: float, y: float, rx: float, ry: float, color: Color) -> void:
	_paper.draw_set_transform(Vector2(x, y), 0, Vector2(1, ry / rx))
	_paper.draw_circle(Vector2.ZERO, rx, color, true, -1, true)
	_paper.draw_set_transform(Vector2.ZERO)


func _box(x: float, y: float, w: float, h: float, color: Color) -> void:
	_paper.draw_rect(Rect2(x, y, w, h), color)


func _line(x: float, y: float, u: float, v: float, color: Color, w: float) -> void:
	_paper.draw_line(Vector2(x, y), Vector2(u, v), color, w, true)


func _shape(coords: Array, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		points.append(Vector2(coords[i], coords[i + 1]))
	_paper.draw_colored_polygon(points, color)
