extends RefCounted
## A framing asked for in words ("medium shot, eye level, front three-quarter, from the left") made into a camera key, and what any camera shows of somebody:
## how large, cut by the edge, behind things, on which side of the line between two people.
## Ported from CozyClay 3.3.10: src/studio-agent-commands.js (frame_shot), studio-frame-subject.js, studio-geometry-facts.js.   License: AGPL-3.0-or-later (godot_clay).
## state: {characters, objects, shotDocument: {shots}, frame, frameCount, selectedShotId?, camera: {position, lookAt, focalMm, yaw?}, filmback, box_of?, bodies?} and what
##  direction.gd reads of a cast. box_of: func(entity, state) -> {min, max, points? (joints), radii?} or null, the box something really fills on this frame; without
##  it a person is the joints of the take, or a standing box. bodies: func(state) -> {id: {box (motion3/sightline.gd), solid?}}, what can stand in the way.
## A refusal: {error (the original's words), code}
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Sight := preload("res://addons/godot_clay/motion3/sightline.gd")
const Ids := preload("res://addons/godot_clay/shots/ids.gd")
const Lens := preload("res://addons/godot_clay/shots/lens.gd")
const Cuts := preload("res://addons/godot_clay/shots/cuts.gd")
const Move := preload("res://addons/godot_clay/shots/move.gd")
const Direction := preload("res://addons/godot_clay/shots/direction.gd")
const FRACTIONS := {"extreme close-up": 3.4, "close-up": 2.2, "medium close-up": 1.375, "medium shot": 0.975, "medium-wide shot": 0.66, "wide shot": 0.41, "extreme wide shot": 0.2}
const LEVELS := {"ground": 0.3 / 1.8, "low": 0.7 / 1.8, "hip": 1.1 / 1.8, "eye": 1.65 / 1.8, "high": 2.1 / 1.8, "overhead": 2.8 / 1.8}
const ANGLES := {"front": 0.0, "front three-quarter": 40.0, "profile": 90.0, "rear three-quarter": 140.0, "back": 180.0}
const SEEN_AS := [["extreme close-up", 2.8], ["close-up", 1.6], ["medium close-up", 1.15], ["medium shot", 0.8], ["medium-wide shot", 0.52], ["wide shot", 0.3], ["extreme wide shot", 0.0]]
const EPS := 1e-8
const NEAR := 0.01
const FAR := 10000.0
const MOST := 24          # subjects
const NOT_READY := "The shot camera is not mounted yet (the editor is still loading); wait a moment and send the same frame_shot again."

static func fail(code: String, message: String) -> Dictionary: return {"error": message, "code": code}
static func size_of(share: float) -> String:
	for r: Array in SEEN_AS: if share >= r[1]: return r[0]
	return SEEN_AS[-1][0]
## Up to `most` frames spread evenly over [startFrame, endFrameExclusive), the first and the last among them; the whole film without a range.
static func sample_frames(range_of: Variant, count: int, most := 6) -> Array:
	var from: int = range_of.startFrame if range_of is Dictionary else 0; var long: int = (range_of.endFrameExclusive if range_of is Dictionary else count) - from
	return range(from, from + long) if long <= most else range(most).map(func(i: int) -> int: return from + JS.round_i(float(i * (long - 1)) / (most - 1)))

# ---------------------------------------------------------------- boxes
static func _xyz(p: Variant) -> Array: return p if p is Array else [float(p.x), float(p.y), float(p.z)]
static func _person(c: Dictionary, state: Dictionary) -> Variant:
	var j := Direction.body(c, state.frame, state); var pts := []; var lo := [INF, INF, INF]; var hi := [-INF, -INF, -INF]
	for i in range(0, j.size(), 3): pts.append([j[i], j[i + 1], j[i + 2]])
	if pts.is_empty(): var at := Direction.placed(c, state.frame); var k := Direction.body_scale(c); var y := float(Rec.opt(c, "y", 0.0)); return {"min": {"x": at.x - 0.28 * k, "y": y, "z": at.z - 0.18 * k}, "max": {"x": at.x + 0.28 * k, "y": y + Move.SUBJECT * k, "z": at.z + 0.18 * k}}
	for p: Array in pts: for i in 3: lo[i] = minf(lo[i], p[i]); hi[i] = maxf(hi[i], p[i])
	return {"min": {"x": lo[0], "y": lo[1], "z": lo[2]}, "max": {"x": hi[0], "y": hi[1], "z": hi[2]}, "points": pts}
