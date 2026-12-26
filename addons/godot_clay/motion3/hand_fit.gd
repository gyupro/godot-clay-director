extends RefCounted
## Every finger of a measured hand by itself. A take is made with whole hands (flat, at rest, a fist and what lies between); this goes over it and turns the hand a few degrees and
## spreads and bends each finger until the rig's joints cover the picture places of the hand's 21 points. A hand that nobody read, or that is tiny in the picture, keeps what it had.
##   HandFit.new(sk, s, "r").run(out, n, points, cams) -> [mean error before, after] in palm lengths, frames used, the hand's size in the picture against ours
## The wrist follows too, sideways to the lens by at most FAR, the elbow staying on its side: limits and smoothing of the take leave it a little beside the picture's.
## out: {P, quats} of n frames, joints after joints, rig metres and local turns; points: per frame null or 21 [u, v] (1280 x 720); cams: per frame {pos, aim, mm, roll}; s: rig metres to world.
## License: AGPL-3.0-or-later (godot_clay)
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const FOUR := ["Index", "Middle", "Ring", "Pinky"]
const N := 23                                           # 0-2 the hand's turn, 3-4 its place and 5 its size in the picture, then spread, knuckle, middle joint of four fingers, then the thumb: three turns at its root, two bends
const WIDE := [13.0, 13.0, 13.0, 0.16, 0.16, 0.24, 9.0, 34.0, 34.0, 6.0, 34.0, 34.0, 7.0, 34.0, 34.0, 10.0, 34.0, 34.0, 17.0, 17.0, 17.0, 18.0, 22.0]      # how far each goes easily (degrees; palm lengths)
const LAST := 0.62                                      # the last joint follows the middle one
const SOFT := 1.4
const FAR := 0.055                                     # metres in the world
var sk: Sk; var s := 1.0; var side := ""; var sg := 1.0; var hd := 0; var ids := []; var tid := []; var chain := []; var flat := []; var l := Vector3.RIGHT; var d := Vector3.RIGHT; var up := Vector3.UP; var unit := 1.0
var pts := PackedVector3Array(); var thumb := []

func _init(skeleton: Sk, scale: float, k: String) -> void:
	sk = skeleton; s = scale; side = {"l": "Left", "r": "Right"}[k]; sg = -1.0 if k == "l" else 1.0; hd = sk.index[side + "Hand"]; pts.resize(20)
	var st := sk.rest_state(); L.fingers(sk, st, side, {"flat": 1.0}); var A := st.R[hd].transposed() * L.palm_axes(sk, st, side); d = A.x; l = A.y; up = A.z; unit = (st.P[sk.index[side + "HandMiddle1"]] - st.P[hd]).length()
	for f: String in FOUR:
		var j := []; var F := []
		for q in 4: j.append(sk.index["%sHand%s%d" % [side, f, q + 1]])
		for q in 3: F.append(st.R[sk.parent[j[q]]].transposed() * st.R[j[q]])
		ids.append(j); flat.append(F)
	for q in 4: tid.append(sk.index["%sHandThumb%d" % [side, q + 1]])
	var a := hd
	while a >= 0: chain.push_front(a); a = sk.parent[a]

