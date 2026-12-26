extends RefCounted
## How close a sculpt's outline comes to a picture of what it is to be: a number, the parts that stick out, where something is missing, and a sheet to look at.
## Ported from CozyClay 3.3.10: src/sculpt-compare.js, src/sculpt-views.js and the `samples` and `hole` of src/sculpt-shapes.js, -shapes-curved.js, -shapes-loft-convex.js,
## -scatter-shape.js, earClip of src/sculpt-curve.js.      License: AGPL-3.0-or-later (godot_clay).
## recipe: as Recipe.normalize gives it. image: {width, height, data: bytes, four a pixel, rows from the top}. What the original throws comes back as {error: words}.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Recipe := preload("res://addons/godot_clay/stage/recipe.gd")
const Curved := preload("res://addons/godot_clay/look/sculpt_curved.gd")
const Curve3 := preload("res://addons/godot_clay/look/sculpt_curve.gd")
const Loft := preload("res://addons/godot_clay/look/sculpt_loft.gd")
const SIZE := 256
const TAPER := 0.6
const RING := 24
const WEIGHTS := {"front": 0.6, "side": 0.25, "back": 0.15}
const ANOTHER_POSE := 0.35
const YAWS := [-45.0, -30.0, -15.0, 0.0, 15.0, 30.0, 45.0]
const MISSING := [220, 40, 40]
const EXTRA := [40, 90, 220]
const BOTH := [190, 190, 190]

static func _round(v: float, digits := 3) -> float: return JS.parse_number(JS.fixed(v, digits))
static func image_of(img: Image) -> Dictionary:
	var i := img.duplicate() as Image; if i.is_compressed(): i.decompress()
	i.convert(Image.FORMAT_RGBA8); return {"width": i.get_width(), "height": i.get_height(), "data": i.get_data()}
static func to_image(sheet: Dictionary) -> Image: return Image.create_from_data(sheet.width, sheet.height, false, Image.FORMAT_RGBA8, sheet.data)

# ------------------------------------------------ points of a part's shape ---

static func _rings(point: Callable) -> Array:
	var out := []
	for i in 17: for j in RING: out.append_array(point.call(-1.0 + (2.0 * i) / 16.0, (float(j) / RING) * 2.0 * PI))
	return out
static func _corners(x: float, y: float, z: float) -> Array:
	var out := []; for i: int in [-1, 1]: for j: int in [-1, 1]: for k: int in [-1, 1]: out.append([i * x, j * y, k * z])
	return out
