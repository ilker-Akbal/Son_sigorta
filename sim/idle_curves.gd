extends RefCounted
## Exact integer quotes for the open-ended part of the economy. Bounded
## decimal intervals keep long rational powers small without rounding rates
## at every level. A boundary straddle is resolved at higher precision.

const Money = preload("res://sim/idle_money.gd")
const FIRST_THREE := 462341326
const POINT_DENOMINATOR := 2145 # 7^4 - 4^4
const MILESTONE_STEP := 200
static var content: Dictionary = _read_content()
static var _series := {}

# The logarithmic table and extension below are for old V3 saves only.
static var _seed: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/idle_points.json"))
static var _extra := {}
static var _logs := {}


static func _read_content() -> Dictionary:
	var tables: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/idle.json"))
	tables.buildings.sort_custom(func(a, b): return a.progression_order < b.progression_order)
	return tables


static func price(index: int, level: int) -> String:
	return _term(index, level, true)


static func revenue(index: int, level: int, legacy := false) -> String:
	return _term(index, level, false, legacy)


static func _term(index: int, level: int, cost: bool, legacy := false) -> String:
	assert(level >= 200)
	var key := index * 3 + int(cost) + 2 * int(legacy)
	if not _series.has(key):
		_series[key] = _start(index, cost, legacy, 24)
	var seq: Dictionary = _series[key]
	var terms: Array = seq.terms
	while terms.size() <= level - 200:
		var low := _drop(seq.low, seq.digits)
		var high := _drop(seq.high, seq.digits)
		if low != high:
			seq = _start(index, cost, legacy, seq.digits * 2)
			_series[key] = seq
			terms = seq.terms
			continue
		# The price denominator always retains a factor of 5 after
		# cancellation. Its exact ceiling is therefore floor + 1.
		terms.append(Money.add(low, "1") if cost else low)
		# Preserve the fractional part through each doubling. Applying the
		# bonus after flooring the previous term loses income at level 400.
		if cost:
			_step(seq, 102, 2)
		else:
			var bonus := not legacy and terms.size() % MILESTONE_STEP == 0
			_step(seq, 10125 * (2 if bonus else 1), 4)
	return terms[level - 200]


static func _start(index: int, cost: bool, legacy: bool, digits: int) -> Dictionary:
	var row: Dictionary = content.buildings[index]
	var base := int(row.upgrade_price_by_current_level["1"])
	if not cost:
		var stages: Array = content.v3_income_milestones if legacy else content.income_milestones
		base = int(row.base_income_per_second) * int(stages.back().level) * int(stages.back().cumulative_multiplier)
	var scaled := str(base) + "0".repeat(digits)
	var seq := {"terms": [], "digits": digits, "low": scaled, "high": scaled}
	if cost:
		for i in 199:
			_step(seq, 108, 2)
	return seq


static func _step(seq: Dictionary, factor: int, places: int) -> void:
	seq.low = _drop(Money.mul(seq.low, factor), places)
	var upper := Money.mul(seq.high, factor)
	seq.high = _drop(upper, places)
	if upper.right(places).to_int():
		seq.high = Money.add(seq.high, "1")


static func _drop(value: String, digits: int) -> String:
	return value.left(-digits) if value.length() > digits else "0"


# F and T never pass through floating point or a machine-sized point balance.
# floor(sqrt(floor(sqrt(N)))) is the integer fourth root of N.
static func points(earned: String) -> String:
	if earned == "0":
		return "0"
	var scaled: String = Money.divmod_small(Money.mul(earned, POINT_DENOMINATOR), FIRST_THREE)[0]
	var bound := Money.add(scaled, "256")
	return Money.sub(_root(_root(bound, 0), 0), "4")


static func threshold(q: String) -> String:
	var shifted := Money.add(q, "4")
	var square := Money.mul_big(shifted, shifted)
	var offset := Money.sub(Money.mul_big(square, square), "256")
	var scaled := Money.mul(offset, FIRST_THREE)
	var split := Money.divmod_small(scaled, POINT_DENOMINATOR)
	return Money.add(split[0], "1") if split[1] else split[0]


static func v3_points(earned: String) -> int:
	var low := 0
	var high := _seed.size() - 1
	while Money.cmp(earned, _v3_threshold(high)) >= 0:
		low = high
		high *= 2
	while high > low + 1:
		var mid := (low + high) >> 1
		if Money.cmp(earned, _v3_threshold(mid)) >= 0:
			low = mid
		else:
			high = mid
	return low


static func _v3_threshold(q: int) -> String:
	if q < _seed.size():
		return _seed[maxi(0, q)]
	if not _extra.has(q):
		_extra[q] = _extend(q)
	return _extra[q]


# q > 4: T = ceil(10^(7 + sqrt(q))) - 10^8. Extract the root in
# base 100, then evaluate only the fractional power. All terms below
# are nonnegative and rounded down. No floating-point award decisions.
static func _extend(q: int) -> String:
	var integral := _root(str(q), 0).to_int()
	var exponent := integral + 7
	if integral * integral == q:
		return Money.sub("1" + "0".repeat(exponent), "100000000")
	var precision := exponent + 16
	while true:
		var fraction := Money._canonical(_root(str(q), precision).right(precision))
		var x := _drop(Money.mul_big(fraction, _ln10(precision)), precision)
		var term := "1" + "0".repeat(precision)
		var total := term
		var i := 1
		while term != "0":
			term = Money.divmod_small(_drop(Money.mul_big(x, term), precision), i)[0]
			total = Money.add(total, term)
			i += 1
		# Each log series loses < 2 units per term, the root < 1.
		# exp on [0,ln(10)] amplifies input error by at most 10.
		# The Taylor tail after a zero term is < 2 units. Use a loose
		# enclosure and increase precision if its floors differ.
		var upper := Money.add(total, str(100000 * (precision + i)))
		var floor_value := _drop(total, precision - exponent)
		if floor_value == _drop(upper, precision - exponent):
			return Money.sub(floor_value, "99999999")
		precision *= 2
	return "0"


static func _root(q: String, digits: int) -> String:
	var pairs := q
	if pairs.length() % 2:
		pairs = "0" + pairs
	pairs += "00".repeat(digits)
	var root := "0"
	var remainder := "0"
	for pos in range(0, pairs.length(), 2):
		remainder = Money._canonical(remainder + pairs.substr(pos, 2))
		var twenty := Money.mul(root, 20)
		for digit in range(9, -1, -1):
			var trial := Money.mul(Money.add(twenty, str(digit)), digit)
			if Money.cmp(remainder, trial) >= 0:
				remainder = Money.sub(remainder, trial)
				root = Money._canonical(root + str(digit))
				break
	return root


static func _ln10(places: int) -> String:
	if not _logs.has(places):
		# ln(10) = 3 ln(2) + ln(5/4) = 6 atanh(1/3) + 2 atanh(1/9).
		var total := "0"
		for divisor in [3, 9]:
			var power: String = Money.divmod_small("1" + "0".repeat(places), divisor)[0]
			var series := "0"
			var denom := 1
			while power != "0":
				series = Money.add(series, Money.divmod_small(power, denom)[0])
				power = Money.divmod_small(power, divisor * divisor)[0]
				denom += 2
			total = Money.add(total, Money.mul(series, 6 if divisor == 3 else 2))
		_logs[places] = total
	return _logs[places]
