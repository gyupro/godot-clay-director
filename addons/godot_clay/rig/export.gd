extends RefCounted
## A character out into a GLB: skeleton, skin and movement, for Blender, a browser or another project. License: AGPL-3.0-or-later (godot_clay).
##
##   Export.save("hero.glb", armature, [{"mesh": mesh, "weights": weights}], {"walk": Nla.to_animation(armature, tracks, 1, 48)})
##
## parts: as rig/import.gd gives them, or {name, mesh, weights} made here; an animation's tracks go to "Skeleton3D:<bone>".

const Bind := preload("res://addons/godot_clay/rig/bind.gd")

## "" when it is written, else what is wrong.
static func save(path: String, armature: RefCounted, parts: Array, animations := {}, fps := 24.0) -> String:
	var top := scene(armature, parts, animations)
	if top == null: return "the armature or the weights are none: " + "; ".join(armature.check())
	var doc := GLTFDocument.new(); var state := GLTFState.new(); state.bake_fps = fps; var rc := doc.append_from_scene(top, state)
	if rc == OK: rc = doc.write_to_filesystem(state, path)
	top.free(); return "" if rc == OK else "cannot write %s (%s)" % [path, error_string(rc)]

## The same as nodes: a Node3D with a Skeleton3D, the meshes under it and an AnimationPlayer.
static func scene(armature: RefCounted, parts: Array, animations := {}) -> Node3D:
	var top := Node3D.new(); top.name = "Character"; var sk: Skeleton3D = null
	for p: Dictionary in parts:
		var made: Dictionary = Bind.bind(p.mesh, armature, p.weights)
		if made.is_empty(): top.free(); return null
		var mi: MeshInstance3D = made.mesh_instance; mi.name = p.get("name", "Mesh")
		if sk == null: sk = made.skeleton
		else: made.skeleton.remove_child(mi); sk.add_child(mi); made.skeleton.free()
	if sk == null: sk = Bind.skeleton_of(armature); sk.transform = armature.object
	sk.name = "Skeleton3D"; top.add_child(sk); var player := AnimationPlayer.new(); player.name = "AnimationPlayer"; var lib := AnimationLibrary.new()
	for n: String in animations: lib.add_animation(n, animations[n])
	player.add_animation_library("", lib); top.add_child(player)
	for n: Node in top.find_children("*", "", true, false): n.owner = top
	return top
