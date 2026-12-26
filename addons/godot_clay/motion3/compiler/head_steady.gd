extends RefCounted
## While a walk runs the head keeps the gaze steadier than the trunk. Ported from CozyClay 3.3.10
## src/motion3/compiler/head-steady.js (AGPL-3.0-or-later).

const STEADY := {"yaw": 0.5, "pitch": 0.2, "roll": 0.7}
const LIMIT := {"yaw": 4.0, "pitch": 6.0, "roll": 10.0}
const WINDOW := 33
const FADE := 8.0
static var _tag := RegEx.create_from_string("^(.*\\bwalk(?:To)?) (?:start|step \\d+)$")
static var _walk := RegEx.create_from_string("\\bwalk(To)? (start|step \\d+|end)$")

static func is_walk_key(from: Variant) -> bool: return from is String and _walk.search(from) != null

## The walk spans in the keys, start to last step: [[f0, f1], ...].
static func walk_spans(keys: Array) -> Array:
	var spans := {}
	for k: Dictionary in keys:
		var m := _tag.search(k.src) if k.get("src") is String else null
		if m == null: continue
		var s: Array = spans.get_or_add(m.get_string(1), [INF, -INF]); s[0] = minf(s[0], k.f); s[1] = maxf(s[1], k.f)
	return spans.values().filter(func(s: Array) -> bool: return s[1] > s[0])

static func zeros(n: int) -> PackedFloat64Array: var z := PackedFloat64Array(); z.resize(n); return z

static func _average(xs: PackedFloat64Array, w: int) -> PackedFloat64Array:
	var half := w / 2; var n := xs.size(); var out := zeros(n)
	for f in n:
		var s := 0.0
		for i in range(f - half, f + half + 1): s += xs[clampi(i, 0, n - 1)]
		out[f] = s / (2 * half + 1)
	return out

## Weight of a head layer at f inside [f0, f1], faded in and out.
static func fade(f: int, f0: float, f1: float) -> float: var t := minf(1.0, minf((f - f0) / FADE, (f1 - f) / FADE)); return t * t * (3.0 - 2.0 * t)

## Adds the head's share of the trunk's sway to the baked head channels inside every walk (in place).
static func steady_head(baked: Dictionary, keys: Array, n: int) -> void:
	var spans := walk_spans(keys)
	if spans.is_empty(): return
	for axis: String in STEADY:
		var trunk: PackedFloat64Array = baked[axis].duplicate() if baked.has(axis) else zeros(n)
		if baked.has("spine_" + axis): for f in n: trunk[f] += baked["spine_" + axis][f]
		var mean := _average(trunk, WINDOW); var head := PackedFloat64Array(); var ch := "head_" + axis
		for s: Array in spans:
			if keys.any(func(k: Dictionary) -> bool: return k.f >= s[0] and k.f <= s[1] and k.set.get(ch) != null and not is_walk_key(k.get("src"))): continue
			if head.is_empty(): head = baked[ch].duplicate() if baked.has(ch) else zeros(n)
			for f in range(maxi(0, ceili(s[0])), mini(n - 1, floori(s[1])) + 1): head[f] -= STEADY[axis] * clampf(trunk[f] - mean[f], -LIMIT[axis], LIMIT[axis]) * fade(f, s[0], s[1])
		if head.size(): baked[ch] = head
