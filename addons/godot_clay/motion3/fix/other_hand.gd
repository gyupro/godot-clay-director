extends RefCounted
## The second hand on a carried object: when the other hand is on IK and near the object just after the grab, its wrist is held where the
## carrying wrist sits, mirrored across the object's middle plane, on every carried frame, its fingers and forearm out of the object.
## Ported from CozyClay 3.3.10 src/motion3/fix/other-hand.js (AGPL-3.0-or-later).

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Ease := preload("res://addons/godot_clay/motion3/fix/ease.gd")
const EASE := 4
const REACH := 0.1
const MARGIN := 0.004
const PASSES := 3
const PARTS := [["Hand", "HandMiddle3", 0.022], ["ForeArm", "Hand", 0.033]]

static func other_hand_hold(m: Motion) -> Variant:
	var f0 := m.f0; var last := f0 + m.frames.size() - 1; var touched := {}; var held := []; var own: Dictionary = m.spec.get("objects", {}); var x := m.sk.index
	for id: String in own:
		var o: Variant = own[id]
		if not o is Dictionary or not o.has("grab"): continue
		var k: String = m.spec.get("props", {}).get(o.get("prop", ""), {}).get("hand", ""); var other := "r" if k == "l" else "l" if k == "r" else ""; var part: Variant = m.scene.objects.get(id); var ch := "hand_" + other
		if other == "" or not m.baked.has(ch) or part == null or part.get("half") == null: continue
		var span := Obj.span_of(m, o); var at := mini(span[0] + EASE, last); var pose: Variant = Obj.root_pose_at(m, id, at); var fr: Variant = m.own_frame(at)
		if pose == null or fr == null or not Ch.num_at(m.baked, "armw_" + other, at) >= 0.5: continue
		var mine: Vector3 = (fr.s.P[x[Pose.SIDES[k] + "Hand"]] - pose.pos) * (pose.R as Basis); var theirs: Vector3 = (fr.s.P[x[Pose.SIDES[other] + "Hand"]] - pose.pos) * (pose.R as Basis); var half: Vector3 = part.half
		# holding only when it is near the object at the grab: a free hand swinging by is left alone
		if maxf(absf(theirs.x) - half.x, maxf(absf(theirs.y - half.y) - half.y, absf(theirs.z) - half.z)) > REACH: continue
		var axis := 2 if absf(mine.z) > absf(mine.x) else 0; var want := mine; want[axis] = -mine[axis]
		held.append({"id": id, "other": other, "axis": axis, "sign": signf(want[axis]) if want[axis] != 0 else 1.0, "half": half})
		for f in range(maxi(span[0], f0), mini(span[1], last) + 1):
			var p: Variant = Obj.root_pose_at(m, id, f)
			if p == null or not Ch.num_at(m.baked, "armw_" + other, f) >= 0.5: continue
			var target: Vector3 = p.pos + p.R * want; var w := Ease.smooth(minf(1.0, (f - span[0] + 1) / float(EASE))); var v := Ch.vec64_at(m.baked, ch, f)
			for i in 3: v[i] = Ease.round4(v[i] + (target[i] - v[i]) * w)
			Ch.put_vec(m.baked, ch, f, v); touched[f] = true
	if touched.is_empty(): return null
	Compile.solve(m, touched.keys())
	# the wrist sits mirrored, but the fingers may point into the object: the wrist goes out through the face until they clear it
	for pass_ in PASSES:
		var moved := []
		for h: Dictionary in held: for f: int in touched:
			var p: Variant = Obj.root_pose_at(m, h.id, f); var fr: Variant = m.own_frame(f)
			if p == null or fr == null: continue
			var box := {"pos": p.pos, "R": p.R, "half": h.half}; var depth := 0.0; var side: String = Pose.SIDES[h.other]
			for c: Array in PARTS: for q in G.seg_points(fr.s.P[x[side + c[0]]], fr.s.P[x[side + c[1]]], 5): depth = maxf(depth, c[2] - G.sd_box(q, box))
			if depth <= MARGIN / 2.0: continue
			var n := Vector3.ZERO; n[h.axis] = h.sign; var by: Vector3 = p.R * n * (depth + MARGIN); var v := Ch.vec64_at(m.baked, "hand_" + h.other, f)
			for i in 3: v[i] = Ease.round4(v[i] + by[i])
			Ch.put_vec(m.baked, "hand_" + h.other, f, v); moved.append(f)
		if moved.is_empty(): break
		Compile.solve(m, moved)
	return {"frames": touched.size(), "how": "the other hand held on the carried object, opposite the carrying palm, its fingers out of it"}
