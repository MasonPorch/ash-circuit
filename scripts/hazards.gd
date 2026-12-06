extends Node2D

## Stage hazards and ground effects. Every hazard that can hurt shows its ring
## first (at least 0.9 s for the world ones), and foes standing under falling stones,
## lava and bombs take the hit too. Ice and poison pools are fixed per spot of the field
## (hashed from the grid cell), so the same place always has the same ground.

const SpawnMath = preload("res://scripts/spawn_math.gd")
const CELL := 640.0
const PX := 6.0

var wave: Node = null
var fx: Node = null
var rng := RandomNumberGenerator.new()
var blasts: Array = []
var lobs: Array = []
var patches: Array = []
var timer := 2.0
var vis_time := 0.0
var top: Node2D
var player_pos := Vector2.ZERO
var poison_acc := 0.0
var molten_acc := 0.0
var ground_mult := 1.0
var on_ice := false
var hazard_id := ""
var level := 0
var kind_stage := -1
## counters for tests and the sweep
var fired := 0
var hits := 0

func _ready() -> void:
	rng.randomize()
	z_index = -1
	top = Node2D.new()
	top.name = "HazardTop"
	top.z_index = 7
	top.z_as_relative = false
	top.draw.connect(_draw_top)
	add_child(top)

func clear_all() -> void:
	blasts.clear()
	lobs.clear()
	patches.clear()
	timer = 2.5
	poison_acc = 0.0
	molten_acc = 0.0
	ground_mult = 1.0
	on_ice = false
	Game.move_mult = 1.0
	Game.on_ice = false
	queue_redraw()
	top.queue_redraw()

static func hazard_for(stage_id: int) -> Dictionary:
	var b: Dictionary = ContentDB.biome_for_stage(stage_id)
	if b.is_empty():
		return {"id": "", "level": 0}
	if stage_id < int(b.get("hazard_from", 1)):
		return {"id": "", "level": 0}
	return {"id": str(b.get("hazard", "")), "level": clampi(stage_id - int(b.get("first", 1)), 0, 9)}

func _sync_stage() -> void:
	if kind_stage == Game.stage_id:
		return
	kind_stage = Game.stage_id
	var h = hazard_for(Game.stage_id)
	hazard_id = str(h.id)
	level = int(h.level)

# ---------------------------------------------------------------- spawning API
func blast(at: Vector2, r: float, delay: float, dmg: int, cause: String, foe_dmg: int = 0, style: String = "ember") -> void:
	blasts.append({"p": at, "r": r, "t": 0.0, "delay": delay, "dmg": dmg, "cause": cause, "foe": foe_dmg, "style": style})
	fired += 1

func lob(from: Vector2, to: Vector2, flight: float, kind: String, params: Dictionary) -> void:
	to = SpawnMath.fit_in_field(to, Vector2(40, 40))
	lobs.append({"a": from, "b": to, "t": 0.0, "dur": maxf(0.5, flight), "kind": kind, "params": params})

func patch(at: Vector2, r: float, life: float, kind: String) -> void:
	if patches.size() >= 48:
		patches.pop_front()
	patches.append({"p": at, "r": r, "life": life, "max": life, "kind": kind})

# ---------------------------------------------------------------- fixed ground (ice, poison)
static func _hash(x: int, y: int) -> int:
	var n = x * 374761393 + y * 668265263 + 1013904223
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return absi(n)

## The fixed pool in grid cell (cx, cy), if any: {"p", "r", "kind"}.
static func ground_at(cx: int, cy: int, kind: String, stage_id: int) -> Dictionary:
	if kind != "ice" and kind != "poison":
		return {}
	var h = _hash(cx * 31 + 7, cy * 17 + 3)
	var chance = 58 if kind == "ice" else 46
	if h % 100 >= chance:
		return {}
	var r = (140.0 + float((h >> 8) % 120)) if kind == "ice" else (82.0 + float((h >> 8) % 60))
	var p = Vector2((float(cx) + 0.2 + float((h >> 12) % 60) / 100.0) * CELL, (float(cy) + 0.2 + float((h >> 18) % 60) / 100.0) * CELL)
	p = (p / PX).floor() * PX
	var field = SpawnMath.field_rect().grow(-140.0)
	if not field.has_point(p):
		return {}
	# the start of the stage stays clear
	if p.distance_to(SpawnMath.stage_anchor(stage_id)) < r + 260.0:
		return {}
	return {"p": p, "r": r, "kind": kind}

