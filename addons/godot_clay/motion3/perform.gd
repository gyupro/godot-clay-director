extends RefCounted
## A measured performance onto the motion3 skeleton: joints, head turns and hands of a person seen in footage (one shot) become the channels
## of a motion spec, fitted frame by frame, so that the engine's own checks and props work on it as on written motion.
## Not in CozyClay. License: AGPL-3.0-or-later (godot_clay).
##
##   var fit := Perform.new(sk, height); var spec := fit.spec(person, f0, f1, {"at": Vector2, "yaw": deg, "seat": m or null, ...})
## person is the entry of a capture (docs/acting.md): joints, joint_conf, l_fingers, r_fingers, head; world metres.

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Act := preload("res://addons/godot_clay/motion3/act.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const Figure := preload("res://addons/godot_clay/motion3/figure.gd")
const Gait := preload("res://addons/godot_clay/motion3/gait.gd")
const TRUNK := ["x", "y", "z", "yaw", "pitch", "roll", "spine_yaw", "spine_pitch", "spine_roll", "head_yaw", "head_pitch", "head_roll"]
const STEP := [0.004, 0.004, 0.004, 0.6, 0.6, 0.6, 0.6, 0.6, 0.6, 0.6, 0.6, 0.6]
## How strongly a channel is held to its natural value when the footage does not say (residual per unit; metres and degrees).
const HOLD := [0.05, 0.30, 0.05, 0.0010, 0.0030, 0.0040, 0.0030, 0.0020, 0.0030, 0.0003, 0.0003, 0.0006]
## ... and to the frame before.
const KEEP := [0.25, 0.25, 0.25, 0.0020, 0.0040, 0.0040, 0.0030, 0.0030, 0.0040, 0.0008, 0.0008, 0.0012]
const STEP_TIME := 10        # frames a step takes
const EASE := 4e-5          # a hand is held to its easy turn (cost per square degree): one camera sees its depth badly
const SEEN := 0.35           # confidence under which a joint does not count
const FAINT := 0.12          # ... of an arm: a faint reading that stays in place beats switching to a guess and back
const AIM := 0.16            # m: the head's axes count as points this far out
const EYES := Vector3(0, 0.089, 0.098)   # rig m: the point between the eyes from the Head joint
const TRUST := {"l_hip": 0.4, "r_hip": 0.4, "neck": 0.5, "head": 0.6, "eyes": 1.6}   # the eyes are what the footage shows best

var debug := false
var head_size := 1.0          # the drawn head against the built one in this shot: the eyes lie that much further from the joint
var sk: Sk; var s: float; var hips_y: float; var error := {}   # error: name of joint -> [sum of m, count] after the fit

var sitting := false
var walking := false      # the steps of this shot were measured
var stepped := {}         # ... and these are they, as _contacts gives them
var moved := {}           # how far gait.gd took each shoulder: the arm goes along as it was seen
func _init(p_sk: Sk, height: float) -> void: sk = p_sk; s = Figure.scale_of(height); hips_y = sk.rest64[sk.index.Hips][1]

func _joint(p: Dictionary, name: String, f: int, least := SEEN) -> Variant:
	var v: Variant = p.get("joints", {}).get(name, [])
	if not v is Array or f >= v.size() or v[f] == null: return null
	var c: Array = p.get("joint_conf", {}).get(name, []); var w: float = c[f] if f < c.size() and c[f] != null else 1.0
	return null if w < least else [Vector3(v[f][0], v[f][1], v[f][2]) / s, w]

static func _with(x: PackedFloat64Array, more: Dictionary) -> Dictionary:
	var c := more.duplicate(); c.root = [x[0], x[1], x[2]]
	for i in range(3, TRUNK.size()): c[TRUNK[i]] = x[i]
	return c

func _points(x: PackedFloat64Array, legs: Dictionary) -> Dictionary:
	var st: Sk.State = Pose.pose(sk, _with(x, legs)).s; var h: int = sk.index.Head; var R := st.R[h] * sk.rest_world_rot[h].transposed()
	return {"l_shoulder": st.P[sk.index.LeftArm], "r_shoulder": st.P[sk.index.RightArm], "l_hip": st.P[sk.index.LeftUpLeg], "r_hip": st.P[sk.index.RightUpLeg], "neck": st.P[sk.index.Neck], "head": st.P[h], "eyes": st.P[h] + R * EYES * head_size,
		"head_x": R.x * AIM, "head_z": R.z * AIM, "state": st}

func _residual(x: PackedFloat64Array, want: Dictionary, home: PackedFloat64Array, last: Variant, legs: Dictionary) -> PackedFloat64Array:
	var at := _points(x, legs); var out := PackedFloat64Array()
	for n: String in want: var d: Vector3 = (at[n] - want[n][0]) * want[n][1]; out.append(d.x); out.append(d.y); out.append(d.z)
	for i in x.size():
		out.append((x[i] - home[i]) * HOLD[i])
		out.append((x[i] - last[i]) * KEEP[i] if last != null else 0.0)
	return out

## Gauss-Newton on the trunk's twelve channels.
func _solve(x: PackedFloat64Array, want: Dictionary, home: PackedFloat64Array, last: Variant, legs: Dictionary, rounds: int) -> PackedFloat64Array:
	var n := x.size()
	for r in rounds:
		var e := _residual(x, want, home, last, legs); var J := []
		for i in n:
			var y := x.duplicate(); y[i] += STEP[i]; var d := _residual(y, want, home, last, legs)
			for k in d.size(): d[k] = (d[k] - e[k]) / STEP[i]
			J.append(d)
		var A := []; var b := PackedFloat64Array()
		for i in n:
			var row := PackedFloat64Array(); row.resize(n); var g := 0.0
			var u: PackedFloat64Array = J[i]
			for j in n:
				var t := 0.0; var v: PackedFloat64Array = J[j]
				for k in e.size(): t += u[k] * v[k]
				row[j] = t * 1.0001 + 1e-12 if i == j else t
			for k in e.size(): g -= u[k] * e[k]
			A.append(row); b.append(g)
		var dx := _linear(A, b); var most := 0.0
		for i in n: x[i] += dx[i]; most = maxf(most, absf(dx[i]) / STEP[i])
		if most < 0.05: break
	return x

static func _linear(A: Array, b: PackedFloat64Array) -> PackedFloat64Array:
	var n := b.size()
	for i in n:
		var p := i
		for r in range(i + 1, n): if absf(A[r][i]) > absf(A[p][i]): p = r
		if p != i:
			var t: Variant = A[i]; A[i] = A[p]; A[p] = t; var q := b[i]; b[i] = b[p]; b[p] = q
		for r in range(i + 1, n):
			var k: float = A[r][i] / A[i][i]
			if k == 0.0: continue
			for c in range(i, n): A[r][c] -= k * A[i][c]
			b[r] -= k * b[i]
	for i in range(n - 1, -1, -1):
		for c in range(i + 1, n): b[i] -= A[i][c] * b[c]
		b[i] /= A[i][i]
	return b

## Where the hips are and which way the body faces in every frame: [x, y, z, yaw], rig metres; null when the footage never says.
func _path(p: Dictionary, f0: int, n: int) -> Variant:
	var out := []; var any := false; var turn: Variant = null
	for i in n:
		var h: Variant = p.hips[f0 + i] if f0 + i < p.get("hips", []).size() else null; var y: Variant = p.body_yaw[f0 + i] if f0 + i < p.get("body_yaw", []).size() else null
		if h == null or y == null: out.append(null); continue
		any = true; turn = y if turn == null else turn + wrapf(y - turn, -180, 180); out.append(PackedFloat64Array([h[0] / s, h[1] / s, h[2] / s, turn]))
	return _fair(_filled(out), 2.0) if any else null

## Feet and knees as Act writes them, following the measured path: planted, and a step whenever a foot is left behind. Returns the Act.
func _legs(p: Dictionary, f0: int, n: int, path: Variant, opts: Dictionary) -> Act:
	var a := Act.new(sk, s * Figure.RIG_HEIGHT, n); var at: Vector2 = opts.at; var yaw: float = opts.yaw
	if path != null: at = Vector2(path[0][0], path[0][2]) * s; yaw = path[0][3]
	if opts.get("seat") != null:
		sitting = true; a.sit(0, at, yaw, opts.seat, opts.get("ahead", 0.45), opts.get("floor", 0.0))
		for k: String in opts.get("feet", {}): var v: Vector3 = opts.feet[k] / s; a.keys[0].set["foot_" + k] = [v.x, maxf(v.y, opts.get("floor", 0.0) / s + a._ank), v.z]
		for k: String in ["l", "r"]: _knee(p, k, f0, n, path, a.keys[0].set, opts.get("floor", 0.0))
		return a
	a.stand(0, at, yaw, opts.get("wide", 1.0))
	if path == null: return a
	var paces := {"l": _contacts(p, "l", f0, n), "r": _contacts(p, "r", f0, n)}
	if paces.l.size() and paces.r.size(): _handed(paces, p, f0, n, path); walking = true; stepped = {"l": paces.l.duplicate(true), "r": paces.r.duplicate(true)}; _walk(a, paces, path, p, f0, n); return a
	var over := 0.0          # a body measured higher than legs reach takes its (unseen) feet along
	for q: PackedFloat64Array in path: over = maxf(over, q[1] - a._hips + 0.004)
	var free := 0; var side := "l"; var down := {"l": 0, "r": 0}          # down: when the foot has landed; the same foot never steps before that
	for i in n:
		if i < free: continue
		var worst := 0.0; var land: PackedFloat64Array = path[mini(n - 1, i + STEP_TIME + 4)]
		for k: String in ["l", "r"]:
			if i < down[k]: continue
			var st := a.now(i); var goal := a._foot(Vector2(land[0], land[2]) * s, land[3], k); var foot: Array = st["foot_" + k]; var off := Vector2(goal[0] - foot[0], goal[2] - foot[2]).length() + absf(wrapf(land[3] + (9.0 if k == "l" else -9.0) - st["fyaw_" + k], -180, 180)) * 0.004
			if off > worst + 0.02: worst = off; side = k
		if worst < 0.17: continue
		a.step(i, i + STEP_TIME, side, Vector2(land[0], land[2]) * s, land[3]); free = i + int(STEP_TIME * 0.8); down[side] = i + STEP_TIME + 1
	if over > 0.0:
		var had := []          # (a place that two keys share is lifted once)
		for key: Dictionary in a.keys:
			for k: String in ["foot_l", "foot_r"]:
				if not key.set.has(k) or had.any(func(w: Array) -> bool: return is_same(w, key.set[k])): continue
				key.set[k][1] += over; had.append(key.set[k])
	return a

## Where a foot stands: [first frame, last frame, ankle on the floor (rig m)], from the ankle and <side>_down of the capture; [] when that is seen in less than a third of the frames.
func _contacts(p: Dictionary, k: String, f0: int, n: int) -> Array:
	var out := []; var downs: Array = p.get(k + "_down", []); var known := 0; var open := false; var sum := Vector3.ZERO; var c := 0
	for i in n:
		var d: Variant = downs[f0 + i] if f0 + i < downs.size() else null; var v: Variant = _joint(p, k + "_ankle", f0 + i, FAINT)
		if d != null: known += 1
		if d == false: open = false; continue
		if d == null or v == null: continue          # unseen for a moment: the foot stays where it was
		if not open: open = true; sum = Vector3.ZERO; c = 0; out.append([i, i, Vector3.ZERO])
		sum += v[0]; c += 1; out[-1][1] = i; out[-1][2] = sum / c
	if known * 3 < n: return []
	var kept := []          # a flicker of one frame is no step, and a foot that lands where it stood has not stepped
	for q: Array in out:
		if kept.size() and Vector2(q[2].x - kept[-1][2].x, q[2].z - kept[-1][2].z).length() < 0.05: kept[-1][1] = q[1]; continue
		if q[1] - q[0] < 2 and q[0] > 0 and q[1] < n - 1: continue
		kept.append(q)
	return _stayed(p, k, f0, n, kept)

## A foot that only drifts in the reading has not stepped: two stands nearer to each other than DRIFT are one where the ankle was seen between them and never came up, and the body did not go; and so are the frames before the first and after
## the last one in which it lay there as well. (Without it somebody who only stands hops with both feet: ankles half hidden behind one who walks past are read 10 cm further on for a while.)
const DRIFT := 0.20          # m
const COMES_UP := 0.03       # m the ankle rises in a step at least
const GOES := 0.30           # m/s: hips that go faster are on the way
func _stayed(p: Dictionary, k: String, f0: int, n: int, list: Array) -> Array:
	var lay := func(a: int, b: int, by: Vector3, far: float) -> bool:          # the ankle in the frames between a and b
		var seen := 0
		for i in range(a + 1, b):
			var v: Variant = _joint(p, k + "_ankle", f0 + i, FAINT)
			if v == null: continue
			seen += 1
			if (v[0].y - by.y) * s > COMES_UP or Vector2(v[0].x - by.x, v[0].z - by.z).length() * s > far: return false
		var from := maxi(0, a - 5); var to := mini(n - 1, b + 5); var h: Array = p.get("hips", []); var ends := []
		for q: Array in [[from, 1], [to, -1]]:
			var i: int = q[0]
			while i >= from and i <= to and (f0 + i >= h.size() or h[f0 + i] == null): i += q[1]
			if i < from or i > to: return false
			ends.append([i, Vector2(h[f0 + i][0], h[f0 + i][2])])
		var long: int = ends[1][0] - ends[0][0]; return seen > 0 and long > 0 and (ends[1][1] as Vector2).distance_to(ends[0][1]) * 24.0 / maxi(long, 8) < GOES
	var out := []
	for q: Array in list:
		if out.size():
			var was: Array = out[-1]; var w := float(was[1] - was[0] + 1); var mine := float(q[1] - q[0] + 1); var mid: Vector3 = (was[2] * w + q[2] * mine) / (w + mine); var apart := Vector2(q[2].x - was[2].x, q[2].z - was[2].z).length() * s
			if apart < DRIFT and lay.call(was[1], q[0], mid, DRIFT): was[1] = q[1]; was[2] = mid; continue
		out.append(q)
	if out.size():
		if out[0][0] > 0 and lay.call(-1, out[0][0], out[0][2], DRIFT): out[0][0] = 0
		if out[-1][1] < n - 1 and lay.call(out[-1][1], n, out[-1][2], DRIFT): out[-1][1] = n - 1
	return out

## Who does not run has one foot on the floor at every moment. The reader says "down" only of a foot that lies flat: the one on its toes and the one on its heel are in the air for it, and between two stands a walker hung over the ground for up to nine
## frames. Such a gap is handed over: the foot behind stays on its ball, the one in front comes down earlier, and the frame between them is where the one began to go and the other came to rest in the picture.
const RUNS := 2.0            # m/s
const BOTH := 2              # frames both feet are down as one takes over from the other
const AIR := 6               # frames a foot is in the air at least
func _handed(paces: Dictionary, p: Dictionary, f0: int, n: int, path: Variant) -> void:
	var on := func(i: int) -> bool: return ["l", "r"].any(func(k: String) -> bool: return paces[k].any(func(q: Array) -> bool: return i >= q[0] and i <= q[1]))
	var going := func(k: String, i: int) -> float:          # how fast the ankle goes over the floor, m a frame; not seen: as fast as neither says anything
		var a: Variant = _joint(p, k + "_ankle", f0 + maxi(0, i - 1), FAINT); var b: Variant = _joint(p, k + "_ankle", f0 + mini(n - 1, i + 1), FAINT)
		return 0.05 if a == null or b == null else Vector2(b[0].x - a[0].x, b[0].z - a[0].z).length() * s / maxi(1, mini(n - 1, i + 1) - maxi(0, i - 1))
	var i := 0
	while i < n:
		if on.call(i): i += 1; continue
		var a := i
		while i < n and not on.call(i): i += 1
		var b := i; var u := maxi(0, a - 3); var w := mini(n - 1, b + 3)
		if path != null and Vector2(path[w][0] - path[u][0], path[w][2] - path[u][2]).length() * s * 24.0 / maxi(1, w - u) > RUNS: continue
		var rear := ""; var front := ""; var was: Variant = null; var next: Variant = null
		for k: String in ["l", "r"]:
			for q: Array in paces[k]:
				if q[1] < a and (was == null or q[1] > was[1]): was = q; rear = k
				if q[0] >= b and (next == null or q[0] < next[0]): next = q; front = k
		if rear == "" and front == "": return
		if front != "" and rear == front:          # the same foot again: the other one had come down between, and nobody saw it
			var o := "r" if rear == "l" else "l"; var had: Variant = null; var gets: Variant = null
			for q: Array in paces[o]:
				if q[1] < a: had = q
				elif gets == null: gets = q
			if gets != null and (had == null or int(gets[0]) - b < a - int(had[1])): next = gets; front = o
			elif had != null: was = had; rear = o
		if rear == "":          # the shot begins so: the foot that comes down later has been standing where it was first seen
			var o := "r" if front == "l" else "l"; var at: Variant = null; var c := 0; var sum := Vector3.ZERO
			for j in mini(4, b): var v: Variant = _joint(p, o + "_ankle", f0 + j, FAINT); if v != null: sum += v[0]; c += 1
			if c == 0 or (paces[o].size() and paces[o][0][0] < b + AIR): next[0] = a; continue
			at = sum / c; was = [-1, -1, Vector3(at.x, _v(sk.rest64[sk.index.LeftFoot]).y, at.z)]; rear = o; paces[o].push_front(was)
		if front == "": was[1] = n - 1; continue
		var best := INF; var h := a
		for j in range(a - 1, b):          # frames up to j are the one's behind
			var cost := 0.0005 * absf(j - lerpf(a, b, 0.55))
			for f in range(a, b): cost += going.call(rear if f <= j else front, f)
			if cost < best: best = cost; h = j
		var then: Variant = null; var ago: Variant = null          # where the one behind comes down next, and the one in front left the floor
		for q: Array in paces[rear]: if q[0] > was[1] and then == null: then = q
		for q: Array in paces[front]: if q[1] < next[0]: ago = q
		var off := mini(h + BOTH, b + BOTH - 1); if then != null: off = mini(off, int(then[0]) - AIR)
		var land := h + 1; if ago != null: land = maxi(land, int(ago[1]) + AIR)
		if was[0] < 0: was[0] = 0
		was[1] = clampi(off, int(was[1]), n - 1); next[0] = clampi(land, 0, int(next[0]))
		if next[0] > int(was[1]) + 1: was[1] = next[0]          # (one of them had no time: the foot behind stays until the other is there)

## The measured steps: each foot stands where it stood in the footage; between two stands it goes the way its ankle was seen to go, or a plain swing where it was not.
func _walk(a: Act, paces: Dictionary, path: Variant, p: Dictionary, f0: int, n: int) -> void:
	var first_set: Dictionary = a.keys[0].set
	for k: String in paces:
		var list: Array = paces[k].duplicate(); var stride := 0.0; for j in range(1, list.size()): stride = maxf(stride, (list[j][2] - list[j - 1][2]).length())
		var out := lerpf(9.0, 4.0, smoothstep(0.3, 0.8, stride)) * (1.0 if k == "l" else -1.0);          # who walks turns the toes out less than who stands
		var yaw := func(i: int) -> float: return _treading(path, clampi(i, 0, n - 1), n) + out
		var at := func(i: int) -> Variant: var v: Variant = _joint(p, k + "_ankle", f0 + i, FAINT); return v[0] if v != null else null
		var from: Vector3 = list[0][2]; var flies := false          # flies: the shot begins while the foot is in the air, and it was seen there
		if list[0][0] > 1:
			var v: Variant = null; var then := 0
			for i in mini(4, list[0][0]): if v == null: v = at.call(i); then = i
			# nothing seen before it: who walks on afterwards came from one stride further back, whoever stands had the foot there
			var back: Vector3 = list[0][2] - list[1][2] if v == null and list.size() > 1 else Vector3.ZERO; back.y = 0.0; from = v if v != null else Vector3(from.x, 0, from.z) + back.limit_length(1.5)
			var left: int = 0 if v != null or list.size() < 2 else mini(0, list[0][0] - _beyond(paces, k, path, n)[0])
			if v != null:          # nor does a foot that is on its way set off from rest where the shot begins (it hung back, and the body came down after it): it left the floor as long ago as a step takes, from where such a step brings it here
				var air := clampi(int(_beyond(paces, k, path, n)[0]), AIR, 12); var to: Vector3 = list[0][2]; var u := clampf(float(then + air - list[0][0]) / air, 0.0, 1.0); var done := lerpf(u, smoothstep(0.0, 1.0, u), 0.7); var way := Vector3(to.x - v.x, 0.0, to.z - v.z)
				if list[0][0] < air and done < 0.9 and way.length() * s > 0.12: flies = true; left = list[0][0] - air; from = Vector3(to.x, v.y, to.z) - (way / (1.0 - done)).limit_length(2.0 / s)
			list.push_front([left - 6, left, from]); edges[k + "0"] = left          # it left the floor before the shot began, so it is on its way at the first frame
		var low: float = a._ank; first_set["foot_" + k] = [from.x, low if list[0][0] >= 0 and list[0][0] <= 1 else maxf(low, from.y), from.z]; first_set["fyaw_" + k] = yaw.call(list[0][1])
		if list[-1][1] < n - 2:
			var v: Variant = null; var then := 0; var left: int = maxi(0, list[-1][1])
			for i in range(n - 1, maxi(list[-1][1], n - 5), -1): if v == null: v = at.call(i); then = i
			var next := _beyond(paces, k, path, n); var land: int = maxi(n, list[-1][1] + int(next[0]))
			if v != null and then - left >= 3:          # it was seen on its way: from where it set off and how much of the way is behind it follows where it comes down
				var u := minf(1.0, float(then - left) / (land - left)); var done := lerpf(u, smoothstep(0.0, 1.0, u), 0.7); var way := Vector3(v.x - list[-1][2].x, 0.0, v.z - list[-1][2].z)
				if done > 0.3 and way.length() * s > 0.12: next[1] = (way / done).limit_length(2.0 / s)
			# where it comes down lies beyond the shot: one stride on, at the pace of the steps before it. (Sent to where the ankle was last seen it lags behind the body, and the leg is pulled straight.)
			if (next[1] as Vector3).length() > 0.25: list.append([land, land + 6, Vector3(list[-1][2].x, 0.0, list[-1][2].z) + next[1]]); edges[k + "1"] = land
			elif v != null and Vector2(v.x - list[-1][2].x, v.z - list[-1][2].z).length() > 0.06: list.append([n + 5, n + 6, v])
		for j in range(1, list.size()):
			var A: Array = list[j - 1]; var B: Array = list[j]; var b0: int = maxi(0, A[1]); var b1: int = maxi(B[0], b0 + 3); var y0: float = yaw.call(b0); var y1: float = yaw.call(b1); var far := Vector2(B[2].x - A[2].x, B[2].z - A[2].z).length(); var strong := clampf(far / 0.6, 0.2, 1.0); var set := {}
			set["foot_" + k] = [A[2].x, low if A[0] >= 0 else maxf(low, A[2].y), A[2].z]; set["fyaw_" + k] = y0; set["fpitch_" + k] = 0.0 if A[0] >= 0 else 20.0 * strong
			if A[1] < 0: var q := _swing(A, B, 0, low, strong); set["foot_" + k] = [q.x, maxf(low, q.y), q.z]; set["fyaw_" + k] = lerpf(y0, y1, smoothstep(0.1, 0.9, float(-A[1]) / (B[0] - A[1])))
			if b0 == 0: first_set.merge(set, true)
			else: a.key(b0, set)
			var gap := []          # how far the seen path lies from the plain swing, filled in where it was not seen
			for i in range(b0 + 1, b1):
				var v: Variant = at.call(i); gap.append(null if v == null or i >= n else PackedFloat64Array([v.x, v.y, v.z]))
				if gap[-1] != null: var q := _swing(A, B, i, low, strong); for c in 3: gap[-1][c] -= q[c]
			var known := gap.any(func(g: Variant) -> bool: return g != null)
			var open := flies and j == 1; var first_ := PackedFloat64Array([0, 0, 0])
			if open and at.call(0) != null: var v: Vector3 = at.call(0); var q := _swing(A, B, 0, low, strong); first_ = PackedFloat64Array([v.x - q.x, v.y - q.y, v.z - q.z])
			if known: gap.push_front(first_); gap.append(PackedFloat64Array([0, 0, 0])); gap = _soft(_filled(gap), 1.0)
			var off := _over(gap, 0.0) if known else 0.15; var on := _over(gap, 1.0) if known else 0.15
			if open and known: var q: Array = set["foot_" + k]; q[0] += gap[0][0]; q[1] = maxf(low, q[1] + gap[0][1]); q[2] += gap[0][2]
			for i in range(b0 + 1, mini(b1, n)):
				var q := _swing(A, B, i, low, strong); var u: float = float(i - A[1]) / (B[0] - A[1]); set = {}
				if known: for c in 3: q[c] += gap[i - b0][c] * (1.0 if open else smoothstep(0.0, off, u)) * smoothstep(1.0, 1.0 - on, u)
				set["foot_" + k] = [q.x, maxf(low, q.y), q.z]; set["fyaw_" + k] = lerpf(y0, y1, smoothstep(0.1, 0.9, u)); set["fpitch_" + k] = strong * (34.0 * smoothstep(0.0, 0.18, u) * smoothstep(0.75, 0.3, u) - 14.0 * smoothstep(0.6, 0.85, u) * smoothstep(1.0, 0.92, u)); a.key(i, set)
			if b1 < n: set = {}; set["foot_" + k] = [B[2].x, low, B[2].z]; set["fyaw_" + k] = y1; set["fpitch_" + k] = 0.0; a.key(b1, set)
	var home: Dictionary = a.keys.pop_front(); a.keys.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.f < y.f); a.keys.push_front(home)

