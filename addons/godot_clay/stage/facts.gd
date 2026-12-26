extends RefCounted
## What stands where, told instead of guessed from a picture: which thing hides whom from a camera and how much of him, how much of somebody a shot shows, on which
## side of the line between two people a camera stands, what holds a thing up, which things stand in each other, and the list of all that in plain rows.
## Ported from CozyClay 3.3.10: src/studio-geometry-facts.js, src/studio-support-gap.js, src/studio-relations.js, src/character-name.js, src/shot-subjects.js and the
## measuring part of src/studio-agent-commands.js.   License: AGPL-3.0-or-later (godot_clay).
## state: {objects, characters, frame, frameCount, floorY?, camera {position, lookAt, focalMm, yaw?}, filmback {sensorId, aspectRatio}, shotDocument {shots}}.
## ports: bounds: func(entity, state) -> {min, max, points?, bones?, radii?} | null for people and for what is on a route or in a hand; takes: {character id:
## {motion: a take}}; models: {asset id: a model file}. Points are {x, y, z} or [x, y, z]. A refusal is {error: {code, message}}.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Solid := preload("res://addons/godot_clay/stage/solid.gd")
const LIMITS := {"shots": 8, "subjects": 24, "pairs": 24, "occluders": 8}
const ON_AXIS := 0.05
const BODY_GAP := 1.0 / 20.0
const HIDDEN_SHARE := 0.5
const SENSORS := {"super16": [12.52, 7.41], "super35": [24.89, 18.66], "fullFrame": [36.0, 24.0], "65mm": [52.63, 23.01]}
const LABELS := {"y-bot-tpose": "Y Bot (old)", "x-bot-tpose": "Cube figure", "proxy-figure": "Capsule figure"}
const AXES := ["x", "y", "z"]
const UNSUPPORTED := 0.01
const EDGE := 0.002
const DECK_LIFT := 0.003
const DECK_SNAP := 1e-3
const SUPPORT := 0.02
const NEAR := 1.0
const SIDE := 0.02
const LEAST_HIDDEN := 0.1
const LEAST_SEEN := 0.005
const ROWS := 40
const LISTED := 24

static func _r3(v: float) -> float: return JS.round_i(v * 1000.0) / 1000.0 + 0.0
static func _r2(v: float) -> float: return JS.round_i(v * 100.0) / 100.0 + 0.0
static func _n(o: Variant, key: String, other := 0.0) -> float: var v: Variant = JS.field(o, key); return other if v == null else float(v)
static func xyz(p: Variant) -> Array: return p if p is Array else [float(p.x), _n(p, "y"), float(p.z)]
static func _all(state: Dictionary) -> Array: return state.get("objects", []) + state.get("characters", [])
static func by_id(state: Dictionary, id: Variant) -> Variant:
	for e: Dictionary in _all(state): if JS.same(e.get("id"), id): return e
	return null
static func hidden(e: Dictionary, state: Dictionary) -> bool: return Things.is_hidden(e, state.get("objects", []), state.get("characters", []))
static func _is_thing(e: Dictionary) -> bool: return JS.truthy(e.get("renderer"))
## The name of somebody: his description, else his body and the end of his id.
static func name_of(c: Dictionary) -> String:
	var said := Rec.trim(c.subject) if c.get("subject") is String else ""; if said != "": return said
	var id: String = c.id if c.get("id") is String else ""; var label: Variant = LABELS.get(c.get("model")); if label == null: label = JS.field(c.get("rigImport"), "name")
	for head: String in ["character-", "char-"]: if id.begins_with(head): id = id.substr(head.length()); break
	return Rec.trim("%s %s" % ["Character" if label == null else str(label), id])

# --------------------------------------------------------- where a thing is ---

static func _finite_box(b: Variant) -> bool: return b is Dictionary and AXES.all(func(a: String) -> bool: return JS.is_num(JS.field(b.get("min"), a)) and JS.is_num(JS.field(b.get("max"), a)) and b.min[a] <= b.max[a])
static func _corners(b: Dictionary) -> Array:
	var out := []; for x: float in [b.min.x, b.max.x]: for y: float in [b.min.y, b.max.y]: for z: float in [b.min.z, b.max.z]: out.append([x, y, z])
	return out
## {corners: eight points, body?, bones?, radii?}; {} while nobody knows.
static func geometry(e: Dictionary, state: Dictionary, ports: Dictionary) -> Dictionary:
	if not _is_thing(e) or e.get("attach") != null or e.get("path") != null:
		var b: Variant = ports.bounds.call(e, state) if ports.get("bounds") is Callable else null; if not _finite_box(b): return {}
		return {"corners": _corners(b), "body": b.get("points"), "bones": b.get("bones"), "radii": b.get("radii")}
	var q := Things.turn_of(e); var w: float = e.footprint.width * e.scaleX / 2.0; var d: float = e.footprint.depth * e.scaleZ / 2.0; var out := []; var at := [_n(e, "x"), _n(e, "y"), _n(e, "z")]
	for x: float in [-w, w]: for y: float in [0.0, e.height * e.scaleY]: for z: float in [-d, d]: out.append(V64.add(M4.quat_turn(q, [x, y, z]), at))
	return {"corners": out, "body": null, "bones": null, "radii": null}
static func _aabb(points: Array) -> Dictionary:
	var out := {}
	for k in 3:
		var lo := INF; var hi := -INF; for p: Array in points: lo = minf(lo, p[k]); hi = maxf(hi, p[k])
		out[AXES[k]] = {"min": lo, "max": hi}
	return out
