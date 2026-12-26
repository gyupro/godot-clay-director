extends RefCounted
## The square of a small French town in evening light: a row of tall houses (bakery, cafe, a yellow and two houses at the left), a side street with an orange house, a fountain, parasols, lamps. Three films use it.
## License: AGPL-3.0-or-later (godot_clay). Everything is built from shapes. The bakery's front is the plane z = 0 and runs from x = 0 to 8.76, the square lies before it (+z), the road is right of x = 9.
const G := 0.16                      # the pavement is so high over the road; heights below count from the pavement
const TINT := [1.31, 0.80, 0.47]      # how much brighter than its colour a lit wall comes out, red green blue (linear)
const FLAT := [1.16, 0.68, 0.64]      # .. and what lies flat
const IRON := "#14110f"
const WHITE := "#f3c49e"
const DARK := "#1c130b"

## The colour to give a thing that shall look like `c` in the evening sun.
static func q(c: String, by := TINT) -> String: var a := Color.html(c).srgb_to_linear(); return "#" + Color(minf(a.r / by[0], 1.0), minf(a.g / by[1], 1.0), minf(a.b / by[2], 1.0)).linear_to_srgb().to_html(false)
static func fl(c: String) -> String: return q(c, FLAT)
static func b(id: String, size: Array, at: Array, colour: String, more := {}) -> Dictionary: return {"id": id, "shape": "box", "size": size, "position": at, "color": q(colour), "roundness": 0}.merged(more, true)
static func p(id: String, shape: String, size: Array, at: Array, colour: String, more := {}) -> Dictionary: return {"id": id, "shape": shape, "size": size, "position": at, "color": q(colour)}.merged(more, true)
## A lump of leaves or petals in flat faces: cheap to make, where a blob with `detail` takes seconds.
static func leafy(id: String, size: Array, at: Array, colour: String, seed_of: int, more := {}) -> Dictionary: return p(id, "convex", size, at, colour, {"seed": seed_of, "facetCount": 26, "material": "foliage"}.merged(more, true))
static func row(n: int, step: float) -> Dictionary: return {"repeat": {"count": n, "step": [step, 0, 0]}} if n > 1 else {}

const Quick := preload("res://demo/cozy/town/quick.gd")

static func build(film_set) -> void:
	var s := Quick.new(); s.frame(0, 0, 0, G)
	_ground(s); _bakery(s); _cafe(s); _yellow(s); _left(s); _orange(s); _behind(s); _fountain(s); _square(s); _lamps(s); _lines(s)
	s.give(film_set)

# ------------------------------------------------------------------ parts of houses
## A row of windows. o: x (the first middle), n, step, y (foot of the pane), w, h, pane, frame, z, shut (colour), sw (width of a shutter), box (colour of its flowers) with green.
static func windows(s, name: String, o: Dictionary) -> void:
	var x: float = o.x; var n: int = o.get("n", 1); var r := row(n, o.get("step", 1.0)); var w: float = o.w; var h: float = o.h; var y: float = o.y; var z: float = o.get("z", 0.0); var parts := [b("frame", [w + 0.22, h + 0.2, 0.1], [x, y + h / 2 + 0.02, z + 0.03], o.get("frame", WHITE), r), b("pane", [w, h, 0.06], [x, y + h / 2, z + 0.07], o.get("pane", DARK), r)]
	if o.has("cross"): parts.append(b("cross", [0.05, h, 0.04], [x, y + h / 2, z + 0.09], o.get("frame", WHITE), r))
	if o.has("shut"): var sw: float = o.get("sw", 0.44); for k: int in [-1, 1]: parts.append(b("shut" + ("l" if k < 0 else "r"), [sw, h + 0.06, 0.07], [x + k * (w / 2 + 0.13 + sw / 2), y + h / 2, z + 0.06], o.shut, r))
	if o.has("box"):
		var wide: float = w + 0.2; parts.append(b("chest", [wide, 0.26, 0.3], [x, y - 0.12, z + 0.2], o.get("wood", "#7a3a10"), r)); for k in 3: parts.append(leafy("green%d" % k, [wide * 0.42, 0.26, 0.34], [x + (k - 1) * wide * 0.31, y + 0.06, z + 0.2], o.get("green", "#5c6408"), 4 + k, r))
		if o.box != "": for k in 4: parts.append(leafy("bloom%d" % k, [wide * 0.3, 0.15, 0.27], [x + (k - 1.5) * wide * 0.235, y + 0.18, z + 0.21], o.box, 11 + k, r))
	s.sculpt(name, [0, 0, 0], parts)
## A balcony along a front: a white slab and a black rail. x0, x1 its ends, y its floor.
static func balcony(s, name: String, x0: float, x1: float, y: float, deep := 0.95, z := 0.0) -> void:
	var w := x1 - x0; var m := (x0 + x1) / 2; var n := mini(63, int(w / 0.17)); var parts := [b("slab", [w, 0.13, deep], [m, y - 0.065, z + deep / 2], WHITE), b("hem", [w + 0.06, 0.05, deep + 0.05], [m, y - 0.015, z + deep / 2], "#e8b48c"), b("top", [w, 0.05, 0.05], [m, y + 0.98, z + deep - 0.05], IRON), b("low", [w, 0.03, 0.03], [m, y + 0.1, z + deep - 0.05], IRON)]
	for i in 2: parts.append(b("side%d" % i, [0.05, 0.05, deep], [x0 + 0.03 if i == 0 else x1 - 0.03, y + 0.98, z + deep / 2], IRON))
	parts.append(b("bars", [0.026, 0.96, 0.026], [x0 + 0.03, y + 0.5, z + deep - 0.05], IRON, row(n + 1, (w - 0.06) / n))); s.sculpt(name, [0, 0, 0], parts)
static func ridge(id: String, w: float, h: float, rise: float, d: float, x: float, colour: String) -> Dictionary: return p(id, "extrude", [d + 0.8, rise, w + 0.5], [x, h + rise / 2, -d / 2], colour, {"outline": [[-0.5, -0.5], [0.5, -0.5], [0, 0.5]], "rotation": [0, 90, 0], "roundness": 0})
static func hip(id: String, x0: float, x1: float, y: float, rise: float, d: float, top: Array, colour: String) -> Dictionary:
	var w := x1 - x0; return p(id, "convex", [w, rise, d], [(x0 + x1) / 2, y + rise / 2, -d / 2 + 0.35], colour, {"points": [[-0.5, -0.5, -0.5], [0.5, -0.5, -0.5], [0.5, -0.5, 0.5], [-0.5, -0.5, 0.5], [(top[0] - x0) / w - 0.5, 0.5, 0.02], [(top[1] - x0) / w - 0.5, 0.5, -0.02]]})

# ------------------------------------------------------------------ ground
static func _ground(s) -> void:
	s.frame(0, 0, 0, 0)
	s.box("road", [24.0, 0, 8.0], [32.0, 0.04, 70.0], fl("#8f7550"))
	s.frame(0, 0, 0, G - 0.04)
	s.box("under", [-9.0, 0, 13.9], [35.6, 0.03, 28.2], fl("#7a4a36"))
	s.paving("plaza", [-4.77, 0, 13.76], {"size": [25.44, 26.5], "tile": 2.2, "color": fl("#d4916d"), "groove": fl("#7c4a33"), "top": 0.04, "wide": 0.07})
	s.frame(0, 0, 0, G)
	s.sculpt("rim", [0, 0, 0], [b("band", [0.86, 0.02, 40.0], [8.38, 0.0, 20.0], "#7c4a37", {"color": fl("#8c5a42")}), b("stone", [0.34, 0.03, 40.0], [8.97, 0.0, 19.8], "#8e6251", {"color": fl("#966b55")}), b("side", [0.05, 0.15, 40.0], [9.13, -0.07, 19.8], "#b56c33"), b("foot", [27, 0.015, 0.95], [-4.75, 0.0, 0.42], "#925b3e", {"color": fl("#925b40")}), b("cut", [0.05, 0.034, 0.03], [8.97, 0.0, 1.4], "#5b3b2d", {"repeat": {"count": 20, "step": [0, 0, 1.6]}})])
	s.sculpt("ring", [-3.71, 0.0, 10.35], [p("dark", "cylinder", [9.12, 0.016, 9.12], [0, 0.008, 0], "#8a5640", {"color": fl("#8f5b44")}), p("light", "cylinder", [7.7, 0.02, 7.7], [0, 0.01, 0], "#c4835f", {"color": fl("#c4835f")})])

