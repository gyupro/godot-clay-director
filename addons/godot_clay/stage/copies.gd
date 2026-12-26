extends RefCounted
## Many copies of one thing in one go, each somewhere else, turned, sized and coloured as asked; a thing with things under it is copied with all of them.
## Ported from CozyClay 3.3.10: src/object-copies.js.   License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const El := preload("res://addons/godot_clay/stage/elements.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Look := preload("res://addons/godot_clay/stage/thing_look.gd")
const Made := preload("res://addons/godot_clay/stage/made.gd")
const MOST := 64
const MOST_RECORDS := 100         # new things in one call
const SIZES := ["scaleX", "scaleY", "scaleZ"]
static func _r3(x: float) -> float: return JS.round_to(x, 3)

class Asked extends RefCounted:
	var bad := {}
	func no(message: String, path: String) -> void: if bad.is_empty(): bad = {"code": "INVALID_ARGUMENT", "message": message, "path": path}
	func within(d: Dictionary, key: Variant, lo: float, hi: float, path: String, unit: String, given: Variant = null) -> void:
		var v: Variant = given if given != null else d.get(key)
		if not JS.is_num(v) or v < lo or v > hi: no("%s: %s is outside %s..%s%s." % [path, Rec.json(given) if given != null else Rec.raw(d, key), JS.num(lo), JS.num(hi), unit], path)

static func _check(c: Asked, copy: Dictionary, i: int, group: bool) -> Dictionary:
	var at := "$.args.copies[%d]" % i; var far: float = El.world.position; var out := {"factor": [1.0, 1.0, 1.0], "color": ""}
	for k: String in ["x", "z"]: c.within(copy, k, -far, far, "%s.%s" % [at, k], " m")
	if copy.has("y"): c.within(copy, "y", 0.0, far, at + ".y", " m")
	if copy.has("rot"): c.within(copy, "rot", -360.0, 360.0, at + ".rot", " degrees of yaw")
	if copy.has("color"):
		out.color = Rec.hex(copy.color); if out.color == "": c.no("%s.color: %s is not a colour; use #rrggbb or #rgb." % [at, Rec.json(copy.color)], at + ".color")
	if copy.has("scale"):
		var path := at + ".scale"; var v: Variant = copy.scale; var list: Array = v if v is Array else [v, v, v]
		if list.size() != 3: c.no(path + ": give one number or [x, y, z] factors, each 0.1..10.", path)
		for k in list.size(): c.within({"v": list[k]}, "v", 0.1, 10.0, "%s[%d]" % [path, k] if v is Array else path, " (a factor of the source's size)")
		if not c.bad and group and (list[0] != list[1] or list[1] != list[2]): c.no(path + ": a group copy scales uniformly; give one number 0.1..10.", path)
		out.factor = list
	return out

static var _count := RegEx.create_from_string("-\\d+\\z")
static var _number := RegEx.create_from_string(" \\d+\\z")
static func _next(taken: Dictionary, base: String, by: String, held: bool) -> String:
	var v := base; var n := 2
	while taken.has(v) or held and Made.held(v): v = "%s%s%d" % [base, by, n]; n += 1
	taken[v] = true; return v

## `copies` [{x, z, y?, rot?, scale? (factor or three), color?}] of a thing, added at the end: {objects, made: [{id, size, scale, memberIds?}], ids}, or
## {error: {code, message, path}} and nothing done. A copy's foot is at x, z, its yaw is rot; what is under it comes along, sized about its foot.
static func make(objects: Array, id: String, copies: Variant) -> Dictionary:
	var c := Asked.new(); var source: Variant = Rec.find(objects, id)
	if source == null: c.no("Object %s is not in this scene." % id, "$.args.objectId"); return {"error": c.bad}
	var called: String = source.name if source.get("name") else id
	if source.get("attach") != null: c.no("%s rides a character; its numbers are bone-local. Detach it first, then copy it." % called, "$.args.objectId"); return {"error": c.bad}
	if not copies is Array or copies.is_empty() or copies.size() > MOST: c.no("$.args.copies: give 1..%d copies." % MOST, "$.args.copies"); return {"error": c.bad}
	var members: Array = [source] + Things.descendants(objects, id); var size := members.size()
	if copies.size() * size > MOST_RECORDS: c.no("$.args.copies: %s is a group of %d objects, so one call makes at most %d copies of it (%d new objects per call); split the rest into another call." % [called, size, MOST_RECORDS / size, MOST_RECORDS], "$.args.copies"); return {"error": c.bad}
	var checked: Array = range(copies.size()).map(func(i: int) -> Dictionary: return _check(c, copies[i], i, size > 1)); if c.bad: return {"error": c.bad}
	var ids := {}; var names := {}; var made := []; var added := []
	for o: Dictionary in objects: ids[o.id] = true; names[o.get("name")] = true
	for i: int in copies.size():
		var copy: Dictionary = copies[i]; var factor: Array = checked[i].factor; var f: float = factor[0]; var fresh := {}; var tree := []
		for o: Dictionary in members: fresh[o.id] = [_next(ids, _count.sub(o.id, ""), "-", true), _next(names, _number.sub(o.name if o.get("name") else o.renderer, ""), " ", false)]
		for o: Dictionary in members:
			var root := is_same(o, source); var row: Dictionary = Made.without(o).merged({"id": fresh[o.id][0], "name": fresh[o.id][1], "parent": o.get("parent") if root else fresh.get(o.get("parent"), [null])[0]}, true)
			if not root: for k: String in ["x", "y", "z"]: row[k] = source[k] + (o[k] - source[k]) * f
			for k in 3: row[SIZES[k]] = Rec.opt(o, SIZES[k], 1.0) * (factor[k] if root else f)
			tree.append(row)
		for row: Dictionary in tree: for k: String in SIZES: if row[k] < El.SCALE_MIN or row[k] > El.world.scale:
			c.no("$.args.copies[%d].scale: %s's %s would be %s, outside %s..%s; pick a factor nearer 1." % [i, row.name, k, JS.num(_r3(row[k])), JS.num(El.SCALE_MIN), JS.num(El.world.scale)], "$.args.copies[%d].scale" % i); return {"error": c.bad}
		var to := {"x": copy.x, "z": copy.z}
		if copy.has("y"): to.y = copy.y
		if copy.has("rot"): to.rot = El.wrap_angle(copy.rot)
		var placed := Things.update(tree, tree[0].id, to); var color: String = checked[i].color
		if color != "": placed = placed.map(func(o: Dictionary) -> Dictionary: return o if o.renderer in [Things.EMPTY, Look.LIGHT, Things.EFFECT] else o.merged({"color": color}, true))
		var root: Dictionary = placed[0]; var s := Things.size_of(root); var told := {"id": root.id, "size": {"width": _r3(s.width), "height": _r3(s.height), "depth": _r3(s.depth)}, "scale": SIZES.map(func(k: String) -> float: return _r3(root[k]))}
		if size > 1: told.memberIds = placed.slice(1).map(func(o: Dictionary) -> String: return o.id)
		made.append(told); added.append_array(placed)
	return {"objects": objects + added, "made": made, "ids": added.map(func(o: Dictionary) -> String: return o.id)}