## Its box in the world, {min, max} to a tenth of a millimetre, with the bones' points it has; null while nobody knows.
static func world_bounds(e: Dictionary, state: Dictionary, ports: Dictionary) -> Variant:
	var g := geometry(e, state, ports); if g.is_empty(): return null
	var b := _aabb(g.corners); var out := {"min": {}, "max": {}, "points": g.body, "radii": g.radii}
	for a: String in AXES: out.min[a] = JS.parse_number(JS.fixed(b[a].min, 4)); out.max[a] = JS.parse_number(JS.fixed(b[a].max, 4))
	return out
static func body_of(o: Dictionary, state: Dictionary, ports: Dictionary) -> Variant: return Solid.body(o, func() -> Variant: return world_bounds(o, state, ports), state, ports.get("models", {}))

# ------------------------------------------------------------------ hiding ---

static func segment_meets_box(p0: Array, p1: Array, box: Dictionary) -> bool:
	var t0 := 0.0; var t1 := 1.0
	for k in 3:
		var a: String = AXES[k]; var d: float = p1[k] - p0[k]
		if absf(d) < 1e-9:
			if p0[k] < box.min[a] or p0[k] > box.max[a]: return false
			continue
		var u: float = (box.min[a] - p0[k]) / d; var v: float = (box.max[a] - p0[k]) / d; t0 = maxf(t0, minf(u, v)); t1 = minf(t1, maxf(u, v))
		if t0 > t1: return false
	return true
## Where the line from the eye to p enters a turned box, 0..1 of its length; -1 when it misses.
static func entry(eye: Array, p: Array, box: Dictionary) -> float:
	var r: Array = box.R; var lo := 0.0; var hi := 1.0; var o := [0, 1, 2].map(func(i: int) -> float: return eye[i] - (box.pos[i] + r[i][1] * box.half[1])); var d := V64.sub(p, eye)
	for i in 3:
		var start: float = o[0] * r[0][i] + o[1] * r[1][i] + o[2] * r[2][i]; var step: float = d[0] * r[0][i] + d[1] * r[1][i] + d[2] * r[2][i]; var h: float = box.half[i]
		if absf(step) < 1e-6:
			if absf(start) > h: return -1.0
			continue
		var u := (-h - start) / step; var v := (h - start) / step; lo = maxf(lo, minf(u, v)); hi = minf(hi, maxf(u, v))
		if lo > hi: return -1.0
	return lo
## Somebody as points: his posed bones, one for each twentieth of his height, else a grid in his box.
static func body_points(e: Dictionary, state: Dictionary, ports: Dictionary, b: Dictionary) -> Array:
	var posed: Variant = b.get("points"); if posed == null and not _is_thing(e) and ports.get("bounds") is Callable: posed = JS.field(ports.bounds.call(e, state), "points")
	var gap: float = (b.max.y - b.min.y) * BODY_GAP; var kept := []
	for raw: Variant in JS.list(posed): var p := xyz(raw); if kept.all(func(q: Array) -> bool: return V64.dist(p, q) >= gap): kept.append(p)
	if kept.size(): return kept
	for i: float in [1.0 / 6.0, 0.5, 5.0 / 6.0]: for j: float in [1.0 / 6.0, 0.5, 5.0 / 6.0]: for k: float in [1.0 / 6.0, 0.5, 5.0 / 6.0]: kept.append([b.min.x + (b.max.x - b.min.x) * i, b.min.y + (b.max.y - b.min.y) * j, b.min.z + (b.max.z - b.min.z) * k])
	return kept
## How much the things hide somebody from the camera: {share, hidden, by: [{id, share}]}. Each hidden point counts for the thing nearest to the camera on its line.
static func occlusion_of(e: Dictionary, camera: Variant, state: Dictionary, ports: Dictionary, own: Variant = false) -> Dictionary:
	var b: Variant = world_bounds(e, state, ports) if own is bool else own; if b == null: return {"share": 0.0, "hidden": false, "by": []}
	var eye := xyz(camera); var bodies := {}
	for o: Dictionary in state.objects:
		if o.id == e.id or JS.same(JS.field(o.get("attach"), "characterId"), e.id) or hidden(o, state): continue
		var body: Variant = body_of(o, state, ports); if body == null or (body.solid == null and entry(eye, eye, body.box) >= 0.0): continue
		bodies[o.id] = body
	var points := body_points(e, state, ports, b); var count := {}; var gone := 0
	for p: Array in points:
		var first := ""; var at := INF
		for id: String in bodies: var body: Dictionary = bodies[id]; var t := entry(eye, p, body.box); if t >= 0.0 and t < at and (body.solid == null or body.solid.hits(body.box, eye, p)): first = id; at = t
		if first != "": gone += 1; count[first] = count.get(first, 0) + 1
	return {"share": float(gone) / points.size(), "hidden": gone >= HIDDEN_SHARE * points.size(), "by": state.objects.filter(func(o: Dictionary) -> bool: return count.has(o.id)).map(func(o: Dictionary) -> Dictionary: return {"id": o.id, "share": float(count[o.id]) / points.size()})}
static func occluders_of(e: Dictionary, camera: Variant, state: Dictionary, ports: Dictionary, own: Variant = false) -> Array:
	var r := occlusion_of(e, camera, state, ports, own); return r.by.map(func(row: Dictionary) -> Dictionary: return {"subjectId": e.id, "byObjectId": row.id}) if r.hidden else []

# ------------------------------------------------------------ the picture ---

static func fov_of(mm: float, sensor: Variant, aspect: Variant) -> float:
	var s: Array = SENSORS.get(sensor, SENSORS.fullFrame); var a: float = aspect if JS.is_num(aspect) and aspect > 0.0 else 16.0 / 9.0; return 2.0 * atan(minf(s[1], s[0] / a) / (2.0 * mm))
