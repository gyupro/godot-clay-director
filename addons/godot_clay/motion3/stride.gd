extends RefCounted
## The walk of a written person, made by the list of footfalls that act.gd wrote its keys from (footfalls.gd, footway.gd): hips, pelvis and feet are where the list says, the legs reach there with the knees it asks for, the chest turns
## against the hips and leans a little as the person sets off, the head stays as it was compiled, the arms swing against the legs from the first step on, and a hand that holds something stays where it is. Nothing is read back out of the
## compiled motion: a walk without a list, or one that cannot be made, is an error with its reason.   AGPL-3.0-or-later (not in CozyClay)
##   Stride.run(sk, out, n, walks, led, fixed)            out = {hips, quats, P} as in filmed.gd, changed in place; walks: [[first frame, the frame it stands again, list], ...] of act.gd; led(frame, "l" or "r"): how far a hand has something
##                                                        to do; fixed(frame, hand): how far at a place that does not go along with the body;
##                                                        returns the walks that were made: [first frame, frame in which all is quiet, walk]
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Life := preload("res://addons/godot_clay/motion3/life.gd")
const Knees := preload("res://addons/godot_clay/motion3/knees.gd")
const Limbs := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Footfalls := preload("res://addons/godot_clay/motion3/footfalls.gd")
const Footway := preload("res://addons/godot_clay/motion3/footway.gd")
const LATE := [0.04, 0.10]   # of a stride: upper arm and forearm come after the leg
const AGAINST := 0.55        # the chest turns so much of the hips' turn the other way at the usual pace; the slower somebody goes the less
const TILTS := 0.15          # ... and takes this much of their drop
const TRAILS := [1.0, 7.0]   # frames: arms hang back by how far the trunk turns in that time, and at most so many degrees
const SWAYS := [0.7, 6.0, 8.0]          # and hang back as well when the trunk is pushed aside: from so much of its own lag on, by so many times it, deg at most
const JERK := 2.5            # deg a frame, a frame: no head starts or stops turning more sharply
const IN := 4.0              # frames in which the walk takes the body over
const OUT := 8.0             # ... and gives it back

static func run(sk: Sk, out: Dictionary, n: int, walks: Array, led := Callable(), fixed := Callable()) -> Array:
	var made := []
	if walks.is_empty(): return made
	var S: Array[Sk.State] = []; var nj := sk.names.size()
	for i in n:
		var l: Array[Quaternion] = []
		for j in nj: var o := (i * nj + j) * 4; l.append(Quaternion(out.quats[o], out.quats[o + 1], out.quats[o + 2], out.quats[o + 3]).normalized())
		S.append(sk.fk(l, out.hips[i]))
	for w: Array in walks:
		if w.size() < 3 or not w[2] is Dictionary or not w[2].has("steps"): push_error("a walk from frame %s without its list of footfalls is left as it was compiled" % w[0]); continue
		if int(w[0]) >= n: continue
		var pl: Dictionary = w[2]; var way: Dictionary = pl.way if pl.has("way") else Footway.of(sk, pl)
		var end := mini(n - 1, int(minf(way.end, w[2].get("cut", INF)))); _walk(sk, S, n, pl, way, int(w[0]), end, led, fixed); made.append([int(w[0]), end, w])
	if made.size(): Knees.write(sk, out, S)
	return made

