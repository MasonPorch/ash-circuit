extends Node
## Google Play Billing via addons/GodotGooglePlayBilling (v3.3.0).
## A purchase is granted only when Play reports PURCHASED and the signature
## matches PLAY_LICENSE_PUBLIC_KEY_B64. There is no simulated store.
## An empty licensing key grants nothing, including in debug builds.

const MonetizationConfig = preload("res://scripts/monetization_config.gd")
const BILLING_SCRIPT := "res://addons/GodotGooglePlayBilling/BillingClient.gd"
const SINGLETON := "GodotGooglePlayBilling"
const IOS_SINGLETON := "InAppStore"
const IOS_SWIFT_SINGLETON := "StoreKitBridge"

signal store_changed
signal purchase_result(product_id: String, success: bool, message: String)

const RC_OK := 0
const RC_USER_CANCELED := 1
const RC_ITEM_ALREADY_OWNED := 7
const STATE_PURCHASED := 1
const STATE_PENDING := 2

var connected := false
var prices: Dictionary = {}
var status_text := "Store unavailable on this device."
var key_override := ""
var _billing: Node = null
var _ios_store: Object = null
var _pending: Dictionary = {}

func _ready() -> void:
	if _ios_plugin_present():
		_start_ios_store()
	elif _plugin_present():
		_start_billing()
	else:
		status_text = "Store unavailable on this device."
		set_process(false)

func _process(_delta: float) -> void:
	if _ios_store != null and _ios_store.has_method("get_pending_event_count"):
		while int(_ios_store.call("get_pending_event_count")) > 0:
			var ev: Variant = _ios_store.call("pop_pending_event")
			if ev is Dictionary:
				handle_ios_event(ev)

func _ios_plugin_present() -> bool:
	return Engine.has_singleton(IOS_SWIFT_SINGLETON) or Engine.has_singleton(IOS_SINGLETON)

func _plugin_present() -> bool:
	return Engine.has_singleton(SINGLETON) and ResourceLoader.exists(BILLING_SCRIPT)

func _license_key() -> String:
	return key_override if key_override != "" else MonetizationConfig.PLAY_LICENSE_PUBLIC_KEY_B64

func can_buy(pid: String) -> bool:
	if not MonetizationConfig.PRODUCTS.has(pid):
		return false
	if not connected or (_billing == null and _ios_store == null):
		return false
	if not prices.has(pid):
		return false
	if SaveManager.owns_product(pid):
		return false
	if _pending.has(pid):
		return false
	if _ios_store == null and _license_key() == "":
		return false
	return true

func price_label(pid: String) -> String:
	if SaveManager.owns_product(pid):
		return "Owned"
	if _pending.has(pid):
		return "Pending"
	if prices.has(pid) and connected:
		return str(prices[pid])
	return "Unavailable"

func purchase(pid: String) -> void:
	if not MonetizationConfig.PRODUCTS.has(pid):
		purchase_result.emit(pid, false, "Unknown product.")
		return
	if SaveManager.owns_product(pid):
		purchase_result.emit(pid, false, "Owned")
		return
	if not can_buy(pid):
		purchase_result.emit(pid, false, "Store unavailable right now.")
		return
	if _ios_store != null:
		_pending[pid] = true
		var r_ios: Variant = _ios_store.call("purchase", {"product_id": pid})
		if r_ios is int and int(r_ios) != OK:
			_pending.erase(pid)
			purchase_result.emit(pid, false, "App Store purchase could not start.")
		return
	var result: Variant = _billing.call("purchase", pid)
	if result is Dictionary and int(result.get("response_code", RC_OK)) != RC_OK:
		purchase_result.emit(pid, false, "Purchase could not start.")

func restore_purchases() -> void:
	if connected and _ios_store != null:
		_ios_store.call("restore_purchases")
		status_text = "Restoring App Store purchases."
		store_changed.emit()
	elif connected and _billing != null:
		_billing.call("query_purchases", 0)
		status_text = "Checking your purchases."
		store_changed.emit()
	else:
		purchase_result.emit("", false, "Store unavailable right now.")