## {corners: the eight corners of its box, body: joints or [], radii} of a person or a thing; {error, code} while there is none.
static func shape(e: Dictionary, state: Dictionary) -> Dictionary:
	if e.has("renderer") and not JS.truthy(e.get("attach")) and not JS.truthy(e.get("path")):
		var w: float = e.footprint.width * float(Rec.opt(e, "scaleX", 1.0)) / 2.0; var d: float = e.footprint.depth * float(Rec.opt(e, "scaleZ", 1.0)) / 2.0; var h: float = e.height * float(Rec.opt(e, "scaleY", 1.0)); var q := Things.turn_of(e); var out := []
		for x: float in [-w, w]: for y: float in [0.0, h]: for z: float in [-d, d]: var p := M4.quat_turn(q, [x, y, z]); out.append([p[0] + e.x, p[1] + float(Rec.opt(e, "y", 0.0)), p[2] + e.z])
		return {"corners": out, "body": [], "radii": null}
	var b: Variant = state.box_of.call(e, state) if state.get("box_of") is Callable else _person(e, state) if not e.has("renderer") else null
	if b == null: return fail("TARGET_NOT_READY", "Its evaluated bounds are not available yet (a body or model still loading); wait a moment and send the same command again.")
	var lo := _xyz(b.min); var hi := _xyz(b.max); var corners := []
	for x: float in [lo[0], hi[0]]: for y: float in [lo[1], hi[1]]: for z: float in [lo[2], hi[2]]: corners.append([x, y, z])
	var body := []
	if b.get("points") != null: for p: Variant in b.points: body.append(_xyz(p))
	return {"corners": corners, "body": body, "radii": b.get("radii")}
static func _around(points: Array) -> Dictionary:
	var out := {"x": {"min": INF, "max": -INF}, "y": {"min": INF, "max": -INF}, "z": {"min": INF, "max": -INF}}
	for p: Array in points: for i in 3: var a: Dictionary = out["xyz"[i]]; a.min = minf(a.min, p[i]); a.max = maxf(a.max, p[i])
	return out
## The box of somebody or something in the world, rounded to a tenth of a millimetre, with the joints; null where there is none.
static func world_box(e: Dictionary, state: Dictionary) -> Variant:
	var s := shape(e, state)
	if s.has("error"): return null
	var a := _around(s.corners); var r := func(side: String) -> Dictionary: return {"x": JS.parse_number(JS.fixed(a.x[side], 4)), "y": JS.parse_number(JS.fixed(a.y[side], 4)), "z": JS.parse_number(JS.fixed(a.z[side], 4))}
	return {"min": r.call("min"), "max": r.call("max"), "points": s.body, "radii": s.radii}
static func entity(state: Dictionary, id: Variant) -> Variant:
	for list: String in ["objects", "characters"]: for e: Dictionary in JS.list(state.get(list)): if e.id == id: return e
	return null

