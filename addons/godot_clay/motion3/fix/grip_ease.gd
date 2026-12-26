extends RefCounted
## A hand that takes a thing as a hand does: the fingers open on the way and close round the thing from outside. Ours, not CozyClay's, and off unless the
## spec asks for it: "fix": {"easeGrip": true}, or a number of frames, 4 to 12 (true: 5): a finger needs at least so many from open to closed.
## The original makes a fist on the way, inside the thing by the time the hand is there, sets the fingers on the surface in the grab's one frame and searches
## on while the thing settles in the hand; let go, they are back in the preset in one frame. With easeGrip each finger takes the way from its preset to the
## settled hold's own shape (and from the hold back) that keeps it out of the thing the most and moves it the least, within that speed: the cheapest way over
## a grid of (frame, how far closed), from bent 30 degrees back over flat to the hold.
## A palm that is in the thing (a spec that aims the hand at the middle of a cup) keeps the roots of the fingers in it too: aim at its side.
## Nothing else moves: the hands, the objects and every frame of the settled hold are what they are without it.
## License: AGPL-3.0-or-later (godot_clay).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Anchors := preload("res://addons/godot_clay/motion3/compiler/anchors.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Seat := preload("res://addons/godot_clay/motion3/seat.gd")
const Shapes := preload("res://addons/godot_clay/motion3/shapes.gd")
const KEY := "easeGrip"
const FRAMES := 5
const LEAST := 4
const MOST := 12
const WAY := 0.09                # m a finger's tip goes from open to closed, on a hand of 1.8 m
const LEAD := 1.25                # s before the grab and after the release the fingers may use
const TRANSIT := 8                # frames in which the preset gives way at the far end
const BACK := 30.0                # deg a finger bends back past flat at most
const STEPS := 12                 # of the grid, from flat to the hold; as many again from flat to bent back
const SKIN := 0.009               # m, a finger's radius (qa/grasp_checks.gd)
const INTO := 0.0005              # m in the thing that cost nothing
const STILL := 0.01               # what a mm^2 of a finger's step costs against a mm^2 in the thing
const NEAR := 0.13                # m from a knuckle: a thing further off is not touched

## Over how many frames, 0: not asked for.
static func frames_of(fix: Variant) -> int:
	var v: Variant = fix.get(KEY) if fix is Dictionary else null
	return (FRAMES if v else 0) if v is bool else clampi(roundi(v), LEAST, MOST) if v is int or v is float else 0

static func _smooth(t: float) -> float: var u := clampf(t, 0.0, 1.0); return u * u * (3.0 - 2.0 * u)

## One finger: its joints (3 and the tip), the bones' offsets, its holding and its flat shape, each joint in its parent's frame, and what it bends about.
static func _finger(sk: Sk, side: String, name: String, s: Sk.State) -> Dictionary:
	var ids := [1, 2, 3, 4].map(func(i: int) -> int: return sk.at("%sHand%s%d" % [side, name, i]))
	if ids.any(func(i: int) -> bool: return i < 0): return {}
	var rest := sk.rest_state(); var out := {"ids": ids, "hand": sk.parent[ids[0]], "bones": [], "flat": [], "hold": _now(sk, ids, s), "axis": Vector3.ZERO}
	for i in 3: var j: int = ids[i]; out.flat.append(M.quat_from_mat(rest.R[sk.parent[j]].transposed() * rest.R[j])); out.bones.append(s.R[j].transposed() * (s.P[ids[i + 1]] - s.P[j]))
	var bend: Quaternion = out.flat[1].inverse() * out.hold[1]; var v := Vector3(bend.x, bend.y, bend.z) * (-1.0 if bend.w < 0.0 else 1.0)
	if v.length() > 0.001: out.axis = v.normalized()
	return out

static func _now(sk: Sk, ids: Array, s: Sk.State) -> Array: return range(3).map(func(i: int) -> Quaternion: return M.quat_from_mat(s.R[sk.parent[ids[i]]].transposed() * s.R[ids[i]]))

