extends RefCounted
## Rules that hold bones to something: Blender's bone constraints. License: AGPL-3.0-or-later (godot_clay).
##
##   var p := Constraints.solve(armature, pose, [{"bone": "eye.L", "type": "damped_track", "target": Transform3D(Basis(), Vector3(0, 1.5, 2))}], frame)
##
## A list of rules, worked off per bone from the first to the last, parents and targets before what hangs on them. A pose comes in and a new one goes out.
## Every rule has {bone, type, target, influence, mute, owner_space, target_space}. A target is the name of a bone of the same armature (head_tail 0..1 says
## where along it), a Transform3D in the world, or a Callable(frame) -> Transform3D. Any number may be an FCurve: it is read at the frame.
## Spaces: "world", "pose" (the armature's), "local_with_parent" (away from the bone's rest), "local" (away from rest and parent, what a pose's channels
## say), "custom" (as `space`, a target, sees it). Metres and degrees; axes are the space's own, and up is +Y (`above`), where Blender has +Z.
## What each kind takes, and its usual value, stands in KINDS. Euler orders are written as they are applied: "xyz" turns about x first.

const Action := preload("res://addons/godot_clay/rig/action.gd")
const Euler := preload("res://addons/godot_clay/rig/euler.gd")
const Frames := preload("res://addons/godot_clay/rig/frames.gd")
const Own := preload("res://addons/godot_clay/rig/constraints.gd")
const Posed := preload("res://addons/godot_clay/rig/pose.gd")
const Ik := preload("res://addons/godot_clay/rig/ik.gd")
const SplineIk := preload("res://addons/godot_clay/rig/spline_ik.gd")
const ALL := {"bone": "", "type": "", "target": null, "head_tail": 0.0, "influence": 1.0, "mute": false, "owner_space": "world", "target_space": "world", "space": null}
const YES := [true, true, true]
const NO := [false, false, false]
const NONE := [null, null, null]
const KINDS := {
	"copy_location": {"use": YES, "invert": NO, "offset": false},
	"copy_rotation": {"use": YES, "invert": NO, "mix": "replace", "order": "xyz"},      # replace add before after
	"copy_scale": {"use": YES, "power": 1.0, "offset": false, "add": false, "uniform": false},
	"copy_transforms": {"mix": "replace"},       # replace before_full after_full before after before_split after_split
	"limit_distance": {"mode": "inside", "distance": 1.0},      # inside outside surface
	"limit_location": {"min": NONE, "max": NONE},
	"limit_rotation": {"min": NONE, "max": NONE, "order": "xyz"},       # an axis with both is held between them
	"limit_scale": {"min": NONE, "max": NONE},
	"damped_track": {"track": "y"},              # x y z -x -y -z
	"locked_track": {"track": "y", "lock": "z"},
	"track_to": {"track": "y", "up": "z", "above": Vector3.UP, "target_up": false},     # target_up: up is where the target's z points
	"stretch_to": {"rest_length": 0.0, "bulge": 1.0, "volume": "xz", "keep": "plane_x", "bulge_min": null, "bulge_max": null, "bulge_smooth": 0.0},   # rest_length 0: the bone's own; volume xz x z none; keep plane_x plane_z swing_y
	"child_of": {"inverse": Transform3D(), "use_location": YES, "use_rotation": YES, "use_scale": YES},      # inverse: see inverse_of()
	"floor": {"side": "y", "offset": 0.0, "use_rotation": false},
	"clamp_to": {"path": null, "axis": "auto", "cyclic": false},
	"follow_path": {"path": null, "factor": 0.0, "follow": false, "forward": "y", "up": "z", "above": Vector3.UP},
	"transformation": {"from": "location", "to": "location", "from_min": [0, 0, 0], "from_max": [0, 0, 0], "to_min": null, "to_max": null, "map": ["x", "y", "z"], "mix": "", "extrapolate": false},      # location rotation scale; mix add replace before after multiply
	"maintain_volume": {"mode": "strict", "axis": "y", "volume": 1.0},     # strict uniform single_axis
	"pivot": {"offset": Vector3.ZERO, "relative": false, "when": "always"},   # or only while the turn about an axis is above (x) or below (-x) nothing
	"armature": {"targets": []},                 # [[bone, weight], ...]
	"shrinkwrap": {"mesh": null, "at": Transform3D(), "mode": "nearest_surface", "wrap": "on_surface", "distance": 0.0, "axis": "z", "axis_space": "local", "limit": 0.0, "track_normal": "", "rounded": false},      # nearest_surface nearest_vertex project; on_surface inside outside outside_surface above_surface
	"action": {"action": {}, "channel": "location_x", "min": 0.0, "max": 1.0, "from": 0.0, "to": 1.0, "share": null, "mix": "before_split"},      # share: 0..1 instead of the target's channel
	"ik": Ik.USUAL, "spline_ik": SplineIk.USUAL}
