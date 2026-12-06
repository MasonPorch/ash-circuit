extends Node2D

const SpawnMath = preload("res://scripts/spawn_math.gd")
const SpawnPop = preload("res://scripts/pixel_motion.gd")
const BossBrain = preload("res://scripts/boss_brain.gd")

class Bolt extends RefCounted:
	var p = Vector2.ZERO
	var v = Vector2.ZERO
	var d = 1
	var cause = ""
	var alive = true
	var arrow = false

class Foe extends RefCounted:
	var alive := false
	var kind := "basic"
	var pos := Vector2.ZERO
	var hp := 1
	var max_hp := 1
	var radius := 20.0
	var speed := 100.0
	var contact := 1
	var score := 10
	var death := ""
	var flash := 0.0
	var stun := 0.0
	var slow_t := 0.0
	var contact_cd := 0.0
	var shot_cd := 1.2
	var wind := 0.0
	var uid := 0
	var erupt_phase := 0
	var erupt_t := 0.0
	var erupt_pos := Vector2.ZERO
	var boss_cd := 1.4
	var prefer := 320.0
	var shot := 1.8
	var windup := 0.55
	var bolt_speed := 440.0
	var bolt_dmg := 1
	var erupt_r := 120.0
	var erupt_d := 2
	var erupt_every := 2.6
	var charge_phase := 0
	var charge_t := 0.0
	var charge_dir := Vector2.ZERO
	var charge_cd := 1.2
	var charge_wind := 0.36
	var charge_len := 0.28
	var charge_mult := 2.6
	var elite_cd := 1.8
	var elite_wind := 0.0
	var elite_pos := Vector2.ZERO
	var shock_r := 80.0
	var shock_d := 1
	var split_n := 0
	var pattern := 0
	var sweep := 0.0
	var sweep_on := false
	var sweep_hit := false
	var sweep_angle := 0.0
	var bob := 0.0
	var intro := 0.0
	var age := 0.0
	var vx := 0.0
	var sep := Vector2.ZERO
	# State for the scripted foe behaviours and elite affixes
	var ai := ""
	var st := 0
	var st_t := 0.0
	var cd := 1.0
	var aim := Vector2.DOWN
	var aim_p := Vector2.ZERO
	var immune := false
	var affix := ""
	var shield_pts := 0
	var regen_t := 0.0
	var trail_t := 0.0
	var boss := false
	## State of a data-driven multi-phase boss (see boss_brain.gd).
	var bb: Dictionary = {}

var fx: Node = null
var arena: Node = null
var hazards: Node = null
## Product of every cold aura touching the knight this frame (1.0 = none).
var aura_mult := 1.0
var seen_kinds: Dictionary = {}
var live: Array = []
var coins: Array = []
var sprites: Array = []
var sprite_state: Array = []
var scan: Array = []
var pool: Array = []
var bolts: Array = []
var spawn_timer = 0.35
var spawn_count = 0
var min_spawn_dist = 99999.0
var bad_spawns = 0
var next_uid = 1
var rng = RandomNumberGenerator.new()
var player_pos = Vector2(540, 960)
var travel_dir = Vector2.ZERO
var player_radius = 34.0
var vis_time = 0.0
const MIN_SPAWN = 230.0

var top_layer: Node2D
var _ci: CanvasItem = self
var brain = null

func _ready() -> void:
	rng.randomize()
	brain = BossBrain.new(self)
	for _i in 40:
		pool.append(_new_foe())
	# Telegraphs and affix tags draw above the dark and the foes themselves.
	top_layer = Node2D.new()
	top_layer.name = "WaveTop"
	top_layer.z_index = 7
	top_layer.z_as_relative = false
	top_layer.draw.connect(_draw_top_layer)
	add_child(top_layer)

func _draw_top_layer() -> void:
	if Game.soak:
		return
	_ci = top_layer
	for f in live:
		if f.alive:
			_draw_foe(f)
			if f.ai != "" or f.affix != "":
				_draw_ai(f)
	_draw_bolts()
	_ci = self

## Foe bolts draw on the top layer, above the Void's darkness, so every shot
## that can hurt you is visible however dark the stage is.
func _draw_bolts() -> void:
	var bolt_tex = ArtBank.prop("foe_bolt")
	var arrow_tex = ArtBank.prop("arrow")
	for b in bolts:
		var dir: Vector2 = b.v
		if b.arrow and arrow_tex != null:
			# the pack arrow points up-right; turn it onto the flight line
			_ci.draw_set_transform(b.p, dir.angle() + PI * 0.25, Vector2.ONE)
			_ci.draw_texture_rect(arrow_tex, Rect2(Vector2(-24, -24), Vector2(48, 48)), false)
			_ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		elif bolt_tex != null:
			var ang = dir.angle()
			ang = round(ang / (PI / 4.0)) * (PI / 4.0)
			_ci.draw_set_transform(b.p, ang, Vector2.ONE)
			_ci.draw_texture_rect(bolt_tex, Rect2(Vector2(-24, -15), Vector2(48, 30)), false)
			_ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		else:
			_ci.draw_circle(b.p, 8.0, Palette.DANGER)

func clear_all() -> void:
	burns.clear()
	hit_count = 0
	for f in live:
		f.alive = false
		pool.append(f)
	live.clear()
	bolts.clear()
	coins.clear()
	spawn_timer = 0.4
	spawn_count = 0
	Game.boss_bar = {}
	Game.elite_bars = []
	if hazards and hazards.has_method("clear_all"):
		hazards.clear_all()
	_sync_sprites()

func tick(dt: float, ppos: Vector2) -> void:
	var delta = ppos - player_pos
	if delta.length() > 12.0 and delta.length() < 700.0:
		travel_dir = delta.normalized()
	player_pos = ppos
	vis_time += dt
	if Game.phase != Game.Phase.PLAY:
		queue_redraw()
		return
	var p0 = PerfProbe.begin()
	_decay_and_move(dt)
	PerfProbe.end("wave_move", p0)
	p0 = PerfProbe.begin()
	_contacts()
	_bolts(dt)
	_maybe_boss()
	_maybe_spawn(dt)
	_coins(dt)
	_tick_burns(dt)
	_publish_bars()
	PerfProbe.end("wave_misc", p0)
	p0 = PerfProbe.begin()
	_sync_sprites()
	PerfProbe.end("wave_sprites", p0)
	if not Game.soak:
		queue_redraw()
		top_layer.queue_redraw()

## Weapons walk this reused copy of the live list (hits can remove foes), so no
## duplicate is allocated per weapon per frame. Not re-entrant:
## nothing called from inside a weapon's hit loop takes a snapshot.
func live_snapshot() -> Array:
	scan.assign(live)
	return scan

func _new_foe() -> Foe:
	return Foe.new()

func spawn_kind(kind: String, force: bool = false) -> bool:
	if Game.phase != Game.Phase.PLAY and not force:
		return false
	if not force and Game.boss_alive:
		return false
	var cap = Game.spawn_cap()
	if not force and live.size() >= cap:
		return false
	var press = SpawnMath.pressure_dir(Game.stage_id)
	var bias = press
	if travel_dir.length() > 0.2:
		bias = (travel_dir.normalized() * 0.62 + press * 0.38).normalized()
	var pos = SpawnMath.pick_combat(Game.arena_rect, player_pos, rng, MIN_SPAWN, bias)
	var dist = pos.distance_to(player_pos)
	min_spawn_dist = min(min_spawn_dist, dist)
	if dist < MIN_SPAWN * 0.8:
		bad_spawns += 1
		var away = -bias if bias.length() > 0.2 else Vector2.UP
		pos = SpawnMath.pick_combat(Game.arena_rect, player_pos, rng, MIN_SPAWN, away)
		dist = pos.distance_to(player_pos)
		min_spawn_dist = min(min_spawn_dist, dist)
	var foe = pool.pop_back() if pool.size() else _new_foe()
	_activate(foe, kind, pos)
	live.append(foe)
	spawn_count += 1
	if fx and not Game.soak:
		fx.poof(pos, float(ArtBank.foe_scale(kind)) * 0.75)
	return true

