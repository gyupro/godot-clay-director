extends RefCounted
## Whether a posed motion could be real, measured on the skin of every frame: how deep it goes into the floor, how far a planted foot, hand or knee slides or
## floats, how the knees and the hips jerk, and whether what touches the floor can carry the body (forces that only push, with friction; a body of rigid
## segments). It reads, it never changes a take. Two takes are told apart by `judge`: a corrected one against the bare one.
## Ported from CozyClay 3.3.10 src/motion/{physics-review,physics-surface,physics-support,center-of-mass}.js, studio-agent-motion.js (AGPL-3.0-or-later).
##
##   var sampler := Review.Sampler.new(body)                                    # posing/pose_rig.gd, with a skin
##   var rows := []; for f in frames: pose.call(f); rows.append(sampler.row(ground))
##   var r := Review.review(rows, 24.0)                                          # {spans, masks, rejected, metrics, support}

const PoseRig := preload("res://addons/godot_clay/motion3/posing/pose_rig.gd")
const Contact := preload("res://addons/godot_clay/motion3/posing/contact.gd")
const Com := preload("res://addons/godot_clay/motion3/qa/com.gd")
const Capsules := preload("res://addons/godot_clay/motion3/posing/capsules.gd")
## id, bone, which bones' skin (a pattern of names), kind. The first six can be planted; the rest let a seated or lying body support itself.
const SITES := [["leftFoot", "LeftFoot", "Left(Foot|Toe)", "foot"], ["rightFoot", "RightFoot", "Right(Foot|Toe)", "foot"], ["leftHand", "LeftHand", "LeftHand", "hand"], ["rightHand", "RightHand", "RightHand", "hand"],
	["leftKnee", "LeftLeg", "Left(UpLeg|Leg)$", "knee"], ["rightKnee", "RightLeg", "Right(UpLeg|Leg)$", "knee"]]
const BODY := [["pelvis", "Hips", "Hips$", "body"], ["abdomen", "Spine", "Spine$", "body"], ["chest", "Spine1", "Spine[12]$", "body"], ["head", "Head", "Head", "body"], ["neck", "Neck", "Neck$", "body"],
	["leftShoulder", "LeftShoulder", "LeftShoulder$", "body"], ["rightShoulder", "RightShoulder", "RightShoulder$", "body"], ["leftThigh", "LeftUpLeg", "LeftUpLeg$", "body"], ["rightThigh", "RightUpLeg", "RightUpLeg$", "body"],
	["leftShin", "LeftLeg", "LeftLeg$", "body"], ["rightShin", "RightLeg", "RightLeg$", "body"], ["leftElbow", "LeftForeArm", "Left(Arm|ForeArm)$", "body"], ["rightElbow", "RightForeArm", "Right(Arm|ForeArm)$", "body"]]
const LIMITS := {"pull": 0.10, "floor": 0.005, "slide": 0.015, "float": 0.025}
const SUPPORT := {"gap": 0.025, "force": 0.22, "moment": 0.10, "friction": 0.6}
const G := 9.81
const KNEE := 0.14               # m round the knee joint that counts as the knee
const NEAR_LOW := 0.012          # m over the lowest vertex that still bears

