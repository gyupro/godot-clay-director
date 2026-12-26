extends "res://demo/cozy/kit/set.gd"
## Trees, bushes, rocks, water, ground: every one a recipe of the engine's soft parts, so the toon finish draws its spots and lines.
## License: AGPL-3.0-or-later (godot_clay). o: the options named in each line, with what they are when left out; `rot`, `parent` and the rest of set.gd's `more` go in there too.
const LEAF := "#4f722d"
const BARK := "#583a2a"
const STONE := "#756f68"
const GRASS := "#62813c"
const WATER := "#428a98"

## One piece of a sculpt recipe: shape (box blob cylinder lathe extrude tube convex ..), size, middle, colour.
static func part(id: String, shape: String, size: Array, at: Array, color: Variant, more := {}) -> Dictionary: return _p(id, shape, size, at, color, more)
static func _p(id: String, shape: String, size: Array, at: Array, color: Variant, more := {}) -> Dictionary: return {"id": id, "shape": shape, "size": size, "position": at, "color": hex(color)}.merged(more, true)
## Whole numbers of a caller as real ones: 7 / 2 would be 3.
static func _nums(a: Array) -> Array: return a.map(func(v: Variant) -> float: return float(v))
## Even numbers out of a seed: the same seed, the same tree.
static func dice(seed_of: Variant) -> RandomNumberGenerator: var r := RandomNumberGenerator.new(); r.seed = hash(str(seed_of)); return r

## A tree: flared trunk with roots, branches, clouds of leaves. o: height 5, crown 3 (its width), trunk 0.32 (thick), clouds 9, leaf, bark, seed (the name), bare: how much of the height is trunk 0.55.
func tree(name: String, at: Variant, o := {}) -> String:
	var h: float = o.get("height", 5.0); var wide: float = o.get("crown", 3.0); var t: float = o.get("trunk", 0.32); var leaf: Variant = o.get("leaf", LEAF); var bark: Variant = o.get("bark", BARK); var r := dice(o.get("seed", name)); var fork: float = h * o.get("bare", 0.55); var parts := []
	parts.append(_p("trunk", "loft", [t * 2.4, fork * 1.12, t * 2.4], [0, fork * 0.56, 0], bark, {"material": o.get("bark_material", "clay"), "sections": [{"y": 0, "w": 0.74, "d": 0.74, "roundness": 0.7}, {"y": 0.06, "w": 0.5, "d": 0.5, "roundness": 0.8}, {"y": 0.3, "w": 0.4, "d": 0.4, "x": r.randf_range(-0.05, 0.05), "roundness": 0.9}, {"y": 0.75, "w": 0.34, "d": 0.34, "x": r.randf_range(-0.05, 0.05), "roundness": 0.9}, {"y": 1, "w": 0.24, "d": 0.24, "roundness": 0.9}]}))
	for i in 5: var a := TAU * i / 5.0 + r.randf_range(-0.3, 0.3); var l := t * r.randf_range(0.9, 1.4); parts.append(_p("root%d" % i, "cylinder", [t * 0.34, l, t * 0.34], [cos(a) * t * 0.75, t * 0.13, sin(a) * t * 0.75], bark, {"taper": 0.8, "rotation": _lean(a, 72.0)}))
	var n: int = o.get("clouds", 9); var top := h - wide * 0.3
	for i in n:
		# the first ones in a low ring on the branches, the next higher and nearer, the last on top
		var low := ceili((n - 1) * 0.6); var mid := i == n - 1; var up := i >= low and not mid; var a := TAU * (i + (0.5 if up else 0.0)) / (float(low) if i < low else maxf(1.0, n - 1.0 - low)) + r.randf_range(-0.25, 0.25); var out := 0.0 if mid else wide * (r.randf_range(0.14, 0.2) if up else r.randf_range(0.27, 0.33)); var s := wide * (0.5 if mid else r.randf_range(0.42, 0.5)); var y := h - s * 0.4 if mid else lerpf(fork + wide * 0.16, top, r.randf_range(0.62, 0.9) if up else r.randf_range(0.0, 0.3))
		parts.append(_p("cloud%d" % i, "blob", [s, s * 0.78, s], [cos(a) * out, y, sin(a) * out], shade(leaf, r.randf_range(-0.08, 0.1)), {"material": "foliage", "roundness": 0.15, "detail": {"amount": 0.3, "scale": 4, "seed": r.randi_range(1, 9999)}}))
		if mid or i >= 4: continue
		var from := Vector3(0, fork * r.randf_range(0.82, 0.98), 0); var to := Vector3(cos(a) * out * 0.9, y - s * 0.12, sin(a) * out * 0.9); var d := to - from
		parts.append(_p("branch%d" % i, "cylinder", [t * 0.42, d.length(), t * 0.42], [(from.x + to.x) / 2, (from.y + to.y) / 2, (from.z + to.z) / 2], bark, {"taper": 0.45, "rotation": _along(d)}))
	return sculpt(name, at, parts, o)