func run(out: Dictionary, n: int, points: Array, cams: Array) -> Array:
	var nj := sk.names.size(); var got := []; var sure := PackedFloat64Array(); var homes := []; var shift := []; var last: Variant = null; var before := 0.0; var after := 0.0; var used := 0
	for i in n:
		var B := i * nj; var was := _pose(out, B); var R: Basis = was[0]; var T: Array = was[1]; var home: PackedFloat64Array = was[2]
		homes.append(was); shift.append(null); var h: Variant = points[i] if i < points.size() else null
		if h == null or i >= cams.size(): got.append(null); sure.append(0.0); continue
		var cam: Dictionary = cams[i]; var pos := M.v3(cam.pos); var view := Basis.looking_at(M.v3(cam.aim) - pos) * Basis(Vector3.BACK, deg_to_rad(cam.get("roll", 0.0))); var at: Vector3 = ((out.P[B + hd] as Vector3) * s - pos) * view; var px: float = cam.mm / 36.0 * 1280.0 / -at.z * s * unit
		if at.z > -0.05: got.append(null); sure.append(0.0); continue
		var x := _solve(home, R, T, h, at, view, px, last); got.append(x[0]); before += x[1]; after += x[2]; used += 1; last = x[0]; var k: float = cam.mm / 36.0 * 1280.0 / -at.z; var off := Vector2(h[0][0] - 640.0 - at.x * k, 360.0 - h[0][1] - at.y * k) / k / s + Vector2(x[0][3], x[0][4]) * unit; shift[i] = (view * Vector3(off.x, off.y, 0.0)).limit_length(FAR / s); sure.append(smoothstep(15.0, 32.0, px * (x[0] as PackedFloat64Array)[5]))
	if used == 0: return [0.0, 0.0, 0, 1.0]
	for i in n: if got[i] != null: got[i].append_array([shift[i].x, shift[i].y, shift[i].z])
	var sizes := got.filter(func(g: Variant) -> bool: return g != null).map(func(g: PackedFloat64Array) -> float: return g[5]); sizes.sort(); var size: float = sizes[sizes.size() / 2]      # how large the picture draws the hand against ours
	_fill(got, sure); var all := []
	for q in N + 3: all.append(_smooth(got.map(func(g: PackedFloat64Array) -> float: return g[q])))
	sure = _smooth(Array(sure))
	for i in n:
		if sure[i] < 0.01: continue
		var x := PackedFloat64Array(); for q in N + 3: x.append(all[q][i])
		_write(out, i * nj, x, homes[i], sure[i])
	return [before / used, after / used, used, size]

## The hand as it is in the take: [its turn in the world, the thumb's three local turns, the N numbers of the fingers]
func _pose(out: Dictionary, B: int) -> Array:
	var R := Basis(); var T := []; var home := PackedFloat64Array(); home.resize(N); home[5] = 1.05
	for j: int in chain: R = R * _q(out, B + j)
	for q in 3: T.append(_q(out, B + tid[q]))
	for f in 4:
		var q1 := _q(out, B + ids[f][0]); var q2 := _q(out, B + ids[f][1]); var a := q1 * sk.rest_local_pos[ids[f][1]]; var b: Vector3 = flat[f][0] * sk.rest_local_pos[ids[f][1]]; home[6 + f * 3] = 0.0
		home[7 + f * 3] = clampf(sg * rad_to_deg(b.signed_angle_to(a, l)), 0.0, 90.0); home[8 + f * 3] = clampf(rad_to_deg((q1 * q2 * sk.rest_local_pos[ids[f][2]]).angle_to(a)) - rad_to_deg((flat[f][0] * flat[f][1] * sk.rest_local_pos[ids[f][2]] as Vector3).angle_to(b)), 0.0, 100.0)
	return [R, T, home]

static func _q(out: Dictionary, j: int) -> Basis: var q: PackedFloat32Array = out.quats; return Basis(Quaternion(q[j * 4], q[j * 4 + 1], q[j * 4 + 2], q[j * 4 + 3]).normalized())
static func _turn(v: Vector3) -> Basis: var a := v.length(); return Basis() if a < 1e-6 else Basis(v / a, deg_to_rad(a))

## One finger's three local turns; its four joints' places in the hand's frame go to pts.
func _finger(f: int, x: PackedFloat64Array) -> Array:
	var F: Array = flat[f]; var J: Array = ids[f]; var q1: Basis = Basis(up, deg_to_rad(x[6 + f * 3])) * Basis(l, deg_to_rad(sg * x[7 + f * 3])) * F[0]; var F01: Basis = F[0] * F[1]
	var q2: Basis = Basis(((F[0] as Basis).transposed() * l).normalized(), deg_to_rad(sg * x[8 + f * 3])) * F[1]; var q3: Basis = Basis((F01.transposed() * l).normalized(), deg_to_rad(sg * x[8 + f * 3] * LAST)) * F[2]
	return _chain(f * 4, J, [q1, q2, q3])
func _thumb(T: Array, x: PackedFloat64Array) -> Array:
	var T01: Basis = T[0] * T[1]; return _chain(16, tid, [_turn(Vector3(x[18], x[19], x[20])) * T[0], Basis(((T[0] as Basis).transposed() * l).normalized(), deg_to_rad(sg * x[21])) * T[1], Basis((T01.transposed() * l).normalized(), deg_to_rad(sg * x[22])) * T[2]])
