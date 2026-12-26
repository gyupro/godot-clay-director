extends RefCounted
## Measured, not judged (observations.near): how close each hand and foot comes to the scene's objects.
## Ported from CozyClay 3.3.10 src/motion3/qa/near.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const FAR := 0.3
const RUNS := 2
const TIPS := ["Thumb4", "Index4", "Middle4", "Ring4", "Pinky4"]
const NEAR_UNITS := "near: hand (palm, fingertips), foot (sole) to the nearest object within 0.3 m (top group; part: the body at the closest frame), 2 closest runs; gap [min, f, max, f] m, < 0 inside"

static func _effector_points(sk: Sk, s: Sk.State) -> Dictionary:
	var out := {}
	for k: String in ["l", "r"]:
		var side: String = Carried.SIDES[k]; var hand := PackedVector3Array([(s.P[sk.index[side + "Hand"]] + s.P[sk.index[side + "HandMiddle1"]]) * 0.5])
		for t: String in TIPS: var b := sk.at(side + "Hand" + t); if b >= 0: hand.append(s.P[b])
		out["hand_" + k] = hand; out["foot_" + k] = PackedVector3Array(G.sole_points(sk, s, side).values())
	return out

## The scene bodies at timeline frame f: {id, root, hand, box, c, r}; follow records and hidden bodies are left out.
static func _boxes_at(m: Motion, f: int) -> Array:
	var out := []; var own: Dictionary = m.spec.get("objects", {})
	for id: String in m.scene.objects:
		var o: Dictionary = m.scene.objects[id]; var up: Array = o.get("ancestors", [])
		if ([id] + up).any(func(k: String) -> bool: var e: Variant = own.get(k); return Carried.is_follow(e) or (e != null and e.get("visible") and not Ch.num_at(m.baked, str(e.visible), f) > 0.5)): continue
		var pose: Variant = Obj.object_pose_at(m, id, f)
		if pose != null: out.append({"id": id, "root": up[-1] if up.size() else id, "hand": Obj.hand_of(m, id, f), "box": {"pos": pose.pos, "R": pose.R, "half": o.half}, "c": pose.pos + pose.R * Vector3(0, o.half.y, 0), "r": o.half.length()})
	return out

## The nearest box to the points within FAR: [root, part, gap], or null; what hand `side` carries is left out.
static func _nearest(points: PackedVector3Array, boxes: Array, side: String) -> Variant:
	var c := Vector3.ZERO; var spread := 0.0; var best: Variant = null
	for p in points: c += p / points.size()
	for p in points: spread = maxf(spread, (p - c).length())
	for b: Dictionary in boxes:
		if (side != "" and b.hand == side) or (c - b.c).length() - b.r - spread > (best[2] if best != null else FAR): continue
		var gap := INF
		for p in points: gap = minf(gap, G.sd_box(p, b.box))
		if gap <= FAR and (best == null or gap < best[2]): best = [b.root, b.id, gap]
	return best

## The RUNS closest runs of frames with the same nearest object, in frame order.
static func _runs_of(rows: Array, f0: int) -> Array:
	var runs := []
	for i in rows.size():
		if rows[i] == null: continue
		var gap: float = rows[i][2]; var f := i + f0; var last: Variant = runs[-1] if runs.size() else null
		if last != null and last.object == rows[i][0] and last.frames[1] == f - 1:
			last.frames[1] = f
			if gap < last.gap[0]: last.gap[0] = gap; last.gap[1] = f; last.part = rows[i][1]
			if gap > last.gap[2]: last.gap[2] = gap; last.gap[3] = f
		else: runs.append({"object": rows[i][0], "part": rows[i][1], "frames": [f, f], "gap": [gap, f, gap, f]})
	runs = JS.sorted_by(JS.sorted_by(runs, func(r: Dictionary) -> float: return r.gap[0]).slice(0, RUNS), func(r: Dictionary) -> float: return r.frames[0])
	for r: Dictionary in runs:
		r.gap[0] = JS.round_to(r.gap[0], 3); r.gap[2] = JS.round_to(r.gap[2], 3)
		if r.part == r.object: r.erase("part")
	return runs

## {hand_l?, hand_r?, foot_l?, foot_r?}, or null when nothing is near; frames are absolute.
static func observe_near(m: Motion) -> Variant:
	var rows := {"hand_l": [], "hand_r": [], "foot_l": [], "foot_r": []}; var near := {}
	if m.scene.get("objects", {}).is_empty(): return null
	for i in m.frames.size():
		var boxes := _boxes_at(m, i + m.f0); var pts := _effector_points(m.sk, m.frames[i].s)
		for k: String in rows: rows[k].append(_nearest(pts[k], boxes, k.right(1) if k.begins_with("hand_") else ""))
	for k: String in rows: var r := _runs_of(rows[k], m.f0); if r.size(): near[k] = r
	return near if near.size() else null
