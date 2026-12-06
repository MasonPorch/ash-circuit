extends Node

const Rules = preload("res://scripts/gear_logic.gd")
const Modes = preload("res://scripts/modes.gd")
const Meta = preload("res://scripts/meta.gd")

enum Phase { TITLE, PLAY, DRAFT, REPLACE, DEAD, VICTORY, TREE, SETTINGS, WEAPONS, SHOP, STAGES, GEAR, HEROES, MODES, JOURNAL, SHRINE, ACCOUNT }

const VERSION = "1.8.0"
const SLOT_CAP = 6
const DMG_CAP = 1.7

var phase: int = Phase.TITLE
var soak = false
var suspended = false

var time_alive = 0.0
var score = 0
var wave = 1
var hp = 5
var max_hp = 5
var weapon_id = "orbit"
var slots: Array = []
var ranks: Dictionary = {}
var pending = ""
var choices: Array = []
var cause = ""
var resolved = false
var was_best = false
var ash_gained = 0
var newly_unlocked: Array = []
## Heroes unlocked by the last run (shown on the end screen).
var newly_heroes: Array = []
## Modes. "campaign" plays ContentDB.stage(stage_id); any other mode plays mode_stage,
## a synthetic stage built from a campaign template (stage_id is that template).
var mode := "campaign"
var mode_stage: Dictionary = {}
var mode_args: Dictionary = {}
var bosses_felled := 0
var next_boss_at := -1.0
var mode_draft_due := false
var mode_best_note := ""
var mode_prize := 0
## What the last run finished (quests, feats, day rewards) for the end screen.
var meta_result: Dictionary = {}
var run_hurts := 0
var run_marks0 := 0
var mastery_gain = 0
var synergies: Array = []
## The run's weapon evolved (max weapon level + its catalyst passive).
var evolved := false
var stats: Dictionary = {}
var iframes = 0.0
var hurt_flash = 0.0
const HURT_FLASH := 0.16
var boss_due = false
var boss_alive = false
var boss_announced = false
var boss_clock = 0.0
var boss_breath_used = false
var run_free_rerolls = 0
var used_bank_reroll = false
var triggered_drafts: Dictionary = {}
var input_lock = 0.0
var armed_mutator = ""
var run_mutator = ""
var rng = RandomNumberGenerator.new()
var arena_rect = Rect2(0, 0, 8640, 19200)
var regen_acc = 0.0
var clock = 0.0
var trauma = 0.0
var stage_id := 1
var run_coins := 0
var boss_kind := "boss"
var boss_down := false
var boss_bar := {}
var elite_bars: Array = []
var player_pos := Vector2(540, 960)
var hurt_ping := false
var hurt_amount := 0
var hitstop := 0.0
var banner := ""
var banner_t := 0.0
var banner_sub := ""
var pending_drop := ""
var pending_drop_text := ""
## The boss relic won on a first kill, shown after the stage drop.
var pending_relic := ""
var pending_relic_text := ""
var last_forge: Dictionary = {}
var forge_note := ""
var safe_insets := Vector4(40, 72, 40, 40)
## Dev/test: when x >= 0 this replaces the device safe area (notch / home bar).
var safe_override := Vector4(-1, -1, -1, -1)
var attack_t := 0.0
var kills := 0
var last_pick := ""
var coin_pulse := 0.0
var kill_stop_cd := 0.0
var draft_flash := 0.0
## Hazards and cold auras slow the knight (product, 1.0 = free); ice makes him slide.
var move_mult := 1.0
var on_ice := false
var run_seen: Array = []
const KILL_STOP_GAP := 0.14
const TRAUMA_EVENT_MAX := 0.5

func add_hitstop(amount: float) -> void:
	if soak:
		return
	hitstop = max(hitstop, amount)

## Kill hit-stop is throttled: a crowd melting gives a rhythm, not a stutter.
func add_kill_stop(amount: float) -> bool:
	if soak or kill_stop_cd > 0.0:
		return false
	hitstop = max(hitstop, amount)
	kill_stop_cd = KILL_STOP_GAP
	return true

## Shake is trauma-based (offset = trauma^2 * max). One event can add at most
## TRAUMA_EVENT_MAX, and the total caps below 1 so a fight never turns into a blur.
func add_trauma(amount: float) -> void:
	if not bool(SaveManager.setting("shake", true)):
		return
	trauma = min(0.85, trauma + clampf(amount, 0.0, TRAUMA_EVENT_MAX))

signal phase_changed
signal run_started
signal returned_title
signal stats_changed

func _ready() -> void:
	rng.randomize()
	weapon_id = str(SaveManager.data.get("selected_weapon", "orbit"))
	sync_heroes()
	recompute_stats()
	arena_rect = preload("res://scripts/spawn_math.gd").play_rect()
	phase = Phase.TITLE

func selected_weapon() -> String:
	var w = str(SaveManager.data.get("selected_weapon", "orbit"))
	if not SaveManager.data.unlocked_weapons.has(w):
		w = "orbit"
	return w

func cur_stage() -> Dictionary:
	if mode != "campaign" and not mode_stage.is_empty():
		return mode_stage
	return ContentDB.stage(stage_id)

func start_run() -> void:
	weapon_id = selected_weapon()
	if mode != "campaign" and not mode_stage.is_empty():
		stage_id = int(mode_stage.get("template", 1))
	else:
		mode = "campaign"
		mode_stage = {}
		stage_id = int(SaveManager.data.get("selected_stage", 1))
		if stage_id < 1 or not Rules.stage_unlocked(stage_id):
			stage_id = 1
	run_mutator = armed_mutator
	bosses_felled = 0
	next_boss_at = float(mode_stage.get("first_boss_at", mode_stage.get("boss_every", -1.0))) if mode != "campaign" else -1.0
	mode_draft_due = false
	mode_best_note = ""
	mode_prize = 0
	meta_result = {}
	run_hurts = 0
	run_marks0 = _marked_kills()
	if mode == "daily":
		var dp: Dictionary = mode_stage.get("daily", {})
		run_mutator = str(dp.get("mutator", ""))
		if SaveManager.data.unlocked_weapons.has(str(dp.get("weapon", ""))):
			weapon_id = str(dp.weapon)
	elif mode != "campaign":
		run_mutator = ""
	time_alive = 0.0
	suspended = false
	run_coins = 0
	boss_kind = "boss"
	boss_down = false
	boss_bar = {}
	elite_bars = []
	pending_drop = ""
	pending_drop_text = ""
	pending_relic = ""
	pending_relic_text = ""
	hitstop = 0.0
	kills = 0
	coin_pulse = 0.0
	kill_stop_cd = 0.0
	draft_flash = 0.0
	trauma = 0.0
	move_mult = 1.0
	on_ice = false
	run_seen = []
	var stage_name = str(cur_stage().get("name", "Ash Circuit"))
	banner = stage_name
	banner_t = 1.5
	banner_sub = ""
	var bio: Dictionary = ContentDB.biome_for_stage(stage_id)
	if not bio.is_empty():
		banner_sub = str(bio.get("name", ""))
		if stage_id >= int(bio.get("hazard_from", 1)) and str(bio.get("hazard_name", "")) != "":
			banner_sub += "  -  " + str(bio.hazard_name)
		banner_t = 2.0
	score = 0
	wave = 1
	slots = []
	ranks = {}
	evolved = false
	active_sets = []
	pending = ""
	choices = []
	cause = ""
	resolved = false
	was_best = false
	ash_gained = 0
	newly_unlocked = []
	mastery_gain = 0
	boss_due = false
	boss_alive = false
	boss_announced = false
	boss_clock = 0.0
	boss_breath_used = false
	used_bank_reroll = false
	run_free_rerolls = 1 if SaveManager.is_supporter() else 0
	triggered_drafts = {}
	input_lock = 0.35
	regen_acc = 0.0
	iframes = 0.55
	hurt_flash = 0.0
	# The run is live before stats are built, so the run's rule (daily or armed
	# mutator) and the run weapon's mastery apply from the first frame, not the first draft.
	phase = Phase.PLAY
	recompute_stats()
	hp = max_hp
	run_started.emit()
	phase_changed.emit()
	AudioDirector.play("ui", 0.0, 1.0)

## Pause: only a live fight pauses. The world, clocks and boss timers stand still.
func pause() -> bool:
	if phase != Phase.PLAY or suspended or resolved:
		return false
	suspended = true
	SaveManager.save_now()
	AudioDirector.apply_volumes()
	phase_changed.emit()
	return true

func resume() -> void:
	if not suspended:
		return
	suspended = false
	# A short grace so the finger lifting off RESUME is not read as a dash or a hit.
	input_lock = maxf(input_lock, 0.25)
	iframes = maxf(iframes, 0.35)
	AudioDirector.apply_volumes()
	phase_changed.emit()

