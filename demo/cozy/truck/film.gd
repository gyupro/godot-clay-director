extends RefCounted
## The truck driver and the light.   License: AGPL-3.0-or-later (godot_clay).
const Place := preload("res://demo/cozy/truck/place.gd")
const Acts := preload("res://demo/cozy/truck/acts.gd")
const SKIN := "#d8d3cb"

const BEAM := [[0, 300, 1.1], [301, 370, 0.3], [371, 486, 1.2], [487, 500, 0.3], [501, 576, 1.4], [577, 719, 1.0]]          # its lights
## Where the front of the truck is, shot by shot (each has its own stretch of the way): it waits, drives off, comes on, brakes, throws somebody at 500 and stands at 554.
## [from, frame, where it is then, metres a second, .. faster by]
const WAY := [[371, 384, 3.16, 1.9, 0.8], [397, 408, 10.1, 5.0, 0.0], [421, 432, 3.24, 4.6, 0.5], [441, 480, 11.75, 3.25, 0.0], [487, 492, 13.61, 5.8, 0.0]]
static func way(f: float) -> float:
	if f >= 501: return 20.75 - 1.045 * pow((554 - minf(f, 554)) / 24.0, 2.0)
	var z := Place.START.z
	for w: Array in WAY: if f >= w[0]: var t: float = (f - w[1]) / 24.0; z = w[2] + w[3] * t + w[4] * t * absf(t)
	return z
static func cam(from: int, pos: Array, yaw: float, pitch: float, half: float, more := {}) -> Dictionary:
	var d := Vector3(sin(deg_to_rad(yaw)) * cos(deg_to_rad(pitch)), sin(deg_to_rad(pitch)), cos(deg_to_rad(yaw)) * cos(deg_to_rad(pitch))) * 8.0; return {"f": from, "from": from, "pos": pos, "aim": [pos[0] + d.x, pos[1] + d.y, pos[2] + d.z], "fov": rad_to_deg(2.0 * atan(half))}.merged(more, true)
