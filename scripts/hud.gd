extends Control

## Thin combat HUD: one pixel plaque at the top (hearts, stage + time, coins),
## a boss/elite bar under it only when one is alive, and a stage banner.
const PX := 6.0
const PLAQUE_H := 102.0

var plate := Rect2()
var boss_rect := Rect2()
var show_boss := false
var stick = null
var joy := 0.0
var hp_lag := 5.0
var hurt_shake := 0.0
var last_hp := -1
var plaque_style: StyleBox
var frame_style: StyleBox

var pause_button: Button

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A pause button inside the plaque, between the clock and the coins. It takes the
	# tap, so pressing it never moves or dashes the knight.
	pause_button = Button.new()
	pause_button.name = "PauseButton"
	pause_button.text = "II"
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.add_theme_font_override("font", Fonts.display)
	pause_button.add_theme_font_size_override("font_size", 34)
	# Dark glyph on the light plate for contrast.
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		pause_button.add_theme_color_override(c, Palette.INK)
	var bs = ArtBank.ui_style("button", 3, 8, 4)
	if bs:
		for st in ["normal", "hover", "pressed", "focus"]:
			pause_button.add_theme_stylebox_override(st, bs)
	pause_button.pressed.connect(func(): Game.pause())
	add_child(pause_button)
	clip_contents = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	plaque_style = ArtBank.ui_style("plaque", 2, 0, 0)
	frame_style = ArtBank.ui_style("bar_frame", 2, 0, 0)

func layout(safe: Vector4, vp: Vector2) -> void:
	var left = maxf(18.0, safe.x)
	var right = vp.x - maxf(18.0, safe.z)
	var top = maxf(safe.y, 12.0)
	var new_plate = Rect2(Vector2(left, top), Vector2(right - left, PLAQUE_H))
	var new_boss = Rect2(Vector2(left + 24.0, top + PLAQUE_H + 52.0), Vector2(right - left - 48.0, 42.0))
	if new_plate == plate and new_boss == boss_rect:
		return
	plate = new_plate
	boss_rect = new_boss
	if pause_button:
		var s = 84.0
		pause_button.position = Vector2(plate.get_center().x + (plate.size.x * 0.5 - 24.0) * 0.5 - s * 0.2, plate.get_center().y - s * 0.5)
		pause_button.size = Vector2(s, s)
	queue_redraw()

func set_dash_ratio(_v: float) -> void:
	pass

func refresh(player) -> void:
	stick = player
	# Hidden on the victory card, which shows its own CLEAR.
	visible = Game.phase == Game.Phase.PLAY or Game.phase == Game.Phase.DRAFT or Game.phase == Game.Phase.REPLACE
	if pause_button:
		pause_button.visible = Game.phase == Game.Phase.PLAY and not Game.suspended
	if not visible:
		return
	show_boss = not Game.boss_bar.is_empty() or Game.elite_bars.size() > 0
	queue_redraw()

func tick(dt: float) -> void:
	if stick != null and "joy" in stick:
		joy = float(stick.joy)
	else:
		joy = max(0.0, joy - dt * 2.0)
	var hp = int(Game.hp)
	if last_hp >= 0 and hp < last_hp:
		hurt_shake = 0.25
	last_hp = hp
	hurt_shake = max(0.0, hurt_shake - dt)
	hp_lag = move_toward(hp_lag, float(hp), dt * 3.0)
	if visible:
		queue_redraw()

## One-row heart layout for `mx` hearts in `avail` px: "row" (each heart drawn,
## 42 px, or 36 px when that is what fits) or "compact" (one heart + counter).
const HEART_SIZES := [[42, 6], [36, 4]]
const HEART_ROW_CAP := 10

static func heart_layout(mx: int, avail: float) -> Dictionary:
	mx = maxi(1, mx)
	if mx <= HEART_ROW_CAP:
		for sg in HEART_SIZES:
			var need = float(mx) * float(sg[0]) + float(mx - 1) * float(sg[1])
			if need <= avail:
				return {"mode": "row", "size": sg[0], "gap": sg[1], "width": need}
	return {"mode": "compact", "size": 42, "gap": 0, "width": 42.0 + 12.0 + 150.0}

static func time_text(seconds: float) -> String:
	var s = int(ceil(maxf(0.0, seconds)))
	return "%d:%02d" % [int(s / 60), s % 60]

