extends RefCounted

const SUB_STATS: Array = ["max_hp", "move_speed", "dash_cd", "pickup", "thorn", "coin_find", "dash_speed", "hurt_iframes"]

const WEIGHTS := {
	"max_hp": 40.0,
	"move_speed": 0.5,
	"dash_cd": 120.0,
	"pickup": 0.4,
	"thorn": 30.0,
	"coin_find": 80.0,
	"dash_speed": 0.2,
	"hurt_iframes": 100.0,
}

static func sub_count_for_tier(tier: int) -> int:
	var t = clampi(tier, 1, 7)
	if t <= 2:
		return 1
	if t <= 4:
		return 2
	return 3

static func forge_cap(band: int) -> int:
	match band:
		1:
			return 2
		2:
			return 5
		_:
			return 6

## The forge is a late-game sink, not a stage-4 shortcut to Inferno gear.
static func forge_cost(band: int) -> int:
	match band:
		1:
			return 30
		2:
			return 120
		_:
			return 320

## First clear that opens each forge band (band 1 is always open).
static func band_need(band: int) -> int:
	match band:
		1:
			return 0
		2:
			return 8
		_:
			return 17

static func band_unlocked(band: int) -> bool:
	var need = band_need(band)
	return need <= 0 or is_cleared(need)

## Retemper: reroll the sub-stats of an owned piece. The better roll is kept,
## so ash is never lost to a worse result, only spent on a chance at better.
static func reroll_cost(tier: int) -> int:
	return 20 + 15 * clampi(tier, 1, 7)

static func forge_blurb(band: int) -> String:
	if not band_unlocked(band):
		return "Opens after you first clear stage %d." % band_need(band)
	match band:
		1:
			return "Ash or Ember. Never above Ember."
		2:
			return "Ember, Kindling, Cinder, or sometimes Pyre. Nothing above Pyre."
		_:
			return "Cinder, Pyre, or Inferno. Relic is not forged."

static func salvage_for(tier: int) -> int:
	match clampi(tier, 1, 7):
		1:
			return 4
		2:
			return 8
		3:
			return 14
		4:
			return 22
		5:
			return 34
		6:
			return 48
		_:
			return 64

static func tier_for_stage(stage_n: int) -> int:
	if stage_n <= 4:
		return 1
	if stage_n <= 8:
		return 2
	if stage_n <= 12:
		return 3
	if stage_n <= 17:
		return 4
	if stage_n <= 22:
		return 5
	if stage_n <= 26:
		return 6
	return 7

static func is_cleared(stage_n: int) -> bool:
	for s in SaveManager.data.get("cleared_stages", []):
		if int(s) == stage_n:
			return true
	return false

static func stage_unlocked(stage_n: int) -> bool:
	if stage_n <= 1:
		return true
	if stage_n > ContentDB.stage_count():
		return false
	return is_cleared(stage_n - 1)

static func note_clear(stage_n: int, time_s: float) -> void:
	if stage_n <= 0:
		return
	if not is_cleared(stage_n):
		SaveManager.data.cleared_stages.append(stage_n)
	var best: Dictionary = SaveManager.data.get("best_clear", {})
	if typeof(best) != TYPE_DICTIONARY:
		best = {}
	var key = str(stage_n)
	var prev = float(best.get(key, 0.0))
	if prev <= 0.0 or time_s < prev:
		best[key] = time_s
	SaveManager.data.best_clear = best

static func piece_for_stage(stage_n: int, rng: RandomNumberGenerator) -> String:
	if stage_n <= 1:
		return "ash_cowl"
	var tier = tier_for_stage(stage_n)
	var pool: Array = ContentDB.gear_of_tier(tier)
	if pool.is_empty():
		return "ash_cowl"
	return str(pool[rng.randi_range(0, pool.size() - 1)])

static func roll_forge_tier(band: int, rng: RandomNumberGenerator) -> int:
	var weights := {}
	match band:
		1:
			weights = {1: 3, 2: 2}
		2:
			weights = {2: 3, 3: 3, 4: 2, 5: 1}
		_:
			weights = {4: 3, 5: 3, 6: 2}
	var cap = forge_cap(band)
	var bag: Array = []
	for t in weights.keys():
		var tier = int(t)
		if tier > cap or tier >= 7:
			continue
		for _i in int(weights[t]):
			bag.append(tier)
	if bag.is_empty():
		return 1
	return int(bag[rng.randi_range(0, bag.size() - 1)])

static func roll_piece_id(slot: String, band: int, rng: RandomNumberGenerator) -> String:
	var tier = roll_forge_tier(band, rng)
	var pool: Array = ContentDB.gear_of_slot_tier(slot, tier)
	var guard = 0
	while pool.is_empty() and tier > 1 and guard < 8:
		tier -= 1
		guard += 1
		pool = ContentDB.gear_of_slot_tier(slot, tier)
	if pool.is_empty():
		return ""
	return str(pool[rng.randi_range(0, pool.size() - 1)])

