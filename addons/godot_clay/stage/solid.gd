extends RefCounted
## The solid a thing is, as it is drawn: does it hide a point from an eye, how deep does a point lie in it, how high does it reach inside a region; and how deep
## two things, or a thing and somebody, stand in each other. A box is mostly air for a stair, a table, an arch or a bench.
## Ported from CozyClay 3.3.10: src/solid-shape.js, src/solid-contact.js.   License: AGPL-3.0-or-later (godot_clay).
## A place is {pos: [x, y, z] of the middle of the underside, R: three rows of the turn, half: [x, y, z]}; everything is counted in 64 bits.
## models: {asset id: a model file, its bytes or its scene}, as stage/build/assets.gd takes them. A model that is not there is its box.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Look := preload("res://addons/godot_clay/stage/thing_look.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Travel := preload("res://addons/godot_clay/stage/travel.gd")
const Recipe := preload("res://addons/godot_clay/stage/recipe.gd")
const Tree3 := preload("res://addons/godot_clay/stage/tri_tree.gd")
const Shapes := preload("res://addons/godot_clay/stage/build/shapes.gd")
const SculptNode := preload("res://addons/godot_clay/stage/build/sculpt_node.gd")
const Assets := preload("res://addons/godot_clay/stage/build/assets.gd")
const Files := preload("res://addons/godot_clay/stage/model_file.gd")
const SURFACE := 0.02                # a point this close behind a surface still shows: a foot on a step, a hand on a table top
const KEPT := 32
const STEPS := 20
const HALF := 0.5
const SIDES: Array = [[1.0, 0.0, 0.0], [-1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, -1.0, 0.0], [0.0, 0.0, 1.0], [0.0, 0.0, -1.0]]
const TOUCH := 0.03                  # deeper than this is inside, less is touching
const BONE := 0.015                  # a bone lies under a few centimetres of flesh: this deep puts the skin well inside
const LIMB_STEP := 0.01
const BODY_SHARE := 0.25
const BODY_GAP := 0.1
const GRID := 8

# --------------------------------------------------- what light goes through ---

## What is behind a see-through surface shows while at least half of the light comes through its tint and it is smoother than half rough.
static func _passes(transmission: float, tint: Color, roughness: float) -> bool: return transmission * (0.2126 * tint.r + 0.7152 * tint.g + 0.0722 * tint.b) >= HALF and roughness < HALF
## d: {material, finish, color} of a part or a thing. over: the colour a sculpt's record lays on its parts.
static func see_through(d: Dictionary, over := "") -> bool:
	var name: Variant = d.get("material"); var look: Dictionary = Look.ClayLook.LOOKS.get(name, {}) if name is String else {}; var t: float = look.get("physical", {}).get("transmission", 0.0); if t <= 0.0: return false
	var tint := Color.html(Look.ClayLook.look_tint(d.get("color"), name)); if over != "" and over != Look.GREY_BOX: var a := tint.srgb_to_linear(); var b := Color.html(over).srgb_to_linear(); tint = Color(a.r * b.r, a.g * b.g, a.b * b.b).linear_to_srgb()
	return _passes(t, tint, Look.ClayLook.FINISH_ROUGHNESS.get(d.get("finish"), look.roughness))
static func _clear_material(m: Material) -> bool:
	if not m is BaseMaterial3D: return false
	if m.has_meta("clay_transmission") and m.get_meta("clay_transmission") > 0.0 and _passes(m.get_meta("clay_transmission"), Color(m.albedo_color, 1.0), m.roughness): return true
	return not m.transparency in [BaseMaterial3D.TRANSPARENCY_DISABLED, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR] and m.albedo_color.a < HALF

# ------------------------------------------------------------- the triangles ---

static func _lay(into: PackedFloat32Array, pos: PackedVector3Array, idx: PackedInt32Array, m: Array, turned := false) -> void:
	for i in (idx.size() if idx.size() else pos.size()):
		var at: int = i - i % 3 + (3 - i % 3) % 3 if turned else i; var p := pos[idx[at]] if idx.size() else pos[at]; var x := float(p.x); var y := float(p.y); var z := float(p.z)
		into.append(m[0] * x + m[4] * y + m[8] * z + m[12]); into.append(m[1] * x + m[5] * y + m[9] * z + m[13]); into.append(m[2] * x + m[6] * y + m[10] * z + m[14])
