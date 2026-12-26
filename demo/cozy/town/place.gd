extends RefCounted
## The square of a small French town in evening light: a row of tall houses (bakery, cafe, a yellow and two houses at the left), a side street with an orange house, a fountain, parasols, lamps. Three films use it.
## License: AGPL-3.0-or-later (godot_clay). Everything is built from shapes. The bakery's front is the plane z = 0 and runs from x = 0 to 8.76, the square lies before it (+z), the road is right of x = 9.
const STEP := [0.16, 0.33, 0.5]       # the three steps up to the bakery
const G := 0.16                      # the pavement is so high over the road; heights below count from the pavement
const SUN := {"x": 10.0, "y": 5.6, "z": 10.0}          # where the low sun stands
const IRON := "#2b3a47"
const WHITE := "#e8f9fc"
const DARK := "#2d3842"

static func b(id: String, size: Array, at: Array, colour: String, more := {}) -> Dictionary: return {"id": id, "shape": "box", "size": size, "position": at, "color": colour, "roundness": 0}.merged(more, true)
static func p(id: String, shape: String, size: Array, at: Array, colour: String, more := {}) -> Dictionary: return {"id": id, "shape": shape, "size": size, "position": at, "color": colour}.merged(more, true)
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
		var wide: float = w + 0.2; parts.append(b("chest", [wide, 0.26, 0.3], [x, y - 0.12, z + 0.2], o.get("wood", "#725b4f"), r)); for k in 3: parts.append(leafy("green%d" % k, [wide * 0.42, 0.26, 0.34], [x + (k - 1) * wide * 0.31, y + 0.06, z + 0.2], o.get("green", "#5c8148"), 4 + k, r))
		if o.box != "": for k in 4: parts.append(leafy("bloom%d" % k, [wide * 0.3, 0.15, 0.27], [x + (k - 1.5) * wide * 0.235, y + 0.18, z + 0.21], o.box, 11 + k, r))
	s.sculpt(name, [0, 0, 0], parts)
## A balcony along a front: a white slab and a black rail. x0, x1 its ends, y its floor.
static func balcony(s, name: String, x0: float, x1: float, y: float, deep := 0.95, z := 0.0) -> void:
	var w := x1 - x0; var m := (x0 + x1) / 2; var n := mini(63, int(w / 0.17)); var parts := [b("slab", [w, 0.13, deep], [m, y - 0.065, z + deep / 2], WHITE), b("hem", [w + 0.06, 0.05, deep + 0.05], [m, y - 0.015, z + deep / 2], "#d5dfde"), b("top", [w, 0.05, 0.05], [m, y + 0.98, z + deep - 0.05], IRON), b("low", [w, 0.03, 0.03], [m, y + 0.1, z + deep - 0.05], IRON)]
	for i in 2: parts.append(b("side%d" % i, [0.05, 0.05, deep], [x0 + 0.03 if i == 0 else x1 - 0.03, y + 0.98, z + deep / 2], IRON))
	parts.append(b("bars", [0.026, 0.96, 0.026], [x0 + 0.03, y + 0.5, z + deep - 0.05], IRON, row(n + 1, (w - 0.06) / n))); s.sculpt(name, [0, 0, 0], parts)
static func ridge(id: String, w: float, h: float, rise: float, d: float, x: float, colour: String) -> Dictionary: return p(id, "extrude", [d + 0.8, rise, w + 0.5], [x, h + rise / 2, -d / 2], colour, {"outline": [[-0.5, -0.5], [0.5, -0.5], [0, 0.5]], "rotation": [0, 90, 0], "roundness": 0})
static func hip(id: String, x0: float, x1: float, y: float, rise: float, d: float, top: Array, colour: String) -> Dictionary:
	var w := x1 - x0; return p(id, "convex", [w, rise, d], [(x0 + x1) / 2, y + rise / 2, -d / 2 + 0.35], colour, {"points": [[-0.5, -0.5, -0.5], [0.5, -0.5, -0.5], [0.5, -0.5, 0.5], [-0.5, -0.5, 0.5], [(top[0] - x0) / w - 0.5, 0.5, 0.02], [(top[1] - x0) / w - 0.5, 0.5, -0.02]]})

# ------------------------------------------------------------------ ground
static func _ground(s) -> void:
	s.frame(0, 0, 0, 0)
	s.box("road", [24.0, 0, 8.0], [32.0, 0.04, 70.0], "#76716b")
	s.frame(0, 0, 0, G - 0.04)
	s.box("under", [-9.0, 0, 13.9], [35.6, 0.03, 28.2], "#7c6d63")
	s.paving("plaza", [-4.77, 0, 13.76], {"size": [25.44, 26.5], "tile": 2.2, "color": "#c7b59b", "groove": "#7d6d60", "top": 0.04, "wide": 0.075})
	s.frame(0, 0, 0, G)
	s.sculpt("rim", [0, 0, 0], [b("band", [0.8, 0.02, 40.0], [8.38, 0.0, 20.0], "#7c6d61"), b("gutter", [0.18, 0.024, 40.0], [8.83, 0.0, 19.5], "#5a4f49"), b("stone", [0.35, 0.17, 40.0], [9.1, -0.07, 19.5], "#867d73"), b("foot", [27, 0.015, 0.95], [-4.75, 0.0, 0.42], "#7b6a5c"), b("cut", [0.354, 0.174, 0.02], [9.1, -0.07, 1.4], "#756d66", {"repeat": {"count": 20, "step": [0, 0, 1.6]}})])
	s.sculpt("ring", [-3.71, 0.0, 10.35], [p("dark", "cylinder", [9.12, 0.016, 9.12], [0, 0.008, 0], "#7d6d61"), p("light", "cylinder", [7.7, 0.02, 7.7], [0, 0.01, 0], "#b4a287")])

