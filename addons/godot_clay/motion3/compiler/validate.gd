extends RefCounted
## Strict spec validation with exact messages, run before every compile (after skills expand, with open parameters at a trial value). Every problem
## is listed at once, one per line (those that differ only in their first index share a line), so they are fixed in one edit.
## Ported from CozyClay 3.3.10 src/motion3/compiler/validate.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const Fields := preload("res://addons/godot_clay/motion3/schema/fields.gd")
const Common := preload("res://addons/godot_clay/motion3/compiler/validate_common.gd")
const Mend := preload("res://addons/godot_clay/motion3/compiler/validate_mend.gd")
const Parts := preload("res://addons/godot_clay/motion3/compiler/validate_parts.gd")
const MAX_ERRORS := 12
const MAX_FOUND := 60
const FLOW := ["smooth", "lag", "overlap", "headLead"]
const LAG := ["spine", "head", "arms"]
const AUTO := ["knee", "foot", "arms", "look"]

static func names(list: Array) -> String: return ", ".join(PackedStringArray(list))

## Channels other than the body's own: hinge, visible and level channels, channels a check names, spec.channels.
static func custom_channels(spec: Dictionary) -> Array:
	var out := []; var put := func(ch: Variant) -> void: if ch is String and ch != "" and not ch in out: out.append(ch)
	for ch: Variant in JS.list(spec.get("channels")): put.call(ch)
	for o: Variant in JS.dict(spec.get("objects")).values(): for f: String in ["channel", "visible", "level"]: put.call(JS.field(o, f))
	var c := JS.dict(spec.get("checks"))
	for n: String in ["contacts", "orient", "below", "clearance"]: for k: Variant in JS.list(c.get(n)): put.call(JS.field(k, "when"))
	for k: Variant in JS.list(c.get("appear")): put.call(JS.field(k, "channel"))
	return out

static func _check_value(err: Callable, at: String, ch: String, set_: Dictionary) -> void:
	var v: Variant = set_[ch]
	if ch in Vocab.VEC_CHANNELS:
		if not JS.is_vec3(v): err.call("%s %s must be [x, y, z] (3 finite numbers), got %s" % [at, ch, JS.fmt(v)]); return
		if ch in Vocab.POLE_CHANNELS:
			var l := V.ln(v)
			if l < 1e-6: err.call("%s %s = %s has no direction; a pole is a %s" % [at, ch, JS.fmt(v), Vocab.CONVENTIONS.pole]); return
			if ch.begins_with("knee") and v[2] < -0.7 * l: err.call("%s %s = %s points backward; knees bend toward +z. A pole is a %s" % [at, ch, JS.fmt(v), Vocab.CONVENTIONS.pole])
		if ch.begins_with("foot") and v[1] < 0.04: err.call("%s %s y = %s puts the ankle into the floor; foot_* is the %s" % [at, ch, JS.num(v[1]), Vocab.CONVENTIONS.foot])
		return
	if ch in Vocab.MAP_CHANNELS:
		var all := names(Vocab.FINGER_PRESETS)
		if not v is Dictionary: err.call("%s %s must be { preset: weight }, presets %s; got %s" % [at, ch, all, JS.fmt(v)]); return
		for p: String in v:
			if not p in Vocab.FINGER_PRESETS: err.call("%s %s preset \"%s\" is unknown%s (presets: %s)" % [at, ch, p, Vocab.did_you_mean(p, Vocab.FINGER_PRESETS), all])
			elif not (JS.is_num(v[p]) and v[p] >= 0 and v[p] <= 1): err.call("%s %s.%s must be a weight within 0..1, got %s" % [at, ch, p, JS.fmt(v[p])])
		return
	if not JS.is_num(v): err.call("%s %s must be a finite number%s, got %s" % [at, ch, " (degrees; %s)" % Vocab.CONVENTIONS.yaw if ch == "yaw" else " (%s)" % Vocab.CONVENTIONS.fyaw if ch.begins_with("fyaw") else "", JS.fmt(v)]); return
	var r: Variant = Vocab.range_of(ch)
	if r != null and (v < r[0] or v > r[1]): err.call("%s %s = %s is outside %s..%s (%s)" % [at, ch, JS.num(v), JS.num(r[0]), JS.num(r[1]), r[2]])

static func _last_of(r: Variant) -> Variant: return r[1] if r is Array and r.size() > 1 else null if r is Array else r

## The advice a frame past the end gets: the length every frame the spec names needs, and frames: "auto" when keys and walks alone need it.
static func _past_end(spec: Dictionary, frames: int) -> String:
	var counted := JS.list(spec.get("keys")).map(func(k: Variant) -> Variant: return JS.field(k, "f")) + JS.list(spec.get("generators")).map(func(g: Variant) -> Variant: return JS.field(g, "f0"))
	var c := JS.dict(spec.get("checks")); var windows := []
	for n: String in ["contacts", "orient", "below"]: for k: Variant in JS.list(c.get(n)): windows.append(_last_of(JS.field(k, "when")))
	for k: Variant in JS.list(c.get("clearance")): windows.append(_last_of(JS.field(k, "frames")))
	for g: Variant in JS.list(spec.get("goals")): windows.append(_last_of(JS.field(g, "at")))
	var most := 0; var need := frames - 1
	for f: Variant in counted: if JS.is_int(f): most = maxi(most, int(f))
	for f: Variant in counted + windows: if JS.is_int(f): need = maxi(need, int(f))
	return "; set frames >= %d%s" % [need + 1, " or frames: \"auto\"" if most >= need else ""]

