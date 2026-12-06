extends Node2D

const SpawnMath = preload("res://scripts/spawn_math.gd")
const PixelMotion = preload("res://scripts/pixel_motion.gd")

var facing = Vector2.UP
var moving = false
var dash_left = 0.0
var dash_cd_left = 0.0
var dash_dir = Vector2.UP
var dash_cd_max = 2.25
var anim = 0.0
var held = false
var press_pos = Vector2.ZERO
var press_ms = 0
var last_pos = Vector2.ZERO
var last_ms = 0
var moved = false
var using_touch = false
var ignore_mouse_until = 0
var inject = false
var injected_dir = Vector2.ZERO
var weapons: Node = null
var body: Sprite2D
var ready_pulse = 0.0
var joy = 0.0
var blink_ok := true
var armor_mat: ShaderMaterial = null
# Code-driven motion (all in whole art pixels; see shaders/actor.gdshader)
var sword: Sprite2D
var sword_mat: ShaderMaterial
var tomb_mat: ShaderMaterial
var spawn_age := 9.0
var land_t := 0.0
var swing_t := 0.0
var swing_cd := 0.0
var swing_from := 0
var swing_dir := 1
var swing_k := 1
var slide_vel := Vector2.ZERO
var motion := {"squash": 0, "widen": 0, "lean": 0, "hop": 0}
const SWING_TIME := 0.18
const SWING_STEPS := 6
const HAND := Vector2(36, 12)
## Weapons that draw their own held item; the knight's sword steps aside for them.
const OWN_HELD := ["hammer", "lance", "fan", "pike", "crossbow", "bombs", "frost", "totem", "scythe", "boomerang"]

func _ready() -> void:
	var shadow = preload("res://scripts/knight_overlay.gd").new()
	shadow.mode = "shadow"
	shadow.z_index = -2
	shadow.name = "Shadow"
	add_child(shadow)
	body = Sprite2D.new()
	body.name = "Body"
	body.centered = true
	body.z_index = 0
	body.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(body)
	sword = Sprite2D.new()
	sword.name = "Sword"
	sword.centered = true
	sword.z_index = 1
	sword.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sword_mat = ShaderMaterial.new()
	sword_mat.shader = load("res://shaders/actor.gdshader")
	sword_mat.set_shader_parameter("art_px", 6.0)
	sword_mat.set_shader_parameter("pad", 0.0)
	sword_mat.set_shader_parameter("outline_color", Game.KNIGHT_OUTLINE)
	sword.material = sword_mat
	add_child(sword)
	var swing = preload("res://scripts/knight_overlay.gd").new()
	swing.mode = "swing"
	swing.z_index = 4
	swing.name = "Swing"
	add_child(swing)
	var ring = preload("res://scripts/knight_overlay.gd").new()
	ring.mode = "ring"
	ring.z_index = 3
	ring.name = "DashRing"
	add_child(ring)

func reset_motion() -> void:
	dash_left = 0.0
	dash_cd_left = 0.0
	held = false
	moved = false
	moving = false
	facing = Vector2.UP
	ready_pulse = 0.0
	spawn_age = 0.0
	land_t = 0.0
	swing_t = 0.0
	swing_cd = 0.0
	slide_vel = Vector2.ZERO

func dash_ratio() -> float:
	if dash_cd_max <= 0.01:
		return 1.0
	return clampf(1.0 - dash_cd_left / dash_cd_max, 0.0, 1.0)

