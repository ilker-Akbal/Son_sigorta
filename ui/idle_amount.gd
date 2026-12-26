extends RefCounted
## Short labels are never used in transactions or prestige comparisons.

const Money = preload("res://sim/idle_money.gd")
const Words = preload("res://ui/words.gd")
const UNITS_TR := ["", "B", "Mn", "Mr", "Tn", "Ktr", "Kn", "Sks", "Spt"]
const UNITS_EN := ["", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp"]


static func full(value: String, words: Words) -> String:
	var separator := "." if words.language == "tr" else ","
	for index in range(value.length() - 3, 0, -3):
		value = value.insert(index, separator)
	return value


static func short(value: String, words: Words) -> String:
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


static func rate(value: int, words: Words) -> String:
	return short(str(value), words) + words.text("idle_second")


static func wait_time(missing: String, production: int, words: Words) -> String:
	if production <= 0 or missing == "0":
		return ""
	var result := Money.divmod_small(missing, production)
	var seconds: String = Money.add(result[0], "1") if result[1] else result[0]
	if seconds.length() > 9:
		return "≈ " + short(Money.divmod_small(seconds, 86400)[0], words) + " " + words.text("idle_day")
	var total := seconds.to_int()
	for unit in [[86400, "day"], [3600, "hour"], [60, "min"], [1, "sec"]]:
		if total >= unit[0]:
			var n := ceili(float(total) / unit[0])
			return "≈ %s %s" % [n, words.text("idle_" + unit[1])]
	return ""
