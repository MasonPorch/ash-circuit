extends Node2D

const SpawnMath = preload("res://scripts/spawn_math.gd")

var wave: Node = null
var fx: Node = null
var orbit_angle = 0.0
var hit_cd: Dictionary = {}
var hammer_t = 0.45
var hammer_show = 0.0
var echo_t = -1.0
var chain_t = 0.35
var lance_t = 0.22
var reprise_armed = false
var bolts: Array = []
var shots: Array = []
var fan_t = 0.2
var field_t = 0.3
var burst_t = 0.6
var fan_show = 0.0
var burst_show = 0.0
var trail: Array = []
var trail_life = 0.0
var trail_hit: Dictionary = {}
var rng = RandomNumberGenerator.new()
## Aim for the directional weapons (hammer, lance thrust, fan, pike). They turn toward the
## best nearby target instead of the way you walk, so kiting away from a crowd still hits it.
var aim := Vector2.UP
## Weapons.
var boom_t = 0.3
var booms: Array = []
var xbow_t = 0.2
var bomb_t = 0.4
var bombs: Array = []
var frost_t = 0.5
var frost_show = 0.0
var flame_t = 0.2
var totem_t = 0.2
var totems: Array = []
var scythe_t = 0.4
var sweep_left = 0.0
var sweep_a = 0.0
var sweep_hit: Dictionary = {}
var wolves: Array = []
var chakram_t = 0.25
var chakrams: Array = []
var glaive_t = 0.28
var glaive_show = 0.0
var glaive_echo_t = -1.0
var sentinel_t = 0.2
var meteor_t = 0.35
var meteors: Array = []

func _ready() -> void:
	rng.randomize()

func reset() -> void:
	orbit_angle = 0.0
	hit_cd.clear()
	hammer_t = 0.35
	hammer_show = 0.0
	echo_t = -1.0
	chain_t = 0.25
	lance_t = 0.15
	reprise_armed = false
	bolts.clear()
	shots.clear()
	fan_t = 0.2
	field_t = 0.25
	burst_t = 0.45
	fan_show = 0.0
	burst_show = 0.0
	trail.clear()
	trail_life = 0.0
	trail_hit.clear()
	boom_t = 0.3
	booms.clear()
	xbow_t = 0.2
	bomb_t = 0.4
	bombs.clear()
	frost_t = 0.5
	frost_show = 0.0
	flame_t = 0.2
	totem_t = 0.2
	totems.clear()
	scythe_t = 0.4
	sweep_left = 0.0
	sweep_hit.clear()
	wolves.clear()
	chakram_t = 0.25
	chakrams.clear()
	glaive_t = 0.28
	glaive_show = 0.0
	glaive_echo_t = -1.0
	sentinel_t = 0.2
	meteor_t = 0.35
	meteors.clear()

func notify_dash_point(pos: Vector2, dashing: bool) -> void:
	var trail_time = float(Game.stats.get("trail_time", 0.0))
	var trail_damage = float(Game.stats.get("trail_damage", 0.0))
	if dashing:
		if trail.is_empty() or trail.back().distance_to(pos) > 18.0:
			trail.append(pos)
			if fx and trail.size() > 1:
				fx.seam(trail[trail.size() - 2], pos)
		if trail_time > 0.0:
			trail_life = trail_time
	if not dashing and trail_damage <= 0.0 and trail_life <= 0.0:
		if trail.size() > 8:
			trail = trail.slice(trail.size() - 8)

func on_dash(a: Vector2, b: Vector2) -> void:
	if str(Game.weapon_id) == "lance":
		_cut_segment(a, b, float(Game.stats.lance_dash_width), int(Game.stats.lance_dash_damage), true)
	if float(Game.stats.get("reprise", 0.0)) > 0.0:
		reprise_armed = true
		lance_t = 0.0
	trail.clear()
	trail.append(a)
	trail.append(b)
	trail_life = float(Game.stats.get("trail_time", 0.0))
	if fx:
		fx.seam(a, b)

func tick(dt: float, player_pos: Vector2, facing: Vector2) -> void:
	if Game.phase != Game.Phase.PLAY:
		if Game.phase == Game.Phase.TITLE or Game.phase == Game.Phase.WEAPONS:
			orbit_angle += dt * 1.6
		if not Game.soak:
			queue_redraw()
		return
	_decay_cds(dt)
	if trail_life > 0.0:
		trail_life -= dt
		_damage_trail(player_pos)
		if trail_life <= 0.0:
			trail.clear()
			trail_hit.clear()
	for i in range(bolts.size() - 1, -1, -1):
		bolts[i].life -= dt
		if bolts[i].life <= 0.0:
			bolts.remove_at(i)
	_shots(dt)
	aim = aim_dir(player_pos, facing, _aim_range())
	match Game.weapon_id:
		"orbit":
			_orbit(dt, player_pos)
		"hammer":
			_hammer(dt, player_pos, aim)
		"chain":
			_chain(dt, player_pos)
		"lance":
			_lance(dt, player_pos, aim)
		"fan":
			_fan(dt, player_pos, aim)
		"pike":
			_pike(dt, player_pos, aim)
		"field":
			_field(dt, player_pos)
		"burst":
			_burst(dt, player_pos)
		"boomerang":
			_boomerang(dt, player_pos, aim)
		"crossbow":
			_crossbow(dt, player_pos)
		"bombs":
			_bombs(dt, player_pos)
		"frost":
			_frost(dt, player_pos)
		"flame":
			_flame(dt, player_pos)
		"totem":
			_totem(dt, player_pos)
		"scythe":
			_scythe(dt, player_pos)
		"wolves":
			_wolves(dt, player_pos)
		"chakram":
			_chakram(dt, player_pos)
		"glaive":
			_glaive(dt, player_pos, aim)
		"sentinel":
			_sentinel(dt, player_pos)
		"meteor":
			_meteor(dt, player_pos)
	_tick_booms(dt, player_pos)
	_tick_bombs(dt)
	_tick_totems(dt)
	_tick_chakrams(dt)
	_tick_meteors(dt)
	if not Game.soak:
		queue_redraw()

func _aim_range() -> float:
	match Game.weapon_id:
		"hammer":
			return float(Game.stats.get("hammer_radius", 120)) + 140.0
		"lance":
			return float(Game.stats.get("lance_length", 110)) + 140.0
		"fan":
			return float(Game.stats.get("fan_range", 168)) + 160.0
		"pike":
			return 760.0
		"boomerang":
			return float(Game.stats.get("boom_range", 330)) + 100.0
		"glaive":
			return float(Game.stats.get("glaive_radius", 175)) + 130.0
	return 0.0

## Best direction to swing: favour close foes, foes with neighbours (a cluster), and bosses.
## Falls back to the facing when nothing is in range. Pure function of the field, so tests can call it.
func aim_dir(player_pos: Vector2, facing: Vector2, reach: float) -> Vector2:
	var fallback = facing.normalized() if facing.length() > 0.1 else Vector2.UP
	if wave == null or reach <= 0.0:
		return fallback
	var best = null
	var best_score = 0.0
	for foe in wave.live:
		if not foe.alive:
			continue
		var to: Vector2 = foe.pos - player_pos
		var d = to.length()
		if d > reach + float(foe.radius) or d < 0.5:
			continue
		var score = 1.0
		if foe.boss:
			score += 1.0 if Game.weapon_id == "hammer" else 4.0
		elif foe.kind == "elite":
			score += 1.5
		for other in wave.live:
			if other != foe and other.alive and other.pos.distance_squared_to(foe.pos) < 8100.0:
				score += 0.5
		score /= 1.0 + d / 260.0
		if score > best_score:
			best_score = score
			best = to
	if best == null:
		return fallback
	return (best as Vector2).normalized()

