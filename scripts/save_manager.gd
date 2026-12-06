extends Node

const SAVE_NAME = "user://ash_circuit_save.json"
var data: Dictionary = {}

func _ready() -> void:
	data = default_data()
	var loaded = read_save(SAVE_NAME)
	if loaded.is_empty():
		data = default_data()
		save_now()
	else:
		data = loaded
	_ensure_orbit()

func default_data() -> Dictionary:
	return {
		"version": 2,
		"ash": 0,
		"nodes": [],
		"unlocked_weapons": ["orbit"],
		"selected_weapon": "orbit",
		"mastery_xp": {"orbit": 0, "hammer": 0, "chain": 0, "lance": 0, "fan": 0, "pike": 0, "field": 0, "burst": 0, "boomerang": 0, "crossbow": 0, "bombs": 0, "frost": 0, "flame": 0, "totem": 0, "scythe": 0, "wolves": 0, "chakram": 0, "glaive": 0, "sentinel": 0, "meteor": 0},
		"evolutions": [],
		"best_score": 0,
		"best_wave": 0,
		"boss_kills": 0,
		"runs": 0,
		"selected_stage": 1,
		"cleared_stages": [],
		"best_clear": {},
		"owned_gear": {},
		"equipped_gear": {"helm": "", "plate": "", "charm": "", "ring": "", "amulet": "", "relic": ""},
		"hero": "knight",
		"heroes": ["knight"],
		"settings": {
			"music": 0.62,
			"sfx": 0.82,
			"vibration": true,
			"shake": true,
			"damage_numbers": true,
		},
		"cosmetics": {
			"remove_ads": false,
			"supporter": false,
			"owned_capes": ["ash"],
			"equipped_cape": "ash",
			"owned_knights": ["steel"],
			"equipped_knight": "steel",
			"owned_trails": ["ash"],
			"equipped_trail": "ash",
		},
		"owned_products": [],
		"processed_tokens": [],
		"reroll_bank": 0,
		"ad_day": "",
		"ad_count": 0,
		"tutorial_done": false,
		"stage_falls": {},
		"codex_seen": {},
		"codex_kills": {},
		"affix_kills": {},
		"mode_best": {},
		"meta": preload("res://scripts/meta.gd").default_meta(),
	}

## A {String: positive int} map from untrusted data (codex counters).
static func count_dict(raw, cap: int = 99999999) -> Dictionary:
	var out: Dictionary = {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for k in raw.keys():
		if typeof(k) != TYPE_STRING or str(k).length() > 40:
			continue
		var v = raw[k]
		if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
			continue
		var n = clampi(int(v), 0, cap)
		if n > 0:
			out[str(k)] = n
	return out

func save_now() -> bool:
	return write_atomic(SAVE_NAME, data)

func write_atomic(path: String, payload: Dictionary) -> bool:
	var tmp = path + ".tmp"
	var f = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Cannot open save tmp")
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.flush()
	f.close()
	if not _valid(parse_file(tmp)):
		push_error("Refusing to commit invalid save")
		return false
	var abs_path = ProjectSettings.globalize_path(path)
	var abs_tmp = ProjectSettings.globalize_path(tmp)
	var abs_bak = ProjectSettings.globalize_path(path + ".bak")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_bak)
		DirAccess.rename_absolute(abs_path, abs_bak)
	var err = DirAccess.rename_absolute(abs_tmp, abs_path)
	if err != OK:
		push_error("Save rename failed %s" % err)
		return false
	return true

func read_save(path: String) -> Dictionary:
	var parsed = parse_file(path)
	if _valid(parsed):
		return sanitize(parsed)
	var bak = parse_file(path + ".bak")
	if _valid(bak):
		var corrupt = ProjectSettings.globalize_path(path + ".corrupt")
		DirAccess.remove_absolute(corrupt)
		DirAccess.rename_absolute(ProjectSettings.globalize_path(path), corrupt)
		write_atomic(path, bak)
		return sanitize(bak)
	return {}

func parse_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed

func _valid(d: Dictionary) -> bool:
	if d.is_empty():
		return false
	if typeof(d.get("version")) != TYPE_FLOAT and typeof(d.get("version")) != TYPE_INT:
		return false
	if typeof(d.get("nodes")) != TYPE_ARRAY:
		return false
	if not (typeof(d.get("ash")) == TYPE_INT or typeof(d.get("ash")) == TYPE_FLOAT):
		return false
	return true

