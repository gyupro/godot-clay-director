extends RefCounted
## A lamp inside a solid thing that casts shadows lights almost nothing: which lamps that is true for, and the warning about it.
## Ported from CozyClay 3.3.10: src/light-blockers.js.   License: AGPL-3.0-or-later (godot_clay).
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Look := preload("res://addons/godot_clay/stage/thing_look.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const CASTERS := ["cube", "sphere", "capsule", "cylinder", "cone", "sculpt", "mesh"]     # a plane and a card have no inside
const DEG := PI / 180.0
const EPS := 1e-6
const MOST := 4

static func _n(o: Dictionary, key: String, other := 0.0) -> float: var v: Variant = o.get(key); return other if v == null else float(v)
static func _scale(o: Dictionary, key: String) -> float: var v := _n(o, key); return v if v != 0.0 else 1.0
static func _turn(angle: float, a: float, b: float) -> Array: var c := V64.cs(angle * DEG); var s := V64.sn(angle * DEG); return [a * c + b * s, b * c - a * s]
## A point of the world in a thing's own frame, its size taken out.
static func to_local(o: Dictionary, x: float, y: float, z: float) -> Array:
	x -= _n(o, "x"); y -= _n(o, "y"); z -= _n(o, "z")
	var r := _turn(_n(o, "rotX"), y, z); y = r[0]; z = r[1]
	r = _turn(_n(o, "rot"), z, x); z = r[0]; x = r[1]
	r = _turn(_n(o, "rotZ"), x, y); x = r[0]; y = r[1]
	return [x / _scale(o, "scaleX"), y / _scale(o, "scaleY"), z / _scale(o, "scaleZ")]
## Whether a local point is inside what is drawn: the simple shapes exactly, everything else by its box.
static func inside(o: Dictionary, p: Array) -> bool:
	var size: Dictionary = Rec.opt(o, "footprint", {}); var w := _n(size, "width") / 2.0; var d := _n(size, "depth") / 2.0; var h := _n(o, "height"); var y: float = p[1]
	if not (w > EPS and d > EPS and h > EPS) or y <= EPS or y >= h - EPS: return false
	var u: float = p[0] / w; var v: float = p[2] / d; var ring := u * u + v * v
	match o.renderer:
		"sphere": var up := 2.0 * y / h - 1.0; return ring + up * up < 1.0 - EPS
		"cylinder": return ring < 1.0 - EPS
		"cone": var left := 1.0 - y / h; return ring < left * left - EPS
		"capsule": var off := maxf(0.0, maxf(w - y, y - (h - w))) / w; return ring + off * off < 1.0 - EPS
	return absf(u) < 1.0 - EPS and absf(v) < 1.0 - EPS

## Whether a point of the world is as near to a thing as its farthest corner: no turn is needed to see that most things are far away.
static func _reaches(o: Dictionary, x: float, y: float, z: float) -> bool:
	var size: Dictionary = Rec.opt(o, "footprint", {}); var w := _n(size, "width") / 2.0 * _scale(o, "scaleX"); var h := _n(o, "height") * _scale(o, "scaleY"); var d := _n(size, "depth") / 2.0 * _scale(o, "scaleZ")
	x -= _n(o, "x"); y -= _n(o, "y"); z -= _n(o, "z"); return not x * x + y * y + z * z > (w * w + h * h + d * d) * 1.001

## [{light, by}] for every lamp that casts a shadow from inside a thing that casts one. A sun is not a lamp: its place only starts its shadow box.
static func blocked(objects: Array) -> Array:
	var casting: Array = Look.shadows(objects).casting; var out := []
	var lamps := objects.filter(func(o: Dictionary) -> bool: return o.get("id") in casting and o.get("attach") == null and o.light.type != "directional") if casting else []
	var solids := objects.filter(func(o: Dictionary) -> bool: return o.get("renderer") in CASTERS and o.get("glow") == null and o.get("attach") == null) if lamps else []
	for lamp: Dictionary in lamps:
		var x := _n(lamp, "x"); var y := _n(lamp, "y"); var z := _n(lamp, "z")
		for o: Dictionary in solids:
			if o.id != lamp.id and _reaches(o, x, y, z) and inside(o, to_local(o, x, y, z)) and not Things.is_hidden(o, objects): out.append({"light": lamp, "by": o}); break
	return out
static func _label(o: Dictionary) -> String: return "%s (%s)" % [Rec.cut(o.name, 24), o.id] if Rec.text(o.get("name")) and o.name != o.id else str(o.id)
static func _warning(pair: Dictionary) -> Dictionary:
	var said := "Blocked: inside %s, which casts shadows, so it lights almost nothing. Move it out or set shadow false." % _label(pair.by)
	return {"code": "LIGHT_BLOCKED", "id": pair.light.id, "message": said.substr(0, 119) + "…" if said.length() > 120 else said}
## The answer to an edit with the warnings about lamps added: too many lamps, too many shadows, and lamps shut in by something the edit touched.
static func with_warnings(result: Dictionary, objects: Array) -> Dictionary:
	var out := Look.with_warnings(result, objects); var ids: Array = Rec.opt(result, "affectedIds", [])
	var more := blocked(objects).filter(func(p: Dictionary) -> bool: return p.light.id in ids or p.by.id in ids).slice(0, MOST).map(_warning)
	return out.merged({"warnings": Rec.opt(out, "warnings", []) + more}, true) if more else out
