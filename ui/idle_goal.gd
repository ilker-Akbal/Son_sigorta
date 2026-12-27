extends RefCounted
## Compare wait plus payback only when an investment changes. The estimate
## can use floats: all amounts, permissions and purchases use exact integers.
const Money = preload("res://sim/idle_money.gd")
const Session = preload("res://sim/idle_session.gd")


static func recommend(game: Session) -> Dictionary:
	var best := {"id": "", "mode": "one", "score": INF}
	var rate := game.rate()
	if rate == "0":
		rate = "1"
	var cash: String = game.state.balance
	for id in game.ids:
		var level := game.level(id)
		if level == 0:
			var cost := game.price(id)
			var centre: int = game.state.centre
			var need := game.used() + game.power(id)
			var step := int(game.data.centre.capacity_per_level)
			if game.state.power_rank:
				step *= int(game.data.centre.power_perk_multiplier)
			var capacity := game.capacity()
			var action := "centre" if need > capacity else id
			while capacity < need:
				cost = Money.add(cost, game.centre_cost(centre))
				capacity += step
				centre += 1
			# Look ahead to the new building's near upgrades. Only recommend
			# the first actual action. Centre and connection remain separate.
			for target in [1, 10, 25, 50, 100, 200]:
				var bundle := Money.add(cost, game.upgrade_cost(id, 1, target))
				_consider(best, action, "one", bundle, game.revenue(id, target), cash, rate)
			break
		for mode in ["one", "ten", "milestone"]:
			var target := game.target_level(id, mode)
			var price := game.price(id, mode)
			var gain := Money.sub(game.revenue(id, target), game.income(id))
			_consider(best, id, mode, price, gain, cash, rate)
	# Once the player has a steady income, consolidate nearby steps into
	# a single visible quote. This changes the suggestion, never the price.
	if best.id in game.ids and game.level(best.id) > 0:
		var budget := Money.add(cash, Money.mul(rate, 12))
		for mode in ["milestone", "ten"]:
			if Money.cmp(game.price(best.id, mode), budget) <= 0:
				best.mode = mode
				break
	return best


static func _consider(best: Dictionary, id: String, mode: String, price: String, gain: String, cash: String, rate: String) -> void:
	var deficit := Money.sub(price, cash) if Money.cmp(price, cash) > 0 else "0"
	var score := _ratio(deficit, rate) + _ratio(price, gain)
	# Account for repeated taps when production is fast enough to buy in batches.
	if mode == "one" and price != "0":
		score += 1.0
	if best.id == "" or score < best.score:
		best.id = id
		best.mode = mode
		best.score = score


static func _ratio(a: String, b: String) -> float:
	var exponent := maxi(0, a.length() - 12) - maxi(0, b.length() - 12)
	return a.left(12).to_float() / maxf(1.0, b.left(12).to_float()) * pow(10, clampi(exponent, -290, 290))
