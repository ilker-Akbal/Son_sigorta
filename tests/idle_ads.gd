extends SceneTree
## Controller contract tests only. No store purchase, SDK display or ad traffic.
## Godot --headless --path . --script res://tests/idle_ads.gd

const Session = preload("res://sim/idle_session.gd")
const Controller = preload("res://sim/idle_ads.gd")
const Ledger = preload("res://sim/iap_ledger.gd")
const Money = preload("res://sim/idle_money.gd")
const START := 1800000000000

class Mailbox:
	extends RefCounted
	var started := false
	var banner := false
	var requests := 0
	var ready := true
	var show_ok := true
	var presentations: Array[Dictionary] = []
	var events: Array[Dictionary] = []
	var acknowledgements: Array[String] = []

	func start() -> void:
		started = true

	func set_banner(enabled: bool) -> void:
		banner = enabled

	func privacy_options() -> void:
		requests += 1

	func ready_for(_kind: String) -> bool:
		return started and ready

	func show_ad(kind: String, offer: String, profile: String) -> bool:
		presentations.append({"placement": kind, "offer_id": offer, "profile_id": profile})
		return show_ok

	func send(kind: String, changes := {}) -> void:
		var event: Dictionary = presentations.back().duplicate()
		event.type = kind
		event.merge(changes, true)
		events.append(event)

	func poll_events() -> String:
		var encoded := JSON.stringify(events)
		events.clear()
		return encoded

	func ack_reward(offer: String) -> void:
		acknowledgements.append(offer)


var game: Session
var ads: Controller
var bridge: Mailbox
var grants: Array[String] = []
var heights: Array[int] = []
var now: int
var profile: String
var failures := PackedStringArray()


func _initialize() -> void:
	var storage := DirAccess.create_temp("idle-ads-")
	if not storage:
		quit(1)
		return
	var path := storage.get_current_dir()
	_scheduling(path.path_join("schedule"))
	_boosts(path.path_join("boosts"))
	_cash(path.path_join("cash"))
	_retry(path.path_join("retry"))
	_offline(path.path_join("offline"))
	_transitions(path.path_join("transitions"))
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("Idle ads controller passed with an isolated mailbox. Rotation, no-fill, clocks, 4 rewards, delayed and repeated delivery, write retry, offline, consent, interstitials and removal.")
	quit(0 if failures.is_empty() else 1)


func _expect(condition: bool, detail: String) -> void:
	if not condition:
		failures.append(detail)


func _attach() -> void:
	ads = Controller.new(game)
	ads.bridge = bridge
	ads.rng.seed = 32
	ads.earned.connect(func(kind: String): grants.append(kind))
	ads.banner_changed.connect(func(height: int): heights.append(height))
	ads.start()


func _setup(path: String) -> void:
	now = START
	profile = path
	game = Session.new(path, "tr", now)
	bridge = Mailbox.new()
	grants.clear()
	heights.clear()
	_expect(game.buy("bakery", now), "Free connection")
	_attach()
	_expect(bridge.started and bridge.banner, "Adapter startup")
	_expect(ads.bubble(true) == "" and game.state.ads.next_ms >= 120000 and game.state.ads.next_ms <= 180000, "Seeded first offer delay")


func _advance(ms: int) -> void:
	now += ms
	game.tick(now)


func _reload() -> void:
	game = Session.new(profile, "tr", now)
	_expect(not game.damaged and game.save_error == OK, "Profile reload")
	_attach()


func _first(path: String, rotation := 0) -> void:
	_setup(path)
	_advance(180000)
	_expect(game.buy("bakery", now), "First level upgrade")
	game.state.ads.rotation = rotation
	_expect(ads.bubble(true) == Controller.TYPES[rotation], "Eligible reward " + Controller.TYPES[rotation])


func _scheduling(path: String) -> void:
	_setup(path)
	var unsupported := Controller.new(game)
	unsupported.bridge = null
	unsupported.start()
	_expect(not unsupported.transition("reset", now) and unsupported.bubble(true) == "" and unsupported.quote("income").is_empty(), "Unsupported platform has no native grants")
	bridge.events.append({"type": "banner", "height": 135})
	bridge.events.append({"type": "banner", "height": 135})
	bridge.events.append({"type": "consent", "required": true})
	ads.poll(now)
	ads.privacy()
	_expect(ads.privacy_required and bridge.requests == 1 and heights == [135], "Privacy re-entry and stable measured banner")
	bridge.events.append({"type": "opened", "placement": "privacy"})
	ads.poll(now)
	_advance(10000)
	_expect(game.state.ads.active_ms == 0 and ads.flow == "privacy", "Consent modal freezes reward clock")
	bridge.events.append({"type": "closed", "placement": "privacy"})
	ads.poll(now)
	_advance(119999)
	_expect(ads.bubble(true) == "", "First 120 seconds")
	_advance(60001)
	_expect(ads.bubble(true) == "", "No offer before tutorial")
	_expect(game.buy("bakery", now), "Complete tutorial")
	bridge.ready = false
	_expect(ads.bubble(true) == "" and ads.quote("income").is_empty(), "No-fill hides offer")
	bridge.ready = true
	_expect(ads.bubble(false) == "" and ads.bubble(true) == "income", "Only spawn on clear play area")
	var quote := ads.quote("income")
	bridge.ready = false
	_expect(not ads.accept(quote, now) and bridge.presentations.is_empty(), "No-fill at confirmation")
	bridge.ready = true
	_advance(44999)
	_expect(ads.bubble(true) == "income", "Offer lasts 45 active seconds")
	_advance(1)
	_expect(ads.bubble(true) == "" and not ads.accept(quote, now), "Expired quote rejected")
	_advance(135000)
	_expect(ads.bubble(true) == "production", "Rotate to production after skip")
	bridge.show_ok = false
	_expect(not ads.accept(ads.quote("production"), now) and ads.flow == "" and not game.native_active, "Failed native presentation is unlocked")
	_expect(grants.is_empty() and game.state.ads.production_ms == 0, "No reward on failure")