# ------------------------------------------------------------------ the bakery
static func _bakery(s) -> void:
	var w := "#e2dac5"; var g := "#2c573f"; var inside := "#e9e4c8"; var pl := "#998e8c"
	s.sculpt("bakery", [0, 0, 0], [b("upper", [8.62, 3.9, 12.0], [4.51, 5.65, -6.0], w), b("pierl", [0.3, 3.8, 0.5], [0.35, 1.9, -0.25], w), b("head", [8.4, 0.7, 0.3], [4.2, 3.95, -0.15], w), b("mid", [0.37, 3.3, 0.3], [6.488, 2.1, -0.15], w), b("midb", [0.05, 2.7, 1.5], [6.648, 1.85, -1.05], w), b("headd", [2.4, 0.5, 0.3], [7.4, 3.56, -0.15], w), b("under", [5.8, 0.2, 0.3], [3.4, 0.61, -0.15], w), b("pierr", [0.384, 3.5, 0.34], [8.308, 2.1, -0.17], w), p("corner", "cylinder", [0.64, 4.24, 0.64], [8.5, 2.12, -0.32], w), b("sidew", [0.3, 3.7, 1.86], [8.67, 2.15, -1.25], w), b("sideb", [0.24, 4.2, 5.2], [8.64, 2.1, -9.4], "#cfd0b4"), b("sidel", [0.24, 0.6, 4.7], [8.64, 0.3, -4.6], w), b("sideh", [0.24, 0.5, 4.7], [8.64, 3.95, -4.6], w),
		b("belt", [8.9, 0.14, 0.16], [4.44, 4.37, 0.05], WHITE), b("belts", [0.14, 0.14, 12.0], [8.8, 4.37, -6.0], WHITE), b("eave", [9.4, 0.2, 12.7], [4.38, 7.6, -5.9], WHITE), hip("roof", -0.4, 9.16, 7.7, 3.05, 12.8, [3.3, 5.7], "#af5d4a"), b("pipe", [0.11, 7.5, 0.1], [0.04, 3.8, 0.17], "#6b5f58"),
		b("plinth", [6.3, 0.46, 0.34], [3.3, 0.23, -0.1], pl), b("plinthr", [0.3, 0.46, 0.1], [8.42, 0.23, 0.0], pl), p("plinthc", "cylinder", [0.72, 0.46, 0.72], [8.52, 0.23, -0.32], pl), b("plinths", [0.06, 0.46, 11.6], [8.83, 0.23, -6.2], pl),
		b("sign", [5.94, 0.5, 0.1], [3.4, 3.96, 0.05], "#30593d"),
		# the shop window: a green frame round an opening, two bars
		b("wl", [0.19, 2.8, 0.14], [0.598, 2.007, -0.045], g), b("wr", [0.19, 2.8, 0.14], [6.208, 2.007, -0.045], g), b("wt", [5.8, 0.18, 0.14], [3.403, 3.317, -0.045], g), b("wb", [5.8, 0.17, 0.14], [3.403, 0.692, -0.045], g), b("bar", [0.09, 2.6, 0.1], [2.5, 2.0, -0.06], g, row(2, 1.82)),
		# the door's frame
		b("dl", [0.212, 3.0, 0.1], [6.567, 2.0, 0.054], g), b("dr", [0.192, 3.0, 0.1], [8.212, 2.0, 0.054], g), b("dt", [1.847, 0.298, 0.1], [7.385, 3.358, 0.054], g),
		# the window round the corner
		b("sl", [0.2, 3.1, 0.18], [8.74, 2.15, -2.46], g), b("sr", [0.2, 3.1, 0.18], [8.74, 2.15, -6.95], g), b("st", [0.2, 0.16, 4.6], [8.74, 3.68, -4.7], g), b("sb", [0.24, 0.16, 4.6], [8.74, 0.66, -4.7], g)])
	s.words("sign-word", "BOULANGERIE", [3.4, 3.8, 0.12], 0.285, "#b8af66", 0.03)
	windows(s, "bakery-windows", {"x": 1.545, "n": 3, "step": 2.957, "y": 4.97, "w": 1.09, "h": 1.75, "sw": 0.39, "shut": "#437248", "box": "#ba4e68"})
	s.frame_in([8.76, 0, -2.5], 90, func() -> void: windows(s, "bakery-side", {"x": -0.2, "n": 3, "step": 2.7, "y": 4.98, "w": 1.0, "h": 1.7, "shut": "#437248"}))
	# what is behind the panes: warm walls that glow a little, so that they stay bright in the shade
	var warm := {"glow": {"color": "#ffb070", "intensity": 0.34, "halo": 0}}
	s.sculpt("shop-in", [0, 0, 0], [b("back", [5.7, 3.1, 0.05], [3.4, 2.2, -0.82], inside), b("left", [0.05, 3.1, 0.8], [0.62, 2.2, -0.42], "#a5b1b2"), b("lid", [5.7, 0.05, 0.8], [3.4, 3.72, -0.42], "#c7cdc7"), b("foot", [5.7, 0.05, 0.8], [3.4, 0.72, -0.42], "#ced1c5"), b("sback", [0.05, 3.1, 4.6], [8.1, 2.2, -4.7], inside)], warm)
	s.sculpt("hall", [0, 0, 0], [b("back", [2.0, 3.0, 0.06], [7.4, 2.0, -2.03], "#ffffc8"), b("right", [0.06, 3.0, 1.75], [8.146, 2.0, -1.14], "#e3e1cd"), b("left", [0.02, 3.0, 1.75], [6.665, 2.0, -1.14], "#cdcbbd"), b("lid", [1.5, 0.06, 2.0], [7.4, 3.3, -1.0], "#c7cdc7")], warm)
	s.box("hall-floor", [7.4, 0, -1.02], [1.48, 0.56, 2.0], "#645540", {"material": "wood"})
	var leaf := func() -> void: s.sculpt("door-leaf", [0, 0, 0], [b("leaf", [0.06, 2.67, 1.33], [0, 1.85, -0.665], "#35874e")])
	s.frame_in([6.69, 0, -0.1], -18.5, leaf)
	# three rows of bread and what is left over on the lowest board; the shelves run on round the corner
	var r: RandomNumberGenerator = s.dice("bread"); var rows := [[2.7, 8, 1.05, 5.7, 0.42, 0.21, "#827365"], [2.05, 6, 1.17, 5.54, 0.8, 0.13, "#c5b17a"], [1.44, 8, 1.05, 5.64, 0.36, 0.21, "#c49e70"], [0.79, 12, 0.91, 5.96, 0.24, 0.115, "#c9b17c"]]
	for i in 4:
		var y: float = rows[i][0]; var n: int = rows[i][1]; var tall: float = rows[i][5]; var parts := [] if i == 3 else [b("board", [5.5, 0.05, 0.42], [3.42, y - 0.025, -0.52], "#827062")]
		for k in n: parts.append(p("loaf%d" % k, "blob", [rows[i][4] * r.randf_range(0.94, 1.05), tall * r.randf_range(0.94, 1.06), 0.26], [lerpf(rows[i][2], rows[i][3], k / (n - 1.0)), y + tall * 0.46, -0.5 + r.randf_range(-0.03, 0.03)], rows[i][6], {"roundness": 0.62, "rotation": [0, r.randf_range(-8, 8) if i < 3 else r.randf_range(-35, 35), 0]}))
		s.sculpt("bread%d" % i, [0, 0, 0], parts, {"glow": {"color": "#c86a20", "intensity": 0.1, "halo": 0}})
	var side := []
	for i in 3: side.append(b("board%d" % i, [0.4, 0.05, 4.4], [8.4, [2.63, 1.99, 1.37][i], -4.7], "#827062")); for k in 6: side.append(p("loaf%d%d" % [i, k], "blob", [0.28, 0.24, 0.42], [8.42, [2.76, 2.12, 1.5][i], -2.9 - 0.72 * k], "#c49e70", {"roundness": 0.6}))
	s.sculpt("bread-side", [0, 0, 0], side)
	# the striped awning
	var step := 5.93 / 18.0; var cloth := []; var tilt := rad_to_deg(atan2(0.55, 1.22))
	for i in 2: var c: String = ["#c2625f", "#eae0d3"][i]; cloth.append(b("cloth%d" % i, [step, 0.03, 1.34], [0.44 + step * (i + 0.5), 3.42, 0.74], c, {"rotation": [tilt, 0, 0]}.merged({"repeat": {"count": 9, "step": [step * 2, 0, 0]}}))); cloth.append(b("hem%d" % i, [step, 0.29, 0.03], [0.44 + step * (i + 0.5), 3.0, 1.35], c, {"repeat": {"count": 9, "step": [step * 2, 0, 0]}}))
	s.sculpt("awning", [0, 0, 0], cloth)
	# three steps up to the door; each is a body of its own, so that a motion knows where its feet may stand
	for i in 3: s.box("step", [[7.372, 7.373, 7.392][i], 0, [0.603, 0.412, 0.239][i]], [[2.343, 2.142, 1.883][i], STEP[i], [1.206, 0.824, 0.477][i]], "#b4ab9b")
	s.sculpt("treads", [0, 0, 0], range(3).map(func(i: int) -> Dictionary: return b("t%d" % i, [[2.343, 2.142, 1.883][i], 0.012, [1.206, 0.824, 0.477][i]], [[7.372, 7.373, 7.392][i], STEP[i], [0.603, 0.412, 0.239][i]], "#b2aa9d")))
	# the sign that hangs at the corner
	s.sculpt("ring-sign", [0, 0, 0], [b("arm", [1.35, 0.05, 0.05], [9.43, 5.03, -0.5], IRON), b("board", [0.62, 0.68, 0.07], [9.7, 4.66, -0.5], "#33674e"), p("ring", "torus", [0.4, 0.4, 0.07], [9.56, 4.68, -0.46], "#beb665")])
	_bicycle(s, [2.12, 0, 0.78]); _pot(s, [0.76, 0, 0.5], 0.46); _pot(s, [-2.6, 0, 0.5]); _pot(s, [-4.9, 0, 0.75], 0.42)
	var crates := []
	for i in 3: crates.append(b("c%d" % i, [0.65, 0.19, 0.5], [0, 0.1 + 0.2 * i, 0], "#9b7852", {"rotation": [0, [2.0, -2.0, 1.0][i], 0]})); crates.append(b("slat%d" % i, [0.67, 0.02, 0.52], [0, 0.2 + 0.2 * i, 0], "#665144"))
	for i in 3: crates.append(p("stick%d" % i, "blob", [0.075, 0.6, 0.075], [0.0 + 0.11 * i, 0.82, 0.0 + 0.05 * i], "#b7965c", {"roundness": 0.4, "rotation": [0, 0, -13 + 2 * i]}))
	s.sculpt("crates", [5.2, 0, 0.62], crates); s.sculpt("sack", [5.78, 0, 0.55], [p("sack", "box", [0.42, 0.66, 0.36], [0, 0.33, 0], "#c9cbc3", {"roundness": 0.62}), p("knot", "blob", [0.14, 0.1, 0.12], [0, 0.68, 0], "#c0c8c4")])
