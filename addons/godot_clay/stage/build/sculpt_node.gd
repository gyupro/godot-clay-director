extends RefCounted
## A sculpt as nodes: one mesh for each part that is drawn, a repeated part's copies in its one mesh, the same recipe built once however many things show it.
## Ported from CozyClay 3.3.10: src/sculpt-geometry.js (buildSculptGroup), src/shared-sculpt.js.   License: AGPL-3.0-or-later (godot_clay).
const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")
const Cut := preload("res://addons/godot_clay/look/sculpt_cut.gd")
const Sculpt := preload("res://addons/godot_clay/look/clay_sculpt.gd")
const Recipe := preload("res://addons/godot_clay/stage/recipe.gd")
const Look := preload("res://addons/godot_clay/stage/thing_look.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
## A sculpt shows no wood, brick or leaves and no room mirrored in it: CozyClay 3.3.10 draws copies of its materials (shared-sculpt.js), and three.js leaves what draws those out of a copy. true: they stay.
static var patterned := false
const KEPT := 6000000              # so many points of meshes are kept (some 40 bytes each)
const Store := preload("res://addons/godot_clay/stage/build/shape_store.gd")

static func _packed(list: Array) -> Array: return list.map(func(p: Array) -> PackedFloat64Array: return PackedFloat64Array(p))
## A drawn part (Recipe.expand) in the form the shapes of look/ take: vectors, packed points, seeds as numbers.
static func shape_part(part: Dictionary) -> Dictionary:
	var p := part.duplicate(true); for k: String in ["size", "position", "rotation"]: p[k] = Vector3(part[k][0], part[k][1], part[k][2])
	p.matrix = M4.to_transform(part.matrix); if p.has("seed"): p.seed = Recipe.seed_number(part.seed)
	if p.has("detail"): p.detail.seed = Recipe.seed_number(p.detail.get("seed", 0))
	for k: String in ["path", "profile", "outline", "points"]: if p.has(k): p[k] = _packed(part[k])
	if p.has("holes"): p.holes = part.holes.map(_packed)
	if p.has("sections"): p.sections = part.sections.map(func(s: Dictionary) -> Dictionary: return s.merged({"points": _packed(s.points)}, true) if s.has("points") else s)
	return p
## One mesh of all the copies of a part, in the part's own frame.
static func repeated(geo: G.Geo, part: Dictionary) -> G.Geo:
	if not part.has("repeat"): return geo
	var out := G.Geo.new(); var n := geo.pos.size()
	for copy: Array in Recipe.copies(part):
		var t := M4.to_transform(copy); var turn := t.basis.orthonormalized(); var from := out.pos.size()
		for i in n: out.pos.append(t * geo.pos[i])
		for v in geo.nor: out.nor.append(turn * v)
		out.col.append_array(geo.col)
		for i in geo.idx: out.idx.append(i + from)
	return out
## The mesh data of a drawn part: shaped, cut, coloured, copied, in this order. all: every part of the recipe, for what cuts it.
static func part_geo(part: Dictionary, all: Array, coloured := true) -> G.Geo:
	var own := shape_part(part); if not Cut.has_cutter(part, all): return repeated(Sculpt.part_geo(own, coloured), part)
	var geo := Cut.cut(Sculpt.part_geo(own, false), part, all, func(tool: Dictionary) -> G.Geo: return Sculpt.part_geo(shape_part(tool), false)); if coloured and part.has("gradient"): geo.col = Sculpt.gradient_colours(geo, own)
	return repeated(geo, part)

static var _kept := {}
static var _points := 0
## What takes long about a recipe, as plain data, one a drawn part: the points of a mesh, or where the copies of a scattered part lie.
static func _shaped(all: Array, coloured: bool) -> Array:
	var out := []
	for part: Dictionary in all:
		if part.has("op"): continue
		var d := {} if part.shape != "scatter" else Sculpt.scatter_data(shape_part(part), true); var geo: G.Geo = d.geo if d else part_geo(part, all, coloured); d.geo = [geo.pos, geo.nor, geo.col, geo.idx]; out.append(d)
	return out
static func _parts(recipe: Dictionary, coloured: bool) -> Array:
	var key := ("c|" if coloured else "f|") + Rec.json(recipe)
	if _kept.has(key): var k: Array = _kept[key]; _kept.erase(key); _kept[key] = k; return k[0]          # what was used last goes last
	var all := Recipe.expand(recipe); var rows := []; var points := 0; var n := 0; var shaped: Variant = Store.read(key)
	if shaped == null: shaped = _shaped(all, coloured); Store.write(key, shaped)
	for part: Dictionary in all:
		if part.has("op"): continue
		var d: Dictionary = shaped[n]; n += 1; var geo := G.Geo.new(); geo.pos = d.geo[0]; geo.nor = d.geo[1]; geo.col = d.geo[2]; geo.idx = d.geo[3]; points += geo.pos.size()
		if part.shape == "scatter": var node := Sculpt._part_node(shape_part(part), Callable(), d.merged({"geo": geo}, true)) as MultiMeshInstance3D; points += d.transforms.size(); rows.append({"part": part, "multi": node.multimesh, "tints": node.get_meta("sculpt_instances").colors}); node.free()
		else: rows.append({"part": part, "mesh": Sculpt.make_mesh(geo)})
	while _kept.size() and _points + points > KEPT: var old: String = _kept.keys()[0]; _points -= _kept[old][1]; _kept.erase(old)
	_kept[key] = [rows, points]; _points += points; return rows

## The variants of a surface of the stage: one whose faces have to win over others in the same plane by so many steps (coplanar.gd), and glass, which counts as solid in the soft dark.
static func pulled(rank: int, look: Dictionary) -> Dictionary: return look.merged({"variants": look.get("variants", []) + (["CLAY_PULLED"] if rank > 0 else []) + (["CLAY_SOLID_GLASS"] if look.get("material") is String and look.material == "glass" else [])}, true)
## recipe: as Recipe.normalize gives it. color: the thing's own, laid over every part (the default grey leaves them alone). flat: "" or one colour for all of it.
static func build(recipe: Dictionary, color := "", flat := "", rank := 0) -> Node3D:
	var root := Node3D.new(); root.name = "Sculpt"; var tint: Variant = Color.html(color) if color != "" and color != Look.GREY_BOX else null
	for row: Dictionary in _parts(recipe, flat == ""):
		var part: Dictionary = row.part; var node: GeometryInstance3D; var on_corners: bool = flat == "" and (part.has("gradient") or row.has("multi")); var m: ShaderMaterial
		if flat != "": m = Look.ClayLook.auto_flat_material(flat)
		else: m = Look.ClayLook.look_material(pulled(rank, {"material": part.get("material"), "finish": part.get("finish"), "color": "#ffffff" if on_corners else part.color, "size": Vector3(part.size[0], part.size[1], part.size[2]), "vertex_colors": on_corners}))
		if flat == "" and not patterned: m.set_shader_parameter("has_pattern", false); m.set_shader_parameter("env_intensity", 0.0)
		if tint != null and flat == "": var own := (m.get_shader_parameter("base_color") as Color).srgb_to_linear(); var by := (tint as Color).srgb_to_linear(); m.set_shader_parameter("base_color", Color(own.r * by.r, own.g * by.g, own.b * by.b).linear_to_srgb())
		if rank > 0 and flat == "": m.set_shader_parameter("pull", float(rank))
		if row.has("multi"): node = MultiMeshInstance3D.new(); node.multimesh = row.multi
		else: node = MeshInstance3D.new(); node.mesh = row.mesh
		node.name = str(part.id).validate_node_name(); node.material_override = m; node.transform = M4.to_transform(part.matrix); node.set_meta("sculpt_part", part.id)
		if m.get_meta("clay_transmission"): node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
	return root
