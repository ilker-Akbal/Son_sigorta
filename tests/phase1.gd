extends SceneTree
## Run with Godot --headless --path . --script res://tests/phase1.gd.

const Session = preload("res://sim/session.gd")
const Catalog = preload("res://sim/catalog.gd")
const GridGame = preload("res://sim/grid_game.gd")

var storage: DirAccess
var profile_path: String
var session: Session
var failures := PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	storage = DirAccess.create_temp("son-sigorta-phase1")
	if storage == null:
		push_error("Could not create an isolated save directory.")
		quit(1)
		return
	profile_path = storage.get_current_dir()
	session = Session.new(profile_path, "tr")
	_action("new")
	_economy_and_continuation()
	_cinar_shifts()
	_transfer()
	_market()
	_recovery()
	if failures.is_empty():
		print("Faz 1 simülasyonu ve kayıt işlemleri doğrulandı.")
	else:
		for problem in failures:
			push_error(problem)
	quit(0 if failures.is_empty() else 1)


func _economy_and_continuation() -> void:
	_expect(GridGame.order_pay(100, 0) == 100 and GridGame.order_pay(100, 2) == 200
		and GridGame.order_pay(100, 5) == 350 and GridGame.order_pay(1, 1) == 2, "100/200/350 pay and half-coin rounding.")
	_expect(session.game.generation() == 5 and session.game.state.ward.cash == 0, "New ward starts with basic equipment.")
	_action("line", "bakery")
	_steps(2)
	var initial: Dictionary = session.game.state.duplicate(true)
	session = Session.new(profile_path, "en")
	_expect(session.game.state == initial and session.game.state.ward.active.progress.bake == 2, "Mid-order reopen preserves clock, lines and progress.")
	_action("line", "bakery")
	_steps(1)
	_expect(session.game.state.ward.active.progress.bake == 2, "Cutting the bakery suspends the order.")
	_action("line", "bakery")
	_steps(4)
	_expect(session.game.state.ward.cash == 100 and session.game.state.ward.last_result.pay == 100, "First order pays 100.")
	session = Session.new(profile_path, "en")
	_expect(not session.apply("tick") and session.game.state.ward.cash == 100, "Reopening a paid order does not pay it again.")
	_interrupted_commit("upgrade", "generator")
	_action("upgrade", "generator")
	_expect(session.game.generation() == 6 and session.game.state.ward.cash == 0, "Buying the coil charges 100 and raises output to 6.")
	_expect(not session.apply("upgrade", "generator"), "The same upgrade cannot be bought twice.")
	print("Çınar: 2/6 sn’de devam, +100 ilk ödeme, 5 → 6 güç.")


func _cinar_shifts() -> void:
	_action("line", "tram")
	_action("milestone")
	_steps(5)
	_expect(session.game.grid().delivered == 6, "The coil powers apartments and tram during the trial.")
	_steps(5)
	_expect(session.game.state.ward.last_result.success, "The trial succeeds.")
	_action("upgrade", "rack")
	_action("line", "tram")
	_action("milestone")
	_steps(25)
	var failure: Dictionary = session.game.state.ward.last_result
	_expect(not failure.success and failure.pay == 0 and failure.progress.bake == 9, "A missed tram fails without payment; the bench completes the oven in 9 seconds.")
	_action("line", "tram")
	_action("milestone")
	_steps(5)
	_action("line", "bakery")
	_steps(5)
	_action("line", "bakery")
	_steps(1)
	_expect(session.game.grid().lines.bakery.status == "shed", "The evening demand overlap overloads the bakery feeder.")
	var without_tram := session.game.grid("tram")
	_expect(without_tram.lines.bakery.powered and session.game.state.ward.lines.tram, "Feeder forecast predicts the change without altering the circuit.")
	_steps(11)
	_expect(session.game.state.ward.last_result.success and session.game.state.ward.cash == 160, "Reprioritizing completes the evening contract and pays 160.")
	_expect(not session.game.transfer_offer().is_empty(), "Transfer is ready without an additional cash gate.")
	print("Çınar: kaçan kalkış 0 para, tekrar +160, tezgâhla fırın 9 sn.")


func _transfer() -> void:
	_action("language", "en")
	_action("motion")
	var before: Dictionary = session.game.state.duplicate(true)
	var offer := session.game.transfer_offer()
	_expect(before == session.game.state and offer.award == 2, "Preview is a read-only +2 offer.")
	_interrupted_commit("transfer")
	_action("transfer")
	_expect(not session.apply("transfer"), "Double confirmation does not credit transfer twice.")
	session = Session.new(profile_path, "tr")
	var profile: Dictionary = session.game.state.profile
	var ward: Dictionary = session.game.state.ward
	_expect(profile.prestige == 2 and profile.unspent == 2 and profile.completed == ["cinar"], "One transfer grants 2 total and 2 spendable prestige.")
	_expect(ward.id == "market" and ward.cash == 0 and ward.upgrades.is_empty() and ward.active.id == "starter", "Transfer opens a fresh Market Square.")
	_expect(profile.settings == before.profile.settings and not session.apply("transfer"), "Settings and transfer idempotence survive reopen.")
	print("Devir: +2 toplam ve harcanabilir prestij, Pazar Yeri’nde 0 kasa, dil ve ayarlar korundu.")


