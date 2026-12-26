extends RefCounted
## In the air nothing turns the body, so its angular momentum stays what it left the ground with: tucked it spins faster, open slower.
## Over each flight the root's turn is re-timed along its own keyed path so that L(f) = h(f) + J(f) n w(f) stays as near one vector as a
## turn about the keyed axis n can; the keyed total is kept, and what rides the body turns with it. Where that reads worse on QA SPIN the
## turn is held about the axis alone. A flight it cannot re-time is left and reported.
## Ported from CozyClay 3.3.10 src/motion3/fix/spin.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Inertia := preload("res://addons/godot_clay/motion3/qa/inertia.gd")
const Flight := preload("res://addons/godot_clay/motion3/qa/flight_checks.gd")
const Ballistic := preload("res://addons/godot_clay/motion3/fix/ballistic.gd")
const Gate := preload("res://addons/godot_clay/motion3/fix/flight_gate.gd")
const BACK_SHARE := 0.02          # the share of its total a turn may run backward and still be one turn
const SAME := 0.02                # what the vector re-time may read over the axis one: a tenth of SPIN_TOL
const PASSES := 3
const TURN := ["yaw", "pitch", "roll"]
const POLES := ["knee_l", "knee_r", "elbow_l", "elbow_r"]
const FEET := ["fyaw_l", "fyaw_r", "fpitch_l", "fpitch_r"]

static func _basis(yaw: float, pitch: float, roll: float) -> Basis: return M.ry(yaw) * (M.rx(pitch) * M.rz(roll))
static func _turn_of(baked: Dictionary, f: int) -> Basis: return _basis(Ch.num_at(baked, "yaw", f), Ch.num_at(baked, "pitch", f), Ch.num_at(baked, "roll", f))
## The frame pose.gd reads the poles in: the tilt frame past upright, else the yaw.
static func _pole_frame(e: Dictionary) -> Basis: var t: Variant = Pose.tilt_frame(e.yaw, e.pitch, e.roll); return t.R if t != null else M.ry(e.yaw)

## The keyed turn over frames a..b: {n, theta (rad along n per frame, 0 at a), total}, {back: true} when it turns back, null under MIN_TURN.
static func _keyed_turn(baked: Dictionary, a: int, b: int) -> Variant:
	var steps := []; var sum := Vector3.ZERO
	for f in range(a + 1, b + 1): var v := Inertia.rotation_vector(_turn_of(baked, f) * _turn_of(baked, f - 1).transposed()); steps.append(v); sum += v
	if rad_to_deg(sum.length()) < Flight.MIN_TURN: return null
	var n := sum / sum.length(); var theta := PackedFloat64Array([0.0]); var top := 0.0; var back := 0.0
	for v: Vector3 in steps: theta.append(theta[-1] + v.dot(n))
	var total := theta[-1]
	for i in theta.size(): top = maxf(top, theta[i]); back = maxf(back, top - theta[i]); theta[i] = minf(top, total)
	return {"back": true} if back > BACK_SHARE * total else {"n": n, "theta": theta, "total": total}

## The fractional frame from a where the keyed turn reaches angle t.
static func _frame_at(theta: PackedFloat64Array, t: float) -> float:
	var i := 1
	while i < theta.size() - 1 and theta[i] < t: i += 1
	var span := theta[i] - theta[i - 1]
	return i - 1 + (clampf((t - theta[i - 1]) / span, 0.0, 1.0) if span > 1e-12 else 0.0)

## Per air frame [h: the momentum the limbs carry, u: J n]; null on a rig missing a segment bone.
static func _measure(m: Motion, a: int, b: int, n: Vector3) -> Variant:
	var rows := []
	for i in range(a, b + 1):
		var at: Variant = Inertia.momentum_of(m.sk, m.frames, i, m.fps); var f := i + m.f0
		if at == null: return null
		var w := Inertia.rotation_vector(_turn_of(m.baked, f + 1) * _turn_of(m.baked, f - 1).transposed()).dot(n) * m.fps / 2.0; var u: Vector3 = at.J * n
		rows.append([V.of(at.L - u * w), V.of(u)])
	return rows

## x of the n x n system a x = y (elimination with partial pivoting).
static func _solve_linear(m: Array, y: Array) -> PackedFloat64Array:
	var n := y.size(); var a := []; var x := PackedFloat64Array(); x.resize(n)
	for i in n: a.append(PackedFloat64Array(m[i] + [y[i]]))
	for c in n:
		var p := c
		for r in range(c + 1, n): if absf(a[r][c]) > absf(a[p][c]): p = r
		var had: PackedFloat64Array = a[c]; a[c] = a[p]; a[p] = had
		for r in range(c + 1, n): var k: float = a[r][c] / a[c][c]; for j in range(c, n + 1): a[r][j] -= k * a[c][j]
	for r in range(n - 1, -1, -1):
		var s: float = a[r][n]
		for j in range(r + 1, n): s -= a[r][j] * x[j]
		x[r] = s / a[r][r]
	return x