const WORDS := {"mix": ["", "replace", "add", "before", "after", "before_full", "after_full", "before_split", "after_split", "multiply"], "volume": ["xz", "x", "z", "none"], "keep": ["plane_x", "plane_z", "swing_y"],
	"track": ["x", "y", "z", "-x", "-y", "-z"], "wrap": ["on_surface", "inside", "outside", "outside_surface", "above_surface"], "owner_space": ["world", "pose", "local_with_parent", "local", "custom"], "target_space": ["world", "pose", "local_with_parent", "local", "custom"]}
const FREE := ["limit_location", "limit_rotation", "limit_scale", "maintain_volume", "pivot", "clamp_to", "follow_path", "armature", "shrinkwrap", "action", "spline_ik"]        # may do without a target

const TURNERS := ["copy_rotation", "copy_transforms", "limit_rotation", "locked_track", "stretch_to", "child_of", "transformation", "pivot", "shrinkwrap", "action"]        # make a turn of a frame: only near Blender's where its axes are not square
static var slanted_seen := {}      # kind -> the bone where that happened first; said once each

static func made(c: Dictionary) -> Dictionary:
	var o := ALL.duplicate(true); o.merge(KINDS.get(c.get("type", ""), {}), true); o.merge(c, true); return o

## What cannot work, a line each.
static func check(armature: RefCounted, list: Array) -> Array:
	var out := []
	for c: Dictionary in list:
		var tag := "%s on \"%s\": " % [c.get("type", "?"), c.get("bone", "")]
		if not KINDS.has(c.get("type", "")): out.append(tag + "there is no such constraint"); continue
		var o := made(c)
		if not armature.has(o.bone): out.append(tag + "there is no such bone")
		if o.target is String and not armature.has(o.target): out.append(tag + "no bone \"%s\" to go by" % o.target)
		if o.target == null and not o.type in FREE: out.append(tag + "it needs a target")
		if o.target is String and armature.has(o.target) and armature.has(o.bone) and o.target in armature.under(o.bone) and o.target != o.bone: out.append(tag + "\"%s\" hangs on it: its place without constraints is taken" % o.target)
		for k: String in c: if not o.has(k) or not (ALL.has(k) or KINDS[o.type].has(k)): out.append(tag + "it takes no \"%s\"" % k)
		for k: String in WORDS: if o.has(k) and o[k] is String and not o[k] in WORDS[k] and o.type != "maintain_volume": out.append(tag + "no %s called \"%s\"" % [k, o[k]])
		if o.type in ["clamp_to", "follow_path", "spline_ik"] and (o.path == null or o.path.size() < 2): out.append(tag + "a path has two points or more")
		if o.type == "shrinkwrap" and (o.mesh == null or o.mesh.tris.is_empty()): out.append(tag + "it needs a mesh")
	return out

static func solve(armature: RefCounted, pose: RefCounted, list: Array, frame := 0.0) -> RefCounted:
	var s := State.new(armature, pose, frame); var on := {}; var after := []; var tips := {}
	for i: int in armature.size(): after.append([])
	for c: Dictionary in list:
		var o := made(c); var i: int = armature.at(o.bone)
		if i < 0 or not KINDS.has(o.type): continue
		for k: String in o: if o[k] is Object and o[k].has_method("value"): o[k] = o[k].value(frame)
		if o.mute or o.influence <= 0.0: continue
		var held := PackedInt32Array([i])
		if o.type in ["ik", "spline_ik"]:
			held = Ik.chain(s.pose, i, o); tips.get_or_add(held[-1], []).append(o); o._chain = held       # solved when the whole chain stands, before anything goes by it
		else: on.get_or_add(i, []).append(o)
		var by := [o.target, o.space]; if o.type == "armature": by.append_array(o.targets.map(func(t: Array) -> Variant: return t[0]))
		if o.has("pole"): by.append(o.pole)
		for t: Variant in by: if t is String and armature.has(t): for h in held: after[h].append(armature.at(t))
	s.on = on; s.after = after; s.tips = tips
	for i in s.pose.order: s.stand(i)
	return Posed.from_frames(armature, s.all)