## Reads what the review needs of a body as it is posed.
class Sampler:
	var rig: PoseRig; var groups := []; var bones := {}; var segments := []
	func _init(body: PoseRig) -> void:
		rig = body; var all := SITES + BODY; var match_ := all.map(func(s: Array) -> RegEx: return RegEx.create_from_string(s[2]))
		for s: Array in all: bones[s[0]] = rig.find(s[1])
		for g: Array in Com.SEGMENTS: segments.append([g[0], rig.find(g[1]), rig.find(g[2]), g[3]])
		for m: Dictionary in rig.skin:
			var per: int = m.per; var of := {}; var had := {}; var pos := PackedVector3Array(); var ids := PackedInt32Array(); var weights := PackedFloat32Array(); var copies := PackedInt32Array(); var lists := all.map(func(_s: Array) -> PackedInt32Array: return PackedInt32Array())
			for i in rig.names.size(): of[i] = range(all.size()).filter(func(k: int) -> bool: return match_[k].search(rig.names[i]) != null)
			for v in m.pos.size():
				var key := [m.pos[v], m.bones.slice(v * per, v * per + per), m.weights.slice(v * per, v * per + per)]; var known: int = had.get(key, -1)
				if known >= 0: copies[known] += 1; continue
				var sum := {}
				for k in per: for s: int in of[m.bones[v * per + k]]: sum[s] = sum.get(s, 0.0) + m.weights[v * per + k]
				var at := sum.keys().filter(func(s: int) -> bool: return sum[s] >= 0.5)
				if at.is_empty(): continue
				had[key] = pos.size()
				for s: int in at: lists[s].append(pos.size())
				pos.append(m.pos[v]); ids.append_array(key[1]); weights.append_array(key[2]); copies.append(1)
			groups.append({"pos": pos, "ids": ids, "weights": weights, "copies": copies, "per": per, "lists": lists})

	## site -> {position (its joint), floor (its lowest skin), point, vertices, patch (the outline of what lies on the floor)}.
	func surface() -> Dictionary:
		var out := {}; var all := SITES + BODY; var now := rig.world(); var from := rig.unbind(); var skinned := []
		for i in now.size(): now[i] = now[i] * from[i]
		for g: Dictionary in groups:
			var world := PackedVector3Array(); world.resize(g.pos.size()); var per: int = g.per; var pos: PackedVector3Array = g.pos; var ids: PackedInt32Array = g.ids; var w: PackedFloat32Array = g.weights
			for v in pos.size():
				if per == 1: world[v] = now[ids[v]] * pos[v]; continue
				var p := Vector3.ZERO; var sum := 0.0
				for k in range(v * per, v * per + per): if w[k] > 0.0: p += now[ids[k]] * pos[v] * w[k]; sum += w[k]
				world[v] = p + rig.place.origin * (1.0 - sum)
			skinned.append(world)
		for s in all.size():
			var id: String = all[s][0]; var kind: String = all[s][3]
			if bones[id] < 0: continue
			var at := rig.at(bones[id]); var low := INF; var point := Vector3.ZERO; var n := 0; var best := []; var score := []; best.resize(8); score.resize(8); score.fill(-INF)
			for g in groups.size(): for v: int in groups[g].lists[s]:
				var p: Vector3 = skinned[g][v]
				if kind == "knee" and p.distance_to(at) > KNEE: continue
				if p.y < low: low = p.y; point = p
				n += groups[g].copies[v]
			if low == INF: low = at.y - (0.05 if kind == "foot" else 0.035); out[id] = {"position": at, "floor": low, "vertices": 0, "point": Vector3(at.x, low, at.z), "patch": []}; continue
			for g in groups.size(): for v: int in groups[g].lists[s]:
				var p: Vector3 = skinned[g][v]
				if p.y > low + NEAR_LOW or (kind == "knee" and p.distance_to(at) > KNEE): continue
				for k in 8: var x := p.x * cos(k * PI / 4.0) + p.z * sin(k * PI / 4.0); if x > score[k]: score[k] = x; best[k] = [g, v, p]
			var patch := []; var seen := {}
			for b: Variant in best: if b != null and not seen.has([b[0], b[1]]): seen[[b[0], b[1]]] = true; patch.append(b[2])
			out[id] = {"position": at, "floor": low, "vertices": n, "point": point, "patch": patch}
		return out

	func centre() -> Variant:
		var c := Vector3.ZERO; var total := 0.0
		for g: Array in segments:
			if g[1] < 0 or g[2] < 0: return null
			c += (rig.at(g[1]) + rig.at(g[2])) * (0.5 * g[3]); total += g[3]
		return c / total if total > 0.0 else null

	## The body as rigid segments: their share of its weight, middle, turn, axis, length and thickness; null when a bone is missing.
	func dynamics() -> Variant:
		var out := []
		for g: Array in segments:
			if g[1] < 0 or g[2] < 0: return null
			var a := rig.at(g[1]); var b := rig.at(g[2]); out.append({"mass": g[3], "center": (a + b) * 0.5, "rotation": rig.rot(g[1]), "axis": (b - a).normalized(), "length": a.distance_to(b), "radius": 0.13 if g[0].contains("pelvis") or g[0].contains("torso") else 0.09 if g[0] == "head" else 0.045})
		return out

	## All of it for the pose as it is. ground.call(x, z, highest) -> y (contact.gd ground).
	func row(ground := Callable()) -> Dictionary:
		var support := surface(); var toes := {}; var knees := {}; var floors := {}
		for side: String in ["Left", "Right"]:
			var id := side.to_lower() + "Foot"; var p := [rig.at(rig.find(side + "UpLeg")), rig.at(rig.find(side + "Leg")), rig.at(rig.find(side + "Foot"))]; toes[id] = rig.at(rig.find(side + "ToeBase")); knees[id] = rad_to_deg((p[0] - p[1]).angle_to(p[2] - p[1]))
		for id: String in support: var s: Dictionary = support[id]; floors[id] = ground.call(s.point.x, s.point.z, s.position.y + 0.001) if ground.is_valid() else 0.0
		return {"support": support, "toes": toes, "knees": knees, "ground": floors, "root": rig.at(rig.find("Hips")), "com": centre(), "dynamics": dynamics()}

