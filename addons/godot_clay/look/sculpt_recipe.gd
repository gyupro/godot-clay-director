extends RefCounted
## addons/godot_clay/look/sculpt_recipe.gd — sculpt recipes: the schema, the refusals, mirrors and parent chains expanded to transforms.
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
##   src/sculpt-recipe.js                normalizeSculptRecipe, expandSculptParts, composeMatrix, mirroredPart, limits
##   src/sculpt-recipe-read.js           tidy, readVector / readUnit / readInteger / readChoice / readHexColor, RecipeError
##   src/sculpt-shapes.js                per-shape keys and readers (blob, box, cylinder, torus, frame)
##   src/sculpt-shapes-curved.js         lathe, tube, extrude readers and mirror hooks
##   src/sculpt-shapes-loft-convex.js    loft, convex readers and mirror hooks (rockPoints lives in sculpt_loft.gd)
##   src/sculpt-scatter-shape.js         scatter reader
##   src/sculpt-part-fields.js, sculpt-surface-fields.js, sculpt-cutters.js   material, finish, detail, gradient, op
## License: AGPL-3.0-or-later (this file and the files that use it, like their source).
##
## A recipe that breaks a rule is REFUSED with the reason, never clamped: normalize() answers {ok: false, error, path}.
## A recipe is a Dictionary like CozyClay's JSON ({version?, parts: [{id, shape, size, ...}]}); numbers may be int or float, a
## vector may be an Array or a Vector3, a colour "#rgb" / "#rrggbb" or a Color. `null` for a field counts as absent.

const N := preload("res://addons/godot_clay/look/sculpt_noise.gd")
const Crv := preload("res://addons/godot_clay/look/sculpt_curve.gd")
const Loft := preload("res://addons/godot_clay/look/sculpt_loft.gd")

const RECIPE_VERSION := 1
const MAX_PARTS := 48
const MIN_EXTENT := 0.005
const MAX_EXTENT := 20.0
const MAX_OFFSET := 20.0
const MAX_DEPTH := 8
const MAX_SCATTER_ITEMS := 12000
const DEFAULT_COLOR := "#c2c6c8"
const MIRROR_SUFFIX := ".mirror"
const MIN_THICKNESS := 0.005
const SCATTER_ITEMS := ["blade", "tuft", "flower", "leaf", "pebble", "twig"]
const SCATTER_MAX_COUNT := 4000
## material-presets.js MATERIAL_PRESETS / MATERIAL_FINISHES (names only; the look factory owns the numbers)
const MATERIAL_PRESETS := ["clay", "wood", "straw", "stone", "brick", "concrete", "metal", "glass", "ceramic", "plastic", "rubber", "fabric", "paper", "foliage"]
const MATERIAL_FINISHES := ["matte", "satin", "gloss"]

const SHAPES := ["blob", "box", "cylinder", "torus", "frame", "lathe", "tube", "extrude", "loft", "convex", "scatter"]
const SHAPE_KEYS := {
	"blob": ["roundness", "taper"],
	"box": ["roundness"],
	"cylinder": ["taper"],
	"torus": [],
	"frame": ["border"],
	"lathe": ["profile", "smooth"],
	"tube": ["path", "thickness", "taper", "closed"],
	"extrude": ["outline", "holes", "roundness"],
	"loft": ["sections", "smooth"],
	"convex": ["points", "seed", "facetCount", "facets"],
	"scatter": ["item", "count", "seed", "spread"],
}
const FIELD_KEYS := ["material", "finish", "detail", "gradient", "op"]
const DETAIL_SCALE_DEFAULT := 4.0

var err := ""
var err_path := ""


# ----------------------------------------------------------------- reading ---


func _fail(path: String, message: String) -> void:
	if err == "":
		err = "%s: %s" % [path, message]
		err_path = path


static func tidy(value: float) -> float:
	var r := floorf(value * 1e4 + 0.5) / 1e4
	return 0.0 if r == 0.0 else r


