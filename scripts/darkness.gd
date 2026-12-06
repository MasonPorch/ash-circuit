extends Node2D

## Void hazard: a world-space veil around the knight. It sits above foes and
## below the telegraph layers (z 7), so warnings still glow through it.

const Hazards = preload("res://scripts/hazards.gd")
var mat: ShaderMaterial
var on := false
var radius := 480.0
var center := Vector2.ZERO
var view := Rect2()

func _ready() -> void:
	z_index = 5
	z_as_relative = false
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/dark.gdshader")
	material = mat

static func radius_for(stage_id: int) -> float:
	var h = Hazards.hazard_for(stage_id)
	if str(h.id) != "dark":
		return 0.0
	return 540.0 - 10.0 * float(h.level)

func tick(player_pos: Vector2) -> void:
	var r = radius_for(Game.stage_id)
	var in_run = Game.phase == Game.Phase.PLAY or Game.phase == Game.Phase.DRAFT or Game.phase == Game.Phase.REPLACE or Game.phase == Game.Phase.DEAD
	var want = r > 0.0 and in_run and not Game.soak
	if want != on:
		on = want
		visible = on
	if not on:
		return
	radius = r
	center = player_pos
	mat.set_shader_parameter(&"center", center)
	mat.set_shader_parameter(&"radius", radius)
	view = Rect2(player_pos - Vector2(1400, 1800), Vector2(2800, 3600))
	queue_redraw()

func _draw() -> void:
	if on:
		draw_rect(view, Color.WHITE)
