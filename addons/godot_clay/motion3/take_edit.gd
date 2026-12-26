extends RefCounted
## Timing edits on a take: it is cut into segments, each playing a SOURCE frame range at its own speed (0.1x to 4x), and segments can be removed or the
## take trimmed. The edit never touches the compiled take: render resamples its arrays onto the timeline, so undo and a new compile start from the same
## source. Frame numbers the timeline shows are edited frames; keys pinned to them ride remap_keys when the edit changes.
## Ported from CozyClay 3.3.10 src/motion3/take-edit.js (AGPL-3.0-or-later). A segment is {id, sourceStart, sourceEnd, speed}; an edit is a list of them.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const SPEED_MIN := 0.1
const SPEED_MAX := 4.0
const TRIM_MIN_FRAMES := 12

static func _speed(v: float) -> float: return JS.round_to(JS.round_i(v / 0.1) * 0.1, 1)
static func _source_frames(s: Dictionary) -> int: return int(s.sourceEnd - s.sourceStart + 1)
static func _frames(s: Dictionary) -> int: return maxi(1, JS.round_i(_source_frames(s) / float(s.speed)))

## The whole take of `frames` frames as one segment; empty when frames is no positive number.
static func create(frames: int) -> Array: return [{"id": "motion-0", "sourceStart": 0, "sourceEnd": frames - 1, "speed": 1.0}] if frames >= 1 else []
static func duration(edit: Variant) -> int: return JS.list(edit).reduce(func(n: int, s: Dictionary) -> int: return n + _frames(s), 0)

## Each segment with where it sits on the timeline (inclusive frames).
static func layout(edit: Array) -> Array:
	var at := 0; var out := []
	for s: Dictionary in edit: var n := _frames(s); out.append(s.merged({"timelineStart": at, "timelineEnd": at + n - 1, "timelineFrames": n}, true)); at += n
	return out

## The (fractional) source frame a timeline frame shows.
static func to_source(edit: Array, frame: float) -> float:
	var l := layout(edit); var at := clampf(frame if is_finite(frame) else 0.0, 0.0, l[-1].timelineEnd); var s: Dictionary = l[-1]
	for x: Dictionary in l: if at <= x.timelineEnd: s = x; break
	return float(s.sourceStart) if s.timelineFrames <= 1 else s.sourceStart + ((at - s.timelineStart) / (s.timelineFrames - 1.0)) * (s.sourceEnd - s.sourceStart)

## The timeline frame that shows a source frame, or -1 when it was cut away.
static func to_timeline(edit: Array, source: float) -> int:
	for s: Dictionary in layout(edit): if source >= s.sourceStart and source <= s.sourceEnd: return int(s.timelineStart) if s.sourceEnd == s.sourceStart else JS.round_i(s.timelineStart + ((source - s.sourceStart) / float(s.sourceEnd - s.sourceStart)) * (s.timelineFrames - 1))
	return -1

## Frame keys ([{frame, ...}]) through an edit change: the earlier old frame wins a shared new frame, keys whose source frames were cut away drop out.
static func remap_keys(keys: Array, before: Array, after: Array) -> Array:
	var out := {}
	for k: Dictionary in JS.sorted_by(keys, func(x: Dictionary) -> float: return x.frame): var f := to_timeline(after, to_source(before, k.frame)); if f >= 0 and not out.has(f): out[f] = k.merged({"frame": f}, true)
	return out.values()

## The segment under timeline frame `frame` split there.
static func split(edit: Array, frame: float) -> Array:
	var cut := JS.round_i(frame)
	if cut <= 0 or cut >= duration(edit): return edit
	var l := layout(edit)
	for i in l.size():
		var s: Dictionary = l[i]
		if cut <= s.timelineStart or cut > s.timelineEnd: continue
		var at := maxi(int(s.sourceStart) + 1, mini(int(s.sourceEnd), JS.round_i(to_source(edit, cut))))
		if at > s.sourceEnd: return edit
		return edit.slice(0, i) + [{"id": "%s-a" % s.id, "sourceStart": s.sourceStart, "sourceEnd": at - 1, "speed": s.speed}, {"id": "%s-b" % s.id, "sourceStart": at, "sourceEnd": s.sourceEnd, "speed": s.speed}] + edit.slice(i + 1)
	return edit

## Edits that can be refused answer {edit} or {error}.
static func set_speed(edit: Array, id: String, speed: float) -> Dictionary:
	var v := _speed(speed) if is_finite(speed) else NAN
	if is_nan(v) or v < SPEED_MIN or v > SPEED_MAX: return {"error": "speed must be between 0.1 and 4 in 0.1 steps"}
	return {"edit": edit.map(func(s: Dictionary) -> Dictionary: return s.merged({"speed": v}, true) if s.id == id else s)}

## One segment dropped; the last one stays.
static func remove(edit: Array, id: String) -> Array: return edit if edit.size() < 2 else edit.filter(func(s: Dictionary) -> bool: return s.id != id)

