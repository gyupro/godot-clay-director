extends RefCounted
## What a thing carries beside its place: its colour, its light, its glow, its surface and where a hand takes hold of it; and of the lights which are drawn.
## Ported from CozyClay 3.3.10: src/object-look.js, src/object-colors.js, src/object-grasp.js, the record rules of src/material-presets.js.
## License: AGPL-3.0-or-later (godot_clay).   The values a frame reads (flicker, caps) are pure functions of the records and the frame.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")

# ---------------------------------------------------------------- colours ---

const GREY_BOX := "#c2c6c8"
const COLORS := ["#e2e5e6", GREY_BOX, "#9aa1a5", "#767d81", "#d9b18c", "#8fae9b", "#d94a4a", "#4a7bd9", "#e2c04a", "#4fa86a"]
const RECENT_MAX := 6
## The colours mixed by hand after mixing `mixed`: newest first, each once, none of the palette, at most six.
static func remember_color(list: Variant, mixed: Variant) -> Array:
	var clean := []
	for v: Variant in JS.list(list): var c := Rec.hex(v); if c != "" and not c in clean and not c in COLORS: clean.append(c)
	var color := Rec.hex(mixed)
	if color != "" and not color in COLORS: clean.erase(color); clean.push_front(color)
	return clean.slice(0, RECENT_MAX)

# ----------------------------------------------------------- light and glow ---

const LIGHT := "light"
## What one authored unit of a point or spot light is in three.js (candela there); a directional light's number is three's own.
const INTENSITY_SCALE := 0.35
const DIRECTIONAL_MAX := 4.0
const LIGHT_CAP := 16
const SHADOW_CAP := 4
const LIGHT_DEFAULTS := {
	"point": {"type": "point", "color": "#ffc787", "intensity": 5.0, "range": 0.0, "angle": 30.0, "softness": 0.3, "shadow": false, "flicker": 0.0, "aim": null},
	"spot": {"type": "spot", "color": "#ffe0b2", "intensity": 40.0, "range": 0.0, "angle": 30.0, "softness": 0.3, "shadow": true, "flicker": 0.0, "aim": null},
	"directional": {"type": "directional", "color": "#fff4e0", "intensity": 1.0, "range": 0.0, "angle": 30.0, "softness": 0.3, "shadow": true, "flicker": 0.0, "aim": null},
}
const GLOW_DEFAULTS := {"color": "#ff9a3c", "intensity": 4.0, "halo": 1.5}
const LIGHT_ENTRY := {"kind": LIGHT, "label": "Light", "group": "Lights", "footprint": {"width": 0.0, "depth": 0.0}, "height": 0.0, "color": "#ffd38a"}
## The three kinds that can be made; placeY is where a new one hangs.
const LIGHT_MENU := [
	{"kind": "point-light", "renderer": LIGHT, "label": "Point light", "group": "Lights", "footprint": {"width": 0.0, "depth": 0.0}, "height": 0.0, "color": "#ffc787", "placeY": 1.5, "light": LIGHT_DEFAULTS.point},
	{"kind": "spot-light", "renderer": LIGHT, "label": "Spot light", "group": "Lights", "footprint": {"width": 0.0, "depth": 0.0}, "height": 0.0, "color": "#ffe0b2", "placeY": 3.0, "light": LIGHT_DEFAULTS.spot},
	{"kind": "directional-light", "renderer": LIGHT, "label": "Directional light", "group": "Lights", "footprint": {"width": 0.0, "depth": 0.0}, "height": 0.0, "color": "#fff4e0", "placeY": 6.0, "light": LIGHT_DEFAULTS.directional},
]
static func light_entry(kind: String) -> Dictionary:
	if kind == LIGHT: return LIGHT_ENTRY
	for e: Dictionary in LIGHT_MENU: if e.kind == kind: return e
	return {}

## A number or a text that is one, kept between two others; anything else is `other`.
static func _within(d: Dictionary, key: String, other: float, lo: float, hi: float) -> float:
	var v: Variant = d.get(key); var n := JS.number(v) if v is float or v is int or v is String else NAN
	return clampf(n, lo, hi) if is_finite(n) else other
static func _color(v: Variant, other: String) -> String: var c := Rec.hex(v); return c if c != "" else other
static func _point(v: Variant) -> Variant:
	if not v is Dictionary: return null
	var out := {"x": Rec.num(v, "x"), "y": Rec.num(v, "y"), "z": Rec.num(v, "z")}
	return out if is_finite(out.x) and is_finite(out.y) and is_finite(out.z) else null
## A point in the world, or {id} of somebody or something the light follows. A value that holds both means the one written last.
static func _aim(v: Variant) -> Variant:
	var id: Variant = {"id": v.id} if v is Dictionary and Rec.text(v.get("id")) and Rec.units(v.id) <= 80 else null; var spot: Variant = _point(v)
	if id != null and spot != null: return id if str(v.keys()[-1]) == "id" else spot
	return id if id != null else spot