## Points of a part in its own frame, in groups; a group's hull is what it covers.
static func samples(part: Dictionary) -> Array:
	var sx: float = part.size[0] / 2.0; var sy: float = part.size[1] / 2.0; var sz: float = part.size[2] / 2.0
	match part.shape:
		"blob":
			var p: float = 2.0 + 6.0 * part.roundness; var taper: float = part.taper
			return [_rings(func(v: float, t: float) -> Array:
				var k := 1.0 - taper * TAPER * ((v + 1.0) / 2.0) if taper > 0.0 else 1.0 + taper * TAPER * ((1.0 - v) / 2.0) if taper < 0.0 else 1.0
				var ring := pow(maxf(0.0, 1.0 - pow(absf(v), p)), 1.0 / p); var c := V64.cs(t); var s := V64.sn(t); var norm := pow(pow(absf(c), p) + pow(absf(s), p), 1.0 / p)
				return [[(c / norm) * sx * ring * k, v * sy, (s / norm) * sz * ring * k]])]
		"box": return [_corners(sx, sy, sz)]
		"cylinder": return [_rings(func(v: float, t: float) -> Array:
			var r: float = 1.0 - maxf(0.0, part.taper) * ((v + 1.0) / 2.0) - maxf(0.0, -part.taper) * ((1.0 - v) / 2.0); return [[V64.cs(t) * sx * r, v * sy, V64.sn(t) * sz * r]])]
		"torus", "frame": return [_rings(func(v: float, t: float) -> Array:
			var c := V64.cs(t); var s := V64.sn(t); return [[c * sx, s * sy, v * sz]] + ([[signf(c) * sx, signf(s) * sy, v * sz]] if part.shape == "frame" else []))]
		"lathe":
			var profile: Array = Recipe._packed(part.profile); var rows: Array = Curve3.monotone_curve(profile, ceili(24.0 / (profile.size() - 1))) if part.smooth else profile
			var rings := rows.map(func(row: PackedFloat64Array) -> Array: return range(RING).map(func(j: int) -> Array: var a := (float(j) / RING) * 2.0 * PI; return [row[0] * sx * V64.sn(a), (row[1] - 0.5) * part.size[1], row[0] * sz * V64.cs(a)]))
			return range(1, rings.size()).map(func(k: int) -> Array: return rings[k - 1] + rings[k])
		"tube":
			var centre := Curved.tube_centre(part, 4); var radii := Curved.tube_radii(part, centre); var ball := []; var out := []
			for x in range(-1, 2): for y in range(-1, 2): for z in range(-1, 2): if x or y or z: var l := V64.ln([x, y, z]); ball.append([x / l, y / l, z / l])
			for segment in part.path.size() - (0 if part.closed else 1):
				var points := []
				for i in range(segment * 4, (segment + 1) * 4 + 1): var k := i % centre.size(); for d: Array in ball: points.append([centre[k][0] + d[0] * radii[k], centre[k][1] + d[1] * radii[k], centre[k][2] + d[2] * radii[k]])
				out.append(points)
			return out
		"extrude": return ear_clip(Recipe._packed(part.outline)).map(func(t: Array) -> Array:
			var out := []; for k: int in t: var p: Array = part.outline[k]; out.append([p[0] * part.size[0], p[1] * part.size[1], sz]); out.append([p[0] * part.size[0], p[1] * part.size[1], -sz])
			return out)
		"loft":
			var unit := part.duplicate(); unit.size = Vector3.ONE; unit.sections = part.sections.map(func(s: Dictionary) -> Dictionary: return s.merged({"points": Recipe._packed(s.points)}, true) if s.has("points") else s)
			var r := Loft.loft_rings(unit); return range(1, r.at.size()).map(func(k: int) -> Array:
				var out := []; for ring: Array in r.rings.slice(r.at[k - 1], r.at[k] + 1): for p: PackedFloat64Array in ring: out.append([p[0] * part.size[0], p[1] * part.size[1], p[2] * part.size[2]])
				return out)
		"convex": return [Recipe.convex_fractions(part).map(func(p: Array) -> Array: return [p[0] * part.size[0], p[1] * part.size[1], p[2] * part.size[2]])]
		"scatter":
			if part.spread == "ground": return [_corners(sx, sy, sz)]
			var out := []
			for i in 17: for j in RING: var polar := (i / 16.0) * PI; var t := (float(j) / RING) * 2.0 * PI; out.append([V64.sn(polar) * V64.cs(t) * sx, V64.cs(polar) * sy, V64.sn(polar) * V64.sn(t) * sz])
			return [out]
	return []
## The outline of an opening one sees through, [] without one.
static func hole(part: Dictionary) -> Array:
	if part.shape == "extrude":
		if not part.has("holes"): return []
		var best: Array = part.holes[0]; for h: Array in part.holes: if absf(Curve3.signed_area(Recipe._packed(h))) > absf(Curve3.signed_area(Recipe._packed(best))): best = h
		return best.map(func(p: Array) -> Array: return [p[0] * part.size[0], p[1] * part.size[1], 0.0])
	if not part.shape in ["torus", "frame"]: return []
	var inset: float = part.border if part.shape == "frame" else part.size[2]; var x: float = part.size[0] / 2.0 - inset; var y: float = part.size[1] / 2.0 - inset; var z: float = -part.size[2] / 2.0
	return [[-x, -y, z], [x, -y, z], [x, y, z], [-x, y, z]] if x > 0.0 and y > 0.0 else []