var cd_dead: Array = []

func _decay_cds(dt: float) -> void:
	if hit_cd.is_empty():
		return
	cd_dead.clear()
	for k in hit_cd:
		var left = float(hit_cd[k]) - dt
		hit_cd[k] = left
		if left <= 0.0:
			cd_dead.append(k)
	for k in cd_dead:
		hit_cd.erase(k)

func _orbit(dt: float, player_pos: Vector2) -> void:
	orbit_angle += float(Game.stats.orbit_speed) * dt
	var count = int(Game.stats.orbit_count)
	var radius = float(Game.stats.orbit_radius)
	var hit_r = float(Game.stats.orbit_hit_radius)
	var cd = float(Game.stats.orbit_hit_cd)
	if wave == null:
		return
	for i in count:
		var a = orbit_angle + TAU * float(i) / float(count)
		var bp = player_pos + Vector2(cos(a), sin(a)) * radius
		for foe in wave.live_snapshot():
			if not foe.alive:
				continue
			var to = foe.pos - player_pos
			var dist = to.length()
			var outer = radius + hit_r + foe.radius * 0.5
			var inner = maxf(0.0, radius - hit_r - foe.radius * 0.35)
			var in_face = dist <= 32.0 + foe.radius
			if not in_face and (dist > outer or dist < inner):
				continue
			if not in_face and absf(wrapf(to.angle() - a, -PI, PI)) > 0.7:
				continue
			# Int keys instead of formatting a string per blade per foe per frame.
			var key = (i + 1) * 100000000 + int(foe.uid)
			if hit_cd.has(key):
				continue
			hit_cd[key] = cd
			var crowd = wave.crowd_at(foe.pos)
			var dmg = Game.outgoing_damage(int(Game.stats.orbit_damage), crowd)
			wave.hurt_foe(foe, dmg, bp)
	# Point-blank: a foe standing on you is still cut. The ring does not go safe at the center.
	for foe in wave.live_snapshot():
		if not foe.alive:
			continue
		if foe.pos.distance_to(player_pos) > 26.0 + foe.radius:
			continue
		var key = -int(foe.uid)
		if hit_cd.has(key):
			continue
		hit_cd[key] = cd
		var crowd = wave.crowd_at(foe.pos)
		var dmg = Game.outgoing_damage(int(Game.stats.orbit_damage), crowd)
		wave.hurt_foe(foe, dmg, player_pos)

func _hammer(dt: float, player_pos: Vector2, facing: Vector2) -> void:
	if echo_t >= 0.0:
		echo_t -= dt
		if echo_t <= 0.0:
			echo_t = -1.0
			_slam(player_pos, facing, float(Game.stats.hammer_radius) * 0.72, 0.5, float(Game.stats.hammer_stun) * 0.6)
			hammer_show = 0.12
	hammer_t -= dt
	hammer_show = max(0.0, hammer_show - dt)
	if hammer_t <= 0.12 and hammer_t + dt > 0.12:
		hammer_show = 0.12
	if hammer_t <= 0.0:
		hammer_t = float(Game.stats.hammer_interval)
		_slam(player_pos, facing, float(Game.stats.hammer_radius), 1.0, float(Game.stats.hammer_stun))
		hammer_show = 0.16
		if int(Game.stats.hammer_echo) > 0:
			echo_t = 0.18

const QUAKE_REACH := 0.62

func _slam(player_pos: Vector2, facing: Vector2, radius: float, dmg_scale: float, stun: float) -> void:
	if wave == null:
		return
	var arc = float(Game.stats.hammer_arc)
	var fwd = facing.angle()
	for foe in wave.live_snapshot():
		if not foe.alive:
			continue
		var to: Vector2 = foe.pos - player_pos
		var dist = to.length()
		if dist > radius + foe.radius or dist < 0.1:
			continue
		var ang = wrapf(to.angle() - fwd, -PI, PI)
		var in_arc = absf(ang) <= arc * 0.5 or dist <= 36.0
		# The slam also sends a short quake all around the knight, at half
		# strength, so the hammer can clear a ring of small foes behind it too.
		var evo = float(Game.stats.get("evolved", 0.0)) > 0.0
		var in_quake = dist <= radius * (1.0 if evo else QUAKE_REACH) + foe.radius
		if not in_arc and not in_quake:
			continue
		var crowd = wave.crowd_at(foe.pos)
		var scale = dmg_scale if in_arc else dmg_scale * (0.75 if evo else 0.5)
		var base = int(round(float(Game.stats.hammer_damage) * scale))
		var dmg = Game.outgoing_damage(max(1, base), crowd)
		wave.hurt_foe(foe, dmg, player_pos)
		wave.apply_status(foe, stun if in_arc else stun * 0.5, 0.0)
	if fx:
		fx.ring(player_pos + facing.normalized() * radius * 0.45, radius * 0.55, Palette.GOLD)
		fx.ring(player_pos, radius * QUAKE_REACH, Color(Palette.GOLD, 0.5))
	AudioDirector.play("slam", 0.08, 1.05 if dmg_scale < 1.0 else 0.9)
	Game.add_trauma(0.18 * dmg_scale)

func _chain(dt: float, player_pos: Vector2) -> void:
	chain_t -= dt
	if chain_t > 0.0 or wave == null:
		return
	chain_t = float(Game.stats.chain_interval)
	var first = wave.nearest(player_pos, float(Game.stats.chain_range))
	if first == null:
		return
	var hits: Array = [first]
	var jumps = int(Game.stats.chain_jumps)
	if float(Game.stats.get("storm_cell", 0.0)) > 0.0 and wave.crowd_at(first.pos, 180.0, 3):
		jumps += 1
	var from = first
	for _j in jumps:
		var nxt = wave.nearest(from.pos, float(Game.stats.chain_jump_range), hits)
		if nxt == null:
			break
		hits.append(nxt)
		from = nxt
	var prev = player_pos
	for foe in hits:
		var grouped = _grouped(foe)
		var bonus = 1 if float(Game.stats.get("close_storm", 0.0)) > 0.0 and grouped else 0
		var crowd = wave.crowd_at(foe.pos)
		var dmg = Game.outgoing_damage(int(Game.stats.chain_damage) + bonus, crowd)
		wave.hurt_foe(foe, dmg, prev)
		if float(Game.stats.chain_slow) > 0.0:
			wave.apply_status(foe, 0.0, 0.55)
		_zap(prev, foe.pos)
		prev = foe.pos

func _grouped(foe) -> bool:
	if wave == null:
		return false
	for other in wave.live:
		if other == foe or not other.alive:
			continue
		if other.pos.distance_to(foe.pos) <= 120.0:
			return true
	return false

func _lance(dt: float, player_pos: Vector2, facing: Vector2) -> void:
	lance_t -= dt
	if lance_t > 0.0:
		return
	lance_t = float(Game.stats.lance_interval)
	var dir = facing if facing.length() > 0.1 else Vector2.UP
	dir = dir.normalized()
	var a = player_pos + dir * 18.0
	var b = player_pos + dir * float(Game.stats.lance_length)
	_cut_segment(a, b, float(Game.stats.lance_width), int(Game.stats.lance_damage), false)
	if fx:
		fx.seam(a, b)

