extends RefCounted
## JSON Patch (RFC 6902) on a motion spec: add, remove, replace, move and test, "-" appending to an array. An array step may be a selector
## "@field=value" ("&" joins more): the entry whose field reads value, so an edit does not go to the wrong key when an earlier one goes.
## Ported from CozyClay 3.3.10 src/motion3/json-patch.js (AGPL-3.0-or-later).
##   /keys/@f=120/set/hand_l     the key at frame 120 (several there: the last, the one that wins the bake)
##   /objects/cup/keys/@f=40/pos  /use/@skill=reach&f0=40/args/at  /goals/@name=cup lifted  /fits/@anchor=cupHandle
## With `notes` (an array) a replace on what is missing adds it and an add on a keyed frame merges into that key, each said in the notes.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Own := preload("res://addons/godot_clay/motion3/json_patch.gd")
const OPS := ["add", "remove", "replace", "move", "test"]
const NAMES := ["name", "skill", "anchor", "f", "f0", "side", "type"]     # the fields that tell entries apart, in the order an error offers them
static var _selector := RegEx.create_from_string("^@[A-Za-z_]\\w*=[^&]*(&[A-Za-z_]\\w*=[^&]*)*$")
static var _digits := RegEx.create_from_string("^\\d+$")
static var _number := RegEx.create_from_string("^-?\\d+(\\.\\d+)?$")

var error := ""                    # the first op that failed, and what is there
var notes: Variant = null
var _created := false

## Applies ops in order to a copy of doc: {doc, error}. The first op that fails says why and nothing is applied (doc null).
static func apply_patch(doc: Variant, ops: Variant, with_notes: Variant = null) -> Dictionary:
	var p := Own.new(); p.notes = with_notes; var out: Variant = _clone(doc)
	if not ops is Array: p._bad("patch must be an array of { op, path, value }")
	else:
		for i in ops.size():
			if p.error != "": break
			out = p._one(out, ops[i], i, true)
	return {"doc": out if p.error == "" else null, "error": p.error}

static func _clone(v: Variant) -> Variant: return v.duplicate(true) if v is Dictionary or v is Array else v
func _bad(message: String) -> void: if error == "": error = "MOTION_SPEC_INVALID: " + message

## Equal JSON values; 5 and 5.0 are one number.
static func same(a: Variant, b: Variant) -> bool:
	if JS.is_num(a) and JS.is_num(b): return a == b
	if typeof(a) != typeof(b): return false
	if a is Array:
		if a.size() != b.size(): return false
		for i in a.size(): if not same(a[i], b[i]): return false
		return true
	if a is Dictionary:
		if a.size() != b.size(): return false
		for k: Variant in a: if not b.has(k) or not same(a[k], b[k]): return false
		return true
	return a == b

static func tokens(path: String) -> Array: return Array(path.split("/").slice(1)).map(func(t: String) -> String: return t.replace("~1", "/").replace("~0", "~"))
static func pointer(parts: Array) -> String: return "".join(parts.map(func(t: Variant) -> String: return "/" + _text(t).replace("~", "~0").replace("/", "~1")))
static func _text(v: Variant) -> String: return JS.num(v) if JS.is_num(v) else JSON.stringify(v) if v is Array or v is Dictionary else "null" if v == null else str(v)
static func _short(v: Variant) -> String: return (JS.num(v) if JS.is_num(v) else JSON.stringify(v)).left(60)

## "@skill=reach&f0=40" -> [["skill", "reach"], ["f0", "40"]], or [] for any other step.
static func _conditions(t: Variant) -> Array:
	if not t is String or _selector.search(t) == null: return []
	return Array(t.substr(1).split("&")).map(func(c: String) -> Array: var i := c.find("="); return [c.left(i), c.substr(i + 1)])
static func _matches(el: Variant, conds: Array) -> bool: return el is Dictionary and conds.all(func(c: Array) -> bool: return el.has(c[0]) and _text(el[c[0]]) == c[1])
static func _hits(list: Array, conds: Array) -> Array: return range(list.size()).filter(func(i: int) -> bool: return _matches(list[i], conds))
static func _numeric(v: String) -> Variant: return v.to_float() if _number.search(v) != null else v
static func _whole(t: Variant) -> bool: return _digits.search(str(t)) != null

