extends Control
## A single clipped world. The map owns gestures; only a completed short,
## single-pointer tap can emit a selection. No business handles clicks directly.
signal selected(id: String)
signal region_changed(id: String)

const Monument = preload("res://ui/idle_monument.gd")
var sites := {}
const Street = preload("res://ui/idle_street.gd")
const Building = preload("res://ui/idle_building.gd")
const Style = preload("res://ui/idle_style.gd")
const Paint = preload("res://ui/palette.gd")
const Session = preload("res://sim/idle_session.gd")
const Words = preload("res://ui/words.gd")
const TAP_SLOP := 9.0
const CLOSE_ZOOM := 1.48
const LABEL_ZOOM := 0.67

var world := Control.new()
var street := Street.new()
var plots := {}
var centre := Control.new()
var zoom := 0.84
var district := "cinar"
var _station_tag: Label
var _selection := ""
var _goal := ""
var _session: Session
var _words: Words
var _names: Dictionary
var _pointers := {}
var _origin := Vector2.ZERO
var _tap := ""
var _moving := false
var _placed := false
var _still := false
var _min_zoom := 0.3


func _init() -> void:
	clip_contents = true
	mouse_force_pass_scroll_events = false
	mouse_default_cursor_shape = CURSOR_DRAG
	world.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(world)
	world.size = Street.FRAME
	world.add_child(street)
	street.size = Street.FRAME
	street.energized.connect(_energized)
	centre.mouse_filter = MOUSE_FILTER_IGNORE
	world.add_child(centre)
	centre.position = Street.PLANT.position
	centre.size = Street.PLANT.size
	var plaque := Style.plate(centre, Style.INK, 15, Style.GOLD, 2)
	Style.place(plaque, 93, centre.size.y - 32, 196, 32)
	_station_tag = Style.label(plaque, "", 16, Style.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	Style.place(_station_tag, 6, 0, 184, 32)
	for region in Monument.SITES:
		sites[region] = Monument.new(region)
		world.add_child(sites[region])
	resized.connect(_resize)


func _resize() -> void:
	if not size.x or not size.y:
		return
	_min_zoom = minf(size.x / Street.FRAME.x, size.y / Street.FRAME.y)
	if not _placed:
		_placed = true
		bookmark("cinar")
	else:
		_set_camera(world.position, zoom)


func _plot(id: String, index: int) -> void:
	var area := Control.new()
	area.mouse_filter = MOUSE_FILTER_IGNORE
	area.name = id
	world.add_child(area)
	area.position = Street.PLOTS[index]
	area.size = Vector2(188, 150)
	var art := Building.new()
	area.add_child(art)
	Style.place(art, 0, 0, 188, 122)
	art.cache_art(index)
	art.pivot_offset = Vector2(94, 116)
	var tag := Style.plate(area, Style.INK, 16)
	var title := Style.label(tag, "", 17, Style.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	var chip := Style.plate(tag, Style.GOLD, 12)
	var number := Style.label(chip, "", 15, Style.INK, true, HORIZONTAL_ALIGNMENT_CENTER)
	var lock := Style.mark(tag, "lock", Style.DIM)
	var bolt := Style.mark(tag, "bolt")
	var pin := Style.plate(area, Style.GOLD, 18, Style.INK, 2)
	Style.place(pin, 76, -20, 36, 36)
	Style.place(Style.mark(pin, "bolt", Style.INK), 6, 5, 24, 24)
	plots[id] = {"area": area, "art": art, "tag": tag, "title": title, "chip": chip, "number": number, "lock": lock, "bolt": bolt, "pin": pin, "index": index}


func present(game: Session, words: Words, names: Dictionary, theme: String, active: String, goal: String, new_link := "") -> void:
	_session = game
	_words = words
	_names = names
	_selection = active
	_goal = goal
	_still = game.state.settings.reduced_motion
	for region in sites:
		sites[region].show_stage(game.state.monuments[region], _still)
	street.present(game.ids.map(game.stage), _still, theme, game.capacity())
	if new_link:
		street.connect_branch(game.ids.find(new_link))
	Style.fit(_station_tag, words.text("idle_centre") + "   ·   " + str(game.capacity()) + " " + words.text("idle_power"))
	_station_tag.get_parent().add_theme_stylebox_override("panel", Paint.box(Style.INK, 15, Style.GOLD if active == "centre" or goal == "centre" else Style.MINT, 2))
	for i in game.ids.size():
		var id := game.ids[i]
		if not plots.has(id):
			_plot(id, i)
		_decorate(id)
	_visibility(true)


func _decorate(id: String) -> void:
	var plot: Dictionary = plots[id]
	var level := _session.level(id)
	var lit := level > 0
	var marked := id == _selection or (_selection == "" and id == _goal)
	var edge := Style.GOLD if marked else (Style.MINT if lit else Style.EDGE)
	plot.tag.add_theme_stylebox_override("panel", Paint.box(Style.INK, 16, edge, 2 if marked else 1))
	var text_width := Paint.bold_font.get_string_size(_names[id], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(17 * Paint.text_scale)).x
	var chip_width := clampi(12 + str(level).length() * 11, 26, 78)
	var width := clampf(text_width + 30 + chip_width, 112.0, 204.0)
	Style.place(plot.tag, 94 - width / 2, 117, width, 33)
	Style.place(plot.title, 10 if lit else 32, 0, width - 20 - chip_width, 33)
	Style.fit(plot.title, _names[id])
	plot.chip.visible = lit
	plot.lock.visible = not lit and not _session.unlocked(id)
	plot.bolt.visible = not lit and _session.unlocked(id)
	Style.place(plot.lock, 9, 5, 22, 22)
	Style.place(plot.bolt, 9, 5, 22, 22)
	Style.place(plot.chip, width - chip_width - 5, 4, chip_width, 25)
	plot.chip.add_theme_stylebox_override("panel", Paint.box(Style.GOLD if marked else Style.MINT, 12))
	Style.place(plot.number, 0, -1, chip_width, 26)
	Style.fit(plot.number, str(level))
	plot.pin.visible = marked


func _energized(index: int) -> void:
	if _session and index < _session.ids.size() and plots.has(_session.ids[index]):
		_art(_session.ids[index])


func _art(id: String) -> void:
	var plot: Dictionary = plots[id]
	plot.art.present(id, _session.stage(id), _session.level(id) > 0 and not street.is_connecting(plot.index), _still or not plot.area.visible, _words.language)


func payout(id: String) -> void:
	if not _still and plots.has(id) and plots[id].area.visible:
		plots[id].art.payout()


func _visibility(force := false) -> void:
	var rectangle := Rect2(-world.position / zoom, size / zoom)
	street.set_view(rectangle)
	centre.visible = zoom >= LABEL_ZOOM
	for id in plots:
		var plot: Dictionary = plots[id]
		var on_screen := rectangle.intersects(plot.area.get_rect().grow(14))
		var changed: bool = plot.area.visible != on_screen
		plot.area.visible = on_screen
		plot.tag.visible = zoom >= LABEL_ZOOM
		plot.art.detailed = plot.tag.visible
		if changed or force:
			_art(id)


func _set_camera(offset: Vector2, value: float) -> void:
	zoom = clampf(value, _min_zoom, CLOSE_ZOOM)
	world.scale = Vector2.ONE * zoom
	var bounds := size - Street.FRAME * zoom
	for axis in 2:
		offset[axis] = bounds[axis] * 0.5 if bounds[axis] > 0 else clampf(offset[axis], bounds[axis], 0)
	world.position = offset
	_visibility()
	var focus := (size * 0.5 - offset) / zoom
	var region := "city"
	var nearest := 245.0 if zoom < LABEL_ZOOM else 395.0
	if zoom >= LABEL_ZOOM:
		for id in Street.BOOKMARKS:
			var distance := focus.distance_to(Street.BOOKMARKS[id])
			if distance < nearest:
				region = id
				nearest = distance
	if region != district:
		district = region
		region_changed.emit(region)


func bookmark(id: String) -> void:
	var point: Vector2 = Street.PLANT.get_center() if id == "centre" else Street.BOOKMARKS[id]
	var scale_to := 0.91 if id == "centre" else 0.81
	_set_camera(size * 0.5 - point * scale_to, scale_to)


func overview() -> void:
	_set_camera(Vector2.ZERO, _min_zoom)


func zoom_by(multiplier: float, at := Vector2.INF) -> void:
	if at == Vector2.INF:
		at = size * 0.5
	var next_zoom := clampf(zoom * multiplier, _min_zoom, CLOSE_ZOOM)
	_set_camera(at - (at - world.position) * next_zoom / zoom, next_zoom)


func frame_selection(id: String, explicit: bool) -> void:
	var plot: Rect2 = Street.PLANT if id == "centre" else plots[id].area.get_rect()
	if explicit:
		var factor := 0.92 if id == "centre" else maxf(zoom, 0.93)
		_set_camera(size * 0.5 - plot.get_center() * factor, factor)
		return
	# Keep the existing framing unless the newly opened drawer obscures the tap.
	var bottom := world.position.y + plot.end.y * zoom
	if bottom > size.y - 8 and plot.size.y * zoom < size.y:
		_set_camera(world.position + Vector2.DOWN * (size.y - bottom - 8), zoom)


func _hit(local: Vector2) -> String:
	var point := (local - world.position) / zoom
	for region in sites:
		if sites[region].visible and sites[region].get_rect().has_point(point):
			return "monument_" + region
	if Street.PLANT.has_point(point):
		return "centre"
	for id in plots:
		if plots[id].area.get_rect().has_point(point):
			return id
	return ""


func cancel_gesture() -> void:
	_tap = ""
	_moving = false
	_pointers.clear()


func _down(index: int, point: Vector2) -> void:
	if _pointers.is_empty():
		_tap = _hit(point)
		_origin = point
		_moving = false
	else:
		_tap = ""
		_moving = true
	_pointers[index] = point


func _move(index: int, point: Vector2) -> void:
	if not _pointers.has(index):
		return
	var last: Vector2 = _pointers[index]
	_pointers[index] = point
	if _pointers.size() == 2:
		var other: Vector2 = _pointers.values()[1 if index == _pointers.keys()[0] else 0]
		var ratio := maxf(1, point.distance_to(other)) / maxf(1, last.distance_to(other))
		var magnification := clampf(zoom * ratio, _min_zoom, CLOSE_ZOOM)
		_set_camera(other - (other - world.position) * magnification / zoom, magnification)
	elif _pointers.size() == 1:
		if not _moving and point.distance_to(_origin) > TAP_SLOP:
			_moving = true
			_tap = ""
			last = _origin
		if _moving:
			_set_camera(world.position + point - last, zoom)


func _up(index: int, point: Vector2, cancelled: bool) -> void:
	if not _pointers.has(index):
		return
	_pointers.erase(index)
	if _pointers.is_empty():
		var id := _tap
		cancel_gesture()
		if not cancelled and id and point.distance_to(_origin) <= TAP_SLOP and _hit(point) == id and Rect2(Vector2.ZERO, size).has_point(point):
			selected.emit(id)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_down(event.index, event.position)
		else:
			_up(event.index, event.position, event.canceled)
	elif event is InputEventScreenDrag:
		_move(event.index, event.position)
	elif event is InputEventMagnifyGesture:
		_tap = ""
		zoom_by(event.factor, event.position)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			_tap = ""
			zoom_by(1.16 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.16, event.position)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_down(-1, event.position)
			else:
				_up(-1, event.position, event.canceled)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_move(-1, event.position)
	else:
		return
	accept_event()
