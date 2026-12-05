extends SceneTree
## A real Phase 1 save archive may be passed as -- --legacy-dir <directory>.

const Session = preload("res://sim/session.gd")
const GridGame = preload("res://sim/grid_game.gd")
const SaveStore = preload("res://sim/save_store.gd")
const FIRST_SPLIT := {"apartment": "A", "bakery": "A", "tram": "B"}
const SECOND_SPLIT := {"apartment": "A", "bakery": "B", "tram": "A"}

var session: Session
var storage: DirAccess
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	var directory := arguments[1] if arguments.size() == 2 and arguments[0] == "--legacy-dir" else ""
	var fixtures := _legacy_fixtures(directory)
	if fixtures.is_empty():
		push_error("Could not prepare Phase 1 save fixtures.")
		quit(1)
		return
	_test_legacy(fixtures.active, true)
	_test_legacy(fixtures.completed, false)
	_test_windows()
	_test_transfer_and_harbor()
	for detail in failures:
		push_error(detail)
	quit(0 if failures.is_empty() else 1)


func _legacy_fixtures(directory: String) -> Dictionary:
	if not directory.is_empty():
		var root := ProjectSettings.globalize_path(directory)
		var fixtures := {}
		for label in ["market-active", "market-completed"]:
			var files: Array[PackedByteArray] = []
			for name in ["slot-a.save", "slot-b.save"]:
				var path := root.path_join(label).path_join(name)
				if not FileAccess.file_exists(path):
					return {}
				files.append(FileAccess.get_file_as_bytes(path))
			fixtures["active" if label == "market-active" else "completed"] = files
		return fixtures
	storage = DirAccess.create_temp("son-sigorta-phase2-baseline")
	if storage == null:
		return {}
	session = Session.new(storage.get_current_dir(), "tr")
	_action("new")
	_action("line", "bakery")
	_ticks(6)
	_action("upgrade", "generator")
	_action("line", "tram")
	_action("milestone")
	_ticks(10)
	_action("upgrade", "rack")
	_action("milestone")
	_ticks(18)
	_action("transfer")
	_action("plan", "battery")
	_action("line", "bakery")
	_ticks(6)
	_action("install")
	_action("line", "tram")
	_action("battery_mode", "charge")
	_ticks(8)
	_action("battery_mode", "assist")
	_action("milestone")
	_ticks(14)
	var active := _serialize_v1(79)
	_ticks(4)
	return {"active": [active], "completed": [_serialize_v1(83)]}


func _serialize_v1(sequence: int) -> PackedByteArray:
	var snapshot: Dictionary = session.game.state.duplicate(true)
	snapshot.ward.erase("routes")
	snapshot.ward.erase("transformer")
	snapshot.ward.erase("board")
	snapshot.profile.erase("finals")
	snapshot.profile.erase("campaign_badge")
	snapshot.erase("saved_wards")
	var payload := Marshalls.raw_to_base64(var_to_bytes(snapshot))
	var digest := ("1/%d/%s" % [sequence, payload]).sha256_text()
	return JSON.stringify({"version": 1, "sequence": sequence, "payload": payload, "digest": digest}).to_utf8_buffer()


