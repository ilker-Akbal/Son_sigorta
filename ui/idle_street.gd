extends Control
## Cache permanent city layers together. Moving objects and connection
## sparks render separately so panning or animation never rebuilds the city.
signal energized(index: int)

const FRAME := Vector2(1280, 1580)
const CACHE_SCALE := 1.25 # 1600 × 1975 RGBA, ~12 MiB, within 2048 on both axes.
const PLANT := Rect2(449, 638, 382, 270)
const PLOTS := [
	Vector2(80, 105), Vector2(351, 89), Vector2(36, 300),
	Vector2(345, 286), Vector2(55, 502), Vector2(340, 473),
	Vector2(737, 96), Vector2(1012, 125), Vector2(697, 272),
	Vector2(1035, 304), Vector2(719, 457), Vector2(995, 510),
	Vector2(74, 925), Vector2(354, 961), Vector2(43, 1121),
	Vector2(363, 1148), Vector2(99, 1321), Vector2(384, 1352),
	Vector2(739, 966), Vector2(1027, 916), Vector2(710, 1156),
	Vector2(1040, 1110), Vector2(673, 1362), Vector2(997, 1335)
]
const BOOKMARKS := {
	"cinar": Vector2(285, 362), "market": Vector2(951, 368),
	"pier": Vector2(314, 1215), "industry": Vector2(948, 1210)
}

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
const TRACK_TINT := Color("#475c79")
const ASPHALT := Color("#354862")
const BRANCH_SECONDS := 0.69
const TRUNK_X := [302, 954, 302, 954]
const CROSS_Y := 737
var _stages := []
var _theme_id := ""
var _still := false
var _capacity := 2
var _time := 0.0
var _elapsed := 0.0
var _city := SubViewport.new()
var _ground := Node2D.new()
var _traffic := Node2D.new()
var _grid := Node2D.new()
var _station := Node2D.new()
var _plots: Array[Node2D] = []
var _visible_lots: Array[bool] = []
var _plant_visible := true
var _routes := []
var _connecting := {}
var _view := Rect2(Vector2.ZERO, FRAME)
var _paper: CanvasItem


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	size = FRAME
	_city.size = Vector2i(FRAME * CACHE_SCALE)
	_city.disable_3d = true
	_city.gui_disable_input = true
	_city.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_city)
	var backdrop := Sprite2D.new()
	backdrop.centered = false
	backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	backdrop.scale = Vector2.ONE / CACHE_SCALE
	backdrop.texture = _city.get_texture()
	add_child(backdrop)
	_ground.draw.connect(_draw_terrain)
	_city.add_child(_ground)
	_stages.resize(PLOTS.size())
	_stages.fill(0)
	for i in PLOTS.size():
		_routes.append(_route(i))
		var layer := Node2D.new()
		layer.draw.connect(_draw_lot.bind(i))
		_plots.append(layer)
		_visible_lots.append(true)
		_city.add_child(layer)
	_grid.draw.connect(_draw_grid)
	_station.draw.connect(_draw_plant)
	_traffic.draw.connect(_draw_traffic)
	_city.add_child(_grid)
	_city.add_child(_station)
	add_child(_traffic)


func _ready() -> void:
	_city.canvas_transform = Transform2D.IDENTITY.scaled(Vector2.ONE * CACHE_SCALE)


func present(stages: Array, still: bool, theme_id: String, capacity: int) -> void:
	assert(stages.size() == PLOTS.size())
	var changed := _theme_id != theme_id
	var redraw := changed or capacity != _capacity or (still and not _connecting.is_empty())
	if changed:
		_theme_id = theme_id
		_ground.queue_redraw()
	for i in PLOTS.size():
		# Building detail belongs to IdleBuilding. The ground needs only its light.
		if (stages[i] > 0) != (_stages[i] > 0) or changed:
			redraw = true
			_plots[i].queue_redraw()
		if stages[i] == 0:
			_connecting.erase(i)
	if redraw:
		_grid.queue_redraw()
		_city.render_target_update_mode = SubViewport.UPDATE_ONCE
	if capacity != _capacity or changed:
		_capacity = capacity
		_station.queue_redraw()
	_stages = stages.duplicate()
	_still = still
	if still:
		for i in _connecting:
			_plots[i].queue_redraw()
		_connecting.clear()
	set_process(not still)
	_traffic.queue_redraw()


func set_view(world_rect: Rect2) -> void:
	_view = world_rect.grow(16)
	for i in PLOTS.size():
		_visible_lots[i] = _view.intersects(Rect2(PLOTS[i], Vector2(188, 150)).grow(72))
	_plant_visible = _view.intersects(PLANT.grow(20))
	_traffic.queue_redraw()


func is_connecting(index: int) -> bool:
	return _connecting.has(index)


