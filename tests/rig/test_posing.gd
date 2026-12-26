extends "res://tests/rig/lib.gd"
## Copying, pasting to the other side and the in-between tools against Blender's; then FK to IK and back in seeded poses of arms and legs, where no joint
## may move by more than 0.1 mm.   License: AGPL-3.0-or-later (godot_clay).

const Action := preload("res://addons/godot_clay/rig/action.gd")
const Armature := preload("res://addons/godot_clay/rig/armature.gd")
const Constraints := preload("res://addons/godot_clay/rig/constraints.gd")
const Pose := preload("res://addons/godot_clay/rig/pose.gd")
const Tools := preload("res://addons/godot_clay/rig/pose_tools.gd")
const JUMP := 1e-4

func _initialize() -> void:
	var ref: Dictionary = load_json(arg("ref")); var a := Armature.new(); for n: String in ref.names: a.add(n, Vector3.ZERO, Vector3.UP)
	for n: int in ref.paste.size(): var c: Dictionary = ref.paste[n]; _same("pasted", Tools.paste(_pose(a, c.onto), Tools.copy(_pose(a, c.from)), c.flipped, PackedStringArray(c.only) if c.only else PackedStringArray()), c.want, str(n))
	for n: int in ref.steps.size():
		var c: Dictionary = ref.steps[n]; var p := _pose(a, c.pose); var x := _pose(a, c.a); var y := _pose(a, c.b); var got: RefCounted
		match c.kind:
			"breakdown": got = Tools.breakdown(x, y, c.factor)
			"relax": got = Tools.relax(p, x, y, c.share, c.factor)
			"push": got = Tools.push(p, x, y, c.share, c.factor)
			_: got = Tools.breakdown(p, y if c.factor > 0.5 else x, absf(c.factor * 2.0 - 1.0))
		_same(c.kind, got, c.want, "%d by %s" % [n, c.factor])
	_mirrored(); _switches(); _keyed(); done("rig posing")

func _pose(a: RefCounted, d: Dictionary) -> RefCounted:
	var p := Pose.new(a)
	for b: String in d: var i: int = a.at(b); var c: Array = d[b]; p.loc[i] = v3(c[0]); p.rot[i] = Quaternion(c[1][1], c[1][2], c[1][3], c[1][0]).normalized(); p.size[i] = v3(c[2])
	return p

func _same(group: String, got: RefCounted, want: Dictionary, what: String) -> void:
	var w := _pose(got.armature, want)
	for i: int in got.rot.size():
		near(group, got.loc[i], w.loc[i], "%s bone %d" % [what, i]); near(group + ", size", got.size[i], w.size[i], "%s bone %d" % [what, i])
		for k in 3: seen(group, "r", degrees(Basis(got.rot[i])[k], Basis(w.rot[i])[k]), ANGLE, "%s bone %d" % [what, i])

func _turn(most: float) -> Quaternion: return Quaternion(Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized(), randf_range(0, most))

## A pose pasted to the other side of a mirrored skeleton stands as its mirror image.
func _mirrored() -> void:
	seed(3); var a := Armature.new(); a.add("hips", Vector3(0, 0.9, 0), Vector3(0, 1.1, 0.02)); a.add("arm.L", Vector3(0.15, 1.4, 0), Vector3(0.4, 1.35, -0.04), 25.0, "hips"); a.add("fore.L", Vector3.ZERO, Vector3(0.65, 1.3, 0.03), -40.0, "arm.L", true); a.symmetrize(["arm.L", "fore.L"])
	for n in 20:
		var p := Pose.new(a); for i in p.rot.size(): p.rot[i] = _turn(1.5); p.loc[i] = Vector3(randf(), randf(), randf()) * 0.1; p.size[i] = Vector3(randf_range(0.8, 1.2), randf_range(0.8, 1.2), randf_range(0.8, 1.2))
		var f: Array[Transform3D] = p.frames(); var g: Array[Transform3D] = Tools.paste(p, Tools.copy(p), true).frames()
		for i in f.size():
			var k: int = a.at(Armature.flip_name(a.bones[i].name)); var o := f[i].origin; near("mirrored", g[k].origin, Vector3(-o.x, o.y, o.z), "%d %s" % [n, a.bones[i].name], 2e-6); var y := f[i].basis.y; near("mirrored", g[k].basis.y, Vector3(-y.x, y.y, y.z), "%d %s, y" % [n, a.bones[i].name], 2e-6)