## The speed that plays a segment across `frames` timeline frames.
static func speed_for(s: Dictionary, frames: float) -> float: return _speed(clampf(_source_frames(s) / float(maxi(1, JS.round_i(frames if is_finite(frames) and frames != 0.0 else 1.0))), SPEED_MIN, SPEED_MAX))

## Timeline frames start..end (inclusive) kept.
static func trim(edit: Array, start: int, end: int) -> Dictionary:
	var n := duration(edit); var out := []
	if start < 0 or end >= n or start > end: return {"error": "trim range %d..%d is outside 0..%d" % [start, end, n - 1]}
	for s: Dictionary in layout(edit):
		var from := maxi(start, s.timelineStart); var to := mini(end, s.timelineEnd)
		if from > to: continue
		var a := maxi(int(s.sourceStart), ceili(to_source(edit, from) - 1e-9)); var b := mini(int(s.sourceEnd), floori(to_source(edit, to) + 1e-9))
		if a <= b: out.append({"id": "%s-t%d" % [s.id, a], "sourceStart": a, "sourceEnd": b, "speed": s.speed})
	return {"edit": out}

static func is_identity(edit: Variant, frames: int) -> bool: return not edit or (edit.size() == 1 and edit[0].sourceStart == 0 and edit[0].sourceEnd == frames - 1 and edit[0].speed == 1)

## A saved edit checked against a take of `frames` source frames (-1: any); empty when it is not one.
static func normalize(v: Variant, frames := -1) -> Array:
	var ok: bool = v is Array and v.size() > 0 and v.all(func(s: Variant) -> bool: return s is Dictionary and s.get("id") is String and JS.is_int(s.get("sourceStart")) and JS.is_int(s.get("sourceEnd")) and s.sourceStart >= 0 and s.sourceStart <= s.sourceEnd and (frames < 0 or s.sourceEnd < frames) and JS.is_num(s.get("speed")) and s.speed >= SPEED_MIN and s.speed <= SPEED_MAX)
	return v.map(func(s: Dictionary) -> Dictionary: return {"id": s.id, "sourceStart": int(s.sourceStart), "sourceEnd": int(s.sourceEnd), "speed": float(s.speed)}) if ok else []

static func _nlerp(a: PackedFloat32Array, ia: int, ib: int, t: float, out: PackedFloat32Array) -> void:
	var q := [0.0, 0.0, 0.0, 0.0]; var dot := 0.0; var n := 0.0
	for k in 4: dot += a[ia + k] * a[ib + k]
	for k in 4: q[k] = a[ia + k] * (1.0 - t) + a[ib + k] * (-1.0 if dot < 0 else 1.0) * t; n += q[k] * q[k]
	n = sqrt(n) if n > 0 else 1.0
	for k in 4: out.append(q[k] / n)
static func _lerp(a: PackedFloat32Array, ia: int, ib: int, t: float, width: int, out: PackedFloat32Array) -> void: for k in width: out.append(a[ia + k] + (a[ib + k] - a[ia + k]) * t)

## The take as its `edit` plays it: the same take when there is none.
static func render(take: Dictionary) -> Dictionary:
	var F := int(take.frameCount); var edit := normalize(take.get("edit"), F) if not take.get("editRendered") else []
	if edit.is_empty() or is_identity(edit, F): return take
	var D := duration(edit); var B: int = take.bones.size(); var at := []; var rot := PackedFloat32Array(); var hips := PackedFloat32Array(); var objects := {}
	for f in D: var s := to_source(edit, f); var i := mini(F - 1, floori(s)); at.append([i, mini(F - 1, i + 1), s - i, mini(F - 1, JS.round_i(s))])
	for x: Array in at:
		for b in B: _nlerp(take.rot, (x[0] * B + b) * 4, (x[1] * B + b) * 4, x[2], rot)
		_lerp(take.hips, x[0] * 3, x[1] * 3, x[2], 3, hips)
	for id: String in take.get("objects", {}):
		var t: Dictionary = take.objects[id]; var next := {}; var pos := PackedFloat32Array(); var quat := PackedFloat32Array(); var lvl := PackedFloat32Array()
		for x: Array in at:
			if t.has("pos"): _lerp(t.pos, x[0] * 3, x[1] * 3, x[2], 3, pos)
			if t.has("quat"): _nlerp(t.quat, x[0] * 4, x[1] * 4, x[2], quat)
			if t.has("lvl"): _lerp(t.lvl, x[0], x[1], x[2], 1, lvl)
		for row: Array in [["pos", pos], ["quat", quat], ["lvl", lvl]]: if t.has(row[0]): next[row[0]] = row[1]
		for k: String in ["vis", "hold", "world"]: if t.has(k): next[k] = PackedByteArray(at.map(func(x: Array) -> int: return t[k][x[3]]))
		objects[id] = next
	return take.merged({"frameCount": D, "frames": D, "rot": rot, "hips": hips, "objects": objects, "edit": edit, "editRendered": true}, true)
