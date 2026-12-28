extends Control
## The miniature uses the same feeder states as the controls under it.

signal feeder_pressed(id: String)

const DistrictMark = preload("res://ui/district_mark.gd")
const MAP_SIZE := Vector2(444, 272)
const INK := Color("#283d36")
const CABLE := Color("#50645a")
const CREAM := Color("#fff1c2")
const SUN := Color("#ffd580")
const GREEN := Color("#d6efa7")
const BLUE := Color("#a6ecde")
const WARN := Color("#f5aa83")
const PORTS := [Vector2(110, 159), Vector2(226, 176), Vector2(365, 184)]
const TARGETS := [Rect2(36, 43, 116, 126), Rect2(153, 69, 137, 114), Rect2(304, 68, 132, 125)]
const PUMP_PORT := Vector2(410, 204)
const TOWN_BUILDINGS := ["apartment", "bakery", "tram"]

var flow: Dictionary = {}
var grid_theme := ""
var buildings := TOWN_BUILDINGS
var market := false
var pier := false
var industry := false
var illustration := false
var animate := true
var tram_eta := -1
var tram_live := false
var battery_installed := false
var motion := 0.0
var frame_time := 0.0
var scrolling := false
var motion_layer := Node2D.new()
var powered_segments: Array[Vector2] = []


func _ready() -> void:
	resized.connect(queue_redraw)
	resized.connect(motion_layer.queue_redraw)
	motion_layer.draw.connect(_draw_motion)
	add_child(motion_layer)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if not illustration:
		mouse_filter = Control.MOUSE_FILTER_PASS


func present(grid: Dictionary, district_id: String, eta: int, running: bool, installed: bool, moving: bool) -> void:
	flow = grid
	buildings = grid.get("buildings", TOWN_BUILDINGS)
	market = district_id == "market"
	pier = district_id == "pier"
	industry = district_id == "industry"
	mouse_default_cursor_shape = Control.CURSOR_ARROW if illustration or industry else Control.CURSOR_POINTING_HAND
	tram_eta = eta
	tram_live = running
	battery_installed = installed
	animate = moving
	if not animate:
		motion = 0.0
	queue_redraw()
	motion_layer.queue_redraw()


func _process(delta: float) -> void:
	if not animate or not is_visible_in_tree():
		return
	motion = fmod(motion + delta, 60.0)
	frame_time += delta
	if frame_time >= 1.0 / 24.0:
		frame_time = 0
		motion_layer.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if illustration or industry or not event is InputEventMouseButton:
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		scrolling = false
		return
	if scrolling:
		return
	var plot := _plot()
	var point: Vector2 = (event.position - plot.position) * MAP_SIZE / plot.size
	for index in range(TARGETS.size()):
		if TARGETS[index].has_point(point):
			feeder_pressed.emit(buildings[index])
			accept_event()
			return


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCROLL_BEGIN:
		scrolling = true


func _draw() -> void:
	var plot := _plot()
	draw_set_transform(plot.position, 0, plot.size / MAP_SIZE)
	if industry:
		_industrial_yard()
	elif pier:
		_waterfront()
	else:
		_landscape()
		_street()
	_wires()
	if industry:
		_works_office(_status("works_office") == "online")
		_heat_oven(_status("heat_oven") == "online")
		_press(_status("press") == "online")
		_pump(_status("service_pump") == "online")
	elif pier:
		_cold_store(_status("cold_storage") == "online")
		_dock_office(_status("dock_office") == "online")
		var duty: String = flow.get("duty", "")
		if duty == "ferry_depart":
			_ferry(_status("crane") == "online")
			DistrictMark.draw_mark(self, Vector2(416, 92), 14, duty)
		else:
			_crane(_status("crane") == "online")
			if duty == "ferry_ice":
				_cargo_crate(Vector2(404, 154), Color("#78aaac"))
				DistrictMark.draw_mark(self, Vector2(410, 124), 14, duty)
			else:
				DistrictMark.draw_mark(self, Vector2(409, 65), 14, "ferry_crane")
	else:
		_apartments(_status("apartment") == "online")
		_bakery(_status("bakery") == "online")
		_tram_stop(_status("tram") == "online")
	_generator()
	if flow.get("transformer", "none") != "none":
		_transformer()
	for index in range(buildings.size()):
		var id: String = buildings[index]
		var port := _port_position(index)
		_port(port, _status(id))
		if not flow.get("feeders", {}).is_empty():
			_feeder_mark(port + Vector2(14, 14), _feeder(id))
	draw_set_transform(Vector2.ZERO)


