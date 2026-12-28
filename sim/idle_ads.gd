extends RefCounted
## Only the native mailbox is authoritative. An intent, presentation or
## dismissal can never grant a reward. Commit the grant before removing it
## from the durable platform mailbox.
signal banner_changed(height: int)
signal notice(key: String)
signal earned(placement: String)
signal consent_changed

const Session = preload("res://sim/idle_session.gd")
const Ledger = preload("res://sim/iap_ledger.gd")
const Money = preload("res://sim/idle_money.gd")
const TYPES = ["income", "production", "cash"]
var game: Session
var bridge: Object
var privacy_required := false
var rng := RandomNumberGenerator.new()
var flow := ""
var _placement := ""
var _retry := {}
var _banner := false
var _height := 0
var _reserved := false
var banner_bottom := 0
var _retry_at := 0
var rules: Dictionary


func _init(session: Session) -> void:
	game = session
	rules = game.data.ads
	if Engine.has_singleton("SonAds"):
		bridge = Engine.get_singleton("SonAds")
	elif ClassDB.class_exists("SonAds"):
		bridge = ClassDB.instantiate("SonAds")


func start() -> void:
	if bridge:
		bridge.start()
		sync_banner()


func removed() -> bool:
	return Ledger.owns(game.state.shop, Ledger.REMOVE_ADS)


func sync_banner() -> void:
	var wanted := bridge != null and not removed() and flow != "store" and not game.damaged
	if _banner != wanted:
		_banner = wanted
		bridge.set_banner(wanted)
	# A cached native view can reappear after a verified refund without
	# another sizing callback. Keep the last known geometry across removal.
	if removed() and _reserved:
		_reserved = false
		banner_changed.emit(0)
	elif wanted and not _reserved and _height > 0:
		_reserved = true
		banner_changed.emit(_height)


func set_store(active: bool, now: int) -> void:
	if active and flow == "":
		game.native_open(now)
		flow = "store"
	elif not active and flow == "store":
		game.native_close(now)
		flow = ""
	sync_banner()


func privacy() -> void:
	if bridge and flow == "" and privacy_required:
		bridge.privacy_options()


func _ready(kind: String) -> bool:
	return bridge != null and flow == "" and not game.native_active and not game.damaged and bridge.ready_for(kind)


func _eligible(kind: String) -> bool:
	var a: Dictionary = game.state.ads
	if a.active_ms - a.last_reward_ms < int(rules.offers.global_min_seconds_between_rewarded) * 1000:
		return false
	if kind == "cash":
		return a.active_ms - a.last_cash_ms >= int(rules.offers.cash_cooldown_active_seconds) * 1000 and game.cash_quote() != "0"
	if kind == "offline":
		return not a.offline.is_empty() and not a.offline.dismissed and not a.offline.claimed and a.offline.amount != "0"
	return kind in TYPES and a[kind + "_ms"] == 0


func _schedule(a: Dictionary) -> void:
	var range_s: Array = rules.offers.spawn_interval_active_seconds
	a.next_ms = a.active_ms + rng.randi_range(int(range_s[0]), int(range_s[1])) * 1000


func bubble(allow_spawn: bool) -> String:
	if not bridge:
		return ""
	var a: Dictionary = game.state.ads
	if a.next_ms == 0:
		_schedule(a)
	if not a.bubble.is_empty():
		var kind: String = a.bubble.placement
		if a.active_ms >= a.bubble.until_ms or not _eligible(kind):
			a.bubble = {}
		else:
			return kind if _ready(kind) else ""
	if not allow_spawn or not a.tutorial or a.active_ms < maxi(a.next_ms, int(rules.offers.first_eligible_active_seconds) * 1000):
		return ""
	for i in TYPES.size():
		var index: int = (a.rotation + i) % TYPES.size()
		var kind: String = TYPES[index]
		if _eligible(kind) and _ready(kind):
			a.bubble = {"placement": kind, "until_ms": a.active_ms + int(rules.offers.visibility_active_seconds) * 1000}
			a.rotation = (index + 1) % TYPES.size()
			_schedule(a)
			return kind
	return ""


func quote(kind: String) -> Dictionary:
	if not _eligible(kind) or not _ready(kind):
		return {}
	var a: Dictionary = game.state.ads
	if kind != "offline" and (a.bubble.get("placement") != kind or a.active_ms >= a.bubble.until_ms):
		return {}
	var amount := "0"
	var duration := 0
	match kind:
		"cash": amount = game.cash_quote()
		"offline": amount = a.offline.amount
		_: duration = int(rules[kind + "_reward"].active_seconds) * 1000
	return {"profile_id": a.profile_id, "placement": kind, "amount": amount, "duration_ms": duration,
		"period": a.offline.id if kind == "offline" else ""}


