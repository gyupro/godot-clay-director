extends RefCounted
## The truck driver and the light.   License: AGPL-3.0-or-later (godot_clay).
const Place := preload("res://demo/cozy/truck/place.gd")
const Acts := preload("res://demo/cozy/truck/acts.gd")
const Doll := preload("res://demo/cozy/truck/doll.gd")
const CAB := [[55, 210], [397, 420], [441, 500], [666, 719]]          # shots from inside: the cab is a set of its own there

## Where the front of the truck is: it waits, drives off, comes on, brakes from 465 and stands at 556. Each shot has its own stretch of the way.
static func way(f: float) -> float:
	var t := func(from: float) -> float: return (f - from) / 24.0
	if f < 350: return Place.START.z
	if f < 421: return 4.42 + 2.6 * t.call(384) + 0.8 * t.call(384) * absf(t.call(384)) if f >= 371 else Place.START.z
	if f < 441: return 6.61 + 4.5 * t.call(432) + 0.5 * t.call(432) * absf(t.call(432))
	if f < 465: return 12.88 + 9.0 * t.call(465)
	return 30.8 - 1.25 * pow((556 - minf(f, 556)) / 24.0, 2.0)
## How the cab nods: down while it brakes, back when it stands.
static func nod(f: float) -> float: return -0.35 * smoothstep(371, 380, f) * (1.0 - smoothstep(430, 440, f)) + 1.3 * smoothstep(464, 474, f) * (1.0 - smoothstep(552, 557, f)) - (0.9 * exp(-(f - 557) / 9.0) * cos((f - 557) * 0.55) * smoothstep(554, 558, f) if f > 552 else 0.0)
static func cam(from: int, pos: Array, yaw: float, pitch: float, half: float, more := {}) -> Dictionary:
	var d := Vector3(sin(deg_to_rad(yaw)) * cos(deg_to_rad(pitch)), sin(deg_to_rad(pitch)), cos(deg_to_rad(yaw)) * cos(deg_to_rad(pitch))) * 8.0; return {"f": from, "from": from, "pos": pos, "aim": [pos[0] + d.x, pos[1] + d.y, pos[2] + d.z], "fov": rad_to_deg(2.0 * atan(half))}.merged(more, true)
## The same, told in the truck's own numbers and riding along.
static func ride(from: int, pos: Array, yaw: float, pitch: float, half: float, more := {}) -> Dictionary: return cam(from, [pos[0] + Place.START.x, pos[1], pos[2] + Place.START.z], yaw, pitch, half, {"with": "hull"}.merged(more, true))
## A lamp's strength by frame: [[from, to, strength], ..], out between them.
static func on(rows: Array) -> Array:
	var out := [[0, 0, "hold"]]
	for r: Array in rows: out.append([r[0], r[2], "hold"]); out.append([r[1] + 1, 0, "hold"])
	return out
static func others(spans: Array) -> Array:
	var out := []; var f := 0
	for s: Array in spans:
		if s[0] > f: out.append([f, s[0] - 1])
		f = s[1] + 1
	if f < 720: out.append([f, 719])
	return out

