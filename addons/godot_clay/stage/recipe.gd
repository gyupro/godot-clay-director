extends RefCounted
## The recipe of a clay prop: soft parts as data. Reads one, refuses what cannot be drawn with the reason and where, places every part (mirrors, parents, copies)
## and measures the box it stands in.
## Ported from CozyClay 3.3.10: src/sculpt-recipe.js, sculpt-recipe-read.js, sculpt-recipe-partial.js, sculpt-repeat.js, sculpt-part-fields.js, sculpt-surface-fields.js,
## sculpt-cutters.js, sculpt-scatter-shape.js, sculpt-shape-examples.js and what reads a recipe in sculpt-shapes.js, -shapes-curved.js, -shapes-loft-convex.js.
## License: AGPL-3.0-or-later (godot_clay).
## (look/sculpt_recipe.gd is the reader of 3.2.2 with its narrower limits; old shots go on using it.)
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Nfc := preload("res://addons/godot_clay/stage/nfc.gd")
const Lines := preload("res://addons/godot_clay/look/sculpt_curve.gd")
const Loft := preload("res://addons/godot_clay/look/sculpt_loft.gd")
const Rnd := preload("res://addons/godot_clay/look/sculpt_noise.gd")
const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")

const VERSION := 1
const MAX_PARTS := 48             # with the mirrored ones
const MIN_EXTENT := 0.001
const MAX_EXTENT := 240.0
const MAX_OFFSET := 240.0
const MAX_DEPTH := 8
const MAX_SCATTER := 12000
const MAX_COPIES := 256
const MIN_HEIGHT := 0.05
const COLOR := "#c2c6c8"
const MIRROR := ".mirror"
const SHAPES := {"blob": ["roundness", "taper"], "box": ["roundness"], "cylinder": ["taper"], "torus": [], "frame": ["border"], "lathe": ["profile", "smooth"], "tube": ["path", "thickness", "taper", "closed"],
	"extrude": ["outline", "holes", "roundness"], "loft": ["sections", "smooth"], "convex": ["points", "seed", "facetCount", "facets"], "scatter": ["item", "count", "seed", "spread"]}
const SHAPE_KEYS := ["roundness", "taper", "border", "profile", "smooth", "path", "thickness", "closed", "outline", "holes", "sections", "points", "seed", "facetCount", "facets", "item", "count", "spread"]
const FIELDS := ["material", "finish", "detail", "gradient", "repeat", "op"]
const PART_KEYS := ["id", "shape", "size", "position", "rotation", "color", "parent", "mirror"] + SHAPE_KEYS + FIELDS
const ITEMS := ["blade", "tuft", "flower", "leaf", "pebble", "twig"]
const ALIASES := {"sphere": ["blob", {"roundness": 0.0}], "ball": ["blob", {"roundness": 0.0}], "ellipsoid": ["blob", {"roundness": 0.0}], "cone": ["cylinder", {"taper": 1.0}], "cube": ["box", {}], "cuboid": ["box", {}]}
const EXAMPLES := {
	"blob": {"id": "head", "shape": "blob", "size": [0.3, 0.28, 0.3], "position": [0, 0.14, 0], "roundness": 0.2, "taper": 0.1},
	"box": {"id": "board", "shape": "box", "size": [0.6, 0.03, 0.2], "position": [0, 0.015, 0], "roundness": 0.3},
	"cylinder": {"id": "post", "shape": "cylinder", "size": [0.08, 1, 0.08], "position": [0, 0.5, 0], "taper": 0.2},
	"torus": {"id": "ring", "shape": "torus", "size": [0.4, 0.4, 0.05], "position": [0, 0.2, 0]},
	"frame": {"id": "frame", "shape": "frame", "size": [0.5, 0.7, 0.04], "position": [0, 0.35, 0], "border": 0.05},
	"lathe": {"id": "pot", "shape": "lathe", "size": [0.3, 0.35, 0.3], "position": [0, 0.175, 0], "profile": [[0, 0], [0.7, 0.02], [1, 0.6], [0.8, 1]]},
	"tube": {"id": "stem", "shape": "tube", "size": [0.2, 0.6, 0.05], "position": [0, 0.3, 0], "path": [[0, -0.5, 0], [0.3, 0, 0], [-0.2, 0.5, 0]], "thickness": 0.03, "taper": 0.4},
	"extrude": {"id": "sign", "shape": "extrude", "size": [0.5, 0.3, 0.03], "position": [0, 0.15, 0], "outline": [[-0.5, -0.5], [0.5, -0.5], [0.5, 0.2], [0, 0.5], [-0.5, 0.2]]},
	"loft": {"id": "trunk", "shape": "loft", "size": [0.4, 1.2, 0.4], "position": [0, 0.6, 0], "sections": [{"y": 0, "w": 1, "d": 1}, {"y": 0.3, "w": 0.6, "d": 0.6}, {"y": 1, "w": 0.4, "d": 0.45, "x": 0.1}]},
	"convex": {"id": "rock", "shape": "convex", "size": [0.5, 0.3, 0.4], "position": [0, 0.15, 0], "seed": 3},
	"scatter": {"id": "grass", "shape": "scatter", "size": [1, 0.15, 1], "position": [0, 0.075, 0], "item": "blade", "count": 600},
	"repeat": {"id": "picket", "shape": "box", "size": [0.08, 0.9, 0.02], "position": [-0.9, 0.45, 0], "repeat": {"count": 12, "step": [0.16, 0, 0]}},
}
## The sentence with a valid part that a refusal of a shape (or of "repeat") is followed by; "" when there is none.
static func example(name: Variant) -> String:
	if not (name is String and EXAMPLES.has(name)): return ""
	return " A valid %s part: %s.%s" % [name, Rec.json(EXAMPLES[name]), " A ring: repeat { count: 8, turn: [0, 45, 0], pivot: [0, 0, 0] }; a spiral stair: step [0, 0.18, 0] with turn [0, 30, 0]." if name == "repeat" else ""]

# ------------------------------------------------------------ one refusal ---

## The first thing that is wrong ends a reading: what comes after it is read on with zeros and not kept.
class Reading extends RefCounted:
	var bad := {}
	var notes := []
	func no(path: String, why: String, more := {}) -> void: if bad.is_empty(): bad = {"error": path + ": " + why, "path": path}.merged(more)

