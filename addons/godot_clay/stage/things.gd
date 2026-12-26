extends RefCounted
## The things of a scene as records: what can be made, moving, turning and sizing them, parents, what hangs on somebody's bone, reading and writing a scene.
## Ported from CozyClay 3.3.10: src/scene-objects.js, src/object-hidden.js, src/object-size.js.   License: AGPL-3.0-or-later (godot_clay).
## A scene is a flat list. x, y, z (m), rot (yaw), rotX, rotZ (degrees, order XYZ) and scaleX, -Y, -Z are in the world, for a child too: `parent` only says what an
## edit takes along (a move and a turn, never a size). With `attach` {characterId, bone} they are in the frame of that bone. A list is never changed: an edit gives
## a new one, or the same one when nothing came of it.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const El := preload("res://addons/godot_clay/stage/elements.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Way := preload("res://addons/godot_clay/stage/way.gd")
const Words := preload("res://addons/godot_clay/stage/words.gd")
const Look := preload("res://addons/godot_clay/stage/thing_look.gd")
const Made := preload("res://addons/godot_clay/stage/made.gd")
const Recipe := preload("res://addons/godot_clay/stage/recipe.gd")
const Retired := preload("res://addons/godot_clay/stage/retired.gd")
const Effects := preload("res://addons/godot_clay/look/clay_effects.gd")

const VERSION := 1
const CARD := "cutout"
const MODEL := "mesh"
const SCULPT := "sculpt"
const EMPTY := "empty"
const EFFECT := "effect"
const CARD_DEPTH := 0.02
const CARD_HEIGHT := 1.8
const MODEL_HEIGHT := 1.0
const LEAST_HEIGHT := 0.05
const PRIMITIVES := [
	{"kind": "cube", "label": "Cube", "group": "Primitives", "footprint": {"width": 1.0, "depth": 1.0}, "height": 1.0, "color": Look.GREY_BOX},
	{"kind": "sphere", "label": "Sphere", "group": "Primitives", "footprint": {"width": 1.0, "depth": 1.0}, "height": 1.0, "color": Look.GREY_BOX},
	{"kind": "capsule", "label": "Capsule", "group": "Primitives", "footprint": {"width": 0.7, "depth": 0.7}, "height": 1.4, "color": Look.GREY_BOX},
	{"kind": "cylinder", "label": "Cylinder", "group": "Primitives", "footprint": {"width": 1.0, "depth": 1.0}, "height": 1.0, "color": Look.GREY_BOX},
	{"kind": "cone", "label": "Cone", "group": "Primitives", "footprint": {"width": 1.0, "depth": 1.0}, "height": 1.0, "color": Look.GREY_BOX},
	{"kind": "plane", "label": "Plane", "group": "Primitives", "footprint": {"width": 2.0, "depth": 2.0}, "height": 0.0, "color": Look.GREY_BOX},
]
const EMPTY_ENTRY := {"kind": EMPTY, "label": "Empty", "group": "Primitives", "footprint": {"width": 0.0, "depth": 0.0}, "height": 0.0, "color": "#ffffff"}
const EFFECT_ENTRY := {"kind": EFFECT, "label": "Effect", "group": "Effects", "footprint": {"width": 0.0, "depth": 0.0}, "height": 0.0, "color": "#7fd4f0"}
## Made from a file or a recipe only.
const IMPORTS := {
	CARD: {"kind": CARD, "label": "Cutout", "group": "Images", "footprint": {"width": 1.0, "depth": CARD_DEPTH}, "height": CARD_HEIGHT, "color": "#ffffff"},
	MODEL: {"kind": MODEL, "label": "Model", "group": "Models", "footprint": {"width": 1.0, "depth": 1.0}, "height": MODEL_HEIGHT, "color": "#c49a6c"},
	SCULPT: {"kind": SCULPT, "label": "Sculpt", "group": "Sculpts", "footprint": {"width": 1.0, "depth": 1.0}, "height": 1.0, "color": "#c2c6c8"},
}
const BONES := ["hips", "spine", "chest", "neck", "head", "leftShoulder", "leftElbow", "leftHand", "rightShoulder", "rightElbow", "rightHand", "leftKnee", "leftFoot", "rightKnee", "rightFoot"]
const TURNS := ["rotX", "rot", "rotZ"]

