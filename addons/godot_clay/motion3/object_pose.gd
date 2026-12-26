extends RefCounted
## Where a scene object or a group is at a frame: the one place refs, goals, the take and QA read object poses from.
## Ported from CozyClay 3.3.10 src/motion3/object-pose.js and compiler/compile.js objectTracks (AGPL-3.0-or-later).
## An entry of spec.objects moves a body or a group: a hinge, a carry (prop, grab?, release?, keys?), a follow, keys and falls,
## or nothing (a switch). m is the motion; now is {s, diag, c} of frame f while it is being solved.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Free := preload("res://addons/godot_clay/motion3/free_motion.gd")
const Follow := preload("res://addons/godot_clay/motion3/follow.gd")
const Settle := preload("res://addons/godot_clay/motion3/settle.gd")
const Seat := preload("res://addons/godot_clay/motion3/seat.gd")
const Spring := preload("res://addons/godot_clay/motion3/compiler/spring.gd")
const Bones := preload("res://addons/godot_clay/motion3/bones.gd")
## Read only when a frame has to be solved again: it brings the whole compiler, 73 scripts.
static var _compile: GDScript
static func _compiler() -> GDScript:
	if _compile == null: _compile = load("res://addons/godot_clay/motion3/compiler/compile.gd")
	return _compile

static var _arm := RegEx.create_from_string("^(Left|Right)(Arm|ForeArm|Hand)")

## Body ids that make up id: itself (plus any body parented under it) or every body under a group; [] for an unknown id.
static func parts_of(scene: Dictionary, id: Variant) -> Array:
	var known: Dictionary = scene.get_or_add("parts", {}); var had: Variant = known.get(id)
	if had == null: had = scene.objects.keys().filter(func(k: String) -> bool: return k == id or id in scene.objects[k].get("ancestors", [])); known[id] = had
	return had

## The scene pose of a body or a group root, or null.
static func rest_pose(scene: Dictionary, id: String) -> Variant: return scene.objects[id] if scene.objects.has(id) else scene.groups.get(id)

## True while entry o holds its record in a hand at frame f.
static func in_hand_at(o: Variant, f: float) -> bool: return Carried.is_carried(o) and f >= o.get("grab", 0) and (not o.has("release") or f <= o.release)

## The spec.objects key that moves id: itself or its nearest group with an entry that moves it; "" when nothing does.
static func mover_of(spec: Dictionary, scene: Dictionary, id: String) -> String:
	var own: Dictionary = spec.get("objects", {})
	if own.is_empty(): return ""
	if Carried.moves_record(own.get(id)): return id
	var at: Variant = rest_pose(scene, id)
	if at != null: for k: String in at.get("ancestors", []): if Carried.moves_record(own.get(k)): return k
	return ""

## [grab, release] of a carried entry in the motion's frames (after a retime).
static func span_of(m: Motion, o: Dictionary) -> Array[int]:
	return [JS.round_i(m.mapped_frame(o.get("grab", 0))), m.frame_count - 1 if not o.has("release") else JS.round_i(m.mapped_frame(o.release))]

## Without at/along a grabbed body, and a group, keeps its grab-frame offset against the palm.
static func keeps_offset(scene: Dictionary, id: String, o: Dictionary) -> bool:
	return not o.has("at") and not o.has("along") and ((not scene.objects.has(id) and scene.groups.has(id)) or o.has("grab"))

## Every body's entry at frame f, moved by its own or its group's entry; carried and following ones stay at rest, marked `carried`.
static func objects_at(m: Motion, f: int) -> Dictionary:
	if not m.bake.has("tracks"): m.bake.tracks = {"all": {}, "kept": {}, "map": m.time_map}
	var tracks: Dictionary = m.bake.tracks
	if tracks.map != m.time_map: tracks.map = m.time_map; tracks.all = {}; tracks.kept = {}
	if tracks.all.has(f): return tracks.all[f]
	var out := {}; var own: Dictionary = m.spec.get("objects", {}); var objects: Dictionary = m.scene.objects
	# with nothing that moves, one record serves every frame (ground.gd spheres sees that it is the same)
	if own.is_empty():
		if not tracks.has("still"): tracks.still = objects.duplicate()
		tracks.all[f] = tracks.still; return tracks.still
	for id: String in objects:
		var o: Dictionary = objects[id]; var mover := mover_of(m.spec, m.scene, id)
		if mover == "": out[id] = o; continue
		var entry: Dictionary = own[mover]; var e := o.duplicate()
		if Carried.is_carried(entry) or Carried.is_follow(entry): e.carried = mover
		elif Free.is_free(entry): e.merge(Carried.compose(Free.free_swung_at(m, mover, f), Carried.relative(rest_pose(m.scene, mover), o)), true)
		else: e.merge(Carried.hinge_pose(entry, o, m.baked, f), true)
		out[id] = e
	tracks.all[f] = out
	return out

