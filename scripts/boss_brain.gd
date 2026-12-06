extends RefCounted

## Boss brain. A boss kind with "ai": "brain" lists phases in enemies.json; each
## phase has an HP threshold, a drift speed, a rest between moves and a move list that
## loops. Every move telegraphs before it can hurt: a ring, a line, a mark or a shimmer
## shows for at least 0.6 s. Phase shifts make the boss immune for a moment, ring out and
## name the new phase on the banner, so the change is never a surprise.

const SpawnMath = preload("res://scripts/spawn_math.gd")
const MIN_TELL := 0.6

var wd  # wave director

func _init(director) -> void:
	wd = director

func setup(f) -> void:
	f.bb = {"ph": 0, "mi": 0, "st": "rest", "t": 1.2, "rep": 0, "mv": {}, "dir": Vector2.DOWN,
		"at": Vector2.ZERO, "spots": [], "tell": 0.0, "gap": 0.0, "spin": 0.0, "shift_n": 0}

func phases(f) -> Array:
	return ContentDB.kind(str(f.kind)).get("phases", [])

func phase_marks(kind: String) -> Array:
	var out: Array = []
	var ph: Array = ContentDB.kind(kind).get("phases", [])
	for i in range(1, ph.size()):
		out.append(float(ph[i].get("hp", 0.5)))
	return out

func _phase(f) -> Dictionary:
	var ph = phases(f)
	if ph.is_empty():
		return {}
	return ph[clampi(int(f.bb.ph), 0, ph.size() - 1)]

func tick(f, dt: float, slow: float) -> void:
	if f.bb.is_empty():
		setup(f)
	var bb: Dictionary = f.bb
	var ph = phases(f)
	var nxt = int(bb.ph) + 1
	if nxt < ph.size() and str(bb.st) != "shift" and float(f.hp) <= float(f.max_hp) * float(ph[nxt].get("hp", 0.5)):
		_shift(f, nxt)
	var P = _phase(f)
	match str(bb.st):
		"shift":
			bb.t = float(bb.t) - dt
			if float(bb.t) <= 0.0:
				f.immune = false
				bb.st = "rest"
				bb.t = 0.5
		"rest":
			_drift(f, dt, slow, P)
			bb.t = float(bb.t) - dt
			if float(bb.t) <= 0.0:
				_begin(f, P)
		"tell":
			_drift(f, dt, slow * 0.35, P)
			_track(f)
			bb.t = float(bb.t) - dt
			if float(bb.t) <= 0.0:
				_act(f, P)
		"dash":
			var mv: Dictionary = bb.mv
			f.pos += Vector2(bb.dir) * f.speed * float(mv.get("mult", 3.0)) * dt
			f.pos = SpawnMath.fit_in_field(f.pos, Vector2(f.radius, f.radius))
			bb.t = float(bb.t) - dt
			if float(bb.t) <= 0.0:
				bb.st = "daze"
				bb.t = float(mv.get("daze", 0.45))
		"daze":
			bb.t = float(bb.t) - dt
			if float(bb.t) <= 0.0:
				_next_rep(f, P)
		"seq":
			_drift(f, dt, slow * 0.5, P)
			bb.gap = float(bb.gap) - dt
			if float(bb.gap) <= 0.0:
				_seq_step(f, P)

func _shift(f, nxt: int) -> void:
	var bb: Dictionary = f.bb
	bb.ph = nxt
	bb.mi = 0
	bb.rep = 0
	bb.st = "shift"
	bb.t = 1.1
	bb.shift_n = int(bb.shift_n) + 1
	f.immune = true
	var P: Dictionary = phases(f)[nxt]
	Game.banner = str(P.get("name", "PHASE %d" % (nxt + 1)))
	Game.banner_sub = str(P.get("tip", ""))
	Game.banner_t = 1.8
	Game.add_trauma(0.5)
	AudioDirector.play("boss", 0.05, 1.1)
	if wd.fx:
		wd.fx.ring(f.pos, 240.0, Palette.GOLD)
		wd.fx.ring(f.pos, 150.0, Palette.EMBER)
	# Rings still pending are dropped, so nothing lands during the immune beat.
	if wd.hazards:
		wd.hazards.blasts.clear()