func _draw_motion() -> void:
	if not animate:
		return
	var plot := _plot()
	motion_layer.draw_set_transform(plot.position, 0, plot.size / MAP_SIZE)
	for index in range(0, powered_segments.size(), 2):
		var start := powered_segments[index]
		var end := powered_segments[index + 1]
		motion_layer.draw_circle(start.lerp(end, fmod(motion * 0.8, 1.0)), 3.0, SUN, true, -1, true)
	if industry:
		if _status("heat_oven") == "online":
			_oven_flame(motion_layer, 14.0 + sin(motion * 6.0) * 2.0)
		if _status("press") == "online":
			_press_ram(motion_layer, (1.0 + sin(motion * 7.0)) * 9.0, true)
	elif pier:
		if flow.get("duty") != "ferry_depart" and _status("crane") == "online":
			_crane_load(motion_layer, 8.0 + sin(motion * 3.4) * 6.0)
	elif _status("bakery") == "online":
		_bread_flame(motion_layer, sin(motion * 9.0) * 2.0)
		for index in range(3):
			var lift := fmod(motion * 9.0 + index * 7, 20.0)
			var smoke := Color(1.0, 0.92, 0.76, 0.62 - lift * 0.02)
			motion_layer.draw_circle(Vector2(242 + lift * 0.62, 70 - lift), 2.5 + lift * 0.12, smoke, true, -1, true)
	motion_layer.draw_set_transform(Vector2.ZERO)


func _plot() -> Rect2:
	var has_feeders: bool = not flow.get("feeders", {}).is_empty()
	var height := maxf(size.y, size.x * (0.40 if has_feeders else 0.47))
	return Rect2(0, (size.y - height) * (0.69 if has_feeders else 0.46), size.x, height)


func _landscape() -> void:
	_rect(0, 0, 444, 272, Color("#e5c69c") if market else Color("#e9d1a4"))
	_rect(0, 0, 444, 44, Color("#eedcc0") if market else Color("#f7e4bb"))
	draw_circle(Vector2(355, 39), 24, Color("#f7be79") if market else Color("#ffd58f"), true, -1, true)
	_poly([Vector2(0, 53), Vector2(53, 33), Vector2(102, 47), Vector2(170, 29), Vector2(257, 53), Vector2(324, 46), Vector2(392, 55), Vector2(444, 41), Vector2(444, 108), Vector2(0, 108)], Color("#c1bd94"))
	_poly([Vector2(0, 74), Vector2(70, 66), Vector2(122, 80), Vector2(203, 55), Vector2(303, 69), Vector2(358, 63), Vector2(444, 73), Vector2(444, 123), Vector2(0, 123)], Color("#9eb18c"))
	for cloud in [Vector2(27, 23), Vector2(213, 33), Vector2(386, 23)]:
		draw_line(cloud, cloud + Vector2(23, 0), Color("#fff0cb"), 2, true)
		draw_line(cloud + Vector2(7, -5), cloud + Vector2(35, -5), Color("#fff0cb"), 2, true)
	_rect(0, 95, 444, 177, Color("#b0b784"))
	_poly([Vector2(0, 111), Vector2(94, 87), Vector2(205, 98), Vector2(346, 83), Vector2(444, 96), Vector2(444, 210), Vector2(0, 204)], Color("#c4c695"))
	for house in [Vector2(18, 77), Vector2(171, 77), Vector2(274, 79), Vector2(411, 83)]:
		_rect(house.x, house.y, 21, 17, Color("#d4c5a1"))
		_poly([house + Vector2(-3, 1), house + Vector2(8, -8), house + Vector2(24, 1)], Color("#bb9174"))
	if market:
		_market_awning(Vector2(142, 84), Color("#a65749"))
		_market_awning(Vector2(269, 84), Color("#448273"))
		_stall(Vector2(390, 85), Color("#a55e4a"))
	else:
		_plane_tree(Vector2(157, 148))
	for place in [Vector2(23, 148), Vector2(150, 146), Vector2(299, 121), Vector2(423, 142), Vector2(21, 221), Vector2(409, 230)]:
		_tree(place)
	for index in range(21):
		var x := float((index * 83 + 49) % 443)
		var y := 96.0 + float((index * 19) % 96)
		draw_line(Vector2(x, y), Vector2(x + 4, y - 1), Color("#9da675"), 1, true)


func _street() -> void:
	_poly([Vector2(0, 188), Vector2(444, 181), Vector2(444, 213), Vector2(0, 219)], Color("#a59679"))
	_poly([Vector2(0, 183), Vector2(444, 176), Vector2(444, 185), Vector2(0, 194)], Color("#e4cfaa"))
	_poly([Vector2(0, 215), Vector2(444, 206), Vector2(444, 212), Vector2(0, 222)], Color("#d5c199"))
	for index in range(16):
		var from := Vector2(index * 32, 200 - index * 0.48)
		draw_line(from, from + Vector2(13, 0), Color("#e4cda5"), 2, true)
	_poly([Vector2(0, 244), Vector2(444, 228), Vector2(444, 272), Vector2(0, 272)], Color("#89966d"))
	_poly([Vector2(0, 248), Vector2(444, 235), Vector2(444, 272), Vector2(0, 272)], Color("#9ba676"))
	for index in range(13):
		var x := 8.0 + index * 36
		var y := 252.0 + float((index * 7) % 15)
		draw_line(Vector2(x, y), Vector2(x + 3, y - 3), Color("#768859"), 1, true)


