extends RefCounted
## Cameras of one's own around a take, never the shot's: view_cameras places one per view name for a set of frames, framed on what matters there (the focus
## refs, else the whole character, and every trail), so that a small action fills the picture and the change from still to still is the motion's. It holds
## still, or rides with a focus that travels farther than its own size (camera_at). front: before the character, 10 degrees up; side: from the side the focus
## is on, 10 up; three-quarter: between the two, 25 up; top: straight down, the character's forward up the picture.
## Ported from CozyClay 3.3.10 src/motion3/views.js (AGPL-3.0-or-later). As there, a focus "object:<id>.rim" frames nothing by itself. Ours: wrong(), pose().

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Refs := preload("res://addons/godot_clay/motion3/refs.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Bones := preload("res://addons/godot_clay/motion3/bones.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
## The widest lens and the longest (degrees of the height). A deep subject moves the camera back until its far side is at most DEPTH_RATIO times as far as its
## near side, and the lens narrows to fill the picture again: perspective stays mild.
const FOV := 35.0
const MIN_FOV := 12.0
const DEPTH_RATIO := 1.8
const MARGIN := 1.12
const PAD := 0.06
const MIN_HALF := 0.15
const MIN_DEPTH := 0.35
const UP := [0.0, 1.0, 0.0]
## Each view's nominal direction: degrees of azimuth from the character's forward, and up.
const LOOK := {"front": [0.0, 10.0], "side": [90.0, 10.0], "three-quarter": [45.0, 25.0], "top": [0.0, 90.0]}
## A picture hides distance along its own line of sight, so a sheet holds two views at least so many degrees apart.
const APART := 60

static var _bare := RegEx.create_from_string("(?s)^object:(.+?)(\\.(?:center|top|base))?$")

static func _mean(points: Array) -> Array:
	var sum := [0.0, 0.0, 0.0]
	for p: Array in points: sum = V.add(sum, p)
	return V.scale(sum, 1.0 / maxi(1, points.size()))
static func _joints(m: Motion, f: int) -> Array: var fr: Variant = m.own_frame(f); return [] if fr == null else Array(fr.s.P).map(func(p: Vector3) -> Array: return V.of(p))

## The id of a ref that names a whole object ("object:<id>"), "" for any other.
static func _whole(ref: Variant) -> String: var r := _bare.search(str(ref)); return r.get_string(1) if r != null and r.get_string(2) == "" else ""

## World points of a ref at frame f: a whole object is its boxes' corners, any other ref its point.
static func _ref_points(m: Motion, f: int, ref: Variant) -> Array:
	var id := _whole(ref); var out := []
	if id == "": var p: Variant = Refs.ref_point(m, f, ref); return [] if p == null else [V.of(p)]
	for b: Dictionary in JS.list(Obj.object_boxes_at(m, id, f)): for x: int in [-1, 1]: for y: int in [0, 2]: for z: int in [-1, 1]: out.append(V.of(b.pos + b.R * Vector3(x * b.half[0], y * b.half[1], z * b.half[2])))
	return out
static func _focus_at(m: Motion, f: int, focus: Array) -> Array:
	var out := []
	for ref: Variant in focus: out.append_array(_ref_points(m, f, ref))
	return out

## [the character's left, its forward], level, over the frames: the hip line, summed.
static func _facing(m: Motion, frames: Array) -> Array:
	var l: int = m.sk.index[Bones.resolve_bone(m.sk, "LeftUpLeg").bone]; var r: int = m.sk.index[Bones.resolve_bone(m.sk, "RightUpLeg").bone]; var v := [0.0, 0.0, 0.0]
	for f: int in frames: var P := _joints(m, f); if P.size(): var d := V.sub(P[l], P[r]); v = V.add(v, [d[0], 0.0, d[2]])
	var left := V.unit(v) if V.ln(v) > 1e-6 else [1.0, 0.0, 0.0]; return [left, V.cross(left, UP)]

## The path of a ref over the frames lo..hi: [{f, p}] where it is known.
static func trail_points(m: Motion, ref: Variant, lo: int, hi: int) -> Array:
	var out := []
	for f in range(lo, hi + 1): var p: Variant = Refs.ref_point(m, f, ref); if p != null: out.append({"f": f, "p": V.of(p)})
	return out

## The camera at `back` (from the target to the eye) whose picture holds every point, with PAD around it, at MARGIN.
static func _fit(name: String, points: Array, back: Array, hint: Array, aspect: float) -> Dictionary:
	var right := V.unit(V.cross(hint, back)); var up := V.cross(back, right); var c0 := _mean(points); var xs := []; var ys := []; var zs := []
	for p: Array in points: var q := V.sub(p, c0); xs.append(V.dot(q, right)); ys.append(V.dot(q, up)); zs.append(V.dot(q, back))
	var cx: float = (xs.min() + xs.max()) / 2.0; var cy: float = (ys.min() + ys.max()) / 2.0; var target := V.add(c0, V.add(V.scale(right, cx), V.scale(up, cy)))
	# half of the picture's height each point asks for, at its own distance (its x through the aspect)
	var half := range(points.size()).map(func(i: int) -> float: return MARGIN * maxf(maxf(absf(xs[i] - cx) + PAD, MIN_HALF) / aspect, maxf(absf(ys[i] - cy) + PAD, MIN_HALF)))
	var near: float = zs.max(); var far: float = zs.min(); var d := maxf(near + MIN_DEPTH, near + (near - far) / (DEPTH_RATIO - 1.0)); var tan_v := 0.0; var widest := tan(V.rad(FOV / 2.0))
	for i in half.size(): tan_v = maxf(tan_v, half[i] / (d - zs[i]))
	if tan_v > widest: # too close for the widest lens: back until every point fits
		tan_v = widest
		for i in half.size(): d = maxf(d, zs[i] + half[i] / tan_v)
	else: tan_v = maxf(tan_v, tan(V.rad(MIN_FOV / 2.0)))
	var fov := JS.round_to(2.0 * atan(tan_v) * 180.0 / PI, 2); tan_v = tan(V.rad(fov / 2.0))
	return {"name": name, "eye": V.add(target, V.scale(back, d)), "target": target, "quaternion": V.quat_of(PackedFloat64Array([right[0], up[0], back[0], right[1], up[1], back[1], right[2], up[2], back[2]])), "fovDeg": fov, "aspect": aspect,
		"right": right, "up": up, "back": back, "tanV": tan_v, "tanH": tan_v * aspect}

## What is wrong with a list of view names, "" for nothing: view_cameras and depth_views take only names of LOOK.
static func wrong(views: Variant) -> String:
	if not views is Array or views.is_empty(): return "views is a list of %s" % ", ".join(PackedStringArray(LOOK.keys()))
	for name: Variant in views: if not name is String or not LOOK.has(name): return "unknown view %s (views: %s)%s" % [JS.json(name), ", ".join(PackedStringArray(LOOK.keys())), Vocab.did_you_mean(str(name), LOOK.keys())]
	return ""

## One camera per view name over `frames`: [{name, eye, target, quaternion [x, y, z, w], fovDeg (of the height), aspect, right, up, back, tanV, tanH, ride?}], framed on the
## focus refs at those frames (none, or none known there: every joint) and on every point of the trails [{points: trail_points()}]. [] when no frame is in the take.
static func view_cameras(m: Motion, views: Array, frames: Array, focus := [], trails := [], aspect := 1.0) -> Array:
	var ride: Variant = _ride(m, frames, focus); var points := []; var hips := []; var hip: int = m.sk.index.Hips
	for f: int in frames: for p: Array in _focus_at(m, f, focus): points.append(V.sub(p, ride[f]) if ride != null else p)
	for f: int in frames: var P := _joints(m, f); if P.size(): hips.append(P[hip])
	if points.is_empty(): for f: int in frames: points.append_array(_joints(m, f))
	for t: Dictionary in trails: points.append_array(t.points.map(func(q: Dictionary) -> Array: return q.p))
	if points.is_empty(): return []
	var way := _facing(m, frames); var left: Array = way[0]; var forward: Array = way[1]; var side: Array = left if focus.size() and V.dot(V.sub(_mean(points), _mean(hips)), left) > 0.02 else V.scale(left, -1.0)
	return views.map(func(name: String) -> Dictionary:
		var cam: Dictionary
		if name == "top": cam = _fit(name, points, UP, forward, aspect)
		else: var e := V.rad(LOOK[name][1]); cam = _fit(name, points, V.add(V.scale(forward if name == "front" else side if name == "side" else V.unit(V.add(forward, side)), cos(e)), V.scale(UP, sin(e))), UP, aspect)
		if ride != null: cam.ride = ride
		return cam)

## The focus's travel over the frames, {frame: its middle there less its mean middle}, when it moves farther than its own size (a wheel in a car that drives:
## one camera for the whole drive would show the road and the hands too small to read), else null.
static func _ride(m: Motion, frames: Array, focus: Array) -> Variant:
	var at := []; var size := MIN_HALF; var out := {}; var most := 0.0
	if focus.is_empty(): return null
	for f: int in frames: var points := _focus_at(m, f, focus); if points.size(): at.append([f, points, _mean(points)])
	if at.size() < 2: return null
	var mid := _mean(at.map(func(a: Array) -> Array: return a[2]))
	for a: Array in at: most = maxf(most, V.dist(a[2], mid)); out[a[0]] = V.sub(a[2], mid); for p: Array in a[1]: size = maxf(size, V.dist(p, a[2]))
	return null if most <= size else out

## A camera of view_cameras at a frame: one that rides is moved by the focus's travel there, any other is itself.
static func camera_at(cam: Dictionary, f: int) -> Dictionary:
	var d: Variant = cam.ride.get(f) if cam.has("ride") else null
	return cam if d == null else cam.merged({"eye": V.add(cam.eye, d), "target": V.add(cam.target, d)}, true)

## Where a Camera3D stands for it (its fov is fovDeg, keep_aspect its height).
static func pose(cam: Dictionary) -> Transform3D: return Transform3D(Basis(V.to(cam.right), V.to(cam.up), V.to(cam.back)), V.to(cam.eye))

static func _dir(name: String) -> Array: var a := V.rad(LOOK[name][0]); var e := V.rad(LOOK[name][1]); return [cos(e) * sin(a), sin(e), cos(e) * cos(a)]
static func _apart(a: String, b: String) -> int: return JS.round_i(acos(minf(1.0, V.dot(_dir(a), _dir(b)))) * 180.0 / PI)
static func _spread(views: Array) -> bool:
	for i in views.size(): for k in range(i + 1, views.size()): if _apart(views[i], views[k]) >= APART: return true
	return false

## The views a sheet shows: {views, added}. Those asked for when two of them look across each other, else one more that does, with added = {view, reason}.
static func depth_views(views: Array) -> Dictionary:
	if _spread(views): return {"views": views, "added": null}
	var more: String = ["side", "front", "top"].filter(func(n: String) -> bool: return n not in views and _spread(views + [n]))[0]
	var line := "%s look along nearly one line (%d degrees apart)" % [" and ".join(PackedStringArray(views)), _apart(views[0], views[1])] if views.size() > 1 else "%s alone looks along one line" % views[0]
	return {"views": views + [more], "added": {"view": more, "reason": "%s, so a gap along it (toward or away from the camera) does not show; %s looks across it" % [line, more]}}

## The middles of the focus refs at frame f as sightline.gd wants them: [{p, own}], own the bodies of the object a ref names as a whole.
static func focus_points(m: Motion, f: int, focus: Array) -> Array:
	var out := []
	for ref: Variant in focus: var points := _ref_points(m, f, ref); if points.size(): out.append({"p": V.to(_mean(points)), "own": Obj.parts_of(m.scene, _whole(ref)) if _whole(ref) != "" else []})
	return out

## Where the world point p lies in a picture of width x height, [x, y] with y from its BOTTOM row; null behind the camera.
static func project_point(cam: Dictionary, p: Array, width: float, height: float) -> Variant:
	var rel := V.sub(p, cam.eye); var depth := -V.dot(rel, cam.back)
	if depth < 0.05: return null
	return [(V.dot(rel, cam.right) / (depth * cam.tanH) + 1.0) / 2.0 * width, (V.dot(rel, cam.up) / (depth * cam.tanV) + 1.0) / 2.0 * height]
