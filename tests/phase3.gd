extends SceneTree
## Pass -- --legacy-dir <directory> to check the two original Android Phase 2 snapshots.

const Session = preload("res://sim/session.gd")
const SaveStore = preload("res://sim/save_store.gd")
const Program = preload("res://sim/job_program.gd")

var session: Session
var storage: DirAccess
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var root := ProjectSettings.globalize_path(args[1]) if args.size() == 2 and args[0] == "--legacy-dir" else ""
	var sample := _legacy(root)
	if sample.is_empty():
		push_error("No valid Phase 2 checkpoint.")
		quit(1)
		return
	_ferry_case(sample, true, true, false, 0)
	_ferry_case(sample, true, false, true, 0)
	_ferry_case(sample, false, true, true, 4)
	_transfer_and_industry()
	var industry: Dictionary = session.game.state.duplicate(true)
	_production_case(industry, 0, true, 4, 12)
	_production_case(industry, 4, false, 6, 0)
	_interrupted_machine(industry)
	_production_case(industry, 2, true, 6, 6)
	_free_return()
	for failure in failures:
		push_error(failure)
	quit(0 if failures.is_empty() else 1)


func _legacy(root: String) -> Dictionary:
	for label in ["pier-active", "pier-completed"]:
		_new_slot()
		var old_sequence := 1
		if root.is_empty():
			_write_sample(label)
		else:
			for index in range(2):
				var filename: String = ["slot-a.save", "slot-b.save"][index]
				var original := root.path_join(label).path_join(filename)
				if DirAccess.copy_absolute(original, session.store.slot_path(index)) != OK:
					return {}
				var envelope: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(original))
				old_sequence = maxi(old_sequence, int(envelope.sequence))
		_reopen()
		if not session.game.has_campaign():
			return {}
		var observed: Dictionary = session.game.state.duplicate(true)
		_expect(session.store.loaded_version == SaveStore.VERSION and session.store.sequence == old_sequence + 1, "Legacy migration commits once.")
		_reopen()
		_expect(session.store.sequence == old_sequence + 1 and session.game.state == observed, "A second open does not migrate or pay.")
		var ward: Dictionary = observed.ward
		_expect(observed.profile.finals == ["cinar", "market"] and not observed.profile.campaign_badge, "Only the first two finals are inferred.")
		_expect(ward.transformer == "personal" and not ward.board and observed.profile.prestige == 5, "Pier equipment and prestige survive.")
		if label == "pier-active":
			_expect(ward.active.elapsed == 7 and ward.active.progress.lift == 1 and ward.cash == 50, "Pier resumes at second seven with 50 funds.")
			_ticks(3)
		_expect(session.game.state.ward.cash == 610 and session.game.next_milestone().job == "last_ferry", "Paid lift opens Last Ferry without another payment.")
		print("v2 → v%d: %s, 610 kasa, 5 prestij, Son Feribot açık." % [SaveStore.VERSION, label])
	return session.game.state.duplicate(true)


func _write_sample(label: String) -> void:
	var interrupted := label == "pier-active"
	var result := {"id": "pier_lift", "elapsed": 10, "progress": {"lift": 4}, "peak": 6, "battery_ticks": 0,
		"success": true, "base": 160, "pay": 560}
	var starter := {"id": "pier_starter", "elapsed": 6, "progress": {"manifest": 6}, "peak": 5, "battery_ticks": 0,
		"success": true, "base": 100, "pay": 350}
	var record := {
		"profile": {"prestige": 5, "unspent": 0, "plans": ["battery", "transformer"],
			"completed": ["cinar", "market"], "settings": {"language": "tr", "reduced_motion": false}},
		"ward": {"id": "pier", "cash": 50 if interrupted else 610, "upgrades": [], "milestone": 1 if interrupted else 2,
			"routes": {"cold_storage": "A", "dock_office": "A", "crane": "B"},
			"lines": {"cold_storage": true, "dock_office": true, "crane": true},
			"transformer": "personal", "battery": {"installed": false, "mode": "off", "energy": 0},
			"active": {"id": "pier_lift", "elapsed": 7, "progress": {"lift": 1}, "peak": 6, "battery_ticks": 0} if interrupted else {},
			"last_result": starter if interrupted else result, "milestone_result": starter if interrupted else result}
	}
	var payload := Marshalls.raw_to_base64(var_to_bytes(record))
	var envelope := {"version": 2, "sequence": 1, "payload": payload, "digest": ("2/1/" + payload).sha256_text()}
	var file := FileAccess.open(session.store.slot_path(0), FileAccess.WRITE)
	file.store_string(JSON.stringify(envelope))
	file.close()


