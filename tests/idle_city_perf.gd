extends SceneTree
## Map-only desktop comparison. Run with a real graphics driver and
## --resolution 480x854 --disable-vsync --fixed-fps 60 --script res://tests/idle_city_perf.gd
## Animation deltas are fixed for repeatability. Frame timings use the wall
## clock. Simulate the same six production seconds in both views.

const Session = preload("res://sim/idle_session.gd")
const StreetMap = preload("res://ui/idle_map.gd")
const Words = preload("res://ui/words.gd")
const MAP_SIZE := Vector2(480, 558)
const FRAMES := 120
const STEP_MS := 50
const WARMUP := 30

var directory: DirAccess
var map: StreetMap
var paid := {}
var hidden_payments := 0
var failures := 0


func _initialize() -> void:
	directory = DirAccess.create_temp("idle-city-perf-")
	if not directory or DisplayServer.get_name() == "headless":
		push_error("A desktop renderer and a temporary profile are required.")
		quit(1)
		return
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		failures += 1


func _run() -> void:
	print("Godot ", Engine.get_version_info().string, " | ", OS.get_name(), " | ",
			OS.get_processor_name(), " | ", RenderingServer.get_video_adapter_name(),
			" | ", RenderingServer.get_current_rendering_driver_name(),
			" | window ", root.size, " | map ", MAP_SIZE, " | vsync ", DisplayServer.window_get_vsync_mode())
	var normal: Dictionary = await _measure("cinar")
	var overview: Dictionary = await _measure("overview")
	_check(normal == overview, "Production must be independent of the camera.")
	print("Same cash, carry and all 24 production banks across views. Failures: ", failures)
	quit(1 if failures else 0)


func _payout(id: String) -> void:
	paid[id] = paid.get(id, 0) + 1
	if not map.plots[id].area.visible:
		hidden_payments += 1
	map.payout(id)


func _measure(view: String) -> Dictionary:
	var game := Session.new(directory.get_current_dir().path_join(view), "tr", 0)
	var words := Words.new()
	words.entries.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/idle_strings.json")))
	var names := {}
	for row in game.data.buildings:
		game.state.districts[row.district].levels[row.id] = 200
		names[row.id] = words.text(row.id if row.id in ["bakery", "apartment"] else "idle_" + row.id)
	while not game.centre_full():
		game.state.centre += 1
	_check(game.ids.size() == 24 and game.used() <= game.capacity(), "Invalid full city fixture")
	map = StreetMap.new()
	root.add_child(map)
	map.size = MAP_SIZE
	map.present(game, words, names, "", "", "")
	if view == "overview":
		map.overview()
	else:
		map.bookmark(view)
	game.cycle_paid.connect(_payout)
	paid.clear()
	hidden_payments = 0
	for i in WARMUP:
		await process_frame
	var visible := 0
	for id in game.ids:
		var plot: Dictionary = map.plots[id]
		_check(plot.art.is_processing() == plot.area.visible, "Unculled animation: " + id)
		_check(map.street._live(plot.index) and game.stage(id) == 4, "Inactive plot: " + id)
		visible += int(plot.area.visible)
	_check(visible == 24 if view == "overview" else (visible > 0 and visible < 24), "Culling: " + view)
	var times: Array[float] = []
	var before := Time.get_ticks_usec()
	for i in range(1, FRAMES + 1):
		# Feed real session ticks and payout effects at 250 ms intervals.
		if i % 5 == 0:
			game.tick(i * STEP_MS)
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - before) / 1000.0)
		before = now
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_check(draws > 0, "No rendered frames")
	var payments := 0
	for id in game.ids:
		_check(paid.get(id, 0) == floori(float(FRAMES * STEP_MS) / game.cycle_ms(id)), "Payment count: " + id)
		payments += paid.get(id, 0)
	_check(hidden_payments == 0 if view == "overview" else hidden_payments > 0, "Offscreen payments: " + view)
	_check(game.state.balance != "0", "No income")
	times.sort()
	var total: float = times.reduce(func(a, b): return a + b, 0.0)
	print("%s zoom=%.3f animated=%d/24 events=%d offscreen=%d balance=%s draws_last=%d" %
			[view, map.zoom, visible, payments, hidden_payments, game.state.balance, draws])
	print("%d warmup, %d frames, %.2f ms total | mean %.3f ms | p50 %.3f ms | p95 %.3f ms | peak %.3f ms" %
			[WARMUP, FRAMES, total, total / FRAMES, times[59], times[113], times.back()])
	map.queue_free()
	await process_frame
	return {"cash": game.state.balance, "fraction": game.state.fraction,
			"carry": game.state.carry, "cycles": game.state.cycles}