## A stored or asked for light with every field; `hint` is the type it was made as.
static func light(v: Variant, hint: Variant = "point") -> Dictionary:
	var s: Dictionary = v if v is Dictionary else {}; var type: String = s.type if s.get("type") is String and LIGHT_DEFAULTS.has(s.type) else hint if hint is String and LIGHT_DEFAULTS.has(hint) else "point"; var base: Dictionary = LIGHT_DEFAULTS[type]
	return {"type": type, "color": _color(s.get("color"), base.color), "intensity": _within(s, "intensity", base.intensity, 0.0, DIRECTIONAL_MAX if type == "directional" else 1000.0), "range": _within(s, "range", base.range, 0.0, 100.0),
		"angle": _within(s, "angle", base.angle, 1.0, 89.0), "softness": _within(s, "softness", base.softness, 0.0, 1.0), "shadow": s.shadow if s.get("shadow") is bool else base.shadow, "flicker": _within(s, "flicker", base.flicker, 0.0, 1.0), "aim": _aim(s.get("aim"))}
## {color, intensity, halo}, or null for none.
static func glow(v: Variant) -> Variant:
	if not v is Dictionary: return null
	return {"color": _color(v.get("color"), GLOW_DEFAULTS.color), "intensity": _within(v, "intensity", GLOW_DEFAULTS.intensity, 0.0, 20.0), "halo": _within(v, "halo", GLOW_DEFAULTS.halo, 0.0, 4.0)}

# --------------------------------------------------------------- surfaces ---

const DRAWS_LOOK := ["cube", "sphere", "capsule", "cylinder", "cone", "plane"]
static func material_keys(renderer: Variant) -> Array: return ["material", "finish"] if renderer in DRAWS_LOOK else []
static func _names(key: String) -> Array: return ClayLook.LOOKS.keys() if key == "material" else ClayLook.FINISH_ROUGHNESS.keys()
static func material_fields(record: Dictionary, renderer: Variant) -> Dictionary:
	var out := {}
	for key: String in material_keys(renderer): if record.get(key) is String and record[key] in _names(key): out[key] = record[key]
	return out
static func material_patch(object: Dictionary, patch: Dictionary) -> Dictionary:
	var out := {}
	for key: String in material_keys(object.get("renderer")):
		if not patch.has(key): continue
		var v: Variant = patch[key]
		if v == null and object.has(key): out[key] = null
		elif v is String and v in _names(key) and not (object.get(key) is String and object[key] == v): out[key] = v
	return out

# ------------------------------------------------- the parts of the record ---

## The light, glow, showOnlyInTake, material and finish a normalized record carries. A light always has its light, the rest is there only when it is.
static func fields(record: Dictionary, entry: Dictionary) -> Dictionary:
	var out := {}; var renderer: String = entry.get("renderer", entry.kind)
	if renderer == LIGHT:
		var own: Variant = JS.field(record.get("light"), "type"); out.light = light(record.get("light"), own if own != null else JS.field(entry.get("light"), "type"))
	var g: Variant = glow(record.get("glow"))
	if g != null: out.glow = g
	if record.get("showOnlyInTake") is bool and record.showOnlyInTake: out.showOnlyInTake = true
	out.merge(material_fields(record, renderer), true); return out
## The same part of a change: each field lies over the record's own; only what differs comes back.
static func patch(object: Dictionary, change: Dictionary) -> Dictionary:
	var out := {}
	if (change.get("light") is Dictionary or change.get("light") is Array) and object.get("renderer") == LIGHT:
		var next := light(JS.dict(object.get("light")).merged(JS.dict(change.light), true), JS.field(object.get("light"), "type"))
		if not Rec.same(next, object.get("light")): out.light = next
	if change.has("glow"):
		var next: Variant = null if change.glow == null else glow(JS.dict(object.get("glow")).merged(JS.dict(change.glow), true))
		if not Rec.same(next, object.get("glow")): out.glow = next
	out.merge(material_patch(object, change), true); return out

# ------------------------------------------------------------ grasp sockets ---

const SOCKETS := 8
static var _name := RegEx.create_from_string("^[A-Za-z0-9_-]{1,32}\\z")
static func _vec(v: Variant, most: float) -> Array:
	return v.map(func(x: float) -> float: return JS.round_to(x, 4)) if JS.is_vec3(v) and v.all(func(x: float) -> bool: return absf(x) <= most) else []
static func _dir(v: Variant) -> Array:
	var u := _vec(v, 1e3); if u.is_empty(): return []
	var n := sqrt(u[0] * u[0] + u[1] * u[1] + u[2] * u[2]); return u.map(func(x: float) -> float: return JS.round_to(x / n, 4)) if n > 1e-6 else []
static func grasp(v: Variant) -> Variant:
	if not v is Dictionary: return null
	var out := {}
	for name: Variant in Rec.js_keys(v):
		var s: Variant = v[name]
		if out.size() >= SOCKETS or not _name.search(str(name)) or not s is Dictionary: continue
		var spot := _vec(s.get("at"), 10.0)
		if spot.is_empty(): continue
		out[name] = {"at": spot}
		for k: String in ["axis", "from", "thumb"]: var d := _dir(s.get(k)); if not d.is_empty(): out[name][k] = d
	return null if out.is_empty() else out
