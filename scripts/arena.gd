extends Node2D

## The open field. Ground is the pack's dirt (pre-built in sprites/arena/floor.png),
## drawn world-anchored at 6x. Ruins are scattered from a hash of the grid cell, so the
## same spot always shows the same thing and nothing is stored per cell.

const SpawnMath = preload("res://scripts/spawn_math.gd")
const Hazards = preload("res://scripts/hazards.gd")
const PX := 6.0
const CELL := 640.0
const RIM := 96.0

var vis_time = 0.0
var floor_tex: Texture2D
var shadow_tex: Texture2D
var marks: Array = []
var scorch: Array = []
## The floor and the ruins only change when the camera leaves the area drawn
## last time (drawn with a wide margin) or the stage changes, not every frame.
## Scorch marks fade every frame and live on their own layer.
const CACHE_PAD := 540.0
const VOID_COLOR := Color(0.0784, 0.0471, 0.0627)
var cache_rect := Rect2()
var cache_stage := -1
var scorch_layer: Node2D
var props_layer: Node2D
var _ci: CanvasItem = self
var had_scorch := false

func _ready() -> void:
	floor_tex = ArtBank.prop("floor")
	shadow_tex = ArtBank.prop("shadow")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	z_index = -5
	_build_marks()
	scorch_layer = Node2D.new()
	scorch_layer.name = "Scorch"
	scorch_layer.draw.connect(_draw_scorch_layer)
	add_child(scorch_layer)
	props_layer = Node2D.new()
	props_layer.name = "Props"
	props_layer.draw.connect(_draw_props_layer)
	add_child(props_layer)

func tick(dt: float, _ambience: bool) -> void:
	vis_time += dt
	for i in range(scorch.size() - 1, -1, -1):
		scorch[i].t -= dt
		if scorch[i].t <= 0.0:
			scorch.remove_at(i)
	if Game.soak:
		return
	var view = _view_world()
	if cache_stage != Game.stage_id:
		_apply_biome()
	if not cache_rect.encloses(view) or cache_stage != Game.stage_id:
		cache_rect = view.grow(CACHE_PAD)
		cache_stage = Game.stage_id
		queue_redraw()
		if props_layer:
			props_layer.queue_redraw()
	if scorch_layer and (had_scorch or not scorch.is_empty()):
		scorch_layer.queue_redraw()
	had_scorch = not scorch.is_empty()

## The ground, props and rim follow the stage's biome.
var biome_id := ""
var biome_props: Array = []
var rim_tint := Color(0.78, 0.74, 0.8)
var prop_tint := Color.WHITE
var ground_kind := ""

func _apply_biome() -> void:
	var b: Dictionary = ContentDB.biome_for_stage(Game.stage_id)
	biome_id = str(b.get("id", "crypt"))
	floor_tex = ArtBank.floor_tex(str(b.get("floor", "floor")))
	var r: Array = b.get("rim", [0.78, 0.74, 0.8])
	rim_tint = Color(float(r[0]), float(r[1]), float(r[2])) if r.size() >= 3 else Color(0.78, 0.74, 0.8)
	var t: Array = b.get("tint", [1, 1, 1])
	prop_tint = Color(float(t[0]), float(t[1]), float(t[2])) if t.size() >= 3 else Color.WHITE
	biome_props = []
	for recipe in b.get("props", []):
		var items: Array = []
		for item in recipe:
			items.append([ArtBank.ref_index(str(item[0])), Vector2(float(item[1]), float(item[2]))])
		biome_props.append(items)
	var hz = Hazards.hazard_for(Game.stage_id)
	ground_kind = str(hz.id) if (str(hz.id) == "ice" or str(hz.id) == "poison") else ""

## A dark burn left where a foe fell. Fades over a few seconds. Capped so it never piles up.
func add_scorch(at: Vector2, big: bool = false) -> void:
	if Game.soak:
		return
	if scorch.size() >= 40:
		scorch.pop_front()
	var h = _hash(int(at.x), int(at.y))
	scorch.append({"p": at, "t": 5.0, "big": big, "v": h % 3})