## A camera as numbers: {eye, x, y, z (its own axes), up (the tangent of half its angle), aspect}.
static func lens_of(camera: Dictionary, fov: float, aspect: float, upright := true) -> Dictionary:
	var eye := xyz(camera.position); var d := V64.sub(xyz(camera.lookAt), eye); var z: Array
	if not upright or V64.hyp(d[0], d[2]) >= 1e-10:
		z = V64.scale(d, -1.0) if V64.ln(d) > 0.0 else [0.0, 0.0, 1.0]; z = V64.scale(z, 1.0 / V64.ln(z)); var x := V64.cross([0.0, 1.0, 0.0], z)
		if V64.dot(x, x) == 0.0: z[2] += 1e-4; z = V64.scale(z, 1.0 / V64.ln(z)); x = V64.cross([0.0, 1.0, 0.0], z)
		x = V64.scale(x, 1.0 / V64.ln(x)); return {"eye": eye, "x": x, "y": V64.cross(z, x), "z": z, "up": tan(fov / 2.0), "aspect": aspect}
	var q := M4.quat_yxz(signf(d[1]) * PI / 2.0, _n(camera, "yaw"), 0.0); return {"eye": eye, "x": M4.quat_turn(q, [1.0, 0.0, 0.0]), "y": M4.quat_turn(q, [0.0, 1.0, 0.0]), "z": M4.quat_turn(q, [0.0, 0.0, 1.0]), "up": tan(fov / 2.0), "aspect": aspect}
## Where a point lands: x, y from -1 to 1 across the picture, z its depth as OpenGL has it (near 0.01, far 10000).
static func screen(lens: Dictionary, p: Array) -> Array:
	var d := V64.sub(p, lens.eye); var w := -V64.dot(d, lens.z); return [V64.dot(d, lens.x) / (w * lens.up * lens.aspect), V64.dot(d, lens.y) / (w * lens.up), ((10000.01 / 9999.99) * w - 200.0 / 9999.99) / w]
const SIZES := [["extreme close-up", 2.8], ["close-up", 1.6], ["medium close-up", 1.15], ["medium shot", 0.8], ["medium-wide shot", 0.52], ["wide shot", 0.3], ["extreme wide shot", 0.0]]
static func project(points: Array, camera: Dictionary, fov: float, aspect: float) -> Dictionary:
	var lens := lens_of(camera, fov, aspect); var dir := V64.sub(xyz(camera.lookAt), xyz(camera.position)); var on := points.map(func(p: Array) -> Array: return screen(lens, p)); var b := _aabb(on)
	var behind := points.any(func(p: Array) -> bool: return V64.dot(V64.sub(p, lens.eye), dir) <= 0.0); var share: float = (b.y.max - b.y.min) / 2.0; var size := ""
	for row: Array in SIZES: if share >= row[1]: size = row[0]; break
	return {"screenBounds": b, "checks": {"coverage": "same-frame-subject-bounds-projection", "screenFraction": share, "derivedSize": size, "behindCamera": behind,
		"clipped": behind or on.any(func(p: Array) -> bool: return absf(p[0]) > 1.0 or absf(p[1]) > 1.0 or p[2] < -1.0 or p[2] > 1.0)}}
## Points of a drawn body: one with a radius becomes the four points of its outline across the camera's view.
static func outline_points(points: Array, radii: Variant, camera: Dictionary) -> Array:
	var d := V64.sub(xyz(camera.lookAt), xyz(camera.position)); var ahead := V64.scale(d, 1.0 / (V64.ln(d) if V64.ln(d) > 0.0 else 1.0)); var right := V64.cross(ahead, [0.0, 1.0, 0.0]); if V64.dot(right, right) < 1e-9: right = [1.0, 0.0, 0.0]
	right = V64.scale(right, 1.0 / V64.ln(right)); var up := V64.cross(right, ahead); up = V64.scale(up, 1.0 / V64.ln(up)); var out := []
	for i in points.size():
		var p := xyz(points[i]); var r: Variant = radii[i] if radii is Array and i < radii.size() else null
		if r == null or r <= 0.0: out.append(p); continue
		for e: Array in [right, up]: for s: float in [1.0, -1.0]: out.append(V64.add(p, V64.scale(e, s * r)))
	return out
static func framing_codes(c: Dictionary) -> Array: return [["clipped", "CLIPPED"], ["behindCamera", "BEHIND_CAMERA"], ["occluded", "OCCLUDED"]].filter(func(k: Array) -> bool: return c.get(k[0], false)).map(func(k: Array) -> String: return k[1])
static func _no(code: String, message: String) -> Dictionary: return {"error": {"code": code, "message": message}}
static func has_camera(state: Dictionary) -> bool: return state.get("camera") != null and SENSORS.has(JS.field(state.get("filmback"), "sensorId")) and _n(state.get("filmback"), "aspectRatio") > 0.0
## How the shot camera sees somebody or something on this frame.
static func framing_checks(ids: Array, state: Dictionary, ports: Dictionary) -> Dictionary:
	if not has_camera(state): return _no("TARGET_NOT_READY", "The shot camera is not mounted yet (the editor is still loading); wait a moment and send the same frame_shot again.")
	var who := ids.map(func(id: Variant) -> Variant: return by_id(state, id)); if who.has(null): return _no("AMBIGUOUS_TARGET", "Target ID is not present in the admitted scene.")
	var shapes := who.map(func(e: Dictionary) -> Dictionary: return geometry(e, state, ports)); if shapes.any(func(g: Dictionary) -> bool: return g.is_empty()): return _no("TARGET_NOT_READY", "Its evaluated bounds are not available yet (a body or model still loading); wait a moment and send the same command again.")
	var aspect: float = state.filmback.aspectRatio; var fov := fov_of(state.camera.focalMm, state.filmback.sensorId, aspect); var edge := []; var whole := []; var by := []
	for i in who.size():
		var g: Dictionary = shapes[i]; whole.append_array(g.corners); edge.append_array(outline_points(g.body, g.radii, state.camera) if JS.list(g.body).size() else g.corners)
		var b := _aabb(g.corners); var box := {"min": {"x": b.x.min, "y": b.y.min, "z": b.z.min}, "max": {"x": b.x.max, "y": b.y.max, "z": b.z.max}, "points": g.body}; by.append_array(occluders_of(who[i], state.camera.position, state, ports, box))
	var cut: Dictionary = project(edge, state.camera, fov, aspect).checks; var out: Dictionary = project(whole, state.camera, fov, aspect).checks; out.clipped = cut.clipped; out.behindCamera = cut.behindCamera; out.occluded = by.size() > 0
	var pair := axis_subjects(ids, state.camera.position, state); var side: Variant = side_of_axis(pair[0], pair[1], state.camera.position) if pair.size() == 2 else null; if side != null: out.cameraSide = side
	return out