## A closed line as triangles of its points' numbers.
static func ear_clip(loop: Array) -> Array:
	var ring := range(loop.size()); if Curve3.signed_area(loop) < 0.0: ring.reverse()
	var out := []
	while ring.size() > 3:
		var n := ring.size(); var cut := 0
		for i in n:
			var a: int = ring[(i + n - 1) % n]; var b: int = ring[i]; var c: int = ring[(i + 1) % n]
			if Curve3._cross(loop[a], loop[b], loop[c]) <= Curve3.EPSILON: continue
			if not ring.any(func(k: int) -> bool: return k != a and k != b and k != c and Curve3._cross(loop[a], loop[b], loop[k]) >= 0.0 and Curve3._cross(loop[b], loop[c], loop[k]) >= 0.0 and Curve3._cross(loop[c], loop[a], loop[k]) >= 0.0): cut = i; break
		out.append([ring[(cut + n - 1) % n], ring[cut], ring[(cut + 1) % n]]); ring.remove_at(cut)
	out.append(ring); return out

# -------------------------------------------------------- the picture's mask ---

static func _shrink(image: Dictionary) -> Dictionary:
	var k := minf(1.0, float(SIZE) / maxi(image.width, image.height)); var w := maxi(1, JS.round_i(image.width * k)); var h := maxi(1, JS.round_i(image.height * k)); var from: PackedByteArray = image.data; var data := PackedByteArray(); data.resize(w * h * 4)
	for y in h:
		var sy := mini(image.height - 1, floori(y / k))
		for x in w: var s: int = (sy * image.width + mini(image.width - 1, floori(x / k))) * 4; data.encode_u32((y * w + x) * 4, from.decode_u32(s))
	return {"width": w, "height": h, "data": data}
static func _spread(stack: PackedInt32Array, w: int, h: int, take: Callable) -> void:
	while stack.size():
		var p := stack[-1]; stack.resize(stack.size() - 1); var x := p % w
		if x > 0 and take.call(p - 1): stack.append(p - 1)
		if x < w - 1 and take.call(p + 1): stack.append(p + 1)
		if p >= w and take.call(p - w): stack.append(p - w)
		if p < w * (h - 1) and take.call(p + w): stack.append(p + w)
## The largest connected piece with its holes filled: {mask, area}.
static func _largest(mask: PackedByteArray, w: int, h: int) -> Dictionary:
	var label := PackedInt32Array(); label.resize(w * h); var best := 0; var most := 0; var next := 0; var size := [0]
	for i in mask.size():
		if not mask[i] or label[i]: continue
		next += 1; size[0] = 1; label[i] = next; var mine := next
		_spread(PackedInt32Array([i]), w, h, func(q: int) -> bool:
			if not mask[q] or label[q]: return false
			label[q] = mine; size[0] += 1; return true)
		if size[0] > most: most = size[0]; best = next
	var kept := PackedByteArray(); kept.resize(w * h); var outside := PackedByteArray(); outside.resize(w * h); var start := PackedInt32Array()
	for i in mask.size(): kept[i] = 1 if label[i] == best else 0
	for i in mask.size(): var x := i % w; if (x == 0 or i < w or x == w - 1 or i >= w * (h - 1)) and not kept[i]: outside[i] = 1; start.append(i)
	_spread(start, w, h, func(q: int) -> bool:
		if kept[q] or outside[q]: return false
		outside[q] = 1; return true)
	for i in mask.size(): if not outside[i]: kept[i] = 1
	return {"mask": kept, "area": most}
