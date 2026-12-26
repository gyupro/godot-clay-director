extends RefCounted
## Skill library: parameterised spec builders called with spec.use instead of writing every key. use: [{skill, args, f0}] expands, in order, into keys,
## anchors, props, fits, objects, checks and channels before the compile; each skill reads the pose the earlier keys leave at its f0. The spec's own
## keys come after the skill keys (they win on the same frame), and its own anchors, props and fits replace a skill's of the same name.
## Ported from CozyClay 3.3.10 src/motion3/skills/index.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const Fields := preload("res://addons/godot_clay/motion3/schema/fields.gd")
const Walk := preload("res://addons/godot_clay/motion3/compiler/walk.gd")
const Fix := preload("res://addons/godot_clay/motion3/fix/index.gd")
const Info := preload("res://addons/godot_clay/motion3/skills/info.gd")
const UseShape := preload("res://addons/godot_clay/motion3/use_shape.gd")
const Basic := preload("res://addons/godot_clay/motion3/skills/basic.gd")
const Car := preload("res://addons/godot_clay/motion3/skills/car.gd")
const Smoke := preload("res://addons/godot_clay/motion3/skills/smoke.gd")
const Flip := preload("res://addons/godot_clay/motion3/skills/flip.gd")
const Hit := preload("res://addons/godot_clay/motion3/skills/hit.gd")
const Throw := preload("res://addons/godot_clay/motion3/skills/throw.gd")
const Catch := preload("res://addons/godot_clay/motion3/skills/catch.gd")
const SKILL_NAMES := ["standIdle", "sitInSeat", "exitCar", "walkTo", "reachGrip", "smokeCigarette", "flip", "hitReaction", "throwObject", "catchObject"]

static func _run(skill: String, ctx: Dictionary) -> Dictionary:
	match skill:
		"standIdle": return Basic.stand_idle(ctx)
		"sitInSeat": return Car.sit_in_seat(ctx)
		"exitCar": return Car.exit_car(ctx)
		"walkTo": return Basic.walk_to(ctx)
		"reachGrip": return Basic.reach_grip(ctx)
		"smokeCigarette": return Smoke.smoke_cigarette(ctx)
		"flip": return Flip.flip(ctx)
		"hitReaction": return Hit.hit_reaction(ctx)
		"throwObject": return Throw.throw_object(ctx)
	return Catch.catch_object(ctx)

static func _bad(msg: String) -> Dictionary: return {"error": "MOTION_SPEC_INVALID: " + msg}

## Named entries of a skill's part into the merged ones; what is wrong, or "".
static func _merge_named(into: Dictionary, part: Dictionary, what: String, tag: String) -> String:
	for name: String in part:
		if into.get(name) and not JS.same(into[name], part[name]): return "%s defines %s.%s differently from an earlier skill; rename one or define it yourself in spec.%s" % [tag, what, name, what]
		into[name] = part[name]
	return ""

## Lists merge without duplicates; anything else (an unknown check, a non-list) passes on for the validator to name.
static func _merge_checks(into: Dictionary, part: Variant) -> void:
	if not part is Dictionary: return
	for name: String in part:
		var v: Variant = part[name]
		if name == "limits" and v is Dictionary: into.limits = into.get("limits", {}).merged(v, true); continue
		if not v is Array or (into.has(name) and not into[name] is Array): into[name] = v; continue
		var list: Array = into.get_or_add(name, [])
		for item: Variant in v: if not list.any(func(x: Variant) -> bool: return JS.same(x, item)): list.append(item)

static func is_open(v: Variant) -> bool: return v is Dictionary and (v.get("range") != null or v.has("search"))
static func _about(t: Dictionary) -> String: return " (%s)" % t.description if t.has("description") else ""

## What is wrong with one skill arg against its entry in skills/info.gd: a value of the wrong kind, an enum miss; "" when fine or not checked.
static func _arg_problem(at: String, v: Variant, t: Dictionary) -> String:
	if is_open(v): return ""
	var said := _about(t); var got := JS.fmt(v); var type: Variant = t.get("type")
	if t.has("enum") and not (v is String and v in t.enum): return "%s must be one of %s%s, got %s%s" % [at, ", ".join(PackedStringArray(t.enum.map(JS.json))), said, got, Vocab.did_you_mean(JS.text(v), t.enum)]
	if type in ["number", "integer"] and not JS.is_num(v): return "%s must be a number%s, got %s" % [at, said, got]
	if type == "string" and not v is String: return "%s must be a string%s, got %s" % [at, said, got]
	if type == "boolean" and not v is bool: return "%s must be true or false%s, got %s" % [at, said, got]
	if type == "array" and t.get("items", {}).get("type") == "number":
		var least: int = t.get("minItems", 0)
		if not (v is Array and v.size() >= least and v.all(func(x: Variant) -> bool: return JS.is_num(x) or is_open(x))): return "%s must be %s%s, got %s" % [at, "[x, z]" if least == 2 else "[x, y, z]" if least == 3 else "an array of numbers", said, got]
	return ""

