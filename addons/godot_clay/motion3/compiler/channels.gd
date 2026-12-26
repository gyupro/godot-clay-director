extends RefCounted
## Keyed channels -> per-frame values. Ported from CozyClay 3.3.10 src/motion3/compiler/channels.js (AGPL-3.0-or-later).
## keys: [{f, set: {channel: value}, step?: [channel], src?}], a value a number, an [x, y, z] array or a {preset: weight} map.
## A baked channel is a PackedFloat64Array (number), an Array of three of them (vector, component first: baked.root[1][f]) or an
## Array of Dictionaries (map); `at` reads any of them at a frame.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const O := preload("res://addons/godot_clay/motion3/compiler/overlap.gd")
const Native := preload("res://addons/godot_clay/native/native.gd")
const FLOW_LAG := {"spine": 0.0, "head": 2.0, "arms": 3.0}
const HEAD_LEAD := 5
const OVER_FRAC := 0.15
const OVER_MAX := 6.0

static func _slopes(x: PackedFloat64Array, y: PackedFloat64Array) -> PackedFloat64Array:
	var n := y.size(); var m := PackedFloat64Array(); m.resize(n)
	for i in range(1, n - 1):
		var h0 := x[i] - x[i - 1]; var h1 := x[i + 1] - x[i]; var d0 := (y[i] - y[i - 1]) / h0; var d1 := (y[i + 1] - y[i]) / h1
		if d0 * d1 > 0: var w1 := 2.0 * h1 + h0; var w2 := h1 + 2.0 * h0; m[i] = (w1 + w2) / (w1 / d0 + w2 / d1)
	return m

static func _hermite(h: float, t: float, y0: float, m0: float, y1: float, m1: float) -> float:
	var t2 := t * t; var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * y0 + (t3 - 2.0 * t2 + t) * h * m0 + (-2.0 * t3 + 3.0 * t2) * y1 + (t3 - t2) * h * m1

## Catmull-Rom slopes, flat at a hold and at the ends, each segment's overshoot bounded.
static func _smooth_slopes(x: PackedFloat64Array, y: PackedFloat64Array) -> PackedFloat64Array:
	var n := y.size(); var m := PackedFloat64Array(); m.resize(n)
	for i in range(1, n - 1): if y[i] != y[i - 1] and y[i] != y[i + 1]: m[i] = (y[i + 1] - y[i - 1]) / (x[i + 1] - x[i - 1])
	for i in n - 1:
		var h := x[i + 1] - x[i]; var lo := minf(y[i], y[i + 1]); var hi := maxf(y[i], y[i + 1]); var limit := minf(OVER_MAX, OVER_FRAC * (hi - lo))
		for tries in 12:
			var over := 0.0
			for k in range(1, 16):
				var v := _hermite(h, ((x[i] + (h * k) / 16.0) - x[i]) / h, y[i], m[i], y[i + 1], m[i + 1]); over = maxf(over, maxf(v - hi, lo - v))
			if over <= limit + 1e-9: break
			m[i] *= 0.7; m[i + 1] *= 0.7
	return m

static func _stem(ch: String) -> String: return ch.left(ch.rfind("_"))
static func _side(ch: String) -> String: return ch.right(1) if ch.ends_with("_l") or ch.ends_with("_r") else ""
static func _is_trunk(ch: String) -> bool: return ch.begins_with("spine_") or ch.begins_with("chest_") or ch.begins_with("head_")
static func _flows(ch: String) -> bool: return (_stem(ch) in ["spine", "chest", "head"] and ch.get_slice("_", 1) in ["yaw", "pitch", "roll"]) or (_side(ch) != "" and _stem(ch) in ["aswing", "abend"])
static func _is_arm(ch: String) -> bool: return _side(ch) != "" and _stem(ch) in ["hand", "armw", "elbow", "aswing", "abend", "wflex", "wtwist"]
## w_<anchor>_<side>, the weight of a hand target or fit.
static func is_weight(ch: String) -> bool: return ch.begins_with("w_") and _side(ch) != "" and ch.length() > 4
static func _ik_sides(ch: String) -> Array: return ["l", "r"] if _is_trunk(ch) else [_side(ch)] if _side(ch) != "" and _stem(ch) in ["aswing", "abend", "wflex", "wtwist"] else []
static func _family(ch: String) -> String: return "spine" if ch.begins_with("spine_") or ch.begins_with("chest_") else "head" if ch.begins_with("head_") else "arms" if _side(ch) != "" and _stem(ch) in ["aswing", "abend"] else ""

