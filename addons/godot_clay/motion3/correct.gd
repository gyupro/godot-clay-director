extends RefCounted
## Slips in a sent spec that have one reading, fixed before the spec is stored, each named in `notes` ("corrected: ..."). A name is corrected only when
## exactly one known name matches it once case, "_", "-" and spaces are ignored (spinePitch -> spine_pitch), when it is a plural or a singular of one, or
## by the short alias lists below, and the right name is not there already; anything with two readings stays for the validator to refuse. A generator that
## heads for a point becomes a walkTo use entry; objects.<id> {free: {...}} becomes the record itself; a walkTo with to and steps gets the stride, or the
## step count and cadence, that ends the steps at to in a natural gait, or is refused with what the walk would do and needs.
## Ported from CozyClay 3.3.10 src/motion3/correct.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const Fields := preload("res://addons/godot_clay/motion3/schema/fields.gd")
const Info := preload("res://addons/godot_clay/motion3/skills/info.gd")
const Skills := preload("res://addons/godot_clay/motion3/skills/index.gd")
const UseShape := preload("res://addons/godot_clay/motion3/use_shape.gd")
const Validate := preload("res://addons/godot_clay/motion3/compiler/validate.gd")
const CHANNEL_ALIASES := {"arm_swing": "aswing", "armswing": "aswing", "elbow_bend": "abend", "arm_bend": "abend", "wrist_twist": "wtwist", "wrist_flex": "wflex",
	"foot_yaw": "fyaw", "foot_pitch": "fpitch", "arm_weight": "armw", "ik_weight": "armw", "hips": "root", "pelvis": "root", "finger": "fingers", "hand_pole": "elbow", "knee_pole": "knee"}
const OBJECT_KEY_ALIASES := {"position": "pos", "rotation": "rot", "quat": "rot", "quaternion": "rot", "frame": "f"}
const ANCHOR_ALIASES := {"pos": "p", "position": "p", "point": "p", "id": "object", "joint": "bone"}
const USE_ALIASES := {"frame": "f0", "f": "f0"}
const WRAPS := ["free", "carry", "hinge", "follow", "switch"]

static var _sides := [[RegEx.create_from_string("[_-]?(left|Left|LEFT)$"), "_l"], [RegEx.create_from_string("[_-]?(right|Right|RIGHT)$"), "_r"], [RegEx.create_from_string("[_-]?L$"), "_l"], [RegEx.create_from_string("[_-]?R$"), "_r"]]

## left / right / L / R at the end read as _l / _r.
static func _sided(name: String) -> String:
	for r: Array in _sides: name = r[0].sub(name, r[1])
	return name
static func _alias(aliases: Dictionary, name: String) -> String: return aliases[name] if aliases.has(name) else aliases.get(JS.squash(name), "")

## The one name of `names` that `name` stands for, or "": alias, case and separators, plural or singular.
static func name_for(name: String, names: Array, aliases := {}) -> String:
	if name in names: return name
	var alias := _alias(aliases, name); var flat := JS.squash(name); var hits := []
	if alias != "" and alias in names: return alias
	for n: String in names: if (JS.squash(n) == flat or n == name + "s" or n + "s" == name) and not n in hits: hits.append(n)
	return hits[0] if hits.size() == 1 else ""

static func _rekey(d: Dictionary, from: String, to: String) -> Dictionary:
	var out := {}
	for k: Variant in d: out[to if k is String and k == from else k] = d[k]
	return out

## obj with each unknown field that stands for exactly one free known field renamed; one note per rename.
static func _rename(obj: Variant, fields: Array, at: String, notes: Array, aliases := {}) -> Variant:
	if not obj is Dictionary: return obj
	var out: Dictionary = obj
	for f: String in obj:
		var to := "" if f in fields else name_for(f, fields, aliases)
		if to != "" and not out.has(to): out = _rekey(out, f, to); notes.append("corrected: %s.%s -> %s.%s" % [at, f, at, to])
	return out

static func _rename_list(list: Variant, fields: Array, at: String, notes: Array, aliases := {}) -> Variant:
	return range(list.size()).map(func(i: int) -> Variant: return _rename(list[i], fields, "%s[%d]" % [at, i], notes, aliases)) if list is Array else list