func sanitize(d: Dictionary) -> Dictionary:
	var base = default_data()
	base.version = int(d.get("version", 1))
	base.ash = max(0, int(d.get("ash", 0)))
	base.nodes = []
	for n in d.get("nodes", []):
		if typeof(n) == TYPE_STRING and not base.nodes.has(n):
			base.nodes.append(n)
	base.unlocked_weapons = []
	var unlocked = d.get("unlocked_weapons", ["orbit"])
	if typeof(unlocked) == TYPE_ARRAY:
		for w in unlocked:
			if typeof(w) == TYPE_STRING and not base.unlocked_weapons.has(w):
				base.unlocked_weapons.append(w)
	if not base.unlocked_weapons.has("orbit"):
		base.unlocked_weapons.append("orbit")
	var sel = str(d.get("selected_weapon", "orbit"))
	base.selected_weapon = sel if base.unlocked_weapons.has(sel) else "orbit"
	var mx: Dictionary = base.mastery_xp
	var incoming = d.get("mastery_xp", {})
	if typeof(incoming) == TYPE_DICTIONARY:
		for k in mx.keys():
			mx[k] = max(0, int(incoming.get(k, 0)))
	base.mastery_xp = mx
	base.evolutions = []
	var evo = d.get("evolutions", [])
	if typeof(evo) == TYPE_ARRAY:
		for w in evo:
			if typeof(w) == TYPE_STRING and base.mastery_xp.has(w) and not base.evolutions.has(w):
				base.evolutions.append(w)
	# Heroes: unlocked ids (the knight always) and the chosen one.
	base.heroes = ["knight"]
	var hz = d.get("heroes", [])
	if typeof(hz) == TYPE_ARRAY:
		for h in hz:
			if typeof(h) == TYPE_STRING and ContentDB.heroes.has(h) and not base.heroes.has(h):
				base.heroes.append(h)
	var hsel = str(d.get("hero", "knight"))
	base.hero = hsel if base.heroes.has(hsel) else "knight"
	base.best_score = max(0, int(d.get("best_score", 0)))
	base.best_wave = max(0, int(d.get("best_wave", 0)))
	base.boss_kills = max(0, int(d.get("boss_kills", 0)))
	base.runs = max(0, int(d.get("runs", 0)))
	# First-run tips. Older saves without the flag that have already played count as done.
	var cleared_any = typeof(d.get("cleared_stages")) == TYPE_ARRAY and not d.get("cleared_stages").is_empty()
	base.tutorial_done = bool(d.get("tutorial_done", false)) or (not d.has("tutorial_done") and (base.runs > 0 or cleared_any))
	# Falls in a row per uncleared stage (drives Resolve hearts).
	var falls: Dictionary = {}
	var inf = d.get("stage_falls", {})
	if typeof(inf) == TYPE_DICTIONARY:
		for k in inf.keys():
			var sid = int(str(k)) if str(k).is_valid_int() else 0
			if sid >= 1 and sid <= 100:
				var n = clampi(int(inf[k]) if (typeof(inf[k]) == TYPE_INT or typeof(inf[k]) == TYPE_FLOAT) else 0, 0, 999)
				if n > 0:
					falls[str(sid)] = n
	base.stage_falls = falls
	base.mode_best = sanitize_mode_best(d.get("mode_best", {}))
	base.meta = preload("res://scripts/meta.gd").sanitize(d.get("meta", {}))
	base.codex_seen = count_dict(d.get("codex_seen", {}), 1)
	base.codex_kills = count_dict(d.get("codex_kills", {}))
	base.affix_kills = count_dict(d.get("affix_kills", {}))
	var st: Dictionary = base.settings
	var ins = d.get("settings", {})
	if typeof(ins) == TYPE_DICTIONARY:
		st.music = clampf(float(ins.get("music", st.music)), 0.0, 1.0)
		st.sfx = clampf(float(ins.get("sfx", st.sfx)), 0.0, 1.0)
		st.vibration = bool(ins.get("vibration", true))
		st.shake = bool(ins.get("shake", true))
		st.damage_numbers = bool(ins.get("damage_numbers", true))
	base.settings = st
	var cos: Dictionary = base.cosmetics
	var inc = d.get("cosmetics", {})
	if typeof(inc) == TYPE_DICTIONARY:
		cos.remove_ads = bool(inc.get("remove_ads", false))
		var owned: Array = []
		var raw_owned = inc.get("owned_capes", ["ash"])
		if typeof(raw_owned) == TYPE_ARRAY:
			for c in raw_owned:
				if typeof(c) == TYPE_STRING and not owned.has(c):
					owned.append(c)
		if not owned.has("ash"):
			owned.append("ash")
		cos.owned_capes = owned
		var eq = str(inc.get("equipped_cape", "ash"))
		cos.equipped_cape = eq if owned.has(eq) else "ash"
		cos.supporter = bool(inc.get("supporter", false))
		var knights: Array = []
		var raw_knights = inc.get("owned_knights", ["steel"])
		if typeof(raw_knights) == TYPE_ARRAY:
			for c in raw_knights:
				if typeof(c) == TYPE_STRING and Palette.KNIGHTS.has(c) and not knights.has(c):
					knights.append(c)
		if not knights.has("steel"):
			knights.append("steel")
		cos.owned_knights = knights
		var kid = str(inc.get("equipped_knight", "steel"))
		cos.equipped_knight = kid if knights.has(kid) else "steel"
		var trails: Array = []
		var raw_trails = inc.get("owned_trails", ["ash"])
		if typeof(raw_trails) == TYPE_ARRAY:
			for c in raw_trails:
				if typeof(c) == TYPE_STRING and Palette.TRAILS.has(c) and not trails.has(c):
					trails.append(c)
		if not trails.has("ash"):
			trails.append("ash")
		cos.owned_trails = trails
		var tid = str(inc.get("equipped_trail", "ash"))
		cos.equipped_trail = tid if trails.has(tid) else "ash"
	base.cosmetics = cos
	base.owned_products = []
	for pid in d.get("owned_products", []):
		if typeof(pid) == TYPE_STRING and not base.owned_products.has(pid):
			base.owned_products.append(pid)
	base.processed_tokens = []
	for tok in d.get("processed_tokens", []):
		if typeof(tok) == TYPE_STRING and tok != "" and not base.processed_tokens.has(tok):
			base.processed_tokens.append(tok)
	base.reroll_bank = clampi(int(d.get("reroll_bank", 0)), 0, 3)
	base.ad_day = str(d.get("ad_day", ""))
	base.ad_count = max(0, int(d.get("ad_count", 0)))
	base.selected_stage = max(1, int(d.get("selected_stage", 1)))
	base.cleared_stages = []
	for s in d.get("cleared_stages", []):
		var stage_n = int(s)
		if stage_n > 0 and not base.cleared_stages.has(stage_n):
			base.cleared_stages.append(stage_n)
	base.best_clear = {}
	var raw_best = d.get("best_clear", {})
	if typeof(raw_best) == TYPE_DICTIONARY:
		for k in raw_best.keys():
			var tv = float(raw_best[k])
			if is_finite(tv) and tv > 0.0:
				base.best_clear[str(k)] = tv
	base.owned_gear = {}
	var raw_gear = d.get("owned_gear", {})
	if typeof(raw_gear) == TYPE_DICTIONARY:
		for gid in raw_gear.keys():
			var piece: Dictionary = ContentDB.gear_item(str(gid))
			if piece.is_empty():
				continue
			var entry = raw_gear[gid]
			var subs: Array = []
			if typeof(entry) == TYPE_DICTIONARY and typeof(entry.get("subs", [])) == TYPE_ARRAY:
				var seen := {}
				var main = str(piece.get("stat", ""))
				var cap = 1
				var tier = int(piece.get("tier", 1))
				if tier >= 5:
					cap = 3
				elif tier >= 3:
					cap = 2
				for sub in entry.get("subs", []):
					if subs.size() >= cap:
						break
					if typeof(sub) != TYPE_DICTIONARY:
						continue
					var stat = str(sub.get("stat", ""))
					if stat == "" or stat == main or seen.has(stat):
						continue
					if stat not in ["max_hp", "move_speed", "dash_cd", "pickup", "thorn", "coin_find", "dash_speed", "hurt_iframes"]:
						continue
					var sv = float(sub.get("value", 0.0))
					if not is_finite(sv):
						continue
					seen[stat] = true
					subs.append({"stat": stat, "value": sv})
			base.owned_gear[str(gid)] = {"subs": subs}
	base.equipped_gear = {}
	for slot in ContentDB.GEAR_SLOTS:
		base.equipped_gear[slot] = ""
	var raw_eq = d.get("equipped_gear", {})
	if typeof(raw_eq) == TYPE_DICTIONARY:
		for slot in ContentDB.GEAR_SLOTS:
			var eid = str(raw_eq.get(slot, ""))
			if base.owned_gear.has(eid) and str(ContentDB.gear_item(eid).get("slot", "")) == slot:
				base.equipped_gear[slot] = eid
	return base

