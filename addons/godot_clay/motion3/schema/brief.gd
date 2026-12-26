extends RefCounted
## A JSON Schema fragment (describe.gd) as one short type line, for topic "essentials": `{f: int, set: object, step?: string[]}`. `?` marks an optional field,
## `=v` a default, `lo..hi` a range, `A | B` a choice, `[key]: T` a map, `a_l|r` a field that has a twin of the same type, `a|b?: T` optional fields with the
## same schema; a $ref to a shared shape keeps its name (vec3, key, ...). With opts.means each field also says what it means, from the schema's description.
## Ported from CozyClay 3.3.10 src/motion3/schema/brief.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const BARE := {"integer": "int", "number": "number", "string": "string", "boolean": "bool"}

static func _match(pattern: String, s: String) -> RegExMatch: return RegEx.create_from_string(pattern).search(s)
static func _range(s: Dictionary) -> String: return " %s..%s" % [JS.text(s.minimum), JS.text(s.maximum)] if s.has("minimum") and s.has("maximum") else ""
## A literal: strings in single quotes, so the JSON answer needs no escapes.
static func _lit(v: Variant) -> String: return "'%s'" % v if v is String or v is StringName else JS.json(v)
static func _dflt(s: Dictionary) -> String: return "=" + _lit(s.default) if s.has("default") else ""
static func _wrap(t: String) -> String: return "(%s)" % t if _match("[ |]", t) != null and _match("^[{\\[].*[}\\]]$", t) == null else t
## The key name of a map from its description: "scene object or group id -> hinge or carry" gives "scene object or group id".
static func _key_of(s: Dictionary) -> String: var m := _match("^(?:[^:]*: )?(.+?) -> ", str(s.get("description", ""))); return m.get_string(1) if m != null else "name"

## A value as a JS literal with single-quoted strings: an example inside a JSON string needs no escapes.
static func literal(v: Variant) -> String:
	if v is Array: return "[%s]" % ", ".join(PackedStringArray(v.map(literal)))
	if v is Dictionary: return "{%s}" % ", ".join(PackedStringArray(v.keys().map(func(k: Variant) -> String: return "%s: %s" % [k, literal(v[k])])))
	return _lit(v)

## The tail a description shares with an earlier one in the same line, from a word after ", " or ": ".
static func _shared_tail(d: String, earlier: String) -> String:
	var i := 0; while i < d.length() and i < earlier.length() and d[d.length() - 1 - i] == earlier[earlier.length() - 1 - i]: i += 1
	var tail := d.substr(d.length() - i); var m := _match("[,:] \\S", tail)
	return "" if m == null or tail.length() - m.get_start() < 40 else tail.substr(m.get_start() + 2)

## "(meaning)" once: one that ends like an earlier field's says "as <that field>" instead of the tail; a field a sibling choice already explained (opts.seen)
## says nothing.
static func _mean(name: String, d: String, opts: Dictionary, said: Array) -> String:
	var key := name + "\n" + d
	if opts.get("seen") != null: if opts.seen.has(key): return ""
	if opts.get("seen") != null: opts.seen[key] = true
	for e: Array in said:
		var tail := _shared_tail(d, e[1])
		if tail != "": return " (%s, as %s)" % [d.left(d.length() - tail.length() - 2), e[0]]
	said.append([name, d]); return " (%s)" % d

static func _typed(name: String, v: Dictionary, inner: Dictionary, opts: Dictionary, said: Array) -> String:
	var t := type_line(v, inner); var d: String = v.get("description", "")
	return t + (_mean(name, d, opts, said) if opts.get("means", false) and d != "" and _match("^(degrees|m)$", d) == null and not d in t else "")