## The same, told in the truck's own numbers and riding along.
static func ride(from: int, pos: Array, yaw: float, pitch: float, half: float, more := {}) -> Dictionary: return cam(from, [pos[0] + Place.START.x, pos[1], pos[2] + Place.START.z], yaw, pitch, half, {"with": "hull"}.merged(more, true))
## A soft light round a point of the disc has to hang before it, 0.4 of the way to the camera, or the hull cuts it.
static func _before(f: int, p: Vector3, half: float) -> Transform3D: return Transform3D(Basis(), p.lerp(Vector3(6.863, 0.35, 25.1) if f < 597 else Vector3(4.753, 1.114, 9.656), 0.4) - Vector3(0, half, 0))
## A lamp's strength by frame: [[from, to, strength], ..], out between them.
static func on(rows: Array) -> Array:
	var out := [] if rows[0][0] == 0 else [[0, 0, "hold"]]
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
	var cig: Dictionary = s.kit("cig", "cigarette", [0.9, 1.2, -1.6]); var fire: Dictionary = s.kit("lighter", "lighter", [1.0, 1.2, -1.6]); var breath: Dictionary = s.kit("breath", "exhale", [0.4, 1.7, -1.8])
	s.box("phone", [-9, 1.2, Place.CROSS], [0.075, 0.15, 0.01], "#101114"); s.box("phone-face", [-9, 1.206, Place.CROSS + 0.006], [0.066, 0.138, 0.003], "#dfeaff", {"glow": {"color": "#cfe0ff", "intensity": 2.0, "halo": 0.8}}); s.lamp("phone-light", "point", [-9, 1.27, Place.CROSS + 0.12], {"color": "#c4d8ff", "intensity": 5, "range": 1.4})
	for p: Array in [["phone", 0.1, 0.05], ["phone-face", 0.106, 0.056], ["phone-light", 0.12, 0.2]]: s.attach(p[0], "walker", "rightHand", {"x": 0, "y": p[1], "z": p[2]})
	var street := func(places: Array) -> Dictionary: return {"fn": func(f: int) -> Transform3D:
		var p: Array = places[0][1]
		for r: Array in places: if f >= r[0]: p = r[1]
		return Transform3D(Basis(), Vector3(p[0], 4.6 if p.size() < 3 else p[2], p[1] if p.size() < 4 else p[1] + way(f)))}
	var elsewhere: Dictionary = street.call([[0, [-3.53, 11.38]], [371, [3.89, 5.22]], [397, [-3.53, 11.38]], [421, [-3.53, -5.0]], [441, [-3.53, 27.34]], [577, [1.0, 8.0, 0.5]], [666, [1.6, 22.4, 2.0]]])          # the third goes with whoever flies from 501 to 576
	return {"frames": 720, "look": "clay", "light": {"preset": "night", "sky": "#00051a", "skyTop": "#000002", "fog": 0.5, "ao": 0.5, "ambient": 0.68, "envLight": 0.0, "hemiSky": "#dde6f5", "hemiGround": "#7291ad"}, "keyLight": {"x": 5, "y": 9, "z": -2, "intensity": 0.14, "color": "#c8d4f0"}, "floor": false,
		"cast": {
			"driver": {"figure": "robot", "colour": SKIN, "at": [Place.START.x + Place.SEAT.x, Acts.FLOOR, Place.START.z + Place.SEAT.z], "with": "hull", "touch": ["seat", "grip-l", "grip-r"], "acts": [{"from": 0, "spec": Acts.smokes({"cig": cig.root, "lighter": fire.root, "exhale": breath.root})}, {"from": 340, "touch": ["seat", "grip-l"], "spec": Acts.talks()}, {"from": 425, "touch": ["seat", "grip-low", "grip-r"], "spec": Acts.brakes()}]},
			"walker": {"figure": "robot", "size": 0.88, "colour": SKIN, "at": [-6.6, 0.03, Place.CROSS], "yaw": 90, "show": [[162, 661]], "acts": [{"from": 162, "spec": Acts.strolls()}, {"from": 500, "blend": 0, "spec": Acts.thrown()}]}},
		"move": {"truck": {"fn": func(f: int) -> Transform3D: return Transform3D(Basis(), Vector3(Place.START.x, 0, way(f)))},
			"tyre": {"roll": 0.35}, "tyre-2": {"roll": 0.35}, "tyre-3": {"roll": 0.35}, "tyre-4": {"roll": 0.35}, "mouth-haze": {"fn": _before.bind(Place.DISC, 1.3)}, "foot-haze": {"fn": _before.bind(Vector3(Place.DISC.x, 0.05, Place.DISC.z), 0.5)},
			"street-0": street.call([[0, [3.89, 5.22]], [211, [-3.53, 11.38]], [301, [3.89, 5.22]], [371, [9.5, 3.0, 3.2]], [397, [3.89, 5.22]], [441, [-3.53, 11.38]], [487, [3.79, 29.6]], [501, [-3.53, 27.34]]]), "street-1": street.call([[0, [-3.53, -5.0]], [55, [0.6, -0.2, 1.45, true]], [211, [-3.53, -5.0]], [397, [0.6, -0.2, 1.45, true]], [421, [-3.53, 11.38]], [441, [3.89, 5.22]], [487, [-3.53, 27.34]], [501, [3.79, 29.6]]]), "street-2": {"fn": func(f: int) -> Transform3D: return Transform3D(Basis(), (Acts.hips(f - 500) + Vector3(1.0, 0.1, 1.2)).lerp(Vector3(1.4, 0.9, 22.9), smoothstep(512, 524, f))) if f > 500 and f < 577 else elsewhere.fn.call(f)}},
		"levels": {"cig-smoke": on([[74, 210, 1.0]]), "cig-light": [[0, 0, "hold"], [74, 2], [90, 4], [104, 1.5], [184, 1.5], [200, 4, "hold"], [211, 0]], "lighter-light": on([[64, 79, 1.0]]), "cab-red": on([[465, 486, 1.0], [487, 500, 0.25], [501, 560, 0.35]]), "dome": on([[0, 210, 1.0], [371, 486, 0.9], [487, 500, 0.5], [501, 575, 0.9]]), "dome-glass": on([[0, 210, 1.0], [371, 575, 1.0]]), "window-light": on([[55, 210, 1.0], [397, 420, 1.0], [441, 486, 2.0], [666, 719, 3.0]]), "dash-light": on([[0, 210, 1.0], [371, 396, 0.4], [397, 486, 1.0], [487, 500, 0.6]]), "beam": on(BEAM), "beam-2": on(BEAM), "street-0": on([[0, 210, 1.0], [211, 300, 0.2], [371, 396, 2.2], [397, 500, 1.0], [501, 576, 0.45], [577, 719, 1.0]]), "street-1": on([[0, 54, 1.0], [55, 210, 0.14], [211, 300, 0.36], [301, 370, 0.35], [371, 396, 1.0], [397, 420, 0.14], [421, 440, 0.8], [441, 500, 1.0], [501, 576, 0.8], [577, 719, 1.0]]), "street-2": on([[0, 420, 1.0], [421, 440, 0.5], [441, 500, 1.0], [501, 519, 0.9], [520, 576, 1.8], [577, 665, 1.2], [666, 719, 0.75]]), "front-light": on([[0, 54, 1.0], [487, 500, 0.45]]), "phone-light": on([[162, 300, 0.6], [421, 440, 0.5], [441, 500, 0.08]]), "disc-light": on([[577, 665, 1.0]]) .slice(0, 2) + [[666, 0.5], [692, 0.12], [719, 0.12]],
			"glow-red": on([[0, 344, 1.0]]), "glow-green": on([[345, 420, 1.0]])},
		"show": {"house-late": [[577, 665]], "disc": [[577, 665]], "cone": [[577, 665]], "pool": [[577, 665]], "haze": [[577, 665]], "mouth-haze": [[577, 665]], "foot-haze": [[597, 665]], "post-late": [[487, 500]], "fore-late": [[487, 500]], "late-low": [[666, 719]], "late-side": [[666, 719]], "late-blue": [[666, 719]], "late-rear": [[666, 719]], "late-door": [[666, 719]], "late-seat": [[666, 719]], "late-case": [[666, 719]], "late-jamb": [[666, 719]], "signal-red": [[0, 344]], "signal-green": [[345, 420], [441, 719]], "signal-amber": [[0, 420], [441, 719]], "signal-far-red": [[0, 576]], "cig": [[55, 210]], "lighter": [[55, 210]], "screen-2": [[487, 500]], "screen-2-face": [[487, 500]], "lamp-4": [[211, 719]], "bulb-4": [[211, 719]], "phone": [[162, 499]], "phone-face": [[162, 499]], "tree": [[600, 719]], "pennant": [[600, 719]], "signal": [[0, 420], [441, 719]], "arm": [[0, 420], [441, 719]], "post": [[0, 420], [441, 719]], "post-2": [[0, 420], [441, 719]]},
		"shots": [
			cam(0, [6.239, 1.428, 6.088], -147.2, -0.3, 0.405), ride(55, [0.62, 1.68, -0.277], -115.81, -3.75, 0.407), cam(211, [5.453, 8.24, 12.39], -72.16, -36.75, 0.339), cam(301, [3.36, 2.965, -4.126], -17.62, 10.98, 0.11), cam(371, [6.616, 1.014, 3.297], -126.17, 0.84, 0.349),
			ride(397, [0.671, 1.496, -0.307], -122.08, -2.35, 0.353, {"shake": 0.3}), cam(421, [3.086, 6.613, -6.725], -11.35, -19.67, 0.36), ride(441, [0.492, 1.493, -0.327], -125.9, 2.0, 0.496, {"shake": 0.4}),
			ride(487, [-0.378, 1.704, -1.0], 1.17, -3.88, 0.3, {"shake": 0.5}), cam(501, [8.858, 1.478, 17.429], -63.96, -5.43, 0.306, {"keys": [cam(552, [8.858, 1.478, 17.429], -63.96, -5.43, 0.306), cam(564, [7.137, 0.548, 21.557], -62.44, -3.16, 0.407), cam(570, [6.912, 0.532, 21.976], -63.53, -1.3, 0.424), cam(576, [7.0, 0.56, 20.9], -59.6, 9.0, 0.4)], "ease": "easeInOut", "smooth": true}),
			cam(577, [6.863, 0.35, 25.1], -90.0, 47.47, 0.4466), cam(597, [4.753, 1.114, 9.656], -20.25, 16.88, 0.538), ride(666, [0.755, 1.615, 0.858], -147.2, 0.33, 0.112)],
		"ref": [{"sheet": "truck_1.jpg", "grid": [3, 2], "frames": [10, 60, 72, 96, 130, 170]}, {"sheet": "truck_2.jpg", "grid": [3, 2], "frames": [200, 250, 320, 360, 384, 408]}, {"sheet": "truck_3.jpg", "grid": [3, 2], "frames": [432, 456, 480, 492, 512, 520]}, {"sheet": "truck_4.jpg", "grid": [3, 2], "frames": [540, 570, 588, 612, 660, 690]},
			{"sheet": "truck_a.jpg", "grid": [5, 4], "cell": [163, 91], "step": [313.6, 183.5], "frames": range(0, 457, 24)}, {"sheet": "truck_b.jpg", "grid": [5, 4], "cell": [163, 91], "step": [313.6, 183.5], "frames": range(480, 709, 12)}, {"sheet": "truck-greybox-poster.jpg", "grid": [1, 1], "cell": [1920, 1080], "frames": [184]}]}