# ------------------------------------------------------------------ the bakery
static func _bakery(s) -> void:
	var w := "#f6b07a"; var g := "#23480a"; var inside := "#ffbe83"; var pl := "#a4694a"
	s.sculpt("bakery", [0, 0, 0], [b("upper", [8.76, 3.9, 12.0], [4.38, 5.65, -6.0], w), b("pierl", [0.42, 3.8, 0.5], [0.21, 1.9, -0.25], w), b("head", [8.4, 0.7, 0.3], [4.2, 3.95, -0.15], w), b("mid", [0.2, 3.3, 0.3], [6.4, 2.1, -0.15], w), b("headd", [2.4, 0.3, 0.3], [7.4, 3.62, -0.15], w), b("pierr", [0.24, 3.5, 0.34], [8.36, 2.1, -0.17], w), p("corner", "cylinder", [0.64, 4.24, 0.64], [8.44, 2.12, -0.32], w), b("sidew", [0.24, 3.7, 1.86], [8.64, 2.15, -1.25], w), b("sideb", [0.24, 4.2, 5.2], [8.64, 2.1, -9.4], w), b("sidel", [0.24, 0.6, 4.7], [8.64, 0.3, -4.6], w), b("sideh", [0.24, 0.5, 4.7], [8.64, 3.95, -4.6], w),
		b("belt", [8.98, 0.13, 0.16], [4.4, 4.27, 0.05], WHITE), b("belts", [0.14, 0.13, 12.0], [8.8, 4.27, -6.0], WHITE), b("eave", [9.4, 0.2, 12.7], [4.38, 7.6, -5.9], WHITE), hip("roof", -0.4, 9.16, 7.7, 3.05, 12.8, [3.3, 5.7], "#c63d0a"), b("pipe", [0.1, 7.5, 0.1], [0.03, 3.8, 0.08], "#6d6a4c"),
		b("plinth", [6.5, 0.56, 0.34], [3.2, 0.28, -0.1], pl), b("plinthr", [0.3, 0.56, 0.1], [8.42, 0.28, 0.0], pl), p("plinthc", "cylinder", [0.72, 0.56, 0.72], [8.44, 0.28, -0.32], pl), b("plinths", [0.06, 0.56, 11.6], [8.79, 0.28, -6.2], pl),
		b("sign", [5.94, 0.5, 0.1], [3.4, 3.96, 0.05], "#234004"),
		# the shop window: a green frame round an opening, two bars
		b("wl", [0.24, 3.1, 0.2], [0.55, 2.15, 0.02], g), b("wr", [0.2, 3.1, 0.2], [6.25, 2.15, 0.02], g), b("wt", [5.9, 0.12, 0.2], [3.4, 3.66, 0.02], g), b("wb", [5.9, 0.16, 0.24], [3.4, 0.66, 0.04], g), b("bar", [0.11, 3.0, 0.12], [2.54, 2.1, 0.0], g, row(2, 1.84)),
		# the door's frame
		b("dl", [0.22, 3.05, 0.24], [6.57, 2.0, 0.03], g), b("dr", [0.16, 3.05, 0.24], [8.23, 2.0, 0.03], g), b("dt", [1.84, 0.24, 0.24], [7.38, 3.4, 0.03], g),
		# the window round the corner
		b("sl", [0.2, 3.1, 0.18], [8.74, 2.15, -2.46], g), b("sr", [0.2, 3.1, 0.18], [8.74, 2.15, -6.95], g), b("st", [0.2, 0.16, 4.6], [8.74, 3.68, -4.7], g), b("sb", [0.24, 0.16, 4.6], [8.74, 0.66, -4.7], g)])
	s.words("sign-word", "BOULANGERIE", [3.4, 3.8, 0.12], 0.33, q("#c98a1e"), 0.03)
	windows(s, "bakery-windows", {"x": 1.5, "n": 3, "step": 3.02, "y": 4.98, "w": 1.14, "h": 1.76, "shut": "#3a560a", "box": "#d3202a"})
	s.frame_in([8.76, 0, -2.5], 90, func() -> void: windows(s, "bakery-side", {"x": -0.2, "n": 3, "step": 2.7, "y": 4.98, "w": 1.0, "h": 1.7, "shut": "#3a560a"}))
	# what is behind the panes: warm walls that glow a little, so that they stay bright in the shade
	var warm := {"glow": {"color": "#ffb070", "intensity": 0.34, "halo": 0}}
	s.sculpt("shop-in", [0, 0, 0], [b("back", [5.7, 3.1, 0.05], [3.4, 2.2, -0.82], inside), b("left", [0.05, 3.1, 0.8], [0.62, 2.2, -0.42], "#c9966e"), b("lid", [5.7, 0.05, 0.8], [3.4, 3.72, -0.42], "#d8a47a"), b("foot", [5.7, 0.05, 0.8], [3.4, 0.72, -0.42], "#e0a878"), b("sback", [0.05, 3.1, 4.6], [8.1, 2.2, -4.7], inside)], warm)
	s.sculpt("hall", [0, 0, 0], [b("back", [2.4, 3.0, 0.06], [7.6, 2.0, -3.1], inside), b("right", [0.06, 3.0, 2.9], [8.36, 2.0, -1.65], "#f2b27c"), b("left", [0.06, 3.0, 2.9], [6.52, 2.0, -1.65], "#e0a272"), b("lid", [2.0, 0.06, 3.0], [7.4, 3.5, -1.6], "#d8a47a")], warm)
	s.box("hall-floor", [7.42, 0, -1.55], [1.9, 0.505, 3.06], q("#6a3a14"), {"material": "wood"})
	var leaf := func() -> void: s.sculpt("door-leaf", [0, 0, 0], [b("leaf", [0.07, 2.74, 1.36], [0, 1.9, -0.68], "#1f6a0e"), b("panel", [0.03, 1.0, 0.95], [0.045, 1.25, -0.68], "#1a5a0c"), b("upper", [0.03, 1.1, 0.95], [0.045, 2.5, -0.68], "#1a5a0c"), p("knob", "blob", [0.09, 0.09, 0.09], [0.09, 1.55, -1.25], "#d0a040")])
	s.frame_in([6.72, 0, -0.12], -17, leaf)
	# three rows of bread and what is left over on the lowest board; the shelves run on round the corner
	var r: RandomNumberGenerator = s.dice("bread"); var rows := [[2.66, 7, 0.5, 0.27, "#8a4f22"], [2.02, 6, 0.86, 0.15, "#d88a34"], [1.4, 7, 0.46, 0.3, "#d8782a"], [0.8, 8, 0.38, 0.13, "#dd8a36"]]
	for i in 4:
		var y: float = rows[i][0]; var n: int = rows[i][1]; var parts := [] if i == 3 else [b("board", [5.5, 0.05, 0.42], [3.42, y - 0.025, -0.52], "#8a4c20")]
		for k in n: var l: float = rows[i][2] * r.randf_range(0.88, 1.1); parts.append(p("loaf%d" % k, "blob", [l, rows[i][3] * r.randf_range(0.9, 1.12), 0.28], [0.95 + (4.95 if i != 1 else 4.9) * k / (n - 1.0), y + rows[i][3] * 0.44, -0.5 + r.randf_range(-0.03, 0.03)], rows[i][4], {"roundness": 0.62, "rotation": [0, r.randf_range(-8, 8) if i < 3 else r.randf_range(-35, 35), 0]}))
		s.sculpt("bread%d" % i, [0, 0, 0], parts, {"glow": {"color": "#c86a20", "intensity": 0.1, "halo": 0}})
	var side := []
	for i in 3: side.append(b("board%d" % i, [0.4, 0.05, 4.4], [8.4, [2.63, 1.99, 1.37][i], -4.7], "#8a4c20")); for k in 6: side.append(p("loaf%d%d" % [i, k], "blob", [0.28, 0.24, 0.42], [8.42, [2.76, 2.12, 1.5][i], -2.9 - 0.72 * k], "#d8782a", {"roundness": 0.6}))
	s.sculpt("bread-side", [0, 0, 0], side)
	# the striped awning
	var step := 5.93 / 18.0; var cloth := []; var tilt := rad_to_deg(atan2(0.55, 1.22))
	for i in 2: var c: String = ["#ee4a34", "#f4bf9c"][i]; cloth.append(b("cloth%d" % i, [step, 0.03, 1.34], [0.44 + step * (i + 0.5), 3.42, 0.74], c, {"rotation": [tilt, 0, 0]}.merged({"repeat": {"count": 9, "step": [step * 2, 0, 0]}}))); cloth.append(b("hem%d" % i, [step, 0.29, 0.03], [0.44 + step * (i + 0.5), 3.0, 1.35], c, {"repeat": {"count": 9, "step": [step * 2, 0, 0]}}))
	s.sculpt("awning", [0, 0, 0], cloth)
	# three steps up to the door; each is a body of its own, so that a motion knows where its feet may stand
	for i in 3: s.box("step", [[7.39, 7.435, 7.44][i], 0, [0.61, 0.44, 0.27][i]], [[2.38, 2.14, 1.82][i], 0.17 * (i + 1), [1.22, 0.88, 0.54][i]], q("#d0955f"))
	s.sculpt("treads", [0, 0, 0], range(3).map(func(i: int) -> Dictionary: return b("t%d" % i, [[2.38, 2.14, 1.82][i] + 0.02, 0.012, 0.35], [[7.39, 7.435, 7.44][i], 0.17 * (i + 1) + 0.0, [1.05, 0.71, 0.37][i]], "#c08f7c", {"color": fl("#c08f7a")})))
	# the sign that hangs at the corner
	s.sculpt("ring-sign", [0, 0, 0], [b("arm", [1.1, 0.05, 0.05], [9.25, 5.0, -0.5], IRON), b("board", [0.62, 0.72, 0.07], [9.42, 4.58, -0.5], "#1d4a10"), p("ring", "torus", [0.4, 0.4, 0.07], [9.42, 4.58, -0.46], "#d0901c")])
	_bicycle(s, [2.22, 0, 0.62]); _pot(s, [0.95, 0, 0.95]); _pot(s, [-2.0, 0, 0.9]); _pot(s, [-4.9, 0, 0.75], 0.42)
	var crates := []
	for i in 3: crates.append(b("c%d" % i, [0.68, 0.19, 0.5], [0, 0.1 + 0.2 * i, 0], "#b05c14", {"rotation": [0, [2.0, -2.0, 1.0][i], 0]})); crates.append(b("slat%d" % i, [0.7, 0.02, 0.52], [0, 0.2 + 0.2 * i, 0], "#6e3408"))
	for i in 3: crates.append(p("stick%d" % i, "blob", [0.11, 0.56, 0.11], [0.0 + 0.1 * i, 0.82, 0.0 + 0.05 * i], "#dd8a30", {"roundness": 0.4, "rotation": [0, 0, -12 + 2 * i]}))
	s.sculpt("crates", [5.23, 0, 0.42], crates); s.sculpt("sack", [5.82, 0, 0.4], [p("sack", "box", [0.42, 0.66, 0.36], [0, 0.33, 0], "#e6b48e", {"roundness": 0.62}), p("knot", "blob", [0.14, 0.1, 0.12], [0, 0.68, 0], "#d0a078")])
