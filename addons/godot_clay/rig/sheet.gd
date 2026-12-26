extends RefCounted
## A character on one sheet: bones, skin, weights, rules and moves as JSON. License: AGPL-3.0-or-later (godot_clay).
##
##   var c := Sheet.read("hero.json"); add_child(Sheet.scene(c)); Sheet.pose_at(c, "walk", 12).show(skeleton)
##
## {
##  "from": "hero.glb",                   a character that has a skeleton already (GLB, FBX); without it the bones below are all there is
##  "bones": [{"name", "head": [x, y, z], "tail", "roll", "parent", "connected"}],  "symmetrize": true (what ends in .L is copied to .R)
##  "mesh": "body.glb"                    a mesh without bones; or "skin": {"grain", "blend", "sizes": {bone: [head, tail, flat]}} (rig/skin.gd)
##  "weights": {"kind": "heat" | "envelope", "smooth": steps, "count": 4, "mirror": true, "without": [bones the skin does not follow]}
##  "limits": {bone: {"lock", "min", "max", "stiffness", "stretch"}}    (rig/ik.gd)      "rules": [constraints, as rig/constraints.gd takes them]
##  "moves": {name: {"from": 1, "to": 48, "interpolation": "bezier", "keys": {bone: [{"f": 1, "at": [x, y, z], "turn": [x, y, z], "size": [x, y, z]}]},
##                   "rules": [more constraints, for this move only], "switch": [{"bone": of a rule "ik", "f": 48, "to": "fk" | "ik"}]}}    (Tools.switch: from there on)
##  "props": [{"kind": "cube", "at": [x, y, z], "size": [x, y, z], "material": "wood"}]      things to look at, only for a scene that draws them
## }
## Metres and degrees, +Y up, facing +Z. "at": where the bone's head stands, "turn": how it is turned away from its rest about x, y and z of the whole body
## (y last), both as if its parent stood at rest. A name without its side ("shin") means both sides. Paths are read from where the sheet is.
## A rule's "influence" may be keys: [[frame, 0..1], ...].

const Action := preload("res://addons/godot_clay/rig/action.gd")
const Armature := preload("res://addons/godot_clay/rig/armature.gd")
const Bind := preload("res://addons/godot_clay/rig/bind.gd")
const Constraints := preload("res://addons/godot_clay/rig/constraints.gd")
const Export := preload("res://addons/godot_clay/rig/export.gd")
const FCurve := preload("res://addons/godot_clay/rig/fcurve.gd")
const Import := preload("res://addons/godot_clay/rig/import.gd")
const Nla := preload("res://addons/godot_clay/rig/nla.gd")
const PoseTools := preload("res://addons/godot_clay/rig/pose_tools.gd")
const RigMesh := preload("res://addons/godot_clay/rig/mesh.gd")
const Skin_ := preload("res://addons/godot_clay/rig/skin.gd")
const Weights := preload("res://addons/godot_clay/rig/weights.gd")
const KNOWN := ["note", "name", "from", "bones", "symmetrize", "mesh", "skin", "weights", "limits", "rules", "moves", "fps", "marks", "props", "camera"]

## {sheet, armature, parts: [{name, mesh, weights}], rules, moves: {name: {action, from, to}}, fps, bad: [what cannot work], notes: [what is worth knowing]}. `far`: how far to go, "bones", "skin" or "all".
static func read(from: Variant, far := "all") -> Dictionary:
	var out := {"sheet": {}, "armature": null, "parts": [], "rules": [], "moves": {}, "fps": 24.0, "bad": [], "notes": []}; var home := "res://"; var s: Variant = from
	if from is String:
		var f := FileAccess.open(from, FileAccess.READ); home = (from as String).get_base_dir()
		if f == null: out.bad.append("there is no %s" % from); return out
		var j := JSON.new()
		if j.parse(f.get_as_text()) != OK: out.bad.append("%s, line %d: %s" % [from, j.get_error_line() + 1, j.get_error_message()]); return out
		s = j.data
	if not s is Dictionary: out.bad.append("a sheet is an object { }"); return out
	out.sheet = s; out.fps = float(s.get("fps", 24.0))
	for k: String in s: if not k in KNOWN: out.notes.append("\"%s\" is not known here" % k)
	_bones(out, s, home)
	if out.armature == null or out.bad or far == "bones": return out
	_skin(out, s, home)
	if far == "skin": return out
	for r: Dictionary in s.get("rules", []): out.rules.append(_rule(r))
	out.bad.append_array(Constraints.check(out.armature, out.rules))
	for n: String in s.get("moves", {}): _move(out, n, s.moves[n])
	return out

