extends RefCounted
## Read-only quotes shared by the production ledger, game UI and simulations.
## Revenue, prices and totals remain exact even beyond signed 64-bit values.

const Money = preload("res://sim/idle_money.gd")
const Curves = preload("res://sim/idle_curves.gd")
const MODES := ["one", "ten", "milestone", "max"]
# The phase denominator remains compatible with V3. A third of a
# millisecond is the exact common clock quantum for all four cadences.
const PHASE_UNITS := 360000
const SUBUNITS := PHASE_UNITS * 3
const CREDIT_UNITS := SUBUNITS * 1000

static var _prefix: Dictionary = {}

var data := Curves.content
var state: Dictionary
var ids: Array[String] = []
var visual_levels: Array[int] = [1]
var offline_limit := int(data.parameters.offline_limit_seconds)
var _businesses: Dictionary = {}
var _max_power := 0
var _points_cache := {"0": "0"}


func _init() -> void:
	for milestone in data.income_milestones:
		visual_levels.append(int(milestone.level))
	for row in data.buildings:
		assert(int(row.progression_order) == ids.size())
		ids.append(row.id)
		_businesses[row.id] = row
		_max_power += int(row.fixed_power)
		if _prefix.has(row.id):
			continue
		# Prefix at 1 is zero. A connection is never a level upgrade.
		var costs: Array[String] = ["0", "0"]
		for current in range(1, int(data.parameters.physical_final_level)):
			costs.append(Money.add(costs[current], row.upgrade_price_by_current_level[str(current)]))
		_prefix[row.id] = costs


func _levels(snapshot: Dictionary, id: String) -> Dictionary:
	return snapshot.districts[_businesses[id].district].levels


func level(id: String) -> int:
	return _levels(state, id)[id] if _businesses.has(id) else 0


func stage(id: String) -> int:
	return visual_levels.bsearch(level(id), false)


func _extend_prices(id: String, target: int) -> void:
	var costs: Array = _prefix[id]
	var index := int(_businesses[id].progression_order)
	while costs.size() <= target:
		costs.append(Money.add(costs.back(), Curves.price(index, costs.size() - 1)))


func upgrade_cost(id: String, current: int, target: int) -> String:
	if current < 1 or target <= current or not _businesses.has(id):
		return "0"
	_extend_prices(id, target)
	return Money.sub(_prefix[id][target], _prefix[id][current])


func next_milestone(current: int) -> int:
	for milestone in data.income_milestones:
		if current < int(milestone.level):
			return int(milestone.level)
	return current + Curves.MILESTONE_STEP - current % Curves.MILESTONE_STEP


func milestone_bonus(target: int) -> int:
	for milestone in data.income_milestones:
		if target == int(milestone.level):
			return int(milestone.additional_multiplier_numerator)
	return 2 if target > Curves.MILESTONE_STEP and target % Curves.MILESTONE_STEP == 0 else 1


func target_level(id: String, mode := "one") -> int:
	var current := level(id)
	if not _businesses.has(id) or not mode in MODES:
		return current
	if current == 0:
		return 1
	match mode:
		"ten":
			return current + 10
		"milestone":
			return next_milestone(current)
		"max":
			# Extend only until the first unaffordable step, once per new
			# maximum. Subsequent previews binary-search the shared prefix.
			_extend_prices(id, current + 1)
			var costs: Array = _prefix[id]
			var budget := Money.add(state.balance, costs[current])
			while Money.cmp(costs.back(), budget) <= 0:
				_extend_prices(id, costs.size())
			var low := current + 1
			var high := costs.size() - 1
			while low < high:
				var middle := (low + high + 1) >> 1
				if Money.cmp(costs[middle], budget) <= 0:
					low = middle
				else:
					high = middle - 1
			return low
	return current + 1


func price(id: String, mode := "one") -> String:
	if not _businesses.has(id):
		return "0"
	if level(id) == 0:
		return _businesses[id].connection_price
	return upgrade_cost(id, level(id), target_level(id, mode))


func prestige_multiplier(claimed := "") -> String:
	var lifetime: String = state.claimed if claimed == "" else claimed
	return Money.add("1", Money.mul(lifetime, int(data.prestige.automatic_income_per_point)))


func v3_income(id: String) -> String:
	return _production_rate(id, level(id), true)


func revenue(id: String, at_level: int) -> String:
	return _production_rate(id, at_level, false)


func _production_rate(id: String, at_level: int, legacy: bool) -> String:
	if at_level <= 0 or not _businesses.has(id):
		return "0"
	var row: Dictionary = _businesses[id]
	var base: String
	if at_level >= int(data.parameters.physical_final_level):
		# The post-200 curve floors once, before any permanent multipliers.
		base = Curves.revenue(int(row.progression_order), at_level, legacy)
	else:
		var result := int(row.base_income_per_second) * at_level
		for milestone in (data.v3_income_milestones if legacy else data.income_milestones):
			if at_level < int(milestone.level):
				break
			@warning_ignore("integer_division")
			result = result * int(milestone.additional_multiplier_numerator) / int(milestone.additional_multiplier_denominator)
		base = str(result)
	if not legacy and state.claimed != "0":
		base = Money.mul_big(base, prestige_multiplier())
	return Money.twice(base, state.global_rank + state.district_rank[row.district] + state.building_rank[id])


