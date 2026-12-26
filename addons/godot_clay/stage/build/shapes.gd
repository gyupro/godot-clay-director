extends RefCounted
## The six simple things as three.js builds them: every corner, normal and triangle where CozyClay has it, the foot at y = 0.
## Ported from CozyClay 3.3.10: src/props.jsx (AGPL-3.0-or-later), and three.js 0.187 CapsuleGeometry, PlaneGeometry (MIT, three.js authors).   License: AGPL-3.0-or-later (godot_clay).
const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")
const Sculpt := preload("res://addons/godot_clay/look/clay_sculpt.gd")
const KINDS := ["cube", "sphere", "capsule", "cylinder", "cone", "plane"]
const LIFT := {"cube": 0.5, "sphere": 0.5, "capsule": 0.7, "cylinder": 0.5, "cone": 0.5, "plane": 0.004}
## The extent of a shape's surface at size 1, for the grain of a material.
static func extent(kind: String) -> Vector3: return {"capsule": Vector3(0.7, 1.4, 0.7), "plane": Vector3(2.0, 2.0, 0.01)}.get(kind, Vector3.ONE)

static func capsule(radius: float, height: float, cap: int, radial: int) -> G.Geo:
	var g := G.Geo.new(); var half := height / 2.0; var rows := cap * 2 + 1
	for iy in rows + 1:
		var y: float; var r: float; var ny: float; var low := iy <= cap; var a := PI / 2.0 * (iy if low else iy - cap - 1) / cap
		if low: y = -half - radius * cos(a); r = radius * sin(a); ny = -radius * cos(a)
		else: y = half + radius * sin(a); r = radius * cos(a); ny = radius * sin(a)
		if iy == cap: ny = 0.0; y = -half; r = radius
		for ix in radial + 1:
			var t := float(ix) / radial * TAU; g.pos.append(Vector3(-r * cos(t), y, r * sin(t))); g.nor.append(G.normalize0(Vector3(-r * cos(t), ny, r * sin(t))))
		if iy == 0: continue
		var before := (iy - 1) * (radial + 1); var now := iy * (radial + 1)
		for ix in radial: g.idx.append_array([before + ix, before + ix + 1, now + ix, before + ix + 1, now + ix + 1, now + ix])
	return g
## A card in the x/y plane, seen from +z, its middle at `middle`.
static func card(width: float, height: float) -> G.Geo:
	var g := G.Geo.new(); var w := width / 2.0; var h := height / 2.0
	g.pos = PackedVector3Array([Vector3(-w, h, 0), Vector3(w, h, 0), Vector3(-w, -h, 0), Vector3(w, -h, 0)]); g.nor = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK]); g.idx = PackedInt32Array([0, 2, 1, 2, 3, 1]); return g

static func geo(kind: String) -> G.Geo:
	match kind:
		"sphere": return G.sphere(0.5, 28, 18)
		"capsule": return capsule(0.35, 0.7, 6, 18)
		"cylinder": return G.cylinder(0.5, 0.5, 1.0, 26, 1)
		"cone": return G.cylinder(0.0, 0.5, 1.0, 26, 1)
		"plane": return card(2.0, 2.0)
	return G.box(1.0, 1.0, 1.0, 1, 1, 1)
static var _made := {}
## The mesh of a kind, one for all things of that kind; its foot is LIFT below the origin of the mesh.
static func mesh(kind: String) -> ArrayMesh:
	if not _made.has(kind): _made[kind] = Sculpt.make_mesh(geo(kind))
	return _made[kind]
static func at(kind: String) -> Transform3D: return Transform3D(Basis(Vector3.RIGHT, -PI / 2.0) if kind == "plane" else Basis.IDENTITY, Vector3(0.0, LIFT[kind], 0.0))
## A card with its picture's corners, for a cut-out.
static func picture(width: float, height: float) -> ArrayMesh:
	var g := card(width, height); var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = g.pos; a[Mesh.ARRAY_NORMAL] = g.nor; a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]); a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 2, 1, 3])
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); return m