## The same without what a hand or the body carries: what QA collides the body with.
static func obstacles_at(m: Motion, f: int) -> Dictionary:
	var all := objects_at(m, f); var tracks: Dictionary = m.bake.tracks; var kept: Dictionary = tracks.kept
	if not kept.has(f):
		var still := is_same(all, tracks.get("still")); var out := {}
		if still and tracks.has("still_kept"): kept[f] = tracks.still_kept; return kept[f]
		for id: String in all: if not all[id].has("carried"): out[id] = all[id]
		if still: tracks.still_kept = out
		kept[f] = out
	return kept[f]

## Where a carried body (or a part of one) rests at f before its grab: its scene pose, or where a fall before the grab left it.
static func resting_at(m: Motion, id: String, f: float) -> Variant:
	var mover := mover_of(m.spec, m.scene, id); var o: Variant = m.spec.get("objects", {}).get(mover)
	if not Carried.is_carried(o): return null
	var root: Variant = Free.before_grab(m, mover, o, f, span_of(m, o)[0])
	return null if root == null else root if mover == id else Carried.compose(root, Carried.relative(rest_pose(m.scene, mover), rest_pose(m.scene, id)))

## The entry a carry rides after its release: the one that moves the highest body under its centre, or "".
static func rider_of(m: Motion, id: String) -> String:
	var known: Dictionary = m.cache.get_or_add("riders", {})
	if known.has(id): return known[id]
	var o: Variant = m.spec.get("objects", {}).get(id); var rest: Variant = rest_pose(m.scene, id); var parts := parts_of(m.scene, id); var best := ""; var best_top := -INF
	if Carried.is_carried(o) and o.has("release") and rest != null and parts.size():
		var release := span_of(m, o)[1]
		if release < m.frame_count - 1 and not Free.falls_after(m, o, release):
			var at := _carried_at(m, id, o, release); var low := INF; var c := Vector3.ZERO
			for p: String in parts:
				var b := Carried.compose(at, Carried.relative(rest, m.scene.objects[p])); b.half = m.scene.objects[p].half
				for q in Settle.corners(b): low = minf(low, q.y); c += q
			c /= parts.size() * 8.0
			for k: String in m.scene.objects:
				var mover := "" if k in parts else mover_of(m.spec, m.scene, k)
				if mover == "" or mover == id or Carried.is_carried(m.spec.objects[mover]) or Carried.is_follow(m.spec.objects[mover]): continue
				var box: Dictionary = object_pose_at(m, k, release).duplicate(); box.half = m.scene.objects[k].half; var top := Free.top_of(box)
				if Free.under(box, c) and top <= low + Free.TOUCH and (best == "" or top > best_top): best = mover; best_top = top
	known[id] = best
	return best

## The solved frame at f, solved once on demand outside the window or ahead of the frame being solved.
static func frame_at(m: Motion, f: int) -> Dictionary:
	var own: Variant = m.own_frame(f)
	if own != null: return own
	var solved: Dictionary = m.cache.get_or_add("solved", {})
	if not solved.has(f): solved[f] = _compiler().solve_frame(m, Ch.channels_at(m.baked, f), f)
	return solved[f]