func _cut_segment(a: Vector2, b: Vector2, width: float, base_damage: int, heavy: bool) -> void:
	if wave == null:
		return
	for foe in wave.live_snapshot():
		if not foe.alive:
			continue
		var dist = SpawnMath.dist_point_seg(foe.pos, a, b)
		if dist > width * 0.5 + foe.radius:
			continue
		var crowd = wave.crowd_at(foe.pos)
		var dmg = Game.outgoing_damage(base_damage, crowd)
		wave.hurt_foe(foe, dmg, a)
	if fx:
		fx.seam(a, b)
		if heavy:
			fx.ring((a + b) * 0.5, width, Palette.ASH)

func _damage_trail(player_pos: Vector2) -> void:
	var dmg = int(Game.stats.get("trail_damage", 0))
	if dmg <= 0 or wave == null or trail.size() < 2:
		return
	for foe in wave.live_snapshot():
		if not foe.alive:
			continue
		var key = foe.uid
		if trail_hit.has(key):
			continue
		var hit = false
		for i in trail.size() - 1:
			if SpawnMath.dist_point_seg(foe.pos, trail[i], trail[i + 1]) <= 22.0 + foe.radius:
				hit = true
				break
		if hit:
			trail_hit[key] = true
			wave.hurt_foe(foe, Game.outgoing_damage(dmg, wave.crowd_at(foe.pos)), player_pos)

func _zap(a: Vector2, b: Vector2) -> void:
	var z = Zap.new()
	z.pts = _jagged(a, b)
	z.life = 0.14
	z.maxl = 0.14
	bolts.append(z)

func _jagged(a: Vector2, b: Vector2) -> PackedVector2Array:
	var pts = PackedVector2Array()
	pts.append(a)
	var steps = 5
	for i in steps:
		var p = a.lerp(b, float(i + 1) / float(steps))
		if i < steps - 1:
			p += Vector2(rng.randf_range(-14, 14), rng.randf_range(-14, 14))
		pts.append(p)
	return pts

func _draw() -> void:
	var p0 = PerfProbe.begin()
	_draw_body()
	PerfProbe.end("draw_weapons", p0)

func _draw_body() -> void:
	var player = get_parent() as Node2D
	if player == null:
		return
	var pos = Vector2.ZERO
	var facing = Vector2.UP
	if "facing" in player:
		facing = player.facing
	match Game.weapon_id:
		"orbit":
			var count = int(Game.stats.get("orbit_count", 1))
			var radius = float(Game.stats.get("orbit_radius", 98))
			var blade = ArtBank.prop("blade")
			for i in count:
				var a = orbit_angle + TAU * float(i) / float(max(1, count))
				var at = Vector2(cos(a), sin(a)) * radius
				# trailing art-pixel squares instead of a soft arc
				for k in range(1, 6):
					var ta = a - 0.11 * float(k)
					var tp = (Vector2(cos(ta), sin(ta)) * radius / 3.0).round() * 3.0
					var sz = 12.0 if k < 3 else 6.0
					draw_rect(Rect2(tp - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), Color(Palette.EMBER if k < 3 else Palette.GOLD, 0.75 - 0.12 * k))
				if blade != null:
					draw_set_transform(at, a + PI * 0.5, Vector2.ONE)
					draw_texture(blade, -blade.get_size() * 0.5)
					draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
				else:
					_blade(at, Vector2(-sin(a), cos(a)), Palette.ASH)
		"hammer":
			var radius = float(Game.stats.get("hammer_radius", 120))
			var arc = float(Game.stats.get("hammer_arc", 2.0))
			var fwd = aim.angle()
			if hammer_show > 0.0 or (hammer_t < 0.18 and Game.phase == Game.Phase.PLAY):
				var pts = PackedVector2Array()
				pts.append(Vector2.ZERO)
				for i in 14:
					var ang = fwd - arc * 0.5 + arc * float(i) / 13.0
					pts.append(Vector2(cos(ang), sin(ang)) * radius)
				draw_colored_polygon(pts, Color(Palette.GOLD, 0.14 if hammer_show <= 0.0 else 0.3))
				_sq_arc(radius, fwd - arc * 0.5, fwd + arc * 0.5, Color(Color("fee761"), 0.9), 6.0)
			var swing = 0.0
			if hammer_show > 0.0:
				swing = -0.9 + 1.8 * (1.0 - hammer_show / 0.16)
			_held_tile(117, fwd + swing, 64.0)
		"lance":
			var length = float(Game.stats.get("lance_length", 110))
			var dir = aim
			_held_tile(131, dir.angle(), 54.0)
			_sq_line(dir * 90.0, dir * (length + 10.0), Color(Palette.ASH, 0.35))
		"fan":
			var reach = float(Game.stats.get("fan_range", 160))
			var arc2 = float(Game.stats.get("fan_arc", 1.0))
			var fwd2 = aim.angle()
			_held_tile(118, fwd2, 56.0)
			if fan_show > 0.0:
				_sq_arc(reach, fwd2 - arc2 * 0.5, fwd2 + arc2 * 0.5, Color(Palette.EMBER, 0.85), 12.0)
				_sq_arc(reach - 24.0, fwd2 - arc2 * 0.4, fwd2 + arc2 * 0.4, Color(Color("fee761"), 0.7), 6.0)
		"field":
			var fr = float(Game.stats.get("field_radius", 128))
			draw_circle(Vector2.ZERO, fr, Color(Color("9b4ca3"), 0.08))
			_sq_arc(fr, orbit_angle * 0.2, orbit_angle * 0.2 + TAU, Color(Color("d176d0"), 0.5), 6.0)
		"burst":
			if burst_show > 0.0:
				var br = float(Game.stats.get("burst_radius", 150)) * (1.15 - 0.15 * burst_show / 0.18)
				_sq_arc(br, 0.0, TAU, Color(Palette.EMBER, 0.9), 12.0)
				_sq_arc(br - 18.0, 0.0, TAU, Color(Color("fee761"), 0.7), 6.0)
		"pike":
			var dir2 = aim
			_held_tile(105, dir2.angle(), 50.0)
		_:
			_draw_new_weapon()
	_draw_new_world()
	var spear = ArtBank.tile(131)
	for sh in shots:
		var local = to_local(sh.p)
		var st_tile = int(sh.get("tile", -1))
		if st_tile >= 0 and ArtBank.tile(st_tile) != null:
			var ang2 = (sh.v as Vector2).angle()
			draw_set_transform(local, ang2 + PI * 0.25, Vector2(5, 5))
			draw_texture(ArtBank.tile(st_tile), Vector2(-8, -8))
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
			continue
		if spear != null:
			var ang = (sh.v as Vector2).angle()
			draw_set_transform(local, ang + PI * 0.5, Vector2(6, 6))
			draw_texture(spear, Vector2(-8, -8))
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		else:
			draw_circle(local, 6.0, Palette.ASH)
	for z in bolts:
		var alpha = clampf(z.life / max(0.01, z.maxl), 0.0, 1.0)
		var pts: PackedVector2Array = z.pts
		if pts.size() < 2:
			continue
		for i in pts.size() - 1:
			var a = to_local(pts[i])
			var b = to_local(pts[i + 1])
			var seg = b - a
			var steps = max(1, int(seg.length() / 9.0))
			for k in steps:
				var pnt = (a.lerp(b, float(k) / float(steps)) / 3.0).round() * 3.0
				draw_rect(Rect2(pnt - Vector2(6, 6), Vector2(12, 12)), Color(Color("75e3ff"), alpha * 0.8))
				draw_rect(Rect2(pnt - Vector2(3, 3), Vector2(6, 6)), Color(1, 1, 1, alpha))

