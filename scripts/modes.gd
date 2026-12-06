extends RefCounted

## Modes: each mode is a synthetic stage built from a campaign stage (the template keeps
## its biome, hazard, music and foe mix), plus a few rules Game reads while the run is live.

const BOSS_ORDER := ["boss", "cinder", "mimic", "titan", "brood", "witch", "herald", "lich", "ashking"]

static func info(id: String) -> Dictionary:
	for m in ContentDB.modes.get("modes", []):
		if str(m.get("id", "")) == id:
			return m
	return {}

static func unlocked(id: String) -> bool:
	var m: Dictionary = info(id)
	if m.is_empty():
		return false
	if m.has("need_bosses"):
		return beaten_bosses().size() >= int(m.need_bosses)
	var need = int(m.get("need_stage", 1))
	return SaveManager.data.get("cleared_stages", []).has(need)

## Bosses the save has beaten in the campaign, in campaign order.
static func beaten_bosses() -> Array:
	var out: Array = []
	var cleared: Array = SaveManager.data.get("cleared_stages", [])
	for st in ContentDB.stages:
		var b = str(st.get("boss", ""))
		if b != "" and cleared.has(int(st.get("id", 0))) and not out.has(b):
			out.append(b)
	return out

static func furthest_stage() -> int:
	var best = 1
	for n in SaveManager.data.get("cleared_stages", []):
		best = maxi(best, int(n))
	return mini(best, ContentDB.stage_count())

static func _copy(n: int) -> Dictionary:
	return ContentDB.stage(n).duplicate(true)

## ENDLESS: the template stage's own waves first (its usual build-up), then its last wave
## repeated in ever faster waves; a boss every 150 s.
static func endless(biome_index: int) -> Dictionary:
	var cfg: Dictionary = ContentDB.modes.get("endless", {})
	var stages: Array = cfg.get("biome_stages", [8])
	var n = int(stages[clampi(biome_index, 0, stages.size() - 1)])
	var st = _copy(n)
	var last: Dictionary = st.waves[st.waves.size() - 1]
	var waves: Array = []
	var t0 = 0.0
	for w0 in st.waves:
		var w = w0.duplicate(true)
		w.until = minf(float(w0.get("until", 40.0)), 1.0e6)
		t0 = float(w.until)
		waves.append(w)
	var wl = float(cfg.get("wave_len", 40.0))
	for k in 60 - waves.size():
		var w = last.duplicate(true)
		w.until = t0 + wl * float(k + 1)
		w.interval = maxf(0.3, float(last.get("interval", 0.8)) * pow(0.975, k + 1))
		waves.append(w)
	st.waves = waves
	st.clear = 1.0e9
	st.boss = ""
	st.cap = int(st.get("cap", 16))
	st.drafts = cfg.get("draft_times", [25, 60, 100])
	st.mode = "endless"
	st.template = n
	st.name = "Endless: " + str(ContentDB.biome_for_stage(n).get("name", "Ash"))
	var queue: Array = []
	for b in BOSS_ORDER:
		if ContentDB.boss_stage(b) <= n + 2:
			queue.append(b)
	if queue.is_empty():
		queue = ["boss"]
	st.boss_queue = queue
	st.boss_every = float(cfg.get("boss_every", 150.0))
	return st

## Per-minute toughness in Endless: +9% foe health a minute after the second.
static func endless_hp_scale(t: float) -> float:
	return 1.0 + 0.09 * maxf(0.0, t / 60.0 - 2.0)

## DAILY: stage, rule and weapon from the date. The stage is one you can reach.
static func daily_pick(day: String) -> Dictionary:
	# A seeded generator spreads neighbouring dates apart (raw string hashes of
	# consecutive dates sit close together and kept picking the same rule).
	var r = RandomNumberGenerator.new()
	r.seed = ("daily:" + day).hash()
	var reach = furthest_stage()
	var stage_n = 1 + int(r.randi() % maxi(1, reach))
	if ContentDB.stage(stage_n).get("boss", "") != "" and stage_n > 1:
		stage_n -= 1
	var muts: Array = ContentDB.mutator_order
	var mut = str(muts[r.randi() % muts.size()]) if muts.size() else ""
	var weps: Array = []
	for w in ContentDB.weapon_order:
		if SaveManager.data.unlocked_weapons.has(w):
			weps.append(w)
	var wep = str(weps[r.randi() % weps.size()]) if weps.size() else "orbit"
	return {"stage": stage_n, "mutator": mut, "weapon": wep, "day": day}

