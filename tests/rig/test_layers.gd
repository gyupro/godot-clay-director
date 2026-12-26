extends "res://tests/rig/lib.gd"
## Stacks of strips against Blender's NLA, and the same as an Animation played by an AnimationPlayer on a Skeleton3D.   License: AGPL-3.0-or-later (godot_clay).

const Armature := preload("res://addons/godot_clay/rig/armature.gd")
const Bind := preload("res://addons/godot_clay/rig/bind.gd")
const FCurve := preload("res://addons/godot_clay/rig/fcurve.gd")
const Nla := preload("res://addons/godot_clay/rig/nla.gd")

func _initialize() -> void:
	await process_frame       # a Skeleton3D tells where its bones are only inside the tree, and the tree begins with the first frame
	var ref: Dictionary = load_json(arg("ref")); var actions: Array[Dictionary] = []; var a := Armature.new(); a.add("a", Vector3.ZERO, Vector3(0, 0, 0.4)); a.add("b", Vector3.ZERO, Vector3(0, 0.1, 0.7), 0.0, "a", true)
	for act: Dictionary in ref.actions:
		var bones := {}
		for bone: String in act: bones[bone] = {}; for ch: String in act[bone]: bones[bone][ch] = act[bone][ch].map(_curve)
		actions.append({"bones": bones})
	for n: int in ref.cases.size():
		var c: Dictionary = ref.cases[n]; var tracks := []
		for t: Dictionary in c.tracks:
			var strips := []
			for s: Dictionary in t.strips: var o := s.duplicate(); o.action = actions[int(s.action)]; o.influence = _curve(s.influence) if s.has("influence") else 1.0; strips.append(o); var f: Dictionary = Nla.full(o); value(c.kind, f.end, s.end, 1e-3, "%d: the end of a strip" % n)
			tracks.append({"strips": strips})
		for w: Array in c.want:
			var p: RefCounted = Nla.pose_at(a, tracks, w[0])
			for i in 2:
				var v: Array = w[1]["ab"[i]]; var q := Quaternion(v[1][1], v[1][2], v[1][3], v[1][0]).normalized() if i == 0 else Nla.Euler.to(Vector3(v[1][0], v[1][1], v[1][2]) * 180.0 / PI); var tag := "%d frame %.3f bone %d" % [n, w[0], i]
				near(c.kind, p.loc[i], v3(v[0]), tag); near(c.kind + ", size", p.size[i], v3(v[2]), tag)
				for k in 3: seen(c.kind, "r", degrees(Basis(p.rot[i])[k], Basis(q)[k]), ANGLE, tag)
		if c.kind == "three tracks" and n % 5 == 0: _played(a, tracks, n)
	done("rig layers")

static func _curve(keys: Variant) -> RefCounted: return FCurve.from(keys.map(func(k: Array) -> Dictionary: return {"frame": k[0], "value": k[1], "interpolation": "linear"})) if keys != null else null

func _played(a: RefCounted, tracks: Array, n: int) -> void:
	var top := Node3D.new(); root.add_child(top); var sk: Skeleton3D = Bind.skeleton_of(a); sk.name = "Bones"; top.add_child(sk); var player := AnimationPlayer.new(); top.add_child(player); var lib := AnimationLibrary.new(); lib.add_animation("all", Nla.to_animation(a, tracks, 1, 100, 24.0, "Bones")); player.add_animation_library("", lib); player.play("all")
	for f in range(1, 101, 7):
		player.seek((f - 1) / 24.0, true); var want: Array[Transform3D] = Nla.pose_at(a, tracks, f).frames()
		for i in 2: near("as an animation", sk.get_bone_global_pose(i).origin, want[i].origin, "%d frame %d" % [n, f]); near("as an animation", sk.get_bone_global_pose(i) * Vector3(0.1, 0.3, 0.1), want[i] * Vector3(0.1, 0.3, 0.1), "%d frame %d, on the bone" % [n, f], 2e-4)
	top.free()