## spec.flow -> {smooth, lag, overlap, head_lead, seed, hands}: null is the default, false turns all off.
static func flow_options(flow: Variant = null, seed := "", hands := {"l": [], "r": []}) -> Dictionary:
	if flow is bool and flow == false: return {"smooth": false, "lag": {"spine": 0.0, "head": 0.0, "arms": 0.0}, "overlap": 0.0, "head_lead": 0, "seed": seed, "hands": hands}
	var f: Dictionary = flow if flow is Dictionary else {}; var lag: Variant = f.get("lag"); var each := FLOW_LAG.duplicate()
	if lag is bool and lag == false: lag = 0.0
	if JS.is_num(lag): each = {"spine": float(lag), "head": float(lag), "arms": float(lag)}
	elif lag is Dictionary: each.merge(lag, true)
	var over: Variant = f.get("overlap"); var lead: Variant = f.get("headLead"); var smooth: Variant = f.get("smooth")
	return {"smooth": not (smooth is bool and smooth == false), "lag": each, "overlap": 0.0 if over is bool and over == false else float(over) if JS.is_num(over) else 1.0,
		"head_lead": 0 if lead is bool and lead == false else JS.round_i(lead) if JS.is_num(lead) else HEAD_LEAD, "seed": seed, "hands": hands}

static func _floats(v: Variant) -> Variant:
	if v is Vector3: return [v.x, v.y, v.z]
	if v is Array: return v.map(func(e: Variant) -> float: return float(e))
	if v is Dictionary:
		var out := {}
		for k: Variant in v: out[k] = float(v[k]) if v[k] != null else 0.0
		return out
	return float(v)

## One channel's key points and timing; eval reads a component's value at frame q.
class Track extends RefCounted:
	const Own := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
	const Ov := preload("res://addons/godot_clay/motion3/compiler/overlap.gd")
	const NONE: PackedFloat64Array = []
	var ch: String; var pts: Array; var x := PackedFloat64Array(); var steps := false; var smooth: bool; var lag: float; var most: float; var delay: Ov.Delay; var trail: Ov.Delay; var gap: PackedFloat64Array; var n: int; var amount: float

	func keyed_at(f: float) -> float: return f - trail.at(f) * minf(1.0, (n - 1 - f) / (2.0 * trail.most)) if trail else f
	func at(f: float) -> float:
		if not most > 0: return keyed_at(f)
		var d := 0.0
		if delay: d = delay.at(f); if gap.size(): d = minf(d, Ov.OVERLAP_SLOPE * gap[int(f)])
		return keyed_at(f) - (lag + d) * minf(1.0, (n - 1 - f) / (2.0 * most))

	## A settle near an arm's IK would be cut by the fade: none within its span and a few frames.
	func clear(a: float, b: float) -> bool:
		if gap.is_empty(): return true
		for f in range(maxi(0, floori(a)), mini(n - 1, ceili(b + most)) + 1): if gap[f] < 2: return false
		return true

	func frames(y: PackedFloat64Array, flowing: bool, number: bool) -> PackedFloat64Array:
		var bumps := Ov.settle_bumps(ch, pts, y, amount, n - 1, clear) if flowing and number else []; var core := Native.core()
		if core:
			var holds := PackedByteArray(); var flat := PackedFloat64Array()
			if steps: for p: Dictionary in pts: holds.append(1 if p.step else 0)
			for b: Array in bumps: flat.append_array(b)
			return core.track_frames(x, y, holds, n, smooth and flowing, flowing, lag, most, gap, delay.x if delay else NONE, delay.lam if delay else NONE, trail.x if trail else NONE, trail.lam if trail else NONE, flat)
		var m: PackedFloat64Array = Own._smooth_slopes(x, y) if smooth and flowing else Own._slopes(x, y)
		var out := PackedFloat64Array(); out.resize(n); var last := x.size() - 1
		for q in n:
			var f := at(q) if flowing else keyed_at(q); var v: float; var held := false
			if steps: for i in range(1, last + 1): if pts[i].step and f >= x[i - 1] and f < x[i]: v = y[i - 1]; held = true; break
			if not held:
				if last == 0 or f <= x[0]: v = y[0]
				elif f >= x[last]: v = y[last]
				else:
					var i := x.bsearch(f) - 1; var h := x[i + 1] - x[i]
					v = Own._hermite(h, (f - x[i]) / h, y[i], m[i], y[i + 1], m[i + 1])
				if bumps.size(): v += Ov.bump_at(bumps, f)
			out[q] = v
		return out