## The name of an entry's skill; one written as a list of one, ["walkTo"], is found too, as the original does.
static func _name_of(u: Dictionary) -> String: return JS.said(u, "skill")

## Every problem of spec.use that needs no expansion, all at once, the repair line last. lenient (a saved take) checks only what expansion cannot do
## without.
static func _usage_problems(spec: Dictionary, lenient: bool) -> Array:
	if not spec.use is Array: return ["spec.use must be a list of { skill, f0, args? } entries, got %s" % JS.fmt(spec.use), UseShape.repair_line("use")]
	var out := []; var first := []
	for i in spec.use.size():
		var u: Variant = spec.use[i]; var at := "use[%d]" % i; var row := []           # [message, field] of this entry
		var skill: Variant = _name_of(u) if u is Dictionary else null
		if not u is Dictionary: row.append(["%s must be { skill, f0, args? }, got %s" % [at, JS.fmt(u)], at])
		elif not skill in SKILL_NAMES: var name := JS.said(u, "skill"); skill = null; row.append(["%s.skill \"%s\" is not a skill%s (skills: %s)" % [at, name, Vocab.did_you_mean(name, SKILL_NAMES), ", ".join(SKILL_NAMES)], at + ".skill"])
		else:
			if not lenient: for f: String in u: if not f in Fields.USE_FIELDS: row.append(["%s has unknown field \"%s\"%s; an entry is { skill, f0, args? }" % [at, f, Vocab.suggest_field(f, Fields.USE_FIELDS)], "%s.%s" % [at, f]])
			if u.has("args") and not u.args is Dictionary: row.append(["%s.args must be an object, got %s" % [at, JS.json(u.args)], at + ".args"])
			elif not lenient:
				var info: Dictionary = Info.SKILLS[skill]; var known: Array = info.args.keys(); var args: Dictionary = u.get("args", {})
				for a: String in args:
					var field := "%s.args.%s" % [at, a]; var p := "%s is not an arg of %s%s (args: %s)" % [field, skill, Vocab.suggest_field(a, known), ", ".join(PackedStringArray(known))] if not a in known else _arg_problem(field, args[a], info.args[a])
					if p != "": row.append([p, field])
				for a: String in info.get("required", []): if not args.has(a): row.append(["%s %s needs args.%s%s" % [at, skill, a, _about(info.args[a])], "%s.args.%s" % [at, a]])
			# past the last frame is said in order below, beside what an earlier skill needs
			if not JS.is_int(u.get("f0")) or u.f0 < 0: row.append(["%s.f0 must be an integer frame, 0 or more (the frame the skill starts at), got %s" % [at, JS.raw(u, "f0")], at + ".f0"])
		if first.is_empty() and row.size(): first = [row[0][1], skill]
		for r: Array in row: out.append(r[0])
	if first.size(): out.append(UseShape.repair_line(first[0], first[1]))
	return out

