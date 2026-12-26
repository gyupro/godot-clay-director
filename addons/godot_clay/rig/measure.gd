extends RefCounted
## Is a move right? Numbers, frame by frame, of what goes wrong with rigs: feet that slide or sink, joints past their limits, goals that are not reached,
## elbows and knees that cave in, bones that jump. License: AGPL-3.0-or-later (godot_clay).
##
##   print(JSON.stringify(Measure.move(c, "walk")))                      # c: rig/sheet.gd

const Bind := preload("res://addons/godot_clay/rig/bind.gd")
const Constraints := preload("res://addons/godot_clay/rig/constraints.gd")
const Ik := preload("res://addons/godot_clay/rig/ik.gd")
const Sheet := preload("res://addons/godot_clay/rig/sheet.gd")
const NEAR := 0.004         # m: skin so near to the floor touches it

## {frames, limits: {bone: {least, most (degrees per axis), over}}, goals: {bone: mm}, floor: {lowest, slide (mm in a frame), slide_mean}, joints: {bone: {bend, volume}}, turn: {degrees in a frame, bone, frame}}. o: {floor: 0.0, every: frames between two looks at the skin}
static func move(c: Dictionary, called: String, o := {}) -> Dictionary:
	var a: RefCounted = c.armature; var from := int(c.moves[called].from); var to := int(c.moves[called].to); var ground: float = o.get("floor", 0.0); var every: int = o.get("every", 4)
	var out := {"frames": to - from + 1, "limits": {}, "goals": {}, "floor": {}, "joints": {}, "turn": {"degrees": 0.0}}; var feet := _feet(c); var patches := _patches(c); var last: Array[Transform3D] = []; var was := PackedVector3Array(); var low := INF; var slide := 0.0; var all := 0.0; var n := 0; var when := 0
	for w: Dictionary in c.moves[called].switches:       # the frame of the change as it is and as it would have been without: how far a joint or an end is apart
		var now: Array[Transform3D] = Sheet.pose_at(c, called, w.f).frames(); var far := 0.0
		for i: int in a.size():
			var b: Dictionary = a.bones[i]; if b.name == c.moves[called].rules[w.rule].target: continue
			for along: float in [0.0, a.length(b.name)]: far = maxf(far, (now[i] * Vector3(0, along, 0)).distance_to(w.shown[i] * Vector3(0, along, 0)))
		out.get_or_add("switches", []).append({"bone": c.moves[called].rules[w.rule].bone, "frame": w.f, "to": w.to, "jump_mm": snappedf(far * 1000.0, 0.0001)})
	for f in range(from, to + 1):
		var pose: RefCounted = Sheet.pose_at(c, called, f); var frames: Array[Transform3D] = pose.frames()
		for i: int in a.size():
			var b: Dictionary = a.bones[i]
			if b.has("ik"): _limits(out.limits.get_or_add(b.name, {"least": [INF, INF, INF], "most": [-INF, -INF, -INF], "over": 0.0}), b.ik, Ik.angles(Basis(pose.rot[i])))
			if last: var d := rad_to_deg(Quaternion(last[i].basis.orthonormalized()).angle_to(Quaternion(frames[i].basis.orthonormalized()))); if d > out.turn.degrees: out.turn = {"degrees": snappedf(d, 0.01), "bone": b.name, "frame": f}
		for r: Dictionary in c.moves[called].rules: if r.type == "ik" and r.target is String and _leads(r, f): var i: int = a.at(r.bone); var far: float = (frames[i] * Vector3(0, a.length(r.bone), 0)).distance_to(frames[a.at(r.target)].origin) * 1000.0; if far > out.goals.get(r.bone, [-1.0, 0])[0]: out.goals[r.bone] = [snappedf(far, 0.001), f]
		if feet:
			var now := Bind.deform(feet, a, frames, 4 if feet.most() <= 4 else 8); var here := 0.0
			for i in now.size():
				low = minf(low, now[i].y - ground)
				if was and now[i].y - ground < NEAR and was[i].y - ground < NEAR: here = maxf(here, Vector2(now[i].x - was[i].x, now[i].z - was[i].z).length())
			was = now; all += here; n += 1; if here > slide: slide = here; when = f
		if (f - from) % every == 0:
			for j: String in patches:
				var p: Dictionary = patches[j]; var v: float = _volume(Bind.deform(p.weights, a, frames, 4 if p.weights.most() <= 4 else 8), p.tris, frames[a.at(j)].origin) / p.volume; var bend := rad_to_deg((frames[a.at(j)].basis.y).angle_to(frames[a.at(p.up)].basis.y)); var row: Dictionary = out.joints.get_or_add(j, {"bend": 0.0, "volume": 1.0, "at_bend": 0.0})
				row.bend = snappedf(maxf(row.bend, bend), 0.1); if v < row.volume: row.volume = snappedf(v, 0.001); row.at_bend = snappedf(bend, 0.1)
		last = frames
	if n: out.floor = {"lowest_mm": snappedf(low * 1000.0, 0.01), "slide_mm": snappedf(slide * 1000.0, 0.01), "slide_frame": when, "slide_mean_mm": snappedf(all / n * 1000.0, 0.01)}
	for b: String in out.limits: var l: Dictionary = out.limits[b]; l.least = l.least.map(func(x: float) -> float: return snappedf(x, 0.01)); l.most = l.most.map(func(x: float) -> float: return snappedf(x, 0.01)); l.over = snappedf(l.over, 0.001)
	return out