func give_up() -> void:
	if not suspended:
		return
	suspended = false
	die("You left the run.")

func to_title() -> void:
	suspended = false
	phase = Phase.TITLE
	AudioDirector.apply_volumes()
	mode = "campaign"
	mode_stage = {}
	if not soak:
		# Feats an older save already earned, and today's visit, count here.
		Meta.note_day(today_key())
		Meta.check_feats()
	boss_alive = false
	boss_due = false
	returned_title.emit()
	phase_changed.emit()

func open_tree() -> void:
	if phase != Phase.TITLE and phase != Phase.TREE:
		return
	phase = Phase.TREE
	phase_changed.emit()

func open_settings() -> void:
	if phase != Phase.TITLE and phase != Phase.SETTINGS and phase != Phase.ACCOUNT:
		return
	phase = Phase.SETTINGS
	phase_changed.emit()

func open_account() -> void:
	if phase != Phase.TITLE and phase != Phase.SETTINGS and phase != Phase.ACCOUNT:
		return
	phase = Phase.ACCOUNT
	phase_changed.emit()

func open_weapons() -> void:
	if phase != Phase.TITLE and phase != Phase.WEAPONS:
		return
	phase = Phase.WEAPONS
	phase_changed.emit()

func open_shop() -> void:
	if phase != Phase.TITLE and phase != Phase.SHOP:
		return
	phase = Phase.SHOP
	phase_changed.emit()

func open_stages() -> void:
	if phase != Phase.TITLE and phase != Phase.STAGES:
		return
	phase = Phase.STAGES
	phase_changed.emit()

func open_heroes() -> void:
	if phase != Phase.TITLE and phase != Phase.HEROES:
		return
	phase = Phase.HEROES
	phase_changed.emit()

func open_gear() -> void:
	if phase != Phase.TITLE and phase != Phase.GEAR:
		return
	phase = Phase.GEAR
	phase_changed.emit()

func begin_stage(n: int) -> void:
	if not Rules.stage_unlocked(n):
		return
	if phase != Phase.TITLE and phase != Phase.STAGES and phase != Phase.DEAD and phase != Phase.VICTORY:
		return
	SaveManager.data.selected_stage = n
	SaveManager.save_now()
	if phase != Phase.TITLE:
		phase = Phase.TITLE
	mode = "campaign"
	mode_stage = {}
	start_run()

## Starts a mode run. args: endless {"biome": i}, trial {"tier": i}.
func start_mode(id: String, args: Dictionary = {}) -> bool:
	if phase != Phase.TITLE and phase != Phase.MODES and phase != Phase.DEAD and phase != Phase.VICTORY:
		return false
	if not Modes.unlocked(id):
		return false
	var st: Dictionary = {}
	match id:
		"endless":
			st = Modes.endless(int(args.get("biome", 0)))
		"daily":
			st = Modes.daily(today_key())
		"bossrush":
			st = Modes.bossrush()
		"trial":
			var tier = int(args.get("tier", 0))
			if not Modes.trial_tier_open(tier):
				return false
			st = Modes.trial(Modes.week_key(), tier)
		_:
			return false
	mode = id
	mode_stage = st
	mode_args = args.duplicate()
	phase = Phase.TITLE
	start_run()
	return true

func restart_mode() -> bool:
	if mode == "campaign":
		start_run()
		return true
	var id = mode
	return start_mode(id, mode_args)

func open_journal() -> void:
	if phase != Phase.TITLE and phase != Phase.JOURNAL:
		return
	phase = Phase.JOURNAL
	phase_changed.emit()

func open_shrine() -> void:
	if phase != Phase.TITLE and phase != Phase.SHRINE:
		return
	phase = Phase.SHRINE
	phase_changed.emit()

func try_shrine(id: String) -> bool:
	var ok = Meta.try_shrine(id)
	if ok:
		recompute_stats()
		AudioDirector.play("draft", 0.0, 1.05)
	return ok

func open_modes() -> void:
	if phase != Phase.TITLE and phase != Phase.MODES:
		return
	phase = Phase.MODES
	phase_changed.emit()

func back_to_title() -> void:
	if phase == Phase.PLAY or phase == Phase.DRAFT or phase == Phase.REPLACE or phase == Phase.DEAD or phase == Phase.VICTORY:
		return
	to_title()

func advance_time(dt: float) -> void:
	if phase != Phase.PLAY:
		return
	time_alive += dt
	input_lock = max(0.0, input_lock - dt)
	iframes = max(0.0, iframes - dt)
	hurt_flash = max(0.0, hurt_flash - dt)
	wave = wave_for_time(time_alive)
	var regen = float(stats.get("regen_per", 0.0))
	if regen > 0.0 and hp > 0 and hp < max_hp:
		regen_acc += dt
		if regen_acc >= regen:
			regen_acc = 0.0
			hp = mini(max_hp, hp + 1)
	var stage: Dictionary = cur_stage()
	var marks: Array = []
	var custom = stage.get("drafts", [])
	if typeof(custom) == TYPE_ARRAY and custom.size() > 0:
		marks = custom
	else:
		marks = ContentDB.enemies.get("draft_times", [30, 60, 90, 120])
	var first = float(marks[0]) if marks.size() > 0 else 30.0
	if bool(stats.get("opener", false)):
		first = min(first, 24.0)
	for i in marks.size():
		var mark = float(marks[i])
		if i == 0:
			mark = first
		if time_alive >= mark and not triggered_drafts.has(i):
			triggered_drafts[i] = true
			open_draft()
			return
	if mode_draft_due and not boss_alive:
		mode_draft_due = false
		open_draft()
		return
	var queue: Array = stage.get("boss_queue", [])
	var boss_id = str(stage.get("boss", ""))
	if mode != "campaign" and not queue.is_empty():
		# Modes with a boss queue: the next boss comes at next_boss_at.
		if not boss_alive and not boss_due and next_boss_at >= 0.0 and time_alive >= next_boss_at:
			boss_due = true
			boss_announced = true
			boss_kind = str(queue[bosses_felled % queue.size()])
			next_boss_at = -1.0
			banner = str(ContentDB.kind(boss_kind).get("name", "Boss")).to_upper()
			banner_sub = "Boss %d" % (bosses_felled + 1) if mode != "bossrush" else "Boss %d of %d" % [bosses_felled + 1, queue.size()]
			banner_t = 1.6
	elif boss_id != "":
		var boss_at = float(stage.get("clear", 90.0))
		if time_alive >= boss_at and not boss_announced:
			boss_announced = true
			boss_due = true
			boss_kind = boss_id
	elif stage_id > 0 and time_alive >= float(stage.get("clear", 120.0)):
		win()
		return
	if boss_alive:
		boss_clock += dt
		# Multi-phase bosses carry their own time limit (default 48 s).
		var limit = boss_limit()
		if boss_clock >= limit:
			var who = "The " + str(ContentDB.kind(boss_kind).get("name", "Warden"))
			die("%s outlasted you." % who)
			return
		# Second Wind is one breath when the Warden arrives, not a heal every frame.
		if not boss_breath_used and int(stats.get("boss_heal", 0)) > 0:
			boss_breath_used = true
			hp = mini(max_hp, hp + int(stats.boss_heal))

func _active_waves() -> Array:
	var in_run = phase == Phase.PLAY or phase == Phase.DRAFT or phase == Phase.REPLACE or phase == Phase.DEAD or phase == Phase.VICTORY
	if in_run:
		var stage: Dictionary = cur_stage()
		var custom = stage.get("waves", [])
		if typeof(custom) == TYPE_ARRAY and custom.size() > 0:
			return custom
	return ContentDB.enemies.get("waves", [])

func wave_for_time(t: float) -> int:
	var w = 1
	var waves: Array = _active_waves()
	for i in waves.size():
		if t < float(waves[i].get("until", 9999)):
			return i + 1
		w = i + 1
	return w

func current_wave_def() -> Dictionary:
	var waves: Array = _active_waves()
	if waves.is_empty():
		return {}
	var idx = clampi(wave - 1, 0, waves.size() - 1)
	return waves[idx]

func spawn_cap() -> int:
	var stage: Dictionary = cur_stage()
	var cap = int(stage.get("cap", 0))
	if cap <= 0:
		cap = int(ContentDB.enemies.get("cap", 16))
	return cap

## Multi-phase bosses carry their own time limit (default 48 s).
func boss_limit() -> float:
	return clampf(float(ContentDB.kind(boss_kind).get("time", 48.0)), 30.0, 120.0)

func time_left() -> float:
	# Endless and Boss Rush count up (time survived); the boss clock still counts down.
	if (mode == "endless" or mode == "bossrush") and not boss_alive:
		return time_alive
	if boss_alive:
		return max(0.0, boss_limit() - boss_clock)
	var stage: Dictionary = cur_stage()
	return max(0.0, float(stage.get("clear", 120.0)) - time_alive)

