extends RefCounted
## Loose parts of a figure: hair locks, capelet, open coat, skirt, ruffles, things that hang on a belt. They are extra bones of the same skeleton, worked out for the whole take at once.
##
##   var sw := Swing.new(skel); var b := sw.add_chain("lock3", points, "Head", {"under": ["capelet"]}); ... skin the meshes to the bones b ...; sw.bake(poses, cuts); sw.show(12.5)
##
## Points are given in rig metres in the shape the part has when she STANDS WITH HER ARMS DOWN: that shape is at rest, gravity included, so what is modelled is what is seen (only arms press a coat in
## where it was drawn through them). What hangs on an arm or a leg (a ruffle at the wrist) is given in the T-pose round its limb and keeps to it.
## A new bone stands on its point, unturned, without a parent; skin the mesh to it as it lies there (create_skin_from_rest_transforms after the last add_...).
## How: position based steps on the processor (eight a frame). A lock, and each column of a sheet, is solved as one piece (tridiagonal), so nothing stretches; the body is a set of
## rounded cones, a sheet can lie on another one. Every sheet and every bundle of locks has its own thread; who lies on a sheet waits for its frame. No graphics card, no chance: the same take gives the same result.
##   AGPL-3.0-or-later
const Native := preload("res://addons/godot_clay/native/native.gd")
const FPS := 24.0; const SUB := 8; const LEAD := 44; const RISE := 18; const NEAR := 10; const G := 9.81
## A wind, metres a second, in gusts; it takes hold of what the air holds back (drag, mass). Set it before bake(). Zero: still air.
var wind := Vector3.ZERO
## The body, T-pose, rig metres: joint, from, to, radius there, radius there, how much thinner it is from front to back.
const BODY := {
	"hips": ["Hips", Vector3(0, 0.935, 0.0), Vector3(0, 1.03, 0.008), 0.136, 0.120, 1.30], "waist": ["Spine", Vector3(0, 1.03, 0.008), Vector3(0, 1.20, 0.010), 0.120, 0.096, 1.20],
	"ribs": ["Spine1", Vector3(0, 1.20, 0.010), Vector3(0, 1.33, 0.004), 0.096, 0.118, 1.18], "bust": ["Spine2", Vector3(-0.050, 1.315, 0.045), Vector3(0.050, 1.315, 0.045), 0.072, 0.072, 1.0],
	"chest": ["Spine2", Vector3(-0.060, 1.385, -0.022), Vector3(0.060, 1.385, -0.022), 0.082, 0.082, 1.0],
	"shoulder_l": ["LeftShoulder", Vector3(0.035, 1.450, -0.034), Vector3(0.150, 1.437, -0.052), 0.040, 0.054, 1.0], "shoulder_r": ["RightShoulder", Vector3(-0.035, 1.450, -0.034), Vector3(-0.150, 1.437, -0.052), 0.040, 0.054, 1.0],
	"neck": ["Neck", Vector3(0, 1.470, -0.030), Vector3(0, 1.590, -0.012), 0.052, 0.047, 1.0], "jaw": ["Head", Vector3(0, 1.655, 0.020), Vector3(0, 1.612, 0.052), 0.058, 0.032, 1.0], "skull": ["Head", Vector3(0, 1.700, -0.012), Vector3(0, 1.715, 0.012), 0.092, 0.090, 0.95],
	"arm_l": ["LeftArm", Vector3(0.152, 1.4406, -0.0555), Vector3(0.430, 1.4406, -0.0555), 0.052, 0.046, 1.0], "arm_r": ["RightArm", Vector3(-0.152, 1.4406, -0.0555), Vector3(-0.430, 1.4406, -0.0555), 0.052, 0.046, 1.0],
	"fore_l": ["LeftForeArm", Vector3(0.430, 1.4406, -0.0555), Vector3(0.700, 1.4406, -0.0555), 0.047, 0.050, 1.0], "fore_r": ["RightForeArm", Vector3(-0.430, 1.4406, -0.0555), Vector3(-0.700, 1.4406, -0.0555), 0.047, 0.050, 1.0],
	"hand_l": ["LeftHand", Vector3(0.720, 1.4406, -0.0555), Vector3(0.860, 1.4390, -0.0555), 0.042, 0.030, 1.0], "hand_r": ["RightHand", Vector3(-0.720, 1.4406, -0.0555), Vector3(-0.860, 1.4390, -0.0555), 0.042, 0.030, 1.0],
	"thigh_l": ["LeftUpLeg", Vector3(0.080, 0.950, 0.004), Vector3(0.082, 0.5315, 0.004), 0.082, 0.055, 1.0], "thigh_r": ["RightUpLeg", Vector3(-0.080, 0.950, 0.004), Vector3(-0.082, 0.5315, 0.004), 0.082, 0.055, 1.0],
	"shin_l": ["LeftLeg", Vector3(0.082, 0.5315, 0.002), Vector3(0.082, 0.110, -0.022), 0.056, 0.046, 1.0], "shin_r": ["RightLeg", Vector3(-0.082, 0.5315, 0.002), Vector3(-0.082, 0.110, -0.022), 0.056, 0.046, 1.0]}
const TRUNK := ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"]     # what hangs on these hangs upright and turns with them only about the plumb line; on a limb it keeps to the limb

## One lock (cols 1) or one sheet.
class Net extends RefCounted:
	var name := ""; var rows := 0; var cols := 0; var n := 0; var closed := false; var bones := PackedInt32Array(); var points: PackedVector3Array; var rest: PackedVector3Array; var form: PackedVector3Array; var hang := []; var o := {}; var fixed := false
	var joint := ""; var follow := ""; var upright := true; var on: Array[Net] = []; var sign_ := 1.0
	var W := PackedFloat32Array(); var free := PackedInt32Array(); var held := PackedInt32Array(); var LV := PackedFloat32Array(); var LU := PackedFloat32Array(); var LS := PackedFloat32Array(); var LT := PackedFloat32Array()
	var pull := PackedVector3Array(); var bend := PackedVector3Array(); var bendu := PackedVector3Array(); var off := PackedFloat32Array(); var low := PackedFloat32Array(); var tan0 := PackedVector3Array(); var face0: Array[Quaternion] = []
	var P := PackedVector3Array(); var Q := PackedVector3Array(); var H := PackedVector3Array(); var N := PackedVector3Array(); var R := PackedVector4Array(); var pins := PackedVector3Array(); var cell := PackedInt32Array(); var waits: Array[Semaphore] = []; var gates: Array[Semaphore] = []
	var near_n := PackedInt32Array(); var near := PackedInt32Array(); var t_n := PackedVector3Array(); var t_c := PackedFloat32Array(); var t_d := PackedFloat32Array(); var g := PackedVector3Array(); var b := PackedVector3Array(); var bu := PackedVector3Array(); var home := PackedVector3Array(); var home0 := PackedVector3Array()
	var s0 := PackedVector3Array(); var s1 := PackedVector3Array(); var n0 := PackedVector3Array(); var n1 := PackedVector3Array(); var lies := PackedByteArray(); var j1 := PackedInt32Array(); var j2 := PackedInt32Array(); var fu := PackedFloat32Array(); var fv := PackedFloat32Array(); var past := PackedFloat32Array(); var gap := PackedFloat32Array(); var want := PackedFloat32Array(); var slack := PackedFloat32Array(); var out0 := PackedVector3Array(); var loose := PackedByteArray()