static func _bones(out: Dictionary, s: Dictionary, home: String) -> void:
	var a: RefCounted = Armature.new()
	if s.has("from"):
		var c := Import.load_file(home.path_join(s.from))
		if c.error != "": out.bad.append(c.error); return
		a = c.armature; out.parts = c.parts; out.character = c
	for b: Dictionary in s.get("bones", []):
		if not (_three(b.get("head")) and _three(b.get("tail"))): out.bad.append("bone \"%s\": head and tail are [x, y, z]" % b.get("name", "?")); continue
		if a.add(str(b.get("name", "bone")), v3(b.head), v3(b.tail), b.get("roll", 0.0), b.get("parent", ""), b.get("connected", false)) == "": out.bad.append("bone \"%s\": %s" % [b.get("name", "?"), a.error])
	if s.get("symmetrize", false): a.symmetrize(PackedStringArray(Array(a.names()).filter(func(n: String) -> bool: return n.ends_with(".L"))))
	for n: String in s.get("limits", {}):
		var on := sided(a, n); if on.is_empty(): out.bad.append("limits: no bone \"%s\"" % n)
		for b in on: a.bone(b).ik = _mirrored(s.limits[n]) if b != n and b.ends_with(".R") else s.limits[n]
	out.bad.append_array(a.check()); out.armature = a

## Limits given for the left (or for both): on the right the leaning to the side and the twist go the other way.
static func _mirrored(l: Dictionary) -> Dictionary:
	var out := l.duplicate(true)
	for k in [1, 2]:
		var low: Variant = l.min[k] if l.has("min") else null; var high: Variant = l.max[k] if l.has("max") else null
		if l.has("min") or l.has("max"): out.min = out.get("min", [null, null, null]); out.max = out.get("max", [null, null, null]); out.min[k] = null if high == null else -float(high); out.max[k] = null if low == null else -float(low)
	return out

static func _skin(out: Dictionary, s: Dictionary, home: String) -> void:
	var a: RefCounted = out.armature; var mesh: Mesh = null; var how: Dictionary = s.get("weights", {})
	if s.has("skin"):
		var sizes := {}
		for n: String in s.skin.get("sizes", {}): for b in sided(a, n): sizes[b] = s.skin.sizes[n]
		mesh = Skin_.around(a, sizes, s.skin)
		if mesh == null: out.bad.append("skin: none of its bones is there"); return
	elif s.has("mesh"):
		mesh = _mesh_of(home.path_join(s.mesh))
		if mesh == null: out.bad.append("no mesh in %s" % s.mesh); return
	if mesh == null:
		if out.parts.is_empty(): out.notes.append("no skin: bones only")
		return
	var follow: RefCounted = a
	if how.has("without"): follow = a.copy(); for n: String in how.without: for b in sided(a, n): follow.remove(b)
	var places := RigMesh.from(mesh); var w: RefCounted = Weights.envelope(places, follow) if how.get("kind", "heat") == "envelope" else Weights.heat(places, follow)
	if how.get("smooth", 0): w.smooth(int(how.smooth))
	w.limit(int(how.get("count", 4))).normalize()
	if how.get("mirror", false): w.mirror()
	if not w.ok: out.bad.append_array(w.report)
	else: out.notes.append_array(w.report)
	var all := Weights.empty(places, a.names()); for j: int in w.bones.size(): all.w[a.at(w.bones[j])] = w.w[j]
	out.parts = [{"name": s.get("name", "Mesh"), "mesh": mesh, "weights": all}]

static func _mesh_of(path: String) -> Mesh:
	var top: Node = null
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var r := load(path); if r is Mesh: return r
		if r is PackedScene: top = (r as PackedScene).instantiate()
	elif FileAccess.file_exists(path):
		var doc := GLTFDocument.new(); var state := GLTFState.new(); if doc.append_from_file(path, state) == OK: top = doc.generate_scene(state)
	if top == null: return null
	var found := top.find_children("*", "MeshInstance3D", true, false); if top is MeshInstance3D: found.append(top)
	var out: Mesh = null if found.is_empty() else Import.still(found[0], top)
	top.free(); return out

static func _rule(r: Dictionary) -> Dictionary:
	var out := r.duplicate(true)
	for k in ["target", "pole", "space"]:       # a place in the world may stand for a bone
		if _three(out.get(k)): out[k] = Transform3D(Basis(), v3(out[k]))
	if out.get("influence") is Array: out.influence = FCurve.from(out.influence.map(func(k: Array) -> Dictionary: return {"frame": k[0], "value": k[1], "interpolation": "linear"}))
	if out.has("path"): out.path = PackedVector3Array(out.path.map(func(p: Array) -> Vector3: return v3(p)))
	return out

