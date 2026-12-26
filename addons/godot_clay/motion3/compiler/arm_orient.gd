extends RefCounted
## The arm turns a held object, not the wrist alone: the elbow's swivel, the forearm's twist, then the wrist within its limits.
## Ported from CozyClay 3.3.10 src/motion3/compiler/arm-orient.js (AGPL-3.0-or-later). Degrees unless said otherwise.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Q := preload("res://addons/godot_clay/motion3/compiler/quat.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Own := preload("res://addons/godot_clay/motion3/compiler/arm_orient.gd")   # for the inner class

## Relative to the hand at rest on the forearm, and the comfortable part of each range (daily tasks).
const WRIST_LIMITS := {"twist": [-85.0, 85.0], "flex": [-70.0, 70.0], "dev": [-35.0, 20.0]}
const WRIST_COMFORT := {"twist": [-50.0, 50.0], "flex": [-40.0, 40.0], "dev": [-25.0, 15.0]}
const TURNS := ["twist", "flex", "dev"]
const FOREARM_SHARE := 0.5
const ELBOW_REST := Vector3(0, 0, -1)
const POLES := 72
const TEMP := 0.02
const OVER := 400.0
const PULL := 0.5
const SWING := 100.0 / (180.0 / PI)
const SHOULDER_COMFORT := 70.0
const SHOULDER_SPAN := 30.0
const SHOULDER_PRICE := 2.0

static func sq(x: float) -> float: return x * x

## A wrist need's price: 1 at the comfortable edge of a turn, steep past it, steeper past its limit.
static func comfort_price(need: Dictionary, steep := 8.0, over := 400.0) -> float:
	var cost := 0.0
	for k: String in TURNS:
		var v: float = need[k]; var c: float = WRIST_COMFORT[k][1] if v >= 0 else -WRIST_COMFORT[k][0]; var l: float = WRIST_LIMITS[k][1] if v >= 0 else -WRIST_LIMITS[k][0]
		var a := absf(v)
		cost += sq(a / c) if a <= c else 1.0 + steep * sq((minf(a, l) - c) / maxf(1e-6, l - c)) + (over * sq((a - l) / l) if a > l else 0.0)
	return cost

## The price of lifting the elbow e past SHOULDER_COMFORT degrees from hanging, the shoulder at s.
static func shoulder_price(s: Vector3, e: Vector3) -> float:
	return lift_price(-M.norm(e - s).y)
## The same for an upper arm whose direction has the cosine `down` to straight down.
static func lift_price(down: float) -> float:
	var el := rad_to_deg(acos(clampf(down, -1.0, 1.0)))
	return SHOULDER_PRICE * sq(maxf(0.0, el - SHOULDER_COMFORT) / SHOULDER_SPAN)

## What the hand needs from neutral to goal: {twist, flex, dev, ax_f, ax_d}; ax_t the forearm axis, l the palm's l axis at neutral.
static func wrist_need(neutral: Basis, goal: Basis, ax_t: Vector3, l: Vector3) -> Dictionary:
	var q := M.quat_from_mat(goal * neutral.transposed())
	if q.w < 0: q = -q
	var twist := 2.0 * atan2(Vector3(q.x, q.y, q.z).dot(ax_t), q.w); var spin := Q.qexp(ax_t * twist)
	var swing := Q.qlog(q * Q.qconj(spin)); var lt := M.mat_from_quat(spin) * l
	var ax_f := M.norm(lt - ax_t * lt.dot(ax_t)); var ax_d := ax_t.cross(ax_f)
	return {"twist": rad_to_deg(twist), "flex": rad_to_deg(swing.dot(ax_f)), "dev": rad_to_deg(swing.dot(ax_d)), "ax_f": ax_f, "ax_d": ax_d}

## The need's turns clamped to WRIST_LIMITS.
static func clamped(need: Dictionary) -> Dictionary:
	var got := {}
	for k: String in TURNS: got[k] = clampf(need[k], WRIST_LIMITS[k][0], WRIST_LIMITS[k][1])
	return got

## The hand's rotation at clamped turns `got` from neutral.
static func turned(need: Dictionary, got: Dictionary, ax_t: Vector3, neutral: Basis) -> Basis:
	return M.axis_rot(need.ax_f * got.flex + need.ax_d * got.dev, sqrt(got.flex * got.flex + got.dev * got.dev)) * M.axis_rot(ax_t, got.twist) * neutral

