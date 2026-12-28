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
	_cadence(path.path_join("cadence"))
	_prestige(path.path_join("prestige"))
	_centre(path.path_join("centre"))
	_completion(path.path_join("completion"))
	_migration(path.path_join("migration"))
	_v2(path.path_join("v2"))
	_v3(path.path_join("v3"))
	_v31(path.path_join("v31"))
	_monument(path.path_join("monument"))
	_boosts(path.path_join("boosts"))
	_native(path.path_join("native"))
	_time(path.path_join("time"))
	_clock_overlap(path.path_join("overlap"))
	_failed_award(path.path_join("award"))
	_storage(path.path_join("storage"))
	_import(path.path_join("import"))
	for message in failures:
		push_error(message)
	if failures.is_empty():
		print("Idle V3.2 production, native clocks, monuments, historical plan prices, purchased credit, V3.1 transfer, cycle cadence, milestone orders, prestige, mixed plan costs, V1/V2/V3 migration and V4 isolation passed.")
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
	for row in [[1, 2, "10"], [49, 98, "403"], [50, 200, "435"], [99, 396, "18860"], [100, 800, "20369"],
			[199, 1592, "41486194"], [200, 4800, "44805089"], [201, 4860, "45701191"],
			[399, 56865, "2305480868"], [400, 115153, "2351590486"], [1000, 1589961943, "339988910226985"]]:
		_expect(game.revenue("bakery", row[0]) == str(row[1]) and game.upgrade_cost("bakery", row[0], row[0] + 1) == row[2],
			"Exact price and income at " + str(row[0]))
	for row in [[1, 4000, "8"], [50, 3000, "600"], [100, 2000, "1600"], [200, 1000, "4800"]]:
		_expect(game.cycle_ticks("bakery", row[0]) == Idle.TICKS_PER_MS * row[1] and game.cycle_payment("bakery", row[0]) == row[2], "Bakery duration and payment")
	_expect(game.price("bakery", "ten") == "148" and game.price("bakery", "milestone") == "5327", "Sum rounded unit prices")
	_expect(game.target_level("bakery", "max") == 2 and not game.can_buy("bakery", "max"), "Max fallback quotes one")
	_expect(game.upgrade_cost("factory", 1, 200) == "52726156762900793589", "Bulk price beyond int64")
	for row in [[199, "1592", 200, "4800"], [399, "56865", 400, "115153"]]:
		game.state.balance = game.upgrade_cost("bakery", game.level("bakery"), row[0])
		_expect(game.buy("bakery", START, "max") and game.level("bakery") == row[0] and game.rate() == row[1], "Reach " + str(row[0]))
		_expect(game.target_level("bakery", "milestone") == row[2] and game.price("bakery") == game.price("bakery", "milestone"), "Real next milestone")
		game.state.balance = game.price("bakery")
		_expect(game.buy("bakery", START, "milestone") and game.level("bakery") == row[2] and game.rate() == row[3], "Buy milestone " + str(row[2]))
		_expect(game.stage("bakery") == 4 and game.state.balance == "0" and game.state.earned == "0", "No milestone award or new physical stage")
	game.state.balance = game.upgrade_cost("bakery", 400, 1000)
	_expect(game.buy("bakery", START, "max") and game.level("bakery") == 1000 and game.state.balance == "0", "Maximum crosses 600, 800 and 1000")
	game = Idle.new(path, "en", START + 1000)
	_expect(game.rate() == "1589961943" and game.offline_gain == game.rate() and game.target_level("bakery", "milestone") == 1200, "Bulk thresholds applied once across reload")


func _precision(path: String) -> void:
	var fine := Idle.new(path.path_join("fine"), "tr", START)
	var coarse := Idle.new(path.path_join("coarse"), "tr", START)
	fine.state.ads.profile_id = coarse.state.ads.profile_id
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
	_expect(mid.tick(START + 3750) and mid.state.balance == "444" and mid.state.fraction == 0 and mid.state.earned_fraction == 0, "294 plus 150")
	_expect(mid.flush(START + 3750), "Flush mixed result")
	mid = Idle.new(fixture, "tr", START + 3750)
	_expect(mid.state.earned == "444" and mid.offline_gain == "0", "Mixed credit persists once")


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


