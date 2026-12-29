extends RefCounted
## The things of a scene as nodes: one Node3D for each record, all beside each other under `root`, and every frame each where the original has it then.
## Ported from CozyClay 3.3.10: src/props.jsx, src/pose-fade.js, src/auto-flat.js.   License: AGPL-3.0-or-later (godot_clay).
## An empty, a light and an effect have no mesh: the marks the original draws for them are for its editor and are in no picture of a shot.
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Look := preload("res://addons/godot_clay/stage/thing_look.gd")
const Travel := preload("res://addons/godot_clay/stage/travel.gd")
const Attach := preload("res://addons/godot_clay/stage/attach.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Shapes := preload("res://addons/godot_clay/stage/build/shapes.gd")
const Assets := preload("res://addons/godot_clay/stage/build/assets.gd")
const SculptNode := preload("res://addons/godot_clay/stage/build/sculpt_node.gd")
const WordsNode := preload("res://addons/godot_clay/stage/build/words_node.gd")
const Coplanar := preload("res://addons/godot_clay/stage/coplanar.gd")
const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
const MISSING := "#c2c6c8"            # a card or a model that is not there

## {id: Node3D} of every record, under `root`. assets: {id of a picture or a model: what assets.gd takes}. auto_color: each thing in the plain colour of its id.
static func build(root: Node3D, objects: Array, assets := {}, auto_color := false) -> Dictionary:
	var nodes := {}; var sides := {}; var ranks := Coplanar.ranks(objects, sides)
	for o: Dictionary in Look.capped(objects): var n := thing(o, assets, auto_color, ranks.get(o.id, 0), sides.get(o.id, [])); nodes[o.id] = n; root.add_child(n)
	place(nodes, objects, 0.0); return nodes
## One thing on its own, standing where its record says.
static func thing(o: Dictionary, assets := {}, auto_color := false, rank := 0, sides := []) -> Node3D:
	var node := Node3D.new(); node.name = str(o.id).validate_node_name(); node.set_meta("clay_id", o.id); node.set_meta("clay_kind", o.renderer)
	var flat := ClayLook.auto_color_hex(o.id) if auto_color and o.renderer != Things.CARD else ""; var inside := content(o, assets, flat, rank, sides)
	if inside != null: node.add_child(inside); fade(inside, Things.opacity(o))
	node.transform = M4.to_transform(Travel.authored(o)); return node

static func _mesh(mesh: Mesh, at: Transform3D, m: ShaderMaterial, shadow := true) -> MeshInstance3D:
	var n := MeshInstance3D.new(); n.name = "Mesh"; n.mesh = mesh; n.transform = at; n.material_override = m
	if not shadow or m.get_meta("clay_transmission", false): n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n
## A record's `mottle` {color, much 0..1, size (m), grain 0..1}, stains laid over its colour, as numbers of the shader. Not one of CozyClay's words: a kit writes it.
static func _mottle(o: Dictionary) -> Dictionary:
	var v: Variant = o.get("mottle"); if not v is Dictionary: return {}
	var seed_of := RandomNumberGenerator.new(); seed_of.seed = str(o.id).hash()
	return {"mottle_color": Color.html(str(v.get("color", o.color))), "mottle": Vector3(v.get("much", 1.0), v.get("size", 0.4), v.get("grain", 0.0)),
		"mottle_from": Vector3(seed_of.randf(), seed_of.randf(), seed_of.randf()) * 40.0}
## What a record draws in its own frame, or null. rank, sides: by how many steps it wins over things that share a plane with it, and with which faces (coplanar.gd). The original pulls the
## whole thing, but not in the picture its soft dark is worked out from; here there is one picture for both, so the faces that share no plane stay where they are.
static func content(o: Dictionary, assets := {}, flat := "", rank := 0, sides := []) -> Node3D:
	var kind: String = o.renderer
	if kind in Shapes.KINDS:
		var look := {"material": o.get("material"), "finish": o.get("finish"), "color": o.color, "size": Shapes.extent(kind), "double_sided": kind == "plane"}
		var skin := _mottle(o); if skin.size(): look.variants = ["CLAY_MOTTLE"]
		var m := ClayLook.auto_flat_material(flat) if flat != "" else ClayLook.look_material(SculptNode.pulled(rank, look), skin)
		if rank > 0 and flat == "":
			m.set_shader_parameter("pull", float(rank)); var up := Vector3.ZERO; var down := Vector3.ZERO
			for s: Array in sides:
				if s[1] > 0: up[s[0]] = 1.0
				else: down[s[0]] = 1.0
			if kind != "plane" and sides.size(): m.set_shader_parameter("pull_up", up if up != Vector3.ONE else Vector3(2.0, 2.0, 2.0)); m.set_shader_parameter("pull_down", down)
		return _mesh(Shapes.mesh(kind), Shapes.at(kind), m, kind != "plane")
	match kind:
		Things.CARD:
			var picture := Assets.picture(assets.get(o.get("assetId"))); var up := Transform3D(Basis.IDENTITY, Vector3(0.0, o.height / 2.0, 0.0)); var look := {"material": "clay", "color": o.color if picture != null else MISSING, "double_sided": true}
			# drawn after the solid things, for its soft edge and because it takes no contact shade and no line, where nothing casts a shadow: a second body, only seen by the lights, casts the card's
			look.variants = ["CLAY_CUTOUT"]; var skin := {"roughness": 0.92, "albedo_map": picture} if picture != null else {"roughness": 0.92}; var card := _mesh(Shapes.picture(o.footprint.width, o.height), up, ClayLook.look_material(look, skin))
			look.variants = ["CLAY_MASK"]; var dark := _mesh(card.mesh, Transform3D.IDENTITY, ClayLook.look_material(look, skin)); dark.name = "MeshShadow"; dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; card.add_child(dark); return card
		Things.MODEL:
			var root := Assets.stand(assets.get(o.get("assetId")), o.height, o.get("clay") == true, o.color, flat); if root != null: return root
			var box := BoxMesh.new(); box.size = Vector3(o.footprint.width, o.height, o.footprint.depth); return _mesh(box, Transform3D(Basis.IDENTITY, Vector3(0.0, o.height / 2.0, 0.0)), ClayLook.look_material({"material": "clay", "color": MISSING}, {"roughness": 0.92}))
		Things.SCULPT: return SculptNode.build(o.recipe, o.color, flat, rank)
		WordsNode.Words.KIND: return WordsNode.build(o, flat)
	return null

## See-through as a whole, 1 is solid. Its shadow stays the shadow of a solid thing, as in three.js: a second body that is only seen by the lights casts it.
static func fade(root: Node, opacity: float) -> void:
	if opacity >= 1.0: return
	var bodies: Array[GeometryInstance3D] = []; _bodies(root, bodies)
	for b in bodies:
		if b.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: continue
		if b.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			var dark := b.duplicate() as GeometryInstance3D; dark.name = b.name + "Shadow"; dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; b.get_parent().add_child(dark); b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if b.material_override is ShaderMaterial: b.material_override = _faded(b.material_override, opacity)
		elif b is MeshInstance3D: for i in b.mesh.get_surface_count(): if b.get_active_material(i) is ShaderMaterial: b.set_surface_override_material(i, _faded(b.get_active_material(i), opacity))
static func _bodies(node: Node, out: Array[GeometryInstance3D]) -> void:
	if node is GeometryInstance3D: out.append(node)
	for c in node.get_children(): _bodies(c, out)
static func _faded(m: ShaderMaterial, opacity: float) -> ShaderMaterial:
	var out := m.duplicate() as ShaderMaterial; if not "#define CLAY_FADED" in out.shader.code: out.shader = _shader(m.shader)
	out.set_shader_parameter("opacity", opacity); return out
static var _see_through := {}
static func _shader(s: Shader) -> Shader:
	if not _see_through.has(s): var t := Shader.new(); t.code = s.code.replace("shader_type spatial;\n", "shader_type spatial;\n#define CLAY_FADED\n"); _see_through[s] = t
	return _see_through[s]

## Every thing where it is at a frame, and seen or not. take: {frameCount, fps, objects?} (travel.gd). people: {id: {take, place?}} for what hangs on somebody, or
## {id: {at: Callable(bone or null, frame) -> Transform3D}} for a body that is moved in another way. characters: records of people, a hidden one hides what it holds.
## only: the records that can be elsewhere at another frame (moving()), when all have been placed once and no record was changed since.
static func place(nodes: Dictionary, objects: Array, frame: float, take := {}, people := {}, characters := [], only: Variant = null) -> void:
	var things := Travel.by_id(objects)
	for o: Dictionary in (objects if only == null else only):
		var n: Node3D = nodes.get(o.id); if n == null: continue
		n.visible = not Things.is_hidden(o, things, characters) and Travel.shown(o.id, frame, take, things)
		n.transform = M4.to_transform(world(things, o, frame, take, people))
## The records a take can move, show or hide: on somebody, on a way, with a track, or under one that is. An empty in a scene with a way may ride it.
static func moving(objects: Array, take := {}) -> Array:
	var things := Travel.by_id(objects); var tracks: Dictionary = take.get("objects", {}); var ways := objects.any(func(o: Dictionary) -> bool: return o.get("path") != null)
	return objects.filter(func(o: Dictionary) -> bool:
		var seen := {}; var now: Variant = o; if ways and o.get("renderer") == Things.EMPTY: return true
		while now is Dictionary and not seen.has(now.id):
			if now.get("attach") != null or now.get("path") != null or tracks.has(now.id): return true
			seen[now.id] = true; now = things.get(now.get("parent"))
		return false)
## Where one thing is at a frame, as 16 numbers. On somebody who is not there its numbers count as a place in the world.
static func world(things: Dictionary, o: Dictionary, frame: float, take := {}, people := {}) -> Array:
	var hold: Variant = o.get("attach")
	if hold == null: var m := Travel.matrix_at(things, o.id, frame, take); return m if m.size() else Travel.authored(o)
	var who: Dictionary = people.get(hold.characterId, {}); if who.is_empty(): return Travel.authored(o)
	return M4.mul(bone(who, hold.get("bone"), frame), Travel.authored(o))
## The frame of somebody's bone at a frame, as 16 numbers; bone null: the hips, facing where the person faces.
static func bone(who: Dictionary, name: Variant, frame: float) -> Array:
	return M4.from_transform(who.at.call(name, frame) if who.has("at") else Attach.at(who.take, name, frame, who.get("place", {})))