static func _pot(s, at: Array, k := 0.5) -> void:
	var parts := [p("pot", "lathe", [k, k * 0.95, k], [0, k * 0.47, 0], "#b06c49", {"profile": [[0.72, 0], [0.92, 0.8], [1, 0.82], [1, 1], [0.86, 1]]}), leafy("mid", [k * 1.2, k * 1.4, k * 1.2], [0, k * 1.55, 0], "#557c46", 3), leafy("bloom", [k * 0.7, k * 0.3, k * 0.5], [-k * 0.2, k * 2.1, k * 0.35], "#c8a55a", 9)]
	for i in 6: var a := TAU * i / 6.0; parts.append(leafy("leaf%d" % i, [k * 0.7, k * 0.66, k * 0.7], [cos(a) * k * 0.4, k * (1.35 + 0.65 * (i % 2)), sin(a) * k * 0.4], ["#557c46", "#5f8a52", "#4c7040"][i % 3], i + 5))
	s.sculpt("pot", at, parts)
static func _bicycle(s, at: Array) -> void:
	var c := "#8fb59f"; var parts := []; var tube := func(id: String, a: Vector3, z: Vector3, t: float, colour: String) -> void: var d := z - a; parts.append(p(id, "cylinder", [t, d.length(), t], [(a.x + z.x) / 2, (a.y + z.y) / 2, (a.z + z.z) / 2], colour, {"rotation": s._along(d)}))
	for i in 2: var x := -0.57 if i == 0 else 0.57; parts.append(p("tyre%d" % i, "torus", [0.72, 0.72, 0.045], [x, 0.37, 0], "#2d3a47")); parts.append(b("spoke%d" % i, [0.012, 0.68, 0.012], [x, 0.37, 0], "#a6c1d5", {"repeat": {"count": 7, "turn": [0, 0, 180.0 / 7], "pivot": [x, 0.37, 0]}})); parts.append(p("hub%d" % i, "cylinder", [0.06, 0.09, 0.06], [x, 0.37, 0], "#869fb1", {"rotation": [90, 0, 0]}))
	var seat := Vector3(-0.27, 0.86, 0); var crank := Vector3(-0.03, 0.3, 0); var head := Vector3(0.38, 0.84, 0); var back := Vector3(-0.57, 0.36, 0); var fore := Vector3(0.57, 0.36, 0)
	tube.call("down", seat, crank, 0.04, c); tube.call("top", Vector3(-0.25, 0.8, 0), head, 0.04, c); tube.call("low", crank, Vector3(0.38, 0.74, 0), 0.045, c); tube.call("stay", crank, back, 0.03, c); tube.call("stay2", Vector3(-0.25, 0.8, 0), back, 0.03, c); tube.call("fork", Vector3(0.33, 0.98, 0), fore, 0.035, c); tube.call("post", seat, Vector3(-0.29, 0.98, 0), 0.03, "#869fb1"); tube.call("bar", Vector3(0.28, 1.06, -0.27), Vector3(0.28, 1.06, 0.27), 0.03, "#313d48"); tube.call("stem", Vector3(0.36, 0.92, 0), Vector3(0.28, 1.06, 0), 0.03, "#869fb1")
	parts.append(p("saddle", "blob", [0.27, 0.08, 0.17], [-0.3, 1.0, 0], "#493b40", {"roundness": 0.3, "taper": 0.0})); parts.append(b("basket", [0.38, 0.28, 0.36], [0.74, 1.06, 0], "#b09864")); parts.append(b("pedal", [0.16, 0.04, 0.3], [0.0, 0.14, 0], "#2d3a47")); parts.append(b("weave", [0.39, 0.02, 0.37], [0.74, 1.19, 0], "#806a51"))
	parts.append(p("stick", "blob", [0.1, 0.56, 0.1], [0.82, 1.32, 0], "#c9b177", {"roundness": 0.4, "rotation": [0, 0, -30]}))
	s.sculpt("bicycle", at, parts)