static func _num(x: float) -> String: return JS.num(x)
static func _vec(c: Reading, d: Dictionary, key: String, path: String, other: Variant, check := Callable()) -> Array:
	if not d.has(key) and other != null: return other.duplicate()
	if not JS.is_vec3(d.get(key)): c.no(path, "must be three numbers [x, y, z], got " + Rec.raw(d, key)); return [0.0, 0.0, 0.0]
	if check.is_valid(): for i in 3: check.call(float(d[key][i]), "%s[%d]" % [path, i])
	return d[key].map(Rec.tidy)
static func _unit(c: Reading, d: Dictionary, key: String, path: String, other: float, lo: float, hi: float) -> float:
	if not d.has(key): return other
	if JS.is_num(d[key]) and d[key] >= lo and d[key] <= hi: return Rec.tidy(d[key])
	c.no(path, "must be a number from %s to %s, got %s" % [_num(lo), _num(hi), Rec.raw(d, key)]); return lo
static func _integer(c: Reading, d: Dictionary, key: String, path: String, other: Variant, lo: float, hi: float) -> float:
	if not d.has(key) and other != null: return other
	if JS.is_int(d.get(key)) and d[key] >= lo and d[key] <= hi: return float(d[key])
	c.no(path, "must be a whole number from %s to %s, got %s" % [_num(lo), _num(hi), Rec.raw(d, key)]); return lo
## A whole number, or a short word in NFC: the same word draws the same pattern whatever keyboard wrote it.
static func _seed(c: Reading, d: Dictionary, key: String, path: String) -> Variant:
	if not d.get(key) is String: return _integer(c, d, key, path, 0.0, 0, 999999)
	var word := Rec.trim(Nfc.of(d[key]))
	if word != "" and word.length() <= 60: return word
	c.no(path, "must be a whole number from 0 to 999999 or a word of 1 to 60 characters, got " + Rec.raw(d, key)); return 0.0
static func _choice(c: Reading, d: Dictionary, key: String, path: String, other: Variant, names: Array) -> String:
	if not d.has(key) and other != null: return other
	if d.get(key) is String and d[key] in names: return d[key]
	c.no(path, "must be one of %s; got %s" % [", ".join(PackedStringArray(names)), Rec.raw(d, key)]); return names[0]
static func _hex(c: Reading, d: Dictionary, key: String, path: String) -> String:
	var h := Rec.hex(d.get(key)); if h == "": c.no(path, "colour must be #rgb or #rrggbb, got " + Rec.raw(d, key))
	return h
static func _flag(c: Reading, d: Dictionary, key: String, path: String, other: bool, tell := true) -> bool:
	if not d.has(key): return other
	if d[key] is bool: return d[key]
	c.no(path, "must be true or false" + (", got " + Rec.raw(d, key) if tell else "")); return other
## An object with none but these keys; {} when it is not one.
static func _object(c: Reading, d: Dictionary, key: String, path: String, keys: Array, more := {}) -> Dictionary:
	if not d.get(key) is Dictionary: c.no(path, "must be an object { %s }, got %s" % [", ".join(PackedStringArray(keys)), Rec.raw(d, key)], more); return {}
	for k: Variant in Rec.js_keys(d[key]): if not k in keys: c.no("%s.%s" % [path, k], "unknown key (allowed: %s)" % ", ".join(PackedStringArray(keys)), more)
	return d[key]

# ----------------------------------------------------------------- shapes ---

static func _points(c: Reading, d: Dictionary, key: String, path: String, label: String, least: int, most: int, lo: float, hi: float) -> Array:
	var v: Variant = d.get(key)
	if not v is Array or v.size() < least or v.size() > most: c.no(path, "must be a list of %d-%d points %s, got %s" % [least, most, label, "%d points" % v.size() if v is Array else Rec.raw(d, key)]); return []
	var dims := label.split(",").size(); var out := []
	for i: int in v.size():
		var p: Variant = v[i]
		if not (p is Array and p.size() == dims and p.all(JS.is_num)): c.no("%s[%d]" % [path, i], "must be %d numbers %s, got %s" % [dims, label, Rec.json(p)]); return []
		for k: int in dims: if p[k] < lo or p[k] > hi: c.no("%s[%d][%d]" % [path, i, k], "must be from %s to %s, got %s" % [_num(lo), _num(hi), _num(p[k])]); return []
		out.append(p.map(Rec.tidy))
	return out
static func _loop(c: Reading, d: Dictionary, key: String, path: String, least: int, most: int) -> Array:
	var loop := _points(c, d, key, path, "[x, y]", least, most, -0.5, 0.5)
	for i in loop.size(): if loop[i] == loop[i - 1]: c.no("%s[%d]" % [path, i], "repeats the point before it" if i else "repeats the last point; the loop closes by itself"); break
	return loop
static func _packed(loop: Array) -> Array: return loop.map(func(p: Array) -> PackedFloat64Array: return PackedFloat64Array(p))

## The path's points in metres: the box less the thickness, so that the round wall fits.
static func tube_knots(part: Dictionary) -> Array: return part.path.map(func(p: Array) -> Array: return range(3).map(func(k: int) -> float: return p[k] * (part.size[k] - part.thickness)))


static func _shape(c: Reading, raw: Dictionary, part: Dictionary, at: String) -> void:
	var size: Array = part.size
	match part.shape:
		"blob": part.roundness = _unit(c, raw, "roundness", at + ".roundness", 0.5, 0, 1); part.taper = _unit(c, raw, "taper", at + ".taper", 0, -1, 1)
		"box": part.roundness = _unit(c, raw, "roundness", at + ".roundness", 0.1, 0, 1)
		"cylinder": part.taper = _unit(c, raw, "taper", at + ".taper", 0, -1, 1)
		"torus": if size[2] >= minf(size[0], size[1]): c.no(at + ".size", "a torus's tube (size[2]) must be thinner than its outer diameter")
		"frame":
			var most := minf(size[0], size[1]) / 2.0; var border: Variant = raw.border if raw.has("border") else Rec.tidy(minf(size[0], size[1]) * 0.15)
			if JS.is_num(border) and border > 0 and border < most: part.border = Rec.tidy(border)
			else: c.no(at + ".border", "must be above 0 and below half the frame's smaller side (%s m), got %s" % [_num(Rec.tidy(most)), Rec.raw(raw, "border")])
		"lathe": _lathe(c, raw, part, at)
		"tube": _tube(c, raw, part, at)
		"extrude": _extrude(c, raw, part, at)
		"loft": part.sections = _sections(c, raw, at + ".sections"); part.smooth = _flag(c, raw, "smooth", at + ".smooth", true, false)
		"convex": _convex(c, raw, part, at)
		"scatter":
			part.item = _choice(c, raw, "item", at + ".item", null, ITEMS); part.count = _integer(c, raw, "count", at + ".count", null, 1, 4000)
			part.seed = _seed(c, raw, "seed", at + ".seed"); part.spread = _choice(c, raw, "spread", at + ".spread", "ground", ["ground", "shell"])