func hud_numbers() -> Dictionary:
	return {
		"hp": float(hp),
		"max_hp": float(max_hp),
		"time_left": float(time_left()),
		"coins": float(run_coins),
		"stage": float(stage_id),
	}

func open_draft() -> void:
	if phase != Phase.PLAY:
		return
	choices = roll_choices()
	if choices.size() < 3:
		return
	phase = Phase.DRAFT
	input_lock = 0.35
	draft_flash = 0.22
	AudioDirector.play("draft", 0.0, 1.0)
	AudioDirector.apply_volumes()
	phase_changed.emit()

func roll_choices() -> Array:
	var pool: Array = []
	for id in ContentDB.upgrade_order:
		if not offerable(id):
			continue
		var up: Dictionary = ContentDB.upgrade(id)
		var weight = 1.0
		var tags: Array = up.get("tags", [])
		if Rules.arm_target(id) != "":
			weight = 0.45
		elif tags.has(weapon_id):
			weight = 2.35
			if has_node_id("veteran_eye"):
				weight += 0.9
		else:
			# Passives of an element you already hold come up a little more often,
			# so sets are reachable without being forced.
			var el = str(up.get("element", ""))
			if el != "" and int(element_counts().get(el, 0)) > 0 and not slots.has(id):
				weight += 0.6
		pool.append({"id": id, "w": weight})
	var picked: Array = []
	var guard = 0
	while picked.size() < 3 and pool.size() > 0 and guard < 40:
		guard += 1
		var total = 0.0
		for item in pool:
			total += float(item.w)
		var x = rng.randf() * total
		var acc = 0.0
		var idx = 0
		for i in pool.size():
			acc += float(pool[i].w)
			if x <= acc:
				idx = i
				break
		picked.append(pool[idx].id)
		pool.remove_at(idx)
	return picked

func offerable(id: String) -> bool:
	var up: Dictionary = ContentDB.upgrade(id)
	if up.is_empty():
		return false
	var arm = Rules.arm_target(id)
	if arm != "":
		if int(ranks.get(id, 0)) >= 1 or weapon_id == arm:
			return false
		return weapon_unlocked(arm, int(SaveManager.data.best_wave), int(SaveManager.data.boss_kills)) or SaveManager.data.unlocked_weapons.has(arm)
	var tags: Array = up.get("tags", [])
	if not tags.has("any") and not tags.has(weapon_id):
		return false
	var max_rank = int(up.get("max_rank", 1))
	if int(ranks.get(id, 0)) >= max_rank:
		return false
	if id == "glass_tempo" and int(stats.get("max_hp", 5)) <= 2 and not ranks.has(id):
		return false
	return true

func fits(id: String) -> bool:
	if Rules.arm_target(id) != "":
		return true
	var up: Dictionary = ContentDB.upgrade(id)
	var max_rank = int(up.get("max_rank", 1))
	if int(ranks.get(id, 0)) > 0 and int(ranks.get(id, 0)) < max_rank:
		return true
	if int(ranks.get(id, 0)) == 0 and slots.size() < SLOT_CAP:
		return true
	return false

func choose(index: int) -> void:
	if phase != Phase.DRAFT:
		return
	if index < 0 or index >= choices.size():
		return
	var id = str(choices[index])
	last_pick = id
	if fits(id):
		commit_upgrade(id)
		_resume_play()
	else:
		pending = id
		phase = Phase.REPLACE
		phase_changed.emit()

func commit_upgrade(id: String) -> void:
	var arm = Rules.arm_target(id)
	if arm != "":
		weapon_id = arm
		ranks[id] = 1
		if not SaveManager.data.unlocked_weapons.has(arm):
			SaveManager.data.unlocked_weapons.append(arm)
			SaveManager.save_now()
		recompute_stats()
		hp = mini(hp, max_hp)
		banner = str(ContentDB.weapon(arm).get("name", arm))
		banner_sub = ""
		banner_t = 1.1
		return
	var up: Dictionary = ContentDB.upgrade(id)
	var max_rank = int(up.get("max_rank", 1))
	if int(ranks.get(id, 0)) > 0:
		ranks[id] = mini(max_rank, int(ranks[id]) + 1)
	elif slots.size() < SLOT_CAP:
		slots.append(id)
		ranks[id] = 1
	else:
		push_error("commit without room")
		return
	if slots.size() > SLOT_CAP:
		push_error("slot cap broken")
		while slots.size() > SLOT_CAP:
			var dropped: String = slots.pop_back()
			ranks.erase(dropped)
	recompute_stats()
	hp = mini(hp, max_hp)

func confirm_replace(index: int) -> void:
	if phase != Phase.REPLACE:
		return
	if pending == "" or index < 0 or index >= slots.size():
		return
	var old = str(slots[index])
	ranks.erase(old)
	slots[index] = pending
	ranks[pending] = 1
	pending = ""
	recompute_stats()
	hp = mini(hp, max_hp)
	_resume_play()

func discard_pending() -> void:
	if phase != Phase.REPLACE:
		return
	pending = ""
	_resume_play()

func _resume_play() -> void:
	choices = []
	phase = Phase.PLAY
	input_lock = 0.18
	AudioDirector.apply_volumes()
	phase_changed.emit()

func rerolls_left() -> int:
	var n = run_free_rerolls
	if not used_bank_reroll and int(SaveManager.data.get("reroll_bank", 0)) > 0:
		n += 1
	return n

func try_reroll_draft() -> bool:
	if phase != Phase.DRAFT:
		return false
	var nxt = roll_choices()
	if nxt.size() < 3:
		return false
	if run_free_rerolls > 0:
		run_free_rerolls -= 1
	elif not used_bank_reroll and int(SaveManager.data.get("reroll_bank", 0)) > 0:
		used_bank_reroll = true
		SaveManager.data.reroll_bank = int(SaveManager.data.reroll_bank) - 1
		SaveManager.save_now()
	else:
		return false
	choices = nxt
	phase_changed.emit()
	return true

func try_rewarded_reroll() -> bool:
	# Ads are not granted from this call. A token only exists after a real rewarded callback.
	return false

func try_purchase(sku: String) -> bool:
	# No store. Never pretend a purchase succeeded.
	if sku == "":
		return false
	return false

func try_hurt(amount: int, why: String) -> bool:
	if phase != Phase.PLAY:
		return false
	if hp <= 0:
		return false
	if iframes > 0.0:
		return false
	var before = hp
	hp -= max(1, amount)
	run_hurts += 1
	hurt_flash = HURT_FLASH
	hurt_ping = true
	hurt_amount = max(1, amount)
	cause = why
	AudioDirector.play("hurt", 0.08, rng.randf_range(0.92, 1.05))
	if hp > 0 and max_hp > 0 and float(hp) / float(max_hp) <= 0.34 and float(before) / float(max_hp) > 0.34:
		AudioDirector.play("low", 0.25, 1.0)
	if amount >= 2:
		add_hitstop(0.09)
	else:
		add_hitstop(0.04)
	if bool(SaveManager.setting("vibration", true)) and OS.has_feature("mobile"):
		Input.vibrate_handheld(28)
	if hp <= 0:
		hp = 0
		die(why)
	else:
		iframes = max(iframes, float(stats.get("hurt_iframes", 0.34)))
	return true

## Called by the wave director when a boss falls. Campaign stages end; queued modes go on.
func on_boss_killed() -> void:
	boss_down = true
	bosses_felled += 1
	var queue: Array = cur_stage().get("boss_queue", []) if mode != "campaign" else []
	if queue.is_empty():
		win()
		return
	boss_alive = false
	boss_due = false
	boss_clock = 0.0
	boss_breath_used = false
	boss_bar = {}
	if mode == "endless":
		next_boss_at = time_alive + float(cur_stage().get("boss_every", 150.0))
		mode_draft_due = true
		return
	if bosses_felled >= queue.size():
		win()
		return
	next_boss_at = time_alive + float(cur_stage().get("boss_gap", 4.0))
	mode_draft_due = true
	hp = mini(max_hp, hp + 1)

## Foe toughness for the mode at time t (Endless ramps; others are the template's own).
func mode_hp_scale() -> float:
	if mode == "endless":
		return Modes.endless_hp_scale(time_alive)
	if mode == "campaign" and ascension_tier() > 0:
		return 1.0 + 0.12 * float(ascension_tier())
	return 1.0

func mode_boss_hp_mult(kind: String) -> float:
	if mode == "campaign":
		return float(cur_stage().get("boss_hp_mult", 1.0)) * (1.0 + 0.08 * float(ascension_tier()))
	var home = ContentDB.boss_stage(kind)
	var m = float(ContentDB.stage(home).get("boss_hp_mult", 1.0)) if home > 0 else 1.0
	return m * mode_hp_scale()