func spawn_boss() -> void:
	var bias = travel_dir
	if bias.length() < 0.2:
		bias = SpawnMath.pressure_dir(Game.stage_id)
	bias = bias.normalized()
	var pos = SpawnMath.fit_in_field(player_pos + bias * 860.0, Vector2(96, 160))
	if pos.distance_to(player_pos) < 320.0:
		pos = SpawnMath.fit_in_field(player_pos - bias * 860.0, Vector2(96, 160))
	for f in live.duplicate():
		if not f.boss:
			if fx:
				fx.poof(f.pos, float(ArtBank.foe_scale(str(f.kind))))
			_release(f)
	var foe = pool.pop_back() if pool.size() else _new_foe()
	var kind = str(Game.boss_kind) if str(Game.boss_kind) != "" else "boss"
	_activate(foe, kind, pos)
	# Per-stage boss toughness (first Kiln softer than the last).
	var mult = Game.mode_boss_hp_mult(kind)
	if is_finite(mult) and mult > 0.0 and absf(mult - 1.0) > 0.001:
		foe.max_hp = maxi(1, int(round(float(foe.max_hp) * clampf(mult, 0.5, 2.5))))
		foe.hp = foe.max_hp
	live.append(foe)
	spawn_count += 1
	Game.boss_alive = true
	Game.boss_due = false
	Game.add_trauma(0.4)
	AudioDirector.play("boss", 2.0, 0.9)

func _activate(foe, kind: String, pos: Vector2) -> void:
	var spec: Dictionary = ContentDB.kind(kind)
	var wave = max(1, Game.wave)
	# The per-wave speed-up stops at wave 4 (campaign stages have 3 waves; Endless has 60).
	var speed_mult = (1.0 + float(ContentDB.enemies.get("speed_scale_per_wave", 0.0)) * float(mini(wave, 4) - 1))
	speed_mult *= float(Game.stats.get("enemy_speed_mult", 1.0))
	if ContentDB.is_boss(kind):
		speed_mult = 1.0
	foe.alive = true
	foe.kind = kind
	foe.age = 0.0
	foe.vx = 0.0
	foe.pos = pos
	_keep_sprite_clear(foe)
	foe.max_hp = int(spec.get("hp", 4))
	foe.hp = foe.max_hp
	foe.radius = float(spec.get("radius", 20))
	foe.speed = float(spec.get("speed", 120)) * speed_mult
	foe.contact = int(spec.get("contact", 1))
	foe.score = int(spec.get("score", 10))
	foe.death = str(spec.get("death", "Fell"))
	foe.flash = 0.0
	foe.stun = 0.0
	foe.slow_t = 0.0
	foe.contact_cd = 0.35
	foe.shot_cd = rng.randf_range(0.6, 1.4)
	foe.wind = 0.0
	foe.uid = next_uid
	next_uid += 1
	foe.erupt_phase = 0
	foe.erupt_t = 0.0
	foe.boss_cd = 1.3
	foe.prefer = float(spec.get("prefer", 320))
	foe.shot = float(spec.get("shot", 1.8))
	foe.windup = float(spec.get("wind", 0.55))
	foe.bolt_speed = float(spec.get("bolt_speed", 440))
	foe.bolt_dmg = int(spec.get("bolt", 1))
	foe.erupt_r = float(spec.get("erupt_radius", 128))
	foe.erupt_d = int(spec.get("erupt", 2))
	foe.erupt_every = float(spec.get("erupt_every", 2.65))
	foe.charge_phase = 0
	foe.charge_t = 0.0
	foe.charge_dir = Vector2.ZERO
	foe.charge_cd = rng.randf_range(0.6, 1.4)
	foe.charge_wind = float(spec.get("charge_wind", 0.36))
	foe.charge_len = float(spec.get("charge_time", 0.28))
	foe.charge_mult = float(spec.get("charge_mult", 2.6))
	foe.elite_cd = rng.randf_range(0.8, 1.6)
	foe.elite_wind = 0.0
	foe.shock_r = float(spec.get("shock_r", 82))
	foe.shock_d = int(spec.get("shock_d", spec.get("shock", 1)))
	if spec.has("shock") and int(spec.get("shock_d", 0)) == 0:
		foe.shock_d = 1
	foe.split_n = int(spec.get("split", 0))
	foe.pattern = 0
	foe.sweep = 0.0
	foe.sweep_on = false
	foe.sweep_hit = false
	foe.sweep_angle = 0.0
	foe.bob = rng.randf() * TAU
	foe.boss = ContentDB.is_boss(kind)
	foe.intro = 0.55 if foe.boss else 0.0
	foe.ai = str(spec.get("ai", ""))
	foe.st = 0
	foe.st_t = 0.0
	foe.cd = rng.randf_range(0.8, 1.6) + float(spec.get("shot", 0.0)) * 0.3
	foe.aim = Vector2.DOWN
	foe.aim_p = pos
	foe.immune = false
	foe.affix = ""
	foe.shield_pts = 0
	foe.regen_t = 0.0
	foe.trail_t = 0.0
	foe.bb = {}
	if foe.ai == "burrower":
		foe.immune = true
	if foe.ai == "brain":
		if brain == null:
			brain = BossBrain.new(self)
		brain.setup(foe)
	if not foe.boss:
		var stage: Dictionary = Game.cur_stage()
		var hp_mult = float(stage.get("foe_hp_mult", 1.0)) * Game.mode_hp_scale()
		var chance = float(stage.get("affix_chance", 0.0)) * float(Game.stats.get("affix_mult", 1.0))
		if chance > 0.0 and kind != "mite" and kind != "ember_mite" and rng.randf() < chance:
			var ids: Array = ContentDB.affix_ids()
			if ids.size() > 0:
				foe.affix = str(ids[rng.randi_range(0, ids.size() - 1)])
				var ax: Dictionary = ContentDB.affix(foe.affix)
				hp_mult *= float(ax.get("hp", 1.8))
				foe.speed *= float(ax.get("speed", 1.0))
				foe.shield_pts = int(ax.get("shield", 0)) + int(Game.stage_id / 20)
				foe.score = int(round(float(foe.score) * 2.5))
		if hp_mult > 1.001:
			foe.max_hp = maxi(1, int(ceil(float(foe.max_hp) * hp_mult - 0.001)))
			foe.hp = foe.max_hp
	if not seen_kinds.has(kind):
		seen_kinds[kind] = true
		if Game.has_method("note_seen"):
			Game.note_seen(kind)

func _release(foe) -> void:
	foe.alive = false
	live.erase(foe)
	pool.append(foe)

func hurt_foe(foe, amount: int, from: Vector2) -> void:
	if foe == null or not foe.alive:
		return
	if Game.phase != Game.Phase.PLAY:
		return
	if foe.immune:
		return
	if foe.shield_pts > 0:
		foe.shield_pts -= 1
		foe.flash = FOE_FLASH
		if fx:
			fx.label(foe.pos + Vector2(0, -foe.radius - 40.0), "WARD", Color("c0cbdc"))
			fx.spark(foe.pos)
		return
	if foe.ai == "shield" and amount < 8:
		var to_src: Vector2 = from - foe.pos
		if to_src.length() > 1.0 and absf(wrapf(to_src.angle() - foe.aim.angle(), -PI, PI)) < float(ContentDB.kind("shield").get("block_arc", 1.15)):
			amount = maxi(1, int(amount / 3))
			if fx and rng.randf() < 0.5:
				fx.label(foe.pos + Vector2(0, -foe.radius - 40.0), "BLOCK", Color("d8a85c"))
	if not in_passive:
		amount = _passive_amount(foe, amount)
	foe.hp -= amount
	if not in_passive:
		_passive_hit(foe, from)
	foe.flash = FOE_FLASH
	Game.attack_t = 0.16
	var away: Vector2 = foe.pos - from
	if away.length() > 1.0:
		var push = 12.0 if not foe.boss else 4.0
		foe.pos += away.normalized() * push
	var heavy = amount >= 4
	if fx:
		var top = foe.pos + Vector2(0, -float(ArtBank.foe_scale(str(foe.kind))) * 8.0)
		fx.number(top, amount, false, heavy, int(foe.uid))
		var hit_at = foe.pos + (from - foe.pos).normalized() * minf(foe.radius, 28.0) + Vector2(0, -18)
		fx.spark(hit_at)
		if heavy:
			fx.burst(hit_at, Color("fee761"), 2)
	if foe.hp > 0:
		if foe.boss:
			Game.add_hitstop(0.035 if heavy else 0.0)
		elif heavy:
			Game.add_hitstop(0.03)
	if foe.hp <= 0:
		_slay(foe)
	else:
		AudioDirector.play("hit", 0.04, rng.randf_range(0.94, 1.08))

const DEBRIS := {
	"basic": Color("d2c0e8"), "fast": Color("bd6c4a"), "tank": Color("eaa56c"), "ranged": Color("9b4ca3"),
	"splitter": Color("43e1b3"), "mite": Color("69ffd4"), "elite": Color("967c92"), "boss": Color("feae34"), "cinder": Color("e84537"),
}

