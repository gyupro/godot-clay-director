extends RefCounted
## spec.use in its declared shape, a list of {skill, f0, args?}: the shapes with one reading are set right (one entry sent bare, an entry keyed by
## its skill, an f0 written as "10"), each named in `notes`; anything else is left for skills/index.gd to refuse. And the last line of such a
## refusal: the field, the accepted shape and one valid entry. Ported from CozyClay 3.3.10 src/motion3/use-shape.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Info := preload("res://addons/godot_clay/motion3/skills/info.gd")
const USE_SHAPE := "spec.use is a list of { skill: <skill name>, f0: <integer start frame, 0 or more>, args?: { <that skill's args> } }"

static var _digits := RegEx.create_from_string("^\\d+$")
static var _repair := RegEx.create_from_string("(?m)^repair (\\$\\.args\\.spec\\.use[^\\s:]*): (.+); one valid entry: (\\{.*\\}); correct that field and send the spec once more$")

static func example_of(skill: Variant) -> Dictionary: var name: String = skill if skill is String and Info.SKILLS.has(skill) else "standIdle"; return {"skill": name}.merged(Info.SKILLS[name].example)

## The skill a key names: exact, else the one skill equal to it once case, "_", "-" and spaces are ignored; "" for none.
static func _skill_named(key: String) -> String:
	if Info.SKILLS.has(key): return key
	var like := Info.SKILLS.keys().filter(func(n: String) -> bool: return JS.squash(n) == JS.squash(key)); return like[0] if like.size() == 1 else ""

## An entry keyed by its skill ({walkTo: {f0, args}}, f0 and args may also sit beside the key) as {skill, f0, args}; else the entry itself.
static func _unkey(u: Variant, i: int, notes: Array) -> Variant:
	if not u is Dictionary or u.has("skill"): return u
	var named: Array = u.keys().filter(func(k: Variant) -> bool: return _skill_named(str(k)) != "" and u[k] is Dictionary)
	if named.size() != 1: return u
	var inner: Dictionary = u[named[0]]; var out := {"skill": _skill_named(named[0])}
	for k: Variant in u:
		if k == named[0]: continue
		if not k in ["f0", "args"] or inner.has(k): return u
		out[k] = u[k]
	notes.append("corrected: use[%d] { %s: {...} } -> use[%d] { skill: \"%s\", ... }: an entry names its skill in skill" % [i, named[0], i, out.skill])
	out.merge(inner, true); return out

static func _number_f0(u: Variant, i: int, notes: Array) -> Variant:
	if not u is Dictionary or not u.get("f0") is String or _digits.search(u.f0.strip_edges()) == null: return u
	var f0: int = u.f0.strip_edges().to_int(); notes.append("corrected: use[%d].f0 \"%s\" -> %d" % [i, u.f0, f0]); return u.merged({"f0": f0}, true)

## spec with spec.use in its declared shape where that has one reading; spec itself when nothing changed.
static func shape_use(spec: Variant, notes: Array) -> Variant:
	if not spec is Dictionary: return spec
	var given: Variant = spec.get("use"); var use: Variant = given
	if use is Dictionary and use.has("skill"): use = [use]; notes.append("corrected: spec.use { skill, ... } -> [{ skill, ... }]: spec.use is a list of entries")
	elif use is Dictionary and use.size() == 1 and not is_same(_unkey(use, 0, []), use): use = [use]; notes.append("corrected: spec.use { <skill>: {...} } -> [ ... ]: spec.use is a list of entries")
	if not use is Array: return spec
	var shaped := range(use.size()).map(func(i: int) -> Variant: return _number_f0(_unkey(use[i], i, notes), i, notes))
	if is_same(use, given) and range(use.size()).all(func(i: int) -> bool: return is_same(shaped[i], use[i]) or (not shaped[i] is Dictionary and shaped[i] == use[i])): return spec
	return spec.merged({"use": shaped}, true)

## The repair line of a refusal: at is the field ("use[1].f0", "use"), skill the entry's skill if it has one.
static func repair_line(at: String, skill: Variant = null) -> String: return "repair $.args.spec.%s: %s; one valid entry: %s; correct that field and send the spec once more" % [at, USE_SHAPE, JS.json(example_of(skill))]

## {path, shape, example} from a refusal that carries a repair line, else null.
static func repair_of_use(message: String) -> Variant:
	var m := _repair.search(message)
	if m == null: return null
	var example: Variant = JSON.parse_string(m.get_string(3)); return {"path": m.get_string(1), "shape": m.get_string(2), "example": example} if example is Dictionary else null