static func owns(node: Variant, t: Variant) -> bool: return node.has(t) if node is Dictionary else node is Array and _whole(t) and int(t) < node.size()
static func member(node: Variant, t: Variant) -> Variant: return null if not owns(node, t) else node[int(t)] if node is Array else node[t]
static func _join(list: Array) -> String: return ", ".join(list.map(_text))

## What a container holds, for an error: its members, or its length and how to address an entry by a field.
static func _what(node: Variant, name: String, want := []) -> String:
	if node is Dictionary: return "%s has %s%s" % [name, _join(node.keys().slice(0, 8)), ", ..." if node.size() > 8 else ""] if node.size() else name + " is empty"
	var field: String = want[0] if want.size() else ""
	if field == "": for k: String in NAMES: if node.any(func(el: Variant) -> bool: return el is Dictionary and el.has(k)): field = k; break
	if field == "": return "%s has %d entries" % [name, node.size()]
	var all := []
	for el: Variant in node: if el is Dictionary and el.has(field) and not el[field] in all: all.append(el[field])
	var values := all
	if all.all(JS.is_num):
		# frames: the nearest to the one asked for, shown in order
		if want.size() and str(want[1]).is_valid_float(): var target: float = str(want[1]).to_float(); values = JS.sorted_by(all, func(v: float) -> float: return absf(v - target))
		values = values.slice(0, 8); values.sort()
	else: values = all.slice(0, 8)
	return "%s has %d entries; by %s: /%s/@%s=<%s>, %s %s%s" % [name, node.size(), field, name, field, field, field, _join(values), ", ..." if all.size() > values.size() else ""]