static func _keys(spec: Dictionary, err: Callable, frames: int, unknown: Callable, past: String) -> void:
	if spec.has("keys") and not spec.keys is Array: err.call("spec.keys must be an array of { f, set, step? }"); return
	var anchors: Array = JS.dict(spec.get("anchors")).keys(); var custom := custom_channels(spec); var known: Array = Vocab.VEC_CHANNELS + Vocab.NUM_CHANNELS + Vocab.MAP_CHANNELS + custom; var keys: Array = spec.get("keys", [])
	for a: String in anchors: known += ["w_%s_l" % a, "w_%s_r" % a]
	for i in keys.size():
		var key: Variant = JS.dict(keys[i]) if keys[i] is Array else keys[i]; var name := Mend.name_of(key, i)
		if not key is Dictionary: err.call("%s must be { f, set, step? }" % name); continue
		for field: String in key: if not field in Fields.KEY_FIELDS: unknown.call("%s has unknown field \"%s\"%s; a key is { f, set, step? }" % [name, field, Vocab.suggest_field(field, Fields.KEY_FIELDS)])
		if not JS.is_int(key.get("f")): err.call("%s.f must be an integer frame, got %s" % [name, JS.got(key, "f")]); continue
		if key.f < 0 or key.f > frames - 1: err.call("%s.f = %s is outside 0..%d (spec.frames %d)%s" % [name, JS.num(key.f), frames - 1, frames, past if key.f > 0 else ""])
		var at := "%s (f%s)" % [name, JS.num(key.f)]
		if not key.get("set") is Dictionary: err.call("%s needs set: { channel: value }" % at); continue
		for ch: String in key.set:
			var anchor := ch.substr(2, ch.length() - 4) if ch.begins_with("w_") and ch.length() > 4 and Vocab.is_sided(ch) else ""
			if anchor != "" and not anchor in anchors: err.call("%s sets %s, but there is no anchor \"%s\"%s" % [at, ch, anchor, Vocab.did_you_mean(ch, known)])
			elif anchor != "" or ch in Vocab.VEC_CHANNELS or ch in Vocab.NUM_CHANNELS or ch in Vocab.MAP_CHANNELS: _check_value(err, at, ch, key.set)
			elif ch in custom or ch.ends_with("_vis"):
				if not JS.is_num(key.set[ch]): err.call("%s %s must be a finite number, got %s" % [at, ch, JS.fmt(key.set[ch])])
			else: err.call("%s sets unknown channel \"%s\"%s" % [at, ch, Vocab.did_you_mean(ch, known)])
		var step: Variant = key.get("step")
		for ch: Variant in step if step is Array else Array(step.split("")) if step is String else []: if not (ch is String and key.set.has(ch)): err.call("%s step names \"%s\", which this key does not set" % [at, JS.text(ch)])
		if key.has("step") and not step is Array: err.call("%s step must be an array of channel names" % at)

## spec.flow: false, or {smooth?, lag?: false | 0..6 frames | {spine?, head?, arms?}, overlap?: bool | 0..2, headLead?: bool | 0..12 frames}.
static func _flow(spec: Dictionary, err: Callable, unknown: Callable) -> void:
	if not spec.has("flow") or JS.same(spec.flow, false): return
	var flow: Variant = spec.flow
	if not flow is Dictionary: err.call("spec.flow must be false or { smooth?, lag?, overlap?, headLead? }, got %s" % JS.fmt(flow)); return
	for k: String in flow: if not k in FLOW: unknown.call("spec.flow has unknown field \"%s\" (fields: %s)" % [k, names(FLOW)])
	if flow.has("smooth") and not flow.smooth is bool: err.call("spec.flow.smooth must be true or false, got %s" % JS.fmt(flow.smooth))
	var o: Variant = flow.get("overlap"); var h: Variant = flow.get("headLead"); var lag: Variant = flow.get("lag")
	if flow.has("overlap") and not o is bool and not (JS.is_num(o) and o >= 0 and o <= 2): err.call("spec.flow.overlap must be true, false or a scale 0..2, got %s" % JS.fmt(o))
	if flow.has("headLead") and not h is bool and not (JS.is_int(h) and h >= 0 and h <= 12): err.call("spec.flow.headLead must be true, false or 0..12 whole frames, got %s" % JS.fmt(h))
	var ok := func(v: Variant) -> bool: return JS.is_num(v) and v >= 0 and v <= 6
	if not flow.has("lag") or JS.same(lag, false) or ok.call(lag): return
	if not lag is Dictionary: err.call("spec.flow.lag must be false, 0..6 frames or { spine?, head?, arms? }, got %s" % JS.fmt(lag)); return
	for k: String in lag:
		if not k in LAG: unknown.call("spec.flow.lag has unknown field \"%s\" (fields: %s)" % [k, names(LAG)])
		elif not ok.call(lag[k]): err.call("spec.flow.lag.%s must be 0..6 frames, got %s" % [k, JS.fmt(lag[k])])

