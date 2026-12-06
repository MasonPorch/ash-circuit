extends RefCounted

# One continuous battlefield. 8 screens wide and 10 tall at 1080x1920,
# which is past the 6 by 8 minimum. The knight walks it in a single run.
const VIEW_W := 1080.0
const VIEW_H := 1920.0
const SCREENS_X := 8
const SCREENS_Y := 10
const COLS := 5
const ROWS := 6

static func field_rect() -> Rect2:
	return Rect2(0, 0, VIEW_W * float(SCREENS_X), VIEW_H * float(SCREENS_Y))

static func play_rect() -> Rect2:
	var inset = 0.0
	if Game.stats.has("arena_extra_inset"):
		inset = float(Game.stats.get("arena_extra_inset", 0.0))
	inset = clampf(inset, 0.0, 220.0)
	var field = field_rect()
	if inset <= 0.5:
		return field
	return field.grow(-inset)

static func stage_anchor(stage_id: int) -> Vector2:
	var count = COLS * ROWS
	# 60 stages share the 30 regions of the field (each biome repaints the ground).
	var id = ((maxi(1, stage_id) - 1) % count) + 1
	var idx = id - 1
	var col = idx % COLS
	var row = int(float(idx) / float(COLS))
	var field = field_rect()
	var cell = Vector2(field.size.x / float(COLS), field.size.y / float(ROWS))
	return Vector2((float(col) + 0.5) * cell.x, (float(row) + 0.5) * cell.y)

# Clearing a stage starts the next one in the next region. During a fight the
# pressure front points that way so spawns lead you across open ground.
static func pressure_dir(stage_id: int) -> Vector2:
	var a = stage_anchor(stage_id)
	var b = stage_anchor(stage_id + 1)
	var d = b - a
	if d.length() < 1.0:
		return Vector2.DOWN
	return d.normalized()

static func fit_in_field(pos: Vector2, half: Vector2) -> Vector2:
	var r = play_rect()
	var min_x = r.position.x + half.x
	var max_x = r.end.x - half.x
	var min_y = r.position.y + half.y
	var max_y = r.end.y - half.y
	if min_x > max_x:
		pos.x = r.get_center().x
	else:
		pos.x = clampf(pos.x, min_x, max_x)
	if min_y > max_y:
		pos.y = r.get_center().y
	else:
		pos.y = clampf(pos.y, min_y, max_y)
	return pos

static func pick(rect: Rect2, player: Vector2, rng: RandomNumberGenerator, min_dist: float) -> Vector2:
	return _ring(rect, player, rng, min_dist, max(min_dist + 36.0, 520.0), max(min_dist + 160.0, 980.0), Vector2.ZERO)

static func pick_combat(rect: Rect2, player: Vector2, rng: RandomNumberGenerator, min_dist: float, bias: Vector2) -> Vector2:
	var clear_t = 120.0
	var stage: Dictionary = Game.cur_stage()
	if not stage.is_empty():
		clear_t = minf(float(stage.get("clear", 120.0)), 140.0)
	var prog = clampf(Game.time_alive / max(1.0, clear_t), 0.0, 1.0)
	var tighten = 0.0
	if Game.stats.has("arena_extra_inset"):
		tighten = clampf(float(Game.stats.get("arena_extra_inset", 0.0)), 0.0, 220.0)
	# Later in a stage, and under Close Quarters, they arrive nearer. Never on the knight.
	var max_dist = lerpf(1180.0, 860.0, prog) - tighten * 2.4
	var min_ring = lerpf(max(min_dist, 560.0), max(min_dist, 460.0), prog)
	max_dist = max(min_ring + 80.0, max_dist)
	return _ring(rect, player, rng, min_dist, min_ring, max_dist, bias)