## What can be made with create(), in the order of the original's menu.
static func menu() -> Array: return [EMPTY_ENTRY] + PRIMITIVES + [Words.ENTRY] + Look.LIGHT_MENU + [EFFECT_ENTRY]
static func entry_of(kind: Variant) -> Dictionary:
	if not kind is String: return {}
	if IMPORTS.has(kind): return IMPORTS[kind]
	for e: Dictionary in [EMPTY_ENTRY, EFFECT_ENTRY, Words.ENTRY] + PRIMITIVES: if e.kind == kind: return e
	return Look.light_entry(kind)
## A record that is a node and nothing else: it does not stand anywhere and nothing stands on it.
static func is_empty(o: Variant) -> bool: return JS.field(o, "renderer") in [EMPTY, Look.LIGHT]

# ----------------------------------------------------------------- making ---

static func _free_name(base: String, existing: Array) -> String:
	var taken := {}; var name := base; var n := 2
	for o: Dictionary in existing: taken[o.get("name")] = true
	while taken.has(name): name = "%s %d" % [base, n]; n += 1
	return name
static func _channel(key: String, d: Dictionary) -> float: var v := Rec.num(d, key); return El.limit(key, v if is_finite(v) else 0.0)
static func _fresh(kind: String, entry: Dictionary, name: String, existing: Array, place: Dictionary, y: float) -> Dictionary:
	return {"id": Made.fresh_id(kind, existing), "name": _free_name(name, existing), "renderer": entry.get("renderer", kind), "x": _channel("x", place), "y": y, "z": _channel("z", place), "rot": _channel("rot", place), "rotX": 0.0, "rotZ": 0.0,
		"scaleX": 1.0, "scaleY": 1.0, "scaleZ": 1.0, "path": null, "color": entry.color, "parent": null, "attach": null, "hidden": false}
static func _effect(record: Dictionary) -> Dictionary: return {"effect": Effects.normalize(JS.dict(record.get("effect")))} if record.get("renderer") is String and record.renderer == EFFECT else {}

## A new thing of a kind of menu() at {x, z, rot}; `text`: the words of a "text". {} for a kind that is none or comes from a file or a recipe.
static func create(kind: String, existing: Array, placement := {}, text: Variant = null) -> Dictionary:
	var e := entry_of(kind); if e.is_empty() or IMPORTS.has(kind): return {}
	var out := _fresh(kind, e, e.label, existing, placement, e.get("placeY", 0.0)); out.merge({"footprint": e.footprint.duplicate(), "height": e.height, "supportY": e.height})
	for part: Dictionary in [Look.fields({}, e), _effect({"renderer": kind}), Words.fields({"renderer": kind, "text": text})]: out.merge(part, true)
	return out
static func _title(options: Dictionary, e: Dictionary) -> String: var t := Rec.trim(options.name) if options.get("name") is String else ""; return t if t != "" else e.label

static func _least(v: float) -> float: return v if is_nan(v) else maxf(LEAST_HEIGHT, v)
static func _aspect(v: float) -> float: return Rec.clampn(v, 0.02, 50.0)
static func _stretch(v: float) -> float: return clampf(v, 0.1, 10.0) if is_finite(v) else 1.0
static func _card_box(height: float, aspect: float, stretch: float) -> Dictionary: return {"width": _least(height) * _aspect(aspect) * _stretch(stretch), "depth": CARD_DEPTH}
static func _asked(d: Dictionary, key: String, other: float) -> float: return JS.number(d[key]) if d.has(key) else other
## A card for a picture: {assetId, aspect (width / height), height, name, sourceAssetId, matteAssetId, matteScale, stretch}; {} without a picture.
static func create_card(options: Dictionary, existing := [], placement := {}) -> Dictionary:
	if not Rec.text(options.get("assetId")): return {}
	var aspect := _aspect(_asked(options, "aspect", 1.0)); var height := _least(_asked(options, "height", CARD_HEIGHT)); if not (is_finite(aspect) and is_finite(height)): return {}
	var stretch := _stretch(Rec.num(options, "stretch")); var scale := Rec.num(options, "matteScale")
	return _fresh(CARD, IMPORTS[CARD], _title(options, IMPORTS[CARD]), existing, placement, 0.0).merged({"assetId": options.assetId, "sourceAssetId": options.sourceAssetId if Rec.text(options.get("sourceAssetId")) else options.assetId,
		"matteAssetId": options.matteAssetId if options.get("matteAssetId") is String else "", "matteScale": scale if is_finite(scale) else 1.0, "aspect": aspect, "stretch": stretch, "footprint": _card_box(height, aspect, stretch), "height": height})
