extends RefCounted
## Whole-body angular momentum about the centre of mass. The segments are com.gd's, each a body symmetric about its long axis with
## de Leva's (1996) radii of gyration. Ported from CozyClay 3.3.10 src/motion3/qa/inertia.js (AGPL-3.0-or-later).

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Com := preload("res://addons/godot_clay/motion3/qa/com.gd")
const BODY_MASS := 70.0
## [transverse, longitudinal] radius as a share of the segment's length.
const GYRATION := {"pelvis": [(0.615 + 0.551) / 2, 0.587], "torso": [(0.328 + 0.306) / 2, 0.169], "head": [(0.303 + 0.315) / 2, 0.261],
	"leftUpperArm": [(0.285 + 0.269) / 2, 0.158], "rightUpperArm": [(0.285 + 0.269) / 2, 0.158], "leftForeArmHand": [(0.276 + 0.265) / 2, 0.121], "rightForeArmHand": [(0.276 + 0.265) / 2, 0.121],
	"leftThigh": [0.329, 0.149], "rightThigh": [0.329, 0.149], "leftShankFoot": [(0.255 + 0.249) / 2, 0.103], "rightShankFoot": [(0.255 + 0.249) / 2, 0.103]}

## [{a, b (joints), m (kg), kt2, kl2 (m^2)}], or null when sk lacks a bone.
static func _segments(sk: Sk) -> Variant:
	if not sk.cache.has("segments"):
		var out: Variant = null
		if Com.SEGMENTS.all(func(g: Array) -> bool: return sk.index.has(g[1]) and sk.index.has(g[2])):
			out = Com.SEGMENTS.map(func(g: Array) -> Dictionary:
				var a: int = sk.index[g[1]]; var b: int = sk.index[g[2]]; var l := (sk.rest_world_pos[b] - sk.rest_world_pos[a]).length(); var k: Array = GYRATION[g[0]]
				return {"a": a, "b": b, "m": g[3] * BODY_MASS, "kt2": pow(k[0] * l, 2), "kl2": pow(k[1] * l, 2)})
		sk.cache.segments = out
	return sk.cache.segments

## The rotation vector (axis * angle, rad) of a rotation.
static func rotation_vector(d: Basis) -> Vector3:
	var v := Vector3(d.y.z - d.z.y, d.z.x - d.x.z, d.x.y - d.y.x); var s := v.length() / 2.0; var th := atan2(s, clampf((d.x.x + d.y.y + d.z.z - 1.0) / 2.0, -1.0, 1.0))
	return v * 0.5 if s < 1e-12 else v * (th / (2.0 * s))

static func _centre(s: Sk.State, g: Dictionary) -> Vector3: return (s.P[g.a] + s.P[g.b]) * 0.5
static func _com(segs: Array, s: Sk.State) -> Vector3:
	var c := Vector3.ZERO
	for g: Dictionary in segs: c += _centre(s, g) * g.m
	return c / BODY_MASS

## k * u u^T
static func _outer(u: Vector3, k: float) -> Basis: return Basis(u * (u.x * k), u * (u.y * k), u * (u.z * k))
static func _plus(a: Basis, b: Basis) -> Basis: return Basis(a.x + b.x, a.y + b.y, a.z + b.z)

## {L (kg m^2/s), J (kg m^2), c (m)} at index f of frames (central difference at fps), or null at either end or on a rig without the bones.
static func momentum_of(sk: Sk, frames: Array, f: int, fps: float) -> Variant:
	var segs: Variant = _segments(sk)
	if f < 1 or f > frames.size() - 2 or segs == null: return null
	var before: Sk.State = frames[f - 1].s; var s: Sk.State = frames[f].s; var after: Sk.State = frames[f + 1].s; var dt := 2.0 / fps
	var c := _com(segs, s); var vc := (_com(segs, after) - _com(segs, before)) / dt; var l := Vector3.ZERO; var j := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	for g: Dictionary in segs:
		var r := _centre(s, g) - c; var v := (_centre(after, g) - _centre(before, g)) / dt - vc; var w := rotation_vector(after.R[g.a] * before.R[g.a].transposed()) / dt
		var d := s.P[g.b] - s.P[g.a]; var u := d / (d.length() if d.length() > 0 else 1.0); var own := _plus(Basis.from_scale(Vector3.ONE * (g.m * g.kt2)), _outer(u, g.m * (g.kl2 - g.kt2)))
		l += r.cross(v) * g.m + own * w; j = _plus(j, _plus(own, _plus(Basis.from_scale(Vector3.ONE * (g.m * r.dot(r))), _outer(r, -g.m))))
	return {"L": l, "J": j, "c": c}