## The frames of points nothing makes late: a value y at each frame of x, rising.
static func keyed(x: PackedFloat64Array, y: PackedFloat64Array, n: int) -> PackedFloat64Array: var t := Track.new(); t.x = x; t.n = n; return t.frames(y, false, false)

## {frames, plain?}: one channel's frames and, for a flowing body channel, its keyed frames.
static func _bake_one(ch: String, list: Array, n: int, flow: Dictionary, trails: Dictionary, gap := PackedFloat64Array()) -> Dictionary:
	var by := {}
	for p: Dictionary in list: by[p.f] = p
	var t := Track.new(); t.ch = ch; t.pts = by.values(); t.n = n; t.gap = gap; t.amount = flow.overlap
	for p: Dictionary in t.pts: t.x.append(p.f); t.steps = t.steps or p.step
	var first: Variant = t.pts[0].value; var number := first is float
	t.smooth = flow.smooth and _flows(ch); t.lag = flow.lag.get(_family(ch), 0.0)
	if number: t.delay = O.overlap_delay(ch, t.pts, flow.overlap, gap)
	if _is_arm(ch): t.trail = trails.get(_side(ch))
	t.most = t.lag + (t.delay.most if t.delay else 0.0)
	var series := func(get: Callable) -> PackedFloat64Array:
		var y := PackedFloat64Array()
		for p: Dictionary in t.pts: y.append(get.call(p.value))
		return y
	if number:
		var y: PackedFloat64Array = series.call(func(v: float) -> float: return v); var out := {"frames": t.frames(y, true, true)}
		if (t.smooth or t.most > 0) and _ik_sides(ch).size(): out.plain = t.frames(y, false, true)
		return out
	if first is Array:
		var comps := []
		for i in first.size(): comps.append(t.frames(series.call(func(v: Array) -> float: return v[i] if i < v.size() and v[i] != null else NAN), true, false))
		return {"frames": comps}
	var names := {}; var maps := []
	for p: Dictionary in t.pts: for k: String in p.value: names[k] = null
	for k: String in names: names[k] = t.frames(series.call(func(v: Dictionary) -> float: return v.get(k, 0.0)), true, false)
	for f in n:
		var o := {}
		for k: String in names: o[k] = names[k][f]
		maps.append(o)
	return {"frames": maps}