func connect_branch(index: int) -> void:
	if _still or index < 0 or index >= PLOTS.size() or _stages[index] == 0:
		return
	_connecting[index] = 0.0
	_plots[index].queue_redraw()
	_grid.queue_redraw()
	_city.render_target_update_mode = SubViewport.UPDATE_ONCE
	_traffic.queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_elapsed += delta
	if _elapsed < 1.0 / 24.0:
		return
	for i in _connecting.keys():
		_connecting[i] += _elapsed / BRANCH_SECONDS
		if _connecting[i] >= 1.0:
			_connecting.erase(i)
			_plots[i].queue_redraw()
			_grid.queue_redraw()
			_city.render_target_update_mode = SubViewport.UPDATE_ONCE
			energized.emit(i)
	_elapsed = 0.0
	_traffic.queue_redraw()


func _draw_terrain() -> void:
	_paper = _ground
	_terrain()
	_skyline()
	_roads()
	_neighborhoods()


func _route(i: int) -> PackedVector2Array:
	var site: Vector2 = PLOTS[i]
	@warning_ignore("integer_division")
	var x: float = TRUNK_X[i / 6]
	var y := site.y + 39
	var side := -1 if x < FRAME.x / 2 else 1
	var path := PackedVector2Array([Vector2(640 + side * 146, CROSS_Y), Vector2(x, CROSS_Y), Vector2(x, y)])
	var target := site.x + 94
	for step in range(1, 13):
		var u := step / 12.0
		path.append(Vector2(lerpf(x, target, u), y + u * 8 + 13 * sin(PI * u)))
	return path


func _live(index: int) -> bool:
	return _stages[index] > 0 and not _connecting.has(index)


func _lead_color() -> Color:
	match _theme_id:
		"copper": return Color("#ff8855")
		"night": return Color("#6be8ff")
	return LAMP


func _lit_line(path: PackedVector2Array) -> void:
	var tone := _lead_color()
	_paper.draw_polyline(path, Color(tone, 0.25), 10, true)
	_paper.draw_polyline(path, tone, 4, true)
	_paper.draw_polyline(path, LIGHT, 1.4, true)


func _draw_grid() -> void:
	_paper = _grid
	# Two cross-town feeds split into four common risers. Only the final
	# curved service drop is per business. Each shared segment draws once.
	for side in [-1, 1]:
		var first := 0 if side < 0 else 1
		var connected := false
		for branch in [first, first + 2]:
			var end := float(CROSS_Y)
			var active := end
			for i in range(branch * 6, branch * 6 + 6):
				var cable: PackedVector2Array = _routes[i]
				var y := cable[2].y
				if absf(y - CROSS_Y) > absf(end - CROSS_Y):
					end = y
				if _live(i) and absf(y - CROSS_Y) > absf(active - CROSS_Y):
					active = y
					connected = true
			var junction: Vector2 = _routes[branch * 6][1]
			_paper.draw_line(junction, Vector2(junction.x, end), INK, 6, true)
			if active != CROSS_Y:
				_lit_line(PackedVector2Array([junction, Vector2(junction.x, active)]))
		var main: PackedVector2Array = _routes[first * 6].slice(0, 2)
		_paper.draw_polyline(main, INK, 7, true)
		if connected:
			_lit_line(main)
		_relay(main[1], connected, side)
	for i in PLOTS.size():
		var path: PackedVector2Array = _routes[i].slice(2)
		_paper.draw_polyline(path, INK, 4.5, true)
		if _live(i):
			_lit_line(path)
		var turn := -1 if path[-1].x < path[0].x else 1
		_line(path[0].x, path[0].y, path[0].x + turn * 11, path[0].y, INK, 4)
		_dot(path[0].x + turn * 8, path[0].y + 1, 2.8, LIGHT if _live(i) else STONE)


func _relay(p: Vector2, active: bool, side: int) -> void:
	var y := p.y
	var x := p.x
	_oval(x, y+37, 17, 6, SHADOW)
	_box(x-4, y, 8, 36, INK)
	_box(x-2, y, 2, 36, STONE)
	_box(x-15, y-3, 30, 6, INK)
	_dot(x, y, 8, INK)
	_dot(x, y, 4.5, _lead_color() if active else STONE)
	_lantern(x + 12 * side, y + 3, active)


func _connect_spark(i: int, fraction: float) -> void:
	var path: PackedVector2Array = _routes[i]
	var span := 0.0
	for j in range(1, path.size()):
		span += path[j].distance_to(path[j - 1])
	var remaining := span * fraction
	var trail := PackedVector2Array([path[0]])
	for j in range(1, path.size()):
		var length := path[j].distance_to(path[j - 1])
		if remaining < length:
			trail.append(path[j - 1].lerp(path[j], remaining / length))
			break
		trail.append(path[j])
		remaining -= length
	_lit_line(trail)
	var tip := trail[-1]
	_glow(tip.x, tip.y, 24)
	_dot(tip.x, tip.y, 6, LIGHT)
	_dot(tip.x, tip.y, 3, Color.WHITE)


