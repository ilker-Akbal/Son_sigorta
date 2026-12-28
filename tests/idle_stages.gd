extends SceneTree
## Render the game's actual buildings at one fixed scale, one sheet per district.
## Requires a graphical rendering driver. Pass -- --screens=<absolute path>.

const Building = preload("res://ui/idle_building.gd")
const Paint = preload("res://ui/palette.gd")
const Words = preload("res://ui/words.gd")
const SIZE := Vector2i(1496, 1468)
const LEVELS := [1, 50, 100, 200]
const ACCENTS := [Color("#ffd26b"), Color("#74ebc2"), Color("#8dccff"), Color("#ffa582")]

var words := Words.new()
var target := ""
var errors := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screens="):
			target = arg.trim_prefix("--screens=")
	if not target.is_absolute_path() or DisplayServer.get_name() == "headless":
		push_error("Use a graphical driver and -- --screens=<absolute path>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(target)
	words.entries.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/idle_strings.json")))
	_run.call_deferred()


func _run() -> void:
	var districts := {}
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/idle.json"))
	for row in data.buildings:
		if not districts.has(row.district):
			districts[row.district] = []
		districts[row.district].append(row.id)
	if data.buildings.size() != 24 or districts.size() != 4:
		push_error("Expected 24 buildings across four districts")
		quit(1)
		return
	for key in districts:
		await _sheet(key, districts[key], ACCENTS[districts.keys().find(key)])
	print("Compared 24 buildings at four stages and tested payout motion. Failures: ", errors)
	quit(1 if errors else 0)


func _rect(parent: Node, x: int, y: int, w: int, h: int, color: Color, radius := 0) -> void:
	var plate := Panel.new()
	parent.add_child(plate)
	plate.add_theme_stylebox_override("panel", Paint.box(color, radius))
	plate.position = Vector2(x, y)
	plate.size = Vector2(w, h)


func _text(parent: Node, x: int, y: int, w: int, title: String, pt: int, color: Color, center := false) -> void:
	var label := Paint.label(pt, color, true)
	parent.add_child(label)
	label.position = Vector2(x, y)
	label.size = Vector2(w, 50)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text = title


func _sheet(district: String, ids: Array, tone: Color) -> void:
	var finished: Array[Building] = []
	var viewport := SubViewport.new()
	viewport.size = SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	_rect(viewport, 0, 0, SIZE.x, SIZE.y, Color("#101e36"))
	_rect(viewport, 38, 32, 6, 51, tone, 3)
	_text(viewport, 60, 31, 820, words.text(district), 35, Color("#fff3dc"))
	_text(viewport, 1220, 32, 250, "SON SİGORTA    /    V3", 22, tone)
	_text(viewport, 42, 99, 213, "İŞLETME", 18, Color("#b5cfe0"))
	for stage in 4:
		_text(viewport, 248 + stage * 304, 98, 304, "Seviye " + str(LEVELS[stage]), 24, tone, true)
	for i in ids.size():
		var id: String = ids[i]
		var y := 157 + i * 215
		_rect(viewport, 24, y, SIZE.x - 48, 206, Color("#213b5a") if i % 2 else Color("#284562"), 17)
		_rect(viewport, 232, y + 148, 1214, 2, Color("#7293aa50"))
		_rect(viewport, 232, y + 182, 1214, 3, Color("#12223870"))
		_text(viewport, 43, y + 45, 190, "%02d" % (i + 1), 18, tone)
		_text(viewport, 43, y + 82, 200, words.text(id if id in ["bakery", "apartment"] else "idle_" + id), 22, Color("#fff3dc"))
		for stage in 4:
			var art := Building.new()
			viewport.add_child(art)
			art.position = Vector2(259 + stage * 304, y + 9)
			art.size = Building.FRAME
			art.scale = Vector2(1.5, 1.5)
			art.present(id, stage + 1, true, true, "tr")
			if stage == 3:
				finished.append(art)
	await process_frame
	await RenderingServer.frame_post_draw
	var pixels := viewport.get_texture().get_image()
	if pixels == null or pixels.get_size() != SIZE:
		push_error("Missing render for " + district)
		errors += 1
	else:
		for i in ids.size():
			var previous := PackedByteArray()
			for stage in 4:
				var crop := pixels.get_region(Rect2i(259 + stage * 304, 166 + i * 215, 282, 183)).get_data()
				if crop == previous:
					push_error("Identical adjacent stages for " + ids[i])
					errors += 1
				previous = crop
		if pixels.save_png(target.path_join("stages-" + district + ".png")) != OK:
			push_error("Could not export " + district)
			errors += 1
		await _motion(viewport, finished, pixels)
	viewport.queue_free()
	await process_frame


func _motion(viewport: SubViewport, buildings: Array[Building], still: Image) -> void:
	for art in buildings:
		art.payout()
		if art._payment > 0:
			push_error("Payout in reduced motion for " + art._building)
			errors += 1
		art.present(art._building, 4, true, false, "tr")
		art.hide()
		art.payout()
		if art._payment > 0:
			push_error("Hidden payout for " + art._building)
			errors += 1
		art.show()
		art.payout()
		# Advance the effect once and freeze incidental motion at the same
		# phase as the sheet. Only the actual payment should change pixels.
		art.set_process(false)
		art._process(0.3)
		art._time = 0.0
	await RenderingServer.frame_post_draw
	var paid := viewport.get_texture().get_image()
	for art in buildings:
		var area := Rect2i(Vector2i(art.position), Vector2i(art.size * art.scale))
		if paid.get_region(area).get_data() == still.get_region(area).get_data():
			push_error("No payout motion for " + art._building)
			errors += 1
		art._process(1.0)
		if art._payment > 0:
			push_error("Payout remained active for " + art._building)
			errors += 1