## Which way a foot points that is set down: as the body faces; of somebody who walks one way and looks another, along the way, turned to that side a little.
const TREADS := 24.0         # deg at most, softly
static func _treading(path: Variant, i: int, n: int) -> float:
	var a := maxi(0, i - 5); var b := mini(n - 1, i + 5); var go := Vector2(path[b][0] - path[a][0], path[b][2] - path[a][2]) * 24.0 / maxi(1, b - a); var y: float = path[i][3]; var off := wrapf(y - rad_to_deg(atan2(go.x, go.y)), -180.0, 180.0)
	return y if absf(off) > 100.0 else y + (TREADS * tanh(off / TREADS) - off) * smoothstep(0.4, 0.9, go.length())

## A step of foot k of which one end lies outside the shot: [frames in the air, way over the floor]. From its own steps in the shot, else from the other foot's, else from the pace of the body.
var edges := {}          # "l0": the frame before the shot in which the left foot left the floor, "l1": the frame after it in which it comes down
func _beyond(paces: Dictionary, k: String, path: Variant, n: int) -> Array:
	for q: String in [k, "r" if k == "l" else "l"]:
		var list: Array = paces.get(q, []); var best := []
		for j in range(1, list.size()):
			var way: Vector3 = list[j][2] - list[j - 1][2]; way.y = 0.0
			if way.length() * s > 0.35: best = [clampi(list[j][0] - list[j - 1][1], 7, 14 if list[j][0] - list[j - 1][1] < 19 else 30), way]          # (in slow motion a foot is in the air for longer than a second)
		if best.size(): return best
	if path == null or n < 5: return [10, Vector3.ZERO]
	var over := mini(8, n - 1); var go := Vector3(path[n - 1][0] - path[n - 1 - over][0], 0.0, path[n - 1][2] - path[n - 1 - over][2]) / over; return [10, go * 25.0 if go.length() * s > 0.02 else Vector3.ZERO]