# ---- frames one after the other -------------------------------------------------------------------------------------
## The chains that go on from the frame before: led by an "ik" without a pole, with a bone whose limits hold all three axes. Such a chain can reach its goal in
## more than one way or end in a dead end, and begun from the pose of every frame anew a joint may jump from one way to the other. [[rule, bones], ...]
static func going_on(armature: RefCounted, list: Array) -> Array:
	var out := []; var rest := Posed.new(armature)
	for n in list.size():
		var o := made(list[n]); if o.type != "ik" or o.pole != null or not armature.has(o.bone): continue
		var ids := Ik.chain(rest, armature.at(o.bone), o)
		if Array(ids).any(func(k: int) -> bool: var j: Dictionary = Ik.JOINT.duplicate(); j.merge(armature.bones[k].get("ik", {}), true); return range(3).all(func(c: int) -> bool: return j.lock[c] or (j.min[c] != null and j.max[c] != null))): out.append([n, ids])
	return out

## The pose of a frame as it is when all are played from `from` on: chains of going_on() begin where they ended the frame before. pose_of(frame) gives the pose
## without constraints; done keeps the frames that are known (begin with []). A frame asked for alone is the same as in a row, since the ones before it are made
## first; between two frames it goes on from the earlier one.
static func played(armature: RefCounted, pose_of: Callable, list: Array, frame: float, from: int, done: Array) -> RefCounted:
	var chains := going_on(armature, list)
	if chains.is_empty() or frame < from: return solve(armature, pose_of.call(frame), list, frame)
	var at := floori(frame) - from
	while done.size() <= at: done.append(_next(armature, pose_of, list, from + done.size(), chains, done.back() if done.size() else null))
	return done[at].copy() if frame == floorf(frame) else _next(armature, pose_of, list, frame, chains, done[at])

static func _next(armature: RefCounted, pose_of: Callable, list: Array, frame: float, chains: Array, last: RefCounted) -> RefCounted:
	var p: RefCounted = pose_of.call(frame)
	if last == null: return solve(armature, p, list, frame)
	p = p.copy()
	for c: Array in chains:
		var o := made(list[c[0]]); var lead: Callable = func(f: float) -> float: return o.influence.value(f) if o.influence is Object else float(o.influence)
		if o.mute or lead.call(frame) < 1.0 or lead.call(ceilf(frame) - 1.0) < 1.0: continue        # while it is let go the keys lead
		for k: int in c[1]: p.rot[k] = last.rot[k]
	return solve(armature, p, list, frame)

## The inverse that lets a bone stay where the pose has it when it becomes the child of a target.
static func inverse_of(armature: RefCounted, pose: RefCounted, c: Dictionary, frame := 0.0) -> Transform3D:
	var o := made(c); var s := State.new(armature, pose, frame)
	return part(s.world(o.target, o.head_tail), o).affine_inverse() * armature.object