static func _subject_view(e: Dictionary, state: Dictionary, ports: Dictionary) -> Dictionary:
	var b: Variant = world_bounds(e, state, ports); if b == null or state.get("camera") == null: return {"inFrame": 0.0, "hidden": 0.0}
	var lens := lens_of(state.camera, fov_of(state.camera.focalMm, state.filmback.sensorId, state.filmback.aspectRatio), state.filmback.aspectRatio, false); var points := outline_points(b.points, b.radii, state.camera) if JS.list(b.radii).size() else body_points(e, state, ports, b)
	var seen := points.filter(func(p: Array) -> bool: var q := screen(lens, p); return absf(q[0]) <= 1.0 and absf(q[1]) <= 1.0 and q[2] >= -1.0 and q[2] <= 1.0); return {"inFrame": _r3(float(seen.size()) / points.size()), "hidden": _r3(occlusion_of(e, state.camera.position, state, ports, b).share)}
## Each of them that fails by itself: [{id, codes, inFrame, hidden}], or {"error": ..} when one of them cannot be measured yet.
static func subject_issues(ids: Array, state: Dictionary, ports: Dictionary) -> Variant:
	var out := []
	for id: Variant in ids.slice(0, LIMITS.subjects):
		var e: Variant = by_id(state, id); if e == null: continue
		var seen := framing_checks([id], state, ports); if seen.has("error"): return seen
		var codes := framing_codes(seen); if codes.size(): out.append({"id": id, "codes": codes}.merged(_subject_view(e, state, ports)))
	return out
## The same looked at on several frames: evidence for those frames only. ports.sample: func(frame, state) -> the state of that frame.
static func sampled_framing(ids: Array, state: Dictionary, ports: Dictionary, frames: Array) -> Dictionary:
	if frames.is_empty(): return _no("INVALID_RANGE", "Framing sampling needs at least one timeline frame.")
	if not ports.get("sample") is Callable: return _no("CAPABILITY_MISSING", "This editor cannot sample framing at timeline frames.")
	var rows := []; var issues := []; var last := {}
	for f: Variant in frames:
		var then: Variant = ports.sample.call(f, state); if then == null: return _no("TARGET_NOT_READY", "The editor could not read timeline frame %s." % JS.num(f))
		last = framing_checks(ids, then, ports); if last.has("error"): return last
		var codes := framing_codes(last); var row := {"frame": f}; var shot: Variant = JS.field(shot_at(state, f), "id"); if shot != null: row.shot = shot
		rows.append(row.merged({"screenFraction": last.screenFraction, "clipped": last.clipped, "behindCamera": last.behindCamera, "occluded": last.occluded})); if codes.size(): issues.append({"frame": f, "codes": codes, "screenFraction": last.screenFraction, "subjects": subject_issues(ids, then, ports)})
	return last.merged({"coverage": "sampled-timeline-subject-bounds-projection", "evaluatedFrames": frames.size(), "sampledFrames": frames, "sampledChecks": rows, "issueFrames": issues}, true)

# -------------------------------------------------- shots and the two leads ---

static func _shown(state: Dictionary) -> Array: return state.get("characters", []).filter(func(c: Dictionary) -> bool: return not hidden(c, state))
## The people a shot names, as long as they are to be seen.
static func shot_subjects(shot: Variant, state: Dictionary, active: Variant = null) -> Array:
	var ids: Array = JS.list(JS.field(shot, "subjectIds")); if ids.is_empty(): ids = [active] if active != null else []
	var shown := _shown(state); var out := []
	for id: Variant in ids: for c: Dictionary in shown: if JS.same(c.id, id) and not out.any(func(o: Dictionary) -> bool: return is_same(o, c)): out.append(c)
	return out
static func _by_id_order(list: Array) -> Array: var out := list.duplicate(); out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id); return out
static func primary_subjects(ids: Array, state: Dictionary) -> Array: return _by_id_order((shot_subjects({"subjectIds": ids}, state) if ids.size() else _shown(state)).slice(0, LIMITS.subjects))
static func axis_subjects(ids: Array, camera: Variant, state: Dictionary) -> Array:
	var who := primary_subjects(ids, state); var c := xyz(camera); var near := func(e: Dictionary) -> float: return V64.hyp(e.x - c[0], e.z - c[2])
	var rest := _shown(state).filter(func(e: Dictionary) -> bool: return not who.any(func(w: Dictionary) -> bool: return is_same(w, e)))
	if ids.is_empty(): who = JS.sorted_by(who, near)
	return _by_id_order((who + JS.sorted_by(rest, near)).slice(0, 2))