func _test_legacy(files: Array, interrupted: bool) -> void:
	storage = DirAccess.create_temp("son-sigorta-v1")
	var path := storage.get_current_dir()
	var old_sequence := 0
	var original := {}
	for index in range(files.size()):
		var entry: Dictionary = JSON.parse_string(files[index].get_string_from_utf8())
		_expect(entry.version == 1, "The supplied save predates Phase 2.")
		if int(entry.sequence) > old_sequence:
			old_sequence = int(entry.sequence)
			original = bytes_to_var(Marshalls.base64_to_raw(entry.payload))
		var handle := FileAccess.open(path.path_join(["slot-a.save", "slot-b.save"][index]), FileAccess.WRITE)
		handle.store_buffer(files[index])
		handle.close()
	session = Session.new(path, "en")
	var migrated: Dictionary = session.game.state.duplicate(true)
	var compatible: Dictionary = migrated.ward.duplicate(true)
	compatible.erase("routes")
	compatible.erase("transformer")
	compatible.erase("board")
	var compatible_profile: Dictionary = migrated.profile.duplicate(true)
	compatible_profile.erase("finals")
	compatible_profile.erase("campaign_badge")
	_expect(compatible == original.ward and compatible_profile == original.profile, "v1 progress and rewards survive migration.")
	_expect(migrated.ward.routes == {"apartment": "A", "bakery": "A", "tram": "A"}
		and migrated.ward.transformer == "none", "Legacy feeder fields default without granting equipment.")
	_expect(session.store.loaded_version == SaveStore.VERSION and session.store.sequence == old_sequence + 1, "One upgraded snapshot supersedes the v1 save.")
	_reopen()
	_expect(session.game.state == migrated and session.store.sequence == old_sequence + 1, "Opening the upgraded save a second time does not migrate or pay again.")
	_expect(session.game.grid().feeders.is_empty(), "Legacy market uses its original unbounded feeder.")
	if interrupted:
		_expect(migrated.ward.active.elapsed == 14 and migrated.ward.active.progress.overlap == 2
			and migrated.ward.battery.energy == 18 and migrated.ward.battery.mode == "assist", "Legacy active rush resumes at second 14 with 18 E.")
		_ticks(4)
	_expect(session.game.state.ward.milestone_result.pay == 300 and session.game.state.ward.cash == 300
		and session.game.state.ward.battery.energy == 6 and session.game.milestone_ready()
		and session.game.next_milestone().job == "market_advanced", "Old rush reward is paid once and opens the municipal contract.")
	print("v1 → v%s: %s, 300 kasa, 6 E, belediye sözleşmesi açık." % [SaveStore.VERSION, "14 sn / 18 E kaydından devam" if interrupted else "ödenmiş kayıt"])


func _test_windows() -> void:
	_action("battery_mode", "charge")
	_ticks(6)
	_action("battery_mode", "assist")
	_action("milestone")
	var game := session.game
	_expect(game.state.ward.transformer == "municipal" and not game.state.profile.plans.has("transformer"),
		"The municipal unit opens B without granting the personal plan.")
	var predicted := game.grid("", FIRST_SPLIT)
	_expect(predicted.feeders.A.request == 5 and predicted.feeders.B.request == 4 and predicted.delivered == 9
		and predicted.generation == 6, "Window one is 2/3/4 and 5/5 + 4/4.")
	_expect(game.state.ward.routes.tram == "A", "Preview leaves active routes alone.")
	_paused_snapshot()
	_action("dispatch", FIRST_SPLIT)
	_ticks(1)
	var mid: Dictionary = session.game.state.duplicate(true)
	_reopen()
	_expect(session.game.state == mid and mid.ward.active.window_elapsed == 1 and mid.ward.battery.energy == 21,
		"An active second and feeder assignments persist.")
	_ticks(2)
	_expect(session.game.state.ward.active.elapsed == 3 and session.game.state.ward.battery.energy == 15,
		"The first complete window uses nine E.")
	_paused_snapshot()
	var wrong := session.game.grid()
	_expect(wrong.feeders.A.request == 6 and wrong.feeders.A.capacity == 5 and wrong.feeders.B.request == 3
		and wrong.delivered == 5 and wrong.lines.bakery.reason == "capacity", "Enough combined power still fails on A at 6/5.")
	_action("dispatch", FIRST_SPLIT)
	_ticks(3)
	var miss: Dictionary = session.game.state.ward.last_result
	_expect(not miss.success and miss.pay == 0 and miss.failures.size() == 1
		and miss.failures[0].window == 1 and miss.failures[0].feeder == "A"
		and not session.game.transfer_offer().has("award"), "The failed second window records its feeder and pays nothing.")
	_action("battery_mode", "charge")
	_ticks(3)
	_action("battery_mode", "assist")
	_action("milestone")
	_action("dispatch", FIRST_SPLIT)
	_ticks(3)
	var right := session.game.grid("", SECOND_SPLIT)
	_expect(right.feeders.A.request == 5 and right.feeders.B.request == 4 and right.delivered == 9
		and right.discharge == 3, "Moving both buildings makes the second window feasible.")
	_action("dispatch", SECOND_SPLIT)
	_ticks(3)
	var result: Dictionary = session.game.state.ward.last_result
	_expect(result.success and result.elapsed == 6 and result.generator_energy == 36 and result.battery_energy == 18
		and result.finish_energy == 6 and result.pay == 360, "Successful 24 E run supplies 36 E from generator and 18 E from battery.")
	print("Belediye: ikinci pencerede A 6/5 ile başarısız, doğru dağılım 5/5 + 4/4, 36 + 18 E, kalan 6 E, +360.")


