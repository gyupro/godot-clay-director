extends RefCounted
## The jointed doll of the first films has broad flat planes with soft edges. These are plates worn over the kit's smooth robot, one or two on each bone: `wear` of an actor.   License: AGPL-3.0-or-later (godot_clay).
## Numbers are metres on the body in its T-pose, looking along +Z.
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const SKIN := "#d8d3cb"
const MID := {"Head": [0, 1.687, 0.003], "Spine2": [0, 1.393, -0.001], "Spine": [0, 1.165, 0.021], "Hips": [0, 1.009, 0.012], "Shoulder": [0.11, 1.482, -0.042], "Arm": [0.266, 1.441, -0.055], "ForeArm": [0.545, 1.441, -0.055], "Hand": [0.798, 1.417, -0.04], "UpLeg": [0.082, 0.798, 0.004], "Leg": [0.082, 0.346, -0.01]}          # the middles the kit hangs things on
## A mass cut by planes: each row a plane, [the way it looks, a point of it]; one with a sideways part counts for both sides. `egg`: [middle, half sizes up to the top, half height below], or none.
const HEAD := {"from": 1.562, "to": 1.808, "axis": [0.0, 0.0], "soft": 28.0, "egg": [[0, 1.682, 0.0], [0.105, 0.128, 0.128], 0.4], "planes": [[[0, 0.05, 1], [0, 1.65, 0.117]], [[0.74, -0.16, 0.65], [0.034, 1.61, 0.117]], [[1, -0.05, -0.04], [0.079, 1.69, 0]], [[0, -1, -0.2], [0, 1.564, 0.11]], [[0.8, -0.6, 0.1], [0.074, 1.61, 0]], [[0, -0.75, -0.66], [0, 1.615, -0.075]], [[0, 0.12, -1], [0, 1.69, -0.104]], [[0, 0.62, 0.78], [0, 1.765, 0.092]]]}
const CHEST := {"from": 1.256, "to": 1.52, "axis": [0.03, -0.035], "planes": [[[0.1, 0.74, 0.66], [0, 1.4, 0.18]], [[0.46, -0.12, 0.88], [0, 1.4, 0.18]], [[0.16, 0.98, 0.05], [0.06, 1.508, -0.03]], [[0.9, -0.16, 0.42], [0.128, 1.36, 0.108]], [[0.25, -0.96, -0.12], [0, 1.256, 0.13]], [[0.88, -0.47, 0.04], [0.15, 1.35, 0]], [[0, -0.06, -1], [0, 1.4, -0.132]], [[0.66, 0, -0.75], [0.11, 1.4, -0.12]], [[0.2, 0.86, -0.46], [0, 1.514, -0.09]], [[1, 0.1, 0.1], [0.226, 1.47, -0.03]]]}
const BELLY := {"from": 1.09, "to": 1.246, "axis": [0.012, 0.012], "planes": [[[0, 0.1, 1], [0, 1.16, 0.128]], [[0.62, 0, 0.78], [0.07, 1.16, 0.116]], [[1, 0.1, 0.1], [0.126, 1.16, 0.0]], [[0.6, 0, -0.8], [0.08, 1.16, -0.082]], [[0, 0, -1], [0, 1.16, -0.1]], [[0, 0.75, 0.66], [0, 1.226, 0.104]], [[0, -0.75, 0.66], [0, 1.108, 0.11]], [[0.75, 0.66, 0], [0.104, 1.226, 0]], [[0.75, -0.66, 0], [0.106, 1.108, 0]], [[0, -0.7, -0.7], [0, 1.105, -0.085]], [[0, 0.7, -0.7], [0, 1.23, -0.085]]]}
const PELVIS := {"from": 0.875, "to": 1.094, "axis": [0.0, 0.0], "planes": [[[0, 0.05, 1], [0, 1.03, 0.116]], [[0.6, -0.1, 0.78], [0.075, 1.03, 0.108]], [[1, 0.1, 0], [0.142, 1.03, 0]], [[0.6, 0, -0.8], [0.09, 1.02, -0.092]], [[0, 0, -1], [0, 1.0, -0.11]], [[0.72, -0.69, 0], [0.114, 0.97, 0]], [[0, -0.55, 0.83], [0, 0.95, 0.096]], [[0, -0.6, -0.8], [0, 0.94, -0.1]], [[0.6, 0.8, 0], [0.12, 1.08, 0]], [[0, 0.8, 0.6], [0, 1.08, 0.094]], [[0, 0.8, -0.6], [0, 1.08, -0.094]]]}
const SOFT := 20.0          # how sharp the edges are
const POINTS := 24