func die(why: String) -> void:
	if resolved:
		return
	resolved = true
	hp = 0
	cause = why
	phase = Phase.DEAD
	_grant(false)
	AudioDirector.play("die", 0.0, 1.0)
	AudioDirector.apply_volumes()
	phase_changed.emit()

func win() -> void:
	if resolved:
		return
	resolved = true
	boss_alive = false
	var stage: Dictionary = cur_stage()
	if mode == "bossrush":
		cause = "Every boss fell in %s." % _mmss(time_alive)
	elif boss_down:
		cause = "The %s fell." % str(ContentDB.kind(boss_kind).get("name", "Warden"))
	else:
		cause = "%s held." % str(stage.get("name", "The circuit"))
	phase = Phase.VICTORY
	banner = "CLEAR"
	banner_sub = ""
	banner_t = 1.2
	_grant(true)
	AudioDirector.play("win", 0.0, 1.0)
	AudioDirector.apply_volumes()
	phase_changed.emit()

## Resolve: a stage that has beaten you 3 times in a row starts you with one
## extra heart, 5 times with two. Free, shown on the stage list and the defeat
## screen, and gone once the stage is cleared. It keeps a bad streak from becoming a wall.
const RESOLVE_STEPS := [3, 5]

static func resolve_for(falls: int) -> int:
	var n = 0
	for step in RESOLVE_STEPS:
		if falls >= int(step):
			n += 1
	return n

func stage_falls(id: int) -> int:
	var f = SaveManager.data.get("stage_falls", {})
	if typeof(f) != TYPE_DICTIONARY:
		return 0
	return int(f.get(str(id), 0))

func resolve_hearts() -> int:
	if stage_id <= 0 or soak or mode != "campaign":
		return 0
	return resolve_for(stage_falls(stage_id))

func _note_fall(victory: bool) -> void:
	if stage_id <= 0:
		return
	if typeof(SaveManager.data.get("stage_falls")) != TYPE_DICTIONARY:
		SaveManager.data.stage_falls = {}
	var f: Dictionary = SaveManager.data.stage_falls
	if victory:
		f.erase(str(stage_id))
	else:
		f[str(stage_id)] = mini(999, int(f.get(str(stage_id), 0)) + 1)

## Codex: first sight of a foe kind is remembered (and announced once).
func note_seen(kind: String) -> void:
	if soak:
		return
	var seen: Dictionary = SaveManager.data.get("codex_seen", {})
	if not seen.has(kind):
		seen[kind] = 1
		SaveManager.data.codex_seen = seen
		if phase == Phase.PLAY and not ContentDB.is_boss(kind) and kind != "basic":
			banner = "NEW: %s" % str(ContentDB.kind(kind).get("name", kind)).to_upper()
			banner_sub = str(ContentDB.kind(kind).get("blurb", ""))
			banner_t = 2.2
	if not run_seen.has(kind):
		run_seen.append(kind)

func note_kill(kind: String) -> void:
	if soak:
		return
	var k: Dictionary = SaveManager.data.get("codex_kills", {})
	k[kind] = int(k.get(kind, 0)) + 1
	SaveManager.data.codex_kills = k

func note_affix_kill(affix: String) -> void:
	if soak:
		return
	var k: Dictionary = SaveManager.data.get("affix_kills", {})
	k[affix] = int(k.get(affix, 0)) + 1
	SaveManager.data.affix_kills = k

func _grant(victory: bool) -> void:
	var stage: Dictionary = cur_stage()
	ash_gained = compute_ash(victory) + max(0, int(run_coins))
	if victory:
		ash_gained += max(0, int(stage.get("reward", 0)))
	# Ash Shrine + Cinder Ascension + Soul Forging add to every run.
	var asc_mult = (1.0 + 0.2 * float(ascension_tier())) if mode == "campaign" else 1.0
	var sf_mult = 1.0 + 0.01 * float(soul_forging_level())
	ash_gained = int(round(float(ash_gained) * Meta.ash_mult() * asc_mult * sf_mult))
	mastery_gain = wave + (3 if victory else 0)
	var prev_best = int(SaveManager.data.best_score)
	was_best = score > prev_best
	newly_unlocked = []
	newly_heroes = []
	if soak:
		return
	if mode != "campaign":
		was_best = false
		mastery_gain = mini(mastery_gain, 12)
		_grant_mode(victory)
		return
	_note_fall(victory)
	SaveManager.data.ash = int(SaveManager.data.ash) + ash_gained
	SaveManager.data.runs = int(SaveManager.data.runs) + 1
	SaveManager.data.best_score = max(prev_best, score)
	SaveManager.data.best_wave = max(int(SaveManager.data.best_wave), wave)
	if victory and stage_id > 0:
		SaveManager.data.best_wave = max(int(SaveManager.data.best_wave), stage_id)
		var first_clear = not Rules.is_cleared(stage_id)
		Rules.note_clear(stage_id, time_alive)
		if first_clear:
			var pid = Rules.piece_for_stage(stage_id, rng)
			if pid != "":
				var piece: Dictionary = ContentDB.gear_item(pid)
				var subs: Array = Rules.roll_subs(str(piece.get("stat", "")), int(piece.get("tier", 1)), rng)
				var result: Dictionary = Rules.grant_piece(pid, subs)
				pending_drop = str(result.get("id", pid))
				pending_drop_text = str(result.get("text", ""))
				ash_gained += int(result.get("coins", 0))
		if boss_down:
			SaveManager.data.boss_kills = int(SaveManager.data.boss_kills) + 1
			_award_relic()
		_check_ascension_unlock()
	var xp: Dictionary = SaveManager.data.mastery_xp
	xp[weapon_id] = int(xp.get(weapon_id, 0)) + mastery_gain
	SaveManager.data.mastery_xp = xp
	var bw = int(SaveManager.data.best_wave)
	var bk = int(SaveManager.data.boss_kills)
	for id in ContentDB.weapon_order:
		if weapon_unlocked(id, bw, bk) and not SaveManager.data.unlocked_weapons.has(id):
			SaveManager.data.unlocked_weapons.append(id)
			newly_unlocked.append(id)
	newly_heroes = sync_heroes()
	_after_meta(victory)
	SaveManager.save_now()

## Elite and marked (affixed) foes slain so far, for the daily quest.
func _marked_kills() -> int:
	var n = int(SaveManager.data.get("codex_kills", {}).get("elite", 0))
	for k in SaveManager.data.get("affix_kills", {}):
		n += int(SaveManager.data.affix_kills[k])
	return n

## Quests, feats, days, lifetime counters and run history after every run.
func _after_meta(victory: bool) -> void:
	var campaign = mode == "campaign"
	var run = {
		"mode": mode, "win": victory, "kills": kills, "coins": int(run_coins), "score": score,
		"time": time_alive, "stage": stage_id, "ash": ash_gained, "weapon": weapon_id, "hero": hero_id(),
		"bosses": (1 if victory and boss_down else 0) if campaign else bosses_felled,
		"stage_wins": 1 if campaign and victory else 0,
		"flawless": 1 if campaign and victory and run_hurts == 0 else 0,
		"elites": maxi(0, _marked_kills() - run_marks0),
		"evolved": 1 if evolved else 0,
		"hero_runs": 1 if hero_id() != "knight" else 0,
		"daily_runs": 1 if mode == "daily" else 0,
		"daily_wins": 1 if mode == "daily" and victory and mode_prize > 0 else 0,
		"endless_t": int(time_alive) if mode == "endless" else 0,
		"rush_bosses": bosses_felled if mode == "bossrush" else 0,
		"trial_wins": 1 if mode == "trial" and victory and mode_prize > 0 else 0,
		"runs": 1,
	}
	meta_result = Meta.after_run(run, today_key())

