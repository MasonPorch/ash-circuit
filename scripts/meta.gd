extends RefCounted

## Meta: feats (achievements), titles, daily quests, days played, run history and the
## Ash Shrine. Everything here is earned by play. Nothing is sold, nothing expires except a
## day's quests, and a missed day never takes anything away.

const Modes = preload("res://scripts/modes.gd")

static func cfg() -> Dictionary:
	return ContentDB.meta

static func default_meta() -> Dictionary:
	return {
		"feats": [],
		"titles": [],
		"title": "",
		"stats": {"kills": 0, "ash_earned": 0, "flawless": 0, "daily_clears": 0, "quests_done": 0, "coins": 0},
		"days": 0,
		"last_day": "",
		"quests": {"day": "", "list": []},
		"history": [],
		"shrine": {},
		"seen_feats": 0,
	}

static func data() -> Dictionary:
	var m = SaveManager.data.get("meta", null)
	if typeof(m) != TYPE_DICTIONARY:
		m = default_meta()
		SaveManager.data.meta = m
	elif not m.has("shrine") or not m.has("stats") or not m.has("quests") or not m.has("history"):
		var base = default_meta()
		for k in base:
			if not m.has(k):
				m[k] = base[k]
	return m

static func _num(v, cap: float = 1.0e12) -> float:
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return 0.0
	var f = float(v)
	return clampf(f, 0.0, cap) if is_finite(f) else 0.0

## Untrusted save data in, a clean meta block out.
static func sanitize(raw) -> Dictionary:
	var out = default_meta()
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var ids := {}
	for a in cfg().get("achievements", []):
		ids[str(a.id)] = true
	for f in raw.get("feats", []) if typeof(raw.get("feats", [])) == TYPE_ARRAY else []:
		if typeof(f) == TYPE_STRING and ids.has(f) and not out.feats.has(f):
			out.feats.append(f)
	var titles := all_titles()
	for t in raw.get("titles", []) if typeof(raw.get("titles", [])) == TYPE_ARRAY else []:
		if typeof(t) == TYPE_STRING and titles.has(t) and not out.titles.has(t):
			out.titles.append(t)
	var cur = str(raw.get("title", ""))
	out.title = cur if out.titles.has(cur) else ""
	var st = raw.get("stats", {})
	if typeof(st) == TYPE_DICTIONARY:
		for k in out.stats.keys():
			out.stats[k] = int(_num(st.get(k, 0)))
	out.days = int(_num(raw.get("days", 0), 100000))
	out.last_day = str(raw.get("last_day", "")).substr(0, 10)
	out.seen_feats = int(_num(raw.get("seen_feats", 0), 1000))
	var q = raw.get("quests", {})
	if typeof(q) == TYPE_DICTIONARY and typeof(q.get("list", [])) == TYPE_ARRAY:
		var qids := {}
		for qq in cfg().get("quests", []):
			qids[str(qq.id)] = qq
		var lst: Array = []
		for e in q.get("list", []):
			if typeof(e) == TYPE_DICTIONARY and qids.has(str(e.get("id", ""))) and lst.size() < 3:
				lst.append({"id": str(e.id), "prog": int(_num(e.get("prog", 0), 1.0e7)), "done": bool(e.get("done", false))})
		out.quests = {"day": str(q.get("day", "")).substr(0, 10), "list": lst}
	var h = raw.get("history", [])
	if typeof(h) == TYPE_ARRAY:
		for e in h.slice(maxi(0, h.size() - int(cfg().get("history_keep", 20)))):
			if typeof(e) == TYPE_DICTIONARY:
				out.history.append({
					"d": str(e.get("d", "")).substr(0, 10), "m": str(e.get("m", "campaign")).substr(0, 12),
					"s": int(_num(e.get("s", 0), 999)), "w": bool(e.get("w", false)),
					"t": snappedf(_num(e.get("t", 0.0), 1.0e6), 0.1), "k": int(_num(e.get("k", 0), 1.0e7)),
					"sc": int(_num(e.get("sc", 0), 1.0e9)), "a": int(_num(e.get("a", 0), 1.0e7)),
					"wp": str(e.get("wp", "")).substr(0, 16), "h": str(e.get("h", "")).substr(0, 16),
					"b": int(_num(e.get("b", 0), 999)),
				})
	var sh = raw.get("shrine", {})
	if typeof(sh) == TYPE_DICTIONARY:
		for tr in cfg().get("shrine", []):
			var r = int(_num(sh.get(str(tr.id), 0), float(cfg().get("shrine_ranks", 10))))
			if r > 0:
				out.shrine[str(tr.id)] = r
	return out

# ---------------------------------------------------------------- rewards and titles