func _chain(o: int, J: Array, Q: Array) -> Array:
	var p := sk.rest_local_pos[J[0]]; var B: Basis = Q[0]; pts[o] = p; p += B * sk.rest_local_pos[J[1]]; pts[o + 1] = p; B = B * Q[1]; p += B * sk.rest_local_pos[J[2]]; pts[o + 2] = p; B = B * Q[2]; pts[o + 3] = p + B * sk.rest_local_pos[J[3]]; return Q

const HEAVY := [1.0, 0.9, 0.9, 1.0, 1.0, 0.9, 0.9, 1.0, 1.0, 0.9, 0.9, 1.0, 1.0, 0.9, 0.9, 1.0, 0.0, 0.5, 0.8, 0.9]
func _solve(home: PackedFloat64Array, R: Basis, T: Array, h: Array, at: Vector3, view: Basis, px: float, last: Variant) -> Array:
	var want := PackedVector2Array(); for f in 4: for q in 4: want.append(Vector2(h[5 + f * 4 + q][0] - h[0][0], h[0][1] - h[5 + f * 4 + q][1]) / px)
	for q in 4: want.append(Vector2(h[1 + q][0] - h[0][0], h[0][1] - h[1 + q][1]) / px)
	var fine := 1.0 / maxf(0.035, 2.5 / px); var x := home.duplicate(); if last != null: for q in N: x[q] = (last as PackedFloat64Array)[q]
	var V := view.transposed() * R; var far := -at.z / (s * unit)
	var see := func(p: PackedVector3Array, o: int, m: int, W: Basis, y: PackedFloat64Array, r: PackedFloat64Array) -> void:
		for q in range(o, o + m): var v := V * (W * p[q]) / unit; var w: float = HEAVY[q] * fine; var z := far / (far - v.z) * y[5]; r[q * 2] = (v.x * z + y[3] - want[q].x) * w; r[q * 2 + 1] = (v.y * z + y[4] - want[q].y) * w
	var all := func(y: PackedFloat64Array, r: PackedFloat64Array) -> void:
		for f in 4: _finger(f, y)
		_thumb(T, y); see.call(pts, 0, 20, _turn(Vector3(y[0], y[1], y[2])), y, r)
	var ease := func(y: PackedFloat64Array) -> float:
		var c := 0.0
		for q in N: c += ((y[q] - home[q]) / WIDE[q]) ** 2 + (((y[q] - last[q]) / WIDE[q] * 1.5) ** 2 if last != null else 0.0)
		for f in 3: c += ((y[7 + f * 3] - y[10 + f * 3]) / 26.0) ** 2 + ((y[8 + f * 3] - y[11 + f * 3]) / 30.0) ** 2
		return c
	var r := PackedFloat64Array(); r.resize(40); var first := PackedFloat64Array(); first.resize(40); for f in 4: _finger(f, home)
	all.call(home, first); var e0 := _size(first) / (fine * fine); all.call(x, r); var cost: float = _size(r) + ease.call(x); var damp := 0.02
	for step in 9:
		var J := []; var g := PackedFloat64Array(); g.resize(N); var W := _turn(Vector3(x[0], x[1], x[2])); all.call(x, r); var here := pts.duplicate()
		for q in N:
			var y := x.duplicate(); var e: float = WIDE[q] * 0.03; y[q] += e; var rr := r.duplicate(); var o := 0; var m := 20
			if q < 6: see.call(here, 0, 20, _turn(Vector3(y[0], y[1], y[2])) if q < 3 else W, y, rr)
			else:
				if q < 18: o = (q - 6) / 3 * 4; m = 4; _finger((q - 6) / 3, y)
				else: o = 16; m = 4; _thumb(T, y)
				see.call(pts, o, m, W, y, rr)
			var c := PackedFloat64Array(); c.resize(40); for z in range(o * 2, (o + m) * 2): c[z] = (rr[z] - r[z]) / e
			J.append([c, o * 2, (o + m) * 2])
		var A := []
		for a in N:
			var row := PackedFloat64Array(); row.resize(N); var ca: PackedFloat64Array = J[a][0]
			for z in range(J[a][1], J[a][2]): g[a] += ca[z] * r[z]
			for b in a + 1:
				var cb: PackedFloat64Array = J[b][0]; var v := 0.0; for z in range(maxi(J[a][1], J[b][1]), mini(J[a][2], J[b][2])): v += ca[z] * cb[z]
				row[b] = v
			var k: float = 1.0 / (WIDE[a] * WIDE[a]); row[a] += k; g[a] += (x[a] - home[a]) * k
			if last != null: row[a] += k * 2.25; g[a] += (x[a] - last[a]) * k * 2.25
			A.append(row)
		for f in 3: for u: Array in [[7 + f * 3, 26.0], [8 + f * 3, 30.0]]: var a: int = u[0]; var k: float = 1.0 / (u[1] * u[1]); var v: float = (x[a] - x[a + 3]) * k; g[a] += v; g[a + 3] -= v; A[a][a] += k; A[a + 3][a + 3] += k; A[a + 3][a] -= k
		var better := false
		for go in 4:
			var y := _step(A, g, x, damp); all.call(y, r); var c: float = _size(r) + ease.call(y)
			if c < cost: better = cost - c > 1e-3 * cost; cost = c; x = y; damp = maxf(damp * 0.3, 1e-4); break
			damp *= 6.0
		if not better: break
	all.call(x, r); return [x, sqrt(e0 / 20.0), sqrt(_size(r) / (fine * fine) / 20.0)]