# ------------------------------------------------------------------ the cafe under the green house
static func _cafe(s) -> void:
	var w := "#9cb099"; var red := "#713946"
	s.sculpt("green-house", [0, 0, 0.12], [b("wall", [8.82, 11.1, 9.0], [-4.19, 5.55, -4.5], w), p("gable", "extrude", [8.6, 3.4, 0.5], [-4.3, 12.8, -0.25], w, {"outline": [[-0.5, -0.5], [0.5, -0.5], [0, 0.5]], "roundness": 0}), p("roof", "extrude", [9.5, 3.8, 9.4], [-4.3, 12.95, -4.75], "#a45e51", {"outline": [[-0.5, -0.5], [0.5, -0.5], [0, 0.5]], "roundness": 0}), b("cornice", [8.9, 0.2, 0.3], [-4.3, 11.14, 0.08], WHITE), p("eye", "cylinder", [0.8, 0.14, 0.8], [-4.3, 12.6, 0.0], DARK, {"rotation": [90, 0, 0]}), b("belt", [8.6, 0.15, 0.16], [-4.31, 4.315, 0.04], WHITE), b("plinth", [8.82, 0.45, 0.12], [-4.19, 0.225, 0.04], "#918b8a")])
	for i in 2: windows(s, "green-windows", {"x": -7.29, "n": 4, "step": 2.13, "y": [4.94, 8.3][i], "w": 0.86, "h": [1.72, 1.6][i], "z": 0.12, "shut": "#853a47", "sw": 0.44, "box": "#d9b264", "green": "#758a53", "wood": "#645e45"})
	var glow := {"glow": {"color": "#ff8a1a", "intensity": 0.32, "halo": 0}}
	s.sculpt("cafe-glass", [0, 0, 0.14], [b("left", [3.1, 2.6, 0.06], [-6.75, 1.98, 0.0], "#b07a42"), b("right", [2.6, 2.6, 0.06], [-1.7, 1.98, 0.0], "#a26e3e")], glow); s.sculpt("cafe-door", [0, 0, 0.14], [b("lit", [1.9, 2.95, 0.05], [-4.12, 1.8, 0.0], "#ffffe5")], {"glow": {"color": "#ffcf60", "intensity": 0.8, "halo": 0}})
	s.sculpt("cafe-front", [0, 0, 0.14], [b("top", [8.1, 0.14, 0.14], [-4.39, 3.35, 0.03], red), b("sill", [8.1, 0.13, 0.14], [-4.39, 0.765, 0.03], red), b("bar0", [0.16, 2.8, 0.14], [-8.4, 2.0, 0.03], red), b("bar1", [0.2, 2.8, 0.14], [-5.2, 2.0, 0.03], red), b("bar2", [0.2, 2.8, 0.14], [-3.1, 2.0, 0.03], red), b("bar3", [0.15, 2.72, 0.14], [-0.415, 2.06, 0.03], red), b("doorbar", [0.1, 2.9, 0.08], [-4.6, 1.8, 0.05], "#e2fae8", row(3, 0.48))])
	var tilt := rad_to_deg(atan2(0.72, 1.75)); s.sculpt("cafe-awning", [0, 0, 0.14], [b("cloth", [8.36, 0.04, 1.88], [-4.31, 3.82, 0.88], "#a2675b", {"rotation": [tilt, 0, 0]}), b("hem", [8.36, 0.32, 0.04], [-4.31, 3.35, 1.77], "#e8e2ce")])
	s.words("cafe-word", "CAFE DE LA PLACE", [-4.3, 3.25, 1.935], 0.2, "#8f444d", 0.01)
	for t: Array in [[-5.7, 4.9, 20], [-2.65, 5.0, 65], [-4.4, 2.75, 40], [-1.25, 2.75, 10], [-7.15, 2.6, 80]]: _table(s, [t[0], 0, t[1]], t[2])
static func _table(s, at: Array, turn: float) -> void:
	var c := "#a08c5c"; var three := {"repeat": {"count": 3, "turn": [0, 120, 0], "pivot": [0, 0, 0]}}; var parts := [p("top", "cylinder", [0.8, 0.045, 0.8], [0, 0.74, 0], "#def4ff"), p("leg", "cylinder", [0.07, 0.72, 0.07], [0, 0.37, 0], IRON), p("foot", "cylinder", [0.5, 0.05, 0.5], [0, 0.03, 0], IRON), b("seat", [0.42, 0.06, 0.42], [0, 0.46, 0.82], c, three), b("back", [0.42, 0.36, 0.05], [0, 0.76, 1.03], c, three)]
	for k: Array in [[-0.18, 0.64], [0.18, 0.64], [-0.18, 1.0], [0.18, 1.0]]: parts.append(b("l%d%d" % [int(k[0] > 0), int(k[1] > 0.8)], [0.034, 0.46, 0.034], [k[0], 0.22, k[1]], IRON, three))
	s.sculpt("table", at, parts, {"rot": turn})
	s.sculpt("parasol", at, [p("mast", "cylinder", [0.05, 2.5, 0.05], [0, 1.25, 0], "#4e4f53"), p("shade", "cylinder", [2.5, 0.48, 2.5], [0, 2.32, 0], "#faffff", {"taper": 0.97}), p("rim", "cylinder", [2.54, 0.15, 2.54], [0, 2.01, 0], "#843a42"), p("knob", "blob", [0.08, 0.1, 0.08], [0, 2.6, 0], "#746061")])

# ------------------------------------------------------------------ the yellow house, and the two at the left
static func _yellow(s) -> void:
	s.sculpt("yellow-house", [0, 0, 0.15], [b("wall", [7.0, 14.0, 9.0], [-12.12, 7.0, -4.5], "#dbbc6a"), b("cornice", [7.3, 0.25, 0.4], [-12.12, 14.0, 0.1], WHITE), b("plinth", [7.05, 0.6, 0.1], [-12.12, 0.3, 0.02], "#a9957d"), b("belt", [7.05, 0.1, 0.1], [-12.12, 10.45, 0.02], "#e7e1bf"), b("pipe", [0.1, 13.8, 0.1], [-8.68, 7.0, 0.05], "#536670"),
		b("dframe", [1.5, 3.1, 0.1], [-12.05, 1.72, 0.03], WHITE), b("door", [1.16, 2.85, 0.1], [-12.05, 1.68, 0.06], "#705044"), b("fan", [1.16, 0.06, 0.12], [-12.05, 2.6, 0.07], "#473839"), b("d1", [2.3, 0.17, 0.75], [-12.05, 0.085, 0.4], "#b9b6b0"), b("d2", [1.9, 0.34, 0.4], [-12.05, 0.17, 0.22], "#b9b6b0")])
	windows(s, "yellow-low", {"x": -14.55, "n": 1, "y": 1.05, "w": 1.0, "h": 1.75, "z": 0.15, "pane": "#253752"}); windows(s, "yellow-low", {"x": -9.85, "n": 1, "y": 1.05, "w": 0.95, "h": 1.75, "z": 0.15, "pane": "#253752"})
	for i in 2: windows(s, "yellow-tall", {"x": -14.45, "n": 3, "step": 2.32, "y": [4.02, 7.2][i], "w": 1.12, "h": 2.42, "z": 0.15, "shut": "#3e6e48", "sw": 0.44}); balcony(s, "yellow-balcony", -15.45, -8.78, [3.98, 7.14][i], 0.9, 0.15)
	windows(s, "yellow-top", {"x": -14.45, "n": 3, "step": 2.32, "y": 11.1, "w": 1.05, "h": 1.7, "z": 0.15, "shut": "#3e6e48", "sw": 0.44, "box": "#ad6998"})
	for x: float in [-13.75, -10.5]: _pot(s, [x, 0, 0.75], 0.6)