static func all_titles() -> Dictionary:
	var out := {}
	for a in cfg().get("achievements", []):
		if a.reward.has("title"):
			out[str(a.reward.title)] = true
	for d in cfg().get("days", []):
		if d.reward.has("title"):
			out[str(d.reward.title)] = true
	return out

static func reward_text(r: Dictionary) -> String:
	if r.has("title"):
		return "Title: %s" % str(r.title)
	for k in ["cape", "knight", "trail"]:
		if r.has(k):
			var word = {"cape": "cape", "knight": "armour", "trail": "dash trail"}[k]
			return "%s %s" % [str(r[k]).capitalize(), word]
	return ""

## Adds a reward to the save. Returns false if it was already owned.
static func grant(r: Dictionary) -> bool:
	var cos: Dictionary = SaveManager.data.cosmetics
	if r.has("title"):
		var m = data()
		if m.titles.has(str(r.title)):
			return false
		m.titles.append(str(r.title))
		return true
	var keys = {"cape": ["owned_capes", Palette.CAPES], "knight": ["owned_knights", Palette.KNIGHTS], "trail": ["owned_trails", Palette.TRAILS]}
	for k in keys:
		if r.has(k):
			var id = str(r[k])
			var list: Array = cos.get(keys[k][0], [])
			if not keys[k][1].has(id) or list.has(id):
				return false
			list.append(id)
			cos[keys[k][0]] = list
			return true
	return false

static func set_title(t: String) -> bool:
	var m = data()
	if t != "" and not m.titles.has(t):
		return false
	m.title = t
	SaveManager.save_now()
	return true

# ---------------------------------------------------------------- feats

static func stat(key: String) -> float:
	var d: Dictionary = SaveManager.data
	var m = data()
	var mb: Dictionary = d.get("mode_best", {})
	match key:
		"clears":
			return float(d.get("cleared_stages", []).size())
		"boss_kills":
			return float(d.get("boss_kills", 0))
		"runs":
			return float(d.get("runs", 0))
		"codex":
			return float(d.get("codex_seen", {}).size())
		"affix_kinds":
			var n = 0
			for k in d.get("affix_kills", {}):
				if int(d.affix_kills[k]) > 0:
					n += 1
			return float(n)
		"evolutions":
			return float(d.get("evolutions", []).size())
		"heroes":
			return float(d.get("heroes", ["knight"]).size())
		"weapons":
			return float(d.get("unlocked_weapons", []).size())
		"gear":
			return float(d.get("owned_gear", {}).size())
		"endless_best":
			var top = 0.0
			for k in mb.get("endless", {}):
				top = maxf(top, float(mb.endless[k]))
			return top
		"endless_bosses":
			return float(mb.get("endless_bosses", 0))
		"rush_most":
			return float(mb.get("bossrush", {}).get("most", 0))
		"trial_clears":
			return float(mb.get("trial_clears", 0))
		"shrine_ranks":
			var n = 0
			for k in m.shrine:
				n += int(m.shrine[k])
			return float(n)
		"days":
			return float(m.days)
	return float(m.stats.get(key, 0))

## Grants every feat the save has earned and not yet been given. Returns the new feat ids.
static func check_feats() -> Array:
	var m = data()
	var fresh: Array = []
	for a in cfg().get("achievements", []):
		var id = str(a.id)
		if m.feats.has(id):
			continue
		if stat(str(a.stat)) >= float(a.need):
			m.feats.append(id)
			grant(a.reward)
			fresh.append(id)
	return fresh

static func feat(id: String) -> Dictionary:
	for a in cfg().get("achievements", []):
		if str(a.id) == id:
			return a
	return {}

# ---------------------------------------------------------------- days played

## Counts each new calendar day the game is played. Missing days never resets anything.
## Returns the rewards newly earned (by day count).
static func note_day(day: String) -> Array:
	var m = data()
	var got: Array = []
	if day == "" or m.last_day == day:
		return got
	m.last_day = day
	m.days = int(m.days) + 1
	for d in cfg().get("days", []):
		if int(d.day) <= int(m.days) and grant(d.reward):
			got.append(d)
	return got

static func next_day_reward() -> Dictionary:
	var m = data()
	for d in cfg().get("days", []):
		if int(d.day) > int(m.days):
			return d
	return {}

# ---------------------------------------------------------------- daily quests

static func _quest_def(id: String) -> Dictionary:
	for q in cfg().get("quests", []):
		if str(q.id) == id:
			return q
	return {}

static func quest_def(id: String) -> Dictionary:
	return _quest_def(id)

static func _quest_open(q: Dictionary) -> bool:
	var need = str(q.get("needs", ""))
	if need == "":
		return true
	if need == "hero":
		return SaveManager.data.get("heroes", ["knight"]).size() > 1
	return Modes.unlocked(need)

