extends RefCounted
## Measurements asked for on a compile: at most 16 probes {name?, distance: [refA, refB] | position: ref, frames?: [f0, f1] or a frame, every?}, each checked
## first, every problem in one refusal. Bone names may be loose ("hips", "hand_l"). A window partly past the take is cut to it, a position probe's
## every grows to fit 16 rows; both leave a note. Ported from CozyClay 3.3.10 src/motion3/probes.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const Fields := preload("res://addons/godot_clay/motion3/schema/fields.gd")
const Refs := preload("res://addons/godot_clay/motion3/refs.gd")
const Bones := preload("res://addons/godot_clay/motion3/bones.gd")
const Lenient := preload("res://addons/godot_clay/motion3/lenient.gd")
const MAX_PCOATS := 16
const MAX_ROWS := 16
const MAX_ERRORS := 12
const SHAPE := "{ name, distance: [refA, refB] | position: ref, frames: [f0, f1], every }"

## joint: and bone: refs with the rig's own bone name ("joint:hips" -> "joint:Hips").
static func _exact(sk: Object, ref: String) -> String:
	for kind: String in ["joint:", "bone:"]: if ref.begins_with(kind): var b: String = Bones.resolve_bone(sk, ref.trim_prefix(kind)).bone; return kind + b if b != "" else ref
	return ref

## One probe checked: {name, kind, refs, range, every}, or null.
static func _check(m: Motion, p: Variant, i: int, ctx: Dictionary, err: Callable, names: Dictionary) -> Variant:
	var at := "probes[%d]" % i; var last := m.frame_count - 1
	if not p is Dictionary: err.call("%s must be %s" % [at, SHAPE]); return null
	for k: String in p: if not k in Fields.PCOAT_FIELDS: err.call("%s has unknown field \"%s\"%s; a probe is %s" % [at, k, Vocab.did_you_mean(k, Fields.PCOAT_FIELDS), SHAPE])
	var name: Variant = p.name if p.get("name") != null else at
	if not name is String or name == "": err.call("%s.name must be a non-empty string, got %s" % [at, JS.got(p, "name")])
	elif names.has(name): err.call("%s.name \"%s\" is already used by %s; probe names must differ" % [at, name, names[name]])
	else: names[name] = at
	if p.has("distance") == p.has("position"): err.call("%s needs exactly one of distance: [refA, refB] or position: ref" % at); return null
	var far: bool = p.has("distance"); var refs: Variant = p.distance if far else [p.position]
	if far and not (refs is Array and refs.size() == 2 and refs[0] is String and refs[1] is String): err.call("%s.distance must be [refA, refB], two point refs, got %s" % [at, JS.fmt(p.distance)]); return null
	if not far and not p.position is String: err.call("%s.position must be a point ref, got %s" % [at, JS.fmt(p.position)]); return null
	var good := true
	for j in refs.size(): good = Refs.check_ref(ctx.spec, err, {"sk": m.sk, "scene": m.scene}, "%s.distance[%d]" % [at, j] if far else at + ".position", refs[j]) and good
	var r: Variant = Lenient.clamp_probe(p.frames, last, at, ctx.notes) if p.has("frames") else [0, last]
	if r == null: err.call("%s.frames must be [f0, f1], integer frames within 0..%d with f0 <= f1, got %s" % [at, last, JS.fmt(p.frames)])
	if p.has("every") and not (JS.is_int(p.every) and p.every >= 1): err.call("%s.every must be a positive integer, got %s" % [at, JS.fmt(p.every)]); return null
	if not good or r == null: return null
	var span: int = r[1] - r[0] + 1; var every := int(p.every) if p.has("every") else 1 if far else ceili(float(span) / MAX_ROWS)
	return {"name": name, "kind": "distance" if far else "position", "refs": refs.map(func(x: String) -> String: return _exact(m.sk, x)), "range": r, "every": every if far else Lenient.fit_every(every, span, MAX_ROWS, at, ctx.notes)}

static func _distance(m: Motion, p: Dictionary) -> Dictionary:
	var lo := INF; var hi := -INF; var lo_at := 0; var hi_at := 0; var sum := 0.0; var n := 0; var first := 0.0; var last := 0.0
	for f: int in range(p.range[0], p.range[1] + 1, p.every):
		var d: Variant = Refs.ref_distance(m, f, p.refs[0], p.refs[1])
		if d == null or not is_finite(d): continue
		if d < lo: lo = d; lo_at = f
		if d > hi: hi = d; hi_at = f
		if n == 0: first = d
		sum += d; n += 1; last = d
	if n == 0: return {"min": null, "minAt": null, "max": null, "maxAt": null, "mean": null, "first": null, "last": null}
	return {"min": JS.round_to(lo, 6), "minAt": lo_at, "max": JS.round_to(hi, 6), "maxAt": hi_at, "mean": JS.round_to(sum / n, 6), "first": JS.round_to(first, 6), "last": JS.round_to(last, 6)}

static func _position(m: Motion, p: Dictionary) -> Dictionary:
	var rows := []
	for f: int in range(p.range[0], p.range[1] + 1, p.every): var q: Variant = Refs.ref_point(m, f, p.refs[0]); rows.append({"f": f, "p": [JS.round_to(q.x, 4), JS.round_to(q.y, 4), JS.round_to(q.z, 4)] if q != null else null})
	return {"at": rows}

## {probes: {name: result}} or {error}. spec: the expanded spec; notes gets the windows cut and every grown.
static func run_probes(m: Motion, probes: Variant, spec: Dictionary, notes := []) -> Dictionary:
	var errors := []; var err := func(text: String) -> void: if errors.size() < MAX_ERRORS: errors.append(text)
	var list := []; var names := {}; var out := {}
	if not probes is Array: err.call("probes must be an array of %s" % SHAPE)
	elif probes.size() > MAX_PCOATS: err.call("probes has %d entries; at most %d per compile" % [probes.size(), MAX_PCOATS])
	else: for i in probes.size(): var p: Variant = _check(m, probes[i], i, {"spec": spec, "notes": notes}, err, names); if p != null: list.append(p)
	if errors.size(): return {"error": "MOTION_SPEC_INVALID: " + "\n".join(PackedStringArray(errors)) + ("\n(more problems not listed)" if errors.size() >= MAX_ERRORS else "")}
	for p: Dictionary in list: out[p.name] = _distance(m, p) if p.kind == "distance" else _position(m, p)
	return {"probes": out}