static func _lathe(c: Reading, raw: Dictionary, part: Dictionary, at: String) -> void:
	var path := at + ".profile"; var p := _points(c, raw, "profile", path, "[r, y]", 2 if raw.get("profile") is Array and raw.profile.size() == 2 else 3, 32, 0, 1); if c.bad: return
	if range(1, p.size()).all(func(i: int) -> bool: return p[i][1] <= p[i - 1][1]) and p[-1][1] < p[0][1]: p.reverse(); c.notes.append(path + ": listed top to bottom: read bottom to top")
	if p.size() == 2:
		p.insert(1, [Rec.tidy((p[0][0] + p[1][0]) / 2.0), Rec.tidy((p[0][1] + p[1][1]) / 2.0)])
		c.notes.append("%s: 2 points: a straight side, drawn with the halfway point [%s, %s] added" % [path, _num(p[1][0]), _num(p[1][1])])
	for i in range(1, p.size()): if p[i][1] < p[i - 1][1]: c.no("%s[%d][1]" % [path, i], "y must not go down the profile (%s after %s); list it from bottom (0) to top (1)" % [_num(p[i][1]), _num(p[i - 1][1])]); return
	if p[-1][1] == p[0][1]: c.no(path, "must climb: the last y must be above the first")
	if p.all(func(q: Array) -> bool: return q[0] == 0.0): c.no(path, "has every r at 0, so nothing would be drawn")
	part.profile = p; part.smooth = _flag(c, raw, "smooth", at + ".smooth", true)

static func _tube(c: Reading, raw: Dictionary, part: Dictionary, at: String) -> void:
	part.path = _points(c, raw, "path", at + ".path", "[x, y, z]", 2, 32, -0.5, 0.5); if c.bad: return
	var least: float = part.size.min(); var t: Variant = raw.get("thickness")
	if not JS.is_num(t) or t < 0.001 or t > least: c.no(at + ".thickness", "must be the tube's diameter in metres, from 0.001 to the part's smallest size (%s m), got %s" % [_num(Rec.tidy(least)), Rec.raw(raw, "thickness")]); return
	part.thickness = Rec.tidy(t); part.taper = _unit(c, raw, "taper", at + ".taper", 0, -1, 1); part.closed = _flag(c, raw, "closed", at + ".closed", false)
	if part.closed and part.taper: c.no(at + ".taper", "a closed tube cannot taper: its two ends meet")
	if part.closed and part.path.size() < 3: c.no(at + ".path", "a closed tube needs at least 3 points")
	var knots := tube_knots(part)
	for i in range(0 if part.closed else 1, knots.size()):
		if V64.ln(V64.sub(knots[i], knots[i - 1])) < 1e-6: c.no("%s.path[%d]" % [at, i], "sits on the point before it once fitted to the size" if i else "repeats the last point; a closed path joins its ends by itself"); return

static func _extrude(c: Reading, raw: Dictionary, part: Dictionary, at: String) -> void:
	part.outline = _loop(c, raw, "outline", at + ".outline", 3, 64); if c.bad: return
	if raw.has("holes") and not (raw.holes is Array and raw.holes.size() <= 4):
		c.no(at + ".holes", "must be a list of at most 4 hole outlines, got " + Rec.cut(Rec.json(raw.holes), 60)); return
	var holes := []; var names := [at + ".outline"]
	for i: int in JS.list(raw.get("holes")).size(): names.append("%s.holes[%d]" % [at, i]); holes.append(_loop(c, {"h": raw.holes[i]}, "h", names[-1], 3, 32))
	if c.bad: return
	var loops := [_packed(part.outline)] + holes.map(_packed); var cross := Lines.loop_crossing(loops)
	if cross:
		var a: Dictionary = cross.a; var b: Dictionary = cross.b
		c.no(names[a.loop], "edge %d (point %d to the next) touches or crosses %s; an outline must not cross itself or its holes" % [a.edge, a.edge, "another of its edges" if a.loop == b.loop else "%s (edge %d)" % [names[b.loop], b.edge]]); return
	for i in loops.size(): if absf(Lines.signed_area(loops[i])) < 1e-5: c.no(names[i], "encloses no area")
	for i in range(1, loops.size()):
		if not Lines.inside_loop(loops[i][0], loops[0]): c.no(names[i], "must lie inside the outline")
		for j in range(1, loops.size()): if j != i and Lines.inside_loop(loops[i][0], loops[j]): c.no(names[i], "must not lie inside another hole")
	if holes.size(): part.holes = holes
	part.roundness = _unit(c, raw, "roundness", at + ".roundness", 0.1, 0, 1)

static func _number(c: Reading, v: Variant, said: String, path: String, lo: float, hi: float) -> float:
	if JS.is_num(v) and v >= lo and v <= hi: return Rec.tidy(v)
	c.no(path, "must be a number from %s to %s, got %s" % [_num(lo), _num(hi), said]); return lo
static func _list(c: Reading, d: Dictionary, key: String, path: String, least: int, most: int, what: String) -> Array:
	var v: Variant = d.get(key); if v is Array and v.size() >= least and v.size() <= most: return v
	c.no(path, "must be %d-%d %s, got %s" % [least, most, what, str(v.size()) if v is Array else Rec.raw(d, key)]); return []
