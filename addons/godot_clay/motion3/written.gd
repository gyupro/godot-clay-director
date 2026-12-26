extends RefCounted
## What a written person (act.gd) becomes: the compiled motion with knees that take their time, breath and weight while the person stands (a walk has its own life), and arms that keep clear of the trunk.   AGPL-3.0-or-later (not in CozyClay)
##   var m := Written.body(sk, a, frames, hash(id))      {error, hips, quats, P, scale} as in filmed.gd      opts: {"scene": Scene, "life": 1.0, "tall": true (hips as high as the legs allow), "hang": true (free arms hang beside the body), "stride": true (walks made by their list of footfalls)}
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Act := preload("res://addons/godot_clay/motion3/act.gd")
const Filmed := preload("res://addons/godot_clay/motion3/filmed.gd")
const Life := preload("res://addons/godot_clay/motion3/life.gd")
const Room := preload("res://addons/godot_clay/motion3/room.gd")
const Knees := preload("res://addons/godot_clay/motion3/knees.gd")
const Stride := preload("res://addons/godot_clay/motion3/stride.gd")
const Hang := preload("res://addons/godot_clay/motion3/hang.gd")
const Footfalls := preload("res://addons/godot_clay/motion3/footfalls.gd")
const AROUND := 32           # frames
const IN := 30.0             # frames over which somebody who stops comes to rest
const OUT := 14.0            # ... and gathers to set off again
const ASIDE := 20.0          # deg a knee points away from its foot at most

static func body(sk: Sk, a: Act, n: int, seed_: int, opts := {}) -> Dictionary:
	a.known(seed_); a.spec.frames = n; var m := Compile.compile_motion(a.spec, sk, opts.get("scene", Scene.from_json({"objects": {}})), {"fixes": false})
	if m.error != "": return {"error": m.error}
	var out := Filmed.unrolled(sk, m); var walks: Array = a.walks.duplicate(); walks.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0]); var parts := walks.map(func(w: Array) -> Array: return [int(w[0]) - 4, int(w[1]) + 8])
	if opts.get("tall", true): Knees.tall(sk, out, n, a.s, a.led)
	if opts.get("stride", true):          # a walk made by its footfalls has its own knees; the ways to and from it are looked at
		parts = []
		for w: Array in Stride.run(sk, out, n, walks, a.led, a.fixed): parts.append([maxi(0, w[0] - AROUND), w[0] - 1]); parts.append([w[1] + 2, w[1] + AROUND])
	if parts.size(): Knees.run(sk, out, n, a.s, parts)
	if opts.get("hang", true): Hang.run(sk, out, n, seed_, a.led)
	if opts.get("stride", true): Stride.aside(sk, out, n, walks, a.led)
	var from := 0
	for k in walks.size() + 1:          # the stretches between the walks
		var to: int = n if k == walks.size() else mini(n, int(walks[k][0])); if to - from >= 8: _stand(sk, a, out, from, to, n, a.s, seed_ + k, opts.get("life", 1.0))
		if k < walks.size(): from = maxi(from, int(walks[k][1]))
	over_feet(sk, out, n); Stride.calm(sk, out, n); Room.run(sk, out, n, a.s); out.error = ""; out.scale = a.s; return out

## A knee points about where its foot points: where the body turns over a foot that stands, or a foot turns in the air under it, the leg goes round between hip and ankle until the two are ASIDE deg apart at most.
static func over_feet(sk: Sk, out: Dictionary, n: int) -> float:
	var J: Dictionary = sk.index; var nj := sk.names.size(); var S: Array[Sk.State] = []; var most := 0.0
	for i in n:
		var l: Array[Quaternion] = []
		for j in nj: var o := (i * nj + j) * 4; l.append(Quaternion(out.quats[o], out.quats[o + 1], out.quats[o + 2], out.quats[o + 3]).normalized())
		var st := sk.fk(l, out.hips[i]); S.append(st)
		for side: String in ["Left", "Right"]:
			var a: int = J[side + "UpLeg"]; var c: int = J[side + "Foot"]; var axis := (st.P[c] - st.P[a]).normalized(); var knee := st.P[J[side + "Leg"]] - st.P[a]; var front := st.R[a] * sk.rest_world_rot[a].transposed().z; var foot := (st.R[c] * sk.rest_world_rot[c].transposed()).x.cross(Vector3.UP)          # (not the way the toes lie: at the last touch they lie under the ankle)
			knee -= axis * knee.dot(axis); front -= axis * front.dot(axis); foot -= axis * foot.dot(axis); knee = front.normalized().lerp(knee.normalized(), smoothstep(0.01, 0.03, knee.length()))
			if axis.y > -0.6 or foot.length() < 0.2 or knee.length() < 0.1: continue
			var off := rad_to_deg(knee.signed_angle_to(foot, axis)); var far := absf(off); var free := ASIDE * 0.7; var by := (far - free - (ASIDE - free) * (1.0 - exp(-(far - free) / (ASIDE - free)))) * smoothstep(-0.6, -0.8, axis.y) if far > free else 0.0
			if by < 0.05: continue
			var R := st.R[c]; most = maxf(most, by); sk.rotate_subtree(st, a, st.P[a], Basis(axis, deg_to_rad(by * signf(off)))); sk.rotate_subtree(st, c, st.P[c], R * st.R[c].transposed())
	if most > 0.0: Knees.write(sk, out, S)
	return most

