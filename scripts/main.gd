extends Node2D

const SpawnMath = preload("res://scripts/spawn_math.gd")

var arena: Node2D
var wave: Node2D
var player: Node2D
var weapons: Node2D
var fx: Node2D
var hud: Control
var menus: CanvasLayer
var tutorial: Control
var vignette: ColorRect
var cam: Camera2D
var store_mode = false
var layout_mode = false
var perf_mode = false
var store_fight = false
## Store screenshot 01 is staged as a ring around the knight (two loose rings, held in
## place while the blades work) so the knight reads as surrounded, not chased.
var store_ring: Array = []
var rng = RandomNumberGenerator.new()

var hazards: Node2D
var darkness: Node2D
var gallery_mode := false

func _ready() -> void:
	rng.randomize()
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--gallery"):
			gallery_mode = true
	store_mode = "--store" in OS.get_cmdline_user_args()
	layout_mode = false
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--layout"):
			layout_mode = true
		if str(a) == "--perf":
			perf_mode = true
	# Store screenshots are grabbed at 1080x1620 and get a 300 px caption band on top.
	if not layout_mode:
		DisplayServer.window_set_size(Vector2i(1080, 1620) if store_mode else Vector2i(1080, 1920))
	if store_mode:
		get_window().content_scale_size = Vector2i(1080, 1620)
	cam = Camera2D.new()
	cam.enabled = true
	add_child(cam)
	cam.make_current()
	arena = preload("res://scripts/arena.gd").new()
	arena.name = "Arena"
	add_child(arena)
	wave = preload("res://scripts/wave_director.gd").new()
	wave.name = "Wave"
	add_child(wave)
	player = preload("res://scripts/player.gd").new()
	player.name = "Player"
	player.z_index = 2
	add_child(player)
	weapons = preload("res://scripts/weapon_controller.gd").new()
	weapons.name = "Weapons"
	player.add_child(weapons)
	player.weapons = weapons
	weapons.wave = wave
	weapons.z_index = 4
	fx = preload("res://scripts/fx.gd").new()
	fx.name = "FX"
	fx.z_index = 1
	add_child(fx)
	wave.fx = fx
	wave.arena = arena
	hazards = preload("res://scripts/hazards.gd").new()
	hazards.name = "Hazards"
	add_child(hazards)
	move_child(hazards, arena.get_index() + 1)
	hazards.wave = wave
	hazards.fx = fx
	wave.hazards = hazards
	darkness = preload("res://scripts/darkness.gd").new()
	darkness.name = "Darkness"
	add_child(darkness)
	weapons.fx = fx
	var vlayer = CanvasLayer.new()
	vlayer.layer = 5
	add_child(vlayer)
	vignette = ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.color = Color.WHITE
	var mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/vignette.gdshader")
	vignette.material = mat
	vlayer.add_child(vignette)
	var hlayer = CanvasLayer.new()
	hlayer.layer = 10
	add_child(hlayer)
	hud = preload("res://scripts/hud.gd").new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hlayer.add_child(hud)
	menus = preload("res://scripts/menus.gd").new()
	add_child(menus)
	# First-run tips sit above the menus (the draft tip shows over the cards)
	# but only the SKIP button takes input.
	var tlayer = CanvasLayer.new()
	tlayer.layer = 35
	add_child(tlayer)
	tutorial = preload("res://scripts/tutorial.gd").new()
	tutorial.name = "Tutorial"
	tlayer.add_child(tutorial)
	Game.run_started.connect(_on_run_started)
	Game.returned_title.connect(_on_returned_title)
	Game.phase_changed.connect(_on_phase)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_center_player()
	_apply_camera()
	_sync_actor_visibility()
	if store_mode:
		call_deferred("_run_store")
	if layout_mode:
		call_deferred("_run_layout")
	if perf_mode:
		call_deferred("_run_perf")
	# The gallery is a dev tool kept under tests/, so it is not in release builds.
	if gallery_mode and ResourceLoader.exists("res://tests/gallery.gd"):
		var g = load("res://tests/gallery.gd").new()
		g.name = "Gallery"
		add_child(g)
		g.call_deferred("run", self)

## The fight pauses when the app loses focus or goes to the background, and the
## Android back button pauses (or resumes, or goes back to the title from a menu).
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			if not (store_mode or gallery_mode or perf_mode or layout_mode):
				Game.pause()
				SaveManager.save_now()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			back_pressed()

func back_pressed() -> void:
	if Game.phase == Game.Phase.PLAY:
		if Game.suspended:
			Game.resume()
		else:
			Game.pause()
	elif Game.phase == Game.Phase.TITLE:
		# Android back on the title leaves the app, as Android players expect. Desktop and web
		# Escape never quits.
		if OS.has_feature("android"):
			SaveManager.save_now()
			get_tree().quit()
	elif Game.phase == Game.Phase.DEAD or Game.phase == Game.Phase.VICTORY:
		if Game.pending_drop == "" and Game.pending_relic == "":
			Game.to_title()
	elif Game.phase != Game.Phase.DRAFT and Game.phase != Game.Phase.REPLACE:
		Game.back_to_title()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or event.keycode == KEY_P):
		if Game.phase != Game.Phase.TITLE:
			back_pressed()