static func _point(c: Reading, v: Variant, path: String, axes: Array) -> Array:
	if not (v is Array and v.size() == axes.size() and v.all(JS.is_num)): c.no(path, "must be [%s] fractions of size, got %s" % [", ".join(PackedStringArray(axes)), Rec.json(v)]); return axes.map(func(_a: String) -> float: return 0.0)
	return range(v.size()).map(func(k: int) -> float: return _number(c, v[k], Rec.json(v[k]), "%s[%d]" % [path, k], -0.5, 0.5))
static func _cross2(o: Array, a: Array, b: Array) -> float: return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
static func _crossing(p: Array) -> Array:
	var n := p.size()
	for i in n:
		for j in range(i + 2, n):
			if i == 0 and j == n - 1: continue
			var a: Array = p[i]; var b: Array = p[(i + 1) % n]; var c: Array = p[j]; var d: Array = p[(j + 1) % n]
			if _cross2(a, b, c) * _cross2(a, b, d) < 0.0 and _cross2(c, d, a) * _cross2(c, d, b) < 0.0: return [i, j]
	return []
static func _section(c: Reading, raw: Variant, path: String) -> Dictionary:
	if not raw is Dictionary: c.no(path, "must be { y, points } or { y, w, d }"); return {"y": 0.0}
	var outline: bool = raw.has("points"); var allowed := ["y", "points"] if outline else ["y", "w", "d", "x", "z", "roundness"]
	for k: Variant in Rec.js_keys(raw): if not k in allowed: c.no("%s.%s" % [path, k], "unknown key (a section is { y, points } or { y, w, d, x, z, roundness })")
	var out := {"y": _number(c, raw.get("y"), Rec.raw(raw, "y"), path + ".y", 0, 1)}
	if outline:
		var points := _list(c, raw, "points", path + ".points", 3, 24, "[x, z] points"); out.points = range(points.size()).map(func(i: int) -> Array: return _point(c, points[i], "%s.points[%d]" % [path, i], ["x", "z"]))
		if c.bad: return out
		var cross := _crossing(out.points)
		if cross: c.no(path + ".points", "edges %d and %d cross; list the outline in order around the section" % cross)
		if absf(Lines.signed_area(out.points)) < 1e-6: c.no(path + ".points", "the outline encloses no area")
		return out
	out.w = _number(c, raw.get("w"), Rec.raw(raw, "w"), path + ".w", 0.01, 1); out.d = _number(c, raw.get("d"), Rec.raw(raw, "d"), path + ".d", 0.01, 1)
	for pair: Array in [["x", "w"], ["z", "d"]]:
		var k: String = pair[0]; out[k] = _unit(c, raw, k, "%s.%s" % [path, k], 0, -0.5, 0.5)
		if absf(out[k]) + out[pair[1]] / 2.0 > 0.5 + 1e-9: c.no("%s.%s" % [path, k], "the section reaches past the part's side: |%s| + %s/2 must be at most 0.5" % pair)
	out.roundness = _unit(c, raw, "roundness", path + ".roundness", 0.25, 0, 1); return out
static func _sections(c: Reading, raw: Dictionary, path: String) -> Array:
	var list := _list(c, raw, "sections", path, 2, 12, "sections"); var out := range(list.size()).map(func(k: int) -> Dictionary: return _section(c, list[k], "%s[%d]" % [path, k])); if c.bad: return []
	for k in range(1, out.size()): if out[k].y <= out[k - 1].y: c.no("%s[%d].y" % [path, k], "must be above the section before it (sections run bottom to top)")
	if out[0].y != 0.0 or out[-1].y != 1.0: c.no(path, "the first section must sit at y 0 and the last at y 1 (size[1] is the loft's full height)")
	return out

## How thick a cloud of points is where it is thinnest.
static func _depth(p: Array) -> float:
	var spread := func(k: int) -> float: var v := p.map(func(q: Array) -> float: return q[k]); return v.max() - v.min()
	var axis := 0
	for k in [1, 2]: if spread.call(k) > spread.call(axis): axis = k
	var a: Array = p[0]; var b: Array = p[0]; var c: Array = p[0]
	for q: Array in p:
		if q[axis] < a[axis]: a = q
		if q[axis] > b[axis]: b = q
	var line := V64.sub(b, a); var long := V64.ln(line); var off := func(q: Array) -> float: return V64.ln(V64.cross(line, V64.sub(q, a))) / (long if long else 1.0)
	for q: Array in p: if off.call(q) > off.call(c): c = q
	var n: Array = V64.cross(line, V64.sub(c, a)); var ln := V64.ln(n); var far := p.map(func(q: Array) -> float: return absf(V64.dot(V64.sub(q, a), n)) / (ln if ln else 1.0))
	return minf(minf(long, off.call(c)), far.max())
static func _convex(c: Reading, raw: Dictionary, part: Dictionary, at: String) -> void:
	var points: bool = raw.get("points") != null
	if points == (raw.get("seed") != null): c.no(at + ".points", "give either points: [[x, y, z]...] or seed (a random rock), not both"); return
	if points:
		if raw.get("facetCount") != null and not (raw.has("seed") and raw.seed == null): c.no(at + ".facetCount", "applies to a seeded rock; points already set the facets")
		var list := _list(c, raw, "points", at + ".points", 4, 48, "[x, y, z] points"); part.points = range(list.size()).map(func(i: int) -> Array: return _point(c, list[i], "%s.points[%d]" % [at, i], ["x", "y", "z"]))
		if c.bad: return
		if _depth(part.points) < 0.02: c.no(at + ".points", "the points lie (nearly) on one line or plane; a hull needs depth in all three directions")
	else:
		if not JS.is_int(raw.seed) or raw.seed < 0 or raw.seed > 2147483647: c.no(at + ".seed", "must be a whole number from 0 to 2147483647, got " + Rec.raw(raw, "seed")); return
		part.seed = float(raw.seed); var facets: Variant = raw.facetCount if raw.get("facetCount") != null else 16.0
		if not JS.is_int(facets) or facets < 6 or facets > 40: c.no(at + ".facetCount", "must be a whole number from 6 to 40, got " + Rec.raw(raw, "facetCount")); return
		part.facetCount = float(facets)
	part.facets = _flag(c, raw, "facets", at + ".facets", true, false)