func _hash(x: int, y: int) -> int:
	var n = x * 374761393 + y * 668265263
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return absi(n)

func _build_marks() -> void:
	marks.clear()
	# Each stage region gets a readable landmark: a broken wall with a banner, two pillars.
	for id in range(1, 31):
		var a = SpawnMath.stage_anchor(id)
		var o = a + Vector2(-48, -720)
		marks.append({"p": o + Vector2(-96, 0), "t": ArtBank.prop_tile("brick")})
		marks.append({"p": o, "t": ArtBank.prop_tile("banner")})
		marks.append({"p": o + Vector2(96, 0), "t": ArtBank.prop_tile("brick_window")})
		marks.append({"p": o + Vector2(192, 0), "t": ArtBank.prop_tile("brick")})
		marks.append({"p": a + Vector2(-380, -300), "t": ArtBank.prop_tile("pillar_top")})
		marks.append({"p": a + Vector2(-380, -204), "t": ArtBank.prop_tile("pillar_mid")})
		marks.append({"p": a + Vector2(380, 420), "t": ArtBank.prop_tile("pillar_top")})
		marks.append({"p": a + Vector2(380, 516), "t": ArtBank.prop_tile("pillar_mid")})

func _view_world() -> Rect2:
	var vp = get_viewport_rect().size
	if vp.x < 10.0:
		vp = Vector2(SpawnMath.VIEW_W, SpawnMath.VIEW_H)
	var inv = get_canvas_transform().affine_inverse()
	var r = Rect2(inv * Vector2.ZERO, Vector2.ZERO)
	r = r.expand(inv * Vector2(vp.x, 0))
	r = r.expand(inv * vp)
	r = r.expand(inv * Vector2(0, vp.y))
	return r.grow(80.0)

## Cluster recipes: [tile id, offset in art pixels]. Offsets are whole art pixels.
const CLUSTERS := [
	[["grave", Vector2(0, 0)], ["grave", Vector2(20, 4)], ["grave", Vector2(9, 18)]],
	[["grave", Vector2(0, 0)], ["statue", Vector2(18, -2)]],
	[["fence_l", Vector2(0, 0)], ["fence_m", Vector2(16, 0)], ["fence_r", Vector2(32, 0)]],
	[["fence_l", Vector2(0, 0)], ["fence_r", Vector2(16, 0)]],
	[["barrel", Vector2(0, 0)], ["barrel", Vector2(13, 3)], ["stool", Vector2(4, 16)]],
	[["anvil", Vector2(0, 0)], ["barrel", Vector2(16, -3)]],
	[["brick", Vector2(0, 0)], ["brick", Vector2(16, 0)], ["rocks", Vector2(30, 6)]],
	[["statue", Vector2(0, 0)]],
	[["grave", Vector2(0, 0)]],
	[["pillar_top", Vector2(0, 0)], ["pillar_mid", Vector2(0, 16)], ["rocks", Vector2(15, 18)]],
	[["cage", Vector2(0, 0)], ["crate", Vector2(17, 4)]],
]

func cluster_at(cx: int, cy: int) -> Dictionary:
	var h = _hash(cx * 7 + 11, cy * 13 + 5)
	if h % 100 >= 62:
		return {}
	var recipe: Array = []
	if biome_props.size() > 0:
		recipe = biome_props[(h >> 7) % biome_props.size()]
	else:
		for item in CLUSTERS[(h >> 7) % CLUSTERS.size()]:
			recipe.append([ArtBank.prop_tile(str(item[0])), item[1]])
	var jx = float(((h >> 12) % 50)) * PX
	var jy = float(((h >> 18) % 50)) * PX
	var origin = Vector2(float(cx) * CELL + 96.0 + jx, float(cy) * CELL + 96.0 + jy)
	origin = (origin / PX).floor() * PX
	return {"origin": origin, "recipe": recipe}