## The day's pick is kept in the save the first time it is made, so clearing more stages
## (or a new weapon) never changes today's run halfway through the day.
static func daily_today(day: String) -> Dictionary:
	var bests = SaveManager.data.get("mode_best", {})
	if typeof(bests) == TYPE_DICTIONARY:
		var kept = bests.get("daily_pick", {})
		if typeof(kept) == TYPE_DICTIONARY and str(kept.get("day", "")) == day and ContentDB.stage(int(kept.get("stage", 0))).size() > 0 and SaveManager.data.unlocked_weapons.has(str(kept.get("weapon", ""))):
			return kept
	var p = daily_pick(day)
	if typeof(bests) != TYPE_DICTIONARY:
		bests = {}
	bests.daily_pick = p
	SaveManager.data.mode_best = bests
	return p

static func daily(day: String) -> Dictionary:
	var p = daily_today(day)
	var st = _copy(int(p.stage))
	st.mode = "daily"
	st.template = int(p.stage)
	st.name = "Daily: " + str(st.get("name", "Ash"))
	st.daily = p
	return st

## BOSS RUSH: every beaten boss in order, a draft before and after each, almost no adds.
static func bossrush() -> Dictionary:
	var queue = beaten_bosses()
	if queue.is_empty():
		queue = ["boss"]
	var st = _copy(10)
	st.waves = [{"until": 1.0e9, "interval": 3.2, "mix": {"basic": 3, "fast": 1}}]
	st.cap = 6
	st.clear = 1.0e9
	st.boss = ""
	st.drafts = [0.6, 1.2]
	st.mode = "bossrush"
	st.template = 10
	st.name = "Boss Rush"
	st.boss_queue = queue
	st.boss_gap = 4.0
	st.first_boss_at = 3.0
	return st

## WEEKLY TRIAL: this week's twist on a tier's template stage.
static func week_key() -> String:
	var unix = int(Time.get_unix_time_from_system())
	# Weeks start on Monday (the epoch was a Thursday).
	var week = int(floor(float(unix + 3 * 86400) / 604800.0))
	return "w%d" % week

static func trial_of_week(key: String) -> Dictionary:
	var trials: Array = ContentDB.modes.get("trials", [])
	if trials.is_empty():
		return {}
	var n = int(key.trim_prefix("w"))
	return trials[posmod(n, trials.size())]

static func trial_tier_open(tier: int) -> bool:
	var tiers: Array = ContentDB.modes.get("trial_tiers", [])
	if tier < 0 or tier >= tiers.size():
		return false
	return SaveManager.data.get("cleared_stages", []).has(int(tiers[tier].stage))

static func trial(key: String, tier: int) -> Dictionary:
	var tiers: Array = ContentDB.modes.get("trial_tiers", [])
	var td: Dictionary = tiers[clampi(tier, 0, tiers.size() - 1)]
	var tr: Dictionary = trial_of_week(key)
	var n = int(td.stage)
	var st = _copy(n)
	st.mode = "trial"
	st.template = n
	st.trial = tr
	st.tier = tier
	st.name = "%s (%s)" % [str(tr.get("name", "Trial")), str(td.name)]
	var cap_mult = float(tr.get("cap_mult", 1.0))
	st.cap = int(round(float(st.get("cap", 16)) * cap_mult))
	for w in st.waves:
		w.interval = float(w.get("interval", 1.0)) * float(tr.get("interval_mult", 1.0))
		if float(tr.get("elite_mult", 1.0)) != 1.0 and w.mix.has("elite"):
			w.mix.elite = float(w.mix.elite) * float(tr.elite_mult)
	if tr.has("affix_chance"):
		st.affix_chance = maxf(float(st.get("affix_chance", 0.0)), float(tr.affix_chance))
	if tr.has("foe_hp_mult"):
		st.foe_hp_mult = float(st.get("foe_hp_mult", 1.0)) * float(tr.foe_hp_mult)
	if tr.has("clear_mult"):
		st.clear = float(st.get("clear", 120.0)) * float(tr.clear_mult)
		var scale = float(tr.clear_mult)
		for w in st.waves:
			w.until = float(w.until) * scale
		var dr: Array = []
		for d in st.get("drafts", [35, 80]):
			dr.append(float(d) * scale * 0.8)
		dr.append(float(st.clear) * 0.8)
		st.drafts = dr
	if bool(tr.get("twin_boss", false)):
		var first = str(st.get("boss", ""))
		var queue: Array = []
		if first != "":
			queue.append(first)
		for b in beaten_bosses():
			if not queue.has(b) and queue.size() < 2:
				queue.append(b)
		while queue.size() < 2:
			queue.append("boss")
		st.boss = ""
		st.boss_queue = queue
		st.first_boss_at = float(st.get("clear", 100.0))
		st.boss_gap = 5.0
		st.clear = 1.0e9
	return st
