extends SceneTree
## This file lives outside the staging allowlist. Only the host's isolated
## simulator data container receives the generated advanced-city fixture.

const Session = preload("res://sim/idle_session.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not args[0].is_absolute_path():
		quit(2)
		return
	var now := int(Time.get_unix_time_from_system() * 1000)
	if args[1] in ["tr", "en"]:
		quit(0 if _fixture(args[0], args[1], now - 60000) else 1)
		return
	# Read through the actual validator without advancing the simulator clock.
	var validator := Session.new(OS.get_environment("SON_SIGORTA_TEST_SAVE_DIR"), "tr", now)
	var source := Session.SaveStore.new(args[0], validator._valid_snapshot, validator._reject_legacy)
	var state := source.load_latest()
	if state.is_empty() or state.idle_version != Session.VERSION or state.districts.cinar.levels.bakery < 1:
		push_error("Expected a connected bakery in an idle save.")
		quit(1)
		return
	print(JSON.stringify({"phase": args[1], "version": state.idle_version, "sequence": source.sequence,
		"bakery": state.districts.cinar.levels.bakery, "balance": state.balance,
		"reward_claims": state.ads.claimed.size(), "monuments": state.monuments}))
	quit(0 if args[1] != "reward" or state.ads.claimed.size() == 1 else 1)


func _fixture(directory: String, language: String, now: int) -> bool:
	var game := Session.new(directory, language, now)
	if game.store.sequence != 0 or game.damaged:
		return false
	var snapshot := game.state.duplicate(true)
	for region in ["cinar", "market"]:
		for id in snapshot.districts[region].levels:
			snapshot.districts[region].levels[id] = 200 if region == "cinar" else 55
	snapshot.centre = game.data.centre.ordinary_next_upgrade_prices.size()
	snapshot.balance = "65000000000"
	snapshot.earned = "130000000000000"
	snapshot.claimed = "23"
	snapshot.unspent = "23"
	snapshot.prestige_unlocked = true
	snapshot.settings.large_text = language == "en"
	snapshot.ads.active_ms = 175000
	snapshot.ads.next_ms = 170000
	game._latch_progress(snapshot)
	if not game.commit(snapshot) or not game.build_monument("cinar", now):
		push_error("Cannot prepare the isolated idle fixture.")
		return false
	print("Generated isolated V3.2 city, Cinar monument, 23 points, ", language)
	return true
