extends RefCounted
## The gravity parabola an airborne run should follow, through the frame before takeoff and the frame after landing.
## Ported from CozyClay 3.3.10 src/motion3/qa/ballistic.js (AGPL-3.0-or-later). y is the hips' height per frame, g in m per frame^2.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const MAX_FIX := 0.5              # a correction past this is no fix: the run needs fewer frames, not a higher arc

## {from, to, v0, delta: fitted - actual per frame a..b, worst: the frame of the largest}, or null with no anchor or past max_fix.
static func arc(y: PackedFloat64Array, a: int, b: int, g: float, max_fix := MAX_FIX) -> Variant:
	var from := a - 1; var to := b + 1
	if b < a or not g > 0 or from < 0 or to > y.size() - 1: return null
	var t := float(to - from); var v0 := (y[to] - y[from]) / t + g * t / 2.0; var delta := PackedFloat64Array(); var worst := a
	for f in range(a, b + 1):
		var u := float(f - from); delta.append(y[from] + v0 * u - g / 2.0 * u * u - y[f])
		if absf(delta[f - a]) > absf(delta[worst - a]): worst = f
	return null if absf(delta[worst - a]) > max_fix else {"from": from, "to": to, "v0": v0, "delta": delta, "worst": worst}

## The frames a quarter, half and three quarters of the way between the anchors, each once, inside the run.
static func arc_frames(at: Dictionary) -> Array:
	var out := []
	for q: float in [0.25, 0.5, 0.75]: var f := clampi(JS.round_i(at.from + (at.to - at.from) * q), at.from + 1, at.to - 1); if not f in out: out.append(f)
	return out

## For an arc past MAX_FIX: {off, frames, apex (what they need), height (the hips' own), fits (the frames that height fits)}, else null.
static func prescription(y: PackedFloat64Array, a: int, b: int, g: float) -> Variant:
	var at: Variant = arc(y, a, b, g, INF)
	if at == null or absf(at.delta[at.worst - a]) <= MAX_FIX: return null
	var frames: int = at.to - at.from; var height := -INF
	for f in range(a, b + 1): height = maxf(height, y[f])
	height -= y[at.from]
	return {"off": at.delta[at.worst - a], "frames": frames, "apex": g * frames * frames / 8.0, "height": height, "fits": JS.round_i(sqrt(8.0 * height / g)) if height > 0 else 0}