## A generator that is a walkTo: it heads for a point, plans to arrive, turns to one heading, or says so.
static func _is_walk_to(g: Variant) -> bool: return g is Dictionary and (g.has("to") or g.has("arrive") or JS.is_num(g.get("heading")) or name_for(JS.said(g, "type"), ["walkTo"]) != "")

static func _move_generators(spec: Dictionary, notes: Array) -> Dictionary:
	var all := JS.list(spec.get("generators"))
	if not all.any(_is_walk_to): return spec
	var use := JS.list(spec.get("use")).duplicate(); var kept := []; var out := spec.duplicate()
	for i in all.size():
		var g: Variant = all[i]
		if not _is_walk_to(g): kept.append(g); continue
		var args: Dictionary = g.duplicate(); var row := {"skill": "walkTo"}; args.erase("type"); args.erase("f0"); var j := use.size()
		if g.has("f0"): row.f0 = g.f0
		if JS.is_num(g.get("f0")): for n in use.size(): if JS.is_num(JS.field(use[n], "f0")) and use[n].f0 > g.f0: j = n; break
		row.args = args; use.insert(j, row)
		var why := "to" if g.has("to") else "arrive" if g.has("arrive") else "a single heading" if JS.is_num(g.get("heading")) else "type \"%s\"" % JS.said(g, "type")
		notes.append("corrected: generators[%d] (a walk with %s) -> use[%d] walkTo { %s }: a generator walks by steps and [h0, h1]; walkTo is the walk that heads for a point" % [i, why, j, ", ".join(PackedStringArray(args.keys()))])
	out.erase("generators")
	if kept.size(): out.generators = kept
	out.erase("use"); out.use = use; return out

static func _use_args(out: Dictionary, given: Dictionary, info: Dictionary, i: int, notes: Array) -> Dictionary:
	var known: Array = info.args.keys(); var at := "use[%d]" % i; var args: Dictionary = _rename(given, known, at + ".args", notes)
	# an enum arg written another way: "left" -> "l", "Back" -> "back"
	for a: String in args.keys():
		var choices: Variant = info.args[a].get("enum") if info.args.has(a) else null; var v: Variant = args[a]; var to := name_for(v, choices, {"left": "l", "right": "r"}) if choices != null and v is String and not v in choices else ""
		if to != "": args = args.merged({a: to}, true); notes.append("corrected: %s.args.%s \"%s\" -> \"%s\"" % [at, a, v, to])
	if args.has("f0") and not "f0" in known and not out.has("f0"): out = out.merged({"f0": args.f0}); args = args.duplicate(); args.erase("f0"); notes.append("corrected: %s.args.f0 -> %s.f0" % [at, at])
	# an arg of the skill written beside args goes into args
	for f: String in out.keys():
		var a := "" if f in Fields.USE_FIELDS else name_for(f, known)
		if a == "" or args.has(a): continue
		args = args.merged({a: out[f]}); out = out.duplicate(); out.erase(f); notes.append("corrected: %s.%s -> %s.args.%s" % [at, f, at, a])
	# an anchor a skill defines (reachGrip define) is an anchor like any other
	var def: Variant = args.get("define"); var kind: Variant = JS.field(def, "kind")
	if kind is String and Fields.ANCHOR_FIELDS.has(kind):
		var fixed: Dictionary = _rename(def, ["kind"] + Fields.ANCHOR_FIELDS[kind], at + ".args.define", notes, ANCHOR_ALIASES)
		if not is_same(fixed, def): args = args.merged({"define": fixed}, true)
	return out if is_same(args, given) else out.merged({"args": args}, true)

static func _use(u: Variant, i: int, notes: Array) -> Variant:
	if not u is Dictionary: return u
	var out: Dictionary = u; var sent := JS.said(u, "skill"); var skill := name_for(sent, Skills.SKILL_NAMES)
	if skill != "" and (skill != sent or not u.get("skill") is String): out = out.merged({"skill": skill}, true); notes.append("corrected: use[%d].skill \"%s\" -> \"%s\"" % [i, sent, skill])
	if skill == "": return out
	if out.get("args", {}) is Dictionary: out = _use_args(out, out.get("args", {}), Info.SKILLS[skill], i, notes)
	return _rename(out, Fields.USE_FIELDS, "use[%d]" % i, notes, USE_ALIASES)

static func _channel_for(ch: String, known: Array) -> String:
	var s := _sided(ch); var side := s.right(2) if Vocab.is_sided(s) else ""; var alias := _alias(CHANNEL_ALIASES, s.left(-2) if side != "" else s)
	return alias + side if alias != "" and alias + side in known else name_for(s, known)