static func _left(s) -> void:
	s.frame_in([-15.54, 0, 7.85], 100.4, func() -> void:          # their fronts look over the square; local x runs away from the camera
		s.sculpt("grey-house", [0, 0, 0], [b("wall", [10.6, 11.2, 8.0], [5.3, 5.6, -4.0], "#aac5cc"), b("low", [10.6, 3.6, 0.06], [5.3, 1.8, 0.0], "#aabcc2"), b("cornice", [10.9, 0.22, 0.4], [5.3, 11.2, 0.1], WHITE), ridge("roof", 10.6, 11.3, 3.0, 8.0, 5.3, "#b26950"), b("belt", [10.6, 0.1, 0.12], [5.3, 4.1, 0.02], "#d1e7f1"), b("plinth", [10.7, 0.5, 0.1], [5.3, 0.25, 0.03], "#998e8c"), b("pipe", [0.1, 11.0, 0.1], [0.04, 5.5, 0.06], "#6b7e88")])
		for i in 2: windows(s, "grey-windows", {"x": 1.6, "n": 3, "step": 3.1, "y": [4.75, 8.2][i], "w": 1.12, "h": 1.6, "shut": "#e5eef2", "sw": 0.66, "box": "#b4629c"})
		s.sculpt("grocer", [0, 0, 0.05], [b("glass", [5.6, 2.3, 0.05], [3.6, 1.9, 0.0], "#997a53"), b("lit", [1.3, 2.7, 0.06], [7.3, 1.75, 0.0], "#ffffbe"), b("f0", [0.2, 2.9, 0.12], [0.75, 1.9, 0.02], "#377854"), b("f1", [0.18, 2.6, 0.12], [3.6, 1.9, 0.02], "#377854"), b("f2", [0.2, 2.9, 0.12], [6.5, 1.9, 0.02], "#377854"), b("f3", [0.2, 2.9, 0.12], [8.05, 1.9, 0.02], "#377854"), b("f4", [7.5, 0.22, 0.12], [4.4, 3.2, 0.02], "#377854"), b("f5", [5.7, 0.2, 0.12], [3.6, 0.7, 0.02], "#377854")], {"glow": {"color": "#ff8a20", "intensity": 0.16, "halo": 0}})
		s.sculpt("grocer-awning", [0, 0, 0], [b("cloth", [7.6, 0.04, 1.75], [4.4, 3.45, 0.82], "#4a7260", {"rotation": [22, 0, 0]}), b("hem", [7.6, 0.24, 0.04], [4.4, 3.02, 1.63], "#2b5758")])
		_flowers(s, [2.3, 0, 1.5])
		s.sculpt("pink-house", [0, 0, 0.02], [b("wall", [8.6, 13.4, 8.0], [-4.3, 6.7, -4.0], "#ddcbc8"), b("low", [8.6, 3.55, 0.06], [-4.3, 1.78, 0.02], "#c5aaa4"), b("cornice", [8.9, 0.22, 0.4], [-4.3, 13.4, 0.1], WHITE), b("plinth", [8.7, 0.45, 0.1], [-4.3, 0.22, 0.04], "#998e8c"), b("dframe", [1.4, 3.0, 0.1], [-4.0, 1.7, 0.05], WHITE), b("door", [1.1, 2.75, 0.1], [-4.0, 1.6, 0.08], "#283e69")])
		windows(s, "pink-low", {"x": -1.6, "n": 1, "y": 1.0, "w": 1.05, "h": 1.95, "z": 0.05}); windows(s, "pink-low", {"x": -6.6, "n": 1, "y": 1.0, "w": 1.05, "h": 1.95, "z": 0.05})
		for i in 3: windows(s, "pink-tall", {"x": -6.6, "n": 3, "step": 2.6, "y": [3.8, 7.1, 10.4][i], "w": 1.1, "h": 2.3, "z": 0.02, "shut": "#f3ffff", "sw": 0.6}); if i < 2: balcony(s, "pink-balcony", -8.4, -0.15, [3.7, 7.0][i], 0.9, 0.02)
		s.sculpt("cream-house", [0, 0, 0.0], [b("wall", [9.0, 11.6, 8.0], [-13.2, 5.8, -4.0], "#d5dfde"), b("cornice", [9.3, 0.22, 0.4], [-13.2, 11.6, 0.1], WHITE), ridge("roof", 9.0, 11.7, 2.8, 8.0, -13.2, "#b26950")])
		for i in 3: windows(s, "cream-windows", {"x": -16.0, "n": 3, "step": 2.8, "y": [1.1, 4.7, 8.1][i], "w": 1.1, "h": 1.8, "shut": "#6d9e9d", "sw": 0.55})
		_pot(s, [-2.2, 0, 1.05], 0.68); _pot(s, [-5.6, 0, 1.0], 0.68))
	s.bench("bench", [-11.75, 0, 11.2], {"rot": 98, "width": 1.9, "wood": "#846d5e"})
	_tub(s, [-11.7, 0, 7.55])
static func _flowers(s, at: Array) -> void:
	var r: RandomNumberGenerator = s.dice("market"); var parts := [b("low", [2.3, 0.35, 0.5], [0, 0.18, 0.35], "#97775f"), b("high", [2.3, 0.75, 0.5], [0, 0.38, -0.15], "#836755")]
	for i in 8: var up := i % 2; var x := -0.95 + 0.27 * i; parts.append(p("tin%d" % i, "cylinder", [0.2, 0.26, 0.2], [x, [0.48, 0.88][up], [0.35, -0.15][up]], "#acc1d1", {"taper": -0.0})); parts.append(leafy("leaf%d" % i, [0.34, 0.28, 0.34], [x, [0.7, 1.1][up], [0.35, -0.15][up]], "#639b5d", i + 1)); for k in 2: parts.append(leafy("bloom%d%d" % [i, k], [0.26, 0.18, 0.26], [x + r.randf_range(-0.08, 0.08), [0.84, 1.24][up] + 0.06 * k, [0.35, -0.15][up] + r.randf_range(-0.1, 0.1)], ["#a55379", "#7663e1", "#d5dbff", "#bb69b3"][(i + k) % 4], i * 2 + k + 1))
	s.sculpt("flower-stand", at, parts)
static func _tub(s, at: Array) -> void:
	s.sculpt("tub", at, [p("tub", "lathe", [1.65, 0.46, 1.65], [0, 0.23, 0], "#b9bbc3", {"smooth": false, "profile": [[0.88, 0], [0.96, 0.7], [1, 0.72], [1, 1]]}), p("earth", "cylinder", [1.44, 0.03, 1.44], [0, 0.46, 0], "#4d494e")])
	_tree(s, "tree", [at[0], 0.3, at[2]], 5.6, 3.3, 3.0, Color("#739a52"), "oak")
## A tree whose crown is many lumps of leaves. h: its height, wide: the crown's, bare: where the crown begins.
static func _tree(s, name: String, at: Array, h: float, wide: float, bare: float, leaf: Color, seed_of: String, lumps := 11, big := 0.4) -> void:
	var r: RandomNumberGenerator = s.dice(seed_of); var bark := "#826e62"; var parts := [p("trunk", "loft", [0.62, bare + 0.5, 0.62], [0, bare / 2 + 0.25, 0], bark, {"sections": [{"y": 0, "w": 0.9, "d": 0.9, "roundness": 0.8}, {"y": 0.1, "w": 0.6, "d": 0.6, "roundness": 0.8}, {"y": 0.5, "w": 0.46, "d": 0.46, "x": 0.04, "roundness": 0.9}, {"y": 1, "w": 0.4, "d": 0.4, "roundness": 0.9}]})]
	for i in lumps:          # evenly over a flat ball, the lower half left thin
		var y := 1.0 - 1.5 * (i + 0.5) / lumps; var a := 2.39996 * i + r.randf_range(-0.2, 0.2); var out := sqrt(maxf(0.0, 1.0 - y * y)); var k := wide * r.randf_range(0.88, 1.12) * big; var at_y := (h + bare) / 2 + (h - bare) / 2 * y * 0.72; var c := Vector3(cos(a) * out * wide * 0.33, at_y, sin(a) * out * wide * 0.33)
		parts.append(p("lump%d" % i, "blob", [k, k * 0.86, k], [c.x, c.y, c.z], "#" + [leaf, leaf.lightened(0.05), leaf.darkened(0.06)][i % 3].to_html(false), {"material": "foliage", "roundness": 0.2, "detail": {"amount": 1.0, "scale": 7, "seed": r.randi_range(1, 9999)}}))
		if i % 4 == 1: var from := Vector3(0, bare, 0); var d := c - from; parts.append(p("branch%d" % i, "cylinder", [0.13, d.length(), 0.13], [c.x / 2, (from.y + c.y) / 2, c.z / 2], bark, {"taper": 0.4, "rotation": s._along(d)}))
	s.sculpt(name, at, parts)

