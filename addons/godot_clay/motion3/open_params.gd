extends RefCounted
## Open parameters: any number in a spec (generator params, key values or vector components, anchor offsets, skill args) may be written as
## {range: [lo, hi]} (or {search: [lo, hi]}, + int: true). Here they are found and put back as numbers; search.gd tries the values.
## Ported from CozyClay 3.3.10 src/motion3/search.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const INT_FIELDS := ["f", "f0", "steps", "period", "swing", "until", "reach", "hold", "release"]

static func is_open(v: Variant) -> bool: return v is Dictionary and (v.get("range") != null or v.has("search")) and v.keys().all(func(k: Variant) -> bool: return k in ["range", "search", "int"])
static func path_text(path: Array) -> String:
	var s := ""
	for p: Variant in path: s = "%s[%d]" % [s, p] if p is int else "%s.%s" % [s, p] if s != "" else str(p)
	return s

## Every {range} in the spec: [{path, lo, hi, int}]. A range that is not [lo, hi] is named in `refused`.
static func find_params(spec: Variant, refused := []) -> Array:
	var out := []
	if spec is Dictionary: for k: String in spec: if not k in ["schema", "fps", "frames", "search"]: _find(spec[k], [k], out, refused)
	return out

static func _find(v: Variant, path: Array, out: Array, refused: Array) -> void:
	if is_open(v):
		var r: Variant = v.range if v.get("range") != null else v.get("search")
		if not (r is Array and r.size() == 2 and r.all(JS.is_num) and r[0] < r[1]): refused.append("MOTION_SPEC_INVALID: %s range must be [lo, hi] with lo < hi, got %s" % [path_text(path), JS.json(r)]); return
		out.append({"path": path, "lo": r[0], "hi": r[1], "int": bool(v.int) if v.get("int") != null else path[-1] is String and path[-1] in INT_FIELDS})
	elif v is Array: for i in v.size(): _find(v[i], path + [i], out, refused)
	elif v is Dictionary: for k: Variant in v: _find(v[k], path + [str(k)], out, refused)

## A copy of the spec with a value for each parameter.
static func resolve(spec: Dictionary, params: Array, values: Array) -> Dictionary:
	var s := spec.duplicate(true)
	for i in params.size():
		var o: Variant = s; var path: Array = params[i].path
		for k: Variant in path.slice(0, -1): o = o[k]
		o[path[-1]] = values[i]
	return s
