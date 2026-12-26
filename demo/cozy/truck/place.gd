extends RefCounted
## The street at night, the truck with its cab, the disc in the sky.   License: AGPL-3.0-or-later (godot_clay).
## The road runs along Z. The stop line is near z 0, the crossing at 15.7. The truck drives to +Z in the lane at +X; its own numbers count from the middle of its front, on the ground.
const Town := preload("res://demo/cozy/kit/town.gd")
const START := Vector3(0.858, 0, -0.959)          # where the truck waits
const CROSS := 15.67
const DISC := Vector3(2.0, 7.78, 25.1)          # the middle of its mouth
const WHEEL := [Vector3(-0.476, 1.26, -0.584), 0.183]          # the steering wheel: middle, radius
const UP := Vector3(0, 0.87, 0.494)          # which way is up on it
const SEAT := Vector3(-0.46, 0.922, -1.006)          # the middle of the seat's top
const WHITE := "#e0dbd2"
const LAMP := "#ffddb4"
static func b(id: String, size: Array, at: Array, color: Variant, more := {}) -> Dictionary: return Town._b(id, size, at, color, more)
## A box from corner to corner.
static func bb(id: String, a: Array, c: Array, color: Variant) -> Dictionary: return b(id, [c[0] - a[0], c[1] - a[1], c[2] - a[2]], [(a[0] + c[0]) / 2.0, (a[1] + c[1]) / 2.0, (a[2] + c[2]) / 2.0], color)

static func street(s) -> void:
	s.box("ground", [0, 0, 20], [80, 0.02, 150], "#a09f9b"); s.box("road", [0.03, 0.017, 20], [5.25, 0.004, 150], "#4a4a49")
	var line := "#eae6dd"; var parts := []
	for x: float in [-3.77, 3.81]: parts.append(b("edge%d" % int(x > 0), [0.09, 0.008, 150], [x, 0.024, 0], line))
	for r: Array in [[-9, 12], [4, 7]]: parts.append(b("dash%d" % r[1], [0.1, 0.008, 2.65], [-0.84, 0.028, -21.311 + r[0] * 5.353], "#dcc046", {"repeat": {"count": r[1], "step": [0, 0, 5.353]}}))
	parts.append(b("zebra", [0.41, 0.008, 2.635], [-3.512, 0.032, CROSS - 20], line, {"repeat": {"count": 10, "step": [0.791, 0, 0]}})); parts.append(b("stop", [4.66, 0.008, 0.326], [1.48, 0.032, -20.46], line)); s.sculpt("marks", [0, 0, 20], parts)
	# dark houses: [side, from z, to z, height]
	for h: Array in [[-1, -7.8, 7.0, 6.2], [-1, 11.36, 22, 8], [-1, 28, 33.5, 10], [-1, 39.9, 50, 9], [1, 6.2, 17.2, 9], [1, 22.6, 33.2, 8.3], [1, 40, 60, 9], [1, -30, 1.5, 7], [-1, 58, 80, 9]]:
		s.box("house", [h[0] * 11.0, 0.02, (h[1] + h[2]) / 2.0], [6, h[3], h[2] - h[1]], "#2a2a2b" if h[0] < 0 and h[1] == 11.36 else "#46433e")
	s.box("house-late", [-7.99, 0.02, 16.68], [0.01, 8, 10.64], "#4b4a49")          # a lighter front for the shot with the disc
	s.sculpt("ribs", [-7.98, 0, 0], [b("rib", [0.06, 6.2, 0.2], [0, 3.1, -7.6], "#393631", {"repeat": {"count": 24, "step": [0, 0, 0.62]}})])
	for l: Array in [[-4.645, -5.0], [-4.645, 11.38], [-4.645, 27.34], [5.0, 5.22], [4.9, 29.6]]: _lamp(s, l[0], l[1])
	for i in 3: s.lamp("street-%d" % i, "point", [0, 4.6, 0], {"color": LAMP if i < 2 else "#f8f1e8", "intensity": 22, "range": 40, "shadow": false})          # three that shine are enough: they stand where a shot needs them (film.gd)
	# the first lights hang on an arm over the lane, the second stand by the crossing
	s.stick("post", [4.632, 0.02, -0.13], [4.632, 5.2, -0.13], 0.11, "#a8a49c"); s.stick("post", [5.055, 0.02, 2.377], [5.055, 7, 2.377], 0.14, "#325890")
	s.box("arm", [3.38, 3.99, -0.06], [2.52, 0.1, 0.1], "#8d8a80"); s.sculpt("signal", [2.11, 3.694, -0.037], [b("box", [1.02, 0.342, 0.27], [0, 0.171, 0], "#5a5449"), b("side", [0.004, 0.33, 0.262], [0.511, 0.171, 0], "#ffe8b0"), b("under", [1.0, 0.004, 0.26], [0, -0.001, 0], "#7d7a72")])
	for l: Array in [["green", 2.444, "#141414", "#00e4f4"], ["amber", 2.1, "#5a5449", ""], ["red", 1.759, "#5a5449", "#ff432d"]]: s.ball("signal-" + l[0], [l[1], 3.87, -0.172], [0.178, 0.178, 0.05], l[2], {"mid": true, "glow": {"color": l[3], "intensity": 1.15, "halo": 0.0}} if l[3] != "" else {"mid": true})
	s.lamp("glow-red", "point", [1.759, 3.87, -0.6], {"color": "#ff1400", "intensity": 2.9, "range": 6}); s.lamp("glow-green", "point", [2.444, 3.87, -0.6], {"color": "#48ff90", "intensity": 2.8, "range": 6})
	s.stick("post", [4.45, 0.02, 14.36], [4.45, 1.8, 14.36], 0.075, "#16171a"); s.box("signal-far", [4.45, 1.75, 14.36], [0.3, 0.78, 0.24], "#141518"); s.ball("signal-far-red", [4.45, 2.32, 14.23], [0.14, 0.14, 0.04], "#6a120c", {"mid": true, "glow": {"color": "#ff2a1a", "intensity": 0.7, "halo": 0.0}})