func _limb(leg: bool) -> RefCounted:
	var a := Armature.new()
	if leg: a.add("hip", Vector3(0, 1, 0), Vector3(0.1, 0.95, 0)); a.add("upper", Vector3(0.1, 0.9, 0), Vector3(0.1, 0.48, 0.02), 0.0, "hip"); a.add("lower", Vector3.ZERO, Vector3(0.1, 0.08, -0.02), 0.0, "upper", true); a.add("end", Vector3.ZERO, Vector3(0.1, 0.0, 0.12), 0.0, "lower", true)
	else: a.add("hip", Vector3(0, 1.4, 0), Vector3(0.15, 1.42, 0)); a.add("upper", Vector3(0.17, 1.42, 0), Vector3(0.45, 1.4, -0.03), 30.0, "hip"); a.add("lower", Vector3.ZERO, Vector3(0.7, 1.4, 0.01), 10.0, "upper", true); a.add("end", Vector3.ZERO, Vector3(0.8, 1.4, 0.02), 0.0, "lower", true)
	a.add("goal", Vector3(0.3, 0.2, 0.5), Vector3(0.3, 0.2, 0.7)); a.add("pole", Vector3(0.1, 0.5, 1.5), Vector3(0.1, 0.5, 1.6)); return a

func _bent(a: RefCounted) -> RefCounted:
	var p := Pose.new(a)
	for b in ["hip", "upper", "end"]: p.rot[a.at(b)] = _turn(1.2)
	p.rot[a.at("lower")] = Quaternion(Vector3.RIGHT, randf_range(0.05, 2.2)) * _turn(0.2 if randf() < 0.5 else 0.0); return p

func _rule(n: int) -> Dictionary: return [{"bone": "lower", "chain": 2}, {"bone": "lower", "chain": 2, "pole": "pole", "pole_angle": 90.0}, {"bone": "end", "chain": 3, "use_rotation": true}, {"bone": "lower", "chain": 2, "pole": "pole", "pole_angle": -35.0, "exact": true}, {"bone": "end", "chain": 3, "use_tail": false}][n % 5].merged({"type": "ik", "target": "goal"})

## The goals put where the limb is: the rule changes nothing. The limb set as the rule has it: without the rule it stays.
func _switches() -> void:
	seed(11)
	for n in 50:
		var a := _limb(n % 2 == 0); var p := _bent(a); var rule := _rule(n); var f: Array[Transform3D] = p.frames(); var want: Dictionary = Tools.fk_to_ik(a, p, [rule], 0); var set := rule.duplicate(); set.target = want.target; if want.pole != null: set.pole = want.pole
		var g: Array[Transform3D] = Constraints.solve(a, p, [set]).frames(); var tag := "%d %s" % [n, rule]
		for i in 4: near("to goals", g[i].origin, f[i].origin, tag, JUMP); near("to goals", g[i] * Vector3(0.05, 0.1, 0.05), f[i] * Vector3(0.05, 0.1, 0.05), tag, JUMP)
		for b in ["goal", "pole"]: p.loc[a.at(b)] = Vector3(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2), randf_range(-0.2, 0.2))
		var led: Array[Transform3D] = Constraints.solve(a, p, [rule]).frames(); var free: Array[Transform3D] = Tools.ik_to_fk(a, p, [rule], 0).frames()
		for i in 4: near("to turns", free[i].origin, led[i].origin, tag, JUMP); near("to turns", free[i] * Vector3(0.05, 0.1, 0.05), led[i] * Vector3(0.05, 0.1, 0.05), tag, JUMP)

## The same with keys: at the frame of the change the limb stands as it would without it, before it nothing is different.
func _keyed() -> void:
	seed(12)
	for n in 50:
		var a := _limb(n % 2 == 1); var act := {}; var rule := _rule(n); var to_ik := n % 4 < 2; rule.influence = 0.0 if to_ik else 1.0
		for f in [1, 12, 24]: Action.key(act, _bent(a) if to_ik or f == 1 else Action.pose_at(a, act, f), f, PackedStringArray(["hip", "upper", "lower", "end"]))
		for f in [1, 12, 24]: var p := Pose.new(a); for b in ["goal", "pole"]: p.loc[a.at(b)] = Vector3(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2), randf_range(-0.2, 0.2)); Action.key(act, p, f, PackedStringArray(["goal", "pole"]))
		var was: Array = [10.0, 14.0, 15.0].map(func(f: float) -> Array[Transform3D]: return Constraints.solve(a, Action.pose_at(a, act, f), [rule], f).frames()); Tools.switch(a, act, [rule], 0, 15, to_ik)
		for k in 3:
			var f: float = [10.0, 14.0, 15.0][k]; var g: Array[Transform3D] = Constraints.solve(a, Action.pose_at(a, act, f), [rule], f).frames()
			for i in 4: near("keyed" if k else "keyed, long before", g[i].origin, was[k][i].origin, "%d frame %d %s" % [n, f, rule.bone], JUMP if k else 0.05)
		value("keyed", rule.influence.value(15), 1.0 if to_ik else 0.0, 0.0, "who leads after"); value("keyed", rule.influence.value(14.9), 0.0 if to_ik else 1.0, 0.0, "who leads before")
