extends RefCounted

## Shared pixel-motion helpers. Every value is a whole number of art pixels,
## fed to shaders/actor.gdshader, so motion never breaks the pixel grid.

const POP_TIME := 0.22

## Squash/widen (art px) for a sprite `age` seconds after it appears; 0 once settled.
## Half size, three-quarter size, a small overshoot, then rest.
static func spawn_pop(age: float, overshoot: int = 1, cells: int = 16) -> int:
	if age < 0.06:
		return -cells / 2
	if age < 0.14:
		return -cells / 4
	if age < POP_TIME:
		return overshoot
	return 0

## Hit flash: one short white beat, then a warm colour tint that fades.
## Returns [amount, colour] for actor.gdshader (`flash`, `flash_color`).
## `left` counts down from `total`; 0 or less means no flash.
const FLASH_WHITE := Color(1.0, 0.98, 0.92, 1.0)
const FLASH_TINT := Color(1.0, 0.36, 0.3, 1.0)
const FLASH_WHITE_TIME := 0.035

static func hit_flash(left: float, total: float) -> Array:
	if left <= 0.0 or total <= 0.0:
		return [0.0, FLASH_TINT]
	if left > total - FLASH_WHITE_TIME:
		return [0.85, FLASH_WHITE]
	var rest = clampf(left / maxf(0.001, total - FLASH_WHITE_TIME), 0.0, 1.0)
	return [0.2 + 0.35 * rest, FLASH_TINT]