var skel: Skeleton3D; var nets := {}; var body := BODY.duplicate(); var frames := 0; var took := 0.0; var threads := clampi(OS.get_processor_count() - 2, 2, 14)
var _joints := 0; var _parent := PackedInt32Array(); var _rest: Array[Transform3D] = []; var _world: Array[Transform3D] = []; var _stand := []; var _tick_of := PackedInt32Array(); var _floor := 0.0
# worked out for a bake, read by all threads: colliders a small step, joints a tick
var _nc := 0; var _ka := PackedVector3Array(); var _kd := PackedVector3Array(); var _kz := PackedVector3Array(); var _kr := PackedFloat32Array(); var _km := PackedFloat32Array(); var _kt := PackedFloat32Array(); var _ki := PackedFloat32Array(); var _kq := PackedFloat32Array(); var _kl := PackedFloat32Array(); var _kind := PackedByteArray()
var _ticks := 0; var _fresh := PackedByteArray(); var _early := PackedFloat32Array(); var _at := {}; var _yaw := {}; var _sit := PackedFloat32Array()

func _init(p_skel: Skeleton3D) -> void:
	skel = p_skel; _joints = skel.get_bone_count()
	for j in _joints: _parent.append(skel.get_bone_parent(j)); _rest.append(skel.get_bone_rest(j)); _world.append(_rest[j] if _parent[j] < 0 else _world[_parent[j]] * _rest[j])
	# standing: arms eight degrees off the plumb line, elbows a little bent, everything else as built
	var now: Array[Quaternion] = []
	for j in _joints:
		var name := skel.get_bone_name(j); var s := -1.0 if name.begins_with("Left") else 1.0; var p := _parent[j]; var g := _world[j].basis.get_rotation_quaternion(); var turn := Quaternion() if p < 0 else now[p] * _world[p].basis.get_rotation_quaternion().inverse()
		if name.ends_with("Shoulder"): turn = Quaternion(Vector3.BACK, deg_to_rad(4.0) * s) * turn
		elif name.ends_with("ForeArm"): turn = Quaternion(Vector3.RIGHT, deg_to_rad(-14.0)) * Quaternion(Vector3.BACK, deg_to_rad(2.0) * s) * turn
		elif name.ends_with("Arm"): turn = Quaternion(Vector3.UP, deg_to_rad(6.0) * s) * Quaternion(Vector3.BACK, deg_to_rad(78.0) * s) * turn
		now.append((turn * g).normalized()); _stand.append(now[j] if p < 0 else (now[p].inverse() * now[j]).normalized())

## Another body: the rounded cone `name` anew (or one more). Points in the T-pose, rig metres; depth over 1: thinner from front to back.
func shape(name: String, joint: String, a: Vector3, b: Vector3, ra: float, rb: float, depth := 1.0) -> void: body[name] = [joint, a, b, ra, rb, depth]

## A lock, or anything on a string. points from the root to the tip. hang: a joint, or {joint: weight}.
## o: pins [0] (indices held by the joint), keep 0.9 (1: hangs as drawn, 0: hangs limp), stiff 0.12 (against bending), drag 0.6 (how much the air holds it back, 1/s), calm 3 (how quickly it settles, 1/s),
## mass 1 (heavier: the air does less), radius 0.012 (half its thickness: how far it stays off things), under (names of the sheets it lies ON), follow (joint its lower part goes with; hair: Spine2), skip (names of body cones it ignores; what hangs on an arm ignores the other arm), grip 0.12 (rubbing).
func add_chain(name: String, points: PackedVector3Array, hang: Variant, o := {}) -> PackedInt32Array:
	return _add(name, points.size(), 1, points, [hang if hang is Dictionary else {hang: 1.0}], false, {"pins": [0], "keep": 0.9, "stiff": 0.12, "drag": 0.6, "calm": 3.0, "mass": 1.0, "radius": 0.012, "grip": 0.12, "spring": 0.0}.merged(o, true))

## A cloth of rows x cols points, row by row from the seam down. hang: for each point of the top row {joint: weight}. closed: the last column is sewn to the first.
## o as above, and: pins (indices, the top row if not said), spring 15 (how strongly keep holds the shape itself, 1/s2), arms_down (PackedVector3Array: its shape standing, if points hold another one), limp 0.35 (how easily it is pushed together sideways),
## inner (it passes on the inner side of hanging arms; so do all that hang on the hips).
func add_sheet(name: String, rows: int, cols: int, points: PackedVector3Array, hang: Array, closed: bool, o := {}) -> PackedInt32Array:
	return _add(name, rows, cols, points, hang, closed, {"pins": range(cols), "keep": 0.9, "stiff": 0.10, "drag": 1.0, "calm": 2.0, "mass": 1.0, "radius": 0.008, "grip": 0.15, "spring": 15.0, "limp": 0.35}.merged(o, true))

## A firm surface that other parts can lie on (a hood, a vest): no bones, no movement of its own. hang: {joint: weight} for each point.
func add_shell(name: String, rows: int, cols: int, points: PackedVector3Array, hang: Array, closed: bool) -> void:
	_add(name, rows, cols, points, hang, closed, {"pins": range(rows * cols), "shell": true, "radius": 0.0, "keep": 1.0, "stiff": 0.0, "drag": 0.0, "calm": 0.0, "mass": 1.0, "grip": 0.0, "spring": 0.0, "limp": 0.0})

func _add(name: String, rows: int, cols: int, points: PackedVector3Array, hang: Array, closed: bool, o: Dictionary) -> PackedInt32Array:
	assert(points.size() == rows * cols, name); assert(not nets.has(name), name)
	var t := Net.new(); t.name = name; t.rows = rows; t.cols = cols; t.n = rows * cols; t.closed = closed; t.points = points.duplicate(); t.rest = points.duplicate(); t.o = o; t.fixed = o.get("shell", false); nets[name] = t
	if not t.fixed:
		for i in t.n:
			var b := skel.add_bone("%s_%d" % [name, i]); skel.set_bone_rest(b, Transform3D(Basis(), points[i])); skel.reset_bone_pose(b); t.bones.append(b)
	var sum := {}
	for i in t.n:
		var h: Dictionary = hang[i] if hang.size() == t.n else hang[i % cols]; var all := 0.0; var l := []
		for k: String in h: all += float(h[k])
		for k: String in h: l.append([skel.find_bone(k), float(h[k]) / all]); sum[k] = float(sum.get(k, 0.0)) + float(h[k])
		t.hang.append(l)
	for k: String in sum: if t.joint == "" or sum[k] > sum[t.joint]: t.joint = k
	t.follow = o.get("follow", "Spine2" if t.joint == "Head" else t.joint); t.upright = t.joint in TRUNK or t.joint.ends_with("Shoulder")
	t.W.resize(t.n); t.W.fill(1.0); for i: int in o.pins: t.W[i] = 0.0
	for i in t.n: (t.free if t.W[i] > 0.0 else t.held).append(i)
	for r in rows: t.loose.append(1 if not t.W.slice(r * cols, (r + 1) * cols).has(0.0) else 0)
	# the shape it has standing
	var S := _pose_world(_stand, _rest[skel.find_bone("Hips")].origin); var down: Variant = o.get("arms_down"); t.form = t.rest.duplicate()
	if down is PackedVector3Array: t.form = down.duplicate()
	if t.upright:
		for i in t.held:      # what is held must stand on its place with the arms down, whatever it hangs on
			var m := _blend(S, t.hang[i]); t.rest[i] = m.affine_inverse() * t.form[i]
	_measure(t); return t.bones

