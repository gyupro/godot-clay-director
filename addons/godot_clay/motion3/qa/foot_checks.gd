extends RefCounted
## COLLIDE for the feet: points on the skin of the foot and toe bones against the scene bodies, as "foot_<k> x <id>"; on a top they are
## on the ground there. Ported from CozyClay 3.3.10 src/motion3/qa/foot-checks.js (AGPL-3.0-or-later).

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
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
		for i in g.nx: for j in g.ny: for k in g.nz:
			if absf(roundf(g.data[(i * g.ny + j) * g.nz + k] * 1000.0) / 1000.0) > step / 2.0: continue
			var x: float = g.lo64[0] + i * step; var y: float = g.lo64[1] + j * step; var z: float = g.lo64[2] + k * step; var cell := Vector3i(floori(x / SPACING), floori(y / SPACING), floori(z / SPACING))
			if not seen.has(cell): seen[cell] = true; pts.append(Vector3(x, y, z))
		out.append([g.b, pts])
	sk.cache[key] = out
	return out

## World points on the foot's skin at state s; the sole points of a rig without a fitted body.
static func foot_probes(sk: Sk, s: Sk.State, side: String) -> PackedVector3Array:
	var skin := _foot_skin(sk, side); var out := PackedVector3Array()
	if skin.is_empty(): var sp := G.sole_points(sk, s, side); return PackedVector3Array([sp.heel, (sp.heel + sp.ball) * 0.5, sp.ball, (sp.ball + sp.tip) * 0.5, sp.tip])
	for e: Array in skin: out.append_array(Transform3D(s.R[e[0]], s.P[e[0]]) * (e[1] as PackedVector3Array))
	return out

## How deep the probes go into a box through its top and through its sides: {top, side} (-INF: not in), {top_at, side_at} the deepest probes.
static func foot_depths(probes: PackedVector3Array, box: Dictionary) -> Dictionary:
	var out := {"top": -INF, "side": -INF, "top_at": null, "side_at": null}
	for p in probes:
		var d := -G.sd_box(p, box)
		if d <= 0: continue
		var way := "top" if G.box_normal(p, box).y > TOP else "side"
		if d > out[way]: out[way] = d; out[way + "_at"] = p
	return out

## spheres: ground.gd's [{id, box, c, r}]; allowed(part, id) the spec's depth or null.
static func foot_checks(sk: Sk, s: Sk.State, f: int, spheres: Array, limits: Dictionary, allowed: Callable, push: Callable) -> void:
	for side: String in ["Left", "Right"]:
		var part := "foot_l" if side == "Left" else "foot_r"; var probes := PackedVector3Array(); var ankle := s.P[sk.index[side + "Foot"]]
		for b: Dictionary in spheres:
			# no skin of a foot is this far from its ankle
			if (ankle - b.c).length() > b.r + 0.45 * maxf(1.0, sk.rig_scale("foot")): continue
			if probes.is_empty(): probes = foot_probes(sk, s, side)
			var near := false
			for p in probes: if not (p - b.c).length() > b.r: near = true; break
			if not near: continue
			var d := foot_depths(probes, b.box); var own: Variant = allowed.call(part, b.id); var side_most: float = own if own != null else limits.allow; var top_most: float = own if own != null else limits.groundAllow
			if d.side > side_most: push.call("COLLIDE", "%s x %s" % [part, b.id], f, d.side, side_most)
			elif d.top > top_most: push.call("COLLIDE", "%s x %s" % [part, b.id], f, d.top, top_most)