## The finger so far closed: 1 the hold, 0 flat, -1 bent back at its root.
static func _shape_at(g: Dictionary, c: float) -> Array:
	var q := range(3).map(func(i: int) -> Quaternion: return g.flat[i].slerp(g.hold[i], maxf(c, 0.0)))
	if c < 0.0 and g.axis != Vector3.ZERO: q[0] = q[0] * Quaternion(g.axis, deg_to_rad(BACK) * c)
	return q

## Knuckle, joints and tip of a finger in that shape, from its knuckle, in the hand's frame.
static func _line(g: Dictionary, shape: Array) -> PackedVector3Array:
	var r := Basis.IDENTITY; var p := Vector3.ZERO; var out := PackedVector3Array([p])
	for i in 3: r = r * Basis(shape[i]); p += r * g.bones[i]; out.append(p)
	return out

## The parts of object id where they are at frame f.
static func entries_at(m: Motion, id: String, f: int) -> Array:
	return Obj.parts_of(m.scene, id).map(func(p: String) -> Dictionary: var e: Dictionary = m.scene.objects[p].duplicate(); e.merge(Obj.object_pose_at(m, p, f), true); return e)

## Frame f with those finger shapes ({finger: [3 quaternions]}): a new record, the old one may be somebody's snapshot.
static func _lay(m: Motion, k: String, fingers: Dictionary, f: int, shapes: Dictionary) -> void:
	var fr: Dictionary = m.own_frame(f).duplicate(); var s: Sk.State = fr.s.copy()
	for n: String in shapes: for i in 3: var j: int = fingers[n].ids[i]; m.sk.rotate_subtree(s, j, s.P[j], s.R[m.sk.parent[j]] * Basis(shapes[n][i]) * s.R[j].transposed())
	fr.s = s; fr.diag = fr.diag.duplicate(); if fr.diag.has("props"): fr.diag.props = fr.diag.props.duplicate()
	Anchors.measure_props(m, k, s, fr.diag); m.frames[f - m.f0] = fr

## The cheapest way through the grid from the hold (the last column of row 0) to the preset (row n), no joint further than `step` m a frame: a column per
## row, or [] when there is none that slow.
static func _cheapest(lines: Array, cost: Array, step: float) -> Array:
	var n := lines.size() - 1; var wide: int = lines[0].size(); var best := PackedFloat64Array(); best.resize(wide); best.fill(INF); best[-1] = 0.0; var from := []
	for i in range(1, n + 1):
		var next := PackedFloat64Array(); next.resize(wide); next.fill(INF); var came := PackedInt32Array(); came.resize(wide)
		for k in wide:
			var to: PackedVector3Array = lines[i][k]
			for j in wide:
				if best[j] >= next[k]: continue
				var was: PackedVector3Array = lines[i - 1][j]; var moved := to[3].distance_to(was[3])
				if moved > step: continue
				moved = maxf(moved, maxf(to[1].distance_to(was[1]), to[2].distance_to(was[2]))); var c := best[j] + moved * moved * 1e6 * STILL
				if moved <= step and c < next[k]: next[k] = c; came[k] = j
			next[k] += cost[i][k]
		best = next; from.append(came)
	var at := 0; for k in wide: if best[k] < best[at]: at = k
	if best[at] == INF: return []
	var out := [at]; for i in range(n - 1, -1, -1): at = from[i][at]; out.push_front(at)
	return out