func _boosts(path: String) -> void:
	_first(path)
	_advance(44999)
	var quote := ads.quote("income")
	_expect(quote.duration_ms == 300000 and ads.accept(quote, now), "Accept before expiry")
	_expect(not ads.accept(quote, now) and not ads.transition("reset", now), "No overlapping presentation")
	bridge.send("opened")
	ads.poll(now)
	_advance(62000)
	_expect(game.state.ads.active_ms == 224999 and game.state.ads.income_ms == 0, "Shown is not earned")
	bridge.send("reward")
	bridge.send("closed")
	ads.poll(now)
	_expect(game.state.ads.income_ms == 300000 and grants == ["income"] and not game.native_active, "Full boost survives overlay")
	_advance(59999)
	_expect(not ads._eligible("production"), "Global one-minute reward spacing")
	_advance(1)
	_expect(ads._eligible("production") and not ads._eligible("income"), "Different reward eligible, no same-type stack")
	_advance(80000)
	_expect(ads.bubble(true) == "production" and ads.accept(ads.quote("production"), now), "Second type overlaps")
	bridge.send("closed")
	ads.poll(now)
	_expect(game.state.ads.production_ms == 0 and grants == ["income"], "Close alone awards nothing")
	_reload()
	_expect(game.state.ads.income_ms == 160000 and game.state.ads.production_ms == 0, "No reset and no inferred callback on restart")
	bridge.send("reward", {"profile_id": "other"})
	ads.poll(now)
	_expect(game.state.ads.production_ms == 0, "Reject another profile")
	bridge.send("reward", {"placement": "cash"})
	ads.poll(now)
	_expect(game.state.ads.production_ms == 0 and grants == ["income"], "Reject placement mismatch")
	_advance(1500)
	bridge.send("reward")
	ads.poll(now)
	_expect(game.state.ads.production_ms == 300000 and game.rate() == Money.mul(game.permanent_rate(), 4), "Late callback after close and restart, two boosts")
	_advance(1000)
	bridge.send("reward")
	ads.poll(now)
	_expect(grants == ["income", "production"] and game.state.ads.production_ms == 299000, "Duplicate cannot refill timer")
	ads.set_store(true, now)
	_expect(not bridge.banner and ads.flow == "store" and not ads.transition("monument", now), "Store keeps automatic ads out")
	_advance(5000)
	ads.set_store(false, now)
	_expect(bridge.banner and game.state.ads.production_ms == 299000, "Store overlay freezes active time")


func _cash(path: String) -> void:
	_first(path, 2)
	var quote := ads.quote("cash")
	_expect(quote.amount == "35" and ads.accept(quote, now), "Quote 10 percent before watching")
	_advance(60000)
	var before: String = game.state.balance
	var eligible: String = game.state.earned
	_expect(game.cash_quote() != quote.amount, "Cash changed during overlay")
	bridge.send("reward")
	bridge.send("reward")
	bridge.send("closed")
	ads.poll(now)
	_expect(game.state.balance == Money.add(before, "35") and game.state.earned == eligible and grants == ["cash"], "Fixed accepted amount, no extra prestige")
	_reload()
	bridge.send("reward")
	ads.poll(now)
	_expect(game.state.balance == Money.add(before, "35") and grants == ["cash"], "No repeated cash across restart")
	_advance(599999)
	_expect(not ads._eligible("cash"), "Cash cooldown just before ten minutes")
	_advance(1)
	_expect(ads._eligible("cash"), "Cash cooldown ends at ten minutes")