## The turn (XYZ degrees) that lays +Y along a direction, and one that leans it by so many degrees toward an angle round the vertical.
static func _along(d: Vector3) -> Array: var e := Basis(Quaternion(Vector3.UP, d.normalized())).get_euler(EULER_ORDER_XYZ) * 180.0 / PI; return [_r(e.x), _r(e.y), _r(e.z)]
static func _lean(a: float, deg: float) -> Array: return _along(Vector3(cos(a) * sin(deg_to_rad(deg)), cos(deg_to_rad(deg)), sin(a) * sin(deg_to_rad(deg))))

## A bush or a hedge ball. o: size [1.2, 0.9, 1.1], clouds 4, leaf, seed, flowers (a colour).
func bush(name: String, at: Variant, o := {}) -> String:
	var s: Array = _nums(o.get("size", [1.2, 0.9, 1.1])); var r := dice(o.get("seed", name)); var leaf: Variant = o.get("leaf", LEAF); var parts := []
	for i in int(o.get("clouds", 4)): var k := r.randf_range(0.55, 0.75) if i else 0.85; parts.append(_p("leaf%d" % i, "blob", [s[0] * k, s[1] * k, s[2] * k], [(r.randf_range(-0.26, 0.26) if i else 0.0) * s[0], s[1] * k * 0.46, (r.randf_range(-0.26, 0.26) if i else 0.0) * s[2]], shade(leaf, r.randf_range(-0.08, 0.1)), {"material": "foliage", "roundness": 0.3, "detail": {"amount": 0.35, "scale": 4, "seed": r.randi_range(1, 9999)}}))
	if o.has("flowers"): for i in 9: var a := TAU * i / 9.0 + r.randf(); var up := r.randf_range(0.45, 0.85); var out := sqrt(1.0 - pow(up - 0.45, 2.0)) * 0.42; parts.append(_p("bloom%d" % i, "blob", [0.09, 0.07, 0.09], [cos(a) * s[0] * out, s[1] * up, sin(a) * s[2] * out], o.flowers))
	return sculpt(name, at, parts, o)
## The green behind a park: a bank of very large soft hills of leaves, `long` metres wide, seen from +Z. o: long 40, height 9, leaf, seed, humps 5.
func thicket(name: String, at: Variant, o := {}) -> String:
	var long: float = o.get("long", 40.0); var h: float = o.get("height", 9.0); var n: int = o.get("humps", 5); var r := dice(o.get("seed", name)); var parts := []
	for i in n: var w := long / n * r.randf_range(1.5, 1.9); var tall := h * r.randf_range(0.75, 1.1); parts.append(_p("hump%d" % i, "blob", [w, tall * 1.15, w * 0.62], [-long / 2 + long * (i + 0.5) / n, tall * 0.46, r.randf_range(-1.5, 1.5)], shade(o.get("leaf", "#547a36"), r.randf_range(-0.12, 0.08)), {"roundness": 0.2, "detail": {"amount": o.get("rough", 0.75), "scale": 4, "seed": r.randi_range(1, 9999)}}))
	# rounder clumps before it, lighter, as the light catches them
	for i in n: var w := long / n * r.randf_range(0.6, 0.9); var tall := h * r.randf_range(0.4, 0.6); parts.append(_p("clump%d" % i, "blob", [w, tall * 1.2, w * 0.5], [-long / 2 + long * (i + r.randf_range(0.1, 0.9)) / n, tall * r.randf_range(0.45, 0.8), long / n * 0.45 + r.randf_range(0.0, 0.8)], shade(o.get("leaf", "#547a36"), r.randf_range(0.02, 0.12)), {"roundness": 0.1, "detail": {"amount": o.get("rough", 0.75), "scale": 6, "seed": r.randi_range(1, 9999)}}))
	return sculpt(name, at, parts, o)