func _slay(foe) -> void:
	var pos: Vector2 = foe.pos
	_passive_kill(foe)
	var kind: String = foe.kind
	var gained = int(round(float(foe.score) * float(Game.stats.get("score_mult", 1.0))))
	Game.score += gained
	Game.kills += 1
	Game.note_kill(kind)
	var big = foe.boss
	var heavy = kind == "tank" or kind == "elite" or foe.affix != "" or kind == "revenant" or kind == "ram"
	if fx:
		var sc = float(ArtBank.foe_scale(kind))
		fx.poof(pos + Vector2(0, -4), sc)
		fx.burst(pos, DEBRIS.get(kind, Palette.EMBER), 4 if not big else 10)
		if big:
			fx.burst(pos, Palette.EMBER, 4)
		if big:
			fx.ring(pos, 160.0, Palette.GOLD)
			fx.ring(pos, 90.0, Palette.EMBER)
	if arena and arena.has_method("add_scorch"):
		arena.add_scorch(pos + Vector2(0, 30), big or heavy)
	# Hit-stop on kills: short, and throttled so a crowd melting does not stutter.
	if big:
		Game.add_hitstop(0.16)
	elif heavy:
		Game.add_kill_stop(0.06)
	else:
		Game.add_kill_stop(0.032)
	Game.add_trauma(0.5 if big else (0.14 if heavy else 0.06))
	AudioDirector.play("kill", 0.03, 0.8 if big else rng.randf_range(0.95, 1.1))
	if kind == "splitter" and int(foe.split_n) > 0 and Game.phase == Game.Phase.PLAY:
		for _s in int(foe.split_n):
			if live.size() >= Game.spawn_cap() + 2:
				break
			var mote = pool.pop_back() if pool.size() else _new_foe()
			var offset = Vector2(rng.randf_range(-18, 18), rng.randf_range(-18, 18))
			_activate(mote, "mite", pos + offset)
			live.append(mote)
	var coin_value = 8 if big else (3 if kind == "elite" or foe.affix != "" else 1)
	if foe.affix != "" and Game.has_method("note_affix_kill"):
		Game.note_affix_kill(foe.affix)
	var coin = {"pos": pos, "value": coin_value, "vel": Vector2(rng.randf_range(-160, 160), rng.randf_range(-260, -140)), "age": 0.0, "pull": false}
	coins.append(coin)
	_release(foe)
	if big:
		Game.on_boss_killed()

func apply_status(foe, stun: float, slow: float) -> void:
	if foe == null or not foe.alive:
		return
	if stun > foe.stun:
		foe.stun = stun
	if slow > 0.0:
		foe.slow_t = max(foe.slow_t, slow)

func crowd_at(at: Vector2, radius: float = 210.0, need: int = 4) -> bool:
	var n = 0
	for f in live:
		if f.alive and f.pos.distance_to(at) <= radius:
			n += 1
			if n >= need:
				return true
	return false

func nearest(from: Vector2, max_dist: float, exclude: Array = []) -> Variant:
	var best = null
	var best_d = max_dist
	for f in live:
		if not f.alive or f.immune or exclude.has(f):
			continue
		var d = from.distance_to(f.pos)
		if d < best_d:
			best_d = d
			best = f
	return best

func _maybe_boss() -> void:
	if Game.boss_due and not Game.boss_alive:
		spawn_boss()

func _maybe_spawn(dt: float) -> void:
	if Game.boss_alive or Game.boss_due:
		return
	var cap = Game.spawn_cap()
	if live.size() >= cap:
		return
	spawn_timer -= dt
	if spawn_timer > 0.0:
		return
	var spec = Game.current_wave_def()
	var interval = float(spec.get("interval", 1.0)) * float(Game.stats.get("spawn_interval_mult", 1.0))
	spawn_timer = interval * rng.randf_range(0.86, 1.12)
	var mix: Dictionary = spec.get("mix", {"basic": 1})
	spawn_kind(_pick_kind(mix), false)

func _pick_kind(mix: Dictionary) -> String:
	var total = 0.0
	var keys: Array = []
	for k in mix.keys():
		var w = float(mix[k])
		if str(k) == "ranged":
			w *= float(Game.stats.get("ranged_weight", 1.0))
		keys.append({"k": str(k), "w": w})
		total += w
	var x = rng.randf() * max(0.001, total)
	var acc = 0.0
	for item in keys:
		acc += float(item.w)
		if x <= acc:
			return str(item.k)
	return "basic"

func _sprite_half(kind: String) -> Vector2:
	match kind:
		"tank":
			return Vector2(110, 110)
		"boss":
			return Vector2(120, 160)
		"cinder":
			return Vector2(100, 140)
		"ranged":
			return Vector2(75, 120)
		"fast":
			return Vector2(75, 110)
		"elite":
			return Vector2(80, 110)
		"splitter":
			return Vector2(70, 80)
		"mite":
			return Vector2(100, 60)
		"basic":
			return Vector2(65, 110)
		_:
			var tex = ArtBank.foe(kind)
			if tex != null:
				return Vector2(maxf(60.0, tex.get_width() * 0.5), maxf(70.0, tex.get_height() * 0.6))
			return Vector2(65, 110)

func _keep_sprite_clear(f) -> void:
	# Keep the whole sprite inside the field. The only wall is the outer edge.
	var half = _sprite_half(str(f.kind))
	if str(f.kind) == "basic":
		half.y += 10.0
	var before = f.pos.distance_to(player_pos)
	f.pos = SpawnMath.fit_in_field(f.pos, half)
	if before >= 180.0 and f.pos.distance_to(player_pos) < 160.0:
		var away = f.pos - player_pos
		if away.length() < 1.0:
			away = Vector2.RIGHT
		f.pos = SpawnMath.fit_in_field(player_pos + away.normalized() * 520.0, half)

func _decay_and_move(dt: float) -> void:
	_build_sep()
	aura_mult = 1.0
	for f in live:
		if not f.alive:
			continue
		f.flash = max(0.0, f.flash - dt)
		f.intro = max(0.0, f.intro - dt)
		f.age += dt
		var was_x = f.pos.x
		f.contact_cd = max(0.0, f.contact_cd - dt)
		f.stun = max(0.0, f.stun - dt)
		f.slow_t = max(0.0, f.slow_t - dt)
		if f.affix != "":
			_tick_affix(f, dt)
		if f.stun <= 0.0:
			var slow = 0.72 if f.slow_t > 0.0 else 1.0
			if f.ai != "":
				_move_ai(f, dt, slow)
			elif f.kind == "boss":
				_move_boss(f, dt, slow)
			elif f.kind == "ranged":
				_move_ranged(f, dt, slow)
			elif f.kind == "cinder":
				_move_cinder(f, dt, slow)
			elif f.kind == "elite":
				_move_elite(f, dt, slow)
			elif f.kind == "fast":
				_move_charger(f, dt, slow)
			else:
				_move_chaser(f, dt, slow)
		if dt > 0.0:
			f.vx = lerpf(f.vx, (f.pos.x - was_x) / dt, 0.25)
		_keep_sprite_clear(f)

func _move_chaser(f, dt: float, slow: float) -> void:
	var dir = player_pos - f.pos
	if dir.length() > 1.0:
		dir = dir.normalized()
	var sep = _sep(f)
	var vel = (dir * f.speed + sep) * slow
	f.pos += vel * dt

func _move_ranged(f, dt: float, slow: float) -> void:
	var dist = f.pos.distance_to(player_pos)
	var dir = Vector2.ZERO
	if dist < f.prefer - 36.0:
		dir = (f.pos - player_pos).normalized()
	elif dist > f.prefer + 80.0:
		dir = (player_pos - f.pos).normalized()
	else:
		var to = (player_pos - f.pos).normalized()
		dir = Vector2(-to.y, to.x)
	f.pos += (dir * f.speed * 0.85 + _sep(f)) * slow * dt
	if f.wind > 0.0:
		f.wind -= dt
		if f.wind <= 0.0:
			_fire(f)
			f.shot_cd = f.shot
	else:
		f.shot_cd -= dt
		if f.shot_cd <= 0.0 and dist < 760.0:
			f.wind = f.windup