static func bake_channels(keys: Array, n: int, flow := flow_options()) -> Dictionary:
	var by := {}
	for key: Dictionary in JS.sorted_by(keys, func(k: Dictionary) -> float: return k.f):
		var step: Variant = key.get("step"); var from: Variant = key.get("src")
		for ch: String in key.get("set", {}):
			if key.set[ch] == null: continue
			by.get_or_add(ch, []).append({"f": float(key.f), "at": float(key.get("at", key.f)), "value": _floats(key.set[ch]), "step": step is Array and ch in step, "src": from})
	# the top spine bone's share breaks after the two below it, so it is baked as its own channel
	var over: float = flow.overlap; var entries := []; var pre := {}; var near := {}; var trails := {}
	for ch: String in by: entries.append([ch, by[ch]])
	if over > 0:
		for ch: String in by: if ch.begins_with("spine_"): entries.append([ch.replace("spine", "chest"), by[ch]])
		for e: Array in entries: if is_weight(e[0]): pre[e[0]] = _bake_one(e[0], e[1], n, flow, trails)
		var touch := {}
		for k: String in ["l", "r"]: touch[k] = O.contact_gap(flow.hands.get(k, []), pre.keys().filter(func(ch: String) -> bool: return _side(ch) == k).map(func(ch: String) -> PackedFloat64Array: return pre[ch].frames), n)
		for k: String in ["l", "r"]:
			var arm := by.keys().filter(func(ch: String) -> bool: return _is_arm(ch) and _side(ch) == k)
			trails[k] = O.side_trail(arm.map(func(ch: String) -> Dictionary: return {"list": by[ch], "weight": ch.begins_with("armw_")}), k, over, flow.seed, touch[k])
		for e: Array in entries: if e[0] == "armw_l" or e[0] == "armw_r": pre[e[0]] = _bake_one(e[0], e[1], n, flow, trails)
	var out := {}; var plain := {}
	for e: Array in entries:
		var ch: String = e[0]; var baked: Dictionary
		if pre.has(ch): baked = pre[ch]
		else:
			var on := _ik_sides(ch).filter(func(k: String) -> bool: return pre.has("armw_" + k)); var key := "".join(PackedStringArray(on))
			if on.size() and not near.has(key): near[key] = O.ik_gap(on.map(func(k: String) -> PackedFloat64Array: return pre["armw_" + k].frames), n)
			baked = _bake_one(ch, e[1], n, flow, trails, near[key] if on.size() else PackedFloat64Array())
		out[ch] = baked.frames
		if baked.has("plain"): plain[ch] = baked.plain
	# flow fades out as the arm goes onto its IK (the trunk with either arm)
	for ch: String in plain:
		var ws := _ik_sides(ch).map(func(k: String) -> Variant: return out.get("armw_" + k)).filter(func(w: Variant) -> bool: return w != null)
		if ws.is_empty(): continue
		var v: PackedFloat64Array = out[ch]; var keyed: PackedFloat64Array = plain[ch]
		for f in n:
			var w := 0.0
			for a: PackedFloat64Array in ws: w = maxf(w, a[f])
			w = minf(1.0, 4.0 * w); v[f] += (keyed[f] - v[f]) * w * (2.0 - w)
		out[ch] = v
	return out

static func is_vec(track: Variant) -> bool: return track is Array and track.size() and track[0] is PackedFloat64Array

## A baked channel's value at frame f: float, Vector3 (a three-part vector) or Dictionary.
static func at(track: Variant, f: int) -> Variant:
	if track is PackedFloat64Array: return track[f]
	if not is_vec(track): return track[f]
	return Vector3(track[0][f], track[1][f], track[2][f]) if track.size() == 3 else track.map(func(c: PackedFloat64Array) -> float: return c[f])

static func num_at(baked: Dictionary, ch: String, f: int, d := 0.0) -> float:
	var t: Variant = baked.get(ch); return t[f] if t is PackedFloat64Array and f >= 0 and f < t.size() else d

static func vec_at(baked: Dictionary, ch: String, f: int) -> Vector3: var t: Array = baked[ch]; return Vector3(t[0][f], t[1][f], t[2][f])
static func vec64_at(baked: Dictionary, ch: String, f: int) -> Array: var t: Array = baked[ch]; return [t[0][f], t[1][f], t[2][f]]
static func put_vec(baked: Dictionary, ch: String, f: int, v: Array) -> void: for i in 3: baked[ch][i][f] = v[i]
static func add_vec(baked: Dictionary, ch: String, f: int, d: Vector3) -> void: for i in 3: baked[ch][i][f] += d[i]
## A channel of its own over the same frames.
static func copy(track: Variant) -> Variant: return track.map(func(c: PackedFloat64Array) -> PackedFloat64Array: return c.duplicate()) if is_vec(track) else track.duplicate()

## Frame f's channel dict.
static func channels_at(baked: Dictionary, f: int) -> Dictionary:
	var out := {}
	for ch: String in baked: out[ch] = at(baked[ch], f)
	return out
