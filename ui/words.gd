extends RefCounted

var language := "tr"
var entries: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/strings.json"))


static func device_language() -> String:
	return "tr" if OS.get_locale_language() == "tr" else "en"


func text(key: String, fields: Dictionary = {}) -> String:
	assert(entries.has(key), "Missing text: " + key)
	return str(entries[key][0 if language == "tr" else 1]).format(fields)


func factor(number: float) -> String:
	var value := "%.2f" % number
	return value.replace(".", ",") if language == "tr" else value


func feeder(id: String, branch: Dictionary) -> String:
	var label := text("feeder_load", {"line": feeder_mark(id), "load": branch.request, "cap": branch.capacity})
	return "▲ " + label if branch.request > branch.capacity else label


static func feeder_mark(id: String) -> String:
	return "● A" if id == "A" else "■ B"


static func service_mark(status: String) -> String:
	return {"off": "−", "idle": "○", "online": "✓", "shed": "▲"}[status]


func service(line: Dictionary) -> String:
	return service_mark(line.status) + " " + text("on" if line.status == "online" else line.status)


func loss_reason(line: Dictionary, battery: Dictionary) -> String:
	if line.reason == "capacity":
		return text("line_capacity_cause", {"line": line.feeder})
	if line.reason == "supply":
		return text("line_empty_cause" if battery.installed and battery.mode == "assist" and battery.energy == 0 else "line_supply_cause")
	return ""