func _text(pos: Vector2, text: String, size: int, col: Color, align_right: bool = false, center: bool = false) -> void:
	var font: Font = Fonts.display
	var w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p = pos
	if align_right:
		p.x -= w
	elif center:
		p.x -= w * 0.5
	p = p.round()
	draw_string(font, p + Vector2(0, 6), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.1, 0.05, 0.07, 0.9))
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func _draw() -> void:
	var p0 = PerfProbe.begin()
	_draw_body()
	PerfProbe.end("draw_hud", p0)

func _draw_body() -> void:
	if not visible:
		return
	if Game.phase != Game.Phase.VICTORY:
		_draw_plaque()
		if show_boss:
			_draw_boss()
	_draw_banner()
	_draw_stick()

func _draw_plaque() -> void:
	if plaque_style:
		draw_style_box(plaque_style, plate)
	# hearts: always one tidy row. Up to the fit count they are drawn one by
	# one (shrinking a step if needed); past that, one heart with an "x7/12" counter.
	var heart: Texture2D = ArtBank.prop("heart")
	var empty: Texture2D = ArtBank.prop("heart_empty")
	var hp = maxi(0, int(Game.hp))
	var mx = maxi(1, int(Game.max_hp))
	var low = float(hp) / float(mx) <= 0.34 and hp > 0
	var x0 = plate.position.x + 24.0
	var avail = (plate.get_center().x - 80.0) - x0
	var lay = heart_layout(mx, avail)
	var hs = float(lay.size)
	var gap = float(lay.gap)
	var y0 = plate.position.y + (plate.size.y - hs) * 0.5
	var jitter = Vector2.ZERO
	if hurt_shake > 0.0:
		jitter = Vector2(6.0 if int(hurt_shake * 40.0) % 2 == 0 else -6.0, 0)
	var blink = low and int(Game.clock * 6.0) % 2 == 0
	if lay.mode == "row":
		for i in mx:
			var p = Vector2(x0 + i * (hs + gap), y0) + jitter
			var full = i < hp
			var tex = heart if full else empty
			if full and blink and i == hp - 1:
				tex = empty
			if tex:
				draw_texture_rect(tex, Rect2(p, Vector2(hs, hs)), false)
	else:
		var tex2 = heart if hp > 0 and not blink else empty
		if tex2:
			draw_texture_rect(tex2, Rect2(Vector2(x0, y0) + jitter, Vector2(hs, hs)), false)
		var txt = "x%d/%d" % [hp, mx]
		_text(Vector2(x0 + hs + 12.0, y0 + hs * 0.5 + 14.0) + jitter, txt, 40, Palette.DANGER if low else Palette.ASH)
	# stage + time, centred
	var cx = plate.get_center().x
	var label = "STAGE %02d" % Game.stage_id
	if Game.mode == "campaign" and Game.ascension_tier() > 0:
		label = "ST %02d · ASC %d" % [Game.stage_id, Game.ascension_tier()]
	match Game.mode:
		"endless":
			label = "ENDLESS  x%d" % Game.bosses_felled if Game.bosses_felled > 0 else "ENDLESS"
		"bossrush":
			label = "BOSS %d/%d" % [mini(Game.bosses_felled + 1, Game.cur_stage().get("boss_queue", []).size()), Game.cur_stage().get("boss_queue", []).size()]
		"daily":
			label = "DAILY"
		"trial":
			label = "TRIAL"
	if Game.boss_alive:
		label = "BOSS"
	_text(Vector2(cx + 30.0, plate.position.y + 40.0), label, 24, Palette.ASH_DIM, false, true)
	var tl = Game.time_left()
	var tcol = Palette.ASH
	if Game.boss_alive and tl < 10.0:
		tcol = Palette.DANGER if int(Game.clock * 4.0) % 2 == 0 else Palette.ASH
	var glass: Texture2D = ArtBank.prop("hourglass")
	if glass:
		draw_texture_rect(glass, Rect2(Vector2(cx - 62.0, plate.position.y + 50.0), Vector2(30, 42)), false)
	_text(Vector2(cx + 30.0, plate.position.y + 86.0), time_text(tl), 40, tcol, false, true)
	# coins, right
	var coin: Texture2D = ArtBank.prop("coin_px")
	var pulse = Game.coin_pulse / 0.18
	var cs = 36.0 + (12.0 if pulse > 0.4 else 0.0)
	var right = plate.end.x - 24.0
	var count = str(int(Game.run_coins))
	var font: Font = Fonts.display
	var w = font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	if coin:
		draw_texture_rect(coin, Rect2(Vector2(right - w - cs - 12.0, plate.get_center().y - cs * 0.5 - 4.0), Vector2(cs, cs)), false)
	_text(Vector2(right, plate.get_center().y + 16.0), count, 40, Color("fee761") if pulse > 0.0 else Palette.ASH, true)

