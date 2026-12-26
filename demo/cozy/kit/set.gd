extends RefCounted
## A set put up in a few lines. Every call below ends in the engine's own stage commands (addons/godot_clay/stage/commands.gd), so what comes out is a CozyClay scene.
## License: AGPL-3.0-or-later (godot_clay).
##   s.box("crate", [1, 0, 2], [0.5, 0.4, 0.5], "#9a6b3f", {"material": "wood", "rot": 20})
## Places are [x, y, z] in metres (or [x, z]: on the floor), the middle of the UNDERSIDE (with "mid": true the middle). Angles are degrees. The name becomes the id
## ("tea cup" -> "tea-cup"); a second "crate" is "crate-2". Every call answers the id.
## `more` (all optional): rot (yaw, or [x, y, z]), material, finish, opacity, parent (an id), hidden, glow {color, intensity 0..20, halo 0..4}, path (a way: stage/way.gd), mid, in_take (seen only while a motion shows it).
## frame(x, z, yaw) .. frame() : what is made in between stands in a turned frame, e.g. the front of a house.
const Commands := preload("res://addons/godot_clay/stage/commands.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Paint := preload("res://demo/cozy/kit/paint.gd")

var scene := {"id": "set", "objects": [], "stage": {}, "characters": []}
var said := []                      # what a command refused or warned about, and why
var base := Transform3D()           # the frame places are given in
var under := ""                     # the group new things hang under when they name no parent
var lit := {}                       # light(): the film's light, keyLight and look
var _on := {}                       # .. as paint.gd wants it
var _ids := {}

# ------------------------------------------------------------------ the engine's commands
## One stage command. A refusal is told and kept in `said`; the answer is the command's.
func run(id: String, args := {}, quiet := false) -> Dictionary:
	var out := Commands.run(scene, id, args)
	if not out.ok: said.append("%s refused: %s" % [id, out.message]); push_error("set: " + said[-1])
	if not quiet: for w: Variant in out.get("warnings", []): if not "floor" in str(w): said.append("%s: %s" % [id, w])
	return out
func has(id: String) -> bool: return _ids.has(id)
func thing(id: String) -> Dictionary: return Rec.find(scene.objects, id) if _ids.has(id) else {}

static func v3(v: Variant) -> Vector3: return v if v is Vector3 else Vector3(v[0], 0.0, v[1]) if v.size() == 2 else Vector3(v[0], v[1], v[2])
static func _r(v: float) -> float: return snappedf(v, 0.0001)
static func xyz(v: Vector3) -> Dictionary: return {"x": _r(v.x), "y": _r(v.y), "z": _r(v.z)}
static func hex(c: Variant) -> String: return "#" + c.to_html(false) if c is Color else str(c)
## A colour lighter (k > 0) or darker (k < 0).
static func shade(c: Variant, k: float) -> String: var a := Color.html(hex(c)); return hex(a.lightened(k) if k > 0 else a.darkened(-k))
## Says first which light the film stands in: a preset's name or {preset, ..}, numbers of the key light, the look. The film then needs no `light`, `keyLight`, `look` of its own, and seen() gives the very paint.
func light(l: Variant = "day", key := {}, look := "toon") -> void: lit = {"light": l, "keyLight": key, "look": look}; _on = Paint.light(l, key, look)
## The paint for a thing that shall LOOK like `c`, a colour read off a picture of the original. face: "up", "front" (+z), "right" (+x), "back", "left", "down", degrees of yaw or a direction; sun false: it was read off in a shadow. Exact after light(); without it a guess for daylight.
func seen(c: Variant, face: Variant = "up", sun := true) -> String:
	if lit.size(): return hex(Paint.paint(hex(c), _on, Paint.normal(face), sun))
	var a := Color.html(hex(c)).srgb_to_linear(); return hex(Color(a.r / 1.55, a.g / 1.55, a.b / 1.55).linear_to_srgb())
func frame(x := 0.0, z := 0.0, yaw := 0.0, y := 0.0) -> void: base = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), Vector3(x, y, z))

func _name_id(id: String, name: String) -> String:
	var want := name.strip_edges().replace(" ", "-"); var own := want; var n := 2
	while _ids.has(own): own = "%s-%d" % [want, n]; n += 1
	_ids[own] = true
	for o: Dictionary in scene.objects: if o.id == id: o.id = own; o.name = own
	return own
