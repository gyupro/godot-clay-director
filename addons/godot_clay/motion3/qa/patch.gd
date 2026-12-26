extends RefCounted
## A hint's fix as a JSON Patch on the spec as it was written (json_patch.gd): group.patch = [{op, path, value}], set only when it applies
## to that spec and changes it, and group.candidates when there are other ways to the same end.
## Ported from CozyClay 3.3.10 src/motion3/qa/patch.js (AGPL-3.0-or-later).
## A channel fix goes to the user's key that sets it within 2 frames (a delta moves the keys next to it that hold the same value too, so a held
## pose moves whole), to a standIdle's place, or adds a key. A hold fix moves what placed the body: a standIdle, a walkTo's length, or the run
## of the user's root keys around the frame.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const Patch := preload("res://addons/godot_clay/motion3/json_patch.gd")
const NEAR := 2.0
static var _mine := RegEx.create_from_string("^keys\\[(\\d+)\\]$")
static var _stand := RegEx.create_from_string("^use\\[(\\d+)\\] standIdle$")
static var _skill := RegEx.create_from_string("^use\\[(\\d+)\\] (standIdle|walkTo)\\b")

static func plain(v: Variant) -> Variant: return [v.x, v.y, v.z] if v is Vector3 else v
static func round4(v: Variant) -> Variant:
	v = plain(v)
	return v.map(round4) if v is Array else JS.round_to(v, 4) if JS.is_num(v) else v

## v moved by d (both a number, or vectors of one length), else null.
static func _moved(v: Variant, d: Variant) -> Variant:
	v = plain(v); d = plain(d)
	if JS.is_num(v) and JS.is_num(d): return v + d
	if v is Array and d is Array and v.size() == d.size() and v.all(JS.is_num) and d.all(JS.is_num): return range(v.size()).map(func(i: int) -> float: return v[i] + d[i])
	return null

static func _sets(key: Variant, ch: String) -> bool: return key is Dictionary and key.get("set") is Dictionary and key.set.has(ch) and JS.is_num(key.get("f"))

## The user's key nearest f that sets ch, as its index; -1 for none within NEAR.
static func _user_key(user: Dictionary, ch: String, f: float) -> int:
	var best := -1; var keys: Array = user.get("keys", [])
	for i in keys.size(): if _sets(keys[i], ch) and absf(keys[i].f - f) <= NEAR and (best < 0 or absf(keys[i].f - f) < absf(keys[best].f - f)): best = i
	return best

static func _same(a: Variant, b: Variant) -> bool:
	if JS.is_num(a) and JS.is_num(b): return absf(a - b) <= 1e-6
	return a is Array and b is Array and a.size() == b.size() and range(a.size()).all(func(i: int) -> bool: return JS.is_num(a[i]) and JS.is_num(b[i]) and absf(a[i] - b[i]) <= 1e-6)

static func _user_index(src: String) -> int: var hit := _mine.search(src); return int(hit.get_string(1)) if hit != null else -1

## User key i and the user's keys next to it (no other source's key of ch between) that hold the same value.
static func _held_span(x: X, user: Dictionary, ch: String, i: int) -> Array:
	var keys: Array = user.keys; var order := x.keys(ch).map(func(k: Dictionary) -> int: return _user_index(k.src)); var at := order.find(i); var a := at; var b := at
	if at < 0: return [i]
	var held := func(j: int) -> bool: return j >= 0 and j < keys.size() and _sets(keys[j], ch) and _same(keys[j].set[ch], keys[i].set[ch])
	while a > 0 and held.call(order[a - 1]): a -= 1
	while b < order.size() - 1 and held.call(order[b + 1]): b += 1
	return order.slice(a, b + 1)

## An op on args.<arg> of use[i].
static func _arg_op(u: Dictionary, i: int, arg: String, value: Variant) -> Array:
	if not u.get("args"): return [{"op": "add", "path": "/use/%d/args" % i, "value": {arg: round4(value)}}]
	return [{"op": "replace" if u.args.has(arg) else "add", "path": "/use/%d/args/%s" % [i, arg], "value": round4(value)}]

static func _use(user: Dictionary, i: int, skill: String) -> Variant: var use: Array = user.get("use", []); return use[i] if i < use.size() and use[i].get("skill") == skill else null
static func _shifted(at: Array, d: Array) -> Array: return range(at.size()).map(func(j: int) -> float: return at[j] + (d[0] if j == 0 else d[2] if j == at.size() - 1 else 0.0))

## A standIdle stance moved by the root's sideways delta, or null.
static func _stand_patch(x: X, user: Dictionary, fix: Dictionary, near: Variant) -> Variant:
	var hit := _stand.search(near.src) if near != null else null; var d: Variant = plain(fix.get("delta"))
	if hit == null or fix.channel != "root" or not d is Array or Vector2(d[0], d[2]).length() < absf(d[1]): return null
	var i := int(hit.get_string(1)); var u: Variant = _use(user, i, "standIdle"); var root: Variant = x.fr(JS.round_i(near.f)).c.get("root")
	if u == null: return null
	var own: Variant = u.get("args", {}).get("at"); var at: Variant = own if own is Array else [root.x, root.z] if root != null else null
	return _arg_op(u, i, "at", _shifted(at, d)) if at != null else null