func _market() -> void:
	_action("plan")
	var profile: Dictionary = session.game.state.profile
	_expect(profile.unspent == 0 and profile.prestige == 2 and GridGame.multiplier(profile.prestige) == 2.0, "Plan spending preserves the earned income multiplier.")
	_expect(not session.apply("plan"), "The plan cannot be purchased twice.")
	_action("line", "bakery")
	_steps(6)
	_expect(session.game.state.ward.last_result.pay == 200 and session.game.state.ward.cash == 200, "The 100-base order pays 200 after spending prestige.")
	_action("install")
	_action("battery_mode", "charge")
	_steps(2)
	_expect(session.game.state.ward.battery.energy == 6, "Two charge ticks store 6 energy.")
	_action("battery_mode", "assist")
	_action("line", "tram")
	_action("milestone")
	_steps(12)
	_check_9_power()
	_steps(2)
	var empty_grid := session.game.grid()
	_expect(empty_grid.generation == 6 and empty_grid.delivered == 6 and empty_grid.discharge == 0
		and empty_grid.lines.bakery.status == "shed", "Empty battery stops supplying power.")
	_steps(6)
	_expect(not session.game.state.ward.last_result.success, "Partial charge is insufficient for the overlap goal.")
	_action("battery_mode", "charge")
	_expect(session.game.grid().charge == 3 and session.game.grid().discharge == 0, "Charge and assist are mutually exclusive.")
	_steps(8)
	_expect(session.game.state.ward.battery.energy == 24, "The battery stops charging at 24 energy.")
	_action("battery_mode", "assist")
	_action("milestone")
	_steps(13)
	var midpoint: Dictionary = session.game.state.duplicate(true)
	session = Session.new(profile_path, "tr")
	_expect(session.game.state == midpoint and midpoint.ward.battery.energy == 21
		and midpoint.ward.active.progress.overlap == 1, "Reopen keeps battery energy, dispatch mode, live tram window and goal progress.")
	_check_9_power()
	var replica := GridGame.new(Catalog.new())
	replica.state = midpoint.duplicate(true)
	for index in range(5):
		replica.step()
	_steps(5)
	var result: Dictionary = session.game.state.ward.milestone_result
	_expect(session.game.state == replica.state, "The same decisions produce the same result.")
	_expect(result.success and result.peak == 9 and result.battery_ticks == 6
		and result.pay == 300 and session.game.state.ward.battery.energy == 6, "Market rush serves 9 power for 6 seconds at a cost of 18 energy.")
	print("Pazar: plan sonrası 100 → 200, 6+3 → 9 güç; 24 → 6 E ve +300 ödeme. Boş batarya: +0 güç.")


func _check_9_power() -> void:
	var grid := session.game.grid()
	_expect(grid.generation == 6 and grid.demand == 9 and grid.delivered == 9 and grid.discharge == 3 and grid.charge == 0,
		"6 output + 3 battery serves 2 + 3 + 4 power.")
	for id in ["apartment", "bakery", "tram"]:
		_expect(grid.lines[id].powered, id + " is powered in the rush.")


func _recovery() -> void:
	var previous: Dictionary = session.game.state.duplicate(true)
	_action("line", "tram")
	var latest_path := session.store.slot_path(session.store.slot)
	var latest := FileAccess.open(latest_path, FileAccess.WRITE)
	latest.store_string("{\"version\":1,\"payload\":")
	latest.close()
	session = Session.new(profile_path, "tr")
	_expect(session.store.recovered and session.game.state == previous, "A truncated latest save recovers the previous healthy slot.")
	_expect(not session.apply("tick") and not session.apply("transfer") and session.game.state.ward.cash == 300,
		"Recovery does not duplicate payout or transfer.")
	_action("line", "bakery")
	_expect(not session.store.recovered, "The next normal transaction repairs the alternate slot.")
	print("Kurtarma: kesik son kayıt önceki sağlam duruma döndü; 2 prestij, 300 kasa.")


func _interrupted_commit(action: String, value: String = "") -> void:
	var before: Dictionary = session.game.state.duplicate(true)
	var destination := 1 if session.store.slot == 0 else 0
	var blocked_path := "%s.tmp-%d" % [session.store.slot_path(destination), OS.get_process_id()]
	_expect(DirAccess.make_dir_absolute(blocked_path) == OK, "Set up isolated write failure.")
	_expect(not session.apply(action, value) and session.save_error != OK and session.game.state == before,
		"An interrupted " + action + " rolls back the in-memory transaction.")
	_expect(DirAccess.remove_absolute(blocked_path) == OK, "Remove only the isolated empty test directory.")
	session = Session.new(profile_path, "tr")
	_expect(session.game.state == before, "An interrupted " + action + " leaves the previously saved state intact.")


func _steps(count: int) -> void:
	for index in range(count):
		_action("tick")


func _action(action: String, value: String = "") -> void:
	_expect(session.apply(action, value), "Action failed: %s %s" % [action, value])


func _expect(condition: bool, detail: String) -> void:
	if not condition:
		failures.append(detail)
