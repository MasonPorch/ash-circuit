extends Node

## Kenney Mini Square for headings, numbers and buttons; Kenney Pixel for sentences.
## Both are CC0 pixel fonts. Sizes are snapped to their pixel grid so strokes stay even.
var body: Font
var body_bold: Font
var display: Font
var display_med: Font

const DISPLAY_GRID := 8
const BODY_GRID := 16

func _ready() -> void:
	body = _load("res://fonts/KenneyPixel.ttf")
	body_bold = body
	display = _load("res://fonts/KenneyMiniSquare.ttf")
	display_med = display

func _load(path: String) -> Font:
	var f = load(path)
	if f == null:
		return ThemeDB.fallback_font
	if f is FontFile:
		f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		f.hinting = TextServer.HINTING_NONE
		f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		f.generate_mipmaps = false
		f.multichannel_signed_distance_field = false
	return f

## Snap a requested size to the font grid. Body text is scaled up because Kenney Pixel
## is small for its em size.
static func px(size: int, is_display: bool) -> int:
	if is_display:
		return maxi(24, int(round(float(size) / DISPLAY_GRID)) * DISPLAY_GRID)
	var want = float(size) * 1.6
	return maxi(32, int(ceil(want / BODY_GRID - 0.25)) * BODY_GRID)
