extends RefCounted
## What one does with a pose: copy, paste (also onto the other side), between two poses, relax, reset, and from FK to IK and back without a jump.
## License: AGPL-3.0-or-later (godot_clay).
##
##   var clip := Tools.copy(pose, ["arm.L", "hand.L"]); pose = Tools.paste(pose, clip, true)      # now the right arm has it
##   Tools.switch(armature, action, rules, 0, 48, true)                                            # from frame 48 rule 0 (an "ik") leads, and nothing jumps
##
## Every tool gives a new pose and leaves what it was given as it is; switch() writes keys into the action and into the rule's influence.

const Action := preload("res://addons/godot_clay/rig/action.gd")
const Armature := preload("res://addons/godot_clay/rig/armature.gd")
const Constraints := preload("res://addons/godot_clay/rig/constraints.gd")
const FCurve := preload("res://addons/godot_clay/rig/fcurve.gd")
const Ik := preload("res://addons/godot_clay/rig/ik.gd")

## {bone: [place, turn, size]} of the named bones (all when none is named).
static func copy(pose: RefCounted, bones := PackedStringArray()) -> Dictionary:
	var out := {}
	for b: String in (bones if bones.size() else pose.armature.names()): var i: int = pose.armature.at(b); if i >= 0: out[b] = [pose.loc[i], pose.rot[i], pose.size[i]]
	return out

## flipped: what was copied left goes right, mirrored on the plane between them (the two sides have to be built as mirrors, see Armature.symmetrize).
static func paste(pose: RefCounted, clip: Dictionary, flipped := false, bones := PackedStringArray()) -> RefCounted:
	var p: RefCounted = pose.copy()
	for b: String in clip:
		var to: String = Armature.flip_name(b) if flipped else b; var i: int = p.armature.at(to); var c: Array = clip[b]
		if i < 0 or (bones.size() and not to in bones): continue
		var l: Vector3 = c[0]; var q: Quaternion = c[1]; p.slanted.erase(i); p.size[i] = c[2]
		p.loc[i] = Vector3(-l.x, l.y, l.z) if flipped else l; p.rot[i] = Quaternion(q.x, -q.y, -q.z, q.w) if flipped else q
	return p

static func _each(pose: RefCounted, bones: PackedStringArray, how: Callable) -> RefCounted:
	var p: RefCounted = pose.copy()
	for i: int in p.rot.size(): if bones.is_empty() or p.armature.bones[i].name in bones: p.slanted.erase(i); how.call(p, i)
	return p

## The turn at a share of the short way from a to b; below 0 and above 1 it goes on the same way.
static func _slerp(a: Quaternion, b: Quaternion, share: float) -> Quaternion:
	var d := a.inverse() * b; if d.w < 0.0: d = -d
	var v := Vector3(d.x, d.y, d.z); var l := v.length(); return a if l < 1e-12 else (a * Quaternion(v / l, 2.0 * atan2(l, d.w) * share)).normalized()

static func _toward(p: RefCounted, i: int, l: Vector3, q: Quaternion, s: Vector3, share: float) -> void: p.loc[i] += (l - p.loc[i]) * share; p.rot[i] = _slerp(p.rot[i], q, share); p.size[i] += (s - p.size[i]) * share

## Between two poses, 0 = a, 1 = b.
static func breakdown(a: RefCounted, b: RefCounted, factor: float, bones := PackedStringArray()) -> RefCounted: return _each(a, bones, func(p: RefCounted, i: int) -> void: _toward(p, i, b.loc[i], b.rot[i], b.size[i], factor))

## Toward (relax) or away from (push) what would stand between a and b at `share` of the way.
static func relax(pose: RefCounted, a: RefCounted, b: RefCounted, share: float, factor: float, bones := PackedStringArray()) -> RefCounted:
	var m := breakdown(a, b, share); return _each(pose, bones, func(p: RefCounted, i: int) -> void: _toward(p, i, m.loc[i], m.rot[i], m.size[i], factor))

static func push(pose: RefCounted, a: RefCounted, b: RefCounted, share: float, factor: float, bones := PackedStringArray()) -> RefCounted: return relax(pose, a, b, share, -factor, bones)

## Back to rest: all of it, or only "loc", "rot" or "size".
static func reset(pose: RefCounted, bones := PackedStringArray(), what := ["loc", "rot", "size"]) -> RefCounted:
	return _each(pose, bones, func(p: RefCounted, i: int) -> void:
		if "loc" in what: p.loc[i] = Vector3.ZERO
		if "rot" in what: p.rot[i] = Quaternion.IDENTITY
		if "size" in what: p.size[i] = Vector3.ONE)