static func _box(v: Variant, other: Dictionary) -> Dictionary:
	var w := Rec.num(v, "width"); var d := Rec.num(v, "depth"); return {"width": w, "depth": d} if is_finite(w) and w > 0.0 and is_finite(d) and d > 0.0 else other
## A model from a file: {assetId, height, footprint (the box it was measured to have), name, clay}; {} without a file.
static func create_model(options: Dictionary, existing := [], placement := {}) -> Dictionary:
	var height := _least(_asked(options, "height", MODEL_HEIGHT)); if not Rec.text(options.get("assetId")) or not is_finite(height): return {}
	var f: Variant = options.get("footprint"); var measured: bool = JS.is_num(JS.field(f, "width")) and JS.is_num(JS.field(f, "depth")); var square := {"width": height, "depth": height}
	return _fresh(MODEL, IMPORTS[MODEL], _title(options, IMPORTS[MODEL]), existing, placement, 0.0).merged({"assetId": options.assetId, "clay": options.get("clay") is bool and options.clay, "footprint": _box(f, square) if measured else square, "height": height})
## A clay prop from {recipe, name}: {object} or {error}.
static func create_sculpt(options: Dictionary, existing := [], placement := {}) -> Dictionary:
	var r := Recipe.normalize(options.get("recipe")); if not r.ok: return {"error": r.error}
	return {"object": _fresh(SCULPT, IMPORTS[SCULPT], _title(options, IMPORTS[SCULPT]), existing, placement, _channel("y", placement)).merged({"recipe": r.recipe}).merged(Recipe.standing_box(r.recipe))}
## What create_card, create_model or create_sculpt is given to make the same again.
static func options_of(o: Dictionary) -> Dictionary:
	var out := {}; var keys: Array = {CARD: ["assetId", "aspect", "height", "name", "sourceAssetId", "matteAssetId", "matteScale", "stretch"], MODEL: ["assetId", "height", "footprint", "name", "clay"], SCULPT: ["recipe", "name"]}.get(o.renderer, [])
	for k: String in keys: if o.has(k): out[k] = o[k]
	return out

# ------------------------------------------------------------- the record ---

## {characterId, bone (null: the root)} as it is kept, null for none, or false when it is no such thing.
static func _attach(v: Variant) -> Variant:
	if v == null: return null
	if not v is Dictionary or not Rec.text(v.get("characterId")): return false
	if v.get("bone") == null: return {"characterId": v.characterId, "bone": null}
	return {"characterId": v.characterId, "bone": v.bone} if v.bone is String and v.bone in BONES else false
static func _pick(d: Dictionary, key: String, other: float) -> float: var v := Rec.num(d, key); return v if is_finite(v) else other
## How solid a thing is, 0.05..1.
static func opacity(d: Dictionary) -> float: var v := Rec.num(d, "opacity"); return clampf(v, 0.05, 1.0) if is_finite(v) else 1.0