## Over which part of a step a foot goes from its stand to the seen path (end 0) or back to the next stand (end 1): the further they lie apart, the longer, at most 1.5 cm a frame. All of it in the last two frames was a foot that shot 7 cm aside to land.
func _over(gap: Array, end: float) -> float:
	var n := gap.size(); var most := 0.0
	for i in n: if absf(i / maxf(1.0, n - 1.0) - end) < 0.4: var g: PackedFloat64Array = gap[i]; most = maxf(most, Vector3(g[0], g[1], g[2]).length() * s)
	return clampf(most / 0.015 / maxf(1.0, n - 1.0), 0.15, 0.5)

## A foot between two stands with nothing seen: rises, goes over in a soft curve, comes down.
static func _swing(A: Array, B: Array, i: int, low: float, strong: float) -> Vector3:
	var u: float = clampf(float(i - A[1]) / (B[0] - A[1]), 0.0, 1.0); var q: Vector3 = (A[2] as Vector3).lerp(B[2], lerpf(u, smoothstep(0.0, 1.0, u), 0.7)); q.y = low + (0.03 + 0.07 * strong) * pow(sin(PI * pow(u, 0.7)), 1.2); return q

## A sitting leg from the measured knee: the shin hangs from it, or stands on the floor. A sole that would hang less than a hand's breadth over the floor stands on it, the knee was read that much too high (the shoes of a whole
## row of people who sat hung in the air); and it stands where the ankle was seen, so a shin that slants stays aslant.
const NEAR_FLOOR := 0.12          # m
func _knee(p: Dictionary, k: String, f0: int, n: int, path: Variant, set: Dictionary, floor_y: float) -> void:
	var side: String = {"l": "Left", "r": "Right"}[k]; var sum := Vector3.ZERO; var c := 0
	for i in n: var v: Variant = _joint(p, k + "_knee", f0 + i); if v != null: sum += v[0]; c += 1
	if path == null: return
	var ground: float = floor_y / s + sk.rest64[sk.index[side + "Foot"]][1]; var ankle: Variant = _treads(p, k, f0, n)
	if c == 0:
		if set["foot_" + k][1] - ground < NEAR_FLOOR / s: set["foot_" + k][1] = ground
		return
	var knee := sum / c; var shin := _bone(side + "Leg", side + "Foot"); var thigh := _bone(side + "UpLeg", side + "Leg"); var B := M.ry(path[0][3]); var ahead := B.z; var y := maxf(knee.y - shin * 0.985, ground); var stands := y - ground < NEAR_FLOOR / s
	if stands: y = ground
	var out := sqrt(maxf(0.0, shin * shin - (knee.y - y) ** 2)); var foot := Vector3(knee.x + ahead.x * out, y, knee.z + ahead.z * out); var hip := Vector3(path[0][0], path[0][1], path[0][2]) + B * (_v(sk.rest64[sk.index[side + "UpLeg"]]) - _v(sk.rest64[sk.index.Hips]))
	if stands and ankle != null: foot.x = ankle.x; foot.z = ankle.z
	if stands: var far := (thigh + shin) * 0.97; var flat := Vector2(foot.x - hip.x, foot.z - hip.z).limit_length(sqrt(maxf(0.0, far * far - (hip.y - y) ** 2))); foot.x = hip.x + flat.x; foot.z = hip.z + flat.y
	var axis := (foot - hip).normalized(); var d := knee - hip; d -= axis * d.dot(axis); set["foot_" + k] = [foot.x, foot.y, foot.z]
	if d.length() > 0.02: d = B.transposed() * d.normalized(); set["knee_" + k] = [d.x, d.y, d.z]

## Where the ankle of one who sits was read, when that is one place: null where it was hardly seen or wanders.
func _treads(p: Dictionary, k: String, f0: int, n: int) -> Variant:
	var at := [[], [], []]
	for i in n: var v: Variant = _joint(p, k + "_ankle", f0 + i); if v != null: for q in 3: at[q].append(v[0][q])
	var c: int = at[0].size()
	if c < 6 or c * 6 < n: return null
	for q in 3: at[q].sort()
	for q: int in [0, 2]: if (at[q][int(c * 0.85)] - at[q][int(c * 0.15)]) * s > 0.10: return null
	return Vector3(at[0][c / 2], at[1][c / 2], at[2][c / 2])