## The corners of a hull as fractions of its size, those of a seeded rock too.
static func convex_fractions(part: Dictionary) -> Array: return part.points if part.has("points") else Loft.rock_points(int(part.seed), int(part.facetCount)).map(func(p: PackedFloat64Array) -> Array: return Array(p))

# ------------------------------------------- the fields any part may have ---

const REPEAT := {"example": "repeat"}
static func _field(c: Reading, key: String, raw: Dictionary, part: Dictionary, where: String) -> void:
	var at := where + "." + key
	match key:
		"material", "finish":
			if raw[key] != null: part[key] = _choice(c, raw, key, at, null, ClayLook.LOOKS.keys() if key == "material" else ClayLook.FINISH_ROUGHNESS.keys())
		"detail":
			if part.shape == "scatter": c.no(at, "does not apply to a scatter: its items are already small; lump the part under it instead"); return
			var d := _object(c, raw, key, at, ["amount", "scale", "seed"])
			if not d.has("amount"): c.no(at + ".amount", "is required: the bump height from 0 (smooth) to 1 (very lumpy)")
			part.detail = {"amount": _unit(c, d, "amount", at + ".amount", 0, 0, 1), "scale": _unit(c, d, "scale", at + ".scale", 4, 1, 12), "seed": _seed(c, d, "seed", at + ".seed")}
		"gradient":
			var d := _object(c, raw, key, at, ["color", "axis", "from", "to"])
			if not d.has("color"): c.no(at + ".color", "is required: the #rrggbb colour the part blends into")
			part.gradient = {"color": _hex(c, d, "color", at + ".color"), "axis": _choice(c, d, "axis", at + ".axis", "y", ["y", "x", "z"]), "from": _unit(c, d, "from", at + ".from", 0, 0, 1), "to": _unit(c, d, "to", at + ".to", 1, 0, 1)}
		"repeat":
			if raw.repeat != null: _repeat(c, raw, part, at)
			if c.bad: c.bad.example = "repeat"
		"op":
			if not (raw.op is String and raw.op in ["subtract", "intersect"]): c.no(at, "must be \"subtract\" or \"intersect\", got " + Rec.raw(raw, "op"))
			if not part.has("parent"): c.no(at, "a cutter needs a parent: the part it cuts")
			part.op = raw.op

static func _repeat(c: Reading, raw: Dictionary, part: Dictionary, at: String) -> void:
	var v := _object(c, raw, "repeat", at, ["count", "step", "turn", "pivot", "jitter"]); if c.bad: return
	if part.shape == "scatter": c.no(at, "does not apply to a scatter: raise its count instead")
	var out := {"count": _integer(c, v, "count", at + ".count", null, 2, 64)}
	for row: Array in [["step", 240.0, " m"], ["turn", 360.0, " degrees"], ["pivot", 240.0, " m"]]:
		if v.has(row[0]): out[row[0]] = _vec(c, v, row[0], "%s.%s" % [at, row[0]], null, func(x: float, path: String) -> void: if absf(x) > row[1]: c.no(path, "must be within ±%s%s, got %s" % [_num(row[1]), row[2], _num(x)]))
	if v.has("jitter"):
		var j := _object(c, v, "jitter", at + ".jitter", ["position", "rotation", "scale", "seed"]); out.jitter = {}
		for row: Array in [["position", 0.5], ["rotation", 180.0], ["scale", 0.5]]: if j.has(row[0]): out.jitter[row[0]] = _unit(c, j, row[0], "%s.jitter.%s" % [at, row[0]], 0, 0, row[1])
		if j.has("seed"): out.jitter.seed = _seed(c, j, "seed", at + ".jitter.seed")
	var goes := func(x: float) -> bool: return x != 0.0
	if not (out.get("step", []).any(goes) or out.get("turn", []).any(goes) or out.get("jitter", {}).get("position", 0.0) > 0.0): c.no(at, "needs a non-zero step [x,y,z] m or turn [x,y,z] degrees (or jitter.position), or every copy sits on the first")
	part.repeat = out

# --------------------------------------------------------------- one part ---

static var _id := RegEx.create_from_string("^[A-Za-z0-9][A-Za-z0-9_-]{0,39}\\z")
static func _wrap(deg: float) -> float: var w := fmod(fmod(deg + 180.0, 360.0) + 360.0, 360.0) - 180.0; return 180.0 if w == -180.0 else w
## A slip with one plain reading is read that way: sphere for a round blob, cone for a cylinder that ends in a point, a detail scale past its limits.
static func _forgive(raw: Dictionary) -> Dictionary:
	var part := raw
	if raw.get("shape") is String and ALIASES.has(raw.shape): part = ALIASES[raw.shape][1].merged(raw, true); part.shape = ALIASES[raw.shape][0]
	var scale: Variant = JS.field(part.get("detail"), "scale")
	return part.merged({"detail": part.detail.merged({"scale": clampf(scale, 1.0, 12.0)}, true)}, true) if JS.is_num(scale) and (scale < 1.0 or scale > 12.0) else part

static func _part(c: Reading, input: Variant, i: int) -> Dictionary:
	var at := "parts[%d]" % i; var blind := {"byPosition": true}
	if not input is Dictionary: c.no(at, "must be an object", blind); return {}
	var raw := _forgive(input)
	for k: Variant in Rec.js_keys(raw): if not k in PART_KEYS: c.no("%s.%s" % [at, k], "unknown key (allowed: %s)" % ", ".join(PackedStringArray(PART_KEYS)), blind); return {}
	if not (raw.get("id") is String and _id.search(raw.id)): c.no(at + ".id", "must be 1-40 letters, digits, - and _, starting with a letter or digit; got " + Rec.raw(raw, "id"), blind); return {}
	at = "parts[%s]" % raw.id
	if not (raw.get("shape") is String and SHAPES.has(raw.shape)): c.no(at + ".shape", "must be one of %s; got %s" % [", ".join(PackedStringArray(SHAPES.keys())), Rec.raw(raw, "shape")]); return {}
	for k: String in SHAPE_KEYS: if raw.has(k) and not k in SHAPES[raw.shape]: c.no("%s.%s" % [at, k], "does not apply to a " + raw.shape); return {}
	var part := {"id": raw.id, "shape": raw.shape,
		"size": _vec(c, raw, "size", at + ".size", null, func(x: float, path: String) -> void: if x < MIN_EXTENT or x > MAX_EXTENT: c.no(path, "extent must be 0.001-240 m, got " + _num(x))),
		"position": _vec(c, raw, "position", at + ".position", [0.0, 0.0, 0.0], func(x: float, path: String) -> void: if absf(x) > MAX_OFFSET: c.no(path, "must be within ±240 m, got " + _num(x))),
		"rotation": _vec(c, raw, "rotation", at + ".rotation", [0.0, 0.0, 0.0]).map(func(x: float) -> float: return Rec.tidy(_wrap(x)))}
	if raw.has("parent") and not Rec.text(raw.parent): c.no(at + ".parent", "must be another part's id")
	if raw.has("mirror") and not raw.mirror is bool: c.no(at + ".mirror", "must be true or false")
	part.color = _hex(c, raw, "color", at + ".color") if raw.has("color") else COLOR
	if c.bad: return {}
	if raw.has("parent"): part.parent = raw.parent
	if raw.get("mirror") == true: part.mirror = true
	_shape(c, raw, part, at)
	if c.bad: c.bad.example = c.bad.get("example", raw.shape); return {}
	for k: String in FIELDS: if raw.has(k): _field(c, k, raw, part, at); if c.bad: return {}
	return part