func _terrain() -> void:
	# The old town sits on a continuous green ridge. Clay paving spreads out
	# from the market, and the quay follows the contour of the water.
	_box(0, 0, FRAME.x, FRAME.y, Color("#25495a"))
	_shape([0,80, 550,80, 617,344, 553,555, 430,787, 0,825], Color("#244d54"))
	_shape([684,88, 1280,82, 1280,807, 862,793, 811,585, 625,464], Color("#574459"))
	_shape([640,941, 880,807, 1280,785, 1280,1580, 593,1580], Color("#4d4859"))
	_shape([0,825, 385,788, 541,897, 672,973, 667,1460, 593,1580, 0,1580], Color("#1a4664"))
	for i in 26:
		var y := 824 + i * 30
		for j in 11:
			var x := j * 62 + (i * 31 + j * 7) % 29
			_line(x, y, x + 28, y, Color("#559bbd4e"), 2)
			_line(x - 9, y + 5, x + 12, y + 5, Color("#8aced654"), 1)
	var quay := [0,804, 400,800, 640,899, 645,1286, 604,1368, 604,1531,
		364,1531, 340,1452, 316,1452, 316,1501, 41,1501, 41,1300, 0,1269,
		0,1100, 46,1083, 46,930, 0,896]
	_shape(quay, Color("#3b576a"))
	var shore := _poly(quay)
	_paper.draw_polyline(shore, INK, 14, true)
	_paper.draw_polyline(shore, Color("#946758"), 9, true)
	_paper.draw_polyline(shore, STONE, 2, true)
	for i in range(58, 312, 35):
		_bollard(i, 1504)
	for i in range(379, 598, 35):
		_bollard(i, 1534)
	# Receding cobbles, scattered grass and the loose warehouse yard.
	for j in 41:
		var y := 112 + j * 17
		for i in range(j % 2 * 17, 590, 51):
			_line(i, y, i + 5, y - 6, Color("#45787583"), 2)
			_line(i, y, i - 4, y - 5, Color("#66aa8672"), 1)
		for i in range(704 + j % 2 * 16, 1280, 41):
			_line(i, y, i + 29, y, Color("#8760718a"), 1.2)
			_line(i - 2, y - 2, i + 33, y - 2, Color("#2023455d"), 1.2)
	for x in range(690, 1281, 95):
		for y in range(877, 1580, 66):
			_line(x, y, x + 95, y, Color("#282a4355"), 2)
			_line(x, y, x, y + 64, Color("#282a4355"), 2)
			_line(x + 4, y + 3, x + 19, y + 3, Color("#bc988533"), 2)
	if _theme_id == "night":
		_box(0, 0, FRAME.x, FRAME.y, Color("#13235148"))
	elif _theme_id == "copper":
		_box(0, 0, FRAME.x, FRAME.y, Color("#813f4327"))


func _bollard(x: float, y: float) -> void:
	_box(x - 4, y - 10, 8, 17, INK)
	_box(x - 5, y - 10, 10, 4, TILE)


func _skyline() -> void:
	var night := _theme_id == "night"
	var zenith := Color("#23375c")
	var haze := Color("#966684")
	var horizon := Color("#ffc396")
	if night:
		zenith = Color("#111f46")
		haze = Color("#48588d")
		horizon = Color("#8ebad0")
	elif _theme_id == "copper":
		zenith = Color("#492f4a")
		haze = Color("#b15d6b")
		horizon = Color("#ffce83")
	for y in range(0, 100, 2):
		var t := y / 100.0
		_box(0, y, 1280, 2, zenith.lerp(haze, t).lerp(horizon, t * t))
	for i in 123:
		var px := (i * 307 + i * i * 13) % 1280
		var py := (i * 43 + 17) % 53
		if absi(px - 360) > 22:
			_dot(px, py, 1.15 if i % 3 else 0.6, LIGHT)
	for x in [115, 510, 715, 1141]:
		_oval(x + 10, 38, 64, 2, Color("#fff5d32f"))
		_oval(x + 27, 34, 19, 4, Color("#fff5d324"))
		_oval(x + 9, 39, 25, 4, Color("#fff5d324"))
	_glow(360, 27, 33)
	_dot(360, 27, 16, LIGHT)
	_dot(367, 23, 15.4, zenith.lerp(haze, 0.23))
	_line(389, 23, 389, 33, LIGHT, 1.5)
	_line(385, 28, 393, 28, LIGHT, 1.5)
	var ridge := DARK.lerp(haze, 0.45)
	for i in 95:
		var x := 14 * i
		var y := 50 + 8 * sin(i * 0.52) + 8 * cos(i * 0.2) + i % 9
		_box(x, y, 16, 40, ridge)
		if i % 3:
			_box(x + 5, y + 5, 3, 2, horizon)
	for x in [236, 906]:
		_oval(x, 66, 26, 21, DARK)
		_box(x-31, 65, 62, 25, DARK)
		_line(x, 46, x, 39, DARK, 2)
		_dot(x, 40, 1.6, LIGHT)
		for px in [x - 33, x + 33]:
			_box(px - 2, 40, 5, 40, DARK)
			_shape([px - 3,40, px + 4,40, px+1,23], DARK)
			_box(px - 4, 48, 9, 3, DARK)
			_line(px - 4, 48, px + 5, 48, horizon, 1)
		for j in 8:
			_box(x - 21 + j * 6, 61, 2.5, 5, horizon)
	for i in 66:
		var x := i * 20 - 5
		var y := 74 + 5 * sin(i * 0.72) - (i * 5) % 9
		_box(x, y, 22, 32, INK)
		_shape([x - 1,y, x + 10,y - 6, x + 22,y], INK)
		for j in 3:
			if (i + j) % 3 != 0:
				_box(x + 3 + j * 6, y + 5, 2.7, 3.7, horizon)
		_box(x + 14, y + 11, 3, 3, LAMP)
	_box(0, 98, 1280, 12, Color("#18394a"))