## [every drawn triangle, those that hide what is behind them], null for none; one tree when nothing is see-through.
static func _trees(all: PackedFloat32Array, opaque: PackedFloat32Array) -> Array:
	if all.is_empty(): return [null, null]
	var full := Tree3.new(all); return [full, full if opaque.size() == all.size() else Tree3.new(opaque) if opaque.size() else null]
static var _primitives := {}
static var _sculpts := {}
static var _models := {}
static func _primitive(kind: String) -> Array:
	if not _primitives.has(kind): var g := Shapes.geo(kind); var t := PackedFloat32Array(); _lay(t, g.pos, g.idx, M4.compose([0.0, Shapes.LIFT[kind], 0.0], [0.0, 0.0, 0.0, 1.0], [1.0, 1.0, 1.0])); _primitives[kind] = _trees(t, t)
	return _primitives[kind]
static func _sculpt(recipe: Dictionary, color: Variant) -> Array:
	var over: String = color.to_lower() if color is String else ""; if over == Look.GREY_BOX: over = ""
	var key := over + "|" + Rec.json(recipe); if _sculpts.has(key): return _sculpts[key]
	var all := PackedFloat32Array(); var opaque := PackedFloat32Array(); var parts := Recipe.expand(recipe)
	for part: Dictionary in parts:
		if part.has("op"): continue
		var own := PackedFloat32Array()
		if part.shape == "scatter":
			var node := SculptNode.Sculpt._part_node(SculptNode.shape_part(part), Callable()) as MultiMeshInstance3D; var a := node.multimesh.mesh.surface_get_arrays(0); var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			for i in node.multimesh.instance_count: _lay(own, a[Mesh.ARRAY_VERTEX], idx, M4.mul(part.matrix, M4.from_transform(node.multimesh.get_instance_transform(i))), true)
			node.free()
		else: var g := SculptNode.part_geo(part, parts, false); _lay(own, g.pos, g.idx, part.matrix)
		all.append_array(own); if not see_through(part, over): opaque.append_array(own)
	_sculpts[key] = _trees(all, opaque); if _sculpts.size() > KEPT: _sculpts.erase(_sculpts.keys()[0])
	return _sculpts[key]
static func _model(id: String, v: Variant, height: float) -> Array:
	var key := "%s|%s" % [id, height]; if _models.has(key): return _models[key]
	var root := Assets.model(v); if root == null: _models[key] = []; return []
	var box: Variant = Files.box_of(root); var all := PackedFloat32Array(); var opaque := PackedFloat32Array()
	if box != null:
		var tall: float = box.max.y - box.min.y; var k := height / tall if is_finite(height) and height > 0.0 and tall > 1e-8 else 1.0; _collect(root, [k, 0.0, 0.0, 0.0, 0.0, k, 0.0, 0.0, 0.0, 0.0, k, 0.0, 0.0, -k * box.min.y, 0.0, 1.0], all, opaque)
	root.free(); _models[key] = _trees(all, opaque); return _models[key]
static func _collect(node: Node, to: Array, all: PackedFloat32Array, opaque: PackedFloat32Array) -> void:
	var here := M4.mul(to, M4.from_transform(node.transform)) if node is Node3D else to
	if node is MeshInstance3D and node.mesh != null:
		for s in node.mesh.get_surface_count():
			var a: Array = node.mesh.surface_get_arrays(s); var own := PackedFloat32Array(); _lay(own, a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(), here, true); all.append_array(own); if not _clear_material(node.get_active_material(s)): opaque.append_array(own)
	for c in node.get_children(): _collect(c, here, all, opaque)

# ------------------------------------------------------------------ a solid ---