static func film(s) -> Dictionary:
	Place.street(s); Place.truck(s); Place.disc(s)
	var cig: Dictionary = s.kit("cig", "cigarette", [1.4, 1.3, -2.0]); var fire: Dictionary = s.kit("lighter", "lighter", [1.7, 1.3, -2.0]); var breath: Dictionary = s.kit("breath", "exhale", [1.56, 2, -2.2]); var plates := Doll.plates()
	s.box("phone", [-9, 1.2, Place.CROSS], [0.075, 0.15, 0.01], "#101114"); s.box("phone-face", [-9, 1.206, Place.CROSS + 0.006], [0.066, 0.138, 0.003], "#dfeaff", {"parent": "phone", "glow": {"color": "#cfe0ff", "intensity": 2.0, "halo": 0.8}}); s.lamp("phone-light", "point", [-9, 1.27, Place.CROSS + 0.12], {"color": "#c4d8ff", "intensity": 1.2, "range": 3}, {"parent": "phone"})
	var street := func(places: Array) -> Dictionary: return {"fn": func(f: int) -> Transform3D:
		var p: Array = places[0][1]
		for r: Array in places: if f >= r[0]: p = r[1]
		return Transform3D(Basis(), Vector3(p[0], 5.9, p[1]))}
	return {"frames": 720, "look": "clay", "light": {"preset": "night", "sky": "#02051c", "skyTop": "#00010a", "fog": 0.0, "ambient": 0.3, "hemiSky": "#5a6a90"}, "keyLight": {"x": 5, "y": 9, "z": -2, "intensity": 0.14, "color": "#c8d4f0"}, "floor": false,
		"cast": {
			"driver": {"figure": "robot", "wear": plates, "at": [1.56, Acts.FLOOR, -2.43], "with": "hull", "touch": ["seat", "grip-l", "grip-r"], "acts": [{"from": 0, "spec": Acts.smokes({"cig": cig.root, "lighter": fire.root, "exhale": breath.root})}, {"from": 340, "spec": Acts.talks()}, {"from": 425, "spec": Acts.brakes()}]},
			"walker": {"figure": "robot", "wear": plates, "at": [-8.9, 0.03, Place.CROSS], "yaw": 90, "show": [[162, 661]], "acts": [{"from": 162, "spec": Acts.strolls()}, {"from": 500, "blend": 0, "spec": Acts.thrown()}]}},
		"move": {"truck": {"fn": func(f: int) -> Transform3D: return Transform3D(Basis(), Vector3(Place.START.x, 0, way(f)))}, "hull": {"fn": func(f: int) -> Transform3D: return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(nod(f))), Place.START + Vector3(0, 0.5, -2.8))},
			"tyre": {"roll": 0.42}, "tyre-2": {"roll": 0.42}, "tyre-3": {"roll": 0.42}, "tyre-4": {"roll": 0.42}, "disc": {"spin": [0, 17, 0]},
			"street-0": street.call([[0, [4.98, 8.9]], [211, [-4.98, 18.3]], [301, [4.98, 8.9]], [441, [-4.98, 18.3]], [487, [4.98, 34.3]], [501, [-4.98, 39.2]]]), "street-1": street.call([[0, [-4.98, -6.9]], [421, [-4.98, 18.3]], [441, [4.98, 8.9]], [487, [-4.98, 39.2]], [501, [4.98, 50.7]]]), "street-2": street.call([[0, [-4.98, 18.3]], [421, [-4.98, 39.2]], [577, [-4.98, 18.3]]])},
		"levels": {"cab-red": on([[465, 560, 1.0]]), "dome": on([[0, 210, 1.0], [371, 575, 1.0], [597, 719, 0.8]]), "window-light": on([[55, 210, 1.0], [397, 420, 1.0], [441, 486, 1.0], [666, 719, 1.0]]), "dash-light": on([[0, 210, 1.0], [371, 500, 1.0]]), "disc-light": on([[577, 665, 1.0], [666, 719, 0.15]]), "disc-ray": on([[577, 665, 1.0]]),
			"glow-red": on([[0, 344, 1.0]]), "glow-green": on([[345, 420, 1.0]])},
		"show": {"cabin": CAB, "cab": others(CAB), "disc": [[577, 665]], "cone": [[577, 665]], "signal-red": [[0, 344]], "signal-green": [[345, 719]], "phone": [[162, 499]], "tree": [[600, 719]], "pennant": [[600, 719]], "box": others(CAB)},
		"shots": [
			cam(0, [7.87, 1.55, 7.57], 212.74, 0.53, 0.41), ride(55, [1.65, 1.95, -0.42], -114.56, -2.74, 0.42), cam(211, [7.2, 11.17, 19.45], -71.86, -37.24, 0.32), cam(301, [5.45, 3.06, -4.04], -19.39, 11.38, 0.1), cam(371, [8.46, 1.21, 4.75], -127.52, 0.89, 0.34),
			ride(397, [1.63, 1.76, -0.49], -121.57, -3.32, 0.39, {"shake": 0.35}), cam(421, [3.83, 8.1, -6.21], -10.69, -18.4, 0.36), ride(441, [1.48, 1.75, -0.46], -125.29, 1.22, 0.51, {"shake": 0.5, "keys": [ride(441, [1.48, 1.75, -0.46], -125.29, 1.22, 0.51), ride(486, [1.35, 1.77, -0.52], -127.36, 0.68, 0.55)]}),
			ride(487, [0.33, 1.89, -0.75], -0.71, -6.19, 0.54, {"shake": 0.6}), cam(501, [11.6, 1.71, 26.23], -64.04, -4.81, 0.3, {"keys": [cam(550, [11.6, 1.71, 26.23], -64.04, -4.81, 0.3), cam(570, [12.05, 1.03, 28.97], -59.6, -1.95, 0.315), cam(576, [11.8, 0.6, 29.5], -60.4, 4.0, 0.31)], "ease": "easeInOut", "smooth": true}),
			cam(577, [2.73, 0.8, 30.3], 0.0, 53.0, 0.42), cam(597, [6.61, 1.37, 13.84], -19.41, 14.46, 0.45), ride(666, [1.14, 1.95, -0.41], -139.43, -2.99, 0.25)],
		"ref": [{"sheet": "truck_1.jpg", "grid": [3, 2], "frames": [10, 60, 72, 96, 130, 170]}, {"sheet": "truck_2.jpg", "grid": [3, 2], "frames": [200, 250, 320, 360, 384, 408]}, {"sheet": "truck_3.jpg", "grid": [3, 2], "frames": [432, 456, 480, 492, 512, 520]}, {"sheet": "truck_4.jpg", "grid": [3, 2], "frames": [540, 570, 588, 612, 660, 690]}]}