# ---- FK and IK ------------------------------------------------------------------------------------------------------
static func _with(rules: Array, which: int, influence: float) -> Array: var l := rules.duplicate(); l[which] = l[which].duplicate(); l[which].influence = influence; return l

## Where the goals of rule `which` have to be so that it changes nothing in the pose: {"target": Transform3D, "pole": Transform3D or null}, in the world.
static func fk_to_ik(armature: RefCounted, pose: RefCounted, rules: Array, which: int, frame := 0.0) -> Dictionary:
	var c := Constraints.made(rules[which]); var i: int = armature.at(c.bone); var p: RefCounted = Constraints.solve(armature, pose, _with(rules, which, 0.0), frame); var f: Array[Transform3D] = p.frames(); var ids: PackedInt32Array = Ik.chain(p, i, c); var first := ids[-1]
	var tip: Vector3 = f[i] * Vector3(0, armature.length(c.bone), 0) if c.use_tail else f[i].origin; var turn: Quaternion = p.turn_of(f[ids[0]].basis); var out := {"target": armature.object * Transform3D(Basis(turn), tip), "pole": null}
	if c.pole == null: return out
	var root := f[first].origin; var line := (tip - root).normalized(); var b := f[first].basis.orthonormalized(); var way := b.x * cos(deg_to_rad(c.pole_angle)) + b.z * sin(deg_to_rad(c.pole_angle)); way -= line * way.dot(line)
	if way.length_squared() < 1e-12: way = line.cross(Vector3.RIGHT if absf(line.x) < 0.9 else Vector3.UP)
	var knee := f[ids[0]].origin; var l := 0.0
	for k in ids: l += armature.length(armature.bones[k].name)
	out.pole = armature.object * Transform3D(Basis(), root + line * (knee - root).dot(line) + way.normalized() * l); return out

## The pose whose own turns show what rule `which` makes of it, so that the rule can be let go. shown: the pose with all rules as it is on the screen, where
## that is not solved from `pose` alone (Constraints.played).
static func ik_to_fk(armature: RefCounted, pose: RefCounted, rules: Array, which: int, frame := 0.0, shown: RefCounted = null) -> RefCounted:
	var c := Constraints.made(rules[which]); var f: Array[Transform3D] = (shown if shown else Constraints.solve(armature, pose, rules, frame)).frames(); var p: RefCounted = pose.copy()
	for k in Ik.chain(pose, armature.at(c.bone), c): p.take(k, f[k], f)
	return p

## Keys the change at `frame`: until the frame before all is as it was, from `frame` on rule `which` leads (to_ik) or the bones' own turns do. The goals have
## to be bones of the armature. rules[which].influence becomes an FCurve that steps.
static func switch(armature: RefCounted, action: Dictionary, rules: Array, which: int, frame: int, to_ik: bool, shown: RefCounted = null) -> void:
	var c: Dictionary = rules[which]; var o := Constraints.made(c); var chain := PackedStringArray(); var goals := PackedStringArray()
	var before := Action.pose_at(armature, action, frame - 1); var now := Action.pose_at(armature, action, frame)
	for k in Ik.chain(now, armature.at(o.bone), o): chain.append(armature.bones[k].name)
	for g: Variant in [o.target, o.pole]: if g is String: goals.append(g)
	var lead: RefCounted = c.influence if c.get("influence") is Object else FCurve.new()
	if lead.keys.is_empty(): lead.insert(mini(0, frame - 1), 0.0 if to_ik else float(o.influence), {"interpolation": "constant"})
	c.influence = lead.value(frame) if lead.keys.size() else 0.0; var p := now
	if to_ik:
		var want := fk_to_ik(armature, now, rules, which, frame); p = now.copy()
		for g: Array in [[o.target, want.target], [o.pole, want.pole]]:
			if not g[0] is String or g[1] == null: continue
			var i: int = armature.at(g[0]); var f: Array[Transform3D] = p.frames(); var m: Transform3D = armature.object.affine_inverse() * g[1]; m.basis = m.basis.orthonormalized()
			if g[0] == o.pole or not o.use_rotation: m.basis = f[i].basis
			if o.head_tail and g[0] == o.target: m.origin -= m.basis.y * armature.length(g[0]) * o.head_tail
			p.take(i, m, f)
	else: p = ik_to_fk(armature, now, rules, which, frame, shown)
	for b in [chain, goals]: Action.key(action, before, frame - 1, b); Action.key(action, p, frame, b)
	lead.insert(frame - 1, lead.value(frame - 1), {"interpolation": "constant"}); lead.insert(frame, 1.0 if to_ik else 0.0, {"interpolation": "constant"}); c.influence = lead