## The fields of an object schema: `{ a: T, b?: T }`, a map `{ [key]: T }`, or both.
static func _object_line(s: Dictionary, opts: Dictionary) -> String:
	var req: Array = s.get("required", []); var props: Dictionary = s.get("properties", {})
	if opts.get("depth", -1) == 0: return "object"
	var inner := {"means": opts.get("means", false), "depth": opts.get("depth", -1) - 1 if opts.get("depth", -1) > 0 else -1}
	# a long table of optional numbers with defaults (checks.limits): the names only
	if props.size() > 8 and req.is_empty() and props.values().all(func(v: Dictionary) -> bool: return v.get("type") == "number" and v.has("default")): return "{ [%s]: number }" % "|".join(PackedStringArray(props.keys()))
	var twin := func(v: Dictionary) -> String: return str(v.get("$ref", "")).trim_prefix("#/properties/") if str(v.get("$ref", "")).begins_with("#/properties/") else ""
	var twinned: Array = props.values().map(twin); var said := []; var groups := {}; var fields := PackedStringArray()
	# optional fields that read the same share one entry: `pitch|spine_pitch?: T`
	for k: String in props:
		if twin.call(props[k]) != "": continue
		var name := k.trim_suffix("_l") + "_l|r" if k in twinned and k.ends_with("_l") else k; var t := _typed(name, props[k], inner, opts, said); var same := "\n" + k if k in req else t
		if not groups.has(same): groups[same] = {"names": PackedStringArray()}
		groups[same].names.append(name); groups[same].t = t; groups[same].req = k in req
	for g: Dictionary in groups.values(): fields.append("%s%s: %s" % ["|".join(g.names), "" if g.req else "?", g.t])
	for p: String in s.get("patternProperties", {}): fields.append("/%s/: %s" % [p, _typed(p, s.patternProperties[p], inner, opts, said)])
	var extra: Variant = s.get("additionalProperties")
	if extra is Dictionary: fields.append("[%s]: %s" % ["|".join(PackedStringArray(s.propertyNames["enum"])) if s.has("propertyNames") else _key_of(s), _typed("", extra, inner, opts, said)])
	return "{%s}" % ", ".join(fields) if fields.size() else "object" + (" (%s)" % s.description if s.has("description") else "")

## schema -> type line; opts {means: each field's meaning too, depth: stop at that many object levels ("object")}.
static func type_line(s: Variant, opts := {}) -> String:
	if not s is Dictionary: return "any"
	var title: String = s.title + " " if s.get("title", "") != "" else ""
	if s.has("$ref"): return str(s["$ref"]).get_slice("/", str(s["$ref"]).get_slice_count("/") - 1) + _dflt(s)
	if s.has("const"): return _lit(s["const"])
	if s.has("enum"): return "|".join(PackedStringArray(s["enum"].map(_lit))) + _dflt(s)
	if s.has("oneOf"):
		var shapes: Array = s.oneOf.filter(func(o: Dictionary) -> bool: return not (o.size() == 1 and o.has("required"))); var picks := []
		for o: Dictionary in s.oneOf: if o.size() == 1 and o.has("required"): picks.append_array(o.required)
		var own := _object_line(s, opts) if s.get("type") == "object" or s.has("properties") else ""
		# the choices share what they explained: a field that reads the same in an earlier choice says nothing more
		var seen := {}; var with := opts.duplicate(); with.seen = seen; var choice := ""
		if shapes.size() and shapes.all(func(o: Dictionary) -> bool: return o.has("pattern") and not o.has("type")): choice = "string: " + "; ".join(PackedStringArray(shapes.map(func(o: Dictionary) -> String: return o.get("description", o.pattern))))
		else: choice = " | ".join(PackedStringArray(shapes.map(func(o: Dictionary) -> String: return type_line(o, with))))
		var parts := PackedStringArray(); for p: String in [title + own, choice, "(one of %s)" % "|".join(PackedStringArray(picks)) if picks.size() else ""]: if p != "": parts.append(p)
		return " ".join(parts) + ("" if own != "" else _dflt(s))
	if s.get("type") == "array":
		if s.has("prefixItems"): return "[%s]" % ", ".join(PackedStringArray(s.prefixItems.map(func(x: Variant) -> String: return type_line(x, opts))))
		if not s.has("items"): return "array" + (" (%s)" % s.description if s.has("description") else "")
		var most: int = s.get("maxItems", 0); return _wrap(type_line(s.items, opts)) + "[]" + (" (%d)" % most if most and s.get("minItems") == most else " (<= %d)" % most if most else "")
	if s.get("type") == "object" or s.has("properties"): return title + _object_line(s, opts)
	return BARE.get(s.get("type"), "any") + _range(s) + _dflt(s)