func _blend(S: Array[Transform3D], h: Array) -> Transform3D:
	if h.size() == 1: return S[h[0][0]] * _world[h[0][0]].affine_inverse()
	var out := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
	for k: Array in h: var m: Transform3D = S[k[0]] * _world[k[0]].affine_inverse(); var w: float = k[1]; out.basis.x += m.basis.x * w; out.basis.y += m.basis.y * w; out.basis.z += m.basis.z * w; out.origin += m.origin * w
	return out

func _pose_world(q: Array, hips: Vector3) -> Array[Transform3D]:
	var S: Array[Transform3D] = []; S.resize(_joints)
	for j in _joints: var l := Transform3D(Basis(q[j]), _rest[j].origin if _parent[j] >= 0 else hips); S[j] = l if _parent[j] < 0 else S[_parent[j]] * l
	return S

## Lengths, the pull that keeps the drawn shape at rest, the bends it was drawn with, and tangents for the turning of the bones.
func _measure(t: Net) -> void:
	var F := t.form; var C := t.cols; var n := t.n
	for a: PackedFloat32Array in [t.LV, t.LU, t.LS, t.LT, t.low]: a.resize(n)
	for a: PackedVector3Array in [t.pull, t.bend, t.bendu, t.tan0, t.P, t.Q, t.g, t.b, t.bu, t.home, t.home0]: a.resize(n)
	t.near_n.resize(n); t.near.resize(n * NEAR); t.t_n.resize(t.rows + 1); t.t_c.resize(t.rows + 1); t.t_d.resize(t.rows + 1); t.face0.resize(n)
	var out := 0.0; var mid := Vector3.ZERO; for p in F: mid += p / n
	for i in n:
		var r := i / C; var c := i % C; var right := i + 1 if c < C - 1 else (i + 1 - C if t.closed else -1); var left := i - 1 if c > 0 else (i - 1 + C if t.closed else -1)
		if r > 0: t.LV[i] = F[i].distance_to(F[i - C])
		if right >= 0: t.LU[i] = F[i].distance_to(F[right]); if r > 0: t.LS[i] = F[i].distance_to(F[right - C]); t.LT[i] = F[i - C].distance_to(F[right])
		# hanging, a column carries what is below it: with this pull each piece is drawn along its own direction
		var up := (F[i] - F[i - C]).normalized() * (t.rows - r) if r > 0 else Vector3.ZERO; var dn := (F[i + C] - F[i]).normalized() * (t.rows - r - 1) if r < t.rows - 1 else Vector3.ZERO
		t.pull[i] = up - dn
		if r > 0 and r < t.rows - 1: t.bend[i] = (F[i - C] + F[i + C]) * 0.5 - F[i]
		if left >= 0 and right >= 0: t.bendu[i] = (F[left] + F[right]) * 0.5 - F[i]
		t.tan0[i] = (t.points[i + C if r < t.rows - 1 else i] - t.points[i - C if r > 0 else i]).normalized()
		if C > 1: t.face0[i] = _face(t.points[right if right >= 0 else i] - t.points[left if left >= 0 else i], t.tan0[i]); out += (F[right if right >= 0 else i] - F[left if left >= 0 else i]).cross(t.tan0[i]).dot((F[i] - mid) * Vector3(1, 0, 1))
	t.sign_ = -1.0 if out < 0.0 else 1.0; t.out0.resize(n)
	for i in (n if C > 1 else 0): var r := i / C; var c := i % C; t.out0[i] = (F[i + 1 if c < C - 1 else (i + 1 - C if t.closed else i)] - F[i - 1 if c > 0 else (i - 1 + C if t.closed else i)]).cross(F[i + C if r < t.rows - 1 else i] - F[i - C if r > 0 else i]).normalized() * t.sign_
	var first: int = t.held[-1] / C if t.held.size() else 0; var from := F[first * C]; var run := 0.0
	for r in t.rows:      # how much a row goes with the lower joint: from the root to a third of a metre below it
		if r > first: run += F[r * C].distance_to(F[(r - 1) * C])
		for c in C: t.low[r * C + c] = smoothstep(0.0, 0.34, run)

static func _face(u: Vector3, v: Vector3) -> Quaternion:
	var n := u.cross(v); if n.length_squared() < 1e-14: return Quaternion()
	n = n.normalized(); v = v.normalized(); return Basis(v.cross(n), v, n).get_rotation_quaternion()

## poses: one [quats (local, a joint each), hips (rig metres)] a frame. cuts: first frames of the shots; where the pose jumps there (or anywhere) the parts hang afresh, where it runs on they do too.
func bake(poses: Array, cuts := [], floor_y := 0.0) -> bool:
	if nets.is_empty() or poses.is_empty(): return false
	var began := Time.get_ticks_usec(); frames = poses.size(); _floor = floor_y; var Q := []; var X := PackedVector3Array(); _fresh = PackedByteArray(); _early = PackedFloat32Array(); _tick_of = PackedInt32Array()
	poses = poses.map(func(p: Array) -> Array: return [(p[0] as Array).map(func(q: Variant) -> Quaternion: return Quaternion(q).normalized()), p[1]])
	for f in frames:
		if f == 0 or _jumps(poses[f - 1], poses[f], f in cuts): _lead(poses, f, Q, X)
		_tick_of.append(Q.size()); Q.append(poses[f][0]); X.append(poses[f][1]); _fresh.append(0); _early.append(1.0)
	_ticks = Q.size(); _tables(Q, X)
	var order: Array[Net] = []; var locks: Array[Net] = []; var work := []
	for t: Net in nets.values():
		t.on.assign(t.o.get("under", []).filter(func(k: String) -> bool: return nets.has(k) and nets[k].cols > 1 and not _rests_on(nets[k], t)).map(func(k: String) -> Net: return nets[k])); t.waits.clear(); t.gates.clear(); (order if t.cols > 1 else locks).append(t)
	if _compiled(): took = (Time.get_ticks_usec() - began) / 1e6; return true
	for t in order: work.append([t])
	var groups := clampi(threads - order.size() / 2, 1, maxi(1, locks.size())) if locks.size() else 0; var bundles := []; for i in groups: bundles.append([])
	locks.sort_custom(func(a: Net, b: Net) -> bool: return a.n > b.n if a.n != b.n else a.name < b.name)
	for i in locks.size(): bundles[i % groups].append(locks[i])
	for l: Array in bundles: if l.size(): work.append(l)
	for l: Array in work:      # who waits for whom
		var asks := {}; for t: Net in l: for s in t.on: asks[s] = true
		for s: Net in asks: var gate := Semaphore.new(); s.gates.append(gate); (l[0] as Net).waits.append(gate)
	var running: Array[Thread] = []
	for l: Array in work: var th := Thread.new(); th.start(_run.bind(l)); running.append(th)
	for th in running: th.wait_to_finish()
	took = (Time.get_ticks_usec() - began) / 1e6; return true