static func _ring(rect: Rect2, player: Vector2, rng: RandomNumberGenerator, min_dist: float, min_ring: float, max_dist: float, bias: Vector2) -> Vector2:
	if rect.size.x < 8.0 or rect.size.y < 8.0:
		return rect.get_center()
	var lo = max(min_dist + 8.0, min_ring)
	var hi = max(lo + 48.0, max_dist)
	var forward = bias.normalized() if bias.length() > 0.2 else Vector2.ZERO
	for _i in 48:
		var dir = Vector2.RIGHT.rotated(rng.randf() * TAU)
		if forward != Vector2.ZERO and rng.randf() < 0.72:
			dir = forward.rotated(rng.randf_range(-1.15, 1.15))
		if dir.length() < 0.01:
			dir = Vector2.DOWN
		var dist = rng.randf_range(lo, hi)
		var p = player + dir.normalized() * dist
		if _inside(rect, p, 18.0) and p.distance_to(player) >= min_dist:
			return p
	var best = player
	var best_d = -1.0
	for i in 24:
		var dir2 = Vector2.RIGHT.rotated(TAU * float(i) / 24.0)
		var cand = _clamp_inside(player + dir2 * lo, rect, 18.0)
		var d = cand.distance_to(player)
		if d >= min_dist * 0.85 and d > best_d and _inside(rect, cand, 4.0):
			best = cand
			best_d = d
	if best_d >= min_dist * 0.85:
		return best
	var edge = far_edge(rect, player)
	if edge.distance_to(player) >= min(min_dist, 90.0):
		return edge
	return _clamp_inside(player + Vector2.DOWN * lo, rect, 8.0)

static func _inside(rect: Rect2, p: Vector2, margin: float) -> bool:
	return p.x >= rect.position.x + margin and p.x <= rect.end.x - margin and p.y >= rect.position.y + margin and p.y <= rect.end.y - margin

static func _clamp_inside(p: Vector2, rect: Rect2, margin: float) -> Vector2:
	var min_x = rect.position.x + margin
	var max_x = rect.end.x - margin
	var min_y = rect.position.y + margin
	var max_y = rect.end.y - margin
	if min_x > max_x:
		p.x = rect.get_center().x
	else:
		p.x = clampf(p.x, min_x, max_x)
	if min_y > max_y:
		p.y = rect.get_center().y
	else:
		p.y = clampf(p.y, min_y, max_y)
	return p

static func far_edge(rect: Rect2, player: Vector2) -> Vector2:
	var center = rect.get_center()
	var dir = center - player
	if dir.length() < 4.0:
		dir = Vector2.DOWN
	return ray_to_border(rect, player, dir.normalized())

static func ray_to_border(rect: Rect2, origin: Vector2, dir: Vector2) -> Vector2:
	var best = rect.get_center()
	var best_t = -1.0
	if absf(dir.x) > 0.0001:
		var t = (rect.position.x - origin.x) / dir.x
		var y = origin.y + t * dir.y
		if t > 0.0 and y >= rect.position.y and y <= rect.end.y and t > best_t:
			best_t = t
			best = Vector2(rect.position.x, y)
		t = (rect.end.x - origin.x) / dir.x
		y = origin.y + t * dir.y
		if t > 0.0 and y >= rect.position.y and y <= rect.end.y and t > best_t:
			best_t = t
			best = Vector2(rect.end.x, y)
	if absf(dir.y) > 0.0001:
		var t2 = (rect.position.y - origin.y) / dir.y
		var x = origin.x + t2 * dir.x
		if t2 > 0.0 and x >= rect.position.x and x <= rect.end.x and t2 > best_t:
			best_t = t2
			best = Vector2(x, rect.position.y)
		t2 = (rect.end.y - origin.y) / dir.y
		x = origin.x + t2 * dir.x
		if t2 > 0.0 and x >= rect.position.x and x <= rect.end.x and t2 > best_t:
			best_t = t2
			best = Vector2(x, rect.end.y)
	return best.lerp(rect.get_center(), 0.02)

static func dist_point_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab = b - a
	var l2 = ab.length_squared()
	var t = 0.0
	if l2 > 0.001:
		t = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)