# ---------------------------------------------------------------- one picture
static func _unit(v: Array) -> Array: var l := sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]); return [v[0] / l, v[1] / l, v[2] / l] if l > 0.0 else v
static func _cross(a: Array, b: Array) -> Array: return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
static func _dot(a: Array, b: Array) -> float: return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
static func _less(a: Array, b: Array) -> Array: return [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
## A camera ready to project: eye, its own three axes and the lens. Straight up or down its yaw says where the top of the picture is.
static func _lens(camera: Dictionary, fov: float, aspect: float) -> Dictionary:
	var eye := _xyz(camera.position); var way := _less(_xyz(camera.lookAt), eye); var x: Array; var y: Array; var z: Array
	if sqrt(way[0] * way[0] + way[2] * way[2]) < 1e-10:
		var turn := float(Rec.opt(camera, "yaw", 0.0)); var up := signf(way[1]) * PI / 2.0; var c := cos(up); var s := sin(up); x = [cos(turn), 0.0, -sin(turn)]; y = [s * sin(turn), c, s * cos(turn)]; z = [c * sin(turn), -s, c * cos(turn)]
	else: z = _unit([-way[0], -way[1], -way[2]]); x = _unit(_cross([0.0, 1.0, 0.0], z)); y = _cross(z, x)
	return {"eye": eye, "way": way, "x": x, "y": y, "z": z, "t": tan(fov / 2.0), "aspect": aspect}
static func _on_screen(l: Dictionary, p: Array) -> Array:
	var d := _less(p, l.eye); var w := -_dot(d, l.z); return [_dot(d, l.x) / (w * l.t * l.aspect), _dot(d, l.y) / (w * l.t), ((FAR + NEAR) / (FAR - NEAR) * w - 2.0 * FAR * NEAR / (FAR - NEAR)) / w]
## Where points land in the picture of camera {position, lookAt, yaw?}: {screenBounds, checks: {coverage, screenFraction, derivedSize, behindCamera, clipped}}.
static func project(points: Array, camera: Dictionary, fov: float, aspect: float) -> Dictionary:
	var l := _lens(camera, fov, aspect); var on := points.map(func(p: Array) -> Array: return _on_screen(l, p)); var box := _around(on); var share: float = (box.y.max - box.y.min) / 2.0; var behind := points.any(func(p: Array) -> bool: return _dot(_less(p, l.eye), l.way) <= 0.0)
	return {"screenBounds": box, "checks": {"coverage": "same-frame-subject-bounds-projection", "screenFraction": share, "derivedSize": size_of(share), "behindCamera": behind, "clipped": behind or on.any(func(q: Array) -> bool: return absf(q[0]) > 1.0 or absf(q[1]) > 1.0 or q[2] < -1.0 or q[2] > 1.0)}}
## Joints with the outline of the flesh drawn round them, across the view.
static func outline(points: Array, radii: Variant, camera: Dictionary) -> Array:
	var ahead := _unit(_less(_xyz(camera.lookAt), _xyz(camera.position))); var right := _cross(ahead, [0.0, 1.0, 0.0]); right = [1.0, 0.0, 0.0] if _dot(right, right) < 1e-9 else _unit(right); var up := _unit(_cross(right, ahead)); var out := []
	for i in points.size():
		var p: Array = points[i]; var r: float = radii[i] if radii != null and i < radii.size() and JS.is_num(radii[i]) else 0.0
		if r > 0.0: for e: Array in [right, up]: for s: float in [r, -r]: out.append([p[0] + e[0] * s, p[1] + e[1] * s, p[2] + e[2] * s])
		else: out.append(p)
	return out

# ---------------------------------------------------------------- what stands in the way
static func _bodies(state: Dictionary) -> Dictionary:
	if state.get("bodies") is Callable: return state.bodies.call(state)
	var out := {}
	for o: Dictionary in JS.list(state.get("objects")):
		if JS.truthy(o.get("attach")) or JS.truthy(o.get("path")):
			var b: Variant = world_box(o, state)
			if b != null: out[o.id] = {"box": {"pos": Vector3((b.min.x + b.max.x) / 2.0, b.min.y, (b.min.z + b.max.z) / 2.0), "R": Basis.IDENTITY, "half": [(b.max.x - b.min.x) / 2.0, (b.max.y - b.min.y) / 2.0, (b.max.z - b.min.z) / 2.0]}}
			continue
		var s := Things.size_of(o)
		if s.width > 0.0 and s.height > 0.0 and s.depth > 0.0: var q := Things.turn_of(o); out[o.id] = {"box": {"pos": Vector3(o.x, Rec.opt(o, "y", 0.0), o.z), "R": Basis(Quaternion(q[0], q[1], q[2], q[3])), "half": [s.width / 2.0, s.height / 2.0, s.depth / 2.0]}}
	return out
## A body as a few points: its joints a twentieth of its height apart, or 27 points of its box.
static func body_points(box: Dictionary) -> Array:
	var gap: float = (box.max.y - box.min.y) / 20.0; var kept := []
	for p: Variant in JS.list(box.get("points")): var v := _xyz(p); if kept.all(func(q: Array) -> bool: return sqrt(pow(v[0] - q[0], 2.0) + pow(v[1] - q[1], 2.0) + pow(v[2] - q[2], 2.0)) >= gap): kept.append(v)
	if kept.size(): return kept
	for i: float in [1.0 / 6.0, 0.5, 5.0 / 6.0]: for j: float in [1.0 / 6.0, 0.5, 5.0 / 6.0]: for k: float in [1.0 / 6.0, 0.5, 5.0 / 6.0]: kept.append([box.min.x + (box.max.x - box.min.x) * i, box.min.y + (box.max.y - box.min.y) * j, box.min.z + (box.max.z - box.min.z) * k])
	return kept
## How much of somebody the things hide from an eye: {share, hidden (half of the points or more), by: [{id, share}]}; every hidden point counts for the thing nearest the eye.
static func hidden_from(who: Dictionary, from: Variant, state: Dictionary, box: Variant = null) -> Dictionary:
	var own: Variant = box if box != null else world_box(who, state)
	if own == null: return {"share": 0.0, "hidden": false, "by": []}
	var e := _xyz(from); var eye := Vector3(e[0], e[1], e[2]); var boxes := {}; var solids := {}; var skip := []; var all := _bodies(state)
	for o: Dictionary in JS.list(state.get("objects")):
		if o.id == who.id or JS.field(o.get("attach"), "characterId") == who.id or Things.is_hidden(o, state.objects, state.characters) or not all.has(o.id): continue
		boxes[o.id] = all[o.id].box
		if all[o.id].get("solid") != null: solids[o.id] = all[o.id].solid
		elif Sight.entry(eye, eye, boxes[o.id]) >= 0.0: skip.append(o.id)          # a room round the camera
	var points := body_points(own); var count := {}; var covered := 0
	for p: Array in points:
		var at := Vector3(p[0], p[1], p[2]); var by := Sight.hidden_by(boxes, eye, [at], skip, solids).keys()
		if by.is_empty(): continue
		covered += 1; var first: String = by[0]
		for id: String in by: if Sight.entry(eye, at, boxes[id]) < Sight.entry(eye, at, boxes[first]): first = id
		count[first] = count.get(first, 0) + 1
	return {"share": float(covered) / points.size(), "hidden": covered >= Sight.HIDDEN_SHARE * points.size(), "by": state.objects.filter(func(o: Dictionary) -> bool: return count.has(o.id)).map(func(o: Dictionary) -> Dictionary: return {"id": o.id, "share": float(count[o.id]) / points.size()})}
static func _hiders(who: Dictionary, from: Variant, state: Dictionary, box: Variant = null) -> Array: var h := hidden_from(who, from, state, box); return h.by.map(func(b: Dictionary) -> Dictionary: return {"subjectId": who.id, "byObjectId": b.id}) if h.hidden else []

# ---------------------------------------------------------------- the line between two people
## On which side of the line from a to b, seen from above, p stands: "left", "right", "on-axis", or null when a and b are one spot.
static func side(a: Dictionary, b: Dictionary, p: Dictionary) -> Variant:
	var x: float = b.x - a.x; var z: float = b.z - a.z; var l := sqrt(x * x + z * z)
	if l < 1e-9: return null
	var off: float = (z * (p.x - a.x) - x * (p.z - a.z)) / l; return "on-axis" if absf(off) < 0.05 else "left" if off > 0.0 else "right"
static func _shown(state: Dictionary) -> Array: return state.characters.filter(func(c: Dictionary) -> bool: return not Things.is_hidden(c, JS.list(state.get("objects")), state.characters))
static func _by_id(list: Array) -> Array: var out := list.duplicate(); out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id); return out
static func leading(ids: Array, state: Dictionary) -> Array: return _by_id((Direction.subjects({"subjectIds": ids}, {"characters": state.characters, "objects": state.get("objects"), "activeId": null}) if ids.size() else _shown(state)).slice(0, MOST))
## The two a camera's side is told by: the subjects, then who stands nearest the camera.
static func pair(ids: Array, from: Dictionary, state: Dictionary) -> Array:
	var near := func(c: Dictionary) -> float: return sqrt(pow(c.x - from.x, 2.0) + pow(c.z - from.z, 2.0))
	var who := leading(ids, state); var rest := JS.sorted_by(_shown(state).filter(func(c: Dictionary) -> bool: return not who.any(func(w: Dictionary) -> bool: return w.id == c.id)), near)
	if ids.is_empty(): who = JS.sorted_by(who, near)
	return _by_id((who + rest).slice(0, 2))
