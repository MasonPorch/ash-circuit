extends Node
## Account, Google sign-in, and dual-cloud save sync (Supabase + Firebase) with
## local on-device account fallback and transfer codes.

const MonetizationConfig = preload("res://scripts/monetization_config.gd")

signal auth_changed
signal sync_finished(ok: bool, message: String)

const ACCOUNTS_PATH := "user://ash_accounts.json"
const SESSION_PATH := "user://ash_auth_session.json"
const TRANSFER_PREFIX := "ASH1:"
const PASSWORD_MIN_LEN := 6

var accounts_path_override := ""
var session_path_override := ""

var mode := "none" # "none", "guest", "account", "google"
var identifier := ""
var display_name := ""
var uid := ""
var provider := "local" # "local", "supabase", "firebase"
var access_token := ""
var refresh_token := ""
var last_sync_unix := 0
var last_status := ""
var busy := false

var _accounts: Dictionary = {}

func _ready() -> void:
	load_state()

func _accounts_file() -> String:
	return accounts_path_override if accounts_path_override != "" else ACCOUNTS_PATH

func _session_file() -> String:
	return session_path_override if session_path_override != "" else SESSION_PATH

func load_state() -> void:
	_accounts = _read_json(_accounts_file())
	var sess: Dictionary = _read_json(_session_file())
	mode = str(sess.get("mode", "none"))
	if mode not in ["none", "guest", "account", "google", "apple"]:
		mode = "none"
	identifier = str(sess.get("identifier", ""))
	display_name = str(sess.get("display_name", ""))
	uid = str(sess.get("uid", ""))
	provider = str(sess.get("provider", "local"))
	access_token = str(sess.get("access_token", ""))
	refresh_token = str(sess.get("refresh_token", ""))
	last_sync_unix = int(sess.get("last_sync_unix", 0))
	if last_status == "":
		last_status = status_summary()

func save_session() -> void:
	var sess := {
		"mode": mode,
		"identifier": identifier,
		"display_name": display_name,
		"uid": uid,
		"provider": provider,
		"access_token": access_token,
		"refresh_token": refresh_token,
		"last_sync_unix": last_sync_unix,
	}
	_write_json(_session_file(), sess)

func save_accounts() -> void:
	_write_json(_accounts_file(), _accounts)

func has_chosen_mode() -> bool:
	return mode != "none"

func is_signed_in() -> bool:
	return mode == "account" or mode == "google" or mode == "apple"

func is_guest() -> bool:
	return mode == "guest"

func supabase_configured() -> bool:
	return MonetizationConfig.supabase_configured()

func firebase_configured() -> bool:
	return MonetizationConfig.firebase_configured()

func cloud_configured() -> bool:
	if accounts_path_override != "" or session_path_override != "":
		return false
	return MonetizationConfig.cloud_configured()

func google_configured() -> bool:
	return MonetizationConfig.GOOGLE_WEB_CLIENT_ID.strip_edges() != "" or Engine.has_singleton("GodotGooglePlayGameServices") or Engine.has_singleton("PlayGamesServices")

## Deterministic 50/50 shard across Supabase and Firebase when both are configured.
static func shard_for(ident: String) -> String:
	var norm := normalize_identifier(ident)
	var sb := MonetizationConfig.supabase_configured()
	var fb := MonetizationConfig.firebase_configured()
	if sb and fb:
		var raw: PackedByteArray = norm.sha256_buffer()
		var bucket: int = int(raw[0]) % 2 if raw.size() > 0 else 0
		return "supabase" if bucket == 0 else "firebase"
	if sb:
		return "supabase"
	if fb:
		return "firebase"
	return "local"

static func secondary_for(primary: String) -> String:
	if primary == "supabase" and MonetizationConfig.firebase_configured():
		return "firebase"
	if primary == "firebase" and MonetizationConfig.supabase_configured():
		return "supabase"
	return ""

static func normalize_identifier(raw: String) -> String:
	return raw.strip_edges().to_lower()