## spec with `use` -> {spec: the plain spec (no use), used: [{skill, f0, end, paced?, cut?, placed?, adjust?}]}, or {error}. opts: sk, scene, and
## lenient (ignores unknown fields and args), auto (a skill that holds to the last frame ends where its own motion ends), fit ({refusals: []},
## correct.gd: a skill fits its own args to what they ask for as adjust {args, note}, or refuses into fit.refusals). A skill whose release or
## settle the last frame cuts ends there holding (cut says so); one that needs frames past the last for its own motion is refused.
static func expand_use(spec: Dictionary, opts: Dictionary) -> Dictionary:
	var lenient: bool = opts.get("lenient", false); var use: Variant = spec.get("use")
	if use == null or (use is Array and use.is_empty()) or (lenient and not use is Array): return {"spec": spec, "used": []}
	var problems := _usage_problems(spec, lenient)
	if problems.size(): return _bad("\n".join(PackedStringArray(problems)))
	var given: Array = spec["keys"] if spec.get("keys") is Array else []; var own := range(given.size()).map(func(i: int) -> Dictionary: return (given[i] if given[i] is Dictionary else {}).merged({"src": "keys[%d]" % i}, true)); var skill_keys := []; var used := []; var frames := int(spec.frames) if JS.is_num(spec.get("frames")) else 20000; var last_frame := frames - 1
	# a key without a frame or values is for the validator to name: no skill reads it
	var read := own.filter(func(k: Dictionary) -> bool: return JS.is_num(k.get("f")) and k.get("set") is Dictionary)
	var merged := {"anchors": {}, "props": {}, "objects": {}, "fits": [], "checks": {}, "channels": [], "fills": {}, "goals": []}; var fix: Variant = spec.get("fix")
	for i in use.size():
		var u: Dictionary = use[i]; var tag := "use[%d] %s" % [i, _name_of(u)]
		if u.f0 > last_frame: return _bad("use[%d].f0 must be an integer frame within 0..%d, got %s" % [i, last_frame, JS.json(u.f0)])
		var f0 := int(u.f0); var keys := skill_keys + read
		var ctx := {"sk": opts.sk, "scene": opts.scene, "frames": frames, "fps": float(spec.fps) if spec.get("fps") != null else 24.0, "auto": opts.get("auto", false), "fit": opts.get("fit"), "props": _over(merged.props, spec.get("props")),
			"self": not (fix is bool and not fix) and not (fix is Dictionary and fix.get("self") is bool and not fix.self), "f0": f0, "args": u.get("args", {}).duplicate(true), "tag": tag, "keys": keys, "use": use, "index": i, "place": Fix.fix_options(fix).stance,
			"state": Walk.state_at(keys, f0).duplicate(true), "anchors": _over(merged.anchors, spec.get("anchors")), "objects": _over(merged.objects, spec.get("objects"))}
		var part := _run(_name_of(u), ctx)
		if part.has("error"): return part
		var end: int = part.end; var last := end
		for k: Dictionary in part["keys"]: if k.f != null: last = maxi(last, int(k.f))
		if last > last_frame: return _bad("%s needs %d frames from f%d (to f%d), past the last frame f%d; set frames >= %d or frames: \"auto\"" % [tag, last - f0, f0, last, last_frame, last + 1])
		for k: Dictionary in part["keys"]: skill_keys.append(k if k.get("src") != null else k.merged({"src": tag}, true))
		for what: String in ["anchors", "props", "objects"]: var p := _merge_named(merged[what], part.get(what, {}), what, tag); if p != "": return _bad(p)
		for f: Dictionary in part.get("fits", []): if not merged.fits.any(func(x: Dictionary) -> bool: return JS.same(x, f)): merged.fits.append(f)
		for ch: String in part.get("channels", []): if not ch in merged.channels: merged.channels.append(ch)
		_merge_checks(merged.checks, part.get("checks"))
		# fields a skill fills into an entry when it leaves them out (throwObject: a carry's release and fall)
		for id: String in part.get("fills", {}): merged.fills[id] = merged.fills.get(id, {}).merged(part.fills[id], true)
		merged.goals.append_array(part.get("goals", []))
		var row := {"skill": u.skill, "f0": f0, "end": end}
		for more: String in ["paced", "cut", "placed", "adjust"]: if part.get(more): row[more] = part[more]
		used.append(row)
	var out := spec.merged({"keys": skill_keys + own, "anchors": _over(merged.anchors, spec.get("anchors")), "props": _over(merged.props, spec.get("props")), "objects": _over(merged.objects, spec.get("objects"))}, true)
	if spec.get("channels") is Array: for ch: Variant in spec.channels: if not ch in merged.channels: merged.channels.append(ch)
	if merged.channels.size(): out.channels = merged.channels
	var mine: Array = spec.fits if spec.get("fits") is Array else []
	out.fits = merged.fits.filter(func(f: Dictionary) -> bool: return not mine.any(func(m: Variant) -> bool: return m is Dictionary and m.get("side") == f.side and m.get("anchor") == f.anchor)) + mine
	_merge_checks(merged.checks, spec.get("checks")); out.checks = merged.checks
	for id: String in merged.fills: if out.objects.get(id) is Dictionary: out.objects[id] = merged.fills[id].merged(out.objects[id], true)
	if merged.goals.size(): out.goals = merged.goals + (spec.goals if spec.get("goals") is Array else [])
	out.erase("use")
	return {"spec": out, "used": used}

static func _over(base: Dictionary, own: Variant) -> Dictionary: return base.merged(JS.dict(own), true)
