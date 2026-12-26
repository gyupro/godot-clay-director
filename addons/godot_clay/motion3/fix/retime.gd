extends RefCounted
## Where QA reports the motion too fast (a one-frame pop, or a limit the spec named) the key intervals around it get longer, borrowing
## the frames from their neighbours in the same window. The frame count and every key outside the windows stay; m.time_map lets frame
## ranges follow. An air run that falls keeps its key interval as keyed: a fall is fast because gravity makes it so.
## Ported from CozyClay 3.3.10 src/motion3/fix/retime.js (AGPL-3.0-or-later). Runs are [[a, b]] indexes of m.frames.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const Style := preload("res://addons/godot_clay/motion3/qa/style.gd")
const HEADROOM := 1.1
const MIN_RATE := 0.35
const PASSES := 3

static func _key_frames(m: Motion) -> PackedFloat64Array:
	var seen := {}
	for k: Dictionary in m.keys: seen[float(k.f)] = true
	var out := PackedFloat64Array(seen.keys()); out.sort()
	return out

## QA's too-fast reading of each frame.
static func _raw(m: Motion) -> PackedFloat64Array: var c: Dictionary = m.spec.get("checks", {}); return Style.speed_excess(m, c.get("limits", {}), Checks.limits_of(c))

## The key intervals [p, q] that hold each air run: those two keys stay where they are, so the frames between keep their timing.
static func _held(air: Array, keys: PackedFloat64Array, n: int) -> Array:
	return air.map(func(r: Array) -> Array:
		var p := 0.0; var q := n - 1.0
		for f in keys:
			if f <= r[0] - 1: p = maxf(p, f)
			if f >= r[1] + 1: q = minf(q, f)
		return [p, q])

## How many times too fast each frame is: 0 in an air run, and where the acceleration reads a velocity a held interval of `own` keeps.
static func _excess(raw: PackedFloat64Array, air: Array, keys: PackedFloat64Array, own: Array) -> PackedFloat64Array:
	var e := raw.duplicate(); var n := e.size()
	for r: Array in air: for f in range(r[0], r[1] + 1): e[f] = 0.0
	for h: Array in _held(own, keys, n):
		# a key a retime moved off the frame grid holds none
		if h[0] == floorf(h[0]): for f in range(int(h[0]) + 1, mini(n - 1, floori(h[1] + 1.0)) + 1): e[f] = 0.0
	return e

static func _fast(e: PackedFloat64Array, from: float, to: float) -> bool:
	for v in e.slice(int(from) + 1, int(to) + 1): if v > 1: return true
	return false

## Windows cut where they reach into a held interval: the parts outside it that still hold a too-fast frame.
static func _outside(wins: Array, holds: Array, e: PackedFloat64Array) -> Array:
	var out := wins
	for h: Array in holds:
		var next := []
		for w: Array in out:
			if w[1] <= h[0] or w[0] >= h[1]: next.append(w); continue
			for x: Array in [[w[0], minf(w[1], h[0])], [maxf(w[0], h[1]), w[1]]]: if x[1] - x[0] >= 2 and _fast(e, x[0], x[1]): next.append(x)
		out = next
	return out

## Windows [a, b] (key frames) around each run of too-fast frames, merged where they overlap.
static func _windows(e: PackedFloat64Array, keys: PackedFloat64Array, n: int) -> Array:
	var out := []; var i := 1
	while i < n:
		if e[i] <= 1: i += 1; continue
		var j := i
		while j + 1 < n and e[j + 1] > 1: j += 1
		var w := maxi(6, 2 * (j - i + 1)); var a := 0.0; var b := n - 1.0
		for f in keys:
			if f <= i - 1 - w: a = maxf(a, f)
			if f >= j + w: b = minf(b, f)
		if out.size() and a <= out[-1][1]: out[-1][1] = maxf(out[-1][1], b)
		else: out.append([a, b])
		i = j + 1
	return out

## New times for the breakpoints of a window: each interval scaled by what it needs, or by the one rate that keeps the window's length.
static func _spread(e: PackedFloat64Array, cuts: Array) -> Dictionary:
	var total: float = cuts[-1] - cuts[0]; var segs := []
	for i in cuts.size() - 1:
		var most := 0.0
		for f in range(floori(cuts[i]) + 1, ceili(cuts[i + 1]) + 1): if f < e.size(): most = maxf(most, e[f])
		segs.append([cuts[i + 1] - cuts[i], HEADROOM * most])
	var lo := MIN_RATE; var hi := 1.0
	for it in 40:
		var mid := (lo + hi) / 2.0; var sum := 0.0
		for s: Array in segs: sum += s[0] * maxf(s[1], mid)
		if sum > total: hi = mid
		else: lo = mid
	var all := 0.0; var times := [cuts[0]]; var stretch := -INF
	for s: Array in segs: all += s[0] * maxf(s[1], lo)
	for s: Array in segs: var d: float = s[0] * maxf(s[1], lo) * (total / all); times.append(times[-1] + d); stretch = maxf(stretch, d / s[0])
	times[-1] = cuts[-1]
	return {"cuts": cuts, "T": times, "stretch": stretch}

static func _pieces(e: PackedFloat64Array, air: Array, keys: PackedFloat64Array, n: int) -> Array:
	var wins := _windows(e, keys, n)
	if air.size(): wins = _outside(wins, _held(air, keys, n), e)
	return wins.map(func(w: Array) -> Dictionary:
		var cuts := [w[0]]
		for f in keys: if f > w[0] and f < w[1]: cuts.append(f)
		cuts.append(w[1])
		return _spread(e, cuts))

static func _map(pieces: Array, f: float) -> float:
	for p: Dictionary in pieces:
		var cuts: Array = p.cuts; var i := 0
		if f < cuts[0] or f > cuts[-1]: continue
		while i < cuts.size() - 2 and f > cuts[i + 1]: i += 1
		return p.T[i] + (p.T[i + 1] - p.T[i]) * (f - cuts[i]) / (cuts[i + 1] - cuts[i])
	return f

## air: the falling runs whose key intervals stay as keyed; own: those of them the excess reads as held. With `bare` (air without own)
## note.same says whether every pass re-timed as it would holding bare alone.
static func retime(m: Motion, air := [], own := [], bare: Variant = null, note := {}) -> Variant:
	var n := m.frames.size(); var maps := []; var segments := 0; var stretch := 1.0; note.same = true
	for p in PASSES:
		var keys := _key_frames(m); var raw := _raw(m); var pieces := _pieces(_excess(raw, air, keys, own), air, keys, n)
		if bare != null and note.same: note.same = _pieces(_excess(raw, bare, keys, []), bare, keys, n) == pieces
		if pieces.is_empty(): break
		for x: Dictionary in pieces: stretch = maxf(stretch, x.stretch)
		segments += pieces.size(); maps.append(pieces)
		var moved := []
		for k: Dictionary in m.keys: var next := k.duplicate(); next.f = _map(pieces, k.f); next.at = k.get("at", k.f); moved.append(next)
		Compile.rebake(m, moved); Compile.solve(m, Compile.all_frames(m))
	if maps.is_empty(): return null
	m.time_map = func(f: float) -> float:
		var x := f
		for pieces: Array in maps: x = _map(pieces, x)
		return x
	var left := 0
	for v in _excess(_raw(m), air, _key_frames(m), own): if v > 1: left += 1
	return {"windows": segments, "maxStretch": JS.round_to(stretch, 2), "stillFast": left, "how": "key intervals around speed spikes stretched"}