static func _quantile(a: Array, t: float) -> float: var s := a.filter(func(v: Variant) -> bool: return v != null and is_finite(v)); s.sort(); return s[floori((s.size() - 1) * t)] if s.size() else 0.0
static func _site(row: Dictionary, s: Array) -> Variant:
	if s[3] == "foot" and row.get("toes", {}).has(s[0]): return row.toes[s[0]]
	return row.support[s[0]].position if row.support.has(s[0]) else null

## The stretches a foot, hand or knee is planted: {spans: [{id, site, start, end, anchor, manual, wander}], masks: per frame {site: span}, rejected}.
## edits: what a person says, [{site, start, end, mode: "plant" or "free"}].
static func intervals(rows: Array, fps: float, edits := [], floor_y := 0.0, ground := Callable()) -> Dictionary:
	var spans := []; var rejected := []; var n := rows.size(); var masks := range(n).map(func(_f: int) -> Dictionary: return {})
	for s: Array in SITES:
		var id: String = s[0]; var foot: bool = s[3] == "foot"; var low := _quantile(rows.map(func(r: Dictionary) -> Variant: return r.support[id].floor if r.support.has(id) else null), 0.08); var flags := []; var forced := {}
		for i in n:
			var i0 := maxi(0, i - 2); var i1 := mini(n - 1, i + 2); var pa: Variant = _site(rows[i0], s); var pb: Variant = _site(rows[i1], s); var ok: bool = pa != null and pb != null and rows[i].support.has(id) and rows[i0].support.has(id) and rows[i1].support.has(id)
			if ok:
				var c: Dictionary = rows[i].support[id]; var dt := (i1 - i0) / fps if i1 > i0 else 1.0 / fps; var here: Vector3 = _site(rows[i], s); var under: float = rows[i].ground[id] if rows[i].get("ground", {}).has(id) else ground.call(here.x, here.z, c.position.y + 0.001) if ground.is_valid() else floor_y
				ok = c.floor < under + (0.15 if foot else 0.07) and c.floor < low + 0.055 and absf(rows[i1].support[id].position.y - rows[i0].support[id].position.y) / dt < 0.25 and Vector2(pb.x - pa.x, pb.z - pa.z).length() / dt < 0.16
			flags.append(ok)
		for e: Dictionary in edits: if e.site == id: for f in range(maxi(0, e.start), mini(n - 1, e.end) + 1):
			flags[f] = e.mode == "plant"
			if flags[f]: forced[f] = true
			else: forced.erase(f)
		var start := -1
		for f in n + 1:
			if f < n and flags[f] and start < 0: start = f
			if start < 0 or (f < n and flags[f]): continue
			var manual := forced.keys().any(func(i: int) -> bool: return i >= start and i < f)
			if f - start >= maxi(3, roundi(fps * 0.12)) or manual:
				var at := rows.slice(start, f).map(func(r: Dictionary) -> Vector3: return _site(r, s)); var mid := range(3).map(func(k: int) -> float: return _quantile(at.map(func(p: Vector3) -> float: return p[k]), 0.5)); var anchor := Vector3(mid[0], 0.0, mid[2]); var wander: float = at.map(func(p: Vector3) -> float: return Vector2(p.x - anchor.x, p.z - anchor.z).length()).max()
				if foot: anchor.y = ground.call(anchor.x, anchor.z, mid[1] + 0.001) if ground.is_valid() else mid[1]
				var span := {"id": "%s:%d" % [id, start], "site": id, "start": start, "end": f - 1, "anchor": anchor, "manual": manual, "wander": wander}
				if wander <= LIMITS.pull or manual:
					spans.append(span)
					for i in range(start, f): masks[i][id] = span
				else: rejected.append(span.merged({"reason": "moving-contact"}))
			start = -1
	return {"spans": spans, "masks": masks, "rejected": rejected}