## On which side of the line from a to b a point is, seen along it: "left", "right" or "on-axis"; null when a and b stand on one spot.
static func side_of_axis(a: Dictionary, b: Dictionary, at: Variant) -> Variant:
	var p := xyz(at); var ax: float = b.x - a.x; var az: float = b.z - a.z; var l := V64.hyp(ax, az); if l < 1e-9: return null
	var off: float = (az * (p[0] - a.x) - ax * (p[2] - a.z)) / l; return "on-axis" if absf(off) < ON_AXIS else "left" if off > 0.0 else "right"
static func shot_at(state: Dictionary, frame: Variant) -> Variant:
	var shots: Array = JS.list(JS.field(state.get("shotDocument"), "shots")); var f := maxi(0, JS.round_i(float(frame)) if JS.is_num(frame) else 0); for s: Dictionary in shots: if f >= s.startFrame and f <= s.endFrame: return s
	return null
static func _is_live(shot: Dictionary, state: Dictionary) -> bool: return state.get("camera") != null and JS.same(JS.field(shot_at(state, state.get("frame", 0)), "id"), shot.id)
static func _first_framing(shot: Dictionary) -> Variant: var keys: Array = JS.list(shot.get("cameraKeys")); return JS.field(keys[0], "framing") if keys.size() else null
static func shot_camera(shot: Dictionary, state: Dictionary) -> Variant:
	if _is_live(shot, state): return {"position": state.camera.position, "lookAt": state.camera.lookAt}
	var f: Variant = _first_framing(shot); if f == null: return null
	return {"position": f.pos, "lookAt": {"x": f.pos.x - V64.sn(f.yaw) * V64.cs(f.pitch), "y": f.pos.y + V64.sn(f.pitch), "z": f.pos.z - V64.cs(f.yaw) * V64.cs(f.pitch)}}
static func _screen_of(who: Array, camera: Dictionary, shot: Dictionary, state: Dictionary, ports: Dictionary) -> Array:
	var eye := xyz(camera.position); var a := V64.sub(xyz(camera.lookAt), eye); var n := V64.ln(a); var f := V64.scale(a, 1.0 / (n if n > 0.0 else 1.0)); var flat := V64.hyp(f[0], f[2]); var film: Variant = state.get("filmback"); var aspect: Variant = JS.field(film, "aspectRatio"); var first: Variant = JS.field(_first_framing(shot), "fovDeg"); var angle: Variant = null
	if _is_live(shot, state): angle = fov_of(state.camera.focalMm, JS.field(film, "sensorId"), aspect) if JS.truthy(state.camera.get("focalMm")) else null
	elif JS.is_num(first): angle = first * PI / 180.0
	var half := tan(angle / 2.0) * (float(aspect) if JS.truthy(aspect) else 16.0 / 9.0) if angle != null and angle != 0.0 and flat > 1e-9 else 0.0
	return who.map(func(e: Dictionary) -> Dictionary:
		var b: Variant = world_bounds(e, state, ports); var p := [(b.min.x + b.max.x) / 2.0, (b.min.y + b.max.y) / 2.0, (b.min.z + b.max.z) / 2.0] if b != null else [_n(e, "x"), _n(e, "y") + 0.9, _n(e, "z")]; var d := V64.sub(p, eye); var deep := V64.dot(d, f); var out := {"id": e.id}
		if deep > 1e-9 and half != 0.0: out.x = JS.round_i((d[0] * -f[2] / flat + d[2] * f[0] / flat) / (deep * half) * 100.0) / 100.0
		out.depthM = _r3(deep); return out)
## The rule of the 180 degrees over shots of the same two: false when cameras stand on both sides, null when there is nothing to compare.
static func _axis_kept(shots: Array) -> Variant:
	var by := {}
	for s: Dictionary in shots: if s.cameraSide in ["left", "right"]: var key := "|".join(PackedStringArray(s.get("axisSubjectIds", s.subjectIds))); by[key] = by.get(key, []) + [s.cameraSide]
	var told := by.values().filter(func(v: Array) -> bool: return v.size() >= 2); return told.all(func(v: Array) -> bool: return v.all(func(x: String) -> bool: return x == v[0])) if told.size() else null
static func _spot(p: Variant) -> Dictionary: return {"x": _r3(p.x), "y": _r3(_n(p, "y")), "z": _r3(p.z)}
static func shot_facts(state: Dictionary, ports := {}, shot_ids: Variant = null, first := []) -> Dictionary:
	var cast := _shown(state).slice(0, LIMITS.subjects); var pairs := []
	for i in cast.size(): for j in range(i + 1, cast.size()): pairs.append({"a": cast[i].id, "b": cast[j].id, "distanceM": _r3(V64.hyp(cast[j].x - cast[i].x, cast[j].z - cast[i].z))})
	pairs = JS.sorted_by(pairs, func(p: Dictionary) -> float: return p.distanceM).slice(0, LIMITS.pairs)
	var all: Array = state.shotDocument.shots; var of := func(id: Variant) -> Variant: var hit := all.filter(func(s: Dictionary) -> bool: return JS.same(s.id, id)); return hit[0] if hit.size() else null
	var wanted: Array
	if shot_ids != null: wanted = shot_ids.map(of)
	else: var named := JS.sorted_by(all.filter(func(s: Dictionary) -> bool: return s.id in first), func(s: Dictionary) -> float: return first.find(s.id)); wanted = named + all.filter(func(s: Dictionary) -> bool: return not s.id in first)
	var shots := []
	for shot: Variant in wanted.filter(func(s: Variant) -> bool: return s != null).slice(0, LIMITS.shots):
		var camera: Variant = shot_camera(shot, state); if camera == null: shots.append({"shotId": shot.id, "subjectIds": [], "camera": null, "cameraSide": null, "occluders": []}); continue
		var ids: Array = JS.list(shot.get("subjectIds")); var who := primary_subjects(ids, state); var pair := axis_subjects(ids, camera.position, state); var row := {"shotId": shot.id, "subjectIds": who.map(func(c: Dictionary) -> String: return c.id)}
		if who.size() != pair.size(): row.axisSubjectIds = pair.map(func(c: Dictionary) -> String: return c.id)
		row.camera = {"position": _spot(camera.position), "lookAt": _spot(camera.lookAt)}; row.cameraSide = side_of_axis(pair[0], pair[1], camera.position) if pair.size() == 2 else null; var by := []; for e: Dictionary in who: by.append_array(occluders_of(e, camera.position, state, ports))
		row.occluders = by.slice(0, LIMITS.occluders); if who.size(): row.screen = _screen_of(who, camera, shot, state, ports)
		shots.append(row)
	return {"subjects": cast.map(func(c: Dictionary) -> Dictionary: return {"id": c.id, "position": _spot(c), "yawDeg": _r3(_n(c, "rot"))}), "pairs": pairs, "shots": shots, "axisConsistent": _axis_kept(shots)}