# ------------------------------------------------------------------ the side street and the orange house
static func _orange(s) -> void:
	var blue := "#283d67"
	s.frame_in([12.5, 0, 0], -90, func() -> void:          # local x runs along the street (the world's z), local z looks at the bakery
		s.sculpt("orange-house", [0, 0, 0], [b("wall", [12.2, 14.4, 9.0], [-1.8, 7.2, -4.5], "#cc6449"), b("plinth", [12.25, 0.41, 0.1], [-1.8, 0.2, 0.02], "#878079"), b("belt", [12.3, 0.2, 0.14], [-1.8, 3.77, 0.02], WHITE), b("cornice", [12.9, 0.3, 0.5], [-1.95, 14.4, 0.1], WHITE), b("beltb", [0.14, 0.2, 9.0], [4.32, 3.75, -4.5], WHITE), b("pipe", [0.12, 14.0, 0.12], [4.2, 7.0, 0.05], "#46525e")])
		windows(s, "orange-one", {"x": -6.45, "n": 4, "step": 2.55, "y": 4.55, "w": 0.95, "h": 1.58, "shut": "#d9dccf", "sw": 0.5, "pane": blue, "box": "", "green": "#609b58"})
		windows(s, "orange-two", {"x": -6.45, "n": 4, "step": 2.55, "y": 7.25, "w": 1.0, "h": 2.5, "shut": "#d9dccf", "sw": 0.5, "pane": blue}); balcony(s, "orange-balcony", -7.75, 3.0, 7.18, 0.95)
		windows(s, "orange-three", {"x": -6.45, "n": 4, "step": 2.55, "y": 11.05, "w": 0.95, "h": 1.9, "shut": "#d9dccf", "sw": 0.5, "pane": blue, "box": "", "green": "#609b58"})
		s.sculpt("blue-awning", [0, 0, 0], [b("cloth", [12.6, 0.05, 1.98], [-1.79, 3.27, 0.93], "#5f7da8", {"rotation": [rad_to_deg(atan2(0.62, 1.86)), 0, 0]}), b("hem", [12.6, 0.3, 0.04], [-1.79, 2.84, 1.88], "#eae5dc")])
		s.words("blue-word", "PRIMEURS", [-1.72, 2.76, 1.91], 0.17, "#2c4a80", 0.01)
		s.sculpt("blue-pane", [0, 0, 0.03], [b("panel", [6.6, 2.6, 0.06], [-3.85, 2.0, 0.0], "#dbb872")], {"glow": {"color": "#e88a30", "intensity": 0.1, "halo": 0}})
		var frame := "#2f5a8c"; s.sculpt("blue-shop", [0, 0, 0.03], [b("post", [0.18, 2.8, 0.14], [-7.1, 2.03, 0.02], frame, {"repeat": {"count": 2, "step": [6.52, 0, 0]}}), b("head", [6.7, 0.2, 0.14], [-3.84, 3.32, 0.02], frame), b("sill", [6.7, 0.16, 0.14], [-3.84, 0.76, 0.02], frame)])
		_fruit(s, [-1.72, 0, 0.28]))
	s.frame_in([12.5, 0, 4.3], 0, func() -> void:
		windows(s, "south-low", {"x": 2.0, "n": 2, "step": 3.6, "y": 1.2, "w": 1.0, "h": 1.6, "shut": "#e7fdff", "sw": 0.5}); windows(s, "south-one", {"x": 2.0, "n": 2, "step": 3.6, "y": 4.75, "w": 1.0, "h": 1.42, "shut": "#e7fdff", "sw": 0.5}); windows(s, "south-two", {"x": 2.0, "n": 2, "step": 3.6, "y": 7.6, "w": 1.0, "h": 1.95, "shut": "#e7fdff", "sw": 0.5}); windows(s, "south-three", {"x": 2.0, "n": 2, "step": 3.6, "y": 11.05, "w": 1.0, "h": 1.7, "shut": "#e7fdff", "sw": 0.5}))
	s.sculpt("tan-house", [26.5, 0, 3.9], [b("wall", [9.6, 11.0, 9.0], [0, 5.5, -4.5], "#9eaaa3"), b("plinth", [9.7, 0.7, 0.1], [0, 0.35, 0.02], "#848889")]); s.frame_in([26.5, 0, 3.9], 0, func() -> void: for i in 3: windows(s, "tan-windows", {"x": -3.0, "n": 3, "step": 3.0, "y": [1.2, 4.7, 8.0][i], "w": 1.1, "h": 1.7, "shut": "#bad1d7", "sw": 0.5}))
	_car(s, "red-car", [15.95, 0, 8.55], 15, "#ba5d51"); _car(s, "blue-car", [17.6, 0, 14.4], 15, "#7bc0ff")
static func _fruit(s, at: Array) -> void:
	var parts := [b("stand", [1.8, 0.7, 0.57], [0, 0.35, 0], "#8a6a4a"), b("tray", [1.84, 0.17, 0.6], [0, 0.85, 0.02], "#a9996e", {"rotation": [-22, 0, 0]}), b("low", [1.3, 0.25, 0.44], [0.2, 0.13, 0.64], "#a9996e")]
	for i in 3: var c: String = ["#87a858", "#b9774a", "#87a858"][i]; parts.append(p("fruit%d" % i, "blob", [0.19, 0.1, 0.19], [-0.8, 0.87 + 0.075 * i, -0.16 + 0.18 * i], c, {"repeat": {"count": 9, "step": [0.2, 0, 0]}}))
	for i in 2: parts.append(p("green%d" % i, "blob", [0.2, 0.13, 0.2], [-0.32, 0.27, 0.54 + 0.2 * i], "#87a858", {"repeat": {"count": 6, "step": [0.21, 0, 0]}}))
	s.sculpt("fruit", at, parts)
static func _car(s, name: String, at: Array, yaw: float, colour: String) -> void:
	var parts := [p("body", "box", [1.75, 0.5, 4.3], [0, 0.55, 0], colour, {"roundness": 0.22}), p("cabin", "loft", [1.55, 0.62, 2.3], [0, 1.08, -0.2], "#2b3947", {"smooth": false, "sections": [{"y": 0, "w": 1, "d": 1, "roundness": 0.15}, {"y": 1, "w": 0.84, "d": 0.66, "roundness": 0.15}]}), b("roof", [1.34, 0.07, 1.55], [0, 1.41, -0.2], colour), b("bump", [1.78, 0.12, 0.12], [0, 0.4, 2.16], "#bbdaf4"), b("bump2", [1.78, 0.12, 0.12], [0, 0.4, -2.16], "#bbdaf4"), b("post", [0.07, 0.62, 0.09], [-0.71, 1.09, -0.15], colour, {"repeat": {"count": 2, "step": [1.42, 0, 0]}})]
	for i in 4: parts.append(p("tyre%d" % i, "cylinder", [0.62, 0.2, 0.62], [0.8 if i % 2 else -0.8, 0.31, 1.32 if i < 2 else -1.32], "#2c3a47", {"rotation": [0, 0, 90]})); parts.append(p("hub%d" % i, "cylinder", [0.3, 0.23, 0.3], [0.8 if i % 2 else -0.8, 0.31, 1.32 if i < 2 else -1.32], "#b4d1ea", {"rotation": [0, 0, 90]}))
	for x: float in [-0.6, 0.6]: parts.append(p("eye%d" % int(x > 0), "cylinder", [0.24, 0.06, 0.24], [x, 0.62, 2.14], "#ffffff", {"rotation": [90, 0, 0]}))
	s.sculpt(name, [at[0], -G + 0.04, at[2]], parts, {"rot": yaw})

