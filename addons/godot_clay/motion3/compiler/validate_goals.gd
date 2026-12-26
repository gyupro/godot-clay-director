extends RefCounted
## Validation of spec.goals: one predicate of near | above | moved | still | speed each, two refs or one, tol and by as that predicate takes them,
## frames inside the take, names that differ, and no goal that waits on itself through after/before (the loop is listed).
## Ported from CozyClay 3.3.10 src/motion3/compiler/validate-goals.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const Fields := preload("res://addons/godot_clay/motion3/schema/fields.gd")
const Refs := preload("res://addons/godot_clay/motion3/refs.gd")
const Goals := preload("res://addons/godot_clay/motion3/qa/goals.gd")
const SHAPE := "{ name?, near | above | moved | still | speed, tol?, by?, at, mode?, after?, before? }"
const TOL := ["near", "still"]
const BY := ["above", "moved", "speed"]

static var _kind := RegEx.create_from_string("^[a-z]+:")

static func _names(list: Array) -> String: return ", ".join(PackedStringArray(list))

## A tolerance on above or moved could mean slack or clearance: the message names each `by` it could be, with the number sent.
static func _tol_on_by(kind: String, tol: Variant) -> String:
	var v := JS.num(absf(tol) if JS.is_num(tol) and tol != 0 else 0.05)
	match kind:
		"speed": return "speed takes by (the point reaches by m/s): use by: %s (m/s), not tol" % v
		"above": return "above takes by (a.y - b.y >= by, default 0): use by: %s for a at least %s m above b, or by: -%s to let a sit up to %s m below b, not tol" % [v, v, v, v]
	return "moved takes by (the object moves >= by, default 0.05): use by: %s (metres), not tol" % v

static func _bare_of(g: Variant) -> String:
	for k: String in Goals.ONE_REF: var v: Variant = JS.field(g, k); if v is String and v != "" and _kind.search(v) == null: return k
	return ""

## goals with every bare moved, still or speed id written as "object:<id>"; goals itself when none is bare.
static func canonical_goals(goals: Variant) -> Variant:
	if not goals is Array or not goals.any(func(g: Variant) -> bool: return _bare_of(g) != ""): return goals
	return goals.map(func(g: Variant) -> Variant:
		var k := _bare_of(g)
		if k == "": return g
		var out: Dictionary = g.duplicate(); out[k] = "object:" + g[k]; return out)

static func _at(err: Callable, at: String, g: Dictionary, frames: int, past: String) -> void:
	if not g.has("at"): err.call("%s needs at: a frame or [f0, f1] (absolute frames within 0..%d)" % [at, frames - 1]); return
	var r: Array = g.at if g.at is Array else [g.at, g.at]
	if not (r.size() == 2 and r.all(JS.is_int) and r[0] <= r[1]): err.call("%s.at must be an integer frame or [f0, f1] with f0 <= f1, got %s" % [at, JS.fmt(g.at)]); return
	if r[0] < 0 or r[1] > frames - 1: err.call("%s.at = %s is outside 0..%d (spec.frames %d)%s" % [at, JS.fmt(g.at), frames - 1, frames, past if r[1] > frames - 1 else ""])

## moved, still and speed: an object id or a point ref; moved and still on a point need a span.
static func _one_ref(spec: Dictionary, err: Callable, ctx: Dictionary, at: String, g: Dictionary, kind: String) -> void:
	var ref: Variant = g[kind]; var when: Variant = g.get("at")
	if not ref is String: err.call("%s.%s must be an object id or a point ref (object:<id>[.center|.top|.base], prop:<prop>.<point>, joint:<Bone>, landmark:mouth, anchor:<name>), got %s" % [at, kind, JS.fmt(ref)]); return
	if Refs.check_ref(spec, err, ctx, "%s.%s" % [at, kind], ref) and kind != "speed" and not ref.begins_with("object:") and (JS.is_int(when) or (when is Array and (when.size() < 2 or JS.same(when[0], when[1])))):
		err.call("%s.%s \"%s\" measures %s from where it is at at[0], so at must be [f0, f1] with f0 < f1, got %s" % [at, kind, ref, "how far the point gets" if kind == "moved" else "how far the point strays", JS.fmt(when)])