# ------------------------------------------- what holds up, what stands in ---

## {character id: {thing id: true}} of what an installed take moves from its first frame on.
static func _take_moves(takes: Variant) -> Dictionary:
	var by := {}
	for who: Variant in JS.dict(takes):
		var take: Variant = JS.field(takes[who], "motion"); if JS.field(take, "schema") != "cozyclay.take.v3": continue
		var moved := {}; var asked: Dictionary = JS.dict(JS.field(take.get("spec"), "objects")); var tracks: Dictionary = JS.dict(take.get("objects"))
		for id: String in asked: var e: Variant = asked[id]; if JS.truthy(e) and Carried.moves_record(e) and not (Carried.is_carried(e) and _n(e, "grab") > 0.0): moved[id] = true
		for id: String in tracks: var t: Variant = tracks[id]; if JS.has_field(t, "pos") and not (JS.has_field(t, "hold") and not JS.truthy(t.hold[0])): moved[id] = true
		by[who] = moved
	return by
static func _index(state: Dictionary) -> Dictionary:
	var out := {}; for o: Dictionary in state.objects: out[o.id] = o
	return out
## The thing, the one it is under, ... up to the topmost.
static func _chain(id: Variant, things: Dictionary) -> Array:
	var out := []; var o: Variant = things.get(id)
	while o != null and not out.any(func(e: Dictionary) -> bool: return is_same(e, o)): out.append(o); o = things.get(o.parent) if JS.truthy(o.get("parent")) else null
	return out
static func _placers(e: Dictionary, things: Dictionary, moves: Dictionary) -> Dictionary:
	if not _is_thing(e): return {e.id: true}
	var chain := _chain(e.id, things); var out := {}; for o: Dictionary in chain: if JS.has_field(o.get("attach"), "characterId"): out[o.attach.characterId] = true
	for who: Variant in moves: if chain.any(func(o: Dictionary) -> bool: return moves[who].has(o.id)): out[who] = true
	return out
## True when one person places both: he and what he holds, or two things one take moves. How they touch is that take's matter.
static func placed_together(a: Dictionary, b: Dictionary, state: Dictionary, takes: Variant = null) -> bool:
	var things := _index(state); var moves := _take_moves(takes); var of := _placers(a, things, moves); return _placers(b, things, moves).keys().any(func(id: Variant) -> bool: return of.has(id))
static func _root_of(id: Variant, state: Dictionary) -> Variant:
	var things := _index(state); var seen := {}; var now: Variant = things.get(id)
	while now != null and JS.truthy(now.get("parent")) and not seen.has(now.id): seen[now.id] = true; now = things.get(now.parent, now)
	return id if now == null else now.id
static func _piece(e: Dictionary, g: Dictionary, state: Dictionary, ports: Dictionary) -> Dictionary: return {"body": body_of(e, state, ports)} if _is_thing(e) else {"points": g.body, "bones": g.bones, "radii": g.radii}
static func _boxes_cross(a: Dictionary, b: Dictionary) -> float:
	var d := AXES.map(func(k: String) -> float: return minf(a[k].max, b[k].max) - maxf(a[k].min, b[k].min)); return minf(d[0], d[2]) if d.all(func(v: float) -> bool: return v > 1e-8) else 0.0
## What stands in this one: [{id, bounds, of, depth}]; null while nobody knows where they are.
static func overlaps(e: Dictionary, state: Dictionary, ports: Dictionary) -> Variant:
	var g := geometry(e, state, ports); if g.is_empty(): return null
	var own := _aabb(g.corners); var mine := _piece(e, g, state, ports); var root: Variant = _root_of(e.id, state); var out := []
	for o: Dictionary in _all(state):
		if o.id == e.id or JS.same(JS.field(o.get("attach"), "characterId"), e.id) or JS.same(JS.field(e.get("attach"), "characterId"), o.id) or hidden(o, state) or JS.same(_root_of(o.id, state), root) or placed_together(e, o, state, ports.get("takes")): continue
		var theirs := geometry(o, state, ports); if theirs.is_empty(): return null
		var box := _aabb(theirs.corners); var depth := _boxes_cross(own, box); if depth <= 1e-8: continue
		var real: Variant = Solid.between(mine, _piece(o, theirs, state, ports), own, box); if real == null or real != 0.0: out.append({"id": o.id, "bounds": box, "of": e.id, "depth": depth})
	return out

