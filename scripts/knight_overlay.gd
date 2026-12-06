extends Node2D

## Ground shadow and the dash meter under the knight's feet, both in art pixels.
var mode := "ring"

func _draw() -> void:
	var knight = get_parent()
	if knight == null:
		return
	if mode == "shadow":
		var sh: Texture2D = ArtBank.prop("shadow")
		if sh != null:
			draw_texture_rect(sh, Rect2(Vector2(-36, 21), Vector2(72, 30)), false)
		if Game.phase == Game.Phase.PLAY:
			_feet_ring()
		return
	if mode == "swing":
		_swing_smear(knight)
		return
	if Game.phase != Game.Phase.PLAY:
		return
	var ratio = 1.0
	if knight.has_method("dash_ratio"):
		ratio = float(knight.dash_ratio())
	var pulse = 0.0
	if "ready_pulse" in knight:
		pulse = float(knight.ready_pulse)
	# 4 pips, 12x6 each, under the feet. Full pips glow gold when the dash is ready.
	var pips = 4
	var w = 12.0
	var gap = 6.0
	var total = pips * w + (pips - 1) * gap
	var x0 = -total * 0.5
	var y = 72.0
	var ready = ratio >= 0.999
	draw_rect(Rect2(Vector2(x0 - 6, y - 6), Vector2(total + 12, 18)), Color(0.1, 0.06, 0.08, 0.55))
	for i in pips:
		var fill = clampf(ratio * pips - float(i), 0.0, 1.0)
		var r = Rect2(Vector2(x0 + i * (w + gap), y), Vector2(w, 6))
		draw_rect(r, Color(0.25, 0.15, 0.18, 0.9))
		if fill > 0.0:
			var col = Color("feae34") if ready else Palette.EMBER
			if ready and pulse > 0.0:
				col = Color("fee761")
			draw_rect(Rect2(r.position, Vector2(round(w * fill / 3.0) * 3.0, 6)), col)


## A stepped pixel ellipse in the cape colour so the knight never gets lost in a crowd.
func _feet_ring() -> void:
	var col = Palette.cape_accent(Game.cape_color()).lightened(0.3)
	col.a = 0.85
	var rx = 66.0
	var ry = 24.0
	var cy = 36.0
	var steps = 44
	for i in steps:
		var a = TAU * float(i) / float(steps)
		var p = Vector2(cos(a) * rx, sin(a) * ry + cy)
		p = (p / 6.0).round() * 6.0
		draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), col)


## Sword smear: art-pixel dots along the arc the blade tip has swept this swing.
func _swing_smear(knight) -> void:
	if not knight.has_method("swing_progress"):
		return
	var p = float(knight.swing_progress())
	if p < 0.0 or knight.sword == null or not knight.sword.visible:
		return
	var step = TAU / float(ArtBank.SWORD_STEPS)
	var a0 = -PI * 0.5 + float(knight.swing_from) * step
	var a1 = -PI * 0.5 + float(knight.swing_k) * step
	var span = wrapf((a1 - a0) * float(knight.swing_dir), 0.0, TAU) * float(knight.swing_dir)
	var hand: Vector2 = knight.sword.position
	var col = Color("fee761")
	col.a = 0.85 * (1.0 - p * 0.5)
	var n = 10
	for i in n + 1:
		var t = float(i) / float(n)
		var a = a0 + span * t
		for r in [66.0, 78.0]:
			var q = hand + Vector2(cos(a), sin(a)) * r
			q = (q / 6.0).round() * 6.0
			var c = col
			if r < 70.0:
				c = Color(1.0, 0.95, 0.85, col.a * 0.6)
			c.a *= 0.35 + 0.65 * t
			draw_rect(Rect2(q - Vector2(3, 3), Vector2(6, 6)), c)
