extends RefCounted
## A repair's second move (repair.gd): a problem just past its limit that carries no patch. Its cause names what made it; how a skill's number or a key's
## time turns into geometry is too indirect to predict, so a few small changes are tried and the best kept:
##   "... use[i] <skill> ..."       each number of SKILLS[skill].tune, 1 then 2 steps either way, from what was sent or the default
##   SPEED, ACC, POP "between keys[a] fA and keys[b] fB"      key a 1 or 2 frames earlier, key b later
##   GOAL up to 10 cm short         where the body stands at the worst frame (the root keys there, else the standIdle or walkTo before it), then its lean
##   WRIST at the worst frame       a lean there (10, 20, 30 degrees forward or 10 back, eased 12 frames either side), then the lean keys around it
## Every candidate is a JSON Patch on the spec as sent, in a fixed order, smallest change first.
## Ported from CozyClay 3.3.10 src/motion3/repair-tune.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const Info := preload("res://addons/godot_clay/motion3/skills/info.gd")
const NEAR := 0.5
const PLACE_MAX := 0.1
const LEAN := 5.0
const LEANS := [10.0, 20.0, 30.0, -10.0]
const EASE := 12

static var _skill := RegEx.create_from_string("\\buse\\[(\\d+)\\] (\\w+)")
static var _between := RegEx.create_from_string("between keys\\[(\\d+)\\] f(\\d+) and keys\\[(\\d+)\\] f(\\d+)")

## [patch, ...] for a QA group on the spec; [] when it is not near its limit, carries a patch, or its cause names nothing to turn.
static func candidates(g: Dictionary, spec: Dictionary) -> Array:
	var cause: Variant = g.get("cause"); var f: Variant = g.get("worstFrame")
	if not cause is String or (g.kind == "WRIST" and cause.begins_with("fix.self")): return []
	if g.kind == "WRIST" and JS.is_num(f):
		return _lean_steps(spec, f) + (_place_steps(spec, f, 1) + _place_steps(spec, f, 2)).filter(func(p: Array) -> bool: return p.all(func(op: Dictionary) -> bool: return op.path.ends_with("/spine_pitch")))
	var near: bool = not g.get("patch") and Sev.excess_of(g) <= NEAR * maxf(absf(g.limit), 0.01); var out := _skill_steps(cause, spec) + _key_steps(g, cause, spec) if near else []
	return out if g.kind != "GOAL" or not JS.is_num(f) or Sev.excess_of(g) > PLACE_MAX else out + _place_steps(spec, f, 1) + _place_steps(spec, f, 2)

static func _list(v: Variant) -> Array: return v if v is Array else []
static func _set_of(k: Variant) -> Dictionary: return JS.dict(k.get("set")) if k is Dictionary else {}
## One number of a skill's args set, whether it had args, or that one, or not.
static func _arg(u: Dictionary, i: int, arg: String, value: Variant) -> Dictionary:
	return {"op": "replace" if u.args.has(arg) else "add", "path": "/use/%d/args/%s" % [i, arg], "value": value} if u.get("args") is Dictionary else {"op": "add", "path": "/use/%d/args" % i, "value": {arg: value}}
static func _now(u: Dictionary, arg: String) -> Variant:
	var own: Variant = JS.dict(u.get("args")).get(arg); return own if own != null else JS.dict(Info.SKILLS[u.skill].args.get(arg)).get("default")

static func _skill_steps(cause: String, spec: Dictionary) -> Array:
	var m := _skill.search(cause); var out := []; var use := _list(spec.get("use"))
	if m == null or int(m.get_string(1)) >= use.size(): return out
	var i := int(m.get_string(1)); var u: Variant = use[i]
	if not u is Dictionary or u.get("skill") != m.get_string(2) or not Info.SKILLS.get(u.skill, {}).has("tune"): return out
	var tune: Dictionary = Info.SKILLS[u.skill].tune
	for n in [1, 2]: for arg: String in tune:
		var now: Variant = _now(u, arg)
		if not JS.is_num(now): continue
		for sg in [-n, n]:
			var raw: float = now + sg * tune[arg]; var value := JS.round_to(raw, 0 if JS.dict(Info.SKILLS[u.skill].args.get(arg)).get("type") == "integer" else 4)
			if value > 0 and value != now: out.append([_arg(u, i, arg, value)])
	return out

## More frames between two of the keys, 1 then 2.
static func _key_steps(g: Dictionary, cause: String, spec: Dictionary) -> Array:
	var m := _between.search(cause) if g.kind in ["SPEED", "ACC", "POP"] else null; var out := []; var keys := _list(spec.get("keys"))
	if m == null: return out
	var a := int(m.get_string(1)); var fa := int(m.get_string(2)); var b := int(m.get_string(3)); var fb := int(m.get_string(4)); var frame := func(i: int) -> Variant: return keys[i].get("f") if i < keys.size() and keys[i] is Dictionary else null
	if not JS.is_num(frame.call(a)) or frame.call(a) != fa or not JS.is_num(frame.call(b)) or frame.call(b) != fb: return out
	for n in [1, 2]:
		if fa - n >= 0: out.append([{"op": "replace", "path": "/keys/%d/f" % a, "value": fa - n}])
		if fb + n <= _last(spec): out.append([{"op": "replace", "path": "/keys/%d/f" % b, "value": fb + n}])
	return out
