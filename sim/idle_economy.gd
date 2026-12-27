extends RefCounted
## Read-only quotes shared by the production ledger, game UI and simulations.
## Revenue, prices and totals remain exact even beyond signed 64-bit values.

const Money = preload("res://sim/idle_money.gd")
const Curves = preload("res://sim/idle_curves.gd")
const MODES := ["one", "ten", "milestone", "max"]
# LCM of all cycle lengths in ms. Both normalized progress and the value
# of the uncompleted part of a millisecond can thus be preserved exactly.
const PHASE_UNITS := 360000
const CREDIT_UNITS := PHASE_UNITS * 1000

static var _content: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/idle.json"))
static var _prefix: Dictionary = {}

var data := _content
var state: Dictionary
var ids: Array[String] = []
var visual_levels: Array[int] = [1]
var offline_limit := int(data.parameters.offline_limit_seconds)
var _businesses: Dictionary = {}
var _max_power := 0


func _init() -> void:
	for milestone in data.income_milestones:
		visual_levels.append(int(milestone.level))
	for row in data.buildings:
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
	var index := int(_businesses[id].order) - 1
	while costs.size() <= target:
		costs.append(Money.add(costs.back(), Curves.price(index, costs.size() - 1)))


func upgrade_cost(id: String, current: int, target: int) -> String:
	if current < 1 or target <= current or not _businesses.has(id):
		return "0"
	_extend_prices(id, target)
	return Money.sub(_prefix[id][target], _prefix[id][current])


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
			if current >= visual_levels.back():
				return current + int(data.parameters.after_final_batch)
			return visual_levels[stage(id)]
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


func revenue(id: String, at_level: int) -> String:
	if at_level <= 0 or not _businesses.has(id):
		return "0"
	var row: Dictionary = _businesses[id]
	var base: String
	if at_level > int(data.parameters.physical_final_level):
		# The post-200 curve floors once, before any permanent multipliers.
		base = Curves.revenue(int(row.order) - 1, at_level)
	else:
		var result := int(row.base_income_per_second) * at_level
		for milestone in data.income_milestones:
			if at_level < int(milestone.level):
				break
			@warning_ignore("integer_division")
			result = result * int(milestone.additional_multiplier_numerator) / int(milestone.additional_multiplier_denominator)
		base = str(result)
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


func cycle_ms(id: String, at_level := -1) -> int:
	if not _businesses.has(id):
		return 0
	var current := level(id) if at_level < 0 else at_level
	var index := visual_levels.bsearch(maxi(1, current), false) - 1
	var duration := maxi(int(data.production.minimum_ms), int(_businesses[id].cycle_seconds) * int(data.production.duration_per_mille[index]))
	assert(PHASE_UNITS % duration == 0)
	return duration


func cycle_progress(id: String) -> float:
	return float(state.cycles[id].phase) / PHASE_UNITS if _businesses.has(id) else 0.0


func cycle_payment(id: String, at_level := -1) -> String:
	var current := level(id) if at_level < 0 else at_level
	var split := Money.divmod_small(Money.mul(revenue(id, current), cycle_ms(id, current)), 1000)
	if split[1] == 0:
		return split[0]
	var digits := ("%03d" % split[1]).trim_suffix("0").trim_suffix("0")
	return split[0] + "." + digits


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


func points(earned: String) -> int:
	return Curves.points(earned)


func _entitlement(snapshot: Dictionary) -> int:
	return snapshot.anchor_points + points(snapshot.earned) - points(snapshot.anchor_earned)


func pending() -> int:
	return maxi(0, _entitlement(state) - state.claimed)


func _missing_earnings(award: int) -> String:
	var q: int = award + points(state.anchor_earned) - state.anchor_points
	var threshold := Curves.threshold(maxi(0, q))
	return Money.sub(threshold, state.earned) if Money.cmp(threshold, state.earned) > 0 else "0"


func next_point_target() -> String:
	return _missing_earnings(_entitlement(state) + 1)


func plan_rank(key: String) -> int:
	if key == "income":
		return state.global_rank
	if key == "power":
		return state.power_rank
	return state.district_rank.get(key, state.building_rank.get(key, 0))


func plan_multiplier(key: String) -> String:
	return Money.twice("1", plan_rank(key))


func _plan_cost(snapshot: Dictionary, key: String) -> int:
	var catalogue: Dictionary = data.prestige
	if key == "income":
		var rank: int = snapshot.global_rank
		return (rank + 1) * (rank + int(catalogue.global_first_price))
	if key == "power":
		return int(catalogue.power_perk_price) if snapshot.power_rank < int(catalogue.power_perk_max_rank) else 0
	if catalogue.district_bases.has(key):
		var next: int = snapshot.district_rank[key] + 1
		return int(catalogue.district_bases[key]) * next * next
	if _businesses.has(key) and snapshot.building_rank[key] < int(catalogue.per_building_income_perk_max_rank):
		return int(catalogue.building_prices[_businesses[key].district])
	return 0


func plan_cost(key: String) -> int:
	return _plan_cost(state, key)


func plan_target(key: String) -> String:
	var needed := maxi(0, plan_cost(key) - state.unspent)
	return _missing_earnings(state.claimed + needed) if needed else "0"