static func _size(r: PackedFloat64Array) -> float:
	var c := 0.0
	for v in r: c += v * v
	return c
## x less the solution of (A + damp diag A) v = g (Cholesky; A holds its lower half), kept inside what a hand can do.
static func _step(A: Array, g: PackedFloat64Array, x: PackedFloat64Array, damp: float) -> PackedFloat64Array:
	var C := []; var y := PackedFloat64Array(); y.resize(N)
	for a in N:
		var row := PackedFloat64Array(); row.resize(N); var src: PackedFloat64Array = A[a]
		for b in a + 1:
			var cb: PackedFloat64Array = row if b == a else C[b]; var v := src[b] * (1.0 + damp if a == b else 1.0); for k in b: v -= row[k] * cb[k]
			row[b] = sqrt(maxf(v, 1e-12)) if a == b else v / cb[b]
		C.append(row); var t := g[a]; for k in a: t -= row[k] * y[k]
		y[a] = t / row[a]
	var out := x.duplicate()
	for a in range(N - 1, -1, -1):
		var t := y[a]; for k in range(a + 1, N): t -= C[k][a] * y[k]
		y[a] = t / C[a][a]
	for a in N: out[a] = x[a] - y[a]
	out[5] = clampf(out[5], 0.7, 1.6)
	for f in 4: out[6 + f * 3] = clampf(out[6 + f * 3], -22.0, 22.0); out[7 + f * 3] = clampf(out[7 + f * 3], -14.0, 92.0); out[8 + f * 3] = clampf(out[8 + f * 3], 0.0, 106.0)
	for a in 3: out[a] = clampf(out[a], -35.0, 35.0); out[18 + a] = clampf(out[18 + a], -40.0, 40.0)
	for a in [21, 22]: out[a] = clampf(out[a], -35.0, 45.0)
	return out

## Frames nobody read take what lies between their neighbours; further than ten frames from one the old hand comes back.
static func _fill(got: Array, sure: PackedFloat64Array) -> void:
	var seen := []; for i in got.size(): if got[i] != null: seen.append(i)
	var k := 0
	for i in got.size():
		if got[i] != null: continue
		while k + 1 < seen.size() and seen[k + 1] < i: k += 1
		var a: int = seen[k]; var b: int = seen[mini(k + 1, seen.size() - 1)]; if a > i: b = a
		var u := clampf(float(i - a) / (b - a), 0.0, 1.0) if b > a else 0.0; var x := PackedFloat64Array(); for q in N + 3: x.append(lerpf(got[a][q], got[b][q], u))
		var far := mini(absi(i - a), absi(b - i)); got[i] = x; sure[i] = lerpf(sure[a], sure[b], u) * (1.0 - smoothstep(6.0, 14.0, far))