class State:
	var armature: RefCounted
	var pose: RefCounted
	var frame: float
	var all: Array[Transform3D] = []         # in the armature's space, as far as they are done
	var plain: Array[Transform3D]            # without any constraint
	var done := PackedByteArray()            # 0 not yet, 1 being done, 2 done
	var on := {}
	var after := []
	var tips := {}                           # the bone nearest the root -> the chains that end there

	func _init(p_armature: RefCounted, p_pose: RefCounted, p_frame: float) -> void: armature = p_armature; pose = p_pose; frame = p_frame; plain = pose.frames(); all = plain.duplicate(); done.resize(all.size())

	func parent(i: int) -> Transform3D: return Transform3D() if pose.parent[i] < 0 else all[pose.parent[i]]

	func stand(i: int) -> void:
		if done[i]: return
		done[i] = 1
		if pose.parent[i] >= 0: stand(pose.parent[i])
		if done[i] == 2: return              # done together with a chain
		for k: int in after[i]: stand(k)
		if done[i] == 2: return
		alone(i); done[i] = 2
		for o: Dictionary in tips.get(i, []):       # i is where the chain begins: all of it, then its goal
			for k in range(o._chain.size() - 2, -1, -1):
				if done[o._chain[k]] < 2: alone(o._chain[k]); done[o._chain[k]] = 2
			if o.type == "ik": Ik.apply(self, o)
			else: SplineIk.apply(self, o)

	func alone(i: int) -> void:
		all[i] = parent(i) * pose.rest[i] * pose.own(i)
		for o: Dictionary in on.get(i, []):
			if o.type in TURNERS and not Own.slanted_seen.has(o.type) and (Frames.slants(all[i].basis) or (o.target is String and Frames.slants(world(o.target).basis))):
				Own.slanted_seen[o.type] = o.bone; push_warning("rig: %s on %s works on a frame whose axes are not square (sizes that differ per axis above a turned bone): only near Blender's, up to 0.3 m and 18 degrees off in the tests. Even sizes avoid it." % [o.type, o.bone])
			all[i] = armature.object.affine_inverse() * Frames.mixed(armature.object * all[i], held(o, i), o.influence)

	## Where a target stands in the world.
	func world(t: Variant, along := 0.0) -> Transform3D:
		if t is Callable: t = t.call(frame)
		if t is Transform3D: return t
		if t is Vector3: return Transform3D(Basis(), t)
		var i: int = armature.at(t) if t is String else -1
		if i < 0: return Transform3D()
		var m: Transform3D = armature.object * (all[i] if done[i] == 2 else plain[i]); m.origin = m * Vector3(0, along * armature.length(t), 0); return m

	## What a space's numbers are multiplied by to be the world's. i: the bone, -1 for what is none.
	func base(space: String, i: int, custom: Variant) -> Transform3D:
		match space:
			"pose": return armature.object
			"custom": return world(custom)
			"local_with_parent": return armature.object * armature.rest_at(i) if i >= 0 else Transform3D()
			"local": return armature.object * parent(i) * pose.rest[i] if i >= 0 else Transform3D()
		return Transform3D()

	func held(o: Dictionary, i: int) -> Transform3D:
		var home := base(o.owner_space, i, o.space); var m: Transform3D = home.affine_inverse() * armature.object * all[i]; var t := Transform3D(); var k: int = armature.at(o.target) if o.target is String else -1
		if o.target != null: t = (base(o.target_space, k, o.space).affine_inverse() if o.target_space != "world" else Transform3D()) * world(o.target, o.head_tail)
		if o.target != null and k < 0 and o.target_space.begins_with("local"): t = Transform3D(Basis(Posed.turn_of(t.basis)).transposed()) * t       # what is no bone sees itself along its own axes
		return home * Own.apply(self, o, m, t, i)

