extends RefCounted
## COLLIDE for the feet: points on the skin of the foot and toe bones against the scene bodies, as "foot_<k> x <id>"; on a top they are
## on the ground there. Ported from CozyClay 3.3.10 src/motion3/qa/foot-checks.js (AGPL-3.0-or-later).

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Floor := preload("res://addons/godot_clay/motion3/qa/floor.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Native := preload("res://addons/godot_clay/native/native.gd")
const TOP := 0.7
const SPACING := 0.025

## Skin points of a foot in its bones' bind frames, [[bone, points]]; empty for a rig without a fitted body.
static func _foot_skin(sk: Sk, side: String) -> Array:
	var key := "foot_skin" + side
	if sk.cache.has(key): return sk.cache[key]
	var body := Body.body_for(sk); var out := []; var seen := {}
	if body != null: for g in body.grids:
		if g.b != sk.at(side + "Foot") and g.b != sk.at(side + "ToeBase"): continue
		var pts := PackedVector3Array(); var step := body.step; seen = {}
		if Native.core(): out.append([g.b, Native.core().by_skin(g.data, Vector3i(g.nx, g.ny, g.nz), PackedFloat64Array(g.lo64), step, SPACING)]); continue
		for i in g.nx: for j in g.ny: for k in g.nz:
			if absf(roundf(g.data[(i * g.ny + j) * g.nz + k] * 1000.0) / 1000.0) > step / 2.0: continue
			var x: float = g.lo64[0] + i * step; var y: float = g.lo64[1] + j * step; var z: float = g.lo64[2] + k * step; var cell := Vector3i(floori(x / SPACING), floori(y / SPACING), floori(z / SPACING))
			if not seen.has(cell): seen[cell] = true; pts.append(Vector3(x, y, z))
		out.append([g.b, pts])
	sk.cache[key] = out
	return out

## Both feet's in the compiled part (native/clay_rs/src/touch.rs ClayNativeSkin), or null.
static func _core(sk: Sk) -> Object:
	if Native.core() == null: return null
	if not sk.cache.has("foot_core"):
		var parts := []; var bare := false
		for side: String in ["Left", "Right"]: var skin := _foot_skin(sk, side); bare = bare or skin.is_empty(); for e: Array in skin: parts.append([e[0], side == "Right", e[1], 0.0])
		sk.cache.foot_core = null if bare else Floor.make_skin(sk, parts, ["LeftFoot", "RightFoot"], false)
	return sk.cache.foot_core

## World points on the foot's skin at state s; the sole points of a rig without a fitted body.
static func foot_probes(sk: Sk, s: Sk.State, side: String) -> PackedVector3Array:
	var skin := _foot_skin(sk, side); var out := PackedVector3Array()
	if skin.is_empty(): var sp := G.sole_points(sk, s, side); return PackedVector3Array([sp.heel, (sp.heel + sp.ball) * 0.5, sp.ball, (sp.ball + sp.tip) * 0.5, sp.tip])
	for e: Array in skin: out.append_array(Transform3D(s.R[e[0]], s.P[e[0]]) * (e[1] as PackedVector3Array))
	return out

## How deep the probes go into a box through its top and through its sides: {top, side} (-INF: not in), {top_at, side_at} the deepest probes.
static func foot_depths(probes: PackedVector3Array, box: Dictionary) -> Dictionary:
	var out := {"top": -INF, "side": -INF, "top_at": null, "side_at": null}; var core := Native.core()
	if core:
		var got: PackedFloat64Array = core.depths_in(probes, Ground.pack([{"box": box, "c": Vector3.ZERO, "r": 0.0}]))
		for i in 2: if got[i + 2] >= 0: var way: String = ["top", "side"][i]; out[way] = got[i]; out[way + "_at"] = probes[int(got[i + 2])]
		return out
	for p in probes:
		var d := -G.sd_box(p, box)
		if d <= 0: continue
		var way := "top" if G.box_normal(p, box).y > TOP else "side"
		if d > out[way]: out[way] = d; out[way + "_at"] = p
	return out

## spheres: ground.gd's [{id, box, c, r}]; allowed(part, id) the spec's depth or null.
static func foot_checks(sk: Sk, s: Sk.State, f: int, spheres: Array, limits: Dictionary, allowed: Callable, push: Callable, packed := PackedVector3Array()) -> void:
	var far := 0.45 * maxf(1.0, sk.rig_scale("foot")); var core := _core(sk) if spheres.size() else null
	if core:
		var rows: PackedFloat64Array = core.feet_in(s.P, s.R, packed if packed.size() else Ground.pack(spheres), far)
		for at in range(0, rows.size(), 4): _judge("foot_l" if rows[at] == 0 else "foot_r", spheres[int(rows[at + 1])].id, f, rows[at + 2], rows[at + 3], limits, allowed, push)
		return
	for side: String in ["Left", "Right"]:
		var part := "foot_l" if side == "Left" else "foot_r"; var probes := PackedVector3Array(); var ankle := s.P[sk.index[side + "Foot"]]
		for b: Dictionary in spheres:
			# no skin of a foot is this far from its ankle
			if (ankle - b.c).length() > b.r + far: continue
			if probes.is_empty(): probes = foot_probes(sk, s, side)
			var near := false
			for p in probes: if not (p - b.c).length() > b.r: near = true; break
			if not near: continue
			var d := foot_depths(probes, b.box); _judge(part, b.id, f, d.top, d.side, limits, allowed, push)
static func _judge(part: String, id: String, f: int, top: float, side: float, limits: Dictionary, allowed: Callable, push: Callable) -> void:
	var own: Variant = allowed.call(part, id); var side_most: float = own if own != null else limits.allow; var top_most: float = own if own != null else limits.groundAllow
	if side > side_most: push.call("COLLIDE", "%s x %s" % [part, id], f, side, side_most)
	elif top > top_most: push.call("COLLIDE", "%s x %s" % [part, id], f, top, top_most)