static func _pot(s, at: Array, k := 0.5) -> void:
	var parts := [p("pot", "lathe", [k, k * 0.95, k], [0, k * 0.47, 0], "#e0600e", {"profile": [[0.72, 0], [0.92, 0.8], [1, 0.82], [1, 1], [0.86, 1]]}), leafy("mid", [k * 1.2, k * 1.1, k * 1.2], [0, k * 1.45, 0], "#5f7414", 3)]
	for i in 6: var a := TAU * i / 6.0; parts.append(leafy("leaf%d" % i, [k * 0.7, k * 0.66, k * 0.7], [cos(a) * k * 0.4, k * (1.3 + 0.35 * (i % 2)), sin(a) * k * 0.4], ["#5f7414", "#6e8420", "#54680f"][i % 3], i + 5))
	s.sculpt("pot", at, parts)
static func _bicycle(s, at: Array) -> void:
	var c := "#8aa07a"; var parts := []; var tube := func(id: String, a: Vector3, z: Vector3, t: float, colour: String) -> void: var d := z - a; parts.append(p(id, "cylinder", [t, d.length(), t], [(a.x + z.x) / 2, (a.y + z.y) / 2, (a.z + z.z) / 2], colour, {"rotation": s._along(d)}))
	for i in 2: var x := -0.53 if i == 0 else 0.53; parts.append(p("tyre%d" % i, "torus", [0.74, 0.74, 0.045], [x, 0.37, 0], "#17120f")); parts.append(b("spoke%d" % i, [0.012, 0.68, 0.012], [x, 0.37, 0], "#b09a88", {"repeat": {"count": 7, "turn": [0, 0, 180.0 / 7], "pivot": [x, 0.37, 0]}})); parts.append(p("hub%d" % i, "cylinder", [0.06, 0.09, 0.06], [x, 0.37, 0], "#8a7a6c", {"rotation": [90, 0, 0]}))
	var seat := Vector3(-0.27, 0.86, 0); var crank := Vector3(-0.08, 0.33, 0); var head := Vector3(0.36, 0.84, 0); var back := Vector3(-0.53, 0.37, 0); var fore := Vector3(0.53, 0.37, 0)
	tube.call("down", seat, crank, 0.04, c); tube.call("top", Vector3(-0.25, 0.8, 0), head, 0.04, c); tube.call("low", crank, Vector3(0.38, 0.74, 0), 0.045, c); tube.call("stay", crank, back, 0.03, c); tube.call("stay2", Vector3(-0.25, 0.8, 0), back, 0.03, c); tube.call("fork", Vector3(0.33, 0.98, 0), fore, 0.035, c); tube.call("post", seat, Vector3(-0.29, 0.98, 0), 0.03, "#8a7a6c"); tube.call("bar", Vector3(0.33, 1.0, -0.27), Vector3(0.33, 1.0, 0.27), 0.03, "#20160f"); tube.call("stem", Vector3(0.35, 0.92, 0), Vector3(0.33, 1.02, 0), 0.03, "#8a7a6c")
	parts.append(p("saddle", "blob", [0.27, 0.08, 0.17], [-0.3, 1.0, 0], "#4a1a08", {"roundness": 0.3, "taper": 0.0})); parts.append(b("basket", [0.36, 0.27, 0.36], [0.62, 0.96, 0], "#c0741e")); parts.append(b("weave", [0.37, 0.02, 0.37], [0.62, 1.08, 0], "#8a4a10"))
	for i in 2: parts.append(p("stick%d" % i, "blob", [0.09, 0.5, 0.09], [0.64 + 0.09 * i, 1.2, 0.05 * i], "#dd8a30", {"roundness": 0.4, "rotation": [0, 0, -24 - 4 * i]}))
	s.sculpt("bicycle", at, parts)