## A stored record made whole: every field there and inside its limits, an old kind as what stands in for it. null for one that cannot be drawn or named.
static func normalize(stored: Variant) -> Variant:
	if not stored is Dictionary: return null
	var r := Retired.retire(stored); var e := entry_of(r.get("renderer")); if e.is_empty() or not Rec.text(r.get("id")): return null
	var sculpt := Recipe.normalize(r.get("recipe")) if e.kind == SCULPT else {}
	if e.kind == SCULPT and not sculpt.ok or e.kind in [CARD, MODEL] and not Rec.text(r.get("assetId")): return null
	var size := _pick(r, "scale", 1.0) if not (r.has("scaleX") or r.has("scaleY") or r.has("scaleZ")) else 1.0
	var out := {"id": r.id, "name": r.name if Rec.text(r.get("name")) else e.label, "renderer": e.get("renderer", e.kind)}
	for k: String in El.CHANNELS: out[k] = El.limit(k, _pick(r, k, size if k.begins_with("scale") else 0.0))
	var hold: Variant = _attach(r.get("attach"))
	out.merge({"path": Way.create(r.get("path")), "color": r.color if Rec.text(r.get("color")) else e.color, "parent": r.parent if Rec.text(r.get("parent")) else null, "attach": null if hold is bool else hold, "hidden": r.get("hidden") is bool and r.hidden})
	if opacity(r) < 1.0: out.opacity = opacity(r)
	match e.kind:
		CARD:
			var height := _pick(r, "height", CARD_HEIGHT); var aspect := _pick(r, "aspect", 1.0); var stretch := _pick(r, "stretch", 1.0)
			out.merge({"assetId": r.assetId, "sourceAssetId": r.sourceAssetId if Rec.text(r.get("sourceAssetId")) else r.assetId, "matteAssetId": r.matteAssetId if r.get("matteAssetId") is String else "",
				"matteScale": clampf(_pick(r, "matteScale", 1.0), 0.01, 1.0), "aspect": _aspect(aspect), "stretch": _stretch(stretch), "footprint": _card_box(height, aspect, stretch), "height": _least(height)})
		SCULPT: out.recipe = sculpt.recipe; out.merge(Recipe.standing_box(sculpt.recipe))
		MODEL: out.merge({"assetId": r.assetId, "clay": r.get("clay") is bool and r.clay, "footprint": _box(r.get("footprint"), e.footprint.duplicate()), "height": _least(_pick(r, "height", e.height))})
		_: out.merge({"footprint": e.footprint.duplicate(), "height": e.height, "supportY": e.height})
	for part: Dictionary in [Look.fields(r, e), Look.grasp_fields(r), _effect(r), Words.fields(r), Made.fields(r)]: out.merge(part, true)
	return out

static func dump(objects: Array) -> String: return Rec.json({"version": VERSION, "objects": objects})
## {status: "valid", "absent", "corrupt" or "future" (from a newer version: leave the file alone), objects, dropped: records that could not be kept}.
static func load(raw: Variant) -> Dictionary:
	var none := func(status: String) -> Dictionary: return {"status": status, "objects": [], "dropped": 0}
	if raw == null or raw is String and raw == "": return none.call("absent")
	var body: Variant = JS.parse(raw) if raw is String and Rec.is_json(raw) else null
	if not body is Dictionary or not body.get("objects") is Array or not JS.is_int(body.get("version")) or body.version < 1: return none.call("corrupt")
	if body.version > VERSION: return none.call("future")
	var seen := {}; var objects := []
	for record: Variant in body.objects:
		var o: Variant = normalize(record)
		if o != null and not seen.has(o.id): seen[o.id] = true; objects.append(o)
	return {"status": "valid", "objects": objects, "dropped": body.objects.size() - objects.size()}

# ---------------------------------------------------------------- editing ---

## The fields update() reads for a thing.
static func patch_fields(o: Dictionary) -> Array:
	return El.CHANNELS + ["name", "color", "hidden", "opacity", "path", "glow", "grasp"] + Look.material_keys(o.get("renderer")) + {Look.LIGHT: ["light"], CARD: ["assetId", "sourceAssetId", "matteAssetId", "matteScale", "height", "aspect", "width", "stretch"], MODEL: ["clay", "assetId", "height"], SCULPT: ["recipe"], Words.KIND: ["text"]}.get(o.get("renderer"), [])

static func _below(objects: Array, id: String, stop_at_attached := false) -> Array:
	var out := []; var seen := {id: true}; var front := {id: true}
	while front.size():
		var next := {}
		for o: Dictionary in objects:
			if o.get("parent") == null or not front.has(o.parent) or seen.has(o.id) or (stop_at_attached and o.get("attach") != null): continue
			seen[o.id] = true; next[o.id] = true; out.append(o)
		front = next
	return out
## Everything that hangs off a thing, at any depth.
static func descendants(objects: Array, id: String) -> Array: return _below(objects, id)