func _move_boss(f, dt: float, slow: float) -> void:
	var dir = player_pos - f.pos
	if dir.length() > 1.0:
		dir = dir.normalized()
	# Keep a little distance so the eruption ring is the fight, not a hug.
	var dist = f.pos.distance_to(player_pos)
	var vel = dir
	if dist < f.radius + 70.0:
		vel = -dir
	f.pos += vel * f.speed * slow * dt
	if f.erupt_phase == 0:
		f.boss_cd -= dt
		if f.boss_cd <= 0.0:
			f.erupt_phase = 1
			f.erupt_t = 0.0
			f.erupt_pos = player_pos
	elif f.erupt_phase == 1:
		f.erupt_t += dt
		f.erupt_pos = player_pos
		if f.erupt_t >= 0.5:
			f.erupt_phase = 2
			f.erupt_t = 0.0
	else:
		f.erupt_t += dt
		if f.erupt_t >= 0.4:
			if player_pos.distance_to(f.erupt_pos) <= f.erupt_r + player_radius:
				Game.try_hurt(int(f.erupt_d), "Caught in the eruption")
			if fx:
				fx.ring(f.erupt_pos, f.erupt_r, Palette.EMBER)
			Game.add_trauma(0.55)
			AudioDirector.play("slam", 0.05, 0.85)
			f.erupt_phase = 0
			f.boss_cd = f.erupt_every

func add_bolt(p: Vector2, v: Vector2, d: int, cause: String) -> void:
	var b = Bolt.new()
	b.p = p
	b.v = v
	b.d = d
	b.cause = cause
	b.alive = true
	bolts.append(b)

func _fire(f) -> void:
	var dir = player_pos - f.pos
	if dir.length() < 1.0:
		dir = Vector2.DOWN
	dir = dir.normalized()
	var b = Bolt.new()
	b.p = f.pos + dir * (f.radius + 6.0)
	b.v = dir * f.bolt_speed
	b.d = f.bolt_dmg
	b.cause = f.death
	b.alive = true
	bolts.append(b)

func _move_charger(f, dt: float, slow: float) -> void:
	if f.charge_phase == 1:
		f.charge_t -= dt
		if f.charge_t <= 0.0:
			f.charge_phase = 2
			f.charge_t = f.charge_len
		return
	if f.charge_phase == 2:
		f.pos += f.charge_dir * f.speed * f.charge_mult * slow * dt
		f.charge_t -= dt
		if f.charge_t <= 0.0:
			f.charge_phase = 0
			f.charge_cd = float(ContentDB.kind("fast").get("charge", 2.1))
		return
	_move_chaser(f, dt, slow)
	f.charge_cd -= dt
	var dist = f.pos.distance_to(player_pos)
	if f.charge_cd <= 0.0 and dist < 320.0 and dist > 70.0:
		f.charge_phase = 1
		f.charge_t = f.charge_wind
		f.charge_dir = (player_pos - f.pos).normalized()
		if f.charge_dir.length() < 0.1:
			f.charge_dir = Vector2.DOWN

func _move_elite(f, dt: float, slow: float) -> void:
	_move_chaser(f, dt, slow * 0.92)
	if f.elite_wind > 0.0:
		f.elite_wind -= dt
		if f.elite_wind <= 0.0:
			if player_pos.distance_to(f.elite_pos) <= f.shock_r + player_radius:
				Game.try_hurt(max(1, int(f.shock_d)), str(f.death))
			if fx:
				fx.ring(f.elite_pos, f.shock_r, Palette.GOLD)
			Game.add_trauma(0.2)
			f.elite_cd = float(ContentDB.kind("elite").get("shock", 2.5))
		return
	f.elite_cd -= dt
	if f.elite_cd <= 0.0:
		f.elite_wind = 0.42
		f.elite_pos = player_pos

func _move_cinder(f, dt: float, slow: float) -> void:
	var dir = player_pos - f.pos
	if dir.length() > 1.0:
		dir = dir.normalized()
	else:
		dir = Vector2.DOWN
	var dist = f.pos.distance_to(player_pos)
	if f.pattern == 0:
		var vel = dir if dist > f.radius + 160.0 else Vector2(-dir.y, dir.x)
		f.pos += vel * f.speed * slow * dt
		f.boss_cd -= dt
		if f.boss_cd <= 0.0:
			f.pattern = 1
			f.erupt_t = 0.0
			f.sweep_angle = dir.angle()
	elif f.pattern == 1:
		f.erupt_t += dt
		f.sweep_angle = dir.angle()
		if f.erupt_t >= 0.42:
			_fire_spread(f, f.sweep_angle)
			f.pattern = 2
			f.sweep = 0.0
			f.sweep_on = true
			f.sweep_hit = false
			f.sweep_angle = dir.angle()
	else:
		f.sweep += dt
		f.sweep_angle += dt * 1.7
		var to = player_pos - f.pos
		var ang = wrapf(to.angle() - f.sweep_angle, -PI, PI)
		if not f.sweep_hit and to.length() < f.radius + 210.0 and absf(ang) < 0.42:
			f.sweep_hit = true
			Game.try_hurt(1, str(f.death))
			Game.add_hitstop(0.04)
			Game.add_trauma(0.25)
		if f.sweep >= 0.85:
			f.pattern = 0
			f.sweep_on = false
			# The rest between Kiln patterns comes from data (enemies.json "shot"),
			# so the breather can be tuned without code.
			f.boss_cd = max(1.2, float(f.shot))

func _fire_spread(f, base_angle: float) -> void:
	for step in [-0.38, 0.0, 0.38]:
		var dir = Vector2.RIGHT.rotated(base_angle + step)
		var b = Bolt.new()
		b.p = f.pos + dir * (f.radius + 8.0)
		b.v = dir * max(280.0, f.bolt_speed)
		b.d = max(1, f.bolt_dmg)
		b.cause = f.death
		b.alive = true
		bolts.append(b)
	AudioDirector.play("slam", 0.08, 1.15)

# ---------------------------------------------------------------- behaviours
## Scripted foes read their numbers from enemies.json; "ai" picks the routine. Each one
## telegraphs before it can hurt you (line, ring, shimmer or flare), at least 0.4 s.
func _spec(f) -> Dictionary:
	return ContentDB.kind(str(f.kind))

func _to_player(f) -> Vector2:
	var d: Vector2 = player_pos - f.pos
	if d.length() < 1.0:
		return Vector2.DOWN
	return d.normalized()

func _keep_range(f, dt: float, slow: float, prefer: float) -> void:
	var dist = f.pos.distance_to(player_pos)
	var to = _to_player(f)
	var dir = Vector2(-to.y, to.x)
	if dist < prefer - 40.0:
		dir = -to
	elif dist > prefer + 90.0:
		dir = to
	f.pos += (dir * f.speed * 0.85 + f.sep) * slow * dt

