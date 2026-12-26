extends RefCounted
## The mannequin as this film shows it from near: a broad chest, belly and hips like cups with the dark balls between them, clogs round the ankles. Smooth skins through rows of numbers (metres on the
## body in its T-pose, looking along +Z, 1.75 m tall); each rides one bone. Takes the place of the kit's figure as that enters the tree.   License: AGPL-3.0-or-later (godot_clay).
const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")
const Looks := preload("res://addons/godot_clay/motion3/figure/looks.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const RigModel := preload("res://addons/godot_clay/motion3/rig_model.gd")
const Mannequin := preload("res://demo/cozy/kit/mannequin.gd")
const COLOURS := {"body": Color("#d2ced0"), "dark": Color("#8e8d8b"), "ink": Color("#2a2b2e"), "roughness": 0.55}
const AROUND := 48
## Rows: [place along the axis, half width, half depth, middle sideways, middle in depth, squareness 2 round .. 6 a box, how much the two sides rise, how much the outer side rises, how much the front rises].
## Trunk and legs stand along y, arms lie along x (width is up and down), feet lie along z (depth is up and down).
const HEAD := {"mid": [0.0, 1.6885, 0.0], "egg": [[0.0893, 0.1216, 0.1206], 0.38], "edge": 60, "planes": [[[0, 0.03, 1], [0.0, 1.6505, 0.113]], [[0.78, -0.06, 0.62], [0.037, 1.66, 0.109]], [[1, -0.08, -0.12], [0.0755, 1.70, 0.019]], [[0, -1, -0.22], [0.0, 1.5678, 0.1045]], [[0.92, -0.39, 0.06], [0.066, 1.625, 0.0]], [[0, -0.75, -0.66], [0.0, 1.6144, -0.0741]], [[0, 0.6, 0.8], [0.0, 1.7616, 0.0893]], [[0.66, 0.52, 0.5], [0.0589, 1.7588, 0.0589]]]}
const CHEST := [[1.236, 0.0, 0.0, 0, 0.0, 2.2, 0, 0, 0], [1.237, 0.06, 0.055, 0, 0.012, 2.2, 0.015, 0, 0.0], [1.252, 0.11, 0.097, 0, 0.012, 2.4, 0.04, 0, 0], [1.29, 0.137, 0.115, 0, 0.012, 2.6, 0.045, 0, 0], [1.35, 0.156, 0.126, 0, 0.01, 2.8, 0.035, 0, 0], [1.4, 0.169, 0.128, 0, 0.006, 2.9, 0.025, 0, 0], [1.445, 0.188, 0.118, 0, -0.002, 3, 0.01, 0, -0.005], [1.482, 0.215, 0.094, 0, -0.016, 3, 0, 0, -0.01], [1.5, 0.211, 0.082, 0, -0.022, 2.9, -0.008, 0, -0.012], [1.522, 0.165, 0.07, 0, -0.027, 2.6, -0.014, 0, -0.012], [1.538, 0.085, 0.056, 0, -0.03, 2.3, -0.006, 0, -0.01], [1.54, 0.0, 0.0, 0, -0.03, 2, 0, 0, 0]]
const BELLY := [[1.1, 0.0, 0.0, 0, 0.01, 2.3, 0, 0, 0], [1.1, 0.07, 0.065, 0, 0.01, 2.3, 0.02, 0, 0], [1.108, 0.1, 0.09, 0, 0.01, 2.4, 0.034, 0, 0], [1.13, 0.112, 0.1, 0, 0.01, 2.4, 0.034, 0, 0], [1.165, 0.115, 0.104, 0, 0.01, 2.4, 0.034, 0, 0], [1.2, 0.114, 0.103, 0, 0.01, 2.4, 0.036, 0, 0], [1.205, 0.108, 0.097, 0, 0.01, 2.4, 0.036, 0, 0], [1.19, 0.09, 0.08, 0, 0.01, 2.3, 0.03, 0, 0], [1.17, 0.0, 0.0, 0, 0.01, 2.3, 0, 0, 0]]
const PELVIS := [[0.928, 0.0, 0.0, 0, -0.004, 2.3, 0, 0, 0], [0.929, 0.05, 0.07, 0, -0.008, 2.3, 0.02, 0, 0.012], [0.938, 0.1, 0.104, 0, -0.012, 2.4, 0.075, 0, 0.028], [0.972, 0.142, 0.121, 0, -0.01, 2.5, 0.1, 0, 0.024], [1.025, 0.154, 0.117, 0, -0.002, 2.5, 0.09, 0, 0.006], [1.07, 0.149, 0.113, 0, 0.004, 2.5, 0.088, 0, 0], [1.077, 0.143, 0.107, 0, 0.004, 2.4, 0.09, 0, 0], [1.06, 0.126, 0.09, 0, 0.004, 2.4, 0.07, 0, 0], [1.045, 0.0, 0.0, 0, 0.004, 2.3, 0, 0, 0]]
const THIGH := [[0.562, 0.0, 0.0, 0.082, 0.004, 2.4, 0, 0, 0], [0.562, 0.04, 0.045, 0.082, 0.004, 2.4, 0, 0, 0], [0.572, 0.052, 0.06, 0.082, 0.004, 2.5, 0, 0, 0], [0.61, 0.056, 0.067, 0.084, 0.004, 2.6, 0, 0, 0], [0.68, 0.057, 0.07, 0.088, 0.005, 2.6, 0, 0, 0], [0.77, 0.066, 0.081, 0.096, 0.004, 2.6, 0, 0, 0], [0.86, 0.074, 0.092, 0.1, 0.002, 2.5, 0, 0.01, 0], [0.915, 0.073, 0.09, 0.099, 0, 2.4, 0, 0.03, 0], [0.95, 0.06, 0.075, 0.096, 0, 2.3, 0, 0.04, 0], [0.966, 0.033, 0.04, 0.094, 0, 2.2, 0, 0.03, 0], [0.968, 0.0, 0.0, 0.094, 0, 2.2, 0, 0, 0]]
const SHIN := [[0.125, 0.0, 0.0, 0.082, -0.026, 2.3, 0, 0, 0], [0.122, 0.028, 0.032, 0.082, -0.026, 2.3, 0, 0, 0], [0.114, 0.042, 0.047, 0.082, -0.026, 2.3, 0, 0, 0], [0.12, 0.047, 0.053, 0.082, -0.026, 2.3, 0, 0, 0], [0.145, 0.043, 0.049, 0.082, -0.026, 2.4, 0, 0, 0], [0.2, 0.035, 0.041, 0.082, -0.024, 2.5, 0, 0, 0], [0.275, 0.043, 0.05, 0.083, -0.022, 2.6, 0, 0, 0], [0.35, 0.06, 0.069, 0.086, -0.022, 2.6, 0, 0, 0], [0.42, 0.069, 0.079, 0.086, -0.018, 2.5, 0, 0, 0], [0.475, 0.058, 0.064, 0.082, -0.004, 2.4, 0, 0, 0], [0.5, 0.047, 0.05, 0.082, 0.002, 2.3, 0, 0, 0], [0.505, 0.03, 0.03, 0.082, 0.002, 2.3, 0, 0, 0], [0.495, 0.0, 0.0, 0.082, 0.002, 2.3, 0, 0, 0]]
const FOOT := [[-0.09, 0.0, 0.0, 0.082, 0.05, 2.4, 0, 0, 0], [-0.088, 0.02, 0.03, 0.082, 0.055, 2.4, 0, 0, 0], [-0.078, 0.03, 0.048, 0.082, 0.05, 2.5, 0, 0, 0], [-0.05, 0.036, 0.051, 0.082, 0.052, 2.5, 0, 0, 0], [-0.02, 0.04, 0.041, 0.082, 0.052, 2.5, 0, 0, 0], [0.012, 0.038, 0.028, 0.082, 0.046, 2.6, 0, 0, 0], [0.045, 0.041, 0.022, 0.082, 0.033, 2.6, 0, 0, 0], [0.078, 0.046, 0.02, 0.082, 0.021, 2.6, 0, 0, 0], [0.088, 0.046, 0.0185, 0.082, 0.0185, 2.6, 0, 0, 0], [0.089, 0.0, 0.0, 0.082, 0.0185, 2.6, 0, 0, 0]]
const TOES := [[0.076, 0.0, 0.0, 0.1, 0.018, 2.5, 0, 0, 0], [0.077, 0.028, 0.018, 0.101, 0.019, 2.5, 0, 0, 0], [0.11, 0.0275, 0.016, 0.1015, 0.016, 2.5, 0, 0, 0], [0.142, 0.022, 0.0125, 0.0965, 0.0125, 2.5, 0, 0, 0], [0.158, 0.013, 0.008, 0.089, 0.009, 2.4, 0, 0, 0], [0.161, 0.0, 0.0, 0.086, 0.008, 2.4, 0, 0, 0]]
const BIG_TOE := [[0.076, 0.0, 0.0, 0.053, 0.018, 2.5, 0, 0, 0], [0.077, 0.019, 0.018, 0.053, 0.019, 2.5, 0, 0, 0], [0.12, 0.0185, 0.017, 0.053, 0.017, 2.5, 0, 0, 0], [0.155, 0.016, 0.014, 0.0555, 0.0145, 2.4, 0, 0, 0], [0.17, 0.009, 0.009, 0.06, 0.012, 2.3, 0, 0, 0], [0.173, 0.0, 0.0, 0.062, 0.011, 2.3, 0, 0, 0]]
const UPPER_ARM := [[0.2, 0.0, 0.0, 1.4406, -0.0555, 2.3, 0, 0, 0], [0.188, 0.028, 0.03, 1.4406, -0.0555, 2.3, 0, -0.006, 0], [0.18, 0.043, 0.045, 1.4406, -0.0555, 2.3, 0, -0.016, 0], [0.188, 0.049, 0.05, 1.4406, -0.0555, 2.4, 0, -0.018, 0], [0.225, 0.05, 0.051, 1.4406, -0.0555, 2.5, 0, -0.012, 0], [0.285, 0.041, 0.044, 1.4406, -0.0555, 2.6, 0, 0, 0], [0.335, 0.039, 0.043, 1.4406, -0.0555, 2.6, 0, 0, 0], [0.385, 0.047, 0.051, 1.4406, -0.0555, 2.5, 0, 0, 0], [0.408, 0.048, 0.052, 1.4406, -0.0555, 2.4, 0, 0, 0], [0.414, 0.042, 0.046, 1.4406, -0.0555, 2.3, 0, 0, 0], [0.406, 0.0, 0.0, 1.4406, -0.0555, 2.3, 0, 0, 0]]
const FORE_ARM := [[0.455, 0.0, 0.0, 1.4406, -0.0555, 2.3, 0, 0, 0], [0.446, 0.038, 0.042, 1.4406, -0.0555, 2.3, 0, 0, 0], [0.452, 0.045, 0.049, 1.4406, -0.0555, 2.4, 0, 0, 0], [0.49, 0.043, 0.048, 1.4406, -0.0555, 2.6, 0, 0, 0], [0.56, 0.034, 0.039, 1.4406, -0.0555, 2.7, 0, 0, 0], [0.61, 0.03, 0.034, 1.4406, -0.0555, 2.6, 0, 0, 0], [0.655, 0.036, 0.041, 1.4406, -0.0555, 2.5, 0, 0, 0], [0.68, 0.036, 0.041, 1.4406, -0.0555, 2.4, 0, 0, 0], [0.69, 0.028, 0.032, 1.4406, -0.0555, 2.3, 0, 0, 0], [0.684, 0.0, 0.0, 1.4406, -0.0555, 2.3, 0, 0, 0]]
const PALM := [[0.727, 0.0, 0.0, 1.439, -0.0535, 2.4, 0, 0, 0], [0.724, 0.022, 0.03, 1.439, -0.0535, 2.4, 0, 0, 0], [0.732, 0.0265, 0.038, 1.439, -0.0535, 2.8, 0, 0, 0], [0.765, 0.027, 0.044, 1.439, -0.0525, 3, 0, 0, 0], [0.8, 0.0235, 0.0455, 1.4385, -0.0525, 3, 0, 0, 0], [0.813, 0.018, 0.042, 1.438, -0.0525, 2.8, 0, 0, 0], [0.816, 0.0, 0.0, 1.438, -0.0525, 2.6, 0, 0, 0]]
const FINGERS := [["Index", 0.0112], ["Middle", 0.0118], ["Ring", 0.0112], ["Pinky", 0.0102], ["Thumb", 0.013]]

## Changes the figure's two meshes as they enter the tree.
static func dress() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and DisplayServer.get_name() != "headless" and not tree.node_added.is_connected(_on_node): tree.node_added.connect(_on_node)
static func _on_node(n: Node) -> void:
	if n is MeshInstance3D and (n.name == "Figure_Surface" or n.name == "Figure_Joints"): var tone := "body" if n.name == "Figure_Surface" else "dark"; n.mesh = RigModel._array_mesh(parts().filter(func(p: Dictionary) -> bool: return p.tone == tone), COLOURS)

static var _made := []
static func parts() -> Array:
	if _made.size(): return _made
	var sk = Rigs.skeleton_at("x-bot-tpose", 1.0); var k: float = sk.rig_scale("hips"); var out := _made
	var add := func(bone: String, geo: G.Geo, tone := "body") -> void: var bones := PackedInt32Array(); bones.resize(geo.pos.size() / 3); bones.fill(sk.at(bone)); out.append({"geo": geo, "bones": bones, "tone": tone})
	var at := func(n: String) -> Vector3: return sk.rest_world_pos[sk.at(n)]
	var ball := func(bone: String, c: Vector3, s: Vector3, tone := "dark") -> void: add.call(bone, Looks._moved(G.to_non_indexed(G.sphere(1.0, 32, 20)), Transform3D(Basis.from_scale(s * k), c)), tone)
	add.call("Head", Looks._moved(Mannequin.mass(HEAD, k), Transform3D(Basis.from_scale(Vector3.ONE * 0.955), Vector3(0, 0.055, 0.002) * k))); add.call("Spine2", skin(CHEST, 1, k, 1, 0.005)); add.call("Spine", skin(BELLY, 1, k)); add.call("Hips", skin(PELVIS, 1, k))
	var neck: Vector3 = at.call("Neck"); var head: Vector3 = at.call("Head"); add.call("Neck", Mannequin.shell(neck - Vector3.UP * 0.02 * k, head + Vector3.UP * 0.02 * k, [[0, 0.044, 0.044], [0.4, 0.052, 0.052], [0.75, 0.047, 0.049], [1, 0.038, 0.042]], Vector3.RIGHT, k), "dark")
	ball.call("Spine1", Vector3(0, 1.232, 0.006) * k, Vector3(0.106, 0.064, 0.096)); ball.call("Hips", Vector3(0, 1.082, 0.006) * k, Vector3(0.147, 0.08, 0.11))
	for side: String in ["Left", "Right"]:
		var g := 1 if side == "Left" else -1; var x := Vector3(g, 0, 0)
		ball.call(side + "Arm", at.call(side + "Arm") + Vector3(g * 0.012, 0.01, 0) * k, Vector3(0.056, 0.052, 0.054)); add.call(side + "Arm", skin(UPPER_ARM, 0, k, g)); ball.call(side + "ForeArm", at.call(side + "ForeArm"), Vector3(0.036, 0.042, 0.046)); add.call(side + "ForeArm", skin(FORE_ARM, 0, k, g))
		ball.call(side + "Hand", at.call(side + "Hand"), Vector3(0.03, 0.03, 0.034)); add.call(side + "Hand", skin(PALM, 0, k, g))
		for f: Array in FINGERS:
			for j in 3:
				var a: Vector3 = at.call("%sHand%s%d" % [side, f[0], j + 1]); var b: Vector3 = at.call("%sHand%s%d" % [side, f[0], j + 2]); var r: float = f[1] * [1.0, 0.95, 0.88][j]; var bone: String = "%sHand%s%d" % [side, f[0], j + 1]; var d := (b - a).normalized() * r * k
				ball.call(bone, a, Vector3.ONE * r * 0.9); add.call(bone, Mannequin.shell(a + d * 0.25, b - d * (0.25 if j < 2 else -0.5), [[0, r * 0.5, r * 0.5], [0.08, r * 0.92, r * 0.92], [0.4, r * 1.04, r * 1.04], [0.85, r * 0.9, r * 0.9], [1, r * 0.4, r * 0.4]], Vector3.UP, k, 2.4))
		ball.call(side + "UpLeg", at.call(side + "UpLeg") + Vector3(g * 0.014, 0.004, 0.006) * k, Vector3(0.074, 0.07, 0.074)); add.call(side + "UpLeg", skin(THIGH, 1, k, g)); ball.call(side + "Leg", at.call(side + "Leg") + Vector3(0, 0, 0.004) * k, Vector3(0.049, 0.05, 0.056)); add.call(side + "Leg", skin(SHIN, 1, k, g))
		ball.call(side + "Foot", at.call(side + "Foot") + Vector3(0, 0.012, 0) * k, Vector3(0.039, 0.039, 0.042)); add.call(side + "Foot", skin(FOOT, 2, k, g)); add.call(side + "ToeBase", skin(TOES, 2, k, g)); add.call(side + "ToeBase", skin(BIG_TOE, 2, k, g))
	return out

## A smooth skin through the rows, along axis 0 x, 1 y or 2 z; side -1 mirrors it. crease: how deep a line runs down the middle of its front.
static func skin(rows: Array, axis: int, k: float, side := 1, crease := 0.0) -> G.Geo:
	var n := rows.size(); var way := [0.0]; var lean := []; var grid := []
	for i in n - 1: way.append(way[i] + maxf(1e-4, Vector3(rows[i + 1][0] - rows[i][0], rows[i + 1][1] - rows[i][1], rows[i + 1][2] - rows[i][2]).length()))
	for i in n:
		var row := []
		for c in 9:
			if i == 0 or i == n - 1: row.append(0.0); continue
			var a: float = (rows[i][c] - rows[i - 1][c]) / (way[i] - way[i - 1]); var b: float = (rows[i + 1][c] - rows[i][c]) / (way[i + 1] - way[i]); row.append(0.0 if a * b <= 0 else 2.0 * a * b / (a + b))
		lean.append(row)
	for i in n - 1:
		var long: float = way[i + 1] - way[i]; var steps := maxi(2, ceili(long / 0.007))
		for s in steps + (1 if i == n - 2 else 0):
			var t := s / float(steps); var t2 := t * t; var t3 := t2 * t; var r := []
			for c in 9: r.append((2 * t3 - 3 * t2 + 1) * rows[i][c] + (t3 - 2 * t2 + t) * long * lean[i][c] + (3 * t2 - 2 * t3) * rows[i + 1][c] + (t3 - t2) * long * lean[i + 1][c])
			var ring := []
			for q in AROUND:
				var x := cos(TAU * q / AROUND); var y := sin(TAU * q / AROUND); var by := pow(pow(absf(x), r[5]) + pow(absf(y), r[5]), -1.0 / r[5]); x *= by; y *= by
				var along: float = r[0] + r[6] * x * x + r[7] * x + r[8] * y; var u: float = r[3] + r[1] * x; var v: float = r[4] + r[2] * y
				if crease > 0.0 and y > 0.0: v -= crease * exp(-pow(u / 0.012, 2)) * smoothstep(1.28, 1.34, along) * smoothstep(1.47, 1.4, along)
				var p := Vector3(along, u, v) if axis == 0 else Vector3(u, along, v) if axis == 1 else Vector3(u, v, along); p.x *= side; ring.append(p * k)
			grid.append(ring)
	var m := grid.size(); var nor := []; var widest := 0; var most := 0.0; var g := G.Geo.new()
	for j in m:
		var d: float = grid[j][0].distance_to(grid[j][AROUND / 2]); var row := []
		if d > most: most = d; widest = j
		for i in AROUND: row.append((grid[j][(i + 1) % AROUND] - grid[j][(i + AROUND - 1) % AROUND] as Vector3).cross(grid[mini(j + 1, m - 1)][i] - grid[maxi(j - 1, 0)][i]).normalized())
		nor.append(row)
	var out: float = signf((nor[widest][0] as Vector3).dot(grid[widest][0] - grid[widest][AROUND / 2]))
	for j in m - 1: for i in AROUND: var i2 := (i + 1) % AROUND; for q: Array in [[j, i], [j, i2], [j + 1, i2], [j, i], [j + 1, i2], [j + 1, i]]: g.pos.append(grid[q[0]][q[1]]); g.nor.append(nor[q[0]][q[1]] * out)
	return Looks._tidy(g)
