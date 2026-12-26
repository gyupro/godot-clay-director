extends RefCounted
## Bind skeletons of the bodies a take can be compiled for: the shipped rigs, the same at another size, and rigs registered at run time (an adapted
## skeleton: adapt.gd). A skeleton keeps caches that are not for several threads: skeleton_for answers a shared one, new_skeleton one of its own.
## Ported from CozyClay 3.3.10 src/motion3/rigs/index.js and posted.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const Adapt := preload("res://addons/godot_clay/motion3/rigs/adapt.gd")
const Pose := preload("res://addons/godot_clay/motion3/rigs/adapt_pose.gd")
const AdaptBody := preload("res://addons/godot_clay/motion3/rigs/adapt_body.gd")
const DIR := "res://addons/godot_clay/motion3/rigs/"
const BUILT_IN := ["x-bot-tpose", "y-bot-tpose"]

static var _rigs := {}; static var _cache := {}; static var _fits := {}; static var _posted := {}; static var _lock := Mutex.new()

static func is_shipped(model: Variant) -> bool: return model is String and model in BUILT_IN

## The rig JSON of a model, or null for a body motion3 cannot drive.
static func rig_of(model: String) -> Variant:
	_lock.lock()
	if not _rigs.has(model) and model in BUILT_IN: _rigs[model] = JS.load_file(DIR + model + ".json")
	var rig: Variant = _rigs.get(model); _lock.unlock(); return rig

## The collision body's fit of a registered rig: the X Bot's refitted to its bones, made once.
static func _fit_of(model: String) -> Variant:
	_lock.lock()
	if not _fits.has(model): _fits[model] = AdaptBody.refit(model, Pose.Ref.new(_rigs[model]), Adapt.ref_pose(), Body.file_fit("x-bot-tpose"))
	var fit: Variant = _fits[model]; _lock.unlock(); return fit

## A skeleton of a model with caches of its own, or null.
static func new_skeleton(model: String) -> Sk:
	var rig: Variant = rig_of(model)
	if rig == null: return null
	var sk := Sk.new(rig)
	# a rig without toe, finger and head-top joints gets no collision body: the X Bot's fit is a grid per X Bot bone
	var bare := sk.markers > 0      # not sk itself: a function kept in sk that holds sk is never freed
	if not is_shipped(model): sk.cache.body_make = func() -> Variant: return null if bare else _fit_of(model)
	return sk

static func skeleton_for(model: String) -> Sk:
	if not _cache.has(model): var sk := new_skeleton(model); if sk != null: _cache[model] = sk
	return _cache.get(model)

## A rig's id at `size` times its own, and that rig: every length times size, the landmarks and the proportions the compiler reads too. null when unknown.
static func sized_rig(model: String, size: float) -> Variant:
	var rig: Variant = rig_of(model)
	if rig == null: return null
	var s := func(p: Array) -> Array: return V.scale(p, size)
	var id := "%s@%s" % [model, JS.num(JS.round_to(size, 6))]; var l: Dictionary = rig.landmarks; var was := JS.dict(l.get("scale")); var sole := JS.dict(l.get("sole")); var scale := {}
	for part: String in ["foot", "hand", "arm", "hips", "girth"]: scale[part] = was.get(part, 1.0) * size
	var marks := l.merged({"mouth": s.call(l.mouth), "headEllipsoid": {"centre": s.call(l.headEllipsoid.centre), "radii": s.call(l.headEllipsoid.radii)}, "sole": sole.merged({"ball": sole.get("ball", 0.0) * size, "tip": sole.get("tip", 0.0) * size}, true), "scale": scale}, true)
	for k: String in ["headJoint", "headTop"]: if l.get(k): marks[k] = s.call(l[k])
	if sole.get("heel"): marks.sole.heel = [sole.heel[0] * size, sole.heel[1] * size]
	var out: Dictionary = rig.merged({"model": id, "bones": rig.bones.map(func(b: Dictionary) -> Dictionary: return b.merged({"localPos": s.call(b.localPos), "worldPos": s.call(b.worldPos)}, true)), "landmarks": marks}, true)
	if rig.get("tips"):
		var tips := {}
		for k: String in rig.tips: tips[k] = s.call(rig.tips[k]) if rig.tips[k] is Array else rig.tips[k]
		out.tips = tips
	return {"id": id, "rig": out}

## Makes rig JSON `rig` (adapt_rig's rig) character model `id`: "" or why not. Registering an id again replaces the rig, its skeleton and its body.
static func register_rig(id: Variant, rig: Variant) -> String:
	if not id is String or id == "": return "registerRig: id must be a non-empty string"
	if is_shipped(id): return "registerRig: \"%s\" is a shipped rig (%s); register the adapted rig under an id of its own" % [id, ", ".join(PackedStringArray(BUILT_IN))]
	if not rig is Dictionary or not rig.get("bones") is Array or not rig.get("landmarks"): return "registerRig: rig \"%s\" needs bones and landmarks (x-bot-tpose.json's shape)" % id
	_lock.lock(); _rigs[id] = rig.merged({"model": id}, true); _cache.erase(id); _fits.erase(id); _lock.unlock(); return ""

## register_rig unless this same JSON is that model already, so its skeleton, plans and body stay cached. "" or why not.
static func ensure_rig(model: String, rig: Variant) -> String:
	if is_shipped(model): return "%s is a built-in rig: its character carries no rig" % model
	var key := JSON.stringify(rig).hash()
	if _posted.get(model) == key: return ""
	_posted.erase(model); var bad := register_rig(model, rig)
	if bad == "": _posted[model] = key
	return bad

## Whether a body `size` times its rig's own is the rig's own body.
static func own_size(size: float) -> bool: return not size > 0.0 or absf(size - 1.0) <= 1e-6

## The model id a body `size` times `model`'s own compiles on (itself at its own size), its rig registered; "" for a body motion3 cannot drive.
static func model_at(model: String, size := 1.0) -> String:
	if own_size(size): return model if rig_of(model) != null else ""
	var sized: Variant = sized_rig(model, size)
	return sized.id if sized != null and ensure_rig(sized.id, sized.rig) == "" else ""
static func skeleton_at(model: String, size := 1.0) -> Sk: var id := model_at(model, size); return skeleton_for(id) if id != "" else null

## The skeleton a take plays on, or null. A body of another size is known only where it was made: for a take read from a file it is made again
## here, from the model and the size the take names as its source.
static func skeleton_of(take: Dictionary) -> Sk:
	var id := str(take.get("rig", "")); var sk := skeleton_for(id); var from: Variant = take.get("source")
	if sk != null or not from is Dictionary or not from.get("model") is String or not JS.is_num(from.get("size")): return sk
	return skeleton_for(id) if model_at(from.model, float(from.size)) == id else null