func _wires() -> void:
	powered_segments.clear()
	var start := Vector2(67, 224)
	var routes := [
		[start, Vector2(115, 224), Vector2(124, 215), Vector2(124, 174), PORTS[0]],
		[start, Vector2(213, 224), Vector2(226, 211), PORTS[1]],
		[start, Vector2(344, 224), Vector2(365, 203), PORTS[2]]
	]
	if industry:
		routes.append([start, Vector2(390, 224), Vector2(410, 219), PUMP_PORT])
	for index in range(routes.size()):
		if _feeder(buildings[index]) == "B":
			var endpoint := _port_position(index)
			routes[index] = [Vector2(180, 239), Vector2(endpoint.x + 14, 239), Vector2(endpoint.x + 14, endpoint.y + 17), endpoint]
		var rim: Color = {"copper": Color("#733e26"), "night": Color("#202448")}.get(grid_theme, INK)
		_path(routes[index], rim, 8 if not grid_theme.is_empty() else 6)
	for index in range(routes.size()):
		var blue := _feeder(buildings[index]) == "B"
		var wire := Color("#557f80") if blue else CABLE
		if grid_theme == "copper":
			wire = Color("#f1c191") if blue else Color("#da966d")
		elif grid_theme == "night":
			wire = Color("#b5cefa") if blue else Color("#b8a3d8")
		_path(routes[index], wire, 3)
	for index in range(routes.size()):
		var id: String = buildings[index]
		var status := _status(id)
		var cable: Array = routes[index]
		if status == "online":
			_path(cable, BLUE if _feeder(id) == "B" else GREEN, 2)
			var port := _port_position(index)
			if port.distance_to(cable[-2]) > 14:
				powered_segments.append(cable[-2])
				powered_segments.append(port.move_toward(cable[-2], 12))
		elif status == "shed":
			draw_dashed_line(cable[-2], cable[-1], WARN, 3, 5, true, true)
	if battery_installed:
		_path([Vector2(92, 224), Vector2(92, 244), Vector2(111, 244)], INK, 5)
		var on: bool = flow.get("charge", 0) > 0 or flow.get("discharge", 0) > 0
		_path([Vector2(92, 224), Vector2(92, 244), Vector2(111, 244)], GREEN if on else CABLE, 2)
		_rect(111, 235, 35, 17, INK)
		_rect(114, 237, 29, 13, Color("#6b8f6b"))
		_rect(120, 234, 6, 3, INK)
		_rect(132, 234, 6, 3, INK)
		_bolt(Vector2(128, 244), 0.48, SUN if on else CREAM)


func _port_position(index: int) -> Vector2:
	return PUMP_PORT if index == PORTS.size() else PORTS[index]


func _industrial_yard() -> void:
	_rect(0, 0, 444, 272, Color("#c4b399"))
	_rect(0, 0, 444, 111, Color("#ead1a4"))
	draw_circle(Vector2(369, 42), 24, Color("#e9af69"), true, -1, true)
	_poly([Vector2(0, 78), Vector2(60, 58), Vector2(126, 76), Vector2(189, 54),
		Vector2(254, 67), Vector2(324, 53), Vector2(444, 79), Vector2(444, 124), Vector2(0, 124)], Color("#9ca69e"))
	for start in [8, 138, 284, 390]:
		_rect(start, 88, 43, 43, Color("#a89d87"))
		_poly([Vector2(start, 88), Vector2(start + 13, 75), Vector2(start + 25, 84),
			Vector2(start + 36, 74), Vector2(start + 43, 88)], Color("#777f73"))
		_rect(start + 9, 100, 23, 9, Color("#b7ba9b"))
	_rect(0, 173, 444, 4, Color("#e7c8a2"))
	_rect(0, 187, 444, 34, Color("#a5967d"))
	for step in range(18):
		var x := step * 27.0
		draw_line(Vector2(x, 204), Vector2(x + 13, 204), Color("#d2be99"), 2.0, true)
	_rect(0, 249, 444, 23, Color("#9d9b7d"))
	for crate in [Vector2(21, 163), Vector2(147, 173), Vector2(275, 166)]:
		_cargo_crate(crate, Color("#af895c"))
	for index in range(5):
		var x := 292.0 + index * 8
		draw_line(Vector2(x, 190), Vector2(x + 5, 183), Color("#745d4f"), 2, true)


func _works_office(live: bool) -> void:
	_oval(Vector2(100, 151), Vector2(52, 12), Color("#938776"))
	_poly([Vector2(114, 86), Vector2(139, 98), Vector2(139, 137), Vector2(114, 150)], Color("#8e8d76"))
	_rect(52, 87, 62, 63, Color("#dfc4a0"))
	_poly([Vector2(47, 88), Vector2(68, 75), Vector2(118, 75), Vector2(141, 96), Vector2(112, 94)], Color("#986c56"))
	for pos in [Vector2(62, 104), Vector2(84, 104), Vector2(62, 124)]:
		_rect(pos.x, pos.y, 15, 11, Color("#4c675b"))
		_rect(pos.x + 2, pos.y + 2, 11, 7, SUN if live else Color("#82958a"))
	_rect(91, 124, 15, 26, Color("#5f7165"))
	_rect(94, 128, 9, 7, SUN if live else Color("#a1aa94"))


