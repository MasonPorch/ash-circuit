extends Node2D

## Combat feedback, all in art pixels (6 screen px) so it sits with the sprites:
## hit sparks, death poofs, square debris, damage numbers in a pixel font, dash
## afterimages, pickup sparkles, and short rings. Every list is capped.

const PX := 6.0
const MAX_BITS := 72
const MAX_TEXTS := 14
## Density caps: past SOFT_BITS a burst is halved, past HARD_BITS it adds
## at most one bit, and no more than LOCAL_BITS may sit within LOCAL_R of a spot.
const SOFT_BITS := 36
const HARD_BITS := 56
const LOCAL_BITS := 10
const LOCAL_R := 110.0
## Hits on the same foe within MERGE_TIME add into one rising number.
const MERGE_TIME := 0.3

class Part extends RefCounted:
	var p = Vector2.ZERO
	var v = Vector2.ZERO
	var life = 1.0
	var maxl = 1.0
	var s = 1.0
	var c = Color.WHITE
	var text = ""
	var f = Vector2.UP
	var a = Vector2.ZERO
	var b = Vector2.ZERO
	var r = 12.0
	var hurt = false
	var big = false
	var g = 0.0
	var flip = false
	var key = -1
	var total = 0

var motes: Array = []
var bits: Array = []
var ghosts: Array = []
var texts: Array = []
var rings: Array = []
var seams: Array = []
var sparks: Array = []
var poofs: Array = []
var stars: Array = []
var labels: Array = []
var rng = RandomNumberGenerator.new()
var ready_motes = false
var number_count := 0
## Numbers, words and rings sit above the knight and blades; debris and poofs sit
## under the knight so it never disappears in its own hit sparks.
var top: Node2D = null

func _ready() -> void:
	rng.randomize()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	top = Node2D.new()
	top.name = "Top"
	top.z_index = 6
	top.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(top)
	top.draw.connect(_draw_top)

func _ash_rect() -> Rect2:
	var field = Game.arena_rect
	var around = Rect2(Game.player_pos - Vector2(640, 1040), Vector2(1280, 2080))
	if field.size.x > 64.0 and field.size.y > 64.0:
		var clip = around.intersection(field)
		if clip.size.x > 32.0 and clip.size.y > 32.0:
			return clip
		return field
	return around

func ensure_motes() -> void:
	if ready_motes:
		return
	ready_motes = true
	var rect = _ash_rect()
	for _i in 28:
		var m = Part.new()
		m.p = Vector2(rng.randf_range(rect.position.x, max(rect.position.x + 4.0, rect.end.x)), rng.randf_range(rect.position.y, max(rect.position.y + 4.0, rect.end.y)))
		m.v = Vector2(rng.randf_range(-14, 14), rng.randf_range(-26, -8))
		m.life = rng.randf_range(2.0, 6.0)
		m.s = 1.0 if rng.randf() < 0.7 else 2.0
		motes.append(m)

func tick(dt: float) -> void:
	ensure_motes()
	var rect = _ash_rect()
	for m in motes:
		m.p += m.v * dt
		m.life -= dt
		if m.life <= 0.0 or m.p.y < rect.position.y - 10.0 or not rect.grow(200.0).has_point(m.p):
			m.p = Vector2(
				rng.randf_range(rect.position.x, max(rect.position.x + 4.0, rect.end.x)),
				rng.randf_range(rect.position.y, max(rect.position.y + 4.0, rect.end.y))
			)
			m.v = Vector2(rng.randf_range(-14, 14), rng.randf_range(-30, -10))
			m.life = rng.randf_range(3.0, 7.0)
	_decay_bits(dt)
	_decay(ghosts, dt, false)
	_decay_texts(dt)
	_decay(rings, dt, false)
	_decay(seams, dt, false)
	_decay(sparks, dt, false)
	_decay(poofs, dt, false)
	_decay(stars, dt, true)
	_decay(labels, dt, true)
	if not Game.soak:
		queue_redraw()
		if top != null:
			top.queue_redraw()

func _decay(list: Array, dt: float, with_vel: bool) -> void:
	for i in range(list.size() - 1, -1, -1):
		var item = list[i]
		item.life -= dt
		if with_vel:
			item.p += item.v * dt
			item.v *= 0.9
		if item.life <= 0.0:
			list.remove_at(i)