static func _leads(r: Dictionary, f: int) -> bool: var w: Variant = r.get("influence", 1.0); return (w.value(f) if w is Object else float(w)) >= 1.0

static func _limits(row: Dictionary, l: Dictionary, v: Vector3) -> void:
	for k in 3:
		row.least[k] = minf(row.least[k], v[k]); row.most[k] = maxf(row.most[k], v[k])
		if l.get("lock", [false, false, false])[k]: row.over = maxf(row.over, absf(v[k])); continue
		if l.has("min") and l.min[k] != null: row.over = maxf(row.over, l.min[k] - v[k])
		if l.has("max") and l.max[k] != null: row.over = maxf(row.over, v[k] - l.max[k])

## The weights of some places of a part alone, for looking at them often.
static func _some(w: RefCounted, places: PackedInt32Array) -> RefCounted:
	var m: RefCounted = w.mesh.get_script().new(); for i in places: m.verts.append(w.mesh.verts[i])
	var out: RefCounted = w.get_script().empty(m, w.bones)
	for j: int in w.w.size(): for k in places.size(): out.w[j][k] = w.w[j][places[k]]
	return out

## What of the skin may touch the floor: the places that follow a bone lower than a tenth of the body, in the first part that has some.
static func _feet(c: Dictionary) -> RefCounted:
	var a: RefCounted = c.armature
	for part: Dictionary in c.parts:
		var v: PackedVector3Array = part.weights.mesh.verts; var low := INF; var high := -INF; var some := PackedInt32Array()
		for p in v: low = minf(low, p.y); high = maxf(high, p.y)
		for i in v.size(): if v[i].y < low + (high - low) * 0.03: some.append(i)
		if some and a.size(): return _some(part.weights, some)
	return null

## Round every joint of a chain that is bent by a rule or limits: the skin nearer than its bones are thick, seen from the joint.
static func _patches(c: Dictionary) -> Dictionary:
	var out := {}; var a: RefCounted = c.armature
	if c.parts.is_empty(): return out
	var w: RefCounted = c.parts[0].weights; var v: PackedVector3Array = w.mesh.verts; var tris: PackedInt32Array = w.mesh.tris
	for b: Dictionary in a.bones:
		var up: String = b.parent; var j: int = a.at(b.name)
		if up == "" or a.children(b.name).is_empty() or (a.bone(up).tail as Vector3).distance_to(b.head) > 1e-3 or a.length(b.name) < 0.15 or a.length(up) < 0.15 or (b.tail - b.head).angle_to(a.bone(up).tail - a.bone(up).head) > 0.6: continue
		var near := {}; var reach: float = 0.35 * minf(a.length(b.name), a.length(up)); var k_up: int = a.at(up); var own := PackedInt32Array(); var some := PackedInt32Array()
		for i in v.size(): if v[i].distance_to(b.head) < reach and w.w[j][i] + w.w[k_up][i] > 0.6: near[i] = some.size(); some.append(i)
		for t in range(0, tris.size(), 3): if near.has(tris[t]) and near.has(tris[t + 1]) and near.has(tris[t + 2]): own.append_array([near[tris[t]], near[tris[t + 1]], near[tris[t + 2]]])
		if own.size() < 30: continue
		var few := _some(w, some); out[b.name] = {"up": up, "weights": few, "tris": own, "volume": _volume(few.mesh.verts, own, b.head)}
	return out

static func _volume(v: PackedVector3Array, tris: PackedInt32Array, c: Vector3) -> float:
	var out := 0.0
	for t in range(0, tris.size(), 3): out += (v[tris[t]] - c).cross(v[tris[t + 1]] - c).dot(v[tris[t + 2]] - c)
	return absf(out) / 6.0