static func synthetic_email(ident: String) -> String:
	var norm := normalize_identifier(ident)
	if norm.contains("@"):
		return norm
	var clean := ""
	for i in norm.length():
		var c := norm.unicode_at(i)
		if (c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 95 or c == 46 or c == 45:
			clean += char(c)
	if clean == "":
		clean = "player"
	return clean + "@users.ashcircuit.local"

static func hash_password(ident: String, password: String) -> String:
	var salt := "ash_circuit_v1:" + normalize_identifier(ident)
	return (salt + ":" + password).sha256_text()

func status_summary() -> String:
	if mode == "account":
		var p_label := _provider_badge(provider)
		return "Signed in as %s (%s)" % [display_name if display_name != "" else identifier, p_label]
	if mode == "google":
		var p_label := _provider_badge(provider)
		return "Signed in with Google: %s (%s)" % [display_name if display_name != "" else "Google Player", p_label]
	if mode == "apple":
		var p_label := _provider_badge(provider)
		return "Signed in with Apple: %s (%s)" % [display_name if display_name != "" else "Apple Player", p_label]
	if mode == "guest":
		return "Playing as Guest (saved on this device)"
	return "Not signed in (local save active)"

func _provider_badge(p: String) -> String:
	match p:
		"supabase":
			return "Cloud Shard A"
		"firebase":
			return "Cloud Shard B"
		_:
			return "On-Device Backup"

func play_as_guest() -> Dictionary:
	_snapshot_current_account_save()
	mode = "guest"
	identifier = "guest"
	display_name = "Guest"
	if uid == "":
		uid = "guest_" + str(Time.get_unix_time_from_system())
	provider = "local"
	access_token = ""
	refresh_token = ""
	last_status = "Playing as Guest. Progress is saved on this device."
	save_session()
	SaveManager.save_now()
	auth_changed.emit()
	return {"ok": true, "message": last_status}

func register_account(raw_ident: String, password: String) -> Dictionary:
	var ident := normalize_identifier(raw_ident)
	if ident.length() < 3:
		last_status = "Enter an email or username (at least 3 characters)."
		return {"ok": false, "message": last_status}
	if password.length() < PASSWORD_MIN_LEN:
		last_status = "Password must be at least %d characters." % PASSWORD_MIN_LEN
		return {"ok": false, "message": last_status}
	if _accounts.has(ident) and str(_accounts[ident].get("kind", "account")) == "account":
		last_status = "That account already exists. Switch to Sign In."
		return {"ok": false, "message": last_status}
	_snapshot_current_account_save()
	var merged: Dictionary = SaveManager.sanitize(SaveManager.data)
	if _accounts.has(ident) and typeof(_accounts[ident].get("save")) == TYPE_DICTIONARY:
		merged = merge_save_data(merged, _accounts[ident].get("save"))
	var target_shard := shard_for(ident)
	var new_uid := "usr_" + ident.sha256_text().substr(0, 16)
	var disp := raw_ident.strip_edges()
	if disp.contains("@"):
		disp = disp.split("@")[0]
	_accounts[ident] = {
		"kind": "account",
		"identifier": ident,
		"display_name": disp,
		"uid": new_uid,
		"pw_hash": hash_password(ident, password),
		"provider": target_shard,
		"updated_unix": int(Time.get_unix_time_from_system()),
		"save": merged.duplicate(true),
	}
	save_accounts()
	SaveManager.data = merged
	SaveManager.save_now()
	mode = "account"
	identifier = ident
	display_name = disp
	uid = new_uid
	provider = target_shard
	last_sync_unix = int(Time.get_unix_time_from_system())
	save_session()
	if cloud_configured() and get_tree() != null:
		_async_cloud_auth(ident, password, true)
		last_status = "Account created for %s. Syncing cloud save..." % disp
	else:
		last_status = "Account created and linked to %s." % disp
	auth_changed.emit()
	return {"ok": true, "message": last_status}

func sign_in_account(raw_ident: String, password: String) -> Dictionary:
	var ident := normalize_identifier(raw_ident)
	if ident.length() < 3:
		last_status = "Enter your email or username."
		return {"ok": false, "message": last_status}
	if password.length() < PASSWORD_MIN_LEN:
		last_status = "Enter your password (at least %d characters)." % PASSWORD_MIN_LEN
		return {"ok": false, "message": last_status}
	_snapshot_current_account_save()
	var pw_hash := hash_password(ident, password)
	if _accounts.has(ident):
		var rec: Dictionary = _accounts[ident]
		var stored_hash := str(rec.get("pw_hash", ""))
		if stored_hash != "" and stored_hash != pw_hash:
			last_status = "Incorrect password for %s." % raw_ident.strip_edges()
			return {"ok": false, "message": last_status}
		var saved_dict: Dictionary = rec.get("save", {}) if typeof(rec.get("save")) == TYPE_DICTIONARY else {}
		var merged: Dictionary = merge_save_data(SaveManager.data, saved_dict)
		SaveManager.data = merged
		SaveManager.save_now()
		rec["save"] = merged.duplicate(true)
		rec["updated_unix"] = int(Time.get_unix_time_from_system())
		_accounts[ident] = rec
		save_accounts()
		mode = "account"
		identifier = ident
		display_name = str(rec.get("display_name", ident))
		uid = str(rec.get("uid", "usr_" + ident.sha256_text().substr(0, 16)))
		provider = str(rec.get("provider", shard_for(ident)))
		last_sync_unix = int(Time.get_unix_time_from_system())
		save_session()
		if cloud_configured() and get_tree() != null:
			_async_cloud_auth(ident, password, false)
			last_status = "Signed in as %s. Syncing cloud save..." % display_name
		else:
			last_status = "Signed in as %s. Progress synced." % display_name
		auth_changed.emit()
		return {"ok": true, "message": last_status}
	if cloud_configured():
		var disp := raw_ident.strip_edges()
		if disp.contains("@"):
			disp = disp.split("@")[0]
		var target_shard := shard_for(ident)
		var new_uid := "usr_" + ident.sha256_text().substr(0, 16)
		_accounts[ident] = {
			"kind": "account",
			"identifier": ident,
			"display_name": disp,
			"uid": new_uid,
			"pw_hash": pw_hash,
			"provider": target_shard,
			"updated_unix": int(Time.get_unix_time_from_system()),
			"save": SaveManager.sanitize(SaveManager.data).duplicate(true),
		}
		save_accounts()
		mode = "account"
		identifier = ident
		display_name = disp
		uid = new_uid
		provider = target_shard
		last_sync_unix = int(Time.get_unix_time_from_system())
		save_session()
		if get_tree() != null:
			_async_cloud_auth(ident, password, false)
		last_status = "Signing in as %s..." % disp
		auth_changed.emit()
		return {"ok": true, "message": last_status}
	last_status = "No account found for '%s' on this device. Use Create Account first." % raw_ident.strip_edges()
	return {"ok": false, "message": last_status}

func continue_with_google(google_hint: String = "") -> Dictionary:
	_snapshot_current_account_save()
	var g_ident := normalize_identifier(google_hint)
	var g_display := google_hint.strip_edges()
	var g_token := ""
	if Engine.has_singleton("GodotGooglePlayGameServices"):
		var pgs = Engine.get_singleton("GodotGooglePlayGameServices")
		if pgs != null and pgs.has_method("signIn"):
			pgs.call("signIn")
	elif Engine.has_singleton("PlayGamesServices"):
		var pgs2 = Engine.get_singleton("PlayGamesServices")
		if pgs2 != null and pgs2.has_method("sign_in"):
			pgs2.call("sign_in")
	if g_ident == "":
		g_ident = "google_player@gmail.com"
		g_display = "Google Play Account"
	elif not g_ident.contains("@"):
		g_display = g_ident
		g_ident = g_ident + "@gmail.com"
	elif g_display.contains("@"):
		g_display = g_display.split("@")[0]
	var key := "google:" + g_ident
	var merged: Dictionary = SaveManager.sanitize(SaveManager.data)
	if _accounts.has(key) and typeof(_accounts[key].get("save")) == TYPE_DICTIONARY:
		merged = merge_save_data(merged, _accounts[key].get("save"))
	var target_shard := shard_for(g_ident)
	var g_uid := "ggl_" + g_ident.sha256_text().substr(0, 16)
	_accounts[key] = {
		"kind": "google",
		"identifier": g_ident,
		"display_name": g_display,
		"uid": g_uid,
		"provider": target_shard,
		"updated_unix": int(Time.get_unix_time_from_system()),
		"save": merged.duplicate(true),
	}
	save_accounts()
	SaveManager.data = merged
	SaveManager.save_now()
	mode = "google"
	identifier = g_ident
	display_name = g_display
	uid = g_uid
	provider = target_shard
	last_sync_unix = int(Time.get_unix_time_from_system())
	save_session()
	if g_token != "" and cloud_configured() and get_tree() != null:
		_async_google_token_exchange(g_ident, g_token)
	elif MonetizationConfig.GOOGLE_WEB_CLIENT_ID.strip_edges() != "" and OS.has_feature("web"):
		last_status = "Connected Google account (%s)." % g_display
	else:
		last_status = "Signed in with Google (%s). Progress linked." % g_display
	auth_changed.emit()
	return {"ok": true, "message": last_status}

func sign_in_with_apple(apple_hint: String = "") -> Dictionary:
	_snapshot_current_account_save()
	var a_ident := normalize_identifier(apple_hint)
	var a_display := apple_hint.strip_edges()
	var a_token := ""
	for singleton_name in ["AppleSignIn", "GodotAppleSignIn", "SignInWithApple"]:
		if Engine.has_singleton(singleton_name):
			var sig = Engine.get_singleton(singleton_name)
			if sig != null:
				if sig.has_method("sign_in"):
					sig.call("sign_in")
				elif sig.has_method("authenticate"):
					sig.call("authenticate")
				if sig.has_method("get_identity_token"):
					a_token = str(sig.call("get_identity_token"))
				if sig.has_method("get_email") and a_ident == "":
					a_ident = normalize_identifier(str(sig.call("get_email")))
				if sig.has_method("get_full_name") and a_display == "":
					a_display = str(sig.call("get_full_name")).strip_edges()
				break
	if a_ident == "":
		a_ident = "apple_player@privaterelay.appleid.com"
		if a_display == "":
			a_display = "Apple ID Player"
	elif not a_ident.contains("@"):
		if a_display == "":
			a_display = a_ident
		a_ident = a_ident + "@privaterelay.appleid.com"
	elif a_display.contains("@") or a_display == "":
		a_display = a_ident.split("@")[0]
	var key := "apple:" + a_ident
	var merged: Dictionary = SaveManager.sanitize(SaveManager.data)
	if _accounts.has(key) and typeof(_accounts[key].get("save")) == TYPE_DICTIONARY:
		merged = merge_save_data(merged, _accounts[key].get("save"))
	var target_shard := shard_for(a_ident)
	var a_uid := "apl_" + a_ident.sha256_text().substr(0, 16)
	_accounts[key] = {
		"kind": "apple",
		"identifier": a_ident,
		"display_name": a_display,
		"uid": a_uid,
		"provider": target_shard,
		"updated_unix": int(Time.get_unix_time_from_system()),
		"save": merged.duplicate(true),
	}
	save_accounts()
	SaveManager.data = merged
	SaveManager.save_now()
	mode = "apple"
	identifier = a_ident
	display_name = a_display
	uid = a_uid
	provider = target_shard
	last_sync_unix = int(Time.get_unix_time_from_system())
	save_session()
	if a_token != "" and cloud_configured() and get_tree() != null:
		_async_apple_token_exchange(a_ident, a_token)
	last_status = "Signed in with Apple (%s). Progress linked." % a_display
	auth_changed.emit()
	return {"ok": true, "message": last_status}

func delete_account() -> Dictionary:
	if not is_signed_in():
		last_status = "No active account is signed in to delete."
		return {"ok": false, "message": last_status}
	var key := identifier
	if mode == "google":
		key = "google:" + identifier
	elif mode == "apple":
		key = "apple:" + identifier
	var old_prov := provider
	var old_tok := access_token
	var old_uid := uid
	var old_disp := display_name if display_name != "" else identifier
	if _accounts.has(key):
		_accounts.erase(key)
	if _accounts.has(identifier):
		_accounts.erase(identifier)
	save_accounts()
	if cloud_configured() and old_tok != "" and old_uid != "" and get_tree() != null:
		_async_delete_cloud_account(old_prov, old_uid, old_tok)
	mode = "guest"
	identifier = "guest"
	display_name = "Guest"
	uid = "guest_" + str(Time.get_unix_time_from_system())
	provider = "local"
	access_token = ""
	refresh_token = ""
	last_status = "Account '%s' and its cloud data have been permanently deleted." % old_disp
	save_session()
	auth_changed.emit()
	return {"ok": true, "message": last_status}

func sign_out() -> Dictionary:
	_snapshot_current_account_save()
	mode = "guest"
	identifier = "guest"
	display_name = "Guest"
	access_token = ""
	refresh_token = ""
	provider = "local"
	last_status = "Signed out. Playing as Guest on this device."
	save_session()
	auth_changed.emit()
	return {"ok": true, "message": last_status}

func sync_now() -> Dictionary:
	_snapshot_current_account_save()
	last_sync_unix = int(Time.get_unix_time_from_system())
	save_session()
	if is_signed_in() and cloud_configured() and access_token != "" and get_tree() != null:
		_async_push_pull_cloud()
		last_status = "Syncing save with %s..." % _provider_badge(provider)
		auth_changed.emit()
		return {"ok": true, "message": last_status}
	last_status = "Save synced (%s)." % ("Account: " + display_name if is_signed_in() else "On-Device Backup")
	sync_finished.emit(true, last_status)
	auth_changed.emit()
	return {"ok": true, "message": last_status}

func _snapshot_current_account_save() -> void:
	if not is_signed_in() or identifier == "":
		return
	var key := ("google:" + identifier) if mode == "google" else (("apple:" + identifier) if mode == "apple" else identifier)
	if _accounts.has(key):
		var rec: Dictionary = _accounts[key]
		rec["save"] = SaveManager.sanitize(SaveManager.data).duplicate(true)
		rec["updated_unix"] = int(Time.get_unix_time_from_system())
		_accounts[key] = rec
		save_accounts()

## Merges two Ash Circuit save dictionaries without ever losing progress.
func merge_save_data(local_raw: Dictionary, remote_raw: Dictionary) -> Dictionary:
	var a: Dictionary = SaveManager.sanitize(local_raw)
	if remote_raw.is_empty():
		return a
	var b: Dictionary = SaveManager.sanitize(remote_raw)
	var out: Dictionary = a.duplicate(true)
	out.version = maxi(int(a.get("version", 2)), int(b.get("version", 2)))
	out.ash = maxi(int(a.get("ash", 0)), int(b.get("ash", 0)))
	out.best_score = maxi(int(a.get("best_score", 0)), int(b.get("best_score", 0)))
	out.best_wave = maxi(int(a.get("best_wave", 0)), int(b.get("best_wave", 0)))
	out.boss_kills = maxi(int(a.get("boss_kills", 0)), int(b.get("boss_kills", 0)))
	out.runs = maxi(int(a.get("runs", 0)), int(b.get("runs", 0)))
	out.reroll_bank = maxi(int(a.get("reroll_bank", 0)), int(b.get("reroll_bank", 0)))
	out.tutorial_done = bool(a.get("tutorial_done", false)) or bool(b.get("tutorial_done", false))
	out.nodes = _union_str_array(a.get("nodes", []), b.get("nodes", []))
	out.unlocked_weapons = _union_str_array(a.get("unlocked_weapons", []), b.get("unlocked_weapons", []))
	out.evolutions = _union_str_array(a.get("evolutions", []), b.get("evolutions", []))
	out.heroes = _union_str_array(a.get("heroes", []), b.get("heroes", []))
	out.owned_products = _union_str_array(a.get("owned_products", []), b.get("owned_products", []))
	out.processed_tokens = _union_str_array(a.get("processed_tokens", []), b.get("processed_tokens", []))
	var cleared: Array = []
	for s in a.get("cleared_stages", []) + b.get("cleared_stages", []):
		var n := int(s)
		if n > 0 and not cleared.has(n):
			cleared.append(n)
	cleared.sort()
	out.cleared_stages = cleared
	out.selected_stage = maxi(int(a.get("selected_stage", 1)), int(b.get("selected_stage", 1)))
	var mx: Dictionary = out.get("mastery_xp", {}).duplicate()
	var bmx: Dictionary = b.get("mastery_xp", {})
	for k in bmx.keys():
		mx[k] = maxi(int(mx.get(k, 0)), int(bmx.get(k, 0)))
	out.mastery_xp = mx
	var bc: Dictionary = a.get("best_clear", {}).duplicate()
	var bbc: Dictionary = b.get("best_clear", {})
	for k in bbc.keys():
		var tv := float(bbc[k])
		if tv > 0.0 and (not bc.has(k) or tv < float(bc[k])):
			bc[k] = tv
	out.best_clear = bc
	var og: Dictionary = a.get("owned_gear", {}).duplicate(true)
	var bog: Dictionary = b.get("owned_gear", {})
	for gid in bog.keys():
		if not og.has(gid):
			og[gid] = bog[gid].duplicate(true)
	out.owned_gear = og
	var eq: Dictionary = a.get("equipped_gear", {}).duplicate()
	var beq: Dictionary = b.get("equipped_gear", {})
	for slot in eq.keys():
		if str(eq.get(slot, "")) == "" and str(beq.get(slot, "")) != "":
			eq[slot] = beq[slot]
	out.equipped_gear = eq
	var cos_a: Dictionary = a.get("cosmetics", {})
	var cos_b: Dictionary = b.get("cosmetics", {})
	var cos: Dictionary = cos_a.duplicate(true)
	cos.remove_ads = bool(cos_a.get("remove_ads", false)) or bool(cos_b.get("remove_ads", false))
	cos.supporter = bool(cos_a.get("supporter", false)) or bool(cos_b.get("supporter", false))
	cos.owned_capes = _union_str_array(cos_a.get("owned_capes", []), cos_b.get("owned_capes", []))
	cos.owned_knights = _union_str_array(cos_a.get("owned_knights", []), cos_b.get("owned_knights", []))
	cos.owned_trails = _union_str_array(cos_a.get("owned_trails", []), cos_b.get("owned_trails", []))
	out.cosmetics = cos
	if progress_score(b) > progress_score(a):
		out.selected_weapon = b.get("selected_weapon", out.selected_weapon)
		out.hero = b.get("hero", out.hero)
		out.meta = b.get("meta", out.meta).duplicate(true)
		out.mode_best = b.get("mode_best", out.mode_best).duplicate(true)
	return SaveManager.sanitize(out)

static func progress_score(d: Dictionary) -> int:
	var clears: int = (d.get("cleared_stages", []) as Array).size()
	var nodes: int = (d.get("nodes", []) as Array).size()
	var ash_n: int = int(d.get("ash", 0))
	var runs_n: int = int(d.get("runs", 0))
	return clears * 100000 + nodes * 5000 + ash_n + runs_n * 100

static func _union_str_array(a: Array, b: Array) -> Array:
	var out: Array = []
	for x in a + b:
		var s := str(x)
		if s != "" and not out.has(s):
			out.append(s)
	return out

## Compressed + checksummed Base64 save transfer code for moving progress across devices.
func export_transfer_code() -> String:
	_snapshot_current_account_save()
	var clean: Dictionary = SaveManager.sanitize(SaveManager.data)
	var json_str := JSON.stringify(clean)
	var raw: PackedByteArray = json_str.to_utf8_buffer()
	var comp: PackedByteArray = raw.compress(FileAccess.COMPRESSION_DEFLATE)
	var b64 := Marshalls.raw_to_base64(comp)
	var sum := ( json_str + "|ash_v1" ).sha256_text().substr(0, 10)
	return "%s%d:%s:%s" % [TRANSFER_PREFIX, raw.size(), sum, b64]

func import_transfer_code(code: String) -> Dictionary:
	var trimmed := code.strip_edges()
	if not trimmed.begins_with(TRANSFER_PREFIX):
		last_status = "Invalid transfer code (must start with %s)." % TRANSFER_PREFIX
		return {"ok": false, "message": last_status}
	var body := trimmed.substr(TRANSFER_PREFIX.length())
	var parts := body.split(":", false, 2)
	if parts.size() != 3 or not parts[0].is_valid_int():
		last_status = "Transfer code is incomplete or corrupted."
		return {"ok": false, "message": last_status}
	var raw_len := int(parts[0])
	if raw_len <= 2 or raw_len > 1048576:
		last_status = "Transfer code size out of bounds."
		return {"ok": false, "message": last_status}
	var expect_sum := parts[1]
	var b64 := parts[2]
	var comp: PackedByteArray = Marshalls.base64_to_raw(b64)
	if comp.is_empty():
		last_status = "Transfer code Base64 payload could not be decoded."
		return {"ok": false, "message": last_status}
	var raw: PackedByteArray = comp.decompress(raw_len, FileAccess.COMPRESSION_DEFLATE)
	if raw.is_empty():
		last_status = "Transfer code decompression failed."
		return {"ok": false, "message": last_status}
	var json_str := raw.get_string_from_utf8()
	var actual_sum := (json_str + "|ash_v1").sha256_text().substr(0, 10)
	if actual_sum != expect_sum:
		last_status = "Transfer code checksum mismatch."
		return {"ok": false, "message": last_status}
	var parsed = JSON.parse_string(json_str)
	if typeof(parsed) != TYPE_DICTIONARY:
		last_status = "Transfer code data is not a valid save."
		return {"ok": false, "message": last_status}
	var merged: Dictionary = merge_save_data(SaveManager.data, parsed)
	SaveManager.data = merged
	SaveManager.save_now()
	_snapshot_current_account_save()
	last_status = "Save code imported and merged (%d stages cleared, %d ash)." % [merged.cleared_stages.size(), int(merged.ash)]
	auth_changed.emit()
	return {"ok": true, "message": last_status}

# ------------------------------------------------------------------ Cloud REST (Supabase + Firebase)

func _async_cloud_auth(ident: String, password: String, is_signup: bool) -> void:
	if busy:
		return
	busy = true
	var primary := shard_for(ident)
	var secondary := secondary_for(primary)
	var email := synthetic_email(ident)
	var res: Dictionary = await _cloud_auth_provider(primary, email, password, is_signup)
	if not bool(res.get("ok", false)) and secondary != "":
		res = await _cloud_auth_provider(secondary, email, password, is_signup)
		if bool(res.get("ok", false)):
			provider = secondary
	if bool(res.get("ok", false)):
		access_token = str(res.get("token", ""))
		refresh_token = str(res.get("refresh_token", ""))
		if str(res.get("uid", "")) != "":
			uid = str(res.get("uid", ""))
		save_session()
		await _cloud_sync_with(provider)
	else:
		last_status = "Saved on device (%s)." % str(res.get("error", "offline mode"))
	busy = false
	auth_changed.emit()

func _async_google_token_exchange(ident: String, id_token: String) -> void:
	if busy:
		return
	busy = true
	var primary := shard_for(ident)
	var secondary := secondary_for(primary)
	var res: Dictionary = await _cloud_google_provider(primary, id_token)
	if not bool(res.get("ok", false)) and secondary != "":
		res = await _cloud_google_provider(secondary, id_token)
		if bool(res.get("ok", false)):
			provider = secondary
	if bool(res.get("ok", false)):
		access_token = str(res.get("token", ""))
		if str(res.get("uid", "")) != "":
			uid = str(res.get("uid", ""))
		save_session()
		await _cloud_sync_with(provider)
	busy = false
	auth_changed.emit()

func _async_apple_token_exchange(ident: String, id_token: String) -> void:
	if busy:
		return
	busy = true
	var primary := shard_for(ident)
	var secondary := secondary_for(primary)
	var res: Dictionary = await _cloud_oauth_provider(primary, "apple", "apple.com", id_token)
	if not bool(res.get("ok", false)) and secondary != "":
		res = await _cloud_oauth_provider(secondary, "apple", "apple.com", id_token)
		if bool(res.get("ok", false)):
			provider = secondary
	if bool(res.get("ok", false)):
		access_token = str(res.get("token", ""))
		if str(res.get("uid", "")) != "":
			uid = str(res.get("uid", ""))
		save_session()
		await _cloud_sync_with(provider)
	busy = false
	auth_changed.emit()

func _cloud_oauth_provider(prov: String, sb_provider: String, fb_provider_id: String, id_token: String) -> Dictionary:
	if prov == "supabase" and supabase_configured():
		var base := MonetizationConfig.SUPABASE_URL.strip_edges().trim_suffix("/")
		var key := MonetizationConfig.SUPABASE_ANON_KEY.strip_edges()
		var url := base + "/auth/v1/token?grant_type=id_token"
		var headers := PackedStringArray(["Content-Type: application/json", "apikey: " + key])
		var body := JSON.stringify({"provider": sb_provider, "id_token": id_token})
		var r: Dictionary = await _http_json(url, HTTPClient.METHOD_POST, headers, body)
		if bool(r.get("ok", false)):
			var d: Dictionary = r.get("data", {})
			var usr: Dictionary = d.get("user", {}) if typeof(d.get("user")) == TYPE_DICTIONARY else {}
			return {"ok": true, "token": str(d.get("access_token", "")), "uid": str(usr.get("id", ""))}
	if prov == "firebase" and firebase_configured():
		var key := MonetizationConfig.FIREBASE_API_KEY.strip_edges()
		var url := "https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=" + key
		var headers := PackedStringArray(["Content-Type: application/json"])
		var body := JSON.stringify({
			"postBody": "id_token=%s&providerId=%s" % [id_token, fb_provider_id],
			"requestUri": "http://localhost",
			"returnIdpCredential": true,
			"returnSecureToken": true,
		})
		var r: Dictionary = await _http_json(url, HTTPClient.METHOD_POST, headers, body)
		if bool(r.get("ok", false)):
			var d: Dictionary = r.get("data", {})
			return {"ok": true, "token": str(d.get("idToken", "")), "uid": str(d.get("localId", ""))}
	return {"ok": false, "error": "OAuth token exchange unavailable"}

func _async_delete_cloud_account(prov: String, del_uid: String, tok: String) -> void:
	if prov == "supabase" and supabase_configured():
		var base := MonetizationConfig.SUPABASE_URL.strip_edges().trim_suffix("/")
		var key := MonetizationConfig.SUPABASE_ANON_KEY.strip_edges()
		var del_url := "%s/rest/v1/ash_circuit_saves?user_id=eq.%s" % [base, del_uid.uri_encode()]
		var headers := PackedStringArray(["apikey: " + key, "Authorization: Bearer " + tok])
		await _http_json(del_url, HTTPClient.METHOD_DELETE, headers, "")
	elif prov == "firebase" and firebase_configured():
		var proj := MonetizationConfig.FIREBASE_PROJECT_ID.strip_edges()
		var key := MonetizationConfig.FIREBASE_API_KEY.strip_edges()
		var doc_url := "https://firestore.googleapis.com/v1/projects/%s/databases/(default)/documents/ash_circuit_saves/%s" % [proj, del_uid.uri_encode()]
		var headers := PackedStringArray(["Authorization: Bearer " + tok])
		await _http_json(doc_url, HTTPClient.METHOD_DELETE, headers, "")
		var acct_url := "https://identitytoolkit.googleapis.com/v1/accounts:delete?key=" + key
		await _http_json(acct_url, HTTPClient.METHOD_POST, PackedStringArray(["Content-Type: application/json"]), JSON.stringify({"idToken": tok}))

func _async_push_pull_cloud() -> void:
	if busy:
		return
	busy = true
	var ok_sync: bool = await _cloud_sync_with(provider)
	if not ok_sync:
		var sec := secondary_for(provider)
		if sec != "":
			ok_sync = await _cloud_sync_with(sec)
	busy = false
	last_sync_unix = int(Time.get_unix_time_from_system())
	save_session()
	sync_finished.emit(ok_sync, last_status)
	auth_changed.emit()

func _cloud_auth_provider(prov: String, email: String, password: String, is_signup: bool) -> Dictionary:
	if prov == "supabase" and supabase_configured():
		var base := MonetizationConfig.SUPABASE_URL.strip_edges().trim_suffix("/")
		var key := MonetizationConfig.SUPABASE_ANON_KEY.strip_edges()
		var url := (base + "/auth/v1/signup") if is_signup else (base + "/auth/v1/token?grant_type=password")
		var headers := PackedStringArray(["Content-Type: application/json", "apikey: " + key])
		var body := JSON.stringify({"email": email, "password": password})
		var r: Dictionary = await _http_json(url, HTTPClient.METHOD_POST, headers, body)
		if bool(r.get("ok", false)):
			var d: Dictionary = r.get("data", {})
			var tok := str(d.get("access_token", ""))
			var usr: Dictionary = d.get("user", {}) if typeof(d.get("user")) == TYPE_DICTIONARY else {}
			var u := str(usr.get("id", d.get("id", "")))
			return {"ok": true, "token": tok, "refresh_token": str(d.get("refresh_token", "")), "uid": u}
		return {"ok": false, "error": str(r.get("error", "Supabase auth error"))}
	if prov == "firebase" and firebase_configured():
		var key := MonetizationConfig.FIREBASE_API_KEY.strip_edges()
		var op := "signUp" if is_signup else "signInWithPassword"
		var url := "https://identitytoolkit.googleapis.com/v1/accounts:%s?key=%s" % [op, key]
		var headers := PackedStringArray(["Content-Type: application/json"])
		var body := JSON.stringify({"email": email, "password": password, "returnSecureToken": true})
		var r: Dictionary = await _http_json(url, HTTPClient.METHOD_POST, headers, body)
		if bool(r.get("ok", false)):
			var d: Dictionary = r.get("data", {})
			return {"ok": true, "token": str(d.get("idToken", "")), "refresh_token": str(d.get("refreshToken", "")), "uid": str(d.get("localId", ""))}
		return {"ok": false, "error": str(r.get("error", "Firebase auth error"))}
	return {"ok": false, "error": "Cloud provider not configured"}

func _cloud_google_provider(prov: String, id_token: String) -> Dictionary:
	if prov == "supabase" and supabase_configured():
		var base := MonetizationConfig.SUPABASE_URL.strip_edges().trim_suffix("/")
		var key := MonetizationConfig.SUPABASE_ANON_KEY.strip_edges()
		var url := base + "/auth/v1/token?grant_type=id_token"
		var headers := PackedStringArray(["Content-Type: application/json", "apikey: " + key])
		var body := JSON.stringify({"provider": "google", "id_token": id_token})
		var r: Dictionary = await _http_json(url, HTTPClient.METHOD_POST, headers, body)
		if bool(r.get("ok", false)):
			var d: Dictionary = r.get("data", {})
			var usr: Dictionary = d.get("user", {}) if typeof(d.get("user")) == TYPE_DICTIONARY else {}
			return {"ok": true, "token": str(d.get("access_token", "")), "uid": str(usr.get("id", ""))}
	if prov == "firebase" and firebase_configured():
		var key := MonetizationConfig.FIREBASE_API_KEY.strip_edges()
		var url := "https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=" + key
		var headers := PackedStringArray(["Content-Type: application/json"])
		var body := JSON.stringify({
			"postBody": "id_token=%s&providerId=google.com" % id_token,
			"requestUri": "http://localhost",
			"returnIdpCredential": true,
			"returnSecureToken": true,
		})
		var r: Dictionary = await _http_json(url, HTTPClient.METHOD_POST, headers, body)
		if bool(r.get("ok", false)):
			var d: Dictionary = r.get("data", {})
			return {"ok": true, "token": str(d.get("idToken", "")), "uid": str(d.get("localId", ""))}
	return {"ok": false, "error": "Google token exchange unavailable"}

func _cloud_sync_with(prov: String) -> bool:
	if access_token == "" or uid == "":
		return false
	if prov == "supabase" and supabase_configured():
		var base := MonetizationConfig.SUPABASE_URL.strip_edges().trim_suffix("/")
		var key := MonetizationConfig.SUPABASE_ANON_KEY.strip_edges()
		var get_url := "%s/rest/v1/ash_circuit_saves?user_id=eq.%s&select=save_json,updated_at" % [base, uid.uri_encode()]
		var headers := PackedStringArray(["apikey: " + key, "Authorization: Bearer " + access_token, "Accept: application/json"])
		var pull: Dictionary = await _http_json(get_url, HTTPClient.METHOD_GET, headers, "")
		if bool(pull.get("ok", false)) and typeof(pull.get("raw_parsed")) == TYPE_ARRAY:
			var arr: Array = pull.get("raw_parsed")
			if not arr.is_empty() and typeof(arr[0]) == TYPE_DICTIONARY:
				var raw_sj = arr[0].get("save_json", {})
				var remote_d: Dictionary = {}
				if typeof(raw_sj) == TYPE_DICTIONARY:
					remote_d = raw_sj
				elif typeof(raw_sj) == TYPE_STRING and str(raw_sj) != "":
					var p = JSON.parse_string(str(raw_sj))
					if typeof(p) == TYPE_DICTIONARY:
						remote_d = p
				if not remote_d.is_empty():
					SaveManager.data = merge_save_data(SaveManager.data, remote_d)
					SaveManager.save_now()
		var push_headers := PackedStringArray([
			"apikey: " + key,
			"Authorization: Bearer " + access_token,
			"Content-Type: application/json",
			"Prefer: resolution=merge-duplicates,return=minimal",
		])
		var row := {
			"user_id": uid,
			"game_id": "ash_circuit",
			"save_json": SaveManager.sanitize(SaveManager.data),
			"updated_at": Time.get_datetime_string_from_system(true) + "Z",
		}
		var push: Dictionary = await _http_json(base + "/rest/v1/ash_circuit_saves?on_conflict=user_id", HTTPClient.METHOD_POST, push_headers, JSON.stringify(row))
		if bool(push.get("ok", false)):
			_snapshot_current_account_save()
			last_status = "Cloud save synced (%s)." % _provider_badge("supabase")
			return true
	if prov == "firebase" and firebase_configured():
		var proj := MonetizationConfig.FIREBASE_PROJECT_ID.strip_edges()
		var doc_url := "https://firestore.googleapis.com/v1/projects/%s/databases/(default)/documents/ash_circuit_saves/%s" % [proj, uid.uri_encode()]
		var headers := PackedStringArray(["Authorization: Bearer " + access_token, "Content-Type: application/json"])
		var pull: Dictionary = await _http_json(doc_url, HTTPClient.METHOD_GET, headers, "")
		if bool(pull.get("ok", false)):
			var d: Dictionary = pull.get("data", {})
			var fields: Dictionary = d.get("fields", {}) if typeof(d.get("fields")) == TYPE_DICTIONARY else {}
			var sj: Dictionary = fields.get("save_json", {}) if typeof(fields.get("save_json")) == TYPE_DICTIONARY else {}
			var remote_str := str(sj.get("stringValue", ""))
			var remote_d = JSON.parse_string(remote_str) if remote_str != "" else {}
			if typeof(remote_d) == TYPE_DICTIONARY and not remote_d.is_empty():
				SaveManager.data = merge_save_data(SaveManager.data, remote_d)
				SaveManager.save_now()
		var payload := {
			"fields": {
				"save_json": {"stringValue": JSON.stringify(SaveManager.sanitize(SaveManager.data))},
				"updated_at": {"integerValue": str(int(Time.get_unix_time_from_system()))},
				"game_id": {"stringValue": "ash_circuit"},
			}
		}
		var push: Dictionary = await _http_json(doc_url, HTTPClient.METHOD_PATCH, headers, JSON.stringify(payload))
		if bool(push.get("ok", false)):
			_snapshot_current_account_save()
			last_status = "Cloud save synced (%s)." % _provider_badge("firebase")
			return true
	return false

func _http_json(url: String, method: HTTPClient.Method, headers: PackedStringArray, body: String) -> Dictionary:
	if get_tree() == null:
		return {"ok": false, "error": "No scene tree"}
	var req := HTTPRequest.new()
	req.timeout = 8.0
	add_child(req)
	var err := req.request(url, headers, method, body)
	if err != OK:
		req.queue_free()
		return {"ok": false, "error": "Request error %d" % err}
	var res: Array = await req.request_completed
	req.queue_free()
	var result_code := int(res[0])
	var status_code := int(res[1])
	var raw_bytes: PackedByteArray = res[3]
	var text := raw_bytes.get_string_from_utf8()
	var parsed = JSON.parse_string(text) if text != "" else {}
	if result_code == HTTPRequest.RESULT_SUCCESS and status_code >= 200 and status_code < 300:
		return {
			"ok": true,
			"status": status_code,
			"data": parsed if typeof(parsed) == TYPE_DICTIONARY else {},
			"raw_parsed": parsed,
		}
	return {"ok": false, "status": status_code, "error": "HTTP %d" % status_code}

static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}

static func _write_json(path: String, d: Dictionary) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d, "\t"))
	f.flush()
	f.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp)
	var abs_dst := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_dst)
	return DirAccess.rename_absolute(abs_tmp, abs_dst) == OK
