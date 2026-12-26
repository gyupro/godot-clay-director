extends RefCounted
## The jointed doll of the first films has flat planes. These are hulls worn over the kit's smooth robot, one or two on each bone: `wear` of an actor.   License: AGPL-3.0-or-later (godot_clay).
## Points are metres on the 1.75 m body in its T-pose, looking along +Z; x and -x when `both`.
const SKIN := "#cdc9c2"
const MID := {"Head": [0, 1.687, 0.003], "Spine2": [0, 1.393, -0.001], "Spine": [0, 1.165, 0.021], "Hips": [0, 1.009, 0.012], "Shoulder": [0.11, 1.482, -0.042], "Arm": [0.266, 1.441, -0.055], "ForeArm": [0.545, 1.441, -0.055], "Hand": [0.798, 1.417, -0.04], "UpLeg": [0.082, 0.798, 0.004], "Leg": [0.082, 0.346, -0.01]}          # the middles the kit hangs things on
const HEAD := [[0, 1.834, -0.005], [0.036, 1.82, 0.022], [0.036, 1.82, -0.045], [0, 1.785, 0.088], [0.052, 1.78, 0.066], [0.076, 1.775, -0.004], [0.056, 1.78, -0.072], [0, 1.785, -0.095], [0.02, 1.7, 0.116], [0.07, 1.7, 0.07], [0.087, 1.705, -0.005], [0.064, 1.7, -0.088], [0, 1.7, -0.112], [0.016, 1.62, 0.12], [0.058, 1.63, 0.062], [0.067, 1.635, -0.018], [0.045, 1.638, -0.074], [0, 1.64, -0.09], [0.012, 1.562, 0.112], [0.028, 1.576, 0.066], [0, 1.585, -0.015]]
const CHEST := [[0.055, 1.5, 0.03], [0.06, 1.5, -0.08], [0.14, 1.47, -0.02], [0.14, 1.465, -0.09], [0.028, 1.43, 0.118], [0.125, 1.43, 0.084], [0.158, 1.42, 0], [0.15, 1.42, -0.095], [0.05, 1.44, -0.128], [0.02, 1.35, 0.145], [0.1, 1.35, 0.116], [0.146, 1.36, 0.02], [0.134, 1.36, -0.088], [0.04, 1.36, -0.128], [0.02, 1.268, 0.1], [0.072, 1.28, 0.084], [0.098, 1.285, 0], [0.082, 1.285, -0.072], [0, 1.285, -0.095]]
const COLLAR := [[0.04, 1.515, 0.03], [0.04, 1.51, -0.085], [0.1, 1.506, 0.062], [0.1, 1.5, -0.1], [0.212, 1.503, -0.03], [0.206, 1.49, -0.078], [0.186, 1.478, 0.026], [0.05, 1.455, 0.07], [0.05, 1.45, -0.115], [0.165, 1.458, -0.095]]
const BELLY := [[0.02, 1.226, 0.106], [0.092, 1.226, 0.08], [0.12, 1.22, 0], [0.1, 1.22, -0.072], [0, 1.222, -0.092], [0.016, 1.168, 0.126], [0.102, 1.17, 0.09], [0.128, 1.17, 0.004], [0.102, 1.17, -0.078], [0, 1.17, -0.098], [0.015, 1.104, 0.1], [0.08, 1.104, 0.074], [0.104, 1.104, 0], [0.082, 1.104, -0.068], [0, 1.104, -0.084]]
const PELVIS := [[0.02, 1.085, 0.09], [0.1, 1.085, 0.072], [0.136, 1.08, 0], [0.11, 1.08, -0.078], [0, 1.085, -0.094], [0.02, 1, 0.102], [0.1, 1.01, 0.08], [0.142, 1.01, 0], [0.112, 1, -0.094], [0, 1, -0.104], [0.022, 0.886, 0.052], [0.046, 0.9, 0], [0.02, 0.9, -0.062]]