static func _tidy(x: float) -> float: var r := JS.round_to(x, 9); return 0.0 if r == 0.0 else r
static func tidy_angle(deg: float) -> float: return _tidy(El.wrap_angle(_tidy(deg)))
static func _of(d: Dictionary, key: String, other := 0.0) -> float: var v: Variant = d.get(key); return other if v == null else float(v)
static func turn_of(o: Dictionary) -> Array: return M4.quat_euler(_of(o, "rotX") * M4.DEG, _of(o, "rot") * M4.DEG, _of(o, "rotZ") * M4.DEG)
## Of the two triples of angles every turn has, the one nearer to what a record says now: what lies flat stays flat.
static func _angles_near(q: Array, near: Dictionary) -> Dictionary:
	var e := M4.euler_quat(q).map(func(a: float) -> float: return a / M4.DEG); var here := TURNS.map(func(k: String) -> float: return _of(near, k))
	var far := func(t: Array) -> float: return absf(El.wrap_angle(t[0] - here[0])) + absf(El.wrap_angle(t[1] - here[1])) + absf(El.wrap_angle(t[2] - here[2]))
	var a: Array = e.map(tidy_angle); var b: Array = [e[0] + 180.0, 180.0 - e[1], e[2] + 180.0].map(tidy_angle); var out: Array = b if far.call(b) < far.call(a) else a
	return {"rotX": out[0], "rot": out[1], "rotZ": out[2]}
## How a pose goes over into another: {turn (quaternion), matrix (rows), yaw: the part about the vertical in degrees, from, to}; {} when it does not turn.
static func motion_between(before: Dictionary, after: Dictionary) -> Dictionary:
	if TURNS.all(func(k: String) -> bool: return _of(before, k) == _of(after, k)): return {}
	var q := M4.quat_mul(turn_of(after), M4.quat_inv(turn_of(before)))
	if q[3] < 0.0: q = q.map(func(v: float) -> float: return -v)
	if q[3] > 1.0 - 1e-15: return {}
	var x: float = q[0]; var y: float = q[1]; var z: float = q[2]; var w: float = q[3]
	return {"turn": q, "matrix": [1.0 - 2.0 * (y * y + z * z), 2.0 * (x * y - z * w), 2.0 * (x * z + y * w), 2.0 * (x * y + z * w), 1.0 - 2.0 * (x * x + z * z), 2.0 * (y * z - x * w), 2.0 * (x * z - y * w), 2.0 * (y * z + x * w), 1.0 - 2.0 * (x * x + y * y)],
		"yaw": tidy_angle(2.0 * V64.at2(y, w) / M4.DEG), "from": [_of(before, "x"), _of(before, "y"), _of(before, "z")], "to": [_of(after, "x"), _of(after, "y"), _of(after, "z")]}
static func carried(point: Dictionary, motion: Dictionary) -> Dictionary:
	var m: Array = motion.matrix; var d := V64.sub([point.x, _of(point, "y"), point.z], motion.from); var to: Array = motion.to
	return {"x": _tidy(to[0] + m[0] * d[0] + m[1] * d[1] + m[2] * d[2]), "y": _tidy(to[1] + m[3] * d[0] + m[4] * d[1] + m[5] * d[2]), "z": _tidy(to[2] + m[6] * d[0] + m[7] * d[1] + m[8] * d[2])}