static func roll_subs(main_stat: String, tier: int, rng: RandomNumberGenerator) -> Array:
	var count = sub_count_for_tier(tier)
	var pool: Array = []
	for stat in SUB_STATS:
		if str(stat) == main_stat:
			continue
		pool.append(str(stat))
	for i in range(pool.size() - 1, 0, -1):
		var j = rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var out: Array = []
	var seen := {}
	for stat in pool:
		if out.size() >= count:
			break
		if seen.has(stat):
			continue
		seen[stat] = true
		out.append({"stat": stat, "value": sub_value(stat, tier, rng)})
	return out

static func sub_value(stat: String, tier: int, rng: RandomNumberGenerator) -> float:
	var t = clampi(tier, 1, 7)
	match stat:
		"max_hp":
			return 1.0
		"move_speed":
			return float(6 + t + rng.randi_range(0, 3))
		"dash_cd":
			return -float(3 + t) / 100.0
		"pickup":
			return float(6 + t * 2)
		"thorn":
			return 1.0
		"coin_find":
			return float(2 + t) / 100.0
		"dash_speed":
			return float(12 + t * 4)
		"hurt_iframes":
			return 0.02
		_:
			return 0.0

static func subs_score(subs: Array) -> float:
	var total = 0.0
	if typeof(subs) != TYPE_ARRAY:
		return 0.0
	for sub in subs:
		if typeof(sub) != TYPE_DICTIONARY:
			continue
		var stat = str(sub.get("stat", ""))
		var value = absf(float(sub.get("value", 0.0)))
		if not is_finite(value):
			continue
		total += float(WEIGHTS.get(stat, 1.0)) * value
	return total

static func grant_piece(id: String, subs: Array) -> Dictionary:
	var piece: Dictionary = ContentDB.gear_item(id)
	if piece.is_empty():
		return {"id": "", "kept": "", "duplicate": false, "coins": 0, "text": "", "subs": []}
	if bool(piece.get("unique", false)):
		subs = piece.get("subs", [])
	var clean = _clean_subs(subs, str(piece.get("stat", "")), int(piece.get("tier", 1)))
	var owned: Dictionary = SaveManager.data.get("owned_gear", {})
	if typeof(owned) != TYPE_DICTIONARY:
		owned = {}
	var name = str(piece.get("name", id))
	if not owned.has(id):
		owned[id] = {"subs": clean}
		SaveManager.data.owned_gear = owned
		return {
			"id": id,
			"kept": "new",
			"duplicate": false,
			"coins": 0,
			"text": "New piece.",
			"subs": clean,
		}
	var old_subs: Array = []
	var prev = owned[id]
	if typeof(prev) == TYPE_DICTIONARY:
		var raw = prev.get("subs", [])
		if typeof(raw) == TYPE_ARRAY:
			old_subs = raw
	var old_score = subs_score(old_subs)
	var new_score = subs_score(clean)
	var coins = salvage_for(int(piece.get("tier", 1)))
	SaveManager.data.ash = int(SaveManager.data.get("ash", 0)) + coins
	if new_score > old_score + 0.001:
		owned[id] = {"subs": clean}
		SaveManager.data.owned_gear = owned
		return {
			"id": id,
			"kept": "new",
			"duplicate": true,
			"coins": coins,
			"text": "Kept the new %s. The old roll became %d ash." % [name, coins],
			"subs": clean,
		}
	return {
		"id": id,
		"kept": "old",
		"duplicate": true,
		"coins": coins,
		"text": "Kept your current %s. The new roll became %d ash." % [name, coins],
		"subs": old_subs,
	}

static func _clean_subs(subs: Array, main_stat: String, tier: int) -> Array:
	var out: Array = []
	var seen := {}
	var cap = sub_count_for_tier(tier)
	if typeof(subs) != TYPE_ARRAY:
		return out
	for sub in subs:
		if out.size() >= cap:
			break
		if typeof(sub) != TYPE_DICTIONARY:
			continue
		var stat = str(sub.get("stat", ""))
		if stat == "" or stat == main_stat or seen.has(stat):
			continue
		if not SUB_STATS.has(stat):
			continue
		var value = float(sub.get("value", 0.0))
		if not is_finite(value):
			continue
		seen[stat] = true
		out.append({"stat": stat, "value": value})
	return out