func _drift(f, dt: float, slow: float, P: Dictionary) -> void:
	var to = wd.player_pos - f.pos
	var dist = to.length()
	var dir = to / maxf(1.0, dist)
	var prefer = float(P.get("prefer", ContentDB.kind(str(f.kind)).get("prefer", 260)))
	var vel = Vector2.ZERO
	if dist > prefer + 60.0:
		vel = dir
	elif dist < prefer - 60.0:
		vel = -dir
	else:
		vel = dir.orthogonal() * (1.0 if int(f.uid) % 2 == 0 else -1.0)
	# A boss left far behind closes the gap quickly, so kiting it off-screen is not a plan.
	var catch_up = 2.2 if dist > 720.0 else 1.0
	f.pos += vel * f.speed * float(P.get("speed", 1.0)) * catch_up * slow * dt
	f.pos = SpawnMath.fit_in_field(f.pos, Vector2(f.radius, f.radius))

func _moves(P: Dictionary) -> Array:
	return P.get("moves", [])

func _begin(f, P: Dictionary) -> void:
	var bb: Dictionary = f.bb
	var mv_list = _moves(P)
	if mv_list.is_empty():
		bb.t = 1.0
		return
	var mv: Dictionary = mv_list[int(bb.mi) % mv_list.size()]
	bb.mv = mv
	bb.rep = 0
	_start_rep(f, P)

func _start_rep(f, P: Dictionary) -> void:
	var bb: Dictionary = f.bb
	var mv: Dictionary = bb.mv
	var kind = str(mv.get("do", ""))
	bb.tell = maxf(MIN_TELL, float(mv.get("tell", 0.8)))
	bb.t = bb.tell
	bb.st = "tell"
	bb.dir = wd._to_player(f)
	bb.at = wd.player_pos
	bb.spots = []
	match kind:
		"summon":
			var n = int(mv.get("n", 2))
			for k in n:
				var a = TAU * float(k) / float(maxi(1, n)) + wd.rng.randf() * 0.6
				bb.spots.append(SpawnMath.fit_in_field(f.pos + Vector2(cos(a), sin(a)) * 150.0, Vector2(60, 60)))
		"blink", "leap":
			var a2 = wd.rng.randf() * TAU
			var d = float(mv.get("dist", 280))
			var target = wd.player_pos + Vector2(cos(a2), sin(a2)) * d
			if kind == "leap":
				target = wd.player_pos
			bb.at = SpawnMath.fit_in_field(target, Vector2(f.radius + 20, f.radius + 20))
			if kind == "leap" and wd.hazards:
				# The landing ring is the telegraph: the full tell, then the slam.
				wd.hazards.blast(bb.at, float(mv.get("r", 130)), bb.tell, int(mv.get("dmg", 1)), str(f.death), 0, str(mv.get("style", "ember")))
		"slam", "rain", "line", "ring_out", "pools":
			# Area moves use the hazard rings as their tell; the boss winds up first.
			bb.tell = maxf(0.35, float(mv.get("wind", 0.4)))
			bb.t = bb.tell

func _track(f) -> void:
	var bb: Dictionary = f.bb
	var mv: Dictionary = bb.mv
	var kind = str(mv.get("do", ""))
	# A lunge locks its line for the last 40% of the tell, so dodging is a real read.
	if kind == "lunge" and float(bb.t) > float(bb.tell) * 0.4:
		bb.dir = wd._to_player(f)
	if kind == "fan" and float(bb.t) > float(bb.tell) * 0.3:
		bb.dir = wd._to_player(f)

