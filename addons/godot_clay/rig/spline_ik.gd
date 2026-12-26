extends RefCounted
## Bones laid along a path (a tail, a spine, a tentacle): the constraint "spline_ik" of rig/constraints.gd. License: AGPL-3.0-or-later (godot_clay).
##
##   Constraints.solve(armature, pose, [{"bone": "tail.4", "type": "spline_ik", "chain": 4, "path": points}])
##
##   path       points in the world, the bones run along it by its length
##   fit        "curve": the bones grow or shrink until they fill it; "length": they keep their length
##   even       every bone gets the same share of the path
##   thickness  x and z of a bone: "none" 1, "own" as the pose has them, "volume" thinner as it grows, "inverse" as much thinner as longer
##   offset     the path is moved to where the chain begins

const Frames := preload("res://addons/godot_clay/rig/frames.gd")
const Posed := preload("res://addons/godot_clay/rig/pose.gd")
const USUAL := {"chain": 0, "path": null, "fit": "curve", "even": false, "thickness": "none", "offset": false}

static func apply(s: Variant, o: Dictionary) -> void:
	var ids: PackedInt32Array = o._chain.duplicate(); ids.reverse(); var n := ids.size(); var home: Transform3D = s.armature.object.affine_inverse(); var path: PackedVector3Array = home * o.path; var first: Transform3D = s.all[ids[0]]; var own := PackedFloat64Array(); var sum := 0.0
	if path.size() < 2: return
	if o.offset: path = Transform3D(Basis(), first.origin - path[0]) * path
	for i in ids: own.append(s.armature.length(s.armature.bones[i].name)); sum += own[-1]
	var from := path[0]; var at := first.origin.lerp(from, o.influence); var share := 0.0; var was: Array[Transform3D] = []; for i in ids: was.append(s.all[i])
	for k in n:
		var i := ids[k]; var end: Vector3; var up := Basis(Posed.turn_of(s.parent(i).basis)); var q := Posed.turn_of(first.basis) if k == 0 else (up * Basis(Posed.turn_of(s.pose.rest[i].basis)) * Basis(Posed.turn_of(s.pose.own(i).basis))).get_rotation_quaternion()
		if o.fit == "length": end = _further(path, from, own[k])
		else: share += 1.0 / n if o.even else own[k] / sum; end = Frames.along(path, minf(share, 1.0))[0]
		var way := end - from; var l := way.length(); var z := Posed.size_of(was[k].basis).abs(); var before := z; from = end       # partly: each bone turns and grows part of the way, and the next one begins where it ends
		if l > 1e-9: q = Quaternion.IDENTITY.slerp(Frames.between(q * Vector3.UP, way / l, q * Vector3.RIGHT), o.influence) * q
		var y := l / own[k]; var thin := 1.0
		match o.thickness:
			"none": z.x = 1.0; z.z = 1.0
			"volume": thin = 1.0 / sqrt(y)
			"inverse": thin = 1.0 / y
		s.all[i] = Frames.whole(at, q, before.lerp(Vector3(z.x * thin, y, z.z * thin), o.influence)); at = s.all[i] * Vector3(0, own[k], 0)

## The first point of the path past `from` that is `l` away from it; where the path is too short it goes straight on.
static func _further(path: PackedVector3Array, from: Vector3, l: float) -> Vector3:
	var begun := false
	for i in path.size() - 1:
		var a := path[i]; var b := path[i + 1]; var d := b - a; var u := 0.0
		if not begun:
			u = (from - a).dot(d) / maxf(d.length_squared(), 1e-18)
			if u > 1.0 + 1e-6 or (a + d * clampf(u, 0.0, 1.0)).distance_to(from) > 1e-5: continue
			begun = true
		if b.distance_to(from) < l: continue
		var e := a - from; var qa := d.length_squared(); var qb := 2.0 * e.dot(d); var qc := e.length_squared() - l * l; return a + d * clampf((-qb + sqrt(maxf(0.0, qb * qb - 4.0 * qa * qc))) / (2.0 * qa), 0.0, 1.0)
	return from + (path[-1] - path[-2]).normalized() * l