# ------------------------------------------------------------------ the cafe under the green house
static func _cafe(s) -> void:
	var w := "#a89a5a"; var red := "#7e0f0c"
	s.sculpt("green-house", [0, 0, 0.12], [b("wall", [8.6, 11.1, 9.0], [-4.3, 5.55, -4.5], w), p("gable", "extrude", [8.6, 3.4, 0.5], [-4.3, 12.8, -0.25], w, {"outline": [[-0.5, -0.5], [0.5, -0.5], [0, 0.5]], "roundness": 0}), p("roof", "extrude", [9.5, 3.8, 9.4], [-4.3, 12.95, -4.75], "#b83c10", {"outline": [[-0.5, -0.5], [0.5, -0.5], [0, 0.5]], "roundness": 0}), b("cornice", [8.9, 0.2, 0.3], [-4.3, 11.14, 0.08], WHITE), p("eye", "cylinder", [0.8, 0.14, 0.8], [-4.3, 12.6, 0.0], DARK, {"rotation": [90, 0, 0]}), b("belt", [8.7, 0.12, 0.16], [-4.3, 4.25, 0.04], WHITE), b("plinth", [8.7, 0.6, 0.12], [-4.3, 0.3, 0.04], "#9a6648")])
	for i in 2: windows(s, "green-windows", {"x": -7.5, "n": 4, "step": 2.18, "y": [5.0, 8.3][i], "w": 0.98, "h": [1.62, 1.6][i], "z": 0.12, "shut": "#96100c", "sw": 0.46, "box": "", "green": "#7a6a10", "wood": "#6a4208"})
	var glow := {"glow": {"color": "#ff8a1a", "intensity": 0.32, "halo": 0}}
	s.sculpt("cafe-glass", [0, 0, 0.14], [b("left", [3.1, 2.6, 0.06], [-6.75, 1.98, 0.0], "#ee7a0c"), b("right", [2.6, 2.6, 0.06], [-1.7, 1.98, 0.0], "#ee7206")], glow); s.sculpt("cafe-door", [0, 0, 0.14], [b("lit", [1.9, 2.95, 0.05], [-4.12, 1.8, 0.0], "#ffd888")], {"glow": {"color": "#ffcf60", "intensity": 0.8, "halo": 0}})
	s.sculpt("cafe-front", [0, 0, 0.14], [b("top", [8.2, 0.2, 0.14], [-4.4, 3.38, 0.03], red), b("sill", [8.2, 0.14, 0.16], [-4.4, 0.66, 0.03], red), b("bar0", [0.16, 2.8, 0.14], [-8.4, 2.0, 0.03], red), b("bar1", [0.2, 2.8, 0.14], [-5.2, 2.0, 0.03], red), b("bar2", [0.2, 2.8, 0.14], [-3.1, 2.0, 0.03], red), b("bar3", [0.18, 2.8, 0.14], [-0.35, 2.0, 0.03], red), b("doorbar", [0.1, 2.9, 0.08], [-4.6, 1.8, 0.05], "#f0c890", row(3, 0.48)), b("half", [2.6, 0.04, 0.08], [-1.7, 1.2, 0.03], "#b84e04")])
	var tilt := rad_to_deg(atan2(0.72, 1.75)); s.sculpt("cafe-awning", [0, 0, 0.14], [b("cloth", [8.36, 0.04, 1.9], [-4.31, 3.78, 0.88], "#c24632", {"rotation": [tilt, 0, 0]}), b("hem", [8.36, 0.3, 0.04], [-4.31, 3.28, 1.77], "#f6c4a0"), b("roll", [8.4, 0.1, 0.1], [-4.31, 4.14, 0.05], "#8a2a1c")])
	s.words("cafe-word", "CAFE DE LA PLACE", [-4.3, 3.19, 1.935], 0.2, q("#a01c10"), 0.01)
	for t: Array in [[-5.7, 4.9, 20], [-2.65, 5.0, 65], [-4.4, 2.75, 40], [-1.25, 2.75, 10], [-7.15, 2.6, 80]]: _table(s, [t[0], 0, t[1]], t[2])
static func _table(s, at: Array, turn: float) -> void:
	var c := "#d88a2a"; var three := {"repeat": {"count": 3, "turn": [0, 120, 0], "pivot": [0, 0, 0]}}; var parts := [p("top", "cylinder", [0.8, 0.045, 0.8], [0, 0.74, 0], "#eec4a4"), p("leg", "cylinder", [0.07, 0.72, 0.07], [0, 0.37, 0], IRON), p("foot", "cylinder", [0.5, 0.05, 0.5], [0, 0.03, 0], IRON), b("seat", [0.42, 0.06, 0.42], [0, 0.46, 0.82], c, three), b("back", [0.42, 0.36, 0.05], [0, 0.76, 1.03], c, three)]
	for k: Array in [[-0.18, 0.64], [0.18, 0.64], [-0.18, 1.0], [0.18, 1.0]]: parts.append(b("l%d%d" % [int(k[0] > 0), int(k[1] > 0.8)], [0.034, 0.46, 0.034], [k[0], 0.22, k[1]], IRON, three))
	s.sculpt("table", at, parts, {"rot": turn})
	s.sculpt("parasol", at, [p("mast", "cylinder", [0.05, 2.5, 0.05], [0, 1.25, 0], "#4a2a16"), p("shade", "cylinder", [2.56, 0.46, 2.56], [0, 2.33, 0], "#f8c49e", {"taper": 0.97}), p("rim", "cylinder", [2.6, 0.13, 2.6], [0, 2.05, 0], "#94201a"), p("knob", "blob", [0.08, 0.1, 0.08], [0, 2.6, 0], "#7a3a20")])

# ------------------------------------------------------------------ the yellow house, and the two at the left
static func _yellow(s) -> void:
	s.sculpt("yellow-house", [0, 0, 0.15], [b("wall", [7.0, 14.0, 9.0], [-12.12, 7.0, -4.5], "#f09422"), b("cornice", [7.3, 0.25, 0.4], [-12.12, 14.0, 0.1], WHITE), b("plinth", [7.05, 0.6, 0.1], [-12.12, 0.3, 0.02], "#b8703a"), b("belt", [7.05, 0.1, 0.1], [-12.12, 10.45, 0.02], "#f4b070"), b("pipe", [0.1, 13.8, 0.1], [-8.68, 7.0, 0.05], "#4a4030"),
		b("dframe", [1.5, 3.1, 0.1], [-12.05, 1.72, 0.03], WHITE), b("door", [1.16, 2.85, 0.1], [-12.05, 1.68, 0.06], "#7a3208"), b("fan", [1.16, 0.06, 0.12], [-12.05, 2.6, 0.07], "#4a1a04"), b("d1", [2.3, 0.17, 0.75], [-12.05, 0.085, 0.4], "#c98f68"), b("d2", [1.9, 0.34, 0.4], [-12.05, 0.17, 0.22], "#c98f68")])
	windows(s, "yellow-low", {"x": -14.55, "n": 1, "y": 1.05, "w": 1.0, "h": 1.75, "z": 0.15, "pane": "#0a1226"}); windows(s, "yellow-low", {"x": -9.85, "n": 1, "y": 1.05, "w": 0.95, "h": 1.75, "z": 0.15, "pane": "#0a1226"})
	for i in 2: windows(s, "yellow-tall", {"x": -14.45, "n": 3, "step": 2.32, "y": [4.02, 7.2][i], "w": 1.12, "h": 2.42, "z": 0.15, "shut": "#33520a", "sw": 0.44}); balcony(s, "yellow-balcony", -15.45, -8.78, [3.98, 7.14][i], 0.9, 0.15)
	windows(s, "yellow-top", {"x": -14.45, "n": 3, "step": 2.32, "y": 11.1, "w": 1.05, "h": 1.7, "z": 0.15, "shut": "#33520a", "sw": 0.44, "box": "#c04058"})
	for x: float in [-13.75, -10.5]: _pot(s, [x, 0, 0.75], 0.6)
