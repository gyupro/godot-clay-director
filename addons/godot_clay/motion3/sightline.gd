extends RefCounted
## What stands between a camera and the character: straight rays from the eye to the joints against the scene's boxes. A box may be mostly air (a stair, a
## table, an arch): solids {id: func(box, eye, p) -> bool} says for such a body whether it really hides the point.
## A body rides what is held: what a hand carries hides nothing.
## Ported from CozyClay 3.3.10 src/motion3/sightline.js (AGPL-3.0-or-later). The original's own solids (src/solid-shape.js) come from its editor's meshes; here
## a scene is boxes unless the caller knows better.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const EPS := 1e-6
## Share of the joints a box must hide to count: a hand resting on a table is not the table hiding the character.
const MIN_HIDDEN := 0.05
## Share of the body hidden at which the character counts as hidden from a camera.
const HIDDEN_SHARE := 0.5

## Where a segment from eye to p enters a box {pos (base centre), R, half}, as 0..1 of its length; -1 when it misses.
static func entry(eye: Vector3, p: Vector3, box: Dictionary) -> float:
	var half: Variant = box.half; var d := p - eye; var o: Vector3 = eye - (box.pos + box.R.y * half[1]); var lo := 0.0; var hi := 1.0
	for i in 3:
		var start: float = o.dot(box.R[i]); var step: float = d.dot(box.R[i]); var h: float = half[i]
		if absf(step) < EPS:
			if absf(start) > h: return -1.0
			continue
		var t0 := (-h - start) / step; var t1 := (h - start) / step; lo = maxf(lo, minf(t0, t1)); hi = minf(hi, maxf(t0, t1))
		if lo > hi: return -1.0
	return lo

## {id: how many of the points that box hides from the eye}.
static func hidden_by(boxes: Dictionary, eye: Vector3, points: Variant, skip := [], solids := {}) -> Dictionary:
	var by := {}; var behind := _behind(boxes, eye, points, skip, solids)
	for id: String in behind: by[id] = behind[id].size()
	return by
## {id: the numbers of the points that box hides}. The same sums as entry(), those of the box alone made once; a box that does not reach into the space
## between the eye and the points is passed over (a millimetre and more to spare).
static func _behind(boxes: Dictionary, eye: Vector3, points: Variant, skip: Array, solids: Dictionary) -> Dictionary:
	var out := {}; var lo := eye; var hi := eye
	for p: Vector3 in points: lo = lo.min(p); hi = hi.max(p)
	for id: String in boxes:
		var box: Dictionary = boxes[id]; if box.get("half") == null or box.get("ignore") or box.get("carried") or id in skip: continue
		var turn: Basis = box.R; var half: Variant = box.half; var middle: Vector3 = box.pos + turn.y * half[1]; var reach: Vector3 = turn.x.abs() * half[0] + turn.y.abs() * half[1] + turn.z.abs() * half[2]; var spare := Vector3.ONE * (0.001 + 1e-5 * (middle.length() + reach.length()))
		if absf(turn.determinant() - 1.0) < 1e-3:
			var a := middle - reach - spare; var b := middle + reach + spare
			if a.x > hi.x or a.y > hi.y or a.z > hi.z or b.x < lo.x or b.y < lo.y or b.z < lo.z: continue
		var o := eye - middle; var from := [o.dot(turn.x), o.dot(turn.y), o.dot(turn.z)]; var mostly_air: bool = solids.has(id); var n := -1; var hides := PackedInt32Array()
		for p: Vector3 in points:
			n += 1; var d := p - eye; var t_in := 0.0; var t_out := 1.0; var hit := true
			for i in 3:
				var start: float = from[i]; var step: float = d.dot(turn[i]); var h: float = half[i]
				if absf(step) < EPS:
					if absf(start) > h: hit = false; break
					continue
				var t0 := (-h - start) / step; var t1 := (h - start) / step; t_in = maxf(t_in, minf(t0, t1)); t_out = minf(t_out, maxf(t0, t1))
				if t_in > t_out: hit = false; break
			if hit and (not mostly_air or solids[id].call(box, eye, p)): hides.append(n)
		if hides.size(): out[id] = hides
	return out

## What hides the character from the eye at frame f: {share (0..1 of its joints), by: [ids that hide at least MIN_HIDDEN of them, or a focus point]}.
## focus: [{p, own: [ids it is on]}] points that must show too. joints: the points per frame if not the take's own (shot_framing.gd placed_joints).
static func blockers_at(m: Motion, eye: Vector3, f: int, focus := [], solids := {}, joints: Variant = null) -> Dictionary:
	var frame: Variant = m.own_frame(f); if frame == null: return {"share": 0.0, "by": []}
	var points: PackedVector3Array = joints[f - m.f0] if joints != null else frame.s.P; var boxes := Obj.objects_at(m, f); var seen := {}; var gone := {}
	var by := _behind(boxes, eye, points, [], solids)
	for id: String in by:
		if by[id].size() / float(points.size()) >= MIN_HIDDEN: seen[id] = true
		for n: int in by[id]: gone[n] = true
	for w: Dictionary in focus: for id: String in hidden_by(boxes, eye, [w.p], w.get("own", []), solids): seen[id] = true
	var ids := seen.keys(); ids.sort(); return {"share": JS.round_to(gone.size() / float(points.size()), 2), "by": ids}
