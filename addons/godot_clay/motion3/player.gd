extends RefCounted
## Plays a take (take.gd) on a figure and its scene objects: apply(f) writes frame f and nothing else, so any frame can be shown in any order.
##   figure   a Skeleton3D, or a node with one under it. The rig's own bones (rig_model.gd, or a Mixamo X Bot / Y Bot file) take the take's local rotations as
##            they are. A skeleton of its own (import_character below) is driven through the bind offsets of its adapter: every bone the adapter does not
##            map (twists, metacarpals, a root) stays at its bind and rides its parent.
##   objects  {id: Node3D}: placed in the world by the take's tracks, shown and hidden by `vis`; a track's `lvl` (a prop's level) goes to level(id).
## The character stands at the take's placement: apply() puts the figure there unless keep_place is set (then the figure stays where the scene put it).
## Ported from CozyClay 3.3.10 src/motion3/playback.js, character-playback.js and character-import.js (AGPL-3.0-or-later).
##
##   var player := Player.new(); player.setup(take, $Figure, {"ball": $Ball}); player.apply(48)

const Take := preload("res://addons/godot_clay/motion3/take.gd")
const TakeEdit := preload("res://addons/godot_clay/motion3/take_edit.gd")
const Baked := preload("res://addons/godot_clay/motion3/take_baked.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Adapt := preload("res://addons/godot_clay/motion3/rigs/adapt.gd")
const Reader := preload("res://addons/godot_clay/motion3/rigs/read_skeleton.gd")
const Retarget := preload("res://addons/godot_clay/motion3/rigs/retarget.gd")
const RigModel := preload("res://addons/godot_clay/motion3/rig_model.gd")
const Templates := preload("res://addons/godot_clay/motion3/rigs/templates.gd")

static var _imported := {}           # model id -> {raw, sources, report, sk, plan}

var take := {}
var figure: Node3D
var bones: Skeleton3D
var objects := {}
var keep_place := false
var fists := false                   # close a hand of a drawn figure while the take says it carries something
var error := ""
var _at := PackedInt32Array()        # take bone -> skeleton bone, or -1
var _plan := {}                      # an imported rig's registered data
var _unit := 1.0                     # metres per unit of the skeleton
var _to_figure := Transform3D()      # skeleton space -> the figure's placement frame, for an imported rig

# ------------------------------------------------------------------ a character with a skeleton of its own
static func is_imported(model: Variant) -> bool: return model is String and _imported.has(model)

## Reads the skeleton under `node` and makes it a rig takes can be compiled for: {model, report, sk} or {error}. key: what names this file (its path);
## template: a naming convention to force ("" detects it). Refused, because the player could not drive them: no bones, two bones of one name, a joint with
## a scale. opts: humanoid ({human bone: bone name}), units ("cm" | "m").
static func import_character(node: Node, key: String, template := "", opts := {}) -> Dictionary:
	var s := find_skeleton(node)
	if s == null or s.get_bone_count() == 0: return {"error": "That file has no skeleton: import it as a prop instead"}
	if template != "" and not template in Templates.IDS: return {"error": "no skeleton template \"%s\" (%s)" % [template, ", ".join(PackedStringArray(Templates.IDS))]}
	var read := Reader.read_skeleton(s, opts)
	if read.has("error"): return read
	var names := {}
	for n: String in read.sources: names[n] = true
	if names.size() != read.sources.size(): return {"error": "That skeleton has two bones with the same name"}
	# the player writes the file's own rotations and offsets and never a joint's scale, so a scaled joint would draw off size
	if read.scaled.size(): return {"error": "The bone %s has a scale: apply the scale in the modelling tool and export again" % read.scaled[0]}
	var model := "rig-%s-%s" % [key.sha256_text().left(16), template if template != "" else "auto"]; var adapted := Adapt.adapt_rig(read.raw.merged({"model": model}, true), template)
	if adapted.has("error"): return {"error": "That skeleton cannot be driven: %s" % adapted.error}
	var bad := Rigs.ensure_rig(model, adapted.rig)
	if bad != "": return {"error": bad}
	var sk := Rigs.skeleton_for(model); var plan := Retarget.plan(read.raw, adapted.report, sk)
	if plan.has("error"): return plan
	_imported[model] = {"raw": read.raw, "sources": read.sources, "report": adapted.report, "sk": sk, "plan": plan}
	return {"model": model, "report": adapted.report, "sk": sk}

static func find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D: return n
	if n != null: for c in n.get_children(): var s := find_skeleton(c); if s != null: return s
	return null

## A bone's name without its namespace and separators: "mixamorig:LeftArm", "mixamorig_LeftArm" -> "leftarm".
static func plain_name(n: String) -> String: return n.to_lower().replace("mixamorig", "").replace(":", "").replace("_", "").replace(" ", "").replace(".", "")

# ------------------------------------------------------------------ playing
## "" or why this take cannot play on this figure. p_take may carry a timing edit (`edit`) and merged keys (`baked`): they are played.
func setup(p_take: Dictionary, p_figure: Node3D, p_objects := {}) -> String:
	error = ""; objects = p_objects; figure = p_figure; _at = PackedInt32Array(); _plan = {}; take = {}
	if not Take.is_take(p_take): error = "not a take (schema %s)" % Take.SCHEMA; return error
	take = TakeEdit.render(Baked.apply(p_take)); bones = find_skeleton(p_figure)
	if bones == null: error = "the figure has no Skeleton3D"; return error
	if _imported.has(take.rig):
		_plan = _imported[take.rig]
		for n: String in _plan.sources: _at.append(bones.find_bone(n))
		if not -1 in _at:
			# the file's top joint's parent space in the placement frame: canonical metres = axes x k x raw + shift
			var p: Dictionary = _plan.plan; var B: PackedFloat64Array = p.B; var b := Basis(Vector3(B[0], B[3], B[6]), Vector3(B[1], B[4], B[7]), Vector3(B[2], B[5], B[8])); _to_figure = Transform3D(b * Basis.from_scale(Vector3.ONE * p.k), Vector3(p.shift[0], p.shift[1], p.shift[2])); return ""
		error = "the figure lacks the bone %s of its imported rig" % _plan.sources[_at.find(-1)]; return error
	var here := {}; var lost := []
	for i in bones.get_bone_count(): var n := plain_name(bones.get_bone_name(i)); if not here.has(n): here[n] = i
	for n: String in take.bones: _at.append(here.get(plain_name(n), -1)); if _at[-1] < 0 and not n.ends_with("_End") and not n.ends_with("4"): lost.append(n)
	if lost.size(): error = "the figure has no bone %s: a take of rig %s plays on that rig's bones (import_character makes a rig of another skeleton)" % [", ".join(PackedStringArray(lost)), take.rig]; return error
	# the file's own units: how long its thigh is against the rig's
	var sk := Rigs.skeleton_of(take)
	if sk == null: error = "no rig '%s' here: a take of an imported character needs import_character first" % str(take.get("rig", "")); return error
	_unit = sk.rest_local_pos[sk.index.LeftLeg].length() / maxf(1e-9, bones.get_bone_rest(_at[take.bones.find("LeftLeg")]).origin.length())
	return ""

func frame_count() -> int: return int(take.get("frameCount", 0))
func fps() -> float: return float(take.get("fps", 24))

## The figure's own bind pose again.
func restore_bind() -> void: if bones != null: bones.reset_bone_poses()

func apply(f: float) -> void:
	if error != "" or take.is_empty(): return
	var i := Take.frame_of(take, f)
	if not keep_place and figure != null: var at: Dictionary = take.placement; figure.position = Vector3(at.position[0], at.position[1], at.position[2]); figure.rotation = Vector3(0, deg_to_rad(float(at.get("yaw", 0.0))), 0)
	if _plan.is_empty(): _own_bones(i)
	else: _other_bones(i)
	var held := {"l": false, "r": false}
	for id: String in take.objects:
		var t: Dictionary = take.objects[id]; var node: Node3D = objects.get(id)
		if node == null: continue
		var o := Take.object_at(take, id, i)
		if o.pos != null:
			var place := Transform3D(Basis((o.quat as Quaternion).normalized()) * Basis.from_scale(node.basis.get_scale()), o.pos)
			if node.is_inside_tree(): node.global_transform = place
			else: node.transform = place
		if o.visible != null: node.visible = o.visible
		if o.level != null: node.set_meta("clay_level", o.level)
		if t.has("hold") and t.hold[i] > 0: for side: String in _sides_near(o.pos): held[side] = true
	if fists and figure.has_meta("clay_rig"): RigModel.set_grip(figure, held.l, held.r)

func level(id: String) -> float: var n: Node3D = objects.get(id); return float(n.get_meta("clay_level", 1.0)) if n != null else 1.0

## The hands whose knuckles are within 12 cm of a carried prop's origin, or the nearer one when neither is.
func _sides_near(p: Variant) -> Array:
	if p == null or not bones.is_inside_tree(): return []
	var d := {}
	for row: Array in [["l", "LeftHandMiddle1"], ["r", "RightHandMiddle1"]]: var b: int = _at[take.bones.find(row[1])] if take.bones.has(row[1]) else -1; d[row[0]] = (bones.global_transform * bones.get_bone_global_pose(b)).origin.distance_to(p) if b >= 0 else INF
	var near := ["l", "r"].filter(func(s: String) -> bool: return d[s] < 0.12)
	return near if near.size() else ["l" if d.l < d.r else "r"]

func _own_bones(f: int) -> void:
	var hips: int = take.bones.find("Hips")
	for b: int in take.bones.size():
		var i := _at[b]
		if i < 0: continue
		bones.set_bone_pose_rotation(i, Take.quat_at(take, f, b).normalized())
		# a take never moves a bone except the hips: every other one goes back to its bind offset
		bones.set_bone_pose_position(i, Take.hips_at(take, f) / _unit if b == hips else bones.get_bone_rest(i).origin)

func _other_bones(f: int) -> void:
	var pose := Retarget.pose_of(_plan.plan, Take.pose(take, _plan.sk, f))
	for i in _at.size():
		var q: Variant = pose.quats[i]; bones.set_bone_pose_rotation(_at[i], Quaternion(q[0], q[1], q[2], q[3]).normalized() if q != null else bones.get_bone_rest(_at[i]).basis.get_rotation_quaternion())
		var p: Array = pose.hips.position; bones.set_bone_pose_position(_at[i], Vector3(p[0], p[1], p[2]) if i == pose.hips.bone else bones.get_bone_rest(_at[i]).origin)
	# whatever stands between the figure and the skeleton (a file's own root), the skeleton's space sits where the adapter put it
	var up := Transform3D(); var n := bones.get_parent()
	while n != null and n != figure and n is Node3D: up = (n as Node3D).transform * up; n = n.get_parent()
	if bones != figure: bones.transform = up.affine_inverse() * _to_figure

## What a camera asks for: where the figure stands at frame f, in the world: {x, y, z, yaw, ex, ey, ez, vx, vy, vz}. Reads no node.
func subject(f: float) -> Dictionary:
	var sk := Rigs.skeleton_for(take.rig); var i := Take.frame_of(take, f)
	if sk == null: return {}
	var at := func(k: int) -> Array:
		var s := Take.pose(take, sk, k); var base := Transform3D(Basis(Vector3.UP, deg_to_rad(float(take.placement.get("yaw", 0.0)))), Vector3(take.placement.position[0], take.placement.position[1], take.placement.position[2])); var h: int = sk.index.Head; var eyes := s.P[h] + s.R[h] * sk.rest_world_rot[h].transposed() * (Vector3(0, 0.09, 0.1) * sk.rig_scale("hips"))
		var face := s.R[sk.index.Hips] * sk.rest_world_rot[sk.index.Hips].transposed() * Vector3.BACK; return [base * s.P[sk.index.Hips], base * eyes, base.basis * face]
	var a: Array = at.call(maxi(i - 1, 0)); var b: Array = at.call(i); var c: Array = at.call(mini(i + 1, frame_count() - 1)); var v: Vector3 = (c[0] - a[0]) * fps() / maxf(1.0, mini(i + 1, frame_count() - 1) - maxi(i - 1, 0))
	return {"x": b[0].x, "y": float(take.placement.position[1]), "z": b[0].z, "yaw": atan2(b[2].x, b[2].z), "ex": b[1].x, "ey": b[1].y, "ez": b[1].z, "vx": v.x, "vy": 0.0, "vz": v.z}