func _heat_oven(live: bool) -> void:
	_oval(Vector2(225, 166), Vector2(53, 11), Color("#948571"))
	_rect(175, 99, 90, 65, Color("#aa7964"))
	_poly([Vector2(169, 101), Vector2(190, 85), Vector2(252, 85), Vector2(273, 102)], Color("#704e49"))
	_rect(242, 56, 13, 43, Color("#7e635b"))
	_rect(240, 54, 17, 6, Color("#925f53"))
	_rect(242, 67, 13, 3, Color("#b18c74"))
	_rect(184, 109, 57, 46, Color("#453e38"))
	_rect(188, 113, 49, 38, Color("#724641") if live else Color("#56524a"))
	if live:
		_oval(Vector2(213, 140), Vector2(19.0, 8.0), Color("#dc8351"))
		if not animate:
			_oven_flame(self, 14.0)
	_rect(250, 112, 8, 29, Color("#624c43"))
	draw_circle(Vector2(254, 119), 2.7, SUN if live else Color("#b9a180"), true, -1, true)


func _oven_flame(canvas: CanvasItem, height: float) -> void:
	var heat := Vector2(213, 140)
	canvas.draw_colored_polygon(PackedVector2Array([
		heat + Vector2(-12, 4), heat + Vector2(-6, -9), heat + Vector2(0, -6),
		heat + Vector2(5, -height), heat + Vector2(13, 4)
	]), SUN)


func _press(live: bool) -> void:
	_oval(Vector2(366, 170), Vector2(50, 10), Color("#978773"))
	_rect(316, 149, 101, 17, Color("#597c74"))
	_path([Vector2(329, 149), Vector2(329, 91), Vector2(399, 91), Vector2(399, 149)], INK, 13)
	_path([Vector2(329, 149), Vector2(329, 91), Vector2(399, 91), Vector2(399, 149)], Color("#739485"), 8)
	_rect(343, 96, 40, 10, Color("#a7b399"))
	_rect(345, 142, 35, 7, Color("#c4a36e"))
	_rect(323, 157, 12, 5, Color("#344f49"))
	if not live or not animate:
		_press_ram(self, 8.0 if live else 0.0, live)


func _press_ram(canvas: CanvasItem, travel: float, live: bool) -> void:
	canvas.draw_rect(Rect2(359, 106, 8, 12 + travel), Color("#c8b395"))
	canvas.draw_rect(Rect2(347, 116 + travel, 31, 8), SUN if live else Color("#a6a691"))


func _pump(live: bool) -> void:
	_rect(382, 192, 24, 16, Color("#486d69"))
	draw_circle(Vector2(389, 200), 4.5, BLUE if live else Color("#9ba690"), true, -1, true)
	_rect(395, 188, 7, 5, Color("#7c9b8b"))


func _ferry(live: bool) -> void:
	_poly([Vector2(298, 140), Vector2(435, 140), Vector2(420, 164), Vector2(314, 170)], Color("#577c7a"))
	_rect(322, 116, 83, 25, Color("#e6cba1"))
	_rect(338, 104, 30, 12, Color("#c0ae8c"))
	for x in [330, 350, 370, 390]:
		_rect(x, 124, 10, 8, SUN if live else Color("#799186"))
	_rect(302, 141, 127, 4, Color("#b5755c"))
	_berth_ramp(Vector2(350, 153))


func _waterfront() -> void:
	_rect(0, 0, 444, 272, Color("#d9c7a8"))
	_rect(0, 0, 444, 84, Color("#f4dcb1"))
	draw_circle(Vector2(333, 40), 22, Color("#eeb777"), true, -1, true)
	_poly([Vector2(0, 71), Vector2(61, 58), Vector2(138, 62), Vector2(217, 47), Vector2(298, 66), Vector2(369, 59), Vector2(444, 69), Vector2(444, 93), Vector2(0, 96)], Color("#a7aba0"))
	_rect(0, 85, 444, 102, Color("#77a29e"))
	_rect(0, 99, 444, 46, Color("#8cafa4"))
	for index in range(12):
		var x := float((index * 91) % 436)
		var y := 92.0 + (index * 13) % 78
		draw_line(Vector2(x, y), Vector2(x + 17, y), Color("#b7c9ae"), 1.5, true)
	_poly([Vector2(306, 102), Vector2(414, 102), Vector2(429, 113), Vector2(414, 125), Vector2(317, 125)], Color("#4d746e"))
	_rect(325, 90, 27, 15, Color("#e3ca9e"))
	_rect(359, 95, 21, 8, Color("#a56a58"))
	_rect(382, 95, 20, 8, Color("#d8a76b"))
	_poly([Vector2(0, 159), Vector2(444, 145), Vector2(444, 272), Vector2(0, 272)], Color("#bda987"))
	_poly([Vector2(0, 166), Vector2(444, 153), Vector2(444, 159), Vector2(0, 173)], Color("#f0d6aa"))
	for index in range(15):
		var x := index * 32.0
		_path([Vector2(x, 166), Vector2(x - 10, 194), Vector2(x - 10, 268)], Color("#a38d72"), 1)
	_rect(0, 199, 444, 18, Color("#a18f76"))
	_rect(0, 199, 444, 3, Color("#dac29b"))
	for index in range(13):
		var x := index * 36.0
		draw_line(Vector2(x, 207), Vector2(x + 13, 207), Color("#d6c29c"), 2, true)
	for crate in [Vector2(152, 163), Vector2(278, 179), Vector2(416, 173)]:
		_cargo_crate(crate, Color("#b47d50"))
	_mooring(Vector2(294, 161))
	_mooring(Vector2(430, 149))
	_berth_ramp(Vector2(383, 133))


