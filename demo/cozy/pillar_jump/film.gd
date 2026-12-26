extends RefCounted
const Jump := preload("res://demo/cozy/pillar_jump/jump.gd")
const A := Vector3(4.75, 7.0, 4.0)
const B := Vector3(4.75, 6.9, 6.41)
static func _p(x: float, y: float, z: float) -> Array: return [snappedf(A.x + x, 0.001), snappedf(y, 0.001), snappedf(A.z + z, 0.001)]
static func film(s) -> Dictionary:
	s.box("start", [A.x, 0, A.z], [1, A.y, 1], "#92958f"); s.box("goal", [B.x, 0, B.z], [1, B.y, 1], "#b1b8b2")
	var keys := []
	for k: Array in [[0, 11.42, 13.55, 7.95, 3.85, 9.32, 2.77], [4, 11.31, 13.57, 7.71, 3.79, 9.29, 2.69], [60, 10.57, 13.66, 6.37, 2.99, 8.9, 1.92], [100, 10.19, 13.7, 5.83, 2.55, 8.71, 1.73], [125, 9.6, 13.9, 5.44, 2.07, 8.51, 1.66], [140, 9.25, 13.75, 5.11, 1.68, 8.23, 1.61], [160, 8.53, 13.68, 4.69, 1.06, 7.87, 1.46], [185, 7.45, 13.76, 4.1, 0.26, 7.42, 1.25], [210, 6.4, 13.58, 3.64, -0.57, 6.88, 1.1], [230, 5.55, 13.61, 3.26, -1.12, 6.46, 1.13], [235, 5.38, 13.61, 3.18, -1.25, 6.38, 1.13]]: keys.append({"f": k[0], "pos": _p(k[1], k[2], k[3]), "aim": _p(k[4], k[5], k[6])})
	return {
		"frames": 425, "look": "greybox", "floor": "#f4f1e0", "light": {"preset": "studio", "sky": "#ecf2ee", "hemiSky": "#fffef4", "hemiGround": "#c8c8bc", "ambient": 1.3, "fill": 1.2}, "keyLight": {"x": 5.2, "y": 12, "z": 4.6, "intensity": 0.9, "color": "#fffaf0"}, "far": 400.0,
		"cast": {"jumper": {"figure": "robot", "colour": "#e8e6d4", "at": [A.x, A.y, A.z + 0.15], "yaw": 0, "floor": 0, "touch": ["start", "goal"], "spec": Jump.spec(A, B)}},
		"shots": [
			{"name": "far", "from": 0, "mm": 24, "smooth": true, "keys": keys},
			{"name": "feet", "from": 235, "mm": 18.9, "keys": [{"f": 235, "pos": _p(0.3, 7.43, 0.86), "aim": _p(-0.62, 6.61, 2.44)}, {"f": 300, "pos": _p(0.31, 7.44, 1.04), "aim": _p(-0.63, 6.61, 2.61)}]},
			{"name": "front", "from": 371, "mm": 22, "pos": _p(-0.17, 8.89, 3.73), "aim": _p(-0.17, 8.148, 1.874)}],
		"ref": [{"sheet": "pillars_1.jpg", "grid": [4, 3], "step": [392, 245], "cell": [392, 164], "frames": [4, 60, 100, 125, 140, 160, 185, 210, 230, 250, 300, 400]}]}