## The place, the turn and the rest of a new record.
func _put(id: String, at: Variant, more: Dictionary, size := Vector3.ZERO, set_more := {}) -> String:
	var turn: Variant = more.get("rot", 0.0); var e: Vector3 = Vector3(turn[0], turn[1], turn[2]) if turn is Array else Vector3(0, turn, 0); var b := Basis.from_euler(e * PI / 180.0, EULER_ORDER_XYZ); var p := v3(at)
	if more.get("mid", false): p -= b * Vector3(0, size.y / 2.0, 0)
	var w := base * Transform3D(b, p); var a := w.basis.get_euler(EULER_ORDER_XYZ) * 180.0 / PI
	if absf(a.x) > 179.99 and absf(a.z) > 179.99: a = Vector3(0, 180.0 - a.y, 0)          # a plain yaw past 90 degrees reads back as one
	if w.origin.y < -0.0005: said.append("%s: the engine keeps things at y 0 or over (asked for %.2f)" % [id, w.origin.y])
	var fields := {"position": xyz(w.origin), "rotation": xyz(a)}.merged(set_more)
	for k: String in ["material", "finish", "opacity", "hidden", "glow", "path"]: if more.has(k): fields[k] = more[k]
	run("object.set", {"id": id, "set": fields}); var up: String = more.get("parent", under)
	if up != "": run("object.set", {"id": id, "set": {"parent": up}})
	if more.get("in_take", false): var o := thing(id); o.showOnlyInTake = true
	return id
## kind: cube sphere capsule cylinder cone plane; size [w, h, d] in metres (one number: all three).
func add(kind: String, name: String, at: Variant, size: Variant = 1.0, color: Variant = "#c2c6c8", more := {}) -> String:
	var got := run("object.add", {"kind": kind}); if not got.ok: return ""
	var id := _name_id(got.affectedIds[0], name); var s: Vector3 = Vector3.ONE * size if size is float or size is int else Vector3(size[0], size[1], size[2]) if size is Array else size; var o := thing(id); var own := Vector3(o.footprint.width, maxf(o.height, 1e-9) if kind != "plane" else 1.0, o.footprint.depth)
	var k := (s / own).max(Vector3.ONE * 0.01); return _put(id, at, more, s, {"color": hex(color), "scale": xyz(k)})
func box(name: String, at: Variant, size: Variant, color: Variant = "#c2c6c8", more := {}) -> String: return add("cube", name, at, size, color, more)
func ball(name: String, at: Variant, size: Variant, color: Variant = "#c2c6c8", more := {}) -> String: return add("sphere", name, at, size, color, more)
## Upright, [diameter, height, diameter]; lay it down with rot.
func rod(name: String, at: Variant, size: Variant, color: Variant = "#c2c6c8", more := {}) -> String: return add("cylinder", name, at, size, color, more)
## A flat sheet on the floor, [w, d].
func sheet(name: String, at: Variant, size: Array, color: Variant = "#c2c6c8", more := {}) -> String: return add("plane", name, at, [size[0], 1.0, size[1]], color, more)
## A straight round stick from one point to another.
func stick(name: String, from: Variant, to: Variant, thick: float, color: Variant = "#c2c6c8", more := {}) -> String:
	var a := v3(from); var d := v3(to) - a; var q := Quaternion(Vector3.UP, d.normalized()) if d.normalized().dot(Vector3.UP) > -0.9999 else Quaternion(Vector3.RIGHT, PI); var e := Basis(q).get_euler(EULER_ORDER_XYZ) * 180.0 / PI
	return add("cylinder", name, a, [thick, d.length(), thick], color, more.merged({"rot": [e.x, e.y, e.z]}, true))
## A prop out of soft parts, one recipe (stage/recipe.gd EXAMPLES: blob box cylinder torus frame lathe tube extrude loft convex scatter; repeat, mirror, detail, gradient, op). At most 48 parts, 256 copies.
func sculpt(name: String, at: Variant, parts: Array, more := {}) -> String:
	var got := run("object.sculpt", {"recipe": {"version": 1, "parts": parts}, "name": name}.merged({"placement": {"x": 0.0, "y": 0.0, "z": 0.0}})); if not got.ok: return ""
	var id := _name_id(got.affectedIds[0], name); return _put(id, at, more, Vector3(0, thing(id).height, 0), {"scale": more.scale} if more.has("scale") else {})