class Solid extends RefCounted:
	var size: Array
	var clear := false                 # drawn see-through: hides no line of sight; for contact it is a shape like any other
	var clay := false                  # a model in clay keeps none of its file's glass
	var source: Callable               # makes the two trees; not valid: none can be made, the box stands in
	var _made := []
	func _full() -> Tree3:
		if not source.is_valid(): return null
		if _made.is_empty(): _made = source.call(); if _made.is_empty(): _made = [null, null]
		return _made[0]
	func _scale(box: Dictionary) -> Array: return [2.0 * box.half[0] / size[0], 2.0 * box.half[1] / size[1], 2.0 * box.half[2] / size[2]]
	func _local(box: Dictionary, k: Array, q: Array) -> Array:
		var r: Array = box.R; var x: float = q[0] - box.pos[0]; var y: float = q[1] - box.pos[1]; var z: float = q[2] - box.pos[2]
		return [(r[0][0] * x + r[1][0] * y + r[2][0] * z) / k[0], (r[0][1] * x + r[1][1] * y + r[2][1] * z) / k[1], (r[0][2] * x + r[1][2] * y + r[2][2] * z) / k[2]]
	func _world(box: Dictionary, k: Array, l: Array) -> Array: return [0, 1, 2].map(func(i: int) -> float: return box.pos[i] + box.R[i][0] * l[0] * k[0] + box.R[i][1] * l[1] * k[1] + box.R[i][2] * l[2] * k[2])
	## Does the line from the eye to p cross the drawn surface?
	func hits(box: Dictionary, eye: Array, p: Array) -> bool:
		if clear: return false
		var full := _full(); if full == null: return true
		var t: Tree3 = full if clay else _made[1]; var k := _scale(box); var a := _local(box, k, eye); var b := _local(box, k, p); var d := [b[0] - a[0], b[1] - a[1], b[2] - a[2]]; var length := sqrt(d[0] * d[0] + d[1] * d[1] + d[2] * d[2])
		var span := sqrt((p[0] - eye[0]) ** 2 + (p[1] - eye[1]) ** 2 + (p[2] - eye[2]) ** 2); if t == null or not length > 0.0 or span <= SURFACE: return false
		return t.meets(a, [d[0] / length, d[1] / length, d[2] / length], length * (1.0 - SURFACE / span))
	## The same for the vectors motion3/sightline.gd works with.
	func hides(box: Dictionary, eye: Vector3, p: Vector3) -> bool:
		var b: Basis = box.R; return hits({"pos": [box.pos.x, box.pos.y, box.pos.z], "R": [[b.x.x, b.y.x, b.z.x], [b.x.y, b.y.y, b.z.y], [b.x.z, b.y.z, b.z.z]], "half": [box.half[0], box.half[1], box.half[2]]}, [eye.x, eye.y, eye.z], [p.x, p.y, p.z])
	## How far p lies inside, 0 outside; null when the shape cannot be made.
	func depth(box: Dictionary, p: Array) -> Variant:
		var t := _full(); if t == null: return null
		var k := _scale(box); var q := _local(box, k, p); var hit := t.closest(q); if hit.is_empty(): return 0.0
		var n := t.normal(hit.tri); if (q[0] - hit.point[0]) * n[0] + (q[1] - hit.point[1]) * n[1] + (q[2] - hit.point[2]) * n[2] >= 0.0: return 0.0
		# behind the nearest face, and walled in on every side: under an open bottom is outside
		for side: Array in SIDES: if not t.meets(q, side): return 0.0
		var c := _world(box, k, hit.point); return sqrt((p[0] - c[0]) ** 2 + (p[1] - c[1]) ** 2 + (p[2] - c[2]) ** 2)
	## The greatest height at which the drawn surface reaches into region {min, max}; null when it does not.
	func top(box: Dictionary, region: Dictionary) -> Variant:
		var t := _full(); if t == null: return null
		var k := _scale(box); var m := []; for c in 3: m.append_array([box.R[0][c] * k[c], box.R[1][c] * k[c], box.R[2][c] * k[c], 0.0])
		m.append_array([box.pos[0], box.pos[1], box.pos[2], 1.0]); var back := M4.inverse(m); var lo: float = region.min[1]; var hi: float = region.max[1]
		var reaches := func(from: float) -> bool: return t.reached(range(8).map(func(i: int) -> Array: return M4.at(back, [region.max[0] if i & 1 else region.min[0], region.max[1] if i & 2 else from, region.max[2] if i & 4 else region.min[2]])))
		if not reaches.call(lo): return null
		for i in STEPS:
			var mid := (lo + hi) / 2.0
			if reaches.call(mid): lo = mid
			else: hi = mid
		return lo

## A record's solid, or null when its box is its shape.
static func of(o: Variant, models := {}) -> Solid:
	if not o is Dictionary: return null
	var size := [JS.number(JS.field(o.get("footprint"), "width")), JS.number(o.get("height")), JS.number(JS.field(o.get("footprint"), "depth"))]; if not size.all(func(v: float) -> bool: return v > 0.0): return null
	var kind: Variant = o.get("renderer"); var s := Solid.new(); s.size = size; s.clear = kind in Shapes.KINDS and see_through(o); s.clay = kind == Things.MODEL and JS.same(o.get("clay"), true)
	if kind == Things.SCULPT and o.get("recipe") is Dictionary and o.recipe.has("parts"): s.source = _sculpt.bind(o.recipe, o.get("color")); return s
	if kind == Things.MODEL and models.get(o.get("assetId")) != null:
		var made := _model(o.assetId, models[o.assetId], size[1]); if made.is_empty(): return null
		s.source = func() -> Array: return made
		return s
	if kind in ["sphere", "capsule", "cylinder", "cone"]: s.source = _primitive.bind(kind); return s
	return s if s.clear else null