## A change laid over one thing, everything inside its limits; what hangs off it is moved and turned along. A field that is no good is passed over.
static func update(objects: Array, id: String, patch: Dictionary) -> Array:
	var target: Variant = Rec.find(objects, id); if target == null: return objects
	var below := _below(objects, id); var by := {"x": 0.0, "y": 0.0, "z": 0.0}
	for axis: String in by: var v := Rec.num(patch, axis); if is_finite(v): by[axis] = El.limit(axis, v) - target[axis]
	var shifts: bool = by.x or by.y or by.z; var turn := {}; var turning := {}; var moving := {}
	for o: Dictionary in below: moving[o.id] = true
	if target.get("attach") == null and below.size():
		var after := {"x": _of(target, "x") + by.x, "y": _of(target, "y") + by.y, "z": _of(target, "z") + by.z}
		for k: String in TURNS: var v := Rec.num(patch, k); after[k] = El.limit(k, v) if is_finite(v) else _of(target, k)
		turn = motion_between(target, after)
		if turn: for o: Dictionary in _below(objects, id, true): turning[o.id] = true
	var changed := false; var next := []
	for o: Dictionary in objects:
		var up := {}
		if o.id == id: up = _changes(o, patch, by, shifts)
		elif moving.has(o.id) and turning.has(o.id):
			var orbit := carried(o, turn); var e := _angles_near(M4.quat_mul(turn.turn, turn_of(o)), o)
			for axis: String in by: var v := El.limit(axis, orbit[axis]); if v != _of(o, axis): up[axis] = v
			for k: String in TURNS: if e[k] != _of(o, k): up[k] = e[k]
			if o.get("path") != null and shifts: _road(o, by, up)
		elif moving.has(o.id) and shifts:
			var went := {"x": 0.0, "y": 0.0, "z": 0.0}
			for axis: String in by:
				var v := El.limit(axis, o[axis] + by[axis])
				if by[axis] and v != o[axis]: up[axis] = v; went[axis] = v - o[axis]
			if o.get("path") != null and up.size(): up.path = Way.moved(o.path, went.x, went.y, went.z)
		changed = changed or up.size() > 0; next.append(o.merged(up, true) if up.size() else o)
	return next if changed else objects
## A road in the world goes along with a move (never with a turn).
static func _road(o: Dictionary, by: Dictionary, up: Dictionary) -> void: var road: Variant = Way.moved(o.path, by.x, by.y, by.z); if not Rec.same(road, o.path): up.path = road

static func _changes(o: Dictionary, patch: Dictionary, by: Dictionary, shifts: bool) -> Dictionary:
	var up := {}; var kind: String = o.renderer
	for k: String in El.CHANNELS: var v := Rec.num(patch, k); if is_finite(v) and El.limit(k, v) != o.get(k): up[k] = El.limit(k, v)
	for k: String in ["name", "color"]: if Rec.text(patch.get(k)) and patch[k] != o.get(k): up[k] = patch[k]
	if patch.get("hidden") is bool and patch.hidden != (o.get("hidden") == true): up.hidden = patch.hidden
	if is_finite(Rec.num(patch, "opacity")) and opacity(patch) != opacity(o): up.opacity = opacity(patch)
	if patch.has("path"):
		var road: Variant = Way.create(patch.path); if not Rec.same(road, o.get("path")): up.path = road
	elif o.get("path") != null and shifts: _road(o, by, up)
	match kind:
		CARD:
			for k: String in ["assetId", "sourceAssetId", "matteAssetId"]: if Rec.text(patch.get(k)) and patch[k] != o.get(k): up[k] = patch[k]
			var scale := Rec.num(patch, "matteScale"); if is_finite(scale) and clampf(scale, 0.01, 1.0) != o.get("matteScale"): up.matteScale = clampf(scale, 0.01, 1.0)
			var height := _least(Rec.num(patch, "height")); if not is_finite(height): height = o.height
			var aspect := _aspect(Rec.num(patch, "aspect")); if not is_finite(aspect): aspect = o.aspect
			var was := _stretch(Rec.num(o, "stretch")); var wide := Rec.num(patch, "width"); var stretch := _stretch(wide / (height * aspect)) if is_finite(wide) else _stretch(Rec.num(patch, "stretch")) if patch.has("stretch") else was
			if height != o.height or aspect != o.aspect or stretch != was: up.merge({"height": height, "aspect": aspect, "stretch": stretch, "footprint": _card_box(height, aspect, stretch)}, true)
		MODEL:
			if patch.get("clay") is bool and patch.clay != (o.get("clay") == true): up.clay = patch.clay
			if Rec.text(patch.get("assetId")) and patch.assetId != o.get("assetId"): up.assetId = patch.assetId
			var height := _least(Rec.num(patch, "height"))
			if is_finite(height) and height != o.height:
				up.height = height
				if o.height > 0.0: var k: float = height / o.height; up.footprint = {"width": o.footprint.width * k, "depth": o.footprint.depth * k}
		SCULPT:
			if patch.has("recipe"):
				var r := Recipe.normalize(patch.recipe)
				if r.ok and not Rec.same(r.recipe, o.get("recipe")): up.recipe = r.recipe; up.merge(Recipe.standing_box(r.recipe), true)
	for part: Dictionary in [Look.patch(o, patch), Words.patch(o, patch), Look.grasp_patch(o, patch)]: up.merge(part, true)
	return up

