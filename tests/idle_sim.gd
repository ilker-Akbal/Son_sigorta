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
	_v2(path.path_join("v2"))
	_time(path.path_join("time"))
	_clock_overlap(path.path_join("overlap"))
	_failed_award(path.path_join("award"))
	_storage(path.path_join("storage"))
	_import(path.path_join("import"))
	for message in failures:
		push_error(message)
	if failures.is_empty():
		print("Idle V3 cycles, curves, prestige, persistence, V1/V2 migration and V4 isolation passed.")
	quit(0 if failures.is_empty() else 1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _economy(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_expect(game.can_buy("bakery") and not game.can_buy("apartment") and game.capacity() == 2, "Free bakery only")
	_expect(not game.buy("unknown", START) and not game.tick(START + 10), "No free money before connection")
	var now := START + 10
	_expect(game.buy("bakery", now) and game.rate() == "2" and game.state.balance == "0", "Free connection starts production")
	_expect(game.stage("bakery") == 1 and game.unlocked("apartment") and not game.unlocked("grocery"), "Sequential eligibility")
	var sequence := game.store.sequence
	var paid_ids: Array[String] = []
	game.cycle_paid.connect(func(id: String): paid_ids.append(id))
	_expect(not game.tick(now + 3999) and game.state.balance == "0" and game.state.earned == "0" and paid_ids.is_empty(), "Nothing before completion")
	_expect(game.tick(now + 4000) and paid_ids == ["bakery"] and game.state.balance == "8", "Full first cycle")
	_expect(not game.buy("bakery", now + 5000) and game.state.balance == "8", "Old 5 seconds no longer sufficient")
	_expect(not game.buy("bakery", now + 7999) and game.store.sequence == sequence, "No per-frame disk writes")
	_expect(game.buy("bakery", now + 8000) and game.state.balance == "6" and game.rate() == "4", "Second cycle pays before purchase")
	_expect(game.set_option("language", "en", now + 9000) and game.state.earned == "16", "Settings cannot settle partial cycle")
	_expect(game.buy("apartment", now + 32000) and game.used() == 2 and game.rate() == "10", "Second business connects")
	now += 92000
	_expect(game.tick(now) and game.state.balance == "602", "Full capacity does not stop production")
	var reopened := Idle.new(path, "tr", now)
	_expect(reopened.state == game.state and reopened.offline_gain == "0", "Checkpoint restores wallet, settings and cycles")
	_expect(not reopened.buy("grocery", now) and reopened.price("grocery") == "600", "Capacity blocks affordable connection")
	_expect(reopened.buy("apartment", now) and reopened.used() == 2 and reopened.rate() == "16", "Upgrade needs no extra power")
	_expect(reopened.upgrade_centre(now) and reopened.capacity() == 4 and reopened.state.balance == "322", "Centre purchase is independent")
	_expect(reopened.buy("grocery", now + 20000) and reopened.used() == 3, "Connection after expansion")
	_expect(reopened.state.earned == "1008", "Spending never subtracts gross production")


func _bulk(path: String) -> void:
	var game := Idle.new(path, "en", START)
	_expect(game.buy("bakery", START), "Bulk fixture connected")
	for row in [[1, 2, "10"], [49, 98, "403"], [50, 150, "435"], [99, 297, "18860"], [100, 600, "20369"],
			[199, 1194, "41486194"], [200, 3600, "44805089"], [201, 3645, "45701191"], [250, 6699, "120596841"],
			[300, 12468, "324597013"], [500, 149558, "17036440880"], [1000, 74529466, "339988910226985"]]:
		_expect(game.revenue("bakery", row[0]) == str(row[1]) and game.upgrade_cost("bakery", row[0], row[0] + 1) == row[2],
			"Exact price and income at " + str(row[0]))
	for row in [[1, 4000, "8"], [50, 3000, "450"], [100, 2000, "1200"], [200, 1000, "3600"]]:
		_expect(game.cycle_ms("bakery", row[0]) == row[1] and game.cycle_payment("bakery", row[0]) == row[2], "Bakery duration and payment")
	_expect(game.price("bakery", "ten") == "148" and game.price("bakery", "milestone") == "5327", "Sum rounded unit prices")
	_expect(game.target_level("bakery", "max") == 2 and not game.can_buy("bakery", "max"), "Max fallback quotes one")
	_expect(game.upgrade_cost("factory", 1, 200) == "52726156762900793589", "Bulk price beyond int64")
	game.state.balance = game.upgrade_cost("bakery", 1, 200)
	_expect(game.buy("bakery", START, "max") and game.level("bakery") == 200 and game.state.balance == "0", "Max stops at affordability")
	_expect(game.stage("bakery") == 4 and game.target_level("bakery", "milestone") == 250, "Physical final and post-200 batch")
	game.state.balance = game.price("bakery")
	_expect(game.buy("bakery", START) and game.level("bakery") == 201 and game.income("bakery") == "3645" and game.stage("bakery") == 4, "Level 201")
	var price := "0"
	for level in range(201, 251):
		price = Money.add(price, Idle.Curves.price(0, level))
	game.state.balance = price
	_expect(game.price("bakery", "milestone") == price and game.buy("bakery", START, "milestone") and game.level("bakery") == 251 and game.state.balance == "0", "Exact +50 batch")
	game.state.balance = game.upgrade_cost("bakery", 251, 1001)
	_expect(game.buy("bakery", START, "max") and game.level("bakery") == 1001 and game.state.balance == "0", "Maximum beyond 1000")
	for row in [[1,"77827942"], [2,"216227767"], [3,"462341326"], [4,"900000000"], [8,"6636388484"], [44,"42978234405516"],
			[169,"99999999999900000000"], [512,"424049932065531599620879996520"]]:
		_expect(game.points(row[1]) == row[0] and game.points(Money.sub(row[1], "1")) == row[0] - 1, "Reference threshold " + str(row[0]))


func _precision(path: String) -> void:
	var fine := Idle.new(path.path_join("fine"), "tr", START)
	var coarse := Idle.new(path.path_join("coarse"), "tr", START)
	for game in [fine, coarse]:
		_expect(game.buy("bakery", START), "Precision fixture")
		game.state.balance = game.upgrade_cost("bakery", 1, 50)
		_expect(game.buy("bakery", START, "max") and game.level("bakery") == 50, "Exact maximum")
		game.state.balance = game.upgrade_cost("bakery", 50, 100)
	for ms in range(1, 1235):
		fine.tick(START + ms)
	coarse.tick(START + 1234)
	_expect(fine.state == coarse.state and fine.state.earned == "0", "Millisecond and single-step accounting agree")
	for game in [fine, coarse]:
		_expect(game.buy("bakery", START + 1234, "milestone"), "Upgrade between cycle boundaries")
	for ms in range(1235, 15001):
		fine.tick(START + ms)
	coarse.tick(START + 15000)
	_expect(fine.state == coarse.state, "Exact fractional boundary after duration change")
	var fixture := path.path_join("midcycle")
	var mid := Idle.new(fixture, "tr", START)
	mid.state.balance = Money.add(mid.upgrade_cost("bakery", 1, 49), "403")
	_expect(mid.buy("bakery", START), "Start midcycle example")
	mid.state.balance = Money.sub(mid.state.balance, "403")
	_expect(mid.buy("bakery", START, "max") and mid.level("bakery") == 49, "Prepare 49")
	mid.state.balance = "403"
	_expect(mid.buy("bakery", START + 3000) and mid.cycle_progress("bakery") == 0.75 and mid.state.balance == "0", "49→50 keeps phase")
	mid = Idle.new(fixture, "tr", START + 3749)
	_expect(mid.state.balance == "0" and mid.offline_gain == "0", "Resume retains pending and phase")
	_expect(mid.tick(START + 3750) and mid.state.balance == "406" and mid.state.fraction == 500 and mid.state.earned_fraction == 500, "294 plus 112.5")
	_expect(mid.flush(START + 3750), "Flush fractional result")
	mid = Idle.new(fixture, "tr", START + 3750)
	_expect(mid.state.earned == "406" and mid.state.fraction == 500 and mid.offline_gain == "0", "Fractional credit persists once")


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
	var now := START
	game.state.earned = Idle.Curves.threshold(3)
	_expect(game.pending() == 3 and game.pick_plan("power", now), "Three pending points")
	var before := game.state.duplicate(true)
	var blocked := _block_next(game)
	_expect(not game.reset(now) and game.save_error != OK and game.state == before, "Failed reset cannot claim, erase or mint")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Allow retry")
	game = Idle.new(path, "tr", now)
	_expect(game.state == before and game.reset(now), "Reset retries from durable snapshot")
	_expect(game.state.claimed == 3 and game.state.unspent == 3 and game.pending() == 0 and not game.reset(now), "No double award")
	_expect(game.state.balance == "0" and game.state.centre == 0 and game.used() == 1 and game.rate() == "2", "Free active bakery after reset")
	_expect(game.state.earned == before.earned and game.state.earned_fraction == before.earned_fraction and game.state.fraction == 0,
		"Prestige keeps lifetime production, including sub-credit remainder")
	blocked = _block_next(game)
	_expect(not game.buy_plan("income", now) and game.state.unspent == 3 and game.state.global_rank == 0, "Failed plan write retains points")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Allow plan retry")
	now += 2000
	_expect(game.buy_plan("bakery", now) and not game.buy_plan("apartment", now) and not game.buy_plan("bakery", now), "No overspending or duplicate")
	_expect(game.state.claimed == 3 and game.state.unspent == 1 and game.rate() == "4" and game.state.goal == "power", "Points spent do not reduce H")
	now += 2000
	_expect(game.tick(now) and game.state.balance == "12", "Midcycle permanent plan pays 4 plus 8 without retroactive bonus")
	game.state.earned = "1200000000"
	_expect(game.pending() == 1 and game.plan_target("power") == "13230403019", "H3 U1 E1.2B plan deficit")
	_expect(game.reset(now) and game.state.unspent == 2 and game.rate() == "4" and game.state.prestige_unlocked, "Early reset retains building plans and access")


func _centre(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_expect(game.buy("bakery", START), "Start centre test")
	game.state.balance = "100000000000000000000"
	for index in range(29):
		if index == 9:
			_expect(game.centre_price() == "65536000", "Centre price at level nine")
		_expect(game.capacity() == 2 + index * 2 and game.upgrade_centre(START), "Centre level " + str(index))
	_expect(game.centre_full() and game.capacity() == 60 and not game.upgrade_centre(START), "No useless 30th centre level")
	_expect(game.state.earned == "0" and game.state.balance == "75980801987357354750", "Exact 29 centre charges")


func _completion(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_connect_six(game)
	game.state.earned = Idle.Curves.threshold(169)
	_expect(game.reset(START) and game.state.unspent == 169, "Beyond old point limit")
	for cost in [3, 8, 15]:
		_expect(game.plan_cost("income") == cost and game.buy_plan("income", START), "Income plan " + str(cost))
	_expect(game.buy_plan("power", START) and not game.buy_plan("power", START) and game.capacity() == 4, "One capacity plan")
	var bases := {"cinar": 6, "market": 9, "pier": 12, "industry": 18}
	for region in bases:
		_expect(game.plan_cost(region) == bases[region] and game.buy_plan(region, START), "District " + region)
		_expect(game.plan_cost(region) == 4 * bases[region], "Next district cost " + region)
	for row in game.data.buildings:
		_expect(game.plan_cost(row.id) * 3 == bases[row.district] and game.buy_plan(row.id, START), "Plan " + row.id)
	_expect(game.state.unspent == 0 and game.state.claimed == 169 and game.rate() == "64", "Five stacked doublings")
	game.state.balance = "100000000000000000000000"
	for id in game.ids:
		if game.level(id) == 0:
			while game.capacity() < game.used() + game.power(id):
				if not game.upgrade_centre(START):
					_expect(false, "Centre progression stalled")
					return
			_expect(game.buy(id, START), "Connection " + id)
		var load := game.used()
		for milestone in [50, 100, 200]:
			_expect(game.buy(id, START, "milestone") and game.level(id) == milestone and game.used() == load, "Stable power " + id)
	_expect(game.state.centre == 14 and game.used() == 60 and game.centre_full() and not game.upgrade_centre(START), "Stop at sufficient capacity")
	var cash: String = game.state.balance
	game = Idle.new(path, "en", START + 28800000)
	_expect(game.rate() == "16267941301248000" and game.offline_gain == "468516709475942400000", "Full production over eight hours beyond 64-bit")
	_expect(game.state.balance == Money.add(cash, game.offline_gain) and game.pending() > 0, "Full capacity keeps earning money and points")
	var now := START + 28800000
	game.state.earned = Idle.Curves.threshold(217)
	_expect(game.reset(now) and game.state.unspent == 48, "Remaining earnings become spendable")
	_expect(game.plan_cost("income") == 24 and game.buy_plan("income", now), "Fourth global rank")
	_expect(game.plan_cost("cinar") == 24 and game.buy_plan("cinar", now), "Second district rank")
	game = Idle.new(path, "tr", now)
	_expect(game.state.unspent == 0 and game.plan_cost("cinar") == 54 and game.plan_cost("income") == 35, "Repeatable rank costs persisted")
	_expect(game.rate() == "256" and game.plan_multiplier("cinar") == "4" and game.plan_multiplier("market") == "2", "Stacked multipliers retained")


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
	var blocked := "%s.tmp-%d" % [path.path_join("idle-v3/slot-a.save"), OS.get_process_id()]
	_expect(DirAccess.make_dir_recursive_absolute(blocked) == OK, "Interrupt first V3 migration")
	var now := START + 10125
	var game := Idle.new(path, "tr", now)
	_expect(game.save_error != OK and game.state.balance == "9007199254740993" and game.offline_gain == "0", "Migration can retry cleanly")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Allow first V3 commit")
	game = Idle.new(path, "tr", now)
	_expect(game.state.idle_version == 3 and game.state.settings == snapshot.settings and game.state.shop == shop, "Settings and entitlements retained")
	_expect(game.level("bakery") == 6 and game.used() == 6 and game.state.centre == 2 and game.state.prestige_unlocked, "Levels preserved with minimum centre")
	_expect(game.state.balance == "9007199254741742" and game.offline_gain == "749" and game.state.fraction == 250, "Exact V1 integer, 10.125s at 74/s")
	_expect(game.state.earned == "0" and game.state.earned_fraction == 0 and game.pending() == 0, "No migration grant toward prestige")
	var expected := game.state.duplicate(true)
	game = Idle.new(path, "tr", now)
	_expect(game.state == expected and game.offline_gain == "0", "Migration and old production paid once")
	_expect(game.tick(now + 120000) and game.state.earned == "88560", "V3 cycles start after switch")
	game.state.earned = "77827942"
	_expect(game.reset(now + 120000) and game.state.shop == shop and game.state.settings == snapshot.settings, "Reset retains migrated rights and settings")
	_expect(hashes == [FileAccess.get_sha256(a), FileAccess.get_sha256(b)], "Both V1 slots remain byte-identical")


func _v2(path: String) -> void:
	var source := SaveStore.new(path.path_join("idle-v2"), func(_data): return true, Callable())
	var snapshot := Idle.new(path, "en", START).state
	for key in ["cycles", "carry", "earned_carry", "anchor_earned", "anchor_points", "old_plans", "district_rank"]:
		snapshot.erase(key)
	snapshot.idle_version = 2
	snapshot.balance = "9007199254740993"
	snapshot.fraction = 540
	snapshot.earned = "1000000000000000"
	snapshot.earned_fraction = 125
	snapshot.claimed = 20
	snapshot.unspent = 6
	snapshot.prestige_unlocked = true
	snapshot.global_rank = 2
	snapshot.power_rank = 1
	snapshot.building_rank.bakery = 1
	snapshot.districts.cinar.levels.bakery = 1
	snapshot.shop.receipts[COPPER.sha256_text()] = {"sku": COPPER, "present": true, "revoked": false, "market": "ios"}
	snapshot.shop.selected = COPPER
	_expect(source.commit(snapshot) == OK and source.commit(snapshot) == OK, "Seed V2 slots")
	var a := source.slot_path(0)
	var b := source.slot_path(1)
	var hashes := [FileAccess.get_sha256(a), FileAccess.get_sha256(b)]
	var blocked := "%s.tmp-%d" % [path.path_join("idle-v3/slot-a.save"), OS.get_process_id()]
	_expect(DirAccess.make_dir_recursive_absolute(blocked) == OK, "Interrupt V2 migration")
	var now := START + 10050
	var game := Idle.new(path, "tr", now)
	_expect(game.save_error != OK and game.state.balance == snapshot.balance and game.offline_gain == "0", "No award before first migration commit")
	_expect(game.pending() == 8, "No temporary windfall on failed V2 migration")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Retry V2 migration")
	game = Idle.new(path, "tr", now)
	_expect(game.state.idle_version == 3 and game.state.settings == snapshot.settings and game.state.shop == snapshot.shop, "V2 rights and settings")
	_expect(game.rate() == "16" and game.capacity() == 4 and game.state.unspent == 6 and game.state.claimed == 20, "Old plans at original costs")
	_expect(game.offline_gain == "161" and game.state.balance == "9007199254741154" and game.state.fraction == 340, "V2 continuous final payment")
	_expect(game.state.earned == "1000000000000160" and game.state.earned_fraction == 925 and game.state.anchor_earned == game.state.earned, "V2 eligible offline interval")
	_expect(game.state.anchor_points == 28 and game.pending() == 8 and game.cycle_progress("bakery") == 0, "Old pending retained without granting entire new curve")
	var expected := game.state.duplicate(true)
	game = Idle.new(path, "tr", now)
	_expect(game.state == expected and game.offline_gain == "0" and game.pending() == 8, "No double migration")
	_expect(game.reset(now) and game.state.unspent == 14 and game.pending() == 0 and not game.reset(now), "Claim pending once")
	_expect(game.plan_cost("income") == 15 and not game.buy_plan("income", now), "New global III cost applies")
	var next := Idle.Curves.threshold(65)
	_expect(game.next_point_target() == Money.sub(next, game.state.earned) and game.plan_target("income") == game.next_point_target(), "Anchor translates targets")
	game.state.earned = next
	_expect(game.pending() == 1 and game.reset(now) and game.buy_plan("income", now), "One new point under anchored curve")
	game = Idle.new(path, "tr", now)
	_expect(game.state.anchor_earned == expected.earned and game.state.unspent == 0 and game.rate() == "32", "Old and new prices coexist after reopen")
	_expect(hashes == [FileAccess.get_sha256(a), FileAccess.get_sha256(b)], "V2 slots byte-identical")

	# Fully spent V2 catalogue. The old 44-point ceiling should neither
	# award a windfall now nor block further play after migration.
	var complete := path.path_join("complete")
	source = SaveStore.new(complete.path_join("idle-v2"), func(_data): return true, Callable())
	snapshot.global_rank = 3
	snapshot.goal = ""
	snapshot.claimed = 44
	snapshot.unspent = 0
	snapshot.earned = "9999999999900000000"
	for id in game.ids:
		snapshot.building_rank[id] = 1
	snapshot.district_rank = {"cinar": 7}
	_expect(source.commit(snapshot) == OK, "Seed completed V2 with an unknown extra field")
	game = Idle.new(complete, "tr", START)
	_expect(not game.damaged and game.state.anchor_points == 44 and game.pending() == 0 and game.state.unspent == 0, "No old catalogue windfall")
	_expect(game.rate() == "32" and game.plan_cost("income") == 24 and game.plan_rank("cinar") == 0, "V2 ranks retained, district starts at zero")
	game.state.earned = Idle.Curves.threshold(168)
	_expect(game.pending() == 24 and game.reset(START) and game.buy_plan("income", START) and game.rate() == "64", "Formerly capped player can still advance")


func _time(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_expect(game.buy("bakery", START) and game.flush(START + 4000), "Pause flush")
	var later := START + 4000 + 12 * 3600000
	game = Idle.new(path, "en", later)
	var paid := 8 + 2 * 8 * 3600
	_expect(game.offline_seconds == 8 * 3600 and game.offline_gain == str(paid - 8) and game.state.balance == str(paid), "Eight-hour cap")
	game = Idle.new(path, "en", later)
	_expect(game.state.balance == str(paid) and game.offline_gain == "0" and not game.resume(later), "Excess hours and paid interval consumed")
	_expect(game.resume(later + 8000) and game.offline_gain == "16", "New interval only")
	_expect(not game.resume(later - 60000) and game.state.balance == str(paid + 16), "No negative earnings on rollback")
	_expect(game.tick(later - 56000) and game.state.balance == str(paid + 24) and game.flush(later - 56000), "Rollback cannot lock active play")
	game = Idle.new(path, "tr", later + 8000)
	_expect(game.offline_gain == "0" and game.state.balance == str(paid + 24), "Correcting clock cannot repay old interval")
	var future := later + 365 * 86400000
	_expect(game.resume(future) and game.offline_seconds == 28800, "Future date still capped")
	var high_balance := int(game.state.balance)
	game = Idle.new(path, "tr", later + 12000)
	_expect(game.offline_gain == "0" and game.state.balance == str(high_balance), "Large correction gives nothing")
	game = Idle.new(path, "tr", later + 24000)
	_expect(game.offline_gain == "24", "Corrected clock earns on next visit without waiting a year")
	_expect(not game.resume(future) and not game.resume(later + 12000) and not game.resume(later + 24000), "No repeated payouts across clock changes")
	_expect(game.state.balance == str(high_balance + 24), "Corrected and future intervals paid at most once")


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
	_expect(game.tick(now + 4000) and game.offline_gain == "120" and game.state.balance == "128", "Retry original award, then accrue active time")
	_expect(game.flush(now + 4000), "Flush recovered earnings")
	game = Idle.new(path, "tr", now + 4000)
	_expect(game.offline_gain == "0" and game.state.balance == "128", "Recovered award persisted exactly once")


func _storage(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_expect(game.buy("bakery", START) and game.flush(START + 8000), "Saved purchase and earnings")
	var before := game.state.duplicate(true)
	var blocked := _block_next(game)
	_expect(not game.buy("bakery", START + 8000) and game.state == before and game.save_error != OK, "Failed upgrade rolls back cash and level")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Remove empty obstruction in temp profile")
	var other := Idle.new(path, "tr", START + 8000)
	_expect(other.state == before and other.buy("bakery", START + 8000), "Retry from durable wallet")
	_expect(not game.buy("bakery", START + 8000) and game.save_error == ERR_BUSY and game.state == before, "Stale writer rejected")
	var latest := other.store.slot_path(other.store.slot)
	_corrupt(latest)
	game = Idle.new(path, "en", START + 8000)
	_expect(game.store.recovered and game.state == before, "Previous intact slot restores coherent wallet and level")
	var remaining := game.store.slot_path(game.store.slot)
	_corrupt(remaining)
	game = Idle.new(path, "en", START + 8000)
	_expect(game.damaged and not game.buy("bakery", START + 8000) and not game.flush(START + 8000), "Two corrupt slots are protected")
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