static func _sight(who: Array, shapes: Array, from: Dictionary, state: Dictionary) -> Dictionary:
	var by := []
	for i in who.size(): var a := _around(shapes[i].corners); by += _hiders(who[i], from, state, {"min": {"x": a.x.min, "y": a.y.min, "z": a.z.min}, "max": {"x": a.x.max, "y": a.y.max, "z": a.z.max}, "points": shapes[i].body})
	var two := pair(who.map(func(w: Dictionary) -> String: return w.id), from, state); var on: Variant = side(two[0], two[1], from) if two.size() == 2 else null; var checks := {"occluded": by.size() > 0}
	if on != null: checks["cameraSide"] = on
	return {"occluders": by, "checks": checks}

# ---------------------------------------------------------------- checks of the camera there is
static func ready(state: Dictionary) -> bool: var f: Variant = state.get("filmback"); return state.get("camera") != null and Lens.FORMATS.has(JS.field(f, "sensorId")) and JS.is_num(JS.field(f, "aspectRatio")) and f.aspectRatio > 0.0
static func _fov(state: Dictionary) -> float: var film: Dictionary = JS.dict(state.get("filmback")); return Lens.mm_to_fov(state.camera.focalMm, film.get("sensorId"), film.get("aspectRatio"))
## What the shot camera shows of these people and things now: the checks of `project`, with occluded and cameraSide.
static func checks_of(ids: Array, state: Dictionary) -> Dictionary:
	if not ready(state): return fail("TARGET_NOT_READY", NOT_READY)
	var who := []; var shapes := []; var corners := []; var edge := []
	for id: Variant in ids:
		var e: Variant = entity(state, id)
		if e == null: return fail("AMBIGUOUS_TARGET", "Target ID is not present in the admitted scene.")
		var s := shape(e, state)
		if s.has("error"): return s
		who.append(e); shapes.append(s); corners += s.corners; edge += outline(s.body, s.radii, state.camera) if s.body.size() else s.corners
	var fov := _fov(state); var out: Dictionary = project(corners, state.camera, fov, state.filmback.aspectRatio).checks; var cut: Dictionary = project(edge, state.camera, fov, state.filmback.aspectRatio).checks
	out.clipped = cut.clipped; out.behindCamera = cut.behindCamera; out.merge(_sight(who, shapes, state.camera.position, state).checks); return out
