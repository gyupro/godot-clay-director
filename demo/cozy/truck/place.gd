extends RefCounted
## The street at night, the truck with its cab, the disc in the sky.   License: AGPL-3.0-or-later (godot_clay).
## The road runs along Z. The stop line is z 0, the crossing z 24. The truck drives to +Z in the lane at +X; its own numbers count from the middle of its front, on the ground.
const Town := preload("res://demo/cozy/kit/town.gd")
const START := Vector3(1.11, 0, -1.28)          # where the truck waits
const CROSS := 23.9
const DISC := Vector3(2.73, 9.75, 34.78)
const WHEEL := [Vector3(0.4, 1.5, -0.68), 0.21]          # the steering wheel: middle, radius
const UP := Vector3(0, 0.866, 0.5)          # which way is up on it
const WHITE := "#cfcac2"
const LAMP := "#ffe9c4"
static func b(id: String, size: Array, at: Array, color: Variant, more := {}) -> Dictionary: return Town._b(id, size, at, color, more)

static func street(s) -> void:
	s.box("ground", [0, 0, 20], [90, 0.02, 190], "#6b6258")
	s.box("road", [0, 0.02, 20], [7.24, 0.012, 190], "#26262a")
	var line := "#d8d4cc"; var parts := []
	for x: float in [-5.09, 5.09]: parts.append(b("edge%d" % int(x > 0), [0.12, 0.01, 190], [x, 0.03, 0], line))
	parts.append(b("dash", [0.13, 0.012, 3.4], [-0.55, 0.036, -62.15], "#d8a020", {"repeat": {"count": 20, "step": [0, 0, 6.9]}}))
	parts.append(b("zebra", [0.56, 0.012, 3.44], [-4.58, 0.036, 3.9], line, {"repeat": {"count": 10, "step": [1.018, 0, 0]}})); parts.append(b("stop", [5.1, 0.012, 0.34], [2.55, 0.036, -20], line)); s.sculpt("marks", [0, 0, 20], parts)
	# dark houses: [side, from z, to z, front x, height]
	for h: Array in [[-1, -40, 6.5, 9.2, 13], [-1, 18.4, 32.2, 10.5, 15], [-1, 38.2, 46, 12, 17], [-1, 47, 66, 11, 12], [1, -40, -12, 10.5, 12], [1, -4, 11, 10.2, 14], [1, 14.5, 31.2, 10.1, 16], [1, 34, 56, 9.6, 11], [-1, 70, 100, 11, 14], [1, 64, 100, 11, 15]]:
		s.box("house", [h[0] * (h[3] + 5.0), 0.02, (h[1] + h[2]) / 2.0], [10, h[4], h[2] - h[1]], "#2b2824")
	s.sculpt("ribs", [-9.2, 0, -17], [b("rib", [0.08, 13, 0.3], [0, 6.5, -22], "#24211d", {"repeat": {"count": 46, "step": [0, 0, 1.0]}})])
	for l: Array in [[-6.35, -6.9], [-6.35, 18.3], [-6.35, 39.2], [-6.35, 64], [6.35, 8.9], [6.35, 34.3 + 16.4], [6.35, 78]]: _lamp(s, l[0], l[1])
	# three lamps that shine are enough: they stand where a shot needs them (film.gd)
	for i in 3: s.lamp("street-%d" % i, "point", [0, 5.9, 0], {"color": LAMP, "intensity": 60, "range": 30, "shadow": i == 0})
	# the first lights hang on an arm over the lane, the second stand by the crossing
	s.stick("post", [6.1, 0.02, 1.2], [6.1, 6.6, 1.2], 0.14, "#7d7a74"); s.stick("post", [6.59, 0.02, 3.5], [6.59, 9, 3.5], 0.17, "#24406a")
	s.box("arm", [4.85, 4.36, 1.3], [2.5, 0.13, 0.1], "#8d8a80"); s.box("signal", [3.66, 4.06, 1.2], [1.16, 0.38, 0.29], "#8b8375")
	for l: Array in [["green", 4.0, "#0c3a1c", "#19ffd0"], ["amber", 3.66, "#2c5a18", ""], ["red", 3.29, "#5a1610", "#ff3a22"]]: s.ball("signal-" + l[0], [l[1], 4.15, 1.05], [0.205, 0.205, 0.06], l[2], {"glow": {"color": l[3], "intensity": 3.0, "halo": 0.0}} if l[3] != "" else {})
	s.lamp("glow-red", "point", [3.29, 4.25, 0.8], {"color": "#ff1a10", "intensity": 3.0, "range": 8}); s.lamp("glow-green", "point", [4.0, 4.25, 0.8], {"color": "#10ff60", "intensity": 3.0, "range": 8})
	s.stick("post", [5.76, 0.02, 21.35], [5.76, 2.3, 21.35], 0.09, "#16171a"); s.box("signal", [5.76, 2.2, 21.35], [0.3, 0.86, 0.26], "#141518"); s.ball("signal-far", [5.76, 2.72, 21.2], [0.18, 0.18, 0.05], "#6a120c", {"glow": {"color": "#ff2a1a", "intensity": 1.6, "halo": 0.0}})