static func _worse(m: Dictionary, key: String, v: float, f: int) -> void: if v > m[key]: m[key] = v; m[key + "Frame"] = f
## The largest of each fault over the frames, and where: penetration, float, slide (m), knee_step (deg), knee_acceleration (deg/s2), root_acceleration (m/s2).
static func metrics(rows: Array, masks: Array, fps: float, floor_y := 0.0) -> Dictionary:
	var m := {"penetration": 0.0, "penetrationFrame": 0, "float": 0.0, "floatFrame": 0, "slide": 0.0, "slideFrame": 0, "meanSlide": 0.0, "kneeStep": 0.0, "kneeStepFrame": 0, "kneeAcceleration": 0.0, "rootAcceleration": 0.0, "count": 0}
	m.surfaceMeasured = rows.all(func(r: Dictionary) -> bool: return ["leftFoot", "rightFoot"].all(func(id: String) -> bool: return r.support.has(id) and r.support[id].vertices > 0))
	for f in rows.size():
		var row: Dictionary = rows[f]; var under := func(id: String) -> float: return row.get("ground", {}).get(id, floor_y)
		for id: String in row.support: if row.support[id].vertices > 0: _worse(m, "penetration", under.call(id) - row.support[id].floor, f)
		for s: Array in SITES:
			if not row.support.has(s[0]): continue
			var low: float = row.support[s[0]].floor; var g: float = under.call(s[0]); _worse(m, "penetration", maxf(0.0, g - low), f); var span: Variant = masks[f].get(s[0])
			if span == null: continue
			var p: Vector3 = _site(row, s); var slide := Vector2(p.x - span.anchor.x, p.z - span.anchor.z).length(); _worse(m, "slide", slide, f); _worse(m, "float", maxf(0.0, low - g), f); m.meanSlide += slide; m.count += 1
		for id: String in ["leftFoot", "rightFoot"]:
			if f > 0: _worse(m, "kneeStep", absf(row.knees[id] - rows[f - 1].knees[id]), f)
			if f > 1: _worse(m, "kneeAcceleration", absf(row.knees[id] - 2.0 * rows[f - 1].knees[id] + rows[f - 2].knees[id]) * fps * fps, f)
		if f > 1: _worse(m, "rootAcceleration", ((row.root as Vector3) + rows[f - 2].root - (rows[f - 1].root as Vector3) * 2.0).length() * fps * fps, f)
	m.meanSlide /= maxf(1.0, m.count); return m

## First or second derivative at a frame, from a parabola through the frames about it: constant at a jump's top, one-sided at the ends.
static func _derivative(v: PackedFloat64Array, f: int, fps: float, order: int, radius := 4) -> float:
	var a := maxi(0, f - radius); var b := mini(v.size() - 1, f + radius); var sums := [0.0, 0.0, 0.0, 0.0, 0.0]; var rhs := [0.0, 0.0, 0.0]
	if b - a < 2: return 0.0
	for i in range(a, b + 1):
		var t := (i - f) / fps; var p := 1.0
		for j in 5:
			sums[j] += p
			if j < 3: rhs[j] += v[i] * p
			p *= t
	var m := [[sums[0], sums[1], sums[2], rhs[0]], [sums[1], sums[2], sums[3], rhs[1]], [sums[2], sums[3], sums[4], rhs[2]]]
	for k in 3:
		var pivot := k
		for i in range(k + 1, 3): if absf(m[i][k]) > absf(m[pivot][k]): pivot = i
		var row: Array = m[pivot]; m[pivot] = m[k]; m[k] = row; var s: float = row[k]
		if absf(s) < 1e-14: return 0.0
		for j in range(k, 4): row[j] /= s
		for i in 3: if i != k: var x: float = m[i][k]; for j in range(k, 4): m[i][j] -= x * row[j]
	return m[order][3] * (2.0 if order == 2 else 1.0)

