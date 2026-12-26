extends RefCounted
## Words in the set: solid letters of Helvetiker Bold, the original's own typeface, or flat lettering in the system's sans, which has Hangul and Han. Both fill the box words.gd measures.
## Ported from CozyClay 3.3.10: src/text/text-object.jsx, and from three.js r187 (MIT) FontLoader, ShapePath.toShapes, ExtrudeGeometry without bevel.      License: AGPL-3.0-or-later (godot_clay).
## Flat lettering is a picture on a card there and a flat mesh of the same outlines here: the same place and size, a sharp edge at any distance.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Words := preload("res://addons/godot_clay/stage/words.gd")
const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")
const Earcut := preload("res://addons/godot_clay/look/sculpt_earcut.gd")
const Sculpt := preload("res://addons/godot_clay/look/clay_sculpt.gd")
const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
const TYPEFACE := "res://addons/godot_clay/stage/fonts/helvetiker-bold.typeface.json"
const FAMILY := ["Inter", "Apple SD Gothic Neo", "Noto Sans KR", "Malgun Gothic", "Segoe UI", "sans-serif"]
const CAP_PER_EM := 0.72          # a system sans capital, in ems
const PIXELS := 100               # an em, when the outlines are asked for (a TextMesh takes 127 at most)
const STEPS := 6                  # of a curve in the geometry
static var flat_font: Font        # a font of one's own for the flat lettering, instead of what the system has
static var _face := {}

static func build(o: Dictionary, flat := "") -> Node3D:
	var root := Node3D.new(); root.name = "Words"; var box := Words.layout(o.text); var solid := Words.is_solid(o.text); var m := ClayLook.auto_flat_material(flat, not solid) if flat != "" else ClayLook.look_material({"material": "clay", "color": o.color, "double_sided": not solid}, {"roughness": 0.82}); var k := 0.0 if solid else shrink(o.text, box)
	for row: Dictionary in box.rows:
		if row.text.strip_edges() == "": continue
		var n := MeshInstance3D.new(); n.name = "Mesh"; n.material_override = m; root.add_child(n)
		if solid: n.mesh = Sculpt.make_mesh(line_geo(row.text, o.text.size, o.text.depth)); n.position = Vector3(row.x, row.baseline, 0.0)
		else: _flat(n, row, o.text, box.width, k)
	return root

# ------------------------------------------------------------ solid letters ---

static func _bend(p: Array, t: float) -> Array:
	var k := 1.0 - t; var out := [0.0, 0.0]
	for a in 2: out[a] = k * k * p[0][a] + 2.0 * k * t * p[1][a] + t * t * p[2][a] if p.size() == 3 else k * k * k * p[0][a] + 3.0 * k * k * t * p[1][a] + 3.0 * k * t * t * p[2][a] + t * t * t * p[3][a]
	return out
## The closed lines of one letter, each {curves: [[points of a line or a Bezier], ..]}.
static func _paths(glyph: Dictionary, scale: float, x: float) -> Array:
	var out := []; var at := []; var o: PackedStringArray = glyph.get("o", "").strip_edges().split(" ", false); var i := 0
	while i < o.size():
		var act := o[i]; var n: int = {"m": 1, "l": 1, "q": 2, "b": 3}[act]; var pts := range(n).map(func(k: int) -> Array: return [float(o[i + 1 + k * 2]) * scale + x, float(o[i + 2 + k * 2]) * scale]); i += 1 + n * 2
		if act == "m": out.append([])
		else: out[-1].append([at] + pts.slice(1) + [pts[0]])           # the file has a curve's end first
		at = pts[0]
	return out
static func _points(curves: Array, steps: int) -> Array:
	var out := []
	for c: Array in curves:
		for p: Array in (c if c.size() == 2 else range(steps + 1).map(func(k: int) -> Array: return _bend(c, float(k) / steps))): if out.is_empty() or out[-1] != p: out.append(p)
	return out
static func _area(p: Array) -> float:
	var a := 0.0; for q in p.size(): a += p[q - 1][0] * p[q][1] - p[q][0] * p[q - 1][1]
	return a * 0.5
static func _inside(p: Array, line: Array) -> bool:
	var odd := false
	for i in line.size(): var a: Array = line[i]; var b: Array = line[i - 1]; if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0]: odd = not odd
	return odd