static func _lamp(s, x: float, z: float) -> void:
	var k := -signf(x); s.sculpt("lamp", [x, 0, z], [Town._p("pole", "cylinder", [0.13, 6.1, 0.13], [0, 3.05, 0], "#5d564a", {"taper": 0.3}), b("arm", [1.4, 0.05, 0.05], [k * 0.7, 6.08, 0], "#5d564a"), Town._p("cap", "cylinder", [0.2, 0.07, 0.2], [k * 1.37, 6.13, 0], "#1a1a1a")])
	s.box("bulb", [x + k * 1.37, 6.0, z], [0.5, 0.08, 0.24], "#fff6e0", {"glow": {"color": "#fff4dc", "intensity": 2.4, "halo": 1.6}})

static func truck(s) -> void:
	s.group("truck", START); s.group("hull", START + Vector3(0, 0.5, -2.8), {"parent": "truck"}); s.frame(START.x, START.z)
	for z: float in [-1.14, -5.19]: for x: float in [-0.93, 0.93]: s.wheel("tyre", [x, 0.42, z], {"r": 0.42, "wide": 0.3, "tyre": "#121214", "rim": "#1b1b1e", "parent": "truck"})
	s.under = "hull"
	s.sculpt("box", [0, 0, 0], [b("body", [2.34, 2.45, 4.6], [0, 2.0, -4.41], WHITE), b("rail", [1.7, 0.26, 6.0], [0, 0.63, -3.6], "#17171a"), b("tail", [2.3, 0.2, 0.16], [0, 0.66, -6.62], "#17171a")])
	# the cab: white outside, dark inside; the left wall is one piece of its own
	var side := func(k: float) -> Array:
		var x := 1.08 * k; return [b("low", [0.05, 1.0, 2.03], [x, 1.22, -1.015], WHITE), b("top", [0.05, 0.26, 2.03], [x, 2.54, -1.015], WHITE), b("fore", [0.05, 0.7, 0.45], [x, 2.07, -0.225], WHITE), b("back", [0.05, 0.7, 0.42], [x, 2.07, -1.82], WHITE), b("in", [0.02, 0.86, 1.9], [x - 0.04 * k, 1.29, -1.0], "#241a14")]
	s.group("cab", [0, 0, 0]); s.sculpt("door-l", [0, 0, 0], side.call(1.0), {"parent": "cab"}); s.sculpt("door-r", [0, 0, 0], side.call(-1.0), {"parent": "cab"})
	s.sculpt("shell", [0, 0, 0], [b("roof", [2.22, 0.07, 2.07], [0, 2.665, -1.015], WHITE), b("rear", [2.2, 1.9, 0.05], [0, 1.68, -2.0], WHITE), b("band", [2.2, 0.36, 0.05], [0, 1.48, -0.025], WHITE), b("head", [2.2, 0.12, 0.05], [0, 2.57, -0.025], WHITE), b("grille", [2.0, 0.42, 0.05], [0, 1.07, -0.02], "#1c1d20"), b("rim", [2.2, 0.5, 0.04], [0, 1.05, -0.03], WHITE), b("pillar", [0.07, 0.9, 0.06], [-1.06, 2.1, -0.03], WHITE, {"repeat": {"count": 2, "step": [2.12, 0, 0]}}),
		b("bumper", [2.36, 0.34, 0.4], [0, 0.54, -0.05], "#1e1e21"), b("mirror", [0.07, 0.36, 0.2], [-1.2, 1.95, -0.05], "#121214", {"repeat": {"count": 2, "step": [2.4, 0, 0]}}),
		b("floor", [2.1, 0.05, 1.95], [0, 0.8, -1.0], "#1c1814"), b("lining", [2.08, 1.8, 0.03], [0, 1.7, -1.95], "#3a1c1c"), b("strip", [2.08, 0.14, 0.04], [0, 2.52, -1.93], "#b98a24"), b("sky", [2.08, 0.03, 1.94], [0, 2.61, -1.0], "#1d211d")], {"parent": "cab"})
	s.sculpt("markers", [0, 0, 0], [b("marker", [0.16, 0.05, 0.08], [-0.84, 2.72, -0.08], "#ffd040", {"repeat": {"count": 5, "step": [0.42, 0, 0]}})], {"parent": "cab", "glow": {"color": "#ffc020", "intensity": 1.2, "halo": 0.0}})
	for x: float in [-0.72, 0.72]: s.box("headlamp", [x, 1.0, 0.0], [0.24, 0.14, 0.05], "#fffbe8", {"parent": "cab", "glow": {"color": "#fff8e0", "intensity": 3.0, "halo": 2.6}}); s.lamp("beam", "spot", [x, 1.05, 0.1], {"color": "#fff0c8", "intensity": 520, "angle": 24, "softness": 0.95, "range": 26, "shadow": false}, {"rot": [-68, 0, 0]})
	_cabin(s); _inside(s); s.under = ""; s.frame()