func _roads() -> void:
	# The main road splits around the power station. Staggered residential
	# side lanes, a market promenade, the quay and a service road join it.
	_road([615,104, 615,487, 530,595, 468,605, 411,665, 411,870, 486,939,
		575,939, 643,1003, 643,1580], 49)
	_road([615,487, 726,603, 812,614, 874,685, 874,853, 798,920, 714,920, 643,1003], 49)
	_road([0,793, 411,793], 50)
	_road([874,793, 1280,793], 50)
	_road([302,116, 302,793, 302,1202, 327,1361, 327,1446], 30)
	_road([954,108, 954,1111, 936,1285, 936,1526], 36)
	for lane in [
		[0,283, 145,283, 302,263, 511,263, 615,274],
		[0,479, 181,479, 302,453, 615,453],
		[0,685, 199,685, 302,645, 425,645],
		[615,236, 813,260, 954,287, 1280,287],
		[615,430, 830,435, 955,471, 1280,478],
		[854,679, 954,692, 1280,692],
		[0,864, 176,893, 302,893, 411,854],
		[31,1092, 221,1092, 302,1118, 442,1127, 643,1127],
		[43,1298, 197,1298, 318,1325, 540,1325, 643,1274],
		[874,874, 954,872, 1280,872],
		[643,1132, 812,1133, 954,1090, 1280,1090],
		[643,1337, 803,1337, 934,1295, 1280,1295]
	]:
		_road(lane, 23, false)
	# Open junctions and crossings over the edging.
	for pos in [Vector2(302,793), Vector2(411,793), Vector2(874,793), Vector2(954,793), Vector2(615,487), Vector2(643,1003)]:
		_dot(pos.x, pos.y, 25, ASPHALT)
		for step in range(-2, 3):
			_box(pos.x + step * 6 - 2, pos.y - 9, 3.5, 18, Color("#98acb5"))
	_tracks(0, 423, 707)
	_tracks(640, 1280, 1540)
	_tracks(853, 1280, 727)


func _road(coords: Array, width: float, stripe := true) -> void:
	var path := _poly(coords)
	for border in [[9, INK], [6, STONE], [2, DARK], [0, ASPHALT]]:
		_paper.draw_polyline(path, border[1], width + border[0], false)
		for i in range(1, path.size() - 1):
			_dot(path[i].x, path[i].y, (width + border[0]) / 2, border[1])
	for i in range(1, path.size()):
		if stripe:
			_paper.draw_dashed_line(path[i - 1], path[i], Color("#9eb2baaa"), 1.4, 12)
		else:
			_paper.draw_dashed_line(path[i - 1], path[i], Color("#6f849a5e"), 1.4, 8)


func _tracks(start: int, end: int, y: int) -> void:
	_box(start, y - 17, end - start, 34, DARK)
	for x in range(start + 5, end, 18):
		_line(x, y - 14, x - 6, y + 14, INK, 7)
		_line(x, y - 14, x - 6, y + 14, TRACK_TINT, 4)
	for dy in [-10, 9]:
		_box(start, y + dy, end - start, 5, INK)
		_box(start, y + dy, end - start, 2.2, STONE)


