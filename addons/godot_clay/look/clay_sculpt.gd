extends RefCounted
## addons/godot_clay/look/clay_sculpt.gd — CozyClay's "sculpt" object builder: a recipe of soft parts becomes a Node3D of clay meshes.
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
##   src/sculpt-geometry.js   buildSculptGroup (one mesh per drawn part, named by its part id, transforms, shadows), sculptPartGeometry
##   src/sculpt-colours.js    applySculptColours (gradient -> per-vertex colour; scatter items -> per-instance hue / brightness jitter)
##   src/sculpt-csg.js        NOT ported (see "cutters" below)
## and the helper files sculpt_recipe.gd, sculpt_shapes.gd, sculpt_curved.gd, sculpt_loft.gd, sculpt_detail.gd, sculpt_scatter.gd,
## sculpt_geom.gd, sculpt_earcut.gd, sculpt_curve.gd, sculpt_noise.gd (their headers name their sources).
## License: AGPL-3.0-or-later (this file and the files that use it, like their source).
##
## Usage:   var node := ClaySculpt.build({"parts": [{"id": "body", "shape": "blob", "size": [0.6, 0.8, 0.5], "color": "#d9a066"}]})
## The result is a Node3D (meta "sculpt" = true) with one MeshInstance3D per drawn part (a scatter: a MultiMeshInstance3D), in
## parent-before-child order, each placed by its object-frame transform. Per part:
##   name           the part id with "." turned into "_" (Godot forbids "." in node names): "ear.mirror" -> "ear_mirror"
##   meta           "sculpt_part" = the exact part id, "sculpt_shape" = the shape
##   cast_shadow    off for a part whose material has meta "clay_transmission" = true (glass), else on
##   colours        mesh COLOR = linear colours (a gradient; a scatter item's grey foot ramp), instance colours for scatters;
##                  the material gets vertex_colors = true and "#ffffff" as its colour, like CozyClay sets material.color white
## Triangles are wound clockwise (Godot's front face); three.js winds counter-clockwise, the geometry is otherwise the same.
## No uv (CozyClay's looks are triplanar and never read them).
##
## Cutters (parts with `op`, CozyClay boolean subtract / intersect via three-bvh-csg) are NOT cut: the cutter is not drawn, the
## parent is drawn whole, and the node's meta "clay_sculpt_skipped" lists what was left out, e.g. "subtract window on wall".
##
## opts: {material_for: Callable(part: Dictionary) -> Material (replaces the look factory, like materialFor; gradients and
##        scatter tints are then skipped like CozyClay's flat display modes), name: String (node name, default "Sculpt"),
##        normalized: bool (recipe already went through ClaySculpt.normalize)}
## A recipe that breaks a rule is refused with the reason: build() then returns an empty Node3D with meta "clay_sculpt_error".

const Recipe := preload("res://addons/godot_clay/look/sculpt_recipe.gd")
const Shapes := preload("res://addons/godot_clay/look/sculpt_shapes.gd")
const Scatter := preload("res://addons/godot_clay/look/sculpt_scatter.gd")
const N := preload("res://addons/godot_clay/look/sculpt_noise.gd")
const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")

const LOOK_PATH := "res://addons/godot_clay/look/clay_look.gd"
## Item-to-item spread of a scatter: hue +- this (of the wheel), brightness x 1 +- this.
const JITTER_HUE := 0.025
const JITTER_SHADE := 0.16
const AXES := {"x": 0, "y": 1, "z": 2}


## The recipe as the record stores it, or the reason it cannot be drawn: {ok: true, recipe} or {ok: false, error, path}.
static func normalize(recipe: Variant) -> Dictionary:
	return Recipe.normalize(recipe)


## Every part that will be drawn (mirrors and parent chains expanded), each with its `matrix` (Transform3D, object frame).
static func expand_parts(normalized_recipe: Dictionary) -> Array:
	return Recipe.expand_parts(normalized_recipe)