## The arm's cost for the elbow th radians about the shoulder-wrist axis from `ref`, for hand rotation goal with the wrist at w.
## The cost is worked out in the forearm's own frame, in 64-bit scalars: softmin weighs costs in the thousands (a wrist asked far past
## its limits) at a temperature of 0.02, where the rounding of 32-bit matrices turned the elbow by 0.1 degree.
class Landscape extends RefCounted:
	var miss: float
	var _s: Vector3; var _u: Vector3; var _e1: Vector3; var _e2: Vector3; var _along: float; var _rad: float; var _margin: float; var _comfort: bool
	var _ca: float; var _sa: float                 # the forearm against the shoulder-wrist axis
	var _h: PackedFloat64Array                     # row by row: the goal against the forearm frame at rest, seen from (u, e1, e2)
	var _f: PackedFloat64Array                     # u, e1 and e2, one after the other
	var _o: Array                                  # the shoulder
	var _ly: float; var _lz: float                 # the palm's l axis across the forearm
	var _twist: float; var _flex: float; var _dev: float

	## goal and w in 64 bits (nine numbers row by row, [x, y, z]) for a search that compares costs, else a Basis and a Vector3.
	func _init(sk: Sk, s: Sk.State, side: String, goal: Variant, w: Variant, ref: Vector3, rest_bend: Vector3, margin := 0.0, comfort := false) -> void:
		var fa: int = sk.index[side + "ForeArm"]; var h: int = sk.index[side + "Hand"]; var root := s.P[sk.index[side + "Arm"]]; var p := V.of(root); var way := V.of(ref)
		_s = root; _margin = margin; _comfort = comfort
		var a: float = (s.P[fa] - root).length(); var b: float = (s.P[h] - s.P[fa]).length()
		var v := V.sub(L.fold_point64(p, V.of(w) if w is Vector3 else w, a, b, L.back_of(sk, s)), p); var d := V.ln(v); var u := V.scale(v, 1.0 / maxf(d, 1e-9))
		var dc := clampf(d, absf(a - b) + 1e-4, (a + b) * 0.9995)
		_along = (a * a - b * b + dc * dc) / (2.0 * dc); _rad = sqrt(maxf(a * a - _along * _along, 0.0)); miss = maxf(0.0, d - dc)
		var e1 := V.sub(way, V.scale(u, V.dot(way, u)))
		if not V.ln(e1) > 1e-6: e1 = V.cross(u, [0.0, 1.0, 0.0] if absf(u[1]) < 0.9 else [1.0, 0.0, 0.0])
		e1 = V.norm(e1); var e2 := V.cross(u, e1); _u = V.to(u); _e1 = V.to(e1); _e2 = V.to(e2); _f = PackedFloat64Array(u + e1 + e2); _o = p
		var len_f := sqrt((dc - _along) * (dc - _along) + _rad * _rad); _ca = (dc - _along) / len_f; _sa = _rad / len_f
		var rf := sk.rest_world_rot[fa].transposed(); var rel := rf * sk.rest_world_rot[h]; var f0 := M.frame(rf * (sk.rest_world_pos[h] - sk.rest_world_pos[fa]), rf * rest_bend)
		var g := V.mul(V.rows(goal) if goal is Basis else goal, V.rows(rel.transposed() * f0)); _h = V.mul(_f, g)
		var l: Vector3 = f0.transposed() * rel * (s.R[h].transposed() * L.palm_axes(sk, s, side).y); var n := sqrt(l.y * l.y + l.z * l.z)
		_ly = l.y / n if n > M.EPS else 0.0; _lz = l.z / n if n > M.EPS else 0.0

	func _off(x: Vector3) -> Vector3: return x - _u * x.dot(_u)

	## The wrist's turns (degrees) for the elbow at th, into _twist, _flex and _dev: wrist_need in the forearm's frame.
	func _turns(c: float, s: float) -> void:
		# the forearm frame's axes a (along it), b (toward the bend) and a x b, on (u, e1, e2); the turn asked is their transpose * _h
		var g := -1.0 if _ca < 0 else 1.0; var ay := -_sa * c; var az := -_sa * s; var bx := g * _sa; var by := g * _ca * c; var bz := g * _ca * s; var cy := -g * s; var cz := g * c
		var m00 := _ca * _h[0] + ay * _h[3] + az * _h[6]; var m01 := _ca * _h[1] + ay * _h[4] + az * _h[7]; var m02 := _ca * _h[2] + ay * _h[5] + az * _h[8]
		var m10 := bx * _h[0] + by * _h[3] + bz * _h[6]; var m11 := bx * _h[1] + by * _h[4] + bz * _h[7]; var m12 := bx * _h[2] + by * _h[5] + bz * _h[8]
		var m20 := cy * _h[3] + cz * _h[6]; var m21 := cy * _h[4] + cz * _h[7]; var m22 := cy * _h[5] + cz * _h[8]
		var x: float; var y: float; var z: float; var w: float; var tr := m00 + m11 + m22
		if tr > 0.0: w = tr + 1.0; x = m21 - m12; y = m02 - m20; z = m10 - m01
		elif m00 > m11 and m00 > m22: w = m21 - m12; x = 1.0 + m00 - m11 - m22; y = m01 + m10; z = m02 + m20
		elif m11 > m22: w = m02 - m20; x = m01 + m10; y = 1.0 + m11 - m00 - m22; z = m12 + m21
		else: w = m10 - m01; x = m02 + m20; y = m12 + m21; z = 1.0 + m22 - m00 - m11
		if w < 0.0: w = -w; x = -x; y = -y; z = -z
		var half := atan2(x, w); var ch := cos(half); var sh := sin(half); _twist = rad_to_deg(2.0 * half)
		var sy := y * ch - z * sh; var sz := y * sh + z * ch; var sw := sqrt(sy * sy + sz * sz); var k := 0.0 if sw < 1e-12 else rad_to_deg(2.0 * atan2(sw, sqrt(x * x + w * w))) / sw
		var ct := ch * ch - sh * sh; var st := 2.0 * sh * ch; var fy := ct * _ly - st * _lz; var fz := st * _ly + ct * _lz
		_flex = k * (sy * fy + sz * fz); _dev = k * (sz * fy - sy * fz)

	func cost(th: float) -> float:
		var c := cos(th); var s := sin(th); _turns(c, s); var z := maxf(0.0, absf(atan2(s, c)) / SWING - 1.0); var own: float
		if _comfort: own = Own.comfort_price({"twist": _twist, "flex": _flex, "dev": _dev}) + Own.lift_price(_down(c, s))
		else:
			# each turn's squared share of its half range (WRIST_LIMITS), OVER times the squared share past a limit
			var a := _twist / 85.0; var b := _flex / 70.0; var d := (_dev + 7.5) / 27.5; var m := _margin - 1.0
			var oa := maxf(0.0, absf(a) + m); var ob := maxf(0.0, absf(b) + m); var od := maxf(0.0, absf(d) + m); own = a * a + b * b + d * d + OVER * (oa * oa + ob * ob + od * od)
		return own + PULL * (1.0 - c) + OVER * z * z

	## The upper arm's cosine to straight down.
	func _down(c: float, s: float) -> float: return -(_f[1] * _along + (_f[4] * c + _f[7] * s) * _rad) / sqrt(_along * _along + _rad * _rad)
	func elbow64(th: float) -> Array:
		var c := cos(th) * _rad; var s := sin(th) * _rad; return [_o[0] + _f[0] * _along + _f[3] * c + _f[6] * s, _o[1] + _f[1] * _along + _f[4] * c + _f[7] * s, _o[2] + _f[2] * _along + _f[5] * c + _f[8] * s]
	func _elbow(pv: Vector3) -> Vector3: return _s + (_u * _along + pv * _rad)

	func at(th: float) -> Dictionary:
		var pv := _e1 * cos(th) + _e2 * sin(th); var price := cost(th)
		return {"pv": pv, "need": {"twist": _twist, "flex": _flex, "dev": _dev}, "elbow": _elbow(pv), "down": _down(cos(th), sin(th)), "cost": price}

	func angle_of(x: Vector3) -> float: return atan2(x.dot(_e2), x.dot(_e1)) if _off(x).length() > 1e-6 else 0.0

	func softmin() -> float:
		var all := PackedFloat64Array(); all.resize(POLES); var low := INF; var best := 0; var x := 0.0; var y := 0.0
		for i in POLES:
			all[i] = cost(TAU * i / POLES)
			if all[i] < low: low = all[i]; best = i
		for i in POLES: var e := exp(-(all[i] - low) / TEMP); x += e * cos(TAU * i / POLES); y += e * sin(TAU * i / POLES)
		return atan2(y, x) if sqrt(x * x + y * y) > 1e-3 else TAU * best / POLES