## _run for everybody in the compiled part (native/clay_rs/src/swing.rs, the same to the last bit). false: there is none, the threads below do it.
func _compiled() -> bool:
	var core := Native.core(); if core == null: return false
	var keys := _at.keys(); var all := nets.values(); var asked := []
	for t: Net in all:
		var o := t.o; var hips := t.follow in ["Hips", "Spine"]; var d := {"rows": t.rows, "cols": t.cols, "n": t.n, "closed": t.closed, "fixed": t.fixed, "upright": t.upright, "sits": hips and t.upright, "inner": bool(o.get("inner", t.cols > 1 and hips)), "sign": t.sign_, "joint": keys.find(t.joint), "follow": keys.find(t.follow)}
		d.merge({"pivot": _world[skel.find_bone(t.follow)].origin, "on": PackedInt32Array(t.on.map(func(s: Net) -> int: return all.find(s))), "windy": float(o.get("wind", 1.0)), "limp": float(o.get("limp", 0.0)), "face0": t.face0, "free": t.free, "held": t.held, "loose": t.loose, "W": t.W, "LV": t.LV, "LU": t.LU, "LS": t.LS, "LT": t.LT, "low": t.low, "off": t.off})
		d.merge({"form": t.form, "rest": t.rest, "pull": t.pull, "bend": t.bend, "bendu": t.bendu, "tan0": t.tan0, "out0": t.out0, "pins": t.pins}); for k: String in ["keep", "stiff", "drag", "calm", "mass", "radius", "grip", "spring"]: d[k] = float(o[k])
		asked.append(d)
	var world := {"ticks": _ticks, "nc": _nc, "floor": _floor, "wind": wind, "fresh": _fresh, "early": _early, "sit": _sit, "at": _at.values(), "yaw": _yaw.values(), "ka": _ka, "kd": _kd, "kz": _kz, "kr": _kr, "km": _km, "kt": _kt, "ki": _ki, "kq": _kq, "kl": _kl, "kind": _kind}
	var got: Array = core.swing(world, asked, threads); if got.size() != all.size(): return false
	for x in all.size(): var t: Net = all[x]; t.H = got[x][0]; t.R = got[x][1]
	return true

func _rests_on(a: Net, b: Net) -> bool: return a == b or a.o.get("under", []).any(func(k: String) -> bool: return nets.has(k) and k != a.name and _rests_on(nets[k], b))     # two that ask to lie on each other would wait for ever

## One pose by itself: hangs until it rests.
func still(pose: Array) -> bool: var ok := bake([pose]); show(0.0); return ok

## The bones of this frame, also between two.
func show(frame: float) -> void:
	if _tick_of.is_empty(): return
	var f := clampi(int(floorf(frame)), 0, frames - 1); var a := _tick_of[f]; var b := a; var u := clampf(frame - f, 0.0, 1.0)
	if u > 0.0 and f + 1 < frames and _tick_of[f + 1] == a + 1: b = a + 1
	for t: Net in nets.values():
		if t.fixed: continue
		var ia := a * t.n; var ib := b * t.n; var H := t.H; var R := t.R; var B := t.bones
		if ia == ib or u < 1e-4: for i in t.n: var r := R[ia + i]; skel.set_bone_pose_position(B[i], H[ia + i]); skel.set_bone_pose_rotation(B[i], Quaternion(r.x, r.y, r.z, r.w))
		else: for i in t.n: var r := R[ia + i].lerp(R[ib + i], u).normalized(); skel.set_bone_pose_position(B[i], H[ia + i].lerp(H[ib + i], u)); skel.set_bone_pose_rotation(B[i], Quaternion(r.x, r.y, r.z, r.w))

func _jumps(a: Array, b: Array, cut: bool) -> bool:
	if (a[1] as Vector3).distance_to(b[1]) > (0.12 if cut else 0.30): return true
	for j in mini(_joints, (a[0] as Array).size()):
		var name := skel.get_bone_name(j); var most := (0.3 if cut else 0.7) if name in TRUNK else ((0.5 if cut else 1.3) if name.ends_with("Arm") or name.ends_with("Leg") else 9.0); if (a[0][j] as Quaternion).angle_to(b[0][j]) > most: return true
	return false

## The way into frame f: she stands, takes the pose, and has been moving as she does there, so the first frame is not a start from rest.
func _lead(poses: Array, f: int, Q: Array, X: PackedVector3Array) -> void:
	var q0: Array = poses[f][0]; var x0: Vector3 = poses[f][1]; var on_ := f + 1 < poses.size() and not _jumps(poses[f], poses[f + 1], false); var q1: Array = poses[f + 1][0] if on_ else q0; var v: Vector3 = (poses[f + 1][1] - x0) if on_ else Vector3.ZERO
	var w := []
	for j in _joints: var d: Quaternion = ((q0[j] as Quaternion).inverse() * (q1[j] as Quaternion)).normalized(); w.append(Vector3(d.x, d.y, d.z) * (-2.0 if d.w < 0.0 else 2.0))
	var h := skel.find_bone("Hips"); var turn := Basis(q0[h] as Quaternion) * _world[h].basis.inverse(); var face := Quaternion(Vector3.UP, atan2(turn.z.x, turn.z.z)); var y0 := _rest[h].origin.y
	for k in LEAD:
		var back := float(LEAD - k); var soft := 3.0 * (1.0 - exp(-back / 3.0)); var u := smoothstep(0.0, 1.0, clampf(float(k) / RISE, 0.0, 1.0)); var q := []
		for j in _joints:
			var r: Vector3 = w[j] * -soft; var a := r.length(); var p: Quaternion = q0[j] if a < 1e-7 else (q0[j] as Quaternion) * Quaternion(r / a, minf(a, 0.6)); var s: Quaternion = _stand[j] if j != h else face * _stand[j]
			q.append(p if u >= 1.0 else s.slerp(p, u))
		var x := x0 - Vector3(v.x, 0, v.z) * back - Vector3(0, v.y * soft, 0); x.y = lerpf(y0, x.y, u); Q.append(q); X.append(x); _fresh.append(1 if k == 0 else 0); _early.append(4.0 if k < RISE else (2.0 if k < RISE + 8 else 1.0))