static func _v(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
func _bone(a: String, b: String) -> float: return (_v(sk.rest64[sk.index[b]]) - _v(sk.rest64[sk.index[a]])).length()

## The spec of person p over frames f0 to f1 (f1 excluded) of the clip. opts: at (Vector2, world m) and yaw (deg) where the footage does not say,
## seat, floor, ahead, wide, head (size of the drawn head against the built one, or [at the first frame, at the last]); `arms` false leaves both arms hanging. Returns null when the footage never shows the person in these frames.
func spec(p: Dictionary, f0: int, f1: int, opts: Dictionary) -> Variant:
	var sizes: Variant = opts.get("head", 1.0)
	var n := f1 - f0; var path: Variant = _path(p, f0, n); var act := _legs(p, f0, n, path, opts); var home: Dictionary = act.keys[0].set; var seen := 0
	var rest := PackedFloat64Array([home.root[0], home.root[1], home.root[2], home.yaw]); rest.resize(12)
	if opts.get("seat") != null: rest[7] = 6.0
	var rows := []; var feet := []; var last: Variant = null; var before: Variant = null
	for i in n:
		head_size = lerpf(sizes[0], sizes[1], i / maxf(1.0, n - 1.0)) if sizes is Array else float(sizes)
		var legs := _led_by(act.now(i)); feet.append(legs)
		if path != null: for k in 4: rest[k] = path[i][k]
		var want := {}
		for name: String in ["l_shoulder", "r_shoulder", "l_hip", "r_hip", "neck", "head"]:
			var v: Variant = _joint(p, name, f0 + i)
			if v != null: want[name] = [v[0], v[1] * TRUST.get(name, 1.0)]
		var eyes: Variant = p.eyes[f0 + i] if f0 + i < p.get("eyes", []).size() else null
		if eyes != null: want.eyes = [Vector3(eyes[0], eyes[1], eyes[2]) / s, TRUST.eyes]
		var turn: Variant = p.head[f0 + i] if f0 + i < p.get("head", []).size() else null
		if turn != null: var R := head_basis(turn); want.head_x = [R.x * AIM, 1.0]; want.head_z = [R.z * AIM, 1.0]
		if not (want.has("l_shoulder") or want.has("r_shoulder") or want.has("head") or want.has("eyes")): rows.append(null); continue
		seen += 1; var start := PackedFloat64Array(last if last != null else rest)
		var from: Variant = null
		if last == null:
			if path == null: _place(start, want)
		else:
			# the body goes on as it went: the start of the search and what the new frame is held to
			if before != null: for k in 12: start[k] = 2.0 * last[k] - before[k]
			from = start.duplicate()
		before = last; last = _solve(start, want, rest, from, legs, 8 if last == null else 2); rows.append(last)
		var got := _points(last, legs)
		for name: String in want: var e: Array = error.get_or_add(name, [0.0, 0]); e[0] += (got[name] - want[name][0]).length() * s; e[1] += 1
	if seen == 0: return null
	rows = _filled(rows); rows = _fair(rows, opts.get("soft", 1.2)); var keys := []
	if path != null and not walking and not sitting and range(n).all(func(i: int) -> bool: return rows[i][1] > 0.8 * act._hips) and range(n).any(func(i: int) -> bool: return Vector2(rows[i][0] - path[i][0], rows[i][2] - path[i][2]).length() * s > BESIDE):          # hips that nobody saw came out elsewhere than they were guessed: the feet stand under them as they are (they stood a foot's length behind the weight)
		act = _legs(p, f0, n, _soft(rows.map(func(r: PackedFloat64Array) -> PackedFloat64Array: return r.slice(0, 4)), 2.0), opts); home = act.keys[0].set; feet.clear()
		for i in n: feet.append(_led_by(act.now(i)))
	if walking and float(opts.get("gait", 1.0)) > 0.0:
		var hips := func(x: PackedFloat64Array) -> Array: var q := _points(x, feet[0]); return [q.l_hip, q.r_hip]
		var was := range(n).map(func(i: int) -> Dictionary: return _points(rows[i], feet[i]))
		Gait.apply(rows, stepped, {"scale": s, "leg": _bone("LeftUpLeg", "LeftLeg") + _bone("LeftLeg", "LeftFoot"), "ankle": act._ank, "fps": float(opts.get("fps", 24)), "seed": int(opts.get("seed", 0)), "amount": float(opts.get("gait", 1.0)), "hips": hips})
		moved = {"l": [], "r": []}
		for i in n: var q := _points(rows[i], feet[i]); moved.l.append(q.l_shoulder - was[i].l_shoulder); moved.r.append(q.r_shoulder - was[i].r_shoulder)
	var rolled: bool = walking and opts.get("roll", true)
	if rolled: _settled(rows, feet)
	for i in n: keys.append({"f": i, "set": _with(rows[i], home if i == 0 else {})})
	if opts.has("cams"): for k: String in ["l", "r"]: _poles(p, k, f0, n, rows, feet, keys, opts.cams)
	if opts.get("arms", true): for k: String in ["l", "r"]: _arm(p, k, f0, n, rows, feet, keys, opts)
	for key: Dictionary in act.keys.slice(1):
		var set := {}
		for ch: String in key.set: if ch.begins_with("foot_") or ch.begins_with("fyaw_") or ch.begins_with("fpitch_"): set[ch] = key.set[ch]
		if key.f == int(key.f) and key.f < n: keys[int(key.f)].set.merge(set, true)
		else: keys.append({"f": key.f, "set": set})
	if rolled: for i in n: for ch: String in ["foot_l", "foot_r", "fpitch_l", "fpitch_r"]: if feet[i].has(ch): keys[i].set[ch] = feet[i][ch]
	keys.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.f < b.f)
	return {"schema": "cozyclay.motion-spec.v1", "fps": opts.get("fps", 24), "frames": n, "keys": keys, "anchors": {}, "props": {}, "fits": [], "objects": {}, "flow": false, "auto": false, "idle": false, "fix": {"self": false}}

const BESIDE := 0.05         # m
static func _led_by(now: Dictionary) -> Dictionary:
	var legs := {}
	for ch: String in now: if ch.begins_with("foot_") or ch.begins_with("fyaw_") or ch.begins_with("fpitch_") or ch.begins_with("knee_") or ch == "arm_hang": legs[ch] = now[ch]
	return legs

## A walker's feet roll, and no leg stands out straight like a stick until it snaps: a foot comes down on its heel with the toes up and turns flat about the heel; it goes up over the ball as soon as the
## body has gone so far ahead that the leg would be straight; and in the swing the leg may be only as long as a swinging leg is. Where the feet stand and pass stays as the footage has it, but for that.
const SWING := [[0.0, 0.972], [0.15, 0.930], [0.32, 0.880], [0.50, 0.910], [0.70, 0.958], [0.90, 0.985], [1.0, 0.988]]      # part of the swing -> the leg's length, a straight one being 1
const STRIKE := -17.0; const ROLL := 3; const LIFT := 17.0; const TIPTOE := 66.0; const OFF := 4      # deg the toes are up when the heel comes down; frames until the foot lies flat; deg the heel rises in a frame; the most it rises before the toes leave; frames in which the knee gives before that
## ... and of somebody who walks slowly, or in slow motion, whose foot was in the air for longer than SLOWLY frames, it takes as much longer: in three frames the body had not come over the foot yet, and the knee was pulled straight for one of them.
const SLOWLY := 15; const ROLLS := 8      # frames; at most
func _roll(stands: Array, q: Array, k: String) -> int:
	var j := stands.find(q); var left: int = stands[j - 1][1] if j > 0 else int(edges.get(k + "0", q[0])); var air := int(q[0]) - left
	return ROLL if air <= SLOWLY or air > 40 else clampi(roundi(ROLL * air / 10.0), ROLL, ROLLS)
func _rolled(k: String, rows: Array, feet: Array) -> void:
	var n := rows.size(); var foot := "foot_" + k; var side: String = {"l": "Left", "r": "Right"}[k]; var far := _bone(side + "UpLeg", side + "Leg") + _bone(side + "Leg", side + "Foot"); var at := []; var tip := []; var yaw := []; var hip := []; var stands := []
	for i in n:
		if not feet[i].has(foot): return
		at.append(_v(feet[i][foot])); tip.append(float(feet[i].get("fpitch_" + k, 0.0))); yaw.append(float(feet[i].get("fyaw_" + k, rows[i][3]))); hip.append(_points(rows[i], feet[i])[k + "_hip"])
	for i in n:
		var still: bool = absf(tip[i]) < 0.5 and ((i > 0 and at[i].distance_to(at[i - 1]) < 0.001) or (i < n - 1 and at[i].distance_to(at[i + 1]) < 0.001))
		if not still: continue
		if stands.size() and stands[-1][1] == i - 1 and at[i].distance_to(at[i - 1]) < 0.001: stands[-1][1] = i
		else: stands.append([i, i])
	if stands.size() == 0 or (stands.size() == 1 and stands[0][0] == 0 and stands[0][1] == n - 1): return
	var ank: Array = sk.rest64[sk.index[side + "Foot"]]; var toe: Array = sk.rest64[sk.index[side + "ToeBase"]]; var ball := Vector3(toe[0] - ank[0], -ank[1], toe[2] - ank[2]); var sole: Array = sk.sole_heel(); var heel := Vector3(0.0, sole[1] - ank[1], -sole[0])
	var turned := func(i: int, about: Vector3, deg: float, flat: Vector3) -> Vector3: var R: Basis = M.ry(yaw[i]); return flat + R * (about - M.rx(deg) * about)      # the ankle when the foot turns about a point of its sole
	var up := PackedFloat64Array(); up.resize(n); var by := []; by.resize(n); by.fill(Vector3.ZERO)
	for q: Array in stands:
		var a: int = q[0]; var b: int = q[1]; var flat: Vector3 = at[a]; var roll := _roll(stands, q, k)
		if a > 0 and b - a >= roll:          # onto the heel
			var strong := clampf(Vector2(flat.x - hip[a].x, flat.z - hip[a].z).length() / 0.30, 0.0, 1.0)
			for j in roll + 1: var d := STRIKE * strong * (1.0 - smoothstep(0.0, 1.0, float(j) / roll)); up[a + j] = d; by[a + j] = turned.call(a + j, heel, d, flat) - flat
			for j in range(1, 6):
				if a - j < 0 or stands.any(func(z: Array) -> bool: return a - j >= z[0] and a - j <= z[1]): break
				var w := 1.0 - smoothstep(0.0, 1.0, j / 6.0); up[a - j] = minf(0.0, STRIKE * strong * w - minf(0.0, tip[a - j])); by[a - j] = by[a] * w
		if b < n - 1 or b == n - 1:          # over the ball
			var g := 0.0; var from := a + roll + 1 if a > 0 else 0; var high := PackedFloat64Array(); high.resize(n)
			for i in range(from, b + 1):
				var ahead: Vector3 = M.ry(yaw[i]) * Vector3.BACK
				var may := 0.985 if b == n - 1 else lerpf(0.992, SWING[0][1], smoothstep(b - OFF, b, i))          # the leg behind pushes nearly straight until the other foot has landed
				var past: float = (hip[i] - flat).dot(ahead); may = lerpf(0.9985, may, smoothstep(0.0, 0.22, past))          # over the foot the leg may be straight; how much shorter it has to be comes little by little, or the knee would snap forward
				if past > 0.0: while g < TIPTOE and (hip[i] as Vector3).distance_to(turned.call(i, ball, g, flat)) > far * may: g += 0.5
				high[i] = g
			for i in range(b - 1, from - 1, -1): high[i] = maxf(high[i], high[i + 1] - minf(LIFT, high[i + 1] * 0.5))          # the heel begins to rise before the leg needs it, slowly at first (at once by LIFT, and the knee leapt)
			for i in range(from, b + 1): up[i] = high[i]; by[i] = turned.call(i, ball, high[i], flat) - flat
			g = high[b] if b >= from else 0.0
			for j in range(1, 7):
				if b + j >= n or stands.any(func(z: Array) -> bool: return b + j >= z[0] and b + j <= z[1]): break
				var w := 1.0 - smoothstep(0.0, 1.0, j / 7.0); up[b + j] = maxf(0.0, g * w - maxf(0.0, tip[b + j])); by[b + j] = by[b] * w
	for i in n:
		var here: Vector3 = at[i] + by[i]; var deg: float = tip[i] + up[i]; var z := stands.filter(func(q: Array) -> bool: return i >= q[0] and i <= q[1])
		if z.is_empty():
			var b: int = edges.get(k + "0", -6); var a: int = edges.get(k + "1", n + 5)      # the swing this frame is in
			for q: Array in stands:
				if q[1] < i: b = q[1]
				elif q[0] > i: a = q[0]; break
			var u := clampf(float(i - b) / (a - b), 0.0, 1.0); var may := 1.0
			for j in range(1, SWING.size()): if u <= SWING[j][0]: may = lerpf(SWING[j - 1][1], SWING[j][1], smoothstep(SWING[j - 1][0], SWING[j][0], u)); break
			here = _within(here, hip[i], far, may)
		elif z[0][1] < n - 1 and i >= z[0][1] - 1: here = _within(here, hip[i], far, SWING[0][1] + (0.010 if i == z[0][1] else 0.020))
		elif z[0][0] > 0 and i <= z[0][0] + 3 + _roll(stands, z[0], k): here = _within(here, hip[i], far, lerpf(0.990, 1.030, smoothstep(1.0, 4.0 + _roll(stands, z[0], k), i - z[0][0])))          # coming down and leaving, the foot rather is a little off the floor than the leg pulled straight; it settles over some frames (at once it fell 2 cm, and the knee leapt by 5)
		var low: float = here.y + (M.rx(deg) * ball).y          # the ball of the foot does not go through the floor
		if low < 0.0: here.y -= low
		feet[i][foot] = [here.x, here.y, here.z]; feet[i]["fpitch_" + k] = deg
	for turn in 2:          # the foot gathers speed as it leaves instead of darting off: the way through the air, from the last frame on the toes to the landing, is evened out
		var was := range(n).map(func(i: int) -> PackedFloat64Array: return PackedFloat64Array(feet[i][foot] + [feet[i]["fpitch_" + k]]))
		for i in range(1, n - 1):
			if stands.any(func(z: Array) -> bool: return i >= z[0] and i <= z[1] - (1 if z[1] < n - 1 else 0)): continue
			var on := PackedFloat64Array(); for c in 4: on.append(was[i][c] * 0.5 + (was[i - 1][c] + was[i + 1][c]) * 0.25)
			on[1] = maxf(on[1], -(M.rx(on[3]) * ball).y); feet[i][foot] = [on[0], on[1], on[2]]; feet[i]["fpitch_" + k] = on[3]

	for q: Array in stands:          # and so does the knee: about the frame in which the foot leaves, the leg grows shorter evenly (it went from standing on the toes to swinging in two pushes with a halt between them)
		var b: int = q[1]
		if b >= n - 1 or b < 1: continue
		for turn in 2:
			var long := range(n).map(func(i: int) -> float: return _v(feet[i][foot]).distance_to(hip[i]))
			for i in range(maxi(1, b - 2), mini(n - 1, b + 3)):
				var to: Vector3 = hip[i] + (_v(feet[i][foot]) - hip[i]) * ((long[i] * 0.5 + (long[i - 1] + long[i + 1]) * 0.25) / long[i]); to.y = maxf(to.y, -(M.rx(feet[i]["fpitch_" + k]) * ball).y); feet[i][foot] = [to.x, to.y, to.z]