static func _smooth(v: Array) -> PackedFloat64Array:
	var o := PackedFloat64Array()
	for i in v.size():
		var a := 0.0; var b := 0.0
		for k in range(-4, 5): var w := exp(-0.5 * (k / SOFT) ** 2); a += w * float(v[clampi(i + k, 0, v.size() - 1)]); b += w
		o.append(a / b)
	return o

func _write(out: Dictionary, B: int, x: PackedFloat64Array, home: Array, u: float) -> void:
	var W := _turn(Vector3(x[0], x[1], x[2]) * u); var R: Basis = home[0]; var P: PackedVector3Array = out.P; var quats: PackedFloat32Array = out.quats; var H := R * W
	var at := _reach(out, B, P[B + hd] + Vector3(x[N], x[N + 1], x[N + 2]) * u, H)
	for f in 5:
		var J: Array = ids[f] if f < 4 else tid; var Q: Array = _finger(f, x) if f < 4 else _thumb(home[1], x); var p := at; var C := H
		for q in 3:
			var turn := Basis(_q(out, B + J[q]).get_rotation_quaternion().slerp((Q[q] as Basis).orthonormalized().get_rotation_quaternion(), u)); _keep(quats, B + J[q], turn); p += C * sk.rest_local_pos[J[q]]; P[B + J[q]] = p; C = C * turn
		P[B + J[3]] = p + C * sk.rest_local_pos[J[3]]
	out.P = P; out.quats = quats
## (Toward its full length the arm gives way softly: it would else be bent in one frame and straight in the next.)
## The arm with the same upper arm and forearm to a new place of the wrist, the elbow bent to the side it was bent to (the side turns with the arm: measured against the new line, the elbow of a nearly straight arm may lie on that very line and point anywhere), the hand turned as H in the world; its fingers' places are the caller's. Returns where the wrist came to.
func _reach(out: Dictionary, B: int, to: Vector3, H: Basis) -> Vector3:
	var P: PackedVector3Array = out.P; var quats: PackedFloat32Array = out.quats; var fa: int = sk.parent[hd]; var ua: int = sk.parent[fa]; var A := P[B + ua]; var E := P[B + fa]; var C0 := P[B + hd]; var a := A.distance_to(E); var b := E.distance_to(C0)
	var reach := maxf(A.distance_to(to), absf(a - b) + 0.01); var ease := maxf((a + b) * 0.95, minf(A.distance_to(C0), (a + b) * 0.999)); var room := (a + b) * 0.9995 - ease; if reach > ease: reach = ease + room * (1.0 - exp(-(reach - ease) / room))
	var ahead := (to - A).normalized(); var at := A + ahead * reach; var was := (C0 - A).normalized(); var pole := _bring(was, ahead) * ((E - A) - was * (E - A).dot(was)); var along := (a * a - b * b + reach * reach) / (2.0 * reach); var elbow := A + ahead * along + (pole.normalized() if pole.length() > 1e-5 else Vector3.DOWN) * sqrt(maxf(0.0, a * a - along * along))
	var base := Basis(); for j: int in chain: if j != ua and j != fa and j != hd: base = base * _q(out, B + j)
	var RA := base * _q(out, B + ua); var RF := RA * _q(out, B + fa); RA = _bring(E - A, elbow - A) * RA; RF = _bring(C0 - E, at - elbow) * RF
	_keep(quats, B + ua, base.transposed() * RA); _keep(quats, B + fa, RA.transposed() * RF); _keep(quats, B + hd, RF.transposed() * H); P[B + fa] = elbow; P[B + hd] = at; out.P = P; out.quats = quats; return at