static func _left(s) -> void:
	s.frame_in([-15.54, 0, 7.85], 100.4, func() -> void:          # their fronts look over the square; local x runs away from the camera
		s.sculpt("grey-house", [0, 0, 0], [b("wall", [10.6, 11.2, 8.0], [5.3, 5.6, -4.0], "#c0a88e"), b("low", [10.6, 3.6, 0.06], [5.3, 1.8, 0.0], "#c4a890"), b("cornice", [10.9, 0.22, 0.4], [5.3, 11.2, 0.1], WHITE), ridge("roof", 10.6, 11.3, 3.0, 8.0, 5.3, "#c8480e"), b("belt", [10.6, 0.1, 0.12], [5.3, 4.1, 0.02], "#e2bc9c"), b("plinth", [10.7, 0.5, 0.1], [5.3, 0.25, 0.03], "#a4694a"), b("pipe", [0.1, 11.0, 0.1], [0.04, 5.5, 0.06], "#6a5a48")])
		for i in 2: windows(s, "grey-windows", {"x": 1.6, "n": 3, "step": 3.1, "y": [4.75, 8.2][i], "w": 1.12, "h": 1.6, "shut": "#f2bc98", "sw": 0.66, "box": "#c8385c"})
		s.sculpt("grocer", [0, 0, 0.05], [b("glass", [5.6, 2.3, 0.05], [3.6, 1.9, 0.0], "#ee7a0c"), b("lit", [1.3, 2.7, 0.06], [7.3, 1.75, 0.0], "#ffcf78"), b("f0", [0.2, 2.9, 0.12], [0.75, 1.9, 0.02], "#1f5a14"), b("f1", [0.18, 2.6, 0.12], [3.6, 1.9, 0.02], "#1f5a14"), b("f2", [0.2, 2.9, 0.12], [6.5, 1.9, 0.02], "#1f5a14"), b("f3", [0.2, 2.9, 0.12], [8.05, 1.9, 0.02], "#1f5a14"), b("f4", [7.5, 0.22, 0.12], [4.4, 3.2, 0.02], "#1f5a14"), b("f5", [5.7, 0.2, 0.12], [3.6, 0.7, 0.02], "#1f5a14")], {"glow": {"color": "#ff8a20", "intensity": 0.16, "halo": 0}})
		s.sculpt("grocer-awning", [0, 0, 0], [b("cloth", [7.6, 0.04, 1.75], [4.4, 3.45, 0.82], "#12492c", {"rotation": [22, 0, 0]}), b("hem", [7.6, 0.24, 0.04], [4.4, 3.02, 1.63], "#0e3a24")])
		_flowers(s, [2.3, 0, 1.5])
		s.sculpt("pink-house", [0, 0, 0.02], [b("wall", [8.6, 13.4, 8.0], [-4.3, 6.7, -4.0], "#f0a07a"), b("low", [8.6, 3.55, 0.06], [-4.3, 1.78, 0.02], "#f4906a"), b("cornice", [8.9, 0.22, 0.4], [-4.3, 13.4, 0.1], WHITE), b("plinth", [8.7, 0.45, 0.1], [-4.3, 0.22, 0.04], "#a4694a"), b("dframe", [1.4, 3.0, 0.1], [-4.0, 1.7, 0.05], WHITE), b("door", [1.1, 2.75, 0.1], [-4.0, 1.6, 0.08], "#0c1c3c")])
		windows(s, "pink-low", {"x": -1.6, "n": 1, "y": 1.0, "w": 1.05, "h": 1.95, "z": 0.05}); windows(s, "pink-low", {"x": -6.6, "n": 1, "y": 1.0, "w": 1.05, "h": 1.95, "z": 0.05})
		for i in 3: windows(s, "pink-tall", {"x": -6.6, "n": 3, "step": 2.6, "y": [3.8, 7.1, 10.4][i], "w": 1.1, "h": 2.3, "z": 0.02, "shut": "#f6c8a8", "sw": 0.6}); if i < 2: balcony(s, "pink-balcony", -8.4, -0.15, [3.7, 7.0][i], 0.9, 0.02)
		s.sculpt("cream-house", [0, 0, 0.0], [b("wall", [9.0, 11.6, 8.0], [-13.2, 5.8, -4.0], "#e8b48c"), b("cornice", [9.3, 0.22, 0.4], [-13.2, 11.6, 0.1], WHITE), ridge("roof", 9.0, 11.7, 2.8, 8.0, -13.2, "#c8480e")])
		for i in 3: windows(s, "cream-windows", {"x": -16.0, "n": 3, "step": 2.8, "y": [1.1, 4.7, 8.1][i], "w": 1.1, "h": 1.8, "shut": "#6a7a5a", "sw": 0.55})
		_pot(s, [-2.2, 0, 1.05], 0.68); _pot(s, [-5.6, 0, 1.0], 0.68))
	s.bench("bench", [-11.75, 0, 11.2], {"rot": 98, "width": 1.9, "wood": q("#8e4a1c")})
	_tub(s, [-11.7, 0, 7.55])
static func _flowers(s, at: Array) -> void:
	var r: RandomNumberGenerator = s.dice("market"); var parts := [b("low", [2.3, 0.35, 0.5], [0, 0.18, 0.35], "#a4541c"), b("high", [2.3, 0.75, 0.5], [0, 0.38, -0.15], "#8e4614")]
	for i in 8: var up := i % 2; var x := -0.95 + 0.27 * i; parts.append(p("tin%d" % i, "cylinder", [0.2, 0.26, 0.2], [x, [0.48, 0.88][up], [0.35, -0.15][up]], "#b89a84", {"taper": -0.0})); parts.append(leafy("leaf%d" % i, [0.34, 0.28, 0.34], [x, [0.7, 1.1][up], [0.35, -0.15][up]], "#5f7a18", i + 1)); for k in 2: parts.append(leafy("bloom%d%d" % [i, k], [0.26, 0.18, 0.26], [x + r.randf_range(-0.08, 0.08), [0.84, 1.24][up] + 0.06 * k, [0.35, -0.15][up] + r.randf_range(-0.1, 0.1)], ["#b8263c", "#7a3a9a", "#e8b0a8", "#d04070"][(i + k) % 4], i * 2 + k + 1))
	s.sculpt("flower-stand", at, parts)
static func _tub(s, at: Array) -> void:
	s.sculpt("tub", at, [p("tub", "lathe", [1.65, 0.46, 1.65], [0, 0.23, 0], "#c89478", {"smooth": false, "profile": [[0.88, 0], [0.96, 0.7], [1, 0.72], [1, 1]]}), p("earth", "cylinder", [1.44, 0.03, 1.44], [0, 0.46, 0], "#4a2412")])
	s.tree("tree", [at[0], 0.3, at[2]], {"height": 5.7, "crown": 4.0, "trunk": 0.34, "leaf": q("#7c8a1e"), "bark": q("#8a4a20"), "bare": 0.56, "clouds": 10, "seed": "oak"})