func _ferry_case(initial: Dictionary, crane: bool, ice: bool, success: bool, remaining: int) -> void:
	_fork(initial)
	_action("install")
	_charge(8)
	_action("milestone")
	if crane:
		_choice("ferry_crane", true)
	if ice:
		_choice("ferry_ice", true)
	var forecast := Program.forecast(session.game.active_program(), session.game.state.ward.active.plan, 6)
	_expect(forecast.energy == (24 if crane else 12) + (8 if ice else 0), "Ferry forecast budgets its selected jobs.")
	var editing: Dictionary = session.game.state.duplicate(true)
	_expect(not session.apply("tick"), "Ferry planning freezes clock and battery.")
	_reopen()
	_expect(session.game.state == editing and session.game.is_planning(), "Ferry choices survive reopen.")
	_action("launch_program")
	_ticks(5)
	var underway: Dictionary = session.game.state.duplicate(true)
	_reopen()
	_expect(session.game.state == underway and not session.game.is_planning(), "Applied ferry plan and energy survive reopen.")
	var before := session.game.grid()
	_expect(before.feeders.B.request == 4 and before.feeders.A.request == (4 if ice else 2), "Ferry sees B4 and A2 plus its selected job.")
	_ticks(7)
	var ward: Dictionary = session.game.state.ward
	var result: Dictionary = ward.last_result
	_expect(result.success == success and result.elapsed == 12, "Ferry outcome matches its budget.")
	if success:
		_expect(result.finish_energy == remaining and result.battery_energy == 24 - remaining and ward.cash == (1390 if crane else 1285), "Ferry bonus and reserve are settled correctly.")
	else:
		_expect(result.progress.ferry_depart == 0 and result.power_gap and not result.base_interrupted
			and result.finish_energy == 1 and ward.cash == 410, "Both side jobs leave the ferry short and unpaid while base services stay on.")
	print("Son Feribot: %d E tahmin, %d E ölçüm, %d E kaldı, ödeme %d." % [forecast.energy, result.battery_energy, result.finish_energy, result.pay])


func _transfer_and_industry() -> void:
	var before: Dictionary = session.game.state.duplicate(true)
	var offer := session.game.transfer_offer()
	_expect(offer.award == 4 and offer.district == "industry" and before == session.game.state, "Third offer is read-only.")
	var slot := 1 if session.store.slot == 0 else 0
	var blocked := "%s.tmp-%d" % [session.store.slot_path(slot), OS.get_process_id()]
	_expect(DirAccess.make_dir_absolute(blocked) == OK, "Prepare isolated write failure.")
	_expect(not session.apply("transfer") and session.game.state == before, "A failed third transfer rolls back the entire award.")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Release the isolated temporary path.")
	_reopen()
	_action("transfer")
	_reopen()
	var profile: Dictionary = session.game.state.profile
	var ward: Dictionary = session.game.state.ward
	_expect(profile.prestige == 9 and profile.unspent == 4 and profile.finals == ["cinar", "market", "pier"], "Third transfer adds four once.")
	_expect(not session.apply("transfer") and ward.cash == 0 and not ward.battery.installed and ward.transformer == "none", "Industry starts with local equipment reset.")
	_action("line", "heat_oven")
	_ticks(6)
	_expect(session.game.state.ward.cash == 550 and session.game.state.ward.last_result.base == 100, "Industry first order pays 550.")
	_action("plan", "board")
	_reopen()
	_expect(session.game.state.profile.prestige == 9 and session.game.state.profile.unspent == 0
		and session.game.state.profile.plans.has("board") and not session.game.state.ward.board, "Learning the board costs four and leaves income at 5.50.")
	_action("install_board")
	_action("install_transformer")
	_action("install")
	_expect(session.game.state.ward.cash == 0, "The first 550 exactly funds all physical equipment.")
	_action("milestone")
	_action("launch_program")
	_ticks(4)
	_expect(session.game.state.ward.cash == 440 and session.game.state.ward.milestone == 2, "The training job can run in sequence with no battery draw.")
	_charge(8)


