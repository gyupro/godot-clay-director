extends RefCounted
## What the drawn lights do to somebody, and how bright a finished frame is: which lamp reaches how much of him, from which side, what stands in its way, why it does not
## reach him; how bright the picture, each body and what is behind it are, and what is too dark to read.
## Ported from CozyClay 3.3.10: src/stage-light-facts.js, src/studio-lighting-check.js.   License: AGPL-3.0-or-later (godot_clay).
## lamps (of()): [{id, type "point" | "spot" | "directional", at, aim (a unit, not for a point), intensity, end (m, 0: nowhere), angle (radians), casts,
## shadow {near, far} for a point, {view (16 numbers, world to light), near, far, left, right, bottom, top or wide (the tangent of half its angle)}}].
## bodies (bodies_of()): [{owner: id or "", tree: tri_tree.gd in the world, casts, seen, takes (shadows), front (one-sided)}].
## view: {lens: facts.gd lens_of(), near, width, height}. image: {data: bytes, four a pixel, rows from the bottom up, width, height}.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Tree3 := preload("res://addons/godot_clay/stage/tri_tree.gd")
const Facts := preload("res://addons/godot_clay/stage/facts.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Light := preload("res://addons/godot_clay/stage/stage_light.gd")
const Fit := preload("res://addons/godot_clay/stage/shadow_fit.gd")
const Lights := preload("res://addons/godot_clay/stage/build/lights.gd")
const MOST := 8
const FRONT := 60.0
const BACK := 120.0
const LEVEL := 0.25881904510252074        # the sine of 15 degrees
const MASK_RADIUS := 0.015
const SHORT_BONE := 0.05
const TRIM := 0.25
const FEWEST := 40
const CLIP := 254
const CRUSH := 3
const AROUND := 0.25
const FLOOR := {"frame": 43.0, "body": 18.6}

static func _round(v: float, digits := 2) -> float: return JS.parse_number(JS.fixed(v, digits))
## A 0..255 brightness as a video has it: 16 black, 235 white.
static func video(luma: float) -> float: return _round(16.0 + 219.0 * luma / 255.0, 1)

# ---------------------------------------------------------------- one lamp ---

## Whose body the line from o along the unit d crosses first within far: its id, "set" for one of nobody's, "" for none. own: whose bodies do not count.
static func first_hit(bodies: Array, own: Variant, o: Array, d: Array, far: float) -> String:
	if not far > 0.0: return ""
	var best := far; var who := ""
	for b: Dictionary in bodies:
		if JS.same(b.owner, own): continue
		var t: float = b.tree.first(o, d, best, b.front); if t >= 0.0 and (t < best or who == ""): best = t; who = b.owner if b.owner != "" else "set"
	return who
static func _in_map(lamp: Dictionary, p: Array) -> bool:
	var s: Dictionary = lamp.shadow; if lamp.type == "point": var d := V64.dist(p, lamp.at); return d > s.near and d < s.far
	var q := M4.at(s.view, p); var deep: float = -q[2]; if deep < s.near or deep > s.far: return false
	if s.has("wide"): return absf(q[0]) <= s.wide * deep and absf(q[1]) <= s.wide * deep
	return q[0] >= s.left and q[0] <= s.right and q[1] >= s.bottom and q[1] <= s.top
static func side_of(to_lamp: Array, to_camera: Array, right: Array) -> String:
	var angle := acos(clampf(V64.dot(to_lamp, to_camera), -1.0, 1.0)) * 180.0 / PI; var across := V64.dot(to_lamp, right); var words := ["front" if angle < FRONT else "back" if angle > BACK else "side"]
	if absf(across) > LEVEL: words.append("right" if across > 0.0 else "left")
	if absf(to_lamp[1]) > LEVEL: words.append("above" if to_lamp[1] > 0.0 else "below")
	return "-".join(PackedStringArray(words))
static func lamp_on(lamp: Dictionary, points: Array, centre: Array, to_camera: Array, right: Array, casters: Array, own: Variant, takes: bool) -> Dictionary:
	var sun: bool = lamp.type == "directional"; var missed := {"range": 0, "cone": 0, "shadow": 0}; var by := {}; var lit := 0
	for p: Array in points if lamp.intensity > 0.0 else []:
		var to: Array = V64.scale(lamp.aim, -1.0) if sun else V64.sub(lamp.at, p); var d := V64.ln(to)
		if lamp.end > 0.0 and d >= lamp.end: missed.range += 1; continue
		if lamp.type == "spot" and V64.dot(V64.scale(V64.sub(p, lamp.at), 1.0 / d), lamp.aim) <= cos(lamp.angle): missed.cone += 1; continue
		if lamp.casts and takes and _in_map(lamp, p):
			var hit := first_hit(casters, own, p, V64.scale(to, 1.0 / d), V64.dot(V64.sub(lamp.at, p), to) if sun else d)      # a sun's map starts at the plane through it
			if hit != "": missed.shadow += 1; by[hit] = by.get(hit, 0) + 1; continue
		lit += 1
	var way: Array = V64.scale(lamp.aim, -1.0) if sun else V64.unit(V64.sub(lamp.at, centre)); var row := {"id": lamp.id, "type": lamp.type, "reach": _round(float(lit) / points.size()), "side": side_of(way, to_camera, right)}
	if not sun: row.distanceM = _round(V64.dist(lamp.at, centre))
	if lamp.end > 0.0: row.endsAtM = _round(lamp.end)
	if missed.shadow: row.shadow = {"share": _round(float(missed.shadow) / (points.size() - missed.range - missed.cone)), "by": JS.sorted_by(by.keys(), func(k: String) -> float: return -by[k])}
	if lit == 0:
		row.why = "off"; if lamp.intensity > 0.0: row.why = "range"; for k: String in ["cone", "shadow"]: if missed[k] > missed[row.why]: row.why = k
	return row

# ------------------------------------------------------- pixels of a body ---

## One per pixel (rows from the bottom up): a thin line along each bone whose two ends the camera sees.
static func body_mask(bones: Array, points: Array, view: Dictionary, seen: Array, own: Variant = null) -> PackedByteArray:
	var w: int = view.width; var h: int = view.height; var out := PackedByteArray(); out.resize(w * h); var lens: Dictionary = view.lens; var focal: float = h / 2.0 / lens.up; var at := []
	for raw: Variant in points:
		var p := Facts.xyz(raw); var d := V64.sub(p, lens.eye); var deep := -V64.dot(d, lens.z); var far := V64.ln(d)
		if deep <= view.near or first_hit(seen, own, lens.eye, V64.scale(d, 1.0 / far), far) != "": at.append(null); continue
		var q := Facts.screen(lens, p); at.append([(q[0] + 1.0) / 2.0 * w, (q[1] + 1.0) / 2.0 * h, maxf(1.0, MASK_RADIUS * focal / deep), p])
	for e: Array in bones:
		var a: Variant = at[int(e[0])] if e[0] >= 0 and e[0] < at.size() else null; var b: Variant = at[int(e[1])] if e[1] >= 0 and e[1] < at.size() else null; if a == null or b == null or V64.dist(a[3], b[3]) < SHORT_BONE: continue
		var r: float = minf(a[2], b[2]); var dx: float = b[0] - a[0]; var dy: float = b[1] - a[1]; var span := dx * dx + dy * dy; if not span > 0.0: continue
		for y in range(maxi(0, floori(minf(a[1], b[1]) - r)), mini(h - 1, ceili(maxf(a[1], b[1]) + r)) + 1):
			for x in range(maxi(0, floori(minf(a[0], b[0]) - r)), mini(w - 1, ceili(maxf(a[0], b[0]) + r)) + 1):
				var px: float = x + 0.5 - a[0]; var py: float = y + 0.5 - a[1]; var t := (px * dx + py * dy) / span
				if t >= TRIM and t <= 1.0 - TRIM and V64.hyp(px - t * dx, py - t * dy) <= r: out[y * w + x] = 1
	return out
static func _luma(data: PackedByteArray, i: int) -> float: return 0.2126 * data[i] + 0.7152 * data[i + 1] + 0.0722 * data[i + 2]
## The brightness of the mask's pixels, sorted; empty when too few of the body are seen.
static func _lumas(image: Dictionary, mask: PackedByteArray) -> PackedFloat64Array:
	var out := PackedFloat64Array(); for i in mask.size(): if mask[i]: out.append(_luma(image.data, i * 4))
	if out.size() < FEWEST: return PackedFloat64Array()
	out.sort(); return out
static func _lit_to_shade(l: PackedFloat64Array) -> float:
	var n := l.size() / 4; var hi := 0.0; var lo := 0.0; for i in n: hi += l[l.size() - n + i]; lo += l[i]
	return _round(maxf(1.0, hi / n) / maxf(1.0, lo / n), 1)

# ------------------------------------------------------------- everybody ---

## {subjects: {id: {litToShade, luma?, lights, moreLights?}}, notDrawn?, aimNotFound?}. subjects: [{subject: a record, bounds: as the bounds port gives them}].
static func of(lamps: Array, bodies: Array, subjects: Array, view: Dictionary, image: Dictionary, state: Dictionary, ports: Dictionary) -> Dictionary:
	var drawn := lamps.map(func(l: Dictionary) -> String: return l.id); var dark: Array = state.objects.filter(func(o: Dictionary) -> bool: return o.get("renderer") == "light" and not o.id in drawn).map(func(o: Dictionary) -> String: return o.id)
	var lost := lamps.filter(func(l: Dictionary) -> bool: return l.get("found", true) == false).map(func(l: Dictionary) -> String: return l.id); var casters := bodies.filter(func(b: Dictionary) -> bool: return b.casts); var seen := bodies.filter(func(b: Dictionary) -> bool: return b.seen); var facts := {}
	for s: Dictionary in subjects:
		if s.bounds == null: continue
		var b: Dictionary = s.bounds; var id: String = s.subject.id; var points := Facts.body_points(s.subject, state, ports, b); var centre := [(b.min.x + b.max.x) / 2.0, (b.min.y + b.max.y) / 2.0, (b.min.z + b.max.z) / 2.0]
		var takes := seen.any(func(m: Dictionary) -> bool: return m.takes and m.owner == id); var to_camera := V64.unit(V64.sub(view.lens.eye, centre)); var rows := JS.sorted_by(lamps.map(func(l: Dictionary) -> Dictionary: return lamp_on(l, points, centre, to_camera, view.lens.x, casters, id, takes)), func(r: Dictionary) -> float: return -r.reach)
		var lumas := _lumas(image, body_mask(b.bones, b.points, view, seen, id)) if JS.list(b.get("bones")).size() else PackedFloat64Array(); var row := {"litToShade": _lit_to_shade(lumas) if lumas.size() else null}
		if lumas.size(): row.luma = video(lumas[lumas.size() / 2])
		row.lights = rows.slice(0, MOST); if rows.size() > MOST: row.moreLights = rows.size() - MOST
		facts[id] = row
	var out := {"subjects": facts}; if dark.size(): out.notDrawn = dark
	if lost.size(): out.aimNotFound = lost
	return out

# -------------------------------------------------------------- the frame ---

static func _share(histogram: PackedInt32Array, count: int, share: float) -> float:
	var seen := 0; for bin in 256: seen += histogram[bin]; if seen >= share * count: return bin / 255.0
	return 1.0
static func _behind(image: Dictionary, b: Dictionary) -> Dictionary:
	var pad := maxi(1, JS.round_i(AROUND * maxf(b.x1 - b.x0 + 1, b.y1 - b.y0 + 1))); var histogram := PackedInt32Array(); histogram.resize(256); var count := 0; var w: int = image.width
	for y in range(maxi(0, b.y0 - pad), mini(image.height - 1, b.y1 + pad) + 1):
		for x in range(maxi(0, b.x0 - pad), mini(w - 1, b.x1 + pad) + 1):
			if x >= b.x0 and x <= b.x1 and y >= b.y0 and y <= b.y1: continue
			histogram[mini(255, JS.round_i(_luma(image.data, (y * w + x) * 4)))] += 1; count += 1
	return {"around": video(_share(histogram, count, 0.5) * 255.0)} if count else {}
## How a frame is exposed, and each box of it: {id, x0, y0, x1, y1} in pixels, y up, or {id} alone for somebody out of the picture.
static func frame_lighting(image: Dictionary, boxes := []) -> Dictionary:
	var data: PackedByteArray = image.data; var w: int = image.width; var pixels: int = w * image.height; var sum := 0.0; var clipped := 0; var crushed := 0
	for i in range(0, pixels * 4, 4):
		var r := data[i]; var g := data[i + 1]; var b := data[i + 2]; sum += 0.2126 * r + 0.7152 * g + 0.0722 * b; var high := maxi(r, maxi(g, b))
		if high >= CLIP: clipped += 1
		elif high <= CRUSH: crushed += 1
	var rows := []
	for b: Dictionary in boxes:
		if not b.has("x0") or b.x1 < b.x0 or b.y1 < b.y0: rows.append({"id": b.id, "meanLuma": null, "contrast": null}); continue
		var histogram := PackedInt32Array(); histogram.resize(256); var total := 0.0; var count := 0
		for y in range(b.y0, b.y1 + 1): for x in range(b.x0, b.x1 + 1): var luma := _luma(data, (y * w + x) * 4); histogram[mini(255, JS.round_i(luma))] += 1; total += luma; count += 1
		rows.append({"id": b.id, "meanLuma": _round(total / count / 255.0, 3), "contrast": _round(_share(histogram, count, 0.95) - _share(histogram, count, 0.05), 3)}.merged(_behind(image, b)))
	return {"meanLuma": _round(sum / pixels / 255.0, 3), "frameLuma": video(sum / pixels), "clippedPct": _round(100.0 * clipped / pixels, 1), "crushedPct": _round(100.0 * crushed / pixels, 1), "subjects": rows}
## What is too dark to read, or null.
static func under_floor(measured: Dictionary) -> Variant:
	var dark: Array = measured.subjects.filter(func(r: Dictionary) -> bool: return r.get("luma") != null and r.luma <= FLOOR.body).map(func(r: Dictionary) -> Dictionary: return {"id": r.id, "luma": r.luma}.merged({"around": r.around} if r.get("around") != null else {}))
	var frame: bool = measured.frameLuma < FLOOR.frame; if not frame and dark.is_empty(): return null
	var out := {"floor": FLOOR}; if frame: out.frameLuma = measured.frameLuma
	if dark.size(): out.subjects = dark
	return out
static func shot_lens(state: Dictionary, width: int, height: int) -> Dictionary: return Facts.lens_of(state.camera, Facts.fov_of(state.camera.focalMm, state.filmback.sensorId, float(width) / height), float(width) / height, false)
## A box of the world as pixels of the shot's picture; {} off screen.
static func pixel_box(b: Dictionary, state: Dictionary, w: int, h: int) -> Dictionary:
	var lens := shot_lens(state, w, h); var ahead := V64.sub(Facts.xyz(state.camera.lookAt), lens.eye); var on := Facts._corners(b).filter(func(p: Array) -> bool: return V64.dot(V64.sub(p, lens.eye), ahead) > 0.0).map(func(p: Array) -> Array: return Facts.screen(lens, p)); if on.is_empty(): return {}
	var span := Facts._aabb(on); var px := func(v: float, size: int) -> int: return JS.round_i((v + 1.0) / 2.0 * size)
	var out := {"x0": maxi(0, px.call(span.x.min, w)), "x1": mini(w - 1, px.call(span.x.max, w) - 1), "y0": maxi(0, px.call(span.y.min, h)), "y1": mini(h - 1, px.call(span.y.max, h) - 1)}; return out if out.x1 >= out.x0 and out.y1 >= out.y0 else {}
## The whole check of a shot's frame. ports.render: func(frame) -> image, or {error: words}; ports.drawn: func() -> {lamps, bodies} as that frame was drawn (left out: no word about lamps).
static func checks(ids: Array, state: Dictionary, ports: Dictionary) -> Dictionary:
	if not ports.get("render") is Callable: return Facts._no("CAPABILITY_MISSING", "This editor cannot render the shot frame.")
	if state.get("camera") == null or not Facts._n(state.camera, "focalMm") > 0.0: return Facts._no("TARGET_NOT_READY", "The shot camera must be available.")
	var who: Array = state.characters.filter(func(c: Dictionary) -> bool: return c.id in ids); if who.is_empty(): who = state.characters.filter(func(c: Dictionary) -> bool: return not JS.truthy(c.get("hidden")))
	var image: Dictionary = ports.render.call(state.frame); if image.has("error"): return Facts._no("TARGET_NOT_READY", "The shot frame could not be rendered: %s" % image.error)
	var w: int = image.width; var h: int = image.height; var told := {}
	if ports.get("drawn") is Callable:
		var d: Dictionary = ports.drawn.call(); var subjects := who.filter(func(c: Dictionary) -> bool: return not JS.truthy(c.get("hidden"))).map(func(c: Dictionary) -> Dictionary: return {"subject": c, "bounds": ports.bounds.call(c, state)}); told = of(d.lamps, d.bodies, subjects, {"lens": shot_lens(state, w, h), "near": 0.01, "width": w, "height": h}, image, state, ports)
	var boxes := who.map(func(c: Dictionary) -> Dictionary: var b: Variant = Facts.world_bounds(c, state, ports); return {"id": c.id}.merged(pixel_box(b, state, w, h) if b != null and not JS.truthy(c.get("hidden")) else {})); var measured := frame_lighting(image, boxes)
	if told.has("subjects"): measured.subjects = measured.subjects.map(func(r: Dictionary) -> Dictionary: return r.merged(told.subjects.get(r.id, {}), true))
	var out := {"coverage": "rendered-shot-frame", "frame": state.frame}.merged(measured); var under: Variant = under_floor(measured); if under != null: out.underFloor = under
	if told.has("notDrawn"): out.lightsNotDrawn = told.notDrawn
	if told.has("aimNotFound"): out.aimNotFound = told.aimNotFound
	var l := Light.lighting(JS.field(state.get("stage"), "lighting")); out.look = {"preset": l.preset, "envLight": l.envLight, "ao": l.ao}; if JS.truthy(l.get("hdr")): out.look.merge({"hdr": l.hdr, "hdrLoaded": ports.get("hdr_loaded", false), "hdrRotation": l.hdrRotation, "hdrIntensity": l.hdrIntensity, "hdrBackground": l.hdrBackground})
	return out

# ------------------------------------------------------- from a built stage ---

static func _frustum(from: Array, to: Array, more: Dictionary) -> Dictionary: return {"view": Fit.view_of(from, to)}.merged(more)
## The lamps a stage draws on a frame, the key first. key: stage_light.gd key_light(); key_box: shadow_fit.gd fit() of this camera, or {}.
static func lamps_of(objects: Array, key: Dictionary, key_box: Dictionary, frame: float, take := {}, people := {}) -> Array:
	var from := [key.x, key.y, key.z]; var out := [{"id": "key", "type": "directional", "at": from, "aim": V64.unit(V64.scale(from, -1.0)), "intensity": key.intensity, "end": 0.0, "casts": key_box.size() > 0, "shadow": _frustum(from, [0.0, 0.0, 0.0], key_box)}]
	var things := Lights.Travel.by_id(objects); var which := Lights.pick(objects)
	for id: String in which.drawn:
		var o: Dictionary = things[id]; if Things.is_hidden(o, objects) or not Lights.Travel.shown(id, frame, take, things): continue
		var at := Lights.Nodes.world(things, o, frame, take, people); var aim: Array = Lights.middle(things, o.light.aim.id, frame, take, people) if JS.has_field(o.light.aim, "id") else []; var n := Lights.numbers(o, frame, take, at, aim); var stands := at.slice(12, 15)
		var row := {"id": id, "type": n.type, "at": stands, "intensity": n.intensity, "end": n.get("distance", 0.0), "casts": n.has("shadow") and id in which.shadows, "found": n.get("found", true)}
		if n.has("target"): row.aim = V64.unit(V64.sub(n.target, stands))
		if n.type == "spot": row.angle = n.angle
		if row.casts: row.shadow = n.shadow if n.type == "point" else _frustum(stands, n.target, {"near": n.shadow.near, "far": n.shadow.far}.merged({"wide": tan(n.angle)} if n.type == "spot" else {"left": -n.shadow.half, "right": n.shadow.half, "bottom": -n.shadow.half, "top": n.shadow.half}))
		out.append(row)
	return out
static func _owner(n: Node) -> String:
	while n != null:
		if n.has_meta("clay_id"): return str(n.get_meta("clay_id"))
		n = n.get_parent()
	return ""
static func _one_sided(m: Material) -> bool: return m.cull_mode == BaseMaterial3D.CULL_BACK if m is BaseMaterial3D else not (m is ShaderMaterial and m.shader != null and "#define CLAY_DOUBLE_SIDED" in m.shader.code)
## Every body drawn under `root` as it stands now, a skinned one in its pose. Triangles are turned to three.js's way round, whose front is the other.
static func bodies_of(root: Node) -> Array:
	var out := []
	for n: Node in root.find_children("*", "GeometryInstance3D", true, false):
		if not n.is_visible_in_tree() or n.name == &"Frame" or n.name == &"Halo": continue
		var spots: Array = [n.global_transform]; var mesh: Mesh = null
		if n is MeshInstance3D: mesh = n.bake_mesh_from_current_skeleton_pose() if n.skin != null and n.get_node_or_null(n.skeleton) is Skeleton3D else n.mesh
		elif n is MultiMeshInstance3D and n.multimesh != null: mesh = n.multimesh.mesh; spots = range(n.multimesh.instance_count).map(func(i: int) -> Transform3D: return n.global_transform * n.multimesh.get_instance_transform(i))
		if mesh == null: continue
		for s in mesh.get_surface_count():
			var a := mesh.surface_get_arrays(s); var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(pos.size())); var tri := PackedFloat32Array()
			for t: Transform3D in spots: for i in range(0, idx.size() - 2, 3): for k: int in [0, 2, 1]: var p := t * pos[idx[i + k]]; tri.append(p.x); tri.append(p.y); tri.append(p.z)
			var m: Material = n.material_override; if m == null: m = n.get_active_material(s) if n is MeshInstance3D else mesh.surface_get_material(s)
			out.append({"owner": _owner(n), "tree": Tree3.new(tri), "casts": n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "seen": n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "takes": true, "front": _one_sided(m)})
	return out
