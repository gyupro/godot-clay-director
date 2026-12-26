extends RefCounted
## A fall that leaves with a velocity (a throw). Ported from CozyClay 3.3.10 src/motion3/flight.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")

## The velocity a fall leaves with from root pose start (before: its pose a frame earlier, a hand's release), m/s.
static func fall_velocity(fall: Dictionary, start: Dictionary, before: Variant, fps: float) -> Vector3:
	if fall.get("v") is Array: return M.v3(JS.numbers3(fall.v))
	return (start.pos - before.pos) * fps if fall.get("v") is String and fall.v == "hand" and before != null else Vector3.ZERO

## Seconds until a point h above its landing, leaving upward at vy, comes down to it.
static func flight_time(h: float, vy: float, g: float) -> float: return (vy + sqrt(vy * vy + 2.0 * g * maxf(0.0, h))) / g

static func drift(v0: Vector3, t: float, tl: float) -> Vector3: return Vector3(v0.x, 0, v0.z) * minf(t, tl)

## Where a throw from `start` at v0 comes down: land(pose) -> {support, top, h}, tops the heights it may come down on.
static func landing_with(land: Callable, start: Dictionary, v0: Vector3, g: float, tops: Array) -> Dictionary:
	var here: Dictionary = land.call(start); var low: float = here.top + here.h
	var at := func(top: float) -> Dictionary: return {"pos": start.pos + drift(v0, flight_time(low - top, v0.y, g), INF), "R": start.R}
	var each := {}
	for t: float in tops: if t <= low + 1e-6: each[t] = null
	var down := each.keys(); down.sort(); down.reverse()
	for top: float in down:
		var there: Dictionary = land.call(at.call(top))
		if absf(there.top - top) < 1e-6: return there
	return land.call(at.call(0.0))