## What both sets share: seat, wheel, dash. The driver sits at x 0.45.
static func _inside(s) -> void:
	s.box("seat", [0.45, 0.83, -1.17], [0.5, 0.42, 0.5], "#2a201a"); s.box("seat-back", [0.2, 0.83, -1.86], [0.5, 1.05, 0.16], "#3d3024")
	s.sculpt("shelf", [0.2, 1.89, -1.85], [b("case", [0.34, 0.28, 0.16], [0, 0.17, 0.02], "#3a2c20"), b("lid", [0.5, 0.024, 0.2], [-0.03, 0.33, 0.01], "#cfc4ae"), b("side", [0.024, 0.34, 0.2], [0.21, 0.17, 0.01], "#cfc4ae"), b("foot", [0.5, 0.024, 0.2], [-0.03, 0.012, 0.01], "#cfc4ae")])
	var c: Vector3 = WHEEL[0]; var r: float = WHEEL[1]; var axis := Vector3(0, -0.5, 0.866)
	s.sculpt("steering", c, [Town._p("ring", "torus", [r * 2 + 0.034, r * 2 + 0.034, 0.034], [0, 0, 0], "#0e0e10"), b("spoke", [r * 1.9, 0.035, 0.014], [0, 0, 0.004], "#0e0e10"), Town._p("hub", "cylinder", [0.09, 0.05, 0.09], [0, 0, 0.01], "#0e0e10", {"rotation": [90, 0, 0]})], {"rot": [30, 0, 0], "mid": true})
	s.stick("column", c + axis * 0.02, c + axis * 1.1, 0.075, "#1a1c22")
	for g: Array in [["grip-l", 12.0], ["grip-r", 168.0]]: var a: float = deg_to_rad(g[1]); var at := c + Vector3.RIGHT * cos(a) * r + UP * sin(a) * r; var t := (UP * cos(a) - Vector3.RIGHT * sin(a)) * (0.055 if cos(a) > 0 else -0.055); s.stick(g[0], at - t, at + t, 0.03, "#0e0e10")
	s.box("dash", [0.3, 0.86, -0.15], [1.3, 0.46, 0.3], "#1d1814"); s.rod("cup", [0.02, 1.3, -0.2], [0.17, 0.05, 0.17], "#6e6456")
	s.box("screen", [-0.02, 1.4, -0.12], [0.2, 0.17, 0.02], "#9affe8", {"rot": [-12, 0, 0], "glow": {"color": "#7fffe0", "intensity": 1.4, "halo": 0.0}})
	s.lamp("dash-light", "point", [0.35, 1.05, -0.45], {"color": "#ffc040", "intensity": 1.6, "range": 1.3})
	s.lamp("dome", "point", [0.95, 2.4, -0.3], {"color": "#ffdcb8", "intensity": 9.0, "range": 5.0})
	s.lamp("window-light", "point", [1.15, 1.25, -0.2], {"color": "#a8c0ff", "intensity": 3.4, "range": 2.2})
	s.lamp("cab-red", "point", [-0.05, 1.45, 0.25], {"color": "#ff2a14", "intensity": 9.0, "range": 3.0})