static func _key(key: Variant, i: int, known: Array, notes: Array) -> Variant:
	if not key is Dictionary or not key.get("set") is Dictionary: return key
	var set_: Dictionary = key.set; var step: Variant = key.get("step"); var at := "keys[%d] (f%s)" % [i, JS.said(key, "f")]
	for ch: String in key.set:
		if ch in known or ch.ends_with("_vis") or ch.begins_with("w_"): continue
		var to := _channel_for(ch, known)
		if to == "" or set_.has(to): continue
		set_ = _rekey(set_, ch, to); notes.append("corrected: %s channel \"%s\" -> \"%s\"" % [at, ch, to])
		if step is Array: step = step.map(func(s: Variant) -> Variant: return to if s is String and s == ch else s)
	for ch: String in Vocab.MAP_CHANNELS:
		if not set_.get(ch) is Dictionary: continue
		var fixed: Dictionary = _rename(set_[ch], Vocab.FINGER_PRESETS, "%s %s" % [at, ch], notes)
		if not is_same(fixed, set_[ch]): set_ = set_.merged({ch: fixed}, true)
	if is_same(set_, key.set): return key
	return key.merged({"set": set_, "step": step} if step else {"set": set_}, true)

## objects.<id> {free: {keys}} -> {keys}: a kind name used as a wrapper around the record's own fields.
static func _unwrap(id: String, o: Dictionary, notes: Array) -> Dictionary:
	var held := o.keys().filter(func(k: Variant) -> bool: return k in WRAPS and o[k] is Dictionary)
	if held.size() != 1: return o
	var inner: Dictionary = o[held[0]]; var rest := o.duplicate(); rest.erase(held[0])
	if inner.keys().any(func(k: Variant) -> bool: return rest.has(k)): return o
	var said := ", ".join(PackedStringArray(inner.keys())); notes.append("corrected: objects.%s.%s { %s } -> objects.%s { %s }: an entry's kind is read from its fields, not named" % [id, held[0], said, id, said])
	return rest.merged(inner)

static func _object(id: String, o: Variant, notes: Array) -> Variant:
	if not o is Dictionary: return o
	var at := "objects." + id; var all := []
	for list: Array in Fields.OBJECT_FIELDS.values(): for f: String in list: if not f in all: all.append(f)
	var out: Dictionary = _rename(_unwrap(id, o, notes), all, at, notes)
	if out.get("keys") is Array: out = out.merged({"keys": _rename_list(out["keys"], Fields.OBJECT_KEY_FIELDS, at + ".keys", notes, OBJECT_KEY_ALIASES)}, true)
	if out.get("fall") is Dictionary: out = out.merged({"fall": _rename(out.fall, Fields.FALL_FIELDS, at + ".fall", notes)}, true)
	elif out.get("fall") is Array: out = out.merged({"fall": _rename_list(out.fall, Fields.FALL_FIELDS, at + ".fall", notes)}, true)
	return out

## The spec with every correction above (spec itself when none applied); notes gets one line per correction.
static func correct_spec(spec: Variant, notes: Array) -> Variant:
	if not spec is Dictionary: return spec
	var before := notes.size(); var s: Dictionary = _rename(spec, Fields.SPEC_FIELDS + ["probes"], "spec", notes)
	s = _move_generators(UseShape.shape_use(s, notes), notes)
	if s.get("use") is Array: var use: Array = s.use; s = s.merged({"use": range(use.size()).map(func(i: int) -> Variant: return _use(use[i], i, notes))}, true)
	if s.get("anchors") is Dictionary:
		var anchors := {}
		for name: String in s.anchors: var a: Variant = s.anchors[name]; var kind: Variant = JS.field(a, "kind"); anchors[name] = _rename(a, ["kind"] + Fields.ANCHOR_FIELDS[kind], "anchors." + name, notes, ANCHOR_ALIASES) if kind is String and Fields.ANCHOR_FIELDS.has(kind) else a
		s = s.merged({"anchors": anchors}, true)
	if s.get("keys") is Array:
		var known: Array = Vocab.VEC_CHANNELS + Vocab.NUM_CHANNELS + Vocab.MAP_CHANNELS + Validate.custom_channels(s); var keys: Array = s["keys"]
		s = s.merged({"keys": range(keys.size()).map(func(i: int) -> Variant: return _key(keys[i], i, known, notes))}, true)
	if s.get("objects") is Dictionary:
		var objects := {}
		for id: String in s.objects: objects[id] = _object(id, s.objects[id], notes)
		s = s.merged({"objects": objects}, true)
	if s.get("goals") is Array: s = s.merged({"goals": _rename_list(s.goals, Fields.GOAL_FIELDS, "goals", notes)}, true)
	if s.get("fits") is Array: s = s.merged({"fits": _rename_list(s.fits, Fields.FIT_FIELDS, "fits", notes)}, true)
	if s.get("checks") is Dictionary:
		var checks := {}
		for name: String in s.checks: checks[name] = _rename_list(s.checks[name], Fields.CHECK_ENTRY_FIELDS[name], "checks." + name, notes) if Fields.CHECK_ENTRY_FIELDS.has(name) else s.checks[name]
		s = s.merged({"checks": checks}, true)
	return s if notes.size() > before else spec