## Where the joints and the colliders are, a tick and a small step.
func _tables(Q: Array, X: PackedVector3Array) -> void:
	var want := {}; for t: Net in nets.values(): want[t.joint] = true; want[t.follow] = true
	_at.clear(); _yaw.clear(); var names := body.keys(); _nc = names.size(); var ends := []
	for k: String in want: _at[k] = [] as Array[Transform3D]; _yaw[k] = PackedFloat32Array()
	var K := []; _kr.resize(_nc); _km.resize(_nc); _kt.resize(_nc); _ki.resize(_nc); _kq.resize(_nc); _kl.resize(_nc); _kind.resize(_nc)
	for c in _nc: var k: Array = body[names[c]]; var j := skel.find_bone(k[0]); K.append([j, k[1], k[2]]); _kr[c] = k[3]; _kt[c] = k[4] - k[3]; _km[c] = maxf(k[3], k[4]); var l: float = (k[1] as Vector3).distance_to(k[2]); _kl[c] = l; _ki[c] = 1.0 / maxf(l * l, 1e-8); _kq[c] = k[5]; _kind[c] = 0 if (k[0] in TRUNK or (k[0] as String).ends_with("Shoulder")) else (1 if "Arm" in k[0] or "Hand" in k[0] else 2)
	for t: Net in nets.values(): t.pins.resize(_ticks * t.held.size()); t.H.resize(_ticks * t.n); t.R.resize(_ticks * t.n); t.N.resize(_ticks * t.n if t.cols > 1 else 0)
	var A := PackedVector3Array(); var B := PackedVector3Array(); var Z := PackedVector3Array(); A.resize(_ticks * _nc); B.resize(_ticks * _nc); Z.resize(_ticks * _nc)
	var legs := [skel.find_bone("LeftUpLeg"), skel.find_bone("RightUpLeg")]; _sit = PackedFloat32Array()
	for i in _ticks:
		var S := _pose_world(Q[i], X[i]); var up := 1.0
		for j: int in legs: if j >= 0: up = minf(up, 1.0 - (S[j] * _world[j].affine_inverse()).basis.y.y)     # both thighs up: she sits, and what hangs on the hips lies down limp on them
		_sit.append(smoothstep(0.35, 0.80, up))
		for k: String in want:
			var j := skel.find_bone(k); var m := S[j] * _world[j].affine_inverse(); (_at[k] as Array[Transform3D]).append(m); var y := atan2(m.basis.z.x, m.basis.z.z); var Y: PackedFloat32Array = _yaw[k]
			if i > 0: y = Y[i - 1] + wrapf(y - Y[i - 1], -PI, PI)
			Y.append(y)
		for c in _nc: var m: Transform3D = S[K[c][0]] * _world[K[c][0]].affine_inverse(); A[i * _nc + c] = m * (K[c][1] as Vector3); B[i * _nc + c] = m * (K[c][2] as Vector3); Z[i * _nc + c] = m.basis.z
		for t: Net in nets.values(): var h := t.held; for k in h.size(): t.pins[i * h.size() + k] = _blend(S, t.hang[h[k]]) * t.rest[h[k]]
	# between the ticks along smooth curves: no push at the frames
	_ka.resize(_ticks * SUB * _nc); _kd.resize(_ka.size()); _kz.resize(_ka.size())
	for i in _ticks:
		var a := i * _nc; var fresh := _fresh[i] == 1; var b := a if fresh else a - _nc; var b0 := b if fresh or _fresh[i - 1] == 1 else b - _nc; var a1 := a if i + 1 >= _ticks or _fresh[i + 1] == 1 else a + _nc
		for s in SUB:
			var u := float(s + 1) / SUB; var at := (i * SUB + s) * _nc
			for c in _nc: var p := A[b + c].cubic_interpolate(A[a + c], A[b0 + c], A[a1 + c], u); _ka[at + c] = p; _kd[at + c] = B[b + c].cubic_interpolate(B[a + c], B[b0 + c], B[a1 + c], u) - p; _kz[at + c] = Z[b + c].lerp(Z[a + c], u).normalized()
	# how far off each cone every point lies in the drawn shape: a cone never holds a point further out than it was drawn, nor lets it sink below where it was drawn to lie
	var S := _pose_world(_stand, _rest[skel.find_bone("Hips")].origin)
	for t: Net in nets.values():
		t.off.resize(t.n * _nc); var rad: float = t.o.radius; var skip: Array = t.o.get("skip", [])
		for i in t.free:
			var p := t.form[i] if t.upright else _blend(S, t.hang[i]) * t.rest[i]
			for c in _nc:
				var m: Transform3D = S[K[c][0]] * _world[K[c][0]].affine_inverse(); var a: Vector3 = m * (K[c][1] as Vector3); var d: Vector3 = m * (K[c][2] as Vector3) - a; var e := p - a; var u := clampf(e.dot(d) * _ki[c], 0.0, 1.0); e -= d * u; var z := m.basis.z; e += z * (e.dot(z) * (_kq[c] - 1.0)); var r := _kr[c] + _kt[c] * u; var over := e.length() - r
				t.off[i * _nc + c] = -9.0 if names[c] in skip or (_kind[c] == 1 and not t.upright and (body[names[c]][0] as String).left(4) != t.joint.left(4)) else (clampf(over - 0.001, -0.7 * r, rad) if over < rad else (minf(over - 0.002, rad + 0.015) if _kind[c] == 0 and over < rad + 0.03 else rad))

func _run(l: Array) -> void:
	var waits := (l[0] as Net).waits
	for t: Net in l: t.cell.resize(t.n * t.on.size()); t.cell.fill(-1); t.lies.resize(t.cell.size()); for a: Variant in [t.s0, t.s1, t.n0, t.n1, t.j1, t.j2, t.fu, t.fv, t.past, t.gap, t.want, t.slack]: a.resize(t.cell.size())
	for t: Net in l: _drawn(t); t.cell.fill(-1)
	for i in _ticks:
		for w in waits: w.wait()
		for t: Net in l:
			if t.fixed: var h := t.held.size(); for k in h: t.H[i * t.n + k] = t.pins[i * h + k]
			else: _tick(t, i)
			_turn(t, i); for g in t.gates: g.post()

## The frame a row hangs in: [turn of the row]. Upright parts turn about the plumb line only, their upper end goes over to the full turn of what holds it.
func _frame(t: Net, i: int, w: float) -> Quaternion:
	var top: Transform3D = _at[t.joint][i]
	if not t.upright: return top.basis.get_rotation_quaternion()
	var a: float = _yaw[t.joint][i]; if t.follow == t.joint: return Quaternion(Vector3.UP, a)
	var b: float = _yaw[t.follow][i]; var y := Quaternion(Vector3.UP, b + wrapf(a - b, -PI, PI) * (1.0 - w)); return y if w > 0.5 else top.basis.get_rotation_quaternion().slerp(y, clampf(w * 4.0, 0.0, 1.0))