func _process(dt: float) -> void:
	if gallery_mode:
		return
	if perf_mode:
		_drive_perf()
		return
	if store_mode:
		_drive_store(dt)
	simulate(dt)

func simulate(dt: float) -> void:
	dt = minf(dt, 0.05)
	if Game.suspended and not Game.soak:
		return
	Game.clock += dt
	Game.attack_t = max(0.0, Game.attack_t - dt)
	Game.banner_t = max(0.0, Game.banner_t - dt)
	Game.kill_stop_cd = max(0.0, Game.kill_stop_cd - dt)
	Game.coin_pulse = max(0.0, Game.coin_pulse - dt)
	Game.draft_flash = max(0.0, Game.draft_flash - dt)
	_layout()
	if Game.hitstop > 0.0 and not Game.soak:
		Game.hitstop = max(0.0, Game.hitstop - dt)
		fx.tick(dt)
		hud.set_dash_ratio(player.dash_ratio())
		hud.refresh(player)
		hud.tick(dt)
		menus.tick(dt)
		_shake(dt)
		_vignette()
		_apply_camera()
		return
	var phase = Game.phase
	var ambience = phase == Game.Phase.TITLE or phase == Game.Phase.TREE or phase == Game.Phase.SETTINGS or phase == Game.Phase.WEAPONS or phase == Game.Phase.SHOP or phase == Game.Phase.STAGES or phase == Game.Phase.GEAR or phase == Game.Phase.HEROES or phase == Game.Phase.MODES or phase == Game.Phase.JOURNAL or phase == Game.Phase.SHRINE
	arena.tick(dt, ambience)
	if phase == Game.Phase.PLAY:
		Game.advance_time(dt)
	if Game.soak and Game.phase == Game.Phase.DRAFT:
		Game.choose(0)
	if Game.soak and Game.phase == Game.Phase.REPLACE:
		Game.confirm_replace(0)
	Game.player_pos = player.position
	var p0 = PerfProbe.begin()
	player.tick(dt)
	PerfProbe.end("sim_player", p0)
	Game.player_pos = player.position
	# Weapons resolve before contact so a foe cut by the blade does not also nick you that frame.
	p0 = PerfProbe.begin()
	weapons.tick(dt, player.position, player.facing)
	PerfProbe.end("sim_weapons", p0)
	p0 = PerfProbe.begin()
	wave.tick(dt, player.position)
	PerfProbe.end("sim_wave", p0)
	p0 = PerfProbe.begin()
	hazards.tick(dt, player.position)
	darkness.tick(player.position)
	PerfProbe.end("sim_hazards", p0)
	if Game.hurt_ping:
		Game.hurt_ping = false
		fx.number(player.position, Game.hurt_amount, true)
		fx.burst(player.position, Palette.DANGER, 8)
	p0 = PerfProbe.begin()
	fx.tick(dt)
	PerfProbe.end("sim_fx", p0)
	p0 = PerfProbe.begin()
	hud.set_dash_ratio(player.dash_ratio())
	hud.refresh(player)
	hud.tick(dt)
	menus.tick(dt)
	PerfProbe.end("sim_ui", p0)
	if tutorial:
		tutorial.tick(dt, player.position, player.dash_left > 0.0)
	_shake(dt)
	_vignette()
	_apply_camera()

const SHAKE_MAX := 16.0

## Trauma shake: offset = trauma^2 * SHAKE_MAX, rounded to whole pixels, smooth noise
## instead of white noise so it reads as a jolt, not a jitter.
func _shake(dt: float) -> void:
	Game.trauma = max(0.0, Game.trauma - dt * 2.4)
	if not bool(SaveManager.setting("shake", true)):
		Game.trauma = 0.0
	cam.offset = shake_offset(Game.trauma, Game.clock)

static func shake_offset(trauma: float, t: float) -> Vector2:
	var mag = trauma * trauma * SHAKE_MAX
	var ox = sin(t * 61.0) * 0.6 + sin(t * 37.0 + 1.3) * 0.4
	var oy = sin(t * 53.0 + 0.7) * 0.6 + sin(t * 29.0 + 2.1) * 0.4
	return Vector2(round(ox * mag), round(oy * mag))

func _vignette() -> void:
	var hurt = 0.0
	if Game.phase == Game.Phase.PLAY or Game.phase == Game.Phase.DRAFT or Game.phase == Game.Phase.REPLACE:
		if Game.max_hp > 0 and Game.hp <= 1:
			hurt = 0.45 + 0.35 * sin(Game.clock * 7.0)
		elif Game.hurt_flash > 0.0:
			hurt = 0.4
	elif Game.phase == Game.Phase.DEAD:
		hurt = 0.55
	if vignette.material is ShaderMaterial:
		vignette.material.set_shader_parameter("hurt", clampf(hurt, 0.0, 1.0))

var lay_key := Vector4(-1, -1, -1, -1)
var lay_ins := Vector4.ZERO
var lay_age := 0

