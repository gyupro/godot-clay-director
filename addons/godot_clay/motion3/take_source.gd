extends RefCounted
## The motions of a CozyClay project file (or scene), opened here. Such a file keeps no baked bones but what they were made from: the spec, where the character
## stood, the scene as the compiler saw it (motionTake), the hand fixes merged in (baked) and the timing edit (edit); or a raw track (raw_track.gd).
## Compiling is deterministic, so compiling that again gives the same bones.
##   open(path) / in_document(json)   [{id, name, source, rig?, fixes?}]: every character with a motion, wherever it is in the file
##   load_source(source, rig?)        {take, motion?, qa?} or {error}: the take as the project plays it. rig: an imported character's own skeleton (adaptedRig)
##   fixes_of(fixes, frames)          the hand fixes that are not merged into the take yet, as a layer for posing/ik_keys.gd evaluate (with `pins`), or null
##   normalize(value)                 a saved source checked, null when it is none
## Ported from CozyClay 3.3.10 src/domains/motion/take-source.js, domains/motion.js materialize and scenes.js normalizeIkEdits (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Pipeline := preload("res://addons/godot_clay/motion3/pipeline.gd")
const Take := preload("res://addons/godot_clay/motion3/take.gd")
const TakeEdit := preload("res://addons/godot_clay/motion3/take_edit.gd")
const TakeBaked := preload("res://addons/godot_clay/motion3/take_baked.gd")
const IkKeys := preload("res://addons/godot_clay/motion3/posing/ik_keys.gd")
const Raw := preload("res://addons/godot_clay/motion3/raw_track.gd")
const SPEC_SCHEMA := "cozyclay.motion-spec.v1"

static func _person(p: Variant) -> bool: return p is Dictionary and p.get("names") is Array and p.get("P") is Array and JS.is_num(p.get("frames")) and p.P.size() == p.frames * p.names.size() * 3

static func normalize(v: Variant) -> Variant:
	if not v is Dictionary or not JS.same(v.get("schema"), Take.SCHEMA) or not v.get("rig") is String: return null
	var spec: Variant = v.get("spec"); var at: Variant = v.get("placement"); if not spec is Dictionary or not JS.same(spec.get("schema"), SPEC_SCHEMA) or not JS.is_num(spec.get("frames")): return null
	if not at is Dictionary or not JS.is_vec3(at.get("position")) or not JS.is_num(at.get("yaw")): return null
	var from := JS.dict(v.get("scene")); var scene := {"objects": JS.dict(from.get("objects"))}; if from.get("others") is Dictionary: scene.others = from.others
	if from.get("people") is Dictionary and from.people.values().all(_person): scene.people = from.people
	var out := {"schema": Take.SCHEMA, "rig": v.rig, "spec": spec}
	if not spec.get("raw") and JS.is_num(v.get("scale")) and not Rigs.own_size(v.scale): out.scale = v.scale
	out.merge({"placement": {"position": at.position, "yaw": at.yaw}, "scene": scene}); if v.get("takeId") is String and v.takeId != "": out.takeId = v.takeId
	var edit := TakeEdit.normalize(v.get("edit"), int(spec.frames)); var baked := TakeBaked.normalize(v.get("baked")); if edit.size(): out.edit = edit
	if baked.size(): out.baked = baked
	return out.duplicate(true)

## Leniently: a field a later, stricter validator does not know never blocks loading a saved take.
static func load_source(value: Variant, rig: Variant = null) -> Dictionary:
	var s: Variant = normalize(value); if s == null: return {"error": "not a saved motion (motionTake) of CozyClay 3"}
	if rig != null: var bad := Rigs.ensure_rig(s.rig, rig); if bad != "": return {"error": bad}
	var raw: Variant = s.spec.get("raw"); var size: float = s.get("scale", 1.0); var out := {}
	if raw:
		size = raw.scale if raw is Dictionary and JS.is_num(raw.get("scale")) and raw.scale > 0 else 1.0; var own := Rigs.skeleton_for(s.rig); if own == null: return {"error": "no rig \"%s\"" % s.rig}
		var track := Raw.decode(raw, own); if track.has("error"): return track
		out.take = Raw.placed(track, s.placement); out.take.erase("scale")
		# here a take is in the metres of the body it is for, on that body's rig
		if size != 1.0: var id := Rigs.model_at(s.rig, size); out.take.rig = id; for i in out.take.hips.size(): out.take.hips[i] *= size
	else:
		var sk := Rigs.skeleton_at(s.rig, size); if sk == null: return {"error": "no rig \"%s\"" % s.rig}
		var spec: Dictionary = s.spec.duplicate(); if not spec.has("fps"): spec.fps = 24
		var r := Pipeline.compile_spec(spec, sk, Scene.from_json(s.scene), {"lenient": true}); if r.has("error"): return r
		out = {"motion": r.motion, "qa": r.qa, "spec": r.spec, "timeline": r.timeline, "take": Take.bake(r.motion, s.placement)}
	out.take.label = str(s.spec.get("label", "")); out.take.source = {"spec": s.spec, "model": s.rig, "size": size}
	for k: String in ["edit", "baked"]: if s.has(k): out.take[k] = s[k]
	# merged hand fixes first (they name the source's frames), then the timing edit; the hips of a fix are the rig's own size
	if size != 1.0 and out.take.has("baked"): for p: Dictionary in out.take.baked: if p.has("hips"): p.hips = p.hips.map(func(x: float) -> float: return x * size)
	out.take = TakeEdit.render(TakeBaked.apply(out.take)); return out

static func fixes_of(v: Variant, frames := 1 << 40) -> Variant:
	var out := IkKeys.layer(); var keys := {}
	for row: Variant in JS.list(JS.field(v, "keys")): if row is Dictionary and JS.is_num(row.get("frame")) and row.get("tracks") is Dictionary: keys[int(row.frame)] = IkKeys.from_json(row.tracks)
	out.keys = IkKeys.bands_to_keys(keys, frames - 1); out.pins = JS.list(JS.field(v, "pins")).filter(func(p: Variant) -> bool: return p is Dictionary and p.get("id") is String)
	for f: int in out.keys: for track: String in out.keys[f]: IkKeys.touch(out, track)
	return out if out.keys.size() or out.pins.size() else null

static func in_document(v: Variant, out := []) -> Array:
	if v is Array: for x: Variant in v: in_document(x, out)
	if not v is Dictionary: return out
	if v.get("motionTake") is Dictionary:
		var found := {"id": str(v.get("id", "")), "name": str(v.get("name", v.get("subject", ""))), "source": v.motionTake}; if v.get("adaptedRig") is Dictionary: found.rig = v.adaptedRig
		if v.get("ikEdits") is Dictionary: found.fixes = v.ikEdits
		out.append(found); return out
	for k: Variant in v: in_document(v[k], out)
	return out
static func open(path: String) -> Array: return in_document(JS.load_file(path))