func _fan(dt: float, player_pos: Vector2, facing: Vector2) -> void:
	fan_show = max(0.0, fan_show - dt)
	fan_t -= dt
	if fan_t > 0.0 or wave == null:
		return
	fan_t = float(Game.stats.get("fan_interval", 0.46))
	fan_show = 0.12
	var dir = facing if facing.length() > 0.1 else Vector2.UP
	var fwd = dir.angle()
	var reach = float(Game.stats.get("fan_range", 168))
	var arc = float(Game.stats.get("fan_arc", 0.95))
	for foe in wave.live_snapshot():
		if not foe.alive:
			continue
		var to: Vector2 = foe.pos - player_pos
		if to.length() > reach + foe.radius:
			continue
		var ang = wrapf(to.angle() - fwd, -PI, PI)
		if absf(ang) > arc * 0.5 and to.length() > 28.0:
			continue
		var dmg = Game.outgoing_damage(int(Game.stats.get("fan_damage", 2)), wave.crowd_at(foe.pos))
		wave.hurt_foe(foe, dmg, player_pos)
	if fx:
		fx.ring(player_pos + dir.normalized() * reach * 0.35, reach * 0.35, Palette.EMBER)

func _pike(dt: float, player_pos: Vector2, facing: Vector2) -> void:
	lance_t -= dt
	if lance_t > 0.0:
		return
	lance_t = float(Game.stats.get("pike_interval", 0.7))
	var dir = facing if facing.length() > 0.1 else Vector2.UP
	dir = dir.normalized()
	var n = int(Game.stats.get("pike_count", 1))
	for k in n:
		var side = Vector2(-dir.y, dir.x) * (float(k) - float(n - 1) * 0.5) * 34.0
		var shot = {"p": player_pos + dir * 20.0 + side, "v": dir * float(Game.stats.get("pike_speed", 740)), "d": int(Game.stats.get("pike_damage", 3)), "r": float(Game.stats.get("pike_radius", 18)), "hit": {}, "life": 0.85}
		shots.append(shot)
	if fx:
		fx.seam(player_pos, player_pos + dir * 80.0)

func _shots(dt: float) -> void:
	if wave == null:
		shots.clear()
		return
	var rect = Game.arena_rect.grow(40)
	for i in range(shots.size() - 1, -1, -1):
		var s = shots[i]
		s.life = float(s.life) - dt
		s.p = s.p + s.v * dt
		for foe in wave.live_snapshot():
			if not foe.alive:
				continue
			if s.hit.has(foe.uid):
				continue
			if foe.pos.distance_to(s.p) > float(s.r) + foe.radius:
				continue
			s.hit[foe.uid] = true
			var dmg = Game.outgoing_damage(int(s.d), wave.crowd_at(foe.pos))
			wave.hurt_foe(foe, dmg, s.p)
			if s.has("pierce"):
				s.pierce = int(s.pierce) - 1
				if int(s.pierce) < 0:
					s.life = 0.0
					break
		if s.life <= 0.0 or not rect.has_point(s.p):
			shots.remove_at(i)

func _field(dt: float, player_pos: Vector2) -> void:
	field_t -= dt
	if field_t > 0.0 or wave == null:
		return
	field_t = float(Game.stats.get("field_interval", 0.55))
	var radius = float(Game.stats.get("field_radius", 128))
	for foe in wave.live_snapshot():
		if not foe.alive:
			continue
		if foe.pos.distance_to(player_pos) > radius + foe.radius:
			continue
		# Zone control pays off. A foe still slowed from the last pulse has stayed
		# in the field, and each further pulse bites a little harder.
		var base = int(Game.stats.get("field_damage", 1))
		if foe.slow_t > 0.0:
			base += int(Game.stats.get("field_hold", 0))
		var dmg = Game.outgoing_damage(base, false)
		wave.hurt_foe(foe, dmg, player_pos)
		wave.apply_status(foe, 0.0, float(Game.stats.get("field_slow", 0.5)))
		var pull = float(Game.stats.get("field_pull", 0.0))
		if pull > 0.0 and not foe.boss:
			var to_me: Vector2 = player_pos - foe.pos
			if to_me.length() > 60.0:
				foe.pos += to_me.normalized() * minf(pull, to_me.length() - 60.0)
	if fx:
		fx.ring(player_pos, radius, Palette.RANGED)

func _burst(dt: float, player_pos: Vector2) -> void:
	burst_show = max(0.0, burst_show - dt)
	burst_t -= dt
	if burst_t > 0.0 or wave == null:
		return
	burst_t = float(Game.stats.get("burst_interval", 1.2))
	burst_show = 0.18
	var radius = float(Game.stats.get("burst_radius", 156))
	var hit_any = false
	for foe in wave.live_snapshot():
		if not foe.alive:
			continue
		if foe.pos.distance_to(player_pos) > radius + foe.radius:
			continue
		hit_any = true
		var dmg = Game.outgoing_damage(int(Game.stats.get("burst_damage", 3)), wave.crowd_at(foe.pos))
		wave.hurt_foe(foe, dmg, player_pos)
	if fx:
		fx.ring(player_pos, radius, Palette.EMBER)
	if hit_any:
		Game.add_hitstop(0.04)
		Game.add_trauma(0.16)
	AudioDirector.play("slam", 0.06, 1.2)

func _sq_arc(radius: float, a0: float, a1: float, col: Color, size: float) -> void:
	var span = absf(a1 - a0)
	var n = maxi(3, int(span * radius / 22.0))
	for k in n + 1:
		var a = lerpf(a0, a1, float(k) / float(n))
		var p = (Vector2(cos(a), sin(a)) * radius / 3.0).round() * 3.0
		draw_rect(Rect2(p - Vector2(size, size) * 0.5, Vector2(size, size)), col)

func _sq_line(a: Vector2, b: Vector2, col: Color) -> void:
	var n = maxi(1, int(a.distance_to(b) / 24.0))
	for k in n + 1:
		var p = (a.lerp(b, float(k) / float(n)) / 3.0).round() * 3.0
		draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), col)

## Draw a pack item at 6x, pointed along `angle`, `dist` px out from the knight.
func _held_tile(index: int, angle: float, dist: float) -> void:
	var tex = ArtBank.tile(index)
	if tex == null:
		return
	var at = Vector2(cos(angle), sin(angle)) * dist + Vector2(0, -12)
	draw_set_transform(at, angle + PI * 0.5, Vector2(6, 6))
	draw_texture(tex, Vector2(-8, -8))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

func _blade(center: Vector2, tang: Vector2, col: Color) -> void:
	var n = tang.normalized()
	var p = Vector2(-n.y, n.x)
	var a = center - n * 24.0
	var b = center + n * 24.0
	draw_colored_polygon(PackedVector2Array([
		a + p * 7.0, b + p * 2.0, b - p * 2.0, a - p * 7.0,
	]), col)
	draw_colored_polygon(PackedVector2Array([
		a + p * 2.0, b, a - p * 2.0,
	]), Palette.ASH)

class Zap extends RefCounted:
	var pts: PackedVector2Array = PackedVector2Array()
	var life = 0.1
	var maxl = 0.1

# ---------------------------------------------------------------------------
# Data-driven weapons. Each keeps its numbers in weapons.json ("stats") and its
# upgrades in upgrades.json; evolutions add stats and flags (see Game._apply_evolution).

const WOLF_ART := [
	"..##......",
	".####...##",
	"########.#",
	".#######..",
	".##...##..",
	".#.....#..",
]
const BOOM_ART := [
	"##....",
	"###...",
	".###..",
	"..####",
	"...###",
]

