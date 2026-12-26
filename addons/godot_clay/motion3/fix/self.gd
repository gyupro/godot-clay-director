extends RefCounted
## The arms keep out of the rest of the body, on the fitted skin QA's BODY measures. An upper arm or forearm in the body turns the elbow
## about the shoulder-wrist line; the turns of the whole take are planned at once (the cheapest path over depth, turn, elbow height and
## change), so the elbow eases instead of snapping. A hand or forearm still a little inside moves its wrist target out along the skin.
## Ported from CozyClay 3.3.10 src/motion3/fix/self.js (AGPL-3.0-or-later).

const V := preload("res://addons/godot_clay/motion3/v64.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Native := preload("res://addons/godot_clay/native/native.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Anchors := preload("res://addons/godot_clay/motion3/compiler/anchors.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const Floor := preload("res://addons/godot_clay/motion3/qa/floor.gd")
const Ease := preload("res://addons/godot_clay/motion3/fix/ease.gd")
const TURNS := 19                 # -90..90 degrees in steps of 10
const PASSES := 3
const EASE := 5
const MARGIN := 0.003
const ALLOW := 0.003
const STEP := 0.03                # the most one pass pushes a hand, and all of them
const REACH := 0.08
const TOUCH := 0.03               # the most of a declared allowance the push leaves alone
const DEEP := 40.0                # plan weights: per cm^2 of depth, per (10 deg)^2 of turn, per cm^2 of elbow too high, per (10 deg)^2 of change
const TURN := 0.05
const RISE := 4.0
const CHANGE := 2.0
const LOW := 0.09                 # how far under the shoulder the elbow may come before it counts as risen
const WING_PRICE := 400.0         # past the spec's own chicken-wing check (checks.below) on this elbow
const STEP_TURN := 10

static func _deg(j: int) -> float: return -90.0 + j * 10.0

## The spec's chicken-wing min (m) for the elbow of `side` on index i, or -INF.
static func _wing_min(m: Motion, i: int, side: String) -> float:
	var least := -INF; var f := m.f0 + i
	for b: Dictionary in m.spec.get("checks", {}).get("below", []):
		var w: Variant = b.get("when"); var on: bool = f >= w[0] and f <= w[1] if w is Array else m.frames[i].c.get(w, 0.0) > 0.5 if w else true
		if on and str(b.joint).trim_prefix("joint:") == side + "ForeArm" and str(b.ref).trim_prefix("joint:") == side + "Arm" and JS.is_num(b.get("min")): least = maxf(least, maxf(0.0, b.min))
	return least

static func _radius(sk: Sk, part: String) -> float:
	for c: Array in G.capsules_for(sk): if c[0] == part: return c[3]
	return 0.0

static func _scene_depth(boxes: Array, a: Vector3, b: Vector3, r: float) -> float:
	var worst := 0.0; var pts := G.seg_points(a, b, 5)
	for o: Dictionary in boxes: for p in pts: worst = maxf(worst, r - G.sd_box(p, o.box))
	return worst

## With the elbow turned `deg` more about the shoulder-wrist line: [the arm's skin depth, its depth in the boxes, the elbow's height past
## LOW, its height under the shoulder].
static func _elbow(body: Body.Body, sk: Sk, s: Sk.State, k: String, deg: float, boxes: Array) -> PackedFloat64Array:
	var side: String = Pose.SIDES[k]; var a: int = sk.index[side + "Arm"]; var fa: int = sk.index[side + "ForeArm"]; var top := V.of(s.P[a]); var hand := V.of(s.P[sk.index[side + "Hand"]]); var e := V.of(s.P[fa])
	if deg != 0.0: e = V.add(top, V.apply(V.mat(V.axis_quat(V.norm(V.sub(hand, top)), deg)), V.sub(e, top)))
	var depth := maxf(Body.segment_depth64(body, sk, s, a, top, e), Body.segment_depth64(body, sk, s, fa, e, hand)); var scene := 0.0
	if boxes.size(): scene = maxf(_scene_depth(boxes, s.P[a], V.to(e), _radius(sk, "uarm_" + k)), _scene_depth(boxes, V.to(e), V.to(hand), _radius(sk, "farm_" + k)))
	return PackedFloat64Array([depth, scene, maxf(0.0, e[1] - (top[1] - LOW)), top[1] - e[1]])

## What every turn costs on index i, or an empty array on a frame that needs none.
static func _costs(m: Motion, body: Body.Body, k: String, i: int) -> PackedFloat64Array:
	var fr: Dictionary = m.frames[i]; var s: Sk.State = fr.s; var tw := Pose.turn_weight(fr.c.get("armw_" + k, 0.0)); var cur: float = m.swivel[k].get(m.f0 + i, 0.0) * tw; var out := PackedFloat64Array(); var core := Body.core_of(body); var arm := PackedInt32Array()
	if core:
		for n: String in ["Arm", "ForeArm", "Hand"]: arm.append(m.sk.index[Pose.SIDES[k] + n])
		if cur == 0.0 and core.elbow_costs(s.P, s.R, Body.centres(core, s), arm, 0.0, 0.0, 0.0, PackedVector3Array(), 0.0, 0.0, 0)[0] <= ALLOW: return out
	elif cur == 0.0 and _elbow(body, m.sk, s, k, 0.0, [])[0] <= ALLOW: return out
	# only the boxes the arm can reach on this frame
	var top := s.P[m.sk.index[Pose.SIDES[k] + "Arm"]]; var reach := Anchors.arm_reach(m.sk, k) + 0.15; var boxes := Ground.spheres(m, i).filter(func(o: Dictionary) -> bool: return (o.c - top).length() - o.r < reach)
	var wing := _wing_min(m, i, Pose.SIDES[k])
	if core: return core.elbow_costs(s.P, s.R, Body.centres(core, s), arm, cur, tw, wing, Ground.pack(boxes), _radius(m.sk, "uarm_" + k), _radius(m.sk, "farm_" + k), TURNS)
	var base := _elbow(body, m.sk, s, k, -cur, boxes)[1]
	for j in TURNS:
		var x := _elbow(body, m.sk, s, k, _deg(j) * tw - cur, boxes); var cm := maxf(0.0, x[0] - ALLOW) * 100.0
		# a box the arm was already in without a turn is QA's to report, not this plan's to avoid
		var hit := maxf(0.0, x[1] - maxf(base, ALLOW)) * 100.0; var high := maxf(0.0, wing - x[3]) * 100.0; var turn := _deg(j) / 10.0
		out.append(DEEP * (cm * cm + hit * hit) + TURN * turn * turn + RISE * pow(x[2] * 100.0, 2) + WING_PRICE * high * high)
	return out

## Elbow turns (deg) of side k over the take, or empty when no frame needs or has one.
static func _plan(m: Motion, body: Body.Body, k: String) -> PackedFloat64Array:
	var n := m.frames.size(); var cost := range(n).map(func(i: int) -> PackedFloat64Array: return _costs(m, body, k, i)); var out := PackedFloat64Array(); var zero := 9; var reach := STEP_TURN / 10
	if cost.all(func(c: PackedFloat64Array) -> bool: return c.is_empty()): return out
	var core := Native.core()
	if core: return core.elbow_path(cost, TURNS, zero, reach)
	# a frame that needs no turn has none; the take may start already turned
	var acc := PackedFloat64Array(); acc.resize(TURNS); var back := []; var path := PackedFloat64Array(); path.resize(n)
	for i in n:
		var from := PackedInt32Array(); var next := PackedFloat64Array()
		for j in TURNS:
			var best := INF; var arg := zero
			for p in range(maxi(0, j - reach), mini(TURNS - 1, j + reach) + 1): var v := acc[p] + CHANGE * (j - p) * (j - p); if v < best: best = v; arg = p
			from.append(arg); next.append(best + (cost[i][j] if cost[i].size() else 0.0 if j == zero else INF))
		back.append(from); acc = next
	var at := 0
	for j in TURNS: if acc[j] < acc[at]: at = j
	for i in range(n - 1, -1, -1): path[i] = _deg(at); at = back[i][at]
	# the 10-degree steps, smoothed
	for i in n: out.append((path[maxi(0, i - 1)] + 2.0 * path[i] + path[mini(n - 1, i + 1)]) / 4.0)
	return out

## Wrist pushes per frame of side k (Vector3 or null): a hand or forearm a little inside the skin, not the head or neck, out along its normal.
static func _pushes(m: Motion, body: Body.Body, k: String, stats: Dictionary) -> Array:
	var x := m.sk.index; var out := []; var side: String = Pose.SIDES[k]; var face := {}; var allow: Variant = m.spec.get("checks", {}).get("allow")
	for j: String in ["Head", "Neck", "HeadTop_End"]: if x.has(j): face[x[j]] = true
	var bones := PackedInt32Array([x[side + "Hand"], x[side + "ForeArm"]])
	for i in m.frames.size():
		out.append(null)
		# a hand on a measured target stays where its goal needs it; on its way there the push fades with the target's weight
		var fr: Dictionary = m.frames[i]; var s: Sk.State = fr.s; var free := 1.0 - Compile.fit_weight(m.spec, fr.c, k); var most := 0.0; var hit := {}; var on := -1
		if free < 0.05: continue
		var hits := Body.limb_depths(body, m.sk, s, bones)
		for j in 2:
			var b := bones[j]; var h: Dictionary = hits[j]
			if h.into < 0 or face.has(h.into): continue
			var own: Variant = Checks.allowance(allow, Floor.region_of(m.sk, b), Floor.region_of(m.sk, h.into)); var past: float = h.depth - maxf(minf(TOUCH, own if own != null else 0.0), ALLOW)
			if past > most: most = past; hit = h; on = b
		if on < 0: continue
		if not fr.c.get("armw_" + k, 0.0) > 1e-4: stats.skipped += 1; continue
		var done: float = m.skin_push[k].get(m.f0 + i, Vector3.ZERO).length()
		if done >= REACH: stats.deep += 1; continue
		var normal := Body.body_normal(body, s, hit.p, (body.skip[on] as Dictionary).merged(face))
		if normal != Vector3.ZERO: out[i] = normal * (free * minf(STEP, minf(REACH - done, most + MARGIN)))
	return Ease.spread(out, EASE)

## Smooths the pushes over time (a 1-4-6-4-1 kernel, twice): they add up pass by pass from frames that read their normals apart.
static func _smooth(m: Motion, k: String, touched: Dictionary) -> void:
	var n := m.frames.size(); var mine: Dictionary = m.skin_push[k]
	for p in 2:
		var was := range(n).map(func(i: int) -> Vector3: return mine.get(m.f0 + i, Vector3.ZERO))
		for i in n:
			var sum := Vector3.ZERO
			for j in 5: sum += was[clampi(i + j - 2, 0, n - 1)] * ([1.0, 4.0, 6.0, 4.0, 1.0][j] / 16.0)
			if sum.length() < 1e-5 and not mine.has(m.f0 + i): continue
			mine[m.f0 + i] = sum; touched[m.f0 + i] = true

static func self_clear(m: Motion) -> Variant:
	var body := Body.body_for(m.sk); var stats := {"skipped": 0, "deep": 0}; var turned := {}; var pushed := {}; var most_turn := 0.0; var most_push := 0.0
	if body == null: return null
	for p in PASSES:
		var touched := {}
		for k: String in ["r", "l"]:
			var plan := _plan(m, body, k); var mine: Dictionary = m.swivel[k]
			for i in plan.size():
				var f := m.f0 + i; var next := 0.0 if absf(plan[i]) < 0.5 else plan[i]
				if absf(next - mine.get(f, 0.0)) < 0.5: continue
				if next != 0.0: mine[f] = next; turned["%s%d" % [k, i]] = true
				else: mine.erase(f)
				most_turn = maxf(most_turn, absf(next)); touched[f] = true
		if touched.size(): Compile.solve(m, touched.keys())
		touched = {}; stats.skipped = 0; stats.deep = 0
		for k: String in ["r", "l"]:
			var by := _pushes(m, body, k, stats)
			for i in by.size():
				if by[i] == null: continue
				var f := m.f0 + i; var next: Vector3 = m.skin_push[k].get(f, Vector3.ZERO) + by[i]
				m.skin_push[k][f] = next; most_push = maxf(most_push, next.length()); pushed["%s%d" % [k, i]] = true; touched[f] = true
		if touched.is_empty(): break
		Compile.solve(m, touched.keys())
	if pushed.size():
		var touched := {}
		for k: String in ["r", "l"]: _smooth(m, k, touched)
		if touched.size(): Compile.solve(m, touched.keys())
	if turned.is_empty() and pushed.is_empty() and stats.skipped == 0: return null
	return {"elbowFrames": turned.size(), "maxTurn": JS.round_i(most_turn), "handFrames": pushed.size(), "maxPush": Ease.round4(most_push), "skipped": stats.skipped, "tooDeep": stats.deep,
		"how": "elbow turned about the shoulder-wrist line; a hand a little inside pushed out along the skin"}