## Which pixels of a picture show the thing: by its see-through ground, else by whatever differs from the colour at the border. {width, height, mask, source, image}.
static func reference_mask(image: Dictionary, tolerance := 40) -> Dictionary:
	var small := _shrink(image); var w: int = small.width; var h: int = small.height; var data: PackedByteArray = small.data; var n := w * h; var through := 0; var raw := PackedByteArray(); raw.resize(n); var source := "border-colour"
	for i in n: if data[i * 4 + 3] < 128: through += 1
	if through > n * 0.05:
		source = "alpha"; for i in n: raw[i] = 1 if data[i * 4 + 3] >= 128 else 0
	else:
		var border := PackedInt32Array(); for x in w: border.append(x); border.append((h - 1) * w + x)
		for y in h: border.append(y * w); border.append(y * w + w - 1)
		var bg := []
		for k in 3:
			var values := PackedByteArray(); for i in border: values.append(data[i * 4 + k])
			values.sort(); bg.append(values[values.size() >> 1])
		for i in n: raw[i] = 1 if absi(data[i * 4] - bg[0]) + absi(data[i * 4 + 1] - bg[1]) + absi(data[i * 4 + 2] - bg[2]) > tolerance else 0
	var piece := _largest(raw, w, h)
	if piece.area < n * 0.01: return {"error": "No subject found in the reference: give it a flat background or transparency."}
	if piece.area > n * 0.97: return {"error": "The reference has no background to separate the subject from."}
	return {"width": w, "height": h, "mask": piece.mask, "source": source, "image": small}

# --------------------------------------------------------- the sculpt's own ---

static func _hull(points: Array) -> Array:
	var pts := points.duplicate(); pts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or a[0] == b[0] and a[1] < b[1]); var out := []
	for turn in 2:
		var line := []
		for p: Array in pts:
			while line.size() >= 2 and (line[-1][0] - line[-2][0]) * (p[1] - line[-2][1]) - (line[-1][1] - line[-2][1]) * (p[0] - line[-2][0]) <= 0.0: line.pop_back()
			line.append(p)
		out.append_array(line.slice(0, -1)); pts.reverse()
	return out
## The outline of every drawn part seen from `yaw` degrees round (0 in front, 90 at its own left) and `elevation` above, in metres right and up: [{id, polygon, hole or null}].
static func view_polygons(recipe: Dictionary, yaw := 0.0, elevation := 0.0) -> Array:
	var a := yaw * M4.DEG; var e := elevation * M4.DEG; var ca := V64.cs(a); var sa := V64.sn(a); var ce := V64.cs(e); var se := V64.sn(e); var out := []
	for part: Dictionary in Recipe.expand(recipe):
		if part.has("op"): continue
		var groups := samples(part); var opening := hole(part)
		for copy: Array in Recipe.copies(part):
			var m := M4.mul(part.matrix, copy); var seen := func(q: Array) -> Array: var p := M4.at(m, q); return [p[0] * ca - p[2] * sa, p[1] * ce - (p[0] * sa + p[2] * ca) * se]
			var gap := _hull(opening.map(seen)) if opening.size() else []
			for g: Array in groups: out.append({"id": part.id, "polygon": _hull(g.map(seen)), "hole": gap if gap.size() >= 3 else null})
	return out
static func _span(polygon: Array, b := [INF, -INF, INF, -INF]) -> Array:
	for p: Array in polygon: b = [minf(b[0], p[0]), maxf(b[1], p[0]), minf(b[2], p[1]), maxf(b[3], p[1])]
	return b
static func _mask_box(mask: PackedByteArray, w: int, h: int) -> Array:
	var b := [w, -1, h, -1]
	for i in mask.size(): if mask[i]: var x := i % w; var y := i / w; b = [mini(b[0], x), maxi(b[1], x), mini(b[2], y), maxi(b[3], y)]
	return [b[0], b[1] + 1, b[2], b[3] + 1]
## Where a line across at y crosses a closed line, sorted. A point is inside when an odd number of them lie to its right.
static func _crossings(polygon: Array, y: float) -> Array:
	var out := []; var j := polygon.size() - 1
	for i in polygon.size():
		var p: Array = polygon[i]; var q: Array = polygon[j]; j = i
		if (p[1] > y) != (q[1] > y): out.append(((q[0] - p[0]) * (y - p[1])) / (q[1] - p[1]) + p[0])
	out.sort(); return out
static func _odd(xs: Array, x: float) -> bool:
	var n := 0; for c: float in xs: if x < c: n += 1
	return n % 2 == 1
