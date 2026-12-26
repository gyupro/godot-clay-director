extends RefCounted
## CozyClay 3.3's own figure on the bones of a rig: no model file is needed. The bones are the rig's (metres, its T-pose as the rest), the skin is one of
## the drawn looks (figure/looks.gd). A drawn part hangs on one of the look's 17 joints; the rig has finer bones under some of them (a second spine bone,
## the shoulders, the toes), so such a part is cut into small triangles and each goes to the nearest bone among them. Fingers are left out: a hand is one
## piece, half closed, or a fist while it holds something (set_grip).
## Answers a Node3D: Skeleton3D "Skeleton" (bones named as the rig names them, "Hips", "LeftArm", ...) with the meshes Figure_Surface (the body),
## Figure_Joints (the dark parts: soles, eyes), Figure_LeftOpen / _LeftFist / _RightOpen / _RightFist, and Figure_Ink (the edge lines).
## Ported from CozyClay 3.3.10 src/rig-model.js (AGPL-3.0-or-later).
##
##   const RigModel := preload("res://addons/godot_clay/motion3/rig_model.gd")
##   add_child(RigModel.build("x-bot-tpose", {"look": "cube"}))      # look, tint, colour, size, ink, name

const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")
const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
const Looks := preload("res://addons/godot_clay/motion3/figure/looks.gd")
const J := preload("res://addons/godot_clay/motion3/figure/joints.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const EDGE := 0.02               # longest edge of a skin triangle where a part is shared between bones (m)

## Per look joint: the bones that share its parts, [{bone, a, b}] with each bone's stretch at the bind: the joint's own bone and every one under it down
## to the next joint that has a child to run to.
static func _carriers(sk: Sk) -> Dictionary:
	var kids := []; var out := {}; var joints := J.names()
	for i in sk.names.size(): kids.append([])
	for i in sk.names.size(): if sk.parent[i] >= 0: kids[sk.parent[i]].append(i)
	for joint: String in joints:
		var own := sk.at(joint); var open := [own]; var list := []
		while open.size():
			var i: int = open.pop_back()
			if kids[i].size() or i == own: list.append({"bone": i, "a": sk.rest_world_pos[i], "b": sk.rest_world_pos[kids[i][0]] if kids[i].size() else sk.rest_world_pos[i]})
			for c: int in kids[i]: var n: String = sk.names[c]; if not n in joints and not ["HandThumb", "HandIndex", "HandMiddle", "HandRing", "HandPinky"].any(func(f: String) -> bool: return f in n): open.append(c)
		out[joint] = list
	return out

## Every triangle cut until no edge is longer than `edge`; positions, normals and colours kept.
static func _cut(g: G.Geo, edge: float) -> G.Geo:
	var o := G.Geo.new(); var coloured := g.col.size() == g.pos.size()
	for i in range(0, g.pos.size(), 3):
		var most := maxf(g.pos[i].distance_to(g.pos[i + 1]), maxf(g.pos[i + 1].distance_to(g.pos[i + 2]), g.pos[i + 2].distance_to(g.pos[i]))); var n := maxi(1, ceili(most / edge - 1e-6))
		var put := func(u: int, v: int) -> void:
			var a := 1.0 - (u + v) / float(n); var b := u / float(n); var c := v / float(n); o.pos.append(g.pos[i] * a + g.pos[i + 1] * b + g.pos[i + 2] * c); o.nor.append(g.nor[i] * a + g.nor[i + 1] * b + g.nor[i + 2] * c)
			if coloured: o.col.append(g.col[i])
		for u in n: for v in n - u:
			put.call(u, v); put.call(u + 1, v); put.call(u, v + 1)
			if u + v + 1 < n: put.call(u + 1, v); put.call(u + 1, v + 1); put.call(u, v + 1)
	return o

static func _nearest(list: Array, p: Vector3) -> int:
	var best := INF; var out: int = list[0].bone
	for c: Dictionary in list: var d := Geometry3D.get_closest_point_to_segment(p, c.a, c.b).distance_squared_to(p); if d < best: best = d; out = c.bone
	return out

## The look's parts at a rig's bind: [{geo (metres, bind world), bones (one per triangle), tone, hand, joint, ink: line points, ink_bone}].
## size: the body's size as a share of the rig's own (sized rigs): the parts grow with it.
static func parts_on(sk: Sk, look: String, size := 1.0) -> Array:
	var share := _carriers(sk); var turn := J.data().turn as Dictionary; var out := []
	for p: Dictionary in Looks.parts(look):
		var i := sk.at(p.joint)
		if i < 0: continue
		# a look's joint turn is its world turn from the rest its parts were drawn in
		var r := sk.rest_world_rot[i] * Basis(turn[p.joint] as Quaternion).transposed(); var t := Transform3D(r.orthonormalized().scaled(Vector3.ONE * size), Vector3.ZERO); t.origin = sk.rest_world_pos[i] - t.basis * J.rest(p.joint)
		var g := Looks._moved(p.geo, t); var list: Array = share[p.joint]; var bones := PackedInt32Array(); var ink := PackedVector3Array()
		if p.get("ink"): ink = Looks.edges(g)
		for m: Vector3 in p.get("marks", []): ink.append(t * m)
		if list.size() > 1: g = _cut(g, EDGE * size)
		for k in range(0, g.pos.size(), 3): bones.append(list[0].bone if list.size() == 1 else _nearest(list, (g.pos[k] + g.pos[k + 1] + g.pos[k + 2]) / 3.0))
		out.append({"geo": g, "bones": bones, "tone": p.tone, "hand": p.hand, "joint": p.joint, "ink": ink, "list": list, "edge": EDGE * size, "double": p.get("double", false)})
	return out

## The same few numbers until there are n: a figure has hundreds of thousands of corners, and one by one they take seconds.
static func _over_and_over(few: Variant, n: int) -> Variant:
	while few.size() < n: few.append_array(few.duplicate())
	few.resize(n); return few
## One surface per tone, in the look's own material (look/clay_look.gd), so a stage lights the figure as it lights everything else.
static func _array_mesh(parts: Array, colours: Dictionary, double := false) -> ArrayMesh:
	var m := ArrayMesh.new(); var tones := []
	for p: Dictionary in parts: if not p.tone in tones: tones.append(p.tone)
	for tone: String in tones:
		var pos := PackedVector3Array(); var nor := PackedVector3Array(); var col := PackedColorArray(); var bones := PackedInt32Array(); var weights := PackedFloat32Array(); var a := []; a.resize(Mesh.ARRAY_MAX)
		for p: Dictionary in parts:
			if p.tone != tone or p.geo.pos.is_empty(): continue
			var g: G.Geo = p.geo; var white := PackedColorArray()
			if g.col.is_empty(): white.resize(g.pos.size()); white.fill(Color.WHITE)
			pos.append_array(g.pos); nor.append_array(g.nor); col.append_array(white if g.col.is_empty() else g.col)
			if p.bones.count(p.bones[0]) == p.bones.size(): bones.append_array(_over_and_over(PackedInt32Array([p.bones[0], 0, 0, 0]), g.pos.size() * 4))
			else: for b: int in p.bones: bones.append_array([b, 0, 0, 0, b, 0, 0, 0, b, 0, 0, 0])
		if pos.is_empty(): continue
		for i in range(1, pos.size(), 3):          # three's front faces run counter-clockwise, Godot's clockwise
			var v := pos[i]; pos[i] = pos[i + 1]; pos[i + 1] = v; v = nor[i]; nor[i] = nor[i + 1]; nor[i + 1] = v; var c := col[i]; col[i] = col[i + 1]; col[i + 1] = c
		weights = _over_and_over(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), pos.size() * 4)
		a[Mesh.ARRAY_VERTEX] = pos; a[Mesh.ARRAY_NORMAL] = nor; a[Mesh.ARRAY_COLOR] = col; a[Mesh.ARRAY_BONES] = bones; a[Mesh.ARRAY_WEIGHTS] = weights
		var mat := ClayLook.look_material({"material": "clay", "color": colours.get(tone, colours.body), "vertex_colors": true, "double_sided": double}, {"roughness": colours.roughness}); mat.render_priority = 1 if double else 0
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); m.surface_set_material(m.get_surface_count() - 1, mat)
	return m