func _is_near_anchor(p: Vector2) -> bool:
	# Keep the opening view around each stage start calm and readable.
	for id in [Game.stage_id]:
		if p.distance_to(SpawnMath.stage_anchor(id)) < 260.0:
			return true
	return false

func _draw() -> void:
	var p0 = PerfProbe.begin()
	_draw_body()
	PerfProbe.end("draw_arena", p0)

func _draw_body() -> void:
	if Game.soak:
		return
	if cache_rect.size.x < 2.0:
		cache_rect = _view_world().grow(CACHE_PAD)
	var field = SpawnMath.field_rect()
	var view = cache_rect
	_ci = self
	draw_rect(view, VOID_COLOR)
	var ground = view.intersection(field)
	if ground.size.x < 2.0 or ground.size.y < 2.0:
		return
	if floor_tex != null:
		# World-anchored: the source rect is the world rect in art pixels; the sheet repeats.
		var src = Rect2(ground.position / PX, ground.size / PX)
		draw_texture_rect_region(floor_tex, ground, src)
	else:
		draw_rect(ground, Color("4a2c2b"))
	if ground_kind != "":
		_draw_ground(view)

## Fixed ice sheets / poison pools, stepped on the art grid.
func _draw_ground(view: Rect2) -> void:
	var c0 = int(floor((view.position.x - Hazards.CELL) / Hazards.CELL))
	var c1 = int(floor(view.end.x / Hazards.CELL)) + 1
	var r0 = int(floor((view.position.y - Hazards.CELL) / Hazards.CELL))
	var r1 = int(floor(view.end.y / Hazards.CELL)) + 1
	for cy in range(r0, r1 + 1):
		for cx in range(c0, c1 + 1):
			var g = Hazards.ground_at(cx, cy, ground_kind, Game.stage_id)
			if g.is_empty():
				continue
			var p: Vector2 = g.p
			var r = float(g.r)
			if ground_kind == "ice":
				_pix_disc(p, r, Color(0.78, 0.9, 1.0, 0.28))
				_pix_disc(p + Vector2(-r * 0.2, -r * 0.25), r * 0.45, Color(0.9, 0.97, 1.0, 0.22))
				for k in 4:
					var a = float((int(p.x) + k * 97) % 360) * PI / 180.0
					var q = p + Vector2(cos(a), sin(a)) * r * 0.55
					draw_rect(Rect2((q / PX).floor() * PX, Vector2(PX * 3.0, PX)), Color(1, 1, 1, 0.45))
			else:
				_pix_disc(p, r + PX, Color(0.12, 0.2, 0.08, 0.7))
				_pix_disc(p, r, Color(0.33, 0.62, 0.2, 0.62))
				_pix_disc(p + Vector2(-r * 0.25, -r * 0.2), r * 0.35, Color(0.55, 0.85, 0.3, 0.4))

func _pix_disc(c: Vector2, r: float, col: Color) -> void:
	var rows = int(r / PX)
	var base = (c / PX).floor() * PX
	for k in range(-rows, rows + 1):
		var y = float(k) * PX
		var half = floor(sqrt(maxf(0.0, r * r - y * y)) / PX) * PX
		if half > 0.0:
			draw_rect(Rect2(base + Vector2(-half, y), Vector2(half * 2.0, PX)), col)

func _draw_scorch_layer() -> void:
	if Game.soak or scorch.is_empty():
		return
	var p0 = PerfProbe.begin()
	_ci = scorch_layer
	_draw_scorch(_view_world())
	_ci = self
	PerfProbe.end("draw_arena", p0)

func _draw_props_layer() -> void:
	if Game.soak:
		return
	var p0 = PerfProbe.begin()
	var field = SpawnMath.field_rect()
	_ci = props_layer
	_draw_clusters(cache_rect)
	_draw_marks(cache_rect)
	_draw_rim(cache_rect, field)
	_ci = self
	PerfProbe.end("draw_arena", p0)