func _act(f, P: Dictionary) -> void:
	var bb: Dictionary = f.bb
	var mv: Dictionary = bb.mv
	var kind = str(mv.get("do", ""))
	match kind:
		"lunge":
			bb.st = "dash"
			bb.t = float(mv.get("time", 0.4))
			AudioDirector.play("dash", 0.05, 0.8)
			return
		"fan":
			var n = int(mv.get("n", 5))
			var spread = float(mv.get("spread", 0.9))
			for k in n:
				var off = 0.0 if n <= 1 else lerpf(-spread * 0.5, spread * 0.5, float(k) / float(n - 1))
				_bolt(f, Vector2(bb.dir).rotated(off), float(mv.get("speed", 380)), int(mv.get("dmg", 1)))
			AudioDirector.play("slam", 0.08, 1.2)
		"volley":
			var n2 = int(mv.get("n", 10))
			bb.spin = float(bb.spin) + PI / float(maxi(1, n2))
			for k in n2:
				_bolt(f, Vector2.RIGHT.rotated(float(bb.spin) + TAU * float(k) / float(n2)), float(mv.get("speed", 320)), int(mv.get("dmg", 1)))
			AudioDirector.play("slam", 0.08, 1.05)
			Game.add_trauma(0.18)
		"summon":
			for p in bb.spots:
				if wd.live.size() >= Game.spawn_cap() + 4:
					break
				var foe = wd.pool.pop_back() if wd.pool.size() else wd._new_foe()
				wd._activate(foe, str(mv.get("kind", "mite")), p)
				wd.live.append(foe)
				if wd.fx:
					wd.fx.poof(p, 6.0)
		"blink", "leap":
			if wd.fx:
				wd.fx.poof(f.pos, 8.0)
			f.pos = Vector2(bb.at)
			if wd.fx:
				wd.fx.poof(f.pos, 8.0)
			AudioDirector.play("dash", 0.05, 1.3)
		"slam", "rain", "line", "ring_out", "pools":
			bb.st = "seq"
			bb.gap = 0.0
			bb.at = wd.player_pos
			bb.dir = wd._to_player(f)
			return
	_next_rep(f, P)

## Area moves place their rings one step at a time ("n" steps, "gap" apart).
func _seq_step(f, P: Dictionary) -> void:
	var bb: Dictionary = f.bb
	var mv: Dictionary = bb.mv
	var kind = str(mv.get("do", ""))
	var style = str(mv.get("style", "ember"))
	var r = float(mv.get("r", 110))
	var delay = maxf(0.85, float(mv.get("delay", 1.0)))
	var dmg = int(mv.get("dmg", 1))
	var cause = str(f.death)
	var hz = wd.hazards
	if hz == null:
		_next_rep(f, P)
		return
	match kind:
		"slam":
			hz.blast(SpawnMath.fit_in_field(wd.player_pos, Vector2(40, 40)), r, delay, dmg, cause, 0, style)
		"rain":
			var n = int(mv.get("n", 5))
			var spread = float(mv.get("spread", 320))
			hz.blast(SpawnMath.fit_in_field(wd.player_pos, Vector2(40, 40)), r, delay, dmg, cause, 0, style)
			var placed: Array = [wd.player_pos]
			var guard = 0
			while placed.size() < n and guard < 60:
				guard += 1
				var p = wd.player_pos + Vector2(wd.rng.randf_range(-spread, spread), wd.rng.randf_range(-spread, spread))
				var ok = true
				for q in placed:
					if p.distance_to(q) < r * 1.7:
						ok = false
						break
				if ok:
					placed.append(p)
					hz.blast(SpawnMath.fit_in_field(p, Vector2(40, 40)), r, delay + 0.1 * float(placed.size()), dmg, cause, 0, style)
		"line":
			var k_n = int(mv.get("n", 6))
			for k in k_n:
				var p2 = f.pos + Vector2(bb.dir) * (f.radius + r + float(k) * r * 1.5)
				hz.blast(SpawnMath.fit_in_field(p2, Vector2(40, 40)), r, delay + float(mv.get("step", 0.12)) * float(k), dmg, cause, 0, style)
		"ring_out":
			var k_n2 = int(mv.get("n", 10))
			var d = float(mv.get("dist", 240))
			var off = wd.rng.randf() * TAU
			for k in k_n2:
				var a = off + TAU * float(k) / float(k_n2)
				hz.blast(SpawnMath.fit_in_field(f.pos + Vector2(cos(a), sin(a)) * d, Vector2(40, 40)), r, delay, dmg, cause, 0, style)
		"pools":
			var n3 = int(mv.get("n", 3))
			for k in n3:
				var at = wd.player_pos + Vector2(wd.rng.randf_range(-180, 180), wd.rng.randf_range(-180, 180))
				if k == 0:
					at = wd.player_pos
				hz.lob(f.pos, at, float(mv.get("flight", 1.0)), "pool", {"r": r, "life": float(mv.get("life", 5.0)), "patch": str(mv.get("patch", "poison"))})
	bb.rep = int(bb.rep) + 1
	if int(bb.rep) >= int(mv.get("rep", 1)):
		_finish(f, P)
	else:
		bb.gap = float(mv.get("gap", 0.6))

