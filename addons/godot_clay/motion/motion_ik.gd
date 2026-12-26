extends RefCounted
## addons/godot_clay/motion/motion_ik.gd — analytic limb IK. License: AGPL-3.0-or-later (godot_clay).
##
## two_bone() is ported from godot_cartoon project/acting/rig.gd (the author's own project); limb() turns its joints
## into bone rotations for a humanoid skeleton (thigh / shin, upper arm / forearm) instead of that project's 23-bone rig.
##
## Why not Godot 4.7's TwoBoneIK3D / LookAtModifier3D here: a SkeletonModifier3D solves from target NODES during the
## skeleton's deferred update and its result is transient (the unmodified pose is restored afterwards), so it is not
## there inside evaluate(f), where the next layers need the solved joints at once (hips that come down when a leg
## cannot reach its plant, the foot's own orientation, the palm on a surface, sockets other figures reach for, and the
## tests that read bone transforms). These few lines are a closed form: the same input gives the same bits.

## joints of a two-bone chain: [middle, end]. The end is clamped to what the chain can reach.
static func two_bone(root: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3) -> Array:
	var dv := target - root
	var dist := dv.length()
	if dist < 1e-9:
		dv = Vector3.DOWN
		dist = 1.0
	var dir := dv / dist
	var reach: float = clampf(dist, absf(l1 - l2) * 1.001 + 1e-6, (l1 + l2) * 0.999)
	var end := root + dir * reach
	var a := (l1 * l1 - l2 * l2 + reach * reach) / (2.0 * reach)
	var h := sqrt(maxf(0.0, l1 * l1 - a * a))
	var bend := pole - dir * pole.dot(dir)
	if bend.length() < 1e-6:
		bend = dir.cross(Vector3.RIGHT)
	return [root + dir * a + bend.normalized() * h, end]


## an orthonormal frame whose X is d and whose Y is the part of `bend` across it
static func frame(d: Vector3, bend: Vector3) -> Basis:
	var x := d.normalized()
	var y := bend - x * bend.dot(x)
	if y.length() < 1e-6:
		y = x.cross(Vector3.RIGHT)
		if y.length() < 1e-6:
			y = x.cross(Vector3.UP)
	y = y.normalized()
	return Basis(x, y, x.cross(y))


## Rotations (model space, to be applied to the bones' global REST rotations) that take a limb from its rest joints
## a0 b0 c0, bending toward bend0, to the joints a b c bending toward `pole`: [upper, lower].
static func limb(a0: Vector3, b0: Vector3, c0: Vector3, bend0: Vector3, a: Vector3, b: Vector3, c: Vector3, pole: Vector3) -> Array:
	var m := b - (a + (c - a) * ((b - a).dot(c - a) / maxf((c - a).length_squared(), 1e-12)))
	if m.length() < 1e-4:
		m = pole
	return [frame(b - a, m) * frame(b0 - a0, bend0).inverse(), frame(c - b, m) * frame(c0 - b0, bend0).inverse()]


## the part of q that turns about `axis` (unit)
static func twist(q: Quaternion, axis: Vector3) -> Quaternion:
	var p := axis * Vector3(q.x, q.y, q.z).dot(axis)
	var t := Quaternion(p.x, p.y, p.z, q.w)
	if t.length_squared() < 1e-12:
		return Quaternion.IDENTITY
	return t.normalized()