## Mode rewards and local bests. No stage clears, gear drops, relics or falls here.
func _grant_mode(victory: bool) -> void:
	var st: Dictionary = cur_stage()
	if mode == "trial":
		ash_gained = int(round(float(ash_gained) * float(st.get("trial", {}).get("ash_mult", 1.0))))
	var bests: Dictionary = SaveManager.data.get("mode_best", {})
	if typeof(bests) != TYPE_DICTIONARY:
		bests = {}
	var note = ""
	match mode:
		"endless":
			var e: Dictionary = bests.get("endless", {})
			var key = str(st.get("template", 8))
			var prev = float(e.get(key, 0.0))
			if time_alive >= 1.0 and time_alive > prev:
				e[key] = snappedf(time_alive, 0.1)
				note = "NEW BEST  %s" % _mmss(time_alive)
			bests.endless = e
			bests.endless_bosses = maxi(int(bests.get("endless_bosses", 0)), bosses_felled)
		"bossrush":
			var b: Dictionary = bests.get("bossrush", {})
			var n = cur_stage().get("boss_queue", []).size()
			b.most = maxi(int(b.get("most", 0)), bosses_felled)
			if victory:
				var key = str(n)
				var prev = float(b.get(key, 0.0))
				# The full prize is paid once per roster size; repeat clears pay a quarter.
				mode_prize = (40 if prev <= 0.0 else 10) * n
				if prev <= 0.0 or time_alive < prev:
					b[key] = snappedf(time_alive, 0.1)
					note = "NEW BEST  %s for %d bosses" % [_mmss(time_alive), n]
				ash_gained += mode_prize
			bests.bossrush = b
		"daily":
			var day = str(st.get("daily", {}).get("day", today_key()))
			var d: Dictionary = bests.get("daily", {})
			var rec: Dictionary = d.get(day, {})
			if score > int(rec.get("best", 0)):
				rec.best = score
				note = "NEW BEST TODAY  %d" % score
			if victory and not bool(rec.get("cleared", false)):
				rec.cleared = true
				mode_prize = int(round(float(ash_gained) * 0.5))
				ash_gained += mode_prize
			d[day] = rec
			# Keep the last 14 days.
			var keys = d.keys()
			keys.sort()
			while keys.size() > 14:
				d.erase(keys.pop_front())
			bests.daily = d
		"trial":
			var wk = Modes.week_key()
			var tr: Dictionary = bests.get("trial", {})
			if str(tr.get("week", "")) != wk:
				tr = {"week": wk, "tiers": []}
			var tier = int(st.get("tier", 0))
			if victory and not tr.tiers.has(tier):
				tr.tiers.append(tier)
				var tiers: Array = ContentDB.modes.get("trial_tiers", [])
				mode_prize = int(tiers[tier].get("prize", 100)) if tier < tiers.size() else 100
				ash_gained += mode_prize
				note = "%s CLEARED" % str(tiers[tier].get("name", "TIER")).to_upper() if tier < tiers.size() else "CLEARED"
				bests.trial_clears = int(bests.get("trial_clears", 0)) + 1
			bests.trial = tr
	SaveManager.data.mode_best = bests
	mode_best_note = note
	SaveManager.data.ash = int(SaveManager.data.ash) + ash_gained
	SaveManager.data.runs = int(SaveManager.data.runs) + 1
	var xp: Dictionary = SaveManager.data.mastery_xp
	xp[weapon_id] = int(xp.get(weapon_id, 0)) + mastery_gain
	SaveManager.data.mastery_xp = xp
	_after_meta(victory)
	SaveManager.save_now()

func _mmss(t: float) -> String:
	var s = int(t)
	return "%d:%02d" % [s / 60, s % 60]

## Each new boss drops its relic the first time it falls. Later kills give the
## relic's salvage in ash instead (grant_piece handles the duplicate), so it is never lost.
func _award_relic() -> void:
	var rid = str(ContentDB.kind(boss_kind).get("relic", ""))
	if rid == "" or ContentDB.gear_item(rid).is_empty():
		return
	var owned = SaveManager.data.get("owned_gear", {})
	if typeof(owned) == TYPE_DICTIONARY and owned.has(rid):
		return
	var result: Dictionary = Rules.grant_piece(rid, [])
	pending_relic = str(result.get("id", rid))
	pending_relic_text = "Won from the %s. Relics only drop from bosses." % str(ContentDB.kind(boss_kind).get("name", "boss"))

func compute_ash(victory: bool) -> int:
	# A little less ash per run so the tree and forge last the campaign.
	var gain = int(round(float(score) / 26.0)) + wave * 2
	if victory:
		gain += 20
	var mut: Dictionary = ContentDB.mutator(run_mutator)
	if not mut.is_empty():
		gain = int(round(float(gain) * float(mut.get("ash_mult", 1.0))))
	return max(0, gain)

func weapon_unlocked(id: String, best_wave: int, boss_kills: int) -> bool:
	var w: Dictionary = ContentDB.weapon(id)
	match str(w.get("rule", "")):
		"start":
			return true
		"wave":
			return best_wave >= int(w.get("need", 99))
		"boss":
			return boss_kills >= int(w.get("need", 1))
		"stage":
			return Rules.is_cleared(int(w.get("need", 99)))
		_:
			return false

## Heroes. Unlocked by play only (a stage clear or boss kills), never by price.
func hero_unlocked(id: String) -> bool:
	var h: Dictionary = ContentDB.hero(id)
	match str(h.get("rule", "")):
		"start":
			return true
		"stage":
			return Rules.is_cleared(int(h.get("need", 99)))
		"boss":
			return int(SaveManager.data.get("boss_kills", 0)) >= int(h.get("need", 99))
		_:
			return false

## Adds every hero the save has earned; returns the ids that are new. A hero brings their
## signature weapon with them, so it is unlocked too.
func sync_heroes() -> Array:
	var fresh: Array = []
	var have = SaveManager.data.get("heroes", ["knight"])
	if typeof(have) != TYPE_ARRAY:
		have = ["knight"]
	for id in ContentDB.hero_order:
		if hero_unlocked(str(id)) and not have.has(id):
			have.append(id)
			fresh.append(id)
	SaveManager.data.heroes = have
	for id in have:
		var w = str(ContentDB.hero(str(id)).get("weapon", ""))
		if w != "" and ContentDB.weapons.has(w) and not SaveManager.data.unlocked_weapons.has(w):
			SaveManager.data.unlocked_weapons.append(w)
	return fresh

func hero_id() -> String:
	var h = str(SaveManager.data.get("hero", "knight"))
	if not ContentDB.heroes.has(h) or not SaveManager.data.get("heroes", []).has(h):
		return "knight"
	return h

func hero() -> Dictionary:
	return ContentDB.hero(hero_id())

## Picks a hero and equips their signature weapon (any unlocked weapon can still be chosen after).
func select_hero(id: String) -> bool:
	if not ContentDB.heroes.has(id) or not SaveManager.data.get("heroes", []).has(id):
		return false
	SaveManager.data.hero = id
	var w = str(ContentDB.hero(id).get("weapon", "orbit"))
	if SaveManager.data.unlocked_weapons.has(w):
		SaveManager.data.selected_weapon = w
		weapon_id = w
	SaveManager.save_now()
	recompute_stats()
	return true

func equip_weapon(id: String) -> bool:
	if not SaveManager.data.unlocked_weapons.has(id):
		return false
	SaveManager.data.selected_weapon = id
	weapon_id = id
	SaveManager.save_now()
	return true

func try_buy(id: String) -> bool:
	var n: Dictionary = ContentDB.node(id)
	if n.is_empty():
		return false
	if SaveManager.data.nodes.has(id):
		return false
	for req in n.get("requires", []):
		if not SaveManager.data.nodes.has(req):
			return false
	var cost = int(n.get("cost", 9999))
	if int(SaveManager.data.ash) < cost:
		return false
	SaveManager.data.ash = int(SaveManager.data.ash) - cost
	SaveManager.data.nodes.append(id)
	SaveManager.save_now()
	recompute_stats()
	return true

func has_node_id(id: String) -> bool:
	return SaveManager.data.nodes.has(id)

func has_upgrade(id: String) -> bool:
	return int(ranks.get(id, 0)) > 0

func mastery_rank(id: String) -> int:
	var xp = int(SaveManager.data.mastery_xp.get(id, 0))
	if xp >= 18:
		return 3
	if xp >= 10:
		return 2
	if xp >= 4:
		return 1
	return 0