## The elbow pole for hand rotation goal with the wrist at w. opts: toward (a planned pole), w (the keys' blend weight), margin,
## comfort. {pole, need, cost, miss, elbow, elbow64, down}.
static func swivel(sk: Sk, s: Sk.State, side: String, goal: Variant, w: Variant, ref: Vector3, rest_bend: Vector3, opts := {}) -> Dictionary:
	var rig := L.rig_of(sk)
	if rig:
		var got: Array = rig.swivel(s.P, s.R, L.SIDE[side], V.rows(goal) if goal is Basis else goal, PackedFloat64Array(V.of(w) if w is Vector3 else w), ref, rest_bend, PackedFloat64Array([opts.get("margin", 0.0), opts.get("comfort", false), opts.get("w", 1.0)]), opts.get("toward")); var x: PackedFloat64Array = got[1]
		return {"pole": got[0], "need": {"twist": x[0], "flex": x[1], "dev": x[2]}, "cost": x[3], "miss": x[4], "elbow": got[2], "elbow64": [x[6], x[7], x[8]], "down": x[5]}
	var land := Landscape.new(sk, s, side, goal, w, ref, rest_bend, opts.get("margin", 0.0), opts.get("comfort", false))
	var best := land.angle_of(opts.toward) if opts.get("toward") != null else land.softmin()
	var th := float(opts.get("w", 1.0)) * atan2(sin(best), cos(best)); var pick := land.at(th)
	return {"pole": pick.pv, "need": pick.need, "cost": pick.cost, "miss": land.miss, "elbow": pick.elbow, "elbow64": land.elbow64(th), "down": pick.down}
