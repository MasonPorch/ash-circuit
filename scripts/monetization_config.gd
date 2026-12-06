extends RefCounted
## Single source of truth for Play product IDs, suggested prices, and ad units.
## Mirror the product IDs exactly in Play Console. Suggested prices are for that
## form only. The game never charges them itself and never invents a Play price.

## Keep false until real AdMob IDs are filled in below AND the Poing Godot AdMob
## plugin is installed. While false, this build never loads an ad and never grants an ad reward.
const ADS_LIVE := false

## Google's official test IDs. They do not earn money.
const ADMOB_APP_ID_TEST := "ca-app-pub-3940256099942544~3347511713"
const ADMOB_REWARDED_TEST := "ca-app-pub-3940256099942544/5224354917"
## Replace these, then set ADS_LIVE true. Empty live IDs keep the test IDs out of a live flip.
const ADMOB_APP_ID_LIVE := ""
const ADMOB_REWARDED_LIVE := ""

## Play Console > Monetize > Monetization setup > Licensing. Base64 RSA public key.
## Purchases are not granted while this is empty. No debug shortcut fills it in.
const PLAY_LICENSE_PUBLIC_KEY_B64 := ""

## Optional cloud save backends (Supabase + Firebase). Both can be set at the same
## time to shard player accounts 50/50 with automatic failover. While empty,
## accounts and saves work on-device and back up through Android Auto Backup.
static var SUPABASE_URL: String = _cloud_key("supabase_url")
static var SUPABASE_ANON_KEY: String = _cloud_key("supabase_anon_key")
static var FIREBASE_API_KEY: String = _cloud_key("firebase_api_key")
static var FIREBASE_PROJECT_ID: String = _cloud_key("firebase_project_id")
static var GOOGLE_WEB_CLIENT_ID: String = _cloud_key("google_web_client_id")

const DAILY_REWARDED_CAP := 3
const REROLL_BANK_CAP := 3

## kind is always non_consumable. There is no coin pouch.
## grant may only list remove_ads, supporter, capes, knights, trails.
const PRODUCTS := {
	"remove_ads": {
		"kind": "non_consumable",
		"blurb": "Ads off. Ember cape + armor.",
		"title": "Remove Ads",
		"suggested_price": "USD 2.99",
		"desc": "Turns rewarded ads off when they are live. Adds the Ember cape and ember armor. No combat change.",
		"grant": {"remove_ads": true, "capes": ["ember"], "knights": ["ember"]},
	},
	"look_night": {
		"kind": "non_consumable",
		"blurb": "Night cape, armor + trail.",
		"title": "Night Circuit",
		"suggested_price": "USD 0.99",
		"desc": "Night cape, night armor, and a night dash trail. Color only.",
		"grant": {"capes": ["night"], "knights": ["night"], "trails": ["night"]},
	},
	"look_bone": {
		"kind": "non_consumable",
		"blurb": "Bone cape + armor.",
		"title": "Bone Circuit",
		"suggested_price": "USD 0.99",
		"desc": "Bone cape and bone armor. Color only.",
		"grant": {"capes": ["bone"], "knights": ["bone"]},
	},
	"look_gold": {
		"kind": "non_consumable",
		"blurb": "Gold dash trail.",
		"title": "Gold Trail",
		"suggested_price": "USD 0.99",
		"desc": "Gold dash trail. Color only.",
		"grant": {"trails": ["gold"]},
	},
	"look_bundle": {
		"kind": "non_consumable",
		"blurb": "Night, bone + gold trail.",
		"title": "Circuit Colors",
		"suggested_price": "USD 2.99",
		"desc": "Night, bone, and the gold trail together. Does not remove ads and does not change combat.",
		"grant": {"capes": ["night", "bone"], "knights": ["night", "bone"], "trails": ["night", "gold"]},
	},
	"supporter_pack": {
		"kind": "non_consumable",
		"blurb": "All looks, ads off, +1 reroll.",
		"title": "Supporter",
		"suggested_price": "USD 4.99",
		"desc": "Every color above, ads off when they are live, and one extra draft reroll each run. Same cards, same odds. No damage.",
		"grant": {
			"remove_ads": true,
			"supporter": true,
			"capes": ["ember", "night", "bone"],
			"knights": ["ember", "night", "bone"],
			"trails": ["night", "gold"],
		},
	},
}

## What each shop card shows as its preview: [armor, cape, trail] ("" = no trail).
const PREVIEW_LOOK := {
	"remove_ads": ["ember", "ember", ""],
	"look_night": ["night", "night", "night"],
	"look_bone": ["bone", "bone", ""],
	"look_gold": ["steel", "ash", "gold"],
	"look_bundle": ["bone", "night", "gold"],
	"supporter_pack": ["ember", "bone", "gold"],
}

const SHOP_ORDER := ["remove_ads", "look_night", "look_bone", "look_gold", "look_bundle", "supporter_pack"]

const GRANT_KEYS := ["remove_ads", "supporter", "capes", "knights", "trails"]

static func product(pid: String) -> Dictionary:
	var raw = PRODUCTS.get(pid, {})
	if raw is Dictionary:
		return raw
	return {}

static func product_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for pid in SHOP_ORDER:
		ids.append(pid)
	return ids

static func is_consumable(_pid: String) -> bool:
	return false

static func rewarded_unit_id() -> String:
	if ADS_LIVE and ADMOB_REWARDED_LIVE != "":
		return ADMOB_REWARDED_LIVE
	return ADMOB_REWARDED_TEST

static func admob_app_id() -> String:
	if ADS_LIVE and ADMOB_APP_ID_LIVE != "":
		return ADMOB_APP_ID_LIVE
	return ADMOB_APP_ID_TEST

static func grant_is_cosmetic(pid: String) -> bool:
	var g = product(pid).get("grant", {})
	if typeof(g) != TYPE_DICTIONARY:
		return false
	for k in g.keys():
		if not GRANT_KEYS.has(str(k)):
			return false
	return true

static func supabase_configured() -> bool:
	return SUPABASE_URL.strip_edges() != "" and SUPABASE_ANON_KEY.strip_edges() != ""

static func firebase_configured() -> bool:
	return FIREBASE_API_KEY.strip_edges() != "" and FIREBASE_PROJECT_ID.strip_edges() != ""

static func cloud_configured() -> bool:
	return supabase_configured() or firebase_configured()

## Cloud keys live in scripts/cloud_keys.gd, which is gitignored.
## Copy cloud_keys.example.gd to cloud_keys.gd and fill it in.
## If the file is missing, every key is empty and saves stay on the device.
const CLOUD_KEYS_PATH := "res://scripts/cloud_keys.gd"

static func _cloud_key(id: String) -> String:
	if not ResourceLoader.exists(CLOUD_KEYS_PATH):
		return ""
	var script: Script = load(CLOUD_KEYS_PATH)
	if script == null:
		return ""
	var keys: Dictionary = script.get_script_constant_map().get("KEYS", {})
	return str(keys.get(id, ""))