# ------------------------------------------------------------------ roofs and walls behind the row, the end of the side street
static func _behind(s) -> void:
	# high up behind every camera: what throws the bars of shade on the open door
	s.sculpt("shade", [18.9, 7.4, 11.26], [b("bar0", [0.12, 2.9, 0.05], [0, 0.95, 0], IRON), b("bar1", [0.11, 2.9, 0.05], [0.16, 0.95, 0], IRON), b("band", [1.15, 0.3, 0.05], [-0.4, 0.35, 0], IRON)], {"rot": 45})
	s.sculpt("end-house", [0, 0, 0], [b("wall", [6.2, 11.0, 6.0], [12.9, 5.5, -23.0], "#dccda6"), b("sage", [1.6, 14.4, 6.0], [9.1, 7.2, -23.05], "#b4c8a8"), p("roof", "extrude", [7.0, 3.0, 6.8], [12.9, 12.5, -23.0], "#b26950", {"outline": [[-0.5, -0.5], [0.5, -0.5], [0, 0.5]], "rotation": [0, 90, 0], "roundness": 0})])
	s.frame_in([0, 0, -20], 0, func() -> void:
		for i in 3: windows(s, "end-windows", {"x": 10.61, "n": 3, "step": 1.9, "y": [0.94, 4.28, 7.37][i], "w": 0.88, "h": [1.98, 1.44, 1.4][i], "pane": "#373f4a"}); windows(s, "end-windows", {"x": 9.37, "n": 1, "y": [1.09, 3.66, 6.04][i], "w": 0.68, "h": [1.49, 1.12, 1.14][i], "pane": "#2b3c52"})
		s.box("end-eave", [12.9, 10.97, 0.1], [6.6, 0.28, 0.3], WHITE))
	s.sculpt("backs", [0, 0, 0], [b("sage", [6.4, 16.6, 6.0], [5.4, 8.3, -19.0], "#9fc1bb"), b("sager", [6.8, 0.3, 6.4], [5.4, 16.6, -19.0], WHITE), b("ora", [4.6, 12.6, 5.0], [-0.6, 6.3, -17.0], "#d3a77e"), b("chim1", [0.8, 3.0, 0.8], [0.6, 11.6, -14.2], "#c3866f"), b("orb", [4.0, 16.5, 4.0], [15.2, 8.25, -28.6], "#d3a07a"), b("tower", [3.0, 19.0, 3.0], [11.2, 9.5, -27.0], "#6b7ba9"), b("far", [60, 9.0, 4.0], [-6.0, 4.5, -30.0], "#b8a68e")])
	s.frame_in([0, 0, -16], 0, func() -> void: for i in 2: windows(s, "back-windows", {"x": 3.2, "n": 3, "step": 2.2, "y": [9.4, 12.9][i], "w": 1.0, "h": 1.6}))
	s.frame_in([0, 0, -26.6], 0, func() -> void: windows(s, "back-windows", {"x": 14.4, "n": 1, "y": 14.0, "w": 0.9, "h": 1.2})); s.frame_in([0, 0, -14.5], 0, func() -> void: windows(s, "back-windows", {"x": -0.4, "n": 1, "y": 10.4, "w": 0.9, "h": 1.2}))

# ------------------------------------------------------------------ what stands on the square
static func _fountain(s) -> void:
	var c := "#d1c9bd"; var at := [-3.71, 0.02, 10.35]
	s.sculpt("fountain", at, [p("foot", "cylinder", [5.5, 0.1, 5.5], [0, 0.05, 0], "#c4b19a"), p("wall", "cylinder", [4.6, 0.8, 4.6], [0, 0.46, 0], c), p("hollow", "cylinder", [4.26, 1.2, 4.26], [0, 0.59, 0], c, {"op": "subtract", "parent": "wall"}), p("rim", "cylinder", [4.82, 0.16, 4.82], [0, 0.8, 0], c), p("open", "cylinder", [4.26, 1.2, 4.26], [0, 0.25, 0], c, {"op": "subtract", "parent": "rim"}), p("water", "cylinder", [4.28, 0.04, 4.28], [0, 0.62, 0], "#66706a"), p("ripple", "torus", [2.3, 2.3, 0.012], [0, 0.64, 0], "#77827b", {"rotation": [90, 0, 0]}), p("ripple2", "torus", [3.3, 3.3, 0.012], [0, 0.64, 0], "#707b74", {"rotation": [90, 0, 0]}),
		p("stem", "lathe", [0.86, 1.3, 0.86], [0, 1.25, 0], c, {"profile": [[1, 0], [1, 0.1], [0.66, 0.14], [0.55, 0.5], [0.42, 0.86], [0.7, 1]]}), p("bowl", "lathe", [1.8, 0.46, 1.8], [0, 2.05, 0], c, {"profile": [[0.3, 0], [0.62, 0.28], [0.92, 0.72], [1, 0.9], [1, 1], [0.9, 1]]}), p("full", "cylinder", [1.64, 0.02, 1.64], [0, 2.285, 0], "#aca692"), p("neck", "lathe", [0.36, 0.76, 0.36], [0, 2.63, 0], c, {"profile": [[1, 0], [0.55, 0.3], [0.5, 0.8], [0.8, 1]]}), p("cup", "lathe", [0.72, 0.18, 0.72], [0, 3.06, 0], c, {"profile": [[0.3, 0], [0.8, 0.5], [1, 0.9], [0.9, 1]]}), p("tip", "lathe", [0.3, 0.36, 0.3], [0, 3.3, 0], c, {"profile": [[0.5, 0], [0.8, 0.3], [0.9, 0.55], [0.4, 0.9], [0, 1]]})])
	for i in 24: s.stick("drop", [at[0], 2.0, at[2]], [at[0], 2.34, at[2]], 0.022, "#e5ffff", {"opacity": 0.75})
static func _square(s) -> void:
	_scooter(s, [2.42, 0, 9.62], 122.0)
	# the crowns of two trees at the edge of the square, near the high camera
	_tree(s, "near-tree", [1.95, 0, 18.1], 5.5, 3.7, 3.0, Color("#7ea858"), "elm", 7, 0.54); _tree(s, "near-tree", [-12.1, 0, 14.3], 5.0, 3.3, 2.9, Color("#6f9a50"), "ash", 7, 0.54)