const DIPS := 0.035          # m the hips come down at once for a foot that would hang over the floor
func _dip(rows: Array, need: PackedFloat64Array) -> void:
	var n := rows.size(); var most := 0.0; var wide := []
	for i in n:
		var b := 0.0
		for j in range(maxi(0, i - 2), mini(n, i + 3)): b = maxf(b, minf(need[j], DIPS / s))
		wide.append(b); most = maxf(most, b)
	if most * s < 0.002: return
	for i in n:
		var sum := 0.0; var all := 0.0
		for j in range(i - 6, i + 7): var g := exp(-0.5 * ((j - i) / 2.2) ** 2); sum += g * float(wide[clampi(j, 0, n - 1)]); all += g
		rows[i][1] -= sum / all

## Both feet roll, the body comes down by what kept the lower one off the floor, and they roll again from there: a heel that need not rise so far, a leg that need not be let go of. In every frame one of them is on the floor. (Not of somebody
## who runs.) What is left then goes the last bit down by itself.
func _settled(rows: Array, feet: Array) -> void:
	var n := rows.size(); var flat := feet.map(func(f: Dictionary) -> Dictionary: return f.duplicate(true)); var over := {}; var need := PackedFloat64Array(); var held := []; var long := {}
	for k: String in ["l", "r"]: var side := "Left" if k == "l" else "Right"; long[k] = _bone(side + "UpLeg", side + "Leg") + _bone(side + "Leg", side + "Foot")
	for go in 3:
		if go > 0: for i in n: feet[i] = flat[i].duplicate(true)
		for k: String in ["l", "r"]: _rolled(k, rows, feet)
		over = _above(feet)
		if over.is_empty(): return
		need = PackedFloat64Array(); need.resize(n); held = []; var most := 0.0
		for i in n:
			var u := maxi(0, i - 4); var w := mini(n - 1, i + 4); var at := _points(rows[i], feet[i]); var lack := {}
			for k: String in ["l", "r"]:          # how far the hips are too high for it: it hangs over the floor, or the leg would not reach it
				var foot := _v(feet[i]["foot_" + k]); var hip: Vector3 = at[k + "_hip"]; lack[k] = maxf(over[k][i], hip.y - foot.y + over[k][i] - sqrt(maxf(0.0, (long[k] * 0.994) ** 2 - Vector2(hip.x - foot.x, hip.z - foot.z).length_squared())))
			var k := "l" if lack.l < lack.r else "r"; held.append(k)
			if lack[k] * s > 0.003 and Vector2(rows[w][0] - rows[u][0], rows[w][2] - rows[u][2]).length() * s * 24.0 / maxi(1, w - u) < RUNS: need[i] = lack[k] - 0.002 / s; most = maxf(most, need[i])
		if most * s < 0.003: return
		if go < 2: _dip(rows, need)
	for k: String in ["l", "r"]:          # (it goes down to it and comes away again over some frames, and no further than the leg goes without snapping straight)
		var by := range(n).map(func(i: int) -> float: return minf(need[i], GROUNDS / s) if held[i] == k else 0.0)
		for i in n:
			var most := 0.0
			for j in range(maxi(0, i - 4), mini(n, i + 5)): most = maxf(most, by[j] * (1.0 - smoothstep(0.0, 5.0, absf(j - i))))
			var hip: Vector3 = _points(rows[i], feet[i])[k + "_hip"]; var foot := _v(feet[i]["foot_" + k]); var room: float = (long[k] * 0.986) ** 2 - Vector2(hip.x - foot.x, hip.z - foot.z).length_squared()
			feet[i]["foot_" + k][1] -= clampf(minf(most, over[k][i]), 0.0, maxf(0.0, foot.y - hip.y + sqrt(maxf(0.0, room))))
const GROUNDS := 0.05          # m a foot is brought down so at most
## How high the lower one of toes and heel is over the floor, each foot, each frame.
func _above(feet: Array) -> Dictionary:
	var out := {}; var sole: Array = sk.sole_heel()
	for k: String in ["l", "r"]:
		var side := "Left" if k == "l" else "Right"; var ank: Array = sk.rest64[sk.index[side + "Foot"]]; var toe: Array = sk.rest64[sk.index[side + "ToeBase"]]; var at := PackedFloat64Array()
		for f: Dictionary in feet:
			if not f.has("foot_" + k): return {}
			var R := M.rx(float(f.get("fpitch_" + k, 0.0))); at.append(f["foot_" + k][1] + minf((R * Vector3(0.0, -ank[1], toe[2] - ank[2])).y, (R * Vector3(0.0, sole[1] - ank[1], -sole[0])).y))
		out[k] = at
	return out

## A foot drawn softly towards the hip, so that the leg is no longer than `may` of its full length.
func _within(foot: Vector3, hip: Vector3, far: float, may: float) -> Vector3:
	var long := foot.distance_to(hip) / far; return hip + (foot - hip) * ((may - 0.010 * log(1.0 + exp((may - long) / 0.010))) / long)

## Which way each knee points: hip and foot stand, so the knee lies on a circle round the line between them; it goes to where the picture shows it, held to straight ahead.
const POLE_NEAR := 0.02      # rig m beside the picture's knee that weighs as much as ...
const KNEE_STAYS := 0.08     # m: the size of a move of a sitting knee that is halved
const POLE_TURN := 45.0      # ... this many degrees off straight ahead
func _poles(p: Dictionary, k: String, f0: int, n: int, rows: Array, feet: Array, keys: Array, cams: Array) -> void:
	var px: Array = p.get("px", {}).get(k + "_knee", []); var side: String = {"l": "Left", "r": "Right"}[k]; var thigh := _bone(side + "UpLeg", side + "Leg"); var shin := _bone(side + "Leg", side + "Foot"); var got := []; var any := false
	for i in n:
		got.append(null); var v: Variant = _joint(p, k + "_knee", f0 + i, FAINT)
		if v == null or i >= cams.size() or f0 + i >= px.size() or px[f0 + i] == null or not feet[i].has("foot_" + k): continue
		var e := _circle(k, rows[i], feet[i], thigh, shin)
		if e.is_empty() or e.r < 0.01: continue
		var cam: Dictionary = cams[i]; var pos := Vector3(cam.pos[0], cam.pos[1], cam.pos[2]); var view := (Basis.looking_at(Vector3(cam.aim[0], cam.aim[1], cam.aim[2]) - pos) * Basis(Vector3.BACK, deg_to_rad(cam.get("roll", 0.0)))).transposed(); var lens: float = cam.mm / 36.0 * 1280.0
		var at := Vector2(px[f0 + i][0] - 640.0, 360.0 - px[f0 + i][1]) / lens; var best := INF; var turn := 0.0; var trust := minf(v[1] / 0.5, 1.0)
		for d in range(-80, 81, 4):
			var q: Vector3 = view * (e.c + (e.x * cos(deg_to_rad(d)) + e.y * sin(deg_to_rad(d))) * e.r - pos / s)
			if q.z > -0.05: continue
			var cost := ((Vector2(q.x, q.y) + at * q.z).length() / POLE_NEAR) ** 2 * trust + (d / POLE_TURN) ** 2
			if cost < best: best = cost; turn = d
		got[i] = [turn, trust * e.r]; any = true
	if not any: return
	var soft := []          # a weighted Gaussian: a bent leg says more about its knee than a straight one
	for i in n:
		var sum := 0.0; var w := 0.0
		for j in range(maxi(0, i - 8), mini(n, i + 9)):
			if got[j] == null: continue
			var g: float = exp(-0.5 * ((j - i) / 3.0) ** 2) * got[j][1]; sum += got[j][0] * g; w += g
		soft.append(PackedFloat64Array([sum / w]) if w > 1e-5 else null)
	soft = _filled(soft)
	if sitting:          # who sits keeps the knees: what the reading of a small far figure does between frames lifted one thigh after the other by 15 cm. A knee that really goes somewhere goes further than that
		soft = _soft(soft, 5.0); var all := soft.map(func(v: PackedFloat64Array) -> float: return v[0]); all.sort(); var mid: float = all[all.size() / 2]
		for i in n:
			var e := _circle(k, rows[i], feet[i], thigh, shin); var d: float = soft[i][0] - mid; var least := rad_to_deg(KNEE_STAYS / s / maxf(0.05, e.get("r", 0.2))); soft[i] = PackedFloat64Array([mid + d * d * d / (d * d + least * least) if d != 0.0 else mid])
	for i in n:
		var e := _circle(k, rows[i], feet[i], thigh, shin)
		if e.is_empty(): continue
		var d: Vector3 = (e.B as Basis).transposed() * (e.x * cos(deg_to_rad(soft[i][0])) + e.y * sin(deg_to_rad(soft[i][0]))); keys[i].set["knee_" + k] = [d.x, d.y, d.z]

