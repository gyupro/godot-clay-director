extends RefCounted
## A hand on a pinned target (a world anchor, an anchor on an object no hand carries, or its own keyed coordinates) that the straight arm
## misses brings the body to it: over the run of such frames the body leans, the hips shift toward the target and for a low one go down,
## by the least amount that brings the hand there with the elbow still bent, eased in and out with the weights that take the hand there.
## The feet stay. A move that costs a leg its reach, takes the other hand off, goes deeper into the scene or adds a pop is undone.
## Ported from CozyClay 3.3.10 src/motion3/fix/reach-body.js (AGPL-3.0-or-later). Runs are [a, b] in timeline frames.

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Anchors := preload("res://addons/godot_clay/motion3/compiler/anchors.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const Style := preload("res://addons/godot_clay/motion3/qa/style.gd")
const Ease := preload("res://addons/godot_clay/motion3/fix/ease.gd")
const GOOD := 0.01                # enough: the hand this near
const BENT := 0.97                # and the target within this share of the arm's reach
const LEAN := 25.0
const SHIFT := 0.08
const DROP := 0.15
const EASE := 10
const GAP := 2
const SLACK := 0.002
const TRIES := [0.25, 0.5, 0.75, 1.0]
const COORDS := "#hand"           # a hand pinned by its own hand_l / hand_r

## The anchor that leads hand k at frame f when it is pinned, COORDS for a hand on its keyed coordinates, else "".
static func _pinned(m: Motion, c: Dictionary, k: String, f: int) -> String:
	if not c.get("armw_" + k, 0.0) >= 0.5: return ""
	var best := ""; var most := 0.0; var sum := 0.0
	for ch: String in c:
		if not ch.ends_with("_" + k) or not Ch.is_weight(ch) or not c[ch] > 0: continue
		sum += c[ch]
		if c[ch] >= 0.5 and c[ch] > most: most = c[ch]; best = ch.substr(2, ch.length() - 4)
	var a: Variant = m.spec.get("anchors", {}).get(best) if best != "" else null
	if a != null: return best if a.get("kind") == "world" or (a.get("kind") == "object" and Obj.hand_of(m, a.object, f) == "") else ""
	return COORDS if sum <= 1e-6 and c.get("hand_" + k) is Vector3 else ""

## How deep the body is in the scene at frame f, summed over its capsules; the reaching hand against its own object is left out.
static func _depth_in(m: Motion, f: int, k: String, object: String) -> float:
	var s: Sk.State = m.frames[f - m.f0].s; var sum := 0.0; var boxes := Ground.spheres(m, f - m.f0)
	for c: Array in G.capsules_for(m.sk):
		var a := s.P[m.sk.index[c[1]]]; var b := s.P[m.sk.index[c[2]]]; var mid := (a + b) * 0.5; var half := (b - a).length() / 2.0
		for o: Dictionary in boxes:
			if (mid - o.c).length() > o.r + half + c[3]: continue
			if c[0] == "hand_" + k and object != "" and (o.id == object or object in m.scene.objects[o.id].get("ancestors", [])): continue
			var near := INF
			for p in G.seg_points(a, b, 5): near = minf(near, G.sd_box(p, o.box))
			sum += maxf(0.0, c[3] - near)
	return sum

static func _pops_in(m: Motion, frames: Array, limits: Dictionary) -> float:
	var sum := [0.0]; Style.pop_checks(m, limits, func(_k: String, _s: String, _f: int, value: float, limit: float) -> void: sum[0] += value - limit, frames)
	return sum[0]

## The point a fit's effector names: a prop point, or the joints' middle; null when it has none.
static func _effector(m: Motion, fr: Dictionary, eff: Dictionary) -> Variant:
	if eff.get("prop"): return fr.diag.get("props", {}).get(eff.prop, {}).get(eff.point)
	return Carried.mean_of(fr.s.P, m.sk, eff.get("joints", ["RightHandIndex2", "RightHandMiddle2"]))

## Runs where hand k misses a pinned target by more than the limit, short gaps merged; each goes on while the hand is still short.
static func _runs_of(m: Motion, k: String, limit: float) -> Array:
	var runs := []; var miss := "arm_miss_" + k; var fold := "arm_fold_" + k; var last := m.f0 + m.frames.size() - 1
	for i in m.frames.size():
		var fr: Dictionary = m.frames[i]; var f := m.f0 + i
		if not fr.diag.get(miss, 0.0) > limit or fr.diag.get(fold) or _pinned(m, fr.c, k, f) == "": continue
		if runs.size() and f - runs[-1][1] <= GAP + 1: runs[-1][1] = f
		else: runs.append([f, f])
	for r: Array in runs: for i in EASE:
		if r[1] + 1 > last: break
		var d: Dictionary = m.frames[r[1] + 1 - m.f0].diag
		if not d.get(miss, 0.0) > limit or d.get(fold): break
		r[1] += 1
	return runs

## One run being fitted: the body's move by t, and what it does to the reach.
class Run extends RefCounted:
	const Own := preload("res://addons/godot_clay/motion3/fix/reach_body.gd")
	var m: Motion; var k: String; var other: String; var object: String; var fit: Variant; var head: Vector3; var lean: float; var drop: float; var root0: Array; var pitch0: PackedFloat64Array

	func at(f: int) -> Dictionary: return m.frames[f - m.f0]
	func shoulder(f: int) -> Vector3: return at(f).s.P[m.sk.index[Pose.SIDES[k] + "Arm"]]
	func target(f: int) -> Variant:
		var fr := at(f); var name := Own._pinned(m, fr.c, k, f)
		if name == COORDS: return fr.c["hand_" + k]
		if name == "": return null
		var diag: Dictionary = fr.diag.duplicate(); diag.frame = f
		return Anchors.resolve_anchor(m, name, fr.s, diag, fr.c)
	func move(f: int, t: float) -> void:
		m.baked.root[0][f] = root0[0][f] + head.x * SHIFT * t; m.baked.root[1][f] = root0[1][f] - drop * t; m.baked.root[2][f] = root0[2][f] + head.z * SHIFT * t
		m.baked.spine_pitch[f] = pitch0[f] + lean * t
	func back(f: int) -> void:
		for i in 3: m.baked.root[i][f] = root0[i][f]
		m.baked.spine_pitch[f] = pitch0[f]
	func legs_ok(d: Dictionary, d0: Dictionary) -> bool:
		for q: String in ["l", "r"]: if d.get("leg_miss_" + q, 0.0) > maxf(d0.get("leg_miss_" + q, 0.0), 5e-4) + SLACK: return false
		return true
	func other_ok(d: Dictionary, d0: Dictionary, on: float) -> bool: return not on > 0.5 or d.get("arm_miss_" + other, 0.0) <= d0.get("arm_miss_" + other, 0.0) + SLACK
	## The larger miss of a frame: a fit's effector to the target, and the wrist's own.
	func gap(fr: Dictionary, q: Variant) -> float:
		var e: Variant = Own._effector(m, fr, fit.get("effector", {})) if fit != null and q != null else null
		return maxf((e - q).length() if e != null else 0.0, fr.diag.get("arm_miss_" + k, 0.0))

static func reach_body(m: Motion) -> Variant:
	var n := m.frame_count; var checks: Dictionary = m.spec.get("checks", {}); var limits := Checks.limits_of(checks); var limit: float = checks.get("limits", {}).get("reach", 0.01); var lo := m.f0; var hi := m.f0 + m.frames.size() - 1; var report := []; var made := []
	# what this fix added per frame, so overlapping runs (both hands) stay within one full amount
	var added_pitch := PackedFloat64Array(); added_pitch.resize(n); var added_move := PackedFloat64Array(); added_move.resize(n)
	for k: String in ["r", "l"]: for run: Array in _runs_of(m, k, limit):
		var a: int = run[0]; var b: int = run[1]; var r := Run.new(); r.m = m; r.k = k; r.other = "r" if k == "l" else "l"
		# measured where the hand is fully on the target when the run has such frames; the worst is where it is farthest from the shoulder
		var pick := range(a, b + 1).filter(func(f: int) -> bool: var c: Dictionary = r.at(f).c; var name := _pinned(m, c, k, f); return c.get("armw_" + k, 0.0) >= 0.99 and (name == COORDS or c.get("w_%s_%s" % [name, k], 0.0) >= 0.99))
		if pick.is_empty(): pick = range(a, b + 1)
		var fw := -1; var to := Vector3.ZERO; var far := -INF
		for f: int in pick: var q: Variant = r.target(f); if q != null and (q - r.shoulder(f)).length() > far: far = (q - r.shoulder(f)).length(); fw = f; to = q
		if fw < 0: continue
		var saved := r.at(fw); var c: Dictionary = saved.c; var name := _pinned(m, c, k, fw)
		for ft: Dictionary in m.spec.get("fits", []): if r.fit == null and ft.side == k and ft.anchor == name: r.fit = ft
		var eff: Variant = _effector(m, saved, r.fit.get("effector", {})) if r.fit != null else null; var miss0 := maxf((eff - to).length() if eff != null else 0.0, saved.diag.get("arm_miss_" + k, 0.0))
		var reach: float = Anchors.arm_reach(m.sk, k) + ((eff - saved.s.P[m.sk.index[Pose.SIDES[k] + "Hand"]]).length() if eff != null else 0.0)
		var from := r.shoulder(fw); var yaw := deg_to_rad(c.get("yaw", 0.0)); var fwd := Vector3(sin(yaw), 0, cos(yaw)); var flat := Vector3(to.x - from.x, 0, to.z - from.z)
		r.head = M.norm(flat) if flat.length() > 1e-3 else fwd; r.lean = LEAN if r.head.dot(fwd) > 0.3 and to.y < from.y + 0.1 else 0.0; r.drop = DROP * clampf((from.y - to.y - 0.2) / 0.4, 0.0, 1.0)
		var free := maxf(0.0, 1.0 - maxf(added_pitch[fw] / LEAN, added_move[fw] / SHIFT))
		if free == 0.0: continue
		if not m.baked.has("root"):
			var rest: Array = m.sk.rest64[m.sk.index.Hips]; m.baked.root = rest.map(func(v: float) -> PackedFloat64Array: var t := PackedFloat64Array(); t.resize(n); t.fill(v); return t); made.append("root")
		if not m.baked.has("spine_pitch"): var t := PackedFloat64Array(); t.resize(n); m.baked.spine_pitch = t; made.append("spine_pitch")
		r.root0 = Ch.copy(m.baked.root); r.pitch0 = m.baked.spine_pitch.duplicate()
		var an: Variant = m.spec.get("anchors", {}).get(name); r.object = str(an.get("object", "")) if an is Dictionary else ""
		var depth0 := _depth_in(m, fw, k, r.object); var on: float = c.get("armw_" + r.other, 0.0)
		# [t, miss, ok, bent] with the body moved by t on the worst frame alone
		var trial := func(t: float) -> Array:
			r.move(fw, t); Compile.solve(m, [fw]); var fr := r.at(fw)
			var out := [t, r.gap(fr, to), r.legs_ok(fr.diag, saved.diag) and r.other_ok(fr.diag, saved.diag, on) and _depth_in(m, fw, k, r.object) <= depth0 + SLACK, (to - r.shoulder(fw)).length() <= BENT * reach]
			r.back(fw); m.frames[fw - m.f0] = saved
			return out
		var best := []; var prev := 0.0
		for share: float in TRIES:
			var t := share * free; var x: Array = trial.call(t)
			if not x[2]: break
			if best.is_empty() or x[1] < best[1]: best = x
			if x[1] <= GOOD and x[3]:
				# the least amount that is enough
				var low := prev; var high := t
				for it in 4:
					var y: Array = trial.call((low + high) / 2.0)
					if y[2] and y[1] <= GOOD and y[3]: high = y[0]; best = y
					else: low = y[0]
				break
			prev = t
		if best.is_empty() or not best[1] < miss0 - GOOD: continue
		# the body comes as the hand does, by the weights that take it to the target
		var amount: float = best[0]; var weights := {}; var before := {}; var deep := {}
		for f in range(maxi(lo, a - EASE), mini(hi, b + EASE) + 1):
			var w := clampf(Ch.num_at(m.baked, "armw_" + k, f, 1.0), 0.0, 1.0) * clampf(Ch.num_at(m.baked, "w_%s_%s" % [name, k], f, 1.0), 0.0, 1.0)
			weights[f] = w * (1.0 if f >= a and f <= b else Ease.smooth(1.0 - (a - f if f < a else f - b) / (EASE + 1.0))); before[f] = r.at(f); deep[f] = _depth_in(m, f, k, r.object)
		for f: int in weights: r.move(f, amount * weights[f])
		var touched := weights.keys(); Compile.solve(m, touched)
		# kept when the misses over the run and the worst one drop, no leg or other hand lost its target, nothing went deeper and nothing pops
		var sum0 := 0.0; var sum1 := 0.0; var worst0 := -INF; var worst1 := -INF; var held := true; var was := []; var now := []
		for f in range(a, b + 1): sum0 += before[f].diag.get("arm_miss_" + k, 0.0); sum1 += r.at(f).diag.get("arm_miss_" + k, 0.0)
		for f: int in pick: var q: Variant = r.target(f); worst0 = maxf(worst0, r.gap(before[f], q)); worst1 = maxf(worst1, r.gap(r.at(f), q))
		for f: int in touched: held = held and r.legs_ok(r.at(f).diag, before[f].diag) and r.other_ok(r.at(f).diag, before[f].diag, on) and _depth_in(m, f, k, r.object) <= deep[f] + SLACK
		for f in range(maxi(lo, touched[0] - 3), mini(hi, touched[-1] + 3) + 1): now.append(r.at(f)); was.append(before.get(f, r.at(f)))
		if not held or _pops_in(m, now, limits) > _pops_in(m, was, limits) + 1e-4 or not sum1 < sum0 - 1e-6 or not worst1 < worst0 - GOOD / 2.0:
			for f: int in touched: r.back(f); m.frames[f - m.f0] = before[f]
			continue
		for f: int in touched: added_pitch[f] += r.lean * amount * weights[f]; added_move[f] += SHIFT * amount * weights[f]
		report.append({"side": k, "frames": [a, b], "lean": Ease.round4(r.lean * amount), "shift": [Ease.round4(r.head.x * SHIFT * amount), Ease.round4(r.head.z * SHIFT * amount)], "drop": Ease.round4(r.drop * amount), "miss": [Ease.round4(worst0), Ease.round4(worst1)]})
	# a channel this fix made for a move it undid goes again
	if report.is_empty(): for ch: String in made: m.baked.erase(ch)
	return {"runs": report, "how": "an out-of-reach hand on a pinned target: the body leaned (spine_pitch deg), shifted its hips (x, z m) and lowered them (m) toward it, eased in and out; the feet kept their targets"} if report.size() else null
