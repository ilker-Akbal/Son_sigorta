extends SceneTree
## Session + actual investment recommendations. Virtual time, isolated saves.
## Each executed transaction costs one second in addition to production waits.
## Optional -- --checkpoint copies a pre-reset profile for Windows smoke tests.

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
	var temp := DirAccess.create_temp("idle-v31-pacing-")
	if not temp:
		quit(1)
		return
	var path := temp.get_current_dir()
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


func _checkpoint() -> void:
	if not "--checkpoint" in OS.get_cmdline_user_args():
		return
	var path := ProjectSettings.globalize_path("res://.local/v31/first-reset/").path_join(Session.DIRECTORY)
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
	var previous_rate := game.rate()
	var last := "bakery"
	for id in game.ids:
		if game.level(id) > 0:
			last = id
	print("Previous frontier: ", last, " at ", previous_rate, "/s")
	_checkpoint()
	_act()
	_expect(game.reset(now), "First reset")
	_measure("First reset completed")
	_expect(_wallet("First reset") == ["bakery", "apartment"], "First three points should only afford two alternative personal plans")
	lap = now
	actions = 0
	_act()
	_expect(game.buy_plan("bakery", now), "Buy bakery plan")
	_expect(game.rate() == "40" and game.cycle_ticks("bakery") == 3000 and game.cycle_payment("bakery") == "40", "Claimed power and plan")
	_expect(_wallet("After bakery").is_empty(), "Unspent point cannot buy a plan")
	if not _invest_until(func(): return game.level("tram") > 0):
		return
	var first := _measure("All six Cinar plots")
	_expect(first >= 30000 and first <= 60000, "Rebuild Cinar in 30-60s")
	if not _invest_until(func(): return game.level(last) > 0 and Money.cmp(game.rate(), previous_rate) >= 0):
		return
	var both := _measure("Previous frontier AND income")
	_expect(both >= 60000 and both <= 120000, "Restore previous income and connections in 60-120s")
	if not _invest_until(_three):
		return
	_act()
	_expect(game.reset(now), "Second reset")
	_measure("Second reset completed")
	_expect(_wallet("Second reset") == ["apartment", "grocery"], "Natural sequence after second reset")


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
	_expect(game.buy_plan("income", now), "Persist the full city")
	game = Session.new(path, "tr", now)
	_expect(not game.damaged and game.used() == 60 and game.state.unspent == "712", "Valid reopened city")
	for id in game.ids:
		_expect(game.cycle_ticks(id) == 3000, "One-second mature cycles")
	var regions := {}
	for row in game.data.buildings:
		regions[row.district] = Money.add(regions.get(row.district, "0"), game.income(row.id))
	print("Prepared 24-plot city, L200 except L350 factory. Cash ", game.state.balance, ", total ", game.rate(), "/s, earned ", game.state.earned)
	print("Claimed ", game.state.claimed, ", unspent ", game.state.unspent, ", available on reset now +", game.pending())
	for key in ["factory", "industry", "income", "cinar", "market", "pier"]:
		var gain: String = regions.get(key, game.rate() if key == "income" else game.income("factory"))
		var price := game.plan_cost(key)
		print("  ", key, " rank ", game.plan_rank(key), " cost ", price, ", following ",
				"one-time" if key == "factory" else Money.mul(price, 2), ", current coverage +", gain, "/s")

	# Observe three alternatives from this same snapshot. No spending, extra
	# plan or repeated level bonus is allowed to speed any of them up.
	var due := game.pending()
	var coins := game.price("factory", "milestone")
	var points := game.plan_cost("factory")
	var needed := Money.sub(points, game.state.unspent)
	print("  Factory to L", game.target_level("factory", "milestone"), " costs ", coins,
			", additional coins ", Money.max_zero_diff(coins, game.state.balance))
	print("  Factory plan needs ", needed, " points above wallet, ", Money.max_zero_diff(needed, due),
			" after pending, production left ", game.plan_target("factory"))
	print("  Additional production for one more point ", game.next_point_target())
	var upgrade_wait := -1
	var plan_wait := -1
	var point_wait := -1
	for seconds in range(3601):
		if upgrade_wait < 0 and game.can_buy("factory", "milestone"):
			upgrade_wait = seconds
		if plan_wait < 0 and Money.cmp(game.pending(), needed) >= 0:
			plan_wait = seconds
		if point_wait < 0 and Money.cmp(game.pending(), due) > 0:
			point_wait = seconds
		if mini(mini(upgrade_wait, plan_wait), point_wait) >= 0:
			break
		_advance(1000)
	print("  Shared production: milestone ", upgrade_wait, "s, factory plan on reset ", plan_wait, "s, another point ", point_wait, "s")
	_expect(mini(mini(upgrade_wait, plan_wait), point_wait) >= 0, "Missing target in one-hour mature-city probe")