## From tick i - 1 to tick i.
func _tick(t: Net, i: int) -> void:
	var n := t.n; var C := t.cols; var Rn := t.rows; var P := t.P; var Q := t.Q; var W := t.W; var free := t.free; var held := t.held; var nh := held.size(); var o := t.o; var nc := _nc; var h := 1.0 / (FPS * SUB); var hh := h * h; var upright := t.upright
	var g := t.g; var b := t.b; var bu := t.bu; var home := t.home; var home0 := t.home0; var LV := t.LV; var LU := t.LU; var LS := t.LS; var LT := t.LT; var pins := t.pins; var sheet := C > 1; var fresh := _fresh[i] == 1
	# the drawn shape, turned as she stands now
	var sit := _sit[i] if t.follow in ["Hips", "Spine"] and upright else 0.0; var keep: float = float(o.keep) * (1.0 - sit)
	if t.follow != t.joint and upright: keep *= 1.0 - 0.8 * smoothstep(0.2, 0.75, absf(wrapf(_yaw[t.joint][i] - _yaw[t.follow][i], -PI, PI)))     # with the head turned away the locks hang where they were not drawn: they fall as they will
	var one := _frame(t, i, 1.0); var spring: float = float(o.spring) * keep * hh; var J: Transform3D = _at[t.follow][i]; var pivot := _world[skel.find_bone(t.follow)].origin; var to := J * pivot
	for r in Rn:
		var q := one if sheet else _frame(t, i, t.low[r]); var m := Basis(q)
		for c in C:
			var k := r * C + c; g[k] = (Vector3.DOWN.lerp(m * t.pull[k], keep)) * (G * hh); b[k] = m * t.bend[k]
			if sheet: bu[k] = m * t.bendu[k]; home0[k] = home[k]; home[k] = to + m * (t.form[k] - pivot) if upright else J * t.rest[k]
	if fresh:
		for k in nh: P[held[k]] = pins[i * nh + k]
		for k in n:
			if W[k] > 0.0: P[k] = home[k] if sheet else P[k - 1] + Basis(_frame(t, i, t.low[k])) * (t.form[k] - t.form[k - 1])
		for k in n: Q[k] = P[k]; home0[k] = home[k]
	var i0 := i if fresh else i - 1; var ipre := i0 if fresh or _fresh[i0] == 1 else i0 - 1; var ipost := i if i + 1 >= _ticks or _fresh[i + 1] == 1 else i + 1
	# how the body moves there: the parts settle against it, the air holds them against the world
	var J0: Transform3D = _at[t.follow][i0]; var o0 := J0 * pivot; var step := (to - o0) / SUB; var dq := (J.basis.get_rotation_quaternion() * J0.basis.get_rotation_quaternion().inverse()).normalized(); if dq.w < 0.0: dq = -dq
	var spin := Vector3(dq.x, dq.y, dq.z) * 2.0 / SUB; var calm: float = float(o.calm) * _early[i] * h; var air: float = float(o.drag) / float(o.mass) * h; var kept := 1.0 - calm - air; var dry := 0.10 * hh; var brake := 1.0 / (0.4 * h); var grip := 1.0 - float(o.grip)
	_look(t, i); var stiff: float = o.stiff; var limp: float = o.get("limp", 0.0); var near_n := t.near_n; var near := t.near; var off := t.off; var t_n := t.t_n; var t_c := t.t_c; var t_d := t.t_d; var ka := _ka; var kd := _kd; var kz := _kz; var kr := _kr; var kt := _kt; var ki := _ki; var kq := _kq
	var on := t.on.size(); var s0 := t.s0; var s1 := t.s1; var n0 := t.n0; var n1 := t.n1; var lies := t.lies; var last := C if t.closed else C - 1; var inner := bool(o.get("inner", sheet and t.follow in ["Hips", "Spine"])); var kind := _kind; var loose := t.loose; var half := limp * 0.5; var want := t.want; var slack := t.slack
	var clock := i / FPS; var blow := wind * float(o.get("wind", 1.0)) * (air * h * (0.75 + 0.45 * sin(clock * 1.35) + 0.20 * sin(clock * 3.1 + 1.0)))
	for s in SUB:
		var u := float(s + 1) / SUB; var base := (i * SUB + s) * nc; var back := base - nc if i * SUB + s > 0 else base; var from := o0 + step * s; var core := from + step
		# 1 on they go
		for k in nh: Q[held[k]] = P[held[k]]; P[held[k]] = pins[i0 * nh + k].cubic_interpolate(pins[i * nh + k], pins[ipre * nh + k], pins[ipost * nh + k], u)
		for k in free:
			var p := P[k]; var v := step + spin.cross(p - from); var d := (p - Q[k]) * kept + v * (calm - 1.0); var l := d.length(); if l > 0.05: d *= 0.05 / l; l = 0.05
			if l > dry: d *= (l - dry) / (l * (1.0 + calm * l * brake))      # quick swings are braked more than slow ones: heavy, never whipping
			else: d = Vector3.ZERO
			Q[k] = p; p += d + v + g[k]; if spring > 0.0: p += (home0[k].lerp(home[k], u) - p) * spring
			P[k] = p
		# 2 bends
		if blow != Vector3.ZERO:
			for k in free: var p := P[k]; P[k] = p + blow * (0.62 + 0.38 * sin(p.x * 7.0 + p.y * 5.0 + p.z * 6.0 - clock * 5.3) + 0.22 * sin(p.y * 13.0 - clock * 8.1))
		if stiff > 0.0:
			for k in range(C, n - C):
				if W[k] == 0.0: continue
				var e := ((P[k - C] + P[k + C]) * 0.5 - P[k] - b[k]) * stiff; P[k] += e * 0.5; P[k + C] -= e * 0.25; if W[k - C] > 0.0: P[k - C] -= e * 0.25
			if sheet:
				for r in range(1, Rn):
					var a := r * C
					if loose[r]:      # a whole free row: no weights
						var pl := P[a + C - 1] if t.closed else P[a]; var pk := P[a] if t.closed else P[a + 1]
						for c in range(0 if t.closed else 1, C if t.closed else C - 1):
							var k := a + c; var kn := k + 1 if c < C - 1 else a; var pn := P[kn]; var e := ((pl + pn) * 0.5 - pk - bu[k]) * stiff; P[k - 1 if c > 0 else a + C - 1] = pl - e * 0.25; pl = pk + e * 0.5; P[k] = pl; pk = pn - e * 0.25; P[kn] = pk
						continue
					for c in range(0 if t.closed else 1, C if t.closed else C - 1):
						var k := a + c; var kl := k - 1 if c > 0 else a + C - 1; var kn := k + 1 if c < C - 1 else a; var e := ((P[kl] + P[kn]) * 0.5 - P[k] - bu[k]) * stiff; P[k] += e * (0.5 * W[k]); P[kl] -= e * (0.25 * W[kl]); P[kn] -= e * (0.25 * W[kn])
		# 3 the weave across, and aslant one way and the other in turn
		if sheet:
			for r in range(1, Rn):
				var a := r * C; var odd := (s + r) & 1
				if loose[r] and loose[r - 1]:
					var pk := P[a]; var pu := P[a - C]      # this point and the one above it
					for c in last:
						var k := a + c; var kn := k + 1 if c < C - 1 else a; var pn := P[kn]; var qn := P[kn - C]; var d := pn - pk; var l := d.length(); var L := LU[k]; d *= (l - L) / l * (0.45 if l > L else half); pk += d; pn -= d
						if odd: d = qn - pk; l = d.length(); d *= (l - LS[k]) / l * 0.075; pk += d; qn -= d; P[kn - C] = qn
						else: d = pn - pu; l = d.length(); d *= (l - LT[k]) / l * 0.075; pn -= d; P[k - C] = pu + d
						P[k] = pk; P[kn] = pn; pk = pn; pu = qn
					continue
				for c in last:
					var k := a + c; var kn := k + 1 if c < C - 1 else a; var w := W[k] + W[kn]; if w == 0.0: continue
					var d := P[kn] - P[k]; var l := d.length(); var L := LU[k]; d *= (l - L) / (l * w) * (0.9 if l > L else limp); P[k] += d * W[k]; P[kn] -= d * W[kn]
					var x := k if odd else k - C; var y := kn - C if odd else kn; w = W[x] + W[y]; if w == 0.0: continue
					d = P[y] - P[x]; l = d.length(); L = LS[k] if odd else LT[k]; d *= (l - L) / (l * w) * 0.15; P[x] += d * W[x]; P[y] -= d * W[y]
		for again in (1 if s < SUB - 1 else 3):
			# 4 the columns, each in one piece
			for c in C:
				var k := c; var pa := P[k]; var wa := W[k]; var nn := Vector3.ZERO; var m := 0.0; var y := 0.0
				for r in range(1, Rn):
					k += C; var pb := P[k]; var wb := W[k]; var d := pb - pa; var l := maxf(d.length(), 1e-7); d /= l; var lo := -wa * nn.dot(d); var x := lo * m; t_c[r - 1] = x; var all := wa + wb
					if all == 0.0: m = 0.0; y = 0.0
					else: m = 1.0 / (all + 1e-6 - lo * x); y = (l - LV[k] - lo * y) * m
					t_n[r] = d; t_d[r] = y; nn = d; pa = pb; wa = wb
				var lam := 0.0; nn = Vector3.ZERO; t_c[Rn - 1] = 0.0
				for r in range(Rn - 1, 0, -1):
					var x := t_d[r] - t_c[r] * lam; if W[k] > 0.0: var e := nn * lam - t_n[r] * x; P[k] += e; if again: Q[k] += e
					nn = t_n[r]; lam = x; k -= C
			# 5 off the body, off the sheets below, off the floor. A push first stops the way in; it never throws
			for k in free:
				var p := P[k]; var hit := false
				for x in range(k * NEAR, k * NEAR + near_n[k]):
					var c := near[x]; var a := ka[base + c]; var ax := kd[base + c]; var d := p - a; var f := clampf(d.dot(ax) * ki[c], 0.0, 1.0); d -= ax * f; var R := kr[c] + kt[c] * f + off[k * nc + c]; var q := kq[c]; var l := 0.0; var nn := d
					if inner and kind[c] == 1 and ax.y < -0.5 * ax.length():      # a coat passes on the inner side of a hanging arm: the hand is seen before it, never under it
						f = clampf((p.y - a.y) / ax.y, 0.0, 1.0); d = p - a - ax * f; nn = Vector3(core.x - a.x - ax.x * f, 0.0, core.z - a.z - ax.z * f).normalized(); q = d.dot(nn)
						l = R - (d.length_squared() - q * q) / R * 0.6 - q; if l <= 0.0 or l > 0.2: continue
						l = minf(l, 0.006 if q > 0.0 else 0.003)
					elif q != 1.0:
						var z := kz[base + c]; d += z * (d.dot(z) * (q - 1.0)); l = d.length_squared(); if l >= R * R or l < 1e-10: continue
						l = sqrt(l); nn = (d + z * (d.dot(z) * (q - 1.0))) / l; var gl := nn.length(); nn /= gl; l = (R - l) / gl
					else:
						l = d.length_squared(); if l >= R * R or l < 1e-10: continue
						l = sqrt(l); nn = d / l; l = R - l
					l = minf(l, 0.012); var v := a - ka[back + c] + (ax - kd[back + c]) * f; var rel := p - Q[k] - v; var into := rel.dot(nn); rel -= nn * into; rel *= grip; if into > 0.0: rel += nn * into
					p += nn * l; Q[k] = p - v - rel; hit = true
				for x in on:
					var y := x * n + k; if lies[y] == 0: continue
					var nn := n0[y].lerp(n1[y], u); var l := want[y] + slack[y] * (1.0 - 0.4 * u) - (p - s0[y].lerp(s1[y], u)).dot(nn); if l <= 0.0: continue
					l = minf(l, 0.010); var v := (s1[y] - s0[y]) / SUB; var rel := p - Q[k] - v; var into := rel.dot(nn); rel -= nn * into; rel *= grip; if into > 0.0: rel += nn * into
					p += nn * l; Q[k] = p - v - rel; hit = true
				if p.y < _floor + 0.01: p.y = _floor + 0.01; hit = true
				if hit: P[k] = p
	for k in range(C, n):      # caught between two things a piece may be drawn out: never by more than one part in seventy
		if W[k] > 0.0: var d := P[k] - P[k - C]; var l := d.length(); var L := clampf(l, LV[k] * 0.985, LV[k] * 1.014); if l != L: d *= L / l - 1.0; P[k] += d; Q[k] += d
	var at := i * n; var H := t.H; for k in n: H[at + k] = P[k]