func income(id: String) -> String:
	return revenue(id, level(id))


func next_income(id: String, mode := "one") -> String:
	return revenue(id, target_level(id, mode))


func rate() -> String:
	var total := "0"
	for id in ids:
		total = Money.add(total, income(id))
	return total


func v3_cycle_ms(id: String, at_level := -1) -> int:
	if not _businesses.has(id):
		return 0
	var current := level(id) if at_level < 0 else at_level
	var index := visual_levels.bsearch(maxi(1, current), false) - 1
	var duration := maxi(int(data.production.minimum_ms), int(_businesses[id].cycle_seconds) * int(data.production.duration_per_mille[index]))
	assert(PHASE_UNITS % duration == 0)
	return duration


func cycle_ticks(id: String, at_level := -1) -> int:
	var interval := v3_cycle_ms(id, at_level)
	if not interval:
		return 0
	var maximum := int(data.prestige.max_cadence)
	var speed := maximum if Money.cmp(state.claimed, str(maximum - 1)) >= 0 else 1 + int(state.claimed)
	@warning_ignore("integer_division")
	var ticks := maxi(3 * int(data.production.minimum_ms), interval * 3 / speed)
	assert(SUBUNITS % ticks == 0)
	return ticks


# Fractional milliseconds are for display only. The ledger works in ticks.
func cycle_ms(id: String, at_level := -1) -> float:
	return cycle_ticks(id, at_level) / 3.0


func cycle_progress(id: String) -> float:
	return float(state.cycles[id].phase) / PHASE_UNITS if _businesses.has(id) else 0.0


func cycle_payment(id: String, at_level := -1) -> String:
	var current := level(id) if at_level < 0 else at_level
	var split := Money.divmod_small(Money.mul(revenue(id, current), cycle_ticks(id, current)), 3000)
	if not split[1]:
		return split[0]
	@warning_ignore("integer_division")
	var digits := "%03d" % (split[1] / 3)
	if split[1] % 3:
		return split[0] + "." + digits + "…"
	return split[0] + "." + digits.trim_suffix("0").trim_suffix("0")


func unlocked(id: String) -> bool:
	var index := ids.find(id)
	return index == 0 or (index > 0 and level(ids[index - 1]) > 0)


func power(id: String) -> int:
	return int(_businesses[id].fixed_power) if _businesses.has(id) else 0


func used() -> int:
	var load := 0
	for id in ids:
		if level(id) > 0:
			load += power(id)
	return load


func _capacity(centre: int, rank: int) -> int:
	var base := int(data.centre.capacity_base) + centre * int(data.centre.capacity_per_level)
	return base * int(data.centre.power_perk_multiplier) if rank else base


func capacity() -> int:
	return _capacity(state.centre, state.power_rank)


func centre_full() -> bool:
	return capacity() >= _max_power


func centre_cost(at_level: int) -> String:
	return data.centre.ordinary_next_upgrade_prices.get(str(at_level), "0")


func centre_price() -> String:
	return "0" if centre_full() else centre_cost(state.centre)


func points(earned: String) -> String:
	if not _points_cache.has(earned):
		# Only keep a short working set for the fixed anchor and recent payouts.
		if _points_cache.size() >= 8:
			_points_cache.clear()
		_points_cache[earned] = Curves.points(earned)
	return _points_cache[earned]


func _entitlement(snapshot: Dictionary) -> String:
	var increment := Money.sub(points(snapshot.earned), points(snapshot.anchor_earned))
	return Money.add(snapshot.anchor_points, increment)


func pending() -> String:
	return Money.max_zero_diff(_entitlement(state), state.claimed)


func _missing_earnings(award: String) -> String:
	var q := Money.max_zero_diff(Money.add(award, points(state.anchor_earned)), state.anchor_points)
	return Money.max_zero_diff(Curves.threshold(q), state.earned)


func next_point_target() -> String:
	return _missing_earnings(Money.add(_entitlement(state), "1"))


func plan_rank(key: String) -> int:
	if key == "income":
		return state.global_rank
	if key == "power":
		return state.power_rank
	return state.district_rank.get(key, state.building_rank.get(key, 0))


func plan_multiplier(key: String) -> String:
	return Money.twice("1", plan_rank(key))


func _first_cost(key: String) -> String:
	var catalogue: Dictionary = data.prestige
	if key == "income":
		return str(int(catalogue.global_first_price))
	if key == "power":
		return str(int(catalogue.power_perk_price))
	if catalogue.district_bases.has(key):
		return str(int(catalogue.district_bases[key]))
	if _businesses.has(key):
		var order := int(_businesses[key].progression_order)
		return str(int(catalogue.building_prices[order]))
	return "0"


func _plan_cost(snapshot: Dictionary, key: String) -> String:
	var price := _first_cost(key)
	if key == "income":
		return Money.twice(price, snapshot.global_rank)
	if snapshot.district_rank.has(key):
		return Money.twice(price, snapshot.district_rank[key])
	if (key == "power" and snapshot.power_rank) or snapshot.building_rank.get(key, 0):
		return "0"
	return price


func plan_cost(key: String) -> String:
	return _plan_cost(state, key)


func plan_target(key: String) -> String:
	var needed := Money.max_zero_diff(plan_cost(key), state.unspent)
	return _missing_earnings(Money.add(state.claimed, needed)) if needed != "0" else "0"