# ---- the kinds ------------------------------------------------------------------------------------------------------
## m: the bone, t: the target, both in their spaces.
static func apply(s: State, o: Dictionary, m: Transform3D, t: Transform3D, i: int) -> Transform3D:
	match o.type:
		"copy_location":
			for k in 3: if o.use[k]: m.origin[k] = t.origin[k] * (-1.0 if o.invert[k] else 1.0) + (m.origin[k] if o.offset else 0.0)
		"copy_rotation": return _copy_rotation(o, m, t)
		"copy_scale": return _copy_scale(o, m, t)
		"copy_transforms": return blend(o.mix, t, m) if o.mix != "replace" else t
		"limit_distance":
			var way := m.origin - t.origin; var l := way.length()
			if (o.mode == "inside" and l <= o.distance) or (o.mode == "outside" and l >= o.distance): return m
			m.origin = t.origin + (way / l if l > 1e-9 else Vector3.UP) * o.distance
		"limit_location":
			for k in 3:
				if o.min[k] != null: m.origin[k] = maxf(m.origin[k], o.min[k])
				if o.max[k] != null: m.origin[k] = minf(m.origin[k], o.max[k])
		"limit_rotation":
			var e := Euler.of(Posed.turn_of(m.basis), o.order)
			for k in 3: if o.min[k] != null and o.max[k] != null: e[k] = turned_into(e[k], o.min[k], o.max[k])
			return Frames.whole(m.origin, Euler.to(e, o.order), Posed.size_of(m.basis))
		"limit_scale":
			for k in 3:
				var l := m.basis[k].length(); var to := l
				if o.min[k] != null: to = maxf(to, o.min[k])
				if o.max[k] != null: to = minf(to, o.max[k])
				if l > 1e-12: m.basis[k] *= to / l
		"damped_track":
			var way := t.origin - m.origin; var a := Frames.side(m.basis, o.track)
			if way.length_squared() > 1e-16 and a.length_squared() > 1e-16: m.basis = Basis(Frames.between(a.normalized(), way.normalized(), m.basis.z if o.track.right(1) != "z" else m.basis.x)) * m.basis
		"locked_track": return _locked_track(o, m, t)
		"track_to":
			var way := t.origin - m.origin; var up: Vector3 = t.basis.z if o.target_up else o.above
			if way.length_squared() > 1e-16: m.basis = Frames.facing(way, up, o.track, o.up, m.basis) * Basis.from_scale(Posed.size_of(m.basis))
		"stretch_to": return _stretch_to(s, o, m, t, i)
		"child_of":
			var home: Transform3D = s.armature.object; m = home.affine_inverse() * m; var out := part(t, o) * part(o.inverse, o) * m       # the inverse leads out of the armature's space
			for k in 3: if not o.use_location[k]: out.origin[k] = m.origin[k]
			return out
		"floor":
			var k := "xyz".find(o.side.right(1)); var p := t.affine_inverse() * m.origin if o.use_rotation else m.origin; var level: float = o.offset + (0.0 if o.use_rotation else t.origin[k])
			if (p[k] > level) if o.side.begins_with("-") else (p[k] < level): p[k] = level; m.origin = t * p if o.use_rotation else p
		"clamp_to": m.origin = _clamped(o, m.origin)
		"follow_path": return Frames.path_frame(o.path, o.factor, o.forward, o.up, o.above, o.follow) * m
		"transformation": return _transformation(o, m, t)
		"maintain_volume":
			var z := Posed.size_of(m.basis).abs(); var k := "xyz".find(o.axis); var v: float = o.volume / {"strict": z.x * z.y * z.z, "uniform": z[k] * z[k] * z[k], "single_axis": z[k]}[o.mode]
			for q in 3: if q != k: m.basis[q] *= sqrt(v)
		"pivot":
			if o.when != "always":
				var e := Euler.of(Posed.turn_of(m.basis), "xyz")["xyz".find(o.when.right(1))]
				if (e >= 0.0) if o.when.begins_with("-") else (e <= 0.0): return m
			var at: Vector3 = o.offset + (t.origin if o.target != null else m.origin if o.relative else Vector3.ZERO); m.origin = at + Posed.turn_of(m.basis) * (m.origin - at)
		"armature": return _armature(s, o, m)
		"shrinkwrap": return _shrinkwrap(o, m)
		"action": return _action(s, o, m, t, i)
	return m

static func turned_into(a: float, lo: float, hi: float) -> float:
	if hi - lo >= 360.0: return a
	if hi < lo: return lo
	var x := lo + fposmod(a - lo, 360.0)
	if x <= hi: return a
	return hi if x - hi <= lo + 360.0 - x else lo

static func _copy_rotation(o: Dictionary, m: Transform3D, t: Transform3D) -> Transform3D:
	var own := Posed.turn_of(m.basis); var was := Euler.of(own, o.order); var e := Euler.of(Posed.turn_of(t.basis), o.order, was); var q: Quaternion
	for k in 3:
		if o.invert[k]: e[k] = -e[k]
		if not o.use[k]: e[k] = was[k] if o.mix == "replace" else 0.0
	match o.mix:
		"add": q = Euler.to(was + e, o.order)
		"before": q = Euler.to(e, o.order) * own
		"after": q = own * Euler.to(e, o.order)
		_: q = Euler.to(e, o.order)
	return Frames.whole(m.origin, q, Posed.size_of(m.basis))

static func _copy_scale(o: Dictionary, m: Transform3D, t: Transform3D) -> Transform3D:
	var z := Posed.size_of(t.basis).abs(); var all := 1.0
	for k in 3: if o.use[k]: all *= z[k]
	for k in 3:
		if not o.use[k] and not o.uniform: continue
		var to := pow(pow(all, 1.0 / 3.0) if o.uniform else z[k], o.power); var l := m.basis[k].length()
		if o.offset: to = to + l - 1.0 if o.add else to * l
		if l > 1e-12: m.basis[k] *= to / l
	return m