## Which lines of a letter are outer ones and which are holes in them, by the rule that a point wound round is inside: [{curves, holes: [curves]}].
static func _shapes(paths: Array) -> Array:
	var rows := []
	for curves: Array in paths:
		var p := _points(curves, 12); var area := _area(p); if p.size() < 3 or area == 0.0: continue
		var lo := [INF, INF]; var hi := [-INF, -INF]; for q: Array in p: for k in 2: lo[k] = minf(lo[k], q[k]); hi[k] = maxf(hi[k], q[k])
		var mid := [(lo[0] + hi[0]) * 0.5, (lo[1] + hi[1]) * 0.5]
		if not _inside(mid, p):
			var cuts := []; for i in p.size(): var a: Array = p[i]; var b: Array = p[(i + 1) % p.size()]; if (a[1] > mid[1]) != (b[1] > mid[1]): cuts.append(a[0] + (mid[1] - a[1]) * (b[0] - a[0]) / (b[1] - a[1]))
			cuts.sort(); if cuts.size() > 1: mid[0] = (cuts[0] + cuts[1]) / 2.0
		rows.append({"curves": curves, "points": p, "lo": lo, "hi": hi, "mid": mid, "size": absf(area), "wound": -1 if area < 0.0 else 1, "in": null, "out": false, "holes": [], "hole": false})
	rows = JS.sorted_by(rows, func(r: Dictionary) -> float: return -r.size); var out := []
	for i in rows.size():
		var r: Dictionary = rows[i]; var round := 0
		for j in range(i - 1, -1, -1):
			var c: Dictionary = rows[j]; if not (c.lo[0] <= r.lo[0] and r.hi[0] <= c.hi[0] and c.lo[1] <= r.lo[1] and r.hi[1] <= c.hi[1]) or not _inside(r.mid, c.points): continue
			r["in"] = c["in"] if c.out else c; round = c.wound; r.wound += round; break
		r.out = (r.wound != 0) == (round != 0); if r.out: continue
		r.hole = r["in"] != null and not r["in"].hole
		if r.hole: r["in"].holes.append(r.curves)
		else: out.append(r)
	return out
## One line of letters pushed `depth` deep, from its left edge and its baseline, centred in depth. No corner is shared: every face is flat, as three.js leaves it.
static func line_geo(words: String, size: float, depth: float) -> G.Geo:
	if _face.is_empty(): _face = JS.load_file(TYPEFACE)
	var out := G.Geo.new(); var x := 0.0; var scale: float = size / _face.resolution; var z := [-depth / 2.0, depth / 2.0]
	for i in words.length():
		var glyph: Dictionary = _face.glyphs.get(words[i], _face.glyphs["?"])
		for s: Dictionary in _shapes(_paths(glyph, scale, x)):
			var rings: Array = [_points(s.curves, STEPS)] + s.holes.map(func(h: Array) -> Array: return _points(h, STEPS)); var turn: bool = _area(rings[0]) >= 0.0
			for r in rings.size():
				if turn and (r == 0 or _area(rings[r]) < 0.0): rings[r].reverse()
				while rings[r].size() > 1 and rings[r][0] == rings[r][-1]: rings[r].pop_front()          # as three.js merges them: the first one goes
			var flat := []; for r: Array in rings: flat.append_array(r)
			var corner := func(k: int, side: int) -> void: out.pos.append(Vector3(flat[k][0], flat[k][1], z[side]))
			var packed: Array = rings.map(func(r: Array) -> Array: return r.map(func(p: Array) -> PackedFloat64Array: return PackedFloat64Array(p))); var faces := Earcut.triangulate_shape(packed[0], packed.slice(1))
			for f: PackedInt32Array in faces: for k: int in [2, 1, 0]: corner.call(f[k], 0)
			for f: PackedInt32Array in faces: for k: int in [0, 1, 2]: corner.call(f[k], 1)
			var first := 0
			for r: Array in rings:
				for j in range(r.size() - 1, -1, -1): var a := first + j; var b := first + (j - 1 if j > 0 else r.size() - 1); corner.call(a, 0); corner.call(b, 0); corner.call(a, 1); corner.call(b, 0); corner.call(b, 1); corner.call(a, 1)
				first += r.size()
		x += glyph.ha * scale
	for i in range(0, out.pos.size(), 3): var n := (out.pos[i + 1] - out.pos[i]).cross(out.pos[i + 2] - out.pos[i]).normalized(); out.nor.append_array([n, n, n])
	return out

# ------------------------------------------------------------ flat lettering ---

static func font() -> Font:
	if flat_font == null: var f := SystemFont.new(); f.font_names = PackedStringArray(FAMILY); f.font_weight = 700; f.hinting = TextServer.HINTING_NONE; f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED; f.allow_system_fallback = true; flat_font = f
	return flat_font
static func _shaped(words: String) -> TextLine: var l := TextLine.new(); l.add_string(words, font(), PIXELS); return l
## Metres for a pixel of the font: as high as the record says, or less where the widest line would not fit the box, which was measured with the other typeface.
static func shrink(text: Dictionary, box: Dictionary) -> float:
	var k: float = text.size / CAP_PER_EM / PIXELS; var widest := 0.0; for row: Dictionary in box.rows: widest = maxf(widest, _shaped(row.text).get_line_width())
	return minf(k, box.width / widest) if widest > 0.0 else k
static func _flat(n: MeshInstance3D, row: Dictionary, text: Dictionary, width: float, k: float) -> void:
	var line := _shaped(row.text); var m := TextMesh.new(); m.text = row.text; m.font = font(); m.font_size = PIXELS; m.pixel_size = k; m.depth = 0.0; m.curve_step = 0.25; m.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; m.vertical_alignment = VERTICAL_ALIGNMENT_TOP; m.autowrap_mode = TextServer.AUTOWRAP_OFF; n.mesh = m; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	var wide := line.get_line_width() * k; n.position = Vector3(-width / 2.0 if text.align == "left" else width / 2.0 - wide if text.align == "right" else -wide / 2.0, row.baseline + line.get_line_ascent() * k, 0.0)
