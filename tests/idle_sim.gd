extends SceneTree
## Godot --headless --path . --script res://tests/idle_sim.gd
## Each scenario gets its own temporary profile and injected integer clock.

const Idle = preload("res://sim/idle_session.gd")
const Campaign = preload("res://sim/session.gd")
const Ledger = preload("res://sim/iap_ledger.gd")
const START := 1800000000
const COPPER := "com.sonsigorta.game.theme_copper"
const NIGHT := "com.sonsigorta.game.theme_night"
const CASH := "com.sonsigorta.game.cash250"

var failures := PackedStringArray()


func _initialize() -> void:
	var storage := DirAccess.create_temp("son-sigorta-idle")
	if storage == null:
		push_error("No isolated profile")
		quit(1)
		return
	var path := storage.get_current_dir()
	_economy(path.path_join("economy"))
	_progression(path.path_join("progression"))
	_time(path.path_join("time"))
	_clock_overlap(path.path_join("overlap"))
	_failed_award(path.path_join("award"))
	_storage(path.path_join("storage"))
	_import(path.path_join("import"))
	for message in failures:
		push_error(message)
	if failures.is_empty():
		print("Idle simulation, persistence and V4 isolation passed.")
	quit(0 if failures.is_empty() else 1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _economy(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_expect(game.target() == "bakery" and game.can_buy("bakery") and not game.can_buy("apartment"), "Free bakery only")
	_expect(not game.buy("unknown", START) and not game.tick(START + 10), "No free idle money or unknown purchases")
	var now := START + 10
	_expect(game.buy("bakery", now) and game.rate() == 2 and game.state.balance == 0, "Free connection starts production")
	_expect(game.stage("bakery") == 1 and game.unlocked("apartment") and not game.unlocked("grocery"), "Next silhouette available")
	var sequence := game.store.sequence
	for second in range(1, 5):
		game.tick(now + second)
	_expect(game.store.sequence == sequence and game.state.balance == 8, "No per-second disk writes")
	_expect(not game.buy("bakery", now + 4) and game.state.balance == 8 and game.rate() == 2, "Insufficient funds")
	_expect(game.buy("bakery", now + 5) and game.state.balance == 0 and game.rate() == 4, "Exact price, old rate until purchase")
	_expect(game.tick(now + 6) and game.state.balance == 4 and not game.tick(now + 6), "Positive income at zero, unique tick")
	_expect(game.set_option("language", "en", now + 7) and game.state.balance == 8, "Settings do not interrupt production")
	_expect(game.tick(now + 37) and game.state.balance == 128, "Menu earnings and checkpoint")
	var reopened := Idle.new(path, "tr", now + 37)
	_expect(reopened.state == game.state and reopened.offline_gain == 0, "Checkpoint restores shared balance, settings and levels")
	_expect(not reopened.buy("grocery", now + 50) and reopened.state.balance >= reopened.price("grocery"), "Lock enforced even if affordable")
	_expect(reopened.buy("bakery", now + 50) and reopened.stage("bakery") == 2, "Non-suggested upgrade")


func _progression(path: String) -> void:
	var game := Idle.new(path, "en", START)
	var now := START
	var purchases := 0
	var zeroes := 0
	while not game.completed() and purchases < 100:
		var id := game.target()
		var cost := game.price(id)
		var old_rate := game.rate()
		var old_income := game.income(id)
		var new_income := game.next_income(id)
		if cost > game.state.balance:
			if old_rate <= 0:
				_expect(false, "Cannot progress at " + id)
				return
			now += ceili(float(cost - game.state.balance) / old_rate)
			game.tick(now)
		var before: int = game.state.balance
		_expect(game.target() == id and game.can_buy(id), "Stable affordable target " + id)
		if not game.buy(id, now):
			_expect(false, "Purchase failed at " + id)
			return
		_expect(game.state.balance == before - cost and game.state.balance >= 0, "Exact deduction " + id)
		_expect(game.rate() == old_rate + new_income - old_income and game.rate() > old_rate, "Income change " + id)
		if game.state.balance == 0:
			zeroes += 1
		purchases += 1
	_expect(purchases == 36 and game.rate() == 506 and game.target() == "", "Six complete businesses")
	for id in game.ids:
		_expect(game.level(id) == game.max_level(id) and game.stage(id) == 3 and not game.buy(id, now), "Final level " + id)
	var final: int = game.state.balance
	_expect(game.tick(now + 1) and game.state.balance == final + game.rate(), "Income continues after completion")
	print("Model only: %d purchases, %d seconds, %d zero balances, +%d/s." % [purchases, now - START, zeroes, game.rate()])


func _time(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_expect(game.buy("bakery", START) and game.flush(START + 3), "Pause flush")
	var later := START + 3 + 12 * 3600
	game = Idle.new(path, "en", later)
	var paid := 6 + 2 * 8 * 3600
	_expect(game.offline_seconds == 8 * 3600 and game.offline_gain == paid - 6 and game.state.balance == paid, "Eight-hour cap")
	game = Idle.new(path, "en", later)
	_expect(game.state.balance == paid and game.offline_gain == 0 and not game.resume(later), "Excess hours and paid interval consumed")
	_expect(game.resume(later + 7) and game.offline_gain == 14, "New interval only")
	_expect(not game.resume(later - 60) and game.state.balance == paid + 14, "No negative earnings on rollback")
	_expect(game.tick(later - 59) and game.state.balance == paid + 16 and game.flush(later - 59), "Rollback cannot lock active play")
	game = Idle.new(path, "tr", later + 7)
	_expect(game.offline_gain == 0 and game.state.balance == paid + 16, "Correcting clock cannot repay old interval")
	var future := later + 365 * 86400
	_expect(game.resume(future) and game.offline_seconds == 28800, "Future date still capped")
	var high_balance: int = game.state.balance
	game = Idle.new(path, "tr", later + 12)
	_expect(game.offline_gain == 0 and game.state.balance == high_balance, "Large correction gives nothing")
	game = Idle.new(path, "tr", later + 22)
	_expect(game.offline_gain == 20, "Corrected clock earns on next visit without waiting a year")
	_expect(not game.resume(future) and not game.resume(later + 12) and not game.resume(later + 22), "No repeated payouts across clock changes")
	_expect(game.state.balance == high_balance + 20, "Corrected and future intervals paid at most once")


func _clock_overlap(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	var hour := 3600
	_expect(game.buy("bakery", START) and game.resume(START + 2 * hour), "Two hours settled")
	_expect(game.resume(START + 11 * hour) and game.offline_seconds == 8 * hour, "Nine-hour gap capped")
	for offset in [0, 1800, 9 * hour, 11 * hour]:
		game = Idle.new(path, "tr", START + offset)
		_expect(game.offline_gain == 0 and game.state.balance == 20 * hour, "No replay inside nine-hour gap")
	_expect(game.resume(START + 50 * hour) and game.offline_seconds == 8 * hour, "Future window settled")
	_expect(not game.resume(START + hour), "Back to earlier date")
	game = Idle.new(path, "tr", START + 9 * hour)
	_expect(game.offline_gain == 0, "Older cursor cannot repay settled interval")
	_expect(game.resume(START + 12 * hour) and game.offline_seconds == hour, "Only new tail paid")
	_expect(game.resume(START + 36 * hour) and game.offline_seconds == 8 * hour, "Ordinary full day consumed")
	_expect(game.resume(START + 45 * hour) and game.offline_seconds == 6 * hour, "Stop at previously settled future window")
	_expect(not game.resume(START + 50 * hour) and game.state.settled_ranges.size() == 1, "Consecutive ranges compacted")


func _failed_award(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_expect(game.buy("bakery", START), "Start interrupted award scenario")
	var before := game.state.duplicate(true)
	var blocked := "%s.tmp-%d" % [game.store.slot_path(1 - game.store.slot), OS.get_process_id()]
	_expect(DirAccess.make_dir_absolute(blocked) == OK, "Block award write")
	var now := START + 60
	_expect(not game.resume(now) and game.save_error != OK and game.state == before, "No uncommitted balance or clock change")
	_expect(game.offline_gain == 0 and not game.buy("bakery", now) and not game.flush(now), "No phantom award or spending")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Allow award retry")
	_expect(game.tick(now + 1) and game.offline_gain == 120 and game.state.balance == 122, "Retry original award, then accrue active time")
	_expect(game.flush(now + 1), "Flush recovered earnings")
	game = Idle.new(path, "tr", now + 1)
	_expect(game.offline_gain == 0 and game.state.balance == 122, "Recovered award persisted exactly once")


func _storage(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_expect(game.buy("bakery", START) and game.flush(START + 5), "Saved purchase and earnings")
	var before := game.state.duplicate(true)
	var blocked := "%s.tmp-%d" % [game.store.slot_path(1 - game.store.slot), OS.get_process_id()]
	_expect(DirAccess.make_dir_absolute(blocked) == OK, "Set up interrupted write")
	_expect(not game.buy("bakery", START + 5) and game.state == before and game.save_error != OK, "Failed upgrade rolls back cash and level")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Remove empty obstruction in temp profile")
	var other := Idle.new(path, "tr", START + 5)
	_expect(other.state == before and other.buy("bakery", START + 5), "Retry from durable wallet")
	_expect(not game.buy("bakery", START + 5) and game.save_error == ERR_BUSY and game.state == before, "Stale writer rejected")
	var latest := other.store.slot_path(other.store.slot)
	_corrupt(latest)
	game = Idle.new(path, "en", START + 5)
	_expect(game.store.recovered and game.state == before, "Previous intact slot restores coherent wallet and level")
	var remaining := game.store.slot_path(game.store.slot)
	_corrupt(remaining)
	game = Idle.new(path, "en", START + 5)
	_expect(game.damaged and not game.buy("bakery", START + 5) and not game.flush(START + 5), "Two corrupt slots are protected")
	_expect(FileAccess.get_file_as_string(latest) == "{" and FileAccess.get_file_as_string(remaining) == "{", "No silent overwrite")


func _corrupt(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{")
	file.close()


func _import(path: String) -> void:
	var old := Campaign.new(path, "en")
	_expect(old.apply("new"), "Create isolated V4")
	var snapshot := old.game.state
	snapshot.ward.cash = 4200
	snapshot.profile.settings.large_text = true
	snapshot.profile.settings.reduced_motion = true
	snapshot.profile.settings.ambience = false
	for sku in [COPPER, NIGHT, CASH]:
		snapshot.shop.receipts[sku.sha256_text()] = {"sku": sku, "market": "ios", "present": true, "revoked": sku == NIGHT}
	snapshot.shop.owed[CASH.sha256_text()] = "cinar"
	snapshot.shop.intents["a".repeat(36)] = {"sku": CASH, "ward": "market", "pending": true}
	snapshot.shop.selected = COPPER
	_expect(old.store.commit(snapshot) == OK, "Commit legacy rights, pending and owed purchases")
	var a := old.store.slot_path(0)
	var b := old.store.slot_path(1)
	var hashes := [FileAccess.get_sha256(a), FileAccess.get_sha256(b)]
	var game := Idle.new(path, "tr", START)
	_expect(game.has_legacy() and game.state.settings.language == "tr" and game.state.shop == Ledger.empty(), "Opt-in only")
	_expect(game.buy("bakery", START) and game.import_legacy(START + 4), "Explicit V4 import")
	_expect(game.state.settings == snapshot.profile.settings and game.state.balance == 8 and game.level("bakery") == 1, "No cash conversion or idle reset")
	_expect(game.state.shop.selected == COPPER and Ledger.owns(game.state.shop, COPPER), "Active theme retained")
	_expect(not game.set_option("theme", NIGHT, START + 4) and not game.set_option("theme", CASH, START + 4), "No revoked or consumable entitlement")
	_expect(game.set_option("theme", "", START + 4) and game.set_option("theme", COPPER, START + 4), "Owned theme selection")
	game = Idle.new(path, "tr", START + 4)
	_expect(not game.has_legacy() and not game.import_legacy(START + 4) and game.state.shop.selected == COPPER, "Import retained exactly once")
	_expect(hashes == [FileAccess.get_sha256(a), FileAccess.get_sha256(b)] and Campaign.new(path, "tr").game.state == snapshot, "Both V4 slots byte-identical")