func _retry(path: String) -> void:
	_first(path, 2)
	_expect(ads.accept(ads.quote("cash"), now), "Durable pending cash")
	var id := ads.flow
	var before: String = game.state.balance
	var blocked := "%s.tmp-%d" % [game.store.slot_path(1 - game.store.slot), OS.get_process_id()]
	_expect(DirAccess.make_dir_absolute(blocked) == OK, "Block atomic slot write")
	bridge.send("closed")
	bridge.send("reward")
	ads.poll(now)
	_expect(game.state.balance == before and game.state.ads.pending.has(id) and grants.is_empty() and bridge.acknowledgements.is_empty(), "No delivery or acknowledgement until durable")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Unblock slot")
	_advance(1500)
	ads.poll(now)
	_expect(game.state.balance == Money.add(before, "35") and game.state.ads.claimed.has(id) and bridge.acknowledgements == [id], "Retry retained callback after interrupted write")
	var latest := FileAccess.open(game.store.slot_path(game.store.slot), FileAccess.WRITE)
	latest.store_string("{")
	latest.close()
	_reload()
	_expect(game.store.recovered and game.state.ads.claimed.has(id) and game.state.balance == Money.add(before, "35"), "Either slot recovers acknowledged grant")


func _offline(path: String) -> void:
	_setup(path)
	now += 60000
	_reload()
	var period: String = game.state.ads.offline.id
	_expect(game.offline_gain == "120" and game.state.earned == "120" and game.state.balance == "120", "Base offline credit")
	bridge.ready = false
	_expect(ads.quote("offline").is_empty() and game.state.balance == "120", "No-fill keeps base")
	bridge.ready = true
	var quote := ads.quote("offline")
	_expect(quote.period == period and quote.amount == "120" and ads.accept(quote, now), "Offer tied to one absence")
	bridge.send("closed")
	ads.poll(now)
	_expect(game.state.balance == "120" and ads.quote("offline").is_empty(), "Cancellation cannot remove base or reopen the offer")
	_reload()
	_expect(game.state.ads.offline.id == period and game.state.balance == "120" and game.offline_gain == "0", "Same period no second base")
	bridge.send("reward")
	ads.poll(now)
	bridge.send("reward")
	ads.poll(now)
	_expect(game.state.ads.offline.claimed and game.state.balance == "240" and game.state.earned == "120", "Exactly B + B, second B direct only")
	_advance(60000)
	now += 60000
	_reload()
	_expect(game.state.ads.offline.id != period and not ads.accept(quote, now), "Stale period cannot claim the next absence")
	_expect(ads.dismiss_offline() and ads.quote("offline").is_empty(), "Continue dismisses optional offer")


func _transitions(path: String) -> void:
	_setup(path)
	_advance(299999)
	_expect(not ads.transition("reset", now), "Five-minute initial grace")
	_advance(1)
	bridge.ready = false
	_expect(not ads.transition("monument", now), "Skip unready transition")
	bridge.ready = true
	ads.poll(now)
	for reason in ["upgrade", "launch", "resume", "close", "offline", "quit"]:
		_expect(not ads.transition(reason, now), "No interstitial on " + reason)
	_expect(bridge.presentations.is_empty(), "No late deferred presentation")
	_expect(ads.transition("reset", now) and not ads.transition("reset", now), "Exactly one at eligible transition")
	bridge.send("opened")
	bridge.send("closed")
	ads.poll(now)
	_advance(239999)
	_expect(not ads.transition("monument", now), "Four active minutes between interstitials")
	_advance(1)
	game.state.ads.last_reward_ms = game.state.ads.active_ms - 119999
	_expect(not ads.transition("monument", now), "Two active minutes after reward")
	_advance(1)
	_expect(ads.transition("monument", now), "Eligible monument transition")
	bridge.send("opened")
	bridge.send("closed")
	ads.poll(now)
	bridge.events.append({"type": "banner", "height": 150})
	ads.poll(now)
	var receipt := "fixture".sha256_text()
	game.state.shop.receipts[receipt] = {"sku": Ledger.REMOVE_ADS, "market": "test", "present": true, "revoked": false}
	_expect(game.commit(game.state), "Save fixture entitlement")
	ads.sync_banner()
	_expect(ads.removed() and not bridge.banner and heights == [150, 0], "Remove Ads hides banner immediately")
	_advance(240000)
	_reload()
	bridge.events.append({"type": "banner", "height": 150})
	ads.poll(now)
	_expect(ads.removed() and not bridge.banner and not ads.transition("reset", now) and heights == [150, 0], "Entitlement persists, no automatic full-screen or stale banner")
	_expect(game.buy("bakery", now) and ads.bubble(true) == "income" and ads.accept(ads.quote("income"), now), "Optional rewards stay available")
	_expect(game.state.ads.income_ms == 0, "No free boost for Remove Ads")
	bridge.send("reward")
	bridge.send("closed")
	ads.poll(now)
	_expect(game.state.ads.income_ms == 300000 and grants == ["income"], "Opt-in callback remains required")
	game.state.shop.receipts[receipt].revoked = true
	game.state.shop.receipts[receipt].present = false
	ads.sync_banner()
	_expect(bridge.banner and heights == [150, 0, 150], "Refund restores geometry even with cached native view")