static func _solid_thing(o: Dictionary, state: Dictionary) -> bool: return not Things.is_empty(o) and o.renderer != Things.EFFECT and not hidden(o, state)
static func _union(boxes: Array) -> Variant:
	if boxes.is_empty(): return null
	var out := {"min": {}, "max": {}}; for a: String in AXES: out.min[a] = boxes.map(func(b: Dictionary) -> float: return b.min[a]).min(); out.max[a] = boxes.map(func(b: Dictionary) -> float: return b.max[a]).max()
	return out
## How far each of them hangs over what is under it: {supportGapM: {id: metres}, unsupportedIds}. A group counts once, by its topmost thing.
static func support_gaps(ids: Array, state: Dictionary, ports: Dictionary) -> Dictionary:
	var things := _index(state); var moved := {}; for m: Dictionary in _take_moves(ports.get("takes")).values(): moved.merge(m)
	var top_of := func(id: Variant) -> Variant: var c := _chain(id, things); return c[-1].id if c.size() else null
	var free := func(o: Dictionary) -> bool: return _chain(o.id, things).all(func(c: Dictionary) -> bool: return c.get("attach") == null and c.get("path") == null and not moved.has(c.id))
	var units := []; for id: Variant in ids: if things.has(id) and not top_of.call(id) in units: units.append(top_of.call(id))
	var boxes := {}; for o: Dictionary in state.objects: if _solid_thing(o, state): var b: Variant = world_bounds(o, state, ports); if b != null: boxes[o.id] = b
	var gaps := {}; var floor_y := _n(state, "floorY")
	for root: String in units:
		var own: Variant = _union(([things[root]] + Things.descendants(state.objects, root)).filter(func(o: Dictionary) -> bool: return boxes.has(o.id) and free.call(o)).map(func(o: Dictionary) -> Dictionary: return boxes[o.id])); if own == null: continue
		var middle: float = (own.min.y + own.max.y) / 2.0; var region := {"min": [own.min.x + EDGE, floor_y - 1.0, own.min.z + EDGE], "max": [own.max.x - EDGE, middle, own.max.z - EDGE]}; var top := floor_y
		for id: String in boxes:
			var b: Dictionary = boxes[id]; if top_of.call(id) == root or b.min.y >= middle or minf(own.max.x, b.max.x) - maxf(own.min.x, b.min.x) <= 1e-6 or minf(own.max.z, b.max.z) - maxf(own.min.z, b.min.z) <= 1e-6: continue
			var body: Variant = body_of(things[id], state, ports)
			var t: Variant = Solid.top_in(body, region) if body != null else b.max.y if b.max.y <= middle else null
			if t != null and (body == null or t < middle - 1e-6): top = maxf(top, t)       # reaching above the middle: beside or around it, not under it
		gaps[root] = JS.parse_number(JS.fixed(maxf(0.0, own.min.y - top), 4))
	return {"supportGapM": gaps, "unsupportedIds": gaps.keys().filter(func(id: String) -> bool: return gaps[id] > UNSUPPORTED)}
## What is told after things were put somewhere: what stands in what, and what hangs in the air.
static func placement_checks(ids: Array, state: Dictionary, ports: Dictionary) -> Dictionary:
	var rows := []
	for id: Variant in ids:
		var e: Variant = by_id(state, id); if e == null: continue
		var r: Variant = overlaps(e, state, ports); if r == null: return _no("TARGET_NOT_READY", "Its evaluated bounds are not available yet (a body or model still loading); wait a moment and send the same command again.")
		rows.append_array(r)
	var named := []; var most := 0.0; for r: Dictionary in rows: most = maxf(most, r.depth); if not r.id in named: named.append(r.id)
	return {"coverage": "same-frame-world-AABB-proxies", "overlapIds": named.slice(0, 100), "maximumFootprintOverlapM": most}.merged(support_gaps(ids, state, ports))
## A thing that stands on the deck itself is lifted by 3 mm, or its underside would flicker against the floor. bottom: its lowest height; null: not lifted.
static func lift_off_deck(o: Dictionary, on_deck: bool, bottom: float, deck := 0.0) -> Variant:
	var may: bool = on_deck and _is_thing(o) and o.get("attach") == null and o.get("path") == null and not Things.is_empty(o) and o.renderer != Things.EFFECT; return o.y + deck + DECK_LIFT - bottom if may and absf(bottom - deck) <= DECK_SNAP else null
static func lift_warnings(ids: Array, name: Callable) -> Array:
	if ids.is_empty(): return []
	var out := {"code": "FLOOR_LIFT"}; if ids.size() == 1: out.id = ids[0]
	else: out.count = ids.size()
	out.message = ("%s lifted 3 mm off the deck so its bottom face does not flicker against the floor" % (name.call(ids[0]) if ids.size() == 1 else "%d objects" % ids.size())).left(120); return [out]

# --------------------------------------------------------------- the rows ---

static func _landing(b: Dictionary, camera: Dictionary, fov: float, aspect: float) -> Dictionary:
	var r := project(_corners(b), camera, fov, aspect); if r.checks.behindCamera: return {"share": 0.0, "height": 0.0, "x": 0.0}
	var s: Dictionary = r.screenBounds; var span := func(a: Dictionary) -> float: return maxf(0.0, minf(a.max, 1.0) - maxf(a.min, -1.0))
	var w: float = s.x.max - s.x.min; var h: float = s.y.max - s.y.min
	var share: float = span.call(s.x) * span.call(s.y) / (w * h) if w > 0.0 and h > 0.0 else 0.0; return {"share": 0.0 if share < LEAST_SEEN else minf(1.0, share), "height": h / 2.0, "x": (maxf(s.x.min, -1.0) + minf(s.x.max, 1.0)) / 2.0}
