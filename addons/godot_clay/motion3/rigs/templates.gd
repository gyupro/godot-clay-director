extends RefCounted
## Rig templates (templates/<id>.json): a skeleton naming convention's bone names for each canonical (Mixamo) bone the compiler drives, tried in order
## ("{Side}" in a key and "{s}" / "{S}" in a name are the template's side tokens). Names compare without a namespace ("mixamorig:", "Armature|") or a bare
## Mixamo prefix and, failing an exact match, in any case without spaces, underscores, dots or dashes. A source bone answers one canonical bone at most:
## Spine2 picks before Spine1, so a two-bone spine gives the chest to Spine2. Ported from CozyClay 3.3.10 src/motion3/rigs/templates.js (AGPL-3.0-or-later).

const DIR := "res://addons/godot_clay/motion3/rigs/templates/"
const IDS := ["mixamo", "ue5", "vrm", "unity-humanoid", "rigify", "cc4", "daz-genesis8", "daz-genesis9"]
const SIDES := ["Left", "Right"]

static var _all := {}; static var _names := {}; static var _lock := Mutex.new()
static var _space := RegEx.create_from_string("^.*[:|]"); static var _mixamo := RegEx.create_from_string("^mixamorig\\d*_?"); static var _seps := RegEx.create_from_string("[\\s_.-]+")

## {id: template} of every template.
static func templates() -> Dictionary:
	_lock.lock()
	if _all.is_empty(): for id: String in IDS: _all[id] = JSON.parse_string(FileAccess.get_file_as_string(DIR + id + ".json"))
	_lock.unlock(); return _all

static func _strip(name: String) -> String: return _mixamo.sub(_space.sub(name, ""), "")
static func _squash(name: String) -> String: return _seps.sub(_strip(name).to_lower(), "", true)
static func _fill(pattern: String, tokens: Dictionary) -> String: return pattern.format(tokens)

## [[canonical bone, the source names to try in order]] of a template, its prefixes applied.
static func _names_of(t: Dictionary) -> Array:
	_lock.lock(); var hit: Variant = _names.get(t.id); _lock.unlock()
	if hit != null: return hit
	var out := {}; var prefixes: Array = t.get("prefixes", [""])
	var put := func(canon: String, names: Array) -> void:
		var list := []
		for p: String in prefixes: list.append_array(names.map(func(n: String) -> String: return p + n))
		out[canon] = list
	for key: String in t.bones:
		if not "{Side}" in key: put.call(key, t.bones[key]); continue
		for side: String in SIDES: put.call(key.replace("{Side}", side), t.bones[key].map(func(n: String) -> String: return _fill(n, t.sides[side])))
	for side: String in SIDES: for finger: String in t.get("fingers", {}):
		var joints: Array = t.fingers[finger]
		for i in joints.size(): put.call("%sHand%s%d" % [side, finger, i + 1], (joints[i] if joints[i] is Array else [joints[i]]).map(func(n: String) -> String: return _fill(n, t.sides[side])))
	# Spine2 before Spine1: the two swap places; otherwise the template's own order
	var order: Array = out.keys(); var i1 := order.find("Spine1"); var i2 := order.find("Spine2")
	if i1 >= 0 and i2 > i1: order[i1] = "Spine2"; order[i2] = "Spine1"
	var list := order.map(func(c: String) -> Array: return [c, out[c]])
	_lock.lock(); _names[t.id] = list; _lock.unlock(); return list

## Template t's bones found among source bone names: {mapped: {canonical: source index}, exact: how many matched with their exact spelling}.
static func map_bones(t: Dictionary, names: Array) -> Dictionary:
	var by_exact := {}; var by_squash := {}; var used := {}; var mapped := {}; var exact := 0
	for i in names.size():
		var s := _strip(names[i])
		if not by_exact.has(s): by_exact[s] = i
		by_squash.get_or_add(_squash(names[i]), []).append(i)
	for row: Array in _names_of(t): for name: String in row[1]:
		var hit: int = by_exact.get(name, -1); var i := hit if hit >= 0 and not used.has(hit) else -1
		if i < 0: for j: int in by_squash.get(_squash(name), []): if not used.has(j): i = j; break
		if i < 0: continue
		if hit == i: exact += 1
		used[i] = true; mapped[row[0]] = i; break
	return {"mapped": mapped, "exact": exact}

## The template whose names best match: {id, score 0..1 = (bones found + bones found with their exact spelling) / (2 x the template's bones)}.
static func detect(names: Array) -> Dictionary:
	var best := ""; var top := -1.0
	for id: String in IDS:
		var t: Dictionary = templates()[id]; var r := map_bones(t, names); var score: float = (r.mapped.size() + r.exact) / (2.0 * _names_of(t).size())
		if score > top: top = score; best = id
	return {"id": best, "score": floor(top * 1000.0 + 0.5) / 1000.0}
