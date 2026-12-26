extends RefCounted
## Mechanical input mistakes that are fixed, not refused, because the fix cannot change what was meant; each is one short note. On the expanded spec
## before validation: a goal window partly past the clip is cut to it; an object key with only pos takes the turn of the key before it (else after it, else
## its scene pose); a rot off unit length is normalized; a knee pole sent as a world direction is read in the body frame; a bare name in goals near /
## above that is exactly one ref is that ref. clamp_probe and fit_every do the same for a probe's window and rows.
## Ported from CozyClay 3.3.10 src/motion3/lenient.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Walk := preload("res://addons/godot_clay/motion3/compiler/walk.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Free := preload("res://addons/godot_clay/motion3/free_motion.gd")
const Refs := preload("res://addons/godot_clay/motion3/refs.gd")

static var _kind := RegEx.create_from_string("^[a-z]+:")

static func _range(r: Array) -> String: return "[%s,%s]" % [JS.num(r[0]), JS.num(r[1])]
## Adds text to notes once (search trials expand the same spec again).
static func note(notes: Array, text: String) -> void: if not text in notes: notes.append(text)

## [f0, f1] cut to 0..last when it overlaps it; null when nothing is left or it is not a frame range.
static func clamp_range(r: Variant, last: float) -> Variant:
	if not (r is Array and r.size() == 2 and r.all(JS.is_int) and r[0] <= r[1]): return null
	var lo: float = maxf(0, r[0]); var hi: float = minf(last, r[1]); return [int(lo), int(hi)] if lo <= hi else null

static func _goals(spec: Dictionary, notes: Array) -> void:
	if not JS.is_int(spec.get("frames")): return
	var last := int(spec.frames) - 1; var goals := JS.list(spec.get("goals"))
	for i in goals.size():
		var at: Variant = JS.field(goals[i], "at"); var cut: Variant = clamp_range(at, last)
		if cut == null or (cut[0] == at[0] and cut[1] == at[1]): continue
		note(notes, "goals[%d]%s at %s -> %s: the clip is 0..%d" % [i, " \"%s\"" % JS.text(goals[i].name) if goals[i].get("name") else "", _range(at), _range(cut), last]); goals[i].at = cut

## goals[i].near / above: a bare name with one reading in the expanded spec, rig and scene takes it.
static func _bare_refs(spec: Dictionary, ctx: Dictionary, notes: Array) -> void:
	var goals := JS.list(spec.get("goals"))
	for i in goals.size(): for kind: String in ["near", "above"]:
		var pair := JS.list(JS.field(goals[i], kind))
		for j in pair.size():
			if not pair[j] is String or _kind.search(pair[j]) != null: continue
			var known := Refs.bare_refs(spec, ctx, pair[j])
			if known.size() == 1: note(notes, "corrected: goals[%d].%s[%d] \"%s\" -> \"%s\"" % [i, kind, j, pair[j], known[0]]); pair[j] = known[0]

static func _r3(v: Array) -> Array: return v.map(func(x: float) -> float: return JS.round_to(x, 3))
static func _keyed(k: Variant) -> bool: return k is Dictionary and JS.is_num(k.get("f")) and k.get("set") is Dictionary
## A knee pole sent as a world direction (facing -Z, "forward" is [0, 0, -1]): its body-frame reading at the root yaw.
static func _world_poles(spec: Dictionary, notes: Array) -> void:
	var keys := JS.list(spec.get("keys"))
	for i in keys.size():
		if not _keyed(keys[i]): continue
		for ch: String in ["knee_l", "knee_r"]:
			var v: Variant = keys[i].set.get(ch)
			if not JS.is_vec3(v) or not (V.ln(v) > 1e-6 and v[2] < -0.7 * V.ln(v)): continue
			var yaw: Variant = Walk.state_at(keys.filter(_keyed), keys[i].f).get("yaw")
			if not JS.is_num(yaw) or absf(fmod(fmod(yaw, 360.0) + 540.0, 360.0) - 180.0) < 90: continue
			var body := _r3(V.ry(-yaw, v)); var src := str(keys[i].get("src", ""))
			if body[2] < 0.7 * V.ln(v): continue
			keys[i].set[ch] = body
			note(notes, "corrected: %s (f%s) %s [%s] is a world direction at root yaw %d: body frame [%s] (a pole is +z forward)" % [src if src.begins_with("keys[") else "keys[%d]" % i, JS.num(keys[i].f), ch, JS.text(_r3(v)), JS.round_i(yaw), JS.text(body)])

