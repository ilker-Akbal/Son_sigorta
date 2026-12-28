extends SceneTree
## The V3.1 price/point test horizon is not a cap. Compare the exact
## arithmetic against independent integer and rational reference values.
const Curves = preload("res://sim/idle_curves.gd")
const Money = preload("res://sim/idle_money.gd")
const Idle = preload("res://sim/idle_session.gd")
var failures := 0


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)


func _initialize() -> void:
	var temp := DirAccess.create_temp("idle-v31-curve-")
	if not temp:
		quit(1)
		return
	var game := Idle.new(temp.get_current_dir(), "tr", 0)
	var targets := {
		"1": "79535641", "2": "224165492", "3": "462341326", "4": "827687969",
		"16": "34431819479", "34": "449382836248", "43": "1051729521967",
		"158": "148455165834077", "312": "2149234171823570", "512": "15280382393458440",
		"16076": "14410518103804094695376", "20097": "35188930865772218812650",
		"56304": "2166785025087638385377452", "1000000": "215547190445501578394116296504",
		"9223372036854775808": "1559891261022467906942837241750041384742339397757200967711363706749243204013460311",
	}
	_check(Curves.points("0") == "0" and Curves.threshold("0") == "0", "Zero")
	for q in targets:
		var bound: String = targets[q]
		_check(Curves.threshold(q) == bound and Curves.points(bound) == q, "Threshold " + q)
		_check(Curves.points(Money.sub(bound, "1")) == Money.sub(q, "1"), "Below " + q)
	for pair in [[513, "446173020798704141767856875663"], [4097, "101815060396727276353387928499667637423806190479064470387608831067000826"]]:
		_check(Curves.v3_points(pair[1]) == pair[0] and Curves.v3_points(Money.sub(pair[1], "1")) == pair[0] - 1, "V3 migration threshold")
	var samples := [
		[1, "2", "10"], [49, "98", "403"], [50, "200", "435"],
		[99, "396", "18860"], [100, "800", "20369"], [199, "1592", "41486194"],
		[200, "4800", "44805089"], [201, "4860", "45701191"], [399, "56865", "2305480868"],
		[400, "115153", "2351590486"], [600, "2762574", "123422985285"],
		[800, "66275094", "6477842716807"], [1000, "1589961943", "339988910226985"]]
	for row in samples:
		var level: int = row[0]
		_check(game.revenue("bakery", level) == row[1] and game.upgrade_cost("bakery", level, level + 1) == row[2], "Bakery " + str(level))
	_check(game.revenue("apartment", 400) == "345460" and game.revenue("factory", 1000) == "149684071574302488283", "Floor once after recurring bonus")
	_check(game.v3_income("bakery") == "0" and Curves.revenue(0, 400, true) == "43182", "Old rate isolated")
	# Every active production step can be represented exactly in normalized
	# phase units, even when a 4-second cycle becomes 4/3 seconds.
	for h in range(5):
		game.state.claimed = str(h)
		for id in game.ids:
			for level in [1, 50, 100, 200]:
				var ticks := game.cycle_ticks(id, level)
				_check(ticks >= 1000 * Idle.TICKS_PER_MS and Idle.SUBUNITS % ticks == 0, "Exact cadence " + id)
				var original := game.v3_cycle_ms(id, level)
				_check(ticks == 1000 * Idle.TICKS_PER_MS if original <= 1000 * mini(4, h + 1) else ticks * mini(4, h + 1) == Idle.TICKS_PER_MS * original, "No truncation " + id)
	# Stress reset, spending and persistence past signed 64-bit limits.
	var large := "10000000000000000000000000000000123456789"
	game.state.claimed = "0"
	game.state.prestige_unlocked = true
	for id in game.ids.slice(0, 6):
		game.state.districts.cinar.levels[id] = 1
	game.state.centre = 2
	game.state.earned = Curves.threshold(large)
	_check(game.reset(0) and game.state.claimed == large and game.state.unspent == large, "Huge entitlement")
	var base := game.prestige_multiplier()
	_check(base == Money.add(Money.mul(large, 3), "1"), "Huge M")
	# A funded late-game fixture with cumulative spend over the first 70 ranks.
	var cost := "737869762948382064640000"
	game.state.global_rank = 70
	game.state.unspent = Money.sub(large, "737869762948382064635802")
	_check(game.plan_cost("income") == cost and game.buy_plan("income", 0), "71st rank purchase")
	game = Idle.new(temp.get_current_dir(), "tr", 0)
	_check(not game.damaged and game.pending() == "0" and game.state.claimed == large and game.prestige_multiplier() == base, "Exact reload")
	_check(game.plan_cost("income") == Money.mul(cost, 2) and game.rate() == Money.twice(base, 72), "71st rank effects")
	print("V3.2 exact point boundaries, V3 migration curve, recurring bonuses, fractional clocks, huge spend/reload. Failures: ", failures)
	quit(1 if failures else 0)