## {id: solid} for the records that have a shape of their own.
static func many(records: Array, models := {}) -> Dictionary:
	var out := {}; for o: Variant in records: if o is Dictionary and not JS.truthy(o.get("hidden")): var s := of(o, models); if s != null: out[o.id] = s
	return out

# ---------------------------------------------------------------- contact ---

const LEVEL: Array = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]]
static func _num(o: Dictionary, key: String) -> float: var v: Variant = o.get(key); return 0.0 if v == null else float(v)
## The record as it is drawn on the state's frame (a route, or a parent's, places and turns it), with no route left on it.
static func _drawn(o: Dictionary, state: Dictionary) -> Dictionary:
	if o.get("attach") != null or not state.get("objects", []).any(func(r: Dictionary) -> bool: return is_same(r, o)): return o
	var at := Travel.record_at(Travel.by_id(state.objects), o.id, state.get("frame", 0), {"frameCount": state.get("frameCount", 1), "fps": 24}); return o if is_same(at, o) else at.merged({"path": null}, true)
## Where a thing stands, {box, solid}; null without a size. world_box: func() -> {min, max} | null, for what is on a route or in a hand.
## state {objects, frame, frameCount}: where it is drawn on that frame.
static func body(o: Dictionary, world_box: Callable, state := {}, models := {}) -> Variant:
	if state.size(): o = _drawn(o, state)
	if o.get("attach") != null or o.get("path") != null:
		var b: Variant = world_box.call(); return null if b == null else {"box": {"pos": [(b.min.x + b.max.x) / 2.0, b.min.y, (b.min.z + b.max.z) / 2.0], "R": LEVEL, "half": [(b.max.x - b.min.x) / 2.0, (b.max.y - b.min.y) / 2.0, (b.max.z - b.min.z) / 2.0]}, "solid": null}
	var size := Things.size_of(o); if not (size.width > 0.0 and size.height > 0.0 and size.depth > 0.0): return null
	var m := M4.compose([0.0, 0.0, 0.0], Things.turn_of(o), [1.0, 1.0, 1.0]); return {"box": {"pos": [_num(o, "x"), _num(o, "y"), _num(o, "z")], "R": [[m[0], m[4], m[8]], [m[1], m[5], m[9]], [m[2], m[6], m[10]]], "half": [size.width / 2.0, size.height / 2.0, size.depth / 2.0]}, "solid": of(o, models)}

static func _box_depth(box: Dictionary, p: Array) -> float:
	var r: Array = box.R; var d := [0, 1, 2].map(func(i: int) -> float: return p[i] - box.pos[i] - r[i][1] * box.half[1]); var least := INF
	for i in 3: least = minf(least, box.half[i] - absf(r[0][i] * d[0] + r[1][i] * d[1] + r[2][i] * d[2]))
	return maxf(0.0, least)
static func depth_in(b: Dictionary, p: Array) -> float: var d: Variant = b.solid.depth(b.box, p) if b.solid != null else null; return d if d != null else _box_depth(b.box, p)
## The greatest height at which a body reaches into region {min: [x, y, z], max}, or null: its drawn surface, else its box.
static func top_in(b: Dictionary, region: Dictionary) -> Variant:
	if b.solid != null:
		var drawn: Variant = b.solid.top(b.box, region); if drawn != null: return drawn
		if b.solid.depth(b.box, region.min) != null: return null
	var r: Array = b.box.R; var lo := [INF, INF, INF]; var hi := [-INF, -INF, -INF]
	for x: float in [-1.0, 1.0]: for y: float in [0.0, 2.0]: for z: float in [-1.0, 1.0]: for i in 3: var v: float = b.box.pos[i] + r[i][0] * x * b.box.half[0] + r[i][1] * y * b.box.half[1] + r[i][2] * z * b.box.half[2]; lo[i] = minf(lo[i], v); hi[i] = maxf(hi[i], v)
	for i: int in [0, 2]: if not (lo[i] < region.max[i] and hi[i] > region.min[i]): return null
	return null if lo[1] > region.max[1] or hi[1] < region.min[1] else minf(hi[1], region.max[1])