static func _stand(sk: Sk, a: Act, out: Dictionary, from: int, to: int, n: int, scale: float, seed_: int, amount: float) -> void:
	var nj := sk.names.size(); var long := to - from; var part := {"hips": (out.hips as PackedVector3Array).slice(from, to), "quats": (out.quats as PackedFloat32Array).slice(from * nj * 4, to * nj * 4), "P": (out.P as PackedVector3Array).slice(from * nj, to * nj)}
	var life := Life.new(sk, scale, seed_); life.amount = amount; var seen := Life.read({}, 0, long, scale)
	for i in long: for k: String in ["l", "r"]: seen[k][i] = a.led(from + i, k)          # a hand that reaches or holds stays where it is put
	life.run(part, long, seen, {}); var S: Array[Sk.State] = []; var J: Dictionary = sk.index; var q: PackedFloat32Array = out.quats; var hips: PackedVector3Array = out.hips; var P: PackedVector3Array = out.P
	var on := []; var high := PackedFloat64Array()
	for i in long:
		var f := from + i; var u := (1.0 if from == 0 else smoothstep(0.0, IN, i)) * (1.0 if to == n else smoothstep(0.0, OUT, long - 1 - i)); var l: Array[Quaternion] = []; var feet := [P[f * nj + J.LeftFoot], P[f * nj + J.RightFoot]]
		var was: Array[Quaternion] = []
		for j in nj:
			var o := (f * nj + j) * 4; var p := (i * nj + j) * 4; var x := Quaternion(q[o], q[o + 1], q[o + 2], q[o + 3]).normalized(); was.append(x); l.append(x.slerp(Quaternion(part.quats[p], part.quats[p + 1], part.quats[p + 2], part.quats[p + 3]).normalized(), u))
		var st := sk.fk(l, hips[f].lerp(part.hips[i], u)); var old := sk.fk(was, hips[f])
		S.append(st); on.append([feet[0], old.R[J.LeftFoot], feet[1], old.R[J.RightFoot]]); high.append(maxf(_over(sk, st, old, "Left", feet[0]), _over(sk, st, old, "Right", feet[1])))
	var low := PackedFloat64Array()
	for i in long: low.append(Array(high.slice(maxi(0, i - 4), i + 5)).max())
	low = Footfalls.soft(low, 2.0)
	for i in long:          # the weight goes from leg to leg, and the leg that carries it is never pulled straight
		var st := S[i]; var f: Array = on[i]; var by := Vector3(0.0, -low[i], 0.0)
		for j in st.P.size(): st.P[j] += by
		Life.reach(sk, st, J.LeftUpLeg, J.LeftLeg, J.LeftFoot, f[0], f[1]); Life.reach(sk, st, J.RightUpLeg, J.RightLeg, J.RightFoot, f[2], f[3])
	for i in long:
		var f := from + i; var l := sk.to_local(S[i]); hips[f] = l.hips
		for j in nj: var o := (f * nj + j) * 4; var x: Quaternion = l.quats[j]; q[o] = x.x; q[o + 1] = x.y; q[o + 2] = x.z; q[o + 3] = x.w; P[f * nj + j] = S[i].P[j]
	out.hips = hips; out.quats = q; out.P = P

## How much too high a hip is for a knee of 6 degrees; a leg that was straighter before keeps that.
static func _over(sk: Sk, st: Sk.State, old: Sk.State, side: String, foot: Vector3) -> float:
	var J: Dictionary = sk.index; var a: int = J[side + "UpLeg"]; var h := st.P[a]; var l1 := h.distance_to(st.P[J[side + "Leg"]]); var l2 := st.P[J[side + "Leg"]].distance_to(st.P[J[side + "Foot"]]); var far := maxf(sqrt(l1 * l1 + l2 * l2 + 2.0 * l1 * l2 * cos(deg_to_rad(6.0))), old.P[a].distance_to(foot))
	return maxf(0.0, h.y - foot.y - sqrt(maxf(0.0, far * far - (h.x - foot.x) ** 2 - (h.z - foot.z) ** 2)))