static func _lamp(s, x: float, z: float) -> void:
	var k := -signf(x); s.sculpt("lamp", [x, 0, z], [Town._p("pole", "cylinder", [0.1, 4.74, 0.1], [0, 2.37, 0], "#5d564a", {"taper": 0.3}), b("arm", [1.05, 0.04, 0.04], [k * 0.52, 4.73, 0], "#5d564a"), Town._p("cap", "cylinder", [0.15, 0.05, 0.15], [k * 1.11, 4.78, 0], "#1a1a1a")])
	s.box("bulb", [x + k * 1.11, 4.67, z], [0.38, 0.06, 0.18], "#fff6e0", {"glow": {"color": "#fff4dc", "intensity": 2.4, "halo": 1.15}})

static func truck(s) -> void:
	s.group("truck", START); s.group("hull", START + Vector3(0, 0.4, -2.1), {"parent": "truck"}); s.frame(START.x, START.z)
	for z: float in [-0.83, -4.05]: for x: float in [-0.79, 0.79]: s.wheel("tyre", [x, 0.35, z], {"r": 0.35, "wide": 0.23, "tyre": "#121214", "rim": "#1b1b1e", "parent": "truck"})
	s.under = "hull"
	s.sculpt("box", [0, 0, 0], [bb("body", [-0.92, 0.671, -5.142], [0.92, 2.586, -1.596], WHITE), bb("top", [-0.92, 2.586, -5.142], [0.92, 2.59, -1.596], "#ffffff"), b("rail", [1.3, 0.2, 4.6], [0, 0.57, -2.7], "#17171a"), bb("tail", [-0.9, 0.43, -5.2], [0.9, 0.65, -4.5], "#17171a")])
	# the cab, one for inside and outside: walls of two skins, windows open
	var dark := "#1b1e20"; var side := func(k: float) -> Array:
		var out := []; var w := func(id: String, y0: float, y1: float, z0: float, z1: float) -> void:
			for skin: Array in [["o", 0.873, 0.89, WHITE], ["i", 0.856, 0.873, dark]]: out.append(bb(id + skin[0], [minf(skin[1] * k, skin[2] * k), y0, z0], [maxf(skin[1] * k, skin[2] * k), y1, z1], skin[3]))
		w.call("low", 0.665, 1.334, -1.5, 0.0); w.call("top", 1.926, 2.165, -1.5, 0.0); w.call("fore", 1.334, 1.926, -0.243, 0.0); w.call("back", 1.334, 1.926, -1.5, -1.269); return out
	s.group("cab", [0, 0, 0]); s.sculpt("door-l", [0, 0, 0], side.call(1.0), {"parent": "cab"}); s.sculpt("door-r", [0, 0, 0], side.call(-1.0), {"parent": "cab"})
	s.sculpt("shell", [0, 0, 0], [bb("roof", [-0.89, 2.115, -1.5], [0.89, 2.169, 0.0], WHITE), bb("rear", [-0.88, 0.67, -1.5], [0.88, 2.16, -1.48], WHITE), bb("band", [-0.88, 1.04, -0.03], [0.88, 1.3, 0.0], WHITE), bb("head", [-0.88, 2.055, -0.03], [0.88, 2.165, 0.0], WHITE), bb("chin", [-0.88, 0.665, -0.03], [0.88, 0.754, 0.0], WHITE), bb("grille", [-0.86, 0.75, -0.03], [0.86, 1.045, -0.008], "#060607"), b("pillar", [0.16, 0.76, 0.02], [-0.807, 1.7, -0.01], WHITE, {"repeat": {"count": 2, "step": [1.614, 0, 0]}}), b("post-in", [0.076, 0.8, 0.02], [-0.821, 1.7, -0.031], dark, {"repeat": {"count": 2, "step": [1.642, 0, 0]}}),
		bb("bumper", [-0.95, 0.34, -0.08], [0.95, 0.56, 0.12], "#1e1e21"), b("mirror", [0.05, 0.2, 0.12], [-0.93, 1.62, -0.05], "#121214", {"repeat": {"count": 2, "step": [1.86, 0, 0]}})], {"parent": "cab"})
	s.sculpt("markers", [0, 0, 0], [b("marker", [0.12, 0.035, 0.06], [-0.62, 2.185, -0.07], "#ffd040", {"repeat": {"count": 5, "step": [0.31, 0, 0]}})], {"parent": "cab", "glow": {"color": "#ffc020", "intensity": 1.2, "halo": 0.0}})
	for x: float in [-0.64, 0.64]: s.box("headlamp", [x, 0.79, 0.0], [0.3, 0.18, 0.03], "#fffbe8", {"parent": "cab", "glow": {"color": "#fff8e0", "intensity": 3.0, "halo": 1.5}}); s.lamp("beam", "point", [x * 0.89, 0.4, 2.87], {"color": "#fff4cc", "intensity": 28, "range": 8})
	s.lamp("front-light", "point", [0, 1.0, 0.6], {"color": "#fff4d0", "intensity": 36, "range": 5})
	_inside(s, dark); s.under = ""; s.frame()