## A node without a body: a handle for what hangs under it, moved by film.move or a motion.
func group(name: String, at: Variant = [0, 0, 0], more := {}) -> String:
	var got := run("object.add", {"kind": "empty"}); return _put(_name_id(got.affectedIds[0], name), at, more) if got.ok else ""
## type: point | spot | directional. l: {color, intensity, range (m, 0 no end), angle, softness, shadow, flicker, aim {x, y, z} or {id}}. At most 16 shine, 4 with a shadow.
func lamp(name: String, type: String, at: Variant, l := {}, more := {}) -> String:
	var got := run("object.add", {"kind": type + "-light"}, true); if not got.ok: return ""
	var id := _name_id(got.affectedIds[0], name); var own := l.duplicate(); if own.get("aim") is Array: own.aim = xyz(base * v3(own.aim))
	return _put(id, at, more, Vector3.ZERO, {"light": own})
## preset: smoke exhale steam fire sparks dust rain snow trail; e: what differs from it ({rate, life, size, grow, speed, spread, gravity, wind, area, color, opacity, additive, seed}). It blows along its own +Y.
func effect(name: String, preset: String, at: Variant, e := {}, more := {}) -> String:
	var got := run("object.add", {"kind": "effect"}); return _put(_name_id(got.affectedIds[0], name), at, more, Vector3.ZERO, {"effect": {"preset": preset}.merged(e, true)}) if got.ok else ""
## Letters as a body: size is their height, depth their thickness (0: flat).
func words(name: String, value: String, at: Variant, size: float, color: Variant, depth := 0.02, more := {}) -> String:
	var got := run("object.add", {"kind": "text", "text": {"value": value, "size": size, "depth": depth, "align": more.get("align", "center")}}); return _put(_name_id(got.affectedIds[0], name), at, more, Vector3.ZERO, {"color": hex(color)}) if got.ok else ""
## A ready prop of the engine at its grip: cigarette lighter exhale bat ball sword pistol. Answers {root, role: id ..}; `bind` holds what a motion spec's `objects` needs.
func kit(name: String, which: String, at: Variant, yaw := 0.0) -> Dictionary:
	var w := base * v3(at); var got := run("object.createKit", {"kit": which, "name": name, "position": xyz(w).merged({"rot": yaw + rad_to_deg(base.basis.get_euler().y)})}); if not got.ok: return {}
	var ids: Array = got.affectedIds; var out := {}
	for id: String in ids:
		var o: Dictionary = Rec.find(scene.objects, id); var role: String = "root" if id == ids[0] else str(o.name).trim_prefix(name).strip_edges(); var own := _name_id(id, name if role == "root" else name + "-" + role); out[role] = own
		for c: Dictionary in scene.objects: if c.get("parent") == id: c.parent = own
	return out
## Hangs a thing on somebody's bone (hips spine chest neck head left/rightShoulder Elbow Hand Knee Foot, "" the whole body), local {x, y, z, rotX, rot, rotZ} in the bone's own frame.
func attach(id: String, who: String, bone := "", local := {}) -> void: var o := thing(id); o.attach = {"characterId": who, "bone": bone if bone != "" else null}; o.merge(local, true)
## The same thing again at [[x, z, yaw?, scale?], ..].
func copies(id: String, places: Array) -> Array:
	var out := []; var from := thing(id); var kids := Things.descendants(scene.objects, id).size()
	for i in range(0, places.size(), 48 / (kids + 1)):
		var got := run("object.duplicate", {"objectId": id, "copies": places.slice(i, i + 48 / (kids + 1)).map(func(p: Array) -> Dictionary:
			var w := base * Vector3(p[0], from.y - base.origin.y, p[1]); var c := {"x": _r(w.x), "z": _r(w.z), "rot": fmod((p[2] if p.size() > 2 else 0.0) + rad_to_deg(base.basis.get_euler().y), 360.0)}; if p.size() > 3: c.scale = p[3]
			return c)}); for a: Variant in got.get("affectedIds", []): _ids[a] = true; out.append(a)
	return out