func ground_near(pos: Vector2) -> Array:
	var out: Array = []
	if hazard_id != "ice" and hazard_id != "poison":
		return out
	var cx = int(floor(pos.x / CELL))
	var cy = int(floor(pos.y / CELL))
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var g = ground_at(cx + dx, cy + dy, hazard_id, Game.stage_id)
			if not g.is_empty():
				out.append(g)
	return out

# ---------------------------------------------------------------- tick
func tick(dt: float, ppos: Vector2) -> void:
	vis_time += dt
	player_pos = ppos
	_sync_stage()
	if Game.phase != Game.Phase.PLAY:
		Game.move_mult = 1.0
		Game.on_ice = false
		queue_redraw()
		top.queue_redraw()
		return
	_world_hazards(dt)
	_tick_lobs(dt)
	_tick_blasts(dt)
	_tick_ground(dt)
	var aura = 1.0
	if wave != null:
		aura = float(wave.aura_mult)
	Game.move_mult = clampf(aura * ground_mult, 0.4, 1.0)
	Game.on_ice = on_ice
	if not Game.soak:
		queue_redraw()
		top.queue_redraw()

func _near_player(min_d: float, max_d: float) -> Vector2:
	var a = rng.randf() * TAU
	var d = rng.randf_range(min_d, max_d)
	return SpawnMath.fit_in_field(player_pos + Vector2(cos(a), sin(a)) * d, Vector2(80, 80))

func _world_hazards(dt: float) -> void:
	if hazard_id == "" or Game.time_alive < 3.0:
		return
	var rate = 0.4 if Game.boss_alive else 1.0  # calmer under a boss so its telegraphs read
	timer -= dt * rate
	if timer > 0.0:
		return
	var lead = Vector2.ZERO
	if wave != null and wave.travel_dir.length() > 0.2:
		lead = wave.travel_dir * 110.0
	match hazard_id:
		"risen":
			timer = maxf(6.0, 11.0 - 0.5 * level)
			if Game.boss_alive:
				return
			for k in 1 + int(level / 4):
				blast(_near_player(200.0, 380.0), 46.0, 1.1, 0, "", 0, "risen")
		"lava":
			timer = maxf(2.2, 3.4 - 0.12 * level)
			for k in 1 + int(level / 4):
				var at = _near_player(90.0, 380.0)
				if k == 0 and level >= 3 and not Game.boss_alive:
					at = SpawnMath.fit_in_field(player_pos + lead + Vector2(rng.randf_range(-60, 60), rng.randf_range(-60, 60)), Vector2(80, 80))
				blast(at, 70.0, 1.2, 1, "Caught in a lava crack", 3, "lava")
		"rocks":
			timer = maxf(1.35, 1.9 - 0.06 * level)
			var at2 = SpawnMath.fit_in_field(player_pos + lead + Vector2(rng.randf_range(-160, 160), rng.randf_range(-160, 160)), Vector2(80, 80))
			blast(at2, 60.0, 1.15, 1, "Hit by a falling stone", 4, "rock")
		_:
			timer = 9999.0

func _tick_lobs(dt: float) -> void:
	for i in range(lobs.size() - 1, -1, -1):
		var l = lobs[i]
		l.t = float(l.t) + dt
		if float(l.t) >= float(l.dur):
			var prm: Dictionary = l.params
			if str(l.kind) == "bomb":
				blast(l.b, float(prm.get("r", 84)), 0.12, int(prm.get("dmg", 1)), str(prm.get("cause", "Blown up")), 2, "bomb")
			elif str(l.kind) == "web":
				patch(l.b, float(prm.get("r", 92)), float(prm.get("life", 4.5)), "web")
				if fx:
					fx.poof(l.b, 5.0)
			elif str(l.kind) == "pool":
				# Boss lobs leave a lingering patch (poison, ice or molten ground).
				patch(l.b, float(prm.get("r", 100)), float(prm.get("life", 5.0)), str(prm.get("patch", "poison")))
				if fx:
					fx.poof(l.b, 5.0)
			lobs.remove_at(i)