static func _scooter(s, at: Array, yaw: float) -> void:
	var t := "#2d978f"
	var parts := [p("body", "box", [0.5, 0.56, 0.96], [0, 0.56, -0.44], t, {"roundness": 0.3}), b("board", [0.42, 0.08, 0.6], [0, 0.29, 0.2], t), p("shield", "box", [0.54, 0.88, 0.11], [0, 0.74, 0.46], t, {"roundness": 0.3, "rotation": [-13, 0, 0]}), p("neck", "box", [0.16, 1.1, 0.13], [0, 0.85, 0.59], t, {"roundness": 0.2, "rotation": [-12, 0, 0]}), p("head", "box", [0.3, 0.16, 0.32], [0, 1.395, 0.56], t, {"roundness": 0.4}), p("lamp", "cylinder", [0.14, 0.04, 0.14], [0, 1.395, 0.72], "#f9ffff", {"rotation": [90, 0, 0]}),
		p("bar", "cylinder", [0.06, 0.62, 0.06], [0, 1.395, 0.57], "#31404e", {"rotation": [0, 0, 90]}), p("stalk", "cylinder", [0.02, 0.24, 0.02], [-0.29, 1.57, 0.55], "#3a4652", {"repeat": {"count": 2, "step": [0.58, 0, 0]}}), p("mirror", "cylinder", [0.1, 0.03, 0.09], [-0.29, 1.69, 0.55], "#3a4652", {"rotation": [90, 0, 0], "repeat": {"count": 2, "step": [0.58, 0, 0]}}), p("fender", "box", [0.24, 0.24, 0.48], [0, 0.42, 0.65], t, {"roundness": 0.5}), p("seat", "box", [0.38, 0.13, 0.78], [0, 0.91, -0.39], "#493b40", {"roundness": 0.5}), b("rack", [0.3, 0.04, 0.4], [0, 0.98, -0.78], "#3d5060"),
		b("box", [0.56, 0.5, 0.52], [0, 1.25, -0.76], "#f0fafb"), b("lid", [0.6, 0.07, 0.56], [0, 1.53, -0.76], "#2c8b89"), p("stand", "cylinder", [0.03, 0.3, 0.03], [-0.16, 0.15, -0.31], "#31404e", {"rotation": [0, 0, -14]}), p("tail", "box", [0.16, 0.08, 0.05], [0, 0.72, -0.93], "#a2474e", {"roundness": 0.3})]
	for z: float in [-0.65, 0.65]: var i := int(z > 0); parts.append(p("tyre%d" % i, "cylinder", [0.4, 0.13, 0.4], [0, 0.2, z], "#2c3a47", {"rotation": [0, 0, 90]})); parts.append(p("rim%d" % i, "cylinder", [0.21, 0.15, 0.21], [0, 0.2, z], "#c8def0", {"rotation": [0, 0, 90]}))
	s.sculpt("scooter", at, parts, {"rot": yaw})

# ------------------------------------------------------------------ lamps and strings of bulbs
const LAMPS := {"d": [8.64, 3.4], "c": [-0.46, 5.95], "b": [-7.95, 6.0], "a": [-12.76, 1.97], "e": [1.5, 19.6]}
static func _lamps(s) -> void:
	for k: String in LAMPS:
		var x: float = LAMPS[k][0]; var z: float = LAMPS[k][1]; var turn := 38.0 if k == "d" else 3.0
		s.sculpt("lamp-" + k, [x, 0, z], [p("foot", "lathe", [0.44, 0.66, 0.44], [0, 0.33, 0], IRON, {"smooth": false, "profile": [[1, 0], [1, 0.06], [0.84, 0.1], [0.5, 0.92], [0.6, 1]]}), p("post", "cylinder", [0.14, 3.2, 0.14], [0, 2.15, 0], IRON, {"taper": 0.06}), p("ring", "lathe", [0.21, 0.2, 0.21], [0, 3.22, 0], IRON, {"profile": [[0.5, 0], [0.9, 0.25], [1, 0.5], [0.9, 0.75], [0.5, 1]]}), b("low", [0.46, 0.06, 0.46], [0, 3.8, 0], IRON), b("bar", [0.04, 0.58, 0.04], [0.165, 4.11, 0.165], IRON, {"repeat": {"count": 4, "turn": [0, 90, 0], "pivot": [0, 4, 0]}}), b("cap", [0.5, 0.05, 0.5], [0, 4.42, 0], IRON), p("hat", "convex", [0.46, 0.32, 0.46], [0, 4.6, 0], IRON, {"points": [[-0.5, -0.5, -0.5], [0.5, -0.5, -0.5], [0.5, -0.5, 0.5], [-0.5, -0.5, 0.5], [-0.14, 0.5, 0.14], [0.14, 0.5, -0.14]]}), p("knob", "blob", [0.1, 0.18, 0.1], [0, 4.8, 0], IRON)], {"rot": turn})
		s.sculpt("glass-" + k, [x, 0, z], [b("glass", [0.31, 0.57, 0.31], [0, 4.11, 0], "#ffffff")], {"rot": turn, "glow": {"color": "#ffdcb0", "intensity": 0.55, "halo": 0}})
		if k == "e": continue
		s.rod("shine-" + k, [x, 1.8, z], [0.05, 0.9, 0.05], "#ffe070", {"opacity": 0.02, "glow": {"color": "#ffb648", "intensity": 1.4, "halo": 3}})
	s.rod("shine-cafe", [-5.2, 1.6, 0.24], [0.004, 1.5, 0.004], "#ffe070", {"opacity": 0.02, "glow": {"color": "#ffb648", "intensity": 2.6, "halo": 4}})
	s.rod("shine-end", [10.7, 3.35, -3.0], [0.004, 0.9, 0.004], "#ffe88a", {"opacity": 0.02, "glow": {"color": "#ffb648", "intensity": 4.0, "halo": 4}})
## Cables with a white bulb every so often.
static func _lines(s) -> void:
	var runs := [[[-7.95, 4.4, 6.0], [-4.2, 4.55, 0.3], 0.7], [[-7.95, 4.4, 6.0], [-6.4, 4.55, 0.3], 0.6], [[-0.46, 4.4, 5.95], [-4.2, 4.55, 0.3], 0.7], [[-0.46, 4.4, 5.95], [-2.0, 4.55, 0.3], 0.6], [[-7.95, 3.9, 6.0], [-0.46, 3.9, 5.95], 0.9], [[-12.76, 4.3, 1.97], [-7.95, 4.3, 6.0], 0.7]]
	for q: Array in [[0.33, 6.96, -1.51, 0.3, 0.35], [-1.51, 6.72, -1.51, 0.27, 0.33], [0.4, 6.18, -4.11, 0.2, 0.45], [-2.38, 6.35, -4.11, 0.22, 0.37], [-2.61, 6.32, -7.0, 0.17, 0.5]]: runs.append([[8.8, q[1], q[0]], [12.42, 6.68, q[2]], q[3], q[4]])
	for i in runs.size():
		var a: Vector3 = s.v3(runs[i][0]); var z: Vector3 = s.v3(runs[i][1]); var sag: float = runs[i][2]; s.cables("line%d" % i, [runs[i][0], runs[i][1]], {"sag": sag, "thick": 0.013, "color": "#2a1c14"}); var n := int(a.distance_to(z) / (runs[i][3] if runs[i].size() > 3 else 0.42)); var bulbs := []
		for k in range(1, n): var t := float(k) / n; var c := a.lerp(z, t) - Vector3(0, 4.0 * sag * t * (1 - t) + 0.06, 0); bulbs.append(p("bulb%d" % k, "blob", [0.075, 0.085, 0.075], [c.x, c.y, c.z], "#ffffff", {"roundness": 0}))
		s.sculpt("bulbs%d" % i, [0, 0, 0], bulbs, {"glow": {"color": "#ffe8c0", "intensity": 0.6, "halo": 0}})
## Drops that fall out of the upper bowl into the basin, over and over: words for film.move.
static func falling() -> Dictionary:
	var out := {}
	for i in 24:
		var a := TAU * (i % 8) / 8.0 + 0.2; var late := (i / 8) / 3.0 + 0.11 * (i % 5); var name := "drop" if i == 0 else "drop-%d" % (i + 1)
		out[name] = {"fn": func(f: int) -> Transform3D: var t := fposmod(f / 13.0 + late, 1.0); var out_by := 0.88 + 0.34 * t; return Transform3D(Basis(), Vector3(-3.71 + cos(a) * out_by, G + 2.24 - 1.56 * t * (0.35 + 0.65 * t) - 0.17, 10.35 + sin(a) * out_by))}
	return out