static func _last(spec: Dictionary) -> float: var n: Variant = spec.get("frames"); return n - 1.0 if JS.is_num(n) and n == floorf(n) else INF

## One step (n = 1 or 2, either way) of what places the body at frame f, then of the lean.
static func _place_steps(spec: Dictionary, f: float, n: int) -> Array:
	var keys := _list(spec.get("keys")); var use := _list(spec.get("use")); var out := []; var i := -1
	for k in use.size(): if use[k] is Dictionary and use[k].get("skill") in ["standIdle", "walkTo"] and JS.is_num(use[k].get("f0")) and use[k].f0 <= f and (i < 0 or use[k].f0 >= use[i].f0): i = k
	var from: float = use[i].f0 if i >= 0 else -1.0
	var roots := range(keys.size()).filter(func(j: int) -> bool: var r: Variant = _set_of(keys[j]).get("root"); return r is Array and r.size() == 3 and JS.is_num(keys[j].get("f")) and keys[j].f > from)
	if roots.any(func(j: int) -> bool: return keys[j].f <= f):
		for axis in [0, 2]: for sg in [-n, n]: out.append(roots.map(func(j: int) -> Dictionary: var v: Array = keys[j].set.root.duplicate(); v[axis] = JS.round_to(v[axis] + sg * 0.03, 4); return {"op": "replace", "path": "/keys/%d/set/root" % j, "value": v}))
	elif i >= 0:
		var u: Dictionary = use[i]; var place: Dictionary = Info.SKILLS[u.skill].get("place", {}); var steps: Variant = JS.dict(u.get("args")).get("steps")
		for arg: String in place:
			if arg == "step" and JS.is_num(steps) and steps <= 2: continue
			var now: Variant = _now(u, arg)
			if now is Array:
				for axis in [0, now.size() - 1]: for sg in [-n, n]: var v: Array = now.duplicate(); v[axis] = JS.round_to(v[axis] + sg * place[arg], 4); out.append([_arg(u, i, arg, v)])
			elif JS.is_num(now):
				for sg in [-n, n]: if now + sg * place[arg] > 0.05: out.append([_arg(u, i, arg, JS.round_to(now + sg * place[arg], 4))])
	var pitched := _pitched(keys); var before := pitched.filter(func(j: int) -> bool: return keys[j].f <= f); var after := pitched.filter(func(j: int) -> bool: return keys[j].f > f); var lean := before.slice(-1) + after.slice(0, 1)
	if lean.size(): for sg in [n, -n]: out.append(lean.map(func(j: int) -> Dictionary: return {"op": "replace", "path": "/keys/%d/set/spine_pitch" % j, "value": keys[j].set.spine_pitch + sg * LEAN}))
	return out

## The keys that lean the back, by frame.
static func _pitched(keys: Array) -> Array:
	var out := range(keys.size()).filter(func(j: int) -> bool: return JS.is_num(_set_of(keys[j]).get("spine_pitch")) and JS.is_num(keys[j].get("f")))
	out.sort_custom(func(a: int, b: int) -> bool: return keys[a].f < keys[b].f if keys[a].f != keys[b].f else a < b); return out

## A lean at f by so many degrees more than before it, eased back where no lean key is nearer.
static func _lean_steps(spec: Dictionary, f: float) -> Array:
	var keys := _list(spec.get("keys")); var at := JS.round_to(f, 0); var last := _last(spec); var pitched := _pitched(keys); var prev: Variant = null; var next: Variant = null; var same := -1
	for j: int in pitched:
		if keys[j].f < at: prev = keys[j]
		elif keys[j].f > at and next == null: next = keys[j]
	for j in keys.size(): if same < 0 and keys[j] is Dictionary and JS.is_num(keys[j].get("f")) and keys[j].f == at and keys[j].get("set") is Dictionary: same = j
	var base: float = prev.set.spine_pitch if prev != null else 0.0; var key := func(frame: float, v: float) -> Dictionary: return {"op": "add", "path": "/keys/-", "value": {"f": frame, "set": {"spine_pitch": v}}}
	return LEANS.map(func(d: float) -> Array:
		var ops := [{"op": "replace" if keys[same].set.has("spine_pitch") else "add", "path": "/keys/%d/set/spine_pitch" % same, "value": base + d} if same >= 0 else key.call(at, base + d)]
		if (prev == null or at - prev.f > EASE) and at - EASE >= 0: ops.append(key.call(at - EASE, base))
		if (next == null or next.f - at > EASE) and at + EASE <= last: ops.append(key.call(at + EASE, next.set.spine_pitch if next != null else base))
		return ops)