func _neighborhoods() -> void:
	for i in 12:
		_cypress(17 + (i % 2) * 11, 168 + i * 47, 78)
	for i in 11:
		_cypress(553 + i % 2 * 18, 159 + i * 34, 74)
	for pos in [Vector2(55, 199), Vector2(265, 411), Vector2(510, 571), Vector2(141, 597),
			Vector2(215, 759), Vector2(349, 765), Vector2(89, 854), Vector2(362, 866),
			Vector2(912, 769), Vector2(1003, 863), Vector2(1135, 766), Vector2(1225, 851)]:
		_tree(pos.x, pos.y, 0.88, false)
	_bike(342, 687)
	_bench(392, 687)
	_bench(127, 762)
	_bike(184, 762)
	_bike(756, 573)
	_bench(1058, 858)
	# Market awnings span the two streets leading onto a public fountain.
	_bunting(695, 116, 565, 41, 35)
	_bunting(705, 302, 542, 21, 32)
	_oval(1082, 845, 49, 21, INK)
	_oval(1082, 841, 46, 18, STONE)
	_oval(1082, 842, 39, 14, Color("#509aa3"))
	_box(1078, 815, 9, 26, INK)
	_oval(1082, 816, 18, 9, STONE)
	_oval(1082, 815, 15, 6, MINT)
	for side in [-1, 1]:
		for i in 12:
			_dot(1082 + side * i * 1.4, 814 - 8 * sin(i * 0.32), 1.0, LIGHT)
	# Dock timbers and breakwater.
	for x in range(20, 300, 14):
		_line(x, 880, x - 2, 902, INK, 7)
	_box(8, 880, 309, 9, TILE)
	_box(8, 880, 309, 2, STONE)
	for i in 8:
		_bollard(18 + i * 38, 884)
	for i in 25:
		_line(352, 1342 + i * 6, 585, 1342 + i * 6, Color("#122c4777"), 1)
	# Freight yards use diagonal loading stripes.
	for y in [894, 1070, 1273, 1506]:
		for i in range(15):
			var x := 1011 + i * 13
			_line(x, y + 9, x + 9, y, INK, 10)
			_line(x, y + 9, x + 9, y, TILE, 5)
	for pos in [Vector2(697, 989), Vector2(703, 1060), Vector2(987, 1004), Vector2(1230, 1201),
			Vector2(994, 1431), Vector2(1204, 1385), Vector2(1223, 1335), Vector2(1189, 940)]:
		_crates(pos.x, pos.y)


func _crates(x: float, y: float) -> void:
	for n in 3:
		var cx: float = x + [0, 17, 9][n]
		var cy := y - (15 if n == 2 else 0)
		_box(cx, cy, 19, 18, INK)
		_box(cx+2, cy+2, 15, 14, TILE)
		_line(cx+4, cy+4, cx+15, cy+13, DARK, 2)
		_line(cx+4, cy+13, cx+15, cy+4, DARK, 2)


