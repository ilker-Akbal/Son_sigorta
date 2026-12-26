extends Control
## Each district is drawn in the same 480 × 600 space as its six businesses.
## Only the traffic and electricity pulses redraw while the map is idle.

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
var _district := "cinar"
var _center_level := 0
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
	set_process(not _still and _stages.max() > 0)


func present(stages: Array, still: bool, theme_id: String, district := "cinar", center_level := 0) -> void:
	if stages != _stages or theme_id != _theme_id or _district != district or _center_level != center_level:
		_center_level = center_level
		_district = district
		_stages = stages.duplicate()
		_theme_id = theme_id
		queue_redraw()
	elif still == _still:
		return
	_still = still
	set_process(not still and _stages.max() > 0)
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
			_frontage(x, y, index)
		_connections(row)
	_hub()
	match _district:
		"pier": _sea()
		"market": _promenade()
		_: _tracks()


func _sky() -> void:
	var zenith := Color("#233358")
	var horizon := Color("#ffbb8c")
	var haze := Color("#896d91")
	match _district:
		"market":
			haze = Color("#af5f89")
			horizon = Color("#ffcd91")
		"pier":
			zenith = Color("#153759")
			haze = Color("#407d9c")
			horizon = Color("#fbb89f")
		"industry":
			haze = Color("#8f5861")
			horizon = Color("#f89c61")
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
	_skyline(ridge)
	for i in 25:
		var x := i * 20 - 5
		var y := 65 + 5 * sin(i * 0.82) - (i * 5) % 9
		_box(x, y, 21, 31, DARK if i % 3 else ridge)
		_shape([x - 1,y, x + 10,y - 6, x + 22,y], ridge)
		for j in 3:
			if (i + j) % 3 != 0:
				_box(x + 3 + j * 6, y + 4, 2.7, 3.7, LIGHT if (j + i) % 4 else LAMP)
		_box(x + 14, y + 11, 3, 3, LAMP)


func _skyline(ridge: Color) -> void:
	match _district:
		"pier":
			for x in [180, 300]:
				_box(x - 3, 29, 6, 38, ridge)
				_dot(x, 29, 2, PINK)
			for i in 31:
				var x := 120 + i * 8
				var y := 31 + 19 * absf(sin((x - 180) * PI / 120))
				_line(x, y, x, 56, ridge, 1)
				_dot(x, y, 1.6, LIGHT)
			_box(117, 55, 246, 4, ridge)
		"industry":
			for i in 5:
				var x := 182 + i * 27
				var y := 24 + i % 3 * 10
				_shape([x-8,70, x-5,y, x+5,y, x+8,70], ridge)
				_box(x - 6, y, 12, 4, TILE)
				_dot(x, y, 1.6, LIGHT)
				_oval(x + 8, y - 5, 11, 3, Color("#fcdec337"))
				_oval(x + 22, y - 8, 15, 4, Color("#fcdec31d"))
		"market":
			for i in 5:
				var x := 176 + i * 32
				var y := 54 - 6 * (2 - absi(i - 2))
				_dot(x, y, 17, ridge)
				_box(x - 16, y, 32, 29, ridge)
				_line(x, y - 24, x, y - 14, ridge, 2)
				_dot(x, y - 24, 1.7, LIGHT)
				for j in 4:
					_box(x - 10 + j * 6, y + 2, 2, 6, LAMP)
			_bunting(0, 7, 480, 13, 32)
		_:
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


func _bunting(x: float, y: float, w: float, sag: float, count: int) -> void:
	var last := Vector2(x, y)
	for i in range(1, count + 1):
		var ratio := float(i) / count
		var next := Vector2(x + w * ratio, y + sag * 4 * ratio * (1 - ratio))
		_line(last.x, last.y, next.x, next.y, INK, 1.5)
		var a := last.lerp(next, 0.2)
		var b := last.lerp(next, 0.8)
		_shape([a.x,a.y, b.x,b.y, (a.x+b.x)*0.5,a.y+7], [MINT, PINK, LAMP][i % 3])
		last = next


func _streets() -> void:
	var road: Color = {"market": Color("#725062"), "pier": Color("#235976"),
			"industry": Color("#514456")}.get(_district, Color("#384f70"))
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
	var deck: Color = {"market": Color("#865c58"), "pier": Color("#446e81"),
			"industry": Color("#705966")}.get(_district, PINE)
	for edge in [[5, SHADOW], [2, INK], [0, STONE], [-3, road], [-7, deck]]:
		var dy: int = edge[0]
		var tone: Color = edge[1]
		_shape([x - 105,top, x + 105,top, x + 112,top + 12, x + 112,y + 19 + dy,
			x + 96,y + 32 + dy, x - 96,y + 32 + dy, x - 112,y + 19 + dy,
			x - 112,top + 12], tone)
	_line(x - 99, y + 31, x + 95, y + 31, Color("#9aacba"), 1)
	for i in 9:
		_line(x - 85 + i * 21, y + 30, x - 84 + i * 21, y + 34, DARK, 1)
	if _district != "cinar":
		for i in range(8, depth + 15, 10):
			_line(x-104, top+i, x+102, top+i, Color("#14254145"), 1)
		return
	_oval(x, top + depth * 0.65, 102, depth * 0.52, Color("#306766"))
	for i in 9:
		var px := x - 96 + i * 22 + fmod(i * 9 + x, 13)
		var py := top + 7 + fmod(i * 13 + y, 26)
		_line(px, py, px - 1, py - 3, LEAF, 1.5)
		_line(px, py, px + 2, py - 5, LEAF, 1.5)