static func _goal(spec: Dictionary, err: Callable, opts: Dictionary, g: Variant, i: int, names: Dictionary) -> void:
	var at := "goals[%d]" % i; var ctx := {"sk": opts.get("sk"), "scene": opts.get("scene")}
	if not g is Dictionary: err.call("%s must be %s, got %s" % [at, SHAPE, JS.fmt(g)]); return
	for f: String in g: if not f in Fields.GOAL_FIELDS: opts.unknown.call("%s has unknown field \"%s\"%s (fields: %s)" % [at, f, Vocab.did_you_mean(f, Fields.GOAL_FIELDS), _names(Fields.GOAL_FIELDS)])
	if g.has("name"):
		if not g.name is String or g.name.strip_edges() == "": err.call("%s.name must be a non-empty string, got %s" % [at, JS.fmt(g.name)])
		elif names.has(g.name): err.call("%s.name \"%s\" is already used by goals[%d]; goal names must differ" % [at, g.name, names[g.name]])
		else: names[g.name] = i
	var kinds := Goals.kinds_of(g); var one := kinds.size() == 1; var kind: String = kinds[0] if kinds.size() else ""
	if kinds.is_empty(): err.call("%s needs one predicate: %s" % [at, _names(Goals.KINDS)])
	if kinds.size() > 1: err.call("%s names %s; a goal takes exactly one of %s (split it into %d goals)" % [at, " and ".join(PackedStringArray(kinds)), _names(Goals.KINDS), kinds.size()])
	if one and kind in Goals.ONE_REF: _one_ref(spec, err, ctx, at, g, kind)
	elif one:
		var pair: Variant = g[kind]
		if not (pair is Array and pair.size() == 2 and pair[0] is String and pair[1] is String): err.call("%s.%s must be [ref, ref] (two point refs), got %s" % [at, kind, JS.fmt(pair)])
		else: for j in 2: Refs.check_ref(spec, err, ctx, "%s.%s[%d]" % [at, kind, j], pair[j])
	if g.has("tol"):
		if one and not kind in TOL: err.call("%s.tol applies to near and still; %s" % [at, _tol_on_by(kind, g.tol)])
		elif not (JS.is_num(g.tol) and g.tol >= 0): err.call("%s.tol must be a number >= 0 (metres), got %s" % [at, JS.fmt(g.tol)])
	if g.has("by"):
		if one and not kind in BY: err.call("%s.by applies to above, moved and speed; %s takes tol" % [at, kind])
		elif not JS.is_num(g.by) or (kind == "moved" and g.by < 0) or (kind == "speed" and g.by <= 0): err.call("%s.by must be a %s, got %s" % [at, "number >= 0 (metres)" if kind == "moved" else "number > 0 (m/s)" if kind == "speed" else "finite number (metres)", JS.fmt(g.by)])
	elif one and kind == "speed": err.call("%s.speed needs by: the speed the point must reach, in m/s (e.g. by: 2)" % at)
	if g.has("mode") and not (g.mode is String and g.mode in ["all", "any"]): err.call("%s.mode must be \"all\" or \"any\", got %s" % [at, JS.fmt(g.mode)])
	_at(err, at, g, opts.frames, opts.get("past", ""))

static func _visit(goals: Array, waits: Array, state: Array, path: Array, i: int, err: Callable) -> void:
	if state[i] == 2: return
	if state[i] == 1:
		var loop := path.slice(path.find(i)).map(func(j: int) -> String: return "\"%s\"" % JS.text(Goals.name_of(goals[j], j)))
		err.call("goals wait on each other through after/before: %s; one of them must not wait" % " -> ".join(PackedStringArray(loop + [loop[0]]))); return
	state[i] = 1; path.append(i)
	for j: int in waits[i]: _visit(goals, waits, state, path, j, err)
	path.pop_back(); state[i] = 2

## after/before: each names another goal, and no goal waits on itself; one message per loop.
static func _order(goals: Array, err: Callable) -> void:
	var names := {}; var waits := []; var state := []
	for i in goals.size(): names[goals[i].name if goals[i] is Dictionary and goals[i].get("name") != null else "goals[%d]" % i] = i
	for i in goals.size():
		var mine := []; waits.append(mine); state.append(0)
		for side: String in ["after", "before"]:
			if not goals[i] is Dictionary or not goals[i].has(side): continue
			var to: Variant = goals[i][side]; var j: Variant = names.get(to) if to is String else null
			if j == null: err.call("goals[%d].%s must name another goal (its name, or goals[<i>] when it has none), got %s%s" % [i, side, JS.fmt(to), Vocab.did_you_mean(to, names.keys().filter(func(n: Variant) -> bool: return n is String)) if to is String else ""])
			elif j == i: err.call("goals[%d].%s names the goal itself; name the goal whose first met frame this one waits for" % [i, side])
			else: mine.append(j)
	var path := []
	for i in goals.size(): _visit(goals, waits, state, path, i, err)

static func validate_goals(spec: Dictionary, err: Callable, opts: Dictionary) -> void:
	if not spec.has("goals"): return
	if not spec.goals is Array: err.call("spec.goals must be an array of goals %s, got %s" % [SHAPE, JS.fmt(spec.goals)]); return
	var names := {}
	for i in spec.goals.size(): _goal(spec, err, opts, spec.goals[i], i, names)
	_order(spec.goals, err)