## b over a (a first when the word is "after"). Full: as they are; plain: turns and sizes apart, so that nothing is slanted; split: places apart too.
static func blend(mix: String, a: Transform3D, b: Transform3D) -> Transform3D:
	if mix.begins_with("after"): var c := a; a = b; b = c
	if mix.ends_with("full"): return a * b
	var place := a.origin + b.origin if mix.ends_with("split") else Frames.whole(a.origin, Posed.turn_of(a.basis), Posed.size_of(a.basis)) * b.origin
	return Frames.whole(place, Posed.turn_of(a.basis) * Posed.turn_of(b.basis), Posed.size_of(a.basis) * Posed.size_of(b.basis))

static func _locked_track(o: Dictionary, m: Transform3D, t: Transform3D) -> Transform3D:
	var own := m.basis.orthonormalized(); var i := "xyz".find(o.track.right(1)); var j := "xyz".find(o.lock.right(1)); var lock := own[j]; var way := t.origin - m.origin; way -= lock * way.dot(lock)
	if i == j or way.length_squared() < 1e-14: return m
	var b := Basis(); b[j] = lock; b[i] = way.normalized() * (-1.0 if o.track.begins_with("-") else 1.0); var k := 3 - i - j; b[k] = b[(k + 1) % 3].cross(b[(k + 2) % 3])
	return Transform3D(b * Basis.from_scale(Posed.size_of(m.basis)), m.origin)

static func _stretch_to(s: State, o: Dictionary, m: Transform3D, t: Transform3D, i: int) -> Transform3D:
	var way := t.origin - m.origin; var l := way.length(); var rest: float = o.rest_length if o.rest_length > 0.0 else s.armature.length(o.bone); var z := Posed.size_of(m.basis).abs(); var own := Basis(Posed.turn_of(m.basis))
	if l < 1e-9: return m
	var y := way / l; var b := Basis(); b.y = y
	match o.keep:
		"plane_x": b.z = own.x.cross(y).normalized(); b.x = y.cross(b.z)
		"plane_z": b.x = y.cross(own.z).normalized(); b.z = b.x.cross(y)
		_: b = Basis(Frames.between(own.y, y, own.z)) * own
	if absf(b.determinant()) < 0.5: b = Basis(Frames.between(own.y, y, own.z)) * own
	var v := pow(z.y * rest / l, o.bulge)       # what the sides take over of the volume
	if v > 1.0 and o.bulge_max != null: v = _soft(v, maxf(o.bulge_max, 1.0), o.bulge_smooth)
	if v < 1.0 and o.bulge_min != null: v = _soft(v, clampf(o.bulge_min, 0.0, 1.0), o.bulge_smooth)
	match o.volume:
		"xz": z.x *= sqrt(v); z.z *= sqrt(v)
		"x": z.x *= v
		"z": z.z *= v
	z.y = l / rest; return Transform3D(b * Basis.from_scale(z), m.origin)

## v held at `most`, or nearing it slowly.
static func _soft(v: float, most: float, smooth: float) -> float:
	var room := absf(most - 1.0); var way := signf(v - 1.0); var over := absf(v - 1.0)
	return 1.0 + way * lerpf(minf(over, room), room * atan(over / room) * 2.0 / PI if room > 1e-9 else 0.0, smooth)

## The channels of a parent that a child takes.
static func part(t: Transform3D, o: Dictionary) -> Transform3D:
	var p := t.origin
	for k in 3: if not o.use_location[k]: p[k] = 0.0
	if not (false in o.use_location or false in o.use_rotation or false in o.use_scale): return t
	var e := Euler.of(Posed.turn_of(t.basis), "xyz"); var z := Posed.size_of(t.basis)
	for k in 3:
		if not o.use_rotation[k]: e[k] = 0.0
		if not o.use_scale[k]: z[k] = 1.0
	return Frames.whole(p, Euler.to(e, "xyz"), z)