## The sculpt laid on a box of pixels, as high as it and in its middle: {mask, owner (which polygon + 1), shift}.
static func _laid(polygons: Array, w: int, h: int, box: Array, shift := 0) -> Dictionary:
	var b := [INF, -INF, INF, -INF]; for p: Dictionary in polygons: b = _span(p.polygon, b)
	var k: float = (box[3] - box[2]) / maxf(1e-6, b[3] - b[2]); var cx: float = (box[0] + box[1]) / 2.0 - ((b[0] + b[1]) / 2.0) * k + shift; var top: float = box[2] + b[3] * k; var mask := PackedByteArray(); mask.resize(w * h); var owner := PackedInt32Array(); owner.resize(w * h)
	var to := func(p: Array) -> Array: return [cx + p[0] * k, top - p[1] * k]
	for n in polygons.size():
		var polygon: Array = polygons[n].polygon.map(to); if polygon.size() < 3: continue
		var gap: Array = polygons[n].hole.map(to) if polygons[n].hole != null else []; var s := _span(polygon); var from := maxi(0, floori(s[0])); var end := mini(w, ceili(s[1]))
		for y in range(maxi(0, floori(s[2])), mini(h, ceili(s[3]))):
			var xs := _crossings(polygon, y + 0.5); if xs.is_empty(): continue
			var holes := _crossings(gap, y + 0.5) if gap.size() else []
			for x in range(maxi(from, floori(xs[0]) - 1), mini(end, ceili(xs[-1]) + 1)): if _odd(xs, x + 0.5) and not (holes.size() and _odd(holes, x + 0.5)): mask[y * w + x] = 1; owner[y * w + x] = n + 1
	return {"mask": mask, "owner": owner, "shift": shift}
static func _overlap(a: PackedByteArray, b: PackedByteArray) -> float:
	var both := 0; var all := 0; for i in a.size(): both += a[i] & b[i]; all += a[i] | b[i]
	return float(both) / maxi(1, all)

# ----------------------------------------------------------------- the score ---

## {report, sheet} of a sculpt beside a picture, or {error}.
static func compare(recipe: Dictionary, image: Dictionary, yaw := 0.0, elevation := 0.0) -> Dictionary:
	var ref := reference_mask(image); return ref if ref.has("error") else _against(recipe, ref, yaw, elevation)
static func _against(recipe: Dictionary, ref: Dictionary, yaw: float, elevation: float) -> Dictionary:
	var w: int = ref.width; var h: int = ref.height; var mask: PackedByteArray = ref.mask; var box := _mask_box(mask, w, h); var polygons := view_polygons(recipe, yaw, elevation); var sil := _laid(polygons, w, h, box); var best := _overlap(mask, sil.mask); var reach := JS.round_i((box[1] - box[0]) / 2.0)
	for step: int in [8, 4, 2, 1]:
		for way: int in [-1, 1]:
			var shift: int = sil.shift + way * step
			while absi(shift) <= reach:
				var next := _laid(polygons, w, h, box, shift); var score := _overlap(mask, next.mask); if score <= best: break
				sil = next; best = score; shift += way * step
	var both := 0; var missing := 0; var extra := 0; var by := {}; var bands := [0, 0, 0]; var high: float = (box[3] - box[2]) / 3.0; var own: PackedByteArray = sil.mask
	for i in mask.size():
		if mask[i] and own[i]: both += 1
		elif mask[i]: missing += 1; bands[mini(2, maxi(0, floori((i / w - box[2]) / high)))] += 1
		elif own[i]: extra += 1; var id: String = polygons[sil.owner[i] - 1].id; by[id] = by.get(id, 0) + 1
	var area := maxi(1, both + missing); var mine := _mask_box(own, w, h); var wide: float = float(box[1] - box[0]) / (box[3] - box[2]); var wide_own: float = float(mine[1] - mine[0]) / maxi(1, mine[3] - mine[2])
	var rows := by.keys().map(func(id: String) -> Dictionary: return {"id": id, "fraction": _round(float(by[id]) / area)}).filter(func(r: Dictionary) -> bool: return r.fraction >= 0.005)
	var report := {"iou": _round(float(both) / maxi(1, both + missing + extra)), "missingFraction": _round(float(missing) / area), "extraFraction": _round(float(extra) / area), "widthToHeight": {"reference": _round(wide), "sculpt": _round(wide_own), "delta": _round(wide_own - wide)},
		"missingByBand": {"top": _round(float(bands[0]) / area), "middle": _round(float(bands[1]) / area), "bottom": _round(float(bands[2]) / area)}, "extraByPart": JS.sorted_by(rows, func(r: Dictionary) -> float: return -r.fraction).slice(0, 6), "mask": ref.source, "view": {"yaw": yaw, "elevation": elevation}}
	var sheet := PackedByteArray(); sheet.resize(w * 2 * h * 4); sheet.fill(255); var from: PackedByteArray = ref.image.data
	for y in h:
		for x in w:
			var i := y * w + x; var left := (y * w * 2 + x) * 4; var right := left + w * 4; var alpha := from[i * 4 + 3] / 255.0; var c: Variant = BOTH if mask[i] and own[i] else MISSING if mask[i] else EXTRA if own[i] else null
			for k in 3: sheet[left + k] = JS.round_i(from[i * 4 + k] * alpha + 255.0 * (1.0 - alpha))
			if c != null: for k in 3: sheet[right + k] = c[k]
	return {"report": report, "sheet": {"width": w * 2, "height": h, "data": sheet}}
