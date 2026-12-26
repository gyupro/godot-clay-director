extends RefCounted
## Validation of the spec parts other than keys: anchors, props, fits, generators, checks and fix; objects (validate_objects.gd) and goals
## (validate_goals.gd) run from here too. opts: {sk, scene, frames, unknown: takes an unknown field's message, past: the advice a frame past the end gets}.
## Ported from CozyClay 3.3.10 src/motion3/compiler/validate-parts.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const Fields := preload("res://addons/godot_clay/motion3/schema/fields.gd")
const Common := preload("res://addons/godot_clay/motion3/compiler/validate_common.gd")
const Objects := preload("res://addons/godot_clay/motion3/compiler/validate_objects.gd")
const Goals := preload("res://addons/godot_clay/motion3/compiler/validate_goals.gd")
const Fix := preload("res://addons/godot_clay/motion3/fix/index.gd")
const GripEase := preload("res://addons/godot_clay/motion3/fix/grip_ease.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const People := preload("res://addons/godot_clay/motion3/people.gd")
const Sockets := preload("res://addons/godot_clay/motion3/sockets.gd")

static func _names(list: Array) -> String: return ", ".join(PackedStringArray(list))
static func _side(v: Variant) -> bool: return v is String and (v == "l" or v == "r")

## Every field of obj not in fields goes to unknown, with a suggestion and the list.
static func _fields(unknown: Callable, at: String, obj: Variant, fields: Array) -> void:
	if obj is Dictionary: for f: String in obj: if not f in fields: unknown.call("%s has unknown field \"%s\"%s (fields: %s)" % [at, f, Vocab.suggest_field(f, fields), _names(fields)])

static func _anchors(spec: Dictionary, err: Callable, opts: Dictionary) -> void:
	var anchors := JS.dict(spec.get("anchors")); var sk: Object = opts.sk; var scene: Variant = opts.scene; var grasps := _names(Vocab.GRASPS)
	for name: String in anchors:
		var at := "anchors." + name; var a: Variant = anchors[name]; var bare := name.left(-2); var kind: Variant = JS.field(a, "kind")
		if Vocab.is_sided(name): err.call("%s: an anchor name may not end in _l or _r (the weight channel w_%s_l would read as anchor \"%s\"); the side goes on the weight channel, so name it \"%s\"" % [at, name, bare, bare])
		if not (kind is String and Fields.ANCHOR_FIELDS.has(kind)): err.call("%s.kind must be one of %s, got %s" % [at, _names(Fields.ANCHOR_FIELDS.keys()), JS.got(a, "kind")]); continue
		_fields(opts.unknown, "%s (%s)" % [at, kind], a, ["kind"] + Fields.ANCHOR_FIELDS[kind])
		for f: String in ["p", "offset", "local"]: if a.has(f) and not JS.is_vec3(a[f]): err.call("%s.%s must be [x, y, z], got %s" % [at, f, JS.fmt(a[f])])
		match kind:
			"world", "body": if not a.has("p"): err.call("%s (%s) needs p: [x, y, z]%s" % [at, kind, ", " + Vocab.CONVENTIONS.pole if kind == "body" else ""])
			"bone": Common.bone_ok(err, sk, at, _raw(a, "bone"))
			"segment":
				Common.bone_ok(err, sk, at + ".from", _raw(a, "from")); Common.bone_ok(err, sk, at + ".to", _raw(a, "to"))
				if a.has("reach") and not _side(a.reach): err.call("%s.reach must be \"l\" or \"r\"" % at)
			"object": if Common.object_ok(err, scene, at, _raw(a, "object"), true):
				if a.has("grasp") and not (a.grasp is String and a.grasp in Vocab.GRASPS): err.call("%s.grasp must be one of %s, got %s" % [at, grasps, JS.fmt(a.grasp)])
				if a.has("socket") and scene != null and scene.get("objects") != null and Sockets.socket_named(scene, JS.said(a, "object"), JS.text(a.socket)) == null:
					var all := Sockets.sockets_of(scene, JS.said(a, "object")).map(func(k: Dictionary) -> String: return k.name); err.call("%s.socket: \"%s\" has no socket %s (sockets: %s)" % [at, JS.said(a, "object"), JS.fmt(a.socket), _names(all) if all.size() else "none"])
				if a.has("socket") and not a.has("grasp"): err.call("%s.socket needs grasp (%s): the socket says how the hand takes it" % [at, grasps])
			"person": if People.person_joint(scene if scene != null else {}, JS.said(a, "person"), JS.said(a, "bone") if a.has("bone") else "", 0) == null:
				err.call("%s (person) needs person: the id of another character with an installed take (people: %s) and bone: one of its joints, got %s %s" % [at, People.people_list(scene if scene != null else {}), JS.got(a, "person"), JS.got(a, "bone")])
			"landmark": if not JS.same(a.get("name"), "mouth"): err.call("%s: the only landmark is \"mouth\", got %s" % [at, JS.got(a, "name")])
			"prop":
				var prop := JS.said(a, "prop"); var point := JS.said(a, "point")
				if point != "origin" and JS.field(JS.field(JS.field(spec.get("props"), prop), "points"), point) == null: err.call("%s needs prop point %s.%s, which spec.props does not define" % [at, prop, point])

## A field as it is, or the word the original prints for a missing one.
static func _raw(d: Dictionary, key: String) -> Variant: return d[key] if d.has(key) else "undefined"

static func _props(spec: Dictionary, err: Callable, opts: Dictionary) -> void:
	var props := JS.dict(spec.get("props")); var anchors := JS.dict(spec.get("anchors")); var fits := JS.list(spec.get("fits")); var sk: Object = opts.sk
	for name: String in props:
		var at := "props." + name; var p: Variant = props[name]; var origin := JS.list(JS.field(p, "origin")); var points := JS.dict(JS.field(p, "points"))
		_fields(opts.unknown, at, p, Fields.PROP_FIELDS)
		if not _side(JS.field(p, "hand")): err.call("%s.hand must be \"l\" or \"r\", got %s" % [at, JS.got(p, "hand")])
		if origin.is_empty(): err.call("%s.origin must list one or more bones" % at)
		for b: Variant in origin: Common.bone_ok(err, sk, at + ".origin", b)
		for pt: String in points: if not JS.is_vec3(points[pt]): err.call("%s.points.%s must be [d, l, n] along the palm axes, got %s" % [at, pt, JS.fmt(points[pt])])
	for i in fits.size():
		var at := "fits[%d]" % i; var fit: Variant = fits[i]; var e: Variant = JS.field(fit, "effector"); var anchor := JS.said(fit if fit is Dictionary else {}, "anchor")
		_fields(opts.unknown, at, fit, Fields.FIT_FIELDS)
		if not _side(JS.field(fit, "side")): err.call("%s.side must be \"l\" or \"r\", got %s" % [at, JS.got(fit, "side")])
		if not anchors.get(anchor): err.call("%s.anchor \"%s\" is not in spec.anchors%s" % [at, anchor, Vocab.did_you_mean(anchor, anchors.keys())])
		if e is Dictionary and e.has("prop"):
			var name := JS.text(e.prop); var point := JS.said(e, "point"); var p: Variant = props.get(name); var points := JS.dict(JS.field(p, "points"))
			if not p: err.call("%s.effector.prop \"%s\" is not in spec.props%s" % [at, name, Vocab.did_you_mean(name, props.keys())])
			elif point != "origin" and points.get(point) == null: err.call("%s.effector %s.%s is not a point of spec.props.%s (points: %s)" % [at, name, point, name, _names(points.keys() + ["origin"])])
		elif e is Dictionary and e.get("joints") is Array: for j: Variant in e.joints: Common.bone_ok(err, sk, at + ".effector", j)
		else: err.call("%s.effector must be { prop, point } or { joints: [bone, ...] }" % at)
		if fit is Dictionary and fit.has("offset") and not JS.is_vec3(fit.offset): err.call("%s.offset must be [x, y, z]" % at)
		if fit is Dictionary and fit.has("orient") and not fit.orient is bool: err.call("%s.orient must be true or false (false: the hand takes no grip turn), got %s" % [at, JS.fmt(fit.orient)])

static func _generators(spec: Dictionary, err: Callable, opts: Dictionary) -> void:
	var all := JS.list(spec.get("generators")); var last: int = opts.frames - 1
	for i in all.size():
		var at := "generators[%d]" % i; var g: Variant = all[i]
		if not JS.same(JS.field(g, "type"), "walk"): err.call("%s.type must be \"walk\", got %s" % [at, JS.got(g, "type")]); continue
		_fields(opts.unknown, at, g, Fields.WALK_FIELDS)
		var f0: Variant = g.get("f0"); var h: Variant = g.get("heading"); var late: bool = JS.is_num(f0) and f0 > last
		if not JS.is_int(f0) or f0 < 0 or late: err.call("%s.f0 must be an integer frame within 0..%d, got %s%s" % [at, last, JS.got(g, "f0"), opts.past if late else ""])
		if g.has("heading") and not (h is Array and h.size() == 2 and h.all(JS.is_num)): err.call("%s.heading must be [h0, h1] in degrees (%s), got %s" % [at, Vocab.CONVENTIONS.yaw, JS.fmt(h)])
		for f: String in Fields.WALK_FIELDS.slice(2): if f != "heading" and g.has(f) and not JS.is_num(g[f]): err.call("%s.%s must be a finite number, got %s" % [at, f, JS.fmt(g[f])])
		if g.has("steps") and not (JS.is_int(g.steps) and g.steps >= 1): err.call("%s.steps must be an integer >= 1, got %s" % [at, JS.fmt(g.steps)])
		if g.has("turnDistance") and not (JS.is_num(g.turnDistance) and g.turnDistance > 0): err.call("%s.turnDistance must be > 0 m, got %s" % [at, JS.fmt(g.turnDistance)])

static func _checks(spec: Dictionary, err: Callable, opts: Dictionary) -> void:
	var c := JS.dict(spec.get("checks")); var sk: Object = opts.sk; var scene: Variant = opts.scene; var last: int = opts.frames - 1
	for k: String in c: if not k in Fields.CHECK_FIELDS: opts.unknown.call("checks.%s is not a check%s (checks: %s)" % [k, Vocab.did_you_mean(k, Fields.CHECK_FIELDS), _names(Fields.CHECK_FIELDS)])
	var when := func(at: String, k: Dictionary, field: String) -> void:
		var w: Variant = k.get(field)
		if not k.has(field) or w is String: return
		if not (w is Array and w.size() == 2 and w.all(JS.is_int) and w[0] <= w[1] and w[0] >= 0 and w[1] <= last): err.call("%s.when must be a weight channel or [f0, f1] within 0..%d, got %s%s" % [at, last, JS.fmt(w), opts.past if w is Array and w.size() > 1 and JS.is_num(w[1]) and w[1] > last else ""])
	var ref := func(at: String, k: Dictionary, field: String) -> void: Common.ref_ok(spec, err, sk, "%s.%s" % [at, field], k.get(field))
	# each list entry is an object with known fields; a bad entry is named once and skipped
	for name: String in ["contacts", "orient", "below", "clearance", "appear", "supports", "allow"]:
		if not c.has(name): continue
		var fields: Array = Fields.CHECK_ENTRY_FIELDS[name]; var shape := "{ %s }" % _names(fields)
		if not c[name] is Array: err.call("checks.%s must be an array of %s, got %s" % [name, shape, JS.fmt(c[name])]); continue
		for i in c[name].size():
			var at := "checks.%s[%d]" % [name, i]; var k: Variant = c[name][i]
			if not k is Dictionary: err.call("%s must be %s, got %s" % [at, shape, JS.fmt(k)]); continue
			_fields(opts.unknown, at, k, fields)
			match name:
				"contacts": ref.call(at, k, "point"); ref.call(at, k, "target"); when.call(at, k, "when")
				"orient":
					ref.call(at, k, "from"); ref.call(at, k, "to"); when.call(at, k, "when")
					if not (JS.same(k.get("along"), "face") or JS.same(k.get("along"), "up") or JS.is_vec3(k.get("along"))): err.call("%s.along must be \"face\", \"up\" or [x, y, z]" % at)
				"below": Common.bone_ok(err, sk, at + ".joint", _raw(k, "joint")); Common.bone_ok(err, sk, at + ".ref", _raw(k, "ref")); when.call(at, k, "when")
				"clearance": Common.object_ok(err, scene, at, _raw(k, "object")); when.call(at, k, "frames")
				"appear":
					Common.bone_ok(err, sk, at + ".joint", _raw(k, "joint"))
					if not JS.has_field(spec.get("anchors"), JS.said(k, "anchor")): err.call("%s.anchor \"%s\" is not in spec.anchors" % [at, JS.said(k, "anchor")])
				"supports": Common.object_ok(err, scene, at, _raw(k, "object"))
	for name: String in JS.dict(c.get("limits")): if not Checks.LIMITS.has(name): opts.unknown.call("checks.limits.%s is not a QA limit%s" % [name, Vocab.did_you_mean(name, Checks.LIMITS.keys())])
	if not spec.has("fix"): return
	var fix: Variant = spec.fix; var all := _names(Fix.FIX_KEYS)
	if not fix is Dictionary and not fix is Array and not JS.same(fix, false): err.call("spec.fix must be false or { %s }" % all); return
	for k: String in JS.dict(fix): if not k in Fix.FIX_KEYS and k != GripEase.KEY: opts.unknown.call("spec.fix.%s is not a fix%s (fixes: %s)" % [k, Vocab.did_you_mean(k, Fix.FIX_KEYS), all])
	if fix is Dictionary and fix.has("grasp") and not fix.grasp is bool: err.call("spec.fix.grasp must be true (fingers close on what a hand holds, the default) or false (the preset grip, the object at its grab-frame offset), got %s" % JS.fmt(fix.grasp))
	if fix is Dictionary and fix.has("person") and not fix.person is bool: err.call("spec.fix.person must be true (arms kept out of the other characters, the default) or false, got %s" % JS.fmt(fix.person))
	if fix is Dictionary and fix.has(GripEase.KEY) and not (fix[GripEase.KEY] is bool or JS.is_num(fix[GripEase.KEY])): err.call("spec.fix.easeGrip must be true, false or a number of frames (%d to %d; ours, not CozyClay's), got %s" % [GripEase.LEAST, GripEase.MOST, JS.fmt(fix[GripEase.KEY])])

static func validate_parts(spec: Dictionary, err: Callable, opts: Dictionary) -> void:
	_anchors(spec, err, opts); _props(spec, err, opts); Objects.validate_objects(spec, err, opts); _generators(spec, err, opts); _checks(spec, err, opts); Goals.validate_goals(spec, err, opts)
