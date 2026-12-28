extends SceneTree
## Session + actual investment recommendations. Virtual time, isolated saves.
## Each executed transaction costs one second in addition to production waits.
## Optional -- --checkpoint saves isolated profiles for Windows input checks.

const Session = preload("res://sim/idle_session.gd")
const Goal = preload("res://ui/idle_goal.gd")
const Money = preload("res://sim/idle_money.gd")
const Curves = preload("res://sim/idle_curves.gd")
const START := 1800000000000
const DECISION_MS := 1000
var game: Session
var now: int
var lap: int
var actions: int
var failures := PackedStringArray()


func _initialize() -> void:
	var temp := DirAccess.create_temp("idle-v32-pacing-")
	if not temp:
		quit(1)
		return
	var path := temp.get_current_dir()
	if "--prior-route" in OS.get_cmdline_user_args():
		_previous_checkpoint(path.path_join("previous"))
	else:
		if "--city-only" not in OS.get_cmdline_user_args():
			_route(path.path_join("clean"))
		_city(path.path_join("city"))
	for failure in failures:
		push_error(failure)
	quit(0 if failures.is_empty() else 1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _advance(milliseconds: int) -> void:
	now += milliseconds
	game.tick(now)


func _act() -> void:
	_advance(DECISION_MS)
	actions += 1


func _measure(label: String) -> int:
	var elapsed := now - lap
	print("%s: production wait %d ms + %d actions = %d ms. Income %s/s, cash %s, earned %s, pending %s" % [
		label, elapsed - actions * DECISION_MS, actions, elapsed, game.rate(), game.state.balance, game.state.earned, game.pending()])
	return elapsed


func _next_payout_ms() -> int:
	# Jump to the first integer millisecond that can release any payment.
	# Session, not the scheduler, calculates the amount and checks the wallet.
	var wait := 0
	for id in game.ids:
		if game.level(id) == 0:
			break
		var remaining: int = Session.PHASE_UNITS - game.state.cycles[id].phase
		@warning_ignore("integer_division")
		var ms := (remaining * game.cycle_ticks(id) + Session.SUBUNITS - 1) / Session.SUBUNITS
		wait = ms if wait == 0 else mini(ms, wait)
	return wait


func _invest_until(done: Callable) -> bool:
	while not done.call():
		var goal := Goal.recommend(game)
		var id: String = goal.id
		var price := game.centre_price() if id == "centre" else game.price(id, goal.mode)
		while Money.cmp(price, game.state.balance) > 0:
			var wait := _next_payout_ms()
			if wait <= 0 or now - START > 3600000:
				failures.append("Investment stalled at " + id)
				return false
			_advance(wait)
			if done.call():
				return true
		_act()
		var ok := game.upgrade_centre(now) if id == "centre" else game.buy(id, now, goal.mode)
		if not ok:
			failures.append("Could not invest in " + id)
			return false
	return true


func _three() -> bool:
	return game.state.prestige_unlocked and Money.cmp(game.pending(), "3") >= 0


func _wallet(label: String) -> Array:
	var options := []
	for key in game.ids + game.state.district_rank.keys() + ["power", "income"]:
		var cost := game.plan_cost(key)
		if cost != "0" and Money.cmp(cost, game.state.unspent) <= 0:
			options.append(key)
	print(label, " H=", game.state.claimed, " unspent=", game.state.unspent, " available separately=", options)
	return options


func _checkpoint(label: String) -> void:
	if not "--checkpoint" in OS.get_cmdline_user_args():
		return
	var path := ProjectSettings.globalize_path("res://.local/v32/sim/").path_join(label).path_join(Session.DIRECTORY)
	if DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path) != OK:
		failures.append("Checkpoint needs an unused directory")
		return
	_expect(game.flush(now), "Checkpoint flush")
	for slot in 2:
		var source := game.store.slot_path(slot)
		if FileAccess.file_exists(source):
			_expect(DirAccess.copy_absolute(source, path.path_join(source.get_file())) == OK, "Checkpoint copy")
	print("Checkpoint ", path, " at ", now, " bakery L", game.level("bakery"), " ten cost ", game.price("bakery", "ten"))


