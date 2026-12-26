extends RefCounted
## Validation of spec.objects: a hinge {pivot, axis?, channel}, a carry {prop, grab?, release?, at?, along?, visible?, level?, keys?, fall?, grasp?, mass?,
## spring?}, a switch {visible?, level?} (any record, a light too; moves nothing), a follow {follow, offset?, aim?, ...} or a free entry {keys?, fall?, spring?, ...}.
## Ported from CozyClay 3.3.10 src/motion3/compiler/validate-objects.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const Fields := preload("res://addons/godot_clay/motion3/schema/fields.gd")
const Common := preload("res://addons/godot_clay/motion3/compiler/validate_common.gd")
const Refs := preload("res://addons/godot_clay/motion3/refs.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Free := preload("res://addons/godot_clay/motion3/free_motion.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Spring := preload("res://addons/godot_clay/motion3/compiler/spring.gd")
const KEY := "{ f, pos: [x, y, z], rot: [x, y, z, w] } or { f, pos, aim: [x, y, z], roll? }"
const FALL := "{ at, onto?, bounce?, tumble?, v? }"
const SPR := "{ length?, stiffness?, damping? }"
const SPRING_SAYS := {"length": "string or rod length, m", "stiffness": "how fast it swings back, 1/s^2", "damping": "how soon it settles, 1 = no overshoot"}

static var _object := RegEx.create_from_string("(?s)^object:(.+?)(?:\\.(?:center|top|base))?$")
static var _kind := RegEx.create_from_string("^[a-z]+:")

static func _is_quat(q: Variant) -> bool: return q is Array and q.size() == 4 and q.all(JS.is_num) and absf(sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]) - 1.0) <= 0.01
static func _is_dir(v: Variant) -> bool: return JS.is_vec3(v) and V.ln(v) > 1e-9
static func _in(v: Variant, lo: float, hi: float) -> bool: return JS.is_num(v) and v >= lo and v <= hi

## A key's rotation: rot (a unit quaternion) or aim (a world direction for its +Y) with an optional roll and lean, not both.
static func _turn(err: Callable, at: String, k: Dictionary) -> void:
	if k.has("rot") and k.has("aim"): err.call("%s gives both rot and aim; give one: rot [x, y, z, w], or aim [x, y, z] (the world direction its +Y points) with roll" % at); return
	if not k.has("aim"):
		if k.has("roll"): err.call("%s.roll turns the object about aim; give aim [x, y, z] with it, or leave roll out (rot fixes the roll)" % at)
		if k.has("lean"): err.call("%s.lean lets the compiler lean aim; give aim [x, y, z] with it (rot is used exactly)" % at)
		if not _is_quat(k.get("rot")): err.call("%s.rot must be a unit quaternion [x, y, z, w], got %s%s" % [at, JS.got(k, "rot"), "" if k.has("rot") else "; or give aim [x, y, z], the world direction its +Y points"])
		return
	if not _is_dir(k.aim): err.call("%s.aim must be a non-zero world direction [x, y, z] for the object's +Y (a bat: knob to barrel), got %s" % [at, JS.fmt(k.aim)])
	if k.has("roll") and not JS.is_num(k.roll): err.call("%s.roll must be degrees about aim (a number), got %s" % [at, JS.fmt(k.roll)])
	if k.has("lean") and not _in(k.lean, 0, 45): err.call("%s.lean must be the most degrees the compiler may lean aim (0..45), got %s" % [at, JS.fmt(k.lean)])