func _production_case(initial: Dictionary, press_start: int, success: bool, delivery: int, energy: int) -> void:
	_fork(initial)
	_action("milestone")
	if press_start != 2:
		_choice("press", press_start)
	var forecast := Program.forecast(session.game.active_program(), session.game.state.ward.active.plan, 6)
	_expect(forecast.finish == press_start + 4 and forecast.energy == energy, "Production preview computes deadline and exact energy.")
	var editing: Dictionary = session.game.state.duplicate(true)
	_expect(not session.apply("tick"), "Board does not advance before Apply.")
	_reopen()
	_expect(session.game.state == editing, "Board start choices survive reopen.")
	_action("launch_program")
	_ticks(delivery)
	var end: Dictionary = session.game.state.ward.last_result
	_expect(end.success == success and end.elapsed == delivery and end.battery_energy == energy, "Production settles at the exact delivery and energy.")
	_expect(session.game.state.profile.campaign_badge == success and end.pay == (1100 if success else 0), "The campaign badge follows a successful delivery.")
	if success:
		_action("battery_mode", "charge")
		_ticks(1)
		_expect(session.game.state.ward.milestone_result.battery_energy == energy, "Charging afterwards leaves the measurement intact.")
	print("Çift Vardiya 0/%d: öngörü %d sn, sonuç %d sn, %d E, ödeme %d." % [press_start, forecast.finish, end.elapsed, end.battery_energy, end.pay])


func _interrupted_machine(initial: Dictionary) -> void:
	_fork(initial)
	_action("milestone")
	_choice("press", 0)
	_action("launch_program")
	_ticks(1)
	_expect(session.game.state.ward.active.progress.heat_oven == 1, "Oven has one uninterrupted second.")
	_action("line", "heat_oven")
	_ticks(2)
	_expect(session.game.state.ward.active.progress.heat_oven == 0, "A cutoff resets the streak.")
	_action("line", "heat_oven")
	_ticks(3)
	_expect(not session.game.state.ward.last_result.success and session.game.state.ward.last_result.progress.heat_oven == 3, "Three resumed seconds cannot meet a four-second goal.")


func _free_return() -> void:
	_action("battery_mode", "off")
	var industry: Dictionary = session.game.state.ward.duplicate(true)
	_action("visit", "market")
	_expect(session.game.state.ward.cash == 0 and session.game.state.ward.transformer == "municipal", "Legacy Market receives one playable local setup with zero funds.")
	_action("line", "bakery")
	for index in range(2):
		_action("side_job")
		_expect(not session.apply("visit", "industry"), "A running shift blocks travel.")
		_ticks(8)
		_expect(not session.apply("tick"), "An already paid repeat cannot pay again.")
	_expect(session.game.state.ward.cash == 1100, "Two Market repeats produce exactly two 550 payments.")
	_action("visit", "industry")
	_reopen()
	_expect(session.game.state.ward == industry and session.game.state.saved_wards.market.cash == 1100, "Travel preserves separate equipment, balances and results.")
	_expect(session.game.state.profile.prestige == 9 and session.game.state.profile.campaign_badge
		and session.game.state.profile.finals.size() == 4 and not session.apply("transfer"), "Repeat jobs add no badge or prestige.")
	print("Serbest dönüş: Pazar 1100, Sanayi kasa/ekipman aynı, 9 prestij ve bir rozet.")
	_action("battery_mode", "assist")
	_action("replay")
	_action("launch_program")
	_ticks(6)
	var result: Dictionary = session.game.state.ward.milestone_result
	_expect(result.pay == 1100 and not result.get("earned_badge", false)
		and session.game.state.profile.prestige == 9, "Replay earns its local reward without re-awarding the campaign badge.")


func _new_slot() -> void:
	storage = DirAccess.create_temp("son-sigorta-phase3")
	_reopen()


func _fork(snapshot: Dictionary) -> void:
	_new_slot()
	_expect(session.store.commit(snapshot) == OK, "Set up an isolated snapshot branch.")
	_reopen()


func _reopen() -> void:
	session = Session.new(storage.get_current_dir(), "tr")


func _charge(ticks: int) -> void:
	_action("battery_mode", "charge")
	_ticks(ticks)
	_action("battery_mode", "assist")


func _choice(id: String, value: Variant) -> void:
	_action("program_choice", {"id": id, "value": value})


func _ticks(count: int) -> void:
	for index in range(count):
		_action("tick")


func _action(action: String, value: Variant = "") -> void:
	_expect(session.apply(action, value), "Action failed: %s %s" % [action, str(value)])


func _expect(ok: bool, detail: String) -> void:
	if not ok:
		failures.append(detail)
