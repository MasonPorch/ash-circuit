extends Node

## All pictures in the fight come from Kenney's Tiny Dungeon (CC0) or are drawn in that
## pack's palette at the same pixel size. One art pixel = PX screen pixels.
const PX := 6
const UI_PX := 6
const FOE_KINDS := ["basic", "fast", "tank", "ranged", "splitter", "mite", "elite", "boss", "cinder",
	"archer", "bomber", "shield", "summoner", "healer", "wisp", "shade", "burrower", "ember_mite",
	"ram", "revenant", "weaver", "lurker", "harpy",
	"siren", "construct", "voidling", "seraphim",
	"mimic", "titan", "brood", "witch", "herald", "lich", "ashking",
	"leviathan", "archon", "seraph", "hierophant"]
const ATLAS_BASE := {"td": 0, "tw": 132, "sk": 264}

var foes: Dictionary = {}
var foe_moves: Dictionary = {}
var foe_deaths: Dictionary = {}
var gear: Dictionary = {}
var knight: Dictionary = {}
var knight_sword: Texture2D
var knight_pair: Texture2D
## One body frame per hero (sprites/heroes/<id>.png, same layout as the knight).
var heroes: Dictionary = {}
## 16 held-sword headings, pre-rotated on the art grid (frame k = -90 + k * 22.5 degrees).
var sword_turns: Array = []
const SWORD_STEPS := 16

## Nearest sword frame for a screen angle (radians, 0 = right, y down).
static func sword_step(angle: float) -> int:
	var k = int(round((angle + PI * 0.5) / (TAU / float(SWORD_STEPS))))
	return posmod(k, SWORD_STEPS)
var props: Dictionary = {}
var tiles: Dictionary = {}
var atlas: Texture2D
var ui: Dictionary = {}
var flash_material: ShaderMaterial
var flash_soft_material: ShaderMaterial

## Draft and HUD icons. Every icon is an item from the pack, so no two unrelated arts share a picture.
const UPGRADE_TILES := {
	"fleetfoot": 116, "long_stride": 128, "short_breath": 126, "ash_ward": 102,
	"glass_tempo": 127, "thorn_mail": 41, "ember_wake": 29, "crowd_sense": 64,
	"keen_edge": 106, "calm_hands": 101, "twin_circuit": 103, "wide_orbit": 104,
	"fast_orbit": 56, "heavy_head": 117, "second_crack": 119, "guard_break": 66,
	"fork": 130, "close_storm": 114, "ion_mark": 125, "long_reach": 131,
	"comet_line": 107, "reprise": 113, "fan_spread": 118, "pike_line": 105,
	"field_well": 129, "burst_core": 115, "arm_fan": 118, "arm_pike": 105,
	"arm_field": 129, "arm_burst": 115,
}
const WEAPON_TILES := {
	"orbit": 104, "hammer": 117, "chain": 130, "lance": 131,
	"fan": 118, "pike": 105, "field": 129, "burst": 115,
	"boomerang": 107, "crossbow": 250, "bombs": 237, "frost": 128,
	"flame": 29, "totem": 130, "scythe": 261, "wolves": 121,
	"chakram": 250, "glaive": 261, "sentinel": 130, "meteor": 237,
}
## Scattered ruins. Picked so none of them reads as a pickup or a foe.
const PROP_TILES := {
	"grave": 65, "statue": 64, "barrel": 82, "anvil": 74, "stool": 73,
	"fence_l": 76, "fence_m": 77, "fence_r": 78, "brick": 14, "brick_window": 28,
	"banner": 29, "pillar_top": 6, "pillar_mid": 18, "door": 4, "door_b": 16,
	"cage": 67, "crate": 66, "chest": 89, "rocks": 24, "pebbles": 12,
}