static func equip_piece(id: String) -> bool:
	var piece: Dictionary = ContentDB.gear_item(id)
	if piece.is_empty():
		return false
	var owned: Dictionary = SaveManager.data.get("owned_gear", {})
	if typeof(owned) != TYPE_DICTIONARY or not owned.has(id):
		return false
	var slot = str(piece.get("slot", ""))
	if not ContentDB.GEAR_SLOTS.has(slot):
		return false
	var eq: Dictionary = SaveManager.data.get("equipped_gear", {})
	if typeof(eq) != TYPE_DICTIONARY:
		eq = {}
		for s in ContentDB.GEAR_SLOTS:
			eq[s] = ""
	eq[slot] = id
	SaveManager.data.equipped_gear = eq
	return true

static func owned_subs(id: String) -> Array:
	var owned: Dictionary = SaveManager.data.get("owned_gear", {})
	if typeof(owned) != TYPE_DICTIONARY or not owned.has(id):
		return []
	var entry = owned[id]
	if typeof(entry) != TYPE_DICTIONARY:
		return []
	var subs = entry.get("subs", [])
	if typeof(subs) != TYPE_ARRAY:
		return []
	return subs

static func apply_gear(st: Dictionary) -> void:
	var add := {
		"max_hp": 0.0,
		"move_speed": 0.0,
		"dash_cd": 0.0,
		"pickup": 0.0,
		"thorn": 0.0,
		"coin_find": 0.0,
		"dash_speed": 0.0,
		"hurt_iframes": 0.0,
	}
	var eq: Dictionary = SaveManager.data.get("equipped_gear", {})
	if typeof(eq) != TYPE_DICTIONARY:
		eq = {}
	for slot in ContentDB.GEAR_SLOTS:
		var id = str(eq.get(slot, ""))
		if id == "":
			continue
		var piece: Dictionary = ContentDB.gear_item(id)
		if piece.is_empty():
			continue
		_acc(add, str(piece.get("stat", "")), float(piece.get("value", 0.0)))
		for sub in owned_subs(id):
			if typeof(sub) != TYPE_DICTIONARY:
				continue
			_acc(add, str(sub.get("stat", "")), float(sub.get("value", 0.0)))
	for e in active_sets():
		for ef in e.get("effects", []):
			_acc(add, str(ef.get("stat", "")), float(ef.get("value", 0.0)))
	# Six slots and sets, so the caps rise a little. Still no damage from gear.
	add.max_hp = min(5.0, max(0.0, _finite(add.max_hp)))
	add.move_speed = clampf(_finite(add.move_speed), 0.0, 100.0)
	add.dash_cd = clampf(_finite(add.dash_cd), -0.45, 0.05)
	add.pickup = clampf(_finite(add.pickup), 0.0, 100.0)
	add.thorn = min(3.0, max(0.0, _finite(add.thorn)))
	add.coin_find = clampf(_finite(add.coin_find), 0.0, 0.6)
	add.dash_speed = clampf(_finite(add.dash_speed), 0.0, 180.0)
	add.hurt_iframes = clampf(_finite(add.hurt_iframes), 0.0, 0.1)
	st.max_hp = _finite(float(st.max_hp) + add.max_hp)
	st.move_speed = _finite(float(st.move_speed) + add.move_speed)
	st.dash_cd = _finite(float(st.dash_cd) + add.dash_cd)
	st.pickup = _finite(float(st.get("pickup", 96.0)) + add.pickup)
	st.thorn = _finite(float(st.thorn) + add.thorn)
	st.coin_find = _finite(float(st.get("coin_find", 1.0)) + add.coin_find)
	st.dash_speed = _finite(float(st.dash_speed) + add.dash_speed)
	st.hurt_iframes = _finite(float(st.hurt_iframes) + add.hurt_iframes)

## Equipped gear-set counts, e.g. {"warden": 2}.
static func set_counts() -> Dictionary:
	var out := {}
	var eq = SaveManager.data.get("equipped_gear", {})
	if typeof(eq) != TYPE_DICTIONARY:
		return out
	for slot in ContentDB.GEAR_SLOTS:
		var sid = str(ContentDB.gear_item(str(eq.get(slot, ""))).get("set", ""))
		if sid != "":
			out[sid] = int(out.get(sid, 0)) + 1
	return out

## Each active set bonus tier: {"set", "name", "need", "desc", "effects"}.
static func active_sets() -> Array:
	var out: Array = []
	var counts = set_counts()
	for e in ContentDB.gear_sets:
		var n = int(counts.get(str(e.get("id", "")), 0))
		for b in e.get("bonus", []):
			if n >= int(b.get("need", 99)):
				out.append({"set": str(e.id), "name": str(e.get("name", "")), "need": int(b.need), "desc": str(b.get("desc", "")), "effects": b.get("effects", [])})
	return out

static func set_line(set_id: String) -> String:
	var e: Dictionary = ContentDB.gear_set(set_id)
	if e.is_empty():
		return ""
	var n = int(set_counts().get(set_id, 0))
	var parts = PackedStringArray()
	for b in e.get("bonus", []):
		parts.append("%d: %s%s" % [int(b.need), str(b.desc), "  (on)" if n >= int(b.need) else ""])
	return "%s set %d/3   %s" % [str(e.get("name", "")), n, "   ".join(parts)]