func _decay_bits(dt: float) -> void:
	for i in range(bits.size() - 1, -1, -1):
		var b = bits[i]
		b.life -= dt
		b.p += b.v * dt
		b.v *= pow(0.02, dt)
		b.v.y += b.g * dt
		if b.life <= 0.0:
			bits.remove_at(i)

func _decay_texts(dt: float) -> void:
	for i in range(texts.size() - 1, -1, -1):
		var t = texts[i]
		t.life -= dt
		# fast rise, then hang
		t.p += t.v * dt
		t.v *= pow(0.004, dt)
		if t.life <= 0.0:
			texts.remove_at(i)

## Square debris. Capped per burst, globally and per area so a crowd never floods
## the screen; most bits are a single art pixel.
func burst(at: Vector2, color: Color = Palette.EMBER, n: int = 12) -> void:
	n = burst_budget(n, bits.size(), _bits_near(at))
	for _i in n:
		if bits.size() >= MAX_BITS:
			bits.pop_front()
		var a = rng.randf() * TAU
		var sp = rng.randf_range(120, 340)
		var b = Part.new()
		b.p = at
		b.v = Vector2(cos(a), sin(a) * 0.8 - 0.35) * sp
		b.life = rng.randf_range(0.18, 0.34)
		b.maxl = b.life
		b.s = 1.0 if rng.randf() < 0.85 else 2.0
		b.c = color
		b.g = 900.0
		bits.append(b)

## How many bits a burst of `n` may add given the live count and the bits nearby.
static func burst_budget(n: int, live: int, near: int) -> int:
	n = mini(n, 10)
	if live >= HARD_BITS:
		n = mini(n, 1)
	elif live >= SOFT_BITS:
		n = (n + 1) / 2
	return clampi(mini(n, LOCAL_BITS - near), 0, 10)

func _bits_near(at: Vector2) -> int:
	var c = 0
	for b in bits:
		if b.p.distance_squared_to(at) < LOCAL_R * LOCAL_R:
			c += 1
	return c

func spark(at: Vector2) -> void:
	if sparks.size() > 24:
		sparks.pop_front()
	var s = Part.new()
	s.p = at
	s.life = 0.1
	s.maxl = 0.1
	s.flip = rng.randf() < 0.5
	sparks.append(s)

func poof(at: Vector2, scale_px: float = PX) -> void:
	if poofs.size() > 10:
		poofs.pop_front()
	var p = Part.new()
	p.p = at
	p.life = 0.34
	p.maxl = 0.34
	p.s = scale_px
	poofs.append(p)

## Sparkle for pickups.
func twinkle(at: Vector2) -> void:
	if stars.size() > 40:
		stars.pop_front()
	var s = Part.new()
	s.p = at + Vector2(rng.randf_range(-12, 12), rng.randf_range(-12, 12))
	s.v = Vector2(rng.randf_range(-30, 30), rng.randf_range(-90, -40))
	s.life = 0.28
	s.maxl = 0.28
	stars.append(s)

func ghost(at: Vector2, facing: Vector2, color: Color) -> void:
	# Afterimages are spaced so the dash reads as a streak, not a smear.
	if ghosts.size() > 0 and ghosts.back().p.distance_to(at) < 44.0:
		return
	var g = Part.new()
	g.p = at
	g.life = 0.22
	g.maxl = 0.22
	g.f = facing
	g.c = color
	g.flip = facing.x < -0.15
	ghosts.append(g)

## Damage number. `heavy` uses the larger size; `hurt_player` is red and largest.
## `key` (a foe uid) merges rapid hits on one foe into a single growing number.
func number(at: Vector2, amount: int, hurt_player: bool = false, heavy: bool = false, key: int = -1) -> void:
	if not bool(SaveManager.setting("damage_numbers", true)):
		return
	if key >= 0 and not hurt_player:
		for t in texts:
			if t.key == key and not t.hurt and t.maxl - t.life < MERGE_TIME:
				t.total += amount
				t.text = str(t.total)
				t.big = t.big or heavy or t.total >= 8
				t.life = t.maxl - 0.02
				t.v.y = minf(t.v.y, -120.0)
				return
	if texts.size() >= MAX_TEXTS:
		texts.pop_front()
	number_count += 1
	var tx = Part.new()
	var spread = float((number_count % 5) - 2) * 14.0
	tx.p = at + Vector2(spread, -6.0 if not hurt_player else -40.0)
	tx.v = Vector2(rng.randf_range(-20, 20), -260.0)
	tx.life = 0.62 if not hurt_player else 0.8
	tx.maxl = tx.life
	tx.text = str(amount)
	tx.total = amount
	tx.key = key
	tx.hurt = hurt_player
	tx.big = heavy or hurt_player
	texts.append(tx)

