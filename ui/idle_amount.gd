extends RefCounted
## Short labels are never used in transactions or prestige comparisons.

const Money = preload("res://sim/idle_money.gd")
const Words = preload("res://ui/words.gd")
const UNITS_TR := ["", "B", "Mn", "Mr", "Tn", "Ktr", "Kn", "Sks", "Spt"]
const UNITS_EN := ["", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp"]


static func full(value: String, words: Words) -> String:
	if "." in value:
		var parts := value.split(".")
		return full(parts[0], words) + ("," if words.language == "tr" else ".") + parts[1]
	var separator := "." if words.language == "tr" else ","
	for index in range(value.length() - 3, 0, -3):
		value = value.insert(index, separator)
	return value


static func short(value: String, words: Words) -> String:
	if "." in value:
		var whole := value.get_slice(".", 0)
		return full(value, words) if whole.length() <= 6 else short(whole, words)
	if value.length() <= 6:
		return full(value, words)
	var units := UNITS_TR if words.language == "tr" else UNITS_EN
	@warning_ignore("integer_division")
	var group := (value.length() - 1) / 3
	var count := value.length() - 3 * group
	var suffix: String = units[group] if group < units.size() else "e" + str(group * 3)
	var digits := value.substr(count, 2).trim_suffix("0").trim_suffix("0")
	var decimal := "," if words.language == "tr" else "."
	return value.left(count) + (decimal + digits if digits else "") + " " + suffix


static func rate(value: String, words: Words) -> String:
	return short(str(value), words) + words.text("idle_second")


static func duration(ms: float, words: Words) -> String:
	# Durations like 4000/3 ms are displayed as repeating fractions. The
	# production ledger keeps their exact numerator and denominator.
	var value := str(floorf(ms) / 1000.0).trim_suffix(".0")
	if ms != floorf(ms):
		value += "…"
	if words.language == "tr":
		value = value.replace(".", ",")
	return value + " " + words.text("idle_sec")


static func wait_time(missing: String, production: String, words: Words) -> String:
	if production == "0" or missing == "0":
		return ""
	# Only the estimate uses leading digits. A real payout requires a finished cycle.
	var exponent := maxi(0, missing.length() - 12) - maxi(0, production.length() - 12)
	var seconds := missing.left(12).to_float() / production.left(12).to_float() * pow(10.0, clampi(exponent, -22, 24))
	if seconds > 86400 * 99999:
		return "> 99 999 " + words.text("idle_day")
	for unit in [[86400, "day"], [3600, "hour"], [60, "min"], [1, "sec"]]:
		if seconds >= unit[0] or unit[0] == 1:
			return "≈ %s %s" % [ceili(seconds / unit[0]), words.text("idle_" + unit[1])]
	return ""
