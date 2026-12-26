extends RefCounted
## Goals: what the motion must achieve, measured on the compiled frames: near, above, moved, still or speed, over `at`, for all or any of
## its frames, after or before another goal holds. Ported from CozyClay 3.3.10 src/motion3/qa/goals.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Refs := preload("res://addons/godot_clay/motion3/refs.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const KINDS := ["near", "above", "moved", "still", "speed"]
const DEFAULT_NEED := {"near": 0.05, "above": 0.0, "moved": 0.05, "still": 0.01}
const AT_MOST := ["near", "still"]     # met at value <= need (tol); the others at value >= need (by)
const ONE_REF := ["moved", "still", "speed"]
const MOUTH := "landmark:mouth"
static var _point := RegEx.create_from_string("(?s)^object:(.+)\\.(center|top|base|rim)$")

static func kinds_of(g: Dictionary) -> Array: return KINDS.filter(func(k: String) -> bool: return g.has(k))
static func name_of(g: Dictionary, i: int) -> String: return g.name if g.get("name") != null else "goals[%d]" % i
static func need_of(g: Dictionary, kind: String) -> float: var own: Variant = g.get("tol" if kind in AT_MOST else "by"); return own if own != null else DEFAULT_NEED[kind]
static func _any(g: Dictionary, kind: String) -> bool: return g.get("mode", "any" if kind == "speed" else "all") == "any"
static func _at(g: Dictionary) -> Array: return [int(g.at[0]), int(g.at[1])] if g.at is Array else [int(g.at), int(g.at)]

## moved and still measure the named point of an object ref (its base when none is named), any other ref as it is.
static func moved_ref(ref: String) -> String: return ref if not ref.begins_with("object:") or _point.search(ref) != null else ref + ".base"

## Where the scene put the point of a moved object ref, or null.
static func _scene_point(scene: Dictionary, ref: String) -> Variant:
	var hit := _point.search(moved_ref(ref)); var boxes := Obj.parts_of(scene, hit.get_string(1)).map(func(p: String) -> Dictionary: return scene.objects[p])
	if boxes.is_empty(): return null
	return Refs.opening_of(boxes).o if hit.get_string(2) == "rim" else Refs._boxes_point(boxes, hit.get_string(2))

static func _home_ref(g: Dictionary) -> String: return g.moved if g.has("moved") else g.still

## Where a moved or still goal measures from: an object's point where the scene put it, any other point where it is at `from`.
static func moved_home(m: Motion, g: Dictionary, from: int) -> Variant:
	var ref := _home_ref(g); return _scene_point(m.scene, ref) if ref.begins_with("object:") else Refs.ref_point(m, from, ref)

## The speed of point ref at timeline frame f (m/s): central difference, one-sided at the window's edges.
static func _speed_at(m: Motion, ref: String, f: int) -> Variant:
	var p: Variant = Refs.ref_point(m, f, ref)
	if p == null: return null
	var a: Variant = Refs.ref_point(m, f - 1, ref); var b: Variant = Refs.ref_point(m, f + 1, ref)
	if a != null and b != null: return (b - a).length() * m.fps / 2.0
	var q: Variant = a if a != null else b
	return (p - q).length() * m.fps if q != null else null

static func _top_of(ref: String) -> String: return ref.substr(7, ref.length() - 11) if ref.begins_with("object:") and ref.ends_with(".top") and ref.length() > 11 else ""

## The refs a near goal measures: an object's .top against the mouth is its opening's rim when its highest part is round.
static func near_refs(scene: Dictionary, g: Dictionary) -> Array:
	var near: Array = g.near; var i := 0 if _top_of(near[0]) != "" and near[1] == MOUTH else 1 if _top_of(near[1]) != "" and near[0] == MOUTH else -1
	if i < 0: return near
	var id := _top_of(near[i]); var high: Variant = null
	for p: String in Obj.parts_of(scene, id): var b: Dictionary = scene.objects[p]; if high == null or b.pos.y + 2.0 * b.half.y > high.pos.y + 2.0 * high.half.y: high = b
	if high == null or high.get("renderer") != "cylinder": return near
	var out := near.duplicate(); out[i] = "object:%s.rim" % id
	return out