func _boomerang(dt: float, player_pos: Vector2, facing: Vector2) -> void:
	boom_t -= dt
	if boom_t > 0.0 or wave == null:
		return
	boom_t = float(Game.stats.get("boom_interval", 1.05))
	var n = int(Game.stats.get("boom_count", 1))
	var dir = facing.normalized() if facing.length() > 0.1 else Vector2.UP
	for k in n:
		var d = dir.rotated((float(k) - float(n - 1) * 0.5) * 0.5)
		booms.append({"p": player_pos + d * 24.0, "dir": d, "out": true, "travel": 0.0, "hit": {}, "spin": 0.0})
	AudioDirector.play("dash", 0.04, 1.4)

func _tick_booms(dt: float, player_pos: Vector2) -> void:
	if booms.is_empty():
		return
	if wave == null:
		booms.clear()
		return
	var speed = float(Game.stats.get("boom_speed", 860))
	var reach = float(Game.stats.get("boom_range", 330))
	var r = float(Game.stats.get("boom_radius", 26))
	var dmg_base = int(Game.stats.get("boom_damage", 3))
	for i in range(booms.size() - 1, -1, -1):
		var b = booms[i]
		b.spin = float(b.spin) + dt * 18.0
		if bool(b.out):
			b.p = (b.p as Vector2) + (b.dir as Vector2) * speed * dt
			b.travel = float(b.travel) + speed * dt
			if float(b.travel) >= reach:
				b.out = false
				b.hit = {}
		else:
			var back: Vector2 = player_pos - (b.p as Vector2)
			if back.length() < 40.0:
				booms.remove_at(i)
				continue
			b.p = (b.p as Vector2) + back.normalized() * speed * 1.15 * dt
		for foe in wave.live_snapshot():
			if not foe.alive or b.hit.has(foe.uid):
				continue
			if foe.pos.distance_to(b.p) > r + foe.radius:
				continue
			b.hit[foe.uid] = true
			wave.hurt_foe(foe, Game.outgoing_damage(dmg_base, wave.crowd_at(foe.pos)), b.p)

func _crossbow(dt: float, player_pos: Vector2) -> void:
	xbow_t -= dt
	if xbow_t > 0.0 or wave == null:
		return
	var target = _best_target(player_pos, float(Game.stats.get("xbow_range", 620)))
	if target == null:
		xbow_t = 0.05
		return
	xbow_t = float(Game.stats.get("xbow_interval", 0.46))
	var dir: Vector2 = (target.pos - player_pos).normalized()
	aim = dir
	var n = int(Game.stats.get("xbow_count", 1))
	for k in n:
		var d = dir.rotated((float(k) - float(n - 1) * 0.5) * 0.16)
		shots.append({"p": player_pos + d * 24.0, "v": d * float(Game.stats.get("xbow_speed", 1150)), "d": int(Game.stats.get("xbow_damage", 3)), "r": 16.0, "hit": {}, "life": 0.7, "pierce": int(Game.stats.get("xbow_pierce", 0)), "tile": 251})
	AudioDirector.play("dash", 0.03, 1.8)

## Bosses first, then the nearest foe. Used by the auto-aimed weapons.
func _best_target(from: Vector2, reach: float):
	if wave == null:
		return null
	var best = null
	var best_d = reach
	for foe in wave.live:
		if not foe.alive or foe.immune:
			continue
		var d = foe.pos.distance_to(from) - (200.0 if foe.boss else 0.0)
		if d < best_d:
			best_d = d
			best = foe
	return best

## The point with the most foes around it (sampled from the foes themselves).
var densest_foe = null

func _densest(from: Vector2, reach: float, skip: Array = []) -> Variant:
	densest_foe = null
	if wave == null:
		return null
	var best = null
	var best_n = 0.0
	var probe = 0
	for foe in wave.live:
		if not foe.alive or foe.pos.distance_to(from) > reach:
			continue
		probe += 1
		if probe > 40:
			break
		var near_skip = false
		for q in skip:
			if (q as Vector2).distance_to(foe.pos) < 90.0:
				near_skip = true
		if near_skip:
			continue
		# Elites and affixed foes count as a crowd of their own.
		var n = 1.0 + (3.0 if foe.boss else 0.0) + (2.5 if foe.kind == "elite" or foe.affix != "" else 0.0)
		for other in wave.live:
			if other != foe and other.alive and other.pos.distance_squared_to(foe.pos) < 14400.0:
				n += 1.0
		# A crowd at your feet beats a bigger one far away.
		n /= 1.0 + foe.pos.distance_to(from) / 260.0
		if n > best_n:
			best_n = n
			best = foe.pos
			densest_foe = foe
	return best

func _bombs(dt: float, player_pos: Vector2) -> void:
	bomb_t -= dt
	if bomb_t > 0.0 or wave == null:
		return
	var reach = float(Game.stats.get("bomb_range", 430))
	var picked: Array = []
	for k in int(Game.stats.get("bomb_count", 1)):
		var at = _densest(player_pos, reach, picked)
		if at == null:
			break
		picked.append(at)
		bombs.append({"foe": densest_foe, "from": player_pos, "at": at, "t": float(Game.stats.get("bomb_fuse", 0.55)), "fuse": float(Game.stats.get("bomb_fuse", 0.55)), "r": float(Game.stats.get("bomb_radius", 112)), "d": int(Game.stats.get("bomb_damage", 5)), "mini": false})
	bomb_t = float(Game.stats.get("bomb_interval", 1.1)) if not picked.is_empty() else 0.1

func _tick_bombs(dt: float) -> void:
	for i in range(bombs.size() - 1, -1, -1):
		var b = bombs[i]
		b.t = float(b.t) - dt
		# The bomb follows its target for the first part of the throw.
		var tf = b.get("foe", null)
		if tf != null and tf.alive and float(b.t) > float(b.fuse) * 0.35:
			b.at = tf.pos
		if float(b.t) > 0.0:
			continue
		bombs.remove_at(i)
		_blast(b.at, float(b.r), int(b.d))
		if not bool(b.mini) and float(Game.stats.get("bomb_cluster", 0.0)) > 0.0:
			for k in 3:
				var off = Vector2.RIGHT.rotated(TAU * float(k) / 3.0 + rng.randf()) * float(b.r) * 0.95
				bombs.append({"from": b.at, "at": (b.at as Vector2) + off, "t": 0.3, "fuse": 0.3, "r": float(b.r) * 0.6, "d": max(1, int(b.d) - 2), "mini": true})

func _blast(at: Vector2, radius: float, dmg_base: int) -> void:
	if wave == null:
		return
	for foe in wave.live_snapshot():
		if not foe.alive or foe.pos.distance_to(at) > radius + foe.radius:
			continue
		wave.hurt_foe(foe, Game.outgoing_damage(dmg_base, wave.crowd_at(foe.pos)), at)
	if fx:
		fx.ring(at, radius, Palette.EMBER)
		if not Game.soak:
			fx.burst(at, Palette.EMBER, 8)
	AudioDirector.play("slam", 0.06, 1.3)
	Game.add_trauma(0.08)