func _move_ai(f, dt: float, slow: float) -> void:
	var spec = _spec(f)
	match f.ai:
		"brain":
			brain.tick(f, dt, slow)
		"archer":
			if f.st == 0:
				_keep_range(f, dt, slow, f.prefer)
				f.cd -= dt
				if f.cd <= 0.0 and f.pos.distance_to(player_pos) < 900.0:
					f.st = 1
					f.st_t = f.windup
					f.aim = _to_player(f)
			else:
				f.st_t -= dt
				if f.st_t <= 0.0:
					var b = Bolt.new()
					b.p = f.pos + f.aim * (f.radius + 6.0)
					b.v = f.aim * f.bolt_speed
					b.d = f.bolt_dmg
					b.cause = f.death
					b.arrow = true
					bolts.append(b)
					f.st = 0
					f.cd = f.shot
		"bomber", "weaver":
			if f.st == 0:
				_keep_range(f, dt, slow, f.prefer)
				f.cd -= dt
				if f.cd <= 0.0 and f.pos.distance_to(player_pos) < 760.0:
					f.st = 1
					f.st_t = f.windup
			else:
				f.st_t -= dt
				if f.st_t <= 0.0:
					f.st = 0
					f.cd = f.shot
					var lead = travel_dir * 70.0 if travel_dir.length() > 0.2 else Vector2.ZERO
					if hazards:
						if f.ai == "bomber":
							hazards.lob(f.pos, player_pos + lead, float(spec.get("flight", 1.0)), "bomb", {"r": float(spec.get("blast_r", 84)), "dmg": int(spec.get("blast", 1)), "cause": f.death})
						else:
							hazards.lob(f.pos, player_pos + lead, float(spec.get("flight", 0.9)), "web", {"r": float(spec.get("web_r", 92)), "life": float(spec.get("web_life", 4.5))})
		"shield":
			var want = _to_player(f)
			var turn = float(spec.get("turn", 1.6)) * dt
			var da = wrapf(want.angle() - f.aim.angle(), -PI, PI)
			f.aim = f.aim.rotated(clampf(da, -turn, turn))
			_move_chaser(f, dt, slow)
		"summoner":
			if f.st == 0:
				_keep_range(f, dt, slow, f.prefer)
				f.cd -= dt
				if f.cd <= 0.0 and live.size() < Game.spawn_cap() + 1 and not Game.boss_alive:
					f.st = 1
					f.st_t = f.windup
					f.aim_p = f.pos + _to_player(f) * 70.0
			else:
				f.st_t -= dt
				if f.st_t <= 0.0:
					f.st = 0
					f.cd = f.shot
					for k in int(spec.get("summon", 2)):
						if live.size() >= Game.spawn_cap() + 2:
							break
						var side = _to_player(f).orthogonal() * (60.0 if k == 0 else -60.0)
						var m = pool.pop_back() if pool.size() else _new_foe()
						_activate(m, "mite", f.aim_p + side)
						live.append(m)
						if fx:
							fx.poof(f.aim_p + side, 4.0)
		"healer":
			_keep_range(f, dt, slow, f.prefer)
			f.cd -= dt
			if f.cd <= 0.0:
				f.cd = f.shot
				var r = float(spec.get("heal_r", 230))
				var amt = int(spec.get("heal", 3))
				var healed = 0
				for o in live:
					if o == f or not o.alive or o.boss or o.hp >= o.max_hp:
						continue
					if o.pos.distance_to(f.pos) <= r:
						o.hp = mini(o.max_hp, o.hp + amt)
						healed += 1
				if fx and healed > 0:
					fx.ring(f.pos, r, Color("3ddc84"))
		"wisp":
			if f.st == 0:
				_move_chaser(f, dt, slow * 0.8)
				f.cd -= dt
				if f.cd <= 0.0:
					f.st = 1
					f.st_t = f.windup
					var off = Vector2.RIGHT.rotated(rng.randf() * TAU) * 150.0
					f.aim_p = SpawnMath.fit_in_field(player_pos + off, Vector2(60, 80))
			else:
				f.st_t -= dt
				if f.st_t <= 0.0:
					if fx:
						fx.poof(f.pos, 5.0)
						fx.poof(f.aim_p, 5.0)
					f.pos = f.aim_p
					f.contact_cd = maxf(f.contact_cd, 0.25)
					f.st = 0
					f.cd = f.shot
		"shade":
			f.st_t += dt
			var solid = float(spec.get("solid", 2.2))
			var phase = float(spec.get("phase", 1.5))
			var cyc = fmod(f.st_t + float(f.uid % 7) * 0.3, solid + phase)
			f.immune = cyc >= solid
			_move_chaser(f, dt, slow * (1.25 if f.immune else 1.0))
		"burrower":
			if f.st == 0:
				# under the ash: fast, untouchable, leaves a dust line
				var to = _to_player(f)
				f.pos += (to * f.speed) * slow * dt
				f.cd -= dt
				if f.pos.distance_to(player_pos) < 70.0 or f.cd <= 0.0:
					f.st = 1
					f.st_t = f.windup
					f.aim_p = f.pos
			elif f.st == 1:
				f.st_t -= dt
				if f.st_t <= 0.0:
					f.st = 2
					f.st_t = float(spec.get("shot", 2.8))
					f.immune = false
					var er = float(spec.get("emerge_r", 72))
					if player_pos.distance_to(f.pos) <= er + player_radius:
						Game.try_hurt(int(spec.get("emerge", 1)), f.death)
					if fx:
						fx.ring(f.pos, er, Color("bd6c4a"))
						fx.burst(f.pos, Color("bd6c4a"), 5)
					Game.add_trauma(0.12)
			else:
				_move_chaser(f, dt, slow)
				f.st_t -= dt
				if f.st_t <= 0.0:
					f.st = 0
					f.immune = true
					f.cd = 2.4
					if fx:
						fx.poof(f.pos, 5.0)
		"exploder":
			if f.st == 0:
				_move_chaser(f, dt, slow)
				if f.pos.distance_to(player_pos) < 96.0:
					f.st = 1
					f.st_t = float(spec.get("fuse", 0.7))
			else:
				f.st_t -= dt
				if f.st_t <= 0.0:
					if hazards:
						hazards.blast(f.pos, float(spec.get("blast_r", 84)), 0.0, int(spec.get("blast", 1)), f.death, 3)
					_release(f)
		"ram", "harpy":
			_move_charger_ai(f, dt, slow, spec)
		"revenant":
			_move_chaser(f, dt, slow)
			var ar = float(spec.get("aura_r", 190))
			if player_pos.distance_to(f.pos) <= ar:
				aura_mult *= float(spec.get("aura_slow", 0.68))
		"lurker":
			_move_chaser(f, dt, slow)
			f.trail_t -= dt
			if f.trail_t <= 0.0:
				f.trail_t = float(spec.get("trail", 0.7))
				if hazards:
					hazards.patch(f.pos + Vector2(0, 20), float(spec.get("trail_r", 46)), float(spec.get("trail_life", 3.2)), "poison")
		_:
			_move_chaser(f, dt, slow)

func _move_charger_ai(f, dt: float, slow: float, spec: Dictionary) -> void:
	# st 0: approach (harpy circles), 1: wind-up with the line shown, 2: charge, 3: dazed
	if f.st == 1:
		f.st_t -= dt
		if f.st_t <= 0.0:
			f.st = 2
			f.st_t = float(spec.get("charge_time", 0.6))
		return
	if f.st == 2:
		var before = f.pos
		f.pos += f.aim * f.speed * float(spec.get("charge_mult", 3.0)) * slow * dt
		f.pos = SpawnMath.fit_in_field(f.pos, Vector2(60, 80))
		f.st_t -= dt
		var hit_wall = f.pos.distance_to(before) < f.speed * dt * 0.5
		if f.st_t <= 0.0 or hit_wall:
			f.st = 0
			f.cd = float(spec.get("charge", 3.0))
			if f.ai == "ram":
				f.stun = float(spec.get("daze", 1.0))
				if fx:
					fx.label(f.pos + Vector2(0, -f.radius - 40.0), "DAZED", Palette.GOLD)
		return
	var dist = f.pos.distance_to(player_pos)
	if f.ai == "harpy":
		var to = _to_player(f)
		var want = float(spec.get("circle_r", 330))
		var radial = to * clampf((dist - want) / 120.0, -1.0, 1.0)
		var tang = Vector2(-to.y, to.x) * (1.0 if f.uid % 2 == 0 else -1.0)
		f.pos += ((radial + tang).normalized() * f.speed + f.sep) * slow * dt
	else:
		_move_chaser(f, dt, slow)
	f.cd -= dt
	if f.cd <= 0.0 and dist < 620.0 and dist > 90.0:
		f.st = 1
		f.st_t = float(spec.get("charge_wind", 0.6))
		f.aim = _to_player(f)

func _tick_affix(f, dt: float) -> void:
	var ax: Dictionary = ContentDB.affix(f.affix)
	match f.affix:
		"vampiric":
			f.regen_t += dt
			if f.regen_t >= float(ax.get("regen", 1.1)):
				f.regen_t = 0.0
				f.hp = mini(f.max_hp, f.hp + 1)
		"molten":
			f.trail_t -= dt
			if f.trail_t <= 0.0 and f.ai != "lurker":
				f.trail_t = float(ax.get("trail", 0.8))
				if hazards:
					hazards.patch(f.pos + Vector2(0, 20), 44.0, 2.6, "molten")
		"frozen":
			if player_pos.distance_to(f.pos) <= float(ax.get("aura_r", 170)):
				aura_mult *= float(ax.get("aura_slow", 0.74))