static func _walk(sk: Sk, S: Array[Sk.State], n: int, pl: Dictionary, way: Dictionary, f0: int, end: int, led: Callable, fixed: Callable) -> void:
	var J: Dictionary = sk.index; var whole: bool = end >= int(way.end) and end < n - 1; var hands := []; var rest := func(j: String) -> Basis: return sk.rest_world_rot[J[j]]
	for f in range(f0, end + 1): hands.append([S[f].P[J.LeftHand], S[f].R[J.LeftHand], S[f].P[J.RightHand], S[f].R[J.RightHand], S[f].P[J.Hips]])
	for f in range(f0, end + 1):
		var i: int = f - int(way.from); var st := S[f]; var was := st.copy(); var back := (end + 1.0 - f) / OUT if whole or end < n - 1 else 1.0; var w := smoothstep(0.0, 1.0, minf((f - f0) / IN, back)); var slow := smoothstep(0.0, 1.0, minf((f - f0) / 8.0, back))
		# hips
		var by := Vector3(way.hips[i].x, 0.0, way.hips[i].y) - Vector3(st.P[J.Hips].x, 0.0, st.P[J.Hips].z); by.y = (way.y[i] - st.P[J.Hips].y) * slow
		for j in st.P.size(): st.P[j] += by
		var up: float = way.osc[i] * w; var tip: float = (way.roll[i] + way.rest[i]); var goal := Basis(Vector3.UP, deg_to_rad(way.yaw[i] + up)) * Basis(Vector3.BACK, deg_to_rad(tip)) * (rest.call("Hips") as Basis); var turn := Quaternion.IDENTITY.slerp((goal * st.R[J.Hips].transposed()).get_rotation_quaternion(), w)
		sk.rotate_subtree(st, J.Hips, st.P[J.Hips], Basis(turn))
		# the chest against them, the head as it was
		var ahead := Footfalls.fwd(way.yaw[i]); var on := Vector3(ahead.x, 0.0, ahead.y); var side := Vector3.UP.cross(on); var chest := Basis(Vector3.UP, deg_to_rad(-AGAINST * up * way.swing[i])) * Basis(on, deg_to_rad((TILTS * way.roll[i] + way.tilt[i]) * w)) * Basis(side, deg_to_rad(way.lean[i] * w)); var part := 0.0
		for b: String in ["Spine", "Spine1", "Spine2"]: part += 1.0 / 3.0; _to(sk, st, J[b], chest * was.R[J[b]], part)
		var leads := Basis(Vector3.UP, deg_to_rad(pl.lead[i] if pl.has("lead") and i < pl.lead.size() else 0.0)); _to(sk, st, J.Neck, leads * was.R[J.Neck], 0.5); _to(sk, st, J.Head, leads * was.R[J.Head], 1.0)
		var nose := (st.R[J.Head] * (rest.call("Head") as Basis).transposed()).z; var front := (st.R[J.Spine2] * (rest.call("Spine2") as Basis).transposed()).z; var off := rad_to_deg(wrapf(atan2(nose.x, nose.z) - atan2(front.x, front.z), -PI, PI)); var free := Footfalls.LOOKS - 14.0
		if absf(off) > free: var less := deg_to_rad((free + 14.0 * (1.0 - exp(-(absf(off) - free) / 14.0)) - absf(off)) * signf(off) * 0.5 * slow); sk.rotate_subtree(st, J.Neck, st.P[J.Neck], Basis(Vector3.UP, less)); sk.rotate_subtree(st, J.Head, st.P[J.Head], Basis(Vector3.UP, less))
		# the legs
		for k: String in ["l", "r"]:
			var s: String = "Left" if k == "l" else "Right"; var a: int = J[s + "UpLeg"]; var m: int = J[s + "Leg"]; var c: int = J[s + "Foot"]; var t: int = J[s + "ToeBase"]; var leg: Dictionary = way[k]; var fy: float = leg.fy[i]; var yaw := Basis(Vector3.UP, deg_to_rad(fy))
			var g := Footfalls.fwd(way.yaw[i] + up) + Footfalls.fwd(fy); var toward := Vector3(g.x, 0.0, g.y).normalized(); var axis := (was.P[c] - was.P[a]).normalized(); var had := was.P[m] - was.P[a]; had -= axis * had.dot(axis)          # a knee points between where the hips and where the foot points, at both ends as it did
			if had.length() > 0.003: toward = had.normalized().lerp(toward, slow)
			Limbs.two_bone(sk, st, a, m, c, (leg.at[i] as Vector3), toward.normalized(), Vector3.BACK); sk.rotate_subtree(st, c, st.P[c], yaw * Basis(Vector3.RIGHT, deg_to_rad(leg.pit[i])) * (rest.call(s + "Foot") as Basis) * st.R[c].transposed()); sk.rotate_subtree(st, t, st.P[t], yaw * Basis(Vector3.RIGHT, deg_to_rad(leg.toe[i])) * (rest.call(s + "ToeBase") as Basis) * st.R[t].transposed())
	_arms(sk, S, n, pl, f0, end, led)
	if not led.is_valid(): return
	for f in range(f0, end + 1):          # a hand that has something to do stays at it: at its place on the body, or in the world
		for q in 2:
			var k: String = ["l", "r"][q]; var w := clampf(led.call(f, k), 0.0, 1.0)
			if w < 0.001: continue
			var s: String = ["Left", "Right"][q]; var st := S[f]; var h: Array = hands[f - f0]; var goes := 1.0 - (clampf(fixed.call(f, k), 0.0, 1.0) if fixed.is_valid() else 0.0); var hand: int = J[s + "Hand"]; var to: Vector3 = h[q * 2] + (st.P[J.Hips] - h[4]) * goes
			Life.reach(sk, st, J[s + "Arm"], J[s + "ForeArm"], hand, st.P[hand].lerp(to, w), Basis(st.R[hand].get_rotation_quaternion().slerp((h[q * 2 + 1] as Basis).get_rotation_quaternion(), w)))