## Rings of six or eight corners along an axis: [[place along it, half height, half depth, shift], ..].
static func _rings(axis: int, mid: Array, rows: Array, n: int, turn := 0.5) -> Array:
	var out := []
	for r: Array in rows:
		for i in n: var a := TAU * (i + turn) / n; var p := [mid[0], mid[1], mid[2]]; p[axis] = r[0]; p[1 - axis] += cos(a) * r[1]; p[2] += sin(a) * r[2] + (r[3] if r.size() > 3 else 0.0); out.append(p)
	return out
static func _hull(id: String, mid: Array, pts: Array, both := false) -> Dictionary:
	var all := pts.duplicate(); var lo := Vector3.INF; var hi := -Vector3.INF
	if both: for p: Array in pts: if p[0] != 0: all.append([-p[0], p[1], p[2]])
	for p: Array in all: lo = lo.min(Vector3(p[0], p[1], p[2])); hi = hi.max(Vector3(p[0], p[1], p[2]))
	var c := (lo + hi) / 2.0; var s := hi - lo
	return {"id": id, "shape": "convex", "size": [s.x, s.y, s.z], "position": [c.x - mid[0], c.y - mid[1], c.z - mid[2]], "color": SKIN, "points": all.map(func(p: Array) -> Array: return [clampf((p[0] - c.x) / s.x, -0.5, 0.5), clampf((p[1] - c.y) / s.y, -0.5, 0.5), clampf((p[2] - c.z) / s.z, -0.5, 0.5)])}
static func _flip(pts: Array) -> Array: return pts.map(func(p: Array) -> Array: return [-p[0], p[1], p[2]])
static func plates() -> Array:
	var out := []
	for h: Array in [["Head", HEAD], ["Spine2", CHEST], ["Spine", BELLY], ["Hips", PELVIS]]: out.append({"bone": h[0], "parts": [_hull("a", MID[h[0]], h[1], true)]})
	var arm := [0, 1.441, -0.055]; var limbs := {"Shoulder": [COLLAR], "Arm": [_rings(0, arm, [[0.192, 0.036, 0.036], [0.225, 0.052, 0.05], [0.31, 0.049, 0.05], [0.378, 0.046, 0.05], [0.406, 0.034, 0.038]], 6)],
		"ForeArm": [_rings(0, arm, [[0.452, 0.036, 0.038], [0.482, 0.052, 0.054], [0.535, 0.055, 0.056], [0.61, 0.038, 0.04]], 6), _rings(0, arm, [[0.595, 0.038, 0.04], [0.655, 0.042, 0.046], [0.688, 0.032, 0.036]], 6)],
		"Hand": [_rings(0, arm, [[0.728, 0.016, 0.026], [0.762, 0.026, 0.046, 0.002], [0.806, 0.021, 0.05, 0.002], [0.816, 0.012, 0.044, 0.002]], 6)],
		"UpLeg": [_rings(1, [0.082, 0, 0.004], [[0.965, 0.07, 0.078], [0.87, 0.086, 0.094], [0.7, 0.076, 0.084, 0.004], [0.59, 0.06, 0.066, 0.004], [0.565, 0.046, 0.052, 0.004]], 8)], "Leg": [_rings(1, [0.082, 0, 0.0], [[0.5, 0.046, 0.05], [0.42, 0.06, 0.07, -0.01], [0.26, 0.046, 0.053, -0.008], [0.125, 0.034, 0.038, -0.004]], 8)]}
	for side: String in ["Left", "Right"]:
		for l: String in limbs:
			var parts := []; var mid: Array = MID[l] if side == "Left" else [-MID[l][0], MID[l][1], MID[l][2]]
			for pts: Array in limbs[l]: parts.append(_hull("p%d" % parts.size(), mid, pts if side == "Left" else _flip(pts)))
			out.append({"bone": side + l, "parts": parts})
	return out