func _cold_store(live: bool) -> void:
	_oval(Vector2(90, 155), Vector2(58, 11), Color("#918b75"))
	_poly([Vector2(109, 83), Vector2(141, 98), Vector2(141, 140), Vector2(109, 151)], Color("#688b87"))
	_rect(43, 88, 68, 61, Color("#d9d3ad"))
	_poly([Vector2(37, 89), Vector2(60, 72), Vector2(124, 72), Vector2(145, 96), Vector2(109, 96), Vector2(96, 90)], Color("#4e837c"))
	_path([Vector2(37, 89), Vector2(60, 72), Vector2(124, 72), Vector2(145, 96)], Color("#81aba0"), 2)
	_rect(48, 107, 23, 34, Color("#788a7e"))
	_rect(51, 110, 17, 28, Color("#b0e6d6") if live else Color("#526e67"))
	for index in range(4):
		draw_line(Vector2(52, 116 + index * 5), Vector2(67, 116 + index * 5), Color("#708e82"), 1, true)
	_rect(83, 106, 21, 37, Color("#7e907d"))
	_rect(86, 109, 15, 30, Color("#c1e8d8") if live else Color("#496a65"))
	var snow := Color("#2f7268") if live else Color("#a6c2ad")
	for index in range(3):
		var axis := Vector2.from_angle(index * PI / 3.0) * 5
		draw_line(Vector2(93, 122) - axis, Vector2(93, 122) + axis, snow, 1.4, true)
	_rect(116, 109, 13, 8, Color("#d4e8b2") if live else Color("#435d56"))
	_rect(36, 145, 76, 5, Color("#9f937c"))


func _dock_office(live: bool) -> void:
	_oval(Vector2(220, 169), Vector2(59, 10), Color("#a38d77"))
	_poly([Vector2(254, 101), Vector2(279, 114), Vector2(279, 151), Vector2(253, 166)], Color("#9c806c"))
	_rect(172, 105, 82, 58, Color("#d9b58b"))
	_poly([Vector2(165, 108), Vector2(190, 86), Vector2(244, 86), Vector2(283, 112), Vector2(254, 117), Vector2(171, 113)], Color("#af674e"))
	_path([Vector2(177, 102), Vector2(263, 102)], Color("#d39370"), 2)
	_rect(185, 120, 31, 22, Color("#585c4e"))
	_rect(188, 123, 25, 16, SUN if live else Color("#769184"))
	draw_line(Vector2(200, 123), Vector2(200, 138), Color("#ad8d69"), 1, true)
	_rect(232, 122, 14, 39, Color("#52685d"))
	_rect(234, 125, 10, 12, Color("#ebd29a") if live else Color("#688779"))
	_rect(191, 146, 26, 3, Color("#ae916f"))
	_rect(175, 157, 80, 4, Color("#a18a70"))
	_cargo_crate(Vector2(259, 159), Color("#ba8157"))


func _crane(live: bool) -> void:
	var metal := Color("#ac743d")
	var highlight := SUN if live else Color("#ba9b62")
	_oval(Vector2(363, 169), Vector2(56, 9), Color("#a29077"))
	_rect(318, 158, 109, 13, Color("#7d8978"))
	_path([Vector2(334, 161), Vector2(334, 92), Vector2(389, 92), Vector2(389, 161)], INK, 8)
	_path([Vector2(334, 161), Vector2(334, 92), Vector2(389, 92), Vector2(389, 161)], metal, 5)
	_path([Vector2(310, 94), Vector2(421, 94), Vector2(391, 69), Vector2(340, 69), Vector2(310, 94)], INK, 6)
	_path([Vector2(310, 94), Vector2(421, 94), Vector2(391, 69), Vector2(340, 69), Vector2(310, 94)], highlight, 3)
	for y in [100, 119, 138]:
		_path([Vector2(336, y), Vector2(352, y + 17), Vector2(336, y + 17)], metal, 1.4)
	if not live or not animate:
		_crane_load(self, 8.0 if live else 0.0)
	_rect(390, 98, 18, 13, Color("#516c66"))
	_rect(392, 100, 13, 8, SUN if live else Color("#81a394"))


