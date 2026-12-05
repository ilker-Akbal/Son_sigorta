extends SceneTree
## Exercises the allowed detours and failed shifts without charging them as required repeats.

const Catalog = preload("res://sim/catalog.gd")
const GridGame = preload("res://sim/grid_game.gd")

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var market := _market_paths()
	_pier_paths()
	_industry_paths()
	if not failed:
		await _shortfall_button(market)
	quit(1 if failed else 0)


func _start(district: String, prestige: int, points: int, plans: Array) -> GridGame:
	var game := GridGame.new(Catalog.new(), "tr")
	game.state.profile.prestige = prestige
	game.state.profile.unspent = points
	game.state.profile.plans = plans
	game._open_ward(district)
	return game


func _work(game: GridGame) -> Dictionary:
	for tick in range(30):
		if game.state.ward.active.is_empty():
			return game.state.ward.last_result
		if not game.step():
			break
	_expect(false, "The shift did not run to a result.")
	return {}


func _fill(game: GridGame) -> void:
	game.set_battery_mode("charge")
	for tick in range(8):
		game.step()
	_expect(game.state.ward.battery.energy == 24, "Charge to 24 E with the remaining generated power.")
	game.set_battery_mode("assist")


func _market_paths() -> Dictionary:
	var game := _start("market", 2, 2, [])
	game.toggle_line("bakery")
	_expect(_work(game).get("pay") == 200, "Market gives 200 after the starter.")
	var direct := game.state.duplicate(true)
	game.buy_plan("battery")
	_expect(game.install_battery() and game.state.ward.cash == 0, "A Market direct path covers the 200 battery with no extra order.")
	game.state = direct
	_expect(game.buy_upgrade("rack") and game.state.ward.cash == 100, "The 100 prep bench is a valid Market detour.")
	_expect(game.setup_cash_needed(game.next_milestone()) == 100, "B Market has a 100-coin funding gap.")
	var blocked := game.state.duplicate(true)
	game.start_side_job()
	var extra := _work(game)
	_expect(extra.get("pay") == 200 and extra.get("elapsed") == 3, "One 3-second bread order covers the detour.")
	game.buy_plan("battery")
	_expect(game.install_battery() and game.state.ward.cash == 100, "The detour leaves 100 after installing the battery.")
	game.toggle_line("tram")
	_fill(game)
	game.set_battery_mode("off")
	game.start_milestone()
	_expect(_work(game).get("pay") == 0 and game.state.ward.cash == 100, "C Market failure pays and spends zero.")
	game.set_battery_mode("assist")
	game.start_milestone()
	_expect(_work(game).get("pay") == 300 and game.state.ward.cash == 400 and game.state.ward.battery.energy == 6,
		"The corrected retry wins with the existing battery and no further job.")
	print("Pazar A: 200 → 0; B: 200 − 100 + 200 − 200 = 100, 1 ek iş / 3 sn; C: 0 ödeme → doğru tekrarda 300 ve 6 E.")
	return blocked


func _pier_paths() -> void:
	var game := _start("pier", 5, 3, ["battery"])
	game.toggle_line("dock_office")
	_expect(_work(game).get("pay") == 350, "Harbor starter pays 350.")
	var direct := game.state.duplicate(true)
	game.buy_plan("transformer")
	_expect(game.install_transformer() and game.state.ward.cash == 50, "A Harbor transformer needs no repeat.")
	game.state = direct
	_expect(game.buy_upgrade("office_tools") and game.state.ward.cash == 230, "The 120 dispatch desk is a valid Harbor detour.")
	_expect(game.setup_cash_needed(game.next_milestone()) == 70, "B Harbor has a 70-coin funding gap.")
	game.start_side_job()
	var extra := _work(game)
	_expect(extra.get("pay") == 350 and extra.get("elapsed") == 5, "One 5-second cargo order covers the detour.")
	game.buy_plan("transformer")
	_expect(game.install_transformer() and game.state.ward.cash == 280, "The transformer leaves 280 in the detour.")
	game.toggle_line("crane")
	game.set_routes({"cold_storage": "A", "dock_office": "A", "crane": "B"})
	game.start_milestone()
	_expect(_work(game).get("pay") == 560 and game.install_battery() and game.state.ward.cash == 640,
		"The cargo lift covers the local battery at Harbor.")
	_fill(game)
	game.start_milestone()
	game.set_program_choice("ferry_ice", true)
	game.set_program_choice("ferry_crane", true)
	game.launch_program()
	_expect(_work(game).get("pay") == 0 and game.state.ward.cash == 640, "C Harbor's two offers leave the ferry without enough energy.")
	_fill(game)
	game.start_milestone()
	game.set_program_choice("ferry_ice", true)
	game.launch_program()
	_expect(_work(game).get("pay") == 875 and game.state.ward.battery.energy == 4, "The corrected retry needs no additional purchase.")
	print("İskele A: 350 − 300 = 50; B: 350 − 120 + 350 − 300 = 280, 1 ek iş / 5 sn; C: açık → buzla 875 ve 4 E.")