static func _pos_time(v) -> float:
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return 0.0
	var f = float(v)
	return f if is_finite(f) and f > 0.0 and f < 1.0e7 else 0.0

static func _count(v, cap: int = 99999) -> int:
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return 0
	var f = float(v)
	return clampi(int(f), 0, cap) if is_finite(f) else 0

## Local mode bests. Only known keys and sane numbers survive.
static func sanitize_mode_best(raw) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var e = raw.get("endless", {})
	if typeof(e) == TYPE_DICTIONARY:
		var ee := {}
		for k in e.keys():
			if str(k).is_valid_int() and _pos_time(e[k]) > 0.0:
				ee[str(k)] = _pos_time(e[k])
		out.endless = ee
	out.endless_bosses = _count(raw.get("endless_bosses", 0), 999)
	var b = raw.get("bossrush", {})
	if typeof(b) == TYPE_DICTIONARY:
		var bb := {"most": _count(b.get("most", 0), 99)}
		for k in b.keys():
			if str(k).is_valid_int() and _pos_time(b[k]) > 0.0:
				bb[str(k)] = _pos_time(b[k])
		out.bossrush = bb
	var dd = raw.get("daily", {})
	if typeof(dd) == TYPE_DICTIONARY:
		var days := {}
		var keys = dd.keys()
		keys.sort()
		for k in keys.slice(maxi(0, keys.size() - 14)):
			var rec = dd[k]
			if typeof(rec) == TYPE_DICTIONARY and str(k).length() == 10:
				days[str(k)] = {"best": _count(rec.get("best", 0), 99999999), "cleared": bool(rec.get("cleared", false))}
		out.daily = days
	var dp = raw.get("daily_pick", {})
	if typeof(dp) == TYPE_DICTIONARY and dp.has("day"):
		out.daily_pick = {"day": str(dp.get("day", "")), "stage": _count(dp.get("stage", 1), 100), "mutator": str(dp.get("mutator", "")), "weapon": str(dp.get("weapon", "orbit"))}
	var tr = raw.get("trial", {})
	if typeof(tr) == TYPE_DICTIONARY:
		var tiers: Array = []
		var rt = tr.get("tiers", [])
		if typeof(rt) == TYPE_ARRAY:
			for x in rt:
				var n = _count(x, 2)
				if (typeof(x) == TYPE_INT or typeof(x) == TYPE_FLOAT) and not tiers.has(n):
					tiers.append(n)
		out.trial = {"week": str(tr.get("week", "")), "tiers": tiers}
	out.trial_clears = _count(raw.get("trial_clears", 0), 99999)
	var asc = _count(raw.get("ascension", 0), 10)
	if asc > 0:
		out.ascension = asc
	var max_asc = _count(raw.get("max_ascension", 0), 10)
	if max_asc > 0:
		out.max_ascension = max_asc
	var sf = _count(raw.get("soul_forging", 0), 9999)
	if sf > 0:
		out.soul_forging = sf
	return out