func accept(offer: Dictionary, now: int) -> bool:
	if offer.is_empty():
		return false
	game.tick(now)
	var kind: String = offer.placement
	var current := quote(kind)
	if current.is_empty() or offer.profile_id != current.profile_id or current.period != offer.period:
		return false
	if not game.native_open(now):
		return false
	var candidate := game.state.duplicate(true)
	var id := game._new_id()
	var record := offer.duplicate()
	record.offer_id = id
	candidate.ads.pending[id] = record
	if kind == "offline":
		candidate.ads.offline.dismissed = true
	else:
		candidate.ads.bubble = {}
	if not game.commit(candidate):
		game.native_close(now)
		return false
	flow = id
	_placement = kind
	if bridge.show_ad(kind, id, offer.profile_id):
		return true
	_close(id, now, true)
	return false


func dismiss_offline() -> bool:
	if game.state.ads.offline.is_empty() or game.state.ads.offline.dismissed:
		return true
	var candidate := game.state.duplicate(true)
	candidate.ads.offline.dismissed = true
	return game.commit(candidate)


func transition(reason: String, now: int) -> bool:
	if reason not in ["reset", "monument"] or removed() or not _ready("interstitial"):
		return false
	var a: Dictionary = game.state.ads
	var limits: Dictionary = rules.interstitial
	if (a.active_ms < int(limits.first_eligible_active_seconds) * 1000
		or a.active_ms - a.last_interstitial_ms < int(limits.min_active_seconds_between) * 1000
		or a.active_ms - a.last_reward_ms < int(limits.min_seconds_after_rewarded) * 1000):
		return false
	if not game.native_open(now):
		return false
	flow = game._new_id()
	_placement = "interstitial"
	if not bridge.show_ad(_placement, flow, a.profile_id):
		_close(flow, now, true)
		return false
	return true


func poll(now: int) -> void:
	if not bridge:
		return
	var events: Variant = JSON.parse_string(bridge.poll_events())
	if not events is Array:
		return
	for event: Dictionary in events:
		var id: String = event.get("offer_id", "")
		var placement: String = event.get("placement", "")
		match event.get("type"):
			"banner":
				var px := maxi(int(event.height), 0)
				var bottom := maxi(int(event.get("bottom", 0)), 0)
				if px != _height or bottom != banner_bottom:
					banner_bottom = bottom
					_height = px
					if not removed():
						_reserved = px > 0
						banner_changed.emit(px)
			"consent":
				privacy_required = event.get("required", false)
				consent_changed.emit()
			"reward":
				if id != "" and event.get("profile_id") == game.state.ads.profile_id:
					_retry[id] = event
			"opened":
				if placement in ["privacy", "banner"] and not flow:
					flow = "privacy"
					game.native_open(now)
				elif placement == "interstitial" and id == flow:
					game.state.ads.last_interstitial_ms = game.state.ads.active_ms
					game.commit(game.state)
			"closed", "failed":
				_close("privacy" if placement in ["privacy", "banner"] else id, now, event.type == "failed")
	if now >= _retry_at and not _retry.is_empty():
		game.tick(now)
		for id in _retry.keys():
			if _claim(_retry[id]):
				_retry.erase(id)
				bridge.ack_reward(id)
			else:
				_retry_at = now + 1500


func _close(id: String, now: int, failed: bool) -> void:
	if not id or id != flow:
		return
	game.native_close(now)
	flow = ""
	if failed and _placement in TYPES + ["offline"]:
		notice.emit("idle_no_ad")
	_placement = ""


func _claim(event: Dictionary) -> bool:
	var id: String = event.offer_id
	var a: Dictionary = game.state.ads
	if a.claimed.has(id):
		return game.commit(game.state)
	var record: Dictionary = a.pending.get(id, {})
	if record.is_empty() or event.profile_id != record.profile_id or event.placement != record.placement:
		return false
	var candidate := game.state.duplicate(true)
	var ads: Dictionary = candidate.ads
	match record.placement:
		"income", "production":
			if ads[record.placement + "_ms"] > 0:
				return false
			ads[record.placement + "_ms"] = record.duration_ms
		"cash", "offline":
			candidate.balance = Money.add(candidate.balance, record.amount)
			if record.placement == "cash":
				ads.last_cash_ms = ads.active_ms
			elif ads.offline.get("id") == record.period:
				ads.offline.claimed = true
		_: return false
	ads.last_reward_ms = ads.active_ms
	ads.pending.erase(id)
	ads.claimed[id] = true
	if not game.commit(candidate):
		return false
	earned.emit(record.placement)
	# Retain native evidence until either slot can recover the reward.
	return game.commit(game.state)