static func _with(objects: Array, id: String, change: Dictionary) -> Array: return objects.map(func(o: Dictionary) -> Dictionary: return o.merged(change, true) if o.id == id else o)
## Under another thing, or null for the top. Not under itself or what hangs off it; what hangs on a bone lets go of it.
static func set_parent(objects: Array, id: String, parent: Variant) -> Array:
	var o: Variant = Rec.find(objects, id)
	if o == null or parent != null and (not parent is String or parent == id or Rec.find(objects, parent) == null or _below(objects, id).any(func(d: Dictionary) -> bool: return d.id == parent)): return objects
	var lets_go: bool = parent != null and o.get("attach") != null
	return objects if o.get("parent") == parent and not lets_go else _with(objects, id, {"parent": parent, "attach": null} if lets_go else {"parent": parent})
## On somebody's bone, {characterId, bone} (bone null: the whole body), or null for off. Its numbers are in that frame from then on; turning them over is the caller's.
static func set_attach(objects: Array, id: String, attach: Variant) -> Array:
	var next: Variant = _attach(attach); var o: Variant = Rec.find(objects, id); if next is bool or o == null: return objects
	var now: Variant = o.get("attach"); var has_parent: bool = o.get("parent") != null
	if next == null: return objects if now == null else _with(objects, id, {"attach": null})
	if now != null and not has_parent and now.characterId == next.characterId and Rec.same(now.get("bone"), next.bone): return objects
	return _with(objects, id, {"attach": next, "parent": null} if has_parent else {"attach": next})
## What hung directly off it is at the top then.
static func remove(objects: Array, id: String) -> Array:
	if Rec.index(objects, id) < 0: return objects
	return objects.filter(func(o: Dictionary) -> bool: return o.id != id).map(func(o: Dictionary) -> Dictionary: return o.merged({"parent": null}, true) if o.get("parent") is String and o.parent == id else o)
## The thing put under a new empty that stands where it does: {objects, emptyId}, or {} for one that is not there or hangs on somebody.
static func group(objects: Array, id: String) -> Dictionary:
	var i := Rec.index(objects, id); if i < 0 or objects[i].get("attach") != null: return {}
	var o: Dictionary = objects[i]; var empty := create(EMPTY, objects, {"x": o.x, "z": o.z}); empty.name = _free_name("%s Group" % o.name, objects); empty.y = El.limit("y", _of(o, "y")); empty.parent = o.get("parent")
	return {"objects": objects.slice(0, i) + [empty, o.merged({"parent": empty.id}, true)] + objects.slice(i + 1), "emptyId": empty.id}

# --------------------------------------------------------- pulling by hand ---

const AXES := {"x": ["rotX", "scaleX"], "y": ["rot", "scaleY"], "z": ["rotZ", "scaleZ"]}
static func snap(v: float, step: float) -> float: return JS.parse_number(JS.fixed(JS.round_i(v / step) * step if step > 0.0 else v, 4))
## The patches of a pull that began at `start`: along an axis (m), about one (degrees), a size (factor; axis null: all three), about any axis of the world. step 0: free.
static func translate_patch(start: Dictionary, axis: String, distance: float, step := 0.05) -> Dictionary: return {axis: snap(_of(start, axis) + distance, step)} if AXES.has(axis) and is_finite(distance) else {}
static func rotate_patch(start: Dictionary, axis: String, degrees: float, step := 5.0) -> Dictionary: return {AXES[axis][0]: El.wrap_angle(snap(_of(start, AXES[axis][0]) + degrees, step))} if AXES.has(axis) and is_finite(degrees) else {}
static func scale_patch(start: Dictionary, axis: Variant, factor: float, step := 0.05) -> Dictionary:
	var out := {}; if not is_finite(factor) or factor <= 0.0: return out
	for a: String in AXES: if axis == null or axis is String and axis == a: var k: String = AXES[a][1]; out[k] = El.limit(k, snap(_of(start, k, 1.0) * factor, step))
	return out
