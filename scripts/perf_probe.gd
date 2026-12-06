class_name PerfProbe
extends RefCounted
## Cheap section timer used by the --perf run. Off in normal play: begin()/end()
## return at once, so the probes cost one static bool check.

static var on := false
static var acc: Dictionary = {}

static func begin() -> int:
	return Time.get_ticks_usec() if on else 0

static func end(key: String, t0: int) -> void:
	if not on:
		return
	acc[key] = int(acc.get(key, 0)) + (Time.get_ticks_usec() - t0)

static func take() -> Dictionary:
	var out = acc
	acc = {}
	return out