func _frontage(x: int, y: int, index: int) -> void:
	var side := -1 if index % 2 == 0 else 1
	var stage: int = _stages[index]
	var edge := x + side * 93
	match _district:
		"pier":
			_line(edge, y - 85, edge, y + 4, INK, 4)
			_line(edge, y - 80, edge - side * 32, y - 11, INK, 1.5)
			_shape([edge,y-84, edge+side*21,y-79, edge,y-74], TILE)
			_box(edge - 8, y - 17, 16, 25, DARK)
			_dot(edge, y - 14, 12, LIGHT)
			_dot(edge, y - 14, 9, TILE)
			_dot(edge, y - 14, 6, INK)
		"industry":
			for i in 2:
				var py := y - 75 + i * 26
				var px := edge + side * i * 10
				_box(px - 6, py, 12, y - py, INK)
				_box(px - 4, py, 8, y - py, STONE)
				_box(px - 6, py, 12, 8, TILE)
				_line(px, py + 10, px, py + 24, LIGHT, 2)
			for i in 4:
				var px := edge - 20 + i * 9
				_line(px, y + 5, px + 5, y - 5, INK, 8)
				_line(px, y + 5, px + 5, y - 5, LAMP, 4)
		"market":
			_tree(x + side * 103, y - 4, 1.03, true)
			_line(edge, y - 82, edge, y, INK, 3)
			_bunting(mini(edge, x), y - 82, 93, 16, 7)
		_:
			_cypress(x + side * 107, y - 18, 87)
			_cypress(x + side * 94, y - 20, 68)
			_tree(x + side * 103, y - 5, 0.85, stage >= 2)
	_oval(x, y + 6, 104, 18, SHADOW)
	if stage > 0:
		_oval(x, y + 3, 96, 18, Color("#ffb74835"))
	if _district in ["market", "cinar"]:
		_bush(x - side * 86, y + 8, stage >= 1)
		_bush(x + side * 99, y + 11, stage >= 2)


func _connections(row: int) -> void:
	# Every service is independent. A player can power the right one first.
	var y: int = ROWS[row] - 77
	var active: bool = _stages[row * 2] > 0 or _stages[row * 2 + 1] > 0
	if row != 1:
		_wire([240,259, 240,y], active)
		_oval(240, y + 64, 8, 3.5, SHADOW)
		_box(237, y, 6, 64, INK)
		_box(238, y, 1.8, 64, STONE)
		_box(234, y + 55, 12, 9, DARK)
		_box(229, y + 1, 22, 4, INK)
		_lantern(240, y + 15, active)
	for i in 2:
		var d := -1 if i == 0 else 1
		var on: bool = _stages[row * 2 + i] > 0
		# Finish behind the facade, including the narrow clock tower and crane.
		_wire([240 + d * 8,y, 240 + d * 17,y + 7, 240 + d * 29,y + 11,
				240 + d * 38,y + 12, 240 + d * 54,y + 8, 240 + d * 76,y + 1,
				240 + d * 115,y + 14], on)
		_dot(240 + d * 8, y, 2.4, LIGHT if on else STONE)


func _hub() -> void:
	# Keep the transformer within the touch corridor between the buildings.
	_oval(240, 329, 23, 5, SHADOW)
	_glow(240, 287, 36)
	var body: Color = [STONE, LEAF, TILE, Color("#cd8236")][mini(3, floori(_center_level / 5.0))]
	_box(220, 268, 40, 58, INK)
	_box(222, 270, 36, 54, body)
	_box(225, 275, 30, 46, DARK)
	_box(218, 324, 44, 6, INK)
	_box(220, 325, 40, 2, STONE)
	for x in [228, 240, 252]:
		_box(x - 2, 255, 4, 14, INK)
		for i in 3:
			_box(x - 4, 256 + i * 4, 8, 2, MINT if _center_level > i else STONE)
		_dot(x, 254, 2, LIGHT)
	_box(217, 266, 46, 7, INK)
	_box(219, 267, 42, 3, LAMP)
	_dot(240, 288, 16, INK)
	_dot(240, 288, 14, LAMP if _center_level < 14 else MINT)
	_dot(240, 288, 12, LIGHT)
	_shape([240,277, 248,277, 242,286, 248,286, 235,300, 238,290, 232,290], INK)
	_box(226, 304, 28, 17, INK)
	draw_string(ThemeDB.fallback_font, Vector2(226, 318), str(_center_level),
			HORIZONTAL_ALIGNMENT_CENTER, 28, 16, LIGHT)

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


