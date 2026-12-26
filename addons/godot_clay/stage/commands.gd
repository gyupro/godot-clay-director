extends RefCounted
## The commands that change the things, the light and the look of a set, one scene in, one scene out: what they answer, warn and refuse is what CozyClay answers, word for word.
## Ported from CozyClay 3.3.10: src/commands/objects.js, object-sculpt.js, sculpt-compare.js, stage.js, elements.js (storing and merging a set), src/scenes.js (the stage's record), src/receipt-findings.js,
## src/sculpt-refusal-path.js, and the writing half of src/domains/objects.js.      License: AGPL-3.0-or-later (godot_clay).
## scene: {objects: [], stage: {}, characters: []}, and for object.attach and object.detach, where somebody's bones are on the frame that is shown: frame_of, a func(character id, bone or null) that gives
## 16 numbers or null; frame and take (travel.gd) where things move. For asset.import: files, {id: bytes or path}, which gets the new one, its whole record in `kept`; camera, {position, yaw}
## of the shot. A file of this computer is named by `file` instead of `source` and `name`, and in sculpt.compare instead of `dataUrl`. run() gives {ok: true, affectedIds, summary, warnings?, output?} and changes `scene`, or {ok: false, code, message, path?} and changes nothing.
## What the arguments may be is checked first, by the original's own schemas (data/command_schemas.json, written by tests/stage/ref_commands.mjs).
## For objects.arrange: camera with `lookAt` (its basis "shot_camera"), floorY, and bounds, a func(entity, state) that gives the box, {min, max, points?, bones?, radii?}, of somebody or of a thing that rides or
## travels, null while nobody knows; without it things that ride or travel are measured by their own numbers and people are not known.
## Not here: a made card as a kind.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Copies := preload("res://addons/godot_clay/stage/copies.gd")
const Made := preload("res://addons/godot_clay/stage/made.gd")
const Recipe := preload("res://addons/godot_clay/stage/recipe.gd")
const Compare := preload("res://addons/godot_clay/look/sculpt_compare.gd")
const Report := preload("res://addons/godot_clay/look/sculpt_report.gd")
const Effects := preload("res://addons/godot_clay/look/clay_effects.gd")
const Blockers := preload("res://addons/godot_clay/stage/light_blockers.gd")
const Light := preload("res://addons/godot_clay/stage/stage_light.gd")
const Schema := preload("res://addons/godot_clay/stage/schema.gd")
const Attach := preload("res://addons/godot_clay/stage/attach.gd")
const Travel := preload("res://addons/godot_clay/stage/travel.gd")
const Facts := preload("res://addons/godot_clay/stage/facts.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Kits := preload("res://addons/godot_clay/stage/kits.gd")
const Arrange := preload("res://addons/godot_clay/stage/arrange.gd")
const BringIn := preload("res://addons/godot_clay/stage/bring_in.gd")
const SCHEMAS := "res://addons/godot_clay/stage/data/command_schemas.json"
const COMPONENTS := {"position": {"x": "x", "y": "y", "z": "z"}, "rotation": {"x": "rotX", "y": "rot", "z": "rotZ"}, "scale": {"x": "scaleX", "y": "scaleY", "z": "scaleZ"}}
const TRANSFORM := ["x", "y", "z", "rotX", "rot", "rotZ"]
const HINTS := {"scale": "use scaleX, scaleY, scaleZ", "rotY": "use rot for yaw", "yaw": "use rot for yaw", "rotation": "use rot, rotX, rotZ", "position": "use x, y, z", "parent": "use object.group or object.set parent", "parentId": "use object.group or object.set parent"}
const ASPECTS := ["16:9", "2.39:1", "9:16", "1:1", "4:3", "12:7", "fal 480P"]
const SENSORS := ["super16", "super35", "fullFrame", "65mm"]
const KEEP := ["sky", "skyTop", "ambient", "hemiSky", "hemiGround", "fill", "fog", "exposure", "shadowSoftness", "envLight", "ao"]
const OWNED := ["renderer", "recipe", "footprint", "height"]      # what the recipe decides of a thing that becomes a sculpt
const PATH_WORDS := ["recipe", "parts", "edits", "set", "add", "remove", "version"]

static func ids() -> Array: return ["object.set", "object.add", "object.sculpt", "object.remove", "object.rename", "object.group", "object.ungroup", "object.groupUnderEmpty", "object.update", "object.duplicate", "object.attach", "object.detach", "object.createKit", "asset.import", "sculpt.compare", "objects.arrange", "objects.replace", "stage.set", "stage.setKeyLight", "stage.setEnvironment", "stage.setStyle", "stage.setFilmback", "stage.applyLighting"]
## actor: {origin, turnId?} of who asks, marked on what is new; null marks nothing.
static func run(scene: Dictionary, id: String, args: Dictionary, actor: Variant = null) -> Dictionary:
	var c := new(); c.scene = scene; c.rows = scene.get("objects", []); if not id in ids(): return {"ok": false, "code": "INVALID_ARGUMENT", "message": "Unknown command: %s" % id}
	if _schemas.is_empty(): _schemas = JS.load_file(SCHEMAS)
	if id == "objects.arrange": args = Arrange.spelled(args)
	var own: Variant = args.get("file") if id == "asset.import" else null          # ours: checked as if it were an address
	if own is String: args = {"source": "data:,", "name": str(own).get_file()}.merged(args, true); args.erase("file")
	var pictures := _own_pictures(args) if id == "sculpt.compare" else []; if pictures.size(): args = args.duplicate(true); for k: int in pictures.size(): if pictures[k] != null: _ref(args, k).erase("file"); _ref(args, k).dataUrl = "data:image/png;base64,"
	var checked := Schema.check(_schemas[id], args); if checked.has("message"): return {"ok": false, "code": "INVALID_ARGUMENT", "message": checked.message, "path": checked.path, "rule": checked.rule}
	if own is String: checked.value.erase("source"); checked.value.file = own
	for k: int in pictures.size(): if pictures[k] != null: _ref(checked.value, k).erase("dataUrl"); _ref(checked.value, k).file = pictures[k]
	var why: String = c._unready(id); if why != "": return {"ok": false, "code": "TARGET_NOT_READY", "message": why}
	var out: Dictionary = Made.acting_as(actor, func() -> Dictionary: return c.call("_" + id.replace(".", "_").to_snake_case(), checked.value))
	if c.bad.size(): return {"ok": false}.merged(c.bad)
	scene.objects = c.rows; if c.stage_now != null: scene.stage = c.stage_now
	return {"ok": true}.merged(out)

static var _schemas := {}
var scene := {}
var rows := []
var stage_now: Variant = null
var bad := {}

func _no(code: String, message: String, path := "", rule := "check") -> Dictionary:
	if bad.is_empty(): bad = {"code": code, "message": message}.merged({"path": path, "rule": rule} if path != "" else {})
	return {}
## Why a command cannot be used on this scene at all, "" when it can.
func _unready(id: String) -> String:
	match id:
		"object.attach": return "There are no scene objects to attach." if rows.is_empty() else "There are no characters to attach an object to." if scene.get("characters", []).is_empty() else ""
		"object.detach": return "" if rows.any(func(o: Dictionary) -> bool: return o.get("attach") != null or JS.truthy(o.get("parent"))) else "No scene object is attached to a character or grouped."
		"object.duplicate": return "There are no scene objects to duplicate." if rows.is_empty() else ""
	return ""
func _of(id: Variant) -> Dictionary: var o: Variant = Rec.find(rows, id); return o if o != null else _no("STALE_TARGET", "Object %s is not in this scene." % JS.text(id))
## What a write keeps: a row marked remove goes, a write that changes nothing is none.
func _write(next: Array) -> void:
	for o: Dictionary in next.filter(func(r: Dictionary) -> bool: return r.get("remove") is bool and r.remove): next = Things.remove(next, o.id)
	if not Rec.same(next, rows): rows = Made.stamp(rows, next)
func _changed(before: Array) -> Array:
	var was := Rec.by_id(before); var now := Rec.by_id(rows); var seen := {}; for o: Dictionary in before + rows: seen[o.id] = true
	return seen.keys().filter(func(id: Variant) -> bool: return was.has(id) != now.has(id) or not Rec.same(was.get(id), now.get(id)))
func _done(before: Array, summary: String) -> Dictionary: return {"affectedIds": _changed(before), "summary": summary}
static func _message(t: String, most := 120) -> String: return t if t.length() <= most else t.left(most - 1) + "…"
static func _patch(args: Dictionary) -> Dictionary: return JS.dict(args.get("placement")).merged({"name": args.name} if args.has("name") else {}, true)

# ---------------------------------------------------------------- one field after the other ---

static func _merge(d: Variant, patch: Dictionary) -> Dictionary:
	var out := JS.dict(d).duplicate(); for k: String in patch: out[k] = _merge(out.get(k), patch[k]) if patch[k] is Dictionary else patch[k]
	return out
static func _stored(patch: Dictionary) -> Dictionary:
	var out := _merge({}, patch)
	for name: String in COMPONENTS:
		if not patch.has(name): continue
		out.erase(name); for k: String in COMPONENTS[name]: if patch[name].has(k): out[COMPONENTS[name][k]] = patch[name][k]
	return out
func _set_op(op: Dictionary) -> Dictionary:
	var put: Dictionary = op.set.duplicate(); if JS.is_num(put.get("scale")): put.scale = {"x": put.scale, "y": put.scale, "z": put.scale}
	var asked: Variant = JS.field(put.get("effect"), "preset"); var now: Variant = JS.field(Rec.find(rows, op.id), "effect")
	if asked is String and Effects.PRESETS.has(asked) and JS.field(now, "preset") != asked: put.effect = Effects.PRESETS[asked].duplicate(true).merged({"seed": JS.field(now, "seed") if JS.field(now, "seed") != null else 1}, true).merged(put.effect, true)
	return {"id": op.id, "set": put}
func _object_set(args: Dictionary) -> Dictionary:
	var before := rows; var ops: Array = (args.ops if args.has("ops") else [args]).map(_set_op); var draft := rows
	for op: Dictionary in ops:
		if not op.set.has("parent"): continue
		var o := _of(op.id); var parent: Variant = op.set.parent; if parent != null: _of(parent)
		if bad.size(): return {}
		if parent != null and (parent == op.id or Things.descendants(draft, op.id).any(func(d: Dictionary) -> bool: return d.id == parent)): return _no("INVALID_ARGUMENT", "Grouping would create a cycle.")
		if o.get("attach") != null: return _no("CAPABILITY_MISSING", "Use object.group to preserve an attached object world transform.")
		draft = Things.set_parent(draft, op.id, parent)
	var next := rows; var carried := {}
	for op: Dictionary in ops: carried[op.id] = true
	for op: Dictionary in ops:
		var was: Variant = Rec.find(next, op.id); if was == null: return _no("TARGET_NOT_READY", "Unknown object id: %s" % JS.text(op.id))
		var record := _merge(was, _stored(op.set)); var after: Variant = Things.normalize(record); if after == null: after = {}
		if record.get("remove") is bool and record.remove: after.remove = true
		var place := {}; for k: String in TRANSFORM: if after.has(k): place[k] = after[k]
		var moved := Things.update(next, op.id, place); for i in moved.size(): if moved[i].id != op.id and not Rec.same(moved[i], next[i]): carried[moved[i].id] = true
		next = moved.map(func(o: Dictionary) -> Dictionary: return after.merged({"id": op.id}, true) if o.id == op.id else o)
	_write(next); return Blockers.with_warnings({"affectedIds": carried.keys(), "summary": "Updated object."}, rows)
func _object_update(args: Dictionary) -> Dictionary:
	var o := _of(args.get("id")); if bad.size(): return {}
	var before := rows; var patch := JS.dict(args.get("patch")); var known := Things.patch_fields(o); var unknown := patch.keys().filter(func(k: String) -> bool: return not k in known)
	if unknown.size() and not Made.user_acts() and Made.acting != null:
		var hints := unknown.filter(func(k: String) -> bool: return HINTS.has(k)).map(func(k: String) -> String: return "%s: %s" % [k, HINTS[k]])
		return _no("INVALID_ARGUMENT", "object.update cannot set %s%s. Supported fields: %s." % [", ".join(PackedStringArray(unknown)), " (%s)" % "; ".join(PackedStringArray(hints)) if hints.size() else "", ", ".join(PackedStringArray(known))])
	_write(Things.update(rows, args.id, patch)); var out := _done(before, "Updated object."); var asked := {}
	for k: String in ["x", "y", "z", "scaleX", "scaleY", "scaleZ"]: if patch.has(k): asked[k] = JS.number(patch[k])
	var told := Arrange.clamped(args.id, asked, Rec.find(rows, args.id)); if told.size(): out.warnings = [told]
	return out

# ------------------------------------------------------------------- things come and go ---

func _object_add(args: Dictionary) -> Dictionary:
	var before := rows; if args.has("parent"): _of(args.parent)
	if bad.size(): return {}
	if args.has("name") and not args.has("made") and not Made.user_acts(): var holder: Variant = Made.name_holder(before, args.name); if holder != null: return _no("DUPLICATE_NAME", Made.taken_text(args.name, holder))
	var o := Things.create(args.kind, before, JS.dict(args.get("placement")), args.get("text")); if o.is_empty(): return _no("INVALID_ARGUMENT", "Unknown object kind: %s" % args.kind)
	var placed: Dictionary = Things.update([o], o.id, _patch(args))[0].merged(Made.asked(args), true); var next := [placed] + before if JS.truthy(args.get("first")) else before + [placed]
	_write(Things.set_parent(next, placed.id, args.parent) if args.has("parent") else next); return Blockers.with_warnings(_done(before, "Added object."), rows)
func _object_remove(args: Dictionary) -> Dictionary:
	var before := rows; var gone: Array = args.ids; for id: Variant in gone: _of(id)
	if bad.size(): return {}
	var next := rows; for id: Variant in gone: next = Things.remove(next, id)
	_write(next); var kept := before.filter(func(o: Dictionary) -> bool: return o.get("parent") != null and o.parent in gone and not o.id in gone).map(func(o: Dictionary) -> String: return o.id); if kept.is_empty(): return _done(before, "Removed objects.")
	var head := "Removed objects. The parts of a removed group stay at top level: "; var shown := []
	for id: String in kept:
		if (head + ", ".join(PackedStringArray(shown + [id])) + " +%d." % kept.size()).length() > 240: break
		shown.append(id)
	return _done(before, head + ", ".join(PackedStringArray(shown)) + (("%s+%d" % [" " if shown.size() else "", kept.size() - shown.size()]) if kept.size() > shown.size() else "") + ".")
func _object_rename(args: Dictionary) -> Dictionary:
	_of(args.id); if bad.size(): return {}
	var before := rows; var holder: Variant = null if Made.user_acts() else Made.name_holder(before, args.name, args.id); if holder != null: return _no("DUPLICATE_NAME", Made.taken_text(args.name, holder))
	_write(Things.update(rows, args.id, {"name": args.name})); return _done(before, "Renamed object.")
## A child that hangs on somebody has to be put down first: where its bone stands is not known here.
func _object_group(args: Dictionary) -> Dictionary:
	_of(args.parent); for id: Variant in args.children: _of(id)
	if bad.size(): return {}
	for id: Variant in args.children: if id == args.parent or Things.descendants(rows, id).any(func(d: Dictionary) -> bool: return d.id == args.parent): return _no("INVALID_ARGUMENT", "Grouping would create a cycle.")
	var before := rows; var next := rows          # what hung on somebody comes off and stays where it is
	for id: Variant in args.children: var o := _of(id); next = Things.set_parent(next, id, args.parent); if o.get("attach") != null: next = Attach.put(next, id, Attach.placement(_world(o)))
	_write(next); return _done(before, "Grouped objects.")
func _object_ungroup(args: Dictionary) -> Dictionary:
	for id: Variant in args.children: _of(id)
	if bad.size(): return {}
	var before := rows; var next := rows; for id: Variant in args.children: next = Things.set_parent(next, id, null)
	_write(next); return _done(before, "Ungrouped objects.")
func _object_group_under_empty(args: Dictionary) -> Dictionary:
	var o := _of(args.id); if bad.size(): return {}
	if o.get("attach") != null: return _no("CAPABILITY_MISSING", "Detach the object from its character before grouping it.")
	var g := Things.group(rows, args.id); if g.is_empty(): return _no("INVALID_ARGUMENT", "Cannot group this object.")
	_write(g.objects); return {"affectedIds": [g.emptyId, args.id], "summary": "Grouped the object under a new Empty."}
func _asset_import(args: Dictionary) -> Dictionary:
	if str(args.get("source", "")).begins_with("http"): return _no("TARGET_NOT_READY", "Could not fetch the source (nothing is fetched from the net here); give the file itself.")
	var made := BringIn.bring(args, rows, JS.dict(scene.get("camera")), JS.dict(scene.get("files"))); if made.has("error"): return _no(made.get("code", "INVALID_ARGUMENT"), "Not imported: " + made.error)
	if made.asset.size(): scene.get_or_add("files", {})[made.asset.id] = made.asset.bytes; scene.get_or_add("kept", {})[made.asset.id] = made.asset
	var o: Dictionary = made.object; _write(rows + [o]); var name: String = args.name if args.has("name") else o.id
	return {"affectedIds": [o.id], "output": {"assetId": o.assetId, "objectId": o.id}, "summary": "Imported %s as a %s (object %s, asset %s)." % [name, args.placeAs, o.id, o.assetId]}
## Where sculpt.compare's pictures stand in what it was given: the one of `reference`, or those of `views`.
static func _refs(args: Dictionary) -> Array: return args.views.map(func(v: Variant) -> Variant: return JS.field(v, "reference")) if args.get("views") is Array else [args.get("reference")]
static func _ref(args: Dictionary, k: int) -> Dictionary: return _refs(args)[k]
static func _own_pictures(args: Dictionary) -> Array: return _refs(args).map(func(r: Variant) -> Variant: return r.file if r is Dictionary and r.size() == 1 and r.get("file") is String else null)
const MOST_OUTPUT := 6500          # the answer with its sheet is no longer than this
static var sheet_url := func(sheet: Dictionary) -> String: return "data:image/png;base64," + Marshalls.raw_to_base64(Compare.to_image(sheet).save_png_to_buffer())
static func _smaller(s: Dictionary, k: int) -> Dictionary:
	var w := maxi(1, s.width / k); var h := maxi(1, s.height / k); var out := PackedByteArray()
	for y in h: for x in w: var i: int = (y * k * s.width + x * k) * 4; out.append_array(s.data.slice(i, i + 4))
	return {"width": w, "height": h, "data": out}
func _sculpt_compare(args: Dictionary) -> Dictionary:
	var o := _of(args.id); if bad.size(): return {}
	if o.renderer != Things.SCULPT or o.get("recipe") == null: return _no("INVALID_ARGUMENT", "%s is a %s, not a sculpt." % [args.id, o.renderer])
	if args.has("reference") == args.has("views"): return _no("INVALID_ARGUMENT", "Give exactly one of reference (one view) or views (several weighted views).")
	var images := []; var up: float = args.get("elevation", 0.0); var candidates: Variant = args.get("candidates")
	for r: Dictionary in _refs(args):
		var img: Variant = BringIn.named(r, JS.dict(scene.get("files"))); if img is String: return _no("INVALID_ARGUMENT", "Could not read the reference image: " + img)
		images.append(Compare.image_of(img))
	var views: Array = range(images.size()).map(func(i: int) -> Dictionary: return args.views[i].merged({"image": images[i]})) if args.has("views") else []
	var scored := Compare.score_views(o.recipe, views, up, candidates) if args.has("views") else Compare.score(o.recipe, images[0], args.get("yaw"), up, candidates)
	if scored.has("error"): return _no("INVALID_ARGUMENT", scored.error)
	var now: Dictionary = scored.result; var best: Dictionary = {"label": "current", "result": now}; var output: Dictionary = {"id": args.id}.merged(now.report, true)
	if scored.has("ranked"):
		best = scored.ranked[0]; output.ranking = scored.ranked.map(func(r: Dictionary) -> Dictionary: return Compare.ranking_row(r, now)) + scored.refused.map(func(r: Dictionary) -> Dictionary: return {"label": r.label, "refused": r.error})
		output.sheetLabel = best.label; output.note = "Nothing was applied. Apply the winner with object.sculpt { id: \"%s\", edits }." % args.id
	var sheet: Dictionary = best.result.sheet; var room := MOST_OUTPUT - Rec.json(output).length(); var k := 1
	while k == 1 or float(sheet.width) / k >= 64.0:
		var url: String = sheet_url.call(sheet if k == 1 else _smaller(sheet, k))
		if url.length() + 40 <= room:
			output.sheetDataUrl = url; if k > 1: output.sheetScale = 1.0 / k
			break
		k *= 2
	if not output.has("sheetDataUrl"): output.sheetOmitted = "The overlay sheet does not fit in a receipt at a readable size; read missingByBand and extraByPart."
	var lead := "best %s at IoU %s (current %s), %d candidates scored, none applied" % [best.label, JS.num(best.result.report.iou), JS.num(now.report.iou), candidates.size()] if scored.has("ranked") else "IoU %s" % JS.num(now.report.iou)
	var where := "%d weighted views (%s)" % [views.size(), ", ".join(PackedStringArray(now.report.views.map(func(r: Dictionary) -> String: return "%s %s" % [r.view, JS.num(r.weight)])))] if args.has("views") else "the reference at yaw %s" % JS.num(now.report.view.yaw)
	return {"affectedIds": [], "output": output, "summary": "Compared %s with %s: %s." % [o.name if JS.truthy(o.get("name")) else args.id, where, lead]}
func _objects_arrange(args: Dictionary) -> Dictionary:
	var ask: Variant = scene.get("bounds"); var plan := Arrange.run(args, {"objects": rows, "characters": scene.get("characters", []), "camera": scene.get("camera"), "frame": scene.get("frame", 0), "floorY": scene.get("floorY")}, {"bounds": ask if ask is Callable else _box})
	if plan.has("error"): return _no(plan.error.code, plan.error.message)
	_write(plan.objects); return Blockers.with_warnings({"affectedIds": plan.affectedIds, "summary": "Arranged objects.", "checks": plan.checks, "warnings": plan.warnings}, rows)
## The box of a thing that rides or travels, where it is on the frame that is shown.
func _box(e: Dictionary, _state: Dictionary) -> Variant:
	if not JS.truthy(e.get("renderer")): return null
	var w: float = e.footprint.width / 2.0; var d: float = e.footprint.depth / 2.0; var m := _world(e); var out := {"min": {}, "max": {}}
	var at: Array = Facts._corners({"min": {"x": -w, "y": 0.0, "z": -d}, "max": {"x": w, "y": e.height, "z": d}}).map(func(p: Array) -> Array: return M4.at(m, p))
	for k in 3: var axis: String = Facts.AXES[k]; out.min[axis] = at.map(func(p: Array) -> float: return p[k]).min(); out.max[axis] = at.map(func(p: Array) -> float: return p[k]).max()
	return out
func _object_create_kit(args: Dictionary) -> Dictionary:
	var made := Kits.build(args.kit, rows, args.get("name"), JS.dict(args.get("position"))); if made.has("error"): return _no("INVALID_ARGUMENT", made.error)
	var records: Array = made.records; made.erase("records"); _write(rows + records); var ids_of: Dictionary = made.parts; var named: Array = ids_of.keys().map(func(role: String) -> String: return "%s %s" % [role, ids_of[role]])
	return {"affectedIds": records.map(func(o: Dictionary) -> String: return o.id), "output": made, "summary": "Created the %s kit %s (%s)." % [args.kit, made.rootId, ", ".join(PackedStringArray(named))]}

# ---------------------------------------------------------------- on somebody, and off again ---

func _object_attach(args: Dictionary) -> Dictionary:
	var o := _of(args.objectId); if bad.size(): return {}
	var who: Variant = Rec.find(scene.get("characters", []), args.characterId); if who == null: return _no("STALE_TARGET", "Character %s is not in this scene." % args.characterId)
	var bone: Variant = args.get("bone"); var before := rows; _hang(o, {"characterId": args.characterId, "bone": bone}, args.get("local")); if bad.size(): return {}
	var called: String = o.name if JS.truthy(o.get("name")) else o.id; var where := "%s's %s" % [Facts.name_of(who), bone if bone != null else "root"]
	return {"affectedIds": [o.id], "summary": "%s already rides %s; nothing changed." % [called, where] if is_same(rows, before) else "Attached %s to %s, %s." % [called, where, "at the given place in its frame" if args.get("local") != null else "keeping its place on screen"]}
func _object_detach(args: Dictionary) -> Dictionary:
	var o := _of(args.objectId); if bad.size(): return {}
	var called: String = o.name if JS.truthy(o.get("name")) else o.id
	if o.get("attach") == null and not JS.truthy(o.get("parent")): return _no("TARGET_NOT_READY", "%s is not attached to a character or in a group." % called)
	_hang(o, null, null); return {"affectedIds": [o.id], "summary": "Put %s back in the world where it is now." % called}
## The thing goes into another frame and stays where it is, or takes the place it is given there.
func _hang(o: Dictionary, on: Variant, local: Variant) -> void:
	if on != null and JS.field(Rec.find(scene.get("characters", []), on.characterId), "model") == "proxy-figure": _no("TARGET_NOT_READY", "Capsule figures have no rig - attaching a prop works on rigged characters only."); return
	var put := {}
	if on != null and local is Dictionary:
		for k: String in TRANSFORM: put[k] = local[k] if JS.is_num(local.get(k)) else 0.0
	else:
		var frame := _frame(on) if on != null else []
		if on != null and frame.is_empty(): _no("TARGET_NOT_READY", "The %s frame of character %s is not on stage (its rig has not loaded)." % [on.bone if on.bone != null else "root", on.characterId]); return
		put = Attach.placement(_world(o), frame)
	var next := Things.set_attach(rows, o.id, on); if on == null: next = Things.set_parent(next, o.id, null)
	if is_same(next, rows) and not (on != null and local is Dictionary): return
	_write(Attach.put(next, o.id, put))
func _frame(hold: Dictionary) -> Array:
	var ask: Variant = scene.get("frame_of"); var m: Variant = ask.call(hold.characterId, hold.get("bone")) if ask is Callable else null; return m if m is Array else []
## Where a thing is on the frame that is shown, as 16 numbers. On somebody who is not there its numbers count as a place in the world.
func _world(o: Dictionary) -> Array:
	var hold: Variant = o.get("attach")
	if hold != null: var frame := _frame(hold); return M4.mul(frame, Travel.authored(o)) if frame.size() else Travel.authored(o)
	var m := Travel.matrix_at(Travel.by_id(rows), o.id, float(scene.get("frame", 0)), JS.dict(scene.get("take"))); return m if m.size() else Travel.authored(o)

func _object_duplicate(args: Dictionary) -> Dictionary:
	var id: Variant = args.get("objectId"); if id == null: return _no("TARGET_NOT_READY", "Name objectId or select an object first.")
	var o := _of(id); if bad.size(): return {}
	var before := rows; var called: String = o.name if JS.truthy(o.get("name")) else id
	if JS.truthy(args.get("copies")):
		var made := Copies.make(rows, id, args.copies); if made.has("error"): return _no(made.error.code, made.error.message, made.error.path)
		_write(made.objects); var high: Array = made.made.map(func(m: Dictionary) -> float: return m.size.height)
		return {"affectedIds": made.ids, "output": {"sourceId": id, "copies": made.made}, "summary": ("Made %d copies of %s: %s .. %s (%d objects), %s-%s m tall." % [made.made.size(), called.left(60), made.made[0].id, made.made[-1].id, made.ids.size(), JS.num(high.min()), JS.num(high.max())]).left(240)}
	var place := {"x": o.x, "z": o.z, "rot": o.rot}; var copy: Dictionary
	match o.renderer:
		Things.CARD: copy = Things.create_card(Things.options_of(o), rows, place)
		Things.MODEL: copy = Things.create_model(Things.options_of(o), rows, place)
		Things.SCULPT: copy = Things.create_sculpt(Things.options_of(o), rows, place).get("object", {})
		_: copy = Things.create(o.renderer, rows, place)
	if copy.is_empty(): return {"affectedIds": [], "summary": "Duplicate object: nothing changed."}
	_write(rows + [Made.without(o).merged({"id": copy.id, "name": copy.name, "x": o.x + 0.5}, true)]); return {"affectedIds": _changed(before), "summary": "Duplicated %s as %s." % [called, copy.name if JS.truthy(copy.get("name")) else copy.id]}
func _objects_replace(args: Dictionary) -> Dictionary:
	var next: Array = args.objects.map(Things.normalize); var had := {}; for o: Variant in next: if o != null: had[o.id] = true
	if had.size() != next.size(): return _no("INVALID_ARGUMENT", "Objects require valid records and unique ids.")
	var before := rows; Made.acting_as(null, func() -> void: _write(next)); return _done(before, "Replaced authored objects.")

# ------------------------------------------------------------------------------- sculpts ---

static func _refusal_path(path: String) -> String:
	var kept := PackedStringArray(); var square := RegEx.create_from_string("\\[[^\\]]*\\]"); var words: Array = PATH_WORDS + Recipe.PART_KEYS
	for step in square.sub(path, "[]", true).split("."):
		if not step.replace("[]", "") in words: break
		kept.append(step)
	return "$.args" if kept.is_empty() else "$.args.%s%s" % ["recipe." if kept[0].replace("[]", "") == "parts" else "", ".".join(kept)]
## The recipe moved so that its lowest point is y 0: the parts at the top go, the rest comes along. [recipe, what is said]
static func _standing(recipe: Dictionary) -> Array:
	var low: float = Recipe.bounds(recipe).min[1]; if low == 0.0: return [recipe, ""]
	var moved := Recipe.normalize(recipe.merged({"parts": recipe.parts.map(func(p: Dictionary) -> Dictionary: return p if p.get("parent") else p.merged({"position": [p.position[0], p.position[1] - low, p.position[2]]}, true))}, true))
	return [moved.recipe, " Stand: parts moved %s %s m." % ["down" if low > 0.0 else "up", JS.num(absf(low))]] if moved.ok else [recipe, (" Stand not done: %s." % moved.error).left(120)]
func _object_sculpt(args: Dictionary) -> Dictionary:
	var before := rows; var edits := args.has("edits")
	if args.has("recipe") == edits: return _no("INVALID_ARGUMENT", "$.args: give exactly one of recipe (a whole recipe { version: 1, parts: [...] }) or edits (part by part, with id)%s." % ("; both were sent" if edits else "; neither was sent"), "$.args.recipe", "variant")
	if edits and not args.has("id"): return _no("INVALID_ARGUMENT", "$.args.edits patch an existing sculpt: give its id (an object id whose kind is sculpt), or send a whole recipe without id to make a new one.", "$.args.id", "missing")
	var target := _of(args.id) if args.has("id") else {}; if bad.size(): return {}
	if edits and target.renderer != Things.SCULPT: return _no("INVALID_ARGUMENT", "$.args.id: %s is a %s, not a sculpt; edits patch a sculpt only. A whole recipe with this id turns it into a sculpt in place." % [args.id, target.renderer], "$.args.id")
	var r := Recipe.patch_keeping(target.recipe, args.edits) if edits else Recipe.normalize_keeping(args.recipe)
	if not r.ok:
		var others := " | ".join(PackedStringArray(r.skipped.filter(func(s: Dictionary) -> bool: return s.error != r.error).slice(0, 6).map(func(s: Dictionary) -> String: return s.error)))
		var more := "" if others == "" else ((" Every %s was refused; the others: %s" % ["edit" if edits else "part", others]) if JS.truthy(r.get("allRefused")) else " Also refused: " + others).left(900)
		return _no("INVALID_ARGUMENT", "Recipe refused at %s%s%s" % [r.error, Recipe.example(r.get("example")), more], _refusal_path(JS.text(r.get("path", ""))), "recipe")
	var stood := _standing(r.recipe) if args.get("stand") is bool and args.stand else [r.recipe, ""]; var recipe: Dictionary = stood[0]; var was := ["scaleX", "scaleY", "scaleZ"].map(func(k: String) -> float: return Rec.opt(target, k, 1.0))
	var metres: bool = args.get("inMetres") is bool and args.inMetres and not edits and was.any(func(v: float) -> bool: return v != 1.0); var patch := _patch(args); if metres: patch.merge({"scaleX": 1.0, "scaleY": 1.0, "scaleZ": 1.0}, true)
	var id: Variant = args.get("id"); var turned := ""
	if target.size() and target.renderer != Things.SCULPT:
		turned = target.renderer; var made: Dictionary = Things.create_sculpt({"recipe": recipe}, rows.filter(func(o: Dictionary) -> bool: return o.id != id)).object; var full := made.duplicate(); for k: String in made: if not k in OWNED and target.has(k): full[k] = target[k]
		var row: Dictionary = Things.normalize(full.merged(Made.fields(target), true)); _write(Things.update(rows.map(func(o: Dictionary) -> Dictionary: return row if o.id == id else o), id, patch))
	elif target.size(): _write(Things.update(rows, id, patch.merged({"recipe": recipe}, true)))
	else:
		if args.has("parent"): _of(args.parent)
		if bad.size(): return {}
		var options := {"recipe": recipe}; if args.has("name"): options.name = args.name
		var o: Dictionary = Things.create_sculpt(options, rows, JS.dict(args.get("placement"))).object; id = o.id; var next := rows + [Things.update([o], id, patch)[0].merged(Made.asked(args), true)]; _write(Things.set_parent(next, id, args.parent) if args.has("parent") else next)
	return _told(args, r, Rec.find(rows, id), [stood[1], was, metres, turned, target.size() > 0], before)
func _told(args: Dictionary, r: Dictionary, o: Dictionary, more: Array, before: Array) -> Dictionary:
	var edits := args.has("edits"); var turned: String = more[3]; var scale := [o.scaleX, o.scaleY, o.scaleZ]; var plain := scale.all(func(v: float) -> bool: return v == 1.0)
	var x := func(v: Array) -> String: return "×".join(PackedStringArray(v.map(JS.num)))
	var fits: String = (" Scale %s set to 1: the recipe is in metres." % x.call(more[1]) if more[2] else " Scale %s kept: drawn at the recipe times it." % x.call(scale) if turned == "" and more[4] and not plain else "") + more[0]
	var kept := " (was a %s; id, place, turn%s, parent and path kept)" % [turned, "" if plain else ", scale " + x.call(scale)] if turned != "" else ""; var skipped: Array = r.skipped
	var left := " Left out %d %s: %s." % [skipped.size(), "edits" if edits else "parts", ", ".join(PackedStringArray(skipped.map(func(s: Dictionary) -> String: return s.id if s.get("id") != null else "#" + (JS.num(s.index) if s.get("index") != null else "?")).slice(0, 6)))] if skipped.size() else ""
	var patched := "" if not edits else ", ".join(PackedStringArray(r.changed.slice(0, 4))) + (" +%d" % (r.changed.size() - 4) if r.changed.size() > 4 else "")
	var core := "%s %s (%s): %d parts, %s × %s m, %s m tall." % ["Sculpted" if not args.has("id") else "Sculpted in place" if turned != "" else "Patched %s on" % patched if patched != "" else "Re-sculpted", str(o.name).left(40), o.id, Recipe.expand(o.recipe).size(), JS.num(o.footprint.width), JS.num(o.footprint.depth), JS.num(o.height)]
	var head := (_cut(core, 200 - fits.length()) + fits + kept + left).left(200); var out := {"affectedIds": [o.id] + _changed(before).filter(func(id: String) -> bool: return id != o.id), "summary": ("%s %s" % [head, Report.line(o.recipe, 239 - head.length())]).left(240)}; var warnings := []
	for s: Dictionary in skipped:
		var w := {"code": "PART_REFUSED", "message": _message("Left out " + s.error)}
		if s.get("id") != null and _plain.search(str(s.id)) != null: w.id = s.id
		warnings.append(w)
	for t: String in r.get("read", []): warnings.append({"code": "PART_READ", "message": _message(t)})
	if skipped.size() or r.has("read"): out.warnings = warnings
	return out
static var _plain := RegEx.create_from_string("^[A-Za-z0-9][A-Za-z0-9._:-]*\\z")
## slice(0, most) of JavaScript, which counts from the end below 0.
static func _cut(s: String, most: int) -> String: return s.left(most) if most >= 0 else s.left(maxi(0, s.length() + most))

# ----------------------------------------------------------------------------- the stage ---

## The fields of a stage that a command may set, each there and in its range.
static func stage(v: Variant = null) -> Dictionary:
	var d := JS.dict(v); var sensor: Variant = Rec.opt(d, "sensorId", d.get("sensorFormat"))
	var words := func(k: String) -> String: return d[k] if d.get(k) is String else ""
	return {"keyLight": Light.key_light(d.get("keyLight")), "environmentImage": d.environmentImage if d.get("environmentImage") is String and d.environmentImage.begins_with("data:image/") else null, "environment": words.call("environment"), "style": words.call("style"), "floor": d.floor if d.get("floor") is bool else true, "hasEnvSheet": d.get("hasEnvSheet") is bool and d.hasEnvSheet,
		"shotAspect": d.shotAspect if d.get("shotAspect") is String and d.shotAspect in ASPECTS else "16:9", "cameraPresetId": d.cameraPresetId if Rec.text(d.get("cameraPresetId")) else null, "sensorId": sensor if sensor is String and sensor in SENSORS else "fullFrame", "lighting": Light.lighting(d.get("lighting"))}
func _to_stage(next: Dictionary) -> void: var now := JS.dict(scene.get("stage")); if not Rec.same(next, stage(now)): stage_now = now.merged(next, true)
func _stage_set(args: Dictionary) -> Dictionary: _to_stage(stage(_merge(stage(scene.get("stage")), args))); return {"affectedIds": [scene.get("id")], "summary": "Updated stage."}
func _stage_set_key_light(args: Dictionary) -> Dictionary: return _stage_set(args)
func _stage_set_environment(args: Dictionary) -> Dictionary: return _stage_set(args)
func _stage_set_style(args: Dictionary) -> Dictionary: return _stage_set(args)
func _stage_set_filmback(args: Dictionary) -> Dictionary: return _stage_set(args)
func _stage_apply_lighting(args: Dictionary) -> Dictionary:
	var keep: Array = args.get("keep", []); var now := stage(scene.get("stage")); var made := Light.apply_recipe(now, args.preset, keep); if made.is_empty(): return _no("INVALID_ARGUMENT", "Unknown lighting preset: %s" % args.preset)
	_to_stage(stage(now.merged(made, true))); return {"affectedIds": [scene.get("id")], "summary": "Applied the %s lighting recipe%s." % [args.preset, ", keeping " + ", ".join(PackedStringArray(keep)) if keep.size() else ""]}