func _ready() -> void:
	# One atlas holds Tiny Dungeon (0..131), Tiny Town (132..263) and Tiny Ski (264..395).
	atlas = _tex("res://sprites/td/tilemap_all.png")
	if atlas == null:
		atlas = _tex("res://sprites/td/tilemap.png")
	for kind in FOE_KINDS:
		var frames: Array = []
		for i in 8:
			var tex = _tex("res://sprites/foes/%s_move_%d.png" % [kind, i])
			if tex == null:
				break
			frames.append(tex)
		foe_moves[kind] = frames
		foes[kind] = frames[0] if frames.size() else null
		foe_deaths[kind] = _tex("res://sprites/foes/%s_death.png" % kind)
	knight = {
		"idle": _seq("res://sprites/knight/idle_%d.png", 6),
		"run": _seq("res://sprites/knight/run_%d.png", 6),
		"attack": _seq("res://sprites/knight/attack_%d.png", 4),
		"dash": _seq("res://sprites/knight/dash_%d.png", 4),
		"hurt": _seq("res://sprites/knight/hurt_%d.png", 4),
		"death": _seq("res://sprites/knight/death_%d.png", 4),
	}
	# The sword is its own sprite (code swings it); the pair is for menus.
	knight_sword = _tex("res://sprites/knight/sword.png")
	knight_pair = _tex("res://sprites/knight/pair.png")
	for hid in ["knight", "ranger", "sage", "valkyrie", "reaper", "warden_hero", "astrologer"]:
		heroes[hid] = _tex("res://sprites/heroes/%s.png" % hid)
	sword_turns = []
	for k in SWORD_STEPS:
		sword_turns.append(_tex("res://sprites/knight/sword_%02d.png" % k))
	for key in ["bomb", "rock", "arrow"]:
		props[key] = _tex("res://sprites/fx/%s.png" % key)
	for key in ["blade", "floor", "shadow", "coin_px", "star", "heart", "heart_empty", "hourglass", "foe_bolt",
			"poof_0", "poof_1", "poof_2", "poof_3", "spark_0", "spark_1"]:
		var path = "res://sprites/fx/%s.png" % key
		if key == "floor":
			path = "res://sprites/arena/floor.png"
		props[key] = _tex(path)
	props["coin"] = props.get("coin_px")
	for key in ["panel", "card", "card_gold", "button", "button_pressed", "button_primary", "button_primary_pressed",
			"quiet", "quiet_pressed", "selected", "bar_frame", "plaque", "grabber"]:
		ui[key] = _tex("res://sprites/ui/%s.png" % key)
	var sh = load("res://shaders/flash.gdshader")
	if sh != null:
		flash_material = ShaderMaterial.new()
		flash_material.shader = sh
		flash_material.set_shader_parameter("amount", 1.0)
		flash_soft_material = ShaderMaterial.new()
		flash_soft_material.shader = sh
		flash_soft_material.set_shader_parameter("amount", 0.55)

func foe(kind: String) -> Texture2D:
	return foes.get(kind, null)

func foe_frame(kind: String, t: float) -> Texture2D:
	var frames: Array = foe_moves.get(kind, [])
	if frames.is_empty():
		return null
	var i = int(t * 8.0) % frames.size()
	return frames[i]

func foe_death(kind: String) -> Texture2D:
	var tex = foe_deaths.get(kind, null)
	if tex != null:
		return tex
	return foe(kind)

## Art pixels per screen pixel for a foe sprite (6 for most, 8 for heavy, 12 for bosses).
const FOE_CELLS := 18
const KNIGHT_PAD := 2

func foe_scale(kind: String) -> int:
	var tex = foe(kind)
	if tex == null:
		return PX
	# Foe frames are a 16 px tile plus one empty art pixel on each side.
	return maxi(1, int(round(float(tex.get_width()) / float(FOE_CELLS))))

## The body for the chosen hero. The knight keeps his state frames; the fall is a headstone.
func hero_frame(hero_id: String, state: String, t: float) -> Texture2D:
	if hero_id == "knight" or state == "death" or heroes.get(hero_id, null) == null:
		return knight_frame(state, t)
	return heroes[hero_id]