func _crane_load(canvas: CanvasItem, lift: float) -> void:
	canvas.draw_line(Vector2(367, 94), Vector2(367, 143 - lift), INK, 2, true)
	_cargo_crate(Vector2(357, 144 - lift), Color("#b48452"), canvas)


func _cargo_crate(origin: Vector2, tint: Color, canvas: CanvasItem = null) -> void:
	var painter: CanvasItem = self if canvas == null else canvas
	painter.draw_rect(Rect2(origin, Vector2(21, 13)), tint)
	painter.draw_rect(Rect2(origin + Vector2(2, 2), Vector2(17, 2)), tint.lightened(0.26))
	painter.draw_line(origin + Vector2(4, 5), origin + Vector2(16, 11), tint.darkened(0.24), 1.4, true)
	painter.draw_rect(Rect2(origin + Vector2(0, 11), Vector2(21, 2)), tint.darkened(0.22))


func _apartments(live: bool) -> void:
	_oval(Vector2(91, 151), Vector2(53, 13), Color("#849069"))
	_poly([Vector2(108, 55), Vector2(139, 65), Vector2(139, 139), Vector2(108, 151)], Color("#8d9c83"))
	_rect(55, 58, 54, 93, Color("#ead0a2"))
	_rect(55, 135, 54, 16, Color("#b5a185"))
	_rect(53, 58, 58, 7, Color("#d49573"))
	_poly([Vector2(49, 58), Vector2(74, 43), Vector2(117, 43), Vector2(142, 64), Vector2(109, 64), Vector2(97, 57)], Color("#a85f4f"))
	_path([Vector2(49, 58), Vector2(74, 43), Vector2(117, 43), Vector2(142, 64)], Color("#d1896e"), 2)
	_rect(91, 37, 10, 17, Color("#b46855"))
	_rect(88, 36, 15, 4, Color("#855244"))
	for floor_index in range(3):
		var y := 73 + floor_index * 19
		for x in [64, 86, 117]:
			var window := Color("#ffe2a0") if live else Color("#4c6153")
			_rect(x - 2, y - 2, 15, 16, Color("#8b8368"))
			_rect(x, y, 11, 12, window)
			_rect(x + 5, y, 1, 12, Color("#bc996a"))
			_rect(x, y + 6, 11, 1, Color("#bc996a"))
		_rect(57, y + 14, 51, 2, Color("#ceb98f"))
	_rect(75, 131, 13, 20, INK)
	_rect(78, 134, 7, 11, Color("#dbc998") if live else Color("#5e7770"))
	_rect(71, 151, 21, 3, Color("#959178"))
	_rect(105, 104, 5, 37, Color("#d5b88b"))


func _bakery(live: bool) -> void:
	_oval(Vector2(224, 170), Vector2(65, 14), Color("#8e986b"))
	_poly([Vector2(254, 107), Vector2(281, 115), Vector2(281, 152), Vector2(254, 169)], Color("#b3906d"))
	_rect(171, 103, 84, 65, Color("#e8c394"))
	_rect(171, 154, 84, 14, Color("#c69f78"))
	_poly([Vector2(161, 109), Vector2(187, 87), Vector2(250, 87), Vector2(284, 112), Vector2(258, 116), Vector2(173, 114)], Color("#b9684f"))
	for offset in [0, 7, 14]:
		draw_line(Vector2(182 - offset * 0.8, 92 + offset), Vector2(253 + offset * 0.9, 92 + offset), Color("#d48865"), 1, true)
	_rect(234, 74, 13, 26, Color("#9b6654"))
	_rect(232, 73, 17, 5, Color("#734f45"))
	draw_circle(Vector2(205, 140), 18, Color("#815e50"), true, -1, true)
	_rect(187, 140, 36, 16, Color("#815e50"))
	var mouth := Color("#793f30") if live else Color("#3f4c43")
	draw_circle(Vector2(205, 140), 14, mouth, true, -1, true)
	_rect(191, 140, 28, 13, mouth)
	if live and not animate:
		_bread_flame(self, 0.0)
	_rect(187, 150, 37, 3, Color("#a87656"))
	_rect(232, 131, 13, 36, Color("#765b49"))
	_rect(234, 133, 9, 10, Color("#f1c57a") if live else Color("#597065"))
	if market:
		for index in range(9):
			var x := 174 + index * 9
			var tint := Color("#f3d4a0") if index % 2 == 0 else Color("#a55243")
			_poly([Vector2(x, 115), Vector2(x + 9, 115), Vector2(x + 7, 129), Vector2(x - 2, 129)], tint)
			draw_circle(Vector2(x + 2, 129), 4, tint, true, -1, true)
	else:
		_rect(178, 116, 48, 4, Color("#965348"))
	_oval(Vector2(213, 107), Vector2(10, 5), Color("#f4ca7d"))
	for x in [209, 213, 217]:
		draw_line(Vector2(x, 104), Vector2(x - 1, 107), Color("#a77355"), 1, true)
	_rect(164, 157, 12, 11, Color("#967959"))
	_rect(165, 158, 10, 2, Color("#cfaf78"))