func _frost(dt: float, player_pos: Vector2) -> void:
	frost_show = max(0.0, frost_show - dt)
	frost_t -= dt
	if frost_t > 0.0 or wave == null:
		return
	frost_t = float(Game.stats.get("frost_interval", 1.35))
	frost_show = 0.22
	var radius = float(Game.stats.get("frost_radius", 205))
	var freeze = float(Game.stats.get("frost_freeze", 0.5))
	for foe in wave.live_snapshot():
		if not foe.alive or foe.pos.distance_to(player_pos) > radius + foe.radius:
			continue
		wave.hurt_foe(foe, Game.outgoing_damage(int(Game.stats.get("frost_damage", 4)), wave.crowd_at(foe.pos)), player_pos)
		# Bosses are never frozen, only chilled.
		wave.apply_status(foe, 0.0 if foe.boss else freeze, freeze + 0.6)
	if fx:
		fx.ring(player_pos, radius, Color("9bd4ff"))
	AudioDirector.play("slam", 0.05, 1.5)

func _flame_radii() -> Array:
	var r = float(Game.stats.get("flame_radius", 132))
	var out = [r]
	if float(Game.stats.get("flame_twin", 0.0)) > 0.0:
		out.append(r + float(Game.stats.get("flame_width", 64)) + 30.0)
	return out

func _flame(dt: float, player_pos: Vector2) -> void:
	flame_t -= dt
	if flame_t > 0.0 or wave == null:
		return
	flame_t = float(Game.stats.get("flame_interval", 0.34))
	var half = float(Game.stats.get("flame_width", 64)) * 0.5
	var radii = _flame_radii()
	for foe in wave.live_snapshot():
		if not foe.alive:
			continue
		var d = foe.pos.distance_to(player_pos)
		var hit = false
		for r in radii:
			if absf(d - float(r)) <= half + foe.radius * 0.6:
				hit = true
		if hit:
			wave.hurt_foe(foe, Game.outgoing_damage(int(Game.stats.get("flame_damage", 2)), false), player_pos)

func _totem(dt: float, player_pos: Vector2) -> void:
	totem_t -= dt
	if totem_t > 0.0:
		return
	totem_t = float(Game.stats.get("totem_interval", 2.4))
	var cap = int(Game.stats.get("totem_max", 2))
	while totems.size() >= cap:
		totems.pop_front()
	totems.append({"p": player_pos, "life": float(Game.stats.get("totem_life", 6.5)), "z": 0.15})
	if fx:
		fx.ring(player_pos, 40.0, Color("75e3ff"))

func _tick_totems(dt: float) -> void:
	if totems.is_empty():
		return
	if str(Game.weapon_id) != "totem" or wave == null:
		totems.clear()
		return
	var reach = float(Game.stats.get("totem_range", 310))
	for i in range(totems.size() - 1, -1, -1):
		var t = totems[i]
		t.life = float(t.life) - dt
		if float(t.life) <= 0.0:
			totems.remove_at(i)
			continue
		t.z = float(t.z) - dt
		if float(t.z) > 0.0:
			continue
		var first = _best_target(t.p, reach)
		if first == null:
			t.z = 0.1
			continue
		t.z = float(Game.stats.get("totem_zap", 0.55))
		var hits: Array = [first]
		var from = first
		for _j in int(Game.stats.get("totem_jumps", 0)):
			var nxt = wave.nearest(from.pos, 170.0, hits)
			if nxt == null:
				break
			hits.append(nxt)
			from = nxt
		var prev: Vector2 = (t.p as Vector2) + Vector2(0, -48)
		for foe in hits:
			wave.hurt_foe(foe, Game.outgoing_damage(int(Game.stats.get("totem_damage", 3)), wave.crowd_at(foe.pos)), prev)
			_zap(prev, foe.pos)
			prev = foe.pos

func _scythe(dt: float, player_pos: Vector2) -> void:
	var radius = float(Game.stats.get("scythe_radius", 196))
	if sweep_left > 0.0 and wave != null:
		var span = float(Game.stats.get("scythe_sweep", 0.32))
		var step = TAU * dt / maxf(0.05, span)
		var a0 = sweep_a
		sweep_a += step
		sweep_left -= dt
		for foe in wave.live_snapshot():
			if not foe.alive or sweep_hit.has(foe.uid):
				continue
			var to: Vector2 = foe.pos - player_pos
			var d = to.length()
			if d > radius + foe.radius:
				continue
			var rel = wrapf(to.angle() - a0, 0.0, TAU)
			if rel > step + 0.25 and d > 40.0:
				continue
			sweep_hit[foe.uid] = true
			var base = int(Game.stats.get("scythe_damage", 4))
			if d > radius * 0.6:
				base += 1
			wave.hurt_foe(foe, Game.outgoing_damage(base, wave.crowd_at(foe.pos)), player_pos)
	scythe_t -= dt
	if scythe_t > 0.0:
		return
	scythe_t = float(Game.stats.get("scythe_interval", 1.0))
	sweep_left = float(Game.stats.get("scythe_sweep", 0.32))
	sweep_a = aim.angle()
	sweep_hit.clear()
	AudioDirector.play("dash", 0.05, 0.8)

func _wolves(dt: float, player_pos: Vector2) -> void:
	var want = int(Game.stats.get("wolf_count", 2))
	while wolves.size() < want:
		var a = TAU * float(wolves.size()) / float(maxi(1, want))
		wolves.append({"p": player_pos + Vector2(cos(a), sin(a)) * 70.0, "cd": 0.0, "face": 1.0, "home": a})
	while wolves.size() > want:
		wolves.pop_back()
	if wave == null:
		return
	var speed = float(Game.stats.get("wolf_speed", 820))
	var reach = float(Game.stats.get("wolf_range", 440))
	var taken: Array = []
	for w in wolves:
		w.cd = maxf(0.0, float(w.cd) - dt)
		var target = null
		var best = reach
		for foe in wave.live:
			if not foe.alive or foe.immune or taken.has(foe):
				continue
			var d = foe.pos.distance_to(player_pos)
			if d < best:
				best = d
				target = foe
		var goal: Vector2
		if target != null:
			taken.append(target)
			goal = target.pos
		else:
			w.home = float(w.home) + dt * 1.5
			goal = player_pos + Vector2(cos(float(w.home)), sin(float(w.home))) * 80.0
		var to: Vector2 = goal - (w.p as Vector2)
		# A wolf too far from the knight runs straight home.
		if (w.p as Vector2).distance_to(player_pos) > reach + 160.0:
			to = player_pos - (w.p as Vector2)
		var stepd = minf(to.length(), speed * dt)
		if to.length() > 0.5:
			w.p = (w.p as Vector2) + to.normalized() * stepd
			if absf(to.x) > 2.0:
				w.face = signf(to.x)
		if target != null and float(w.cd) <= 0.0 and (w.p as Vector2).distance_to(target.pos) <= target.radius + 30.0:
			w.cd = float(Game.stats.get("wolf_bite_cd", 0.55))
			wave.hurt_foe(target, Game.outgoing_damage(int(Game.stats.get("wolf_damage", 3)), wave.crowd_at(target.pos)), w.p)

func _pixel_art(rows: Array, at: Vector2, px: float, col: Color, flip: bool = false, angle: float = 0.0) -> void:
	var h = rows.size()
	var w = str(rows[0]).length()
	draw_set_transform(at, angle, Vector2.ONE)
	# dark outline first, like the pack sprites
	var ink = Color(0.16, 0.08, 0.14, col.a)
	for y in h:
		var row0 = str(rows[y])
		for x in w:
			if row0[x] != "#":
				continue
			var x0 = (w - 1 - x) if flip else x
			draw_rect(Rect2(Vector2(x0 - w * 0.5, y - h * 0.5) * px - Vector2(px * 0.5, px * 0.5), Vector2(px * 2.0, px * 2.0)), ink)
	for y in h:
		var row = str(rows[y])
		for x in w:
			if row[x] != "#":
				continue
			var xx = (w - 1 - x) if flip else x
			draw_rect(Rect2(Vector2(xx - w * 0.5, y - h * 0.5) * px, Vector2(px, px)), col)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