func tick(dt: float) -> void:
	anim += dt
	spawn_age += dt
	land_t = max(0.0, land_t - dt)
	swing_cd = max(0.0, swing_cd - dt)
	if swing_t > 0.0:
		swing_t = max(0.0, swing_t - dt)
	ready_pulse = max(0.0, ready_pulse - dt)
	if held:
		joy = 1.0
	else:
		joy = max(0.0, joy - dt * 2.4)
	var can_move = Game.phase == Game.Phase.PLAY and Game.hp > 0
	if not can_move:
		moving = false
		dash_left = 0.0
		if Game.phase != Game.Phase.PLAY:
			held = false
		_sync_body()
		return
	dash_cd_max = float(Game.stats.get("dash_cd", 2.25))
	var was_cd = dash_cd_left
	if dash_cd_left > 0.0:
		dash_cd_left = max(0.0, dash_cd_left - dt)
		if was_cd > 0.0 and dash_cd_left <= 0.0:
			ready_pulse = 0.45
			AudioDirector.play("ready", 0.05, 1.15)
	var speed = float(Game.stats.move_speed)
	if dash_left > 0.0:
		position += dash_dir * float(Game.stats.dash_speed) * dt
		dash_left -= dt
		if dash_left <= 0.0:
			land_t = 0.1
		moving = true
		if weapons:
			weapons.notify_dash_point(global_position, true)
		if fx_ok():
			_fx().ghost(global_position, facing, Game.cape_color())
	else:
		var dir = Vector2.ZERO
		if inject:
			dir = injected_dir
		else:
			dir = _keyboard_dir()
			if held and moved:
				# Screen-space drag. A following camera must not turn the finger into a world point.
				var drag = last_pos - press_pos
				if drag.length() > 8.0:
					dir = drag.normalized()
				else:
					dir = Vector2.ZERO
		# Cold auras, webs and pools slow the step; on ice the knight carries
		# momentum (turns and stops take a moment). Dash ignores both.
		speed *= Game.move_mult
		var want = Vector2.ZERO
		if dir.length_squared() > 0.01:
			facing = dir.normalized()
			want = facing * speed
		if Game.on_ice:
			slide_vel = slide_vel.lerp(want, clampf(dt * 2.6, 0.0, 1.0))
		else:
			slide_vel = want
		if slide_vel.length_squared() > 4.0:
			position += slide_vel * dt
			moving = true
		else:
			moving = false
		if weapons:
			weapons.notify_dash_point(global_position, false)
	_clamp()
	_sync_body()

func _clamp() -> void:
	# Knight sprite is 104x160, drawn 6px above the body point. Only the outer field edge stops him.
	position = SpawnMath.fit_in_field(position, Vector2(52, 86))

func try_dash(dir: Vector2) -> bool:
	if Game.phase != Game.Phase.PLAY or Game.hp <= 0 or Game.suspended:
		return false
	if Game.input_lock > 0.0 and not inject:
		return false
	if dash_cd_left > 0.0 or dash_left > 0.0:
		return false
	if dir.length() < 0.1:
		dir = facing
	if dir.length() < 0.1:
		dir = Vector2.UP
	dash_dir = dir.normalized()
	facing = dash_dir
	dash_left = float(Game.stats.dash_time)
	dash_cd_left = float(Game.stats.dash_cd)
	dash_cd_max = dash_cd_left
	Game.iframes = max(Game.iframes, float(Game.stats.dash_iframes))
	Game.add_trauma(0.12)
	AudioDirector.play("dash", 0.02, 1.0)
	if bool(SaveManager.setting("vibration", true)) and OS.has_feature("mobile"):
		Input.vibrate_handheld(16)
	if weapons:
		weapons.on_dash(global_position, global_position + dash_dir * float(Game.stats.dash_speed) * float(Game.stats.dash_time))
	return true

func _keyboard_dir() -> Vector2:
	var d = Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		d.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		d.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		d.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		d.y += 1
	if d.length_squared() > 1.0:
		d = d.normalized()
	return d