## The circle a knee can lie on: c its middle, r its radius, x the way straight ahead, y across toward the person's left, B the body's frame; {} when the foot has no place.
func _circle(k: String, row: PackedFloat64Array, legs: Dictionary, thigh: float, shin: float) -> Dictionary:
	if not legs.has("foot_" + k): return {}
	var hip: Vector3 = _points(row, legs)[k + "_hip"]; var way := _v(legs["foot_" + k]) - hip; var far := clampf(way.length(), absf(thigh - shin) + 0.01, thigh + shin); var axis := way.normalized(); var tilt: Variant = Pose.tilt_frame(row[3], row[TRUNK.find("pitch")], row[TRUNK.find("roll")]); var B: Basis = tilt.R if tilt != null else M.ry(row[3])
	var along := (thigh * thigh - shin * shin + far * far) / (2.0 * far); var x := B.z - axis * B.z.dot(axis)
	if x.length() < 0.15: x = B.y - axis * B.y.dot(axis)
	x = x.normalized(); var y := x.cross(-axis).normalized()
	if y.dot(B.x) < 0.0: y = -y
	return {"c": hip + axis * along, "r": sqrt(maxf(0.0, thigh * thigh - along * along)), "x": x, "y": y, "B": B}

## A first guess from the shoulders: where the body is and which way it faces.
static func _place(x: PackedFloat64Array, want: Dictionary) -> void:
	if want.has("l_shoulder") and want.has("r_shoulder"):
		var l: Vector3 = want.l_shoulder[0]; var r: Vector3 = want.r_shoulder[0]; x[0] = (l.x + r.x) * 0.5; x[2] = (l.z + r.z) * 0.5; x[3] = rad_to_deg(atan2(r.z - l.z, l.x - r.x)); return
	for n: String in ["head", "eyes"]:
		if want.has(n): x[0] = want[n][0].x; x[2] = want[n][0].z; return

## yaw + toward the person's left, pitch + down, roll + toward the left shoulder (degrees, world).
static func head_basis(turn: Array) -> Basis: return M.ry(turn[0]) * M.rx(turn[1]) * M.rz(-turn[2])

## Frames nobody saw take the nearest seen one, or run between the two on either side.
static func _filled(rows: Array) -> Array:
	var out := rows.duplicate(); var have := range(rows.size()).filter(func(i: int) -> bool: return rows[i] != null)
	for i in rows.size():
		if rows[i] != null: continue
		var a := -1; var b := -1
		for j: int in have:
			if j < i: a = j
			elif b < 0: b = j
		if a < 0 or b < 0: out[i] = rows[maxi(a, b)]; continue
		var t := float(i - a) / (b - a); t = t * t * (3.0 - 2.0 * t); var r := PackedFloat64Array()
		for k in rows[a].size(): r.append(lerpf(rows[a][k], rows[b][k], t))
		out[i] = r
	return out

## The tremble goes, a step's bounce stays: what the Gaussian took away is smoothed itself and given back (2 g - g g). At width 1.2 a move of 12 frames keeps 97 of 100 parts, one of 3 frames 8.
static func _fair(rows: Array, width: float) -> Array:
	var once := _soft(rows, width); var twice := _soft(once, width); var out := []
	for i in rows.size():
		var r := PackedFloat64Array(); r.resize(rows[0].size())
		for k in r.size(): r[k] = 2.0 * once[i][k] - twice[i][k]
		out.append(r)
	return out

## A light Gaussian over the frames of the shot (width in frames), a straight line fitted under it, so that the ends do not lag.
static func _soft(rows: Array, width: float) -> Array:
	if width <= 0.0 or rows.size() < 3: return rows
	var out := []; var reach := int(ceil(width * 2.5)); var size: int = rows[0].size()
	for i in rows.size():
		var s0 := 0.0; var s1 := 0.0; var s2 := 0.0; var a := PackedFloat64Array(); var b := PackedFloat64Array(); a.resize(size); b.resize(size)
		for d in range(-reach, reach + 1):
			var j := i + d
			if j < 0 or j >= rows.size(): continue
			var w := exp(-0.5 * (d / width) ** 2); s0 += w; s1 += w * d; s2 += w * d * d
			for k in size: a[k] += rows[j][k] * w; b[k] += rows[j][k] * w * d
		var det := s0 * s2 - s1 * s1; var r := PackedFloat64Array(); r.resize(size)
		for k in size: r[k] = (a[k] * s2 - b[k] * s1) / det
		out.append(r)
	return out

## A joint over the shot without the frames that jump away from the frames around them (more than 9 cm off the middle of 13 frames).
## Readings that lead to the others without a gap in the picture (12 cm a frame, 30 where both are read well) are a quick movement, not a jump, however far they are.
func _steady(p: Dictionary, name: String, f0: int, n: int, cams := []) -> Array:
	var raw := []; var out := []
	for i in n: raw.append(_joint(p, name, f0 + i, FAINT))
	if not raw.any(func(v: Variant) -> bool: return v != null and v[1] >= SEEN): raw.fill(null)      # never read well in this shot: a guess
	var run := []; var size := {}
	for i in n:
		run.append(-1)
		if raw[i] == null: continue
		run[i] = i
		if i > 0 and raw[i - 1] != null and i < cams.size():
			var d: Vector3 = raw[i][0] - raw[i - 1][0]; var c: Array = cams[i].pos; var ray: Vector3 = (raw[i][0] - Vector3(c[0], c[1], c[2]) / s).normalized()
			if (d - ray * d.dot(ray)).length() * s < (0.30 if minf(raw[i][1], raw[i - 1][1]) > 0.65 else 0.12): run[i] = run[i - 1]
		size[run[i]] = size.get(run[i], 0) + 1
	for i in n:
		out.append(raw[i])
		if raw[i] == null: continue
		var c := [[], [], []]
		for j in range(maxi(0, i - 6), mini(n, i + 7)): if raw[j] != null: for q in 3: c[q].append(raw[j][0][q])
		if c[0].size() < 5: out[i] = null if i > 0 and i < n - 1 and c[0].size() < 3 else raw[i]; continue
		for q in 3: c[q].sort()
		var m: int = c[0].size() / 2
		if Vector3(c[0][m], c[1][m], c[2][m]).distance_to(raw[i][0]) * s > 0.09 and _near(raw, i, 2) > 0.05 / s and size[run[i]] < 12: out[i] = null
	return out

## How far back a hand is, is what one lens tells worst: a hand that goes over its own shoulder can be read 43 cm behind it, in the face of whoever stands there. A level arm does not go far behind the shoulders, one that hangs goes
## further. A hand that was read farther back than that comes along the lens's own ray, so that the picture stays, to the nearest place where a shoulder lets it be; and one that would be in somebody else comes out of them along the same ray, to the side
## on which its owner stands (opts.others: for every frame of the shot [[from, to, radius], ...], m). Seen from the side the picture itself shows how far back it is: there it stays.
const BACK := [0.20, 0.62]      # of the way from the shoulder to the wrist: so much of it goes behind the shoulders at most, of a level arm and of one that hangs
const SLOPES := [0.30, 0.55]    # how much the lens looks along the way the chest faces: under the first it sees the hand from the side
const OFF_OTHERS := 0.10        # m a wrist stays off the bodies of others: the palm is beyond it
static func _behind(d: Vector3, fw: Vector3) -> float: return -d.dot(fw) - lerpf(BACK[0], BACK[1], smoothstep(0.0, 0.75, -d.y / maxf(d.length(), 0.01))) * d.length()      # how much too far behind the shoulder a wrist is
func _forward(side: String, data: Array, rows: Array, feet: Array, opts: Dictionary) -> Array:
	if not opts.has("cams"): return data
	var far := (_bone(side + "Arm", side + "ForeArm") + _bone(side + "ForeArm", side + "Hand")) * 0.985; var need := []; var most := 0.0; var others: Array = opts.get("others", [])
	for i in data.size():
		var P: PackedVector3Array = _points(rows[i], feet[i]).state.P; var sh := P[sk.index[side + "Arm"]]; var fw := (P[sk.index.LeftArm] - P[sk.index.RightArm]).cross(Vector3.UP).normalized(); var w := Vector3(data[i][0], data[i][1], data[i][2])
		var c: Array = opts.cams[i].pos; var lens := Vector3(c[0], c[1], c[2]) / s; var ray := (lens - w).normalized(); var go := 0.0; var see := ray.dot(fw); var share := smoothstep(SLOPES[0], SLOPES[1], absf(see))
		if share > 0.0 and _behind(w - sh, fw) > 0.0:
			var least := INF; var best := 0.0
			for t in 90:
				var q := w + ray * (0.01 * t * signf(see)); var cost := maxf(0.0, _behind(q - sh, fw)) + 2.0 * maxf(0.0, q.distance_to(sh) - far)
				if cost < least - 1e-4: least = cost; best = 0.01 * t
				if cost <= 0.0: break
			go = best * signf(see) * share
		for o: Array in others[i] if i < others.size() else []:
			var a: Vector3 = o[0] / s; var ab: Vector3 = o[1] / s - a; var clear: float = (o[2] + OFF_OTHERS) / s; var to := 1.0 if (lens - a - ab * 0.5).length() > (lens - sh).length() else -1.0; var least := INF; var best := 0.0
			for t in 60:
				var q := w + ray * (go + 0.01 * t * to); var cost := maxf(0.0, clear - q.distance_to(a + ab * clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0))) + 2.0 * maxf(0.0, q.distance_to(sh) - maxf(far, w.distance_to(sh)))
				if cost < least - 1e-4: least = cost; best = 0.01 * t
				if cost <= 0.0: break
			go += best * to
		need.append(PackedFloat64Array([go, ray.x, ray.y, ray.z])); most = maxf(most, absf(go))
	if most * s < 0.005: return data
	need = _soft(need, 3.0)
	for i in data.size(): for q in 3: data[i][q] += need[i][0] * need[i][1 + q]
	return data

## A wrist read inside its own body (our limbs are not as thick as theirs, and depth is read worst) comes out along the lens's own ray: in the picture it stays where it was.
func _outside(data: Array, rows: Array, feet: Array, opts: Dictionary) -> Array:
	var B: Variant = Body.wrist_body(sk)
	if B == null or not opts.has("cams"): return data
	var need := []
	for i in data.size():
		var st: Sk.State = _points(rows[i], feet[i]).state; var w := Vector3(data[i][0], data[i][1], data[i][2]); var c: Array = opts.cams[i].pos; var ray := (Vector3(c[0], c[1], c[2]) / s - w).normalized(); var t := 0.0; var best := 0.0; var most := -INF
		while t <= 0.14:
			var d: float = Body.body_distance(B.body, st, w + ray * t, B.skip).x
			if d > most + 0.002: most = d; best = t
			if d >= 0.024: break
			t += 0.01
		need.append(PackedFloat64Array([best, ray.x, ray.y, ray.z]))
	need = _soft(need, 3.0)
	for i in data.size(): for q in 3: data[i][q] += need[i][0] * need[i][1 + q]
	return data

