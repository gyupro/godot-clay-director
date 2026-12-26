extends RefCounted
## The grey jointed mannequin of the older films ("robot" of cube_figure.gd): broad flat planes with soft edges, darker balls in the joints, fingers in segments. All of it comes from the numbers below, metres on the body
## in its T-pose, looking along +Z, for the engine's 1.75 m rig; each part rides one bone.   License: AGPL-3.0-or-later (godot_clay).
const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")
const Looks := preload("res://addons/godot_clay/motion3/figure/looks.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Y := Vector3.UP
const X := Vector3.RIGHT
## A mass cut out of an egg by planes. planes: [the way it looks, a point on it]; one that looks sideways counts for both sides. egg: [half sizes, half height below the middle] or none; edge: how sharp the edges are; wide: more points toward the far ends of a broad one.
const HEAD := {"mid": [0.0, 1.6885, 0.0], "egg": [[0.0893, 0.1216, 0.1206], 0.38], "edge": 80, "planes": [[[0, 0.03, 1], [0.0, 1.6505, 0.114]], [[0.72, -0.1, 0.69], [0.019, 1.641, 0.114]], [[1, -0.03, -0.12], [0.076, 1.6885, 0.019]], [[0, -1, -0.22], [0.0, 1.5678, 0.1045]], [[0.8, -0.6, 0.06], [0.0703, 1.6125, 0.0]], [[0, -0.75, -0.66], [0.0, 1.6144, -0.0741]], [[0, 0.6, 0.8], [0.0, 1.7616, 0.0893]], [[0.66, 0.52, 0.5], [0.0589, 1.7588, 0.0589]]]}
const CHEST := {"mid": [0, 1.4, 0.0], "edge": 45, "wide": 1.9, "planes": [[[0.04, 0.66, 0.75], [0, 1.385, 0.165]], [[0.3, -0.13, 0.94], [0, 1.385, 0.165]], [[0.647, -0.138, 0.749], [0.213, 1.492, 0.06]], [[0.12, -0.98, -0.1], [0, 1.242, 0.12]], [[0.6, -0.8, 0.05], [0.09, 1.264, 0]], [[0.88, -0.47, 0.04], [0.217, 1.492, 0]], [[0, -0.06, -1], [0, 1.4, -0.132]], [[0.66, 0, -0.75], [0.11, 1.4, -0.12]], [[0.3, 0.88, -0.4], [0, 1.53, -0.08]], [[1, 0.25, 0.2], [0.206, 1.47, -0.01]]]}
const BELLY := {"mid": [0, 1.165, 0.012], "edge": 26, "planes": [[[0, 0.1, 1], [0, 1.16, 0.124]], [[0.62, 0, 0.78], [0.07, 1.16, 0.112]], [[1, 0.1, 0.1], [0.122, 1.16, 0.0]], [[0.6, 0, -0.8], [0.08, 1.16, -0.082]], [[0, 0, -1], [0, 1.16, -0.1]], [[0, 1, 0.25], [0, 1.212, 0.1]], [[0, -1, 0.2], [0, 1.112, 0.1]]]}
const PELVIS := {"mid": [0, 0.99, 0.0], "egg": [[0.17, 0.1, 0.13], 0.098], "edge": 26, "planes": [[[0, 0.05, 1], [0, 1.03, 0.112]], [[0.6, -0.1, 0.78], [0.075, 1.03, 0.104]], [[1, 0.1, 0], [0.142, 1.03, 0]], [[0.6, 0, -0.8], [0.09, 1.02, -0.092]], [[0, 0, -1], [0, 1.0, -0.11]], [[0.72, -0.69, 0], [0.112, 0.97, 0]], [[0, -0.55, 0.83], [0, 0.95, 0.092]], [[0, -0.6, -0.8], [0, 0.94, -0.1]], [[0, 1, 0.1], [0, 1.052, 0.1]]]}
## Limbs: rows of [place along the bone, half width, half depth, shift forward, how square (2 round, 6 a box with soft edges)]. Arms lie along x (width is up and down), legs stand along y.
const UPPER_ARM := [[0.186, 0.018, 0.018], [0.19, 0.0369, 0.036], [0.23, 0.0531, 0.0513], [0.31, 0.0423, 0.0441], [0.37, 0.0441, 0.0477], [0.4, 0.0468, 0.0504], [0.41, 0.0414, 0.045], [0.414, 0.018, 0.018]]
const FORE_ARM := [[0.445, 0.016, 0.0164], [0.449, 0.0384, 0.0426], [0.485, 0.0464, 0.0517], [0.56, 0.0368, 0.041], [0.62, 0.0304, 0.0336], [0.672, 0.036, 0.041], [0.686, 0.0312, 0.0361], [0.69, 0.012, 0.0123]]
const PALM := [[0.724, 0.011, 0.0172], [0.73, 0.023, 0.0361], [0.76, 0.0276, 0.0447], [0.795, 0.0267, 0.0464], [0.812, 0.0221, 0.0439], [0.817, 0.0092, 0.0258]]
const THIGH := [[0.566, 0.02, 0.022], [0.571, 0.052, 0.058], [0.6, 0.064, 0.071], [0.67, 0.065, 0.074], [0.77, 0.081, 0.09, 0.002], [0.88, 0.088, 0.098], [0.95, 0.079, 0.088], [0.97, 0.056, 0.062], [0.974, 0.02, 0.02]]
const SHIN := [[0.112, 0.012, 0.015], [0.116, 0.034, 0.04], [0.14, 0.039, 0.046], [0.2, 0.039, 0.047, -0.004], [0.3, 0.051, 0.06, -0.01], [0.4, 0.061, 0.071, -0.01], [0.48, 0.056, 0.061], [0.498, 0.046, 0.05], [0.502, 0.02, 0.02]]
const FOOT := [[-0.094, 0.012, 0.014, 0.0], [-0.087, 0.031, 0.031, -0.003], [-0.04, 0.037, 0.041, 0.007], [0.01, 0.04, 0.037, 0.003], [0.076, 0.046, 0.024, -0.01], [0.08, 0.03, 0.012, -0.012]]
const TOES := [[0.084, 0.03, 0.012], [0.088, 0.046, 0.02], [0.13, 0.044, 0.018], [0.162, 0.034, 0.014], [0.17, 0.016, 0.008]]
## Where things to wear find each joint: [corner, size].
const BOXES := {"Head": [[-0.0792, 1.5643, -0.1001], [0.1584, 0.245, 0.2069]], "Neck": [[-0.05, 1.4656, -0.0815], [0.1, 0.1612, 0.1211]], "Spine2": [[-0.1482, 1.2785, -0.1147], [0.2964, 0.2286, 0.2265]], "Spine1": [[-0.092, 1.1735, -0.0688], [0.184, 0.15, 0.15]], "Spine": [[-0.108, 1.1096, -0.0691], [0.216, 0.11, 0.18]],
	"Hips": [[-0.1347, 0.9127, -0.0835], [0.2693, 0.192, 0.19]], "LeftShoulder": [[0.0244, 1.447, -0.1101], [0.1706, 0.0698, 0.1361]], "LeftArm": [[0.1196, 1.3946, -0.1015], [0.2924, 0.092, 0.092]], "LeftForeArm": [[0.398, 1.3966, -0.1006], [0.2933, 0.088, 0.0902]], "LeftHand": [[0.6893, 1.3717, -0.1044], [0.2179, 0.0909, 0.1289]],
	"LeftUpLeg": [[0.002, 0.5662, -0.0857], [0.1601, 0.464, 0.1791]], "LeftLeg": [[0.0276, 0.1153, -0.0791], [0.1089, 0.4612, 0.1385]], "LeftFoot": [[0.0361, -0.0029, -0.0899], [0.092, 0.1202, 0.258]]}

static func _v(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
static func boxes(k: float) -> Dictionary:
	var out := {}
	for j: String in BOXES:
		var b := AABB(_v(BOXES[j][0]) * k, _v(BOXES[j][1]) * k); out[j] = b
		if j.begins_with("Left"): out[j.replace("Left", "Right")] = AABB(Vector3(-b.end.x, b.position.y, b.position.z), b.size)
	return out

# ------------------------------------------------------------------ solids
static var _ball := {}                # level -> [directions, corners of the triangles]
## A ball of even triangles.
static func _sphere(level: int) -> Array:
	if _ball.has(level): return _ball[level]
	var t := (1.0 + sqrt(5.0)) / 2.0; var v := PackedVector3Array(); var f := PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	for p: Array in [[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t], [0, -1, -t], [0, 1, -t], [t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]]: v.append(_v(p).normalized())
	for step in level:
		var g := PackedInt32Array(); var mid := {}
		for i in range(0, f.size(), 3):
			var m := []
			for e in 3:
				var a := f[i + e]; var b := f[i + (e + 1) % 3]; var key := mini(a, b) * 100000 + maxi(a, b)
				if not mid.has(key): mid[key] = v.size(); v.append((v[a] + v[b]).normalized())
				m.append(mid[key])
			g.append_array([f[i], m[0], m[2], f[i + 1], m[1], m[0], f[i + 2], m[2], m[1], m[0], m[1], m[2]])
		f = g
	_ball[level] = [v, f]; return _ball[level]
static var _made := {}
## The mass: in every direction as far as the planes let it, their edges rounded; how it faces comes from the same sum.
static func mass(m: Dictionary, k: float, level := 5) -> G.Geo:
	var key := "%d %.4f" % [m.hash(), k]
	if not _made.has(key): _made[key] = _mass(m, k, level)
	var g := G.Geo.new(); g.pos = _made[key].pos.duplicate(); g.nor = _made[key].nor.duplicate(); return g
static func _mass(m: Dictionary, k: float, level: int) -> G.Geo:
	var c := _v(m.mid); var ns := []; var e: float = m.edge; var egg: Array = m.get("egg", []); var ball := _sphere(level); var wide: float = m.get("wide", 1.0); var at := PackedVector3Array(); var face := PackedVector3Array()
	for p: Array in m.planes:
		for side: float in ([1.0, -1.0] if p[0][0] != 0 else [1.0]): var n := Vector3(p[0][0] * side, p[0][1], p[0][2]).normalized(); ns.append(n / maxf(n.dot(Vector3(p[1][0] * side, p[1][1], p[1][2]) - c), 0.004))
	var up := _v(egg[0]) if egg.size() else Vector3.ONE; var low := Vector3(up.x, egg[1], up.z) if egg.size() else up
	for way: Vector3 in ball[0]:
		var d := Vector3(way.x * wide, way.y, way.z).normalized(); var h := up if d.y >= 0 else low; var o := d / h if egg.size() else Vector3.ZERO; var far := o.length(); var most := far
		for n: Vector3 in ns: most = maxf(most, n.dot(d))
		var sum := pow(far / most, e); var out := o / h * pow(far / most, e - 2.0) / most
		for n: Vector3 in ns:
			var t := n.dot(d) / most
			if t > 0.5: var q := pow(t, e - 1.0); sum += q * t; out += n * q
		at.append((c + d / (most * pow(sum, 1.0 / e))) * k); face.append(out.normalized())
	var g := G.Geo.new(); var corners: PackedInt32Array = ball[1]; var pos := PackedVector3Array(); var nor := PackedVector3Array(); pos.resize(corners.size()); nor.resize(corners.size())
	for i in corners.size(): var c0 := corners[i]; pos[i] = at[c0]; nor[i] = face[c0]
	g.pos = pos; g.nor = nor; return Looks._tidy(g)

## A smooth shell along a -> b through rows of [share of the way, half width (along `side`), half depth, shift forward, squareness], drawn as curves.
const AROUND := 40
static func shell(a: Vector3, b: Vector3, rows: Array, side := X, k := 1.0, square := 2.2) -> G.Geo:
	var axis := (b - a).normalized(); var u := (side - axis * side.dot(axis)).normalized(); var f := axis.cross(u); if f.dot(Vector3.BACK) < -0.01 or absf(f.z) < 0.01 and f.y < 0: f = -f
	var fine := []; var n := rows.size()
	var lean := []          # how each number rises at each row: never past its neighbours
	for i in n: lean.append(range(1, 5).map(func(c: int) -> float: return _lean(rows, i, c, square)))
	for i in n - 1:
		var long: float = rows[i + 1][0] - rows[i][0]; var steps := maxi(2, ceili(absf(long) * a.distance_to(b) / (0.009 * k)))
		for s in steps:
			var t := s / float(steps); var r := [lerpf(rows[i][0], rows[i + 1][0], t)]; var t2 := t * t; var t3 := t2 * t
			for c in range(1, 5): r.append((2 * t3 - 3 * t2 + 1) * _cell(rows, i, c, square) + (t3 - 2 * t2 + t) * long * lean[i][c - 1] + (3 * t2 - 2 * t3) * _cell(rows, i + 1, c, square) + (t3 - t2) * long * lean[i + 1][c - 1])
			fine.append(r)
	fine.append(range(5).map(func(c: int) -> float: return _cell(rows, n - 1, c, square)))
	var grid := []
	for r: Array in fine:
		var ring := []; var c: Vector3 = a.lerp(b, r[0]) + f * r[3] * k; var e: float = maxf(1.2, r[4])
		for i in AROUND: var t := TAU * i / AROUND; var x := cos(t); var y := sin(t); var by := pow(pow(absf(x), e) + pow(absf(y), e), -1.0 / e); ring.append(c + u * x * by * maxf(r[1], 0.0005) * k + f * y * by * maxf(r[2], 0.0005) * k)
		grid.append(ring)
	var g := G.Geo.new(); var m := grid.size(); var nor := []
	for j in m:
		var row := []; var mid := Vector3.ZERO
		for p: Vector3 in grid[j]: mid += p / AROUND
		for i in AROUND: var du: Vector3 = grid[j][(i + 1) % AROUND] - grid[j][(i + AROUND - 1) % AROUND]; var dv: Vector3 = grid[mini(j + 1, m - 1)][i] - grid[maxi(j - 1, 0)][i]; var v := du.cross(dv).normalized(); row.append(v if v.dot(grid[j][i] - mid) >= 0 else -v)
		nor.append(row)
	for j in m - 1: for i in AROUND: var i2 := (i + 1) % AROUND; for q: Array in [[j, i], [j, i2], [j + 1, i2], [j, i], [j + 1, i2], [j + 1, i]]: g.pos.append(grid[q[0]][q[1]]); g.nor.append(nor[q[0]][q[1]])
	for end in 2:
		var ring: Array = grid[0 if end == 0 else m - 1]; var mid := Vector3.ZERO; var out := axis * (-1.0 if end == 0 else 1.0)
		for p: Vector3 in ring: mid += p / AROUND
		for i in AROUND: for p: Vector3 in [mid, ring[i], ring[(i + 1) % AROUND]]: g.pos.append(p); g.nor.append(out)
	return Looks._tidy(g)
static func _cell(rows: Array, i: int, c: int, square: float) -> float: var row: Array = rows[clampi(i, 0, rows.size() - 1)]; return float(row[c]) if row.size() > c else square if c == 4 else 0.0
static func _lean(rows: Array, i: int, c: int, square: float) -> float:
	if i == 0 or i == rows.size() - 1: return 0.0
	var a: float = (_cell(rows, i, c, square) - _cell(rows, i - 1, c, square)) / (rows[i][0] - rows[i - 1][0]); var b: float = (_cell(rows, i + 1, c, square) - _cell(rows, i, c, square)) / (rows[i + 1][0] - rows[i][0]); return 0.0 if a * b <= 0 else 2.0 * a * b / (a + b)
## A limb of the tables: rows counted in metres along x or y.
static func _limb(rows: Array, from: Vector3, way: Vector3, side: Vector3, k: float, square: float) -> G.Geo:
	var lo: float = rows[0][0]; var hi: float = rows[-1][0]; return shell((from + way * lo) * k, (from + way * hi) * k, rows.map(func(r: Array) -> Array: return [(r[0] - lo) / (hi - lo)] + r.slice(1)), side, k, square)

# ------------------------------------------------------------------ the body
static func parts(sk: Sk, k: float) -> Array:
	var out := []; var at := func(n: String) -> Vector3: return sk.rest_world_pos[sk.at(n)]
	var add := func(bone: String, joint: String, geo: G.Geo, tone := "body") -> void:
		var b := sk.at(bone); var bones := PackedInt32Array(); bones.resize(geo.pos.size() / 3); bones.fill(b); out.append({"geo": geo, "bones": bones, "tone": tone, "hand": [], "joint": joint, "ink": PackedVector3Array(), "list": [{"bone": b}], "edge": 1.0, "double": false})
	var ball := func(bone: String, joint: String, c: Vector3, s: Vector3, tone := "dark") -> void: add.call(bone, joint, Looks._moved(G.to_non_indexed(G.sphere(1.0, 32, 20)), Transform3D(Basis.from_scale(s * k), c)), tone)
	add.call("Head", "Head", mass(HEAD, k)); add.call("Spine2", "Spine2", mass(CHEST, k)); add.call("Spine", "Spine", mass(BELLY, k)); add.call("Hips", "Hips", mass(PELVIS, k))
	var neck: Vector3 = at.call("Neck"); var head: Vector3 = at.call("Head"); add.call("Neck", "Neck", shell(neck - Y * 0.02 * k, head + Y * 0.02 * k, [[0, 0.044, 0.044], [0.4, 0.055, 0.055], [0.75, 0.047, 0.049], [1, 0.038, 0.042]], X, k), "dark")
	add.call("Spine2", "Spine2", shell(Vector3(0, 1.46, -0.02) * k, Vector3(0, 1.527, -0.034) * k, [[0, 0.1, 0.09], [0.5, 0.082, 0.077], [0.94, 0.063, 0.063], [1, 0.054, 0.054]], X, k, 2.0))          # the root of the neck
	ball.call("Spine1", "Spine1", Vector3(0, 1.236, 0.006) * k, Vector3(0.104, 0.062, 0.093)); ball.call("Hips", "Hips", Vector3(0, 1.082, 0.008) * k, Vector3(0.121, 0.056, 0.105))
	for side: String in ["Left", "Right"]:
		var x := X if side == "Left" else Vector3.LEFT; var arm: Vector3 = at.call(side + "Arm"); var elbow: Vector3 = at.call(side + "ForeArm"); var wrist: Vector3 = at.call(side + "Hand"); var hip: Vector3 = at.call(side + "UpLeg"); var knee: Vector3 = at.call(side + "Leg"); var ankle: Vector3 = at.call(side + "Foot")
		var line := Vector3(0, arm.y / k, arm.z / k); var leg := Vector3(hip.x / k, 0, 0)
		ball.call(side + "Arm", side + "Arm", arm + Vector3(x.x * 0.022, 0.008, 0) * k, Vector3(0.054, 0.052, 0.052)); add.call(side + "Arm", side + "Arm", _limb(UPPER_ARM, line, x, Y, k, 5.0))
		ball.call(side + "ForeArm", side + "ForeArm", elbow, Vector3(0.042, 0.044, 0.046)); add.call(side + "ForeArm", side + "ForeArm", _limb(FORE_ARM, line, x, Y, k, 5.0))
		ball.call(side + "Hand", side + "Hand", wrist, Vector3(0.034, 0.033, 0.036)); add.call(side + "Hand", side + "Hand", _limb(PALM, line + Vector3(0, -0.002, 0.003), x, Y, k, 4.0))
		for f: Array in [["Index", 0.0118], ["Middle", 0.0123], ["Ring", 0.0118], ["Pinky", 0.0106], ["Thumb", 0.0136]]:
			for j in 3:
				var a: Vector3 = at.call("%sHand%s%d" % [side, f[0], j + 1]); var b: Vector3 = at.call("%sHand%s%d" % [side, f[0], j + 2]); var r: float = f[1] * [1.0, 0.95, 0.88][j]; var bone: String = "%sHand%s%d" % [side, f[0], j + 1]; var d := (b - a).normalized() * r * k
				ball.call(bone, side + "Hand", a, Vector3.ONE * r * 0.93); add.call(bone, side + "Hand", shell(a + d * 0.2, b - d * (0.2 if j < 2 else -0.5), [[0, r * 0.5, r * 0.5], [0.08, r * 0.92, r * 0.92], [0.4, r * 1.04, r * 1.04], [0.85, r * 0.9, r * 0.9], [1, r * 0.4, r * 0.4]], Y, k, 2.4))
		ball.call(side + "UpLeg", side + "UpLeg", hip + Vector3(x.x * 0.012, 0, 0) * k, Vector3(0.072, 0.07, 0.078)); add.call(side + "UpLeg", side + "UpLeg", _limb(THIGH, leg, Y, X, k, 3.0))
		ball.call(side + "Leg", side + "Leg", knee + Vector3(0, 0, 0.004) * k, Vector3(0.05, 0.052, 0.056)); add.call(side + "Leg", side + "Leg", _limb(SHIN, leg, Y, X, k, 3.2))
		ball.call(side + "Foot", side + "Foot", ankle, Vector3(0.036, 0.036, 0.04)); add.call(side + "Foot", side + "Foot", _limb(FOOT, leg + Vector3(0, 0.036, 0), Vector3.BACK, X, k, 2.8)); add.call(side + "ToeBase", side + "Foot", _limb(TOES, leg + Vector3(0, 0.02, 0), Vector3.BACK, X, k, 3.0))
	return out
