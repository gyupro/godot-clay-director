extends RefCounted
## A mannequin leaps from one pillar, twelve metres up, to the next.   License: AGPL-3.0-or-later (godot_clay).
const Jump := preload("res://demo/cozy/pillar_jump/jump.gd")
const Floor := preload("res://demo/cozy/pillar_jump/floor.gd")
const Body := preload("res://demo/cozy/pillar_jump/body.gd")
const A := Vector3(-0.162, 12.051, -2.169)          # the middles of the two tops; the floor's heavy lines lie on every tenth metre
const B := Vector3(-0.017, 12.063, 0.114)
## Cameras: [frame, place, a point it looks at].
const FAR := [[0, 8.103, 16.376, 3.312, 1.959, 13.146, -0.664], [20, 7.974, 16.373, 2.900, 1.768, 13.037, -0.888], [40, 7.823, 16.369, 2.526, 1.566, 12.925, -1.078], [60, 7.636, 16.365, 2.222, 1.344, 12.810, -1.210], [80, 7.428, 16.381, 1.971, 1.120, 12.695, -1.290], [100, 7.210, 16.422, 1.750, 0.905, 12.578, -1.326], [115, 7.022, 16.442, 1.596, 0.716, 12.472, -1.314], [130, 6.795, 16.429, 1.445, 0.477, 12.339, -1.266], [145, 6.510, 16.398, 1.291, 0.195, 12.180, -1.226], [160, 6.151, 16.371, 1.129, -0.120, 12.004, -1.238], [175, 5.736, 16.355, 0.961, -0.458, 11.819, -1.289], [190, 5.303, 16.349, 0.800, -0.800, 11.633, -1.325], [205, 4.882, 16.349, 0.652, -1.133, 11.451, -1.305], [220, 4.474, 16.354, 0.514, -1.450, 11.274, -1.244], [234, 4.100, 16.361, 0.390, -1.733, 11.114, -1.172]]
const NEAR := [[235, -1.47], [240, -1.405], [250, -1.317], [260, -1.263], [270, -1.225], [288, -1.191], [306, -1.176], [340, -1.168], [370, -1.164]]          # over his shoulder at the feet: it only slides after him
const LOOK := Vector3(-0.4895, -0.4093, 0.7704)
static func film(s) -> Dictionary:
	Floor.dress(); Body.dress()
	s.box("start", [A.x, 0, A.z], [0.974, A.y, 0.894], "#8d919a"); s.box("goal", [B.x, 0, B.z], [0.983, B.y, 0.997], "#aeb5c1")
	var near := NEAR.map(func(k: Array) -> Dictionary: return {"f": k[0], "pos": [0.291, 12.556, k[1]], "aim": [0.291 + LOOK.x, 12.556 + LOOK.y, k[1] + LOOK.z]})
	return {
		"frames": 425, "look": "greybox", "floor": "#f8f8f2", "light": {"preset": "studio", "sky": "#ecf2ee", "hemiSky": "#f5f4d3", "hemiGround": "#e6e6c6", "ambient": 1.05}, "keyLight": {"intensity": 1.16, "color": "#fff5d2"}, "far": 400.0,
		"cast": {"jumper": {"figure": "robot", "colour": "#e9e5de", "at": [A.x, A.y, A.z], "yaw": 0, "floor": 0, "touch": ["start", "goal"], "spec": Jump.spec(A, B)}},
		"shots": [
			{"name": "far", "from": 0, "mm": 18, "smooth": true, "keys": FAR.map(func(k: Array) -> Dictionary: return {"f": k[0], "pos": [k[1], k[2], k[3]], "aim": [k[4], k[5], k[6]]})},
			{"name": "feet", "from": 235, "mm": 18, "smooth": true, "keys": near},
			{"name": "front", "from": 371, "mm": 18, "pos": [-0.184, 13.97, 1.02], "aim": [-0.142, 13.121, -0.785]}],
		"ref": [
			{"sheet": "pillars_1.jpg", "grid": [4, 3], "step": [392, 244.67], "cell": [392, 164], "part": [0, 0.1201, 1, 0.7438], "frames": [4, 60, 100, 999, 140, 160, 185, 999, 230, 250, 300]},
			{"sheet": "pillars_1.jpg", "grid": [4, 3], "step": [392, 244.67], "cell": [378, 164], "part": [0, 0.1201, 0.9643, 0.7438], "frames": [999, 999, 999, 125, 999, 999, 999, 210, 999, 999, 999, 400]}]}