## Held items and auras for the data-driven weapons (drawn in the knight's space).
func _draw_new_weapon() -> void:
	var evo = float(Game.stats.get("evolved", 0.0)) > 0.0
	match str(Game.weapon_id):
		"boomerang":
			if booms.is_empty():
				_pixel_art(BOOM_ART, aim * 52.0 + Vector2(0, -12), 7.0, Color("c8a26a"), false, aim.angle())
		"crossbow":
			_held_tile(250, aim.angle(), 50.0)
		"bombs":
			_held_tile(237, aim.angle(), 46.0)
		"frost":
			_held_tile(130, aim.angle(), 50.0)
			if frost_show > 0.0:
				var fr = float(Game.stats.get("frost_radius", 205)) * (1.1 - 0.4 * frost_show / 0.22)
				_sq_arc(fr, 0.0, TAU, Color(Color("9bd4ff"), 0.9), 12.0)
				_sq_arc(fr - 18.0, 0.0, TAU, Color(1, 1, 1, 0.7), 6.0)
		"flame":
			var half = float(Game.stats.get("flame_width", 64)) * 0.5
			for r in _flame_radii():
				var spin = orbit_angle * 0.6 + float(r) * 0.01
				var flick = 0.8 + 0.2 * sin(orbit_angle * 7.0 + float(r))
				_sq_arc(float(r) + half * 0.45, spin, spin + TAU, Color(Color("e84537"), 0.6 * flick), 12.0)
				_sq_arc(float(r), -spin * 1.3, -spin * 1.3 + TAU, Color(Palette.EMBER, 0.75 * flick), 12.0)
				_sq_arc(float(r) - half * 0.45, spin * 0.8, spin * 0.8 + TAU, Color(Color("fee761"), 0.6 * flick), 9.0)
		"totem":
			_held_tile(130, aim.angle(), 50.0)
		"scythe":
			var ang = sweep_a if sweep_left > 0.0 else aim.angle()
			var rr = float(Game.stats.get("scythe_radius", 196))
			_held_tile(261, ang, 60.0 if sweep_left <= 0.0 else rr * 0.7)
			if sweep_left > 0.0:
				_sq_arc(rr, ang - 1.1, ang, Color(Color("d176d0"), 0.75), 10.0)
				_sq_arc(rr - 20.0, ang - 0.8, ang, Color(1, 1, 1, 0.6), 6.0)
		"wolves":
			pass
		"chakram":
			_held_tile(250, orbit_angle * 2.5, 48.0)
		"glaive":
			var gr = float(Game.stats.get("glaive_radius", 175))
			var garc = float(Game.stats.get("glaive_arc", 2.2))
			var gfwd = aim.angle()
			_held_tile(261, gfwd, 56.0)
			if glaive_show > 0.0:
				_sq_arc(gr, gfwd - garc * 0.5, gfwd + garc * 0.5, Color(Color("78b9ff"), 0.85), 10.0)
				_sq_arc(gr - 20.0, gfwd - garc * 0.4, gfwd + garc * 0.4, Color(1, 1, 1, 0.7), 6.0)
		"sentinel":
			var sa = orbit_angle * 1.8
			var sp = Vector2(cos(sa), sin(sa)) * 46.0 + Vector2(0, -24)
			_sq_arc_at(sp, 18.0, Color(Color("48dacc"), 0.85), 6.0)
			draw_rect(Rect2(sp - Vector2(6, 6), Vector2(12, 12)), Color("e0fffc"))
		"meteor":
			_held_tile(237, aim.angle(), 46.0)
	if evo:
		for k in 6:
			var a = orbit_angle * 0.9 + TAU * float(k) / 6.0
			var p = (Vector2(cos(a), sin(a)) * 64.0 / 3.0).round() * 3.0 + Vector2(0, -10)
			draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(Color("fee761"), 0.8))

## Things that live in the world (thrown blades, bombs, totems, wolves).
func _draw_new_world() -> void:
	for b in booms:
		_pixel_art(BOOM_ART, to_local(b.p), 8.0, Color("e8c88a") if float(Game.stats.get("evolved", 0.0)) <= 0.0 else Color("fee761"), false, float(b.spin))
	var bomb_tex = ArtBank.tile(237)
	for b in bombs:
		var k = 1.0 - clampf(float(b.t) / maxf(0.01, float(b.fuse)), 0.0, 1.0)
		var at = to_local(b.at)
		# landing ring first, so the blast is never a surprise to read
		_sq_arc_at(at, float(b.r), Color(Palette.EMBER, 0.35 + 0.5 * k), 6.0)
		var pos = to_local((b.from as Vector2).lerp(b.at, k)) + Vector2(0, -sin(k * PI) * 120.0)
		if bomb_tex != null:
			draw_set_transform(pos, 0.0, Vector2(5, 5))
			draw_texture(bomb_tex, Vector2(-8, -8))
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	var totem_tex = ArtBank.tile(130)
	for t in totems:
		var at2 = to_local(t.p)
		var fade = clampf(float(t.life) / 1.0, 0.3, 1.0)
		_sq_arc_at(at2, 36.0, Color(Color("75e3ff"), 0.5 * fade), 6.0)
		var pulse = 0.5 + 0.5 * sin(float(t.life) * 8.0)
		_sq_arc_at(at2, 52.0 + 6.0 * pulse, Color(Color("75e3ff"), 0.35 * fade), 6.0)
		draw_rect(Rect2(at2 + Vector2(-15, -6), Vector2(30, 12)), Color(0.16, 0.08, 0.14, 0.8 * fade))
		if totem_tex != null:
			draw_set_transform(at2 + Vector2(0, -48), 0.0, Vector2(8, 8))
			draw_texture(totem_tex, Vector2(-8, -8), Color(1, 1, 1, fade))
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	for c in chakrams:
		var cp = to_local(c.p)
		_sq_arc_at(cp, 20.0, Color("ffd460"), 6.0)
		draw_rect(Rect2(cp - Vector2(6, 6), Vector2(12, 12)), Color("fff8d8"))
	for m in meteors:
		var mk = 1.0 - clampf(float(m.t) / maxf(0.01, float(m.fuse)), 0.0, 1.0)
		var mat = to_local(m.at)
		_sq_arc_at(mat, float(m.r), Color(Color("e854bc"), 0.35 + 0.5 * mk), 6.0)
		var mpos = mat + Vector2(90.0 * (1.0 - mk), -240.0 * (1.0 - mk))
		_sq_arc_at(mpos, 16.0, Color("ff94e0"), 6.0)
		draw_rect(Rect2(mpos - Vector2(6, 6), Vector2(12, 12)), Color(1, 1, 1, 0.95))
	if str(Game.weapon_id) == "wolves":
		var col = Color("8ff8ff") if float(Game.stats.get("evolved", 0.0)) <= 0.0 else Color("fee761")
		for w in wolves:
			var at3 = to_local(w.p)
			var bob = Vector2(0, -absf(sin(orbit_angle * 5.0 + float(w.home))) * 6.0)
			draw_rect(Rect2(at3 + Vector2(-27, 18), Vector2(54, 9)), Color(0.1, 0.05, 0.15, 0.35))
			_pixel_art(WOLF_ART, at3 + bob, 8.0, Color(col, 0.95), float(w.face) < 0.0)

