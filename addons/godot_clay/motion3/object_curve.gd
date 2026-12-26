extends RefCounted
## The curve through an object's keys: a cubic Hermite on the position and the same in rotation-vector space on the turn.
## Ported from CozyClay 3.3.10 src/motion3/object-keys.js curveOf and keyedPose (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Q := preload("res://addons/godot_clay/motion3/compiler/quat.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const KeyAim := preload("res://addons/godot_clay/motion3/key_aim.gd")
const Own := preload("res://addons/godot_clay/motion3/object_curve.gd")

var t := PackedFloat64Array()       # the keys' frames, after a retime
var p: Array[Vector3] = []
var q: Array[Quaternion] = []       # on one hemisphere, aim keys resolved
var m: Array[Vector3] = []
var w: Array[Vector3] = []
var rots: Array = []                # the resolved rotation per key, [x, y, z, w]

## o.keys as a curve; map(f) the time map, plain(t) the plain carry's turn (aim keys), strain(t, pos, q, shoulder) its cost (64-bit arrays), top the body's height.
static func make(o: Dictionary, map: Callable, plain: Callable, strain := Callable(), top := 0.0) -> Own:
	var c := Own.new(); var keys := JS.sorted_by(o.keys, func(k: Dictionary) -> float: return k.f)
	for k: Dictionary in keys: c.t.append(map.call(float(k.f)))
	var cost := func(i: int, r: Array) -> float: return strain.call(c.t[i], KeyAim.lean_pos(keys[i], r, top), r, (not not keys[i].get("lean")))
	c.rots = KeyAim.key_rots(keys, func(i: int) -> Quaternion: return plain.call(c.t[i]), cost if strain.is_valid() else Callable())
	for i in keys.size():
		var n := KeyAim.quat(c.rots[i]); c.p.append(V.to(KeyAim.lean_pos(keys[i], V.quat(n), top))); c.q.append(-n if i and c.q[i - 1].dot(n) < 0 else n)
	var last := keys.size() - 1; var speed := []; var rate := []
	for i in last: speed.append((c.p[i + 1] - c.p[i]) / (c.t[i + 1] - c.t[i])); rate.append(Q.qlog(Q.qconj(c.q[i]) * c.q[i + 1]) / (c.t[i + 1] - c.t[i]))
	for i in last + 1: c.m.append(c._tangent(i, speed)); c.w.append(c._tangent(i, rate))
	return c

func _tangent(i: int, of: Array) -> Vector3:
	return Vector3.ZERO if i == 0 or i == t.size() - 1 else (of[i] * (t[i] - t[i - 1]) + of[i - 1] * (t[i + 1] - t[i])) / (t[i + 1] - t[i - 1])

## World pose the keys ask for at frame f, held at the first and last key outside them.
func at(f: float) -> Dictionary:
	var n := t.size()
	if n == 1 or f <= t[0]: return {"pos": p[0], "R": M.mat_from_quat(q[0])}
	if f >= t[n - 1]: return {"pos": p[n - 1], "R": M.mat_from_quat(q[n - 1])}
	var i := 0
	while f > t[i + 1]: i += 1
	var h := t[i + 1] - t[i]; var u := (f - t[i]) / h; var u2 := u * u; var u3 := u2 * u; var h01 := -2.0 * u3 + 3.0 * u2; var h10 := (u3 - 2.0 * u2 + u) * h; var h11 := (u3 - u2) * h
	var step := Q.qconj(q[i]) * q[i + 1]
	return {"pos": p[i] * (2.0 * u3 - 3.0 * u2 + 1.0) + m[i] * h10 + p[i + 1] * h01 + m[i + 1] * h11,
		"R": M.mat_from_quat(q[i] * Q.qexp(Q.qlog(step) * h01 + w[i] * h10 + Q.qrot(step, w[i + 1]) * h11))}