## Floating word above the knight (draft pick, weapon swap).
func label(at: Vector2, text: String, color: Color = Palette.GOLD) -> void:
	var l = Part.new()
	l.p = at
	l.v = Vector2(0, -120)
	l.life = 1.0
	l.maxl = 1.0
	l.text = text
	l.c = color
	labels.append(l)

func ring(at: Vector2, radius: float, color: Color = Palette.EMBER) -> void:
	if rings.size() > 20:
		rings.pop_front()
	var r = Part.new()
	r.p = at
	r.r = radius
	r.life = 0.24
	r.maxl = 0.24
	r.c = color
	rings.append(r)

func seam(a: Vector2, b: Vector2) -> void:
	if seams.size() > 40:
		seams.pop_front()
	var s = Part.new()
	s.a = a
	s.b = b
	s.life = 0.18
	s.maxl = 0.18
	seams.append(s)

func clear_all() -> void:
	for list in [bits, ghosts, texts, rings, seams, sparks, poofs, stars, labels]:
		list.clear()

func live_count() -> int:
	return bits.size() + ghosts.size() + texts.size() + rings.size() + seams.size() + sparks.size() + poofs.size() + stars.size()

func _snap(p: Vector2) -> Vector2:
	return (p / 3.0).round() * 3.0

func _draw() -> void:
	var p0 = PerfProbe.begin()
	_draw_body()
	PerfProbe.end("draw_fx", p0)