func _draw_ai(f) -> void:
	if f.ai == "brain":
		brain.draw(_ci, f, vis_time)
		return
	var spec = _spec(f)
	match f.ai:
		"archer":
			if f.st == 1:
				var t = 1.0 - f.st_t / maxf(0.01, f.windup)
				var n = 30
				for k in n:
					if k % 2 == 1:
						continue
					var p = ((f.pos + f.aim * (f.radius + 20.0 + 30.0 * k)) / 3.0).round() * 3.0
					_ci.draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(Palette.DANGER, 0.3 + 0.6 * t))
		"bomber", "weaver", "summoner":
			if f.st == 1:
				var pulse = 0.5 + 0.5 * sin(vis_time * 20.0)
				_ci.draw_circle(f.pos + Vector2(0, -f.radius - 30.0), 8.0 + 4.0 * pulse, Color(Palette.EMBER if f.ai == "bomber" else Color("9a8ab0"), 0.9))
				if f.ai == "summoner":
					var side = _to_player(f).orthogonal() * 60.0
					_dash_ring(f.aim_p + side, 28.0, Color("e8dcc8", 0.8))
					_dash_ring(f.aim_p - side, 28.0, Color("e8dcc8", 0.8))
		"shield":
			var tex = ArtBank.tile(101)
			if tex != null:
				var at = ((f.pos + f.aim * (f.radius * 0.9) + Vector2(0, -12)) / 3.0).round() * 3.0
				_ci.draw_texture_rect(tex, Rect2(at - Vector2(30, 30), Vector2(60, 60)), false)
		"wisp":
			if f.st == 1:
				var t2 = 1.0 - f.st_t / maxf(0.01, f.windup)
				_dash_ring(f.aim_p, 30.0 + 20.0 * t2, Color("8ef0ff", 0.4 + 0.5 * t2))
		"burrower":
			if f.immune:
				var base = (f.pos / 6.0).floor() * 6.0
				var wob = int(vis_time * 10.0) % 2
				for k in 3:
					_ci.draw_rect(Rect2(base + Vector2(-18 + k * 12, -6 - (wob if k == 1 else 0) * 6), Vector2(12, 12)), Color("763b36"))
				_ci.draw_rect(Rect2(base + Vector2(-12, -12), Vector2(24, 6)), Color("bd6c4a"))
			if f.st == 1:
				var t3 = 1.0 - f.st_t / maxf(0.01, f.windup)
				var er = float(spec.get("emerge_r", 72))
				_ci.draw_circle(f.pos, er, Color("bd6c4a", 0.1 + 0.15 * t3))
				_dash_ring(f.pos, er, Color("eaa56c", 0.6 + 0.35 * t3))
		"exploder":
			if f.st == 1:
				var r = float(spec.get("blast_r", 84))
				var blink = int(vis_time * 16.0) % 2 == 0
				_ci.draw_circle(f.pos, r, Color(Palette.EMBER, 0.12 if blink else 0.05))
				_dash_ring(f.pos, r, Color("fee761" if blink else "fe8a34", 0.9))
		"ram", "harpy":
			if f.st == 1:
				var clen = f.speed * float(spec.get("charge_mult", 3.0)) * float(spec.get("charge_time", 0.6))
				var steps = int(clen / 36.0)
				var col = Color("8ef0ff") if f.ai == "ram" else Color("e8f0ff")
				for k in steps:
					var p2 = ((f.pos + f.aim * (f.radius + 36.0 * k)) / 3.0).round() * 3.0
					_ci.draw_rect(Rect2(p2 - Vector2(6, 6), Vector2(12, 12)), Color(col, 0.85 - 0.5 * float(k) / float(max(1, steps))))
		"revenant":
			var ar = float(spec.get("aura_r", 190))
			_dash_ring(f.pos, ar, Color("8ef0ff", 0.35), 26.0, 6.0)
	if f.affix != "":
		var ax: Dictionary = ContentDB.affix(f.affix)
		var col2 = Color(str(ax.get("color", "ffffff")))
		var foot = (f.pos / 3.0).round() * 3.0 + Vector2(0, f.radius * 0.6)
		_ci.draw_arc(foot, f.radius + 10.0, 0, TAU, 20, Color(col2, 0.85), 6.0)
		if f.affix == "frozen":
			_dash_ring(f.pos, float(ax.get("aura_r", 170)), Color(col2, 0.35), 26.0, 6.0)
		if f.shield_pts > 0:
			for k in f.shield_pts:
				_ci.draw_rect(Rect2(f.pos + Vector2(-f.shield_pts * 9 + k * 18, -f.radius - 64.0), Vector2(12, 12)), Color("c0cbdc"))
		var font = Fonts.body_bold if Fonts.body_bold else null
		if font:
			var label = str(ax.get("name", "")).to_upper()
			var w = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
			var at2 = (f.pos + Vector2(-w * 0.5, -f.radius - 72.0)).round()
			_ci.draw_string_outline(font, at2, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, Color(0.06, 0.03, 0.04, 0.9))
			_ci.draw_string(font, at2, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, col2)

## Coins pop out, settle, then get pulled in. The pull accelerates so the last
## stretch snaps to the knight; a sparkle trails it.
func _coins(dt: float) -> void:
	var reach = float(Game.stats.get("pickup", 96.0))
	var magnet = reach + 36.0
	for i in range(coins.size() - 1, -1, -1):
		var c = coins[i]
		var pos: Vector2 = c.pos
		c.age = float(c.get("age", 0.0)) + dt
		var vel: Vector2 = c.get("vel", Vector2.ZERO)
		var dist = pos.distance_to(player_pos)
		if not bool(c.get("pull", false)) and dist < magnet and float(c.age) > 0.12:
			c.pull = true
			vel = (pos - player_pos).normalized() * 120.0
		if bool(c.get("pull", false)):
			var to = player_pos - pos
			var want = to.normalized() * clampf(380.0 + 2400.0 * float(c.get("pull_t", 0.0)), 380.0, 1600.0)
			c.pull_t = float(c.get("pull_t", 0.0)) + dt
			vel = vel.lerp(want, clampf(dt * 10.0, 0.0, 1.0))
			if fx and rng.randf() < dt * 14.0:
				fx.twinkle(pos)
		else:
			vel *= pow(0.004, dt)
		c.vel = vel
		pos += vel * dt
		c.pos = pos
		dist = pos.distance_to(player_pos)
		if dist <= 34.0:
			var mult = float(Game.stats.get("coin_find", 1.0))
			if not is_finite(mult) or mult < 0.0:
				mult = 1.0
			var gain = max(1, int(round(float(c.value) * mult)))
			Game.run_coins += gain
			Game.coin_pulse = 0.18
			if fx:
				fx.twinkle(player_pos + Vector2(0, -40))
				fx.twinkle(player_pos + Vector2(0, -40))
			AudioDirector.play("coin", 0.04, rng.randf_range(0.96, 1.08))
			coins.remove_at(i)

func _publish_bars() -> void:
	Game.boss_bar = {}
	Game.elite_bars = []
	for f in live:
		if not f.alive:
			continue
		if f.boss:
			Game.boss_bar = {"name": str(ContentDB.kind(f.kind).get("name", "Boss")), "hp": f.hp, "max_hp": f.max_hp, "phase": int(f.bb.get("ph", f.pattern)), "marks": brain.phase_marks(str(f.kind)) if f.ai == "brain" else []}
		elif (f.kind == "elite" or f.affix != "") and Game.elite_bars.size() < 3:
			var nm = "Elite" if f.affix == "" else "%s %s" % [str(ContentDB.affix(f.affix).get("name", "")), str(ContentDB.kind(f.kind).get("name", ""))]
			Game.elite_bars.append({"name": nm, "hp": f.hp, "max_hp": f.max_hp, "color": str(ContentDB.affix(f.affix).get("color", "")) if f.affix != "" else ""})

func _sync_sprites() -> void:
	while sprites.size() < live.size():
		var s := Sprite2D.new()
		s.centered = true
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		s.z_index = 1
		# Each foe owns a motion material (pixel squash/lean/pop + hit flash).
		var m := ShaderMaterial.new()
		m.shader = MOTION_SHADER
		m.set_shader_parameter("pad", 1.0)
		s.material = m
		add_child(s)
		sprites.append(s)
		sprite_state.append([Vector4i(-1, -1, -1, -1), -1.0, Color(0, 0, 0, 0)])
	for i in sprites.size():
		var s: Sprite2D = sprites[i]
		if i >= live.size() or not live[i].alive:
			if s.visible:
				s.visible = false
			continue
		var f: Foe = live[i]
		var kind: String = f.kind
		var tex = ArtBank.foe_frame(kind, vis_time + float(f.uid) * 0.17)
		if tex == null:
			s.visible = false
			continue
		s.visible = true
		if s.texture != tex:
			s.texture = tex
		# Bosses draw above the Void's darkness; you always see who you fight.
		var want_z = 6 if f.boss else 1
		if s.z_index != want_z:
			s.z_index = want_z
		var px = float(ArtBank.foe_scale(kind))
		var m = foe_pose(f, vis_time)
		var at = (f.pos / 3.0).round() * 3.0
		var spos = at + Vector2(0, float(m.hop) * px - px * 2.0)
		if f.intro > 0.0:
			spos.y -= round(f.intro * 36.0)
		s.position = spos
		s.flip_h = player_pos.x < f.pos.x
		# Push shader uniforms only when they change (they rarely do between
		# frames), with StringName keys.
		var hf = SpawnPop.hit_flash(f.flash, FOE_FLASH)
		var lean = float(m.lean) * (-1.0 if s.flip_h else 1.0)
		var key = Vector4i(int(px), int(m.squash), int(m.widen), int(lean))
		var st: Array = sprite_state[i]
		if st[0] != key:
			st[0] = key
			var mat: ShaderMaterial = s.material
			mat.set_shader_parameter(&"art_px", px)
			mat.set_shader_parameter(&"squash", float(m.squash))
			mat.set_shader_parameter(&"widen", float(m.widen))
			mat.set_shader_parameter(&"lean", lean)
		if st[1] != hf[0] or st[2] != hf[1]:
			st[1] = hf[0]
			st[2] = hf[1]
			var mat2: ShaderMaterial = s.material
			mat2.set_shader_parameter(&"flash", hf[0])
			mat2.set_shader_parameter(&"flash_color", hf[1])
		var mod = Color.WHITE
		if f.ai == "burrower" and f.immune:
			s.visible = false
			continue
		if f.flash <= 0.0:
			if f.stun > 0.0:
				mod = Color(1.15, 1.05, 0.7, 1)
			elif f.slow_t > 0.0:
				mod = Color(0.75, 0.85, 1.15, 1)
		if f.immune:
			mod.a = 0.32
		if s.modulate != mod:
			s.modulate = mod