## Arms that hang stay behind as the body is pushed to the side, and go on as it stops there: the one on that side comes away from the trunk. For arms that hang already (hang.gd).
static func aside(sk: Sk, out: Dictionary, n: int, walks: Array, led := Callable()) -> void:
	var S: Array[Sk.State] = []; var J: Dictionary = sk.index; var nj := sk.names.size()
	for w: Array in walks:
		if w.size() < 3 or not w[2] is Dictionary or not w[2].has("way"): continue
		var way: Dictionary = w[2].way; var end := mini(n - 1, int(minf(way.end, w[2].get("cut", INF)))); var a0 := maxi(0, int(w[0]))
		for q in 2:
			var k: String = ["l", "r"][q]; var side: String = ["Left", "Right"][q]; var up: int = J[side + "Arm"]; var wide := []
			for f in range(a0, end + 1): wide.append(clampf((-way.tilt[clampi(f - 2 - int(way.from), 0, int(way.n) - 1)] * Footfalls.SIGN[k] - SWAYS[0]) * SWAYS[1], 0.0, SWAYS[2]) * minf(1.0, (end - f) / OUT))
			if wide.is_empty() or wide.max() < 0.3: continue
			if S.is_empty():
				for i in n:
					var l: Array[Quaternion] = []
					for j in nj: var o := (i * nj + j) * 4; l.append(Quaternion(out.quats[o], out.quats[o + 1], out.quats[o + 2], out.quats[o + 3]).normalized())
					S.append(sk.fk(l, out.hips[i]))
			wide = Life._soft(wide, 1.5)
			for f in range(a0, end + 1):
				var st := S[f]; var c := st.R[J.Spine2] * sk.rest_world_rot[J.Spine2].transposed(); var ahead := Vector3(c.z.x, 0.0, c.z.z).normalized(); var hangs := smoothstep(0.5, 0.85, -(st.P[J[side + "ForeArm"]] - st.P[up]).normalized().y)
				sk.rotate_subtree(st, up, st.P[up], Basis(ahead, deg_to_rad(wide[f - a0] * Footfalls.SIGN[k] * hangs * (1.0 - clampf(led.call(f, k) if led.is_valid() else 0.0, 0.0, 1.0)))))
	if S.size(): Knees.write(sk, out, S)

static func _to(sk: Sk, st: Sk.State, b: int, goal: Basis, part: float) -> void: sk.rotate_subtree(st, b, st.P[b], Basis(Quaternion.IDENTITY.slerp((goal * st.R[b].transposed()).orthonormalized().get_rotation_quaternion(), part)))

## A neck has its time: wherever the head of a finished take would begin or stop turning in one frame, whatever parts meet there, it turns over some frames.
static func calm(sk: Sk, out: Dictionary, n: int) -> float:
	var nj := sk.names.size(); var J: Dictionary = sk.index; var S: Array[Sk.State] = []; var H := PackedFloat64Array(); var rest: Basis = (sk.rest_world_rot[J.Head] as Basis).transposed(); var most := 0.0
	for i in n:
		var l: Array[Quaternion] = []
		for j in nj: var o := (i * nj + j) * 4; l.append(Quaternion(out.quats[o], out.quats[o + 1], out.quats[o + 2], out.quats[o + 3]).normalized())
		S.append(sk.fk(l, out.hips[i])); var nose := (S[i].R[J.Head] * rest).z; var y := rad_to_deg(atan2(nose.x, nose.z)); H.append(y if i == 0 else H[-1] + wrapf(y - H[-1], -180.0, 180.0))
	var G := H.duplicate()
	for round_ in 400:
		var over := 0.0
		for i in range(1, n - 1):
			var a := G[i + 1] - 2.0 * G[i] + G[i - 1]; if absf(a) <= JERK: continue
			var by := (absf(a) - JERK) * signf(a); G[i] += by / 3.0; G[i - 1] -= by / 6.0; G[i + 1] -= by / 6.0; over = maxf(over, absf(by))
		if over < 0.05: break
	for i in n:
		var by := G[i] - H[i]; if absf(by) < 0.02: continue
		most = maxf(most, absf(by)); var turn := Basis(Vector3.UP, deg_to_rad(by * 0.5)); sk.rotate_subtree(S[i], J.Neck, S[i].P[J.Neck], turn); sk.rotate_subtree(S[i], J.Head, S[i].P[J.Head], turn)
	if most > 0.0: Knees.write(sk, out, S)
	return most