## objects.<id>.keys: whole frames inside grab..release (free: the whole take), one per frame, a world position and a rotation.
static func _keys(err: Callable, unknown: Callable, at: String, o: Dictionary, frames: int, free := false) -> void:
	if not o.keys is Array: err.call("%s.keys must be an array of %s" % [at, KEY]); return
	var lo: Variant = 0 if free or o.get("grab") == null else o.grab; var hi: Variant = frames - 1 if free or o.get("release") == null else o.release; var seen := {}
	for i in o.keys.size():
		var kat := "%s.keys[%d]" % [at, i]; var k: Variant = o.keys[i]
		if not k is Dictionary: err.call("%s must be %s, got %s" % [kat, KEY, JS.fmt(k)]); continue
		for f: String in k: if not f in Fields.OBJECT_KEY_FIELDS: unknown.call("%s has unknown field \"%s\"%s; a key is %s" % [kat, f, Vocab.did_you_mean(f, Fields.OBJECT_KEY_FIELDS), KEY])
		if not JS.is_int(k.get("f")): err.call("%s.f must be a whole frame, got %s" % [kat, JS.got(k, "f")])
		else:
			var f := JS.num(k.f)
			if (JS.is_num(lo) and k.f < lo) or (JS.is_num(hi) and k.f > hi):
				err.call("%s.f = %s is outside the take (0..%s)" % [kat, f, JS.text(hi)] if free else "%s.f = %s is outside grab..release (%s..%s); keys pose a carried object only while it is in hand (drop its prop to move it on its own, C17)" % [kat, f, JS.text(lo), JS.text(hi)])
			elif seen.has(f): err.call("%s.f = %s: keys[%d] is at that frame already; one key per frame" % [kat, f, seen[f]])
			else: seen[f] = i
		if not JS.is_vec3(k.get("pos")): err.call("%s.pos must be [x, y, z], the world position of the object's base (a group: its root), got %s" % [kat, JS.got(k, "pos")])
		_turn(err, kat, k)

## An object: ref a follow entry may use: one no follow entry moves (else it would follow itself).
static func _still_ref(spec: Dictionary, err: Callable, scene: Variant, at: String, ref: String) -> void:
	var m := _object.search(ref)
	if m == null or scene == null: return
	for p: String in Obj.parts_of(scene, m.get_string(1)):
		for k: String in [p] + scene.objects[p].get("ancestors", []):
			var o: Variant = JS.field(spec.get("objects"), k)
			if not Carried.moves_record(o): continue
			if Carried.is_follow(o): err.call("%s \"%s\": \"%s\" moves with the follow entry objects.%s; a follow entry rides a joint, landmark, prop or anchor point, or an object no follow entry moves" % [at, ref, m.get_string(1), k]); return
			break

## follow: a point ref, offset along the record's own axes, aim "face" | "up" | [x, y, z] | a point ref.
static func _follow(spec: Dictionary, err: Callable, ctx: Dictionary, at: String, o: Dictionary) -> void:
	if Refs.check_ref(spec, err, ctx, at + ".follow", o.follow): _still_ref(spec, err, ctx.scene, at + ".follow", JS.text(o.follow))
	if o.has("offset") and not JS.is_vec3(o.offset): err.call("%s.offset must be [x, y, z], metres along the record's own axes after aim (+Y along aim), got %s" % [at, JS.fmt(o.offset)])
	if not o.has("aim"): return
	var aim: Variant = o.aim
	if aim is Array:
		if not _is_dir(aim): err.call("%s.aim must be a non-zero world direction [x, y, z], got %s" % [at, JS.fmt(aim)])
	elif aim is String and aim in ["face", "up"]: return
	elif not aim is String or _kind.search(aim) == null: err.call("%s.aim must be \"face\", \"up\", a world direction [x, y, z] or a point ref (toward it), where the record's +Y points; got %s" % [at, JS.fmt(aim)])
	elif Refs.check_ref(spec, err, ctx, at + ".aim", aim): _still_ref(spec, err, ctx.scene, at + ".aim", aim)

static func _frame(err: Callable, at: String, o: Dictionary, key: String, frames: int) -> bool:
	if not o.has(key) or (JS.is_int(o[key]) and o[key] >= 0 and o[key] < frames): return true
	err.call("%s.%s must be a whole frame 0..%d, got %s" % [at, key, frames - 1, JS.fmt(o[key])]); return false