func _cadence(path: String) -> void:
	for q in ["1", "2", "3"]:
		var temp := path.path_join(q)
		var game := Idle.new(temp, "tr", START)
		_connect_six(game)
		game.state.earned = Idle.Curves.threshold(q)
		_expect(game.prestige_multiplier() == "1" and game.reset(START), "No minimum three-point reset or premature power")
		if q == "1":
			_expect(game.prestige_multiplier() == "4" and game.cycle_ms("bakery") == 2000 and game.tick(START + 2000) and game.state.balance == "16", "H1 exact")
		elif q == "2":
			_expect(game.rate() == "14" and game.cycle_ticks("bakery") == 16000 and not game.tick(START + 1333), "H2 no rounded-down period")
			_expect(game.tick(START + 1334) and game.state.balance == "18" and game.state.fraction == 666 and game.state.carry == 2880000, "H2 first payment 18 and two thirds")
			_expect(game.state.cycles.bakery == {"phase": 180, "bank": "40320000"} and game.flush(START + 1334), "H2 preserves the next two thirds of a millisecond")
			game = Idle.new(temp, "tr", START + 4000)
			_expect(game.state.balance == "56" and game.state.fraction == 0 and game.state.carry == 0 and game.state.cycles.bakery.phase == 0, "H2 exactly three cycles in four seconds")
		else:
			_expect(game.buy_plan("bakery", START) and game.cycle_payment("bakery") == "40" and game.cycle_ms("bakery") == 1000, "H3 bakery cycle")
			_expect(not game.tick(START + 999) and game.tick(START + 1000) and game.state.balance == "40" and game.can_buy("bakery"), "First H3 payout at 1s")