## A jump between two frames that both sides move slowly round is no movement but a change of reading (a joint comes out of hiding): it is spread over the frames about it.
func _healed(rows: Array) -> Array:
	const WIDE := 7
	for i in range(1, rows.size()):
		var jump := Vector3(rows[i][0] - rows[i - 1][0], rows[i][1] - rows[i - 1][1], rows[i][2] - rows[i - 1][2]); var usual := 0.0
		for j: int in [i - 2, i - 1, i + 1, i + 2]: if j > 0 and j < rows.size(): usual = maxf(usual, Vector3(rows[j][0] - rows[j - 1][0], rows[j][1] - rows[j - 1][1], rows[j][2] - rows[j - 1][2]).length())
		if jump.length() * s < 0.03 or jump.length() < 3.0 * usual: continue
		var d := PackedFloat64Array(); for q: int in rows[i].size(): d.append(rows[i][q] - rows[i - 1][q])
		for j in range(maxi(0, i - WIDE), mini(rows.size(), i + WIDE)):
			var u := (j - i + 0.5) / WIDE; var part := (0.5 - 0.5 * smoothstep(0.0, 1.0, absf(u))) * (1.0 if j < i else -1.0)
			for q: int in d.size(): rows[j][q] += d[q] * part
	return rows

## How far the joint is from the straight line between its neighbours `d` frames before and after.
static func _near(raw: Array, i: int, d: int) -> float:
	var a: Variant = raw[maxi(0, i - d)]; var b: Variant = raw[mini(raw.size() - 1, i + d)]
	return INF if a == null or b == null else ((a[0] + b[0]) * 0.5).distance_to(raw[i][0])

## The first and the last frame of a shot have nobody beyond them to tell a misread wrist from a quick one: they go on from the two beside them, and what lies further off that way than 2 cm counts less and less (4 at most).
func _ends(data: Array) -> void:
	var n := data.size()
	if n < 5: return
	for e: Array in [[n - 1, n - 2, n - 3], [0, 1, 2]]:
		var at: PackedFloat64Array = data[e[0]]; var a: PackedFloat64Array = data[e[1]]; var b: PackedFloat64Array = data[e[2]]; var on := Vector3(2.0 * a[0] - b[0], 2.0 * a[1] - b[1], 2.0 * a[2] - b[2]); var d := Vector3(at[0], at[1], at[2]) - on; var far := d.length() * s
		if far > 0.02: var to := on + d * ((0.02 + 0.02 * (1.0 - exp((0.02 - far) / 0.02))) / far); at[0] = to.x; at[1] = to.y; at[2] = to.z; data[e[0]] = at

## Half a centimetre at the wrist of a nearly straight arm throws its elbow three to five to the side. So not the wrist's place but the bend of the elbow is kept quiet: a tremble of less than STILL degrees
## about its smooth course goes, a real move stays (as in calm.gd), and no arm is straighter than STRAIGHT. The hand moves a little along the line to the shoulder.
const STILL := 11.0
const STRAIGHT := 173.0
func _steady_bend(side: String, data: Array, rows: Array, feet: Array) -> void:
	var a := _bone(side + "Arm", side + "ForeArm"); var b := _bone(side + "ForeArm", side + "Hand"); var bends := []; var from := PackedVector3Array()
	for i in data.size():
		var sh: Vector3 = _points(rows[i], feet[i])[("l" if side == "Left" else "r") + "_shoulder"]; from.append(sh); var r := Vector3(data[i][0], data[i][1], data[i][2]).distance_to(sh)
		bends.append(PackedFloat64Array([rad_to_deg(acos(clampf((a * a + b * b - r * r) / (2.0 * a * b), -1.0, 1.0)))]))
	var soft := _soft(bends, 3.0); var quiet := []
	for i in data.size():
		var s0: float = soft[i][0]; var d: float = bends[i][0] - s0; var least := STILL * smoothstep(120.0, 150.0, s0); quiet.append(PackedFloat64Array([minf(STRAIGHT, s0 + (d * d * d / (d * d + least * least) if least > 0.0 else d))]))
	quiet = _soft(quiet, 0.8)
	for i in data.size():
		var on: float = minf(STRAIGHT, quiet[i][0])
		if absf(on - bends[i][0]) < 0.01: continue
		var to := Vector3(data[i][0], data[i][1], data[i][2]) - from[i]
		if to.length() < 0.01: continue
		var at := from[i] + to.normalized() * sqrt(a * a + b * b - 2.0 * a * b * cos(deg_to_rad(on)))
		for q in 3: data[i][q] = at[q]

## The arm of side k where the footage shows it: the wrist's place, the elbow's direction, the hand's turn and the fingers' curl. A wrist that
## hides keeps the direction its forearm had (in the body's frame), or hangs; an arm nobody saw hangs by itself.
## Where an elbow points is an angle about the line from the shoulder to the wrist. Averaged as a direction it goes through nothing when the arm swings past the body, and the elbow turns over between two frames; so the
## last smoothing is that of the angle, and the more an arm is bent the more it says about it.
func _turned(side: String, data: Array, rows: Array, feet: Array) -> void:
	var a := _bone(side + "Arm", side + "ForeArm"); var b := _bone(side + "ForeArm", side + "Hand"); var n := data.size(); var axes := PackedVector3Array(); var ways := PackedVector3Array(); var sure := PackedFloat64Array(); var angle := PackedFloat64Array()
	for i in n:
		var sh: Vector3 = _points(rows[i], feet[i]).state.P[sk.index[side + "Arm"]]; var to := Vector3(data[i][0], data[i][1], data[i][2]) - sh; var axis := to.normalized(); var pole := M.ry(rows[i][3]) * Vector3(data[i][3], data[i][4], data[i][5]); var way := pole - axis * pole.dot(axis)
		if to.length() < 0.01 or way.length() < 0.001: return          # (nothing to turn about)
		var c := clampf((a * a + to.length_squared() - b * b) / (2.0 * a * to.length()), -1.0, 1.0); var out := a * sqrt(1.0 - c * c); axes.append(axis); ways.append(way.normalized()); sure.append(out * out + 0.0004)
		if i == 0: angle.append(0.0); continue
		var before := _carried(ways[i - 1], axes[i - 1], axis); angle.append(angle[i - 1] + before.signed_angle_to(ways[i], axis))
	var zero := ways[0]
	for i in n:
		if i > 0: zero = _carried(zero, axes[i - 1], axes[i])
		var sum := 0.0; var all := 0.0
		for j in range(maxi(0, i - 7), mini(n, i + 8)): var g := exp(-0.5 * ((j - i) / 2.5) ** 2) * sure[j]; sum += g * angle[j]; all += g
		var way := M.ry(rows[i][3]).transposed() * zero.rotated(axes[i], sum / all)
		for q in 3: data[i][3 + q] = way[q]
## The way a forearm points in the frames nobody read it: held before the first and after the last, and between two it swings from one to the other, in front of the body when they are nearly opposite. (Laid straight between
## them it shrinks to nothing on the way from up to down, and turns over in one frame.)
static func _swung(ways: Array) -> Array:
	var out := []; var last := -1; var at := func(i: int) -> Vector3: return Vector3(ways[i][0], ways[i][1], ways[i][2]).normalized()
	for i in ways.size():
		if ways[i] == null: out.append(null); continue
		var b: Vector3 = at.call(i)
		for g in range(last + 1, i):
			var way := b
			if last >= 0:
				var a: Vector3 = at.call(last); var u := float(g - last) / (i - last); var apart := a.angle_to(b)
				if apart < 2.6: way = a.slerp(b, u) if apart > 0.001 else b
				else: var mid := (a + b + Vector3(0, 0, 1)).normalized(); way = a.slerp(mid, u * 2.0) if u < 0.5 else mid.slerp(b, u * 2.0 - 1.0)
			out[g] = PackedFloat64Array([way.x, way.y, way.z])
		out.append(PackedFloat64Array([b.x, b.y, b.z])); last = i
	if last >= 0: for g in range(last + 1, ways.size()): out[g] = out[last].duplicate()
	return out
## Where the elbow of an arm at ease points (body frame, across the arm): back and out when it hangs, down and out when it reaches forward. A fixed direction would lie along the arm somewhere, and there the elbow turns over.
static func _easy_side(axis: Vector3, sg: float) -> Vector3:
	var w := Quaternion(Vector3.DOWN, axis) * Vector3(sg * 0.7071, 0.0, -0.7071) if axis.y < 0.999 else Vector3(sg * 0.7071, 0.0, 0.7071); w += Vector3(0.0, -0.7, 0.0); w -= axis * w.dot(axis); return w.normalized()
## A direction across `from` goes along as `from` turns to `to` the short way.
static func _carried(v: Vector3, from: Vector3, to: Vector3) -> Vector3:
	var w := Quaternion(from, to) * v; w -= to * w.dot(to); return w.normalized()