func _layout() -> void:
	var vp = get_viewport_rect().size
	if vp.x < 20.0 or vp.y < 20.0:
		vp = Vector2(1080, 1920)
	# The safe area is asked of the OS when the size changes and twice a
	# second otherwise, not every frame; the vignette anchors are set once per change.
	var win = DisplayServer.window_get_size()
	var key = Vector4(vp.x, vp.y, win.x, win.y)
	lay_age += 1
	var fresh = key != lay_key or lay_age >= 30 or Game.safe_override.x >= 0.0
	if fresh:
		lay_age = 0
		lay_ins = _insets(vp)
	var ins = lay_ins
	Game.safe_insets = ins
	Game.arena_rect = SpawnMath.play_rect()
	if hud:
		hud.layout(ins, vp)
	if vignette and key != lay_key:
		vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
		vignette.offset_left = 0
		vignette.offset_top = 0
		vignette.offset_right = 0
		vignette.offset_bottom = 0
	lay_key = key

func _insets(vp: Vector2) -> Vector4:
	if Game.safe_override.x >= 0.0:
		return Game.safe_override
	var win = DisplayServer.window_get_size()
	var safe = DisplayServer.get_display_safe_area()
	if win.x <= 1 or win.y <= 1 or safe.size.x <= 1:
		return Vector4(32, 28, 32, 24)
	var sx = vp.x / float(win.x)
	var sy = vp.y / float(win.y)
	var left = safe.position.x * sx
	var top = safe.position.y * sy
	var right = (win.x - safe.end.x) * sx
	var bottom = (win.y - safe.end.y) * sy
	return Vector4(maxf(left, 28.0), maxf(top, 24.0), maxf(right, 28.0), maxf(bottom, 20.0))

func _sync_actor_visibility() -> void:
	if player == null:
		return
	var world = Game.phase == Game.Phase.PLAY or Game.phase == Game.Phase.DRAFT or Game.phase == Game.Phase.REPLACE or Game.phase == Game.Phase.VICTORY
	# Death screen shows one intact knight in the menu, not a second body on the field.
	player.visible = world

func _center_player() -> void:
	player.position = SpawnMath.stage_anchor(Game.stage_id)
	player.reset_motion()
	_apply_camera()

func _apply_camera() -> void:
	if cam == null or player == null:
		return
	var field = SpawnMath.play_rect()
	cam.limit_left = int(floor(field.position.x))
	cam.limit_top = int(floor(field.position.y))
	cam.limit_right = int(ceil(field.end.x))
	cam.limit_bottom = int(ceil(field.end.y))
	cam.position_smoothing_enabled = false
	cam.position = player.position

func _on_run_started() -> void:
	AudioDirector.set_track(str(ContentDB.biome_for_stage(Game.stage_id).get("music", "music")))
	_layout()
	_center_player()
	if tutorial and not Game.soak:
		tutorial.start_if_new(player.position)
	wave.clear_all()
	if fx:
		fx.clear_all()
	weapons.reset()
	wave.player_pos = player.position

func _on_returned_title() -> void:
	AudioDirector.set_track("music")
	wave.clear_all()
	weapons.reset()
	_center_player()

var _death_burst = false
var _last_phase := -1
func _on_phase() -> void:
	_sync_actor_visibility()
	if Game.phase == Game.Phase.DEAD and not _death_burst:
		_death_burst = true
		if fx:
			fx.poof(player.position + Vector2(0, -10), 8.0)
			fx.burst(player.position, Palette.STEEL, 10)
			fx.burst(player.position, Palette.BLOOD, 6)
	elif Game.phase == Game.Phase.PLAY:
		_death_burst = false
	if Game.phase == Game.Phase.DRAFT and _last_phase == Game.Phase.PLAY and fx:
		# Draft punch: a gold shock ring off the knight and a short white flash.
		fx.ring(player.position, 140.0, Palette.GOLD)
		fx.ring(player.position, 220.0, Color("fee761"))
		fx.burst(player.position + Vector2(0, -30), Color("fee761"), 12)
		Game.add_trauma(0.2)
	if Game.phase == Game.Phase.PLAY and (_last_phase == Game.Phase.DRAFT or _last_phase == Game.Phase.REPLACE) and fx:
		var taken := ""
		if Game.last_pick != "" and Game.ranks.has(Game.last_pick):
			taken = Game.slot_label(Game.last_pick)
		if Game.banner_t > 0.0 and Game.banner != "":
			taken = Game.banner
		if taken != "":
			fx.label(player.position + Vector2(0, -120), taken.to_upper())
		fx.ring(player.position, 110.0, Palette.GOLD)
	if Game.phase == Game.Phase.VICTORY and fx:
		fx.ring(player.position, 200.0, Palette.GOLD)
		fx.burst(player.position + Vector2(0, -40), Color("fee761"), 14)
	_last_phase = Game.phase

# ---------------------------------------------------------------- store shots
## --store: real gameplay moments for the store page, grabbed at 1080x1620 into
## builds/store_raw/. tools/store_shots.py adds the caption band (1080x1920).
## Foes are never stunned and the knight never blinks: he is kept alive by
## refilling hp and i-frames, which have no visual of their own with blink_ok off.
var store_t := 0.0