## The cut through a mass at a height: how far it reaches from its middle line, all round.
static func _cut(m: Dictionary, y: float) -> Array:
	var z0: float = lerpf(m.axis[0], m.axis[1], (y - m.from) / (m.to - m.from)); var out := []; var k: float = m.get("soft", SOFT)
	for i in POINTS:
		var d := Vector2(sin(TAU * i / POINTS), cos(TAU * i / POINTS)); var sum := 0.0
		for p: Array in m.planes: for side: float in ([1.0, -1.0] if p[0][0] != 0 else [1.0]):
			var n := Vector3(p[0][0] * side, p[0][1], p[0][2]).normalized(); var room := n.dot(Vector3(p[1][0] * side, p[1][1], p[1][2]) - Vector3(0, y, z0)); var way := n.x * d.x + n.z * d.y; if way > 0: sum += pow(way / maxf(room, 0.004), k)
		if m.has("egg"):
			var c: Array = m.egg[0]; var h: Array = m.egg[1]; var up: float = (y - c[1]) / (h[1] if y > c[1] else m.egg[2]); var room := sqrt(maxf(1.0 - up * up, 0.002)); var a := Vector2(d.x / h[0], d.y / h[2]); var o := Vector2(0, (z0 - c[2]) / h[2]); var b := a.dot(o); sum += pow(1.0 / ((-b + sqrt(maxf(b * b - a.length_squared() * (o.length_squared() - room * room), 1e-6))) / a.length_squared()), k)
		var r := pow(sum, -1.0 / k); out.append([d.x * r, z0 + d.y * r])
	return out
static func _mass(id: String, bone: String, m: Dictionary) -> Dictionary:
	var rows := []; for i in 12: var u := 0.5 - 0.5 * cos(PI * (i + 0.35) / 11.7); rows.append([lerpf(m.from, m.to, u), _cut(m, lerpf(m.from, m.to, u))])
	return _loft(id, 1, MID[bone], rows)
## A corner post: n flat sides whose edges are soft.
static func _post(ry: float, rz: float, n: int, dy := 0.0, dz := 0.0, turn := 0.5) -> Array:
	return range(POINTS).map(func(i: int) -> Array:
		var a := TAU * i / POINTS; var sum := 0.0
		for j in n: var c := cos(a - TAU * (j + turn) / n); if c > 0: sum += pow(c, SOFT)
		var r := pow(sum, -1.0 / SOFT) * (0.72 if n == 4 else 1.06); return [dy + cos(a) * r * ry, dz + sin(a) * r * rz])
## A loft through rows of [place along the axis, outline]. axis 1: upright, outlines [x, z]; axis 0: along x, outlines [y, z]. side -1 is its mirror picture.
static func _loft(id: String, axis: int, mid: Array, rows: Array, side := 1) -> Dictionary:
	var lo := Vector2.INF; var hi := -Vector2.INF
	for w: Array in rows: for p: Array in w[1]: lo = lo.min(Vector2(p[0], p[1])); hi = hi.max(Vector2(p[0], p[1]))
	var c := (lo + hi) / 2.0; var s := hi - lo; var a: float = rows[0][0]; var b: float = rows[-1][0]; var u := (1.0 if axis == 1 else -1.0) * side
	var at := Vector3(c.x * side, (a + b) / 2.0, c.y) if axis == 1 else Vector3((a + b) / 2.0 * side, c.x, c.y)
	return {"id": id, "shape": "loft", "size": [s.x, b - a, s.y], "position": [at.x - mid[0] * side, at.y - mid[1], at.z - mid[2]], "rotation": [0, 0, 0] if axis == 1 else [0, 0, -90 * side], "color": SKIN, "sections": rows.map(func(w: Array) -> Dictionary: return {"y": (w[0] - a) / (b - a), "points": w[1].map(func(p: Array) -> Array: return [clampf((p[0] - c.x) / s.x * u, -0.5, 0.5), clampf((p[1] - c.y) / s.y, -0.5, 0.5)])})}