func _draw_body() -> void:
	var mote_col := Color(0.95, 0.78, 0.62, 0.36)
	var mote_alt := Color(1.0, 0.92, 0.65, 0.44)
	var b_info: Dictionary = ContentDB.biome_for_stage(Game.stage_id)
	match str(b_info.get("id", "crypt")):
		"forge":
			mote_col = Color(1.0, 0.45, 0.22, 0.45)
			mote_alt = Color(1.0, 0.85, 0.35, 0.55)
		"frost":
			mote_col = Color(0.75, 0.92, 1.0, 0.42)
			mote_alt = Color(0.95, 0.98, 1.0, 0.52)
		"bog":
			mote_col = Color(0.45, 0.88, 0.38, 0.38)
			mote_alt = Color(0.78, 0.95, 0.42, 0.46)
		"sky":
			mote_col = Color(0.65, 0.85, 1.0, 0.40)
			mote_alt = Color(1.0, 0.92, 0.55, 0.48)
		"void":
			mote_col = Color(0.72, 0.45, 0.98, 0.42)
			mote_alt = Color(0.92, 0.65, 1.0, 0.50)
		"reliquary":
			mote_col = Color(0.32, 0.88, 0.82, 0.42)
			mote_alt = Color(0.65, 0.98, 0.92, 0.52)
		"bastion":
			mote_col = Color(0.45, 0.78, 1.0, 0.44)
			mote_alt = Color(1.0, 0.92, 0.45, 0.54)
		"sanctum":
			mote_col = Color(0.78, 0.42, 1.0, 0.44)
			mote_alt = Color(1.0, 0.65, 0.92, 0.52)
		"crucible":
			mote_col = Color(1.0, 0.86, 0.38, 0.48)
			mote_alt = Color(1.0, 0.96, 0.78, 0.58)
	for idx in motes.size():
		var m = motes[idx]
		var mp = _snap(m.p)
		draw_rect(Rect2(mp, Vector2(m.s, m.s) * 3.0), mote_alt if idx % 3 == 0 else mote_col)
	for s in seams:
		var a = clampf(s.life / max(0.01, s.maxl), 0.0, 1.0)
		var seg: Vector2 = s.b - s.a
		var n = maxi(1, int(seg.length() / 18.0))
		var col = Color(Game.trail_color(), a)
		for k in n + 1:
			var p = _snap(s.a.lerp(s.b, float(k) / float(n)))
			var sz = PX * (2.0 if (k + int(s.life * 60.0)) % 3 != 0 else 1.0)
			draw_rect(Rect2(p - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), col)
	for g in ghosts:
		var a2 = clampf(g.life / max(0.01, g.maxl), 0.0, 1.0)
		var tex = ArtBank.knight_frame("dash", 0.0)
		if tex != null:
			var w = float(tex.get_width())
			var hh = float(tex.get_height())
			var alpha = 0.6 if a2 > 0.5 else 0.3
			var shift = 0.0
			var rect = Rect2(_snap(g.p) + Vector2(shift, 0) - Vector2(w * 0.5, hh * 0.5 + 12.0), Vector2(w, hh))
			if g.flip:
				draw_set_transform(Vector2(rect.position.x * 2.0 + w, 0), 0, Vector2(-1, 1))
				draw_texture_rect(tex, rect, false, Color(g.c.r * 1.6, g.c.g * 1.4, g.c.b * 1.4, alpha))
				draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
			else:
				draw_texture_rect(tex, rect, false, Color(g.c.r * 1.6, g.c.g * 1.4, g.c.b * 1.4, alpha))
	for pf in poofs:
		var t = 1.0 - clampf(pf.life / max(0.01, pf.maxl), 0.0, 1.0)
		var frame = clampi(int(t * 4.0), 0, 3)
		var ptex = ArtBank.prop("poof_%d" % frame)
		if ptex != null:
			var size = Vector2(16, 16) * pf.s
			draw_texture_rect(ptex, Rect2(_snap(pf.p) - size * 0.5, size), false)
	for b in bits:
		var a3 = 1.0 if b.life > b.maxl * 0.35 else 0.55
		var sz2 = b.s * PX
		draw_rect(Rect2(_snap(b.p) - Vector2(sz2, sz2) * 0.5, Vector2(sz2, sz2)), Color(b.c.r, b.c.g, b.c.b, a3))
	for sp in sparks:
		var t2 = 1.0 - clampf(sp.life / max(0.01, sp.maxl), 0.0, 1.0)
		var stex = ArtBank.prop("spark_%d" % (0 if t2 < 0.5 else 1))
		if stex != null:
			var size2 = Vector2(7, 7) * PX
			draw_texture_rect(stex, Rect2(_snap(sp.p) - size2 * 0.5, size2), false)
	for st in stars:
		var star = ArtBank.prop("star")
		if star != null:
			var size3 = Vector2(5, 5) * (3.0 if st.life < st.maxl * 0.5 else PX * 0.75)
			draw_texture_rect(star, Rect2(_snap(st.p) - size3 * 0.5, size3), false)

func _draw_top() -> void:
	for r in rings:
		var a4 = clampf(r.life / max(0.01, r.maxl), 0.0, 1.0)
		var rad = r.r * (1.18 - 0.18 * a4)
		top.draw_arc(r.p, rad, 0, TAU, 28, Color(r.c, 0.85 * a4), PX, false)
	var font: Font = Fonts.display
	for tx in texts:
		var a5 = 1.0 if tx.life > tx.maxl * 0.3 else clampf(tx.life / (tx.maxl * 0.3), 0.0, 1.0)
		var age = tx.maxl - tx.life
		var col = Palette.ASH
		var size = 48
		if tx.hurt:
			col = Color("ff4d4d")
			size = 72
		elif tx.big:
			col = Color("fee761")
			size = 64
		if age < 0.07:
			size += 16
		var at = _snap(tx.p)
		var w3 = font.get_string_size(tx.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var pos = at - Vector2(w3 * 0.5, 0)
		top.draw_string_outline(font, pos, tx.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 12, Color(0.16, 0.08, 0.11, a5))
		top.draw_string(font, pos, tx.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col, a5))
	for l in labels:
		var a8 = clampf(l.life / 0.35, 0.0, 1.0)
		var size4 = 40
		var w4 = font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size4).x
		var pos2 = _snap(l.p) - Vector2(w4 * 0.5, 0)
		top.draw_string_outline(font, pos2, l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size4, 12, Color(0.16, 0.08, 0.11, a8))
		top.draw_string(font, pos2, l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size4, Color(l.c, a8))