func _draw_boss() -> void:
	var info = Game.boss_bar if not Game.boss_bar.is_empty() else (Game.elite_bars[0] if Game.elite_bars.size() > 0 else {})
	var is_boss = not Game.boss_bar.is_empty()
	var color = Color("e84537") if is_boss else Color("feae34")
	var bhp = int(info.get("hp", 0))
	var bmx = max(1, int(info.get("max_hp", 1)))
	var r = boss_rect
	if not is_boss:
		r = Rect2(r.position + Vector2(r.size.x * 0.2, 0), Vector2(r.size.x * 0.6, 36))
	_text(Vector2(r.get_center().x, r.position.y - 12.0), str(info.get("name", "")).to_upper(), 32 if is_boss else 24, Palette.ASH, false, true)
	if frame_style:
		draw_style_box(frame_style, r)
	var inner = r.grow(-12.0)
	var ratio = clampf(float(bhp) / float(bmx), 0.0, 1.0)
	var fw = round(inner.size.x * ratio / PX) * PX
	if fw > 0.0:
		draw_rect(Rect2(inner.position, Vector2(fw, inner.size.y)), color)
		draw_rect(Rect2(inner.position, Vector2(fw, PX)), Color(1, 1, 1, 0.3))
	# Phase thresholds of multi-phase bosses as notches on the bar.
	if is_boss:
		for m in info.get("marks", []):
			var mx = round((inner.position.x + inner.size.x * float(m)) / PX) * PX
			draw_rect(Rect2(Vector2(mx - PX * 0.5, inner.position.y - PX), Vector2(PX, inner.size.y + PX * 2.0)), Color("fee761") if ratio > float(m) else Color(1, 1, 1, 0.35))

func _draw_banner() -> void:
	if Game.banner_t <= 0.0 or Game.banner == "":
		return
	var vp = get_viewport_rect().size
	var t = Game.banner_t
	var a = clampf(t / 0.3, 0.0, 1.0)
	var y = vp.y * 0.30
	var text = Game.banner.to_upper()
	var size = 64 if text.length() <= 14 else 48
	var font: Font = Fonts.display
	var w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var sub = Game.banner_sub.to_upper()
	var band = Rect2(Vector2(0, y - size - 18.0), Vector2(vp.x, size + 42.0 + (76.0 if sub != "" else 0.0)))
	draw_rect(band, Color(0.08, 0.04, 0.06, 0.68 * a))
	draw_rect(Rect2(band.position + Vector2(0, PX), Vector2(vp.x, PX * 0.5)), Color(Palette.EMBER, 0.45 * a))
	draw_rect(Rect2(band.position + Vector2(0, band.size.y - PX * 1.5), Vector2(vp.x, PX * 0.5)), Color(Palette.EMBER, 0.45 * a))
	draw_rect(Rect2(band.position, Vector2(vp.x, PX)), Color(Palette.GOLD, 0.85 * a))
	draw_rect(Rect2(band.position + Vector2(0, band.size.y - PX), Vector2(vp.x, PX)), Color(Palette.GOLD, 0.85 * a))
	var p = Vector2((vp.x - w) * 0.5, y).round()
	draw_string(font, p + Vector2(0, 6), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.1, 0.05, 0.07, a))
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(Color("fee761") if Game.phase == Game.Phase.VICTORY else Palette.ASH, a))
	if sub != "":
		# up to two centred lines inside the band (foe blurbs are a sentence)
		var sp = Vector2(40.0, y + 44.0).round()
		var sw = vp.x - 80.0
		draw_multiline_string(font, sp + Vector2(0, 4), sub, HORIZONTAL_ALIGNMENT_CENTER, sw, 26, 2, Color(0.1, 0.05, 0.07, a))
		draw_multiline_string(font, sp, sub, HORIZONTAL_ALIGNMENT_CENTER, sw, 26, 2, Color(Palette.GOLD, a))

func _draw_stick() -> void:
	if joy > 0.04 and stick != null and stick.held:
		var a: Vector2 = stick.press_pos
		var b: Vector2 = stick.last_pos
		var delta: Vector2 = b - a
		if delta.length() > 30.0:
			delta = delta.normalized() * 30.0
		var col = Color(Palette.ASH, 0.4 * joy)
		var n = 16
		for k in n:
			var ang = TAU * float(k) / float(n)
			var p = (a + Vector2(cos(ang), sin(ang)) * 36.0).round()
			draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), col)
		draw_rect(Rect2((a + delta).round() - Vector2(9, 9), Vector2(18, 18)), Color(Palette.EMBER, 0.7 * joy))
