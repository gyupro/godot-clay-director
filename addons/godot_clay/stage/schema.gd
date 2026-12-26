extends RefCounted
## Checks a command's arguments against what it takes, and says what is wrong in CozyClay's own words.
## Ported from CozyClay 3.3.10: src/studio-agent-protocol.js (validateStudioSchema), src/studio-schema-errors.js.   License: AGPL-3.0-or-later (godot_clay).
## A schema is JSON: {type, properties, required, additionalProperties, items, minItems, maxItems, uniqueItems, enum, const, pattern, minLength, maxLength, minimum, maximum, exclusiveMinimum, default, oneOf | anyOf}.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const LIST_MAX := 24
const PREVIEW_MAX := 40
const SAFE := 9007199254740991.0

## {value: the arguments as the command gets them (fields in the schema's order, defaults put in)} or {message, path, rule}.
static func check(schema: Dictionary, value: Variant, path := "$.args") -> Dictionary:
	if schema.has("oneOf") or schema.has("anyOf"): return _union(schema, value, path)
	if schema.has("const"): return {"value": value} if JS.same(value, schema.const) else _wrong(path, schema, value)
	match schema.type:
		"null": return {"value": null} if value == null else _wrong(path, schema, value)
		"boolean": return {"value": value} if value is bool else _wrong(path, schema, value)
		"object": return _object(schema, value, path)
		"array": return _array(schema, value, path)
		"string": return _string(schema, value, path)
	if not JS.is_num(value) or not is_finite(value): return _wrong(path, schema, value)
	if schema.type == "integer" and (value != floorf(value) or absf(value) > SAFE): return _no("%s: expected an integer, got %s." % [path, JS.num(value)], path, "type")
	if schema.has("exclusiveMinimum") and value <= schema.exclusiveMinimum: return _no("%s: must be greater than %s, got %s." % [path, JS.num(schema.exclusiveMinimum), JS.num(value)], path, "range")
	if schema.has("minimum") and value < schema.minimum or schema.has("maximum") and value > schema.maximum:
		return _no("%s: Expected a number within [%s], got %s." % [path, ", ".join(PackedStringArray(["minimum", "maximum"].filter(func(k: String) -> bool: return schema.has(k)).map(func(k: String) -> String: return JS.num(schema[k])))), JS.num(value)], path, "range")
	return {"value": value}

static func _no(message: String, path: String, rule: String) -> Dictionary: return {"message": message, "path": path, "rule": rule}
static func _wrong(path: String, schema: Dictionary, value: Variant) -> Dictionary: return _no("%s: expected %s, got %s." % [path, _type(schema), _preview(value) if schema.has("const") else _kind(value)], path, "type")
static func _object(schema: Dictionary, value: Variant, path: String) -> Dictionary:
	if not value is Dictionary: return _wrong(path, schema, value)
	var open := JS.same(schema.get("additionalProperties"), true); var fields: Dictionary = schema.properties; var out := {}
	for k: String in value:
		if fields.has(k): continue
		if open: out[k] = value[k]; continue
		return _no("%s has unknown field %s; %s." % [path, _preview(k), "allowed: " + _list(fields.keys()) if fields.size() else "it takes no fields"], path, "unknown_field")
	for k: String in fields:
		if value.has(k):
			var got := check(fields[k], value[k], "%s.%s" % [path, k]); if got.has("message"): return got
			out[k] = got.value
		elif k in schema.get("required", []): return _no("%s: missing required field \"%s\"." % [path, k], "%s.%s" % [path, k], "missing")
		elif fields[k].has("default"): out[k] = fields[k].default
	return {"value": out}
static func _array(schema: Dictionary, value: Variant, path: String) -> Dictionary:
	if not value is Array: return _wrong(path, schema, value)
	var lo: float = schema.get("minItems", 0.0); var hi: float = schema.get("maxItems", INF)
	if value.size() < lo or value.size() > hi:
		var want := "exactly %s" % JS.num(lo) if lo == hi else "at least %s" % JS.num(lo) if hi == INF else "at most %s" % JS.num(hi) if lo == 0.0 else "%s to %s" % [JS.num(lo), JS.num(hi)]
		return _no("%s: expected %s item%s, got %d.%s" % [path, want, "" if lo == hi and lo == 1.0 else "s", value.size(), " " + schema["x-studio-bound"] if schema.has("x-studio-bound") else ""], path, "items")
	var out := []
	for i in value.size():
		var got := check(schema.items, value[i], "%s[%d]" % [path, i]); if got.has("message"): return got
		out.append(got.value)
	if JS.same(schema.get("uniqueItems"), true):
		var seen := {}
		for v: Variant in out:
			var t := Rec.json(v); if seen.has(t): return _no("%s: items must be unique; %s appears twice." % [path, t if t.length() <= PREVIEW_MAX else "one item"], path, "unique")
			seen[t] = true
	return {"value": out}