func _sq_arc_at(center: Vector2, radius: float, col: Color, size: float) -> void:
	var n = maxi(8, int(TAU * radius / 22.0))
	for k in n:
		var a = TAU * float(k) / float(n)
		var p = ((center + Vector2(cos(a), sin(a)) * radius) / 3.0).round() * 3.0
		draw_rect(Rect2(p - Vector2(size, size) * 0.5, Vector2(size, size)), col)

func _chakram(dt: float, player_pos: Vector2) -> void:
	chakram_t -= dt
	if chakram_t > 0.0 or wave == null:
		return
	var reach = float(Game.stats.get("chakram_range", 480))
	var first = _best_target(player_pos, reach)
	if first == null:
		chakram_t = 0.06
		return
	chakram_t = float(Game.stats.get("chakram_interval", 0.72))
	var count = int(Game.stats.get("chakram_count", 1))
	var bounces = int(Game.stats.get("chakram_bounces", 3))
	var speed = float(Game.stats.get("chakram_speed", 980))
	var dmg = int(Game.stats.get("chakram_damage", 3))
	var base_dir = (first.pos - player_pos).normalized()
	for k in count:
		var d = base_dir.rotated((float(k) - float(count - 1) * 0.5) * 0.28)
		chakrams.append({"p": player_pos + d * 22.0, "v": d * speed, "bounces": bounces, "d": dmg, "hit": {}, "life": 1.1, "speed": speed})
	AudioDirector.play("dash", 0.04, 1.55)

func _tick_chakrams(dt: float) -> void:
	if chakrams.is_empty():
		return
	if wave == null:
		chakrams.clear()
		return
	for i in range(chakrams.size() - 1, -1, -1):
		var c = chakrams[i]
		c.life = float(c.life) - dt
		c.p = (c.p as Vector2) + (c.v as Vector2) * dt
		for foe in wave.live_snapshot():
			if not foe.alive or c.hit.has(foe.uid):
				continue
			if foe.pos.distance_to(c.p) > 26.0 + foe.radius:
				continue
			c.hit[foe.uid] = true
			wave.hurt_foe(foe, Game.outgoing_damage(int(c.d), wave.crowd_at(foe.pos)), c.p)
			if int(c.bounces) > 0:
				c.bounces = int(c.bounces) - 1
				var nxt = null
				var best_d = 260.0
				for other in wave.live:
					if not other.alive or c.hit.has(other.uid):
						continue
					var dist = other.pos.distance_to(c.p)
					if dist < best_d:
						best_d = dist
						nxt = other
				if nxt != null:
					c.v = (nxt.pos - (c.p as Vector2)).normalized() * float(c.speed)
					c.life = maxf(float(c.life), 0.45)
				else:
					c.life = 0.0
					break
			else:
				c.life = 0.0
				break
		if float(c.life) <= 0.0:
			chakrams.remove_at(i)

func _glaive(dt: float, player_pos: Vector2, facing: Vector2) -> void:
	glaive_show = maxf(0.0, glaive_show - dt)
	if glaive_echo_t >= 0.0:
		glaive_echo_t -= dt
		if glaive_echo_t <= 0.0:
			glaive_echo_t = -1.0
			_glaive_sweep(player_pos, -facing, 0.85)
			glaive_show = 0.14
	glaive_t -= dt
	if glaive_t > 0.0 or wave == null:
		return
	glaive_t = float(Game.stats.get("glaive_interval", 0.78))
	glaive_show = 0.16
	_glaive_sweep(player_pos, facing, 1.0)
	if int(Game.stats.get("glaive_echo", 0)) > 0:
		glaive_echo_t = 0.16

func _glaive_sweep(player_pos: Vector2, facing: Vector2, scale_dmg: float) -> void:
	if wave == null:
		return
	var dir = facing.normalized() if facing.length() > 0.1 else Vector2.UP
	var fwd = dir.angle()
	var radius = float(Game.stats.get("glaive_radius", 175))
	var arc = float(Game.stats.get("glaive_arc", 2.2))
	var base = maxi(1, int(round(float(Game.stats.get("glaive_damage", 4)) * scale_dmg)))
	for foe in wave.live_snapshot():
		if not foe.alive:
			continue
		var to: Vector2 = foe.pos - player_pos
		var d = to.length()
		if d > radius + foe.radius:
			continue
		var ang = wrapf(to.angle() - fwd, -PI, PI)
		if absf(ang) > arc * 0.5 and d > 34.0:
			continue
		wave.hurt_foe(foe, Game.outgoing_damage(base, wave.crowd_at(foe.pos)), player_pos)
	if fx:
		fx.ring(player_pos + dir * radius * 0.35, radius * 0.45, Color("78b9ff"))
	AudioDirector.play("dash", 0.05, 1.1)

func _sentinel(dt: float, player_pos: Vector2) -> void:
	sentinel_t -= dt
	if sentinel_t > 0.0 or wave == null:
		return
	var reach = float(Game.stats.get("sentinel_range", 420))
	var first = _best_target(player_pos, reach)
	if first == null:
		sentinel_t = 0.05
		return
	sentinel_t = float(Game.stats.get("sentinel_interval", 0.48))
	var beams = int(Game.stats.get("sentinel_beams", 1))
	var arc_jumps = int(Game.stats.get("sentinel_arc", 0))
	var dmg = int(Game.stats.get("sentinel_damage", 3))
	var picked: Array = []
	for b in beams:
		var t_foe = first if b == 0 else wave.nearest(player_pos, reach, picked)
		if t_foe == null:
			t_foe = first
		picked.append(t_foe)
		var origin = player_pos + Vector2(0, -24)
		wave.hurt_foe(t_foe, Game.outgoing_damage(dmg, wave.crowd_at(t_foe.pos)), origin)
		_zap(origin, t_foe.pos)
		if arc_jumps > 0:
			var chain_hit: Array = [t_foe]
			var prev = t_foe
			for _j in arc_jumps:
				var nxt = wave.nearest(prev.pos, 175.0, chain_hit)
				if nxt == null:
					break
				chain_hit.append(nxt)
				wave.hurt_foe(nxt, Game.outgoing_damage(maxi(1, dmg - 1), wave.crowd_at(nxt.pos)), prev.pos)
				_zap(prev.pos, nxt.pos)
				prev = nxt

func _meteor(dt: float, player_pos: Vector2) -> void:
	meteor_t -= dt
	if meteor_t > 0.0 or wave == null:
		return
	var reach = float(Game.stats.get("meteor_range", 440))
	var picked: Array = []
	for k in int(Game.stats.get("meteor_count", 1)):
		var at = _densest(player_pos, reach, picked)
		if at == null:
			break
		picked.append(at)
		meteors.append({"foe": densest_foe, "at": at, "t": 0.42, "fuse": 0.42, "r": float(Game.stats.get("meteor_radius", 118)), "d": int(Game.stats.get("meteor_damage", 6))})
	meteor_t = float(Game.stats.get("meteor_interval", 0.96)) if not picked.is_empty() else 0.08

func _tick_meteors(dt: float) -> void:
	for i in range(meteors.size() - 1, -1, -1):
		var m = meteors[i]
		m.t = float(m.t) - dt
		var tf = m.get("foe", null)
		if tf != null and tf.alive and float(m.t) > float(m.fuse) * 0.35:
			m.at = tf.pos
		if float(m.t) > 0.0:
			continue
		var at_pos: Vector2 = m.at
		var rad = float(m.r)
		var dmg = int(m.d)
		meteors.remove_at(i)
		_blast(at_pos, rad, dmg)