static func _gap(p: Array, q: Array) -> float: return sqrt((p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 + (p[2] - q[2]) ** 2)
static func _xyz(p: Variant) -> Array: return p if p is Array else [p.x, p.y, p.z]
## A body's bone points as [x, y, z, radius], and points along each bone where its bones are known.
static func _limbs(b: Dictionary, with_bones := true) -> Array:
	var radii: Variant = b.get("radii"); var p := []; var pts: Array = b.points
	for i in pts.size(): var r: Variant = radii[i] if radii is Array and i < radii.size() else null; p.append(_xyz(pts[i]) + [0.0 if r == null else float(r)])
	var out := p.duplicate()
	if with_bones and b.get("bones") is Array:
		for e: Array in b.bones:
			if e[0] < 0 or e[1] < 0 or e[0] >= p.size() or e[1] >= p.size(): continue
			var a: Array = p[int(e[0])]; var c: Array = p[int(e[1])]; var n := ceili(_gap(a, c) / LIMB_STEP)
			for s in maxi(0, n - 1): out.append([0, 1, 2, 3].map(func(k: int) -> float: return a[k] + (float(s + 1) / n) * (c[k] - a[k])))
	return out
static func _thin(points: Array) -> Array:
	var kept := []; for p: Array in points: if not kept.any(func(q: Array) -> bool: return _gap(p, q) < BODY_GAP): kept.append(p)
	return kept
static func _reach(p: Array) -> float: return p[3] if p[3] != 0.0 else BODY_GAP / 2.0
static func _shares(a: Array, b: Array) -> bool:
	var own := _thin(a); return own.filter(func(p: Array) -> bool: return b.any(func(q: Array) -> bool: return _gap(p, q) < _reach(p) + _reach(q))).size() >= BODY_SHARE * own.size()
static func _ball(b: Dictionary, p: Array) -> float:
	var at := depth_in(b, p.slice(0, 3)); if at > 0.0: return at + p[3]
	if p[3] == 0.0: return at
	var most := 0.0; for e: Array in SIDES: most = maxf(most, depth_in(b, [p[0] + e[0] * p[3], p[1] + e[1] * p[3], p[2] + e[2] * p[3]]))
	return most
static func _near(w: Dictionary, p: Array, pad: float) -> bool:
	var i := 0
	for a: String in ["x", "y", "z"]:
		if p[i] < w[a].min - pad or p[i] > w[a].max + pad: return false
		i += 1
	return true
## How deep two posed things stand in each other: 0 when they only touch. a, b: {body} of a thing, or {points, bones, radii} of somebody; null for either answers null
## (the caller's boxes count then); two people who share space answer 1. box_a, box_b: {x: {min, max}, y, z}.
static func between(a: Variant, b: Variant, box_a: Dictionary, box_b: Dictionary) -> Variant:
	if a == null or b == null or (a.get("body") == null and JS.list(a.get("points")).is_empty()) or (b.get("body") == null and JS.list(b.get("points")).is_empty()): return null
	var within := {}; for k: String in ["x", "y", "z"]: within[k] = {"min": maxf(box_a[k].min, box_b[k].min), "max": minf(box_a[k].max, box_b[k].max)}
	if a.get("radii") != null and b.get("radii") != null:
		var most := 0.0; var pb := _limbs(b); for p: Array in _limbs(a): for q: Array in pb: most = maxf(most, p[3] + q[3] - _gap(p, q))
		return most if most > TOUCH else 0.0
	if a.get("points") != null and b.get("points") != null: var pa := _limbs(a, false); var pb := _limbs(b, false); return 1.0 if _shares(pa, pb) or _shares(pb, pa) else 0.0
	var deepest := 0.0
	if a.get("points") != null or b.get("points") != null:
		var own: Dictionary = a if a.get("points") != null else b; var thing: Dictionary = b.body if a.get("points") != null else a.body; var least := TOUCH if own.get("radii") != null else BONE
		for p: Array in _limbs(own): if _near(within, p, TOUCH + p[3]): deepest = maxf(deepest, _ball(thing, p))
		return deepest if deepest > least else 0.0
	# the space both boxes share, looked at on a grid: where a point is inside both shapes, the deeper of its two depths
	var at := func(k: String, i: int) -> float: return within[k].min + ((i + 0.5) / GRID) * (within[k].max - within[k].min)
	for i in GRID:
		for j in GRID:
			for k in GRID: var p := [at.call("x", i), at.call("y", j), at.call("z", k)]; var in_a := depth_in(a.body, p); if in_a > 0.0: var in_b := depth_in(b.body, p); if in_b > 0.0: deepest = maxf(deepest, maxf(in_a, in_b))
	return deepest if deepest > TOUCH else 0.0