## The record a carried entry moves at in-hand frame f, on that frame's pose s.
static func _carried_on(m: Motion, id: String, o: Dictionary, f: int, s: Sk.State) -> Dictionary:
	if not keeps_offset(m.scene, id, o): return Carried.carried_pose(m.sk, m.spec, s, o)
	var seat := Seat.seats_in_hand(m.spec, o, m.scene, id); var grab := span_of(m, o)[0]; var rest: Variant = null
	if m.hold and o.get("keys"):
		# keyed: the grab-frame offset solved without the keys; while that frame is solved the object is at rest
		if m.hold.attaching.has(id): return rest_pose(m.scene, id)
		var held := Carried.compose(_palm(m, o, s, seat), m.hold.attach_at(m, id, f))
		if not seat: return held
		rest = resting_at(m, id, grab)
		return Seat.between(rest if rest != null else rest_pose(m.scene, id), held, Seat.settle_at(grab, f))
	rest = resting_at(m, id, grab); var palm := _palm(m, o, s, seat)
	var taken := Carried.relative(palm if grab == f else _palm(m, o, frame_at(m, grab).s, seat), rest if rest != null else rest_pose(m.scene, id)); var plain := Carried.compose(palm, taken)
	return Seat.between(plain, Carried.compose(palm, Seat.seat_offset(m, id, o, taken)), Seat.settle_at(grab, f)) if seat else plain

static func _palm(m: Motion, o: Dictionary, s: Sk.State, seat: bool) -> Dictionary: return Carried.carried_pose(m.sk, m.spec, s, {"prop": o.prop}, seat)

static func _carried_at(m: Motion, id: String, o: Dictionary, f: int) -> Dictionary:
	var fr := frame_at(m, f); var poses: Dictionary = fr.get_or_add("poses", {})
	if not poses.has(id): poses[id] = _carried_on(m, id, o, f, fr.s)
	return poses[id]

## World pose of the record spec.objects[id] moves at frame f, or null for an id the scene does not know.
static func root_pose_at(m: Motion, id: String, f: int, now: Variant = null) -> Variant:
	var o: Variant = m.spec.get("objects", {}).get(id); var sprung: bool = o is Dictionary and (not not o.get("spring"))
	if sprung and Free.is_free(o): return Free.free_swung_at(m, id, f)
	var pose: Variant = base_pose_at(m, id, f, now)
	return Spring.swung(pose, _spring_at(m, id, o, f, pose if now != null else null)) if sprung and pose != null and Carried.is_carried(o) else pose

## The swing of spring carry id at f: each frame's state is kept while the frames it was read on are still those frames.
static func _spring_at(m: Motion, id: String, o: Dictionary, f: int, now_pose: Variant) -> Vector2:
	var all: Dictionary = m.cache.get_or_add("springs", {})
	if not all.has(id):
		var pts := PackedVector3Array()
		for p: String in parts_of(m.scene, id): pts.append_array(Settle.corners(m.scene.objects[p]))
		all[id] = {"states": [], "keys": [], "length": Spring.length_of(pts)}
	var c: Dictionary = all[id]; var opts := Spring.options(o.spring, m.fps, c.length); var release := span_of(m, o)[1]; var end := f - 1 if now_pose != null else f; var k := 0
	while k <= end and k < c.states.size() and is_same(c.keys[k], m.own_frame(k)): k += 1
	c.states.resize(k); c.keys.resize(k)
	while k <= end: c.states.append(_spring_step(m, id, o, opts, release, c.states[k - 1] if k else Spring.rest(), k, null)); c.keys.append(m.own_frame(k)); k += 1
	var last: Dictionary = c.states[end] if end >= 0 else Spring.rest()
	return Spring.swing_of(_spring_step(m, id, o, opts, release, last, f, now_pose) if now_pose != null else last)

## One step; let go and landed it rests and hangs from nothing.
static func _spring_step(m: Motion, id: String, o: Dictionary, opts: Dictionary, release: int, prev: Dictionary, f: int, pose: Variant) -> Dictionary:
	var fell: Variant = _fallen(m, id, o, f, release) if f > release else null
	var at: Dictionary = pose if pose != null else fell.pose if fell != null else base_pose_at(m, id, f); var s := Spring.step(prev, at.pos, opts)
	if fell != null and fell.landed: s.th = Vector2.ZERO; s.w = Vector2.ZERO
	return s