## The fingers from the settled hold's edge out (step -1: back from where it settles, 1: on from the release) to the preset at `far`.
static func _way(m: Motion, k: String, id: String, fingers: Dictionary, edge: int, step: int, far: int, frames: int) -> void:
	var n := absi(far - edge); if n < 2: return
	var sk := m.sk; var size: float = sk.rig_scale("hand"); var skin := SKIN * size; var laid := []; for i in n: laid.append({})
	var soft := mini(TRANSIT, maxi(1, n / 2)); var things := []; for i in n + 1: things.append(entries_at(m, id, edge + step * i))
	for name: String in fingers:
		var g: Dictionary = fingers[name]; var shapes := []; var lines := []; var cost := []; var ways := []; for c in range(-STEPS, STEPS + 1): ways.append(_shape_at(g, c / float(STEPS)))
		for i in n + 1:
			var s: Sk.State = m.own_frame(edge + step * i).s; var on := 1.0 if i == 0 else _smooth((n - i) / float(soft)); var row := ways
			if on < 1.0: var preset := _now(sk, g.ids, s); row = ways.map(func(w: Array) -> Array: return range(3).map(func(q: int) -> Quaternion: return preset[q].slerp(w[q], on)))
			var line := row.map(func(w: Array) -> PackedVector3Array: return _line(g, w)); var price := PackedFloat64Array(); price.resize(row.size())
			var hand := Transform3D(s.R[g.hand], s.P[g.ids[0]]); var by := (things[i] as Array).filter(func(e: Dictionary) -> bool: return Shapes.signed_distance(e, hand.origin) < NEAR * size)
			if by.size(): for c in row.size():
				var deep := 0.0; var world: PackedVector3Array = hand * line[c]
				for e: Dictionary in by: deep = maxf(deep, Shapes.chain_depth(e, world, skin) - INTO)
				price[c] = deep * deep * 1e6
			shapes.append(row); lines.append(line); cost.append(price)
		# a short way in needs quicker fingers: as little quicker as will do
		var quick := WAY * size / frames; var path := _cheapest(lines, cost, quick)
		while path.is_empty(): quick *= 1.1; path = _cheapest(lines, cost, quick)
		for i in range(1, n):
			var a: Array = shapes[i][path[i - 1]]; var b: Array = shapes[i][path[i]]; var c: Array = shapes[i][path[i + 1]]
			laid[i][name] = range(3).map(func(q: int) -> Quaternion: return b[q].slerp(a[q].slerp(c[q], 0.5), 0.5))
	for i in range(1, n): _lay(m, k, fingers, edge + step * i, laid[i])

## Eases every hold of the grasp path; {"frames", "at": ["r f26-f50", ...]}, or null when no hand holds anything that way.
static func apply(m: Motion, n: int) -> Variant:
	var objects: Dictionary = m.spec.get("objects", {}); var holds := {"l": [], "r": []}; var at := []
	for id: String in objects: if Seat.seats_in_hand(m.spec, objects[id], m.scene, id): holds[m.spec.props[objects[id].prop].hand].append([Obj.span_of(m, objects[id]), id])
	var first := m.f0; var end := m.f0 + m.frames.size() - 1; var lead := roundi(LEAD * m.fps)
	for k: String in holds:
		var spans: Array = holds[k]; spans.sort_custom(func(a: Array, b: Array) -> bool: return a[0][0] < b[0][0]); var side := "Left" if k == "l" else "Right"
		for i in spans.size():
			var grab: int = spans[i][0][0]; var release: int = spans[i][0][1]; var id: String = spans[i][1]; var settled := mini(grab + Seat.SETTLE, release); var fingers := {}; var opening := {}
			if settled < first or settled > end or m.own_frame(settled) == null: continue
			for name: String in L.FINGERS5: var g := _finger(m.sk, side, name, m.own_frame(settled).s); if g.size(): fingers[name] = g; opening[name] = _finger(m.sk, side, name, m.own_frame(mini(release, end)).s)
			if fingers.is_empty(): continue
			if grab > first: var from := maxi(grab - lead, spans[i - 1][0][1] if i else first); _way(m, k, id, fingers, settled, -1, from, n); at.append("%s f%d-f%d" % [k, from, settled])
			if release < end: var to := mini(release + lead, spans[i + 1][0][0] - 1 if i + 1 < spans.size() else end); _way(m, k, id, opening, release, 1, to, n); at.append("%s f%d-f%d" % [k, release, to])
	return {"frames": n, "at": at} if at.size() else null