const FOE_FLASH := 0.1
const MOTION_SHADER := preload("res://shaders/actor.gdshader")

## Whole-art-pixel pose for a single-frame foe: hop (art px, negative = up),
## squash/widen and lean (screen space). Spawn pop, hit squash and walk bounce.
static func foe_pose(f, t: float) -> Dictionary:
	var m = {"squash": 0, "widen": 0, "lean": 0, "hop": 0}
	var big = f.boss
	var step_rate = 3.0 if big else 5.0
	if f.stun <= 0.0:
		if int((t + float(f.uid) * 0.37) * step_rate) % 2 == 0:
			m.hop = -1
			m.squash = 1
		else:
			m.squash = -1 if not big else 0
			m.widen = 1 if not big else 0
		if (f.kind == "fast" and f.charge_phase == 1) or (f.st == 1 and (f.ai == "ram" or f.ai == "harpy" or f.ai == "exploder")):
			# wind-up: crouched and trembling
			m.hop = -int(t * 30.0) % 2
			m.squash = -1
			m.widen = 1
		if absf(f.vx) > 30.0:
			m.lean = 1 if f.vx > 0.0 else -1
	if f.flash > 0.0:
		m.squash = -1
		m.widen = 1
	var pop = SpawnPop.spawn_pop(f.age)
	if pop != 0:
		m.squash = pop
		m.widen = pop
		m.hop = 0
	return m

## Separation is solved once per frame for every pair, sorted by x so pairs
## too far apart on x are never looked at (sweep and prune), with squared distances
## and a sqrt only for pairs that actually overlap.
var sep_order: Array = []

static func _by_x(a, b) -> bool:
	return a.pos.x < b.pos.x

func _build_sep() -> void:
	sep_order.clear()
	var max_r := 0.0
	for f in live:
		f.sep = Vector2.ZERO
		if f.alive:
			sep_order.append(f)
			max_r = maxf(max_r, f.radius)
	if sep_order.size() < 2:
		return
	sep_order.sort_custom(_by_x)
	var n := sep_order.size()
	for i in n:
		var a: Foe = sep_order[i]
		var reach := (a.radius + max_r) * 0.72
		var ax := a.pos.x
		for j in range(i + 1, n):
			var b: Foe = sep_order[j]
			if b.pos.x - ax >= reach:
				break
			var need := (a.radius + b.radius) * 0.72
			var d: Vector2 = a.pos - b.pos
			var dsq := d.length_squared()
			if dsq < need * need and dsq > 0.01:
				var dist := sqrt(dsq)
				var push: Vector2 = d * ((need - dist) * 6.0 / dist)
				a.sep += push
				b.sep -= push

func _sep(f) -> Vector2:
	return f.sep

func _contacts() -> void:
	if Game.phase != Game.Phase.PLAY:
		return
	# Walk backwards rather than copying the list; thorns can slay
	# (and remove) the foe being looked at, which a reverse walk tolerates.
	for idx in range(live.size() - 1, -1, -1):
		if idx >= live.size():
			continue
		var f = live[idx]
		if not f.alive or f.stun > 0.0 or f.immune:
			continue
		if f.pos.distance_to(player_pos) <= f.radius + player_radius:
			if f.contact_cd > 0.0:
				continue
			if Game.try_hurt(int(f.contact), str(f.death)):
				f.contact_cd = 0.62
				if f.affix == "vampiric":
					f.hp = mini(f.max_hp, f.hp + maxi(1, int(f.max_hp * 0.3)))
				Game.add_trauma(0.28)
				var thorn = int(Game.stats.get("thorn", 0))
				if thorn > 0:
					hurt_foe(f, thorn, player_pos)

func _bolts(dt: float) -> void:
	var rect = Game.arena_rect.grow(30)
	for i in range(bolts.size() - 1, -1, -1):
		var b = bolts[i]
		if not b.alive:
			bolts.remove_at(i)
			continue
		b.p += b.v * dt
		if b.p.distance_to(player_pos) <= player_radius + 8.0:
			if Game.try_hurt(int(b.d), str(b.cause)):
				Game.add_trauma(0.22)
			bolts.remove_at(i)
			continue
		if not rect.has_point(b.p):
			bolts.remove_at(i)

func _dash_ring(center: Vector2, radius: float, col: Color, dash: float = 18.0, size: float = 6.0) -> void:
	# A ring of art-pixel squares: reads as pixel art and stays light on the eye.
	var n = maxi(10, int(TAU * radius / dash))
	for k in n:
		var a = TAU * float(k) / float(n)
		var p = center + Vector2(cos(a), sin(a)) * radius
		p = (p / 3.0).round() * 3.0
		_ci.draw_rect(Rect2(p - Vector2(size, size) * 0.5, Vector2(size, size)), col)

func _draw() -> void:
	var p0 = PerfProbe.begin()
	_draw_body()
	PerfProbe.end("draw_wave", p0)

func _draw_body() -> void:
	var shadow = ArtBank.prop("shadow")
	for f in live:
		if f.alive and shadow != null and not (f.ai == "burrower" and f.immune):
			var px = float(ArtBank.foe_scale(str(f.kind)))
			# One soft blob per foe at the foe's own art scale, under everything.
			var w = float(shadow.get_width()) * px
			var h = float(shadow.get_height()) * px
			var foot = (f.pos / 3.0).round() * 3.0 + Vector2(0, px * 5.5)
			if f.intro > 0.0:
				w *= 0.6
			draw_texture_rect(shadow, Rect2(foot - Vector2(w * 0.5, h * 0.5), Vector2(w, h)), false)
	var coin_tex = ArtBank.prop("coin_px")
	for c in coins:
		var cp: Vector2 = (c.pos / 3.0).round() * 3.0
		var bob = 0.0 if bool(c.get("pull", false)) else -6.0 * float(int((vis_time + cp.x * 0.01) * 3.0) % 2)
		if shadow != null:
			draw_texture_rect(shadow, Rect2(cp + Vector2(-18, 12), Vector2(36, 15)), false)
		if coin_tex != null:
			draw_texture_rect(coin_tex, Rect2(cp - Vector2(18, 18) + Vector2(0, bob), Vector2(36, 36)), false)
		else:
			draw_rect(Rect2(cp - Vector2(12, 12), Vector2(24, 24)), Palette.GOLD)