# ------------------------------------------------------------- the recipe ---

static func _depths(c: Reading, parts: Array, by_id: Dictionary) -> void:
	var depths := {}
	for part: Dictionary in parts:
		var chain := [part]; var on := {part.id: true}
		while not depths.has(chain[-1].id) and chain[-1].has("parent"):
			var p: Dictionary = chain[-1]
			if not by_id.has(p.parent): c.no("parts[%s].parent" % p.id, "no part named \"%s\"" % p.parent); return
			if on.has(p.parent): c.no("parts[%s].parent" % p.id, "parents form a cycle"); return
			on[p.parent] = true; chain.append(by_id[p.parent])
		if not depths.has(chain[-1].id): depths[chain[-1].id] = 0
		for i in range(chain.size() - 2, -1, -1):
			depths[chain[i].id] = depths[chain[i + 1].id] + 1
			if depths[chain[i].id] > MAX_DEPTH: c.no("parts[%s].parent" % chain[i].id, "parent chain is deeper than %d" % MAX_DEPTH); return
	for part: Dictionary in parts:
		if not part.has("mirror"): continue
		var up: Variant = by_id.get(part.get("parent"))
		while up != null:
			if up.has("mirror"): c.no("parts[%s].mirror" % part.id, "\"%s\" above it is already mirrored, which copies this part too" % up.id); return
			up = by_id.get(up.get("parent"))

static func _across(c: Reading, parts: Array, by_id: Dictionary) -> void:
	for part: Dictionary in parts:
		var up: Variant = by_id.get(part.get("parent")); if up == null: continue
		if part.has("op") and up.shape == "scatter": c.no("parts[%s].op" % part.id, "\"%s\" is a scatter, which is drawn as instances and cannot be cut" % up.id)
		if not up.has("op"): continue
		c.no("parts[%s].parent" % part.id, ("\"%s\" is a cutter, and a cutter only cuts drawn parts; give this one parent \"%s\" so both cut it" if part.has("op") else "\"%s\" is a cutter (op), which is not drawn and cannot carry parts; use parent \"%s\" instead") % [up.id, up.parent])
	for part: Dictionary in parts:
		if part.has("repeat") and part.has("op"): c.no("parts[%s].repeat" % part.id, "a cutter (op) cannot repeat; give each opening its own cutter", REPEAT)
		if by_id.get(part.get("parent"), {}).has("repeat"): c.no("parts[%s].repeat" % part.parent, "a repeated part cannot carry parts (\"%s\" names it as parent); make the child a sibling with its own repeat" % part.id, REPEAT)

static func _refused(c: Reading) -> Dictionary:
	var out := {"ok": false, "error": c.bad.error, "path": c.bad.path}
	if c.bad.has("example"): out.example = c.bad.example
	if c.bad.has("partIndex"): out.partIndex = c.bad.partIndex; out.byPosition = c.bad.get("byPosition", false)
	return out
## The recipe as a record keeps it: {ok: true, recipe, read?: what was taken in another form than sent}, or {ok: false, error, path, example?, partIndex?, byPosition?}.
static func normalize(input: Variant) -> Dictionary:
	var c := Reading.new()
	if not input is Dictionary: c.no("recipe", "must be an object with a parts array"); return _refused(c)
	for k: Variant in Rec.js_keys(input): if not k in ["version", "parts"]: c.no("recipe.%s" % k, "unknown key (allowed: version, parts)"); return _refused(c)
	if input.has("version") and not (JS.is_num(input.version) and input.version == VERSION): c.no("recipe.version", "only version 1 is understood, got " + Rec.raw(input, "version")); return _refused(c)
	if not (input.get("parts") is Array and input.parts.size()): c.no("recipe.parts", "must be a non-empty array"); return _refused(c)
	var parts := []; var by_id := {}
	for i: int in input.parts.size():
		parts.append(_part(c, input.parts[i], i))
		if c.bad: c.bad.partIndex = i; return _refused(c)
	for part: Dictionary in parts:
		if by_id.has(part.id): c.no("parts[%s].id" % part.id, "is used twice"); return _refused(c)
		by_id[part.id] = part
	_depths(c, parts, by_id)
	if not c.bad: _across(c, parts, by_id)
	if c.bad: return _refused(c)
	var recipe := {"version": float(VERSION), "parts": parts}; var drawn := expand(recipe); var items := 0.0; var copies := 0.0
	for p: Dictionary in drawn: items += p.count if p.shape == "scatter" else 0.0; copies += p.repeat.count if p.has("repeat") else 0.0
	if drawn.size() > MAX_PARTS: c.no("recipe.parts", "expands to %d parts with mirrors; the limit is %d" % [drawn.size(), MAX_PARTS])
	if items > MAX_SCATTER: c.no("recipe.parts", "scatter parts draw %d items with mirrors; the limit is %d" % [items, MAX_SCATTER])
	if copies > MAX_COPIES: c.no("recipe.parts", "repeat parts draw %d copies with mirrors; the limit is %d" % [copies, MAX_COPIES], REPEAT)
	return _refused(c) if c.bad else {"ok": true, "recipe": recipe, "read": c.notes} if c.notes.size() else {"ok": true, "recipe": recipe}