static func grasp_fields(record: Dictionary) -> Dictionary: var g: Variant = grasp(record.get("grasp")); return {} if g == null else {"grasp": g}
static func grasp_patch(object: Dictionary, change: Dictionary) -> Dictionary:
	if not change.has("grasp"): return {}
	var next: Variant = grasp(change.grasp); return {} if Rec.same(next, object.get("grasp")) else {"grasp": next}

# ---------------------------------------------------------- lights a frame ---

const M32 := 0xFFFFFFFF
static func _seed(id: String) -> int:
	var h := 0x811c9dc5
	for i in id.length(): h = ((h ^ id.unicode_at(i)) * 0x01000193) & M32
	return h
static func _cell(from: int, cell: int) -> float:
	var h := ((from ^ (((cell & M32) * 0x27d4eb2d) & M32)) * 0x165667b1) & M32
	h = ((h ^ (h >> 15)) * 0x85ebca6b) & M32; h = ((h ^ (h >> 13)) * 0xc2b2ae35) & M32
	return float(h ^ (h >> 16)) / 2147483647.0 - 1.0
static func _noise(from: int, t: float) -> float:
	var cell := floori(t); var f := t - cell; var s := f * f * (3.0 - 2.0 * f); return _cell(from, cell) * (1.0 - s) + _cell(from, cell + 1) * s
## What a flickering light is multiplied by at a frame: 1 when steady, 0.3 wavers like a candle, 0.6 jumps like a lighter.
static func flicker(id: String, frame: float, amount: Variant, fps := 24.0) -> float:
	var depth := _within({"v": amount}, "v", 0.0, 0.0, 1.0)
	if not depth > 0.0: return 1.0
	var from := _seed(id); var t := (frame if is_finite(frame) else 0.0) / (fps if fps > 0.0 else 24.0)
	return maxf(0.0, 1.0 + depth * 0.65 * (0.55 * _noise(from, t * 7.0) + 0.3 * _noise(from ^ 0x9e3779b9, t * 15.0) + 0.15 * _noise(from ^ 0x7f4a7c15, t * 31.0)))

## Which of the shown lights are drawn and which of those cast a shadow, in the order of the records: {casting, capped, unlit}, all ids.
## hidden(record) drops what the stage does not draw; without it a record's own `hidden`.
static func shadows(objects: Array, hidden := Callable()) -> Dictionary:
	var shown := objects.filter(func(o: Variant) -> bool: return o is Dictionary and o.get("renderer") == LIGHT and not (hidden.call(o) if hidden.is_valid() else o.get("hidden") == true))
	var ids := func(rows: Array) -> Array: return rows.map(func(o: Dictionary) -> Variant: return o.get("id"))
	var asking := shown.slice(0, LIGHT_CAP).filter(func(o: Dictionary) -> bool: return JS.field(o.get("light"), "shadow") == true)
	return {"casting": ids.call(asking.slice(0, SHADOW_CAP)), "capped": ids.call(asking.slice(SHADOW_CAP)), "unlit": ids.call(shown.slice(LIGHT_CAP))}
## The records as the stage draws them: shadowCapped lights without their shadow, lightCapped ones not at all.
static func capped(objects: Array) -> Array:
	var s := shadows(objects)
	if s.capped.is_empty() and s.unlit.is_empty(): return objects
	return objects.map(func(o: Dictionary) -> Dictionary:
		var dark: bool = o.id in s.unlit
		return o.merged({"light": o.light.merged({"shadow": false}, true), ("lightCapped" if dark else "shadowCapped"): true}, true) if dark or o.id in s.capped else o)
static func _whole(ids: Array, room: int) -> String:
	var shown := 0; var length := 0
	while shown < ids.size() and length + Rec.units(ids[shown]) + 2 <= room: length += Rec.units(ids[shown]) + 2; shown += 1
	return ", ".join(PackedStringArray(ids.slice(0, shown) + (["%d more" % (ids.size() - shown)] if shown < ids.size() else [])))
## What a change must be told about lights past either cap, of the records it touched: [{code, id, message}], at most four.
static func cap_warnings(objects: Array, ids: Variant = null, hidden := Callable()) -> Array:
	var s := shadows(objects, hidden); var touched := func(id: Variant) -> bool: return ids == null or id in ids
	return (s.unlit.filter(touched).map(func(id: String) -> Dictionary: return {"code": "LIGHT_CAP", "id": id, "message": "Lights nothing: only the first %d shown lights are drawn." % LIGHT_CAP})
		+ s.capped.filter(touched).map(func(id: String) -> Dictionary: return {"code": "SHADOW_CAP", "id": id, "message": "Renders without a shadow: only %d lights cast shadows (%s)." % [SHADOW_CAP, _whole(s.casting, 56)]})).slice(0, 4)
static func with_warnings(result: Dictionary, objects: Array) -> Dictionary:
	var list := cap_warnings(objects, JS.list(result.get("affectedIds"))); return result.merged({"warnings": JS.list(result.get("warnings")) + list}, true) if list.size() else result