## What a near goal's .top measured, for its message.
static func _top_note(scene: Dictionary, g: Dictionary) -> String:
	for ref: String in g.near:
		var id := _top_of(ref)
		if id == "": continue
		return " (measured at %s's rim nearest the mouth, object:%s.rim; its .top is its bounding box's top)" % [id, id] if not is_same(near_refs(scene, g), g.near) else " (%s is the top-face centre of its world bounding box; object:%s.rim is its opening, which tilts with it)" % [ref, id]
	return ""

## The measured value of goal g at timeline frame f (m, m/s for speed), or null when a ref is unknown there.
static func _measure(m: Motion, g: Dictionary, kind: String, f: int, home: Variant) -> Variant:
	match kind:
		"near": var refs := near_refs(m.scene, g); return Refs.ref_distance(m, f, refs[0], refs[1])
		"above": var a: Variant = Refs.ref_point(m, f, g.above[0]); var b: Variant = Refs.ref_point(m, f, g.above[1]); return a.y - b.y if a != null and b != null else null
		"speed": return _speed_at(m, g.speed, f)
	var p: Variant = Refs.ref_point(m, f, moved_ref(_home_ref(g))) if home != null else null
	return (p - home).length() if p != null else null

## The goals of one compile and the frames each first holds on.
class Table extends RefCounted:
	const Own := preload("res://addons/godot_clay/motion3/qa/goals.gd")
	var m: Motion; var goals: Array; var names := {}; var last: int; var events := {}; var visiting := {}
	func _init(motion: Motion, list: Array) -> void:
		m = motion; goals = list; last = m.f0 + m.frames.size() - 1
		for j in list.size(): names[Own.name_of(list[j], j)] = j

	## The measured frames of goal g over [a, b]: {rows: [{f, v, short}], from: the frame its point is measured from, or null}.
	func rows_of(g: Dictionary, kind: String, a: int, b: int) -> Dictionary:
		var need := Own.need_of(g, kind); var homed := kind in ["moved", "still"]; var home: Variant = Own.moved_home(m, g, a) if homed else null; var rows := []
		for f in range(maxi(a, m.f0), mini(b, last) + 1):
			var v: Variant = Own._measure(m, g, kind, f, home)
			if v != null: rows.append({"f": f, "v": v, "short": v - need if kind in Own.AT_MOST else need - v})
		return {"rows": rows, "from": a if homed and not Own._home_ref(g).begins_with("object:") else null}

	## The first frame goal j holds; "never", or "unknown" when no frame of it is measured.
	func _event_of(j: int) -> Variant:
		if events.has(j): return events[j]
		if visiting.has(j): return "never"
		visiting[j] = true
		var g: Dictionary = goals[j]; var kinds := Own.kinds_of(g); var w := window_of(j) if kinds.size() else {"skip": true}; var e: Variant = "never" if w.has("wait") else "unknown"
		if w.has("a"):
			var rows: Array = rows_of(g, kinds[0], w.a, w.b).rows
			if rows.size():
				e = "never"
				for r: Dictionary in rows: if r.short <= 0: e = r.f; break
		visiting.erase(j); events[j] = e
		return e

	## The frames goal i measures: `at` cut by after and before {a, b}, or {wait: why} when that leaves none, or {skip}.
	func window_of(i: int) -> Dictionary:
		var g: Dictionary = goals[i]; var at := Own._at(g); var a: int = at[0]; var b: int = at[1]
		for side: String in ["after", "before"]:
			if not g.has(side): continue
			var j: int = names.get(g[side], -1)
			if j < 0 or j == i: return {"wait": "%s \"%s\" names no other goal" % [side, g[side]]}
			var e: Variant = _event_of(j)
			if e is String: return {"skip": true} if e == "unknown" else {"wait": "waits for \"%s\" (%s), which never holds" % [g[side], side]}
			if side == "after": a = maxi(a, e + 1)
			else: b = mini(b, e - 1)
			if a > b: return {"wait": "no frames left %s \"%s\" (it holds first at f%d; at is f%s)" % [side, g[side], e, "%d-f%d" % at if g.at is Array else str(at[0])]}
		return {"a": a, "b": b}

