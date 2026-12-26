extends SceneTree
## motion3/life.gd on bodies made here (no footage, no reference): what must stay stays, what stood still lives, the same input gives the same movement.   License: AGPL-3.0-or-later.
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Life := preload("res://addons/godot_clay/motion3/life.gd")
const N := 96
var fails := 0; var sk: Sk; var J: Dictionary; var worst := 0

func _initialize() -> void:
	sk = Sk.new(JSON.parse_string(FileAccess.get_file_as_string("res://addons/godot_clay/motion3/rigs/x-bot-tpose.json"))); J = sk.index
	var tall := sk.rest_world_pos[J.Head].y - sk.rest_world_pos[J.LeftFoot].y; var s := 1.45 / tall          # metres a rig unit
	var before := body(s, false, 14.0); var a := lively(before, s, 7, {}, 0.0); var b := lively(before, s, 7, {}, 0.0); var c := lively(before, s, 8, {}, 0.0)
	ok("the same input, the same movement", a.quats == b.quats and a.P == b.P)
	ok("another seed, another movement", a.quats != c.quats)
	for foot: String in ["LeftFoot", "RightFoot"]: under("%s stays (mm)" % foot, away(before, a, J[foot]) * s * 1000.0, 0.2)
	under("the head stays (mm)", away(before, a, J.Head) * s * 1000.0, 15.0)
	for j: String in ["Spine", "Spine2", "LeftShoulder", "RightShoulder", "LeftArm", "RightArm", "LeftForeArm", "RightForeArm"]: over("%s lives (degrees)" % j, span(a, J[j]), 0.10)
	for j: String in ["Spine", "Spine2", "LeftShoulder", "RightShoulder", "LeftArm", "RightArm", "LeftForeArm", "RightForeArm"]: under("%s never jerks (degrees a frame)" % j, jerk(a, J[j]), 2.0)
	var filmed := lively(before, s, 7, {"seat": false, "walk": false}, 0.0)          # who was written breathes so that it is seen, who was filmed as before
	over("the breath of a written person lifts the shoulders (mm)", lift(a) * s * 1000.0, 5.0); under("... not like a runner's (mm)", lift(a) * s * 1000.0, 14.0); under("... and of a filmed one a little (mm)", lift(filmed) * s * 1000.0, 5.0)
	under("the arms do not spread with it (mm)", spread(a) * s * 1000.0, 22.0)
	var rng := Life.new(sk, s, 7)._breaths(24 * 60); var tops := []
	for i in range(1, rng.size() - 1): if rng[i] > 0.4 and rng[i] > rng[i - 1] and rng[i] >= rng[i + 1]: tops.append([i / 24.0, rng[i]])
	var gaps := range(1, tops.size()).map(func(i: int) -> float: return tops[i][0] - tops[i - 1][0]); var deep := tops.map(func(q: Array) -> float: return q[1])
	ok("no two breaths alike: %d in a minute, %.1f to %.1f s apart, %.2f to %.2f deep" % [tops.size(), gaps.min(), gaps.max(), deep.min(), deep.max()], tops.size() >= 11 and tops.size() <= 20 and gaps.max() - gaps.min() > 0.6 and deep.max() - deep.min() > 0.2)
	var seen := lively(before, s, 7, {}, 1.0)
	for hand: String in ["LeftHand", "RightHand"]: under("a seen %s stays (mm)" % hand, away(before, seen, J[hand]) * s * 1000.0, 1.0)
	var stiff := body(s, false, 0.0); var pulled := lively(stiff, s, 7, {}, 1.0)          # an arm as straight as a stick cannot hold its hand while the breath lifts the shoulder: it follows by that much
	for hand: String in ["LeftHand", "RightHand"]: under("the %s of a straight arm follows the breath (mm)" % hand, away(stiff, pulled, J[hand]) * s * 1000.0, 2.5)
	var sits := lively(before, s, 7, {"seat": true}, 0.0)
	for hand: String in ["LeftHand", "RightHand"]: under("the %s of somebody who sits stays (mm)" % hand, away(before, sits, J[hand]) * s * 1000.0, 1.0)
	var way := body(s, true, 14.0); var walk := lively(way, s, 7, {"walk": true}, 0.0)
	for foot: String in ["LeftFoot", "RightFoot"]: under("walking, %s stays (mm)" % foot, away(way, walk, J[foot]) * s * 1000.0, 0.2)
	var untold := lively(way, s, 7, {}, 0.0); var tipped := 0.0          # nobody said that this one walks: the hips still do not stay behind
	for i in N: tipped = maxf(tipped, rad_to_deg(turn_of(way, i, J.Hips).angle_to(turn_of(untold, i, J.Hips))))
	under("on the way without being told, the hips tip (degrees)", tipped, 14.0)
	for q: Array in [["LeftHand", "RightFoot", "LeftFoot"], ["RightHand", "LeftFoot", "RightFoot"]]:
		var x := []; var y := []
		for i in range(8, N - 4): x.append(walk.P[i * sk.names.size() + J[q[0]]].z - walk.P[i * sk.names.size() + J.Spine2].z); y.append(walk.P[(i - 2) * sk.names.size() + J[q[1]]].z - walk.P[(i - 2) * sk.names.size() + J[q[2]]].z)
		over("walking, the %s goes with the %s" % [q[0], q[1]], alike(x, y), 0.8)
	print("[m3 life] DONE fails=%d" % fails); quit(1 if fails else 0)