func _prestige(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_expect(game.plan_target("income") == Idle.Curves.threshold("12") and not game.buy_plan("income", START), "Catalogue visible but no unearned purchase")
	_connect_six(game)
	var now := START
	game.state.earned = "462341326"
	_expect(game.pending() == "3" and game.pick_plan("power", now), "Three pending points")
	var before := game.state.duplicate(true)
	var blocked := _block_next(game)
	_expect(not game.reset(now) and game.save_error != OK and game.state == before, "Failed reset cannot claim, erase or mint")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Allow retry")
	game = Idle.new(path, "tr", now)
	_expect(game.state == before and game.reset(now), "Reset retries from durable snapshot")
	_expect(game.state.claimed == "3" and game.state.unspent == "3" and game.pending() == "0" and not game.reset(now), "No double award")
	_expect(game.state.balance == "0" and game.state.centre == 0 and game.used() == 1 and game.rate() == "20", "Free active bakery after reset")
	_expect(game.state.earned == before.earned and game.state.earned_fraction == before.earned_fraction and game.state.fraction == 0,
		"Prestige keeps lifetime production, including sub-credit remainder")
	for district in game.state.district_rank:
		_expect(not game.buy_plan(district, now), "Three points cannot buy " + district)
	blocked = _block_next(game)
	_expect(not game.buy_plan("bakery", now) and game.state.unspent == "3" and game.state.building_rank.bakery == 0, "Failed plan write retains points")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Allow plan retry")
	now += 500
	_expect(game.buy_plan("bakery", now) and not game.buy_plan("apartment", now) and not game.buy_plan("bakery", now), "No overspending or duplicate")
	_expect(game.state.claimed == "3" and game.state.unspent == "1" and game.prestige_multiplier() == "10" and game.rate() == "40" and game.state.goal == "power", "Points spent do not reduce H")
	now += 500
	_expect(game.tick(now) and game.state.balance == "30", "Midcycle plan pays 10 plus 20 without retroactive bonus")
	game.state.earned = "1200000000"
	_expect(game.pending() == "1" and game.plan_target("power") == Money.sub(Idle.Curves.threshold("36"), game.state.earned), "H3 U1 E1.2B plan deficit")
	_expect(game.reset(now) and game.state.unspent == "2" and game.rate() == "52" and game.state.prestige_unlocked, "Early reset retains building plans and access")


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
	var prices := [2,3,4,6,8,11,16,22,30,42,58,81,114,159,223,312,436,610,854,1196,1674,2343,3280,4592]
	var bases := {"cinar": 43, "market": 312, "pier": 2318, "industry": 17424}
	for index in prices.size():
		_expect(game.plan_cost(game.ids[index]) == str(prices[index]) and (not index or prices[index] > prices[index - 1]), "Increasing personal price " + str(index))
	for region in bases:
		_expect(game.plan_cost(region) == str(bases[region]), "District " + region)
	game.state.earned = Idle.Curves.threshold("56304")
	_expect(game.reset(START) and game.state.unspent == "56304", "Full first layer budget")
	_expect(game.buy_plan("factory", START) and game.buy_plan("industry", START) and not game.unlocked("factory"), "Unconnected advanced plans before any other purchase")
	_expect(game.plan_cost("factory") == "0" and game.plan_cost("industry") == "34848" and game.plan_cost("income") == "12", "Independent prices")
	_expect(game.plan_cost("power") == "34" and game.buy_plan("power", START) and not game.buy_plan("power", START) and game.capacity() == 4, "One capacity plan")
	_expect(game.buy_plan("income", START) and game.plan_cost("income") == "90", "First general rank")
	for region in ["cinar", "market", "pier"]:
		_expect(game.buy_plan(region, START) and game.plan_cost(region) == str(2 * bases[region]), "District repeat price " + region)
	for id in game.ids:
		if id != "factory":
			_expect(game.buy_plan(id, START), "Personal plan " + id)
	_expect(game.state.unspent == "20085" and game.state.claimed == "56304" and game.rate() == "2702608", "Savings from the 12-point first rank, three doublings and automatic income")
	# One prepared city connects the final business whose plan was bought
	# before any of its prerequisites. No cash grant qualifies for points.
	game.state.balance = "100000000000000000000000"
	for id in game.ids:
		if game.level(id) == 0:
			while game.capacity() < game.used() + game.power(id):
				if not game.upgrade_centre(START):
					_expect(false, "Centre progression stalled")
					return
			_expect(game.buy(id, START), "Connection " + id)
	_expect(game.used() == 60 and game.centre_full() and game.income("factory") == Money.mul("2702608", 94143178827), "Factory plan applies at first connection")
	game = Idle.new(path, "en", START)
	_expect(game.state.earned == Idle.Curves.threshold("56304") and game.pending() == "0", "No prestige from fixture money")
	game.state.earned = Idle.Curves.threshold("96584")
	_expect(game.reset(START) and game.state.unspent == "60365", "New claims spendable")
	_expect(game.buy_plan("income", START) and game.buy_plan("cinar", START), "Second broad ranks")
	game = Idle.new(path, "tr", START)
	_expect(game.state.unspent == "60189" and game.plan_cost("cinar") == "172" and game.plan_cost("income") == "700", "Rank costs persisted")
	_expect(game.plan_multiplier("cinar") == "4" and game.plan_multiplier("market") == "2" and game.rate() == "18544192", "Stacked multipliers retained")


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
	var blocked := "%s.tmp-%d" % [path.path_join(Idle.DIRECTORY + "/slot-a.save"), OS.get_process_id()]
	_expect(DirAccess.make_dir_recursive_absolute(blocked) == OK, "Interrupt V1 migration")
	var now := START + 10125
	var game := Idle.new(path, "tr", now)
	_expect(game.save_error != OK and game.state.balance == "9007199254740993" and game.offline_gain == "0", "Migration can retry cleanly")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Allow first V3.1 commit")
	game = Idle.new(path, "tr", now)
	_expect(game.state.idle_version == Idle.VERSION and game.state.settings == snapshot.settings and game.state.shop == shop, "Settings and entitlements retained")
	_expect(game.level("bakery") == 6 and game.used() == 6 and game.state.centre == 2 and game.state.prestige_unlocked, "Levels preserved with minimum centre")
	_expect(game.state.balance == "9007199254741742" and game.offline_gain == "749" and game.state.fraction == 250, "Exact V1 integer, 10.125s at 74/s")
	_expect(game.state.earned == "0" and game.state.earned_fraction == 0 and game.pending() == "0", "No migration grant toward prestige")
	var expected := game.state.duplicate(true)
	game = Idle.new(path, "tr", now)
	_expect(game.state == expected and game.offline_gain == "0", "Migration and old production paid once")
	_expect(game.tick(now + 120000) and game.state.earned == "88560", "V3 cycles start after switch")
	game.state.earned = "79535641"
	_expect(game.reset(now + 120000) and game.state.shop == shop and game.state.settings == snapshot.settings, "Reset retains migrated rights and settings")
	_expect(hashes == [FileAccess.get_sha256(a), FileAccess.get_sha256(b)], "Both V1 slots remain byte-identical")


func _v2(path: String) -> void:
	var source := SaveStore.new(path.path_join("idle-v2"), func(_data): return true, Callable())
	var snapshot := Idle.new(path, "en", START).state
	for key in ["cycles", "carry", "earned_carry", "anchor_earned", "anchor_points", "old_plans", "district_rank", "v3_plans", "prior_anchor"]:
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
	var blocked := "%s.tmp-%d" % [path.path_join(Idle.DIRECTORY + "/slot-a.save"), OS.get_process_id()]
	_expect(DirAccess.make_dir_recursive_absolute(blocked) == OK, "Interrupt V2 migration")
	var now := START + 10050
	var game := Idle.new(path, "tr", now)
	_expect(game.save_error != OK and game.state.balance == snapshot.balance and game.offline_gain == "0", "No award before first migration commit")
	_expect(game.pending() == "8", "No temporary windfall on failed V2 migration")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Retry V2 migration")
	game = Idle.new(path, "tr", now)
	_expect(game.state.idle_version == Idle.VERSION and game.state.settings == snapshot.settings and game.state.shop == snapshot.shop, "V2 rights and settings")
	_expect(game.rate() == "976" and game.capacity() == 4 and game.state.unspent == "6" and game.state.claimed == "20", "Old plans at original costs")
	_expect(game.offline_gain == "161" and game.state.balance == "9007199254741154" and game.state.fraction == 340, "V2 continuous final payment")
	_expect(game.state.earned == "1000000000000160" and game.state.earned_fraction == 925 and game.state.anchor_earned == game.state.earned, "V2 eligible offline interval")
	_expect(game.state.anchor_points == "28" and game.pending() == "8" and game.cycle_progress("bakery") == 0, "Old pending retained without granting entire new curve")
	var expected := game.state.duplicate(true)
	game = Idle.new(path, "tr", now)
	_expect(game.state == expected and game.offline_gain == "0" and game.pending() == "8", "No double migration")
	_expect(game.reset(now) and game.state.unspent == "14" and game.pending() == "0" and not game.reset(now), "Claim pending once")
	_expect(game.plan_cost("income") == "700" and not game.buy_plan("income", now), "New global III cost applies")
	var next := Idle.Curves.threshold(Money.add(game.points(game.state.earned), "1"))
	_expect(game.next_point_target() == Money.sub(next, game.state.earned), "Anchor translates targets")
	game.state.earned = next
	_expect(game.pending() == "1" and game.reset(now) and game.buy_plan("tram", now), "One new point under anchored curve")
	game = Idle.new(path, "tr", now)
	_expect(game.state.anchor_earned == expected.earned and game.state.unspent == "4" and game.rate() == "1408", "Old and new prices coexist after reopen")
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
	_expect(not game.damaged and game.state.anchor_points == "44" and game.pending() == "0" and game.state.unspent == "0", "No old catalogue windfall")
	_expect(game.rate() == "4256" and game.plan_cost("income") == "5000" and game.plan_rank("cinar") == 0, "V2 ranks retained, district starts at zero")
	game.state.earned = Idle.Curves.threshold(Money.add(game.points(game.state.earned), "43"))
	_expect(game.pending() == "43" and game.reset(START) and game.buy_plan("cinar", START) and game.rate() == "16768", "Formerly capped player can still advance")


func _previous_active(path: String) -> Dictionary:
	var snapshot := Idle.new(path, "en", START).state
	snapshot.erase("prior_anchor")
	snapshot.erase("v3_plans")
	snapshot.idle_version = 3
	snapshot.anchor_points = 0
	snapshot.claimed = 0
	snapshot.unspent = 0
	snapshot.districts.cinar.levels.bakery = 50
	snapshot.balance = "200"
	snapshot.earned = "77827742"
	return snapshot


func _v3(path: String) -> void:
	var active := path.path_join("active")
	var source := SaveStore.new(active.path_join("idle-v3"), func(_data): return true, Callable())
	var snapshot := _previous_active(active)
	_expect(source.commit(snapshot) == OK, "Seed active V3 slot")
	var original := FileAccess.get_sha256(source.slot_path(0))
	var now := START + 3750
	var game := Idle.new(active, "tr", now)
	_expect(game.offline_gain == "450" and game.state.balance == "650" and game.state.earned == "77828192", "Old 150/s for 3s, partial 750ms banked")
	_expect(game.pending() == "1" and game.points(game.state.earned) == "0" and game.prestige_multiplier() == "1", "Outgoing period crosses old 1-point boundary before anchoring")
	_expect(game.state.cycles.bakery == {"phase": 90000, "bank": "486000000000"} and game.rate() == "200", "Old quarter cycle survives new milestones")
	game = Idle.new(active, "tr", now + 2250)
	_expect(game.offline_gain == "562" and game.state.fraction == 500 and game.state.earned_fraction == 500, "Old bank 112.5 + new production 450")
	_expect(game.state.anchor_earned == "77828192" and game.pending() == "1", "Old entitlement anchored only once")
	_expect(FileAccess.get_sha256(source.slot_path(0)) == original, "V3 active slot unchanged")

	# Mixed historical prices: power, global I and bakery from V2 (9),
	# global II and Çınar I from V3 (14). No repricing at V3.1 transition.
	var planned := path.path_join("plans")
	source = SaveStore.new(planned.path_join("idle-v3"), func(_data): return true, Callable())
	snapshot = _previous_active(planned)
	snapshot.earned = "100000000000000000000"
	snapshot.anchor_earned = "10000000000000"
	snapshot.anchor_points = 20
	snapshot.claimed = 44
	snapshot.unspent = 21
	snapshot.prestige_unlocked = true
	snapshot.global_rank = 2
	snapshot.power_rank = 1
	snapshot.building_rank.bakery = 1
	snapshot.district_rank.cinar = 1
	snapshot.old_plans = {"income": 1, "power": 1, "bakery": 1}
	snapshot.cycles.bakery = {"phase": 180000, "bank": "1296000000000"}
	snapshot.carry = 12000
	snapshot.earned_carry = 666
	snapshot.settings.large_text = true
	snapshot.settings.reduced_motion = true
	snapshot.legacy_imported = true
	snapshot.shop.receipts[COPPER.sha256_text()] = {"sku": COPPER, "present": true, "revoked": false, "market": "ios"}
	snapshot.shop.selected = COPPER
	_expect(source.commit(snapshot) == OK and source.commit(snapshot) == OK, "Seed V3 with plans and theme")
	var hashes := [FileAccess.get_sha256(source.slot_path(0)), FileAccess.get_sha256(source.slot_path(1))]
	var blocked := "%s.tmp-%d" % [planned.path_join(Idle.DIRECTORY + "/slot-a.save"), OS.get_process_id()]
	_expect(DirAccess.make_dir_recursive_absolute(blocked) == OK, "Interrupt V3 migration")
	now = START + 3000
	game = Idle.new(planned, "tr", now)
	_expect(not game.damaged and game.save_error != OK and game.offline_gain == "0", "V3 failed write withholds award")
	_expect(game.pending() == "109" and not game.reset(now) and game.state.balance == "200", "No windfall, no phantom reset while old source is authoritative")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Allow retry of V3 migration")
	game = Idle.new(planned, "tr", now)
	_expect(not game.damaged and game.offline_gain == "7200" and game.state.balance == "7400", "Old 2400/s offline without applying M")
	_expect(game.state.cycles.bakery == {"phase": 180000, "bank": "15552000000000"} and game.state.carry == 144000 and game.state.earned_carry == 7992, "Half-cycle bank 3600, old carries retained")
	_expect(game.state.anchor_earned == "100000000000000007200" and game.state.anchor_points == "153" and game.pending() == "109", "Nested V2 and V3 anchors preserved")
	_expect(game.state.claimed == "44" and game.state.unspent == "21" and game.rate() == "425600" and game.capacity() == 4, "Existing plans, old costs, M=133")
	_expect(game.state.shop == snapshot.shop and game.state.settings == snapshot.settings and game.state.legacy_imported, "Receipt, theme, accessibility and import flag")
	_expect(game.plan_cost("income") == "700" and game.plan_cost("cinar") == "86" and game.plan_cost("bakery") == "0", "Next broad ranks and personal ownership")
	var saved := game.state.duplicate(true)
	game = Idle.new(planned, "en", now)
	_expect(game.state == saved and game.offline_gain == "0", "No replay or second anchoring on reload")
	_expect(not game.tick(now + 499) and game.tick(now + 500) and game.state.balance == "223800", "Mixed cycle pays 3600 + 212800 only")
	_expect(game.flush(now + 500), "Commit mixed cycle")
	game = Idle.new(planned, "tr", now + 500)
	_expect(game.offline_gain == "0" and game.state.balance == "223800" and game.state.cycles.bakery.phase == 0, "Mixed payment persisted exactly once")
	_expect(game.reset(now + 500) and not game.reset(now + 500) and game.state.unspent == "130" and game.state.claimed == "153", "Old pending award issued exactly once")
	_expect(game.buy_plan("cinar", now + 500) and game.state.unspent == "44" and game.rate() == "29440", "New Çınar II price applies only to new purchase")
	game = Idle.new(planned, "en", now + 500)
	_expect(game.state.shop == snapshot.shop and game.state.settings == snapshot.settings and game.plan_cost("cinar") == "172", "Mixed plan ledger and entitlements persist after reset")
	_expect(hashes == [FileAccess.get_sha256(source.slot_path(0)), FileAccess.get_sha256(source.slot_path(1))], "Both V3 planned slots byte-identical")


func _seed_v31(path: String, advanced: bool) -> Dictionary:
	var game := Idle.new(path, "tr", START)
	var old := game.state
	for key in ["monuments", "paid", "ads", "v31_global_rank"]:
		old.erase(key)
	old.idle_version = 31
	old.districts.cinar.levels.bakery = 50
	old.cycles.bakery = {"phase": 180000, "bank": "324000000000"}
	old.carry = 123
	old.earned_carry = 17
	old.balance = "8192"
	old.fraction = 750
	old.earned = "462341326"
	old.earned_fraction = 510
	if not advanced:
		return old
	# V2 → V3 → V3.1. Old total spent = 23 + 20097*(64-4) + 43*(8-2).
	old.anchor_earned = "100000000000000007200"
	old.anchor_points = "153"
	old.prior_anchor = "10000000000000"
	old.earned = Idle.Curves.threshold(Money.add("1299856", game.points(old.anchor_earned)))
	old.claimed = "1300000"
	old.unspent = "93899"
	old.prestige_unlocked = true
	old.old_plans = {"income": 1, "power": 1, "bakery": 1}
	old.v3_plans = {"income": 2, "cinar": 1, "power": 1, "bakery": 1}
	old.power_rank = 1
	old.global_rank = 6
	old.district_rank.cinar = 3
	old.building_rank.bakery = 1
	old.centre = 1
	for id in old.districts.cinar.levels:
		old.districts.cinar.levels[id] = 200
	old.settings.large_text = true
	old.settings.reduced_motion = true
	old.shop.receipts[COPPER.sha256_text()] = {"sku": COPPER, "present": true, "revoked": false, "market": "ios"}
	old.shop.selected = COPPER
	return old


func _v31(path: String) -> void:
	for advanced in [false, true]:
		var profile := path.path_join("advanced" if advanced else "normal")
		var source := SaveStore.new(profile.path_join("idle-v3-1"), func(_data): return true, Callable())
		var old := _seed_v31(profile, advanced)
		_expect(source.commit(old) == OK and source.commit(old) == OK, "Isolated V3.1 source")
		var hashes := [FileAccess.get_sha256(source.slot_path(0)), FileAccess.get_sha256(source.slot_path(1))]
		var blocked := "%s.tmp-%d" % [profile.path_join(Idle.DIRECTORY + "/slot-a.save"), OS.get_process_id()]
		_expect(DirAccess.make_dir_recursive_absolute(blocked) == OK, "Interrupt V3.1 migration")
		var game := Idle.new(profile, "en", START)
		_expect(not game.damaged and game.save_error != OK and not game.buy_plan("income", START), "No mutation until migration is durable")
		_expect(DirAccess.remove_absolute(blocked) == OK, "Retry V3.1 migration")
		game = Idle.new(profile, "en", START)
		_expect(not game.damaged and game.state.idle_version == 32 and game.offline_gain == "0", "V3.1 loaded")
		for key in old:
			if key not in ["cycles", "carry", "earned_carry", "idle_version"]:
				_expect(game.state[key] == old[key], "V3.1 unchanged " + key)
		_expect(game.state.carry == old.carry * 4 and game.state.earned_carry == old.earned_carry * 4 and game.cycle_progress("bakery") == 0.5, "Phase and exact subcredits")
		_expect(game.state.cycles.bakery.bank == Money.mul(old.cycles.bakery.bank, 4), "V3.1 partial bank is rescaled only")
		_expect(game.state.ads.tutorial and game.state.paid == "0", "Tutorial latch, no invented credit")
		if advanced:
			_expect(game.pending() == "9" and game.plan_multiplier("income") == "64" and game.plan_cost("income") == "40000", "r6 effect and new price")
			_expect(game.state.monuments.cinar == 1 and game.plan_multiplier("cinar") == "8", "District eligibility is distinct from income plans")
			_expect(game.buy_plan("income", START) and game.state.unspent == "53899" and game.pending() == "9", "Spend just the new rank price")
			game = Idle.new(profile, "tr", START)
			_expect(game.plan_cost("income") == "80000" and game.plan_multiplier("income") == "128" and game.state.anchor_earned == old.anchor_earned, "No second price migration")
			_expect(game.reset(START) and game.state.monuments.cinar == 1 and game.used() == 1, "Unbuilt foundation survives reset")
		else:
			_expect(game.pending() == "3" and game.plan_cost("income") == "12", "Normal V3.1 pending and new price")
			_expect(game.tick(START + 1500) and game.state.balance == "8792" and game.state.carry == 492, "Pending 300 plus new 300 exactly once")
		_expect(hashes == [FileAccess.get_sha256(source.slot_path(0)), FileAccess.get_sha256(source.slot_path(1))], "Both V3.1 slots untouched")


func _monument(path: String) -> void:
	var game := Idle.new(path, "tr", START)
	_connect_six(game)
	game.state.centre = 4
	var other: String = game.ids[6]
	game.state.districts.market.levels[other] = 1
	for id in game.ids.slice(0, 6):
		game.state.districts.cinar.levels[id] = 199 if id == "tram" else 200
	game.state.earned = Idle.Curves.threshold("23")
	var cost := game.monument_cost("cinar")
	game.state.balance = Money.sub(Money.add(cost, game.price("tram")), "1")
	_expect(not game.build_monument("cinar", START) and game.buy("tram", START), "Last 199→200")
	_expect(game.state.monuments.cinar == 1 and not game.build_monument("cinar", START), "A foundation does not grant a free tower")
	var now := START + 1500
	game.tick(now)
	var before := game.state.duplicate(true)
	var rates := {}
	for id in game.ids:
		rates[id] = game.income(id)
	var blocked := _block_next(game)
	_expect(not game.build_monument("cinar", now) and game.state == before, "Interrupted build is atomic")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Allow tower retry")
	var used := game.used()
	_expect(game.build_monument("cinar", now) and not game.build_monument("cinar", now) and game.state.monuments.cinar == 2, "One purchase only")
	_expect(game.state.balance == Money.sub(before.balance, cost) and game.state.earned == before.earned and game.used() == used and game.state.cycles == before.cycles, "No extra power, phase, points or production")
	for id in game.ids:
		_expect(game.income(id) == (Money.mul(rates[id], 2) if id in game.ids.slice(0, 6) else rates[id]), "Local speed only " + id)
	game.state.ads.income_ms = 299000
	game.state.ads.production_ms = 230000
	game.state.ads.last_cash_ms = 1000
	game.state.ads.next_ms = 158000
	var offer := game._new_id()
	game.state.ads.pending[offer] = {"profile_id": game.state.ads.profile_id, "placement": "cash", "amount": "8", "period": "", "offer_id": offer, "duration_ms": 0}
	var ads: Dictionary = game.state.ads.duplicate(true)
	_expect(game.reset(now) and game.state.unspent == "23" and game.buy_plan("income", now), "23 funds first 12 without personal plans")
	_expect(game.state.unspent == "11" and game.plan_cost("income") == "90" and game.state.ads == ads, "Next rank and untouched timers")
	game = Idle.new(path, "tr", now)
	_expect(game.used() == 1 and game.state.balance == "0" and game.state.centre == 0 and game.state.monuments.cinar == 2, "Tower persists after decommission")
	_expect(game.state.ads == ads and game.permanent_rate() == "560" and game.income("tram") == "0" and game.rate() == "2240", "Free bakery alone uses tower, plans and both boosts")


func _forty(path: String) -> Idle:
	var game := Idle.new(path, "tr", START)
	_connect_six(game)
	game.state.earned = Idle.Curves.threshold("3")
	_expect(game.reset(START) and game.buy_plan("bakery", START) and game.rate() == "40", "Normal bakery 40/s")
	return game


func _boosts(path: String) -> void:
	for row in [[0, 0, 0, 1000, "40", "40"], [1, 0, 0, 1000, "80", "80"], [0, 1, 0, 500, "40", "80"],
			[1, 1, 0, 500, "80", "160"], [1, 1, 2, 250, "80", "320"]]:
		var game := _forty(path.path_join(row[5] + "-" + row[4]))
		game.state.monuments.cinar = row[2]
		game.state.ads.income_ms = row[0] * 300000
		game.state.ads.production_ms = row[1] * 300000
		_expect(game.rate() == row[5] and game.cycle_ms("bakery") == row[3] and game.cycle_payment("bakery") == row[4], "Steady rate table " + str(row))
		_expect(not game.tick(START + row[3] - 1) and game.tick(START + row[3]) and game.state.balance == row[4], "Cycle boundary " + str(row))
		game.tick(START + 1000)
		_expect(game.state.balance == row[5], "One second earned " + str(row))
	var mixed := _forty(path.path_join("mixed"))
	mixed.tick(START + 250)
	mixed.state.ads.income_ms = 125
	mixed.state.ads.production_ms = 250
	_expect(not mixed.tick(START + 749) and mixed.tick(START + 750) and mixed.state.balance == "50", "Mixed cycle 10 + 20 + 10 + 10")
	var fine := _forty(path.path_join("fine"))
	var coarse := _forty(path.path_join("coarse"))
	fine.state.ads.profile_id = coarse.state.ads.profile_id
	for g in [fine, coarse]:
		g.state.districts.cinar.levels.apartment = 50
		g.state.monuments.cinar = 2
		g.tick(START + 83)
		g.state.ads.income_ms = 1771
		g.state.ads.production_ms = 2345
	for ms in range(84, 4051):
		fine.tick(START + ms)
	coarse.tick(START + 4050)
	_expect(fine.state == coarse.state, "Twelfth-millisecond cycles keep exact fractions across two expiries")


func _native(path: String) -> void:
	var game := _forty(path)
	game.state.balance = "9"
	_expect(game.cash_quote() == "0", "Skip zero quote")
	game.state.balance = "199"
	_expect(game.cash_quote() == "19", "Floor tenth")
	game.state.balance = "10000000000000000000000000"
	game.state.ads.income_ms = 300000
	game.state.ads.production_ms = 300000
	_expect(game.cash_quote() == "7200", "Quote capped at 180 seconds of permanent rate")
	game.state.balance = "0"
	_expect(game.native_open(START + 1000) and not game.native_open(START + 1000) and game.state.balance == "160", "Active first second and single fullscreen flow")
	_expect(game.flush(START + 3000) and not game.resume(START + 5000) and game.offline_gain == "0", "Native background transition never offers offline ad")
	_expect(game.native_close(START + 6000) and game.state.ads.offline.is_empty() and game.state.balance == "360", "Five overlay seconds once at 40/s")
	_expect(game.state.ads.active_ms == 1000 and game.state.ads.production_ms == 299000, "Overlay freezes temporary clock")
	game = Idle.new(path, "tr", START + 10000)
	_expect(game.offline_gain == "160" and game.state.balance == "520" and game.state.ads.income_ms == 299000 and game.state.ads.active_ms == 1000, "Offline without consuming or applying boosts")
	var period: Dictionary = game.state.ads.offline.duplicate()
	_expect(period.amount == "160" and not period.claimed and not period.dismissed, "One durable offline period")
	game = Idle.new(path, "tr", START + 10000)
	_expect(game.offline_gain == "0" and game.state.ads.offline == period and game.tick(START + 11000) and game.state.balance == "680", "No offline replay, boost resumes")
	_expect(game.resume(START + 12000) and game.state.ads.offline.id != period.id and game.state.ads.offline.amount == "40", "Next interval has a distinct ID")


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
	_expect(game.state.settings == snapshot.profile.settings and game.state.balance == "258" and game.state.paid == "250" and game.level("bakery") == 1, "Only undelivered verified credit moves to the idle wallet")
	_expect(game.state.shop.selected == COPPER and Ledger.owns(game.state.shop, COPPER), "Active theme retained")
	_expect(game.state.shop.receipts == snapshot.shop.receipts and game.state.shop.intents == snapshot.shop.intents and game.state.shop.owed.is_empty(), "Receipts and pending intents migrate without replay")
	_expect(game.buy("bakery", START + 4000) and game.state.balance == "248" and game.state.paid == "248", "Spend 8 earned before 2 purchased")
	_expect(not game.set_option("theme", NIGHT, START + 4000) and not game.set_option("theme", CASH, START + 4000), "No revoked or consumable entitlement")
	_expect(game.set_option("theme", "", START + 4000) and game.set_option("theme", COPPER, START + 4000), "Owned theme selection")
	game = Idle.new(path, "tr", START + 4000)
	_expect(not game.has_legacy() and not game.import_legacy(START + 4000) and game.state.shop.selected == COPPER, "Import retained exactly once")
	game.state.earned = Idle.Curves.threshold("3")
	game.state.prestige_unlocked = true
	game.state.claimed = "1"
	game.state.unspent = "1"
	_expect(game.reset(START + 4000) and game.state.balance == "248" and game.state.paid == "248", "Unused purchased credit survives reset")
	_expect(hashes == [FileAccess.get_sha256(a), FileAccess.get_sha256(b)] and Campaign.new(path, "tr").game.state == snapshot, "Both V4 slots byte-identical")