## The cab as the near shots see it: a set without its left wall and front, the far wall nearer than it is in truth.
static func _cabin(s) -> void:
	var wall := "#2a201a"; var pale := "#b9a48e"; var x := -0.35
	s.group("cabin", [0, 0, 0]); s.sculpt("panels", [0, 0, 0], [b("low", [0.04, 0.72, 3.0], [x - 0.02, 1.18, -0.5], wall), b("high", [0.04, 0.27, 3.0], [x - 0.02, 2.44, -0.5], "#241b16"), b("behind", [0.04, 0.8, 0.3], [x - 0.02, 1.92, -1.83], wall), b("front", [0.04, 0.8, 1.3], [x - 0.02, 1.92, 0.34], "#241c17"),
		b("sill", [0.05, 0.024, 2.7], [x, 1.53, -0.35], pale), b("lintel", [0.05, 0.02, 1.4], [x, 2.31, -1.0], pale), b("jamb", [0.05, 0.8, 0.02], [x, 1.92, -1.68], pale), b("jamb2", [0.05, 0.8, 0.022], [x, 1.92, -0.31], pale), b("edge", [0.01, 0.008, 3.0], [x + 0.005, 2.56, -0.5], pale), b("edge2", [0.012, 0.008, 1.3], [x, 2.312, 0.34], pale),
		b("roof", [3.2, 0.04, 3.4], [1.2, 2.59, -0.5], "#1f231f"), b("rear", [3.4, 1.9, 0.04], [1.3, 1.67, -2.0], "#48201f"), b("strip", [3.4, 0.13, 0.03], [1.3, 2.505, -1.975], "#c08e22"), b("pull", [0.03, 0.15, 0.03], [x + 0.02, 1.37, -0.93], "#8a7560"), b("rest", [0.03, 0.035, 0.15], [x + 0.02, 1.23, -0.66], "#8a7560")], {"parent": "cabin"})
	# seen in the last shot
	s.sculpt("tree", [0.16, 1.86, -0.8], [Town._p("fir", "extrude", [0.13, 0.26, 0.012], [0, 0.13, 0], "#1f9a48", {"outline": [[-0.5, -0.5], [0.5, -0.5], [0, 0.5]], "roundness": 0.05})], {"rot": 40, "parent": "cabin"}); s.box("pennant", [-0.3, 2.04, -1.5], [0.03, 0.28, 0.14], "#b02a38", {"parent": "cabin"})

static func disc(s) -> void:
	s.group("disc", DISC); s.frame(DISC.x, DISC.z, 0, DISC.y)
	s.sculpt("saucer", [0, 0, 0], [Town._p("hull", "lathe", [6.88, 0.9, 6.88], [0, 0.42, 0], "#7f9a86", {"profile": [[0, 0], [0.55, 0.04], [0.94, 0.26], [1, 0.36], [0.92, 0.46], [0.4, 0.8], [0, 1]]})], {"parent": "disc", "glow": {"color": "#3a9a58", "intensity": 0.28, "halo": 0.0}})
	s.rod("mouth", [0, -0.05, 0], [1.9, 0.05, 1.9], "#eafff0", {"parent": "disc", "glow": {"color": "#c8ffd4", "intensity": 5.0, "halo": 4.0}})
	s.ball("haze", [0, 0.1, 0], [3.4, 0.2, 3.4], "#7f9a86", {"parent": "disc", "glow": {"color": "#4ad070", "intensity": 1.0, "halo": 4.0}})
	for i in 10: var a := TAU * i / 10.0; s.ball("rim-lamp", [cos(a) * 3.46, 0.24, sin(a) * 3.46], 0.2, "#fff0d0", {"parent": "disc", "glow": {"color": "#ffb8ff" if i % 2 else "#ffe48a", "intensity": 1.6, "halo": 0.0}})
	s.frame(); s.sculpt("cone", [DISC.x, 0.03, DISC.z], [Town._p("ray", "cylinder", [3.7, 9.6, 3.7], [0, 4.8, 0], "#7fdc8c", {"taper": 0.84})], {"opacity": 0.5, "glow": {"color": "#58d070", "intensity": 0.5, "halo": 0.0}})
	s.lamp("disc-light", "point", DISC - Vector3(0, 0.6, 0), {"color": "#4aff7a", "intensity": 160, "range": 30}); s.lamp("disc-ray", "spot", DISC - Vector3(0, 0.3, 0), {"color": "#7dff9a", "intensity": 900, "angle": 17, "softness": 0.8, "range": 16, "shadow": false})