## The root's speed per air frame that keeps h + w u nearest one vector in least squares, with sum wt w = target.
static func _rates(rows: Array, wt: PackedFloat64Array, target: float) -> PackedFloat64Array:
	var a := [[0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]]; var y := [0.0, 0.0, 0.0, target]; var out := PackedFloat64Array()
	for f in rows.size():
		var h: Array = rows[f][0]; var u: Array = rows[f][1]; var q := V.dot(u, u); var uh := V.dot(u, h)
		for i in 3:
			for j in 3: a[i][j] += wt[f] * ((1.0 if i == j else 0.0) - u[i] * u[j] / q)
			a[i][3] -= wt[f] * u[i] / q; a[3][i] += wt[f] * u[i] / q; y[i] += wt[f] * (h[i] - u[i] * uh / q)
		a[3][3] += wt[f] / q; y[3] += wt[f] * uh / q
	var c := _solve_linear(a, y)
	for r: Array in rows: out.append((V.dot(r[1], V.sub([c[0], c[1], c[2]], r[0])) + c[3]) / V.dot(r[1], r[1]))
	return out

## The same holding only the momentum about the keyed axis n at one value.
static func _axis_rates(rows: Array, wt: PackedFloat64Array, target: float, n: Array) -> PackedFloat64Array:
	var over := target; var under := 0.0; var out := PackedFloat64Array()
	for i in rows.size(): var j := V.dot(rows[i][1], n); over += wt[i] * V.dot(rows[i][0], n) / j; under += wt[i] / j
	for r: Array in rows: out.append((over / under - V.dot(r[0], n)) / V.dot(r[1], n))
	return out

## A foot's [fyaw, fpitch] once the body turns by d from Euler `was` to `now`: its toe direction turned by d and read back.
static func _foot_turned(toe: Vector3, was: Dictionary, now: Dictionary, d: Basis, fy: float, fp: float, near: float) -> Array:
	var phi := atan2(-toe.y, toe.z); var tw: Variant = Pose.tilt_frame(was.yaw, was.pitch, was.roll); var tn: Variant = Pose.tilt_frame(now.yaw, now.pitch, now.roll)
	var x := M.rx(fp) * Vector3(0, toe.y, toe.z); var want: Vector3 = tw.R * (M.ry(fy - tw.yaw) * x) if tw != null else M.ry(fy) * x
	var at: Vector3 = (d * want) * (tn.R as Basis) if tn != null else d * want; var yaw: float = (tn.yaw if tn != null else 0.0) + rad_to_deg(atan2(at.x, at.z))
	return [yaw + 360.0 * JS.round_i((near - yaw) / 360.0), clampf(rad_to_deg(atan2(-at.y, Vector2(at.x, at.z).length()) - phi), -60.0, 90.0)]

## Writes the turn at frame f: the original track's Euler at fractional frame u, and the riders, poles and feet turned with it.
static func _retime_frame(baked: Dictionary, orig: Dictionary, f: int, u: float, toes: Dictionary) -> void:
	var lo := floori(u); var hi: int = mini(lo + 1, orig.yaw.size() - 1); var t := u - lo; var e := {}; var was := {}
	for ch: String in TURN:
		e[ch] = orig[ch][lo] + (orig[ch][hi] - orig[ch][lo]) * t; was[ch] = orig[ch][f]
		if baked.has(ch): baked[ch][f] = e[ch]
	var d := _basis(e.yaw, e.pitch, e.roll) * _basis(was.yaw, was.pitch, was.roll).transposed(); var root := Ch.vec64_at(orig, "root", f); var dm := V.rows(d)
	for ch: String in Ballistic.RIDERS.slice(1): if orig.has(ch): Ch.put_vec(baked, ch, f, V.add(root, V.apply(dm, V.sub(Ch.vec64_at(orig, ch, f), root))))
	var pw := _pole_frame(was); var pn := _pole_frame(e)
	for ch: String in POLES: if orig.has(ch): Ch.put_vec(baked, ch, f, V.of((d * (pw * Ch.vec_at(orig, ch, f))) * pn))
	for k: String in ["l", "r"]:
		var y := "fyaw_" + k; var p := "fpitch_" + k
		if not orig.has(y): continue
		var near: float = orig[y][f] + e.yaw - was.yaw
		if not orig.has(p) or toes[k] == null: baked[y][f] = near; continue
		var at := _foot_turned(toes[k], was, e, d, orig[y][f], orig[p][f], near); baked[y][f] = at[0]; baked[p][f] = at[1]