static func _string(schema: Dictionary, value: Variant, path: String) -> Dictionary:
	if not value is String: return _wrong(path, schema, value)
	if Rec.trim(value) == "": return _no("%s: must not be empty." % path, path, "length")
	if schema.has("maxLength") and value.length() > schema.maxLength: return _no("%s: over %s characters. %s" % [path, JS.num(schema.maxLength), schema.description] if schema.has("description") else "%s: at most %s characters, got %d." % [path, JS.num(schema.maxLength), value.length()], path, "length")
	if schema.has("pattern") and _pattern(schema.pattern).search(value) == null: return _no("%s: %s does not match %s." % [path, _preview(value), schema.pattern], path, "pattern")
	if schema.has("enum") and not value in schema.enum: return _no("%s: %s is not one of: %s." % [path, _preview(value), _list(schema.enum)], path, "enum")
	return {"value": value}
static var _patterns := {}
static func _pattern(p: String) -> RegEx: return _patterns.get_or_add(p, RegEx.create_from_string(p.trim_suffix("$") + "\\z" if p.ends_with("$") else p))

## One of several forms: the one that fits; else what the form meant by the value says, or the failure that lies deepest.
static func _union(schema: Dictionary, value: Variant, path: String) -> Dictionary:
	var fits := []; var fails := []
	for branch: Dictionary in schema.get("oneOf", schema.get("anyOf", [])):
		var got := check(branch, value, path)
		if got.has("message"): fails.append([branch, got])
		else: fits.append(got)
	if fits.is_empty():
		var meant := _meant(fails, value); if meant.size(): return meant
		var forms := _forms_refusal(path, fails, value); if forms != "": return _no(forms, path, "variant")
		var deepest: Dictionary = fails[0][1]; for f: Array in fails: if f[1].path.length() > deepest.path.length(): deepest = f[1]
		return deepest
	if fits.size() != 1 and schema.has("oneOf"): return _no("%s: matches %d variants; send the fields of exactly one." % [path, fits.size()], path, "variant")
	return fits[0]
static func _meant(fails: Array, value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	var kind: Variant = JS.field(value.get("target"), "kind")
	if kind != null:
		for f: Array in fails: if JS.same(JS.field(JS.field(JS.field(JS.field(JS.field(f[0], "properties"), "target"), "properties"), "kind"), "const"), kind): return f[1]
		return {}
	var picked := fails.filter(func(f: Array) -> bool:
		var fields: Dictionary = f[0].get("properties", {}); var fixed := fields.keys().filter(func(k: String) -> bool: return fields[k].has("const")); return fixed.size() > 0 and fixed.all(func(k: String) -> bool: return value.has(k) and JS.same(value[k], fields[k].const)))
	return picked[0][1] if picked.size() == 1 else {}
static func _plain(schema: Dictionary) -> bool: return schema.get("oneOf", schema.get("anyOf")).all(_plain) if schema.has("oneOf") or schema.has("anyOf") else not schema.get("type") in ["object", "array"]
static func _forms(schema: Dictionary) -> Array:
	if schema.has("oneOf") or schema.has("anyOf"):
		var out := []; for b: Dictionary in schema.get("oneOf", schema.get("anyOf")): out.append_array(_forms(b))
		return out
	if schema.has("const"): return [Rec.json(schema.const)]
	if schema.has("enum"): return schema.enum.map(Rec.json)
	if schema.type == "boolean": return ["true", "false"]
	var number: bool = schema.type in ["number", "integer"] and (schema.has("minimum") or schema.has("maximum"))
	return [_type(schema) + (" within [%s, %s]" % [JS.num(schema.minimum) if schema.has("minimum") else "-inf", JS.num(schema.maximum) if schema.has("maximum") else "inf"] if number else "")]
static func _forms_refusal(path: String, fails: Array, value: Variant) -> String:
	if not fails.all(func(f: Array) -> bool: return f[1].path == path): return ""
	if (value is Dictionary or value is Array) and not fails.all(func(f: Array) -> bool: return _plain(f[0])): return ""
	var forms := []; for f: Array in fails: for t: String in _forms(f[0]): if not t in forms: forms.append(t)
	if forms.size() > LIST_MAX: forms = forms.slice(0, LIST_MAX) + ["... (%d in all)" % forms.size()]
	var words: String = "%s or %s" % [", ".join(PackedStringArray(forms.slice(0, -1))), forms[-1]] if forms.size() > 1 else forms[0]
	return "%s must be %s, got %s." % [path, words, _kind(value) if value is Dictionary or value is Array else _preview(value)]

static func _preview(v: Variant) -> String: var t := Rec.json(v); return t.left(PREVIEW_MAX - 3) + "..." if t.length() > PREVIEW_MAX else t
static func _kind(v: Variant) -> String:
	if v == null: return "null"
	if v is Array: return "an array"
	if v is Dictionary: return "an object"
	return "a string" if v is String else "a boolean" if v is bool else "a number" if is_finite(v) else JS.num(v)
static func _list(names: Array) -> String: return ", ".join(PackedStringArray(names.slice(0, LIST_MAX))) + (", ... (%d in all)" % names.size() if names.size() > LIST_MAX else "")
static func _type(schema: Dictionary) -> String:
	if schema.has("const"): return Rec.json(schema.const)
	match schema.type:
		"integer": return "an integer"
		"array": return "an array" + (" of %ss" % schema.items.type if JS.field(schema.get("items"), "type") is String else "")
		"object": return "an object"
		"null": return "null"
	return "a " + str(schema.type)