static func _inside(s, dark: String) -> void:
	var pale := "#b0aba0"; var x := -0.853
	s.sculpt("lining", [0, 0, 0], [bb("floor", [-0.86, 0.535, -1.48], [0.86, 0.56, 0.0], "#1c1814"), bb("rear", [-0.86, 0.56, -1.48], [0.86, 2.1, -1.464], "#462830"), bb("strip", [-0.86, 2.006, -1.465], [0.86, 2.102, -1.44], "#977324"), bb("sky", [-0.86, 2.101, -1.48], [0.86, 2.116, -0.03], "#2a2d28"), bb("front", [-0.86, 0.56, -0.045], [0.86, 1.3, -0.031], dark),
		bb("sill", [x - 0.02, 1.32, -1.285], [x + 0.01, 1.335, -0.05], pale), bb("lintel", [x - 0.02, 1.926, -1.285], [x + 0.008, 1.935, -0.235], pale), bb("jamb", [x - 0.02, 1.33, -0.243], [x + 0.006, 1.93, -0.236], pale), bb("jamb2", [x - 0.02, 1.33, -1.285], [x + 0.008, 1.93, -1.274], pale),
		bb("edge", [x, 2.093, -1.44], [x + 0.004, 2.098, -0.04], pale), bb("edge2", [x, 1.936, -0.22], [x + 0.004, 1.94, -0.04], pale), bb("edge3", [x, 1.936, -1.44], [x + 0.004, 1.94, -1.29], pale), bb("pull", [x, 1.178, -0.71], [x + 0.03, 1.277, -0.682], "#8a7560"), bb("rest", [x, 1.117, -0.547], [x + 0.03, 1.15, -0.448], "#8a7560")], {"parent": "cab"})
	s.box("seat", [SEAT.x, SEAT.y - 0.28, SEAT.z - 0.02], [0.44, 0.28, 0.46], "#23201e"); s.box("seat-back", [-0.463, 0.62, -1.316], [0.4, 0.985, 0.088], "#3d3b34")
	s.sculpt("shelf", [0, 0, 0], [bb("case", [-0.62, 1.635, -1.374], [-0.351, 1.828, -1.277], "#3d342d"), bb("lid", [-0.64, 1.828, -1.38], [-0.325, 1.843, -1.255], "#cfc4ae"), bb("side", [-0.343, 1.61, -1.38], [-0.327, 1.828, -1.3], "#cfc4ae"), bb("foot", [-0.64, 1.61, -1.38], [-0.327, 1.627, -1.3], "#cfc4ae")])
	var c: Vector3 = WHEEL[0]; var r: float = WHEEL[1]; var axis := Vector3(0, -0.494, 0.87)
	s.sculpt("steering", c, [Town._p("ring", "torus", [r * 2 + 0.036, r * 2 + 0.036, 0.036], [0, 0, 0], "#0e0e10"), b("spoke", [r * 1.9, 0.028, 0.012], [0, 0, 0.004], "#0e0e10"), Town._p("hub", "cylinder", [0.08, 0.04, 0.08], [0, 0, 0.008], "#0e0e10", {"rotation": [90, 0, 0]})], {"rot": [29.6, 0, 0], "mid": true})
	s.stick("column", c + axis * 0.01, c + axis * 0.62, 0.066, "#0c0d10")
	for g: Array in [["grip-l", 42.0], ["grip-r", 145.0], ["grip-low", 25.0]]: var a: float = deg_to_rad(g[1]); var at := c + Vector3.RIGHT * cos(a) * r + UP * sin(a) * r; var t := (UP * cos(a) - Vector3.RIGHT * sin(a)) * (0.03 if cos(a) > 0 else -0.03); s.stick(g[0], at - t, at + t, 0.02, "#0e0e10")
	s.box("dash", [0, 0.86, -0.15], [1.7, 0.34, 0.21], "#1d1814"); s.rod("cup", [-0.56, 1.2, -0.17], [0.105, 0.028, 0.105], "#56544d")
	s.box("screen", [-0.43, 1.215, -0.1], [0.16, 0.115, 0.014], "#9affe8", {"rot": [-10, 0, 0], "glow": {"color": "#7fffe0", "intensity": 1.4, "halo": 0.0}})
	s.box("screen-2", [-0.637, 1.318, -0.1], [0.085, 0.08, 0.012], "#3a0c10"); s.box("screen-2-face", [-0.637, 1.318, -0.107], [0.075, 0.062, 0.004], "#9affe8", {"glow": {"color": "#a0ffe8", "intensity": 1.2, "halo": 0.0}})
	s.box("post-late", [-0.821, 1.3, -0.045], [0.076, 0.8, 0.004], "#647c87", {"glow": {"color": "#e8fff4", "intensity": 0.02, "halo": 0.0}}); s.box("fore-late", [-0.853, 1.3, -0.14], [0.003, 0.8, 0.19], "#647c87", {"glow": {"color": "#e8fff4", "intensity": 0.02, "halo": 0.0}})
	s.box("dome-glass", [-0.01, 2.085, -0.97], [0.07, 0.03, 0.16], "#fff6e6", {"glow": {"color": "#fff0dc", "intensity": 1.5, "halo": 0.0}})
	# the cool light of the last shot is painted: other panels stand before the walls
	s.box("late-rear", [0, 0.56, -1.457], [1.7, 1.53, 0.006], "#535158"); s.box("late-door", [-0.846, 0.6, -0.75], [0.004, 1.5, 1.4], "#506978"); s.box("late-low", [-0.843, 0.6, -0.97], [0.004, 0.92, 0.72], "#6b7c8f"); s.box("late-side", [-0.26, 0.62, -1.316], [0.004, 0.985, 0.088], "#506978"); s.box("late-blue", [-0.377, 1.64, -1.272], [0.05, 0.186, 0.004], "#3c4f5c"); s.box("late-seat", [-0.463, 0.62, -1.268], [0.4, 0.985, 0.004], "#5a5b5e"); s.box("late-case", [-0.485, 1.64, -1.273], [0.266, 0.186, 0.004], "#5a5b5e"); s.box("late-jamb", [-0.838, 1.15, -1.193], [0.014, 0.79, 0.04], "#e6e4dc", {"glow": {"color": "#ffffee", "intensity": 0.22, "halo": 0.0}})
	# seen in the last shot
	s.sculpt("tree", [-0.085, 1.636, -0.12], [Town._p("fir", "extrude", [0.066, 0.15, 0.008], [0, 0.075, 0], "#2b9055", {"outline": [[-0.5, -0.5], [0.5, -0.5], [0, 0.5]], "roundness": 0.02})], {"rot": 33}); s.box("pennant", [-0.01, 1.687, -0.12], [0.041, 0.075, 0.006], "#a0303f", {"rot": 33})
	s.lamp("dash-light", "point", [-0.56, 0.98, -0.42], {"color": "#ffae65", "intensity": 8.0, "range": 1.8})
	s.lamp("dome", "point", [0.0, 2.0, -0.95], {"color": "#ffe8cc", "intensity": 1.05, "range": 4.0})
	s.lamp("window-light", "point", [-0.05, 1.0, -0.35], {"color": "#8fb4ff", "intensity": 1.0, "range": 1.8})
	s.lamp("cab-red", "point", [-0.68, 1.0, -0.32], {"color": "#ff3a20", "intensity": 2.0, "range": 2.0})

