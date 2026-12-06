extends Control

## First-run tutorial: three short prompts on a brand-new save.
##   1 DRAG TO MOVE   - done after the knight has walked a little
##   2 FLICK TO DASH  - done on the first dash
##   3 PICK ONE       - shown over the first draft, done once a card is taken
## It never pauses or blocks play (only the SKIP button takes taps), and once it is
## finished or skipped `tutorial_done` is saved so it never shows again.

enum Step { OFF, MOVE, DASH, WAIT_DRAFT, DRAFT, DONE }

const MOVE_NEED := 260.0
const MIN_SHOW := 1.0

var step: int = Step.OFF
var shown := 0.0
var moved := 0.0
var last_pos := Vector2.ZERO
var skip_button: Button = null
var panel_style: StyleBox

static func wanted(data: Dictionary) -> bool:
	return not bool(data.get("tutorial_done", false))

## Pure step logic so tests can drive it without a scene.
## `moved` is the distance walked during the current step, `dashed` whether a dash
## started this frame, `phase` the current Game phase.
static func advance(cur: int, moved_dist: float, dashed: bool, phase: int, shown_for: float) -> int:
	match cur:
		Step.MOVE:
			if moved_dist >= MOVE_NEED and shown_for >= MIN_SHOW:
				return Step.DASH
			if phase == Game.Phase.DRAFT:
				return Step.DRAFT
		Step.DASH:
			if dashed and shown_for >= 0.3:
				return Step.WAIT_DRAFT
			if phase == Game.Phase.DRAFT:
				return Step.DRAFT
		Step.WAIT_DRAFT:
			if phase == Game.Phase.DRAFT:
				return Step.DRAFT
		Step.DRAFT:
			if phase == Game.Phase.PLAY or phase == Game.Phase.REPLACE:
				return Step.DONE
	return cur

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	panel_style = ArtBank.ui_style("plaque", 2, 0, 0)
	skip_button = Button.new()
	skip_button.text = "SKIP TIPS"
	skip_button.focus_mode = Control.FOCUS_NONE
	skip_button.add_theme_font_override("font", Fonts.display)
	skip_button.add_theme_font_size_override("font_size", 26)
	skip_button.add_theme_color_override("font_color", Palette.ASH)
	skip_button.add_theme_color_override("font_pressed_color", Color("fee761"))
	skip_button.add_theme_color_override("font_hover_color", Palette.ASH)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.07, 0.09, 0.78)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	for k in ["normal", "hover", "pressed"]:
		skip_button.add_theme_stylebox_override(k, sb)
	skip_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	skip_button.pressed.connect(skip)
	add_child(skip_button)
	visible = false

func start_if_new(player_pos: Vector2) -> void:
	if not wanted(SaveManager.data):
		step = Step.OFF
		visible = false
		return
	step = Step.MOVE
	shown = 0.0
	moved = 0.0
	last_pos = player_pos
	visible = true

func active() -> bool:
	return step != Step.OFF and step != Step.DONE

func skip() -> void:
	AudioDirector.play("ui", 0.02, 1.05)
	finish()

func finish() -> void:
	step = Step.DONE
	visible = false
	SaveManager.data.tutorial_done = true
	SaveManager.save_now()

func stop() -> void:
	if step != Step.DONE:
		step = Step.OFF
	visible = false

func tick(dt: float, player_pos: Vector2, dashing: bool) -> void:
	if not active():
		visible = false
		return
	if Game.phase == Game.Phase.DEAD or Game.phase == Game.Phase.VICTORY or Game.phase == Game.Phase.TITLE:
		stop()
		return
	# Let the stage-name banner finish first so the two never stack.
	if Game.banner_t > 0.0 and step == Step.MOVE:
		visible = false
		last_pos = player_pos
		return
	shown += dt
	if Game.phase == Game.Phase.PLAY:
		moved += player_pos.distance_to(last_pos)
	last_pos = player_pos
	var nxt = advance(step, moved, dashing, Game.phase, shown)
	if nxt != step:
		step = nxt
		shown = 0.0
		moved = 0.0
		if step == Step.DONE:
			finish()
			return
	visible = step != Step.WAIT_DRAFT
	var vp = get_viewport_rect().size
	var safe = Game.safe_insets
	skip_button.position = Vector2(vp.x - maxf(28.0, safe.z) - skip_button.size.x, vp.y - maxf(40.0, safe.w + 24.0) - skip_button.size.y)
	queue_redraw()

func lines() -> Array:
	match step:
		Step.MOVE:
			return ["1/3", "DRAG TO MOVE", "Touch anywhere and slide. Your blade cuts on its own."]
		Step.DASH:
			return ["2/3", "FLICK TO DASH", "Swipe fast to dash through danger."]
		Step.DRAFT:
			return ["3/3", "PICK ONE", "Each pick makes this run stronger. Tap a card."]
	return []

## Where the tip panel sits. Move/dash tips: under the HUD plaque (and under a boss
## bar's slot). Pick tip: at the bottom, above the SKIP button, so the HUD
## and the draft header and cards stay visible.
const PANEL_H := 196.0

static func panel_rect(vp: Vector2, safe: Vector4, st: int, skip_h: float) -> Rect2:
	var w = minf(vp.x - 96.0, 900.0)
	var y = safe.y + 220.0
	if st == Step.DRAFT:
		y = vp.y - maxf(40.0, safe.w + 24.0) - skip_h - 20.0 - PANEL_H
	return Rect2(Vector2((vp.x - w) * 0.5, y), Vector2(w, PANEL_H))

func _draw() -> void:
	var l = lines()
	if l.is_empty():
		return
	var vp = get_viewport_rect().size
	var r = panel_rect(vp, Game.safe_insets, step, skip_button.size.y if skip_button else 64.0)
	if panel_style != null:
		draw_style_box(panel_style, r)
	else:
		draw_rect(r, Color(0.12, 0.07, 0.09, 0.85))
	var pulse = 0.85 + 0.15 * sin(Game.clock * 5.0)
	var f: Font = Fonts.display
	var fb: Font = Fonts.body
	var c = r.position + Vector2(r.size.x * 0.5, 0)
	_center(f, l[0], c + Vector2(0, 46), 24, Palette.ASH_DIM)
	_center(f, l[1], c + Vector2(0, 104), 52, Color(1.0, 0.906, 0.38, pulse))
	_center(fb, l[2], c + Vector2(0, 158), Fonts.px(30, false), Palette.ASH)

func _center(f: Font, text: String, at: Vector2, size: int, col: Color) -> void:
	var tw = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p = (at - Vector2(tw * 0.5, 0)).round()
	draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 10, Color("2a161c"))
	draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