func _next_rep(f, P: Dictionary) -> void:
	var bb: Dictionary = f.bb
	var mv: Dictionary = bb.mv
	bb.rep = int(bb.rep) + 1
	if int(bb.rep) < int(mv.get("rep", 1)):
		_start_rep(f, P)
		return
	_finish(f, P)

func _finish(f, P: Dictionary) -> void:
	var bb: Dictionary = f.bb
	bb.mi = int(bb.mi) + 1
	bb.rep = 0
	bb.st = "rest"
	bb.t = float(P.get("rest", 1.2))

func _bolt(f, dir: Vector2, speed: float, dmg: int) -> void:
	wd.add_bolt(f.pos + dir * (f.radius + 8.0), dir * speed, maxi(1, dmg), str(f.death))

# ---------------------------------------------------------------- drawing (top layer)
func draw(ci: CanvasItem, f, vis_time: float) -> void:
	var bb: Dictionary = f.bb
	if bb.is_empty():
		return
	var mv: Dictionary = bb.mv
	var kind = str(mv.get("do", ""))
	var st = str(bb.st)
	var pulse = 0.5 + 0.5 * sin(vis_time * 18.0)
	if st == "shift":
		var t = 1.0 - float(bb.t) / 1.1
		wd._dash_ring(f.pos, f.radius + 30.0 + 60.0 * t, Color(Palette.GOLD, 0.9 - 0.6 * t), 18.0, 9.0)
		return
	if st != "tell":
		return
	var tt = 1.0 - float(bb.t) / maxf(0.01, float(bb.tell))
	# Every tell also lights a pip above the boss, so the wind-up reads even off-screen.
	ci.draw_circle(f.pos + Vector2(0, -f.radius - 40.0), 10.0 + 6.0 * pulse, Color(Palette.DANGER, 0.9))
	match kind:
		"lunge":
			var length = f.speed * float(mv.get("mult", 3.0)) * float(mv.get("time", 0.4))
			var locked = float(bb.t) <= float(bb.tell) * 0.4
			var col = Color(Palette.DANGER, (0.35 if not locked else 0.75) + 0.2 * tt)
			var w = f.radius * 1.4
			var n = int(length / 36.0)
			for k in n:
				var p = f.pos + Vector2(bb.dir) * (f.radius + 18.0 + 36.0 * float(k))
				var side = Vector2(bb.dir).orthogonal() * w * 0.5
				for s in [-1.0, 1.0]:
					var q = ((p + side * s) / 3.0).round() * 3.0
					ci.draw_rect(Rect2(q - Vector2(4, 4), Vector2(8, 8)), col)
				if k % 2 == 0:
					var c = (p / 3.0).round() * 3.0
					ci.draw_rect(Rect2(c - Vector2(3, 3), Vector2(6, 6)), col)
		"fan":
			var n2 = int(mv.get("n", 5))
			var spread = float(mv.get("spread", 0.9))
			for k in n2:
				var off = 0.0 if n2 <= 1 else lerpf(-spread * 0.5, spread * 0.5, float(k) / float(n2 - 1))
				var d = Vector2(bb.dir).rotated(off)
				for j in 6:
					var p2 = ((f.pos + d * (f.radius + 30.0 + 34.0 * float(j))) / 3.0).round() * 3.0
					ci.draw_rect(Rect2(p2 - Vector2(3, 3), Vector2(6, 6)), Color(Palette.DANGER, 0.3 + 0.6 * tt))
		"volley":
			var n3 = int(mv.get("n", 10))
			var spin = float(bb.spin) + PI / float(maxi(1, n3))
			for k in n3:
				var d2 = Vector2.RIGHT.rotated(spin + TAU * float(k) / float(n3))
				for j in 3:
					var p3 = ((f.pos + d2 * (f.radius + 26.0 + 30.0 * float(j))) / 3.0).round() * 3.0
					ci.draw_rect(Rect2(p3 - Vector2(3, 3), Vector2(6, 6)), Color(Palette.GOLD, 0.3 + 0.6 * tt))
		"summon":
			for p4 in bb.spots:
				wd._dash_ring(p4, 30.0 + 10.0 * tt, Color("e8dcc8", 0.5 + 0.4 * tt))
		"blink":
			wd._dash_ring(Vector2(bb.at), f.radius + 10.0 * tt, Color("c0a8f0", 0.4 + 0.5 * tt))
		_:
			pass