## Once a tick: which cones are near each point, and which place of the sheets below it lies over (kept in mind, walked on from there).
func _look(t: Net, i: int) -> void:
	var P := t.P; var Q := t.Q; var nc := _nc; var base := (i * SUB + SUB / 2) * nc; var off := t.off; var near := t.near; var ka := _ka; var kd := _kd; var n := t.n
	for k in t.free:
		var p := P[k] + (P[k] - Q[k]) * (SUB * 0.5); var c0 := 0
		for c in nc:
			var r := _km[c] + 0.075 + maxf(off[k * nc + c], -0.2); var d := p - ka[base + c]; var far := r + _kl[c]; if off[k * nc + c] < -1.0 or d.length_squared() > far * far: continue
			d -= kd[base + c] * clampf(d.dot(kd[base + c]) * _ki[c], 0.0, 1.0); if d.length_squared() > r * r or c0 >= NEAR: continue
			near[k * NEAR + c0] = c; c0 += 1
		t.near_n[k] = c0
	for x in t.on.size():
		var s := t.on[x]; var H := s.H; var N := s.N; var a := i * s.n; var a0 := a if _fresh[i] == 1 else a - s.n; var again := _fresh[i] == 1 or i % 12 == 0
		for k in t.free:
			var y := x * n + k; t.lies[y] = 0; if t.gap[y] < -1.0: continue
			var p := P[k] + (P[k] - Q[k]) * SUB; _over(t, y, s, H, a, p, again); if t.past[y] > 1.0: continue
			var j0 := t.cell[y]; var j1 := t.j1[y]; var j2 := t.j2[y]; var j3 := j1 + j2 - j0; var fu := t.fu[y]; var fv := t.fv[y]; t.lies[y] = 1
			t.s1[y] = H[a + j0].lerp(H[a + j1], fu).lerp(H[a + j2].lerp(H[a + j3], fu), fv); t.n1[y] = N[a + j0].lerp(N[a + j1], fu).lerp(N[a + j2].lerp(N[a + j3], fu), fv).normalized()
			t.s0[y] = H[a0 + j0].lerp(H[a0 + j1], fu).lerp(H[a0 + j2].lerp(H[a0 + j3], fu), fv); t.n0[y] = N[a0 + j0].lerp(N[a0 + j1], fu).lerp(N[a0 + j2].lerp(N[a0 + j3], fu), fv).normalized()
			# beside the edge the sheet goes on as a slope downwards, so a lock is led over the edge. What lies too deep comes out little by little, not all in one frame: nothing jumps
			var w := maxf(t.gap[y], 0.003); if t.past[y] > 0.0: w = lerpf(w, t.gap[y] - t.past[y], minf(t.past[y] * 60.0, 1.0))
			t.want[y] = w; w = (P[k] - t.s0[y]).dot(t.n0[y]) - w; t.slack[y] = minf(w, 0.0); if w < -0.08: t.lies[y] = 0