func _tick_blasts(dt: float) -> void:
	for i in range(blasts.size() - 1, -1, -1):
		var b = blasts[i]
		b.t = float(b.t) + dt
		if float(b.t) < float(b.delay):
			continue
		var at: Vector2 = b.p
		var r = float(b.r)
		if str(b.style) == "risen":
			if wave != null and wave.live.size() < Game.spawn_cap() + 2 and not Game.boss_alive:
				var foe = wave.pool.pop_back() if wave.pool.size() else wave._new_foe()
				wave._activate(foe, "basic", at)
				wave.live.append(foe)
			if fx:
				fx.poof(at, 6.0)
				fx.burst(at, Color("763b36"), 4)
		else:
			if int(b.dmg) > 0 and player_pos.distance_to(at) <= r + 30.0:
				if Game.try_hurt(int(b.dmg), str(b.cause)):
					hits += 1
			if int(b.foe) > 0 and wave != null:
				for f in wave.live_snapshot():
					if f.alive and not f.boss and f.pos.distance_to(at) <= r + f.radius * 0.5:
						wave.hurt_foe(f, int(b.foe), at)
			if fx:
				var col: Color = Palette.EMBER if str(b.style) != "rock" else Color("c0cbdc")
				if str(b.style) != "rock" and STYLE_COLORS.has(str(b.style)):
					col = STYLE_COLORS[str(b.style)]
				fx.ring(at, r, col)
				fx.burst(at, col, 5)
			Game.add_trauma(0.22 if str(b.style) != "ember" else 0.3)
			AudioDirector.play("slam", 0.06, 1.2 if str(b.style) == "rock" else 1.0)
		blasts.remove_at(i)

func _tick_ground(dt: float) -> void:
	ground_mult = 1.0
	on_ice = false
	var in_poison = false
	var in_molten = false
	for i in range(patches.size() - 1, -1, -1):
		var p = patches[i]
		p.life = float(p.life) - dt
		if float(p.life) <= 0.0:
			patches.remove_at(i)
			continue
		if player_pos.distance_to(p.p) <= float(p.r) + 10.0:
			match str(p.kind):
				"web":
					ground_mult = minf(ground_mult, 0.55)
				"poison":
					in_poison = true
				"molten":
					in_molten = true
				"ice":
					on_ice = true
	for g in ground_near(player_pos):
		if player_pos.distance_to(g.p) <= float(g.r):
			if str(g.kind) == "ice":
				on_ice = true
			elif str(g.kind) == "poison":
				in_poison = true
	if in_poison:
		poison_acc += dt
		if poison_acc >= 0.7:
			if Game.try_hurt(1, "Poisoned in the bog"):
				hits += 1
			poison_acc = -0.7
	else:
		poison_acc = maxf(0.0, poison_acc - dt * 2.0)
	if in_molten:
		molten_acc += dt
		if molten_acc >= 0.4:
			if Game.try_hurt(1, "Burned on molten ground"):
				hits += 1
			molten_acc = -0.6
	else:
		molten_acc = maxf(0.0, molten_acc - dt * 2.0)