## A walkTo made longer or shorter by the delta along the body's heading; null when the delta is mostly sideways.
static func _walk_patch(x: X, user: Dictionary, i: int, fix: Dictionary) -> Variant:
	var u: Variant = _use(user, i, "walkTo"); var d: Array = plain(fix.delta); var h: float = deg_to_rad(x.fr(fix.f).c.get("yaw", 0.0)); var along: float = d[0] * sin(h) + d[2] * cos(h)
	if u == null or absf(d[0] * cos(h) - d[2] * sin(h)) > absf(along): return null
	var a: Dictionary = u.get("args", {})
	if not a.has("steps") and a.get("to") is Array: return _arg_op(u, i, "to", _shifted(a.to, d))
	var steps: float = a.get("steps", 8); var arg := "firstStep" if steps <= 2 else "step"; var value: float = a.get(arg, 0.5 if arg == "step" else 0.4) + along / maxf(1.0, steps - 2.0)
	return _arg_op(u, i, arg, value) if steps >= 2 and value > 0.05 else null

## The user's root keys around f (no skill's root key between them) moved by the delta's x and z.
static func _root_run(x: X, user: Dictionary, fix: Dictionary) -> Variant:
	var list := x.keys("root"); var at := -1; var d: Array = plain(fix.delta); var ops := []
	for i in list.size(): if list[i].f <= fix.f: at = i
	if at < 0 or _user_index(list[at].src) < 0: return null
	var a := at; var b := at
	while a > 0 and _user_index(list[a - 1].src) >= 0: a -= 1
	while b < list.size() - 1 and _user_index(list[b + 1].src) >= 0: b += 1
	for k: Dictionary in list.slice(a, b + 1):
		var j := _user_index(k.src); var keys: Array = user.get("keys", []); var r: Variant = keys[j].get("set", {}).get("root") if j < keys.size() else null
		if r is Array and r.size() == 3: ops.append({"op": "replace", "path": "/keys/%d/set/root" % j, "value": round4([r[0] + d[0], r[1], r[2] + d[2]])})
	return ops if ops.size() else null

static func _body_patch(x: X, user: Dictionary, fix: Dictionary) -> Variant:
	if not plain(fix.get("delta")) is Array: return null
	var prev: Variant = x.bracket("root", fix.f).prev; var hit := _skill.search(prev.src) if prev != null else null
	if hit != null: return _stand_patch(x, user, fix, prev) if hit.get_string(2) == "standIdle" else _walk_patch(x, user, int(hit.get_string(1)), fix)
	return _root_run(x, user, fix) if prev != null else null

static func _channel_patch(x: X, user: Dictionary, fix: Dictionary) -> Variant:
	var ch: String = fix.channel; var f: float = fix.f; var i := _user_key(user, ch, f)
	if fix.get("hold"): return _body_patch(x, user, fix)
	var to := func(v: Variant) -> Variant: return fix.value if fix.has("value") else _moved(v, fix.get("delta"))
	if i >= 0:
		var ops := []
		for j: int in _held_span(x, user, ch, i) if fix.has("delta") else [i]:
			var value: Variant = to.call(user.keys[j].set[ch])
			if value == null: return null
			ops.append({"op": "replace", "path": Patch.pointer(["keys", j, "set", ch]), "value": round4(value)})
		return ops
	var stand: Variant = _stand_patch(x, user, fix, x.key_near(ch, f)) if fix.has("delta") else null
	if stand != null: return stand
	var value: Variant = to.call(x.fr(JS.round_i(f)).c.get(ch))
	return [{"op": "add", "path": "/keys/-", "value": {"f": JS.round_i(f), "set": {ch: round4(value)}}}] if value != null else null

## The value at a JSON pointer's steps: [value], or [] for none.
static func _value_at(doc: Variant, parts: Array) -> Array:
	for t: String in parts:
		if not Patch.owns(doc, t): return []
		doc = Patch.member(doc, t)
	return [doc]

static func _path_patch(user: Dictionary, fix: Dictionary) -> Variant:
	var path: String = fix.path; var parts := Patch.tokens(path); var now := _value_at(user, parts); var value: Variant = fix.get("value")
	if fix.has("delta"): value = fix.delta if now.is_empty() and path.ends_with("/offset") else _moved(now[0] if now.size() else null, fix.delta)
	if value == null: return null
	if now.size(): return [{"op": "replace", "path": path, "value": round4(value)}]
	if _value_at(user, parts.slice(0, -1)).size(): return [{"op": "add", "path": path, "value": round4(value)}]
	# a missing top-level object (spec.fix): added with the one member
	return [{"op": "add", "path": "/fix", "value": {parts[1]: round4(value)}}] if parts.size() == 2 and parts[0] == "fix" else null

## The patch for one fix, or null when it does not apply or changes nothing.
static func patch_of(fix: Dictionary, x: X, user: Dictionary) -> Variant:
	var ops: Variant = fix.ops.call(user) if fix.has("ops") else _channel_patch(x, user, fix) if fix.has("channel") else _path_patch(user, fix) if fix.has("path") else null
	if ops == null: return null
	var got := Patch.apply_patch(user, ops)
	return null if got.error != "" or Patch.same(got.doc, user) else ops

static func attach(groups: Array, x: X, user: Variant) -> void:
	if not user is Dictionary: return
	for g: Dictionary in groups:
		if not g.has("fix"): continue
		var ops: Variant = patch_of(g.fix, x, user)
		if ops == null: continue
		g.patch = ops
		var more: Array = g.fix.get("candidates", []).map(func(own: Callable) -> Variant: return patch_of({"ops": own}, x, user)).filter(func(p: Variant) -> bool: return p != null)
		if more.size() > 1: g.candidates = more
