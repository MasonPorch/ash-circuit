extends Node

const INK = Color("1a1216")
const EMBER = Color("ff6a2c")
const ASH = Color("f3eadf")
const ASH_DIM = Color("a8988c")
const STEEL = Color("d5dde8")
const STEEL_DIM = Color("8b97a8")
const BLOOD = Color("8e2438")
const GOLD = Color("e6b15a")
const FAST = Color("e07a3d")
const TANK = Color("5d6e8c")
const RANGED = Color("8a78b0")
const GOOD = Color("d5e2c4")
const DANGER = Color("e23b4a")

const CAPES = {
	"ash": Color("8e2438"),
	"ember": Color("c4511a"),
	"night": Color("2a3548"),
	"bone": Color("d5cbb8"),
	# Earned through feats and days played. None of these are sold.
	"rust": Color("b86f50"),
	"blood": Color("a22633"),
	"moss": Color("3e8948"),
	"gilt": Color("feae34"),
	"frost": Color("0099db"),
	"void": Color("68386c"),
	"dusk": Color("5a6988"),
	"sky": Color("2ce8f5"),
	"abyss": Color("188888"),
	"storm": Color("3060c8"),
	"astral": Color("d448b8"),
}

const KNIGHTS = {
	"steel": Color("d5dde8"),
	"ember": Color("e7b39a"),
	"night": Color("b7c6d8"),
	"bone": Color("efe6d6"),
	"moss": Color("9cd37a"),
	"gilt": Color("fee761"),
	"frost": Color("a8d8f0"),
	"void": Color("c890b0"),
	"rust": Color("d9845a"),
	"dusk": Color("b8a8d8"),
	"sky": Color("c0f0ff"),
	"abyss": Color("88f0e4"),
	"storm": Color("98c8ff"),
	"astral": Color("ffe088"),
}

## Armor ramps (dark, mid, light) for the pack knight's three steel shades.
const KNIGHT_RAMPS = {
	"steel": [Color("52607c"), Color("8b9bb4"), Color("c0cbdc")],
	"ember": [Color("7a3b2e"), Color("c46a48"), Color("f0b08a")],
	"night": [Color("262b44"), Color("3e4a6e"), Color("7086b0")],
	"bone": [Color("8a7560"), Color("cbb89a"), Color("f2e8d4")],
	"moss": [Color("265c42"), Color("3e8948"), Color("7ec85a")],
	"gilt": [Color("8a5a1e"), Color("d9a03a"), Color("fee761")],
	"frost": [Color("2a4a78"), Color("3a76c4"), Color("8fd3ff")],
	"void": [Color("3b2347"), Color("68386c"), Color("b55088")],
	"rust": [Color("5e2a1e"), Color("9e4a2a"), Color("d9845a")],
	"dusk": [Color("3a3a5c"), Color("6a5a8c"), Color("b8a8d8")],
	"sky": [Color("2a6a8a"), Color("4ab0d0"), Color("c0f0ff")],
	"abyss": [Color("14585c"), Color("2aa8a2"), Color("94f2e4")],
	"storm": [Color("223a78"), Color("4272c8"), Color("98c8ff")],
	"astral": [Color("6a2888"), Color("c864d8"), Color("ffe088")],
}

## The belt shows the cape colour; dark capes get a lift so they read on the outline.
static func cape_accent(c: Color) -> Color:
	if c.get_luminance() < 0.22:
		return c.lightened(0.35)
	return c

const TRAILS = {
	"ash": Color("ff6a2c"),
	"night": Color("8aa0c8"),
	"gold": Color("e6b15a"),
	"blood": Color("e43b44"),
	"sky": Color("c0f0ff"),
	"frost": Color("8fd3ff"),
	"void": Color("b48cff"),
	"moss": Color("8fd36a"),
	"ember": Color("f77622"),
	"astral": Color("f488e8"),
	"solar": Color("ffe468"),
}

static func box(bg: Color, border: Color, radius: int = 16, border_w: int = 2) -> StyleBoxFlat:
	var s = StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 12
	s.content_margin_bottom = 12
	return s