static func codes(c: Dictionary) -> Array: return [["clipped", "CLIPPED"], ["behindCamera", "BEHIND_CAMERA"], ["occluded", "OCCLUDED"]].filter(func(r: Array) -> bool: return c.get(r[0], false)).map(func(r: Array) -> String: return r[1])
static func _thousandth(v: float) -> float: return JS.round_i(v * 1000.0) / 1000.0
static func _view(who: Dictionary, state: Dictionary) -> Dictionary:
	var box: Variant = world_box(who, state)
	if box == null or state.get("camera") == null: return {"inFrame": 0.0, "hidden": 0.0}
	var l := _lens({"position": state.camera.position, "lookAt": state.camera.lookAt}, _fov(state), state.filmback.aspectRatio); var points := outline(box.points, box.radii, state.camera) if box.radii != null and box.radii.size() else body_points(box)
	var inside := points.filter(func(p: Array) -> bool: var q := _on_screen(l, p); return absf(q[0]) <= 1.0 and absf(q[1]) <= 1.0 and q[2] >= -1.0 and q[2] <= 1.0).size(); return {"inFrame": _thousandth(float(inside) / points.size()), "hidden": _thousandth(hidden_from(who, state.camera.position, state, box).share)}
## The checks over frames; state_at: func(frame) -> the state on it, or null. issueFrames says which frame fails, how, and for whom.
static func checks_over(ids: Array, state: Dictionary, frames: Array, state_at: Callable) -> Dictionary:
	if frames.is_empty(): return fail("INVALID_RANGE", "Framing sampling needs at least one timeline frame.")
	var rows := []; var issues := []; var last := {}; var shots: Array = JS.list(JS.field(state.get("shotDocument"), "shots"))
	for f: int in frames:
		var now: Variant = state_at.call(f)
		if now == null: return fail("TARGET_NOT_READY", "The editor could not read timeline frame %d." % f)
		var c := checks_of(ids, now)
		if c.has("error"): return c
		var bad := codes(c); var shot: Variant = Rec.id_of(Cuts.at(shots, f)); var row := {"frame": f}; last = c
		if JS.truthy(shot): row["shot"] = shot
		for k: String in ["screenFraction", "clipped", "behindCamera", "occluded"]: row[k] = c[k]
		rows.append(row)
		if bad.is_empty(): continue
		var whose := []
		for id: Variant in ids.slice(0, MOST):
			var own := codes(checks_of([id], now))
			if own.size(): whose.append({"id": id, "codes": own}.merged(_view(entity(now, id), now)))
		issues.append({"frame": f, "codes": bad, "screenFraction": c.screenFraction, "subjects": whose})
	return last.merged({"coverage": "sampled-timeline-subject-bounds-projection", "evaluatedFrames": frames.size(), "sampledFrames": frames, "sampledChecks": rows, "issueFrames": issues}, true)

# ---------------------------------------------------------------- where everybody stands, shot by shot
static func _spot(p: Dictionary) -> Dictionary: return {"x": _thousandth(p.x), "y": _thousandth(Rec.opt(p, "y", 0.0)), "z": _thousandth(p.z)}
static func _camera_of(shot: Dictionary, state: Dictionary) -> Variant:
	if state.get("camera") != null and Rec.id_of(Cuts.at(state.shotDocument.shots, state.frame)) == shot.id: return {"position": state.camera.position, "lookAt": state.camera.lookAt}
	var keys: Array = JS.list(shot.get("cameraKeys"))
	if keys.is_empty() or JS.field(keys[0], "framing") == null: return null
	var g: Dictionary = keys[0].framing; return {"position": g.pos, "lookAt": {"x": g.pos.x - sin(g.yaw) * cos(g.pitch), "y": g.pos.y + sin(g.pitch), "z": g.pos.z - cos(g.yaw) * cos(g.pitch)}}
