extends RefCounted
## The idle layer: a held pose breathes, drifts its head and, standing, shifts its weight. Ported from CozyClay 3.3.10
## src/motion3/compiler/idle.js (AGPL-3.0-or-later). Deterministic: its phases come from where the character first stands.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const O := preload("res://addons/godot_clay/motion3/compiler/overlap.gd")
const BREATH := {"period": 3.8, "deg": 0.8}
const HEAD := {"yaw": 0.9, "pitch": 0.6}
const SWAY := {"period": 5.6, "m": 0.012, "list": 1.4}
const RAMP := 0.5
const MOVE := 1e-4

## Does a baked channel change from frame f - 1 to f?
static func _changes(track: Variant, f: int) -> bool:
	if track is PackedFloat64Array: return absf(track[f] - track[f - 1]) > 0.01
	if Ch.is_vec(track): return track.any(func(c: PackedFloat64Array) -> bool: return absf(c[f] - c[f - 1]) > MOVE)
	for k: String in track[f]: if absf(track[f][k] - track[f - 1].get(k, 0.0)) > 1e-3: return true
	return false

## Marks the frames an object is carried, from its whole-numbered grab on.
static func _mark_carry(o: Dictionary, on: PackedFloat64Array, n: int) -> void:
	if o.grab != floor(o.grab): return
	for f in range(maxi(0, int(o.grab)), mini(n, ceili(o.release) if JS.is_num(o.get("release")) else n)): on[f] = 1.0

static func _hold_weights(baked: Dictionary, spec: Dictionary, n: int, fps: float) -> PackedFloat64Array:
	var moving := PackedFloat64Array(); moving.resize(n); moving[0] = 1.0
	for f in range(1, n): for ch: String in baked: if _changes(baked[ch], f): moving[f] = 1.0; moving[f - 1] = 1.0; break
	for ch: String in baked:
		if ch == "armw_l" or ch == "armw_r" or Ch.is_weight(ch): for f in n: if baked[ch][f] > 1e-3: moving[f] = 1.0
	for o: Variant in spec.get("objects", {}).values(): if o is Dictionary and JS.is_num(o.get("grab")): _mark_carry(o, moving, n)
	for g: Variant in spec.get("goals", []):
		if g is Dictionary and g.has("still") and g.get("at") is Array and g.at.size(): for f in range(maxi(0, JS.round_i(g.at[0])), mini(n - 1, JS.round_i(g.at[-1])) + 1): moving[f] = 1.0
	return _ramped(moving, n, fps)

## 0 on the marked frames, easing to 1 RAMP seconds away from them.
static func _ramped(on: PackedFloat64Array, n: int, fps: float) -> PackedFloat64Array:
	var ramp := maxi(1, JS.round_i(RAMP * fps)); var d := O.ik_gap([on], n)
	for f in n: d[f] = JS.smoothstep01(minf(1.0, d[f] / ramp))
	return d

## Per hand, how much it works at each frame (1 on IK, on a target or carrying); null for an idle hand.
static func busy_hands(baked: Dictionary, spec: Dictionary, n: int, fps: float) -> Dictionary:
	var out := {}
	for k: String in ["l", "r"]:
		var busy := PackedFloat64Array(); busy.resize(n)
		for ch: String in baked: if ch == "armw_" + k or (Ch.is_weight(ch) and ch.ends_with("_" + k)): for f in n: if baked[ch][f] > 1e-3: busy[f] = 1.0
		for o: Variant in spec.get("objects", {}).values(): if o is Dictionary and JS.is_num(o.get("grab")) and spec.get("props", {}).get(o.get("prop"), {}).get("hand") == k: _mark_carry(o, busy, n)
		if not busy.has(1.0): out[k] = null; continue
		var w := _ramped(busy, n, fps)
		for f in n: w[f] = 1.0 - w[f]
		out[k] = w
	return out

## The idle offsets per frame ({channel: delta}, root a Vector3; null where there are none), or [] when the layer is off.
static func idle_layer(baked: Dictionary, spec: Dictionary, sk: Sk, n: int) -> Array:
	var off: Variant = spec.get("idle")
	if (off is bool and off == false) or not baked.has("root") or not baked.has("foot_l") or not baked.has("foot_r"): return []
	var fps: float = spec.get("fps", 30); var w := _hold_weights(baked, spec, n, fps)
	if not Array(w).any(func(x: float) -> bool: return x > 0): return []
	var stand_y: float = sk.rest64[sk.index.Hips][1]; var ank_y: float = sk.rest64[sk.index.LeftFoot][1]; var root: Array = Ch.vec64_at(baked, "root", 0)
	var rng := JS.Rng.new('[["%s","%s","%s"],"%s"]' % [JS.fixed(root[0], 3), JS.fixed(root[1], 3), JS.fixed(root[2], 3), JS.fixed(Ch.num_at(baked, "yaw", 0), 1)])
	var ph: Array[float] = []; var out := []; out.resize(n)
	for i in 5: ph.append(rng.next01() * TAU)
	for f in n:
		if not w[f] > 0: continue
		var t := f / fps; var k := w[f]
		var d := {"spine_pitch": -k * BREATH.deg * sin((TAU * t) / BREATH.period + ph[0]), "head_yaw": k * HEAD.yaw * (0.6 * sin((TAU * t) / 7.3 + ph[1]) + 0.4 * sin((TAU * t) / 11.9 + ph[4])),
			"head_pitch": k * HEAD.pitch * sin((TAU * t) / 9.1 + ph[2])}
		out[f] = d
		# the weight shift: both feet flat on the floor, the hips at standing height
		var feet := ["l", "r"].all(func(s: String) -> bool: return baked["foot_" + s][1][f] < ank_y + 0.03 and absf(Ch.num_at(baked, "fpitch_" + s, f)) < 2)
		if not feet or baked.root[1][f] < stand_y - 0.15: continue
		var s := k * sin((TAU * t) / SWAY.period + ph[3]); var yaw := deg_to_rad(Ch.num_at(baked, "yaw", f))
		d.root = Vector3(cos(yaw) * SWAY.m * s, 0, -sin(yaw) * SWAY.m * s); d.roll = SWAY.list * s; d.spine_roll = -SWAY.list * s
	return out

## Frame f's channels with the idle offsets added (a new dict; c itself is left alone).
static func with_idle(c: Dictionary, layer: Array, f: int) -> Dictionary:
	var out := c.duplicate(); var d: Variant = layer[f] if f < layer.size() else null
	if d == null: return out
	for ch: String in d:
		if d[ch] is float: out[ch] = float(c.get(ch, 0.0)) + d[ch]
		elif c.get(ch) != null: out[ch] = c[ch] + d[ch]
	for ch: String in ["chest_pitch", "chest_roll"]: var s := ch.replace("chest", "spine"); if c.has(ch) and d.has(s): out[ch] = c[ch] + d[s]
	return out
