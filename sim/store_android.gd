extends "res://sim/store_provider.gd"
## The Play token stays in memory. Only the verifier's store-derived result can reach the ledger.

const Client = preload("res://addons/GodotGooglePlayBilling/BillingClient.gd")
# A release review must provide an authenticated HTTPS verifier and enable checkout together.
const VERIFY_URL := ""
const CHECKOUT_APPROVED := false

var _client: Client
var _kinds: Dictionary
var _offers := {}
var _launch := ""
var _checking := {}
var _finishing := {}
var _acknowledged := {}
var _settled := {}
var _reconnect: Timer


func start(kinds: Dictionary) -> void:
	market = "android"
	_kinds = kinds
	supported = CHECKOUT_APPROVED and VERIFY_URL.begins_with("https://") and Engine.has_singleton("GodotGooglePlayBilling")
	if not supported:
		return
	_client = Client.new()
	add_child(_client)
	_reconnect = Timer.new()
	_reconnect.one_shot = true
	_reconnect.wait_time = 5
	add_child(_reconnect)
	_reconnect.timeout.connect(_connect_if_needed)
	_client.connected.connect(_connected)
	_client.disconnected.connect(_offline)
	_client.connect_error.connect(func(_code: int, _msg: String) -> void: _offline())
	_client.query_product_details_response.connect(_products)
	_client.on_purchase_updated.connect(_purchases.bind(false))
	_client.query_purchases_response.connect(_purchases.bind(true))
	_client.consume_purchase_response.connect(_finished)
	_client.acknowledge_purchase_response.connect(_finished)
	_connect_if_needed()


func _connect_if_needed() -> void:
	if _client and _client.get_connection_state() == Client.ConnectionState.DISCONNECTED:
		_client.start_connection()


func _connected() -> void:
	checkout = CHECKOUT_APPROVED and VERIFY_URL.begins_with("https://")
	_reconnect.wait_time = 5
	store_event.emit({"event": "ready", "market": market, "checkout": checkout})
	refresh()
	restore()


func _offline() -> void:
	checkout = false
	_offers.clear()
	_finishing.clear()
	store_event.emit({"event": "status", "state": "offline"})
	if _reconnect and _reconnect.is_stopped():
		_reconnect.start()
		_reconnect.wait_time = minf(60.0, _reconnect.wait_time * 2)


func refresh() -> void:
	if _client and _client.is_ready():
		_client.query_product_details(PackedStringArray(_kinds.keys()), Client.ProductType.INAPP)
	else:
		_offline()


func _products(response: Dictionary) -> void:
	if response.get("response_code") != Client.BillingResponseCode.OK:
		_offline()
		return
	_offers.clear()
	var prices := {}
	checkout = CHECKOUT_APPROVED and VERIFY_URL.begins_with("https://")
	for item: Dictionary in response.get("product_details", []):
		if not _kinds.has(item.product_id) or item.product_type != "inapp":
			continue
		var options: Variant = item.get("one_time_purchase_offer_details_list")
		if not options is Array:
			continue
		for offer: Dictionary in options:
			if offer.get("offer_id") != null or offer.get("rental_details") != null:
				continue
			var label: Variant = offer.get("formatted_price")
			if int(offer.get("price_amount_micros", 0)) <= 0 or not label is String or label.strip_edges().is_empty():
				continue
			var option: Variant = offer.get("purchase_option_id")
			_offers[item.product_id] = str(option) if option != null else ""
			prices[item.product_id] = label
			break
	store_event.emit({"event": "catalog", "prices": prices})


func buy(sku: String, intent: String) -> void:
	if not checkout or not _offers.has(sku) or not _client.is_ready():
		store_event.emit({"event": "status", "state": "unavailable", "intent": intent})
		return
	_launch = intent
	_client.set_obfuscated_account_id(installation.sha256_text())
	_client.set_obfuscated_profile_id(intent)
	var result := _client.purchase(sku, _offers[sku])
	if result.get("response_code") != Client.BillingResponseCode.OK:
		_result_code(result.get("response_code", -1), false)


func _result_code(code: int, query: bool) -> void:
	var state := "cancelled" if code == Client.BillingResponseCode.USER_CANCELED else "failed"
	if code in [-1, 2, 12, 7]:
		state = "offline" if code != 7 else "pending"
	store_event.emit({"event": "status", "state": state, "intent": "" if query else _launch})
	if not query:
		_launch = ""
	if code == Client.BillingResponseCode.ITEM_ALREADY_OWNED and not query:
		restore()