func _drive_store(dt: float) -> void:
	store_t += dt
	if not store_fight or Game.phase != Game.Phase.PLAY:
		return
	Game.hp = Game.max_hp
	Game.iframes = 1.0
	Game.banner_t = 0.0
	player.blink_ok = false
	player.inject = true
	player.injected_dir = Vector2(cos(store_t * 1.3), sin(store_t * 0.9)).normalized() * 0.15
	if not store_ring.is_empty():
		_store_hold_ring()
		return
	if wave.live.size() < 26:
		var k = ["basic", "fast", "basic", "ranged", "splitter", "basic"][int(store_t * 13.0) % 6]
		wave.spawn_kind(k, true)
		var a2 = store_t * 7.3
		var f = wave.live.back()
		f.pos = player.position + Vector2(cos(a2), sin(a2) * 1.4) * (300.0 + 90.0 * float(int(store_t * 10.0) % 3))
		f.hp = f.max_hp * 3

func _store_ring_slots() -> Array:
	var slots: Array = []
	var kinds_in = ["basic", "fast", "basic", "splitter", "basic", "fast", "basic", "splitter"]
	var kinds_out = ["tank", "ranged", "basic", "elite", "fast", "basic", "ranged", "basic", "fast", "basic"]
	for i in kinds_in.size():
		var a = TAU * (float(i) + 0.5) / float(kinds_in.size()) + 0.12 * sin(float(i) * 2.3)
		slots.append([kinds_in[i], Vector2(cos(a), sin(a) * 1.12) * (156.0 + 10.0 * float(i % 2))])
	for i in kinds_out.size():
		var a = TAU * float(i) / float(kinds_out.size()) + 0.2 * sin(float(i) * 1.7)
		slots.append([kinds_out[i], Vector2(cos(a), sin(a) * 1.18) * (300.0 + 26.0 * float(i % 3))])
	return slots

## Every frame: each ring slot holds one foe (refilled when one falls), swaying a
## few px so the crowd looks alive. The knight stands still and the blades cut.
func _store_hold_ring() -> void:
	player.injected_dir = Vector2.ZERO
	var taken := {}
	for f in wave.live:
		if not f.alive or f.boss:
			continue
		var slot = int(f.get_meta("ring", -1)) if f.has_meta("ring") else -1
		if slot < 0 or taken.has(slot):
			continue
		taken[slot] = true
		var off: Vector2 = store_ring[slot][1]
		var sway = Vector2(sin(store_t * 3.1 + float(slot)), cos(store_t * 2.7 + float(slot) * 1.3)) * 4.0
		f.pos = player.position + off + sway
		f.intro = 0.0
	for i in store_ring.size():
		if taken.has(i):
			continue
		if wave.spawn_kind(str(store_ring[i][0]), true):
			var nf = wave.live.back()
			nf.set_meta("ring", i)
			nf.pos = player.position + store_ring[i][1]
			nf.hp = nf.max_hp * 2

func _store_wait(t: float) -> void:
	await get_tree().create_timer(t).timeout