func _start_ios_store() -> void:
	if Engine.has_singleton(IOS_SWIFT_SINGLETON):
		_ios_store = Engine.get_singleton(IOS_SWIFT_SINGLETON)
	elif Engine.has_singleton(IOS_SINGLETON):
		_ios_store = Engine.get_singleton(IOS_SINGLETON)
	if _ios_store == null:
		status_text = "Store unavailable on this device."
		set_process(false)
		return
	if _ios_store.has_method("set_auto_finish_transaction"):
		_ios_store.call("set_auto_finish_transaction", false)
	connected = true
	status_text = "Connecting to App Store."
	set_process(true)
	if _ios_store.has_method("request_product_info"):
		_ios_store.call("request_product_info", {"product_ids": MonetizationConfig.product_ids()})
	store_changed.emit()

func handle_ios_event(ev: Dictionary) -> bool:
	var ev_type := str(ev.get("type", ""))
	var res := str(ev.get("result", ""))
	if ev_type == "product_info":
		if res == "ok":
			var ids: Variant = ev.get("ids", [])
			var loc_prices: Variant = ev.get("localized_prices", [])
			if (ids is Array or ids is PackedStringArray) and (loc_prices is Array or loc_prices is PackedStringArray):
				var n := mini(ids.size(), loc_prices.size())
				for i in range(n):
					var pid := str(ids[i])
					var pr := str(loc_prices[i])
					if MonetizationConfig.PRODUCTS.has(pid) and pr != "":
						prices[pid] = pr
			status_text = ""
			store_changed.emit()
			return true
		status_text = "Could not load App Store prices."
		store_changed.emit()
		return false
	if ev_type == "purchase" or ev_type == "restore":
		var pid := str(ev.get("product_id", ""))
		_pending.erase(pid)
		if res == "ok" or res == "restored":
			if not MonetizationConfig.PRODUCTS.has(pid) or not MonetizationConfig.grant_is_cosmetic(pid):
				return false
			var tx_id := str(ev.get("transaction_id", "ios_" + pid))
			var fresh := SaveManager.grant_product(pid, tx_id)
			if _ios_store != null and _ios_store.has_method("finish_transaction"):
				_ios_store.call("finish_transaction", pid)
			if status_text.begins_with("Restoring"):
				status_text = ""
			if fresh:
				purchase_result.emit(pid, true, "%s is yours. It does not change combat." % str(MonetizationConfig.product(pid).get("title", pid)))
			store_changed.emit()
			return fresh or SaveManager.owns_product(pid)
		elif res == "pending":
			if pid != "":
				_pending[pid] = true
			purchase_result.emit(pid, false, "Payment pending approval.")
			return false
		else:
			if status_text.begins_with("Restoring"):
				status_text = ""
			if res != "completed":
				purchase_result.emit(pid, false, "App Store purchase cancelled or failed.")
			return false
	return false

func _start_billing() -> void:
	var script: Script = load(BILLING_SCRIPT)
	if script == null:
		status_text = "Store unavailable on this device."
		return
	_billing = script.new()
	_billing.name = "BillingClient"
	add_child(_billing)
	_billing.connect("connected", _on_connected)
	_billing.connect("disconnected", _on_disconnected)
	_billing.connect("connect_error", _on_connect_error)
	_billing.connect("query_product_details_response", _on_product_details)
	_billing.connect("query_purchases_response", _on_purchases)
	_billing.connect("on_purchase_updated", _on_purchases)
	status_text = "Connecting to Google Play."
	_billing.call("start_connection")

func _on_connected() -> void:
	connected = true
	status_text = ""
	_billing.call("query_product_details", MonetizationConfig.product_ids(), 0)
	_billing.call("query_purchases", 0)
	store_changed.emit()

func _on_disconnected() -> void:
	connected = false
	status_text = "Google Play disconnected."
	store_changed.emit()

func _on_connect_error(_code: int, _msg: String) -> void:
	connected = false
	status_text = "Google Play is unavailable."
	store_changed.emit()