static func _acc(add: Dictionary, stat: String, value: float) -> void:
	if not add.has(stat):
		return
	if not is_finite(value):
		return
	add[stat] = float(add[stat]) + value

static func _finite(v: float) -> float:
	if not is_finite(v):
		return 0.0
	return v

static func format_stat(stat: String, value: float) -> String:
	if not is_finite(value):
		return ""
	match stat:
		"max_hp":
			return "+%d health" % int(round(value))
		"move_speed":
			return "+%d move speed" % int(round(value))
		"dash_cd":
			if value < 0.0:
				return "Dash returns %.2fs sooner" % absf(value)
			return "Dash cooldown +%.2fs" % value
		"pickup":
			return "+%d pickup reach" % int(round(value))
		"thorn":
			return "+%d thorns" % int(round(value))
		"coin_find":
			return "+%d%% coin find" % int(round(value * 100.0))
		"dash_speed":
			return "+%d dash distance" % int(round(value))
		"hurt_iframes":
			return "+%d ms hurt grace" % int(round(value * 1000.0))
		_:
			return stat

static func compare_line(id: String) -> String:
	var piece: Dictionary = ContentDB.gear_item(id)
	if piece.is_empty():
		return ""
	var slot = str(piece.get("slot", ""))
	var eq = str(SaveManager.data.get("equipped_gear", {}).get(slot, ""))
	if eq == "":
		return "That slot is empty."
	if eq == id:
		return "Already equipped."
	var other: Dictionary = ContentDB.gear_item(eq)
	var nt = int(piece.get("tier", 1))
	var et = int(other.get("tier", 1))
	var en = str(other.get("name", eq))
	if nt > et:
		return "Stronger tier than your %s." % en
	if nt < et:
		return "Weaker than your %s." % en
	var ns = subs_score(owned_subs(id))
	var os = subs_score(owned_subs(eq))
	if ns > os + 0.001:
		return "Same tier as your %s, with a stronger roll." % en
	if ns + 0.001 < os:
		return "Weaker roll than your %s." % en
	return "Same tier as your %s." % en

static func arm_target(id: String) -> String:
	var up: Dictionary = ContentDB.upgrade(id)
	var special = str(up.get("special", ""))
	if special.begins_with("arm:"):
		return special.substr(4)
	return ""

static func mix_names(stage: Dictionary) -> String:
	var seen: Array = []
	var waves = stage.get("waves", [])
	if typeof(waves) != TYPE_ARRAY:
		return ""
	for wave in waves:
		if typeof(wave) != TYPE_DICTIONARY:
			continue
		var mix = wave.get("mix", {})
		if typeof(mix) != TYPE_DICTIONARY:
			continue
		for key in mix.keys():
			var kind = str(key)
			var spec: Dictionary = ContentDB.kind(kind)
			var name = str(spec.get("name", kind))
			if not seen.has(name):
				seen.append(name)
	var boss = str(stage.get("boss", ""))
	if boss != "":
		var spec2: Dictionary = ContentDB.kind(boss)
		var bname = str(spec2.get("name", boss))
		if not seen.has(bname):
			seen.append(bname)
	return ", ".join(seen)

## Rerolls an owned piece's sub-stats and keeps whichever roll scores higher.
static func retemper(id: String, rng: RandomNumberGenerator) -> Dictionary:
	var piece: Dictionary = ContentDB.gear_item(id)
	var owned: Dictionary = SaveManager.data.get("owned_gear", {})
	if piece.is_empty() or typeof(owned) != TYPE_DICTIONARY or not owned.has(id):
		return {"ok": false, "text": "You do not own that piece."}
	if bool(piece.get("unique", false)):
		return {"ok": false, "text": "Relics cannot be retempered."}
	var tier = int(piece.get("tier", 1))
	var cost = reroll_cost(tier)
	if int(SaveManager.data.get("ash", 0)) < cost:
		return {"ok": false, "text": "Need %d ash." % cost}
	SaveManager.data.ash = int(SaveManager.data.ash) - cost
	var old_subs: Array = owned_subs(id)
	var fresh: Array = _clean_subs(roll_subs(str(piece.get("stat", "")), tier, rng), str(piece.get("stat", "")), tier)
	var name = str(piece.get("name", id))
	if subs_score(fresh) > subs_score(old_subs) + 0.001:
		owned[id] = {"subs": fresh}
		SaveManager.data.owned_gear = owned
		return {"ok": true, "kept": "new", "cost": cost, "text": "%s took a better temper." % name, "subs": fresh}
	return {"ok": true, "kept": "old", "cost": cost, "text": "%s kept its old temper." % name, "subs": old_subs}