func recompute_stats() -> void:
	var st = {
		"move_speed": 600.0,
		"dash_speed": 2200.0,
		"dash_time": 0.15,
		"dash_cd": 1.65,
		"dash_iframes": 0.2,
		"hurt_iframes": 0.42,
		"max_hp": 5.0,
		"dmg_mult": 1.0,
		"score_mult": 1.0,
		"attack_interval_mult": 1.0,
		"orbit_count": 1.0,
		"orbit_radius": 98.0,
		"orbit_speed": 4.2,
		"orbit_hit_radius": 38.0,
		"orbit_damage": 2.0,
		"orbit_hit_cd": 0.26,
		"hammer_radius": 146.0,
		"hammer_arc": 2.6,
		"hammer_interval": 0.72,
		"hammer_damage": 4.0,
		"hammer_stun": 0.14,
		"hammer_echo": 0.0,
		"chain_interval": 0.8,
		"chain_range": 360.0,
		"chain_jump_range": 180.0,
		"chain_jumps": 2.0,
		"chain_damage": 3.0,
		"chain_slow": 0.0,
		"lance_interval": 0.5,
		"lance_length": 160.0,
		"lance_width": 34.0,
		"lance_damage": 3.0,
		"lance_dash_damage": 5.0,
		"lance_dash_width": 38.0,
		"trail_time": 0.0,
		"trail_damage": 0.0,
		"thorn": 0.0,
		"crowd_bonus": 0.0,
		"regen_per": 0.0,
		"boss_heal": 0.0,
		"spawn_interval_mult": 1.0,
		"enemy_speed_mult": 1.0,
		"arena_extra_inset": 0.0,
		"ranged_weight": 1.0,
		"close_storm": 0.0,
		"reprise": 0.0,
		"storm_cell": 0.0,
		"opener": 0.0,
		"veteran_eye": 0.0,
		"pickup": 96.0,
		"coin_find": 1.0,
		"fan_interval": 0.5,
		"fan_range": 168.0,
		"fan_arc": 0.95,
		"fan_damage": 2.0,
		"pike_interval": 0.76,
		"pike_speed": 740.0,
		"pike_damage": 3.0,
		"pike_radius": 18.0,
		"field_radius": 148.0,
		"field_interval": 0.44,
		"field_damage": 1.0,
		"field_slow": 0.5,
		"field_hold": 1.0,
		"burst_interval": 0.92,
		"burst_radius": 178.0,
		"burst_damage": 3.0,
		"pike_count": 1.0,
		"field_pull": 0.0,
		"evolved": 0.0,
		"burn": 0.0,
		"burn_dmg": 1.0,
		"burn_pop": 0.0,
		"burn_spread": 0.0,
		"chill": 0.0,
		"shatter": 0.0,
		"static": 0.0,
		"static_fast": 0.0,
		"static_dmg": 2.0,
		"static_jumps": 1.0,
		"static_every": 0.0,
		"leech": 0.0,
		"leech_fast": 0.0,
		"leech_per": 0.0,
		"frenzy": 0.0,
		"execute": 0.0,
		"ambush": 0.0,
		"freeze_every": 0.0,
	}
	# Data-driven weapons keep their base numbers in weapons.json.
	for wid in ContentDB.weapon_order:
		var wbase = ContentDB.weapon(str(wid)).get("stats", {})
		if typeof(wbase) == TYPE_DICTIONARY:
			for k in wbase:
				st[str(k)] = float(wbase[k])
	_apply_mastery(st, weapon_id if phase == Phase.PLAY or phase == Phase.DRAFT or phase == Phase.REPLACE or phase == Phase.DEAD or phase == Phase.VICTORY else selected_weapon())
	for nid in SaveManager.data.nodes:
		_apply_node(st, str(nid))
	for sid in slots:
		_apply_upgrade(st, str(sid), int(ranks.get(sid, 1)))
	_apply_mutator(st, run_mutator if phase != Phase.TITLE else "")
	_apply_synergies(st)
	_apply_sets(st)
	_apply_evolution(st)
	_apply_effects(st, hero().get("effects", []), 1)
	for wid in ContentDB.weapon_order:
		for k in ContentDB.weapon(str(wid)).get("intervals", []):
			if st.has(str(k)):
				st[str(k)] = float(st[str(k)]) * float(st.attack_interval_mult)
	st.hammer_interval = float(st.hammer_interval) * float(st.attack_interval_mult)
	st.chain_interval = float(st.chain_interval) * float(st.attack_interval_mult)
	st.lance_interval = float(st.lance_interval) * float(st.attack_interval_mult)
	st.orbit_hit_cd = float(st.orbit_hit_cd) * float(st.attack_interval_mult)
	st.fan_interval = float(st.fan_interval) * float(st.attack_interval_mult)
	st.pike_interval = float(st.pike_interval) * float(st.attack_interval_mult)
	st.field_interval = float(st.field_interval) * float(st.attack_interval_mult)
	st.burst_interval = float(st.burst_interval) * float(st.attack_interval_mult)
	Rules.apply_gear(st)
	Meta.apply_shrine(st)
	_apply_soul_forging(st)
	_apply_trial(st)
	st.max_hp = float(st.max_hp) + float(resolve_hearts())
	st.max_hp = max(1, int(round(float(st.max_hp))))
	st.move_speed = clampf(float(st.move_speed), 240.0, 880.0)
	st.dash_cd = max(1.15, float(st.dash_cd))
	st.dash_iframes = clampf(float(st.dash_iframes), 0.12, 0.32)
	st.orbit_count = max(1, int(round(float(st.orbit_count))))
	st.chain_jumps = max(0, int(round(float(st.chain_jumps))))
	st.thorn = max(0, int(round(float(st.thorn))))
	st.boss_heal = max(0, int(round(float(st.boss_heal))))
	st.dmg_mult = min(float(st.dmg_mult), 1.45)
	st.static_every = 0 if float(st.static) <= 0.0 else (4 if float(st.static_fast) > 0.0 else 6)
	st.leech_per = 0 if float(st.leech) <= 0.0 else (20 if float(st.leech_fast) > 0.0 else 30)
	st.execute = minf(float(st.execute), 0.2)
	st.frenzy = minf(float(st.frenzy), 0.4)
	for k in ["pike_count", "boom_count", "xbow_count", "xbow_pierce", "bomb_count", "totem_max", "totem_jumps", "wolf_count", "chakram_count", "glaive_count", "sentinel_max", "meteor_count"]:
		if st.has(k):
			st[k] = max(0 if k == "xbow_pierce" or k == "totem_jumps" else 1, int(round(float(st[k]))))
	if st.has("bomb_fuse"):
		st.bomb_fuse = clampf(float(st.bomb_fuse), 0.3, 1.0)
	stats = st
	max_hp = int(st.max_hp)
	# A rule or bonus heart that falls away (run end, gear change) never leaves hp above max.
	hp = mini(int(hp), max_hp)
	stats_changed.emit()

func _apply_mastery(st: Dictionary, wid: String) -> void:
	var rank = mastery_rank(wid)
	match wid:
		"orbit":
			if rank >= 1:
				st.orbit_speed = float(st.orbit_speed) * 1.06
			if rank >= 2:
				st.orbit_radius = float(st.orbit_radius) + 8.0
			if rank >= 3:
				st.orbit_hit_radius = float(st.orbit_hit_radius) + 4.0
		"hammer":
			if rank >= 1:
				st.hammer_radius = float(st.hammer_radius) + 8.0
			if rank >= 2:
				st.hammer_stun = float(st.hammer_stun) + 0.05
			if rank >= 3:
				st.dmg_mult = float(st.dmg_mult) + 0.04
		"chain":
			if rank >= 1:
				st.chain_range = float(st.chain_range) + 16.0
			if rank >= 2:
				st.chain_jump_range = float(st.chain_jump_range) + 14.0
			if rank >= 3:
				st.chain_slow = float(st.chain_slow) + 0.08
		"lance":
			if rank >= 1:
				st.dash_speed = float(st.dash_speed) * 1.04
			if rank >= 2:
				st.lance_length = float(st.lance_length) + 10.0
			if rank >= 3:
				st.dash_cd = float(st.dash_cd) * 0.96
		"fan":
			if rank >= 1:
				st.fan_arc = float(st.fan_arc) + 0.06
			if rank >= 2:
				st.fan_range = float(st.fan_range) + 12.0
			if rank >= 3:
				st.fan_interval = float(st.fan_interval) * 0.94
		"pike":
			if rank >= 1:
				st.pike_speed = float(st.pike_speed) * 1.06
			if rank >= 2:
				st.pike_damage = float(st.pike_damage) + 0.0
			if rank >= 3:
				st.pike_interval = float(st.pike_interval) * 0.94
		"field":
			if rank >= 1:
				st.field_radius = float(st.field_radius) + 10.0
			if rank >= 2:
				st.field_slow = float(st.field_slow) + 0.05
			if rank >= 3:
				st.field_interval = float(st.field_interval) * 0.94
		"burst":
			if rank >= 1:
				st.burst_radius = float(st.burst_radius) + 12.0
			if rank >= 2:
				st.burst_damage = float(st.burst_damage) + 1.0
			if rank >= 3:
				st.burst_interval = float(st.burst_interval) * 0.94
		_:
			# Newer weapons list their three mastery steps in weapons.json.
			var steps: Array = ContentDB.weapon(wid).get("mastery", [])
			for r in mini(rank, steps.size()):
				_apply_effects(st, steps[r], 1)

func _apply_node(st: Dictionary, id: String) -> void:
	var n: Dictionary = ContentDB.node(id)
	if n.is_empty():
		return
	_apply_effects(st, n.get("effects", []), 1)
	match str(n.get("special", "")):
		"second_wind":
			st.boss_heal = float(st.boss_heal) + 1.0
		"storm_study":
			if weapon_id == "chain":
				st.chain_jumps = float(st.chain_jumps) + 1.0
			else:
				st.score_mult = float(st.score_mult) + 0.08
		"veteran_eye":
			st.veteran_eye = 1.0
		"ember_heart":
			st.regen_per = 22.0
		"opener":
			st.opener = 1.0

func _apply_upgrade(st: Dictionary, id: String, rank: int) -> void:
	var up: Dictionary = ContentDB.upgrade(id)
	if up.is_empty():
		return
	_apply_effects(st, up.get("effects", []), rank)
	match str(up.get("special", "")):
		"close_storm":
			st.close_storm = 1.0
			st.chain_range = float(st.chain_range) * 0.88
		"reprise":
			st.reprise = 1.0