## One expansion that fits its walks: {used, fit}, or null when the spec does not expand. no_stop: the walks that keep their `to`.
static func _fitted(spec: Dictionary, ctx: Dictionary, busy: Array, no_stop: Dictionary) -> Variant:
	var fit := {"refusals": [], "stretch": spec.get("frames") is String and spec.frames == "auto", "busy": busy, "last": spec.frames - 1.0 if JS.is_num(spec.get("frames")) else INF, "no_stop": no_stop, "stopped": {}}
	var r := Skills.expand_use(spec.merged({"frames": 20000}, true), {"sk": ctx.sk, "scene": ctx.scene, "fit": fit, "auto": true}); return null if r.has("error") else {"used": r.used, "fit": fit}

## spec with each walkTo's fitted args written into its use entry, so the stored spec walks where it says and compiles the same again; refusals gets one
## line per walk that cannot be fitted. A spec that does not expand is left as it is.
static func fit_walks(spec: Variant, ctx: Dictionary, notes: Array, refusals: Array) -> Variant:
	if not spec is Dictionary or not spec.get("use") is Array or not spec.use.any(func(u: Variant) -> bool: return u is Dictionary and JS.same(u.get("skill"), "walkTo") and JS.field(u.get("args"), "to") != null): return spec
	# a walk may end later only in a frames "auto" spec with nothing after it, else into frames nothing uses: busy lists the frames of the object keys, grabs and releases
	var busy := []
	for o: Variant in JS.dict(spec.get("objects")).values(): if o is Dictionary: for f: Variant in [o.get("grab"), o.get("release")] + JS.list(o.get("keys")).map(func(k: Variant) -> Variant: return JS.field(k, "f")): if JS.is_num(f): busy.append(f)
	# a walk stopped before a body moves where the next one starts: a stop is kept only while the spec has no more refusals than with every walk on its to
	var run: Variant = _fitted(spec, ctx, busy, {})
	if run == null: return spec
	if run.fit.stopped.size():
		var off: Dictionary = run.fit.stopped.duplicate(); var onto: Variant = _fitted(spec, ctx, busy, off)
		if onto != null and onto.fit.refusals.size() < run.fit.refusals.size():
			var stops: Array = run.fit.stopped.keys(); stops.sort()
			for i: int in stops:
				off.erase(i); var t: Variant = _fitted(spec, ctx, busy, off)
				if t == null or t.fit.refusals.size() > onto.fit.refusals.size(): off[i] = true
			run = _fitted(spec, ctx, busy, off)
			if run == null: run = onto
	refusals.append_array(run.fit.refusals); var used: Array = run.used
	if not used.any(func(u: Dictionary) -> bool: return u.has("adjust")): return spec
	for u: Dictionary in used: if u.has("adjust"): notes.append("corrected: " + u.adjust.note)
	return spec.merged({"use": range(spec.use.size()).map(func(i: int) -> Variant: return spec.use[i].merged({"args": spec.use[i].get("args", {}).merged(used[i].adjust.args, true)}, true) if i < used.size() and used[i].has("adjust") else spec.use[i])}, true)

## The spec as it is stored and compiled. ctx: {sk, scene}.
static func prepare_spec(spec: Variant, ctx: Dictionary, notes: Array, refusals: Array) -> Variant: return fit_walks(correct_spec(spec, notes), ctx, notes, refusals)