static func _move(out: Dictionary, called: String, m: Dictionary) -> void:
	var a: RefCounted = out.armature; var bones := {}; var how := {"interpolation": m.get("interpolation", "bezier")}; var from: float = m.get("from", INF); var to: float = m.get("to", -INF)
	for n: String in m.get("keys", {}):
		if not a.has(n): out.bad.append("move \"%s\": no bone \"%s\"" % [called, n]); continue
		var rest: Transform3D = a.rest(n); var lists := {"loc": [[], [], []], "quat": [[], [], [], []], "size": [[], [], []]}; var last := Quaternion.IDENTITY
		for k: Dictionary in m.keys[n]:
			var f := float(k.get("f", 1)); if not m.has("from"): from = minf(from, f)
			if not m.has("to"): to = maxf(to, f)
			if k.has("at"): _put(lists.loc, f, rest.basis.transposed() * (v3(k.at) - rest.origin), how)
			if k.has("size"): _put(lists.size, f, v3(k.size), how)
			if k.has("turn"):
				var q := (rest.basis.transposed() * Basis.from_euler(v3(k.turn) * PI / 180.0, EULER_ORDER_YXZ) * rest.basis).get_rotation_quaternion(); if q.dot(last) < 0.0: q = -q
				last = q; _put(lists.quat, f, [q.w, q.x, q.y, q.z], how)
		var c := {}
		for ch: String in lists: if lists[ch][0]: c[ch] = lists[ch].map(func(l: Array) -> RefCounted: return FCurve.from(l))
		bones[n] = c
	var action := {"bones": bones}; var own: Array = m.get("rules", []).map(_rule); var why := Constraints.check(a, own)
	if why: out.bad.append("move \"%s\": %s" % [called, "; ".join(why)]); return
	var rules: Array = out.rules.map(func(r: Dictionary) -> Dictionary: return r.duplicate()) + own; var switches := []
	for w: Dictionary in m.get("switch", []):
		var which := rules.find_custom(func(r: Dictionary) -> bool: return r.type == "ik" and r.bone == w.get("bone"))
		if which < 0 or not w.get("to") in ["fk", "ik"] or not w.has("f"): out.bad.append("move \"%s\": a switch needs the \"bone\" of a rule \"ik\", \"f\" and \"to\": \"fk\" or \"ik\", not %s" % [called, w]); return
		var shown := Constraints.played(a, func(f: float) -> RefCounted: return Action.pose_at(a, action, f), rules, float(w.f), 1 if from == INF else int(from), [])
		PoseTools.switch(a, action, rules, which, int(w.f), w.to == "ik", shown); switches.append({"rule": which, "f": int(w.f), "to": w.to, "shown": shown.frames()})       # shown: as it would have been without
	out.moves[called] = {"action": action, "rules": rules, "switches": switches, "from": 1.0 if from == INF else from, "to": 1.0 if to == -INF else to}

static func _put(lists: Array, f: float, v: Variant, how: Dictionary) -> void: for k in lists.size(): lists[k].append({"frame": f, "value": v[k]}.merged(how))

## The bones a name means: itself, or both sides of it.
static func sided(a: RefCounted, n: String) -> PackedStringArray:
	return PackedStringArray([n]) if a.has(n) else PackedStringArray(Array(a.names()).filter(func(b: String) -> bool: return b == n + ".L" or b == n + ".R"))

static func v3(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
static func _three(a: Variant) -> bool: return a is Array and a.size() == 3 and a.all(func(x: Variant) -> bool: return x is float or x is int)

## The pose of a move at a frame, the rules applied (Constraints.played: whatever frame was asked for before, the same frame is the same pose).
static func pose_at(c: Dictionary, called: String, frame: float) -> RefCounted:
	var m: Dictionary = c.moves[called]; return Constraints.played(c.armature, func(f: float) -> RefCounted: return Action.pose_at(c.armature, m.action, f), m.rules, frame, int(m.from), m.get_or_add("played", []))

## Every move as an Animation.
static func animations(c: Dictionary) -> Dictionary:
	var out := {}
	for n: String in c.moves: out[n] = Nla.animation_of(c.armature, func(f: float) -> RefCounted: return pose_at(c, n, f), c.moves[n].from, c.moves[n].to, c.fps)
	return out

static func scene(c: Dictionary, moves := {}) -> Node3D: return Export.scene(c.armature, c.parts, moves)