func _purchases(response: Dictionary, query: bool) -> void:
	if response.get("response_code") != Client.BillingResponseCode.OK:
		_result_code(response.get("response_code", -1), query)
		return
	var active := []
	for item: Dictionary in response.get("purchases", []):
		if item.get("package_name") != "com.sonsigorta.game" or item.get("quantity") != 1 or item.product_ids.size() != 1:
			continue
		var sku: String = item.product_ids[0]
		var token: String = item.purchase_token
		if not _kinds.has(sku) or token.is_empty():
			continue
		if item.purchase_state == Client.PurchaseState.PENDING:
			var intent := _launch if not query else ""
			var details: Variant = JSON.parse_string(item.original_json) if item.has("original_json") else null
			if details is Dictionary and details.get("obfuscatedProfileId") is String:
				intent = details.obfuscatedProfileId
			store_event.emit({"event": "status", "state": "pending", "intent": intent})
			continue
		if item.purchase_state != Client.PurchaseState.PURCHASED:
			continue
		active.append(token)
		if _kinds[sku] == "non_consumable":
			_acknowledged[token] = item.is_acknowledged
		if VERIFY_URL.begins_with("https://"):
			_verify(token, sku)
		else:
				store_event.emit({"event": "status", "state": "unavailable"})
	if query and VERIFY_URL.begins_with("https://"):
		store_event.emit({"event": "ownership", "ids": active})
	elif query and not checkout:
		store_event.emit({"event": "status", "state": "unavailable"})
	if not query:
		_launch = ""


func _verify(token: String, sku: String) -> void:
	if _checking.has(token):
		return
	var request := HTTPRequest.new()
	request.timeout = 12
	request.max_redirects = 0
	request.body_size_limit = 4096
	add_child(request)
	_checking[token] = true
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_checking.erase(token)
		request.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			store_event.emit({"event": "status", "state": "offline"})
			return
		var receipt: Variant = JSON.parse_string(body.get_string_from_utf8())
		if not receipt is Dictionary or receipt.get("sku") != sku or receipt.get("digest") != token.sha256_text():
			store_event.emit({"event": "status", "state": "failed"})
			return
		if receipt.get("state") == "settled":
			return
		if receipt.get("state") in ["purchased", "revoked"] and receipt.get("intent") is String:
			_verified_receipt = {"id": token, "sku": sku, "intent": receipt.intent,
				"revoked": receipt.state == "revoked", "restored": false}
			store_event.emit({"event": "verified"})
		else:
			store_event.emit({"event": "status", "state": "pending" if receipt.get("state") == "pending" else "failed"})
	)
	var payload := JSON.stringify({"token": token, "installation": installation.sha256_text() if installation != "" else ""})
	if request.request(VERIFY_URL, ["Content-Type: application/json"], HTTPClient.METHOD_POST, payload) != OK:
		_checking.erase(token)
		request.queue_free()
		store_event.emit({"event": "status", "state": "offline"})


func restore() -> void:
	if _client and _client.is_ready():
		_client.query_purchases(Client.ProductType.INAPP)
	else:
		_offline()


func resume() -> void:
	if _client and _client.is_ready():
		restore()
	else:
		_connect_if_needed()


func finish(id: String, _sku: String, consumable: bool) -> void:
	if not _client or not _client.is_ready() or _finishing.has(id) or _settled.has(id.sha256_text()):
		return
	if not consumable and _acknowledged.get(id, false):
		return
	_finishing[id] = consumable
	if consumable:
		_client.consume_purchase(id)
	else:
		_client.acknowledge_purchase(id)


func _finished(result: Dictionary) -> void:
	var token: String = result.get("token", "")
	var consumed: bool = _finishing.get(token, false)
	_finishing.erase(token)
	var code: int = result.get("response_code", -1)
	if code == Client.BillingResponseCode.OK or (consumed and code == Client.BillingResponseCode.ITEM_NOT_OWNED):
		_settled[token.sha256_text()] = true
		_acknowledged.erase(token)
	else:
		store_event.emit({"event": "status", "state": "offline"})


func _exit_tree() -> void:
	if _client:
		_client.end_connection()