## A hand that lies on the lap does not sink into it: over the frames where the wrist or a finger is inside a clothed thigh (our cloth is thicker than the bones say, and depth is what a picture tells worst) the
## whole hand comes out by the shortest way, a way along the lens's ray counting a third of one across it, so that in the picture it stays nearly where it was. skirt: the cloth also spans the gap between
## the thighs. when(frame) says where it matters. thing(frame, place) -> Vector4(the way out, how deep), world metres: something else that holds the hand up, a book. seen: false for a hand that no picture showed: it need not
## stay before a lens and comes out by the shortest way. Returns the most it moved, metres in the world.
const MOST := 0.13; const FRONT := 0.26
func clear_lap(out: Dictionary, n: int, cams: Array, skirt: bool, when: Callable, thing := Callable(), mate: RefCounted = null, seen := true) -> float:
	var nj := sk.names.size(); var need := []; var most := 0.0; var hand := _bones(); var own := []; var two: Array = [self] if mate == null else [self, mate]      # (folded hands go together)
	if mate: hand.append_array(mate._bones())
	for q: String in ["LeftUpLeg", "LeftLeg", "RightUpLeg", "RightLeg", "LeftFoot", "RightFoot"]: own.append(sk.index[q])
	var at := func(i: int) -> Array:      # the thighs and the way to the lens
		var B := i * nj; var hips: Array = own.map(func(j: int) -> Vector3: return out.P[B + j]); var cones := []
		for q: Array in [[0, 1, 4], [2, 3, 5]]: var a: Vector3 = hips[q[0]]; var b: Vector3 = hips[q[1]]; var way := (b - a).normalized(); var front := (a - (hips[q[2]] as Vector3)); front = (front - way * front.dot(way)); front = front.normalized() if front.length() > 0.05 else Vector3.ZERO; cones.append([a + front * 0.026, b + front * 0.006, 0.094, 0.077])
		if skirt: cones.append([((cones[0][0] as Vector3) + cones[1][0]) * 0.5, ((cones[0][1] as Vector3) + cones[1][1]) * 0.5, 0.096, 0.080])
		return [cones, (M.v3(cams[i].pos) / s - (out.P[B + hd] as Vector3)).normalized()]
	# a hand that is seen has nothing before it: from behind a thigh it comes out on the lens's side, not the near one, as far as the arm goes. What one frame needs its neighbours get as well, or the hand would go in and out
	var before := PackedFloat64Array(); before.resize(n); var step := 0.01 / s
	for i in n:
		if not seen or not when.call(i): continue
		var B := i * nj; var k_: Array = at.call(i); var ray: Vector3 = k_[1]; var go_ := 0.0; var most_ := 1e9
		for h: RefCounted in two:
			for g in int(FRONT / 0.01):
				var p: Vector3 = ((out.P[B + h.hd] as Vector3) + out.P[B + h.ids[1][0]] + out.P[B + h.ids[1][1]]) / 3.0 + ray * step * g
				for k: Array in k_[0]:
					var ab: Vector3 = k[1] - k[0]; var u := clampf((p - (k[0] as Vector3)).dot(ab) / ab.length_squared(), 0.0, 1.0)
					if p.distance_to((k[0] as Vector3) + ab * u) < lerpf(k[2], k[3], u): go_ = maxf(go_, step * (g + 1))
			var fa: int = sk.parent[h.hd]; var root: Vector3 = out.P[B + sk.parent[fa]]; var arm := (root.distance_to(out.P[B + fa]) + (out.P[B + fa] as Vector3).distance_to(out.P[B + h.hd])) * 0.985
			var o: Vector3 = (out.P[B + h.hd] as Vector3) - root; var b_ := o.dot(ray); var c_ := o.length_squared() - arm * arm; most_ = minf(most_, -b_ + sqrt(b_ * b_ - c_) if c_ < 0.0 else 0.0)
		before[i] = minf(go_, most_)
	var even_: Array = _steady(Array(before).map(func(v: float) -> Vector3: return Vector3(v, 0, 0)), 14, 8.0)
	for i in n: before[i] = even_[i].x if when.call(i) else 0.0
	for i in n:
		need.append(Vector3.ZERO)
		if not when.call(i): continue
		var B := i * nj; var k_: Array = at.call(i); var cones: Array = k_[0]; var ray: Vector3 = k_[1]; var by := ray * before[i]
		for go in 24:
			var deep := 0.0005; var out_ := Vector3.ZERO
			for j: int in hand:
				var p: Vector3 = (out.P[B + j] as Vector3) + by
				if thing.is_valid():
					var h: Vector4 = thing.call(i, p * s); var d := h.w / s
					if d > deep: deep = d; out_ = Vector3(h.x, h.y, h.z)
				for k: Array in cones:
					var ab: Vector3 = k[1] - k[0]; var u := clampf((p - (k[0] as Vector3)).dot(ab) / ab.length_squared(), 0.0, 1.0); var v := p - ((k[0] as Vector3) + ab * u); var in_: float = lerpf(k[2], k[3], u) + (0.016 if j == hd or (mate != null and j == mate.hd) else 0.009) - v.length()
					if in_ > deep: deep = in_; out_ = v.normalized()
			if out_ == Vector3.ZERO: break
			var along := ray * ray.dot(out_); var easy := along + (out_ - along) / 9.0 if seen else out_; by += easy * (deep / easy.dot(out_)) * 0.7
		need[i] = by.limit_length(maxf(MOST / s, before[i] + 0.03 / s)); most = maxf(most, need[i].length())
	if most <= 0.0: return 0.0
	# the shortest way out can point left in one frame and right in the next, and a hand that lies still would swing: all frames about it go one way, as far as each needs that way
	var far := PackedFloat64Array(); far.resize(n); var ways := []; most = 0.0
	for i in n:
		var sum := Vector3.ZERO; var all := 0.0
		for g in range(maxi(0, i - 45), mini(n, i + 46)): var k := exp(-0.5 * (g - i) * (g - i) / 324.0); sum += (need[g] as Vector3) * k; all += (need[g] as Vector3).length() * k
		if all < 1e-5: ways.append(Vector3.ZERO); continue
		var ray: Vector3 = (M.v3(cams[i].pos) / s - (out.P[i * nj + hd] as Vector3)).normalized(); ways.append((sum / all).lerp(ray, 1.0 - smoothstep(0.25, 0.6, sum.length() / all)).normalized())
	for i in n:
		if ways[i] == Vector3.ZERO or not when.call(i): continue
		var cones: Array = at.call(i)[0]; var t := 0.0; var best := INF
		while t <= MOST:
			var deep := 0.0
			for j: int in hand:
				var p: Vector3 = (out.P[i * nj + j] as Vector3) + ways[i] * (t / s)
				if thing.is_valid(): deep = maxf(deep, (thing.call(i, p * s) as Vector4).w / s)
				for k: Array in cones: var ab: Vector3 = k[1] - k[0]; var u := clampf((p - (k[0] as Vector3)).dot(ab) / ab.length_squared(), 0.0, 1.0); deep = maxf(deep, lerpf(k[2], k[3], u) + (0.016 if j == hd or (mate != null and j == mate.hd) else 0.009) - p.distance_to((k[0] as Vector3) + ab * u))
			if deep < best - 0.0005: best = deep; far[i] = t / s
			if deep <= 0.0005: break
			t += 0.005
		far[i] = maxf(far[i], before[i] * maxf(0.0, (ways[i] as Vector3).dot(at.call(i)[1]))); most = maxf(most, far[i])
	need = _steady(Array(far).map(func(v: float) -> Vector3: return Vector3(v, 0, 0)), 8, 8.0)
	for i in n:
		var by: Vector3 = ways[i] * need[i].x
		if by.length() < 1e-4: continue
		for h: RefCounted in two: h._shift(out, i * nj, by)
	return most * s