# ---------------------------------------------------------------- drawing
## A disc built from art-pixel rows, so ground effects read as pixel art.
func pix_disc(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var rows = int(r / PX)
	var base = (c / PX).floor() * PX
	for k in range(-rows, rows + 1):
		var y = float(k) * PX
		var half = floor(sqrt(maxf(0.0, r * r - y * y)) / PX) * PX
		if half <= 0.0:
			continue
		ci.draw_rect(Rect2(base + Vector2(-half, y), Vector2(half * 2.0, PX)), col)

func _ring(ci: CanvasItem, c: Vector2, r: float, col: Color, size: float = 6.0) -> void:
	var n = maxi(10, int(TAU * r / 18.0))
	for k in n:
		var a = TAU * float(k) / float(n)
		var p = ((c + Vector2(cos(a), sin(a)) * r) / 3.0).round() * 3.0
		ci.draw_rect(Rect2(p - Vector2(size, size) * 0.5, Vector2(size, size)), col)

const PATCH_COLORS := {
	"web": [Color(0.86, 0.84, 0.94, 0.22), Color(0.92, 0.9, 1.0, 0.55)],
	"poison": [Color(0.35, 0.7, 0.22, 0.32), Color(0.62, 0.9, 0.3, 0.6)],
	"molten": [Color(0.9, 0.35, 0.12, 0.3), Color(1.0, 0.7, 0.2, 0.6)],
	"ice": [Color(0.75, 0.9, 1.0, 0.3), Color(0.92, 0.97, 1.0, 0.6)],
}

## Ring colours of boss blasts by style (the default is ember).
const STYLE_COLORS := {
	"rock": Color("e8f4ff"), "risen": Color("d2c0e8"), "bomb": Color("fee761"),
	"gold": Color("fee761"), "storm": Color("8ef0ff"), "frost": Color("bfe6ff"),
	"poison": Color("a8d860"), "void": Color("c0a8f0"),
}

func _draw() -> void:
	if Game.soak:
		return
	var p0 = PerfProbe.begin()
	for p in patches:
		var cols: Array = PATCH_COLORS.get(str(p.kind), PATCH_COLORS.web)
		var fade = clampf(float(p.life) / 0.6, 0.0, 1.0)
		var c0: Color = cols[0]
		var c1: Color = cols[1]
		pix_disc(self, p.p, float(p.r), Color(c0, c0.a * fade))
		if str(p.kind) == "web":
			for k in 4:
				var a = float(k) * PI / 4.0
				var d = Vector2(cos(a), sin(a)) * float(p.r)
				draw_line(p.p - d, p.p + d, Color(c1, c1.a * fade), 3.0)
		else:
			var bub = int(vis_time * 3.0 + float(p.p.x)) % 3
			draw_rect(Rect2((p.p + Vector2(-18 + bub * 12, -6)).floor(), Vector2(6, 6)), Color(c1, c1.a * fade))
	for b in blasts:
		var t = clampf(float(b.t) / maxf(0.01, float(b.delay)), 0.0, 1.0)
		match str(b.style):
			"lava":
				var base = (Vector2(b.p) / PX).floor() * PX
				for k in 5:
					var off = Vector2(-30 + k * 12, (k % 2) * 6 - 3)
					draw_rect(Rect2(base + off, Vector2(12, 6)), Color(1.0, 0.35 + 0.4 * t, 0.1, 0.4 + 0.5 * t))
			"risen":
				var hand = (Vector2(b.p) / PX).floor() * PX
				draw_rect(Rect2(hand + Vector2(-18, -6), Vector2(36, 12)), Color(0.24, 0.13, 0.13, 0.5 + 0.4 * t))
			"rock":
				var w = float(b.r) * (0.4 + 0.6 * t)
				pix_disc(self, b.p, w, Color(0.05, 0.03, 0.05, 0.25 + 0.35 * t))
	PerfProbe.end("draw_hazards", p0)

func _draw_top() -> void:
	if Game.soak:
		return
	for b in blasts:
		var t = clampf(float(b.t) / maxf(0.01, float(b.delay)), 0.0, 1.0)
		var col: Color = STYLE_COLORS.get(str(b.style), Palette.EMBER)
		var pulse = 0.5 + 0.5 * sin(vis_time * 18.0)
		_ring(top, b.p, float(b.r), Color(col, 0.55 + 0.4 * t * pulse), 6.0 if t < 0.7 else 9.0)
		if str(b.style) == "rock":
			var tex = ArtBank.prop("rock")
			if tex != null:
				var fall = (1.0 - t) * 520.0
				var at = (Vector2(b.p) + Vector2(0, -fall) - Vector2(48, 60)) / 3.0
				top.draw_texture_rect(tex, Rect2(at.round() * 3.0, Vector2(96, 96)), false)
	for l in lobs:
		var t2 = clampf(float(l.t) / float(l.dur), 0.0, 1.0)
		var a: Vector2 = l.a
		var b2: Vector2 = l.b
		var p = a.lerp(b2, t2) + Vector2(0, -sin(t2 * PI) * 220.0)
		var prm: Dictionary = l.params
		var r = float(prm.get("r", 84))
		var col2 = Color("fee761") if str(l.kind) == "bomb" else Color("e8e4f8")
		if str(l.kind) == "pool":
			col2 = Color(PATCH_COLORS.get(str(prm.get("patch", "poison")), PATCH_COLORS.web)[1], 1.0)
		_ring(top, b2, r, Color(col2, 0.45 + 0.45 * t2), 6.0)
		if str(l.kind) == "bomb":
			var tex2 = ArtBank.prop("bomb")
			if tex2 != null:
				top.draw_texture_rect(tex2, Rect2(((p - Vector2(32, 32)) / 3.0).round() * 3.0, Vector2(64, 64)), false)
		else:
			pix_disc(top, p, 18.0, Color(0.92, 0.9, 1.0, 0.85))
