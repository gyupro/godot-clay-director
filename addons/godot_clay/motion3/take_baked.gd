extends RefCounted
## Keys merged into a take: the take's own frames rewritten, so merged keys are the motion. The compiled take is never touched: the merge is kept as patches
## beside it ({bones: [name], frames: [source frame], rot: 4 per frame per bone, hips?: 3 per frame}) in SOURCE frames (before the timing edit,
## take_edit.gd), so a later cut or speed change carries them along. Ported from CozyClay 3.3.10 src/motion3/take-baked.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Edit := preload("res://addons/godot_clay/motion3/take_edit.gd")

static func _nlerp(a: Array, ia: int, ib: int, t: float) -> Array:
	var q := []; var dot := 0.0; var n := 0.0
	for k in 4: dot += a[ia + k] * a[ib + k]
	for k in 4: q.append(a[ia + k] * (1.0 - t) + a[ib + k] * (-1.0 if dot < 0 else 1.0) * t); n += q[k] * q[k]
	n = sqrt(n) if n > 0 else 1.0
	return q.map(func(v: float) -> float: return JS.round_to(v / n, 6))

## A patch read on the timeline (rot / hips hold timeline frames start..end, densely) as a patch in source frames. edit: the take's timing edit (null: the
## timeline is the source); source_frames: the compiled take's frame count.
static func source_patch(p: Dictionary, edit: Variant, source_frames: int) -> Dictionary:
	var B: int = p.bones.size(); var start := int(p.start); var end := int(p.end); var hips: Variant = p.get("hips"); var frames := []; var rot := []; var out_hips := []; var plan := Edit.normalize(edit, source_frames)
	var sample := func(source: int, at: float) -> void:
		var i0 := clampi(floori(at), start, end); var i1 := mini(end, i0 + 1); var t := clampf(at - i0, 0.0, 1.0); frames.append(source)
		for b in B: rot.append_array(_nlerp(p.rot, ((i0 - start) * B + b) * 4, ((i1 - start) * B + b) * 4, t))
		if hips != null: for k in 3: out_hips.append(JS.round_to(hips[(i0 - start) * 3 + k] * (1.0 - t) + hips[(i1 - start) * 3 + k] * t, 6))
	if plan.is_empty() or Edit.is_identity(plan, source_frames): for f in range(start, end + 1): sample.call(f, float(f))
	else: for g: Dictionary in Edit.layout(plan): for s in range(g.sourceStart, g.sourceEnd + 1):
		var at: float = float(g.timelineStart) if g.timelineFrames <= 1 or g.sourceEnd == g.sourceStart else g.timelineStart + ((s - g.sourceStart) / float(g.sourceEnd - g.sourceStart)) * (g.timelineFrames - 1)
		if at >= start - 1e-6 and at <= end + 1e-6: sample.call(s, at)
	return {"bones": p.bones.duplicate(), "frames": frames, "rot": rot}.merged({"hips": out_hips} if hips != null else {})

## Saved patches checked; empty when there are none (or they are not patches).
static func normalize(v: Variant) -> Array:
	var ok: bool = v is Array and v.size() > 0 and v.all(func(p: Variant) -> bool: return p is Dictionary and p.get("bones") is Array and p.bones.all(func(n: Variant) -> bool: return n is String) and p.get("frames") is Array and p.frames.all(JS.is_int) and p.get("rot") is Array and p.rot.size() == p.frames.size() * p.bones.size() * 4 and p.rot.all(JS.is_num) and (not p.has("hips") or (p.hips is Array and p.hips.size() == p.frames.size() * 3 and p.hips.all(JS.is_num))))
	return v.duplicate(true) if ok else []

## The compiled take with its `baked` patches written in: the same take when there are none.
static func apply(take: Dictionary) -> Dictionary:
	var baked := normalize(take.get("baked"))
	if baked.is_empty() or not take.has("rot"): return take
	var B: int = take.bones.size(); var rot: PackedFloat32Array = take.rot.duplicate(); var hips: PackedFloat32Array = take.hips.duplicate()
	for p: Dictionary in baked: for i in p.frames.size():
		var f := int(p.frames[i]); var n: int = p.bones.size()
		if f < 0 or f >= take.frameCount: continue
		for j in n: var b: int = take.bones.find(p.bones[j]); if b >= 0: for k in 4: rot[(f * B + b) * 4 + k] = p.rot[(i * n + j) * 4 + k]
		if p.has("hips"): for k in 3: hips[f * 3 + k] = p.hips[i * 3 + k]
	return take.merged({"rot": rot, "hips": hips}, true)