static func _ink_mesh(parts: Array, colour: Color) -> ArrayMesh:
	var pos := PackedVector3Array(); var bones := PackedInt32Array(); var weights := PackedFloat32Array(); var a := []; a.resize(Mesh.ARRAY_MAX); var m := ArrayMesh.new(); var mat := StandardMaterial3D.new()
	for p: Dictionary in parts:
		for i in range(0, p.ink.size(), 2):
			# a line over two bones bends where the skin does: it is cut as finely
			var from: Vector3 = p.ink[i]; var to: Vector3 = p.ink[i + 1]; var n := 1 if p.list.size() == 1 else maxi(1, ceili(from.distance_to(to) / p.edge - 1e-6))
			for piece in n:
				var a0 := from.lerp(to, piece / float(n)); var a1 := from.lerp(to, (piece + 1) / float(n)); var b: int = p.list[0].bone if p.list.size() == 1 else _nearest(p.list, (a0 + a1) * 0.5)
				for v: Vector3 in [a0, a1]: pos.append(v); bones.append_array([b, 0, 0, 0]); weights.append_array([1.0, 0.0, 0.0, 0.0])
	if pos.is_empty(): return null
	mat.albedo_color = colour; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; a[Mesh.ARRAY_VERTEX] = pos; a[Mesh.ARRAY_BONES] = bones; a[Mesh.ARRAY_WEIGHTS] = weights; m.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, a); m.surface_set_material(0, mat); return m