## A recipe changed part by part: {set: id, ...fields} (null or false clears), {add: part}, {remove: id} with everything below it. The result is read as a whole.
static func patch(recipe: Variant, edits: Variant) -> Dictionary:
	var base := normalize(recipe); if not base.ok: return base
	if not (edits is Array and edits.size()): return {"ok": false, "error": "edits: must be a non-empty array", "path": "edits"}
	var parts: Array = base.recipe.parts.duplicate(); var changed := {}
	for i: int in edits.size():
		var edit: Variant = edits[i]; var at := "edits[%d]" % i; var ops := ["set", "add", "remove"].filter(func(k: String) -> bool: return edit is Dictionary and edit.has(k))
		if ops.size() != 1: return {"ok": false, "error": at + ": must have exactly one of set, add, remove", "path": at}
		if ops[0] == "add": parts.append(edit.add); changed[JS.field(edit.add, "id")] = true; continue
		var id: Variant = edit[ops[0]]; var found := Rec.index(parts, id) if id is String else -1
		if found < 0: return {"ok": false, "error": "%s.%s: no part named %s" % [at, ops[0], Rec.json(id)], "path": "%s.%s" % [at, ops[0]]}
		if ops[0] == "remove":
			var gone := {id: true}; var more := true
			while more:
				more = false
				for p: Variant in parts: if p is Dictionary and p.get("parent") is String and gone.has(p.parent) and not gone.has(p.get("id")): gone[p.get("id")] = true; more = true
			parts = parts.filter(func(p: Variant) -> bool: return not (p is Dictionary and gone.has(p.get("id")))); changed.merge(gone); continue
		var fields: Dictionary = edit.duplicate(); fields.erase("set")
		if fields.has("id"): return {"ok": false, "error": at + ".id: rename by remove + add", "path": at + ".id"}
		var next: Dictionary = parts[found].merged(fields, true)
		if fields.has("parent") and fields.parent == null: next.erase("parent")
		if fields.get("mirror") is bool and not fields.mirror: next.erase("mirror")
		for k: String in FIELDS: if fields.has(k) and fields[k] == null: next.erase(k)
		if fields.has("shape"): for k: String in SHAPE_KEYS: if not fields.has(k): next.erase(k)
		parts[found] = next; changed[id] = true
	var out := normalize({"version": VERSION, "parts": parts}); return out.merged({"changed": changed.keys()}) if out.ok else out

static func _swap_x(v: Array) -> Array: return [Rec.tidy(-v[0])] + v.slice(1)
static func _mirrored(part: Dictionary, parent: Variant) -> Dictionary:
	var out := part.merged({"id": part.id + MIRROR, "position": _swap_x(part.position), "rotation": [part.rotation[0], Rec.tidy(-part.rotation[1]), Rec.tidy(-part.rotation[2])]}, true); out.erase("mirror")
	match part.shape:
		"tube": out.path = part.path.map(_swap_x)
		"extrude":
			out.outline = part.outline.map(_swap_x)
			if part.has("holes"): out.holes = part.holes.map(func(h: Array) -> Array: return h.map(_swap_x))
		"loft": out.sections = part.sections.map(func(s: Dictionary) -> Dictionary:
			if not s.has("points"): return s.merged({"x": Rec.tidy(-s.x)}, true)
			var p: Array = s.points.map(_swap_x); p.reverse(); return {"y": s.y, "points": p})
		"convex": out.points = convex_fractions(part).map(_swap_x); out.erase("seed"); out.erase("facetCount")
	if parent != null: out.parent = parent
	return out
## Every part that is drawn, a parent before what it carries, each with its `matrix` in the frame of the prop. A mirrored part brings what hangs on it.
static func expand(recipe: Dictionary) -> Array:
	var children := {}; var out := []
	for part: Dictionary in recipe.parts: children.get_or_add(part.get("parent", ""), []).append(part)
	for root: Dictionary in children.get("", []): _visit(root, M4.IDENTITY, null, false, children, out)
	return out
static func _visit(part: Dictionary, above: Array, parent: Variant, reflect: bool, children: Dictionary, out: Array) -> void:
	var one := _mirrored(part, parent) if reflect else part.merged({"parent": parent}, true) if parent != null else part.duplicate()
	one.matrix = M4.mul(above, M4.place(one.position, one.rotation)); out.append(one)
	for child: Dictionary in children.get(part.id, []): _visit(child, one.matrix, one.id, reflect, children, out)
	if part.has("mirror") and not reflect: _visit(part, above, parent, true, children, out)

# --------------------------------------------------------- copies and box ---

## The number a word seed stands for: the same in every recipe and in every port.
const _SPACE := "고양이우체부는비오는날에만편지를접는다"
static func seed_number(seed: Variant) -> int:
	if not seed is String: return int(seed)
	var h := 0x811c9dc5; var bytes := _SPACE.to_utf8_buffer(); bytes.append(0); bytes.append_array(Nfc.of(seed).to_utf8_buffer())
	for b in bytes: h = ((h ^ b) * 0x01000193) & 0xFFFFFFFF
	return Rnd.mix(h)
## `stream` keeps two draws of one part apart (the colours of a scatter from its layout).
static func part_seed(part: Dictionary, seed: Variant, stream := 0) -> int: return Rnd.part_seed(part, seed_number(seed) + stream)

## Where the copies of a drawn part stand in its own frame, the first one first; [IDENTITY] without `repeat`.
static func copies(part: Dictionary) -> Array:
	if not part.has("repeat"): return [M4.IDENTITY]
	var r: Dictionary = part.repeat; var none := [0.0, 0.0, 0.0]; var own := M4.place(part.position, part.rotation); var back := M4.invert_rigid(own); var step: Array = r.get("step", none); var pivot: Array = r.get("pivot", none); var turn := M4.place(none, r.get("turn", none))
	var j: Dictionary = r.get("jitter", {}); var rng := Rnd.seeded_random(part_seed(part, j.get("seed", 0), 7)); var out := []; var spin: Array = M4.IDENTITY; var mirrored := Rnd.is_mirror_copy(part)
	var spread := func(key: String) -> float: return (rng.next() * 2.0 - 1.0) * j.get(key, 0.0)
	for k in int(r.count):
		var shift := []; var tilt := []
		for i in 3: shift.append(k * step[i] + spread.call("position"))
		var at := M4.mul(M4.mul(M4.place(pivot, none), M4.mul(spin, M4.place([-pivot[0], -pivot[1], -pivot[2]], none))), M4.place(shift, none))
		for i in 3: tilt.append(spread.call("rotation"))
		var one := M4.place(none, tilt, 1.0 + spread.call("scale"))
		if mirrored: at = M4.reflect_x(at); one = M4.reflect_x(one)
		out.append(M4.mul(back, M4.mul(at, M4.mul(own, one)))); spin = M4.mul(spin, turn)
	return out