## The best of a few angles: at which one a picture was taken is mostly a guess.
static func best_view(recipe: Dictionary, image: Dictionary, elevation := 0.0) -> Dictionary:
	var ref := reference_mask(image); if ref.has("error"): return ref
	var best := {}; for yaw: float in YAWS: var r := _against(recipe, ref, yaw, elevation); if best.is_empty() or r.report.iou > best.report.iou: best = r
	return best
static func _ranked(recipe: Dictionary, result: Dictionary, candidates: Variant, score: Callable) -> Dictionary:
	if result.has("error"): return result
	if candidates == null: return {"result": result}
	var ranked := [{"label": "current", "result": result}]; var refused := []
	for c: Dictionary in candidates:
		var p := Recipe.patch(recipe, c.edits); if not p.ok: refused.append({"label": c.label, "error": p.error}); continue
		var r: Dictionary = score.call(p.recipe); if r.has("error"): return r
		ranked.append({"label": c.label, "result": r})
	return {"result": result, "ranked": JS.sorted_by(ranked, func(r: Dictionary) -> float: return -r.result.report.iou), "refused": refused}
## {result, ranked?, refused?}: the sculpt's score (from the best angle when yaw is null) and, for candidates [{label, edits}], theirs from the same angle, best first.
static func score(recipe: Dictionary, image: Dictionary, yaw: Variant = null, elevation := 0.0, candidates: Variant = null) -> Dictionary:
	var result := best_view(recipe, image, elevation) if yaw == null else compare(recipe, image, yaw, elevation); return _ranked(recipe, result, candidates, func(r: Dictionary) -> Dictionary: return compare(r, image, result.report.view.yaw, elevation))
static func ranking_row(row: Dictionary, current: Dictionary) -> Dictionary:
	var r: Dictionary = row.result.report; return {"label": row.label, "iou": r.iou, "delta": _round(r.iou - current.report.iou), "missingByBand": r.missingByBand, "extraByPart": r.extraByPart.slice(0, 3)}
## A picture's outline in numbers for a first draft: how wide it is for its height and what is filled in each of `rows` slices, as parts of the height from its middle.
static func measure(image: Dictionary, rows := 12) -> Dictionary:
	var ref := reference_mask(image); if ref.has("error"): return ref
	var w: int = ref.width; var ih: int = ref.height; var b := _mask_box(ref.mask, w, ih); var h: int = b[3] - b[2]; var centre: float = (b[0] + b[1]) / 2.0; var slices := []
	var cm := func(v: float) -> float: return JS.round_i(v * 100.0) / 100.0
	for i in rows:
		var y := mini(b[3] - 1, JS.round_i(b[2] + ((i + 0.5) / rows) * h)); var spans := []; var start := -1
		for x in w + 1:
			var on: bool = x < w and ref.mask[y * w + x] == 1
			if on and start < 0: start = x
			if not on and start >= 0:
				if x - start >= 2: spans.append([cm.call((start - centre) / h), cm.call((x - centre) / h)])
				start = -1
		slices.append({"y": cm.call(float(y - b[2]) / h), "spans": spans})
	return {"widthToHeight": cm.call(float(b[1] - b[0]) / h), "rows": slices, "box": {"left": float(b[0]) / w, "top": float(b[2]) / ih, "width": float(b[1] - b[0]) / w, "height": float(h) / ih, "aspect": float(ih) / w}}