## What pushes a hand may come and go from frame to frame, a hand does not: every frame takes the largest push of the frames about it, and that runs softly.
static func _steady(v: Array, reach: int, wide: float) -> Array:
	var n := v.size(); var big := []; var out := []; var r := int(wide * 2.5)
	for i in n:
		var b := Vector3.ZERO
		for g in range(maxi(0, i - reach), mini(n, i + reach + 1)): if (v[g] as Vector3).length() > b.length(): b = v[g]
		big.append(b)
	for i in n:
		var t := Vector3.ZERO; var w := 0.0
		for g in range(maxi(0, i - r), mini(n, i + r + 1)): var k := exp(-0.5 * (g - i) * (g - i) / (wide * wide)); t += (big[g] as Vector3) * k; w += k
		out.append(t / w)
	return out

func _bones() -> Array:
	var all := [hd]; for f in 4: all.append_array(ids[f])
	return all + Array(tid)
## The whole hand moves by that much, as far as the arm goes.
func _shift(out: Dictionary, B: int, by: Vector3) -> void:
	var H := Basis(); for j: int in chain: H = H * _q(out, B + j)
	var from: Vector3 = out.P[B + hd]; by = _reach(out, B, from + by, H) - from; var P: PackedVector3Array = out.P
	for j: int in _bones(): if j != hd: P[B + j] += by
	out.P = P

