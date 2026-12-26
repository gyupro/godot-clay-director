extends RefCounted
## A camera that holds still for a whole take: fit_held frames every pose of the shot and turns off the asked view only as far as the sight lines need;
## held_issues says what any still camera misses. Angles are degrees of azimuth: 0 looks from +z, 90 from +x.
## Ported from CozyClay 3.3.10 src/motion3/shot-framing.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Sight := preload("res://addons/godot_clay/motion3/sightline.gd")
const NEAR_DEG := 45.0
const LENS_FACTORS := [1.0, 1.5, 2.0, 3.0]
const MIN_FOV := 7.5              # deg, half the height
const CLEAR := 0.25
const STEP := 3
const MARGIN := 1.1
const PAD := 0.12

## The joints per frame where the character stands now: a compile is in the world of placement {position, yaw} at scale `of`; character {x, y, z, rot (deg),
## scale}. Null when nothing moved.
static func placed_joints(m: Motion, placement: Variant, character: Dictionary, of := 1.0) -> Variant:
	var at: Array = JS.list(JS.field(placement, "position")); var from := Vector3(at[0], at[1], at[2]) if at.size() == 3 else Vector3.ZERO; var was := float(JS.field(placement, "yaw")) if JS.field(placement, "yaw") != null else 0.0
	var to := Vector3(character.get("x", 0.0), character.get("y", 0.0), character.get("z", 0.0)); var yaw: float = character.get("rot", 0.0); var k: float = (character.scale if JS.is_num(character.get("scale")) else 1.0) / of
	if absf(was - yaw) < 1e-6 and (from - to).abs()[(from - to).abs().max_axis_index()] < 1e-6 and absf(k - 1.0) < 1e-9: return null
	var turn := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw - was)).scaled(Vector3.ONE * k), to) * Transform3D(Basis.IDENTITY, -from)
	return m.frames.map(func(fr: Dictionary) -> PackedVector3Array: return turn * (fr.s.P as PackedVector3Array))

static func _points(m: Motion, f: int, joints: Variant) -> PackedVector3Array: return PackedVector3Array() if m.own_frame(f) == null else joints[f - m.f0] if joints != null else m.own_frame(f).s.P

## The camera at azimuth deg on these points: their middle in view, far enough to hold them all at MARGIN and fill `fraction` of the height.
static func _fit_at(points: PackedVector3Array, deg: float, tan_v: float, o: Dictionary) -> Dictionary:
	var bx := sin(deg_to_rad(deg)); var bz := cos(deg_to_rad(deg)); var lo := [INF, INF, INF]; var hi := [-INF, -INF, -INF]; var rel := []
	for p in points: var q := [p.x * bz - p.z * bx, p.y, p.x * bx + p.z * bz]; rel.append(q); for i in 3: lo[i] = minf(lo[i], q[i]); hi[i] = maxf(hi[i], q[i])
	var c := range(3).map(func(i: int) -> float: return (lo[i] + hi[i]) / 2.0); var height: float = hi[1] - lo[1]; var distance: float = height / (2.0 * o.fraction * tan_v)
	for q: Array in rel: distance = maxf(distance, q[2] - c[2] + MARGIN * maxf((absf(q[0] - c[0]) + PAD) / (o.aspect * tan_v), (absf(q[1] - c[1]) + PAD) / tan_v))
	var look := Vector3(bz * c[0] + bx * c[2], c[1], -bx * c[0] + bz * c[2]); return {"eye": Vector3(look.x + bx * distance, lo[1] + height * o.levelShare, look.z + bz * distance), "lookAt": look}

## What a camera {eye, lookAt} that holds still misses: {hidden: [frames], outOfFrame: [frames]}, where a body hides most of the character or a joint leaves the
## picture. o: {tanV (of half the height), aspect, solids?}.
static func held_issues(m: Motion, cam: Dictionary, frames: Array, o: Dictionary, joints: Variant = null) -> Dictionary:
	var f: Vector3 = cam.lookAt - cam.eye; var len := f.length(); var ahead := f / (len if len > 0.0 else 1.0); var flat := Vector2(ahead.x, ahead.z).length(); if flat == 0.0: flat = 1.0
	var right := Vector3(-ahead.z / flat, 0, ahead.x / flat); var up := right.cross(ahead)
	var outside := func(p: Vector3) -> bool: var rel: Vector3 = p - cam.eye; var depth := rel.dot(ahead); return not (depth > 0.0 and absf(rel.dot(right)) <= depth * o.tanV * o.aspect and absf(rel.dot(up)) <= depth * o.tanV)
	return {"hidden": frames.filter(func(fr: int) -> bool: return Sight.blockers_at(m, cam.eye, fr, [], o.get("solids", {}), joints).share >= Sight.HIDDEN_SHARE),
		"outOfFrame": frames.filter(func(fr: int) -> bool: return Array(_points(m, fr, joints)).any(outside))}

static func _wrap(d: float) -> float: return fmod(fmod(d + 180.0, 360.0) + 360.0, 360.0) - 180.0

## The held camera for those frames. A wide lens stands close, where a doorway's wall cuts every sight line, so a view near the asked one (or its mirror) is
## tried from farther back on a longer lens first; failing that, every STEP degrees on the asked lens. A frame counts as blocked when CLEAR or more of the
## character is hidden; the first clear camera wins, else the one blocked least.
## o: {asked (deg), mirror? (deg), tanV, aspect, fraction (of the picture's height the poses fill), levelShare, fixedLens?, solids?}.
## Answers {eye, lookAt, chosen (deg, -180..180), lensFactor (focal length multiple), hidden, outOfFrame}, or null with no poses.
static func fit_held(m: Motion, frames: Array, o: Dictionary, joints: Variant = null) -> Variant:
	var points := PackedVector3Array(); for f: int in frames: points.append_array(_points(m, f, joints))
	if points.is_empty(): return null
	var asked: float = o.asked; var mirror: float = o.mirror if o.get("mirror") != null else asked; var off := func(d: float) -> float: return minf(absf(_wrap(d - asked)), absf(_wrap(d - mirror)))
	var around := range(360 / STEP).map(func(k: int) -> Array: var d := _wrap(asked + k * STEP); return [off.call(d), absf(_wrap(d - asked)), k, d])
	around.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else a[1] < b[1] if a[1] != b[1] else a[2] < b[2])
	var tries := []; for lens: float in ([1.0] if o.get("fixedLens") else LENS_FACTORS.filter(func(k: float) -> bool: return o.tanV / k >= tan(deg_to_rad(MIN_FOV)))): for a: Array in around: if a[0] <= NEAR_DEG: tries.append([a[3], lens])
	for a: Array in around: if a[0] > NEAR_DEG: tries.append([a[3], 1.0])
	var best := {}
	for t: Array in tries:
		var cam := _fit_at(points, t[0], o.tanV / t[1], o); var hides := 0.0
		for f: int in frames:
			var share: float = Sight.blockers_at(m, cam.eye, f, [], o.get("solids", {}), joints).share; hides += share if share >= CLEAR else 0.0
			if not best.is_empty() and hides >= best.hides: break          # it only grows: this one cannot win any more
		if best.is_empty() or hides < best.hides: best = cam; best.chosen = t[0]; best.lensFactor = t[1]; best.hides = hides
		if hides == 0.0: break
	var lens_o := o.duplicate(); lens_o.tanV = o.tanV / best.lensFactor; best.erase("hides"); best.merge(held_issues(m, best, frames, lens_o, joints)); return best