func _bread_flame(canvas: CanvasItem, rise: float) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(198, 149), Vector2(201, 142), Vector2(204, 143), Vector2(208, 135 - rise), Vector2(214, 149)
	]), SUN)


func _tram_stop(live: bool) -> void:
	_poly([Vector2(293, 160), Vector2(444, 153), Vector2(444, 186), Vector2(292, 192)], Color("#b4a78b"))
	for index in range(12):
		var x := 300.0 + index * 14
		draw_line(Vector2(x, 170 - index * 0.5), Vector2(x + 1, 187 - index * 0.5), Color("#908874"), 2, true)
	draw_line(Vector2(291, 174), Vector2(444, 168), Color("#5e665f"), 2, true)
	draw_line(Vector2(291, 184), Vector2(444, 178), Color("#5e665f"), 2, true)
	if tram_live or live or illustration or (tram_eta > 0 and tram_eta <= 5):
		var rail := 371.0
		if not tram_live and not live and not illustration:
			rail += tram_eta * 9
		_tram(Vector2(rail, 161), live or illustration)
	_rect(312, 151, 64, 17, Color("#cfbf9d"))
	_rect(316, 122, 4, 39, INK)
	_rect(367, 122, 4, 38, INK)
	_rect(320, 126, 46, 23, Color("#adcfaa") if live else Color("#6e9786"))
	_rect(334, 125, 2, 24, Color("#557f70"))
	_rect(350, 125, 2, 24, Color("#557f70"))
	_rect(326, 148, 31, 5, Color("#544e42"))
	_poly([Vector2(306, 123), Vector2(319, 112), Vector2(367, 112), Vector2(381, 121), Vector2(374, 125), Vector2(308, 125)], Color("#3d7464"))
	_path([Vector2(307, 125), Vector2(374, 125), Vector2(381, 121)], Color("#2b5146"), 2)
	_rect(349, 117, 10, 4, SUN if live else Color("#8fa78a"))
	_rect(390, 123, 3, 38, INK)
	draw_circle(Vector2(391, 123), 8, INK, true, -1, true)
	draw_circle(Vector2(391, 123), 5, SUN if live else Color("#7eab97"), true, -1, true)


func _tram(origin: Vector2, live: bool) -> void:
	var x := origin.x
	var y := origin.y
	_rect(x, y - 12, minf(444 - x, 58), 25, Color("#9b5e4e"))
	_rect(x, y - 12, minf(444 - x, 58), 4, Color("#d68f6b"))
	for offset in [4, 17, 30, 43]:
		if x + offset + 8 < 444:
			_rect(x + offset, y - 5, 9, 9, SUN if live else Color("#bda789"))
	_rect(x + 3, y + 13, 9, 3, INK)


func _generator() -> void:
	_oval(Vector2(57, 232), Vector2(35, 9), Color("#7f8a64"))
	_rect(30, 210, 43, 24, Color("#536658"))
	_rect(32, 210, 38, 21, Color("#597465"))
	_poly([Vector2(27, 209), Vector2(37, 202), Vector2(69, 202), Vector2(77, 210), Vector2(72, 214), Vector2(27, 214)], Color("#31594c"))
	_rect(35, 217, 13, 10, Color("#263f36"))
	_rect(37, 219, 9, 5, Color("#d9d192"))
	_bolt(Vector2(59, 223), 0.63, SUN)
	_rect(75, 222, 12, 4, INK)


func _stall(base: Vector2, paint: Color) -> void:
	_rect(base.x, base.y, 3, 18, INK)
	_rect(base.x + 25, base.y, 3, 18, INK)
	for index in range(5):
		var from := base + Vector2(index * 6, -5)
		_poly([from, from + Vector2(6, 0), from + Vector2(8, 6), from + Vector2(2, 6)], paint if index % 2 == 0 else CREAM)
	_rect(base.x, base.y + 14, 28, 4, Color("#ac8665"))


func _market_awning(base: Vector2, tint: Color) -> void:
	for x in [0, 72]:
		_rect(base.x + x, base.y - 4, 3, 31, Color("#726852"))
	for index in range(9):
		var band := base + Vector2(index * 8, -1)
		var paint := tint if index % 2 == 0 else CREAM
		_poly([band, band + Vector2(8, 0), band + Vector2(0, 12), band + Vector2(-8, 12)], paint)
		_rect(band.x - 8, band.y + 12, 8, 4, paint.darkened(0.14))


func _plane_tree(at: Vector2) -> void:
	_oval(at, Vector2(34, 9), Color("#929669"))
	_path([at + Vector2(0, 1), at + Vector2(-1, -29), at + Vector2(-14, -49)], Color("#6e6550"), 11)
	_path([at + Vector2(0, -15), at + Vector2(10, -33), at + Vector2(21, -42)], Color("#927652"), 8)
	for canopy in [Vector2(-19, -55), Vector2(2, -67), Vector2(23, -52), Vector2(-5, -48)]:
		_oval(at + canopy, Vector2(24, 20), Color("#658354"))
		_oval(at + canopy + Vector2(-3, -5), Vector2(20, 16), Color("#8fa567"))
	_oval(at + Vector2(4, -75), Vector2(15, 8), Color("#a8b778"))