func _ensure_orbit() -> void:
	if not data.unlocked_weapons.has("orbit"):
		data.unlocked_weapons.append("orbit")
	if not data.unlocked_weapons.has(data.selected_weapon):
		data.selected_weapon = "orbit"

func setting(key: String, fallback = null):
	return data.get("settings", {}).get(key, fallback)

func cape_id() -> String:
	var id = str(data.get("cosmetics", {}).get("equipped_cape", "ash"))
	var owned: Array = data.get("cosmetics", {}).get("owned_capes", ["ash"])
	if not owned.has(id):
		return "ash"
	return id

func try_equip_cape(id: String) -> bool:
	var owned: Array = data.cosmetics.get("owned_capes", [])
	if not owned.has(id):
		return false
	data.cosmetics.equipped_cape = id
	save_now()
	return true

# Store hooks. Nothing in the UI calls these. They only succeed if a real
# receipt flag is passed in by a future store integration.
func grant_remove_ads(receipt_ok: bool) -> bool:
	if not receipt_ok:
		return false
	data.cosmetics.remove_ads = true
	save_now()
	return true

func grant_cape(id: String, receipt_ok: bool) -> bool:
	if not receipt_ok:
		return false
	if not Palette.CAPES.has(id):
		return false
	if not data.cosmetics.owned_capes.has(id):
		data.cosmetics.owned_capes.append(id)
	save_now()
	return true