static func build(recipe: Dictionary, opts: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.name = str(opts.get("name", "Sculpt"))
	root.set_meta("sculpt", true)
	root.set_meta("clay_sculpt_skipped", [] as Array[String])
	var normalized := recipe
	if not opts.get("normalized", false):
		var res := Recipe.normalize(recipe)
		if not res.ok:
			push_error("ClaySculpt: " + str(res.error))
			root.set_meta("clay_sculpt_error", res.error)
			return root
		normalized = res.recipe
	var skipped: Array[String] = []
	var material_for: Callable = opts.get("material_for", Callable())
	for part in Recipe.expand_parts(normalized):
		# a cutter (op) is never drawn: it would cut its parent's geometry
		if part.has("op"):
			skipped.append("%s %s on %s" % [part.op, part.id, part.parent])
			continue
		var node := _part_node(part, material_for)
		root.add_child(node)
	root.set_meta("clay_sculpt_skipped", skipped)
	return root


## The geometry of one drawn part as Geo (three's attributes, before the ArrayMesh): the shape with its detail, plus the per-vertex
## linear colours of a gradient. A scatter's layout comes from sculpt_scatter.gd (scatter_layout) instead.
static func part_geo(part: Dictionary, coloured: bool = true) -> G.Geo:
	var geo := Shapes.part_geometry(part)
	if coloured and part.has("gradient"):
		geo.col = gradient_colours(geo, part)
	return geo


## Where the copies of a scattered part lie and how they are tinted: all that takes long about it.
static func scatter_data(part: Dictionary, coloured: bool) -> Dictionary:
	var layout := Scatter.scatter_layout(part)
	layout["colors"] = scatter_colours(part, layout.transforms) if coloured else PackedColorArray()
	return layout


static func _part_node(part: Dictionary, material_for: Callable, known := {}) -> Node3D:
	var coloured := not material_for.is_valid()
	var scatter: bool = part.shape == "scatter"
	var layout := {}
	var mesh_geo: G.Geo
	if scatter:
		layout = known if known else scatter_data(part, coloured)
		mesh_geo = layout.geo
	else:
		# gradients and scatter tints belong to the shaded look; a flat display mode (material_for) ignores them
		mesh_geo = part_geo(part, coloured)
	var vertex_colors: bool = coloured and (scatter or part.has("gradient"))
	var material: Material
	if coloured:
		material = look_material({
			"material": part.get("material"), "finish": part.get("finish"),
			"color": "#ffffff" if vertex_colors else part.color,
			"size": part.size, "double_sided": false, "vertex_colors": vertex_colors})
	else:
		material = material_for.call(part)
	var mesh := make_mesh(mesh_geo, material)
	var node: Node3D
	var mmi_data := {}
	if scatter:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = coloured
		mm.mesh = mesh
		var transforms: Array = layout.transforms
		mm.instance_count = transforms.size()
		var colours: PackedColorArray = layout.colors
		for i in transforms.size():
			mm.set_instance_transform(i, transforms[i])
			if coloured:
				mm.set_instance_color(i, colours[i])
		mm.custom_aabb = layout.bounds
		# the instances as plain data too: a MultiMesh keeps them in the rendering server, which a headless run does not have
		mmi_data = {"transforms": transforms, "colors": colours}
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		node = mmi
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		node = mi
	node.name = str(part.id).replace(".", "_")
	node.set_meta("sculpt_part", part.id)
	node.set_meta("sculpt_shape", part.shape)
	if scatter:
		node.set_meta("sculpt_instances", mmi_data)
	node.transform = part.matrix
	var glass: bool = material != null and material.has_meta("clay_transmission") and bool(material.get_meta("clay_transmission"))
	(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if glass else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return node


## Geo -> ArrayMesh (one surface). The winding is flipped: three's counter-clockwise triangles become Godot's clockwise ones.
static func make_mesh(geo: G.Geo, material: Material = null) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if geo.triangle_count() == 0:
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = geo.pos
	if geo.nor.size() == geo.pos.size():
		arrays[Mesh.ARRAY_NORMAL] = geo.nor
	if geo.col.size() == geo.pos.size():
		arrays[Mesh.ARRAY_COLOR] = geo.col
	var index := PackedInt32Array()
	if geo.idx.size() > 0:
		index.resize(geo.idx.size())
		var i := 0
		while i < geo.idx.size():
			index[i] = geo.idx[i]
			index[i + 1] = geo.idx[i + 2]
			index[i + 2] = geo.idx[i + 1]
			i += 3
	else:
		index.resize(geo.pos.size())
		var i := 0
		while i < geo.pos.size():
			index[i] = i
			index[i + 1] = i + 2
			index[i + 2] = i + 1
			i += 3
	arrays[Mesh.ARRAY_INDEX] = index
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if material != null:
		mesh.surface_set_material(0, material)
	return mesh


# ----------------------------------------------------------------- material ---


## The look factory (clay_look.gd, written separately) when it exists, else a plain vertex-colour material. One function, so the
## fallback is easy to delete.
static func look_material(look: Dictionary) -> Material:
	if ResourceLoader.exists(LOOK_PATH):
		var script: GDScript = load(LOOK_PATH)
		return script.look_material(look)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = look.vertex_colors
	m.vertex_color_is_srgb = false
	m.albedo_color = Color(look.color) if typeof(look.color) == TYPE_STRING else look.color
	m.roughness = 0.85
	return m


# ------------------------------------------------------------------ colours ---


## "#rrggbb" as THREE.Color(hex) holds it: linear (sRGB decoded).
static func linear_colour(hex: String) -> Color:
	return Color(hex).srgb_to_linear()


## How far a local point is along the gradient: 0 at `from` (part colour), 1 at `to`.
static func gradient_blend(part: Dictionary, x: float, y: float, z: float) -> float:
	var g: Dictionary = part.gradient
	var i: int = AXES[g.axis]
	var p: Vector3 = Vector3(-x if N.is_mirror_copy(part) else x, y, z)
	# a mirrored copy reads its x reversed, so an x gradient reflects with the part
	var along: float = p[i] / part.size[i] + 0.5
	if g.to == g.from:
		return 1.0 if along >= g.to else 0.0
	return clampf((along - g.from) / (g.to - g.from), 0.0, 1.0)


## Per-vertex linear colours of a part with a `gradient`: the part's colour blended into the gradient's.
static func gradient_colours(geo: G.Geo, part: Dictionary) -> PackedColorArray:
	var base := linear_colour(part.color)
	var end := linear_colour(part.gradient.color)
	var out := PackedColorArray()
	out.resize(geo.pos.size())
	for i in geo.pos.size():
		var p := geo.pos[i]
		var t := gradient_blend(part, p.x, p.y, p.z)
		out[i] = Color(base.r + (end.r - base.r) * t, base.g + (end.g - base.g) * t, base.b + (end.b - base.b) * t, 1.0)
	return out


static func _hue2rgb(p: float, q: float, t: float) -> float:
	if t < 0.0:
		t += 1.0
	if t > 1.0:
		t -= 1.0
	if t < 1.0 / 6.0:
		return p + (q - p) * 6.0 * t
	if t < 1.0 / 2.0:
		return q
	if t < 2.0 / 3.0:
		return p + (q - p) * 6.0 * (2.0 / 3.0 - t)
	return p


## THREE.Color.offsetHSL on linear numbers (three's HSL formulas, no colour-space conversion in the working space).
static func offset_hsl(c: Color, dh: float) -> Color:
	var mx := maxf(c.r, maxf(c.g, c.b))
	var mn := minf(c.r, minf(c.g, c.b))
	var h := 0.0
	var s := 0.0
	var l := (mn + mx) / 2.0
	if mn != mx:
		var delta := mx - mn
		s = delta / (mx + mn) if l <= 0.5 else delta / (2.0 - mx - mn)
		if mx == c.r:
			h = (c.g - c.b) / delta + (6.0 if c.g < c.b else 0.0)
		elif mx == c.g:
			h = (c.b - c.r) / delta + 2.0
		else:
			h = (c.r - c.g) / delta + 4.0
		h /= 6.0
	h = fposmod(h + dh, 1.0)
	s = clampf(s, 0.0, 1.0)
	l = clampf(l, 0.0, 1.0)
	if s == 0.0:
		return Color(l, l, l, 1.0)
	var p := l * (1.0 + s) if l <= 0.5 else l + s - l * s
	var q := 2.0 * l - p
	return Color(_hue2rgb(q, p, h + 1.0 / 3.0), _hue2rgb(q, p, h), _hue2rgb(q, p, h - 1.0 / 3.0), 1.0)


## A scatter's per-instance linear colours: the part colour (blended by where the item sits when there is a gradient) with a small
## seeded hue and brightness jitter, so a field is not one flat swatch.
static func scatter_colours(part: Dictionary, transforms: Array) -> PackedColorArray:
	var base := linear_colour(part.color)
	var has_gradient: bool = part.has("gradient")
	var end := linear_colour(part.gradient.color) if has_gradient else base
	var random := N.seeded_random(N.part_seed(part, int(part.seed) + 1))
	var out := PackedColorArray()
	for t in transforms:
		var c := base
		if has_gradient:
			var at: Vector3 = (t as Transform3D).origin
			var k := gradient_blend(part, at.x, at.y, at.z)
			c = Color(c.r + (end.r - c.r) * k, c.g + (end.g - c.g) * k, c.b + (end.b - c.b) * k, 1.0)
		c = offset_hsl(c, (random.next() * 2.0 - 1.0) * JITTER_HUE)
		var m := 1.0 + (random.next() * 2.0 - 1.0) * JITTER_SHADE
		out.append(Color(c.r * m, c.g * m, c.b * m, 1.0))
	return out