func _arm(p: Dictionary, k: String, f0: int, n: int, rows: Array, feet: Array, keys: Array, opts: Dictionary) -> void:
	var side: String = {"l": "Left", "r": "Right"}[k]; var sg := 1.0 if k == "l" else -1.0; var data := []; var seen := []; var fore := []; var long := _bone(side + "ForeArm", side + "Hand"); var wrists := _steady(p, k + "_wrist", f0, n, opts.get("cams", [])); var joints := _steady(p, k + "_elbow", f0, n, opts.get("cams", []))
	if moved.has(k): for i in n: for v: Array in [wrists, joints]: if v[i] != null: v[i] = [v[i][0] + moved[k][i], v[i][1]]
	for i in n:
		var w: Variant = wrists[i]; var e: Variant = joints[i]
		if w != null and e != null: var d: Vector3 = M.ry(rows[i][3]).transposed() * (w[0] - e[0]).normalized(); fore.append(PackedFloat64Array([d.x, d.y, d.z]))
		else: fore.append(null)
	var known := fore.any(func(d: Variant) -> bool: return d != null)
	if known: fore = _swung(fore)
	var poles := []
	for i in n:
		poles.append(null); var w: Variant = wrists[i]; var e: Variant = joints[i]
		if w == null and e != null: var d := Vector3(sg * -0.05, -1.0, 0.22) if not known else Vector3(fore[i][0], fore[i][1], fore[i][2]); w = [e[0] + M.ry(rows[i][3]) * d.normalized() * long, e[1]]
		if w == null: data.append(null); continue
		seen.append(i); var st: Sk.State = _points(rows[i], feet[i]).state; var sh: Vector3 = st.P[sk.index[side + "Arm"]]; var axis: Vector3 = (w[0] - sh).normalized(); var easy := _easy_side(M.ry(rows[i][3]).transposed() * axis, sg); var pole := easy
		if e != null:
			var d: Vector3 = e[0] - sh; d -= axis * d.dot(axis)
			if d.length() > 0.012: pole = pole.normalized().lerp((M.ry(rows[i][3]).transposed() * d).normalized(), smoothstep(0.15, 0.45, e[1]) * smoothstep(0.02, 0.08, d.length()))      # a nearly straight arm says nothing of where its elbow points
			poles[i] = PackedFloat64Array([pole.x, pole.y, pole.z])
		data.append(PackedFloat64Array([w[0].x, w[0].y, w[0].z, easy.x, easy.y, easy.z]))
	if seen.is_empty():
		if not opts.has("seat"): return
		for i in n: data[i] = PackedFloat64Array([0.0, 0.0, 0.0, sg * 0.35, -1.0, -0.35])
	if poles.any(func(v: Variant) -> bool: return v != null):          # an elbow hidden for some frames points where it pointed before and after
		poles = _filled(poles)          # (rows may be shared from here on: read them, never write into them)
		for i in n: if data[i] != null: for q in 3: data[i][3 + q] = poles[i][q]
	data = _outside(_forward(side, _healed(_filled(data).map(func(d: PackedFloat64Array) -> PackedFloat64Array: return d.duplicate())), rows, feet, opts), rows, feet, opts); var bend := _soft(data, 3.0); data = _fair(data, opts.get("soft", 1.2))
	for i in n: for q: int in [3, 4, 5]: data[i][q] = bend[i][q]      # where the elbow points is read less surely than where the wrist is
	_ends(data)
	_steady_bend(side, data, rows, feet); _turned(side, data, rows, feet)
	var gaps := range(n).map(func(i: int) -> int: return seen.reduce(func(m: int, q: int) -> int: return mini(m, absi(q - i)), n))
	var upper := _bone(side + "Arm", side + "ForeArm"); var fore_ := long
	for i in n:          # a hand nobody sees goes round the shoulder (never straight past it: the elbow would turn over) to where it rests: a hanging arm's place, or the lap
		var u := smoothstep(0.0, 14.0, gaps[i] - 2.0)
		if u <= 0.0: continue
		var st: Sk.State = _points(rows[i], feet[i]).state; var sh: Vector3 = st.P[sk.index[side + "Arm"]]; var to: Vector3 = st.P[sk.index[side + "Hand"]]
		if opts.has("seat"): to = (st.P[sk.index[side + "UpLeg"]] as Vector3).lerp(st.P[sk.index[side + "Leg"]], 0.60) + Vector3(0, 0.095 / s, 0) + M.ry(rows[i][3]) * Vector3(sg * 0.01, 0, 0)
		var a := Vector3(data[i][0], data[i][1], data[i][2]) - sh; var b := to - sh; var turn := M.ry(rows[i][3]).transposed(); var c := turn * b; var way := _easy_side(c.normalized(), sg)
		if u < 1.0 and a.length() > 1e-4:          # (as an arm does it: the upper arm goes down from the shoulder and the forearm about the elbow, each its own way. The hand led straight there stretched the arm at once, and went down in a wide arc past whoever stood beside)
			var from := turn * a; var read := Vector3(data[i][3], data[i][4], data[i][5]); var held := _bent(from, read if (read - from.normalized() * read.dot(from.normalized())).length() > 1e-3 else _easy_side(from.normalized(), sg), upper, fore_); var rest := _bent(c, way, upper, fore_)
			var one := _between(held, rest, u) * upper; var two := _between((from - held * upper).normalized(), (c - rest * upper).normalized(), u) * fore_; c = one + two; var axis := c.normalized(); var side_ := one - axis * one.dot(axis); if side_.length() > 1e-3: way = side_.normalized()
		c = turn.transposed() * c
		for q in 3: data[i][q] = sh[q] + c[q]; data[i][3 + q] = way[q]
	var hand := _hand_turns(p, k, f0, n, rows, feet, data, opts)
	for i in n:          # an arm once seen reaches for its place all through, also where it hangs: a reaching elbow bends ten degrees at least, a hanging one may be straight, and going over from one to the other was a leap of 5 cm
		var set: Dictionary = keys[i].set; var d: PackedFloat64Array = data[i]; set["armw_" + k] = 1.0; set["hand_" + k] = [d[0], d[1], d[2]]; set["elbow_" + k] = [d[3], d[4], d[5]]
		if hand.size(): set["wtwist_" + k] = hand[i][0]; set["wflex_" + k] = hand[i][1]; set["fingers_" + k] = {"flat": hand[i][2], "rest": hand[i][3], "fist": hand[i][4]}

## Which way the upper arm points when the wrist is at `to` from the shoulder and the elbow points to `side_`.
static func _bent(to: Vector3, side_: Vector3, upper: float, fore: float) -> Vector3:
	var far := clampf(to.length(), absf(upper - fore) + 1e-3, upper + fore - 1e-4); var axis := to.normalized(); var out := (side_ - axis * side_.dot(axis)).normalized(); var c := clampf((upper * upper + far * far - fore * fore) / (2.0 * upper * far), -1.0, 1.0); return axis * c + out * sqrt(1.0 - c * c)
## A direction on its way from a to b: the short way, and in front of the body where that would be past it.
static func _between(a: Vector3, b: Vector3, u: float) -> Vector3:
	var mid := (a + b + Vector3(0, 0, 1.2) * smoothstep(1.6, 2.6, a.angle_to(b))).normalized(); return _slid(_slid(a, mid, u), _slid(mid, b, u), u)
static func _slid(a: Vector3, b: Vector3, u: float) -> Vector3: return a.slerp(b, u) if a.angle_to(b) > 1e-3 else b

## Wrist twist and flex and the share of flat, relaxed and closed fingers, so that our hand covers the picture places of the hand's 21 points
## (person.l_fingers_px, r_fingers_px: [u, v] a point; opts.cams: the camera of every frame of the shot). A hand nobody read hangs easy, half closed.
const LOOSE := [0.0, 6.0, 0.0, 1.0, 0.0]
const CURLS := [0.0, 0.25, 0.5, 0.75, 1.0]
const HAND := [["Index", 5], ["Middle", 9], ["Ring", 13], ["Pinky", 17], ["Thumb", 1]]
## Flat, half way at rest, fist.
static func _shares(c: float) -> Dictionary: return {"flat": maxf(0.0, 1.0 - 2.0 * c), "rest": 1.0 - absf(2.0 * c - 1.0), "fist": maxf(0.0, 2.0 * c - 1.0)}

func _hand_turns(p: Dictionary, k: String, f0: int, n: int, rows: Array, feet: Array, data: Array, opts: Dictionary) -> Array:
	var pts: Array = p.get(k + "_fingers_px", []); var cams: Array = opts.get("cams", []); var side: String = {"l": "Left", "r": "Right"}[k]; var read := []; var last: Variant = null; var hd: int = sk.index[side + "Hand"]; var ids := []
	for h: Array in HAND: for j in 4: if h[0] != "Thumb" or j > 0: ids.append([sk.index["%sHand%s%d" % [side, h[0], j + 1]], h[1] + j, (0.25 if h[0] == "Thumb" else [1.0, 0.8, 0.5, 0.7][j])])
	for i in n:
		var h: Variant = pts[f0 + i] if f0 + i < pts.size() and i < cams.size() else null
		if h == null: read.append(null); continue
		var c := _with(rows[i], feet[i]); var d: PackedFloat64Array = data[i]; c["armw_" + k] = 1.0; c["hand_" + k] = [d[0], d[1], d[2]]; c["elbow_" + k] = [d[3], d[4], d[5]]; c.arm_hang = 0.0
		var goal := Vector3(d[0], d[1], d[2]); var st: Sk.State = Pose.pose(sk, c, {"hand_target": func(_k: String, _s: Sk.State, _d: Dictionary) -> Variant: return goal}).s
		var at := st.P[hd]; var ax_t := (at - st.P[sk.index[side + "ForeArm"]]).normalized(); var l: Vector3 = L.palm_axes(sk, st, side).y; var ax_f := (l - ax_t * l.dot(ax_t)).normalized(); var P := st.P.duplicate(); var R := st.R.duplicate(); var shapes := []
		for curl: float in CURLS:
			L.fingers(sk, st, side, _shares(curl)); var q := PackedVector3Array()
			for j: Array in ids: q.append(st.P[j[0]] - at)
			shapes.append(q); st.P = P.duplicate(); st.R = R.duplicate()
		# the picture: right and down in units of the palm's length, at the wrist's depth
		var cam: Dictionary = cams[i]; var pos := Vector3(cam.pos[0], cam.pos[1], cam.pos[2]); var view := Basis.looking_at(Vector3(cam.aim[0], cam.aim[1], cam.aim[2]) - pos) * Basis(Vector3.BACK, deg_to_rad(cam.get("roll", 0.0))); var deep := -((at * s - pos) * view).z; var px: float = cam.mm / 36.0 * 1280.0 / deep * s
		var want := PackedVector2Array(); var weight := PackedFloat64Array(); var unit := 0.0
		for j: Array in ids: want.append(Vector2(h[j[1]][0] - h[0][0], h[0][1] - h[j[1]][1]) / px); weight.append(j[2])
		var fine := []
		for c16 in 17:
			var a16 := mini(c16 / 4, 3); var q := PackedVector3Array()
			for j in shapes[0].size(): q.append((shapes[a16][j] as Vector3).lerp(shapes[a16 + 1][j], c16 / 4.0 - a16))
			fine.append(q)
		unit = shapes[0][4].length(); var easy := 0.01 + 140.0 / (unit * px) ** 2; var right := view.x; var up := view.y; var best := INF; var pick := [0.0, 0.0, 0.5]      # easy: how far a hand that is small in the picture stays half closed, whatever its few pixels say
		for round: Array in [[30.0, 20.0, 1], [10.0, 10.0, 1], [4.0, 4.0, 0]]:
			var home: Array = pick.duplicate(); var tws := []; var fls := []; var cs := []
			if round[0] == 30.0: tws = range(-85, 86, 17); fls = range(-60, 61, 20); cs = [0, 4, 8, 12, 16]
			else: for q in range(-2, 3): tws.append(clampf(home[0] + q * round[0] * 0.75, -85, 85)); fls.append(clampf(home[1] + q * round[1] * 0.75, -70, 70))
			if cs.is_empty(): for q in range(-2, 3): cs.append(clampi(roundi(home[2] * 16.0) + q * (1 + round[2]), 0, 16))
			for fl: float in fls:
				var F := M.axis_rot(ax_f, fl)
				for tw: float in tws:
					var B: Basis = M.axis_rot(ax_t, tw) * F; var x := right * B; var y := up * B
					for at16: int in cs:
						var curl := at16 / 16.0; var q: PackedVector3Array = fine[at16]; var aa := 0.0; var ab := 0.0; var bb := 0.0
						for j in q.size(): var g := Vector2(x.dot(q[j]), y.dot(q[j])); var w := weight[j]; aa += w * g.length_squared(); ab += w * g.dot(want[j]); bb += w * want[j].length_squared()
						var z := clampf(ab / maxf(aa, 1e-9), 0.85, 1.2); var cost := (bb - 2.0 * z * ab + z * z * aa) / (unit * unit) / 11.0 + tw * tw * EASE * 0.25 + fl * fl * EASE + (curl - 0.5) ** 2 * easy
						if last != null: cost += ((tw - last[0]) ** 2 + (fl - last[1]) ** 2) * 2e-5 + (curl - last[2]) ** 2 * 0.02
						if cost < best: best = cost; pick = [tw, fl, curl]
		if debug: print("hand %s f%d cost %.3f twist %.0f flex %.0f curl %.2f" % [k, i, best, pick[0], pick[1], pick[2]])
		var e: Array = error.get_or_add("hand_" + k, [0.0, 0]); e[0] += sqrt(best) * unit * s; e[1] += 1
		last = pick; var sh := _shares(pick[2]); read.append(PackedFloat64Array([pick[0], pick[1], sh.flat, sh.rest, sh.fist]))
	if not read.any(func(r: Variant) -> bool: return r != null): return range(n).map(func(_i: int) -> PackedFloat64Array: return PackedFloat64Array(LOOSE))
	return _soft(_filled(read), 1.6)