## A boulder with smaller faceted ones at its foot. o: size [1.4, 0.9, 1.1], small 2, color, moss (true or a colour), seed, facets (false: the large one is worn smooth and spotted, true: cut in flat faces).
func rock(name: String, at: Variant, o := {}) -> String:
	var s: Array = _nums(o.get("size", [1.4, 0.9, 1.1])); var r := dice(o.get("seed", name)); var c: Variant = o.get("color", STONE); var cut: bool = o.get("facets", false); var parts := [_p("large", "convex", [s[0], s[1], s[2]], [0, s[1] * 0.42, 0], c, {"seed": r.randi_range(1, 9999), "facetCount": 14 if cut else 24, "facets": cut}.merged({} if cut else {"detail": {"amount": 0.3, "scale": 4, "seed": r.randi_range(1, 9999)}}))]
	for i in int(o.get("small", 2)): var k := r.randf_range(0.32, 0.5); var a := r.randf_range(-0.6, PI + 0.6); parts.append(_p("small%d" % i, "convex", [s[0] * k, s[1] * k * 1.2, s[0] * k], [cos(a) * s[0] * 0.55, s[1] * k * 0.4, sin(a) * s[2] * 0.5], shade(c, r.randf_range(-0.12, 0.05)), {"seed": r.randi_range(1, 9999), "facetCount": 9}))
	if o.get("moss"): parts.append(_p("moss", "blob", [s[0] * 0.5, s[1] * 0.2, s[2] * 0.42], [-s[0] * 0.12, s[1] * 0.86, 0], o.moss if o.moss is String else "#5d9a2e", {"material": "foliage", "detail": {"amount": 0.4, "scale": 6, "seed": r.randi_range(1, 9999)}}))
	return sculpt(name, at, parts, o)
## A flat stepping stone with a worn edge. o: size [0.62, 0.12, 0.62], color, top (another colour on top: moss).
func slab(name: String, at: Variant, o := {}) -> String:
	var s: Array = _nums(o.get("size", [0.62, 0.12, 0.62])); var c: Variant = o.get("color", "#918f86"); var parts := [_p("stone", "box", s, [0, s[1] / 2, 0], c, {"roundness": 0.45})]
	if o.has("top"): parts.append(_p("top", "box", [s[0] * 0.94, s[1] * 0.4, s[2] * 0.94], [0, s[1] * 0.86, 0], o.top, {"roundness": 0.5}))
	return sculpt(name, at, parts, o)
## Water as a flat body whose top is at `at` (its underside is `deep` under it: put it on ground that high) with drawn ripples. o: size [w, d], color, ripples 8, ripple (their colour), deep 0.05, near: [[x, z, r], ..] darker rings where stones stand in it (in the water's own frame).
func water(name: String, at: Variant, o := {}) -> String:
	var s: Array = _nums(o.get("size", [10, 10])); var deep: float = o.get("deep", 0.05); var c: Variant = o.get("color", WATER); var dark: Variant = o.get("ripple", shade(c, -0.14)); var r := dice(o.get("seed", name)); var parts := [_p("water", "box", [s[0], deep, s[1]], [0, -deep / 2, 0], c, {"roundness": 0})]
	for i in int(o.get("ripples", 8)): var w := r.randf_range(0.5, 1.6); parts.append(_p("ripple%d" % i, "extrude", [w, w * r.randf_range(0.16, 0.3), 0.004], [r.randf_range(-0.45, 0.45) * s[0], 0.0, r.randf_range(-0.45, 0.45) * s[1]], dark if i % 3 else shade(c, 0.2), {"outline": _wave(r), "rotation": [-90, 0, 0], "roundness": 0}))
	for i in o.get("near", []).size(): var q: Array = o.near[i]; parts.append(_p("ring%d" % i, "extrude", [q[2] * 2.5, q[2] * 1.9, 0.004], [q[0] + q[2] * 0.12, 0.0, q[1] + q[2] * 0.12], dark, {"outline": _blot(r), "rotation": [-90, 0, 0], "roundness": 0}))
	var p := v3(at); return sculpt(name, [p.x, maxf(p.y, 0.0), p.z], parts, o)