func _route(path: String) -> void:
	now = START
	lap = START
	actions = 0
	game = Session.new(path, "tr", now)
	print("Fresh wallet, one second per recommended investment, reset or plan purchase")
	if not _invest_until(_three):
		return
	_measure("First three points")
	_checkpoint("first-reset")
	_rebuild(false)


func _previous_checkpoint(path: String) -> void:
	# Read an isolated copy of the V3.1 pacing run, never a player profile.
	var source := ProjectSettings.globalize_path("res://.local/v31/first-reset/idle-v3-1")
	var destination := path.path_join("idle-v3-1")
	if not DirAccess.dir_exists_absolute(source) or DirAccess.make_dir_recursive_absolute(destination) != OK:
		failures.append("Missing isolated V3.1 checkpoint")
		return
	for file in ["slot-a.save", "slot-b.save"]:
		_expect(DirAccess.copy_absolute(source.path_join(file), destination.path_join(file)) == OK, "V3.1 slot copy")
	now = START + 583614
	lap = now
	game = Session.new(path, "tr", now)
	if game.damaged or game.save_error != OK or game.pending() != "3" or game.state.balance != "31819191":
		failures.append("Unexpected prior checkpoint")
		return
	print("Imported V3.1 pacing checkpoint, earned ", game.state.earned, ", pending ", game.pending())
	_rebuild(true)


func _rebuild(previous_only: bool) -> void:
	var previous_rate := game.rate()
	var last := "bakery"
	for id in game.ids:
		if game.level(id) > 0:
			last = id
	print("Previous frontier: ", last, " at ", previous_rate, "/s")
	_act()
	_expect(game.reset(now), "First reset")
	_measure("First reset completed")
	_expect(_wallet("First reset") == ["bakery", "apartment"], "First three points should only afford two alternative personal plans")
	lap = now
	actions = 0
	_act()
	_expect(game.buy_plan("bakery", now), "Buy bakery plan")
	_expect(game.rate() == "40" and game.cycle_ms("bakery") == 1000 and game.cycle_payment("bakery") == "40", "Claimed power and plan")
	_expect(_wallet("After bakery").is_empty(), "Unspent point cannot buy a plan")
	if not _invest_until(func(): return game.level("tram") > 0):
		return
	var first := _measure("All six Cinar plots")
	_expect(first >= 30000 and first <= 60000, "Rebuild Cinar in 30-60s")
	if not _invest_until(func(): return game.level(last) > 0 and Money.cmp(game.rate(), previous_rate) >= 0):
		return
	var both := _measure("Previous frontier AND income")
	_expect(both >= 60000 and both <= 120000, "Restore previous income and connections in 60-120s")
	if previous_only:
		return
	if not _invest_until(_three):
		return
	_act()
	_expect(game.reset(now), "Second reset")
	_measure("Second reset completed")
	_expect(_wallet("Second reset") == ["apartment", "grocery"], "Natural sequence after second reset")
	if not _invest_until(func(): return Money.cmp(Money.add(game.state.unspent, game.pending()), "12") >= 0):
		return
	_act()
	_expect(game.reset(now), "Claim just enough for global income")
	_act()
	var before := game.rate()
	_expect(game.buy_plan("income", now) and game.rate() == Money.mul(before, 2) and game.plan_cost("income") == "90", "Global rank 1")
	_measure("Global I bought for 12, rate before " + before + "/s, session elapsed " + str(now - START) + " ms")
	lap = now
	actions = 0
	while not game.can_buy("apartment"):
		if now - START > 3600000 or _next_payout_ms() <= 0:
			failures.append("Next apartment connection stalled")
			return
		_advance(_next_payout_ms())
	_act()
	_expect(game.buy("apartment", now), "First connection with global I")
	_measure("Next connection")
	# Follow recommendations to a three-minute local renovation budget,
	# then concentrate on the six Cinar buildings. No grants, no ad bonus.
	var target := "0"
	for id in game.ids.slice(0, 6):
		target = Money.add(target, game.upgrade_cost(id, 1, 200))
	if not _invest_until(func(): return Money.cmp(Money.mul(game.rate(), 180), target) >= 0):
		return
	for id in game.ids.slice(0, 6):
		while game.level(id) < 200:
			while not game.can_buy(id, "milestone"):
				if now - START >= 3600000:
					failures.append("Cinar completion stalled")
					return
				_advance(_next_payout_ms())
			_act()
			if not game.buy(id, now, "milestone"):
				failures.append("Could not renovate " + id)
				return
	_expect(game.state.monuments.cinar == 1, "Cinar foundation unlocked")
	_measure("First Cinar completion, session elapsed " + str(now - START) + " ms")
	_checkpoint("foundation")
	lap = now
	actions = 0
	while Money.cmp(game.state.balance, game.monument_cost("cinar")) < 0:
		if now - START > 3600000 or _next_payout_ms() <= 0:
			failures.append("Clock tower stalled")
			return
		_advance(_next_payout_ms())
	_measure("Clock tower affordable")
	_checkpoint("affordable")
	before = game.rate()
	var local := "0"
	for id in game.ids.slice(0, 6):
		local = Money.add(local, game.income(id))
	_act()
	_expect(game.build_monument("cinar", now) and game.rate() == Money.add(before, local), "Only local rate doubles")
	print("Cinar ", local, "/s -> ", Money.mul(local, 2), "/s. City ", before, "/s -> ", game.rate(), "/s.")
	_checkpoint("clock")