func _paused_snapshot() -> void:
	var before: Dictionary = session.game.state.duplicate(true)
	var sequence := session.store.sequence
	_expect(session.game.is_planning() and not session.apply("tick"), "Planning does not advance time or energy.")
	_reopen()
	_expect(session.game.is_planning() and session.game.state == before and session.store.sequence == sequence,
		"Reopening during planning keeps the window paused and the stored assignment intact.")


func _test_transfer_and_harbor() -> void:
	var before: Dictionary = session.game.state.duplicate(true)
	var offer := session.game.transfer_offer()
	_expect(offer.award == 3 and offer.district == "pier" and session.game.state == before, "Second preview is read-only and names the harbor.")
	_block_transaction("transfer")
	_action("transfer")
	_expect(not session.apply("transfer"), "Second transfer cannot be awarded twice.")
	_reopen()
	var profile: Dictionary = session.game.state.profile
	var ward: Dictionary = session.game.state.ward
	_expect(profile.prestige == 5 and profile.unspent == 3 and profile.completed == ["cinar", "market"]
		and profile.plans == ["battery"] and profile.settings == before.profile.settings, "The second transfer adds three to existing prestige.")
	_expect(ward.id == "pier" and ward.cash == 0 and not ward.battery.installed and ward.transformer == "none"
		and ward.active.id == "pier_starter" and not session.apply("transfer"), "Harbor starts with local equipment reset.")
	_action("line", "dock_office")
	_ticks(6)
	_expect(session.game.state.ward.cash == 350 and session.game.state.ward.last_result.base == 100, "A real starting harbor order pays 350.")
	_block_transaction("plan", "transformer")
	_action("plan", "transformer")
	_reopen()
	_expect(session.game.state.profile.plans == ["battery", "transformer"] and session.game.state.profile.unspent == 0
		and GridGame.multiplier(session.game.state.profile.prestige) == 3.5 and session.game.state.ward.transformer == "none",
		"Learning the plan spends three points without installing it or changing 3.50.")
	_action("upgrade", "office_tools")
	_expect(not session.apply("install_transformer"), "Insufficient local cash cannot install the unit.")
	_action("side_job")
	_ticks(5)
	_expect(session.game.state.ward.cash == 580, "An extra order replaces cash spent on the desk.")
	_block_transaction("install_transformer")
	_action("install_transformer")
	_reopen()
	_expect(session.game.state.ward.cash == 280 and session.game.has_second_feeder(), "Physical installment commits the 300 cost with feeder B.")
	_action("line", "crane")
	_action("routes", {"cold_storage": "A", "dock_office": "A", "crane": "B"})
	_action("milestone")
	_ticks(6)
	var flow := session.game.grid()
	_expect(flow.generation == 6 and flow.feeders.A.delivered == 3 and flow.feeders.B.delivered == 3,
		"Separate feeders power both harbor loads without increasing generation.")
	_ticks(4)
	_reopen()
	_expect(session.game.state.ward.milestone_result.pay == 560 and session.game.state.ward.cash == 840
		and session.game.state.ward.milestone_result.progress.lift == 4 and not session.apply("tick"),
		"Harbor job completes and only pays once after reopening.")
	print("İkinci devir +3, ilk yük +350, plan sonrası 5/0 ve ×3,50, liman yüklemesi +560.")


func _block_transaction(action: String, value: Variant = "") -> void:
	var before: Dictionary = session.game.state.duplicate(true)
	var index := 1 if session.store.slot == 0 else 0
	var temporary := "%s.tmp-%d" % [session.store.slot_path(index), OS.get_process_id()]
	_expect(DirAccess.make_dir_absolute(temporary) == OK, "Set up an isolated write failure.")
	_expect(not session.apply(action, value) and session.save_error != OK and session.game.state == before,
		"The interrupted %s rolls back the entire action." % action)
	_expect(DirAccess.remove_absolute(temporary) == OK, "Release the empty test directory.")
	_reopen()
	_expect(session.game.state == before, "Reopen preserves the previous balances and ownership after " + action)


func _reopen() -> void:
	session = Session.new(storage.get_current_dir(), "tr")


func _ticks(count: int) -> void:
	for index in range(count):
		_action("tick")


func _action(action: String, value: Variant = "") -> void:
	_expect(session.apply(action, value), "Gameplay action failed: %s %s" % [action, str(value)])


func _expect(condition: bool, detail: String) -> void:
	if not condition:
		failures.append(detail)