static func disc(s) -> void:
	s.group("disc", DISC); s.frame(DISC.x, DISC.z, 0, DISC.y)
	s.sculpt("saucer", [0, 0, 0], [Town._p("bowl", "lathe", [5.5, 0.3, 5.5], [0, 0.15, 0], "#b2a0a8", {"profile": [[0, 0], [0.5, 0.15], [0.95, 0.85], [1, 1], [0, 1]]}), Town._p("rim", "lathe", [5.9, 0.6, 5.9], [0, 0.62, 0], "#6f8a7c", {"profile": [[0, 0], [0.9, 0.0], [1, 0.15], [0.92, 0.35], [0.4, 0.85], [0, 1]]})], {"parent": "disc", "glow": {"color": "#a0ffb0", "intensity": 0.03, "halo": 0.0}})
	s.rod("mouth-haze", [0, -1.3, 0], [0.0005, 2.6, 0.0005], "#0a120c", {"opacity": 0.01, "glow": {"color": "#e4ffea", "intensity": 4.5, "halo": 0.72}})
	for i in 8: var a := TAU * (i + 0.5) / 8.0; s.ball("rim-lamp", [cos(a) * 2.97, 0.2, sin(a) * 2.97], 0.17, "#fff0d0", {"parent": "disc", "glow": {"color": "#ff80f0" if i % 2 else "#ffd850", "intensity": 1.0, "halo": 0.0}})
	s.frame(); s.sculpt("cone", [DISC.x, 0.03, DISC.z], [Town._p("ray", "cylinder", [2.64, 7.6, 2.64], [0, 3.8, 0], "#c8e8cc", {"taper": 0.91})], {"opacity": 0.26, "glow": {"color": "#d0ffd8", "intensity": 0.6, "halo": 0.0}})
	s.rod("foot-haze", [0, 0, 0], [0.0005, 1.0, 0.0005], "#0a120c", {"opacity": 0.01, "glow": {"color": "#a0ffb0", "intensity": 3.0, "halo": 3.4}})
	s.rod("haze", [DISC.x, 0.4, DISC.z], [0.0005, 6.8, 0.0005], "#0a120c", {"opacity": 0.01, "glow": {"color": "#93ff96", "intensity": 1.5, "halo": 2.7}})
	s.rod("pool", [DISC.x, 0.03, DISC.z], [2.3, 0.01, 2.3], "#eafff0", {"glow": {"color": "#c0ffcc", "intensity": 12.0, "halo": 0.0}})
	s.lamp("disc-light", "point", DISC - Vector3(0, 0.5, 0), {"color": "#80ff9c", "intensity": 110, "range": 40, "shadow": true})