func ok(what: String, good: bool) -> void:
	if not good: fails += 1
	print("[m3 life] %s %s" % ["ok  " if good else "FAIL", what])
func under(what: String, v: float, most: float) -> void: ok("%s: %.3f, at most %.3f%s" % [what, v, most, "" if v <= most else " (f%d)" % worst], v <= most)
func over(what: String, v: float, least: float) -> void: ok("%s: %.3f, at least %.3f" % [what, v, least], v >= least)

## A body as a fit leaves it: arms hang as part of the chest, hips and neck sway as one; or it walks along z with feet that go ahead by turns.
func body(s: float, walks: bool, bent: float) -> Dictionary:
	var out := {"quats": PackedFloat32Array(), "hips": PackedVector3Array(), "P": PackedVector3Array()}; var life := Life.new(sk, s, 1)
	for i in N:
		var st := sk.rest_state(); var step := sin(i * TAU / 24.0)
		for q: Array in [["LeftArm", "LeftForeArm"], ["RightArm", "RightForeArm"]]: var d := (st.P[J[q[1]]] - st.P[J[q[0]]]).normalized(); sk.rotate_subtree(st, J[q[0]], st.P[J[q[0]]], Basis(Quaternion(d, (Vector3.DOWN + d * 0.2).normalized()))); sk.rotate_subtree(st, J[q[1]], st.P[J[q[1]]], Basis(Vector3.RIGHT, deg_to_rad(-bent)))
		var foot := [st.P[J.LeftFoot], st.P[J.RightFoot]]; var turn := [st.R[J.LeftFoot], st.R[J.RightFoot]]; var by := Vector3(0.015 * sin(i * TAU / 60.0), -0.02, 0.0) / s
		if walks: by = Vector3(0.0, -0.05, 0.05 * i) / s; foot[0] += Vector3(0, 0, 0.05 * i + 0.22 * step) / s; foot[1] += Vector3(0, 0, 0.05 * i - 0.22 * step) / s
		for j in st.P.size(): st.P[j] += by
		life._reach(st, J.LeftUpLeg, J.LeftLeg, J.LeftFoot, foot[0], turn[0]); life._reach(st, J.RightUpLeg, J.RightLeg, J.RightFoot, foot[1], turn[1])
		var l := sk.to_local(st); out.hips.append(l.hips); out.P.append_array(sk.fk(l.quats, l.hips).P)
		for q: Quaternion in l.quats: out.quats.append_array([q.x, q.y, q.z, q.w])
	return out

func lively(before: Dictionary, s: float, seed_: int, opts: Dictionary, hands: float) -> Dictionary:
	var out := before.duplicate(true); var seen := {"hips": [], "l": [], "r": [], "l_shoulder": [], "r_shoulder": [], "mouth": []}
	for i in N: seen.hips.append(0.0); seen.l.append(hands); seen.r.append(hands); seen.l_shoulder.append(null); seen.r_shoulder.append(null); seen.mouth.append(0.0)
	Life.new(sk, s, seed_).run(out, N, seen, opts); return out

## How much the shoulders rise and fall over the chest, and the hands go out and in against each other.
func lift(o: Dictionary) -> float: return _range(o, func(i: int) -> float: var k := i * sk.names.size(); return (o.P[k + J.LeftArm].y + o.P[k + J.RightArm].y) * 0.5 - o.P[k + J.Spine2].y)
func spread(o: Dictionary) -> float: return _range(o, func(i: int) -> float: var k := i * sk.names.size(); return o.P[k + J.LeftHand].x - o.P[k + J.RightHand].x)
func _range(_o: Dictionary, of: Callable) -> float: var v := range(N).map(of); return v.max() - v.min()
func turn_of(o: Dictionary, i: int, j: int) -> Quaternion: var k := (i * sk.names.size() + j) * 4; return Quaternion(o.quats[k], o.quats[k + 1], o.quats[k + 2], o.quats[k + 3]).normalized()
func away(a: Dictionary, b: Dictionary, j: int) -> float:
	var most := 0.0; worst = 0
	for i in N:
		var d := (a.P[i * sk.names.size() + j] as Vector3).distance_to(b.P[i * sk.names.size() + j])
		if d > most: most = d; worst = i
	return most
func span(o: Dictionary, j: int) -> float:
	var most := 0.0; for i in N: most = maxf(most, rad_to_deg(turn_of(o, 0, j).angle_to(turn_of(o, i, j))))
	return most
func jerk(o: Dictionary, j: int) -> float:
	var most := 0.0; for i in range(1, N): most = maxf(most, rad_to_deg(turn_of(o, i - 1, j).angle_to(turn_of(o, i, j))))
	return most
func alike(x: Array, y: Array) -> float:
	var mx := 0.0; var my := 0.0; var xy := 0.0; var xx := 0.0; var yy := 0.0
	for i in x.size(): mx += x[i] / x.size(); my += y[i] / x.size()
	for i in x.size(): xy += (x[i] - mx) * (y[i] - my); xx += (x[i] - mx) ** 2; yy += (y[i] - my) ** 2
	return xy / sqrt(maxf(xx * yy, 1e-12))