static func _derivatives(p: Array, fps: float, order: int) -> Array:
	var axes := range(3).map(func(k: int) -> PackedFloat64Array: return PackedFloat64Array(p.map(func(v: Vector3) -> float: return v[k])))
	return range(p.size()).map(func(f: int) -> Vector3: return Vector3(_derivative(axes[0], f, fps, order), _derivative(axes[1], f, fps, order), _derivative(axes[2], f, fps, order)))

## What the floor has to give on each frame, in body weights: {force, moment (about the centre of mass), acceleration, velocity, complete}.
static func motion(rows: Array, fps: float) -> Array:
	var centers := rows.map(func(r: Dictionary) -> Vector3: return r.com if r.com != null else r.root); var acc := _derivatives(centers, fps, 2); var vel := _derivatives(centers, fps, 1); var spin := rows.map(func(_r: Dictionary) -> Vector3: return Vector3.ZERO); var n := rows.size()
	var parts: Array = rows[0].dynamics if n and rows[0].dynamics != null else []; var total := 0.0
	for s: Dictionary in parts: total += s.mass
	for k in parts.size():
		var speed := _derivatives(rows.map(func(r: Dictionary) -> Vector3: return r.dynamics[k].center), fps, 1)
		for f in n:
			var s: Dictionary = rows[f].dynamics[k]; var mass: float = s.mass / total; spin[f] += ((s.center as Vector3) - centers[f]).cross(speed[f] - vel[f]) * mass; var a := maxi(0, f - 2); var b := mini(n - 1, f + 2); var dt := (b - a) / fps
			if dt == 0.0: continue
			var q: Quaternion = ((rows[b].dynamics[k].rotation as Quaternion) * (rows[a].dynamics[k].rotation as Quaternion).inverse()).normalized(); if q.w < 0.0: q = -q
			var v := Vector3(q.x, q.y, q.z); var sine := v.length(); var omega := v * (2.0 * atan2(sine, q.w) / (sine * dt) if sine > 1e-9 else 2.0 / dt)
			var along: float = mass * s.radius * s.radius / 2.0; var cross: float = mass * (s.length * s.length / 12.0 + s.radius * s.radius / 4.0); spin[f] += omega * cross + (s.axis as Vector3) * (omega.dot(s.axis) * (along - cross))
	var moment := _derivatives(spin, fps, 1)
	return range(n).map(func(f: int) -> Dictionary: return {"force": (acc[f] as Vector3) / G + Vector3.UP, "moment": (moment[f] as Vector3) / G, "acceleration": acc[f], "velocity": vel[f], "complete": rows[f].com != null and rows[f].dynamics != null})

## Pushes at the patches (none pulls, all within the friction) that come nearest to what a frame demands: {forceResidual, momentResidual, residual, loads}.
static func solve_forces(row: Dictionary, demand: Dictionary, patches: Array, friction: float = SUPPORT.friction, rounds := 96) -> Dictionary:
	var height := clampf(row.get("stature", 1.7), 0.7, 2.2); var f: Vector3 = demand.force; var mo: Vector3 = (demand.moment as Vector3) / height; var rest := PackedFloat64Array([f.x, f.y, f.z, mo.x, mo.y, mo.z]); var cols: Array[PackedFloat64Array] = []; var ids := []; var mu := friction / sqrt(2.0); var loads := {}
	for p: Array in patches: for at: Vector3 in (p[1].patch if p[1].patch.size() else [p[1].point]):
		var arm: Vector3 = (at - (row.com if row.com != null else row.root)) / height
		for x: float in [-mu, mu]: for z: float in [-mu, mu]: var push := Vector3(x, 1.0, z); var turn := arm.cross(push); cols.append(PackedFloat64Array([x, 1.0, z, turn.x, turn.y, turn.z])); ids.append(p[0])
	var w := PackedFloat64Array(); var norm := PackedFloat64Array(); w.resize(cols.size()); w.fill(maxf(0.0, f.y) / maxi(1, cols.size()))
	for i in cols.size():
		var c := cols[i]; var sum := 0.0002
		for j in 6: sum += c[j] * c[j]; rest[j] -= c[j] * w[i]
		norm.append(sum)
	for pass_i in rounds:
		var change := 0.0
		for i in cols.size():
			var c := cols[i]; var d := -0.0002 * w[i] + c[0] * rest[0] + c[1] * rest[1] + c[2] * rest[2] + c[3] * rest[3] + c[4] * rest[4] + c[5] * rest[5]; var next := maxf(0.0, w[i] + d / norm[i]); var by := next - w[i]; w[i] = next; change += absf(by)
			for j in 6: rest[j] -= c[j] * by
		if change < 1e-6: break
	for i in w.size(): if w[i] > 0.001: loads[ids[i]] = loads.get(ids[i], 0.0) + w[i]
	var a := sqrt(rest[0] * rest[0] + rest[1] * rest[1] + rest[2] * rest[2]); var b := sqrt(rest[3] * rest[3] + rest[4] * rest[4] + rest[5] * rest[5]); return {"forceResidual": a, "momentResidual": b, "residual": sqrt(a * a + b * b), "loads": loads}