func _on_product_details(resp: Dictionary) -> void:
	if int(resp.get("response_code", -1)) != RC_OK:
		status_text = "Could not load prices."
		store_changed.emit()
		return
	for pd in resp.get("product_details", []):
		if not (pd is Dictionary):
			continue
		var pid := str(pd.get("product_id", ""))
		var price := ""
		var offers: Variant = pd.get("one_time_purchase_offer_details_list", [])
		if offers is Array and not offers.is_empty() and offers[0] is Dictionary:
			price = str(offers[0].get("formatted_price", ""))
		elif pd.get("one_time_purchase_offer_details") is Dictionary:
			price = str(pd.one_time_purchase_offer_details.get("formatted_price", ""))
		if MonetizationConfig.PRODUCTS.has(pid) and price != "":
			prices[pid] = price
	store_changed.emit()

func _on_purchases(resp: Dictionary) -> void:
	var code := int(resp.get("response_code", -1))
	if code == RC_USER_CANCELED:
		purchase_result.emit("", false, "Purchase cancelled.")
		return
	if code == RC_ITEM_ALREADY_OWNED:
		restore_purchases()
		return
	if code != RC_OK:
		purchase_result.emit("", false, "Purchase failed.")
		return
	if status_text.begins_with("Checking"):
		status_text = ""
	for entry in resp.get("purchases", []):
		if entry is Dictionary:
			handle_purchase(entry)
	store_changed.emit()

## Returns true only when this purchase was verified and delivered, or was already owned.
func handle_purchase(p: Dictionary) -> bool:
	var token := str(p.get("purchase_token", ""))
	var ids: Array = []
	var raw = p.get("product_ids", [])
	if raw is Array or raw is PackedStringArray:
		for x in raw:
			ids.append(str(x))
	if token == "" or ids.is_empty():
		return false
	var state := int(p.get("purchase_state", 0))
	if state == STATE_PENDING:
		for pid in ids:
			_pending[pid] = true
		purchase_result.emit(str(ids[0]), false, "Payment pending. Nothing was granted yet.")
		return false
	if state != STATE_PURCHASED:
		return false
	if not purchase_verified(str(p.get("original_json", "")), str(p.get("signature", ""))):
		purchase_result.emit(str(ids[0]), false, "Purchase could not be verified. Nothing was granted.")
		return false
	var signed: Variant = JSON.parse_string(str(p.get("original_json", "")))
	if signed is Dictionary and signed.has("purchaseToken") and str(signed.purchaseToken) != token:
		purchase_result.emit(str(ids[0]), false, "Purchase could not be verified. Nothing was granted.")
		return false
	var delivered := false
	for pid in ids:
		_pending.erase(pid)
		if not MonetizationConfig.PRODUCTS.has(pid):
			continue
		if not MonetizationConfig.grant_is_cosmetic(pid):
			purchase_result.emit(pid, false, "Refused a product that is not cosmetic.")
			continue
		var fresh := SaveManager.grant_product(pid, token)
		delivered = fresh or SaveManager.owns_product(pid)
		if fresh:
			purchase_result.emit(pid, true, "%s is yours. It does not change combat." % str(MonetizationConfig.product(pid).get("title", pid)))
		if _billing != null and not bool(p.get("is_acknowledged", false)):
			_billing.call("acknowledge_purchase", token)
	store_changed.emit()
	return delivered

func purchase_verified(original_json: String, signature_b64: String) -> bool:
	var key_b64 := _license_key()
	if key_b64 == "" or original_json == "" or signature_b64 == "":
		return false
	return verify_signature(original_json, signature_b64, key_b64)

static func verify_signature(original_json: String, signature_b64: String, key_b64: String) -> bool:
	if original_json == "" or signature_b64 == "" or key_b64 == "":
		return false
	var key := CryptoKey.new()
	if key.load_from_string(pem_from_base64(key_b64), true) != OK:
		return false
	var sig := Marshalls.base64_to_raw(signature_b64)
	if sig.is_empty():
		return false
	return Crypto.new().verify(HashingContext.HASH_SHA1, original_json.sha1_buffer(), sig, key)

static func pem_from_base64(key_b64: String) -> String:
	var clean := key_b64.strip_edges().replace("\n", "").replace(" ", "")
	var lines: PackedStringArray = []
	var i := 0
	while i < clean.length():
		lines.append(clean.substr(i, 64))
		i += 64
	return "-----BEGIN PUBLIC KEY-----\n" + "\n".join(lines) + "\n-----END PUBLIC KEY-----\n"