static func _screen(who: Array, cam: Dictionary, shot: Dictionary, state: Dictionary) -> Array:
	var f := _less(_xyz(cam.lookAt), _xyz(cam.position)); f = _unit(f); var flat := sqrt(f[0] * f[0] + f[2] * f[2]); var film: Dictionary = JS.dict(state.get("filmback")); var aspect := float(Rec.opt(film, "aspectRatio", 0.0)); var fov: Variant = null
	if state.get("camera") != null and Rec.id_of(Cuts.at(state.shotDocument.shots, state.frame)) == shot.id: fov = _fov(state) if JS.truthy(state.camera.get("focalMm")) else null
	elif JS.list(shot.get("cameraKeys")).size() and JS.is_num(JS.field(shot.cameraKeys[0].get("framing"), "fovDeg")): fov = shot.cameraKeys[0].framing.fovDeg * PI / 180.0
	var half := tan(fov / 2.0) * (aspect if aspect > 0.0 else 16.0 / 9.0) if fov != null and flat > 1e-9 else 0.0; var out := []
	for w: Dictionary in who:
		var b: Variant = world_box(w, state); var p := [(b.min.x + b.max.x) / 2.0, (b.min.y + b.max.y) / 2.0, (b.min.z + b.max.z) / 2.0] if b != null else [w.x, float(Rec.opt(w, "y", 0.0)) + 0.9, w.z]; var d := _less(p, _xyz(cam.position)); var deep := _dot(d, f); var row := {"id": w.id}
		if deep > 1e-9 and half: row["x"] = JS.round_i((d[0] * -f[2] / flat + d[2] * f[0] / flat) / (deep * half) * 100.0) / 100.0
		row["depthM"] = _thousandth(deep); out.append(row)
	return out
## {subjects, pairs, shots: [{shotId, subjectIds, camera, cameraSide, occluders, screen}], axisConsistent: no two shots of a pair from both sides (null: nothing to compare)}.
static func facts(state: Dictionary, shot_ids: Variant = null, first := []) -> Dictionary:
	var cast := _shown(state).slice(0, MOST); var pairs := []; var all: Array = state.shotDocument.shots; var rows := []; var sides := {}
	for i in cast.size(): for j in range(i + 1, cast.size()): pairs.append({"a": cast[i].id, "b": cast[j].id, "distanceM": _thousandth(sqrt(pow(cast[j].x - cast[i].x, 2.0) + pow(cast[j].z - cast[i].z, 2.0)))})
	var by_id := func(id: Variant) -> Variant: return Rec.find(all, id)
	var named: Array = first.map(by_id).filter(func(s: Variant) -> bool: return s != null); var wanted: Array = shot_ids.map(by_id) if shot_ids != null else named + all.filter(func(s: Dictionary) -> bool: return not first.has(s.id))
	for shot: Dictionary in wanted.filter(func(s: Variant) -> bool: return s != null).slice(0, 8):
		var cam: Variant = _camera_of(shot, state)
		if cam == null: rows.append({"shotId": shot.id, "subjectIds": [], "camera": null, "cameraSide": null, "occluders": []}); continue
		var ids: Array = JS.list(shot.get("subjectIds")); var who := leading(ids, state); var two := pair(ids, cam.position, state); var row := {"shotId": shot.id, "subjectIds": who.map(Rec.id_of)}; var by := []
		if who.size() != two.size(): row["axisSubjectIds"] = two.map(Rec.id_of)
		row["camera"] = {"position": _spot(cam.position), "lookAt": _spot(cam.lookAt)}; row["cameraSide"] = side(two[0], two[1], cam.position) if two.size() == 2 else null
		for w: Dictionary in who: by += _hiders(w, cam.position, state)
		row["occluders"] = by.slice(0, 8)
		if who.size(): row["screen"] = _screen(who, cam, shot, state)
		if row.cameraSide in ["left", "right"]: sides.get_or_add("|".join(PackedStringArray(row.get("axisSubjectIds", row.subjectIds))), []).append(row.cameraSide)
		rows.append(row)
	var compared := sides.values().filter(func(s: Array) -> bool: return s.size() >= 2); pairs = JS.sorted_by(pairs, func(p: Dictionary) -> float: return p.distanceM).slice(0, 24)
	return {"subjects": cast.map(func(c: Dictionary) -> Dictionary: return {"id": c.id, "position": _spot(c), "yawDeg": _thousandth(Rec.opt(c, "rot", 0.0))}), "pairs": pairs, "shots": rows, "axisConsistent": null if compared.is_empty() else compared.all(func(s: Array) -> bool: return s.all(func(x: String) -> bool: return x == s[0]))}