func _poly(coords: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		points.append(Vector2(coords[i], coords[i + 1]))
	return points


func _draw_lot(i: int) -> void:
	_paper = _plots[i]
	var p: Vector2 = PLOTS[i] + Vector2(94, 114)
	var x := p.x
	var y := p.y
	var side := -1 if i % 2 == 0 else 1
	var edge := x + side * 97
	var live := _live(i)
	# Lighter pavement around connected buildings makes the illuminated area
	# change as well as the building windows.
	_oval(x, y - 8, 106, 32, SHADOW)
	if live:
		_oval(x, y - 12, 117, 50, Color("#fdba4b26"))
		_oval(x, y - 4, 105, 25, Color("#ffc04a2f"))
	else:
		_oval(x, y - 40, 107, 64, Color("#07163435"))
	@warning_ignore("integer_division")
	var district := i / 6
	match district:
		0:
			_cypress(edge, y - 4, 73)
			_tree(edge + side * 2, y - 3, 0.71, live)
			_bush(x - side * 83, y + 4, live)
			_bush(edge, y + 4, live)
		1:
			_tree(edge, y - 6, 0.70, live)
			_bush(edge + side * 7, y + 7, live)
			_line(edge, y - 81, edge, y - 4, INK, 3)
			_bunting(minf(edge, x), y - 82, 97, 17, 7)
		2:
			_line(edge, y - 76, edge, y + 4, INK, 4)
			_line(edge, y - 69, edge - side * 32, y - 11, INK, 1.5)
			_shape([edge,y-75, edge+side*19,y-70, edge,y-65], TILE)
			_box(edge - 8, y - 17, 16, 25, DARK)
			_dot(edge, y - 14, 12, LIGHT if live else STONE)
			_dot(edge, y - 14, 9, TILE)
			_dot(edge, y - 14, 6, INK)
		3:
			_box(edge - 7, y - 65, 14, 66, INK)
			for h in 4:
				_box(edge - 5, y - 63 + h * 15, 10, 7, LAMP if live else TILE)
				_box(edge - 5, y - 56 + h * 15, 10, 8, STONE)
			_dot(edge, y - 70, 4, LAMP if live else DARK)
			if live:
				_glow(edge, y - 69, 20)
	_lamp(x - side * 97, y + 6, live)


func _draw_plant() -> void:
	_paper = _station
	# A municipal powerhouse built around a permanent central generator.
	# The level and the capacity plan both affect actual available capacity.
	var steel := Color("#6383a0")
	var concrete := Color("#9badb0")
	_oval(640, 824, 198, 72, SHADOW)
	_shape([449,724, 480,680, 788,680, 831,729, 831,853, 811,882, 468,882, 449,857], INK)
	_shape([454,727, 484,686, 786,686, 826,729, 826,851, 806,875, 470,875, 454,853], steel)
	_shape([462,732, 487,694, 782,694, 819,734, 819,846, 803,866, 474,866, 462,848], DARK)
	for y in range(727, 854, 22):
		_line(465, y, 816, y, TRACK_TINT, 1.2)
	for side in [-1, 1]:
		var x: int = 640 + side * 162
		for z in range(-1, 2):
			_terminal(x + z * 13, 751, 24 + 4 * (z + 1))
		_box(x - 24, 749, 48, 11, INK)
		_box(x - 20, 750, 40, 3, LAMP)
		_line(x, 737, 640 + side * 191, 737, INK, 7)
		_line(x, 737, 640 + side * 191, 737, _lead_color(), 3)
		_lamp(x + 6 * side, 852, true)
		_lamp(x - 13 * side, 707, true)
	for i in 5:
		_box(518 + i * 53, 868, 32, 4, LAMP)
	# The older stack at the rear and a brick-and-steel engine hall.
	_stack(569, 758, 103)
	if _capacity >= 4:
		_stack(538, 750, 106)
		_turbine_annex(493, 762)
	if _capacity >= 12:
		_transformers(783, 765)
	if _capacity >= 24:
		_cooling_tower(733, 744)
		_cooling_tower(780, 752)
	if _capacity >= 44:
		_grid_gantry(641, 730)
	_box(545, 726, 192, 123, INK)
	_box(549, 727, 184, 116, TILE)
	_box(560, 730, 160, 113, concrete)
	for x in [568, 590, 675, 698]:
		_box(x, 743, 17, 71, INK)
		_box(x + 3, 746, 11, 65, steel)
		for j in 5:
			_box(x + 4, 747 + j * 13, 9, 9, LIGHT if j in [2, 4] or _capacity >= 4 else LAMP)
		_box(x - 3, 814, 23, 7, INK)
		_box(x - 2, 815, 21, 3, LAMP)
	# Roof stripes and the sunburst lightning crest.
	_shape([533,731, 553,701, 624,675, 720,701, 749,731, 749,740, 533,740], INK)
	_shape([540,728, 557,704, 625,680, 716,704, 742,728], Color("#cc6044"))
	_shape([624,680, 716,704, 742,728, 674,728], Color("#943d40"))
	for i in 5:
		_line(549 + i*12, 726, 563 + i*10, 704 - i*3, Color("#fa9b55"), 2)
	_box(537, 731, 208, 3, LAMP)
	_box(598, 728, 84, 116, INK)
	_box(602, 727, 76, 112, Color("#38747c"))
	_box(610, 731, 60, 112, DARK)
	_dot(640, 715, 32, INK)
	_dot(640, 715, 28, LAMP)
	_dot(640, 715, 23, LIGHT)
	_shape([638,694, 654,694, 644,711, 655,711, 630,737, 636,718, 625,718], INK)
	_dot(640, 786, 39, INK)
	_dot(640, 786, 35, steel)
	_dot(640, 786, 32, Color("#173450"))
	_dot(640, 786, 24, Color("#276575"))
	_box(591, 831, 98, 19, INK)
	for j in 8:
		_box(597 + j * 11, 835, 8, 8, MINT if j < 2 or _capacity >= 4 * j else TRACK_TINT)
	# A glazed control room, backed by the changing transformer yard.
	_box(702, 794, 91, 59, INK)
	_box(706, 798, 83, 50, steel)
	_box(695, 786, 101, 14, INK)
	_box(698, 789, 95, 5, LAMP)
	for j in 4:
		_box(710 + j * 19, 801, 18, 22, INK)
		_box(713 + j * 19, 804, 12, 16, MINT if j == 1 else LIGHT)
		_box(713 + j * 19, 813, 12, 7, LAMP)
	_box(735, 825, 21, 27, INK)
	_box(738, 827, 15, 22, DARK)
	_box(741, 828, 9, 8, MINT)
	for i in 6:
		var x := 495 + i * 13
		_line(x, 858, x + 8, 851, INK, 10)
		_line(x, 858, x + 8, 851, LAMP, 5)
	_tree(455, 893, 0.7, true)
	_bush(473, 890, true)
	_bush(801, 890, true)
	_tree(826, 893, 0.73, true)


func _stack(x: int, y: int, h: int) -> void:
	_shape([x-16,y, x-11,y-h, x+11,y-h, x+16,y], INK)
	_shape([x-11,y, x-8,y-h+3, x+8,y-h+3, x+11,y], TILE)
	for i in 3:
		_box(x - 9, y - h + i * 22 + 7, 18, 10, LIGHT)
	_box(x - 14, y - h, 28, 7, INK)


func _terminal(x: float, y: float, h: int) -> void:
	_box(x-3, y-h, 6, h, INK)
	for j in 3:
		_box(x-5, y-h+j*6, 10, 4, STONE)
		_box(x-4, y-h+j*6, 8, 2, MINT)
	_dot(x, y-h, 2.2, LIGHT)


func _turbine_annex(x: int, y: int) -> void:
	_box(x - 16, y - 10, 96, 90, INK)
	_box(x - 11, y - 4, 86, 77, Color("#528990"))
	_box(x - 19, y - 12, 103, 9, INK)
	_box(x - 16, y - 10, 97, 4, LAMP)
	_dot(x + 31, y + 31, 33, INK)
	_dot(x + 31, y + 31, 30, STONE)
	_dot(x + 31, y + 31, 26, Color("#235267"))
	_box(x, y + 64, 62, 4, INK)


func _transformers(x: int, y: int) -> void:
	for cx in [x - 22, x + 15]:
		_box(cx - 18, y - 11, 36, 43, INK)
		_box(cx - 14, y - 8, 28, 36, Color("#b5654a"))
		for j in 5:
			_box(cx - 14, y - 6 + j*6, 28, 3, LAMP)
		_terminal(cx - 7, y - 11, 19)
		_terminal(cx + 7, y - 11, 19)


func _cooling_tower(x: int, y: int) -> void:
	_shape([x-31,y, x-19,y-47, x-24,y-93, x+24,y-93, x+19,y-47, x+31,y], INK)
	_shape([x-26,y, x-15,y-47, x-20,y-90, x+20,y-90, x+15,y-47, x+26,y], STONE)
	_shape([x+3,y, x+4,y-47, x+6,y-89, x+20,y-90, x+15,y-47, x+26,y], TRACK_TINT)
	_oval(x, y - 92, 24, 7, INK)
	_oval(x, y - 92, 21, 5, MINT)
	for j in 2:
		_box(x - 18, y - 72 + j * 13, 36, 6, TILE)


func _grid_gantry(x: int, y: int) -> void:
	for i in range(-1, 2):
		var cx := x + i * 26
		_line(cx, y, cx, y - 84, INK, 6)
		_terminal(cx, y-62, 32)
	for j in 3:
		_box(x - 52, y - 55 - j*10, 104, 6, INK)
		_box(x - 50, y - 54 - j*10, 100, 3, LAMP)
	for cx in [x-49, x + 49]:
		_dot(cx, y-79, 4, LIGHT)


func _draw_traffic() -> void:
	_paper = _traffic
	var t := 0.0 if _still else _time
	if _plant_visible:
		_rotor(640, 786, 27, t)
		if _capacity >= 4:
			_rotor(524, 793, 22, -t)
		if not _still:
			_steam(569, 650, t)
			if _capacity >= 4:
				_steam(538, 643, t + 0.5)
	for index in _connecting:
		_connect_spark(index, _connecting[index])
	for i in PLOTS.size():
		if not _live(i) or not _visible_lots[i]:
			continue
		var phase := t * 0.51 + i * 0.7
		var foot: Vector2 = PLOTS[i] + Vector2(94 + sin(phase) * 66, 171)
		if _view.has_point(foot):
			_walker(foot.x, foot.y, MINT if i % 2 else PINK, phase, 1 if cos(phase) >= 0 else -1)
		# Only one travelling pulse per feeder, not a screenful of flashing lights.
		if not _still and fmod(t + i * 0.91, 5.46) < 0.85:
			var route: PackedVector2Array = _routes[i]
			var progress := fmod(t + i * 0.91, 5.46) / 0.85
			var tip := route[2].lerp(route[14], progress * 0.7)
			tip.y += 13 * sin(progress * 0.7 * PI)
			_glow(tip.x, tip.y, 8)
			_dot(tip.x, tip.y, 2.4, LIGHT)
	var phase := t * 0.45
	var pos := clampf(cos(phase) * 1.12, -1, 1)
	var facing := -1 if sin(phase) >= 0 else 1
	if _live(5) and _view.intersects(Rect2(0, 671, 428, 74)):
		_tram(205 + 143 * pos, 716, facing, t)
	if _live(6) and _view.intersects(Rect2(870, 743, 410, 65)):
		_handcart(1084 + 134 * pos, 794, facing, t)
	if _live(12) and _view.intersects(Rect2(0, 1494, 624, 86)):
		_boat(315 + 237 * pos, 1559 + 2 * sin(t * 4), facing)
	if _live(18) and _view.intersects(Rect2(640, 1490, 640, 90)):
		_freight(965 + 229 * pos, 1552, t)


func _rotor(x: int, y: int, radius: int, t: float) -> void:
	var centre := Vector2(x, y)
	for i in 8:
		var angle := i * PI / 4.0 + t * 1.6
		var tip := centre + Vector2.from_angle(angle) * radius
		var root := centre + Vector2.from_angle(angle + 0.6) * radius * 0.37
		_paper.draw_line(tip, root, MINT if i % 2 else LIGHT, 4.5, true)
	_dot(x, y, 11, INK)
	_dot(x, y, 7.5, LAMP)
	_dot(x-1, y-2, 4, LIGHT)


func _steam(x: int, y: int, t: float) -> void:
	for i in 4:
		var f := fposmod(0.35 * t + 0.25 * i, 1.0)
		_oval(x + f * 22, y - f * 46, 8 + f * 11, 6 + f * 6, Color(0.95, 0.90, 0.80, 0.34 * (1 - f)))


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


func _handcart(x: float, y: float, facing: int, t: float) -> void:
	_oval(x, y, 33, 4, SHADOW)
	_walker(x - facing * 33, y, MINT, t, facing)
	_line(x, y - 7, x - facing * 29, y - 12, INK, 3)
	_box(x - 21, y - 23, 42, 15, INK)
	_box(x - 19, y - 22, 38, 11, TILE)
	_line(x - 18, y - 14, x + 18, y - 14, LAMP, 1.5)
	for i in 8:
		_dot(x - 16 + i * 4.5, y - 23 - i % 2 * 3, 4, [MINT, LAMP, PINK][i % 3])
	for px in [x - 13, x + 13]:
		_dot(px, y - 5, 7, INK)
		_dot(px, y - 5, 4, STONE)
		_dot(px + 2 * sin(t*8), y - 5 + 2 * cos(t*8), 1, LIGHT)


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


func _freight(x: float, y: float, t: float) -> void:
	_oval(x, y - 1, 75, 6, SHADOW)
	_box(x - 70, y - 12, 140, 6, INK)
	for i in 3:
		var px := x - 69 + i * 47
		_box(px, y - 39, 44, 29, INK)
		_box(px + 2, y - 37, 40, 25, [TILE, LEAF, STONE][i])
		for j in 6:
			_line(px+6+j*6, y - 35, px+6+j*6, y - 14, SHADOW, 2)
		for wheel in [px+9, px+35]:
			_dot(wheel, y - 5, 6.5, INK)
			_dot(wheel, y - 5, 4, STONE)
			_dot(wheel + 2*sin(t*8), y - 5 + 2*cos(t*8), 1, LIGHT)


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


func _tram(x: float, y: float, d: int, t: float) -> void:
	var red := Color("#c74440")
	var cream := Color("#ffe3a8")
	var nose := x + d * 45
	_oval(x, y - 3, 59, 7, SHADOW)
	for cx in [x - 30, x + 30]:
		_dot(cx, y - 9, 7, INK)
		_dot(cx, y - 9, 3.5, STONE)
	_box(x - 44, y - 12, 88, 5, INK)
	_box(x - 50, y - 41, 100, 31, INK)
	_box(x - 48, y - 40, 96, 28, red)
	_box(x - 48, y - 39, 96, 15, cream)
	_box(x - 48, y - 23, 96, 1.5, LAMP)
	for i in 8:
		var cx := x - 42 + i * 12
		_box(cx - 5, y - 38, 10, 13, DARK)
		_box(cx - 4, y - 37, 8, 10, LAMP)
		_box(cx - 4, y - 37, 8, 6, LIGHT)
		if i in [1, 3, 4, 6]:
			_dot(cx, y - 30, 2.5, TILE)
			_box(cx - 3, y - 28, 6, 2, TILE)
		if i == 1 or i == 6:
			_box(cx - 5, y - 25, 10, 13, DARK)
			_box(cx - 3, y - 25, 6, 9, TILE)
	_box(x - 53, y - 44, 106, 5, INK)
	_box(x - 50, y - 45, 100, 3, STONE)
	_box(x - 35, y - 47, 70, 3, DARK)
	_box(x - 46, y - 14, 92, 1.4, cream)
	_dot(x, y - 18, 3.2, cream)
	_dot(x, y - 18, 1.6, red)
	_glow(nose, y - 18, 16 + sin(t * 3))
	_dot(nose, y - 18, 3, LIGHT)
	_box(x - 51, y - 12, 102, 3, INK)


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
