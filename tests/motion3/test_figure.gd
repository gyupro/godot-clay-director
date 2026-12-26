extends "res://tests/motion3/lib.gd"
## The drawn figures and the rig model against three.js' own (ref_figure.mjs): every part's corners, area, volume, middle, facing and colour, the edge
## lines, and which bone carries how much of the skin. Triangles are not compared one by one: a flat face may be cut in another way.
## License: AGPL-3.0-or-later (godot_clay).
const Looks := preload("res://addons/godot_clay/motion3/figure/looks.gd")
const J := preload("res://addons/godot_clay/motion3/figure/joints.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const RigModel := preload("res://addons/godot_clay/motion3/rig_model.gd")

static func facts(pos: PackedVector3Array, nor: PackedVector3Array) -> Dictionary:
	var area := 0.0; var volume := 0.0; var facing := 0.0; var mid := [0.0, 0.0, 0.0]; var corners := {}
	for t in range(0, pos.size(), 3):
		var a := pos[t]; var b := pos[t + 1]; var c := pos[t + 2]; var n := (b - a).cross(c - a); var s := n.length() / 2.0; area += s; volume += a.dot(b.cross(c)) / 6.0
		for k in 3: mid[k] += (a[k] + b[k] + c[k]) * s / 3.0; facing += nor[t + k].dot(n) / 6.0
		if s > 1e-12: for p: Vector3 in [a, b, c]: corners[Vector3i((p * 1e5).round())] = p
	return {"area": area, "volume": volume, "facing": facing, "mid": mid.map(func(v: float) -> float: return v / maxf(area, 1e-12)), "corners": corners.values()}

## The largest distance of a corner of one list from the nearest of the other, or from an edge between two of them, or from a flat face: a point in the
## middle of an edge or a face is a corner only by how the face was cut into triangles.
static func apart(a: Array, b: Array) -> float:
	var out := 0.0
	for p: Vector3 in a:
		var d := INF
		for q: Vector3 in b: d = minf(d, p.distance_to(q))
		if d > 2e-5:
			for i in b.size(): for j in i: d = minf(d, p.distance_to(Geometry3D.get_closest_point_to_segment(p, b[i], b[j])))
		if d > 2e-5: d = minf(d, _on_face(p, b))
		out = maxf(out, d)
	return out

## How far p is from the plane of a flat face of the solid with these corners, where it lies within that face; INF when it lies on none.
static func _on_face(p: Vector3, b: Array) -> float:
	var out := INF
	for i in b.size(): for j in i: for k in j:
		var n: Vector3 = (b[j] - b[i]).cross(b[k] - b[i])
		if n.length() < 1e-9: continue
		n = n.normalized(); var off := absf(n.dot(p - b[i]))
		if off >= out: continue
		var sides := b.map(func(q: Vector3) -> float: return n.dot(q - b[i]))
		if sides.max() > 2e-5 and sides.min() < -2e-5: continue        # cuts through the solid: no face
		var t: Array = [b[i], b[j], b[k]]; var turns := [0, 1, 2].map(func(e: int) -> float: return n.dot((t[(e + 1) % 3] - t[e]).cross(p - t[e])))
		if turns.min() > -1e-8 or turns.max() < 1e-8: out = off
	return out

func compare(group: String, name: String, f: Dictionary, w: Dictionary) -> void:
	var there: Array = w.corners.map(func(c: Array) -> Vector3: return Vector3(c[0], c[1], c[2]))
	seen(group, "p", maxf(apart(f.corners, there), apart(there, f.corners)), 2e-5, name + " corners"); seen(group, "v", absf(f.area - w.area), 1e-6, name + " area"); seen(group, "v", absf(f.volume - w.volume), 1e-6, name + " volume"); seen(group, "v", absf(f.facing - w.facing), 1e-6, name + " normals")
	for k in 3: seen(group, "p", absf(f.mid[k] - w.mid[k]), 2e-5, name + " middle")

func _init() -> void:
	var ref: Dictionary = load_json(arg("ref")); var names := J.names()
	for look: String in ref.looks:
		var mine := Looks.parts(look); var theirs: Array = ref.looks[look].parts; var colours := Looks.colours(look); seen("looks", "v", absf(mine.size() - theirs.size()), 0.5, "%s: %d parts, %d there" % [look, mine.size(), theirs.size()])
		# there the parts are listed joint by joint; the stick look has no joints: matched by where they are
		var by := mine.map(func(p: Dictionary) -> Dictionary: return facts(p.geo.pos, p.geo.nor)); var order := range(mine.size())
		if look == "stick": order = theirs.map(func(w: Dictionary) -> int: return range(mine.size()).reduce(func(best: int, i: int) -> int: return i if absf(by[i].area - w.area) * 100.0 + V3(by[i].mid).distance_to(V3(w.mid)) < absf(by[best].area - w.area) * 100.0 + V3(by[best].mid).distance_to(V3(w.mid)) else best, 0))
		else: order.sort_custom(func(a: int, b: int) -> bool: var x := names.find(mine[a].joint); var y := names.find(mine[b].joint); return x < y or (x == y and a < b))
		for i in mini(order.size(), theirs.size()):
			var p: Dictionary = mine[order[i]]; var w: Dictionary = theirs[i]; var name := "%s %s #%d" % [look, p.joint, i]; compare(look, name, by[order[i]], w)
			if look != "stick": seen(look, "v", 0.0 if p.joint == w.joint else 1.0, 0.5, "%s: on %s there" % [name, w.joint])
			var hand: Variant = "%s:%s" % p.hand if p.hand.size() else null; seen(look, "v", 0.0 if hand == w.hand else 1.0, 0.5, "%s: hand %s, there %s" % [name, hand, w.hand]); var c: Color = colours.get(p.tone, colours.body); var d := Color(w.colour); seen(look, "r", maxf(absf(c.r - d.r), maxf(absf(c.g - d.g), absf(c.b - d.b))), 0.5 / 255.0 + 1e-4, "%s: %s, there %s" % [name, c.to_html(false), w.colour])
			if w.tones != null: var tones: Array = Array(p.geo.col).map(func(q: Color) -> float: return q.r); seen(look, "r", maxf(absf(tones.min() - w.tones[0]), absf(tones.max() - w.tones[1])), 1e-5, name + " tones")
			worst[look].n += 1
		# the edge lines: how many and how long per joint
		var ink := {}; var there := {}
		for l: Dictionary in ref.looks[look].lines: var e: Array = there.get_or_add(l.joint, [0, 0.0]); e[0] += l.n; e[1] += l.length
		for p: Dictionary in mine:
			if not p.get("ink"): continue
			var e: Array = ink.get_or_add(p.joint, [0, 0.0]); var pts := Looks.edges(p.geo)
			for m: Vector3 in p.get("marks", []): pts.append(m)
			for i in range(0, pts.size(), 2): e[0] += 1; e[1] += pts[i].distance_to(pts[i + 1])
		for j: String in there: var e: Array = ink.get(j, [0, 0.0]); seen(look, "p", absf(e[1] - there[j][1]), 1e-4, "%s %s: %d lines %.4f m, there %d, %.4f m" % [look, j, e[0], e[1], there[j][0], there[j][1]])
	for m: Dictionary in ref.models:
		var parts := RigModel.parts_on(Rigs.skeleton_for(m.rig), m.look); var sk := Rigs.skeleton_for(m.rig)
		for mesh: String in m.meshes:
			var by := {}
			for p: Dictionary in parts:
				# the body is the material most of the vertices are drawn in; the fists are hidden
				if p.hand.size() and p.hand[1] == "fist": continue
				if (mesh == "Figure_Surface") != (p.tone == "body"): continue
				for i in p.bones.size(): var e: Array = by.get_or_add(sk.names[p.bones[i]], [PackedVector3Array(), PackedVector3Array()]); for k in 3: e[0].append(p.geo.pos[i * 3 + k]); e[1].append(p.geo.nor[i * 3 + k])
			var a := by.keys(); var b: Array = m.meshes[mesh].keys(); a.sort(); b.sort(); var name := "%s %s %s" % [m.look, m.rig, mesh]; seen("skin", "v", 0.0 if a == b else 1.0, 0.5, "%s: bones %s, there %s" % [name, a, b])
			for bone: String in b:
				if not by.has(bone): continue
				var f := facts(by[bone][0], by[bone][1]); var w: Dictionary = m.meshes[mesh][bone]; var whole: float = m.meshes[mesh].values().reduce(func(s: float, x: Dictionary) -> float: return s + x.area, 0.0)
				# where a shared part's flat faces are cut in another way, a border triangle may go to the other bone: 2 cm triangles along the seam
				seen("skin", "v", absf(f.area - w.area) / whole, 0.004, "%s %s: %.5f m2, there %.5f" % [name, bone, f.area, w.area])
		worst.skin.n += 1
	done("m3 figure")
static func V3(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