## Today's three quests, picked from the date among the ones this save can do. The pick is
## kept for the day; a new day brings three new ones (unfinished ones simply go).
static func quests_today(day: String) -> Array:
	var m = data()
	if str(m.quests.get("day", "")) == day and m.quests.list.size() == int(cfg().get("quests_per_day", 3)):
		return m.quests.list
	var pool: Array = []
	for q in cfg().get("quests", []):
		if _quest_open(q):
			pool.append(q)
	var r = RandomNumberGenerator.new()
	r.seed = ("quests:" + day).hash()
	var picked: Array = []
	var stats_used := {}
	while picked.size() < int(cfg().get("quests_per_day", 3)) and not pool.is_empty():
		var q: Dictionary = pool.pop_at(r.randi() % pool.size())
		if stats_used.has(str(q.stat)):
			continue
		stats_used[str(q.stat)] = true
		picked.append({"id": str(q.id), "prog": 0, "done": false})
	m.quests = {"day": day, "list": picked}
	return picked

# ---------------------------------------------------------------- after a run

## Called once per finished run with the run's numbers. Returns
## {"quests": [def...], "quest_ash": n, "feats": [id...], "days": [...]}.
static func after_run(run: Dictionary, day: String) -> Dictionary:
	var m = data()
	var out = {"quests": [], "quest_ash": 0, "feats": [], "days": note_day(day)}
	m.stats.kills = int(m.stats.kills) + int(run.get("kills", 0))
	m.stats.coins = int(m.stats.coins) + int(run.get("coins", 0))
	m.stats.ash_earned = int(m.stats.ash_earned) + int(run.get("ash", 0))
	m.stats.flawless = int(m.stats.flawless) + int(run.get("flawless", 0))
	m.stats.daily_clears = int(m.stats.daily_clears) + int(run.get("daily_wins", 0))
	for e in quests_today(day):
		if bool(e.done):
			continue
		var q = _quest_def(str(e.id))
		e.prog = int(e.prog) + int(run.get(str(q.get("stat", "")), 0))
		if int(e.prog) >= int(q.get("need", 1)):
			e.prog = int(q.need)
			e.done = true
			out.quests.append(q)
			out.quest_ash += int(q.get("ash", 0))
			m.stats.quests_done = int(m.stats.quests_done) + 1
	if out.quest_ash > 0:
		SaveManager.data.ash = int(SaveManager.data.ash) + int(out.quest_ash)
		m.stats.ash_earned = int(m.stats.ash_earned) + int(out.quest_ash)
	var h: Array = m.history
	h.append({"d": day, "m": str(run.get("mode", "campaign")), "s": int(run.get("stage", 0)), "w": bool(run.get("win", false)),
		"t": snappedf(float(run.get("time", 0.0)), 0.1), "k": int(run.get("kills", 0)), "sc": int(run.get("score", 0)),
		"a": int(run.get("ash", 0)), "wp": str(run.get("weapon", "")), "h": str(run.get("hero", "")), "b": int(run.get("bosses", 0))})
	while h.size() > int(cfg().get("history_keep", 20)):
		h.pop_front()
	out.feats = check_feats()
	return out

# ---------------------------------------------------------------- ash shrine

static func shrine_rank(id: String) -> int:
	return int(data().shrine.get(id, 0))

static func shrine_cost(rank: int) -> int:
	var c = float(cfg().get("shrine_base", 220)) * pow(float(cfg().get("shrine_growth", 1.3)), float(rank))
	return int(round(c / 10.0)) * 10

static func shrine_track(id: String) -> Dictionary:
	for t in cfg().get("shrine", []):
		if str(t.id) == id:
			return t
	return {}

static func try_shrine(id: String) -> bool:
	var tr = shrine_track(id)
	if tr.is_empty():
		return false
	var r = shrine_rank(id)
	if r >= int(cfg().get("shrine_ranks", 10)):
		return false
	var cost = shrine_cost(r)
	if int(SaveManager.data.ash) < cost:
		return false
	SaveManager.data.ash = int(SaveManager.data.ash) - cost
	data().shrine[id] = r + 1
	check_feats()
	SaveManager.save_now()
	return true

## Shrine bonuses: utility only, never damage, never health.
static func apply_shrine(st: Dictionary) -> void:
	for tr in cfg().get("shrine", []):
		var r = shrine_rank(str(tr.id))
		if r <= 0 or str(tr.stat) == "ash_mult":
			continue
		var k = str(tr.stat)
		st[k] = float(st.get(k, 1.0 if k == "coin_find" else 0.0)) + float(tr.per) * float(r)

static func ash_mult() -> float:
	var tr = shrine_track("tithe")
	return 1.0 + float(tr.get("per", 0.0)) * float(shrine_rank("tithe"))
