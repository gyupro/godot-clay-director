extends RefCounted
## The compiled motion as beats, at most 12, by their first frame: {beat: a skill's name | "walk" | "keys", src, f: [first, last], end: {root, yaw, hand_l,
## hand_r, on_l, on_r} (the pose at f[1]; on_*: the "object:<id>" that hand holds, else the "anchor:<a>" it is on), planted: {l, r: [[f0, f1], ...]} (the
## heel or the ball low and still, 3 frames or more, at most 4 per foot), events: [{f, object, event: "grab" | "release" | "show" | "hide"}]}.
## Ported from CozyClay 3.3.10 src/motion3/timeline.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const MAX_BEATS := 12
const PER_FOOT := 4
const MIN_PLANT := 3
const STILL_Y := 0.0005
const SIDES := {"l": "Left", "r": "Right"}

static func _vec(p: Vector3) -> Array: return [JS.round_to(p.x, 3), JS.round_to(p.y, 3), JS.round_to(p.z, 3)]

## The beats' frame ranges before their poses are read: the skills run, the generators, and the runs of keys neither covers; a retime moves them.
static func _beats(m: Motion, used: Array, spec: Dictionary) -> Array:
	var out := []; var gens := JS.list(spec.get("generators")); var loose := []
	for i in used.size(): out.append({"beat": used[i].skill, "src": "use[%d]" % i, "f": [used[i].f0, used[i].get("end", used[i].f0)]})
	for i in gens.size(): var g: Dictionary = gens[i]; out.append({"beat": g.type, "src": "generators[%d]" % i, "f": [g.f0, g.f0 + 16 + g.get("steps", 8) * g.get("period", 20) + 18]})
	for k: Dictionary in spec.get("keys", []): if not k.f in loose and not out.any(func(b: Dictionary) -> bool: return k.f >= b.f[0] and k.f <= b.f[1]): loose.append(k.f)
	loose.sort(); var run: Variant = null
	for f: float in loose:
		if run != null and not out.any(func(b: Dictionary) -> bool: return b.src != "keys" and b.f[1] > run.f[1] and b.f[0] < f): run.f[1] = f
		else: run = {"beat": "keys", "src": "keys", "f": [f, f]}; out.append(run)
	for b: Dictionary in out: b.f = b.f.map(func(f: float) -> int: return clampi(JS.round_i(m.mapped(f)), 0, m.frame_count - 1))
	return JS.sorted_by(out, func(b: Dictionary) -> float: return b.f[0]).slice(0, MAX_BEATS)

## Per timeline frame whether that foot's heel or ball is low and still.
static func _flags(m: Motion, side: String) -> PackedByteArray:
	var out := PackedByteArray(); out.resize(m.frame_count); var soles := range(m.frames.size()).map(func(i: int) -> Dictionary: return Ground.ground_sole(m, i, side))
	for i in soles.size():
		var j := i - 1 if i > 0 else i + 1
		if j >= soles.size(): continue
		for part: String in ["heel", "ball"]:
			var p: Vector3 = soles[i][part]; var q: Vector3 = soles[j][part]
			if p.y < Checks.LIMITS.plantH and absf(p.y - q.y) < STILL_Y and Vector2(p.x - q.x, p.z - q.z).length() <= Checks.LIMITS.slide: out[m.f0 + i] = 1
	return out

static func _planted(flags: PackedByteArray, f: Array) -> Array:
	var runs := []; var start := -1
	for i in range(f[0], f[1] + 2):
		var on: bool = i <= f[1] and flags[i] == 1
		if on and start < 0: start = i
		if not on and start >= 0:
			if i - start >= MIN_PLANT: runs.append([start, i - 1])
			start = -1
	if runs.size() <= PER_FOOT: return runs
	var inner := JS.sorted_by(runs.slice(1, -1), func(r: Array) -> float: return -(r[1] - r[0])).slice(0, PER_FOOT - 2)
	return JS.sorted_by([runs[0]] + inner + [runs[-1]], func(r: Array) -> float: return r[0])

## Every grab, release, show and hide of the take.
static func _events(m: Motion, spec: Dictionary) -> Array:
	var out := []; var objects: Dictionary = spec.get("objects", {}); var owners := {}
	for id: String in objects:
		var o: Variant = objects[id]; var shown: Variant = JS.field(o, "visible")
		if shown is String: owners.get_or_add(shown, []).append(id)
		for f in range(1, m.frame_count):
			var was := Obj.in_hand_at(o, f - 1); var now := Obj.in_hand_at(o, f)
			if now and not was: out.append({"f": f, "object": id, "event": "grab"})
			if was and not now: out.append({"f": f - 1, "object": id, "event": "release"})
	for ch: String in owners.keys() + m.baked.keys().filter(func(c: String) -> bool: return c.ends_with("_vis") and not owners.has(c)):
		var v: Variant = m.baked.get(ch)
		if not v is PackedFloat64Array: continue
		for f in range(1, m.frame_count): if (v[f - 1] > 0.5) != (v[f] > 0.5): for object: String in owners.get(ch, [ch]): out.append({"f": f, "object": object, "event": "show" if v[f] > 0.5 else "hide"})
	return JS.sorted_by(out, func(e: Dictionary) -> float: return e.f)

## "object:<id>" held by hand k at f, else the "anchor:<a>" with the largest weight over 0.5, else null.
static func _on(spec: Dictionary, c: Dictionary, k: String, f: int) -> Variant:
	var objects: Dictionary = spec.get("objects", {}); var best: Variant = null; var most := 0.5
	for id: String in objects: if Obj.in_hand_at(objects[id], f) and JS.field(JS.field(spec.get("props"), objects[id].prop), "hand") == k: return "object:" + id
	for ch: String in c: if Ch.is_weight(ch) and ch.ends_with("_" + k) and c[ch] > most: best = "anchor:" + ch.substr(2, ch.length() - 4); most = c[ch]
	return best

static func _end(m: Motion, spec: Dictionary, f: int) -> Variant:
	var fr: Variant = m.own_frame(f)
	if fr == null: return null
	var at := func(bone: String) -> Array: return _vec(fr.s.P[m.sk.index[bone]])
	return {"root": at.call("Hips"), "yaw": JS.round_to(fr.c.get("yaw", 0.0), 1), "hand_l": at.call("LeftHand"), "hand_r": at.call("RightHand"), "on_l": _on(spec, fr.c, "l", f), "on_r": _on(spec, fr.c, "r", f)}

## The entries of motion m. used: the skills expand_use ran; spec: the expanded spec.
static func timeline_of(m: Motion, used: Array, spec: Dictionary) -> Array:
	var beats := _beats(m, used, spec)
	if beats.is_empty(): return []
	var flags := {}; var events := _events(m, spec)
	for k: String in SIDES: flags[k] = _flags(m, SIDES[k])
	return beats.map(func(b: Dictionary) -> Dictionary: return b.merged({"end": _end(m, spec, b.f[1]), "planted": {"l": _planted(flags.l, b.f), "r": _planted(flags.r, b.f)}, "events": events.filter(func(e: Dictionary) -> bool: return e.f >= b.f[0] and e.f <= b.f[1])}))