## Arms that have nothing to do swing against the legs, as far as the steps go: furthest ahead a little after the other side's foot has come down, the forearm later than the upper arm; one of the two always a little more.
static func _arms(sk: Sk, S: Array[Sk.State], n: int, pl: Dictionary, f0: int, last: int, led: Callable) -> void:
	var J: Dictionary = sk.index; var r := RandomNumberGenerator.new(); r.seed = int(pl.who.seed) + 31; var L: Array = pl.steps; var end: float = L[-1].on; var ts: float = L[0].off; var beat: float = pl.beat; var more := r.randf_range(-0.12, 0.12); var own := []
	for i in L.size(): own.append(Footfalls.swing(L[i]) * r.randf_range(0.90, 1.10) * float(pl.who.arm))
	own[-1] = 0.0
	for q in 2:
		var side: String = ["Left", "Right"][q]; var k: String = ["l", "r"][q]; var up: int = J[side + "Arm"]; var fore: int = J[side + "ForeArm"]; var hand: int = J[side + "Hand"]; var swing := []; var bend := []; var amount := []; var a0 := maxi(0, f0)
		for f in range(a0, last + 1):          # the phase: 0 where the own foot lands, a half where the other one does
			var i := 0
			while i < L.size() - 1 and f >= L[i + 1].on: i += 1
			var a: float = L[i].on; var long: float = L[i + 1].on - a if i < L.size() - 1 and f >= a else beat; var ph := 0.5 * (f - a) / long + (0.0 if L[i].k == k else 0.5); var big: float
			if f < a: big = own[0] * smoothstep(ts - 4.0, a, f)
			else: big = lerpf(own[i], own[mini(i + 1, L.size() - 1)], clampf((f - a) / long, 0.0, 1.0))
			big *= 1.0 + (more if q == 0 else -more); swing.append(Footfalls.ARM[0] * minf(1.0, absf(big)) + Footfalls.ARM[1] * big * cos(TAU * (ph - 0.5 - LATE[0]))); bend.append(Footfalls.FOREARM[0] * lerpf(0.6, 1.0, minf(1.0, absf(big))) + Footfalls.FOREARM[1] * big * cos(TAU * (ph - 0.5 - LATE[1]))); amount.append(minf(smoothstep(f0, ts + 2.0, f), 1.0 - smoothstep(end, end + 13.0, f)) * (1.0 if last >= int(end) + 13 or last == n - 1 else smoothstep(last + 1.0, last - 7.0, f)))
		var way: Dictionary = pl.way; var late := []
		for f in range(a0, last + 1): var j := clampi(f - 2 - int(way.from), 1, int(way.n) - 2); late.append(clampf(TRAILS[0] * (way.yaw[j + 1] - way.yaw[j - 1]) * 0.5, -TRAILS[1], TRAILS[1]) * Footfalls.SIGN[k])          # who turns quickly leaves his arms behind a little
		for i in swing.size(): swing[i] += late[i]
		var sw := Life._soft(swing, 1.0); var be := Life._soft(bend, 1.0)
		for f in range(a0, last + 1):
			var w: float = amount[f - a0] * (1.0 - clampf(led.call(f, k) if led.is_valid() else 0.0, 0.0, 1.0))
			if w < 0.001: continue
			var st := S[f]; var c := st.R[J.Hips] * sk.rest_world_rot[J.Hips].transposed(); var ahead := Vector3(c.z.x, 0.0, c.z.z).normalized(); var left := Vector3.UP.cross(ahead); var u := st.P[fore] - st.P[up]
			sk.rotate_subtree(st, up, st.P[up], Basis(left, -deg_to_rad((sw[f - a0] - rad_to_deg(atan2(u.dot(ahead), -u.y))) * w))); u = (st.P[fore] - st.P[up]).normalized(); var v := (st.P[hand] - st.P[fore]).normalized(); var axis := u.cross(v); var flex := rad_to_deg(u.angle_to(v))
			axis = axis.normalized() if flex > 4.0 else u.cross(ahead).normalized(); sk.rotate_subtree(st, fore, st.P[fore], Basis(axis, deg_to_rad((be[f - a0] - flex) * w)))