## The ids of all the camera sees any of, or null without a camera.
static func in_view(state: Dictionary, ports: Dictionary) -> Variant:
	if not has_camera(state): return null
	var fov := fov_of(state.camera.focalMm, state.filmback.sensorId, state.filmback.aspectRatio); var out := []
	for e: Dictionary in state.characters + state.objects: if not hidden(e, state): var b: Variant = world_bounds(e, state, ports); if b != null and _landing(b, state.camera, fov, state.filmback.aspectRatio).share > 0.0: out.append(e.id)
	return out
static func _box_gap(a: Dictionary, b: Dictionary) -> float: var d := AXES.map(func(k: String) -> float: return maxf(0.0, maxf(a.min[k] - b.max[k], b.min[k] - a.max[k]))); return sqrt(d[0] * d[0] + d[1] * d[1] + d[2] * d[2])
static func _left_out(list: Array, key: String) -> Dictionary: return {key: list.size() - LISTED} if list.size() > LISTED else {}
## What stands on, hides, is near or beside what, in rows a reader takes in at a glance, the most telling first.
static func relations(state: Dictionary, ports: Dictionary) -> Dictionary:
	var row := func(e: Dictionary, person: bool) -> Variant: var b: Variant = world_bounds(e, state, ports); return null if b == null else {"id": e.id, "label": "%s#%s" % [name_of(e) if person else str(e.name) if JS.truthy(e.get("name")) else "object", e.id], "box": {"min": b.min, "max": b.max}, "full": b, "entity": e, "person": person}
	var got := func(v: Variant) -> bool: return v != null
	var people: Array = _shown(state).map(func(c: Dictionary) -> Variant: return row.call(c, true)).filter(got)
	var things: Array = state.objects.filter(func(o: Dictionary) -> bool: return not Things.is_empty(o) and not hidden(o, state)).map(func(o: Dictionary) -> Variant: return row.call(o, false)).filter(got); var all := people + things
	var hides := []; var framed := []; var support := []; var side := []; var near := []; var seen := {}
	for a: Dictionary in all:
		var under: Variant = null
		for b: Dictionary in things: if b.id != a.id and a.box.min.x < b.box.max.x and b.box.min.x < a.box.max.x and a.box.min.z < b.box.max.z and b.box.min.z < a.box.max.z and absf(a.box.min.y - b.box.max.y) <= SUPPORT and (under == null or b.box.max.y > under.box.max.y): under = b
		if under != null and a.box.min.y > SUPPORT: support.append("%s ON %s" % [a.label, under.label])
	for c: Dictionary in people:
		for o: Dictionary in all:
			if is_same(o, c): continue
			var pair := [o.id, c.id]; pair.sort(); var key := "|".join(PackedStringArray(pair)); if seen.has(key): continue
			seen[key] = true; var d := _box_gap(o.box, c.box); if d < NEAR: near.append([d, "%s NEAR %s %sm" % [o.label, c.label, JS.num(_r2(d))]])
	var camera: Variant = null
	if has_camera(state):
		var aspect: float = state.filmback.aspectRatio; var fov := fov_of(state.camera.focalMm, state.filmback.sensorId, aspect); var land := {}; for a: Dictionary in all: land[a.id] = _landing(a.box, state.camera, fov, aspect)
		var ids := all.map(func(a: Dictionary) -> String: return a.id); var inside := ids.filter(func(id: String) -> bool: return land[id].share > 0.0); var outside := ids.filter(func(id: String) -> bool: return land[id].share == 0.0)
		camera = {"position": state.camera.position, "lookAt": state.camera.lookAt, "focalMm": state.camera.focalMm, "inFrame": inside.slice(0, LISTED), "outOfFrame": outside.slice(0, LISTED)}.merged(_left_out(inside, "inFrameLeftOut")).merged(_left_out(outside, "outOfFrameLeftOut"))
		for c: Dictionary in people:
			var at: Dictionary = land[c.id]; framed.append("%s IN_FRAME %s height %s" % [c.label, JS.fixed(at.share, 2), JS.fixed(at.height, 2)] if at.share > 0.0 else "%s OUT_OF_FRAME" % c.label); var occ := occlusion_of(c.entity, state.camera.position, state, ports, c.full)
			for by: Dictionary in occ.by: for o: Dictionary in things: if o.id == by.id and by.share >= LEAST_HIDDEN: hides.append([by.share, "%s %s %s %d%%" % [c.label, "OCCLUDED_BY" if occ.hidden else "PARTLY_BEHIND", o.label, JS.round_i(100.0 * by.share)]]); break
			if at.share == 0.0: continue
			for o: Dictionary in all: var other: Dictionary = land[o.id]; if not is_same(o, c) and other.share != 0.0 and absf(other.x - at.x) >= SIDE: side.append("%s %s %s" % [o.label, "LEFT_OF" if other.x < at.x else "RIGHT_OF", c.label])
	var text := func(r: Array) -> String: return r[1]
	var rows: Array = JS.sorted_by(hides, func(r: Array) -> float: return -r[0]).map(text) + framed + support + JS.sorted_by(near, func(r: Array) -> float: return r[0]).map(text) + side
	var out := {"relations": rows.slice(0, ROWS)}; if rows.size() > ROWS: out.truncated = rows.size() - ROWS
	out.characters = people.slice(0, LISTED).map(func(c: Dictionary) -> Dictionary: return {"id": c.id, "bounds": c.box}); out.merge(_left_out(people, "charactersLeftOut")); out.entityIds = all.map(func(a: Dictionary) -> String: return a.id); out.camera = camera; return out
