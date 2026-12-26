extends RefCounted
## The body above the soles against the floor, on the skin: the fitted body's grid cells moved onto the skin, one point per cube of
## `spacing` m, and the fingers' phalanx capsules; a rig without a fitted body is read on its joint capsules.
## Ported from CozyClay 3.3.10 src/motion3/qa/floor.js (AGPL-3.0-or-later).

const Native := preload("res://addons/godot_clay/native/native.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const SPACING := 0.01
const COARSE := 0.03
const REGIONS := [["^Hips$", "hips"], ["^(Spine|Spine1)$", "torso_lo"], ["^Spine2$", "torso_hi"], ["^Neck$", "neck"], ["^Head", "head"], ["Shoulder$", "shoulder"],
	["UpLeg$", "thigh"], ["Leg$", "shin"], ["(Foot|Toe)", "foot"], ["ForeArm$", "farm"], ["Arm$", "uarm"], ["Hand$", "hand"]]
static var _regions := REGIONS.map(func(r: Array) -> Array: return [RegEx.create_from_string(r[0]), r[1]])

## The QA part name of bone b ("thigh_l", "torso_hi", ...) (body-checks.js regionOf).
static func region_of(sk: Sk, b: int) -> String:
	var known: Dictionary = sk.cache.get_or_add("regions", {})
	if not known.has(b): known[b] = _region(sk, b)
	return known[b]
static func _region(sk: Sk, b: int) -> String:
	var name := sk.names[b] if b >= 0 and b < sk.names.size() else ""; var side := "_l" if name.begins_with("Left") else "_r" if name.begins_with("Right") else ""
	for r: Array in _regions: if r[0].search(name) != null: return r[1] + side
	return name

## Skin points of every fitted bone but the feet: [{b, part, pts (bind frame), reach (the farthest from the joint)}], or null.
static func body_skin(sk: Sk, spacing := SPACING) -> Variant:
	var key := "skin%s" % spacing
	if sk.cache.has(key): return sk.cache[key]
	var body := Body.body_for(sk); var out: Variant = null
	if body != null:
		out = []
		for g in body.grids:
			if sk.names[g.b].contains("Foot") or sk.names[g.b].contains("Toe"): continue
			var pts := _on_skin(g, body.step, spacing); var reach := 0.0
			for p in pts: reach = maxf(reach, p.length())
			out.append({"b": g.b, "part": region_of(sk, g.b), "pts": pts, "reach": reach})
	sk.cache[key] = out
	return out

## The same points in the compiled part (native/clay_rs/src/touch.rs ClayNativeSkin), or null without it or without a fitted body.
static func core_skin(sk: Sk, spacing := SPACING) -> Object:
	if Native.core() == null: return null
	var key := "core_skin%s" % spacing
	if not sk.cache.has(key):
		var skin: Variant = body_skin(sk, spacing)
		sk.cache[key] = null if skin == null else make_skin(sk, skin.map(func(e: Dictionary) -> Array: return [e.b, e.part.begins_with("hand_"), e.pts, e.reach]), ["LeftHand", "RightHand"], true)
	return sk.cache[key]
static func make_skin(sk: Sk, parts: Array, at: Array, fingers: bool) -> Object:
	var k := sk.rig_scale("hand"); var hands := []
	for side: String in ["Left", "Right"]:
		var j := PackedInt32Array()
		if fingers: for f: String in G.FINGER_NAMES: for i in 4: j.append(sk.at("%sHand%s%d" % [side, f, i + 1]))
		hands.append(PackedInt32Array() if j.has(-1) else j)
	return Native.core().touch_skin(sk.rest_world_pos.size(), parts, PackedInt32Array(at.map(func(n: String) -> int: return sk.at(n))), hands[0], hands[1], G.PHALANX * k, G.TIP_PAST * k)

## The cells within half a step of the skin moved onto it along the grid's gradient; in 64 bits, as which cube a point falls in decides.
static func _on_skin(g: Body.Grid, step: float, spacing: float) -> PackedVector3Array:
	var core := Native.core()
	if core: return core.on_skin(g.data, Vector3i(g.nx, g.ny, g.nz), PackedFloat64Array(g.lo64), step, spacing)
	var out := PackedVector3Array(); var seen := {}; var ny := g.ny; var nz := g.nz; var d := g.data; var lo := g.lo64; var x0: float = lo[0]; var y0: float = lo[1]; var z0: float = lo[2]; var half := step / 2.0
	for i in range(1, g.nx - 1): for j in range(1, ny - 1):
		var row := (i * ny + j) * nz
		for k in range(1, nz - 1):
			var a := row + k; var v := roundf(d[a] * 1000.0) / 1000.0
			if absf(v) > half: continue
			var gx := (roundf(d[a + ny * nz] * 1000.0) - roundf(d[a - ny * nz] * 1000.0)) / 1000.0; var gy := (roundf(d[a + nz] * 1000.0) - roundf(d[a - nz] * 1000.0)) / 1000.0; var gz := (roundf(d[a + 1] * 1000.0) - roundf(d[a - 1] * 1000.0)) / 1000.0
			var l := sqrt(gx * gx + gy * gy + gz * gz)
			if l < 1e-9: continue
			var t := v / l; var qx := x0 + i * step - gx * t; var qy := y0 + j * step - gy * t; var qz := z0 + k * step - gz * t
			var cell := Vector3i(floori(qx / spacing), floori(qy / spacing), floori(qz / spacing))
			if not seen.has(cell): seen[cell] = true; out.append(Vector3(qx, qy, qz))
	return out

static func _driver(part: String) -> String: return part.right(1) if part.left(-2) in ["fingers", "hand", "farm"] else "body"

## How deep each part's skin goes under the floor: {part: depth}, negative above it; parts that cannot be deeper than `past` are left out.
static func floor_depths(sk: Sk, s: Sk.State, past := -INF) -> Dictionary:
	var deep := {}; var skin: Variant = body_skin(sk); var core := core_skin(sk)
	if core:
		var got: PackedFloat64Array = core.depths(s.P, s.R, past, 0.3 * sk.rig_scale("hand")); var n := got.size() - 2
		for i in got.size(): if not is_nan(got[i]): var part: String = skin[i].part if i < n else ["fingers_l", "fingers_r"][i - n]; deep[part] = maxf(deep.get(part, -INF), got[i])
		return deep
	if skin != null:
		for e: Dictionary in skin:
			var o := s.P[e.b]
			if e.reach - o.y <= past: continue
			var r := s.R[e.b]; var row := Vector3(r.x.y, r.y.y, r.z.y); var low := INF
			for q: Vector3 in e.pts: low = minf(low, row.dot(q))
			deep[e.part] = maxf(deep.get(e.part, -INF), -(o.y + low))
	else:
		for c: Array in G.capsules_for(sk): deep[c[0]] = maxf(deep.get(c[0], -INF), c[3] - minf(s.P[sk.index[c[1]]].y, s.P[sk.index[c[2]]].y))
	for side: String in ["Left", "Right"]:
		if s.P[sk.index[side + "Hand"]].y - 0.3 * sk.rig_scale("hand") > -past: continue
		for c: Array in G.finger_capsules(sk, s, side): deep[c[0]] = maxf(deep.get(c[0], -INF), c[3] - minf(c[1].y, c[2].y))
	return deep

## The parts deepest under the floor, one for each arm below the elbow and one for the rest of the body: [[part, depth]] past `allow`.
static func floor_parts(sk: Sk, s: Sk.State, allow: float) -> Array:
	var worst := {}; var deep := floor_depths(sk, s, allow)
	for part: String in deep:
		var k := _driver(part); var d: float = deep[part]
		if d > allow and not (worst.has(k) and worst[k][1] >= d): worst[k] = [part, d]
	return worst.values()

## visit(part, p, r) for the skin of the body but the feet, one point per COARSE cube, and points on the fingers' axes with their radius;
## keep(part) picks the parts. A visit that returns true stops it, and visit_skin returns true.
static func visit_skin(sk: Sk, s: Sk.State, visit: Callable, keep := Callable()) -> bool:
	var axis := func(part: String, a: Vector3, b: Vector3, r: float) -> bool:
		if keep.is_valid() and not keep.call(part): return false
		for p in G.seg_points(a, b, 3): if visit.call(part, p, r): return true
		return false
	var skin: Variant = body_skin(sk, COARSE)
	if skin != null:
		for e: Dictionary in skin:
			if keep.is_valid() and not keep.call(e.part): continue
			for p: Vector3 in Transform3D(s.R[e.b], s.P[e.b]) * (e.pts as PackedVector3Array): if visit.call(e.part, p, 0.0): return true
	else:
		for c: Array in G.capsules_for(sk): if axis.call(c[0], s.P[sk.index[c[1]]], s.P[sk.index[c[2]]], c[3]): return true
	for side: String in ["Left", "Right"]: for c: Array in G.finger_capsules(sk, s, side): if axis.call(c[0], c[1], c[2], c[3]): return true
	return false
