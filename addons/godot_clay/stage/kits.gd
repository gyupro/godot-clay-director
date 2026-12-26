extends RefCounted
## Ready-made props of the right size, built as one group: an empty at the grip and the parts under it (bat, ball, sword, pistol, cigarette, lighter, exhale).
## Ported from CozyClay 3.3.10: src/kits/index.js; what each is made of (src/kits/held.js, smoking.js) lies in data/kits.json, written by tests/stage/ref_commands.mjs.   License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const DATA := "res://addons/godot_clay/stage/data/kits.json"
static var _kits := {}

static func kits() -> Dictionary:
	if _kits.is_empty(): _kits = JS.load_file(DATA)
	return _kits
static func _unique(base: String, existing: Array) -> String:
	var names := existing.map(func(o: Dictionary) -> Variant: return o.get("name")); var name := base; var n := 2
	while name in names: name = "%s %d" % [base, n]; n += 1
	return name
static func _angles(deg: Array) -> Array: return M4.quat_euler(deg[0] * M4.DEG, deg[1] * M4.DEG, deg[2] * M4.DEG)
## A part's place in the world out of its place under the root.
static func _placed(root: Array, part: Dictionary) -> Dictionary:
	var d := M4.decompose(M4.mul(root, M4.compose(part.at, _angles(part.get("rot", [0.0, 0.0, 0.0])), [1.0, 1.0, 1.0]))); var e := M4.euler_quat(d[1]); var size: Array = part.get("scale", [1.0, 1.0, 1.0]); var out := {}
	for i in 3: out[["x", "y", "z"][i]] = JS.round_to(d[0][i], 5); out[["rotX", "rot", "rotZ"][i]] = JS.round_to(e[i] / M4.DEG, 5); out[["scaleX", "scaleY", "scaleZ"][i]] = size[i]
	return out
## {records (the root first), rootId, parts: {role: id}, bind: what a motion spec's `objects` needs, props?, skill?, skipped?} or {error}. position: {x, y, z, rot} of the root; it is lifted until nothing is under the floor.
static func build(kit: String, existing: Array, name: Variant = null, position := {}) -> Dictionary:
	if not kits().has(kit): return {"error": "kit \"%s\" is not a kit (kits: %s)" % [kit, ", ".join(PackedStringArray(kits().keys()))]}
	var def: Dictionary = _kits[kit]; var yaw := Rec.finite(position, "rot", 0.0); var lift := 0.0; for p: Dictionary in def.parts: lift = maxf(lift, -p.at[1])
	var called := _unique(Rec.trim(name) if name is String and Rec.trim(name) != "" else str(def.label), existing); var where := {"rot": yaw}
	for k: String in ["x", "z"]: if position.has(k): where[k] = position[k]
	var root: Dictionary = Things.normalize(Things.create("empty", existing, where).merged({"name": called, "y": maxf(lift, Rec.finite(position, "y", 0.0))}, true))
	var world := M4.compose([root.x, root.y, root.z], _angles([0.0, yaw, 0.0]), [1.0, 1.0, 1.0]); var records := [root]; var parts := {}; var bind := {root.id: def.carry}; var skipped := []
	for part: Dictionary in def.parts:
		var all := existing + records; var own := _unique("%s %s" % [called, part.role], all); var fresh: Dictionary
		if part.kind == "sculpt": var made := Things.create_sculpt({"recipe": part.recipe, "name": own}, all); fresh = made.get("object", {})
		else: fresh = Things.create(part.kind, all)
		if fresh.is_empty(): skipped.append(part.role); continue
		fresh = fresh.merged(_placed(world, part), true).merged({"name": own, "parent": root.id}, true)
		for k: String in ["color", "glow", "effect", "light", "showOnlyInTake"]: if JS.truthy(part.get(k)): fresh[k] = part[k]
		var record: Variant = Things.normalize(fresh); if record == null: skipped.append(part.role); continue
		records.append(record); parts[part.role] = record.id; if JS.truthy(part.get("switch")): bind[record.id] = part["switch"]
	var out := {"records": records, "rootId": root.id, "parts": parts, "bind": bind}
	for k: String in ["props", "skill"]: if JS.truthy(def.get(k)): out[k] = def[k]
	if skipped.size(): out.skipped = skipped
	return out