static func _transformation(o: Dictionary, m: Transform3D, t: Transform3D) -> Transform3D:
	var from: Vector3 = t.origin if o.from == "location" else Euler.of(Posed.turn_of(t.basis), "xyz") if o.from == "rotation" else Posed.size_of(t.basis).abs(); var got := Vector3.ZERO; var none := 1.0 if o.to == "scale" else 0.0; var mix: String = o.mix
	for k in 3:
		var q := "xyz".find(o.map[k]); var a: float = o.from_min[q]; var b: float = o.from_max[q]; var lo: float = none if o.to_min == null else o.to_min[k]; var hi: float = none if o.to_max == null else o.to_max[k]; var f := (from[q] - a) / (b - a) if b != a else 0.0
		if not o.extrapolate: f = 0.0 if from[q] < a else 1.0 if from[q] > b else f       # a range that runs backwards is a switch
		got[k] = lo + f * (hi - lo)
	match o.to:
		"location": m.origin = got if mix == "replace" else m.origin + got
		"rotation":
			var own := Posed.turn_of(m.basis); var q := Euler.to(got, "xyz")
			if mix == "before": q = q * own
			elif mix == "after": q = own * q
			elif mix != "replace": q = Euler.to(Euler.of(own, "xyz") + got, "xyz")
			return Frames.whole(m.origin, q, Posed.size_of(m.basis))
		"scale": for k in 3: m.basis[k] = m.basis[k] * got[k] if mix != "replace" else m.basis[k].normalized() * got[k]
	return m

static func _armature(s: State, o: Dictionary, m: Transform3D) -> Transform3D:
	var sum := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO); var all := 0.0; var home: Transform3D = s.armature.object
	for t: Array in o.targets: if s.armature.has(t[0]): all += absf(t[1])
	if all <= 0.0: return m
	for t: Array in o.targets:
		var k: int = s.armature.at(t[0])
		if k < 0: continue
		var d: Transform3D = (s.all[k] if s.done[k] == 2 else s.plain[k]) * s.armature.rest_at(k).affine_inverse(); var w: float = t[1] / all; sum.origin += d.origin * w
		for q in 3: sum.basis[q] += d.basis[q] * w
	return home * sum * home.affine_inverse() * m

static func _action(s: State, o: Dictionary, m: Transform3D, t: Transform3D, i: int) -> Transform3D:
	var f: float
	if o.share != null: f = clampf(o.share, 0.0, 1.0)
	else:
		var k := "xyz".find(o.channel.right(1)); var v: float = t.origin[k] if o.channel.begins_with("location") else Posed.size_of(t.basis)[k] if o.channel.begins_with("scale") else Euler.of(Posed.turn_of(t.basis), "xyz")[k]
		f = clampf((v - o.min) / (o.max - o.min), 0.0, 1.0) if o.max != o.min else 0.0
	var at := s.base("local", i, null); return at * blend(o.mix, Action.own(o.action, o.bone, lerpf(o.from, o.to, f)), at.affine_inverse() * m)

# ---- paths ----------------------------------------------------------------------------------------------------------
static func _clamped(o: Dictionary, p: Vector3) -> Vector3:
	var box := AABB(o.path[0], Vector3.ZERO); for q: Vector3 in o.path: box = box.expand(q)
	var k := "xyz".find(o.axis) if o.axis != "auto" else box.get_longest_axis_index(); var f := (p[k] - box.position[k]) / box.size[k] if box.size[k] > 0.0 else 0.0
	return Frames.along(o.path, fposmod(f, 1.0) if o.cyclic else clampf(f, 0.0, 1.0))[0]