static func plates() -> Array:
	var out := []
	for h: Array in [["Head", HEAD], ["Spine2", CHEST], ["Spine", BELLY], ["Hips", PELVIS]]: out.append({"bone": h[0], "parts": [_mass("a", h[0], h[1])]})
	var tube := func(rows: Array, n: int, y: float, z: float) -> Array: return rows.map(func(w: Array) -> Array: return [w[0], _post(w[1], w[2], n, y, z + (w[3] if w.size() > 3 else 0.0))])
	var post := func(rows: Array, n: int, y: float, z: float) -> Array: return rows.map(func(w: Array) -> Array: return [w[0], _post(w[1] * 1.1, w[2] * 1.1, n, y, z, 0.0)])
	var limbs := {"Arm": [0, post.call([[0.186, 0.026, 0.026], [0.192, 0.042, 0.042], [0.23, 0.06, 0.058], [0.31, 0.049, 0.05], [0.37, 0.05, 0.054], [0.398, 0.052, 0.057], [0.41, 0.044, 0.049], [0.413, 0.034, 0.038]], 4, 1.441, -0.055)],
		"ForeArm": [0, post.call([[0.445, 0.04, 0.042], [0.45, 0.054, 0.056], [0.485, 0.067, 0.067], [0.56, 0.05, 0.052], [0.62, 0.039, 0.042], [0.672, 0.045, 0.05], [0.686, 0.036, 0.041], [0.689, 0.026, 0.03]], 4, 1.441, -0.055)],
		"UpLeg": [1, tube.call([[0.566, 0.044, 0.05], [0.585, 0.06, 0.066], [0.65, 0.068, 0.076], [0.77, 0.082, 0.09, 0.002], [0.88, 0.09, 0.098], [0.95, 0.08, 0.088], [0.972, 0.056, 0.062]], 8, 0.082, 0.004)], "Leg": [1, tube.call([[0.11, 0.028, 0.032], [0.125, 0.038, 0.044], [0.2, 0.04, 0.047, -0.004], [0.3, 0.052, 0.06, -0.01], [0.4, 0.063, 0.072, -0.01], [0.48, 0.058, 0.062], [0.502, 0.042, 0.046]], 6, 0.082, 0.0)],
		"Hand": [0, [[0.724, 0.015, 0.03], [0.731, 0.026, 0.044], [0.76, 0.031, 0.052], [0.795, 0.03, 0.054], [0.812, 0.024, 0.05], [0.817, 0.014, 0.04]].map(func(w: Array) -> Array: return [w[0], _post(w[1] * 1.3, w[2] * 1.12, 6, 1.439, -0.052)])]}
	for side: int in [1, -1]: for l: String in limbs: out.append({"bone": ("Left" if side == 1 else "Right") + l, "parts": [_loft("p", limbs[l][0], MID[l], limbs[l][1], side)]})
	# thick fingers, a barrel on each bone
	var sk = Rigs.skeleton_at("x-bot-tpose", 1.0)
	for side: String in ["Left", "Right"]: for f: Array in [["Index", 0.0135], ["Middle", 0.0142], ["Ring", 0.0135], ["Pinky", 0.0122], ["Thumb", 0.0155]]: for j in 3:
		var a: Vector3 = sk.rest_world_pos[sk.at("%sHand%s%d" % [side, f[0], j + 1])]; var b: Vector3 = sk.rest_world_pos[sk.at("%sHand%s%d" % [side, f[0], j + 2])]; var r: float = f[1] * [1.0, 0.95, 0.88][j]; var d := b - a; var e := Basis(Quaternion(Vector3.UP, d.normalized())).get_euler(EULER_ORDER_XYZ) * 180.0 / PI; var m := (a + b) / 2.0 + d * (0.0 if j < 2 else 0.08)
		out.append({"bone": "%sHand%s%d" % [side, f[0], j + 1], "parts": [{"id": "f", "shape": "lathe", "size": [r * 2, d.length() * (0.94 if j < 2 else 1.1), r * 2], "position": [m.x, m.y, m.z], "rotation": [e.x, e.y, e.z], "color": SKIN, "profile": [[0, 0], [0.55, 0.01], [0.86, 0.1], [1, 0.3], [0.97, 0.66], [0.82, 0.9], [0.5, 0.99], [0, 1]]}]})
	return out