func _draw_scorch(view: Rect2) -> void:
	for s in scorch:
		var p: Vector2 = s.p
		if not view.has_point(p):
			continue
		var a = clampf(float(s.t) / 1.5, 0.0, 1.0) * 0.55
		var w = 10.0 if s.big else 6.0
		var base = (p / PX).floor() * PX
		var col = Color(0.08, 0.04, 0.05, a)
		# stepped blob, built from art pixels
		for row in range(-2, 3):
			var half = w - absf(float(row)) * 2.0 - float(int(s.v) % 2)
			_ci.draw_rect(Rect2(base + Vector2(-half * PX, row * PX - PX * 0.5), Vector2(half * 2.0 * PX, PX)), col)

func _draw_tile(index: int, pos: Vector2, scale_px: float = PX, mod: Color = Color.WHITE) -> void:
	var atlas = ArtBank.atlas
	if atlas == null:
		return
	var size = Vector2(16, 16) * scale_px
	_ci.draw_texture_rect_region(atlas, Rect2(pos, size), ArtBank.tile_region(index), mod)

func _draw_shadow(center_bottom: Vector2, width_px: float) -> void:
	if shadow_tex == null:
		return
	var w = width_px
	var h = 5.0 * PX
	_ci.draw_texture_rect(shadow_tex, Rect2(center_bottom - Vector2(w * 0.5, h * 0.6), Vector2(w, h)), false)

func _draw_clusters(view: Rect2) -> void:
	var c0 = int(floor((view.position.x - CELL) / CELL))
	var c1 = int(floor(view.end.x / CELL))
	var r0 = int(floor((view.position.y - CELL) / CELL))
	var r1 = int(floor(view.end.y / CELL))
	var field = SpawnMath.field_rect().grow(-RIM - 40.0)
	for cy in range(r0, r1 + 1):
		for cx in range(c0, c1 + 1):
			var c = cluster_at(cx, cy)
			if c.is_empty():
				continue
			var origin: Vector2 = c.origin
			if not field.has_point(origin) or _is_near_anchor(origin):
				continue
			if not view.grow(200.0).has_point(origin):
				continue
			for item in c.recipe:
				var off: Vector2 = item[1]
				var pos = origin + off * PX
				_draw_shadow(pos + Vector2(8, 15) * PX, 14.0 * PX)
			for item in c.recipe:
				var off2: Vector2 = item[1]
				_draw_tile(int(item[0]), origin + off2 * PX, PX, prop_tint)

func _draw_marks(view: Rect2) -> void:
	for mark in marks:
		var p: Vector2 = mark.p
		if not view.grow(200.0).has_point(p):
			continue
		_draw_tile(int(mark.t), (p / PX).floor() * PX, PX, prop_tint)

func _draw_rim(view: Rect2, field: Rect2) -> void:
	# The outer edge is a low brick wall. Outside it there is nothing.
	var t = RIM
	var edges = [
		Rect2(field.position.x, field.position.y, field.size.x, t),
		Rect2(field.position.x, field.end.y - t, field.size.x, t),
		Rect2(field.position.x, field.position.y, t, field.size.y),
		Rect2(field.end.x - t, field.position.y, t, field.size.y),
	]
	for edge in edges:
		var clip = edge.intersection(view.grow(4.0))
		if clip.size.x < 2.0 or clip.size.y < 2.0:
			continue
		var step = 16.0 * PX
		var x0 = floor(clip.position.x / step) * step
		var y0 = floor(clip.position.y / step) * step
		var y = y0
		while y < clip.end.y:
			var x = x0
			while x < clip.end.x:
				var h = _hash(int(x / step), int(y / step))
				var idx = ArtBank.prop_tile("brick") if h % 7 != 0 else ArtBank.prop_tile("brick_window")
				_draw_tile(idx, Vector2(x, y), PX, rim_tint)
				x += step
			y += step
