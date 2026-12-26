extends SceneTree
## Godot --headless --path . --script res://tests/idle_sim.gd
## Each scenario gets its own temporary profile and injected integer clock.

const Idle = preload("res://sim/idle_session.gd")
const Campaign = preload("res://sim/session.gd")
const Ledger = preload("res://sim/iap_ledger.gd")
const Money = preload("res://sim/idle_money.gd")
const SaveStore = preload("res://sim/save_store.gd")
const START := 1800000000000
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
	_bulk(path.path_join("bulk"))
	_precision(path.path_join("precision"))
	_prestige(path.path_join("prestige"))
	_centre(path.path_join("centre"))
	_completion(path.path_join("completion"))
	_migration(path.path_join("migration"))
	_time(path.path_join("time"))
	_clock_overlap(path.path_join("overlap"))
	_failed_award(path.path_join("award"))
	_storage(path.path_join("storage"))
	_import(path.path_join("import"))
	for message in failures:
		push_error(message)
	if failures.is_empty():
		print("Idle V2 economy, prestige, persistence, V1 migration and V4 isolation passed.")
	quit(0 if failures.is_empty() else 1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _economy(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_expect(game.can_buy("bakery") and not game.can_buy("apartment") and game.capacity() == 2, "Free bakery only")
	_expect(not game.buy("unknown", START) and not game.tick(START + 10), "No free money before connection")
	var now := START + 10
	_expect(game.buy("bakery", now) and game.rate() == 2 and game.state.balance == "0", "Free connection starts production")
	_expect(game.stage("bakery") == 1 and game.unlocked("apartment") and not game.unlocked("grocery"), "Sequential eligibility")
	var sequence := game.store.sequence
	for second in range(1, 5):
		game.tick(now + second * 1000)
	_expect(game.store.sequence == sequence and game.state.balance == "8", "No per-frame disk writes")
	_expect(not game.buy("bakery", now + 4999) and game.state.balance == "9" and game.rate() == 2, "Insufficient funds")
	_expect(game.buy("bakery", now + 5000) and game.state.balance == "0" and game.rate() == 4, "Exact price and old rate until purchase")
	_expect(game.tick(now + 6000) and game.state.balance == "4" and not game.tick(now + 6000), "Income at zero, unique tick")
	_expect(game.set_option("language", "en", now + 7000) and game.state.balance == "8", "Settings do not interrupt production")
	_expect(game.buy("apartment", now + 30000) and game.used() == 2 and game.rate() == 10, "Second business connects")
	now += 90000
	_expect(game.tick(now) and game.state.balance == "600", "Full capacity does not stop production")
	var reopened := Idle.new(path, "tr", now)
	_expect(reopened.state == game.state and reopened.offline_gain == "0", "Checkpoint restores wallet, settings and levels")
	_expect(not reopened.buy("grocery", now) and reopened.price("grocery") == "600", "Capacity blocks an affordable connection")
	_expect(reopened.buy("apartment", now) and reopened.used() == 2 and reopened.rate() == 16, "Upgrade needs no extra power")
	_expect(reopened.upgrade_centre(now) and reopened.capacity() == 4 and reopened.state.balance == "470", "Centre purchase is independent")
	_expect(reopened.buy("grocery", now + 8125) and reopened.state.balance == "0" and reopened.used() == 3, "Connection after capacity expansion")
	_expect(reopened.state.earned == "840" and reopened.state.claimed == 0, "Spending never subtracts gross earnings")


func _bulk(path: String) -> void:
	var game := Idle.new(path, "en", START)
	_expect(game.buy("bakery", START), "Bulk fixture connected")
	for row in [[1, 2, "10"], [49, 98, "403"], [50, 150, "435"], [99, 297, "18860"], [100, 600, "20369"],
			[199, 1194, "41486194"], [200, 3600, "0"]]:
		_expect(game.revenue("bakery", row[0]) == row[1] and game.upgrade_cost("bakery", row[0], row[0] + 1) == row[2],
			"Exact price and income at " + str(row[0]))
	_expect(game.price("bakery", "ten") == "148" and game.price("bakery", "milestone") == "5327", "Sum rounded unit prices")
	_expect(game.target_level("bakery", "max") == 2 and not game.can_buy("bakery", "max"), "Max fallback quotes one")
	var now := START + 2462000
	_expect(game.buy("bakery", now, "max") and game.level("bakery") == 49 and game.state.balance == "0", "Exact maximum affordable")
	_expect(game.next_income("bakery", "milestone") == 150 and game.buy("bakery", now + 4113, "milestone"), "49 to 50")
	_expect(game.stage("bakery") == 2 and game.rate() == 150 and game.target_level("bakery", "milestone") == 100, "Threshold visuals and rate")
	now += 10000000000
	_expect(game.buy("bakery", now, "ten") and game.level("bakery") == 60, "Ten-level purchase")
	_expect(game.buy("bakery", now, "milestone") and game.stage("bakery") == 3 and game.rate() == 600, "100 multiplier stacks")
	_expect(game.buy("bakery", now, "max") and game.stage("bakery") == 4 and game.rate() == 3600, "200 multiplier stacks")
	_expect(not game.buy("bakery", now) and game.used() == 1, "No extra levels or power")
	_expect(game.upgrade_cost("factory", 1, 200) == "52726156762900793589", "Bulk price beyond int64")
	for q in range(1, 45):
		var threshold: String = game.data.prestige.thresholds[str(q)]
		_expect(game.points(Money.sub(threshold, "1")) == q - 1 and game.points(threshold) == q, "Point boundary " + str(q))
	_expect(game.points("9999999999899999999") == 43 and game.points("9999999999900000000") == 44, "Exact last boundary")


func _precision(path: String) -> void:
	var fine := Idle.new(path.path_join("fine"), "tr", START)
	var coarse := Idle.new(path.path_join("coarse"), "tr", START)
	_expect(fine.buy("bakery", START) and coarse.buy("bakery", START), "Precision fixtures")
	for ms in range(1, 1235):
		fine.tick(START + ms)
	coarse.tick(START + 1234)
	_expect(fine.state == coarse.state and fine.state.balance == "2" and fine.state.fraction == 468, "Millisecond and single-step accounting agree")
	_expect(fine.flush(START + 1234), "Flush fractional balance")
	fine = Idle.new(path.path_join("fine"), "tr", START + 1499)
	_expect(fine.state.fraction == 998 and fine.offline_gain == "0", "Sub-credit offline quantity persists")
	_expect(fine.tick(START + 1500) and fine.state.balance == "3" and fine.state.earned == "3", "Exact carry on next tick")


func _connect_six(game: Idle) -> void:
	# A non-eligible fixture grant isolates transaction logic from the UI route.
	game.state.balance = "1000000"
	for index in range(6):
		if game.used() == game.capacity():
			_expect(game.upgrade_centre(START), "Prepare capacity")
		_expect(game.buy(game.ids[index], START), "Connect " + game.ids[index])
	_expect(game.state.prestige_unlocked and game.state.earned == "0" and not game.reset(START), "Access does not grant points")


func _block_next(game: Idle) -> String:
	var blocked := "%s.tmp-%d" % [game.store.slot_path(1 - game.store.slot), OS.get_process_id()]
	_expect(DirAccess.make_dir_absolute(blocked) == OK, "Set up interrupted write")
	return blocked


func _prestige(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_expect(game.plan_target("income") == "462341326" and not game.buy_plan("income", START), "Catalogue visible but no unearned purchase")
	_connect_six(game)
	var now := START + 635085123
	_expect(game.tick(now) and game.pending() == 3 and game.pick_plan("power", now), "Production earns three pending points")
	var before := game.state.duplicate(true)
	var blocked := _block_next(game)
	_expect(not game.reset(now) and game.save_error != OK and game.state == before, "Failed reset cannot claim, erase or mint")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Allow retry")
	game = Idle.new(path, "tr", now)
	_expect(game.state == before and game.reset(now), "Reset retries from durable snapshot")
	_expect(game.state.claimed == 3 and game.state.unspent == 3 and game.pending() == 0 and not game.reset(now), "No double award")
	_expect(game.state.balance == "0" and game.state.centre == 0 and game.used() == 1 and game.rate() == 2, "Free active bakery after reset")
	_expect(game.state.earned == before.earned and game.state.earned_fraction == before.earned_fraction and game.state.fraction == 0,
		"Prestige keeps lifetime production, including sub-credit remainder")
	blocked = _block_next(game)
	_expect(not game.buy_plan("income", now) and game.state.unspent == 3 and game.state.global_rank == 0, "Failed plan write retains points")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Allow plan retry")
	_expect(game.buy_plan("bakery", now) and game.buy_plan("apartment", now) and not game.buy_plan("bakery", now), "Several plans per reset, no duplicate")
	_expect(game.state.claimed == 3 and game.state.unspent == 1 and game.rate() == 4 and game.state.goal == "power", "Points spent do not reduce H")
	game.state.earned = "1200000000"
	_expect(game.pending() == 1 and game.plan_target("power") == "4323413252", "H3 U1 E1.2B plan deficit")
	_expect(game.reset(now) and game.state.unspent == 2 and game.rate() == 4 and game.state.prestige_unlocked, "Early reset retains building plans and access")


func _centre(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_expect(game.buy("bakery", START), "Start centre test")
	game.state.balance = "10000000000000000000"
	for index in range(29):
		_expect(game.capacity() == 2 + index * 2 and game.upgrade_centre(START), "Centre level " + str(index))
	_expect(game.centre_full() and game.capacity() == 60 and not game.upgrade_centre(START), "No useless 30th centre level")
	_expect(game.state.earned == "0" and game.state.balance == "392320794942941900", "Exact 29 centre charges")


func _completion(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_connect_six(game)
	game.state.earned = "9999999999900000000"
	_expect(game.reset(START) and game.state.unspent == 44, "Exact catalogue budget")
	for cost in [3, 5, 7]:
		_expect(game.plan_cost("income") == cost and game.buy_plan("income", START), "Income plan " + str(cost))
	_expect(game.buy_plan("power", START) and not game.buy_plan("power", START) and game.capacity() == 4, "One capacity plan")
	for id in game.ids:
		_expect(game.buy_plan(id, START), "Plan " + id)
	_expect(game.state.unspent == 0 and game.state.claimed == 44 and game.rate() == 32, "Complete catalogue and x16 bakery")
	game.state.balance = "100000000000000000000000"
	for id in game.ids:
		if game.level(id) == 0:
			while game.capacity() < game.used() + game.power(id):
				if not game.upgrade_centre(START):
					_expect(false, "Centre progression stalled")
					return
			_expect(game.buy(id, START), "Connection " + id)
		var load := game.used()
		_expect(game.buy(id, START, "max") and game.level(id) == 200 and game.used() == load, "Stable power " + id)
	_expect(game.state.centre == 14 and game.used() == 60 and game.centre_full() and not game.upgrade_centre(START), "Stop at sufficient capacity")
	var cash: String = game.state.balance
	game = Idle.new(path, "en", START + 28800000)
	_expect(game.rate() == 8133970650624000 and game.offline_gain == "234258354737971200000", "Full production over eight hours beyond 64-bit")
	_expect(game.state.balance == Money.add(cash, game.offline_gain) and game.pending() == 0 and not game.reset(START + 28800000),
		"No empty catalogue tiers or repeated multipliers")
	_expect(game.tick(START + 28800001) and game.state.balance == Money.add(cash, "234258362871941850624"), "Income continues at completion")
	print("24 x 200, 60/60 power, 44 points, +%d/s, +%s offline." % [game.rate(), game.offline_gain])


func _migration(path: String) -> void:
	var source := SaveStore.new(path.path_join("idle-v1"), func(_data): return true, Callable())
	var shop := Ledger.empty()
	shop.receipts[COPPER.sha256_text()] = {"sku": COPPER, "present": true, "revoked": false, "market": "ios"}
	shop.selected = COPPER
	var snapshot := {
		"idle_version": 1, "balance": 9007199254740993, "accounted_until": 1800000000,
		"settled_ranges": [[1799999000, 1800000000]], "shop": shop, "legacy_imported": true,
		"settings": {"language": "en", "large_text": true, "reduced_motion": true, "ambience": false, "effects": true},
		"districts": {"cinar": {"levels": {"bakery": 6, "apartment": 1, "grocery": 1, "tea": 1, "workshop": 1, "tram": 1}}}
	}
	_expect(source.commit(snapshot) == OK and source.commit(snapshot) == OK, "Seed two independent V1 slots")
	var a := source.slot_path(0)
	var b := source.slot_path(1)
	var hashes := [FileAccess.get_sha256(a), FileAccess.get_sha256(b)]
	var blocked := "%s.tmp-%d" % [path.path_join("idle-v2/slot-a.save"), OS.get_process_id()]
	_expect(DirAccess.make_dir_recursive_absolute(blocked) == OK, "Interrupt first V2 migration")
	var now := START + 10125
	var game := Idle.new(path, "tr", now)
	_expect(game.save_error != OK and game.state.balance == "9007199254740993" and game.offline_gain == "0", "Migration can retry cleanly")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Allow first V2 commit")
	game = Idle.new(path, "tr", now)
	_expect(game.state.idle_version == 2 and game.state.settings == snapshot.settings and game.state.shop == shop, "Settings and entitlements retained")
	_expect(game.level("bakery") == 6 and game.used() == 6 and game.state.centre == 2 and game.state.prestige_unlocked, "Levels preserved with minimum centre")
	_expect(game.state.balance == "9007199254741742" and game.offline_gain == "749" and game.state.fraction == 250, "Exact V1 integer, 10.125s at 74/s")
	_expect(game.state.earned == "0" and game.state.earned_fraction == 0 and game.pending() == 0, "No migration grant toward prestige")
	var expected := game.state.duplicate(true)
	game = Idle.new(path, "tr", now)
	_expect(game.state == expected and game.offline_gain == "0", "Migration and old production paid once")
	_expect(game.tick(now + 1000) and game.state.earned == "738", "V2 rate applies only after switch")
	game.state.earned = "77827942"
	_expect(game.reset(now + 1000) and game.state.shop == shop and game.state.settings == snapshot.settings, "Reset retains migrated rights and settings")
	_expect(hashes == [FileAccess.get_sha256(a), FileAccess.get_sha256(b)], "Both V1 slots remain byte-identical")


func _time(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_expect(game.buy("bakery", START) and game.flush(START + 3000), "Pause flush")
	var later := START + 3000 + 12 * 3600000
	game = Idle.new(path, "en", later)
	var paid := 6 + 2 * 8 * 3600
	_expect(game.offline_seconds == 8 * 3600 and game.offline_gain == str(paid - 6) and game.state.balance == str(paid), "Eight-hour cap")
	game = Idle.new(path, "en", later)
	_expect(game.state.balance == str(paid) and game.offline_gain == "0" and not game.resume(later), "Excess hours and paid interval consumed")
	_expect(game.resume(later + 7000) and game.offline_gain == "14", "New interval only")
	_expect(not game.resume(later - 60000) and game.state.balance == str(paid + 14), "No negative earnings on rollback")
	_expect(game.tick(later - 59000) and game.state.balance == str(paid + 16) and game.flush(later - 59000), "Rollback cannot lock active play")
	game = Idle.new(path, "tr", later + 7000)
	_expect(game.offline_gain == "0" and game.state.balance == str(paid + 16), "Correcting clock cannot repay old interval")
	var future := later + 365 * 86400000
	_expect(game.resume(future) and game.offline_seconds == 28800, "Future date still capped")
	var high_balance := int(game.state.balance)
	game = Idle.new(path, "tr", later + 12000)
	_expect(game.offline_gain == "0" and game.state.balance == str(high_balance), "Large correction gives nothing")
	game = Idle.new(path, "tr", later + 22000)
	_expect(game.offline_gain == "20", "Corrected clock earns on next visit without waiting a year")
	_expect(not game.resume(future) and not game.resume(later + 12000) and not game.resume(later + 22000), "No repeated payouts across clock changes")
	_expect(game.state.balance == str(high_balance + 20), "Corrected and future intervals paid at most once")


func _clock_overlap(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	var hour := 3600000
	_expect(game.buy("bakery", START) and game.resume(START + 2 * hour), "Two hours settled")
	_expect(game.resume(START + 11 * hour) and game.offline_seconds == 8 * 3600, "Nine-hour gap capped")
	for offset in [0, 1800000, 9 * hour, 11 * hour]:
		game = Idle.new(path, "tr", START + offset)
		_expect(game.offline_gain == "0" and game.state.balance == "72000", "No replay inside nine-hour gap")
	_expect(game.resume(START + 50 * hour) and game.offline_seconds == 8 * 3600, "Future window settled")
	_expect(not game.resume(START + hour), "Back to earlier date")
	game = Idle.new(path, "tr", START + 9 * hour)
	_expect(game.offline_gain == "0", "Older cursor cannot repay settled interval")
	_expect(game.resume(START + 12 * hour) and game.offline_seconds == 3600, "Only new tail paid")
	_expect(game.resume(START + 36 * hour) and game.offline_seconds == 8 * 3600, "Ordinary full day consumed")
	_expect(game.resume(START + 45 * hour) and game.offline_seconds == 6 * 3600, "Stop at previously settled future window")
	_expect(not game.resume(START + 50 * hour) and game.state.settled_ranges.size() == 1, "Consecutive ranges compacted")


func _failed_award(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_expect(game.buy("bakery", START), "Start interrupted award scenario")
	var before := game.state.duplicate(true)
	var blocked := _block_next(game)
	var now := START + 60000
	_expect(not game.resume(now) and game.save_error != OK and game.state == before, "No uncommitted balance or clock change")
	_expect(game.offline_gain == "0" and not game.buy("bakery", now) and not game.flush(now), "No phantom award or spending")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Allow award retry")
	_expect(not game.tick(now + 16) and game.state == before, "Retry delayed instead of writing on every frame")
	_expect(game.tick(now + 1000) and game.offline_gain == "120" and game.state.balance == "122", "Retry original award, then accrue active time")
	_expect(game.flush(now + 1000), "Flush recovered earnings")
	game = Idle.new(path, "tr", now + 1000)
	_expect(game.offline_gain == "0" and game.state.balance == "122", "Recovered award persisted exactly once")


func _storage(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_expect(game.buy("bakery", START) and game.flush(START + 5000), "Saved purchase and earnings")
	var before := game.state.duplicate(true)
	var blocked := _block_next(game)
	_expect(not game.buy("bakery", START + 5000) and game.state == before and game.save_error != OK, "Failed upgrade rolls back cash and level")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Remove empty obstruction in temp profile")
	var other := Idle.new(path, "tr", START + 5000)
	_expect(other.state == before and other.buy("bakery", START + 5000), "Retry from durable wallet")
	_expect(not game.buy("bakery", START + 5000) and game.save_error == ERR_BUSY and game.state == before, "Stale writer rejected")
	var latest := other.store.slot_path(other.store.slot)
	_corrupt(latest)
	game = Idle.new(path, "en", START + 5000)
	_expect(game.store.recovered and game.state == before, "Previous intact slot restores coherent wallet and level")
	var remaining := game.store.slot_path(game.store.slot)
	_corrupt(remaining)
	game = Idle.new(path, "en", START + 5000)
	_expect(game.damaged and not game.buy("bakery", START + 5000) and not game.flush(START + 5000), "Two corrupt slots are protected")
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
	_expect(game.buy("bakery", START) and game.import_legacy(START + 4000), "Explicit V4 import")
	_expect(game.state.settings == snapshot.profile.settings and game.state.balance == "8" and game.level("bakery") == 1, "No cash conversion or idle reset")
	_expect(game.state.shop.selected == COPPER and Ledger.owns(game.state.shop, COPPER), "Active theme retained")
	_expect(not game.set_option("theme", NIGHT, START + 4000) and not game.set_option("theme", CASH, START + 4000), "No revoked or consumable entitlement")
	_expect(game.set_option("theme", "", START + 4000) and game.set_option("theme", COPPER, START + 4000), "Owned theme selection")
	game = Idle.new(path, "tr", START + 4000)
	_expect(not game.has_legacy() and not game.import_legacy(START + 4000) and game.state.shop.selected == COPPER, "Import retained exactly once")
	_expect(hashes == [FileAccess.get_sha256(a), FileAccess.get_sha256(b)] and Campaign.new(path, "tr").game.state == snapshot, "Both V4 slots byte-identical")