## objects.<id>.fall: {at, onto?, bounce?, tumble?, v?} or a list, each on its own frame; a carry falls only out of hand.
static func _falls(err: Callable, unknown: Callable, at: String, o: Dictionary, frames: int, scene: Variant, carry: bool) -> void:
	var list: Array = o.fall if o.fall is Array else [o.fall]; var seen := []
	if list.is_empty(): err.call("%s.fall is an empty list; give %s or a list of them" % [at, FALL])
	for i in list.size():
		var fat := "%s.fall[%d]" % [at, i] if o.fall is Array else at + ".fall"; var fl: Variant = list[i]
		if not fl is Dictionary: err.call("%s must be %s (at: the frame it starts to fall), got %s" % [fat, FALL, JS.fmt(fl)]); continue
		for k: String in fl: if not k in Fields.FALL_FIELDS: unknown.call("%s has unknown field \"%s\"%s; a fall is %s" % [fat, k, Vocab.did_you_mean(k, Fields.FALL_FIELDS), FALL])
		if not fl.has("at"): err.call("%s.at must be the whole frame it starts to fall" % fat)
		elif _frame(err, fat, fl, "at", frames):
			var f := int(fl.at)
			if f in seen: err.call("%s.at = %d: another fall starts on that frame" % [fat, f])
			seen.append(f)
			var g: Variant = o.grab if o.get("grab") != null else 0; var r: Variant = o.get("release")
			if carry and JS.is_num(g) and f >= g and (not o.has("release") or (JS.is_num(r) and f < r)): err.call("%s.at = %d is while it is in hand (grab %s..release %s); a carried object falls before its grab or from its release on" % [fat, f, JS.text(g), JS.text(r) if r != null else "end"])
		if fl.has("onto"): Common.object_ok(err, scene, fat + ".onto", fl.onto, true)
		if fl.has("bounce") and not _in(fl.bounce, 0, 0.6): err.call("%s.bounce must be 0..0.6 (the share of its landing speed it bounces back with; 0 lands dead), got %s" % [fat, JS.fmt(fl.bounce)])
		if fl.has("v") and not ((carry and JS.same(fl.v, "hand")) or JS.is_vec3(fl.v)): err.call("%s.v must be [vx, vy, vz] m/s (the velocity it leaves with)%s, got %s" % [fat, " or \"hand\" (the velocity the hand gives it at the release)" if carry else "", JS.fmt(fl.v)])
		if fl.has("tumble") and not fl.tumble is bool: err.call("%s.tumble must be true (it rolls to rest on a stable face, the default) or false (it drops straight down as it was), got %s" % [fat, JS.fmt(fl.tumble)])

## objects.<id>.spring, each number in its range (a larger stiffness would blow the fixed-step solver up).
static func _spring(err: Callable, unknown: Callable, at: String, o: Dictionary) -> void:
	var sp: Variant = o.spring
	if not sp is Dictionary: err.call("%s.spring must be %s, got %s" % [at, SPR, JS.fmt(sp)]); return
	for k: String in sp: if not k in Fields.SPRING_FIELDS: unknown.call("%s.spring has unknown field \"%s\"%s; a spring is %s" % [at, k, Vocab.did_you_mean(k, Fields.SPRING_FIELDS), SPR])
	for k: String in Fields.SPRING_FIELDS: var r: Array = Spring.RANGE[k]; if sp.has(k) and not _in(sp[k], r[0], r[1]): err.call("%s.spring.%s must be %s..%s (%s), got %s" % [at, k, JS.num(r[0]), JS.num(r[1]), SPRING_SAYS[k], JS.fmt(sp[k])])

static func _prefix(a: String, b: String) -> int:
	var i := 0
	while i < a.length() and i < b.length() and a[i] == b[i]: i += 1
	return i

## A grasp that starts like the given one (4 letters and more: "sphere" -> spherical), else the nearest by edit distance.
static func _grasp_hint(given: Variant) -> String:
	var text := JS.text(given); var best: String = Vocab.CARRY_GRASPS[0]
	if text == "support": return "; support holds a box in both hands: reachGrip each hand onto an object anchor with grasp support"
	for g: String in Vocab.CARRY_GRASPS: if _prefix(g, text) > _prefix(best, text): best = g
	return "; did you mean \"%s\"?" % best if _prefix(best, text) >= 4 else Vocab.did_you_mean(text, Vocab.CARRY_GRASPS)

## visible and level name channels: visible shows the record above 0.5, level scales its light, glow and effect rate.
static func _channels(err: Callable, at: String, o: Dictionary) -> void:
	if o.has("visible") and not (o.visible is String and o.visible != ""): err.call("%s.visible must name a channel (shown above 0.5)" % at)
	if o.has("level") and not (o.level is String and o.level != ""): err.call("%s.level must name a channel (the record's level 0..4: 0 dark, 1 as authored; it scales its light, glow and effect rate)" % at)