func _unhandled_input(event: InputEvent) -> void:
	# Taps on the pause screen never reach the knight, and a finger that was down when
	# the game paused is let go, so the knight does not walk off on resume.
	if Game.suspended:
		held = false
		moved = false
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE or event.physical_keycode == KEY_SPACE:
			try_dash(facing if _keyboard_dir() == Vector2.ZERO else _keyboard_dir())
			return
	if event is InputEventScreenTouch:
		using_touch = true
		ignore_mouse_until = Time.get_ticks_msec() + 400
		if event.pressed:
			_down(event.position)
		else:
			_up(event.position)
	elif event is InputEventScreenDrag:
		using_touch = true
		ignore_mouse_until = Time.get_ticks_msec() + 400
		_move(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if Time.get_ticks_msec() < ignore_mouse_until:
			return
		if event.pressed:
			_down(event.position)
		else:
			_up(event.position)
	elif event is InputEventMouseMotion and held and not using_touch:
		_move(event.position)

func _down(screen: Vector2) -> void:
	AudioDirector.unlock_from_gesture()
	held = true
	moved = false
	press_pos = screen
	press_ms = Time.get_ticks_msec()
	last_pos = screen
	last_ms = press_ms

func _move(screen: Vector2) -> void:
	if not held:
		return
	if screen.distance_to(press_pos) > 10.0:
		moved = true
	last_pos = screen
	last_ms = Time.get_ticks_msec()

func _up(screen: Vector2) -> void:
	if Game.phase == Game.Phase.TITLE:
		if screen.distance_to(press_pos) < 24.0:
			AudioDirector.unlock_from_gesture()
			Game.open_stages()
		held = false
		return
	var travel = screen.distance_to(press_pos)
	var dt_ms = Time.get_ticks_msec() - press_ms
	var flick = travel > 48.0 and dt_ms < 220
	if flick:
		try_dash(screen - press_pos)
	elif travel < 22.0 and dt_ms < 220:
		try_dash(facing)
	held = false
	moved = false

func fx_ok() -> bool:
	return _fx() != null

func _fx():
	var n = get_tree().root.find_child("FX", true, false) if is_inside_tree() else null
	return n

## Cosmetic armor and cape colours are drawn on the knight itself (colour only).
func _apply_armor(hurt: bool, fallen: bool) -> void:
	if fallen:
		# The headstone keeps its own colours but still gets the motion shader.
		if tomb_mat == null:
			tomb_mat = ShaderMaterial.new()
			tomb_mat.shader = load("res://shaders/actor.gdshader")
			tomb_mat.set_shader_parameter("pad", 2.0)
		body.material = tomb_mat
		tomb_mat.set_shader_parameter("squash", float(motion.squash))
		tomb_mat.set_shader_parameter("widen", float(motion.widen))
		return
	var hf = PixelMotion.hit_flash(Game.hurt_flash if hurt else 0.0, Game.HURT_FLASH)
	armor_mat = Game.paint_armor(armor_mat, hf[0])
	armor_mat.set_shader_parameter("flash_color", hf[1])
	armor_mat.set_shader_parameter("squash", float(motion.squash))
	armor_mat.set_shader_parameter("widen", float(motion.widen))
	armor_mat.set_shader_parameter("lean", float(motion.lean) * (-1.0 if body.flip_h else 1.0))
	body.material = armor_mat

## Pixel-stepped motion for a single-frame sprite. Returns whole art pixels:
## squash (+taller/-shorter), widen, lean (screen-space, + = right) and hop (screen px).
static func pose(state: String, t: float, face_x: float, spawn: float, land: float) -> Dictionary:
	var m = {"squash": 0, "widen": 0, "lean": 0, "hop": 0}
	var side = 0
	if face_x > 0.35:
		side = 1
	elif face_x < -0.35:
		side = -1
	match state:
		"run":
			# Two beats per stride: stretched and up, then squashed on the contact.
			if int(t * 9.0) % 2 == 0:
				m.squash = 1
				m.hop = -6
			else:
				m.squash = -1
				m.widen = 1
			m.lean = side
		"idle":
			m.squash = 1 if int(t * 1.6) % 2 == 0 else 0
		"dash":
			m.squash = -1
			m.widen = 2
			m.lean = side * 2
		"hurt":
			m.squash = -1
			m.widen = 1
		"attack":
			m.lean = side
		"death":
			pass
	if land > 0.0:
		m.squash = -2
		m.widen = 2
	# Spawn pop: half size, overshoot, settle.
	var pop = PixelMotion.spawn_pop(spawn, 2)
	if pop != 0:
		m.squash = pop
		m.widen = pop
		m.hop = 0
	return m

func _start_swing() -> void:
	var dir = facing
	if weapons and weapons.has_method("aim_dir"):
		dir = weapons.aim_dir(global_position, facing, 420.0)
	swing_dir = 1 if dir.x >= 0.0 else -1
	var k = ArtBank.sword_step(dir.angle())
	swing_from = posmod(k - swing_dir * 3, ArtBank.SWORD_STEPS)
	swing_t = SWING_TIME
	swing_cd = SWING_TIME + 0.14

func swing_progress() -> float:
	if swing_t <= 0.0:
		return -1.0
	return 1.0 - swing_t / SWING_TIME

func _sync_sword(fallen: bool) -> void:
	if sword == null:
		return
	var show = not fallen and ArtBank.sword_turns.size() == ArtBank.SWORD_STEPS and not (Game.weapon_id in OWN_HELD)
	sword.visible = show
	if not show:
		return
	var flip = body.flip_h
	if Game.attack_t > 0.0 and swing_t <= 0.0 and swing_cd <= 0.0 and Game.phase == Game.Phase.PLAY:
		_start_swing()
	var k = 15 if flip else 1  # resting: blade up, tipped outward
	if swing_t > 0.0:
		var step = int(floor(swing_progress() * float(SWING_STEPS)))
		k = posmod(swing_from + swing_dir * step, ArtBank.SWORD_STEPS)
	swing_k = k
	sword.texture = ArtBank.sword_turns[k]
	var hand = Vector2(-HAND.x if flip else HAND.x, HAND.y)
	sword.position = hand + Vector2(float(motion.lean) * 6.0, float(motion.hop))
	sword.modulate = body.modulate
	var hf = PixelMotion.hit_flash(Game.hurt_flash, Game.HURT_FLASH)
	sword_mat.set_shader_parameter("flash", hf[0])
	sword_mat.set_shader_parameter("flash_color", hf[1])
	var pop = PixelMotion.spawn_pop(spawn_age, 2)
	sword.visible = pop == 0

func _sync_body() -> void:
	if body == null:
		return
	var fallen = Game.phase == Game.Phase.DEAD
	var state = "idle"
	if fallen:
		state = "death"
	elif Game.hurt_flash > 0.0:
		state = "hurt"
	elif dash_left > 0.0:
		state = "dash"
	elif Game.attack_t > 0.0:
		state = "attack"
	elif moving:
		state = "run"
	var tex = ArtBank.hero_frame(Game.hero_id(), state, anim if state != "attack" else Game.attack_t)
	body.texture = tex
	body.visible = tex != null
	body.flip_h = facing.x < -0.15
	# The pack knight is one frame; the motion is code: hop, squash/stretch, lean, pop.
	motion = pose(state, anim, facing.x if (moving or state == "dash") else 0.0, spawn_age, land_t)
	body.position = Vector2(0.0, -12.0 + float(motion.hop))
	body.rotation = 0.0
	body.scale = Vector2.ONE
	_apply_armor(state == "hurt" and not fallen, fallen)
	if fallen:
		body.modulate = Color(0.8, 0.78, 0.8)
	elif Game.hurt_flash > 0.0:
		body.modulate = Color.WHITE
	elif blink_ok and Game.iframes > 0.0 and dash_left <= 0.0 and int(anim * 20.0) % 2 == 0:
		body.modulate = Color(1, 1, 1, 0.55)
	else:
		body.modulate = Color.WHITE
	_sync_sword(fallen)
	for n in ["DashRing", "Swing"]:
		var o = get_node_or_null(n)
		if o:
			o.queue_redraw()
	var shadow = get_node_or_null("Shadow")
	if shadow:
		shadow.visible = not fallen
		shadow.queue_redraw()
