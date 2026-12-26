extends RefCounted
## How arms hang that have nothing to do. The compiler's resting arm stands off the body by eighteen degrees with the thumb straight ahead, like somebody who carries two buckets. An arm of its own weight hangs beside the trunk, the
## upper arm out by six to nine degrees, the forearm nearly upright, the hand turned in a little so that its back shows from the front and the half closed fingers lie behind the seam of the trousers and not in the thigh.
## Nothing is done to an arm that is led, lifted or already nearer. Afterwards room.gd sees to it that no arm comes too near.   AGPL-3.0-or-later (not in CozyClay)
##   Hang.run(sk, out, n, seed, led)       out = {hips, quats, P} as in filmed.gd; led(frame, "l" or "r"): how far the arm has something to do, 0 to 1; returns the most an upper arm came in, degrees
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Knees := preload("res://addons/godot_clay/motion3/knees.gd")
const OUT := [6.0, 9.0]          # degrees the upper arm stands off, by the person
const FORE := 3.0                # ... and the forearm
const TURN := [18.0, 30.0]       # degrees the hand is turned in
const FREE := [0.55, 0.85]       # how far down an arm points that hangs (cosine): below the first it is lifted and left alone

static func run(sk: Sk, out: Dictionary, n: int, seed_: int, led: Callable) -> float:
	var J: Dictionary = sk.index; var nj := sk.names.size(); var S: Array[Sk.State] = []; var most := 0.0; var r := RandomNumberGenerator.new(); r.seed = seed_ + 77; var off := r.randf_range(OUT[0], OUT[1]); var turn := r.randf_range(TURN[0], TURN[1])
	var own := {"l": [off + r.randf_range(-1.0, 1.0), turn + r.randf_range(-3.0, 3.0)], "r": [off + r.randf_range(-1.0, 1.0), turn + r.randf_range(-3.0, 3.0)]}
	for i in n:
		var l: Array[Quaternion] = []
		for j in nj: var o := (i * nj + j) * 4; l.append(Quaternion(out.quats[o], out.quats[o + 1], out.quats[o + 2], out.quats[o + 3]).normalized())
		S.append(sk.fk(l, out.hips[i]))
	for k: String in ["l", "r"]:
		var side := "Left" if k == "l" else "Right"; var sg := 1.0 if k == "l" else -1.0; var up: int = J[side + "Arm"]; var fore: int = J[side + "ForeArm"]; var hand: int = J[side + "Hand"]
		for i in n:
			var w: float = 1.0 - clampf(led.call(i, k), 0.0, 1.0)
			if w < 0.001: continue
			var st := S[i]; var c := st.R[J.Spine2] * sk.rest_world_rot[J.Spine2].transposed(); var lat := Vector3(c.x.x, 0.0, c.x.z).normalized() * sg; var ahead := lat.cross(Vector3.UP) * sg
			var d := (st.P[fore] - st.P[up]).normalized(); w *= smoothstep(FREE[0], FREE[1], -d.y)
			if w < 0.001: continue
			var by := maxf(0.0, rad_to_deg(atan2(d.dot(lat), -d.y)) - float(own[k][0])) * w; sk.rotate_subtree(st, up, st.P[up], Basis(ahead, deg_to_rad(-by * sg))); most = maxf(most, by)
			var e := (st.P[hand] - st.P[fore]).normalized(); var low := w * smoothstep(FREE[0], FREE[1], -e.y); sk.rotate_subtree(st, fore, st.P[fore], Basis(ahead, deg_to_rad((FORE - rad_to_deg(atan2(e.dot(lat), -e.y))) * low * sg)))
			e = (st.P[hand] - st.P[fore]).normalized(); var half := deg_to_rad(float(own[k][1]) * 0.5 * low * sg); sk.rotate_subtree(st, fore, st.P[fore], Basis(e, half)); sk.rotate_subtree(st, hand, st.P[hand], Basis(e, half))
	if n > 0: Knees.write(sk, out, S)
	return most