# ---------------------------------------------------------------- a framing asked for
static func _subject(id: Variant, state: Dictionary) -> Dictionary:
	var c: Variant = Rec.find(state.characters, id)
	if c != null and not JS.truthy(c.get("hidden")): return c if ready(state) else fail("TARGET_NOT_READY", NOT_READY)
	var seen: Array = state.characters.filter(func(e: Dictionary) -> bool: return not JS.truthy(e.get("hidden"))).map(Rec.id_of); var list := "Visible character ids: %s." % JS.joined(seen.slice(0, 12), ", ") if seen.size() else "No character is visible; add or show one first."
	if c != null: return fail("TARGET_NOT_READY", "%s is hidden, so it cannot be framed; show it (arrange_characters update hidden: false) or frame another character. %s" % [id, list])
	if Rec.find(JS.list(state.get("objects")), id) != null: return fail("INVALID_ARGUMENT", "$.args.subjectIds[0]: %s is an object; frame_shot frames a character. %s" % [id, list])
	return fail("STALE_TARGET", "$.args.subjectIds[0]: no character %s in this scene. %s" % [id, list])
static func _word(table: Dictionary, v: Variant, field: String) -> String: return "" if v is String and table.has(v) else "$.args.framing.intent.%s: must be one of %s." % [field, JS.joined(table.keys(), ", ")]
## The framing of args {subjectIds, framing: {intent: {size, level, view, side?, focalMm?} | exact: {position, lookAt, focalMm?}}, shotId?, keyAtFrame?, over?} as the shots with
## its camera key: {draft: {shotDocument, camera, manual}, affectedIds, checks, warnings, details}. Nothing of the state is changed.
static func draft(args: Dictionary, state: Dictionary) -> Dictionary:
	if state.frameCount <= 0: return fail("TARGET_NOT_READY", "A nonempty timeline is required; installing a take with motion.compile grows it to cover the take.")
	var who := []; var shapes := []; var points := []; var x := 0.0; var z := 0.0; var ids: Array = JS.list(args.get("subjectIds"))
	if ids.is_empty(): return fail("INVALID_ARGUMENT", "$.args.subjectIds: name at least one character.")
	for id: Variant in ids:
		var c := _subject(id, state)
		if c.has("error"): return c
		who.append(c)
	for c: Dictionary in who:
		var s := shape(c, state)
		if s.has("error"): return s
		shapes.append(s); points += s.corners; x += c.x; z += c.z
	var box := _around(points); var tall: float = box.y.max - box.y.min; var list: Array = state.shotDocument.shots
	if tall <= EPS: return fail("TARGET_NOT_READY", "%s has no measurable height yet (its body is still loading); wait a moment and send the same frame_shot again." % who[0].id)
	var shot: Variant = Rec.find(list, args.shotId) if JS.truthy(args.get("shotId")) else Cuts.at(list, state.frame)
	if shot == null and not JS.truthy(args.get("shotId")): shot = Rec.find(list, state.get("selectedShotId"))
	var made: bool = shot == null and list.is_empty() and not JS.truthy(args.get("shotId"))
	if made: shot = Cuts.create("Shot 1", 0, state.frameCount - 1)
	if shot == null: return fail("AMBIGUOUS_TARGET", "No shot owns this frame; select an existing shot explicitly.")
	# a shot that holds one framing is framed anew as a whole; one that moves gets a key
	var keys: Array = shot.cameraKeys; var first: Variant = keys[0] if keys.size() else null; var at: Variant = args.get("keyAtFrame"); var hold: bool = args.get("over") == "shot" or (at == null and keys.size() <= 1); var frame: float = (first.frame if first != null else shot.startFrame) if hold else at if at != null else state.frame
	if frame < shot.startFrame or frame > shot.endFrame or shot.endFrame >= state.frameCount: return fail("INVALID_RANGE", "Framing/key frame must be inside the shot range.")
	var framing: Dictionary = JS.dict(args.get("framing")); var intent: Variant = framing.get("intent"); var camera: Variant = framing.get("exact"); var film: Dictionary = state.filmback
	if intent == null and camera == null: return fail("INVALID_ARGUMENT", "$.args: missing required field \"framing\".")
	var mm: float = camera.focalMm if JS.is_num(JS.field(camera, "focalMm")) else intent.focalMm if JS.is_num(JS.field(intent, "focalMm")) else state.camera.focalMm; var fov := Lens.mm_to_fov(mm, film.sensorId, film.aspectRatio)
	if fov * 180.0 / PI < 14.0 or fov * 180.0 / PI > 90.0: return fail("INVALID_ARGUMENT", "Requested lens is outside the editor FOV range.")
	if intent != null:
		for bad: String in [_word(FRACTIONS, intent.get("size"), "size"), _word(LEVELS, intent.get("level"), "level"), _word(ANGLES, intent.get("view"), "view")]: if bad != "": return fail("INVALID_ARGUMENT", bad)
		var look := {"x": (box.x.min + box.x.max) / 2.0, "y": box.y.min + tall * (1.3 / 1.8), "z": (box.z.min + box.z.max) / 2.0}; var wide := sqrt(pow(box.x.max - box.x.min, 2.0) + pow(box.z.max - box.z.min, 2.0)) if who.size() > 1 else 0.0; var far: float = maxf(tall, wide / film.aspectRatio) / (2.0 * FRACTIONS[intent.size] * tan(fov / 2.0))
		var y: float = box.y.min + tall * LEVELS[intent.level]; var dy: float = y - look.y
		if far * far <= dy * dy + EPS: return fail("INVALID_ARGUMENT", "The exact lens cannot satisfy both requested size and level.")
		var flat := sqrt(far * far - dy * dy); var turn: float = (float(Rec.opt(who[0], "rot", 0.0)) + (-1.0 if intent.get("side") is String and intent.side == "right" else 1.0) * ANGLES[intent.view]) * PI / 180.0; camera = {"position": {"x": look.x + sin(turn) * flat, "y": y, "z": look.z + cos(turn) * flat}, "lookAt": look, "focalMm": mm}
	var way := _less(_xyz(camera.lookAt), _xyz(camera.position)); var level := sqrt(way[0] * way[0] + way[2] * way[2]); var upright := level < 1e-10
	if sqrt(level * level + way[1] * way[1]) <= EPS: return fail("INVALID_ARGUMENT", "Camera position and aim must differ.")
	var held := Move.capture({"pos": camera.position, "yaw": (first.framing.yaw if first != null else 0.0) if upright else atan2(-way[0], -way[2]), "pitch": atan2(way[1], level), "fovDeg": fov * 180.0 / PI})
	var there := keys.filter(func(k: Dictionary) -> bool: return k.frame == frame); var same: Variant = first if hold else there[0] if there.size() else null; var key := {"id": same.id if same != null else Ids.make("camera-key"), "frame": frame, "framing": held}
	var next_keys := [key] if hold else JS.sorted_by(keys.filter(func(k: Dictionary) -> bool: return k.frame != frame) + [key], func(k: Dictionary) -> float: return k.frame); var next: Dictionary = shot.merged({"subjectIds": who.map(Rec.id_of), "cameraKeys": next_keys, "camera": JS.dict(shot.get("camera")).merged({"mode": "keys"}, true)}, true)
	var seen := project(points, camera.merged({"yaw": held.yaw}, true), fov, film.aspectRatio); var sight := _sight(who, shapes, camera.position, state); var resolved: Dictionary = camera.duplicate()
	if upright: resolved["yaw"] = held.yaw
	resolved["sensorId"] = film.sensorId; resolved["slate"] = seen.checks.derivedSize
	return {"draft": {"shotDocument": state.shotDocument.merged({"shots": [next] if made else list.map(func(s: Dictionary) -> Dictionary: return next if s.id == shot.id else s)}, true), "camera": resolved, "manual": false}, "affectedIds": [shot.id, key.id], "checks": seen.checks.merged(sight.checks, true),
		"warnings": sight.occluders.slice(0, 5).map(func(o: Dictionary) -> Dictionary: return {"code": "OCCLUDED", "id": o.byObjectId}), "details": {"created": made, "shotId": shot.id, "keyId": key.id, "frame": frame, "framing": held, "screenBounds": seen.screenBounds, "subjectIds": who.map(Rec.id_of)}}