## Weekly trial rules that act on the knight (Glass Circuit: two hearts).
func _apply_trial(st: Dictionary) -> void:
	if mode != "trial" or phase == Phase.TITLE:
		return
	var tr: Dictionary = cur_stage().get("trial", {})
	if tr.has("max_hp_set"):
		st.max_hp = float(tr.max_hp_set)

func _apply_mutator(st: Dictionary, id: String) -> void:
	if id == "":
		return
	var m: Dictionary = ContentDB.mutator(id)
	if m.is_empty():
		return
	_apply_effects(st, m.get("effects", []), 1)
	if m.has("interval_mult"):
		st.spawn_interval_mult = float(st.spawn_interval_mult) * float(m.interval_mult)
	if m.has("enemy_speed_mult"):
		st.enemy_speed_mult = float(st.enemy_speed_mult) * float(m.enemy_speed_mult)
	if m.has("arena_extra_inset"):
		st.arena_extra_inset = float(st.arena_extra_inset) + float(m.arena_extra_inset)
	if m.has("ranged_weight"):
		st.ranged_weight = float(st.ranged_weight) * float(m.ranged_weight)

func _apply_synergies(st: Dictionary) -> void:
	synergies = []
	if weapon_id == "orbit" and has_upgrade("twin_circuit") and has_upgrade("wide_orbit"):
		st.orbit_hit_cd = float(st.orbit_hit_cd) * 0.82
		synergies.append("Ring of Ash")
	if weapon_id == "hammer" and has_upgrade("thorn_mail") and has_upgrade("ash_ward"):
		st.thorn = float(st.thorn) + 1.0
		synergies.append("Bulwark")
	if weapon_id == "chain" and has_upgrade("fork") and has_upgrade("crowd_sense"):
		st.storm_cell = 1.0
		synergies.append("Storm Cell")
	if weapon_id == "lance" and has_upgrade("ember_wake") and has_upgrade("long_stride"):
		st.trail_time = float(st.trail_time) + 0.16
		st.lance_dash_width = float(st.lance_dash_width) + 12.0
		synergies.append("Comet")

## Element sets: two (and three) passives of one element add a named bonus.
var active_sets: Array = []

func element_counts(pretend_add: String = "") -> Dictionary:
	var c = {}
	var ids: Array = slots.duplicate()
	if pretend_add != "" and not ids.has(pretend_add):
		ids.append(pretend_add)
	for id in ids:
		var el = str(ContentDB.upgrade(str(id)).get("element", ""))
		if el != "":
			c[el] = int(c.get(el, 0)) + 1
	return c

func _apply_sets(st: Dictionary) -> void:
	var before: Array = active_sets
	active_sets = []
	var counts = element_counts()
	for e in ContentDB.sets:
		var n = int(counts.get(str(e.get("element", "")), 0))
		for tier in e.get("tiers", []):
			if n >= int(tier.get("need", 99)):
				_apply_effects(st, tier.get("effects", []), 1)
				var nm = str(tier.get("name", ""))
				active_sets.append(nm)
				synergies.append(nm)
				if not before.has(nm) and not soak and (phase == Phase.PLAY or phase == Phase.DRAFT or phase == Phase.REPLACE):
					banner = "SET  %s" % nm.to_upper()
					banner_sub = "%s %d: %s" % [str(e.get("label", "")), int(tier.get("need", 0)), str(tier.get("desc", ""))]
					banner_t = 1.4

func set_hint(id: String) -> String:
	var el = str(ContentDB.upgrade(id).get("element", ""))
	if el == "" or slots.has(id):
		return ""
	var before = int(element_counts().get(el, 0))
	var after = before + 1
	var e: Dictionary = ContentDB.element_set(el)
	for tier in e.get("tiers", []):
		if after == int(tier.get("need", 99)):
			return "Completes %s (%s %d)" % [str(tier.get("name", "")), str(e.get("label", el)), after]
	return ""

## Evolutions. A weapon's level is the sum of the ranks of the upgrades tagged for it;
## at its maximum, holding the catalyst passive evolves it for the rest of the run.
func weapon_level(wid: String = "", pretend: Dictionary = {}) -> int:
	if wid == "":
		wid = str(weapon_id)
	var lv = 0
	for id in ContentDB.upgrade_order:
		var up: Dictionary = ContentDB.upgrade(str(id))
		if Rules.arm_target(str(id)) != "" or not up.get("tags", []).has(wid):
			continue
		lv += int(pretend.get(id, ranks.get(id, 0)))
	return lv

func weapon_level_max(wid: String = "") -> int:
	if wid == "":
		wid = str(weapon_id)
	var lv = 0
	for id in ContentDB.upgrade_order:
		var up: Dictionary = ContentDB.upgrade(str(id))
		if Rules.arm_target(str(id)) != "" or not up.get("tags", []).has(wid):
			continue
		lv += int(up.get("max_rank", 1))
	return lv

func evolve_info(wid: String = "") -> Dictionary:
	if wid == "":
		wid = str(weapon_id)
	var e = ContentDB.weapon(wid).get("evolve", {})
	return e if typeof(e) == TYPE_DICTIONARY else {}

func evolve_ready(pretend: Dictionary = {}) -> bool:
	var e = evolve_info()
	if e.is_empty():
		return false
	var lvmax = weapon_level_max()
	if lvmax <= 0 or weapon_level("", pretend) < lvmax:
		return false
	var cat = str(e.get("with", ""))
	return int(pretend.get(cat, ranks.get(cat, 0))) > 0

func _apply_evolution(st: Dictionary) -> void:
	var was = evolved
	evolved = phase != Phase.TITLE and evolve_ready()
	if not evolved:
		return
	var e = evolve_info()
	_apply_effects(st, e.get("effects", []), 1)
	st.evolved = 1.0
	if not was and not soak and (phase == Phase.PLAY or phase == Phase.DRAFT or phase == Phase.REPLACE):
		banner = "EVOLVED  " + str(e.get("name", "")).to_upper()
		banner_sub = str(e.get("desc", ""))
		banner_t = 1.6
		var seen = SaveManager.data.get("evolutions", [])
		if typeof(seen) == TYPE_ARRAY and not seen.has(str(weapon_id)):
			seen.append(str(weapon_id))
			SaveManager.data.evolutions = seen
		AudioDirector.play("draft", 0.0, 1.3)

func _apply_effects(st: Dictionary, effects, rank: int) -> void:
	if typeof(effects) != TYPE_ARRAY:
		return
	for e in effects:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var stat = str(e.get("stat", ""))
		if not st.has(stat):
			continue
		var op = str(e.get("op", "add"))
		var value = float(e.get("value", 0.0))
		if op == "mul":
			var factor = 1.0 + (value - 1.0) * float(rank)
			st[stat] = float(st[stat]) * factor
		else:
			st[stat] = float(st[stat]) + value * float(rank)

func outgoing_damage(base_amount: int, crowd: bool) -> int:
	var m = float(stats.get("dmg_mult", 1.0))
	if crowd:
		m += float(stats.get("crowd_bonus", 0.0))
	m = min(m, DMG_CAP)
	return max(1, int(floor(float(base_amount) * m + 0.001)))

func synergy_if_added(id: String) -> String:
	var a = _synergy_hint(id)
	var sh = set_hint(id)
	if sh != "":
		a = sh if a == "" else a + " · " + sh
	var b = evolve_hint(id)
	if a != "" and b != "":
		return b + " · " + a
	return a if a != "" else b

func evolve_hint(id: String) -> String:
	if evolved or ContentDB.upgrade(id).is_empty():
		return ""
	var pr: Dictionary = ranks.duplicate()
	var up: Dictionary = ContentDB.upgrade(id)
	pr[id] = mini(int(up.get("max_rank", 1)), int(pr.get(id, 0)) + 1)
	if evolve_ready(pr):
		return "Evolves into " + str(evolve_info().get("name", ""))
	return ""

func _synergy_hint(id: String) -> String:
	var pretend: Dictionary = {}
	for s in slots:
		pretend[s] = true
	pretend[id] = true
	if weapon_id == "orbit" and pretend.has("twin_circuit") and pretend.has("wide_orbit") and not synergies.has("Ring of Ash"):
		if id == "twin_circuit" or id == "wide_orbit":
			return "Completes Ring of Ash"
	if weapon_id == "hammer" and pretend.has("thorn_mail") and pretend.has("ash_ward") and not synergies.has("Bulwark"):
		if id == "thorn_mail" or id == "ash_ward":
			return "Completes Bulwark"
	if weapon_id == "chain" and pretend.has("fork") and pretend.has("crowd_sense") and not synergies.has("Storm Cell"):
		if id == "fork" or id == "crowd_sense":
			return "Completes Storm Cell"
	if weapon_id == "lance" and pretend.has("ember_wake") and pretend.has("long_stride") and not synergies.has("Comet"):
		if id == "ember_wake" or id == "long_stride":
			return "Completes Comet"
	return ""