## Two hands folded into each other, fingers between fingers, as people hold them between their knees: the other hand, which was read, keeps its wrist; both point the way the forearms go, a little toward each
## other, first fingers up, and bend their fingers over the other's back. A lens far away says little of how a hand is rolled, and of the hidden hand nothing, so both turns are made here.
## when(frame) says where. Call it after everything else that moves the hands. Returns the most this hand's wrist moved, metres in the world.
const CLASP := {"in": 34.0, "apart": 0.011, "between": 0.0095, "knuckle": 52.0, "bend": 50.0, "thumb": [0.0, 0.0, 0.0, 8.0, 14.0]}
func clasp(out: Dictionary, n: int, other: RefCounted, when: Callable) -> float:
	var nj := sk.names.size(); var on := []; for i in n: on.append(1.0 if when.call(i) else 0.0)
	var u := _smooth(Array(_smooth(Array(_smooth(on))))); var most := 0.0
	for i in n:
		if u[i] < 0.01: continue
		var B := i * nj; var mate: Array = other._pose(out, B); var was := _pose(out, B); var from: Vector3 = out.P[B + hd]; var its: Vector3 = out.P[B + other.hd]; var elbow: Vector3 = out.P[B + sk.parent[other.hd]]
		var knuckles: Vector3 = its + (mate[0] as Basis) * other.d * other.unit; var ahead := (knuckles - (elbow + (out.P[B + sk.parent[hd]] as Vector3)) * 0.5).normalized()
		var top := (Vector3.UP - ahead * ahead.y); top = top.normalized() if top.length() > 0.15 else (Vector3.FORWARD - ahead * ahead.dot(Vector3.FORWARD)).normalized(); var aside := top.cross(ahead) * signf(top.cross(ahead).dot(elbow - (out.P[B + sk.parent[hd]] as Vector3)))      # toward the other hand's own side
		var a := deg_to_rad(CLASP["in"]); var its_way := ahead * cos(a) - aside * sin(a); var my_way := ahead * cos(a) + aside * sin(a)
		var meet: Vector3 = its + its_way * other.unit - aside * (2.0 * CLASP.apart / s) - top * (2.0 * CLASP.between / s); var by := meet - my_way * unit - from; most = maxf(most, by.length())
		other._fold(out, B, mate, its_way, top, Vector3.ZERO, u[i]); _fold(out, B, was, my_way, top, by, u[i])
	return most * s
func _fold(out: Dictionary, B: int, was: Array, way: Vector3, top: Vector3, by: Vector3, w: float) -> void:
	var first := (sk.rest_local_pos[ids[0][0]] - sk.rest_local_pos[ids[3][0]]); first = (first - d * first.dot(d)).normalized(); var edge := (top - way * top.dot(way)).normalized()      # from the little finger to the first
	var H := Basis(way, edge, way.cross(edge)) * Basis(d, first, d.cross(first)).transposed(); var q := ((was[0] as Basis).transposed() * H).orthonormalized().get_rotation_quaternion(); var angle := q.get_angle(); if angle > PI: angle -= TAU
	var axis := q.get_axis() * rad_to_deg(angle) if absf(angle) > 1e-5 else Vector3.ZERO; var x := PackedFloat64Array(); x.resize(N + 3); for k in 3: x[k] = axis[k]; x[N + k] = by[k]
	for f in 4: x[7 + f * 3] = CLASP.knuckle + 2.0 * f; x[8 + f * 3] = CLASP.bend
	for k in 5: x[18 + k] = CLASP.thumb[k]
	_write(out, B, x, was, w)

static func _bring(a: Vector3, b: Vector3) -> Basis: var c := a.cross(b); var l := c.length(); return Basis() if l < 1e-9 else Basis(c / l, atan2(l, a.dot(b)))
static func _keep(q: PackedFloat32Array, j: int, b: Basis) -> void: var v := M.quat_from_mat(b.orthonormalized()); q[j * 4] = v.x; q[j * 4 + 1] = v.y; q[j * 4 + 2] = v.z; q[j * 4 + 3] = v.w