# ------------------------------------------------------------------ the side street and the orange house
static func _orange(s) -> void:
	var blue := "#0c1a3a"
	s.frame_in([12.5, 0, 0], -90, func() -> void:          # local x runs along the street (the world's z), local z looks at the bakery
		s.sculpt("orange-house", [0, 0, 0], [b("wall", [13.6, 14.4, 9.0], [-2.5, 7.2, -4.5], "#e84408"), b("plinth", [13.65, 0.6, 0.1], [-2.5, 0.3, 0.02], "#c86a40"), b("belt", [13.7, 0.14, 0.14], [-2.5, 4.32, 0.02], WHITE), b("cornice", [14.0, 0.3, 0.5], [-2.5, 14.4, 0.1], WHITE), b("beltb", [0.14, 0.14, 9.0], [4.32, 4.32, -4.5], WHITE), b("pipe", [0.12, 14.0, 0.12], [4.2, 7.0, 0.05], "#3a2a20")])
		windows(s, "orange-one", {"x": -7.35, "n": 5, "step": 2.62, "y": 4.75, "w": 0.95, "h": 1.42, "shut": "#dcbca4", "sw": 0.5, "pane": blue, "box": "", "green": "#5c7a14"})
		windows(s, "orange-two", {"x": -7.35, "n": 5, "step": 2.62, "y": 7.2, "w": 1.0, "h": 2.5, "shut": "#dcbca4", "sw": 0.5, "pane": blue}); balcony(s, "orange-balcony", -8.3, 3.0, 7.13, 0.95)
		windows(s, "orange-three", {"x": -7.35, "n": 5, "step": 2.62, "y": 11.05, "w": 0.95, "h": 1.9, "shut": "#dcbca4", "sw": 0.5, "pane": blue, "box": "", "green": "#5c7a14"})
		var tilt := rad_to_deg(atan2(1.0, 1.75)); s.sculpt("blue-awning", [0, 0, 0], [b("cloth", [11.8, 0.05, 2.02], [-2.6, 3.5, 0.9], "#345088", {"rotation": [tilt, 0, 0]}), b("hem", [11.8, 0.3, 0.04], [-2.6, 2.86, 1.78], "#e8d0bc")])
		s.words("blue-word", "PRIMEURS", [1.4, 2.77, 1.81], 0.21, q("#2350a8"), 0.01)
		s.sculpt("blue-shop", [0, 0, 0.03], [b("panel", [2.4, 2.7, 0.06], [-6.6, 1.95, 0.0], "#f0902a", {"repeat": {"count": 4, "step": [2.85, 0, 0]}}), b("post", [0.24, 3.0, 0.14], [-8.05, 1.9, 0.02], "#1e4a9a", {"repeat": {"count": 5, "step": [2.85, 0, 0]}}), b("head", [11.6, 0.24, 0.14], [-2.35, 3.4, 0.02], "#1e4a9a"), b("sill", [11.6, 0.2, 0.14], [-2.35, 0.62, 0.02], "#1e4a9a")], {"glow": {"color": "#e88a30", "intensity": 0.1, "halo": 0}})
		for i in 3: _fruit(s, [-1.4 - 1.35 * i, 0, 0.75], i))
	s.frame_in([12.5, 0, 4.3], 0, func() -> void:
		windows(s, "south-low", {"x": 2.0, "n": 2, "step": 3.6, "y": 1.2, "w": 1.0, "h": 1.6, "shut": "#f2c8a8", "sw": 0.5}); windows(s, "south-one", {"x": 2.0, "n": 2, "step": 3.6, "y": 4.75, "w": 1.0, "h": 1.42, "shut": "#f2c8a8", "sw": 0.5}); windows(s, "south-two", {"x": 2.0, "n": 2, "step": 3.6, "y": 7.6, "w": 1.0, "h": 1.95, "shut": "#f2c8a8", "sw": 0.5}); windows(s, "south-three", {"x": 2.0, "n": 2, "step": 3.6, "y": 11.05, "w": 1.0, "h": 1.7, "shut": "#f2c8a8", "sw": 0.5}))
	s.sculpt("tan-house", [26.5, 0, 3.9], [b("wall", [9.6, 11.0, 9.0], [0, 5.5, -4.5], "#a8845e"), b("plinth", [9.7, 0.7, 0.1], [0, 0.35, 0.02], "#8a6448")]); s.frame_in([26.5, 0, 3.9], 0, func() -> void: for i in 3: windows(s, "tan-windows", {"x": -3.0, "n": 3, "step": 3.0, "y": [1.2, 4.7, 8.0][i], "w": 1.1, "h": 1.7, "shut": "#c8a888", "sw": 0.5}))
	_car(s, "red-car", [15.95, 0, 8.55], 15, "#d23a10"); _car(s, "blue-car", [17.6, 0, 14.4], 15, "#7a9ab0")
static func _fruit(s, at: Array, k: int) -> void:
	var parts := [b("stand", [1.2, 0.62, 0.8], [0, 0.31, 0], "#a8641e"), b("tray", [1.25, 0.24, 0.6], [0, 0.72, 0.15], "#b87428", {"rotation": [18, 0, 0]})]
	parts.append(p("fruit", "blob", [0.2, 0.2, 0.2], [-0.45, 0.9, 0.0], ["#8aa020", "#f0a020", "#a0b030"][k], {"repeat": {"count": 5, "step": [0.225, 0, 0]}})); parts.append(p("fruit2", "blob", [0.2, 0.2, 0.2], [-0.45, 0.82, 0.24], ["#8aa020", "#f0a020", "#a0b030"][k], {"repeat": {"count": 5, "step": [0.225, 0, 0]}}))
	if k == 0: parts.append(b("low", [0.7, 0.36, 0.5], [0.95, 0.18, 0.35], "#b87428")); parts.append(p("fruit3", "blob", [0.18, 0.18, 0.18], [0.72, 0.4, 0.35], "#8aa020", {"repeat": {"count": 3, "step": [0.22, 0, 0]}}))
	s.sculpt("fruit", at, parts)
static func _car(s, name: String, at: Array, yaw: float, colour: String) -> void:
	var parts := [p("body", "box", [1.75, 0.5, 4.3], [0, 0.55, 0], colour, {"roundness": 0.22}), p("cabin", "loft", [1.55, 0.62, 2.3], [0, 1.08, -0.2], "#12100f", {"smooth": false, "sections": [{"y": 0, "w": 1, "d": 1, "roundness": 0.15}, {"y": 1, "w": 0.84, "d": 0.66, "roundness": 0.15}]}), b("roof", [1.34, 0.07, 1.55], [0, 1.41, -0.2], colour), b("bump", [1.78, 0.12, 0.12], [0, 0.4, 2.16], "#c8b0a0"), b("bump2", [1.78, 0.12, 0.12], [0, 0.4, -2.16], "#c8b0a0"), b("post", [0.07, 0.62, 0.09], [-0.71, 1.09, -0.15], colour, {"repeat": {"count": 2, "step": [1.42, 0, 0]}})]
	for i in 4: parts.append(p("tyre%d" % i, "cylinder", [0.62, 0.2, 0.62], [0.8 if i % 2 else -0.8, 0.31, 1.32 if i < 2 else -1.32], "#15110f", {"rotation": [0, 0, 90]})); parts.append(p("hub%d" % i, "cylinder", [0.3, 0.23, 0.3], [0.8 if i % 2 else -0.8, 0.31, 1.32 if i < 2 else -1.32], "#c0a898", {"rotation": [0, 0, 90]}))
	for x: float in [-0.6, 0.6]: parts.append(p("eye%d" % int(x > 0), "cylinder", [0.24, 0.06, 0.24], [x, 0.62, 2.14], "#fff0d8", {"rotation": [90, 0, 0]}))
	s.sculpt(name, [at[0], -G + 0.04, at[2]], parts, {"rot": yaw})