static func _message(name: String, kind: String, row: Dictionary, need: float, any: Array, from: Variant, note: String) -> String:
	var where := "f%d, the best of f%d-f%d" % [row.f, any[0], any[1]] if any.size() else "f%d" % row.f; var v := JS.num(JS.round_to(row.v, 3)); var n := JS.num(need)
	match kind:
		"near": return "%s: %s m at %s (needs <= %s)%s" % [name, v, where, n, note]
		"above": return "%s: %s m above at %s (needs >= %s)" % [name, v, where, n]
		"speed": return "%s: %s m/s at %s (needs >= %s)" % [name, v, where, n]
		"still": return "%s: %s m from %s at %s (needs <= %s)" % [name, v, "its scene pose" if from == null else "f%d" % from, where, n]
	return "%s: moved %s m%s at %s (needs >= %s)" % [name, v, "" if from == null else " from f%d" % from, where, n]

## The frames goal i measures (after and before applied): {a, b}, {wait} or {skip}.
static func goal_window(m: Motion, goals: Array, i: int) -> Dictionary: return Table.new(m, goals).window_of(i)

## {issues, results: [{name, kind, ok, value, at, need}]}; issue frames are indexes of m.frames, results absolute.
static func goal_checks(m: Motion, goals: Array) -> Dictionary:
	var issues := []; var results := []; var x := Table.new(m, goals)
	for i in goals.size():
		var g: Dictionary = goals[i]; var kinds := kinds_of(g)
		if kinds.is_empty(): continue
		var kind: String = kinds[0]; var name := name_of(g, i); var need := need_of(g, kind); var w := x.window_of(i); var at0: int = _at(g)[0]
		if w.has("skip"): continue
		if w.has("wait"):
			results.append({"name": name, "kind": kind, "ok": false, "value": null, "at": null, "need": need})
			if at0 >= m.f0 and at0 <= x.last: issues.append({"kind": "GOAL", "msg": "%s: %s" % [name, w.wait], "frame": at0 - m.f0, "value": 0.01, "limit": 0.0})
			continue
		var read := x.rows_of(g, kind, w.a, w.b); var rows: Array = read.rows
		# a windowed trial compile may not reach `at`; those frames cannot change there
		if rows.is_empty(): continue
		# a point's moved is one value: the farthest it gets from where it was
		if kind == "moved" and read.from != null: rows = [rows.reduce(func(p: Dictionary, r: Dictionary) -> Dictionary: return r if r.v > p.v else p)]
		var any := _any(g, kind); var pick: Dictionary = rows[0]
		for r: Dictionary in rows: if r.short < pick.short if any else r.short > pick.short: pick = r
		results.append({"name": name, "kind": kind, "ok": pick.short <= 0, "value": JS.round_to(pick.v, 3), "at": pick.f, "need": need})
		if pick.short <= 0: continue
		var note := _top_note(m.scene, g) if kind == "near" else ""; var span: Array = [w.a, w.b] if any and g.at is Array and w.a != w.b else []
		for r: Dictionary in ([pick] if any else rows.filter(func(q: Dictionary) -> bool: return q.short > 0)):
			issues.append({"kind": "GOAL", "msg": _message(name, kind, r, need, span, read.from, note), "frame": r.f - m.f0, "value": maxf(1e-4, JS.round_to(r.short, 4)), "limit": 0.0})
	return {"issues": issues, "results": results}