## The arguments of `draft` for a framing of the editor's list (move.gd PRESETS) on the people of the shot at the playhead.
static func preset_args(id: String, state: Dictionary) -> Dictionary:
	if not Move.PRESETS.has(id): return fail("INVALID_ARGUMENT", "Unknown camera preset")
	var p: Dictionary = Move.PRESETS[id]; var shots: Array = state.shotDocument.shots; var shot: Variant = Cuts.at(shots, state.frame)
	if shot == null: shot = Rec.find(shots, state.get("selectedShotId"))
	var who := Direction.subjects(shot, state); var at: Variant = Direction.center(shot, state.frame, state)
	if at == null: return fail("TARGET_NOT_READY", "No named visible character is available to frame.")
	var out := {"subjectIds": who.map(Rec.id_of)}
	if who.size() > 1: out["framing"] = {"intent": {"size": "medium-wide shot" if p.subjectFraction >= 0.5 else "wide shot", "level": "high", "view": "front three-quarter", "side": "left", "focalMm": p.focalMm}}
	else: var tall := Move.SUBJECT * Direction.body_scale(who[0]); var g: Dictionary = Move.preset(id, {"x": at.x, "z": at.z, "height": tall}, state.get("filmback")); out["framing"] = {"exact": {"position": {"x": g.pos.x, "y": g.pos.y + at.y, "z": g.pos.z}, "lookAt": {"x": at.x, "y": at.y + tall * 0.52, "z": at.z}, "focalMm": g.focalMm}}
	return {"args": out, "namedSubjectIds": JS.field(shot, "subjectIds")}