func knight_frame(state: String, t: float) -> Texture2D:
	var frames: Array = knight.get(state, [])
	if frames.is_empty() or frames[0] == null:
		frames = knight.get("idle", [])
	if frames.is_empty() or frames[0] == null:
		return null
	var speed = 2.2 if state == "idle" else 8.0
	var i = int(t * speed) % frames.size()
	if state == "attack":
		i = 1 if t > 0.06 else 0
		i = clampi(i, 0, frames.size() - 1)
	return frames[i]

func prop(id: String) -> Texture2D:
	return props.get(id, null)

## One 16x16 cell of the Tiny Dungeon tilemap (12 columns).
func tile(index: int) -> Texture2D:
	if tiles.has(index):
		return tiles[index]
	if atlas == null:
		return null
	var a := AtlasTexture.new()
	a.atlas = atlas
	a.region = Rect2((index % 12) * 16, int(index / 12) * 16, 16, 16)
	tiles[index] = a
	return a

func tile_region(index: int) -> Rect2:
	return Rect2((index % 12) * 16, int(index / 12) * 16, 16, 16)

## "tw:29" -> index in the combined atlas.
static func ref_index(ref: String) -> int:
	var parts = ref.split(":")
	if parts.size() != 2:
		return int(ref)
	return int(ATLAS_BASE.get(parts[0], 0)) + int(parts[1])

func floor_tex(name: String) -> Texture2D:
	var key = "floor_tex_" + name
	if not props.has(key):
		var path = "res://sprites/arena/%s.png" % name
		props[key] = _tex(path)
		if props[key] == null:
			props[key] = props.get("floor")
	return props[key]

func prop_tile(id: String) -> int:
	return int(PROP_TILES.get(id, 65))

func gear_tex(id: String) -> Texture2D:
	if not gear.has(id):
		gear[id] = _tex("res://art/gear/%s.png" % id)
	return gear.get(id, null)

func upgrade_icon(id: String) -> Texture2D:
	if UPGRADE_TILES.has(id):
		return tile(int(UPGRADE_TILES[id]))
	var up: Dictionary = ContentDB.upgrade(id)
	if up.has("icon"):
		return tile(int(up.icon))
	var tags: Array = up.get("tags", [])
	for tag in tags:
		if WEAPON_TILES.has(str(tag)):
			return tile(int(WEAPON_TILES[str(tag)]))
	return tile(101)

## Pixel 9-slice from sprites/ui. `edge` is the border in art pixels.
func ui_style(name: String, edge: int = 3, pad_x: int = 24, pad_y: int = 16, tint: Color = Color.WHITE) -> StyleBox:
	var tex: Texture2D = ui.get(name, null)
	if tex == null:
		var flat := StyleBoxFlat.new()
		flat.bg_color = Color("22171d")
		flat.border_color = Color("3f2631")
		flat.set_border_width_all(UI_PX)
		flat.content_margin_left = pad_x
		flat.content_margin_right = pad_x
		flat.content_margin_top = pad_y
		flat.content_margin_bottom = pad_y
		return flat
	var s := StyleBoxTexture.new()
	s.texture = tex
	var m = float(edge * UI_PX)
	s.texture_margin_left = m
	s.texture_margin_right = m
	s.texture_margin_top = m
	s.texture_margin_bottom = m
	s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	s.modulate_color = tint
	return s

func _seq(pattern: String, n: int) -> Array:
	var frames: Array = []
	for i in n:
		var tex = _tex(pattern % i)
		if tex == null:
			break
		frames.append(tex)
	return frames

func _tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			return res
	if not FileAccess.file_exists(path):
		return null
	var img := Image.new()
	var err := img.load(path)
	if err != OK:
		err = img.load(ProjectSettings.globalize_path(path))
	if err != OK or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)