static func _has_turn(k: Dictionary) -> bool: return k.has("rot") or k.has("aim")
static func _joined(a: Array) -> String: return ",".join(PackedStringArray(a.map(str)))
## A key that gives pos only holds the turn it has: the key before it, else after it, else the scene pose.
static func _fill_turns(id: String, o: Dictionary, scene: Dictionary, notes: Array) -> void:
	var rows := []
	for i in o["keys"].size(): if o["keys"][i] is Dictionary and JS.is_int(o["keys"][i].get("f")): rows.append([o["keys"][i], i])
	rows = JS.sorted_by(rows, func(r: Array) -> float: return r[0].f)
	var missing := rows.filter(func(r: Array) -> bool: return not _has_turn(r[0]) and not r[0].has("roll") and not r[0].has("lean")); var given := rows.filter(func(r: Array) -> bool: return _has_turn(r[0])); var held := []; var rested := []
	if missing.is_empty(): return
	var rest: Variant = scene.get("objects", {}).get(id); var turn := {}
	if rest == null: rest = scene.get("groups", {}).get(id)
	if rest != null:
		var m := Scene.rot64(rest)
		if Carried.is_carried(o): turn = {"aim": [m[1], m[4], m[7]].map(func(x: float) -> float: return JS.round_to(x, 4))}
		else: turn = {"rot": V.quat_of(m)}
	for r: Array in missing:
		var k: Dictionary = r[0]; var before := given.filter(func(e: Array) -> bool: return e[0].f < k.f); var later := given.filter(func(e: Array) -> bool: return e[0].f > k.f)
		if before.is_empty() and later.is_empty():
			if turn.size(): k.merge(turn.duplicate(true)); rested.append(r[1])
			continue
		var from: Dictionary = before[-1][0] if before.size() else later[0][0]; held.append(r[1])
		if from.has("rot"): k.rot = from.rot.duplicate() if from.rot is Array else from.rot
		else: for f: String in ["aim", "roll", "lean"]: if from.has(f): k[f] = from[f]
	if held.size(): note(notes, "objects.%s.keys[%s] had no rot or aim: each holds the turn of the nearest key before it (else after)" % [id, _joined(held)])
	if rested.size(): note(notes, "objects.%s.keys[%s] had no rot or aim: %s" % [id, _joined(rested), "+Y as in the scene, aim [%s]" % JS.text(turn.aim) if turn.has("aim") else "turned as in the scene"])

static func _unit_rots(id: String, o: Dictionary, notes: Array) -> void:
	for i in o["keys"].size():
		var q: Variant = JS.field(o["keys"][i], "rot")
		if not (q is Array and q.size() == 4 and q.all(JS.is_num)): continue
		var n := sqrt(V.qdot(q, q))
		if absf(n - 1.0) <= 0.01 or n <= 0.5 or n >= 2: continue
		o["keys"][i].rot = q.map(func(x: float) -> float: return x / n); note(notes, "objects.%s.keys[%d].rot had length %s: normalized" % [id, i, JS.fixed(n, 3)])

## The fixes above, in place on the expanded spec (a copy).
static func relax_spec(spec: Dictionary, scene: Dictionary, notes: Array, sk: Object) -> Dictionary:
	_goals(spec, notes); _bare_refs(spec, {"sk": sk, "scene": scene}, notes); _world_poles(spec, notes)
	var objects := JS.dict(spec.get("objects"))
	for id: String in objects:
		var o: Variant = objects[id]
		if o is Dictionary and o.get("keys") is Array and (Carried.is_carried(o) or Free.is_free(o)): _fill_turns(id, o, scene, notes); _unit_rots(id, o, notes)
	return spec

## A probe window cut to the take (one frame or [f0, f1]); null when nothing is left.
static func clamp_probe(frames: Variant, last: int, at: String, notes: Array) -> Variant:
	var r: Variant = [frames, frames] if JS.is_int(frames) else frames; var cut: Variant = clamp_range(r, last)
	if cut != null and (cut[0] != r[0] or cut[1] != r[1]): note(notes, "%s.frames %s -> %s: the take is 0..%d" % [at, _range(r), _range(cut), last])
	return cut

## The every a position probe needs to answer at most `most` rows over span frames (the asked one if it fits).
static func fit_every(every: int, span: int, most: int, at: String, notes: Array) -> int:
	if ceili(float(span) / every) <= most: return every
	var fit := ceili(float(span) / most); note(notes, "%s.every %d -> %d: a position probe answers at most %d rows" % [at, every, fit, most]); return fit