## Outlines of a drawn spot: a flat wave, and a round blot with a restless edge.
static func _wave(r: RandomNumberGenerator) -> Array:
	var out := []
	for i in 7: var x := i / 6.0; out.append([_r(x - 0.5), _r(-0.5 * sin(PI * x) * r.randf_range(0.35, 1.0))])
	for i in range(5, 0, -1): var x := i / 6.0; out.append([_r(x - 0.5), _r(0.5 * sin(PI * x) * r.randf_range(0.2, 0.9))])
	return out
static func _blot(r: RandomNumberGenerator, n := 14) -> Array: return range(n).map(func(i: int) -> Array: var a := TAU * i / n; var k := r.randf_range(0.36, 0.5); return [_r(cos(a) * k), _r(sin(a) * k)])
## Ground as a slab whose TOP is at height `top` (0.02: just over the engine's dark floor, which shows as the band at the horizon). kind: grass sand earth snow paving. o: size [w, d], top 0.02, color, spots 0 (drawn blots), spot (their colour).
func ground(name: String, kind := "grass", o := {}) -> String:
	var c: Variant = o.get("color", {"grass": GRASS, "sand": "#c2a36b", "earth": "#7d5a3c", "snow": "#e8eef2", "paving": "#b9b6ae"}.get(kind, GRASS)); var s: Array = _nums(o.get("size", [60, 40])); var top: float = o.get("top", 0.02); var at: Array = o.get("at", [0, 0]); var id := box(name, [at[0], 0, at[1]], [s[0], top, s[1]], c, o); var n: int = o.get("spots", 0)
	if n == 0: return id
	var r := dice(name); var parts := []
	for i in mini(n, 48): var w := r.randf_range(0.6, 2.4); parts.append(_p("spot%d" % i, "extrude", [w, w * 0.6, 0.004], [r.randf_range(-0.48, 0.48) * s[0], 0.002, r.randf_range(-0.48, 0.48) * s[1]], o.get("spot", shade(c, 0.12 if i % 2 else -0.12)), {"outline": _blot(r), "rotation": [-90, 0, 0], "roundness": 0}))
	sculpt(id + "-spots", [at[0], top, at[1]], parts); return id
## A bank beside water: a long low wedge, its flat top `height` high and its foot reaching `foot` further out, along local X. o: long 20, wide 6, height 0.4, foot 0.5, color.
func bank(name: String, at: Variant, o := {}) -> String:
	var l: float = o.get("long", 20.0); var w: float = o.get("wide", 6.0); var h: float = o.get("height", 0.4); var f: float = o.get("foot", 0.5); var all := w + f; var a: float = 0.5 - f / all
	return sculpt(name, at, [_p("bank", "extrude", [all, h, l], [0, h / 2, 0], o.get("color", GRASS), {"outline": [[-0.5, -0.5], [0.5, -0.5], [a, 0.5], [-0.5, 0.5]], "rotation": [0, -90, 0], "roundness": 0})], o)
## Tufts of grass scattered on [w, d]. o: size, count 300, height 0.12, item (tuft blade flower leaf pebble twig), color.
func tufts(name: String, at: Variant, o := {}) -> String: var s: Array = _nums(o.get("size", [4, 4])); var h: float = o.get("height", 0.12); return sculpt(name, at, [_p("tufts", "scatter", [s[0], h, s[1]], [0, h / 2, 0], o.get("color", "#5f9a2e"), {"item": o.get("item", "tuft"), "count": o.get("count", 300), "seed": o.get("seed", 1)})], o)
## A heap of sand, earth or snow. o: size [2, 0.8, 1.6], color.
func heap(name: String, at: Variant, o := {}) -> String: var s: Array = _nums(o.get("size", [2.0, 0.8, 1.6])); return sculpt(name, at, [_p("heap", "blob", [s[0], s[1] * 1.7, s[2]], [0, s[1] * 0.15, 0], o.get("color", "#d8b868"), {"roundness": 0.4, "taper": 0.3, "detail": {"amount": 0.2, "scale": 3, "seed": 4}})], o)