func _city(path: String) -> void:
	# One separate, prepared city. Purchased plans are applied by the real
	# ledger. Cash and eligible lifetime production are independent fields.
	now = START
	game = Session.new(path, "tr", now)
	game.state.earned = Curves.threshold("35200")
	game.state.claimed = "35000"
	game.state.unspent = game.state.claimed
	game.state.prestige_unlocked = true
	game.state.districts.cinar.levels.bakery = 1
	for key in ["power", "cinar", "market", "pier"]:
		_expect(game.buy_plan(key, now), "Prepare " + key)
	for id in game.ids:
		if id != "factory":
			_expect(game.buy_plan(id, now), "Prepare plan for " + id)
	while not game.centre_full():
		game.state.centre += 1
	for row in game.data.buildings:
		game.state.districts[row.district].levels[row.id] = 350 if row.id == "factory" else 200
	game.state.balance = "100000000000000000000"
	game._latch_progress(game.state)
	_expect(game.buy_plan("income", now), "Persist the full city")
	game = Session.new(path, "tr", now)
	_expect(not game.damaged and game.used() == 60 and game.state.unspent == "20797", "Valid reopened city")
	var before := game.rate()
	for region in game.state.monuments:
		_expect(game.build_monument(region, now), "Build " + region)
	var permanent := game.permanent_rate()
	_expect(permanent == Money.mul(before, 2), "Four monuments double each district just once")
	_checkpoint("city")
	game.state.ads.income_ms = 300000
	game.state.ads.production_ms = 300000
	_expect(game.rate() == Money.mul(before, 8), "Both boosts plus one local monument")
	for id in game.ids:
		_expect(game.cycle_ms(id) == 250, "Quarter-second mature cycles")
	var cash: String = game.state.balance
	_advance(1000)
	_expect(game.state.balance == Money.add(cash, game.rate()), "Four payments in one step")
	print("Prepared 24-building city H=35000, factory L350, others L200. Baseline ", before, "/s -> monuments ", permanent, "/s -> both ad boosts ", game.rate(), "/s.")