static func _is_num(v: Variant) -> bool:
	return (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and is_finite(float(v))


static func _is_int(v: Variant) -> bool:
	return _is_num(v) and float(v) == floorf(float(v))


static func _json(v: Variant) -> String:
	return JSON.stringify(v) if typeof(v) != TYPE_VECTOR3 else str(v)


static func _present(raw: Dictionary, key: String) -> bool:
	return raw.has(key) and raw[key] != null


## Three numbers from an Array or a Vector3. `kind`: "extent" (size), "offset" (position), "free" (rotation).
func _read_vector(value: Variant, path: String, fallback: Variant, kind: String) -> Vector3:
	if value == null and fallback != null:
		return fallback
	var comps: Array = []
	if typeof(value) == TYPE_VECTOR3:
		comps = [value.x, value.y, value.z]
	elif typeof(value) == TYPE_ARRAY or typeof(value) == TYPE_PACKED_FLOAT32_ARRAY or typeof(value) == TYPE_PACKED_FLOAT64_ARRAY:
		for c in value:
			comps.append(c)
	if comps.size() != 3 or not (_is_num(comps[0]) and _is_num(comps[1]) and _is_num(comps[2])):
		_fail(path, "must be three numbers [x, y, z], got %s" % _json(value))
		return Vector3.ZERO
	for axis in 3:
		var c := float(comps[axis])
		if kind == "extent" and (c < MIN_EXTENT or c > MAX_EXTENT):
			_fail("%s[%d]" % [path, axis], "extent must be %s-%s m, got %s" % [MIN_EXTENT, MAX_EXTENT, c])
			return Vector3.ZERO
		if kind == "offset" and absf(c) > MAX_OFFSET:
			_fail("%s[%d]" % [path, axis], "must be within +-%s m, got %s" % [MAX_OFFSET, c])
			return Vector3.ZERO
	return Vector3(tidy(float(comps[0])), tidy(float(comps[1])), tidy(float(comps[2])))


func _read_unit(value: Variant, path: String, fallback: float, lo: float, hi: float) -> float:
	if value == null:
		return fallback
	if not _is_num(value) or float(value) < lo or float(value) > hi:
		_fail(path, "must be a number from %s to %s, got %s" % [lo, hi, _json(value)])
		return fallback
	return tidy(float(value))


func _read_integer(value: Variant, path: String, fallback: Variant, lo: int, hi: int) -> int:
	if value == null and fallback != null:
		return int(fallback)
	if not _is_int(value) or int(value) < lo or int(value) > hi:
		_fail(path, "must be a whole number from %d to %d, got %s" % [lo, hi, _json(value)])
		return 0
	return int(value)


func _read_choice(value: Variant, path: String, fallback: Variant, choices: Array) -> String:
	if value == null and fallback != null:
		return str(fallback)
	if typeof(value) != TYPE_STRING or not choices.has(value):
		_fail(path, "must be one of %s; got %s" % [", ".join(choices), _json(value)])
		return ""
	return value


func _read_bool(value: Variant, path: String, fallback: bool) -> bool:
	if value == null:
		return fallback
	if typeof(value) != TYPE_BOOL:
		_fail(path, "must be true or false, got %s" % _json(value))
		return fallback
	return value


## `#rgb` or `#rrggbb` (the `#` optional), or a Color, as lower-case `#rrggbb`.
func _read_hex(value: Variant, path: String) -> String:
	if typeof(value) == TYPE_COLOR:
		return "#" + (value as Color).to_html(false)
	var text := str(value).strip_edges() if typeof(value) == TYPE_STRING else ""
	if text.begins_with("#"):
		text = text.substr(1)
	if (text.length() == 3 or text.length() == 6) and text.is_valid_hex_number(false):
		text = text.to_lower()
		if text.length() == 3:
			text = text[0] + text[0] + text[1] + text[1] + text[2] + text[2]
		return "#" + text
	_fail(path, "colour must be #rgb or #rrggbb, got %s" % _json(value))
	return DEFAULT_COLOR


## A fresh list of points, each `dims` numbers in [lo, hi]: an Array of PackedFloat64Array.
func _read_points(value: Variant, path: String, dims: int, label: String, counts: Array, lo: float, hi: float) -> Array:
	if typeof(value) != TYPE_ARRAY or value.size() < counts[0] or value.size() > counts[1]:
		_fail(path, "must be a list of %d-%d points %s, got %s" % [counts[0], counts[1], label, ("%d points" % value.size()) if typeof(value) == TYPE_ARRAY else _json(value)])
		return []
	var out: Array = []
	for i in value.size():
		var point: Variant = value[i]
		if typeof(point) != TYPE_ARRAY or point.size() != dims:
			_fail("%s[%d]" % [path, i], "must be %d numbers %s, got %s" % [dims, label, _json(point)])
			return []
		var q := PackedFloat64Array()
		for axis in dims:
			if not _is_num(point[axis]):
				_fail("%s[%d]" % [path, i], "must be %d numbers %s, got %s" % [dims, label, _json(point)])
				return []
			var c := float(point[axis])
			if c < lo or c > hi:
				_fail("%s[%d][%d]" % [path, i, axis], "must be from %s to %s, got %s" % [lo, hi, c])
				return []
			q.append(tidy(c))
		out.append(q)
	return out


## An outline or hole: x and y as fractions of size, any winding, no repeated point.
func _read_loop(value: Variant, path: String, counts: Array) -> Array:
	var loop := _read_points(value, path, 2, "[x, y]", counts, -0.5, 0.5)
	if err != "":
		return []
	for i in loop.size():
		var p: PackedFloat64Array = loop[i]
		var prev: PackedFloat64Array = loop[(i + loop.size() - 1) % loop.size()]
		if p[0] == prev[0] and p[1] == prev[1]:
			_fail("%s[%d]" % [path, i], "repeats the point before it" if i > 0 else "repeats the last point; the loop closes by itself")
			return []
	return loop


func _read_fields(value: Variant, path: String, keys: Array) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY:
		_fail(path, "must be an object { %s }, got %s" % [", ".join(keys), _json(value)])
		return {}
	for key in value.keys():
		if not keys.has(key):
			_fail("%s.%s" % [path, key], "unknown key (allowed: %s)" % ", ".join(keys))
			return {}
	return value


# ------------------------------------------------------------ shape readers ---


func _read_shape(raw: Dictionary, part: Dictionary, where: String) -> void:
	match part.shape:
		"blob":
			part.roundness = _read_unit(raw.get("roundness"), where + ".roundness", 0.5, 0.0, 1.0)
			part.taper = _read_unit(raw.get("taper"), where + ".taper", 0.0, -1.0, 1.0)
		"box":
			part.roundness = _read_unit(raw.get("roundness"), where + ".roundness", 0.1, 0.0, 1.0)
		"cylinder":
			part.taper = _read_unit(raw.get("taper"), where + ".taper", 0.0, -1.0, 1.0)
		"torus":
			if part.size.z >= minf(part.size.x, part.size.y):
				_fail(where + ".size", "a torus's tube (size[2]) must be thinner than its outer diameter")
		"frame":
			var limit := minf(part.size.x, part.size.y) / 2.0
			var border: Variant = tidy(minf(part.size.x, part.size.y) * 0.15) if raw.get("border") == null else raw.border
			if not _is_num(border) or float(border) <= 0.0 or float(border) >= limit:
				_fail(where + ".border", "must be above 0 and below half the frame's smaller side (%s m), got %s" % [tidy(limit), _json(raw.get("border"))])
				return
			part.border = tidy(float(border))
		"lathe":
			_read_lathe(raw, part, where)
		"tube":
			_read_tube(raw, part, where)
		"extrude":
			_read_extrude(raw, part, where)
		"loft":
			part.sections = _read_sections(raw.get("sections"), where)
			part.smooth = _read_bool(raw.get("smooth"), where + ".smooth", true)
		"convex":
			_read_convex(raw, part, where)
		"scatter":
			part.item = _read_choice(raw.get("item"), where + ".item", null, SCATTER_ITEMS)
			part.count = _read_integer(raw.get("count"), where + ".count", null, 1, SCATTER_MAX_COUNT)
			part.seed = _read_integer(raw.get("seed"), where + ".seed", 0, 0, 999999)
			part.spread = _read_choice(raw.get("spread"), where + ".spread", "ground", ["ground", "shell"])


func _read_lathe(raw: Dictionary, part: Dictionary, where: String) -> void:
	var profile := _read_points(raw.get("profile"), where + ".profile", 2, "[r, y]", [3, 32], 0.0, 1.0)
	if err != "":
		return
	for i in range(1, profile.size()):
		if profile[i][1] < profile[i - 1][1]:
			_fail("%s.profile[%d][1]" % [where, i], "y must not go down the profile (%s after %s); list it from bottom (0) to top (1)" % [profile[i][1], profile[i - 1][1]])
			return
	if profile[profile.size() - 1][1] == profile[0][1]:
		_fail(where + ".profile", "must climb: the last y must be above the first")
		return
	var any_r := false
	for p in profile:
		if p[0] != 0.0:
			any_r = true
	if not any_r:
		_fail(where + ".profile", "has every r at 0, so nothing would be drawn")
		return
	part.profile = profile
	part.smooth = _read_bool(raw.get("smooth"), where + ".smooth", true)


func _read_tube(raw: Dictionary, part: Dictionary, where: String) -> void:
	part.path = _read_points(raw.get("path"), where + ".path", 3, "[x, y, z]", [2, 32], -0.5, 0.5)
	if err != "":
		return
	var smallest := minf(part.size.x, minf(part.size.y, part.size.z))
	var thickness: Variant = raw.get("thickness")
	if not _is_num(thickness) or float(thickness) < MIN_THICKNESS or float(thickness) > smallest:
		_fail(where + ".thickness", "must be the tube's diameter in metres, from %s to the part's smallest size (%s m), got %s" % [MIN_THICKNESS, tidy(smallest), _json(thickness)])
		return
	part.thickness = tidy(float(thickness))
	part.taper = _read_unit(raw.get("taper"), where + ".taper", 0.0, -1.0, 1.0)
	part.closed = _read_bool(raw.get("closed"), where + ".closed", false)
	if part.closed and part.taper != 0.0:
		_fail(where + ".taper", "a closed tube cannot taper: its two ends meet")
		return
	if part.closed and part.path.size() < 3:
		_fail(where + ".path", "a closed tube needs at least 3 points")
		return
	var knots: Array = []
	for point in part.path:
		var q := PackedFloat64Array()
		for axis in 3:
			q.append(point[axis] * (part.size[axis] - part.thickness))
		knots.append(q)
	for i in knots.size():
		if i == 0 and not part.closed:
			continue
		var before: PackedFloat64Array = knots[(i + knots.size() - 1) % knots.size()]
		var d := 0.0
		for axis in 3:
			d += pow(knots[i][axis] - before[axis], 2.0)
		if sqrt(d) < 1e-6:
			_fail("%s.path[%d]" % [where, i], "sits on the point before it once fitted to the size" if i > 0 else "repeats the last point; a closed path joins its ends by itself")
			return


func _read_extrude(raw: Dictionary, part: Dictionary, where: String) -> void:
	part.outline = _read_loop(raw.get("outline"), where + ".outline", [3, 64])
	if err != "":
		return
	var raw_holes: Variant = raw.get("holes")
	if raw_holes != null and (typeof(raw_holes) != TYPE_ARRAY or raw_holes.size() > 4):
		_fail(where + ".holes", "must be a list of at most 4 hole outlines, got %s" % _json(raw_holes).substr(0, 60))
		return
	var holes: Array = []
	if raw_holes != null:
		for i in raw_holes.size():
			holes.append(_read_loop(raw_holes[i], "%s.holes[%d]" % [where, i], [3, 32]))
			if err != "":
				return
	var names: Array[String] = [where + ".outline"]
	for i in holes.size():
		names.append("%s.holes[%d]" % [where, i])
	var all_loops: Array = [part.outline]
	all_loops.append_array(holes)
	var crossing := Crv.loop_crossing(all_loops)
	if not crossing.is_empty():
		var a: Dictionary = crossing.a
		var b: Dictionary = crossing.b
		var other := "another of its edges" if a.loop == b.loop else "%s (edge %d)" % [names[b.loop], b.edge]
		_fail(names[a.loop], "edge %d (point %d to the next) touches or crosses %s; an outline must not cross itself or its holes" % [a.edge, a.edge, other])
		return
	for i in all_loops.size():
		if absf(Crv.signed_area(all_loops[i])) < 1e-5:
			_fail(names[i], "encloses no area")
			return
	for i in holes.size():
		if not Crv.inside_loop(holes[i][0], part.outline):
			_fail(names[i + 1], "must lie inside the outline")
			return
		for j in holes.size():
			if j != i and Crv.inside_loop(holes[i][0], holes[j]):
				_fail(names[i + 1], "must not lie inside another hole")
				return
	if not holes.is_empty():
		part.holes = holes
	part.roundness = _read_unit(raw.get("roundness"), where + ".roundness", 0.1, 0.0, 1.0)


func _read_number(value: Variant, path: String, lo: float, hi: float) -> float:
	if not _is_num(value) or float(value) < lo or float(value) > hi:
		_fail(path, "must be a number from %s to %s, got %s" % [lo, hi, _json(value)])
		return 0.0
	return tidy(float(value))


func _read_list(value: Variant, path: String, counts: Array, what: String) -> Array:
	if typeof(value) != TYPE_ARRAY or value.size() < counts[0] or value.size() > counts[1]:
		_fail(path, "must be %d-%d %s, got %s" % [counts[0], counts[1], what, str(value.size()) if typeof(value) == TYPE_ARRAY else _json(value)])
		return []
	return value


func _read_point(value: Variant, path: String, axes: Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	if typeof(value) != TYPE_ARRAY or value.size() != axes.size():
		_fail(path, "must be [%s] fractions of size, got %s" % [", ".join(axes), _json(value)])
		return out
	for k in axes.size():
		out.append(_read_number(value[k], "%s[%d]" % [path, k], -0.5, 0.5))
		if err != "":
			return PackedFloat64Array()
	return out


func _crossing_edges(points: Array) -> Array:
	var n := points.size()
	for i in n:
		for j in range(i + 2, n):
			if i == 0 and j == n - 1:
				continue
			var a: PackedFloat64Array = points[i]
			var b: PackedFloat64Array = points[(i + 1) % n]
			var c: PackedFloat64Array = points[j]
			var d: PackedFloat64Array = points[(j + 1) % n]
			if _cross2(a, b, c) * _cross2(a, b, d) < 0.0 and _cross2(c, d, a) * _cross2(c, d, b) < 0.0:
				return [i, j]
	return []


static func _cross2(o: PackedFloat64Array, a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])


func _read_section(raw: Variant, path: String) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		_fail(path, "must be { y, points } or { y, w, d }")
		return {}
	var outline: bool = raw.has("points")
	var allowed: Array = ["y", "points"] if outline else ["y", "w", "d", "x", "z", "roundness"]
	for key in raw.keys():
		if not allowed.has(key):
			_fail("%s.%s" % [path, key], "unknown key (a section is { y, points } or { y, w, d, x, z, roundness })")
			return {}
	var y := _read_number(raw.get("y"), path + ".y", 0.0, 1.0)
	if err != "":
		return {}
	if outline:
		var list := _read_list(raw.points, path + ".points", [3, 24], "[x, z] points")
		if err != "":
			return {}
		var points: Array = []
		for i in list.size():
			points.append(_read_point(list[i], "%s.points[%d]" % [path, i], ["x", "z"]))
			if err != "":
				return {}
		var crossing := _crossing_edges(points)
		if not crossing.is_empty():
			_fail(path + ".points", "edges %d and %d cross; list the outline in order around the section" % [crossing[0], crossing[1]])
			return {}
		if absf(Loft.signed_area2(points)) < 1e-6:
			_fail(path + ".points", "the outline encloses no area")
			return {}
		return {"y": y, "points": points}
	var section := {"y": y, "w": _read_number(raw.get("w"), path + ".w", 0.01, 1.0), "d": _read_number(raw.get("d"), path + ".d", 0.01, 1.0)}
	if err != "":
		return {}
	for pair in [["x", "w"], ["z", "d"]]:
		section[pair[0]] = _read_unit(raw.get(pair[0]), "%s.%s" % [path, pair[0]], 0.0, -0.5, 0.5)
		if absf(section[pair[0]]) + section[pair[1]] / 2.0 > 0.5 + 1e-9:
			_fail("%s.%s" % [path, pair[0]], "the section reaches past the part's side: |%s| + %s/2 must be at most 0.5" % [pair[0], pair[1]])
			return {}
	section.roundness = _read_unit(raw.get("roundness"), path + ".roundness", 0.25, 0.0, 1.0)
	return section


func _read_sections(value: Variant, where: String) -> Array:
	var path := where + ".sections"
	var list := _read_list(value, path, [2, 12], "sections")
	if err != "":
		return []
	var sections: Array = []
	for k in list.size():
		sections.append(_read_section(list[k], "%s[%d]" % [path, k]))
		if err != "":
			return []
	for k in range(1, sections.size()):
		if sections[k].y <= sections[k - 1].y:
			_fail("%s[%d].y" % [path, k], "must be above the section before it (sections run bottom to top)")
			return []
	if sections[0].y != 0.0 or sections[sections.size() - 1].y != 1.0:
		_fail(path, "the first section must sit at y 0 and the last at y 1 (size[1] is the loft's full height)")
		return []
	return sections


## Points [x, y, z] that span no volume would hull into a flat, broken mesh.
static func _hull_depth(points: Array) -> float:
	var spread := func(k: int) -> float:
		var lo := INF
		var hi := -INF
		for p in points:
			lo = minf(lo, p[k])
			hi = maxf(hi, p[k])
		return hi - lo
	var axis := 0
	for k in [1, 2]:
		if spread.call(k) > spread.call(axis):
			axis = k
	var a: Vector3 = Vector3(points[0][0], points[0][1], points[0][2])
	var b: Vector3 = a
	for p in points:
		var v := Vector3(p[0], p[1], p[2])
		if v[axis] < a[axis]:
			a = v
		if v[axis] > b[axis]:
			b = v
	var line := b - a
	var off := func(v: Vector3) -> float:
		return line.cross(v - a).length() / (line.length() if line.length() > 0.0 else 1.0)
	var c := Vector3(points[0][0], points[0][1], points[0][2])
	for p in points:
		var v := Vector3(p[0], p[1], p[2])
		if off.call(v) > off.call(c):
			c = v
	var normal := line.cross(c - a)
	var nl := normal.length() if normal.length() > 0.0 else 1.0
	var far := 0.0
	for p in points:
		far = maxf(far, absf((Vector3(p[0], p[1], p[2]) - a).dot(normal)) / nl)
	return minf(line.length(), minf(off.call(c), far))


func _read_convex(raw: Dictionary, part: Dictionary, where: String) -> void:
	var has_points := _present(raw, "points")
	var has_seed := _present(raw, "seed")
	if has_points == has_seed:
		_fail(where + ".points", "give either points: [[x, y, z]...] or seed (a random rock), not both")
		return
	if has_points:
		if _present(raw, "facetCount") and raw.get("seed") != null:
			_fail(where + ".facetCount", "applies to a seeded rock; points already set the facets")
			return
		var list := _read_list(raw.points, where + ".points", [4, 48], "[x, y, z] points")
		if err != "":
			return
		var points: Array = []
		for i in list.size():
			points.append(_read_point(list[i], "%s.points[%d]" % [where, i], ["x", "y", "z"]))
			if err != "":
				return
		part.points = points
		if _hull_depth(points) < 0.02:
			_fail(where + ".points", "the points lie (nearly) on one line or plane; a hull needs depth in all three directions")
			return
	else:
		if not _is_int(raw.seed) or raw.seed < 0 or raw.seed > 2147483647:
			_fail(where + ".seed", "must be a whole number from 0 to 2147483647, got %s" % _json(raw.seed))
			return
		part.seed = int(raw.seed)
		var facet_count: Variant = raw.facetCount if _present(raw, "facetCount") else 16
		if not _is_int(facet_count) or facet_count < 6 or facet_count > 40:
			_fail(where + ".facetCount", "must be a whole number from 6 to 40, got %s" % _json(raw.get("facetCount")))
			return
		part.facetCount = int(facet_count)
	part.facets = _read_bool(raw.get("facets"), where + ".facets", true)


# ----------------------------------------------------------------- fields ---


func _read_fields_of_part(raw: Dictionary, part: Dictionary, where: String) -> void:
	if raw.has("material") and raw.material != null:
		if not MATERIAL_PRESETS.has(raw.material):
			_fail(where + ".material", "must be one of %s; got %s" % [", ".join(MATERIAL_PRESETS), _json(raw.material)])
			return
		part.material = raw.material
	if raw.has("finish") and raw.finish != null:
		if not MATERIAL_FINISHES.has(raw.finish):
			_fail(where + ".finish", "must be one of %s; got %s" % [", ".join(MATERIAL_FINISHES), _json(raw.finish)])
			return
		part.finish = raw.finish
	if raw.has("detail"):
		var at := where + ".detail"
		if part.shape == "scatter":
			_fail(at, "does not apply to a scatter: its items are already small; lump the part under it instead")
			return
		var detail := _read_fields(raw.detail, at, ["amount", "scale", "seed"])
		if err != "":
			return
		if detail.get("amount") == null:
			_fail(at + ".amount", "is required: the bump height from 0 (smooth) to 1 (very lumpy)")
			return
		part.detail = {
			"amount": _read_unit(detail.get("amount"), at + ".amount", 0.0, 0.0, 1.0),
			"scale": _read_unit(detail.get("scale"), at + ".scale", DETAIL_SCALE_DEFAULT, 1.0, 12.0),
			"seed": _read_integer(detail.get("seed"), at + ".seed", 0, 0, 999999),
		}
	if raw.has("gradient"):
		var at := where + ".gradient"
		var gradient := _read_fields(raw.gradient, at, ["color", "axis", "from", "to"])
		if err != "":
			return
		if gradient.get("color") == null:
			_fail(at + ".color", "is required: the #rrggbb colour the part blends into")
			return
		part.gradient = {
			"color": _read_hex(gradient.color, at + ".color"),
			"axis": _read_choice(gradient.get("axis"), at + ".axis", "y", ["y", "x", "z"]),
			"from": _read_unit(gradient.get("from"), at + ".from", 0.0, 0.0, 1.0),
			"to": _read_unit(gradient.get("to"), at + ".to", 1.0, 0.0, 1.0),
		}
	if raw.has("op"):
		if raw.op != "subtract" and raw.op != "intersect":
			_fail(where + ".op", "must be \"subtract\" or \"intersect\", got %s" % _json(raw.op))
			return
		if not part.has("parent"):
			_fail(where + ".op", "a cutter needs a parent: the part it cuts")
			return
		part.op = raw.op


func _normalize_part(raw: Variant, index: int) -> Dictionary:
	var at := "parts[%d]" % index
	if typeof(raw) != TYPE_DICTIONARY:
		_fail(at, "must be an object")
		return {}
	var allowed: Array = ["id", "shape", "size", "position", "rotation", "color", "parent", "mirror"]
	for k in SHAPE_KEYS.values():
		for key in k:
			if not allowed.has(key):
				allowed.append(key)
	allowed.append_array(FIELD_KEYS)
	for key in raw.keys():
		if not allowed.has(key):
			_fail("%s.%s" % [at, key], "unknown key (allowed: %s)" % ", ".join(allowed))
			return {}
	var id_re := RegEx.create_from_string("^[a-z0-9][a-z0-9-]{0,39}$")
	if typeof(raw.get("id")) != TYPE_STRING or id_re.search(raw.id) == null:
		_fail(at + ".id", "must be 1-40 characters of a-z, 0-9 and -, starting with a letter or digit; got %s" % _json(raw.get("id")))
		return {}
	var where := "parts[%s]" % raw.id
	if typeof(raw.get("shape")) != TYPE_STRING or not SHAPES.has(raw.shape):
		_fail(where + ".shape", "must be one of %s; got %s" % [", ".join(SHAPES), _json(raw.get("shape"))])
		return {}
	var spec_keys: Array = SHAPE_KEYS[raw.shape]
	for k in SHAPE_KEYS.values():
		for key in k:
			if raw.has(key) and not spec_keys.has(key):
				_fail("%s.%s" % [where, key], "does not apply to a %s" % raw.shape)
				return {}
	var size := _read_vector(raw.get("size"), where + ".size", null, "extent")
	if err != "":
		return {}
	var position := _read_vector(raw.get("position"), where + ".position", Vector3.ZERO, "offset")
	if err != "":
		return {}
	var rot := _read_vector(raw.get("rotation"), where + ".rotation", Vector3.ZERO, "free")
	if err != "":
		return {}
	rot = Vector3(tidy(_wrap_degrees(rot.x)), tidy(_wrap_degrees(rot.y)), tidy(_wrap_degrees(rot.z)))
	if raw.has("parent") and raw.parent != null and (typeof(raw.parent) != TYPE_STRING or raw.parent == ""):
		_fail(where + ".parent", "must be another part's id")
		return {}
	if raw.has("mirror") and raw.mirror != null and typeof(raw.mirror) != TYPE_BOOL:
		_fail(where + ".mirror", "must be true or false")
		return {}
	var part := {
		"id": raw.id,
		"shape": raw.shape,
		"size": size,
		"position": position,
		"rotation": rot,
		"color": DEFAULT_COLOR if raw.get("color") == null else _read_hex(raw.color, where + ".color"),
	}
	if raw.has("parent") and raw.parent != null:
		part.parent = raw.parent
	if raw.get("mirror") == true:
		part.mirror = true
	_read_shape(raw, part, where)
	if err != "":
		return {}
	_read_fields_of_part(raw, part, where)
	if err != "":
		return {}
	return part


static func _wrap_degrees(deg: float) -> float:
	var wrapped := fmod(fmod(deg + 180.0, 360.0) + 360.0, 360.0) - 180.0
	return 180.0 if wrapped == -180.0 else wrapped


## Depth of every part in the parent forest, refusing unknown parents and cycles.
func _check_depths(parts: Array) -> void:
	var by_id := {}
	for part in parts:
		by_id[part.id] = part
	var depths := {}
	for part in parts:
		var chain: Array[String] = [part.id]
		var cur: Dictionary = part
		var depth := 0
		while cur.has("parent"):
			if not by_id.has(cur.parent):
				_fail("parts[%s].parent" % cur.id, "no part named \"%s\"" % cur.parent)
				return
			if chain.has(cur.parent):
				_fail("parts[%s].parent" % part.id, "parents form a cycle")
				return
			chain.append(cur.parent)
			cur = by_id[cur.parent]
			depth += 1
			if depth > MAX_DEPTH:
				_fail("parts[%s].parent" % part.id, "parent chain is deeper than %d" % MAX_DEPTH)
				return
		depths[part.id] = depth
	# A mirror inside a mirrored subtree would mint the same `.mirror` id twice.
	for part in parts:
		if not part.get("mirror", false):
			continue
		var up: Variant = by_id.get(part.get("parent", ""))
		while up != null:
			if up.get("mirror", false):
				_fail("parts[%s].mirror" % part.id, "\"%s\" above it is already mirrored, which copies this part too" % up.id)
				return
			up = by_id.get(up.get("parent", ""))


func _check_cutters(parts: Array) -> void:
	var by_id := {}
	for part in parts:
		by_id[part.id] = part
	for part in parts:
		var parent: Variant = by_id.get(part.get("parent", ""))
		if part.has("op") and parent != null and parent.shape == "scatter":
			_fail("parts[%s].op" % part.id, "\"%s\" is a scatter, which is drawn as instances and cannot be cut" % parent.id)
			return
		if parent == null or not parent.has("op"):
			continue
		if part.has("op"):
			_fail("parts[%s].parent" % part.id, "\"%s\" is a cutter, and a cutter only cuts drawn parts; give this one parent \"%s\" so both cut it" % [parent.id, parent.parent])
		else:
			_fail("parts[%s].parent" % part.id, "\"%s\" is a cutter (op), which is not drawn and cannot carry parts; use parent \"%s\" instead" % [parent.id, parent.parent])
		return


func _normalize(input: Variant) -> Dictionary:
	if typeof(input) != TYPE_DICTIONARY:
		_fail("recipe", "must be an object with a parts array")
		return {}
	for key in input.keys():
		if key != "version" and key != "parts":
			_fail("recipe." + str(key), "unknown key (allowed: version, parts)")
			return {}
	if input.get("version") != null and not (_is_num(input.version) and int(input.version) == RECIPE_VERSION):
		_fail("recipe.version", "only version %d is understood, got %s" % [RECIPE_VERSION, _json(input.version)])
		return {}
	if typeof(input.get("parts")) != TYPE_ARRAY or input.parts.is_empty():
		_fail("recipe.parts", "must be a non-empty array")
		return {}
	var parts: Array = []
	for i in input.parts.size():
		parts.append(_normalize_part(input.parts[i], i))
		if err != "":
			return {}
	var seen := {}
	for part in parts:
		if seen.has(part.id):
			_fail("parts[%s].id" % part.id, "is used twice")
			return {}
		seen[part.id] = true
	_check_depths(parts)
	if err != "":
		return {}
	_check_cutters(parts)
	if err != "":
		return {}
	var recipe := {"version": RECIPE_VERSION, "parts": parts}
	var drawn := expand_parts(recipe)
	if drawn.size() > MAX_PARTS:
		_fail("recipe.parts", "expands to %d parts with mirrors; the limit is %d" % [drawn.size(), MAX_PARTS])
		return {}
	var items := 0
	for part in drawn:
		if part.shape == "scatter":
			items += int(part.count)
	if items > MAX_SCATTER_ITEMS:
		_fail("recipe.parts", "scatter parts draw %d items with mirrors; the limit is %d" % [items, MAX_SCATTER_ITEMS])
		return {}
	return recipe


## The recipe as the record stores it, or the reason it cannot be drawn: {ok: true, recipe} or {ok: false, error, path}.
static func normalize(input: Variant) -> Dictionary:
	var reader := new()
	var recipe := reader._normalize(input)
	if reader.err != "":
		return {"ok": false, "error": reader.err, "path": reader.err_path}
	return {"ok": true, "recipe": recipe}


# ----------------------------------------------------------------- expand ---


## Column-major 4x4 of CozyClay (three's layout, rotation order XYZ) as a Transform3D.
static func compose_matrix(position: Vector3, rotation_deg: Vector3) -> Transform3D:
	var x := deg_to_rad(rotation_deg.x)
	var y := deg_to_rad(rotation_deg.y)
	var z := deg_to_rad(rotation_deg.z)
	var a := cos(x)
	var b := sin(x)
	var c := cos(y)
	var d := sin(y)
	var e := cos(z)
	var f := sin(z)
	var ae := a * e
	var af := a * f
	var be := b * e
	var bf := b * f
	var basis := Basis(
		Vector3(c * e, af + be * d, bf - ae * d),
		Vector3(-c * f, ae - bf * d, be + af * d),
		Vector3(d, -b * c, a * c))
	return Transform3D(basis, position)


static func _mirrored_part(part: Dictionary, parent_id: String) -> Dictionary:
	var copy := part.duplicate()
	copy.id = part.id + MIRROR_SUFFIX
	var p: Vector3 = part.position
	var r: Vector3 = part.rotation
	copy.position = Vector3(tidy(-p.x), p.y, p.z)
	copy.rotation = Vector3(r.x, tidy(-r.y), tidy(-r.z))
	copy.erase("mirror")
	match copy.shape:
		"tube":
			var path: Array = []
			for q in copy.path:
				path.append(PackedFloat64Array([tidy(-q[0]), q[1], q[2]]))
			copy.path = path
		"extrude":
			copy.outline = _flip_x(copy.outline)
			if copy.has("holes"):
				var holes: Array = []
				for h in copy.holes:
					holes.append(_flip_x(h))
				copy.holes = holes
		"loft":
			var sections: Array = []
			for s in copy.sections:
				if s.has("points"):
					var pts: Array = []
					for q in s.points:
						pts.append(PackedFloat64Array([tidy(-q[0]), q[1]]))
					pts.reverse()
					sections.append({"y": s.y, "points": pts})
				else:
					var t: Dictionary = s.duplicate()
					t.x = tidy(-s.x)
					sections.append(t)
			copy.sections = sections
		"convex":
			var pts: Array = []
			for q in Loft.convex_fractions(copy):
				pts.append(PackedFloat64Array([tidy(-q[0]), q[1], q[2]]))
			copy.points = pts
			copy.erase("seed")
			copy.erase("facetCount")
	if parent_id != "":
		copy.parent = parent_id
	return copy


static func _flip_x(loop: Array) -> Array:
	var out: Array = []
	for q in loop:
		out.append(PackedFloat64Array([tidy(-q[0]), q[1]]))
	return out


## Every part that will be drawn, in parent-before-child order, with its object-frame `matrix` (Transform3D). A mirrored part
## brings its whole subtree with it: a pupil on a mirrored eye shows up in both eyes. `recipe` must be normalized.
static func expand_parts(recipe: Dictionary) -> Array:
	var children := {}
	for part in recipe.parts:
		var key: String = part.get("parent", "")
		if not children.has(key):
			children[key] = []
		children[key].append(part)
	var out: Array = []
	for root in children.get("", []):
		_visit(root, Transform3D.IDENTITY, "", false, children, out)
	return out


static func _visit(part: Dictionary, parent_matrix: Transform3D, parent_id: String, reflect: bool, children: Dictionary, out: Array) -> void:
	var placed: Dictionary
	if reflect:
		placed = _mirrored_part(part, parent_id)
	else:
		placed = part.duplicate()
		if parent_id != "":
			placed.parent = parent_id
	var matrix := parent_matrix * compose_matrix(placed.position, placed.rotation)
	var entry := placed.duplicate()
	entry.matrix = matrix
	out.append(entry)
	for child in children.get(part.id, []):
		_visit(child, matrix, placed.id, reflect, children, out)
	if part.get("mirror", false) and not reflect:
		var mirror := _mirrored_part(part, parent_id)
		var mirror_matrix := parent_matrix * compose_matrix(mirror.position, mirror.rotation)
		var m_entry := mirror.duplicate()
		m_entry.matrix = mirror_matrix
		out.append(m_entry)
		for child in children.get(part.id, []):
			_visit(child, mirror_matrix, mirror.id, true, children, out)