# ------------------------------------------------------------------ roofs and walls behind the row, the end of the side street
static func _behind(s) -> void:
	s.sculpt("end-house", [0, 0, 0], [b("wall", [6.6, 13.0, 6.0], [13.2, 6.5, -23.0], "#f0b070"), b("sage", [1.6, 14.4, 6.0], [9.1, 7.2, -23.05], "#a8a06a"), b("plinth", [7.4, 1.0, 0.1], [12.6, 0.5, -19.98], "#8a6a5a"), p("roof", "extrude", [6.8, 3.0, 7.0], [13.2, 14.5, -23.0], "#c8480e", {"outline": [[-0.5, -0.5], [0.5, -0.5], [0, 0.5]], "rotation": [0, 90, 0], "roundness": 0})])
	for i in 4: s.frame_in([0, 0, -20], 0, func() -> void: windows(s, "end-windows", {"x": 10.5, "n": 3, "step": 2.1, "y": [0.9, 4.2, 7.2, 10.2][i], "w": 0.82, "h": [1.85, 1.3, 1.35, 1.35][i], "frame": "#c88a58", "pane": "#2a1810"}); windows(s, "end-windows", {"x": 9.15, "n": 1, "y": [1.4, 4.1, 6.5, 9.4][i], "w": 0.72, "h": 1.3, "frame": "#c8b088", "pane": "#101420"}))
	s.sculpt("backs", [0, 0, 0], [b("sage", [6.4, 16.6, 6.0], [5.4, 8.3, -19.0], "#a89a72"), b("sager", [6.8, 0.3, 6.4], [5.4, 16.6, -19.0], WHITE), b("ora", [4.6, 12.6, 5.0], [-0.6, 6.3, -17.0], "#ea8038"), b("chim1", [0.8, 3.0, 0.8], [0.6, 11.6, -14.2], "#d8602a"), b("orb", [4.0, 16.5, 4.0], [15.2, 8.25, -28.6], "#ea7a34"), b("tower", [3.0, 19.0, 3.0], [11.2, 9.5, -27.0], "#6a5668"), b("far", [60, 9.0, 4.0], [-6.0, 4.5, -30.0], "#c8804a")])
	s.frame_in([0, 0, -16], 0, func() -> void: for i in 2: windows(s, "back-windows", {"x": 3.2, "n": 3, "step": 2.2, "y": [9.4, 12.9][i], "w": 1.0, "h": 1.6}))
	s.frame_in([0, 0, -26.6], 0, func() -> void: windows(s, "back-windows", {"x": 14.4, "n": 1, "y": 14.0, "w": 0.9, "h": 1.2})); s.frame_in([0, 0, -14.5], 0, func() -> void: windows(s, "back-windows", {"x": -0.4, "n": 1, "y": 10.4, "w": 0.9, "h": 1.2}))

# ------------------------------------------------------------------ what stands on the square
static func _fountain(s) -> void:
	var c := "#e4a072"; var at := [-3.71, 0.02, 10.35]; var wet := "#4c5550"
	s.sculpt("fountain", at, [p("foot", "cylinder", [5.5, 0.1, 5.5], [0, 0.05, 0], "#c98c66"), p("wall", "lathe", [4.82, 0.8, 4.82], [0, 0.46, 0], c, {"smooth": false, "profile": [[0.95, 0], [0.95, 0.78], [1, 0.8], [1, 1]]}), p("hollow", "cylinder", [4.26, 0.8, 4.26], [0, 0.62, 0], c, {"op": "subtract", "parent": "wall"}), p("water", "cylinder", [4.28, 0.04, 4.28], [0, 0.62, 0], wet, {"color": fl("#4c4a43")}), p("ripple", "torus", [2.3, 2.3, 0.012], [0, 0.64, 0], "#66706a", {"color": fl("#5e5e56"), "rotation": [90, 0, 0]}), p("ripple2", "torus", [3.3, 3.3, 0.012], [0, 0.64, 0], "#5c6660", {"color": fl("#585850"), "rotation": [90, 0, 0]}),
		p("stem", "lathe", [0.86, 1.6, 0.86], [0, 1.4, 0], c, {"profile": [[1, 0], [1, 0.1], [0.66, 0.14], [0.55, 0.5], [0.42, 0.86], [0.7, 1]]}), p("bowl", "lathe", [2.06, 0.3, 2.06], [0, 2.24, 0], c, {"profile": [[0.2, 0], [0.72, 0.4], [1, 0.85], [1, 1], [0.9, 1]]}), p("full", "cylinder", [1.8, 0.02, 1.8], [0, 2.385, 0], "#c89a7c", {"color": fl("#b08468")}), p("neck", "lathe", [0.36, 0.62, 0.36], [0, 2.7, 0], c, {"profile": [[1, 0], [0.55, 0.3], [0.5, 0.8], [0.8, 1]]}), p("cup", "lathe", [0.96, 0.18, 0.96], [0, 3.06, 0], c, {"profile": [[0.3, 0], [0.8, 0.5], [1, 0.9], [0.9, 1]]}), p("tip", "lathe", [0.3, 0.36, 0.3], [0, 3.3, 0], c, {"profile": [[0.5, 0], [0.8, 0.3], [0.9, 0.55], [0.4, 0.9], [0, 1]]})])
	for i in 24: s.stick("drop", [at[0], 2.0, at[2]], [at[0], 2.34, at[2]], 0.022, q("#f0d8c4"), {"opacity": 0.75})
static func _square(s) -> void:
	_scooter(s, [2.27, 0, 9.5], 124.0)
	# the crowns of two trees at the edge of the square, near the high camera
	s.tree("near-tree", [1.85, 0, 18.0], {"height": 6.3, "crown": 3.7, "trunk": 0.3, "leaf": q("#86942a"), "bark": q("#8a4a20"), "bare": 0.55, "clouds": 9, "seed": "elm"}); s.tree("near-tree", [-7.6, 0, 19.2], {"height": 5.6, "crown": 3.8, "trunk": 0.3, "leaf": q("#86942a"), "bark": q("#8a4a20"), "bare": 0.55, "clouds": 6, "seed": "ash"})
static func _scooter(s, at: Array, yaw: float) -> void:
	var t := "#0f8660"; var d := "#0b5a42"
	var parts := [p("body", "box", [0.5, 0.5, 0.86], [0, 0.6, -0.5], t, {"roundness": 0.42}), p("cheek", "blob", [0.62, 0.42, 0.72], [0, 0.52, -0.52], t, {"roundness": 0.55}), b("board", [0.42, 0.08, 0.62], [0, 0.3, 0.14], t), p("shield", "box", [0.6, 0.86, 0.1], [0, 0.72, 0.52], t, {"roundness": 0.4, "rotation": [-14, 0, 0]}), p("inner", "box", [0.42, 0.34, 0.12], [0, 0.6, 0.44], d, {"roundness": 0.4, "rotation": [-14, 0, 0]}), p("neck", "cylinder", [0.12, 0.36, 0.12], [0, 1.2, 0.42], t, {"rotation": [-14, 0, 0]}), p("headlamp", "box", [0.34, 0.2, 0.26], [0, 1.36, 0.42], t, {"roundness": 0.5}), p("lamp", "cylinder", [0.17, 0.05, 0.17], [0, 1.36, 0.56], "#f6dcc0", {"rotation": [90, 0, 0]}),
		p("bar", "cylinder", [0.05, 0.78, 0.05], [0, 1.4, 0.36], "#1a1714", {"rotation": [0, 0, 90]}), p("mirror", "cylinder", [0.13, 0.03, 0.13], [-0.3, 1.66, 0.36], "#2a2622", {"rotation": [90, 0, 0], "repeat": {"count": 2, "step": [0.6, 0, 0]}}), p("stalk", "cylinder", [0.02, 0.24, 0.02], [-0.3, 1.5, 0.36], "#2a2622", {"repeat": {"count": 2, "step": [0.6, 0, 0]}}), p("fender", "box", [0.24, 0.24, 0.52], [0, 0.42, 0.68], t, {"roundness": 0.55}), p("seat", "box", [0.38, 0.13, 0.78], [0, 0.93, -0.42], "#4a1a08", {"roundness": 0.55}), b("rack", [0.3, 0.04, 0.4], [0, 0.98, -0.88], "#2a2622"),
		b("box", [0.56, 0.5, 0.54], [0, 1.26, -0.86], "#f6c09a"), b("lid", [0.6, 0.08, 0.58], [0, 1.54, -0.86], "#0f7a5a"), p("stand", "cylinder", [0.03, 0.32, 0.03], [-0.16, 0.16, 0.0], "#1a1714", {"rotation": [0, 0, -14]}), p("tail", "box", [0.16, 0.08, 0.05], [0, 0.72, -0.94], "#b82010", {"roundness": 0.3})]
	for z: float in [-0.67, 0.67]: var i := int(z > 0); parts.append(p("tyre%d" % i, "cylinder", [0.46, 0.13, 0.46], [0, 0.23, z], "#15110f", {"rotation": [0, 0, 90]})); parts.append(p("rim%d" % i, "cylinder", [0.26, 0.15, 0.26], [0, 0.23, z], "#d8b49c", {"rotation": [0, 0, 90]}))
	s.sculpt("scooter", at, parts, {"rot": yaw})