## A Skeleton3D with a rig's bones: metres, the rig's own local rotations, its bind as the rest. The skeleton's space is the character's placement frame.
static func skeleton_node(sk: Sk) -> Skeleton3D:
	var out := Skeleton3D.new(); out.name = "Skeleton"
	for n in sk.names: out.add_bone(n)
	for i in sk.names.size(): if sk.parent[i] >= 0: out.set_bone_parent(i, sk.parent[i])
	for i in sk.names.size():
		var p := sk.parent[i]; var here := Transform3D(sk.rest_world_rot[i], sk.rest_world_pos[i]); out.set_bone_rest(i, here if p < 0 else Transform3D(sk.rest_world_rot[p], sk.rest_world_pos[p]).affine_inverse() * here)
	out.reset_bone_poses(); return out

## The figure of `model` ("x-bot-tpose", "y-bot-tpose", or a registered rig). spec (all optional): look (figure/looks.gd NAMES), size (1: the rig's own
## body), tint, colour, ink (false: no edge lines), name, position, rot (degrees). null when motion3 cannot drive the model.
static func build(model := "x-bot-tpose", spec := {}) -> Node3D:
	var size := float(spec.get("size", 1.0)); var sk := Rigs.skeleton_at(model, size)
	if sk == null: push_warning("rig_model: no rig named '%s'" % model); return null
	var look: String = spec.get("look", Looks.DEFAULT); var tint: Variant = spec.get("tint"); var own: Variant = spec.get("colour")
	if not look in Looks.NAMES: push_warning("rig_model: no look named '%s' (%s); drawn as '%s'" % [look, ", ".join(PackedStringArray(Looks.NAMES)), Looks.DEFAULT]); look = Looks.DEFAULT
	var colours := Looks.colours(look, Color(tint) if tint is String or tint is Color else Color(Looks.TINT), Color(own) if own is String or own is Color else null); var parts := parts_on(sk, look, sk.rig_scale("hips"))
	var root := Node3D.new(); root.name = str(spec.get("name", "Figure")); var bones := skeleton_node(sk); root.add_child(bones); var skin := bones.create_skin_from_rest_transforms()
	var groups := {"Figure_Surface": parts.filter(func(p: Dictionary) -> bool: return p.hand.is_empty() and p.tone == "body"), "Figure_Joints": parts.filter(func(p: Dictionary) -> bool: return p.tone != "body")}
	for side: String in ["Left", "Right"]: for shape: String in ["Open", "Fist"]: groups["Figure_%s%s" % [side, shape]] = parts.filter(func(p: Dictionary) -> bool: return p.hand == [side, shape.to_lower()])
	for n: String in groups:
		if groups[n].is_empty(): continue
		_hang(bones, skin, n, _array_mesh(groups[n], colours, n == "Figure_Joints"), not n.ends_with("Fist"))
		var ink: ArrayMesh = _ink_mesh(groups[n], colours.get("ink", Color.BLACK)) if spec.get("ink", true) and colours.has("ink") else null
		if ink != null: _hang(bones, skin, n.replace("Figure_", "Ink_"), ink, not n.ends_with("Fist")).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.set_meta("clay_rig", sk.model); root.set_meta("clay_look_skip", true); root.position = _v3(spec.get("position")); root.rotation.y = deg_to_rad(float(spec.get("rot", 0.0))); return root

static func _v3(v: Variant) -> Vector3: return v if v is Vector3 else Vector3(v[0], v[1], v[2]) if v is Array else Vector3.ZERO
static func _hang(bones: Skeleton3D, skin: Skin, n: String, mesh: ArrayMesh, shown: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.name = n; mi.mesh = mesh; mi.visible = shown; mi.extra_cull_margin = 4.0; mi.set_meta("clay_look_skip", true); bones.add_child(mi); mi.skin = skin; mi.skeleton = NodePath(".."); return mi

## A fist on each hand that holds something.
static func set_grip(figure: Node3D, left: bool, right: bool) -> void:
	for row: Array in [["Left", left], ["Right", right]]: for n: String in ["Figure_", "Ink_"]:
		var open := figure.get_node_or_null("Skeleton/%s%sOpen" % [n, row[0]]); var fist := figure.get_node_or_null("Skeleton/%s%sFist" % [n, row[0]])
		if open != null and fist != null: open.visible = not row[1]; fist.visible = row[1]

## How tall a figure of a look stands with the arms down (m).
static func standing_height(look := Looks.DEFAULT, size := 1.0) -> float: return snappedf(Looks.STANDS.get(look, Looks.STANDS.block) * size, 0.001)