## Two keys at one frame as one, b winning as in the bake: maps merged field by field, step joined.
static func _merge_key(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate()
	for f: Variant in b:
		if a.get(f) is Dictionary and b[f] is Dictionary: out[f] = a[f].merged(b[f], true)
		elif f == "step" and a.get(f) is Array and b[f] is Array: out[f] = a[f] + b[f].filter(func(ch: Variant) -> bool: return not ch in a[f])
		else: out[f] = b[f]
	return out

## Index of the entry step t selects; made when `create`, else -1 when there is none.
func _select(list: Array, t: String, rest: Array, tag: String, name: String, create: bool) -> int:
	var conds := _conditions(t); var hits := _hits(list, conds)
	if hits.size() > 1 and not (conds.size() == 1 and conds[0][0] == "f"):
		for k: String in NAMES:
			if conds.any(func(c: Array) -> bool: return c[0] == k): continue
			var own := {}
			for i: int in hits: own[list[i].get(k)] = true
			if own.size() == hits.size(): _bad("%s: %d %s entries have %s (%s %s; add &%s=<%s>)" % [tag, hits.size(), name, t.substr(1), k, _join(hits.map(func(i: int) -> Variant: return list[i].get(k))), k, k]); return -1
		_bad("%s: %d %s entries have %s (indices %s)" % [tag, hits.size(), name, t.substr(1), _join(hits)]); return -1
	if hits.size():
		# keys at one frame merge, the last winning: the last that holds the rest of the path, then its parent
		var has := func(i: int, path: Array) -> bool:
			var n: Variant = list[i]
			for p: Variant in path:
				if not owns(n, p): return false
				n = member(n, p)
			return true
		for path: Array in [rest, rest.slice(0, -1)]: for q in range(hits.size() - 1, -1, -1): if has.call(hits[q], path): return hits[q]
		return hits[-1]
	if not create: return -1
	var el := {}
	for c: Array in conds: el[c[0]] = _numeric(c[1])
	if rest.size() > 1: el[rest[0]] = {}
	list.append(el)
	return list.size() - 1

## parts with every selector step but the last turned into an index; entries are made when `create`.
func _resolve(doc: Variant, parts: Array, tag: String, create: bool) -> Array:
	var node: Variant = doc; var out := []; _created = false
	for i in parts.size():
		var t: Variant = parts[i]
		if node is Array and i < parts.size() - 1 and _conditions(t).size():
			var name: String = str(out[i - 1]) if i else "the spec"; var rest := parts.slice(i + 1); var k := _select(node, t, rest, tag, name, false)
			if error != "": return out
			if k == -1 and not create: _bad("%s: %s matches nothing (%s)" % [tag, pointer(out + [t]), _what(node, name, _conditions(t)[0])]); return out
			if k == -1:
				k = _select(node, t, rest, tag, name, true); _created = true
				if notes is Array: notes.append("%s: created %s/%d (%s)" % [tag, pointer(out), k, parts[i].substr(1)])
			t = str(k)
		out.append(t)
		if i < parts.size() - 1: node = member(node, t) if node is Dictionary or node is Array else null
	return out

## The container that holds the last step, walking every step before it.
func _parent(doc: Variant, parts: Array, tag: String) -> Variant:
	var node: Variant = doc
	for i in parts.size() - 1:
		if not owns(node, parts[i]):
			_bad("%s: %s does not exist%s" % [tag, pointer(parts.slice(0, i + 1)), " (%s)" % _what(node, str(parts[i - 1]) if i else "the spec") if node is Dictionary or node is Array else ""]); return null
		node = member(node, parts[i])
	if not (node is Dictionary or node is Array): _bad("%s: %s is not an object or array" % [tag, pointer(parts.slice(0, -1))]); return null
	return node

## The last step on an array, a selector: add appends with its fields set, remove drops every match, the rest take the one match (its index;
## -1 when the op is done).
func _by_selector(node: Array, last: String, op: String, value: Variant, tag: String, name: String, merge: bool) -> int:
	var conds := _conditions(last); var hits := _hits(node, conds)
	if op == "add":
		if hits.size() and merge and notes is Array and name == "keys" and conds.size() == 1 and conds[0][0] == "f" and value is Dictionary:
			var was: Dictionary = node[hits[-1]]; var chs: Array = value.set.keys() if value.get("set") is Dictionary and was.get("set") is Dictionary else []
			var replaced := chs.filter(func(ch: String) -> bool: return was.set.has(ch)); var added := chs.filter(func(ch: String) -> bool: return not was.set.has(ch)); var with: Dictionary = _clone(value); with.f = was.f
			node[hits[-1]] = _merge_key(was, with)
			notes.append("corrected: %s: %s already had a key at %s; merged into it%s%s" % [tag, name, last.substr(1), ", set adds " + ", ".join(added) if added.size() else "", ", set replaces " + ", ".join(replaced) if replaced.size() else ""])
			return -1
		if hits.size(): _bad("%s: %s already has an entry with %s; replace its fields or remove it first" % [tag, name, last.substr(1)]); return -1
		if not value is Dictionary: _bad("%s: add through a selector takes an object value" % tag); return -1
		var el: Dictionary = _clone(value)
		for c: Array in conds: el[c[0]] = _numeric(c[1])
		node.append(el)
		return -1
	if hits.is_empty(): _bad("%s: %s has no entry with %s (%s)" % [tag, name, last.substr(1), _what(node, name, conds[0])]); return -1
	if op == "remove":
		for q in range(hits.size() - 1, -1, -1): node.remove_at(hits[q])
		return -1
	return _select(node, last, [], tag, name, false)

func _move(doc: Variant, op: Dictionary, i: int, tag: String) -> Variant:
	if not op.get("from") is String or not op.from.begins_with("/"): _bad("%s: move needs from, a JSON Pointer such as \"/keys/@f=120\"" % tag); return doc
	var parts := _resolve(doc, tokens(op.from), tag, false)
	if error != "": return doc
	var node: Variant = _parent(doc, parts, tag); var last: Variant = parts[-1]; var name: String = str(parts[-2]) if parts.size() > 1 else "the spec"; var value: Variant
	if error != "": return doc
	if node is Array and _conditions(last).size():
		# every key at that frame moves, merged into one
		var hits := _hits(node, _conditions(last))
		if hits.is_empty(): _bad("%s: %s has no entry with %s (%s)" % [tag, name, last.substr(1), _what(node, name, _conditions(last)[0])]); return doc
		value = hits.slice(1).reduce(func(a: Dictionary, j: int) -> Dictionary: return _merge_key(a, node[j]), node[hits[0]])
		for q in range(hits.size() - 1, -1, -1): node.remove_at(hits[q])
	else:
		if not owns(node, last): _bad("%s: %s does not exist (%s)" % [tag, op.from, _what(node, name)]); return doc
		value = member(node, last)
		if node is Array: node.remove_at(int(last))
		else: node.erase(last)
	return _one(doc, {"op": "add", "path": op.path, "value": value}, i, false)

func _one(doc: Variant, op: Variant, i: int, merge: bool) -> Variant:
	if not op is Dictionary or not op.get("op") in OPS: _bad("patch[%d]: op must be %s, got %s" % [i, ", ".join(OPS), JSON.stringify(op.get("op")) if op is Dictionary and op.has("op") else "undefined"]); return doc
	var tag := "patch[%d] (%s %s)" % [i, op.op, op.get("path")]; var kind: String = op.op
	if not op.get("path") is String or (op.path != "" and not op.path.begins_with("/")): _bad(tag + ": path must be a JSON Pointer such as \"/keys/0/f\" or \"/keys/@f=24/set/hand_l\""); return doc
	if kind == "move": return _move(doc, op, i, tag)
	if kind != "remove" and not op.has("value"): _bad(tag + ": needs a value"); return doc
	if op.path == "":
		if kind == "replace": return _clone(op.value)
		if kind == "test":
			if not same(doc, op.value): _bad(tag + ": the spec differs from the test value")
			return doc
		_bad("%s: %s needs a path below the spec" % [tag, kind]); return doc
	var lenient := notes is Array; var parts := _resolve(doc, tokens(op.path), tag, kind == "add" or (kind == "replace" and lenient)); var created := _created
	if error != "": return doc
	var node: Variant = _parent(doc, parts, tag); var last: Variant = parts[-1]; var name: String = str(parts[-2]) if parts.size() > 1 else "the spec"
	if error != "": return doc
	if node is Array and _conditions(last).size():
		if kind == "replace" and lenient and _hits(node, _conditions(last)).is_empty():
			notes.append("%s: nothing had %s; added" % [tag, last.substr(1)]); var add: Dictionary = op.duplicate(); add.op = "add"
			return _one(doc, add, i, true)
		var at := _by_selector(node, last, kind, op.get("value"), tag, name, merge)
		if at < 0 or error != "": return doc
		last = str(at)
	if node is Array:
		if str(last) == "-":
			if kind != "add": _bad(tag + ": \"-\" (append) works with add only")
			else: node.append(_clone(op.value))
			return doc
		var k := int(last) if _whole(last) else -1
		if k < 0 or k > (node.size() if kind == "add" else node.size() - 1): _bad("%s: %s does not exist (%s)" % [tag, op.path, _what(node, name)]); return doc
		match kind:
			"add": node.insert(k, _clone(op.value))
			"remove": node.remove_at(k)
			"replace": node[k] = _clone(op.value)
			_: if not same(node[k], op.value): _bad("%s: value is %s, not %s" % [tag, _short(node[k]), _short(op.value)])
		return doc
	if kind == "replace" and lenient and not node.has(last):
		if not created: notes.append("%s: %s did not exist (%s); added" % [tag, op.path, _what(node, name)])
	elif kind != "add" and not node.has(last): _bad("%s: %s does not exist (%s)" % [tag, op.path, _what(node, name)]); return doc
	match kind:
		"remove": node.erase(last)
		"test": if not same(node[last], op.value): _bad("%s: value is %s, not %s" % [tag, _short(node[last]), _short(op.value)])
		_: node[last] = _clone(op.value)
	return doc