func _mooring(at: Vector2) -> void:
	_path([at + Vector2(-14, -4), at + Vector2(-6, 0), at + Vector2(4, -5), at + Vector2(12, -11)], Color("#eee0af"), 2.4)
	_rect(at.x - 3, at.y - 9, 8, 10, INK)
	_oval(at + Vector2(1, -9), Vector2(6, 3), Color("#607e74"))


func _berth_ramp(at: Vector2) -> void:
	_poly([at, at + Vector2(21, 0), at + Vector2(39, 22), at + Vector2(14, 22)], Color("#6e8478"))
	for step in range(1, 5):
		var from := at + Vector2(step * 3.4, step * 4.4)
		draw_line(from, from + Vector2(20, 0), Color("#d9cc9f"), 1.3, true)


func _tree(base: Vector2) -> void:
	_oval(base + Vector2(1, 1), Vector2(17, 5), Color("#94a173"))
	_rect(base.x - 2, base.y - 23, 4, 25, Color("#76654b"))
	draw_circle(base + Vector2(-7, -18), 9, Color("#6e875e"), true, -1, true)
	draw_circle(base + Vector2(6, -20), 10, Color("#64835c"), true, -1, true)
	draw_circle(base + Vector2(0, -28), 12, Color("#7e965e"), true, -1, true)
	draw_circle(base + Vector2(-3, -32), 6, Color("#95a971"), true, -1, true)


func _port(at: Vector2, status: String) -> void:
	draw_circle(at, 10, INK, true, -1, true)
	match status:
		"online":
			draw_circle(at, 7.5, GREEN, true, -1, true)
			_path([at + Vector2(-4, 0), at + Vector2(-1, 3), at + Vector2(4, -3)], INK, 1.7)
		"shed":
			_poly([at + Vector2(0, -7), at + Vector2(7, 5), at + Vector2(-7, 5)], WARN)
			draw_line(at + Vector2(0, -3), at + Vector2(0, 1), INK, 1.5, true)
			draw_circle(at + Vector2(0, 3.5), 0.8, INK)
		"idle":
			draw_circle(at, 6.0, CREAM, false, 1.5, true)
			draw_circle(at, 1.6, CREAM, true, -1, true)
		_:
			draw_line(at + Vector2(-4, 0), at + Vector2(4, 0), CREAM, 1.7, true)


func _status(id: String) -> String:
	if illustration:
		return "online"
	return flow.get("lines", {}).get(id, {}).get("status", "off")


func _feeder(id: String) -> String:
	return flow.get("lines", {}).get(id, {}).get("feeder", "A")


func _feeder_mark(at: Vector2, feeder: String) -> void:
	var center := at + Vector2(3, -4)
	if feeder == "A":
		draw_circle(center, 8.4, GREEN, true, -1, true)
	else:
		_rect(center.x - 8, center.y - 7.5, 16, 15, BLUE)
	draw_string(ThemeDB.fallback_font, at, feeder, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)


func _transformer() -> void:
	_path([Vector2(81, 224), Vector2(101, 232), Vector2(154, 232)], INK, 6)
	_path([Vector2(81, 224), Vector2(101, 232), Vector2(154, 232)], Color("#82a49b"), 2)
	_oval(Vector2(167, 246), Vector2(20, 5), Color("#647f70"))
	_rect(151, 223, 33, 21, INK)
	_rect(153, 225, 29, 16, Color("#537f79"))
	_rect(157, 220, 6, 5, Color("#466b62"))
	_rect(172, 220, 6, 5, Color("#466b62"))
	var paint := SUN if flow.transformer == "municipal" else BLUE
	_rect(155, 229, 7, 8, paint)
	_bolt(Vector2(173, 234), 0.56, paint)


func _bolt(center: Vector2, scale: float, ink: Color) -> void:
	var points: Array[Vector2] = []
	for corner in [Vector2(2, -9), Vector2(-6, 1), Vector2(-1, 1), Vector2(-2, 8), Vector2(7, -3), Vector2(2, -3)]:
		points.append(center + corner * scale)
	_poly(points, ink)


func _oval(center: Vector2, radius: Vector2, ink: Color) -> void:
	var points: Array[Vector2] = []
	for index in range(20):
		points.append(center + Vector2.from_angle(TAU * index / 20.0) * radius)
	_poly(points, ink)


func _rect(x: float, y: float, w: float, h: float, ink: Color) -> void:
	draw_rect(Rect2(x, y, w, h), ink)


func _poly(points: Array, ink: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points), ink)


func _path(points: Array, ink: Color, width: float) -> void:
	draw_polyline(PackedVector2Array(points), ink, width, true)