## The place of a sheet p lies over: corners cell, j1 (along the row), j2 (along the column), how far to them fu, fv; past: how far beyond its edge p is (9: not over it at all).
func _over(t: Net, y: int, s: Net, H: PackedVector3Array, a: int, p: Vector3, everywhere: bool) -> void:
	var C := s.cols; var Rn := s.rows; var at := t.cell[y]; t.past[y] = 9.0
	if at < 0 or everywhere:
		var least := 1e9; for j in s.n: var l := p.distance_squared_to(H[a + j]); if l < least: least = l; at = j
	var r := at / C; var c := at % C; var best := p.distance_squared_to(H[a + at])
	for go in 6:
		var r0 := r; var c1 := c
		for q in 4:
			var rr := r0 + (1 if q == 0 else (-1 if q == 1 else 0)); var cc := c1 + (1 if q == 2 else (-1 if q == 3 else 0)); if s.closed: cc = posmod(cc, C)
			if rr < 0 or rr >= Rn or cc < 0 or cc >= C: continue
			var l := p.distance_squared_to(H[a + rr * C + cc]); if l < best: best = l; r = rr; c = cc
		if r == r0 and c == c1: break
	at = r * C + c; t.cell[y] = at; if best > 0.04: return
	var o := H[a + at]; var e := p - o; var cr := c + 1 if c < C - 1 else (0 if s.closed else -1); var cl := c - 1 if c > 0 else (C - 1 if s.closed else -1); var j1 := at; var j2 := at; var fu := 0.0; var fv := 0.0; var out := 0.0
	var dr := H[a + r * C + cr] - o if cr >= 0 else Vector3.ZERO; var dl := H[a + r * C + cl] - o if cl >= 0 else Vector3.ZERO; var dd := H[a + at + C] - o if r < Rn - 1 else Vector3.ZERO; var du := H[a + at - C] - o if r > 0 else Vector3.ZERO
	var er := e.dot(dr); var el := e.dot(dl); var ed := e.dot(dd); var eu := e.dot(du)
	if er > 0.0: fu = er / dr.length_squared(); j1 = r * C + cr
	elif el > 0.0: fu = el / dl.length_squared(); j1 = r * C + cl
	if ed > 0.0: fv = ed / dd.length_squared(); j2 = at + C
	elif eu > 0.0: fv = eu / du.length_squared(); j2 = at - C
	if fu > 0.0 and fv > 0.0:      # the two ways are seldom square to each other
		var d1 := H[a + j1] - o; var d2 := H[a + j2] - o; var aa := d1.length_squared(); var bb := d1.dot(d2); var cc := d2.length_squared(); var det := aa * cc - bb * bb; if det > 0.05 * aa * cc: var e1 := e.dot(d1); var e2 := e.dot(d2); fu = maxf((e1 * cc - e2 * bb) / det, 0.0); fv = maxf((e2 * aa - e1 * bb) / det, 0.0)
	if cr < 0 and el < 0.0: out = -el / dl.length()
	if cl < 0 and er < 0.0: out = -er / dr.length()
	if r == Rn - 1 and eu < 0.0: out = maxf(out, -eu / du.length())
	if r == 0 and ed < 0.0: out = maxf(out, -ed / dd.length())
	t.fu[y] = minf(fu, 1.0); t.fv[y] = minf(fv, 1.0); t.j1[y] = j1; t.j2[y] = j2; t.past[y] = out if out < 0.06 else 9.0

## How far off the sheets below each point was drawn: it is never held further off than that. What was drawn under a sheet stays under it.
func _drawn(t: Net) -> void:
	for x in t.on.size():
		var s := t.on[x]; var clear: float = float(t.o.radius) + float(s.o.radius)
		for k in t.n:
			var y := x * t.n + k; t.gap[y] = clear; if t.W[k] == 0.0 or not (t.upright and s.upright): continue
			_over(t, y, s, s.form, 0, t.form[k], true); if t.past[y] > 1.0: continue
			var j0 := t.cell[y]; var h := (t.form[k] - s.form[j0].lerp(s.form[t.j1[y]], t.fu[y]).lerp(s.form[t.j2[y]].lerp(s.form[t.j1[y] + t.j2[y] - j0], t.fu[y]), t.fv[y])).dot(s.out0[j0]) + t.past[y]
			t.gap[y] = -9.0 if h < -0.02 and t.past[y] == 0.0 else clampf(h - 0.001, -0.05, clear)

## The turn of every bone from its neighbours, and the way out of a sheet at every point.
func _turn(t: Net, i: int) -> void:
	var C := t.cols; var n := t.n; var a := i * n; var H := t.H; var R := t.R
	if C == 1:
		for k in n:
			var q: Quaternion
			if t.W[k] == 0.0: q = (_at[t.joint][i] as Transform3D).basis.get_rotation_quaternion()
			else: var f := _frame(t, i, t.low[k]); q = Quaternion(f * t.tan0[k], (H[a + k + (1 if k < n - 1 else 0)] - H[a + k - 1]).normalized()) * f
			if k > 0 and q.dot(Quaternion(R[a + k - 1].x, R[a + k - 1].y, R[a + k - 1].z, R[a + k - 1].w)) < 0.0: q = -q
			R[a + k] = Vector4(q.x, q.y, q.z, q.w)
		return
	var N := t.N; var held := (_at[t.joint][i] as Transform3D).basis.get_rotation_quaternion()
	for k in n:
		var r := k / C; var c := k % C; var right := k + 1 if c < C - 1 else (k + 1 - C if t.closed else k); var left := k - 1 if c > 0 else (k - 1 + C if t.closed else k)
		var tu := H[a + right] - H[a + left]; var tv := H[a + (k + C if r < t.rows - 1 else k)] - H[a + (k - C if r > 0 else k)]; N[a + k] = tu.cross(tv).normalized() * t.sign_
		if t.fixed: continue
		var q := (_face(tu, tv) * t.face0[k].inverse()).normalized() if t.W[k] > 0.0 else held; var was := R[a + k - n] if i > 0 else Vector4(q.x, q.y, q.z, q.w); var v := Vector4(q.x, q.y, q.z, q.w); R[a + k] = v if v.dot(was) >= 0.0 else -v