## One re-time of run [a, b] with the given rates: {why ("" when it stands), moved (deg), d1 (what QA SPIN reads)}.
static func _attempt(m: Motion, a: int, b: int, turn: Dictionary, orig: Dictionary, toes: Dictionary, gate: Gate, d0: float, axis: bool) -> Dictionary:
	var moved := 0.0; var why := ""; var own := range(a + m.f0, b + m.f0 + 1); var first := a - 1 + m.f0
	for p in PASSES:
		var rows: Variant = _measure(m, a, b, turn.n)
		if rows == null: why = "the rig has no bone for a body segment, so its momentum cannot be read: left as keyed"; break
		var wt := PackedFloat64Array(); wt.resize(rows.size()); wt.fill(1.0); wt[0] = 1.5; wt[-1] = 1.5
		var w := _axis_rates(rows, wt, turn.total * m.fps, V.of(turn.n)) if axis else _rates(rows, wt, turn.total * m.fps); var ext := PackedFloat64Array([w[0]]); var th := 0.0
		for v in w: if not v > 0: why = "the limbs alone would turn the root backward: left as keyed"
		if why != "": break
		ext.append_array(w); ext.append(w[-1])
		for i in range(1, ext.size() - 1):
			th += (ext[i - 1] + ext[i]) / 2.0 / m.fps; moved = maxf(moved, absf(rad_to_deg(th - turn.theta[i])))
			_retime_frame(m.baked, orig, first + i, first + _frame_at(turn.theta, th), toes)
		Compile.solve(m, own)
	if why != "": return {"why": why, "moved": moved, "d1": 0.0}
	var hit: Variant = gate.hit(m, a, b); var d1 := Flight.run_drift(m, a, b)
	if hit != null: why = "re-timed, it would %s where the flight did not: left as it was" % Gate.says(hit)
	elif d1 > d0 and d1 > Flight.SPIN_TOL: why = "re-timed, it would drift more (%s -> %s): left as it was" % [JS.fixed(d0, 3), JS.fixed(d1, 3)]
	return {"why": why, "moved": moved, "d1": d1}

## Re-times the turn of each flight: {runs, frames, max (deg), drift: [before, after], at, axis?, left?, how}, or null.
static func spin_fix(m: Motion, runs: Array, gate: Gate) -> Variant:
	if not TURN.any(func(ch: String) -> bool: return m.baked.has(ch)): return null
	var at := []; var left := []; var axis := []; var toes := {}; var x := m.sk.index; var frames := 0; var most := 0.0; var before := 0.0; var after := 0.0; var names := TURN + Ballistic.RIDERS + POLES + FEET
	for k: String in Pose.SIDES: var side: String = Pose.SIDES[k]; toes[k] = m.sk.rest_world_pos[x[side + "ToeBase"]] - m.sk.rest_world_pos[x[side + "Foot"]] if x.has(side + "ToeBase") and x.has(side + "Foot") else null
	var zero := PackedFloat64Array(); zero.resize(m.frames.size() + m.f0)
	for r: Array in runs:
		var a: int = r[0]; var b: int = r[1]; var span := "f%d-f%d" % [a + m.f0, b + m.f0]
		var turn: Variant = _keyed_turn(m.baked, a - 1 + m.f0, b + 1 + m.f0)
		if turn == null or Ballistic.floats(m, a, b): continue
		if turn.has("back"): left.append({"at": span, "why": "the keyed turn turns back inside the flight: left as keyed"}); continue
		if not m.baked.has("root"): continue
		var orig := {}; var own := range(a + m.f0, b + m.f0 + 1); var d0 := Flight.run_drift(m, a, b); var was := Ballistic.keep(m, names, a, b)
		for ch: String in names: if m.baked.has(ch): orig[ch] = Ch.copy(m.baked[ch])
		for ch: String in TURN: if not orig.has(ch): orig[ch] = zero
		var pick := _attempt(m, a, b, turn, orig, toes, gate, d0, false)
		if pick.why != "" or pick.d1 > SAME:
			var kept := Ballistic.keep(m, names, a, b); var solved := m.frames.slice(a, b + 1); Ballistic.put_back(m, was, a); Compile.solve(m, own)
			var ax := _attempt(m, a, b, turn, orig, toes, gate, d0, true); var ref: float = d0 if ax.why != "" else ax.d1
			# the vector re-time stands only where it reads no more than SAME over the axis one, and under SPIN_TOL wherever that does
			if pick.why == "" and pick.d1 <= ref + SAME and (pick.d1 <= Flight.SPIN_TOL or ref > Flight.SPIN_TOL):
				Ballistic.put_back(m, kept, a)
				for i in solved.size(): m.frames[a + i] = solved[i]
			else:
				pick = ax
				if ax.why == "": axis.append(span)
		if pick.why != "": Ballistic.put_back(m, was, a); Compile.solve(m, own); left.append({"at": span, "why": pick.why}); continue
		before = maxf(before, d0); after = maxf(after, pick.d1); at.append(span); frames += b - a + 1; most = maxf(most, pick.moved)
	if at.is_empty() and left.is_empty(): return null
	var out := {"runs": at.size(), "frames": frames, "max": JS.round_to(most, 1), "drift": [JS.round_to(before, 3), JS.round_to(after, 3)], "at": at}
	if axis.size(): out.axis = axis
	if left.size(): out.left = left
	out.how = "the root's turn re-timed in the air so the angular momentum about the centre of mass stays constant (faster tucked, slower open), the keyed total turn kept" + ("; axis: flights held along the turn's axis alone, where holding the whole vector read worse on SPIN" if axis.size() else "")
	return out