func _draw_foe(f) -> void:
	var col = Palette.BLOOD
	match f.kind:
		"fast":
			col = Palette.FAST
		"tank":
			col = Palette.TANK
		"ranged":
			col = Palette.RANGED
		"boss":
			col = Color("24161c")
	if f.flash > 0.0:
		col = Color.WHITE
	if f.stun > 0.0:
		col = col.lerp(Palette.GOLD, 0.45)
	var has_sprite = ArtBank.foe(str(f.kind)) != null
	if has_sprite:
		pass
	elif f.kind == "fast":
		var dir = (player_pos - f.pos).normalized()
		var side = Vector2(-dir.y, dir.x)
		_ci.draw_colored_polygon(PackedVector2Array([
			f.pos + dir * f.radius,
			f.pos - dir * f.radius * 0.8 + side * f.radius * 0.55,
			f.pos - dir * f.radius * 0.5,
			f.pos - dir * f.radius * 0.8 - side * f.radius * 0.55,
		]), col)
	elif f.kind == "tank":
		_ci.draw_rect(Rect2(f.pos - Vector2(f.radius, f.radius * 0.72), Vector2(f.radius * 2.0, f.radius * 1.44)), col)
		_ci.draw_rect(Rect2(f.pos - Vector2(f.radius, f.radius * 0.72), Vector2(f.radius * 2.0, f.radius * 1.44)), Palette.STEEL_DIM, false, 3.0)
	elif f.kind == "boss":
		_draw_boss(f, col)
	else:
		_ci.draw_circle(f.pos, f.radius, col)
		_ci.draw_arc(f.pos, f.radius, 0, TAU, 20, Color(Palette.ASH, 0.35), 2.0)
	if not has_sprite and f.kind != "boss" and f.kind != "tank":
		_ci.draw_circle(f.pos + Vector2(0, -4), 3.2, Palette.EMBER if f.flash <= 0.0 else Palette.BLOOD)
	if f.kind == "ranged" and f.wind > 0.0:
		var t = 1.0 - f.wind / max(0.01, f.windup)
		var to = player_pos - f.pos
		var n = int(to.length() / 30.0)
		for k in n:
			if k % 2 == 1:
				continue
			var p = (f.pos + to * (float(k) / float(max(1, n))) / 3.0).round() * 3.0
			_ci.draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color("d176d0", 0.25 + 0.6 * t))
	if f.kind == "fast" and f.charge_phase == 1:
		for k in 4:
			var p2 = (f.pos + f.charge_dir * (40.0 + 26.0 * k)) / 3.0
			p2 = p2.round() * 3.0
			_ci.draw_rect(Rect2(p2 - Vector2(6, 6), Vector2(12, 12)), Color(Palette.EMBER, 0.9 - 0.18 * k))
	if f.kind == "elite" and f.elite_wind > 0.0:
		var t2 = 1.0 - f.elite_wind / 0.42
		_ci.draw_circle(f.elite_pos, f.shock_r, Color(Palette.GOLD, 0.08 + 0.12 * t2))
		_dash_ring(f.elite_pos, f.shock_r, Color(Palette.GOLD, 0.85))
	if f.kind == "cinder" and f.sweep_on:
		var a0 = f.sweep_angle - 0.42
		_ci.draw_arc(f.pos, f.radius + 200.0, a0, a0 + 0.84, 12, Color(Palette.EMBER, 0.85), 12.0, false)
		_ci.draw_arc(f.pos, f.radius + 180.0, a0, a0 + 0.84, 12, Color(Color("fee761"), 0.6), 6.0, false)
	if f.kind == "boss" and f.erupt_phase > 0:
		var lock = f.erupt_phase == 2
		var pulse = 0.5 + 0.5 * sin(vis_time * 18.0)
		_ci.draw_circle(f.erupt_pos, f.erupt_r, Color(Palette.EMBER, (0.22 if lock else 0.08) + 0.06 * pulse))
		_dash_ring(f.erupt_pos, f.erupt_r, Color(Palette.EMBER, 0.95 if lock else 0.55), 18.0, 6.0 if not lock else 9.0)
		_ci.draw_rect(Rect2(f.erupt_pos - Vector2(6, 6), Vector2(12, 12)), Color(Palette.EMBER, 0.9))

func _draw_boss(f, col: Color) -> void:
	var pts = PackedVector2Array()
	var n = 8
	for i in n:
		var a = TAU * float(i) / float(n) + vis_time * 0.15
		var crack = 1.0
		if i % 2 == 0:
			crack = lerpf(0.78, 1.0, float(f.hp) / float(max(1, f.max_hp)))
		pts.append(f.pos + Vector2(cos(a), sin(a)) * f.radius * crack)
	_ci.draw_colored_polygon(pts, col)
	_ci.draw_arc(f.pos, f.radius * 0.42, 0, TAU, 24, Color(Palette.EMBER, 0.5 + 0.5 * sin(vis_time * 4.0)), 4.0)
	var cracks = 1.0 - float(f.hp) / float(max(1, f.max_hp))
	if cracks > 0.15:
		_ci.draw_line(f.pos + Vector2(-20, -10), f.pos + Vector2(18, 22), Color(Palette.EMBER, cracks), 3.0)
		_ci.draw_line(f.pos + Vector2(16, -18), f.pos + Vector2(-8, 20), Color(Palette.EMBER, cracks), 2.0)

# ---------------------------------------------------------------------------
# Passive effects on hit and on kill (burn, chill, shatter, static, execute,
# ambush, frenzy, leech, permafrost). Secondary damage from these never procs again.
var in_passive := false
var in_pop := false
var hit_count := 0
var burns: Dictionary = {}
const BURN_TIME := 2.0
const BURN_TICK := 0.5

func _passive_amount(foe, amount: int) -> int:
	var st: Dictionary = Game.stats
	var add = 0
	if float(st.get("ambush", 0.0)) > 0.0 and foe.hp >= foe.max_hp:
		add += int(st.ambush)
	if float(st.get("shatter", 0.0)) > 0.0 and foe.stun > 0.0:
		add += int(st.shatter)
	var out = amount + add
	var fr = float(st.get("frenzy", 0.0))
	if fr > 0.0 and Game.hp * 2 <= Game.max_hp:
		out = int(ceil(float(out) * (1.0 + fr)))
	return out

func _passive_hit(foe, from: Vector2) -> void:
	var st: Dictionary = Game.stats
	hit_count += 1
	if foe.hp > 0:
		var ex = float(st.get("execute", 0.0))
		if ex > 0.0 and not foe.boss and float(foe.hp) <= float(foe.max_hp) * ex:
			foe.hp = 0
			if fx:
				fx.label(foe.pos + Vector2(0, -foe.radius - 40.0), "EXECUTE", Color("d176d0"))
			return
	if float(st.get("burn", 0.0)) > 0.0:
		var b = burns.get(foe.uid, null)
		if b == null:
			burns[foe.uid] = {"foe": foe, "t": BURN_TIME, "k": BURN_TICK}
		else:
			b.t = BURN_TIME
	var ch = float(st.get("chill", 0.0))
	if ch > 0.0:
		apply_status(foe, 0.0, ch)
	var fe = int(st.get("freeze_every", 0))
	if fe > 0 and hit_count % fe == 0 and not foe.boss and foe.hp > 0:
		apply_status(foe, 0.4, 0.8)
		if fx:
			fx.ring(foe.pos, foe.radius + 20.0, Color("9bd4ff"))
	var se = int(st.get("static_every", 0))
	if se > 0 and hit_count % se == 0:
		_static_arc(foe, int(st.get("static_jumps", 1)), int(st.get("static_dmg", 2)))

func _static_arc(src, jumps: int, dmg: int) -> void:
	var picked: Array = []
	var from: Vector2 = src.pos
	for _j in jumps:
		var nxt = nearest(from, 200.0, picked + [src])
		if nxt == null:
			break
		picked.append(nxt)
		from = nxt.pos
	var prev: Vector2 = src.pos
	in_passive = true
	for f in picked:
		if fx:
			fx.seam(prev, f.pos)
		hurt_foe(f, Game.outgoing_damage(dmg, false), prev)
		prev = f.pos
	in_passive = false

func _passive_kill(foe) -> void:
	var st: Dictionary = Game.stats
	var lp = int(st.get("leech_per", 0))
	if lp > 0 and Game.kills > 0 and (Game.kills + 1) % lp == 0 and Game.hp < Game.max_hp:
		Game.hp += 1
		if fx:
			fx.label(player_pos + Vector2(0, -120), "+1", Color("ff6b6b"))
	if burns.has(foe.uid):
		burns.erase(foe.uid)
		if in_pop:
			return
		var spread = float(st.get("burn_spread", 0.0)) > 0.0
		var pop = float(st.get("burn_pop", 0.0)) > 0.0
		if not spread and not pop:
			return
		var near_foes: Array = []
		for f in live:
			if f != foe and f.alive and f.pos.distance_to(foe.pos) <= 100.0 + f.radius:
				near_foes.append(f)
		var was = in_passive
		in_passive = true
		in_pop = true
		if pop:
			for f in near_foes:
				hurt_foe(f, Game.outgoing_damage(2, false), foe.pos)
			if fx:
				fx.ring(foe.pos, 100.0, Color("e84537"))
		in_pop = false
		in_passive = was
		if spread:
			for f in near_foes:
				if f.alive and not burns.has(f.uid):
					burns[f.uid] = {"foe": f, "t": BURN_TIME, "k": BURN_TICK}
					break

func _tick_burns(dt: float) -> void:
	if burns.is_empty():
		return
	var dmg = int(Game.stats.get("burn_dmg", 1))
	var done: Array = []
	var due: Array = []
	for uid in burns:
		var b = burns[uid]
		var f = b.foe
		if f == null or not f.alive or f.uid != uid:
			done.append(uid)
			continue
		b.t = float(b.t) - dt
		b.k = float(b.k) - dt
		if float(b.k) <= 0.0:
			b.k = BURN_TICK
			due.append(f)
		if float(b.t) <= 0.0:
			done.append(uid)
	for uid in done:
		burns.erase(uid)
	in_passive = true
	for f in due:
		if fx and not Game.soak and rng.randf() < 0.5:
			fx.burst(f.pos + Vector2(0, -20), Color("e84537"), 1)
		hurt_foe(f, maxi(1, dmg), f.pos)
	in_passive = false
