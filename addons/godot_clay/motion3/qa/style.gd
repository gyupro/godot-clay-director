extends RefCounted
## Style quantities (speed, acceleration, balance, bend) are measured and judged only when checks.limits names them; a one-frame pop
## and a body that floats are errors. Ported from CozyClay 3.3.10 src/motion3/qa/style.js (AGPL-3.0-or-later).
## i is an index of m.frames; runs are [[a, b]] of such indexes.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Com := preload("res://addons/godot_clay/motion3/qa/com.gd")
const Support := preload("res://addons/godot_clay/motion3/qa/support.gd")
const Relaxed := preload("res://addons/godot_clay/motion3/qa/relaxed.gd")
const SPEED_JOINTS := ["Hips", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot", "LeftLeg", "RightLeg", "LeftForeArm", "RightForeArm"]
const CORE := ["Hips", "Head"]
const BENDS := [["knee_l", "LeftUpLeg", "LeftLeg", "LeftFoot"], ["knee_r", "RightUpLeg", "RightLeg", "RightFoot"], ["elbow_l", "LeftArm", "LeftForeArm", "LeftHand"], ["elbow_r", "RightArm", "RightForeArm", "RightHand"]]
const TIE := 1e-6                  # an eased start has exactly twice the next frame's acceleration: 32-bit positions must not make it a pop
const POP_RATIO := 2.0            # a pop's acceleration is more than this many times the level around it
const FLOAT_LIMIT := 0.75         # the share of gravity an airborne run may miss
const STILL := 0.05
const FLOOR_REST := ["hips", "torso_lo", "torso_hi"]
const FLOOR_TOL := 0.04
const HAND_DOWN := 0.06

## Over the take's frames, or the `own` ones: per SPEED_JOINT {j, core, v (m/frame, from i-1), a (m/frame^2, from i-2), A (its vector)}, 0 where undefined.
static func kinematics(m: Motion, own: Variant = null) -> Array:
	var frames: Array = m.frames if own == null else own; var n := frames.size()
	return SPEED_JOINTS.map(func(j: String) -> Dictionary:
		var b: int = m.sk.index[j]; var v := PackedFloat64Array(); var a := PackedFloat64Array(); var acc := PackedVector3Array(); v.resize(n); a.resize(n); acc.resize(n); var x := PackedVector3Array()
		for f in n: x.append(frames[f].s.P[b])
		for f in range(1, n): v[f] = (x[f] - x[f - 1]).length()
		for f in range(2, n): acc[f] = (x[f] - x[f - 1]) - (x[f - 1] - x[f - 2]); a[f] = acc[f].length()
		return {"j": j, "core": j in CORE, "v": v, "a": a, "A": acc})

## The level around f a pop is measured against: the largest acceleration 2 and 3 frames away, or what the neighbours carry in f's own
## direction less what turns back (a burst of a hard move, not a glitch).
static func _pop_level(k: Dictionary, f: int) -> float:
	var a: PackedFloat64Array = k.a; var n := a.size(); var far := 0.0
	for q: int in [f - 3, f - 2, f + 2, f + 3]: if q >= 2 and q < n: far = maxf(far, a[q])
	if not a[f] > 0: return far
	var top := -INF; var back := 0.0
	for q: int in [f - 1, f + 1]: if q >= 2 and q < n: var along: float = k.A[q].dot(k.A[f]) / a[f]; top = maxf(top, along); back = minf(back, along)
	return far if top == -INF else maxf(far, top + back)
static func is_pop(k: Dictionary, f: int, floor_at: float) -> bool: return k.a[f] > floor_at and k.a[f] > POP_RATIO * _pop_level(k, f) + TIE

static func pop_checks(m: Motion, limits: Dictionary, push: Callable, own: Variant = null) -> void:
	for k: Dictionary in kinematics(m, own):
		var least: float = limits.accCore if k.core else limits.accLimb
		for f in range(2, k.a.size()): if is_pop(k, f, least): push.call("POP", "%s accel %.2f cm/f^2 in one frame" % [k.j, k.a[f] * 100.0], f, k.a[f], least)

## True when the floor under the trunk or a declared support (checks.supports) carries the body at i.
static func _supported(m: Motion, i: int, supports: Array) -> bool:
	var p: PackedVector3Array = m.frames[i].s.P; var x := m.sk.index; var caps := G.capsules_for(m.sk)
	for c: Array in caps: if c[0] in FLOOR_REST and minf(p[x[c[1]]].y, p[x[c[2]]].y) - c[3] < FLOOR_TOL: return true
	if supports.is_empty(): return false
	var objs := Ground.objects(m, i)
	for sp: Dictionary in supports:
		if not objs.has(sp.get("object")): continue
		var gap := capsule_gap(m, i, sp.get("part", "hips"), objs[sp.object])
		if gap < sp.get("tol", 0.04): return true
	return false

## How far capsule `part`'s surface is from a box at i, INF for an unknown part.
static func capsule_gap(m: Motion, i: int, part: String, box: Dictionary) -> float:
	var p: PackedVector3Array = m.frames[i].s.P; var gap := INF
	for c: Array in G.capsules_for(m.sk):
		if c[0] != part: continue
		for q in G.seg_points(p[m.sk.index[c[1]]], p[m.sk.index[c[2]]]): gap = minf(gap, G.sd_box(q, box))
		return gap - c[3]
	return INF

## Per frame: "held" where a support carries the body, null with no foot on the ground, else com.gd's balance.
static func balance_frames(m: Motion, supports := []) -> Array:
	return range(m.frames.size()).map(func(i: int) -> Variant: return "held" if _supported(m, i, supports) else Com.balance_at(m, i))

static func _hand_down(m: Motion, i: int) -> bool:
	var p: PackedVector3Array = m.frames[i].s.P
	for j: String in ["LeftHand", "LeftHandMiddle1", "RightHand", "RightHandMiddle1"]: var b := m.sk.at(j); if b >= 0 and p[b].y - Ground.ground_y(m, i, p[b]) < HAND_DOWN: return true
	return false

## Runs with both soles 2 cm or more above the ground, no hand on it, no support and (skin) no skin on a surface.
static func air_runs(m: Motion, supports := [], skin := true) -> Array:
	var runs := []; var open := false
	for i in m.frames.size():
		var air := true
		for side: String in ["Left", "Right"]: if air: var sp := Ground.ground_sole(m, i, side); air = minf(sp.heel.y, sp.ball.y) >= 0.02
		air = air and not _hand_down(m, i) and not _supported(m, i, supports) and not (skin and Support.skin_carries(m, i))
		if air and open: runs[-1][1] = i
		elif air: runs.append([i, i])
		open = air
	return runs

## The share of gravity the hips miss over air run [a, b].
static func missing_fall(m: Motion, a: int, b: int) -> float:
	var n := m.frames.size(); var hips: int = m.sk.index.Hips; var g := 9.81 / (m.fps * m.fps); var y := func(f: int) -> float: return m.frames[clampi(f, 0, n - 1)].s.P[hips].y
	var into: float = y.call(a) - y.call(a - 1) if a > 0 else y.call(a + 1) - y.call(a); var out: float = y.call(b + 1) - y.call(b) if b < n - 1 else y.call(b) - y.call(b - 1)
	return 1.0 - (into - out) / (b - a + 1) / g

## FLOAT issues: 4 or more frames off the ground in which the hips do not fall.
static func float_checks(m: Motion, runs: Array) -> Array:
	var issues := []
	for r: Array in runs:
		if r[1] - r[0] + 1 < 4: continue
		var missing := missing_fall(m, r[0], r[1])
		if missing <= FLOAT_LIMIT: continue
		for f in range(r[0], r[1] + 1): issues.append(Sev.issue("FLOAT", "no foot on the ground f%d-f%d, hips fall at %d%% of g" % [r[0] + m.f0, r[1] + m.f0, JS.round_i(maxf(0.0, 1.0 - missing) * 100.0)], f, missing, FLOAT_LIMIT))
	return issues


## The style checks the spec opted into by naming their limit; `limits` is QA's merged with them.
static func style_checks(m: Motion, checks: Dictionary, limits: Dictionary) -> Array:
	var own: Dictionary = checks.get("limits", {}); var issues := []; var push := Sev.pusher(issues); var n := m.frames.size()
	if own.is_empty(): return issues
	var knees := G.bends(m.sk, m.frames, BENDS[0].slice(1) + BENDS[1].slice(1)) if own.has("knee") else PackedFloat64Array()
	for k: Dictionary in kinematics(m):
		var vk := "speedCore" if k.core else "speedLimb"; var ak := "accCore" if k.core else "accLimb"
		for f in range(1, n):
			if own.has(vk) and k.v[f] > limits[vk]: push.call("SPEED", "%s %.1f cm/frame" % [k.j, k.v[f] * 100.0], f, k.v[f], limits[vk])
			if own.has(ak) and f > 1 and k.a[f] > limits[ak] and not is_pop(k, f, limits[ak]): push.call("ACC", "%s accel %.2f cm/f^2" % [k.j, k.a[f] * 100.0], f, k.a[f], limits[ak])
	if own.has("knee"): for f in n: for b: Array in BENDS.slice(0, 2):
		var deg := knees[f * 2 + (0 if b[0] == "knee_l" else 1)]
		if deg > limits.knee: push.call("KNEE", "%s knee bent %.0fdeg" % ["Left" if b[0] == "knee_l" else "Right", deg], f, deg, limits.knee)
	if own.has("balance"):
		var at := balance_frames(m, checks.get("supports", []))
		for f in n:
			if at[f] == null: push.call("BALANCE", "no foot on the ground", f, 0.0, 0.0)
			elif at[f] is Dictionary and -at[f].margin > limits.balance: push.call("BALANCE", "centre of mass outside the feet", f, -at[f].margin, limits.balance)
	return issues

static func _peak(arr: PackedFloat64Array, k: float, f0: int) -> Array:
	var at := 0
	for f in range(1, arr.size()): if arr[f] > arr[at]: at = f
	return [JS.round_to(arr[at] * k, 2), at + f0]

## Measurements, not verdicts: {units, peaks {joint: {speed, accel}}, balance {min, outside?, air?}, bend, relaxed?}, [value, frame] each.
static func observe_motion(m: Motion, checks := {}) -> Dictionary:
	var peaks := {}; var supports: Array = checks.get("supports", []); var f0 := m.f0
	for k: Dictionary in kinematics(m): var v := _peak(k.v, m.fps, f0); if v[0] >= STILL: peaks[k.j] = {"speed": v, "accel": _peak(k.a, m.fps * m.fps, f0)}
	var balance := {"min": null}; var outside := []; var at := balance_frames(m, supports)
	for f in at.size():
		if not at[f] is Dictionary: continue
		var margin: float = at[f].margin
		if balance.min == null or margin < balance.min[0]: balance.min = [JS.round_to(margin, 2), f + f0]
		if margin < 0: outside = [f + f0 if outside.is_empty() else outside[0], f + f0]
	var air := air_runs(m, supports).slice(0, 4).map(func(r: Array) -> Array: return [r[0] + f0, r[1] + f0])
	if outside.size(): balance.outside = outside
	if air.size(): balance.air = air
	var bend := {}; var at_bend := 0; var degs := G.bends(m.sk, m.frames, BENDS[0].slice(1) + BENDS[1].slice(1) + BENDS[2].slice(1) + BENDS[3].slice(1))
	for b: Array in BENDS:
		var best := 0.0; var where := f0
		for f in m.frames.size(): var d := degs[f * 4 + at_bend]; if d > best: best = d; where = f + f0
		bend[b[0]] = [JS.round_i(best), where]; at_bend += 1
	var out := {"units": "[value, frame]; speed m/s, accel m/s^2, balance m inside the feet (< 0 outside), bend deg (0 straight)", "peaks": peaks, "balance": balance, "bend": bend}
	var relaxed := Relaxed.relaxed_checks(m, checks)
	if relaxed.size(): out.relaxed = relaxed
	return out

## Per frame how many times too fast the motion is by what QA reports: pops against their surroundings, and the limits the spec opted into.
static func speed_excess(m: Motion, own: Dictionary, limits: Dictionary) -> PackedFloat64Array:
	var e := PackedFloat64Array(); e.resize(m.frames.size())
	for k: Dictionary in kinematics(m):
		var vk := "speedCore" if k.core else "speedLimb"; var ak := "accCore" if k.core else "accLimb"
		for f in range(1, e.size()):
			if own.has(vk): e[f] = maxf(e[f], k.v[f] / limits[vk])
			if f < 2: continue
			if is_pop(k, f, limits[ak]): e[f] = maxf(e[f], sqrt(k.a[f] / maxf(limits[ak], POP_RATIO * _pop_level(k, f))))
			if own.has(ak): e[f] = maxf(e[f], sqrt(k.a[f] / limits[ak]))
	return e