func _industry_paths() -> void:
	var game := _start("industry", 9, 4, ["battery", "transformer"])
	game.toggle_line("heat_oven")
	_expect(_work(game).get("pay") == 550, "Industry's first parts order pays 550.")
	var direct := game.state.duplicate(true)
	game.buy_plan("board")
	_expect(game.install_board() and game.install_transformer() and game.install_battery(), "A Industry buys all three in the listed order.")
	_expect(game.state.ward.cash == 0 and game.milestone_ready(), "A Industry reaches production with no extra job.")
	game.state = direct
	_expect(game.install_transformer() and game.install_battery(), "B Industry can put the power equipment first.")
	game.buy_plan("board")
	_expect(game.install_board() and game.state.ward.cash == 0, "The alternative order also leaves 0 with zero repeats.")
	game.start_milestone()
	game.launch_program()
	_expect(_work(game).get("pay") == 440, "The training shift then funds the district.")
	_fill(game)
	game.start_milestone()
	game.set_program_choice("press", 4)
	game.launch_program()
	_expect(_work(game).get("pay") == 0 and game.state.ward.cash == 440 and game.state.ward.battery.energy == 24,
		"C Industry's consecutive plan fails its deadline without creating an equipment cost.")
	game.start_milestone()
	game.launch_program()
	_expect(_work(game).get("pay") == 1100 and game.state.ward.battery.energy == 18, "The default corrected retry wins at 6 seconds with 18 E left.")
	print("Sanayi A/B: 550 − 50 − 300 − 200 = 0, ek iş yok; C: 0/4 → 0 ödeme, 0/2 → 1.100 ve 18 E.")


func _shortfall_button(state: Dictionary) -> void:
	var storage := DirAccess.create_temp("son-sigorta-phase5")
	if storage == null:
		_expect(false, "Could not create an isolated UI profile.")
		return
	OS.set_environment("SON_SIGORTA_TEST_SAVE_DIR", storage.get_current_dir())
	var screen: Control = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(screen)
	screen.game.state = state
	screen._choose("continue")
	_expect(screen.job_action == "side_job" and screen.play_labels.job_hint.text.contains("100 para eksik"),
		"The cash gap and its paid side order are visible from the main board.")
	var before: Dictionary = state.ward.duplicate(true)
	screen._choose("language", "en")
	_expect(screen.play_labels.job_hint.text.contains("Short by 100 coins") and screen.game.state.ward == before,
		"Changing language preserves the ready ward and presents the same amount.")
	screen.job_button.pressed.emit()
	_expect(screen.game.state.ward.active.get("id") == "bread", "The visible CTA starts the existing bread contract directly.")
	for frame in range(330):
		if screen.game.state.ward.active.is_empty():
			break
		await process_frame
	_expect(screen.game.state.ward.cash == 300 and screen.job_action.is_empty(),
		"The exact normal payment clears the cash shortcut and leaves the original equipment requirement.")
	print("UI TR/EN: 100 para açık → Ana ekrandan 1 dokunuş → +200, 300 kasa.")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)
