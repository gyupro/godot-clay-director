extends RefCounted
## The checks every part of the validator shares: a bone, a scene object, a check point. Messages are exact, so that they are fixed in one edit, and
## problems that differ only in their first index share a line. `err` takes a message.
## Ported from CozyClay 3.3.10 src/motion3/compiler/validate-common.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")

static var _index := RegEx.create_from_string("\\[(\\d+)\\]( \\(f(\\d+)\\))?")

static func bone_ok(err: Callable, sk: Object, at: String, bone: Variant) -> bool:
	if sk == null or (bone is String and sk.index.has(bone)): return true
	err.call("%s names unknown bone \"%s\"%s" % [at, JS.text(bone), Vocab.did_you_mean(JS.text(bone), sk.names)]); return false

## A scene object id. A group (an Empty: no box of its own) passes only with `groups`; elsewhere the message lists its parts.
static func object_ok(err: Callable, scene: Variant, at: String, id: Variant, groups := false) -> bool:
	if scene == null or scene.get("objects", {}).is_empty() or (id is String and scene.objects.has(id)): return true
	var name := JS.text(id); var parts := Obj.parts_of(scene, name); var ids: Array = scene.objects.keys(); var others: Dictionary = scene.get("others", {})
	if parts.size() and groups: return true
	if parts.size(): err.call("%s names \"%s\", a group (Empty) with no body of its own; its parts are %s. Name one part" % [at, name, ", ".join(PackedStringArray(parts))])
	elif others.has(name): err.call("%s names \"%s\", a %s with no body (no size to stand on, hold or hit); name a scene body%s" % [at, name, others[name].get("renderer") if others[name].get("renderer") else "record", Vocab.did_you_mean(name, ids)])
	else:
		var known := ids.duplicate()
		for k: String in ids: for g: String in scene.objects[k].get("ancestors", []): if not g in known: known.append(g)
		for k: String in others: if not k in known: known.append(k)
		err.call("%s names object \"%s\", which is not in the scene%s" % [at, name, Vocab.did_you_mean(name, known)])
	return false

static func ref_ok(spec: Dictionary, err: Callable, sk: Object, at: String, ref: Variant) -> bool:
	var text := JS.text(ref) if ref != null else "undefined"; var cut := text.find(":"); var kind := text.left(cut) if cut >= 0 else text; var rest: Variant = text.substr(cut + 1) if cut >= 0 else null; var why := ""
	match kind:
		"joint": return bone_ok(err, sk, at, rest)
		"anchor": why = "" if rest != null and JS.has_field(spec.get("anchors"), rest) else "names no anchor"
		"prop":
			var p := str(rest).get_slice(".", 0); var pt := str(rest).get_slice(".", 1) if rest != null and "." in rest else ""
			why = "" if pt == "origin" or (pt != "" and JS.has_field(JS.field(JS.field(spec.get("props"), p), "points"), pt)) else "names no prop point"
		_: why = "must be joint:<Bone>, prop:<prop>.<point> or anchor:<name>"
	if why != "": err.call("%s \"%s\" %s" % [at, text, why])
	return why == ""

## Problems that differ only in their first index (and its key frame) said once: objects.box.keys[0].rot and keys[3].rot with the same words
## become objects.box.keys[0,3].rot, so every problem fits one answer.
static func merge_problems(lines: Array) -> Array:
	var groups := {}
	for line: String in lines:
		var m := _index.search(line); var frame := m != null and m.get_string(2) != ""; var key := line
		if m != null: key = line.left(m.get_start()) + "[#]" + (" (f#)" if frame else "") + line.substr(m.get_end())
		var g: Dictionary = groups.get_or_add(key, {"line": line, "at": [], "fs": []})
		if m != null: g.at.append(m.get_string(1))
		if frame: g.fs.append("f" + m.get_string(3))
	return groups.keys().map(func(key: String) -> String:
		var g: Dictionary = groups[key]
		if g.at.size() < 2: return g.line
		var i := key.find("[#]"); var out := key.left(i) + "[%s]" % ",".join(PackedStringArray(g.at)) + key.substr(i + 3); var k := out.find(" (f#)")
		return out if k < 0 else out.left(k) + " (%s)" % ", ".join(PackedStringArray(g.fs)) + out.substr(k + 5))