static func _carry(spec: Dictionary, err: Callable, at: String, o: Dictionary, opts: Dictionary) -> void:
	if not JS.has_field(spec.get("props"), JS.text(o.prop)): err.call("%s.prop \"%s\" is not in spec.props" % [at, JS.text(o.prop)])
	for f: String in ["at", "along"]: if o.has(f) and not JS.is_vec3(o[f]): err.call("%s.%s must be [d, l, n] along the palm axes, got %s" % [at, f, JS.fmt(o[f])])
	if o.has("grasp") and not (o.grasp is String and o.grasp in Vocab.CARRY_GRASPS): err.call("%s.grasp must be one of %s%s, got %s" % [at, ", ".join(PackedStringArray(Vocab.CARRY_GRASPS)), _grasp_hint(o.grasp), JS.fmt(o.grasp)])
	_channels(err, at, o)
	if _frame(err, at, o, "grab", opts.frames) and _frame(err, at, o, "release", opts.frames) and o.has("grab") and o.has("release") and not o.grab < o.release: err.call("%s: grab (%s) must come before release (%s)" % [at, JS.num(o.grab), JS.num(o.release)])

static func _hinge(err: Callable, at: String, o: Variant) -> void:
	var d := JS.dict(o)
	# (a list where an entry belongs has a field `keys` in JavaScript)
	if d.has("keys") or d.has("fall") or o is Array: err.call("%s: a hinge turns by its channel \"%s\", keyed in spec.keys; keys and fall move an object with no pivot, axis or channel (C17), or a carried one (prop)" % [at, JS.said(d, "channel")])
	if not JS.is_vec3(d.get("pivot")): err.call("%s.pivot must be [x, y, z] (world hinge point), got %s" % [at, JS.got(d, "pivot")])
	if d.has("axis") and not _is_dir(d.axis): err.call("%s.axis must be a non-zero [x, y, z], got %s" % [at, JS.fmt(d.axis)])
	if not (d.get("channel") is String and d.channel != ""): err.call("%s.channel must name the angle channel (degrees)" % at)

static func validate_objects(spec: Dictionary, err: Callable, opts: Dictionary) -> void:
	var all := JS.dict(spec.get("objects")); var scene: Variant = opts.scene; var frames: int = opts.frames; var unknown: Callable = opts.unknown
	for id: String in all:
		var at := "objects." + id; var o: Variant = all[id]; var d := JS.dict(o); var kind := "carry" if d.has("prop") else "follow" if Carried.is_follow(o) else "free" if Free.is_free(o) else "switch" if Carried.is_switch(o) else "hinge"; var fields: Array = Fields.OBJECT_FIELDS[kind]
		# a switch and a follow take any record (a light, an effect); the others a body or a group
		if not kind in ["switch", "follow"] or scene == null or not scene.get("others", {}).has(id): Common.object_ok(err, scene, at, id, true)
		if kind == "hinge" and d.has("spring"): err.call("%s.spring: spring is not for hinged objects; a hinge turns only by its channel (give spring to a carry or a free entry)" % at)
		for f: String in d: if not f in fields and not (kind == "hinge" and f in ["keys", "fall", "spring"]): unknown.call("%s (%s) has unknown field \"%s\"%s; fields: %s" % [at, kind, f, Vocab.did_you_mean(f, fields), ", ".join(PackedStringArray(fields))])
		if d.has("mass") and not _in(d.mass, 0.01, 60): err.call("%s.mass must be kg in 0.01..60, got %s" % [at, JS.fmt(d.mass)])
		match kind:
			"follow": _follow(spec, err, {"sk": opts.sk, "scene": scene}, at, o); _channels(err, at, o)
			"switch":
				if not d.has("visible") and not d.has("level"): err.call("%s needs visible or level (a channel): a switch shows, hides or dims \"%s\" without moving it; a carry needs prop, a hinge pivot and channel" % [at, id])
				_channels(err, at, o)
			"hinge": _hinge(err, at, o)
			"carry", "free":
				if kind == "carry": _carry(spec, err, at, o, opts)
				if o.has("keys"): _keys(err, unknown, at, o, frames, kind == "free")
				if o.has("fall"): _falls(err, unknown, at, o, frames, scene, kind == "carry")
				if o.has("spring"): _spring(err, unknown, at, o)
				if kind == "free": _channels(err, at, o)