# ---- onto a surface -------------------------------------------------------------------------------------------------
static func _shrinkwrap(o: Dictionary, m: Transform3D) -> Transform3D:
	var p := m.origin; var hit := []
	if o.mode == "project":
		var way := Frames.side(m.basis if o.axis_space == "local" else Basis(), o.axis).normalized(); hit = _struck(o, p, way)
		if hit.is_empty() or (o.limit > 0.0 and hit[2] > o.limit): return m
		m.origin = hit[0] - way * o.distance
	elif o.mode == "nearest_vertex":
		var least := INF; var best := p
		for v: Vector3 in o.mesh.verts: var q: Vector3 = o.at * v; var d := q.distance_squared_to(p); if d < least: least = d; best = q
		m.origin = best + (p - best).normalized() * o.distance; return m
	else:
		hit = _nearest(o, p); var way: Vector3 = p - hit[0]; var l := way.length(); var out := way.dot(hit[1]) >= 0.0; way = way / l if l > 1e-7 else hit[1]
		match o.wrap:
			"on_surface": m.origin = hit[0] + way * o.distance
			"inside": if out or l < o.distance: m.origin = hit[0] - way * o.distance * (1.0 if out else -1.0)
			"outside": if not out or l < o.distance: m.origin = hit[0] + way * o.distance * (1.0 if out else -1.0)
			"outside_surface": m.origin = hit[0] + way * o.distance * (1.0 if out else -1.0)
			"above_surface": m.origin = hit[0] + hit[1] * o.distance
	if o.track_normal: m.basis = Basis(Frames.between(Frames.side(m.basis, o.track_normal).normalized(), hit[1], m.basis.x if o.track_normal.right(1) != "x" else m.basis.y)) * m.basis
	return m

## [point, normal, distance] of the nearest place of the surface.
static func _nearest(o: Dictionary, p: Vector3) -> Array:
	var verts: PackedVector3Array = o.at * o.mesh.verts; var tris: PackedInt32Array = o.mesh.tris; var least := INF; var best := Vector3.ZERO; var t := 0
	for i in range(0, tris.size(), 3):
		var a := verts[tris[i]]; var b := verts[tris[i + 1]]; var c := verts[tris[i + 2]]; var mid := (a + b + c) / 3.0; var r := sqrt(maxf(mid.distance_squared_to(a), maxf(mid.distance_squared_to(b), mid.distance_squared_to(c))))
		if p.distance_to(mid) - r > least: continue
		var q := on_triangle(p, a, b, c); var d := q.distance_to(p)
		if d < least: least = d; best = q; t = i
	return [best, _rounded(o, verts, t, best), least]

static func _struck(o: Dictionary, p: Vector3, way: Vector3) -> Array:
	var verts: PackedVector3Array = o.at * o.mesh.verts; var tris: PackedInt32Array = o.mesh.tris; var least := INF; var t := -1
	for i in range(0, tris.size(), 3):
		var a := verts[tris[i]]; var e := verts[tris[i + 1]] - a; var f := verts[tris[i + 2]] - a; var h := way.cross(f); var d := e.dot(h)
		if absf(d) < 1e-14: continue
		var s := p - a; var u := s.dot(h) / d; var q := s.cross(e); var v := way.dot(q) / d; var l := f.dot(q) / d
		if u >= -1e-6 and v >= -1e-6 and u + v <= 1.000001 and l > 1e-7 and l < least: least = l; t = i
	return [] if t < 0 else [p + way * least, _rounded(o, verts, t, p + way * least), least]

## The triangle's normal, as Blender's bones have it, or `rounded` the normals of its three corners, mixed as near as each is.
static func _rounded(o: Dictionary, verts: PackedVector3Array, t: int, p: Vector3) -> Vector3:
	var tris: PackedInt32Array = o.mesh.tris; var n: PackedVector3Array = o.mesh.normals(true); var a := verts[tris[t]]; var b := verts[tris[t + 1]]; var c := verts[tris[t + 2]]; var up := (b - a).cross(c - a); var all := up.length_squared()
	if all < 1e-24: return Vector3.UP
	if not o.rounded: return -up.normalized()
	var u := (c - b).cross(p - b).dot(up) / all; var v := (a - c).cross(p - c).dot(up) / all; return (o.at.basis * (n[tris[t]] * u + n[tris[t + 1]] * v + n[tris[t + 2]] * (1.0 - u - v))).normalized()

static func on_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var e := b - a; var f := c - a; var g := p - a; var d1 := e.dot(g); var d2 := f.dot(g)
	if d1 <= 0.0 and d2 <= 0.0: return a
	g = p - b; var d3 := e.dot(g); var d4 := f.dot(g)
	if d3 >= 0.0 and d4 <= d3: return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0: return a + e * (d1 / (d1 - d3))
	g = p - c; var d5 := e.dot(g); var d6 := f.dot(g)
	if d6 >= 0.0 and d5 <= d6: return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0: return a + f * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and d4 - d3 >= 0.0 and d5 - d6 >= 0.0: return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	return a + (e * vb + f * vc) / (va + vb + vc)