# -------------------------------------------------------------- several views ---

static func view_of(yaw: float) -> String: var turn := absf(fmod(fmod(yaw, 360.0) + 540.0, 360.0) - 180.0); return "front" if turn <= 45.0 else "back" if turn >= 135.0 else "side"
## [{weight, excluded?}] for [{yaw, weight?, heightToWidth}]: a view drawn at another scale or in another pose than the front counts nothing.
static func view_weights(views: Array) -> Array:
	var front := -1
	for i in views.size(): if view_of(views[i].yaw) == "front" and (front < 0 or absf(views[i].yaw) < absf(views[front].yaw)): front = i
	return range(views.size()).map(func(i: int) -> Dictionary:
		var v: Dictionary = views[i]; var weight: float = v.weight if v.get("weight") != null else WEIGHTS[view_of(v.yaw)]
		if front < 0 or i == front or not views[front].heightToWidth > 0.0: return {"weight": weight}
		var own: float = views[front].heightToWidth; var off: float = absf(v.heightToWidth / own - 1.0); if off <= ANOTHER_POSE: return {"weight": weight}
		return {"weight": 0.0, "excluded": "height:width %s differs from the front's %s by %d%% (over 35%%)" % [JS.fixed(v.heightToWidth, 2), JS.fixed(own, 2), JS.round_i(off * 100.0)]})
static func _views(recipe: Dictionary, views: Array, elevation: float, weights: Variant) -> Dictionary:
	var results := views.map(func(v: Dictionary) -> Dictionary: return compare(recipe, v.image, v.yaw, elevation)); for r: Dictionary in results: if r.has("error"): return r
	var used: Array = weights if weights != null else view_weights(range(views.size()).map(func(i: int) -> Dictionary: return {"yaw": views[i].yaw, "weight": views[i].get("weight"), "heightToWidth": 1.0 / results[i].report.widthToHeight.reference}))
	var total := 0.0; var first := 0; var iou := 0.0
	for i in used.size(): total += used[i].weight; iou += results[i].report.iou * used[i].weight; if used[i].weight > used[first].weight: first = i
	if not total > 0.0: return {"error": "No view carries any weight: every view was excluded or given weight 0."}
	var rows := range(views.size()).map(func(i: int) -> Dictionary: var r: Dictionary = results[i].report; return {"view": view_of(views[i].yaw), "yaw": views[i].yaw, "weight": _round(used[i].weight / total), "iou": r.iou, "widthToHeight": r.widthToHeight, "missingByBand": r.missingByBand, "extraByPart": r.extraByPart.slice(0, 3)}.merged({"excluded": used[i].excluded} if used[i].has("excluded") else {}))
	return {"result": {"report": results[first].report.merged({"iou": _round(iou / total), "views": rows}, true), "sheet": results[first].sheet}, "weights": used}
## score() over several views [{yaw, image, weight?}]: their scores put together by weight, the heaviest one's report.
static func score_views(recipe: Dictionary, views: Array, elevation := 0.0, candidates: Variant = null) -> Dictionary:
	if views.is_empty(): return {"error": "views needs at least one { yaw, reference }."}
	var r := _views(recipe, views, elevation, null); if r.has("error"): return r
	return _ranked(recipe, r.result, candidates, func(other: Dictionary) -> Dictionary: var o := _views(other, views, elevation, r.weights); return o if o.has("error") else o.result)