## spec.auto and spec.look [{f, at}].
static func _auto(spec: Dictionary, err: Callable, unknown: Callable) -> void:
	var a: Variant = spec.get("auto")
	if spec.has("auto") and not JS.same(a, false):
		if not a is Dictionary: err.call("spec.auto must be false or { knee?, foot?, arms?, look? } (each true or false), got %s" % JS.fmt(a))
		else: for k: String in a:
			if not k in AUTO: unknown.call("spec.auto has unknown field \"%s\" (fields: %s)" % [k, names(AUTO)])
			elif not a[k] is bool: err.call("spec.auto.%s must be true or false, got %s" % [k, JS.fmt(a[k])])
	if not spec.has("look"): return
	if not spec.look is Array: err.call("spec.look must be [{ f, at }] (or set look in a key), got %s" % JS.fmt(spec.look)); return
	for i in spec.look.size():
		var l: Variant = spec.look[i]
		if not l is Dictionary or not JS.is_int(l.get("f")): err.call("spec.look[%d] must be { f: frame, at }, got %s" % [i, JS.fmt(l)]); continue
		var at: Variant = l.get("at"); var text: String = at if at is String else ""; var named := (text.begins_with("object:") or text.begins_with("anchor:")) and text.length() > 7
		if not ((at == null and l.has("at")) or JS.is_vec3(at) or named): err.call("spec.look[%d].at must be \"object:<id>\", \"anchor:<name>\", [x, y, z] or null, got %s" % [i, JS.got(l, "at")])
		elif text.begins_with("anchor:") and not JS.has_field(spec.get("anchors"), text.substr(7)): err.call("spec.look[%d].at names anchor \"%s\", which spec.anchors does not have" % [i, text.substr(7)])

## Every problem of an expanded spec as one "MOTION_SPEC_INVALID: ..." text, or "" when there is none. opts: sk, scene (its ids are checked when
## given), lenient (a saved take compiled again: unknown fields pass), problems (found before, listed first), notes (an array: slips with one
## reading are corrected on spec first, each a line in it; validate_mend.gd).
static func validate_spec(spec: Variant, opts := {}) -> String:
	if not spec is Dictionary: return "MOTION_SPEC_INVALID: spec must be an object"
	var errors: Array = opts.get("problems", []).duplicate(); var err := func(text: String) -> void: if errors.size() < MAX_FOUND: errors.append(text)
	var unknown := (func(_text: String) -> void: pass) if opts.get("lenient") else err; var s: Dictionary = spec
	if opts.get("notes") is Array: Mend.mend_spec(s, opts.notes)
	if not JS.same(s.get("schema"), "cozyclay.motion-spec.v1"): err.call("spec.schema must be \"cozyclay.motion-spec.v1\", got %s" % JS.got(s, "schema"))
	for k: String in s: if not k in Fields.SPEC_FIELDS: unknown.call("spec.%s is not a spec field%s (fields: %s)" % [k, Vocab.did_you_mean(k, Fields.SPEC_FIELDS), names(Fields.SPEC_FIELDS)])
	if s.has("fps") and not (JS.is_num(s.fps) and s.fps == 24): err.call("spec.fps must be 24, the timeline rate, got %s" % JS.fmt(s.fps))
	_flow(s, err, unknown); _auto(s, err, unknown)
	if s.has("fill") and not s.fill is bool: err.call("spec.fill must be true or false (false: motion.compile does not fill between key poses with MotionBricks), got %s" % JS.fmt(s.fill))
	var whole := JS.is_int(s.get("frames"))
	if not whole or s.frames < 1 or s.frames > 20000: err.call("spec.frames must be an integer 1..20000 or \"auto\", got %s" % JS.got(s, "frames"))
	var frames := int(s.frames) if whole else 20000; var past := _past_end(s, frames) if whole else ""
	_keys(s, err, frames, unknown, past)
	Parts.validate_parts(s, err, {"sk": opts.get("sk"), "scene": opts.get("scene"), "frames": frames, "unknown": unknown, "past": past})
	if errors.is_empty(): return ""
	var lines := Common.merge_problems(errors); var full := errors.size() >= MAX_FOUND; var over := lines.size() > MAX_ERRORS
	return "MOTION_SPEC_INVALID: " + "\n".join(PackedStringArray(lines.slice(0, MAX_ERRORS))) + ("\n(%s%s more problems not listed)" % [str(lines.size() - MAX_ERRORS) if over else "more", "+" if full else ""] if over or full else "")
