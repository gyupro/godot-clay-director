extends RefCounted
## What gravity and the conservation of angular momentum say about a body: DROP (falling faster than a support allows), SPIN (momentum
## that drifts in the air), and which pops a moved flight's push-off and impact excuse.
## Ported from CozyClay 3.3.10 src/motion3/qa/flight-checks.js (AGPL-3.0-or-later). Runs are [[a, b]] indexes of m.frames.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const Selves := preload("res://addons/godot_clay/motion3/qa/hints_self.gd")
const Style := preload("res://addons/godot_clay/motion3/qa/style.gd")
const Inertia := preload("res://addons/godot_clay/motion3/qa/inertia.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const DROP_LIMIT := 1.1           # g the hips of a supported body may fall at
const SPIN_TOL := 0.2             # the share of the mean momentum one air frame may drift
const MIN_TURN := 30.0
const SPIN_OMEGA := 4.0 * PI
const MIN_RUN := 4                # FLOAT and SPIN read runs of this many frames, the flight fixes from MIN_FLIGHT
const MIN_FLIGHT := 3
const OVER := 180.0
const TURNING := 2.0
const STILL := 0.01
const POP_HARD := 0.25            # m/frame^2 past which a pop blocks a take (blocking.js)

## True when anchor `name` can carry the body at frame f: nothing that rides the body or its hands.
static func _anchor_carries(m: Motion, name: String, f: int) -> bool:
	var a: Variant = m.spec.get("anchors", {}).get(name)
	if a == null: return false
	if a.get("kind") in ["world", "person"]: return true
	return a.get("kind") == "object" and not Carried.is_follow(m.spec.get("objects", {}).get(Obj.mover_of(m.spec, m.scene, a.object))) and Obj.hand_of(m, a.object, f) == ""

## True when a hand carries the body at index i: its target on a carrying anchor, or, off its anchors, still in the world.
static func _pinned(m: Motion, i: int) -> bool:
	var c: Dictionary = m.frames[i].c; var f := i + m.f0; var n := m.frames.size() + m.f0
	for k: String in ["l", "r"]:
		if not c.get("armw_" + k, 0.0) >= 0.5: continue
		var on := 0.0; var carrying := 0.0
		for ch: String in c:
			if not ch.begins_with("w_") or not ch.ends_with("_" + k) or not c[ch] is float: continue
			on += c[ch]
			if _anchor_carries(m, ch.substr(2, ch.length() - 4), f): carrying += c[ch]
		if carrying >= 0.5: return true
		if on >= 0.5 or not m.baked.has("hand_" + k): continue
		if (Ch.vec_at(m.baked, "hand_" + k, mini(n - 1, f + 1)) - Ch.vec_at(m.baked, "hand_" + k, maxi(0, f - 1))).length() < STILL: return true
	return false

static func _long(runs: Array, least: int) -> Array: return runs.filter(func(r: Array) -> bool: return r[1] - r[0] + 1 >= least)

## The runs a retime leaves alone: MIN_FLIGHT frames or more whose hips fall, or too short for FLOAT to read.
static func falling_runs(m: Motion, runs: Array) -> Array:
	return _long(runs, MIN_FLIGHT).filter(func(r: Array) -> bool: return r[1] - r[0] + 1 < MIN_RUN or Style.missing_fall(m, r[0], r[1]) <= Style.FLOAT_LIMIT)

## The spans of the runs no hand carries the body in.
static func _free_spans(m: Motion, runs: Array, least := MIN_RUN) -> Array:
	var keep := []
	for r: Array in _long(runs, least):
		var from: int = r[0]
		for i in range(r[0], r[1] + 2): if i > r[1] or _pinned(m, i):
			if i - from >= least: keep.append([from, i - 1])
			from = i + 1
	return keep

## The flights the flight fixes can move: free spans with a frame on each side.
static func flights(m: Motion, runs: Array) -> Array:
	return _free_spans(m, runs, MIN_FLIGHT).filter(func(r: Array) -> bool: return r[0] >= 1 and r[1] <= m.frames.size() - 2)

## Per frame a..b how far L along the flight's mean momentum axis is from the mean, as a share; null where it cannot be read.
static func _deviations(m: Motion, a: int, b: int) -> Variant:
	if a < 1 or b > m.frames.size() - 2 or b < a: return null
	var all := []; var mean := Vector3.ZERO
	for f in range(a, b + 1):
		var at: Variant = Inertia.momentum_of(m.sk, m.frames, f, m.fps)
		if at == null: return null
		all.append(at); mean += at.L
	mean /= all.size(); var size := mean.length(); var u := mean / (size if size > 0 else 1.0); var iu := 0.0
	for x: Dictionary in all: iu += (x.J.x.x + x.J.y.y + x.J.z.z) / 3.0 if size < 1e-9 else u.dot(x.J * u)
	var ref := maxf(size, maxf(iu / all.size() * SPIN_OMEGA, 1e-9)); var out := PackedFloat64Array()
	for x: Dictionary in all: out.append(x.L.length() / ref if size < 1e-9 else absf(x.L.dot(u) - size) / ref)
	return out

## The worst SPIN deviation over free span [a, b].
static func run_drift(m: Motion, a: int, b: int) -> float:
	var d: Variant = _deviations(m, a + 1, b - 1); var worst := 0.0
	if d != null: for v: float in d: worst = maxf(worst, v)
	return worst

## The POP issues of the frames as they are, by "<joint> <index>".
static func pops_of(m: Motion) -> Dictionary:
	var at := {}; var push := func(kind: String, msg: String, f: int, value: float, limit: float) -> void: at["%s %d" % [msg.get_slice(" ", 0), f]] = Sev.issue(kind, msg, f, value, limit)
	Style.pop_checks(m, Checks.limits_of(m.spec.get("checks", {})), push)
	return at

## The push-off and impact frames of flight [a, b].
static func contact_frames(a: int, b: int) -> Array: return [a - 1, a, a + 1, b + 1, b + 2, b + 3]

## The general issues with the POPs a moved flight's contacts excuse left out: one stands where the joint popped before the move too, at
## the smaller size, and one the move added only over POP_HARD.
static func contact_pops(m: Motion, issues: Array) -> Array:
	if m.flight_runs.is_empty(): return issues
	var at := {}; var out := []
	for r: Array in m.flight_runs: for f: int in contact_frames(r[0], r[1]): at[f] = true
	for i: Dictionary in issues:
		if i.kind != "POP" or not at.has(i.frame): out.append(i); continue
		var was: Variant = m.flight_pops.get("%s %d" % [i.msg.get_slice(" ", 0), i.frame])
		if was != null: out.append(was if was.value < i.value else i)
		elif i.value > POP_HARD: out.append(i)
	return out

## Marks the frames of a turn over: the hips' up axis tilting TURNING deg a frame or more, OVER deg or more in one go.
static func _turning_over(m: Motion) -> PackedByteArray:
	var n := m.frames.size(); var h: int = m.sk.index.Hips; var over := PackedByteArray(); over.resize(n); var step := PackedFloat64Array(); step.resize(n)
	var rest := Vector3.UP * m.sk.rest_world_rot[h]; var up := func(f: int) -> Vector3: return m.frames[f].s.R[h] * rest
	for f in range(1, n): var a: Vector3 = up.call(f); var b: Vector3 = up.call(f - 1); step[f] = rad_to_deg(atan2(a.cross(b).length(), a.dot(b)))
	var f := 1
	while f < n:
		var e := f; var sum := 0.0
		while e < n and step[e] >= TURNING: sum += step[e]; e += 1
		if sum >= OVER: for q in range(f - 1, e): over[q] = 1
		f = e + 1
	return over

## DROP and SPIN issues; runs are the take's air runs.
static func flight_checks(m: Motion, runs: Array) -> Array:
	var n := m.frames.size(); var hips: int = m.sk.index.Hips; var g := 9.81 / (m.fps * m.fps); var issues := []; var skip := _turning_over(m); var down := PackedFloat64Array(); down.resize(n); var y := PackedFloat64Array()
	for r: Array in runs: for f in range(r[0], r[1] + 1): skip[f] = 1
	for f in n: y.append(m.frames[f].s.P[hips].y)
	for f in range(1, n - 1): down[f] = 0.0 if skip[f] else -(y[f + 1] - 2.0 * y[f] + y[f - 1]) / g
	var f := 1
	while f < n - 1:
		if not down[f] > DROP_LIMIT: f += 1; continue
		var e := f
		while e + 1 < n - 1 and down[e + 1] > DROP_LIMIT: e += 1
		if e > f: for q in range(f, e + 1): issues.append(Sev.issue("DROP", "hips %s at %.1f g with support" % ["stop rising" if y[q + 1] > y[q - 1] else "fall", down[q]], q, down[q], DROP_LIMIT))
		f = e + 1
	for r: Array in _free_spans(m, runs):
		# the takeoff and landing frames read the ground's push through their central difference
		var d: Variant = _deviations(m, r[0] + 1, r[1] - 1)
		if d != null: for i: int in d.size(): if d[i] > SPIN_TOL: issues.append(Sev.issue("SPIN", "angular momentum drifts in the air f%d-f%d" % [r[0] + m.f0, r[1] + m.f0], r[0] + 1 + i, d[i], SPIN_TOL))
	return issues

static func _r2(v: float) -> String: return JS.fixed(JS.round_to(v, 2), 2)

## A fall or a rise faster than the support allows: the frames it needs at 1 g.
static func drop_hint(x: X, g: Dictionary) -> Dictionary:
	var y := func(f: int) -> float: return x.joint(f, "Hips").y
	var fps := x.m.fps; var w: int = g.worstFrame; var lo := x.m.f0; var hi := lo + x.m.frames.size() - 1; var top: int = g.first; var bottom: int = g.last
	if y.call(w + 1) > y.call(w - 1):
		# the frame the hips stop rising (1 mm a frame) and their fastest rise before it
		var v := 0.0; var f: int = g.first
		while top < hi and y.call(top + 1) - y.call(top) > 1e-3: top += 1
		while f > lo and y.call(f) - y.call(f - 1) > 1e-3: v = maxf(v, y.call(f) - y.call(f - 1)); f -= 1
		var t := v * fps / 9.81; var need := ceili(t * fps)
		return {"cause": x.cause("root", w), "hint": "the hips stop a rise of %s m/s by f%d at up to %s g while a foot or the body is supported; a support only pushes, so stopping v m/s takes v/g = %s s (%d frames) even at 1 g: ease the root into its top over %d frames or more, or let the feet leave the ground (a hop)" % [_r2(v * fps), top, _r2(g.worst), _r2(t), need, need]}
	while top > lo and y.call(top - 1) - y.call(top) > 1e-3: top -= 1
	while bottom < hi and y.call(bottom) - y.call(bottom + 1) > 1e-3: bottom += 1
	var h: float = y.call(top) - y.call(bottom); var t := sqrt(2.0 * maxf(0.0, h) / 9.81); var need := ceili(t * fps)
	# the keys' curve peaks near twice its mean and falls with the square of its span: the low point also has to bring this peak under the limit
	var low := maxi(need, ceili((bottom - top) * sqrt(g.worst / DROP_LIMIT)))
	return {"cause": x.cause("root", w), "hint": "the hips drop %s m over %d frames (f%d-f%d) at up to %s g while a foot or the body is supported; a drop of h m takes sqrt(2h/g) = %s s (%d frames) even at 1 g: key the root's low point at f%d or later, or brace earlier: put a hand on the ground or an object before f%d so the arms take the fall" % [_r2(h), bottom - top, top, bottom, _r2(g.worst), _r2(t), need, top + low, g.first]}

## Momentum that drifts in the air, and what the spin fix did about this flight.
static func spin_hint(x: X, g: Dictionary) -> Dictionary:
	var ch := "pitch"; var lo := x.m.f0; var hi := lo + x.m.frames.size() - 1; var span: String = g.subject.get_slice(" ", g.subject.get_slice_count(" ") - 1); var from := int(span.get_slice("-", 0).substr(1)); var to := int(span.get_slice("-", 1).substr(1))
	for c: String in ["pitch", "roll", "yaw"]: if x.keys(c).size(): ch = c; break
	var key := "key the %s so the turn is fastest where the limbs are pulled in" % ch; var spin: Variant = x.m.fixed.get("spin"); var fix: Variant = x.spec.get("fix"); var on: Variant = x.fix_of("spin"); var next := ""
	if spin is Dictionary: for l: Dictionary in spin.get("left", []): if Selves.overlaps(l.at, from, to): next = "fix.spin left this flight (%s): %s" % [l.why, key]; break
	if next != "": pass
	elif from == lo or to == hi: next = "the take cuts this flight, so fix.spin has no takeoff or landing to keep: give it a frame on each side, or " + key
	elif spin is Dictionary and spin.get("at", []).any(func(at: String) -> bool: return Selves.overlaps(at, from, to)): next = "fix.spin re-timed the root's %s here and this drift stays: %s" % [ch, key]
	elif (fix is bool and not fix) or (on is bool and not on): next = "fix.spin is off for this take: turn it on, or " + key
	elif Style.missing_fall(x.m, from - lo, to - lo) > Style.FLOAT_LIMIT: next = "the hips do not fall here (FLOAT), so fix.spin leaves it: stage the fall first (FLOAT's hint)"
	else: next = "the root turns less than %d deg from takeoff to landing, so fix.spin has no turn to re-time and the limbs alone swing the body (a tuck in a hop with no turn): key a counter-turn of the root against the swing, or a smaller tuck" % MIN_TURN
	return {"cause": x.cause(ch, g.worstFrame), "hint": "in the air the angular momentum about the centre of mass drifts %d%% from its mean over f%d-f%d (limit %d%%): a body turns faster tucked and slower open (I w stays constant). %s" % [JS.round_i(g.worst * 100.0), g.first, g.last, JS.round_i(SPIN_TOL * 100.0), next]}