## Whether the body is carried on every frame it does not fly: {frames, unsupportedFrames, unsupportedGap, forceResidual, momentResidual, unresolved}.
static func diagnostics(rows: Array, fps: float, floor_y := 0.0) -> Dictionary:
	var need := motion(rows, fps); var frames := []
	for f in rows.size():
		var row: Dictionary = rows[f]; var clear := INF; var on := []
		for id: String in row.support:
			var p: Dictionary = row.support[id]
			if p.vertices <= 0: continue
			clear = minf(clear, p.floor - floor_y)
			if p.floor <= floor_y + SUPPORT.gap and p.floor >= floor_y - 0.03: on.append([id, p])
		frames.append({"frame": f}.merged(solve_forces(row, need[f], on)).merged({"clearance": clear, "flight": (need[f].force as Vector3).length() < 0.28, "measured": is_finite(clear) and row.dynamics != null}))
	var seen := frames.filter(func(r: Dictionary) -> bool: return r.measured); var bare := seen.filter(func(r: Dictionary) -> bool: return not r.flight and r.clearance > SUPPORT.gap and r.forceResidual > SUPPORT.force)
	var most := func(list: Array, key: String) -> float: return list.reduce(func(a: float, r: Dictionary) -> float: return maxf(a, r[key]), 0.0)
	return {"frames": frames, "unsupportedFrames": bare.size(), "unsupportedGap": most.call(bare, "clearance"), "forceResidual": most.call(seen, "forceResidual"), "momentResidual": most.call(seen, "momentResidual"), "unresolved": seen.filter(func(r: Dictionary) -> bool: return not r.flight and (r.forceResidual > SUPPORT.force or r.momentResidual > SUPPORT.moment))}

## Everything about the rows of a motion.
static func review(rows: Array, fps := 24.0, edits := [], floor_y := 0.0) -> Dictionary: var c := intervals(rows, fps, edits, floor_y); return c.merged({"metrics": metrics(rows, c.masks, fps, floor_y), "support": diagnostics(rows, fps, floor_y)})

## A corrected motion against the bare one, both from `review`. hits: per frame what capsules.gd found in the corrected one.
## {verified, contactDefects, continuityRegressed, collisionFrames, reasons: what stands in the way of "verified"}.
static func judge(before: Dictionary, after: Dictionary, hits := []) -> Dictionary:
	var m: Dictionary = after.metrics; var b: Dictionary = before.metrics; var why := []; var hit := hits.filter(func(h: Array) -> bool: return h.size() > 0).size(); var measured: bool = m.surfaceMeasured and after.support.frames.all(func(r: Dictionary) -> bool: return r.measured)
	var jerk: bool = m.kneeStep > maxf(b.kneeStep + 2.0, 12.0) or m.kneeAcceleration > maxf(1e-6, b.kneeAcceleration * 1.1) or m.rootAcceleration > maxf(1e-6, b.rootAcceleration * 1.1); var defects: bool = m.penetration > LIMITS.floor or m.slide > LIMITS.slide or m.float > LIMITS.float or after.support.unsupportedFrames > 0
	for x: Array in [[not measured, "the skin or the body's segments could not be measured"], [after.spans.is_empty(), "nothing is planted anywhere"], [defects, "a contact goes into the floor, slides, floats or carries nothing"], [after.support.unresolved.size() > 0, "%d frames ask for forces the contacts cannot give" % after.support.unresolved.size()], [hit > 0, "it runs into something on %d frames" % hit], [jerk, "the knees or the hips jerk more than before"]]: if x[0]: why.append(x[1])
	return {"verified": why.is_empty(), "contactDefects": defects, "continuityRegressed": jerk, "collisionFrames": hit, "reasons": why}
