extends RefCounted
## Measured, not judged (observations.life): how mechanical a take reads: parts that start and stop on one frame, keys on a grid, jerks,
## mirrored limbs, dead stretches, and how far the head leads the pelvis. Ported from CozyClay 3.3.10 src/motion3/qa/motion-life.js
## (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Inertia := preload("res://addons/godot_clay/motion3/qa/inertia.gd")
const CHAINS := ["Hips", "Spine", "Spine2", "Head", "LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftHand", "RightHand", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg", "LeftFoot", "RightFoot"]
const MOVE := 0.25                # a part moves above this many deg (cm) a frame
const HOLD := 3
const START := 0.2
const SYNC_MIN := 4
const SYNC_SHARE := 0.6
const GAP := 3
const GRID_CV := 0.15
const GRID_KEYS := 4
const HALF_SHARE := 0.7
const SPIKE := 4.0
const JERK_FLOOR := 20.0
const WALK_SPEED := 0.25
const FOOT_STILL := 0.005
const WINDOW := 48
const TWIN := 0.9
const TWIN_SWEEP := 15.0
const DEAD := 1e-4
const LAG := 10
const LEAD_TURN := 15.0
const LIFE_UNITS := "life (warnings, not QA): [share or s, worst f0, f1]; keys [gap cv, even channels, half-second share]; jerk [p95 m/s^3, joint, spikes]; lead [frames the head turns before the pelvis, correlation]"

static func _p95(xs: PackedFloat64Array) -> float:
	var s := xs.duplicate(); s.sort()
	return s[mini(s.size() - 1, floori(0.95 * s.size()))] if s.size() else 0.0
static func _cv(gaps: Array) -> float:
	var m := 0.0; var v := 0.0
	for g: float in gaps: m += g / gaps.size()
	for g: float in gaps: v += (g - m) * (g - m) / gaps.size()
	return sqrt(v) / m if m > 0 else 0.0
static func _pearson(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	var n := a.size(); var ma := 0.0; var mb := 0.0; var ab := 0.0; var aa := 0.0; var bb := 0.0
	for i in n: ma += a[i] / n; mb += b[i] / n
	for i in n: ab += (a[i] - ma) * (b[i] - mb); aa += (a[i] - ma) * (a[i] - ma); bb += (b[i] - mb) * (b[i] - mb)
	return ab / sqrt(aa * bb) if aa > 0 and bb > 0 else 0.0

## Per part its activity at each frame: its local turn in deg, for the hips the larger of their world turn and travel in cm.
static func _activities(m: Motion) -> Array:
	return CHAINS.map(func(j: String) -> PackedFloat64Array:
		var b: int = m.sk.index[j]; var p := -1 if j == "Hips" else m.sk.parent[b]; var act := PackedFloat64Array(); act.resize(m.frames.size()); var prev := Basis()
		for f in m.frames.size():
			var s: Sk.State = m.frames[f].s; var l := s.R[b] if p < 0 else s.R[p].transposed() * s.R[b]
			if f: act[f] = rad_to_deg(Inertia.rotation_vector(l * prev.transposed()).length()); if p < 0: act[f] = maxf(act[f], (s.P[b] - m.frames[f - 1].s.P[b]).length() * 100.0)
			prev = l
		return act)

## The moves between holds: [[a, b]] runs of frames where some part moves, gaps under HOLD frames joined.
static func _moves(acts: Array, n: int) -> Array:
	var runs := []; var a := -1; var quiet := 0
	for f in range(1, n):
		if acts.any(func(act: PackedFloat64Array) -> bool: return act[f] > MOVE):
			if a < 0: a = f
			quiet = 0
		elif a >= 0:
			quiet += 1
			if quiet >= HOLD: runs.append([a, f - quiet]); a = -1; quiet = 0
	if a >= 0: runs.append([a, n - 1 - quiet])
	return runs.filter(func(r: Array) -> bool: return r[1] - r[0] >= 3)

static func _parts_in(list: Array, from: int, to: int) -> int:
	var set := {}
	for i in range(from, to): set[list[i][1]] = true
	return set.size()

## The share of transitions (starts or stops of several parts close together) in which most parts go on one frame, outside walks.
static func _sync_of(acts: Array, walking: PackedByteArray, n: int) -> Dictionary:
	var events := [[], []]; var total := 0; var synced := 0; var worst: Variant = null
	for j in acts.size():
		var act: PackedFloat64Array = acts[j]; var level := PackedFloat64Array()
		for v in act: if v > MOVE: level.append(v)
		level.sort()
		var least := maxf(MOVE, START * (level[floori(0.9 * level.size())] if level.size() else 0.0))
		for f in range(1, n):
			if walking[f]: continue
			if act[f] > least and not act[f - 1] > least:
				var q := 1
				while q <= HOLD and f - q >= 0 and not act[f - q] > least: q += 1
				if q > HOLD or f - q < 0: events[0].append([f, j])
			if not act[f] > least and act[f - 1] > least:
				var q := 0
				while q < HOLD and f + q < n and not act[f + q] > least: q += 1
				if q >= HOLD and f + q < n: events[1].append([f - 1, j])
	for list: Array in events:
		list.sort()
		var i := 0
		while i < list.size():
			var k := i + 1
			while k < list.size() and list[k][0] - list[k - 1][0] <= GAP: k += 1
			var from := i; var parts := _parts_in(list, i, k); i = k
			if parts < SYNC_MIN: continue
			var best := 0; var at: int = list[from][0]; var x := from
			for y in range(from, k):
				while list[y][0] - list[x][0] > 2: x += 1
				var c := _parts_in(list, x, y + 1)
				if c > best: best = c; at = list[x][0]
			total += 1
			if best >= maxi(SYNC_MIN, ceili(SYNC_SHARE * parts)): synced += 1
			var share := best / float(parts)
			if worst == null or share > worst.share or (share == worst.share and best > worst.k): worst = {"share": share, "k": best, "of": parts, "at": [at, at + 2]}
	return {"score": JS.round_to(synced / float(total), 2) if total else 0.0, "total": total, "worst": worst}

static func _gaps(frames: Dictionary) -> Array:
	var s := frames.keys(); s.sort()
	return range(1, s.size()).map(func(i: int) -> float: return s[i] - s[i - 1])

## The spec's keys: cv of all key gaps, the channels keyed on an even grid, the share on half seconds.
static func _keys_of(keys: Array, fps: float) -> Dictionary:
	var per := {}; var all := {}; var grid := []; var eligible := 0; var half := JS.round_i(fps / 2.0)
	for k: Variant in keys:
		if not k is Dictionary or not JS.is_num(k.get("f")): continue
		all[float(k.f)] = true
		for ch: String in k.get("set", {}): per.get_or_add(ch, {})[float(k.f)] = true
	for ch: String in per: if per[ch].size() >= GRID_KEYS: eligible += 1; if _cv(_gaps(per[ch])) < GRID_CV: grid.append(ch)
	var inner := all.keys().filter(func(f: float) -> bool: return f > 0)
	return {"cv": JS.round_to(_cv(_gaps(all)), 2) if all.size() >= GRID_KEYS else null, "grid": grid, "eligible": eligible,
		"half_sec": JS.round_to(inner.filter(func(f: float) -> bool: return fmod(f, half) == 0).size() / float(inner.size()), 2) if inner.size() >= GRID_KEYS else null}

static func _jerk_of(m: Motion, moving: PackedByteArray) -> Dictionary:
	var k3 := pow(m.fps, 3); var top := [0.0, null]; var worst: Variant = null; var spikes := {}; var n := m.frames.size()
	for j: String in CHAINS:
		var b: int = m.sk.index[j]; var x := PackedVector3Array(); var jerk := PackedFloat64Array(); jerk.resize(n); var on := PackedFloat64Array()
		for f in n: x.append(m.frames[f].s.P[b])
		for f in range(3, n):
			jerk[f] = ((x[f] - x[f - 1]) - (x[f - 1] - x[f - 2]) * 2.0 + (x[f - 2] - x[f - 3])).length() * k3
			if moving[f]: on.append(jerk[f])
		var level := _p95(on)
		if level > top[0]: top = [JS.round_to(level, 2), j]
		for f in range(3, n):
			if jerk[f] <= maxf(JERK_FLOOR, SPIKE * level): continue
			spikes[f] = true; var ratio := jerk[f] / maxf(level, 1e-9)
			if worst == null or ratio > worst.ratio: worst = {"ratio": ratio, "f": f, "j": j}
	return {"p95": top, "spikes": spikes.size(), "worst": worst}

## Bend angles (deg) of one side's limb: [elbow, shoulder] or [knee, hip].
static func _bends(sk: Sk, s: Sk.State, side: String, arm: bool) -> Vector2:
	var x := sk.index; var up := s.P[x.Spine2] - s.P[x.Hips]; var j: Array = [x[side + "Arm"], x[side + "ForeArm"], x[side + "Hand"]] if arm else [x[side + "UpLeg"], x[side + "Leg"], x[side + "Foot"]]; var u := s.P[j[1]] - s.P[j[0]]
	return Vector2(M.angle(u, s.P[j[2]] - s.P[j[1]]), M.angle(u, up if arm else -up))

## The share of WINDOW-frame windows in which the left and right limb bend together, for the arms and the legs.
static func _twin_of(m: Motion, walking: PackedByteArray) -> Dictionary:
	var res := {}; var n := m.frames.size()
	for name: String in ["arms", "legs"]:
		var left := PackedVector2Array(); var right := PackedVector2Array(); var windows := 0; var twins := 0; var worst: Variant = null
		for fr: Dictionary in m.frames: left.append(_bends(m.sk, fr.s, "Left", name == "arms")); right.append(_bends(m.sk, fr.s, "Right", name == "arms"))
		for a in range(1, n - WINDOW + 1, WINDOW / 4):
			if walking.slice(a, a + WINDOW).has(1): continue
			var dl := PackedFloat64Array(); var dr := PackedFloat64Array(); var sl := 0.0; var sr := 0.0
			for f in range(a, a + WINDOW): for i in 2: dl.append(left[f][i] - left[f - 1][i]); dr.append(right[f][i] - right[f - 1][i]); sl += absf(dl[-1]); sr += absf(dr[-1])
			if sl < TWIN_SWEEP or sr < TWIN_SWEEP: continue
			var c := _pearson(dl, dr); windows += 1
			if c > TWIN: twins += 1
			if worst == null or c > worst.c: worst = {"c": c, "at": [a, a + WINDOW - 1]}
		res[name] = {"score": JS.round_to(twins / float(windows), 2) if windows else 0.0, "windows": windows, "worst": worst}
	return res

## Runs of a second or more with no joint moving, outside still goals: {frames, best: [a, b] or null}.
static func _dead_of(m: Motion) -> Dictionary:
	var n := m.frames.size(); var still := PackedByteArray(); still.resize(n); var best: Variant = null; var frames := 0; var a := -1
	for g: Variant in m.spec.get("goals", []):
		if g is Dictionary and g.has("still") and g.get("at") is Array and g.at.size(): for f in range(maxi(0, JS.round_i(g.at[0])), mini(n - 1, JS.round_i(g.at[-1])) + 1): still[f] = 1
	for f in range(1, n + 1):
		var dead := f < n and not still[f]
		if dead: var p: PackedVector3Array = m.frames[f].s.P; var q: PackedVector3Array = m.frames[f - 1].s.P; for j in p.size(): if (p[j] - q[j]).length() >= DEAD: dead = false; break
		if dead:
			if a < 0: a = f
			continue
		if a >= 0 and f - a >= m.fps:
			frames += f - a
			if best == null or f - a > best[1] - best[0] + 1: best = [a, f - 1]
		a = -1
	return {"frames": frames, "best": best}

## [lag, correlation] of the head's yaw change against the pelvis's (lag > 0: the head first), null without a turn.
static func _lead_of(m: Motion) -> Variant:
	var x := m.sk.index; var n := m.frames.size(); var dp := PackedFloat64Array(); var dh := PackedFloat64Array(); var heading := 0.0; var lo := 0.0; var hi := 0.0; var was := Vector2.ZERO
	for f in n:
		var s: Sk.State = m.frames[f].s; var v := s.P[x.RightUpLeg] - s.P[x.LeftUpLeg]; var z := s.R[x.Head].z; var at := Vector2(rad_to_deg(atan2(v.x, v.z)), rad_to_deg(atan2(z.x, z.z))); var d := at - was if f else Vector2.ZERO; was = at
		dp.append(d.x - 360.0 * JS.round_i(d.x / 360.0)); dh.append(d.y - 360.0 * JS.round_i(d.y / 360.0)); heading += dp[f]; lo = minf(lo, heading); hi = maxf(hi, heading)
	if n <= 4 * LAG or hi - lo < LEAD_TURN: return null
	var best: Variant = null
	for lag in range(-LAG, LAG + 1):
		var ab := 0.0; var aa := 0.0; var bb := 0.0
		for f in range(LAG + 2, n - LAG - 2): ab += dp[f] * dh[f - lag]; aa += dp[f] * dp[f]; bb += dh[f - lag] * dh[f - lag]
		var c := ab / sqrt(aa * bb) if aa > 0 and bb > 0 else 0.0
		if best == null or c > best[1]: best = [lag, c]
	return [best[0], JS.round_to(best[1], 2)]

static func _span(at: Array, f0: int) -> String: return "f%d-%d" % [at[0] + f0, at[1] + f0]
static func _row(score: float, at: Variant, f0: int) -> Array: return [score, at[0] + f0, at[1] + f0] if at != null else [score]
static func _mark(on: PackedByteArray, f: int, pad: int) -> void: for q in range(maxi(0, f - pad), mini(on.size(), f + pad)): on[q] = 1

## observations.life; keys are the spec's as written. flags names the metrics past their mark, worst first; warn says what to change.
static func observe_life(m: Motion, keys: Array) -> Dictionary:
	var n := m.frames.size(); var x := m.sk.index; var acts := _activities(m); var moving := PackedByteArray(); moving.resize(n); var walking := moving.duplicate(); var pad := WINDOW / 2; var warnings := []
	for r: Array in _moves(acts, n): for f in range(r[0], r[1] + 1): moving[f] = 1
	for f in range(1, n): var d: Vector3 = m.frames[f].s.P[x.Hips] - m.frames[f - 1].s.P[x.Hips]; if Vector2(d.x, d.z).length() * m.fps > WALK_SPEED: _mark(walking, f, pad)
	# twins leave out walks and jumps too: no foot still
	var free := walking.duplicate()
	for f in range(1, n): if ["LeftFoot", "RightFoot"].all(func(j: String) -> bool: return (m.frames[f].s.P[x[j]] - m.frames[f - 1].s.P[x[j]]).length() > FOOT_STILL): _mark(free, f, pad)
	var sync := _sync_of(acts, walking, n); var k := _keys_of(keys, m.fps); var jerk := _jerk_of(m, moving); var twin := _twin_of(m, free); var dead := _dead_of(m)
	if sync.total >= 2 and sync.score >= 0.5: warnings.append([sync.score, "sync", "%d of %d parts start or stop together %s: lead with pelvis or a hand, spine/head/arms 2-4 frames later" % [sync.worst.k, sync.worst.of, _span(sync.worst.at, m.f0)]])
	if (k.cv != null and k.cv < GRID_CV) or (k.eligible and k.grid.size() / float(k.eligible) >= 0.5) or (k.half_sec != null and k.half_sec >= HALF_SHARE): warnings.append([0.9, "keys", "keys on a grid: key the extremes (contact, peak, turn), vary the gaps"])
	if jerk.worst != null and jerk.worst.ratio > 2.0 * SPIKE: warnings.append([0.6, "jerk", "%s jerks %dx at f%d: a key snaps; ease or move it" % [jerk.worst.j, JS.round_i(jerk.worst.ratio), jerk.worst.f + m.f0]])
	for name: String in twin:
		var t: Dictionary = twin[name]
		if t.windows >= 2 and t.score >= 0.4: warnings.append([t.score, name, "%s mirror %s: %s" % [name, _span(t.worst.at, m.f0), "weight onto one foot, not straight down" if name == "legs" else "offset one side 2-4 frames or pose it apart"]])
	if dead.best != null: var idle: Variant = m.spec.get("idle"); warnings.append([0.7, "dead", "dead still %s%s: let idle run or key a settle" % [_span(dead.best, m.f0), " (idle false)" if idle is bool and not idle else ""]])
	warnings = JS.sorted_by(warnings, func(w: Array) -> float: return -w[0])
	var out := {"sync": _row(sync.score, sync.worst.at if sync.worst != null else null, m.f0), "keys": [k.cv, k.grid.size(), k.half_sec], "jerk": jerk.p95 + [jerk.spikes],
		"arms": _row(twin.arms.score, twin.arms.worst.at if twin.arms.worst != null else null, m.f0), "legs": _row(twin.legs.score, twin.legs.worst.at if twin.legs.worst != null else null, m.f0),
		"dead": _row(JS.round_to(dead.frames / m.fps, 2), dead.best, m.f0), "lead": _lead_of(m)}
	if warnings.size(): out.flags = warnings.map(func(w: Array) -> String: return w[1]); out.warn = warnings[0][2]
	return out
