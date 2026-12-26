extends RefCounted
## A take compiled on an adapted rig (adapt.gd) played on the character's own skeleton (its raw). Each source bone the report maps turns as its canonical
## bone does, through the bind offset: source world rotation = T(axes) x canonical world rotation x offset. Every other source bone keeps its bind local
## rotation, so it rides its parent. The source's hips take the place of the canonical Hips, back in the source's axes and units.
## Ported from CozyClay 3.3.10 src/motion3/rigs/retarget.js (AGPL-3.0-or-later).

const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Pose := preload("res://addons/godot_clay/motion3/rigs/adapt_pose.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")

## What pose_of reads: raw is the skeleton adapt_rig read, report its report, sk the adapted rig's skeleton. {error} when a mapped bone is not in raw.
static func plan(raw: Dictionary, report: Dictionary, sk: Sk) -> Dictionary:
	var src := Pose.source_pose(raw)
	if src.has("error"): return src
	var n: int = raw.bones.size(); var parent := PackedInt32Array(); var rest := []; var mapped := {}; var B := PackedFloat64Array()
	for b: Dictionary in raw.bones: parent.append(int(b.parent)); rest.append(V.mat(Pose.unit4(b.get("localQuat", [0.0, 0.0, 0.0, 1.0]))))
	for row: Array in report.axes: for v: float in row: B.append(v)
	for canonical: String in report.retarget:
		var r: Dictionary = report.retarget[canonical]; var i: int = src.names.find(r.source)
		if i < 0 or not sk.index.has(canonical): return {"error": "retargetPlan: no source bone \"%s\" or canonical bone \"%s\"" % [r.source, canonical]}
		mapped[i] = {"b": sk.index[canonical], "offset": V.mat(Pose.unit4(r.offset))}
	var depth := PackedInt32Array(); var order := []
	for i in n:
		var d := 0; var p := parent[i]
		while p >= 0: d += 1; p = parent[p]
		depth.append(d); order.append(i)
	order.sort_custom(func(a: int, c: int) -> bool: return depth[a] < depth[c] or (depth[a] == depth[c] and a < c))
	var hips: int = src.names.find(report.retarget.Hips.source); var hb: int = sk.index.Hips
	return {"n": n, "parent": parent, "order": order, "rest": rest, "mapped": mapped, "B": B, "k": 1.0 if raw.units == "m" else 0.01, "hips": hips, "hb": hb, "shift": V.sub(sk.rest64[hb], V.apply(B, src.P[hips])), "bind_p": src.P, "bind_r": src.R}

## {quats: [x, y, z, w] or null per raw bone (null: keep its bind local rotation), hips: {bone, position: local position in raw units}} of a pose of the
## adapted rig in metres.
static func pose_of(p: Dictionary, s: Sk.State) -> Dictionary:
	var W := []; W.resize(p.n); var quats := []; quats.resize(p.n); var Bt := V.flip(p.B); var parent: PackedInt32Array = p.parent
	for i: int in p.order:
		var m: Variant = p.mapped.get(i); var up := parent[i]
		W[i] = V.mul(Bt, V.mul(V.rows(s.R[m.b]), m.offset)) if m != null else p.rest[i] if up < 0 else V.mul(W[up], p.rest[i])
		if m != null: quats[i] = V.quat_of(W[i] if up < 0 else V.mul(V.flip(W[up]), W[i]))
	var world := V.apply(Bt, V.sub(V.of(s.P[p.hb]), p.shift)); var top := parent[p.hips]
	return {"quats": quats, "hips": {"bone": p.hips, "position": V.scale(world if top < 0 else V.apply(V.flip(p.bind_r[top]), V.sub(world, p.bind_p[top])), 1.0 / p.k)}}