## [least, most] corner of a drawn part with its copies.
static func part_box(part: Dictionary) -> Array:
	var lo := [INF, INF, INF]; var hi := [-INF, -INF, -INF]
	for copy: Array in copies(part):
		var m := M4.mul(part.matrix, copy)
		for i in 8:
			var p := M4.at(m, [part.size[0] / 2.0 * (1 if i & 4 else -1), part.size[1] / 2.0 * (1 if i & 2 else -1), part.size[2] / 2.0 * (1 if i & 1 else -1)])
			for k in 3: lo[k] = minf(lo[k], p[k]); hi[k] = maxf(hi[k], p[k])
	return [lo, hi]
## {min, max} of what is drawn; a cutter only takes away.
static func bounds(recipe: Dictionary) -> Dictionary:
	var lo := [INF, INF, INF]; var hi := [-INF, -INF, -INF]
	for part: Dictionary in expand(recipe):
		if part.has("op"): continue
		var b := part_box(part)
		for k in 3: lo[k] = minf(lo[k], b[0][k]); hi[k] = maxf(hi[k], b[1][k])
	return {"min": lo.map(Rec.tidy), "max": hi.map(Rec.tidy)}
## What the record stores: a rectangle with the prop's origin in its middle and the height of the highest point.
static func standing_box(recipe: Dictionary) -> Dictionary:
	var b := bounds(recipe); var wide := func(k: int) -> float: return Rec.tidy(maxf(MIN_EXTENT, 2.0 * maxf(absf(b.min[k]), absf(b.max[k]))))
	return {"footprint": {"width": wide.call(0), "depth": wide.call(2)}, "height": Rec.tidy(maxf(MIN_HEIGHT, b.max[1]))}

# ----------------------------------------------- as far as it can be drawn ---

static var _named := RegEx.create_from_string("^parts\\[([^\\]]*)\\]")
static func _refused_part(r: Dictionary, parts: Array) -> int:
	if r.has("partIndex"): return r.partIndex if r.partIndex < parts.size() else -1
	var m := _named.search(r.path); if m == null: return -1
	var ids := parts.map(Rec.id_of); return ids.rfind(m.get_string(1)) if r.error.ends_with(" is used twice") else ids.find(m.get_string(1))
## The recipe without the parts that are refused, each told in `skipped` [{id?, path, error, example?}]. A refusal no single part causes refuses all of it.
static func normalize_keeping(input: Variant) -> Dictionary:
	var whole := normalize(input); if whole.ok or not JS.field(input, "parts") is Array: return whole.merged({"skipped": []})
	var parts: Array = input.parts.duplicate(); var origin := range(parts.size()); var skipped := []; var gone := {}; var r := whole
	while not r.ok:
		var i := _refused_part(r, parts); if i < 0: return r.merged({"skipped": skipped})
		var id: Variant = Rec.id_of(parts[i]); id = id if id is String else null; var up: Variant = JS.field(parts[i], "parent"); var orphan: bool = up is String and gone.has(up) and not parts.any(func(p: Variant) -> bool: return JS.field(p, "id") is String and p.id == up)
		var own := func(t: String) -> String: return Rec.swap_first(t, "parts[%d]" % i, "parts[%d]" % origin[i]) if r.get("byPosition", false) else t
		var row := {"path": own.call(r.path), "error": "parts[%s]: left out with its parent %s" % ["undefined" if id == null else id, up] if orphan else own.call(r.error)}
		if id != null: row.id = id; gone[id] = true
		if r.has("example") and not orphan: row.example = r.example
		skipped.append(row); parts.remove_at(i); origin.remove_at(i)
		if parts.is_empty(): return whole.merged({"skipped": skipped, "allRefused": true})
		r = normalize(input.merged({"parts": parts}, true))
	return r.merged({"skipped": skipped})
static func _target(edit: Variant) -> Variant:
	if not edit is Dictionary: return null
	for k in ["set", "remove"]: if edit.get(k) is String: return edit[k]
	var id: Variant = JS.field(edit.get("add"), "id"); return id if id is String else null
## Edits one by one, each on what the ones before it left; one that needs a later one is tried again after it.
static func patch_keeping(recipe: Variant, edits: Variant) -> Dictionary:
	var whole := patch(recipe, edits); if whole.ok or not edits is Array or edits.size() < 2 or not normalize(recipe).ok: return whole.merged({"skipped": []})
	var now: Variant = recipe; var waiting := range(edits.size()); var changed := {}; var refused := {}; var read := {}; var landed := true
	while landed and waiting.size():
		landed = false; var still := []
		for i: int in waiting:
			var r := patch(now, [edits[i]])
			if not r.ok: refused[i] = r; still.append(i); continue
			now = r.recipe; landed = true
			for id: Variant in r.changed: changed[id] = true
			for line: String in r.get("read", []): read[line] = true
		waiting = still
	var skipped := waiting.map(func(i: int) -> Dictionary:
		var own := func(t: String) -> String: return "edits[%d]" % i + t.substr(8) if t.begins_with("edits[0]") else t
		var row := {"index": i, "path": own.call(refused[i].path), "error": own.call(refused[i].error)}; var id: Variant = _target(edits[i])
		if id != null: row.id = id
		if refused[i].has("example"): row.example = refused[i].example
		return row)
	if skipped.size() == edits.size(): return whole.merged({"skipped": skipped, "allRefused": true})
	var out := {"ok": true, "recipe": now, "changed": changed.keys(), "skipped": skipped}
	if read.size(): out.read = read.keys()
	return out