static func screen_rotate_patch(start: Dictionary, axis: Variant, degrees: float, step := 5.0) -> Dictionary:
	if axis == null or not is_finite(degrees): return {}
	var e := M4.euler_quat(M4.quat_mul(M4.quat_axis([axis[0], axis[1], axis[2]], snap(degrees, step) * M4.DEG), turn_of(start))); var out := {}
	for i in 3: out[TURNS[i]] = El.wrap_angle(snap(e[i] / M4.DEG, 0.0))
	return out
## Where a new thing lands: on the floor in front of a camera at [x, y, z] looking along `yaw` (radians).
static func in_front(camera: Array, yaw: float, distance := 2.6) -> Dictionary: return {"x": snap(El.limit("x", camera[0] - V64.sn(yaw) * distance), 0.05), "z": snap(El.limit("z", camera[2] - V64.cs(yaw) * distance), 0.05)}

# ------------------------------------------------- size, floor and hiding ---

static func size_of(o: Dictionary) -> Dictionary:
	var f: Dictionary = JS.dict(o.get("footprint")); return {"width": _of(f, "width", 1.0) * _of(o, "scaleX", 1.0), "height": _of(o, "height", 1.0) * _of(o, "scaleY", 1.0), "depth": _of(f, "depth", 1.0) * _of(o, "scaleZ", 1.0)}
## The height feet stand at on it, in its own measure.
static func support_height(o: Variant) -> float:
	if not o is Dictionary: return 0.0
	var e := entry_of(o.get("renderer")); var v: Variant = null
	for d: Array in [[o, "supportY"], [e, "supportY"], [o, "height"], [e, "height"]]: if v == null: v = d[0].get(d[1])
	var n := JS.number(v) if v != null else NAN; return n if is_finite(n) else 0.0
## The box a thing stands in, square to the world: turned by its yaw, as if it did not lean.
static func floor_box(o: Dictionary) -> Dictionary:
	var s := size_of(o); var a := _of(o, "rot") * M4.DEG; var c := absf(V64.cs(a)); var n := absf(V64.sn(a)); var w: float = (s.width * c + s.depth * n) / 2.0; var d: float = (s.width * n + s.depth * c) / 2.0; var x := _of(o, "x"); var z := _of(o, "z"); var y := _of(o, "y")
	return {"minX": x - w, "maxX": x + w, "minZ": z - d, "maxZ": z + d, "baseY": y, "topY": y + s.height}
## Hidden itself, under something hidden, or on somebody hidden.
## objects: the list, or what Travel.by_id made of it: who asks for every thing of a scene makes that once.
static func is_hidden(o: Variant, objects: Variant = [], characters := []) -> bool:
	var by_id: Dictionary = objects if objects is Dictionary else {}; var seen := {}; var now: Variant = o
	if objects is Array: for each: Variant in objects: if JS.field(each, "id") is String: by_id[each.id] = each
	while now is Dictionary:
		if now.get("id") is String:
			if seen.has(now.id): break
			seen[now.id] = true; now = by_id.get(now.id, now)
		if now.get("hidden") is bool and now.hidden: return true
		var who: Variant = JS.field(now.get("attach"), "characterId")
		if Rec.text(who) and characters.any(func(c: Variant) -> bool: return JS.field(c, "id") is String and c.id == who and c.get("hidden") is bool and c.hidden): return true
		now = by_id.get(now.get("parent")) if Rec.text(now.get("parent")) else null
	return false
## {y} where it lands when it falls straight down: on the highest top that is not above its base, or on the floor; {} when it is there already.
static func drop_to_surface(o: Dictionary, others: Array, characters := []) -> Dictionary:
	if is_empty(o): return {}
	var a := floor_box(o); var top := 0.0
	for other: Dictionary in others:
		if is_empty(other) or is_hidden(other, others, characters): continue
		var b := floor_box(other)
		if a.minX >= b.maxX - 1e-4 or b.minX >= a.maxX - 1e-4 or a.minZ >= b.maxZ - 1e-4 or b.minZ >= a.maxZ - 1e-4 or b.topY > a.baseY + 1e-4: continue
		top = maxf(top, b.topY)
	return {} if top == a.baseY else {"y": top}