func slot_label(id: String) -> String:
	var up: Dictionary = ContentDB.upgrade(id)
	var name = str(up.get("name", id))
	var r = int(ranks.get(id, 1))
	if r > 1:
		return "%s %s" % [name, _roman(r)]
	return name

func _roman(n: int) -> String:
	match n:
		2:
			return "II"
		3:
			return "III"
		_:
			return str(n)

func today_key() -> String:
	var d = Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [int(d.year), int(d.month), int(d.day)]

func today_mutator_id() -> String:
	if ContentDB.mutator_order.is_empty():
		return ""
	var h = absi(today_key().hash())
	return str(ContentDB.mutator_order[h % ContentDB.mutator_order.size()])

func arm_today() -> void:
	armed_mutator = today_mutator_id()

func skip_mutator() -> void:
	armed_mutator = ""

func cape_color() -> Color:
	return Palette.CAPES.get(SaveManager.cape_id(), Palette.CAPES.ash)

func knight_ramp() -> Array:
	return Palette.KNIGHT_RAMPS.get(SaveManager.knight_id(), Palette.KNIGHT_RAMPS.steel)

## Writes the equipped armor ramp and cape accent into a knight shader material.
## The knight wears a one-art-pixel cream rim so he is the brightest edge on the field.
const KNIGHT_OUTLINE := Color(1.0, 0.94, 0.78, 1.0)

func paint_armor(mat: ShaderMaterial, flash: float = 0.0) -> ShaderMaterial:
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = load("res://shaders/actor.gdshader")
		mat.set_shader_parameter("art_px", 6.0)
		mat.set_shader_parameter("pad", 2.0)
		mat.set_shader_parameter("recolor", true)
		mat.set_shader_parameter("outline_color", KNIGHT_OUTLINE)
	# Armour and cape colours are painted on the knight; other heroes wear their own.
	mat.set_shader_parameter("recolor", bool(hero().get("cosmetics", false)))
	var ramp = knight_ramp()
	mat.set_shader_parameter("ramp_d", ramp[0])
	mat.set_shader_parameter("ramp_m", ramp[1])
	mat.set_shader_parameter("ramp_l", ramp[2])
	mat.set_shader_parameter("accent", Palette.cape_accent(cape_color()))
	mat.set_shader_parameter("flash", flash)
	return mat

func trail_color() -> Color:
	return Palette.TRAILS.get(SaveManager.trail_id(), Palette.EMBER)

func sub_count_for_tier(tier: int) -> int:
	return Rules.sub_count_for_tier(tier)

func roll_subs(main_stat: String, tier: int, roller: RandomNumberGenerator) -> Array:
	return Rules.roll_subs(main_stat, tier, roller)

func roll_forge_tier(band: int, roller: RandomNumberGenerator) -> int:
	return Rules.roll_forge_tier(band, roller)

func forge_cap(band: int) -> int:
	return Rules.forge_cap(band)

func grant_piece(id: String, subs: Array) -> Dictionary:
	return Rules.grant_piece(id, subs)

func equip_piece(id: String) -> bool:
	var ok = Rules.equip_piece(id)
	if ok:
		SaveManager.save_now()
		recompute_stats()
	return ok

func stage_unlocked(n: int) -> bool:
	return Rules.stage_unlocked(n)

func try_forge(slot: String, band: int) -> bool:
	if not Rules.band_unlocked(band):
		forge_note = "Clear stage %d to open this forge." % Rules.band_need(band)
		last_forge = {}
		return false
	var cost = Rules.forge_cost(band)
	if int(SaveManager.data.ash) < cost:
		forge_note = "Need %d ash." % cost
		last_forge = {}
		return false
	var pid = Rules.roll_piece_id(slot, band, rng)
	if pid == "":
		forge_note = "The forge came up empty."
		return false
	SaveManager.data.ash = int(SaveManager.data.ash) - cost
	var piece: Dictionary = ContentDB.gear_item(pid)
	var subs: Array = Rules.roll_subs(str(piece.get("stat", "")), int(piece.get("tier", 1)), rng)
	var result: Dictionary = Rules.grant_piece(pid, subs)
	# grant_piece already added salvage. Cost was removed first.
	last_forge = result
	forge_note = ""
	SaveManager.save_now()
	recompute_stats()
	AudioDirector.play("draft", 0.0, 1.05)
	return true

## Ash sink: reroll an owned piece's sub-stats, keeping the better roll.
func try_retemper(id: String) -> bool:
	var r: Dictionary = Rules.retemper(id, rng)
	forge_note = str(r.get("text", ""))
	if not bool(r.get("ok", false)):
		return false
	SaveManager.save_now()
	recompute_stats()
	AudioDirector.play("draft", 0.0, 1.1 if str(r.get("kept", "")) == "new" else 0.9)
	return true

## Cinder Ascension (Tiers I - X): permanent campaign prestige tiers unlocked by clearing milestones.
const MAX_ASCENSION := 10
const ASCENSION_NAMES := [
	"Standard",
	"Ascension I: Smoldering",
	"Ascension II: Kindled",
	"Ascension III: Searing",
	"Ascension IV: Blazing",
	"Ascension V: Pyrebound",
	"Ascension VI: Infernal",
	"Ascension VII: Tempestuous",
	"Ascension VIII: Voidtouched",
	"Ascension IX: Celestial",
	"Ascension X: Eternal Crucible",
]

func max_ascension_unlocked() -> int:
	var mb = SaveManager.data.get("mode_best", {})
	var saved_max = int(mb.get("max_ascension", 0)) if typeof(mb) == TYPE_DICTIONARY else 0
	var clears: int = SaveManager.data.get("cleared_stages", []).size()
	var calc := mini(MAX_ASCENSION, int(clears / 10))
	return clampi(maxi(saved_max, calc), 0, MAX_ASCENSION)

func ascension_tier() -> int:
	var mb = SaveManager.data.get("mode_best", {})
	if typeof(mb) != TYPE_DICTIONARY:
		return 0
	return clampi(int(mb.get("ascension", 0)), 0, max_ascension_unlocked())

func set_ascension_tier(tier: int) -> bool:
	var max_t = max_ascension_unlocked()
	if tier < 0 or tier > max_t:
		return false
	var mb = SaveManager.data.get("mode_best", {})
	if typeof(mb) != TYPE_DICTIONARY:
		mb = {}
	if tier > 0:
		mb.ascension = tier
		mb.max_ascension = maxi(int(mb.get("max_ascension", 0)), max_t)
	else:
		mb.erase("ascension")
	SaveManager.data.mode_best = mb
	SaveManager.save_now()
	recompute_stats()
	return true

func _check_ascension_unlock() -> void:
	var max_t = max_ascension_unlocked()
	if max_t <= 0:
		return
	var mb = SaveManager.data.get("mode_best", {})
	if typeof(mb) != TYPE_DICTIONARY:
		mb = {}
	if max_t > int(mb.get("max_ascension", 0)):
		mb.max_ascension = max_t
		SaveManager.data.mode_best = mb

func ascension_label(tier: int = -1) -> String:
	var t = ascension_tier() if tier < 0 else clampi(tier, 0, MAX_ASCENSION)
	return ASCENSION_NAMES[t]

## Soul Forging: infinite repeatable mastery in the Kiln once players want to invest excess Ash.
func soul_forging_level() -> int:
	var mb = SaveManager.data.get("mode_best", {})
	if typeof(mb) != TYPE_DICTIONARY:
		return 0
	return clampi(int(mb.get("soul_forging", 0)), 0, 9999)

func soul_forging_cost() -> int:
	var lv = soul_forging_level()
	return 250 + lv * 75

func try_soul_forge() -> bool:
	var lv = soul_forging_level()
	if lv >= 9999:
		return false
	var cost = soul_forging_cost()
	if int(SaveManager.data.ash) < cost:
		return false
	SaveManager.data.ash = int(SaveManager.data.ash) - cost
	var mb = SaveManager.data.get("mode_best", {})
	if typeof(mb) != TYPE_DICTIONARY:
		mb = {}
	mb.soul_forging = lv + 1
	SaveManager.data.mode_best = mb
	SaveManager.save_now()
	recompute_stats()
	AudioDirector.play("draft", 0.0, 1.08)
	return true

func _apply_soul_forging(st: Dictionary) -> void:
	var lv = soul_forging_level()
	if lv <= 0:
		return
	st.coin_find = float(st.get("coin_find", 1.0)) + 0.01 * float(lv)
	st.score_mult = float(st.get("score_mult", 1.0)) + 0.01 * float(lv)