# ------------------------------------------------------------------ lamps and strings of bulbs
const LAMPS := {"d": [8.58, 3.24], "c": [-0.46, 5.95], "b": [-7.95, 6.0], "a": [-12.76, 1.97], "e": [1.5, 19.6]}
static func _lamps(s) -> void:
	for k: String in LAMPS:
		var x: float = LAMPS[k][0]; var z: float = LAMPS[k][1]
		s.sculpt("lamp-" + k, [x, 0, z], [p("foot", "lathe", [0.44, 0.66, 0.44], [0, 0.33, 0], IRON, {"smooth": false, "profile": [[1, 0], [1, 0.06], [0.84, 0.1], [0.5, 0.92], [0.6, 1]]}), p("post", "cylinder", [0.13, 3.1, 0.13], [0, 2.1, 0], IRON, {"taper": 0.12}), p("ring", "blob", [0.22, 0.16, 0.22], [0, 3.16, 0], IRON), p("cup", "cylinder", [0.34, 0.06, 0.34], [0, 3.66, 0], IRON), b("low", [0.4, 0.06, 0.4], [0, 3.7, 0], IRON), b("bar", [0.035, 0.6, 0.035], [0.235, 4.02, 0.235], IRON, {"rotation": [6, 0, -6], "repeat": {"count": 4, "turn": [0, 90, 0], "pivot": [0, 4, 0]}}), b("cap", [0.68, 0.05, 0.68], [0, 4.33, 0], IRON), p("hat", "convex", [0.64, 0.28, 0.64], [0, 4.48, 0], IRON, {"points": [[-0.5, -0.5, -0.5], [0.5, -0.5, -0.5], [0.5, -0.5, 0.5], [-0.5, -0.5, 0.5], [-0.14, 0.5, 0.14], [0.14, 0.5, -0.14]]}), p("knob", "blob", [0.1, 0.2, 0.1], [0, 4.7, 0], IRON)], {"rot": 4})
		s.sculpt("glass-" + k, [x, 0, z], [p("glass", "loft", [0.52, 0.58, 0.52], [0, 4.02, 0], "#ffd8b0", {"smooth": false, "sections": [{"y": 0, "w": 0.72, "d": 0.72, "roundness": 0}, {"y": 1, "w": 1, "d": 1, "roundness": 0}]})], {"rot": 4, "glow": {"color": "#ffdcb0", "intensity": 0.55, "halo": 0}})
		if k == "e": continue
		s.rod("shine-" + k, [x, 1.9, z], [0.05, 0.95, 0.05], "#ffe070", {"glow": {"color": "#ffc83a", "intensity": 2.6, "halo": 4}}); s.lamp("light-" + k, "point", [x + (0.35 if k == "d" else 0.0), 2.4, z - 0.3], {"color": "#ffd84a", "intensity": 34.0, "range": 5.5})
	s.rod("shine-cafe", [-5.2, 1.6, 0.24], [0.05, 1.5, 0.05], "#ffe070", {"glow": {"color": "#ffd23c", "intensity": 4.0, "halo": 4}}); s.lamp("light-cafe", "point", [-5.4, 2.3, 1.3], {"color": "#ffd84a", "intensity": 50.0, "range": 6.5}); s.lamp("light-hall", "point", [7.5, 3.2, -1.4], {"color": "#ffc890", "intensity": 9.0, "range": 5.0}); s.lamp("light-end", "point", [12.4, 4.4, -18.4], {"color": "#ffe04a", "intensity": 220.0, "range": 14.0}); s.lamp("light-street", "point", [10.6, 3.6, -8.0], {"color": "#ffd84a", "intensity": 30.0, "range": 7.0})
	s.rod("shine-end", [12.0, 3.6, -19.4], [0.08, 1.9, 0.08], "#ffe88a", {"glow": {"color": "#ffcf50", "intensity": 3.2, "halo": 4}})
## Cables with a white bulb every so often.
static func _lines(s) -> void:
	var runs := [[[-7.95, 4.4, 6.0], [-4.2, 4.55, 0.3], 0.7], [[-7.95, 4.4, 6.0], [-6.4, 4.55, 0.3], 0.6], [[-0.46, 4.4, 5.95], [-4.2, 4.55, 0.3], 0.7], [[-0.46, 4.4, 5.95], [-2.0, 4.55, 0.3], 0.6], [[-7.95, 3.9, 6.0], [-0.46, 3.9, 5.95], 0.9], [[-12.76, 4.3, 1.97], [-7.95, 4.3, 6.0], 0.7]]
	for i in 5: runs.append([[8.8, 6.9 - 0.45 * (i % 3), -1.6 - 1.5 * i], [12.45, 6.8 - 0.3 * (i % 2), -1.2 - 1.6 * i], 0.5])
	for i in runs.size():
		var a: Vector3 = s.v3(runs[i][0]); var z: Vector3 = s.v3(runs[i][1]); var sag: float = runs[i][2]; s.cables("line%d" % i, [runs[i][0], runs[i][1]], {"sag": sag, "thick": 0.022, "color": "#2a1c14"}); var n := int(a.distance_to(z) / 0.42); var bulbs := []
		for k in range(1, n): var t := float(k) / n; var c := a.lerp(z, t) - Vector3(0, 4.0 * sag * t * (1 - t) + 0.06, 0); bulbs.append(p("bulb%d" % k, "blob", [0.085, 0.1, 0.085], [c.x, c.y, c.z], "#fff0d8", {"roundness": 0}))
		s.sculpt("bulbs%d" % i, [0, 0, 0], bulbs, {"glow": {"color": "#ffe8c0", "intensity": 0.6, "halo": 0}})
## Drops that fall out of the upper bowl into the basin, over and over: words for film.move.
static func falling() -> Dictionary:
	var out := {}
	for i in 24:
		var a := TAU * (i % 8) / 8.0 + 0.2; var late := (i / 8) / 3.0 + 0.11 * (i % 5); var name := "drop" if i == 0 else "drop-%d" % (i + 1)
		out[name] = {"fn": func(f: int) -> Transform3D: var t := fposmod(f / 13.0 + late, 1.0); var out_by := 1.0 + 0.34 * t; return Transform3D(Basis(), Vector3(-3.71 + cos(a) * out_by, G + 2.3 - 1.62 * t * (0.35 + 0.65 * t) - 0.17, 10.35 + sin(a) * out_by))}
	return out