func owns_product(pid: String) -> bool:
	return data.get("owned_products", []).has(pid)

func ads_removed() -> bool:
	return bool(data.get("cosmetics", {}).get("remove_ads", false))

func is_supporter() -> bool:
	return bool(data.get("cosmetics", {}).get("supporter", false))

func knight_id() -> String:
	var id = str(data.get("cosmetics", {}).get("equipped_knight", "steel"))
	var owned: Array = data.get("cosmetics", {}).get("owned_knights", ["steel"])
	if not owned.has(id) or not Palette.KNIGHTS.has(id):
		return "steel"
	return id

func trail_id() -> String:
	var id = str(data.get("cosmetics", {}).get("equipped_trail", "ash"))
	var owned: Array = data.get("cosmetics", {}).get("owned_trails", ["ash"])
	if not owned.has(id) or not Palette.TRAILS.has(id):
		return "ash"
	return id

func try_equip_knight(id: String) -> bool:
	var owned: Array = data.cosmetics.get("owned_knights", [])
	if not owned.has(id):
		return false
	data.cosmetics.equipped_knight = id
	save_now()
	return true

func try_equip_trail(id: String) -> bool:
	var owned: Array = data.cosmetics.get("owned_trails", [])
	if not owned.has(id):
		return false
	data.cosmetics.equipped_trail = id
	save_now()
	return true

func rewarded_today() -> int:
	if str(data.get("ad_day", "")) != Game.today_key():
		return 0
	return int(data.get("ad_count", 0))

func note_rewarded_view() -> bool:
	const MonetizationConfig = preload("res://scripts/monetization_config.gd")
	if not MonetizationConfig.ADS_LIVE:
		return false
	var key = Game.today_key()
	if str(data.get("ad_day", "")) != key:
		data.ad_day = key
		data.ad_count = 0
	if int(data.ad_count) >= MonetizationConfig.DAILY_REWARDED_CAP:
		return false
	if int(data.get("reroll_bank", 0)) >= MonetizationConfig.REROLL_BANK_CAP:
		return false
	data.ad_count = int(data.ad_count) + 1
	data.reroll_bank = int(data.reroll_bank) + 1
	save_now()
	return true

## Called only after Play Billing has verified a purchase token.
func grant_product(pid: String, token: String) -> bool:
	const MonetizationConfig = preload("res://scripts/monetization_config.gd")
	if token == "" or not MonetizationConfig.PRODUCTS.has(pid):
		return false
	if not MonetizationConfig.grant_is_cosmetic(pid):
		return false
	if data.processed_tokens.has(token):
		return false
	var grant: Dictionary = MonetizationConfig.product(pid).get("grant", {})
	if bool(grant.get("remove_ads", false)):
		data.cosmetics.remove_ads = true
	if bool(grant.get("supporter", false)):
		data.cosmetics.supporter = true
	for cape in grant.get("capes", []):
		var cid = str(cape)
		if Palette.CAPES.has(cid) and not data.cosmetics.owned_capes.has(cid):
			data.cosmetics.owned_capes.append(cid)
	for knight in grant.get("knights", []):
		var kid = str(knight)
		if Palette.KNIGHTS.has(kid) and not data.cosmetics.owned_knights.has(kid):
			data.cosmetics.owned_knights.append(kid)
	for trail in grant.get("trails", []):
		var tid = str(trail)
		if Palette.TRAILS.has(tid) and not data.cosmetics.owned_trails.has(tid):
			data.cosmetics.owned_trails.append(tid)
	if not data.owned_products.has(pid):
		data.owned_products.append(pid)
	data.processed_tokens.append(token)
	save_now()
	return true