func _store_grab(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img = get_viewport().get_texture().get_image()
	var dir := ProjectSettings.globalize_path("res://builds/store_raw")
	DirAccess.make_dir_recursive_absolute(dir)
	var err = img.save_png(dir + "/%s.png" % name)
	print("STORE ", name, " ", img.get_width(), "x", img.get_height(), " ", err)

func _store_crowd(kinds: Array, near: float) -> void:
	for i in kinds.size():
		wave.spawn_kind(kinds[i], true)
		var a = TAU * float(i) / float(kinds.size())
		var d = near + 110.0 * float(i % 3)
		var f = wave.live.back()
		f.pos = player.position + Vector2(cos(a), sin(a) * 1.3) * d
		f.hp = f.max_hp * 3

## Keeps a boss at a fixed offset from the knight for `t` seconds (the knight
## drifts, the camera follows), then lets the fight run on its own.
func _store_hold_boss(kind: String, offset: Vector2, t: float) -> void:
	var t0 = store_t
	while store_t - t0 < t:
		for f in wave.live:
			if f.alive and f.kind == kind:
				f.pos = player.position + offset
				f.intro = 0.0
		await get_tree().process_frame

func _run_store() -> void:
	var snap: Dictionary = SaveManager.data.duplicate(true)
	var d: Dictionary = SaveManager.data
	d.tutorial_done = true
	d.cleared_stages = []
	for i in range(1, 13):
		d.cleared_stages.append(i)
	d.unlocked_weapons = ["orbit", "hammer", "chain", "lance", "fan"]
	d.selected_weapon = "orbit"
	d.ash = 742
	var grng = RandomNumberGenerator.new()
	grng.seed = 1620
	var Rules = load("res://scripts/gear_logic.gd")
	for id in ["ash_cowl", "ember_hood", "kindling_crest", "cinder_crown", "ash_vest", "ember_plate", "kindling_hauberk"]:
		var piece: Dictionary = ContentDB.gear_item(id)
		if not piece.is_empty():
			Rules.grant_piece(id, Rules.roll_subs(str(piece.stat), int(piece.tier), grng))
	for id in ["cinder_crown", "kindling_hauberk"]:
		Rules.equip_piece(id)
	for c in ContentDB.gear_order:
		if str(ContentDB.gear_item(c).get("slot", "")) == "charm" and int(ContentDB.gear_item(c).get("tier", 0)) == 3:
			var cp: Dictionary = ContentDB.gear_item(c)
			Rules.grant_piece(str(c), Rules.roll_subs(str(cp.stat), 3, grng))
			Rules.equip_piece(str(c))
			break
	await _store_wait(0.8)
	# 01 busy fight (orbit blades, stage 7)
	Game.armed_mutator = ""
	Game.begin_stage(7)
	Game.banner_t = 0.0
	for id in ["twin_circuit", "fast_orbit", "keen_edge", "wide_orbit"]:
		Game.commit_upgrade(id)
	wave.clear_all()
	store_ring = _store_ring_slots()
	store_fight = true
	await _store_wait(1.1)
	# grab mid-swing with a few numbers up
	var t01 = store_t
	while store_t - t01 < 3.0:
		var sp = player.swing_progress()
		if sp >= 0.3 and sp <= 0.75 and fx.texts.size() >= 2:
			break
		await get_tree().process_frame
	await _store_grab("01_fight")
	store_ring = []
	# 02 draft over the same fight
	await _store_wait(0.1)
	player.inject = false
	Game.open_draft()
	await _store_wait(0.75)
	await _store_grab("02_draft")
	Game.choose(0)
	# 04 another weapon: the hammer in a crowd
	Game.to_title()
	d.selected_weapon = "hammer"
	Game.begin_stage(8)
	Game.banner_t = 0.0
	Game.commit_upgrade("keen_edge")
	_store_crowd(["basic", "basic", "fast", "basic", "splitter", "basic", "ranged", "basic", "fast", "basic", "tank", "basic", "basic", "fast"], 170.0)
	await _store_wait(1.0)
	var t1 = store_t
	while store_t - t1 < 2.0 and weapons.hammer_show <= 0.1:
		await get_tree().process_frame
	await _store_grab("04_hammer")
	# 03 boss: the Warden with a few husks
	Game.to_title()
	d.selected_weapon = "orbit"
	Game.begin_stage(5)
	Game.banner_t = 0.0
	for id in ["twin_circuit", "wide_orbit"]:
		Game.commit_upgrade(id)
	Game.boss_kind = "boss"
	Game.boss_announced = true
	wave.spawn_boss()
	for f in wave.live:
		if f.kind == "boss":
			f.pos = player.position + Vector2(90, 330)
			f.intro = 0.0
			f.hp = int(f.max_hp * 0.62)
	_store_crowd(["basic", "basic", "fast", "basic", "basic", "splitter"], 300.0)
	print("STORE_FIELD ", Game.arena_rect, " player ", player.position)
	await _store_hold_boss("boss", Vector2(90, 330), 1.3)
	await _store_wait(0.5)
	await _store_grab("03_boss")
	store_fight = false
	player.inject = false
	# 05 gear tiers
	Game.to_title()
	Game.open_gear()
	await _store_wait(0.6)
	await _store_grab("05_gear")
	# 06 the Kiln with chain lightning
	store_fight = true
	Game.to_title()
	if not d.unlocked_weapons.has("chain"):
		d.unlocked_weapons.append("chain")
	d.selected_weapon = "chain"
	Game.begin_stage(10)
	Game.banner_t = 0.0
	for id in ["fork", "ion_mark"]:
		Game.commit_upgrade(id)
	Game.boss_kind = "cinder"
	Game.boss_announced = true
	wave.spawn_boss()
	for f in wave.live:
		if f.kind == "cinder":
			f.pos = player.position + Vector2(-60, -300)
			f.intro = 0.0
			f.hp = int(f.max_hp * 0.4)
	_store_crowd(["basic", "fast", "basic", "splitter", "basic", "ranged", "basic", "fast"], 240.0)
	await _store_hold_boss("cinder", Vector2(-60, -300), 1.0)
	var t2 = store_t
	while store_t - t2 < 2.0 and weapons.bolts.is_empty():
		await get_tree().process_frame
	await _store_grab("06_kiln")
	store_fight = false
	player.inject = false
	Game.to_title()
	SaveManager.data = snap
	SaveManager.save_now()
	print("ASH_STORE_DONE")
	get_tree().quit()

# ---------------------------------------------------------------- layout check
## --layout: every screen and the HUD on four phone profiles with simulated safe
## areas, grabbed into builds/layout/<profile>_<screen>.png. Safe-area bands are
## tinted red in the grabs so anything under the notch or home bar is easy to spot.
const LAYOUT_PROFILES := [
	["p720x1280", Vector2i(720, 1280), Vector4(28, 24, 28, 20)],
	["p1080x1920", Vector2i(1080, 1920), Vector4(28, 24, 28, 20)],
	["p1080x2400", Vector2i(1080, 2400), Vector4(28, 110, 28, 66)],
	["p1170x2532", Vector2i(1170, 2532), Vector4(28, 130, 28, 94)],
	["p720x1600", Vector2i(720, 1600), Vector4(24, 84, 24, 48)],
]
var layout_issues := 0
var layout_checked := 0

## Every visible label and button on screen must sit inside the window and out of the
## notch and home-bar bands (unless a scroll list clips it), and one-line text must fit its box.
func _layout_audit(name: String) -> void:
	var vp = get_viewport_rect().size
	var ins = Game.safe_insets
	var safe = Rect2(0, ins.y, vp.x, vp.y - ins.y - ins.w).grow(1.0)
	var roots = [menus.root, hud]
	if tutorial.visible:
		roots.append(tutorial)
	for r in roots:
		for c in r.find_children("*", "Control", true, false):
			if not c.is_visible_in_tree() or not (c is Label or c is BaseButton):
				continue
			var rect: Rect2 = c.get_global_rect()
			if rect.size.x < 2 or rect.size.y < 2:
				continue
			layout_checked += 1
			var clip = c.get_parent()
			var scrolled = false
			while clip != null and clip != r:
				if clip is ScrollContainer:
					scrolled = true
					break
				clip = clip.get_parent()
			if scrolled:
				var sr: Rect2 = clip.get_global_rect()
				if not sr.intersects(rect):
					continue
				rect = rect.intersection(sr)
				if not safe.encloses(sr):
					print("LAYOUT_ISSUE %s scroll %s outside safe area %s" % [name, clip.get_path(), str(sr)])
					layout_issues += 1
			elif not safe.encloses(rect):
				print("LAYOUT_ISSUE %s %s %s outside safe area %s" % [name, c.name, str(rect), str(safe)])
				layout_issues += 1
			var text = ""
			var font: Font = null
			var fs = 16
			if c is Label and c.autowrap_mode == TextServer.AUTOWRAP_OFF and not c.clip_text and c.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING:
				text = c.text
				font = c.get_theme_font("font")
				fs = c.get_theme_font_size("font_size")
			elif c is Button and c.autowrap_mode == TextServer.AUTOWRAP_OFF and not c.clip_text:
				text = c.text
				font = c.get_theme_font("font")
				fs = c.get_theme_font_size("font_size")
			if text != "" and font != null and not text.contains("\n"):
				var w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				if w > c.size.x + 2.0:
					print("LAYOUT_ISSUE %s text overflow %s '%s' %.0f > %.0f" % [name, c.name, text, w, c.size.x])
					layout_issues += 1
var safe_tint: Control = null

func _layout_tint() -> void:
	if safe_tint == null:
		var l = CanvasLayer.new()
		l.layer = 100
		add_child(l)
		safe_tint = Control.new()
		safe_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		safe_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
		safe_tint.draw.connect(func():
			var vp = safe_tint.get_viewport_rect().size
			var ins = Game.safe_insets
			var c = Color(1, 0, 0, 0.22)
			safe_tint.draw_rect(Rect2(0, 0, vp.x, ins.y), c)
			safe_tint.draw_rect(Rect2(0, vp.y - ins.w, vp.x, ins.w), c)
		)
		l.add_child(safe_tint)
	safe_tint.queue_redraw()

func _layout_grab(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_layout_tint()
	await RenderingServer.frame_post_draw
	var img = get_viewport().get_texture().get_image()
	var dir := ProjectSettings.globalize_path("res://builds/layout")
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir + "/%s.png" % name)
	print("LAYOUT ", name, " ", img.get_width(), "x", img.get_height(), " vp ", get_viewport_rect().size)
	_layout_audit(name)

func _run_layout() -> void:
	var snap: Dictionary = SaveManager.data.duplicate(true)
	var d: Dictionary = SaveManager.data
	d.tutorial_done = true
	d.cleared_stages = []
	for i in range(1, 30):
		d.cleared_stages.append(i)
	d.unlocked_weapons = ["orbit", "hammer", "chain", "lance", "fan", "pike", "field", "burst"]
	d.ash = 1234
	d.boss_kills = 6
	d.runs = 40
	Game.sync_heroes()
	var grng = RandomNumberGenerator.new()
	grng.seed = 7
	var Rules = load("res://scripts/gear_logic.gd")
	for id in ContentDB.gear_order:
		var piece: Dictionary = ContentDB.gear_item(id)
		if int(piece.get("tier", 1)) >= 3 and grng.randf() < 0.5:
			Rules.grant_piece(str(id), Rules.roll_subs(str(piece.stat), int(piece.tier), grng))
	for id in d.owned_gear.keys():
		Rules.equip_piece(str(id))
	var want = ""
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--layout="):
			want = str(a).trim_prefix("--layout=")
	for prof in LAYOUT_PROFILES:
		var nm: String = prof[0]
		if want != "" and nm != want:
			continue
		Game.safe_override = prof[2]
		for _i in 4:
			await get_tree().process_frame
		_layout()
		Game.to_title()
		await _layout_grab(nm + "_title")
		for scr in ["stages", "gear", "weapons", "tree", "shop", "settings", "heroes", "modes", "shrine", "journal_feats", "journal_quests", "journal_codex", "journal_runs"]:
			Game.to_title()
			match scr:
				"stages": Game.open_stages()
				"gear": Game.open_gear()
				"weapons": Game.open_weapons()
				"tree": Game.open_tree()
				"shop": Game.open_shop()
				"settings": Game.open_settings()
				"heroes": Game.open_heroes()
				"modes": Game.open_modes()
				"shrine": Game.open_shrine()
				_:
					menus.journal_tab = scr.trim_prefix("journal_")
					Game.open_journal()
			await _layout_grab(nm + "_" + scr)
		Game.to_title()
		d.selected_weapon = "orbit"
		Game.begin_stage(7)
		Game.banner_t = 0.0
		Game.max_hp = 7
		Game.hp = 6
		Game.iframes = 9.0
		await _layout_grab(nm + "_hud7")
		tutorial.start_if_new(player.position)
		tutorial.step = 4
		tutorial.visible = true
		Game.open_draft()
		await _layout_grab(nm + "_draft_tip")
		tutorial.stop()
		Game.choose(0)
		Game.to_title()
		Game.begin_stage(29)
		Game.banner_t = 0.0
		Game.boss_kind = "cinder"
		Game.boss_announced = true
		wave.spawn_boss()
		Game.max_hp = 12
		Game.hp = 9
		Game.iframes = 9.0
		await get_tree().create_timer(0.3).timeout
		Game.max_hp = 12
		Game.hp = 9
		await _layout_grab(nm + "_hud12_boss")
		Game.pause()
		await _layout_grab(nm + "_paused")
		Game.resume()
		Game.die("Burned by the Kiln")
		await get_tree().create_timer(0.4).timeout
		await _layout_grab(nm + "_end")
		Game.to_title()
		for m in ["endless", "bossrush", "daily"]:
			if Game.start_mode(m, {"tier": 0}):
				Game.banner_t = 0.0
				Game.iframes = 9.0
				await get_tree().create_timer(0.3).timeout
				await _layout_grab(nm + "_mode_" + m)
				Game.die("Layout")
				await get_tree().create_timer(0.4).timeout
				await _layout_grab(nm + "_end_" + m)
			Game.to_title()
		Game.begin_stage(3)
		Game.win()
		await get_tree().create_timer(0.4).timeout
		await _layout_grab(nm + "_victory")
		Game.to_title()
	Game.safe_override = Vector4(-1, -1, -1, -1)
	SaveManager.data = snap
	SaveManager.save_now()
	print("ASH_LAYOUT_ISSUES ", layout_issues, " of ", layout_checked, " controls checked")
	print("ASH_LAYOUT_DONE")
	get_tree().quit()

# ---------------------------------------------------------------- --perf
## Dense late fight for frame-time numbers: stage 28 by default, crowd kept at the
## stage cap (or --perf-foes=N for a stress run), drafts auto-picked, the knight kept
## alive. Game time steps a fixed 1/60 s per frame and the run is uncapped, so the
## measured wall time per frame is the real CPU cost of one game frame.
var perf_on := false
var perf_t := 0.0
var perf_frame := 0
var perf_last := 0
var perf_rows: Array = []
var perf_counts := {"foes": 0, "bits": 0, "texts": 0, "fx": 0}
var perf_snap: Dictionary = {}
var perf_rng := RandomNumberGenerator.new()
var perf_center := Vector2.ZERO
const PERF_WARM := 180
const PERF_FRAMES := 3600

func _perf_arg(prefix: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with(prefix):
			return str(a).trim_prefix(prefix)
	return fallback

func _run_perf() -> void:
	perf_snap = SaveManager.data.duplicate(true)
	var d: Dictionary = SaveManager.data
	d.tutorial_done = true
	d.cleared_stages = []
	var stage = int(_perf_arg("--perf-stage=", "28"))
	for i in range(1, stage):
		d.cleared_stages.append(i)
	d.unlocked_weapons = ["orbit", "hammer", "chain", "lance", "fan", "pike", "field", "burst"]
	d.selected_weapon = _perf_arg("--perf-weapon=", "chain")
	if not d.unlocked_weapons.has(d.selected_weapon):
		d.unlocked_weapons.append(d.selected_weapon)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	perf_rng.seed = 2803
	Game.rng.seed = 2803
	Game.soak = false
	Game.armed_mutator = ""
	Game.to_title()
	Game.begin_stage(stage)
	# a late-run build: several drafts already taken, so the fight is full of hits
	for _i in int(_perf_arg("--perf-drafts=", "8")):
		Game.open_draft()
		if Game.phase == Game.Phase.DRAFT and not Game.choices.is_empty():
			var pick = 0
			for ci in Game.choices.size():
				if not str(Game.choices[ci]).begins_with("arm_"):
					pick = ci
					break
			Game.choose(pick)
		if Game.phase == Game.Phase.REPLACE:
			Game.discard_pending()
	Game.banner_t = 0.0
	PerfProbe.on = true
	PerfProbe.take()
	perf_on = true
	perf_last = Time.get_ticks_usec()

func _drive_perf() -> void:
	var now = Time.get_ticks_usec()
	var frame_us = now - perf_last
	perf_last = now
	if not perf_on:
		return
	var step = 1.0 / 60.0
	perf_t += step
	if Game.phase == Game.Phase.DRAFT:
		var pk = 0
		for ci in Game.choices.size():
			if not str(Game.choices[ci]).begins_with("arm_"):
				pk = ci
				break
		Game.choose(pk)
	elif Game.phase == Game.Phase.REPLACE:
		Game.discard_pending()
	Game.hp = Game.max_hp
	Game.banner_t = 0.0
	player.inject = true
	# the knight circles a small loop (r ~220 px) at half speed: the crowd stays close,
	# casters get passed by, and the build keeps cutting
	if perf_center == Vector2.ZERO:
		perf_center = player.position
	var rel = player.position - perf_center
	if rel.length() < 1.0:
		rel = Vector2.RIGHT
	var loop_dir = Vector2(-rel.y, rel.x).normalized() + (rel.normalized() * 220.0 - rel) / 220.0
	player.injected_dir = loop_dir.normalized() * 0.5
	var want = maxi(Game.spawn_cap(), int(_perf_arg("--perf-foes=", "0")))
	var guard = 0
	while Game.phase == Game.Phase.PLAY and wave.live.size() < want and guard < 8:
		guard += 1
		var kinds = ["basic", "fast", "ranged", "splitter", "tank", "basic"]
		if not wave.spawn_kind(kinds[perf_rng.randi_range(0, kinds.size() - 1)], true):
			break
		var a = perf_rng.randf() * TAU
		var fr = SpawnMath.field_rect().grow(-40.0)
		var want_pos = player.position + Vector2(cos(a), sin(a)) * perf_rng.randf_range(200.0, 480.0)
		wave.live.back().pos = Vector2(clampf(want_pos.x, fr.position.x, fr.end.x), clampf(want_pos.y, fr.position.y, fr.end.y))
	var t0 = Time.get_ticks_usec()
	simulate(step)
	var sim_us = Time.get_ticks_usec() - t0
	perf_frame += 1
	if perf_frame == PERF_WARM:
		PerfProbe.take()
	if perf_frame % 600 == 0 and OS.get_cmdline_user_args().has("--perf-debug"):
		var dsum = 0.0
		for f in wave.live:
			dsum += f.pos.distance_to(player.position)
		print("PERFDBG phase %d foes %d mean_d %.0f hp %d kills %d weapon %s pos %s" % [Game.phase, wave.live.size(), dsum / maxf(1.0, wave.live.size()), Game.hp, Game.kills, Game.weapon_id, player.position])
	if perf_frame > PERF_WARM:
		perf_rows.append([frame_us, sim_us])
		perf_counts.foes += wave.live.size()
		perf_counts.bits += fx.bits.size()
		perf_counts.texts += fx.texts.size()
		perf_counts.fx += fx.live_count()
	if perf_frame >= PERF_WARM + int(_perf_arg("--perf-frames=", str(PERF_FRAMES))) or Game.phase == Game.Phase.VICTORY or Game.phase == Game.Phase.DEAD:
		_perf_report()

func _pct(vals: Array, q: float) -> float:
	if vals.is_empty():
		return 0.0
	var i = clampi(int(round(q * float(vals.size() - 1))), 0, vals.size() - 1)
	return float(vals[i]) / 1000.0

func _perf_report() -> void:
	perf_on = false
	var sections = PerfProbe.take()
	PerfProbe.on = false
	# the first measured frame time spans the warm-up boundary; drop it
	var n = perf_rows.size()
	var frames: Array = []
	var sims: Array = []
	for r in perf_rows.slice(1):
		frames.append(r[0])
		sims.append(r[1])
	frames.sort()
	sims.sort()
	var fsum = 0.0
	for v in frames:
		fsum += float(v)
	var ssum = 0.0
	for v in sims:
		ssum += float(v)
	var m = maxf(1.0, float(frames.size()))
	print("PERF kills %d" % Game.kills)
	print("PERF stage %d weapon %s frames %d foes_avg %.1f fx_avg %.1f bits_avg %.1f texts_avg %.1f slots %s" % [Game.stage_id, Game.weapon_id, n, perf_counts.foes / float(maxi(1, n)), perf_counts.fx / float(maxi(1, n)), perf_counts.bits / float(maxi(1, n)), perf_counts.texts / float(maxi(1, n)), ",".join(PackedStringArray(Game.slots))])
	print("PERF frame_ms avg %.3f p50 %.3f p95 %.3f p99 %.3f max %.3f" % [fsum / m / 1000.0, _pct(frames, 0.5), _pct(frames, 0.95), _pct(frames, 0.99), _pct(frames, 1.0)])
	print("PERF sim_ms avg %.3f p50 %.3f p95 %.3f p99 %.3f max %.3f" % [ssum / m / 1000.0, _pct(sims, 0.5), _pct(sims, 0.95), _pct(sims, 0.99), _pct(sims, 1.0)])
	var keys = sections.keys()
	keys.sort()
	for k in keys:
		print("PERF section %s avg_ms %.4f" % [k, float(sections[k]) / float(maxi(1, n)) / 1000.0])
	print("PERF objects %d static_mb %.1f" % [Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])
	Game.soak = false
	Game.to_title()
	SaveManager.data = perf_snap
	SaveManager.save_now()
	get_tree().quit()