func _sea() -> void:
	_box(0, 548, 480, 52, Color("#195572"))
	_box(0, 548, 480, 18, Color("#96685c"))
	for y in [548, 557, 566]:
		_line(0, y, 480, y, INK, 2)
	for x in range(14, 480, 50):
		_box(x - 3, 558, 7, 16, INK)
		_box(x - 4, 557, 9, 4, STONE)
		for j in 3:
			_line(x + j * 4, 580 + j * 7, x + 17 - j, 580 + j * 7, Color("#70bfd566"), 2)


func _promenade() -> void:
	_box(0, 551, 480, 49, Color("#9f655b"))
	for i in 5:
		_line(0, 552 + i * 10, 480, 552 + i * 10, Color("#694958"), 1)
		for j in 20:
			var x := j * 24 + i % 2 * 12
			_line(x, 552 + i * 10, x, 562 + i * 10, Color("#694958"), 1)
	_bench(37, 586)
	_bike(443, 588)
	_lamp(8, 584, _stages[4] > 0)
	_lamp(472, 584, _stages[5] > 0)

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
		if _district == "cinar":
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
			continue
		var row := index >> 1
		var y: float = ROWS[row] + 61
		var direction := 1 if index % 2 == 0 else -1
		var phase := t * 0.49 + index * 0.28
		var center := 240 - direction * 108
		if not _still:
			# Pulse stays on the exposed length of wire beside each lot.
			var arc := fposmod(t * 0.72 + index * 0.23, 1.0)
			var px := 240 - direction * (17 + 30 * arc)
			var py: float = ROWS[row] - 70 + 5 * sin(arc * PI * 0.8)
			_glow(px, py, 8)
			_dot(px, py, 2.4, LIGHT)
		if row == 2:
			# The platform is narrow, between the name plates and the far rail.
			y = 564
		_walker(center + direction * sin(phase) * 78, y, Color("#ffbc5d") if direction > 0 else PINK,
				t, direction if cos(phase) >= 0 else -direction)
		if _stages[index] >= 2:
			_walker(center + direction * 76 * cos(phase), y + (2 if row == 2 else 5), MINT, t + 0.3,
					-direction if sin(phase) >= 0 else direction)
	if _stages.max() <= 0:
		return
	var wave := t * 0.48
	var pos := clampf(cos(wave) * 1.13, -1, 1)
	var facing := -1 if sin(wave) >= 0 else 1
	match _district:
		"market":
			_handcart(240 + 128 * pos, facing, t)
		"pier":
			_boat(240 + 161 * pos, 584 + 1.6 * sin(4*t), facing)
		"industry":
			_freight(240 + 153 * pos, t)
		_:
			if _stages[5] > 0:
				_tram(240 + 160 * pos, facing, t)


func _handcart(x: float, facing: int, t: float) -> void:
	_oval(x, 590, 33, 4, SHADOW)
	_walker(x - facing * 33, 590, MINT, t, facing)
	_line(x, 583, x - facing * 29, 578, INK, 3)
	_box(x - 21, 567, 42, 15, INK)
	_box(x - 19, 568, 38, 11, TILE)
	_line(x - 18, 576, x + 18, 576, LAMP, 1.5)
	for i in 8:
		_dot(x - 16 + i * 4.5, 567 - i % 2 * 3, 4, [MINT, LAMP, PINK][i % 3])
	for px in [x - 13, x + 13]:
		_dot(px, 585, 7, INK)
		_dot(px, 585, 4, STONE)
		_dot(px + 2 * sin(t*8), 585 + 2 * cos(t*8), 1, LIGHT)


func _boat(x: float, y: float, facing: int) -> void:
	_oval(x, y + 10, 56, 4, Color("#65b9d5"))
	_shape([x-44,y-3, x+44,y-3, x+30,y+10, x-32,y+10], INK)
	_shape([x-40,y, x+40,y, x+32,y+7, x-32,y+7], TILE)
	_box(x - 25, y - 20, 50, 18, INK)
	_box(x - 23, y - 18, 46, 14, LIGHT)
	for i in 5:
		_box(x - 20 + i * 8.5, y - 16, 6, 8, DARK)
	_box(x - 28, y - 22, 56, 4, TILE)
	_box(x - 6, y - 31, 12, 9, INK)
	_box(x - 6, y - 29, 12, 3, LIGHT)
	_glow(x + 36 * facing, y - 6, 9)
	_dot(x + 36 * facing, y - 6, 2, LIGHT)


func _freight(x: float, t: float) -> void:
	_oval(x, 589, 75, 6, SHADOW)
	_box(x - 70, 578, 140, 6, INK)
	for i in 3:
		var px := x - 69 + i * 47
		_box(px, 551, 44, 29, INK)
		_box(px + 2, 553, 40, 25, [TILE, LEAF, STONE][i])
		for j in 6:
			_line(px+6+j*6, 555, px+6+j*6, 576, SHADOW, 2)
		for wheel in [px+9, px+35]:
			_dot(wheel, 585, 6.5, INK)
			_dot(wheel, 585, 4, STONE)
			_dot(wheel + 2*sin(t*8), 585 + 2*cos(t*8), 1, LIGHT)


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