static func _fallen(m: Motion, id: String, o: Dictionary, f: int, release: int) -> Variant:
	return Free.release_fall(m, id, o, f, release, _carried_at(m, id, o, release), _carried_at(m, id, o, release - 1) if release > 0 else null)

## root_pose_at before a spring swings it.
static func base_pose_at(m: Motion, id: String, f: int, now: Variant = null) -> Variant:
	var o: Variant = m.spec.get("objects", {}).get(id); var rest: Variant = rest_pose(m.scene, id)
	if not Carried.moves_record(o): o = null
	if Carried.is_follow(o): return Follow.follow_pose(m, o, f, now)
	if Carried.is_carried(o) and (rest != null or not keeps_offset(m.scene, id, o)):
		var span := span_of(m, o); var grab := span[0]; var release := span[1]; var g := maxi(grab, mini(f, release))
		if f < grab and rest != null: return resting_at(m, id, f)
		if f > release:
			var after: Variant = _fallen(m, id, o, f, release)
			if after != null: return after.pose
			var by := rider_of(m, id)
			if by != "": return Carried.compose(root_pose_at(m, by, f), Carried.relative(root_pose_at(m, by, release), _carried_at(m, id, o, release)))
		return _carried_on(m, id, o, f, now.s) if now != null and g == f else _carried_at(m, id, o, g)
	if rest == null: return null
	if o != null and Free.is_free(o): return Free.free_pose_at(m, id, f)
	if o != null and m.scene.objects.has(id): return objects_at(m, f)[id]
	if o != null: var part: String = parts_of(m.scene, id)[0]; return Carried.compose(objects_at(m, f)[part], Carried.relative(m.scene.objects[part], rest))
	return {"pos": rest.pos, "R": rest.R}

## The boxes of id at frame f, [{id, pos, R, half}]; null outside the solved window or for an unknown id.
static func object_boxes_at(m: Motion, id: String, f: int) -> Variant:
	var parts := parts_of(m.scene, id)
	if m.own_frame(f) == null or parts.is_empty(): return null
	return parts.map(func(p: String) -> Dictionary: var at: Dictionary = object_pose_at(m, p, f); return {"id": p, "pos": at.pos, "R": at.R, "half": m.scene.objects[p].half})

## The hand ("l", "r" or "") id rides at frame f: that arm must be solved before the pose can be read.
static func hand_of(m: Motion, id: String, f: int) -> String:
	var entry: Variant = m.spec.get("objects", {}).get(mover_of(m.spec, m.scene, id)); var props: Dictionary = m.spec.get("props", {})
	if Carried.is_carried(entry): var span := span_of(m, entry); return props.get(entry.prop, {}).get("hand", "") if f >= span[0] and f <= span[1] else ""
	if not Carried.is_follow(entry): return ""
	var ref := str(entry.follow); var kind := ref.get_slice(":", 0); var name := ref.substr(kind.length() + 1)
	if kind == "prop": return props.get(name.get_slice(".", 0), {}).get("hand", "")
	var arm := _arm.search(Bones.resolve_bone(m.sk, name).bone) if kind == "joint" or kind == "bone" else null
	return "" if arm == null else "l" if arm.get_string(1) == "Left" else "r"

## World pose of a body (its base pivot) or a group at frame f, wherever it rides; null for an id the scene does not know.
static func object_pose_at(m: Motion, id: String, f: int, now: Variant = null) -> Variant:
	var rest: Variant = rest_pose(m.scene, id)
	if rest == null: return null
	var mover := mover_of(m.spec, m.scene, id)
	if mover == "": return {"pos": rest.pos, "R": rest.R}
	var entry: Dictionary = m.spec.objects[mover]
	if Carried.is_carried(entry) or Carried.is_follow(entry) or Free.is_free(entry):
		var root: Variant = root_pose_at(m, mover, f, now)
		return null if root == null else root if mover == id else Carried.compose(root, Carried.relative(rest_pose(m.scene, mover), rest))
	if m.scene.objects.has(id): return objects_at(m, f)[id]
	return root_pose_at(m, id, f) if mover == id else Carried.compose(root_pose_at(m, mover, f), Carried.relative(rest_pose(m.scene, mover), rest))
