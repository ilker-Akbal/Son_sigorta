extends SceneTree
## Deterministic probes against the production game session and real save I/O.
## Virtual clock. No human reaction times or device benchmarks are inferred.
## Use Godot --headless --path . --script res://tests/idle_pacing.gd.

const Session = preload("res://sim/idle_session.gd")
const Goal = preload("res://ui/idle_goal.gd")
const Money = preload("res://sim/idle_money.gd")
const Curves = preload("res://sim/idle_curves.gd")
const START := 1800000000000
const DECISION_MS := 1000
var game: Session
var now: int
var actions: int
var failures := PackedStringArray()


func _initialize() -> void:
	var temp := DirAccess.create_temp("idle-v3-pacing-")
	if not temp:
		quit(1)
		return
	var path := temp.get_current_dir()
	_route(path.path_join("income"), ["income", "income", "income"])
	_route(path.path_join("district"), ["cinar"])
	_route(path.path_join("power"), ["income", "power", "income", "income"])
	_late(path.path_join("late"))
	_short(path.path_join("away"))
	for failure in failures:
		push_error(failure)
	quit(0 if failures.is_empty() else 1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _start(path: String) -> void:
	game = Session.new(path, "tr", START)
	now = START
	actions = 0


func _advance(milliseconds: int) -> void:
	now += milliseconds
	game.tick(now)


func _done(plan: String, recover_rate: String) -> bool:
	if recover_rate != "":
		return Money.cmp(game.rate(), recover_rate) >= 0
	return game.state.prestige_unlocked and game.plan_cost(plan) <= game.pending() + game.state.unspent


func _invest(plan: String, recover_rate := "") -> bool:
	# Respect the displayed recommendation while saving for it. Estimate the
	# next visit from the mean rate, re-check the actual wallet after payouts.
	for order in 2500:
		if _done(plan, recover_rate):
			return true
		var goal := Goal.recommend(game)
		var id: String = goal.id
		var price := game.centre_price() if id == "centre" else game.price(id, goal.mode)
		var production := game.rate()
		while Money.cmp(price, game.state.balance) > 0:
			if production == "0" or now - START > 168 * 3600000:
				failures.append("Stalled at " + id)
				return false
			var missing := Money.sub(price, game.state.balance)
			if not recover_rate and game.state.prestige_unlocked:
				var to_plan := game.plan_target(plan)
				if Money.cmp(to_plan, missing) < 0:
					missing = to_plan
			var estimate := ceili(missing.to_float() * 1000 / production.to_float())
			_advance(maxi(250, estimate))
			if _done(plan, recover_rate):
				return true
		_advance(DECISION_MS)
		if _done(plan, recover_rate):
			return true
		var ok := game.upgrade_centre(now) if id == "centre" else game.buy(id, now, goal.mode)
		if not ok:
			failures.append("Could not invest in " + id)
			return false
		actions += 1
	failures.append("Action ceiling while pricing " + plan)
	return false


func _route(path: String, plans: Array) -> void:
	_start(path)
	print("Route ", plans, " · one second per investment, reset and plan purchase")
	for plan in plans:
		if not _invest(plan):
			return
		_advance(DECISION_MS)
		var before := game.rate()
		var elapsed := now - START
		var target := game.plan_cost(plan)
		var award := game.pending()
		var centre: int = game.state.centre
		_expect(game.reset(now), "Reset before " + plan)
		_advance(DECISION_MS)
		_expect(game.buy_plan(plan, now), "Buy " + plan)
		print("  %.3fs, %d investments, centre %d, rate %s/s, +%d points, %s rank %d cost %d next %d" % [
			elapsed / 1000.0, actions, centre, before, award, plan, game.plan_rank(plan), target, game.plan_cost(plan)])
		if game.state.claimed == 3 and plan == "income" and plans.size() == 3:
			if not _invest(plan, before):
				return
			print("  Back to ", before, "/s after ", (now - START - elapsed) / 1000.0, "s")


func _late(path: String) -> void:
	# Isolate each upgrade with a prepared bakery-only profile, zero wallet,
	# fresh cycle, and first the base then the third permanent income rank.
	for rank in [0, 3]:
		for level in [200, 300, 500, 1000]:
			_start(path.path_join("%d-%d" % [rank, level]))
			if rank:
				game.state.prestige_unlocked = true
				game.state.earned = Curves.threshold(26)
				game.state.claimed = 26
				game.state.global_rank = rank
			game.state.districts.cinar.levels.bakery = level
			var price := game.price("bakery")
			var rate := game.rate()
			var split := Money.divmod_small(price, int(rate))
			var seconds := int(split[0]) + int(split[1] != 0)
			_advance((seconds - 1) * 1000)
			_expect(not game.can_buy("bakery"), "Late cost crossed early")
			_advance(1000)
			_expect(game.buy("bakery", now), "Late upgrade")
			print("  Bakery L%d ×%s: %s/s, price %s, %ds to next" % [level, game.plan_multiplier("income"), rate, price, seconds])


func _short(path: String) -> void:
	_start(path)
	_expect(game.buy("bakery", now), "First connection")
	_advance(5000)
	_expect(game.state.balance == "8" and not game.can_buy("bakery"), "5s only one cycle")
	_advance(3000)
	_expect(game.buy("bakery", now), "Upgrade at 8 s")
	_advance(1500)
	_expect(game.flush(now), "Short session flush")
	var before: String = game.state.balance
	var return_time := now + 10 * 3600000
	game = Session.new(path, "tr", return_time)
	_expect(game.offline_gain == "115200" and game.offline_seconds == 28800 and game.cycle_progress("bakery") == 0.375,
		"Eight-hour payout cap, retained phase")
	print("  Short session 9.5s: wallet ", before, ", 10h absence, +", game.offline_gain, ", phase ", game.cycle_progress("bakery"))
	game = Session.new(path, "tr", return_time)
	_expect(game.offline_gain == "0" and game.state.balance == "115206", "No duplicate credit")
