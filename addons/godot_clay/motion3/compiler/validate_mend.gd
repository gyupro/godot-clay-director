extends RefCounted
## Slips the validator corrects instead of refusing the whole spec, when the spec has one reading. They run on the expanded spec (a copy), and each is
## a "corrected: ..." note: a knee pole that points backward is mirrored forward, or left out on a body turned past upright; one of the spec's own
## keys 1..3 frames past the last frame goes on it, unless a key there sets one of its channels; an anchor named <name>_l is <name>_left with every
## reference to it. Ported from CozyClay 3.3.10 src/motion3/compiler/validate-mend.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Common := preload("res://addons/godot_clay/motion3/compiler/validate_common.gd")
const Walk := preload("res://addons/godot_clay/motion3/compiler/walk.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const PAST := 2

static func _own(key: Dictionary) -> bool: return not key.get("src") or str(key.src).begins_with("keys[")
static func name_of(key: Variant, i: int) -> String:
	var src: Variant = JS.field(key, "src"); return "keys[%d]" % i if not src else str(src) if str(src).begins_with("keys[") else "%s key" % src
static func _finite(v: Variant) -> float: return v if JS.is_num(v) else 0.0
static func _readable(k: Variant) -> bool: return k is Dictionary and JS.is_num(k.get("f")) and k.get("set") is Dictionary

static func _mend_knees(spec: Dictionary, notes: Array) -> void:
	var keys := JS.list(spec.get("keys"))
	for i in keys.size():
		for ch: String in ["knee_l", "knee_r"]:
			var v: Variant = JS.field(JS.field(keys[i], "set"), ch)
			if not JS.is_vec3(v) or not v[2] < -0.7 * V.ln(v): continue
			var key: Dictionary = keys[i]; var st := Walk.state_at(keys.filter(_readable), key.f) if JS.is_num(key.get("f")) else {}; var said := "corrected: %s (f%s) %s = %s points backward (knees bend toward +z)" % [name_of(key, i), JS.said(key, "f"), ch, JS.fmt(v)]
			if Pose.tilt_frame(0, _finite(st.get("pitch")), _finite(st.get("roll"))) != null:
				key.set.erase(ch)
				if key.get("step") is Array: key.step = key.step.filter(func(s: Variant) -> bool: return not (s is String and s == ch))
				notes.append(said + " on a body turned past upright, where a pole turns with the body: left out, so the knee follows the poles keyed around it")
			else: key.set[ch] = [v[0], v[1], -v[2]]; notes.append("%s: mirrored forward to %s" % [said, JS.fmt(key.set[ch])])

static func _clamp_last_keys(spec: Dictionary, notes: Array) -> void:
	var frames: Variant = spec.get("frames"); var keys := JS.list(spec.get("keys"))
	if not JS.is_int(frames) or frames < 1: return
	var last := int(frames) - 1; var past := range(keys.size()).filter(func(i: int) -> bool: var k: Variant = keys[i]; return _readable(k) and _own(k) and JS.is_int(k.f) and k.f > last and k.f <= last + 1 + PAST)
	if past.is_empty(): return
	if spec.get("objects") is Dictionary: for o: Variant in spec.objects.values(): if o is Dictionary: for f: Variant in [o.get("grab"), o.get("release")] + JS.list(o.get("keys")).map(func(k: Variant) -> Variant: return JS.field(k, "f")): if JS.is_num(f) and f > last: return
	var taken := {}
	for k: Variant in keys: if _readable(k) and _own(k) and k.f == last: taken.merge(k.set)
	for i: int in JS.sorted_by(past, func(i: int) -> float: return keys[i].f):
		var k: Dictionary = keys[i]
		if k.set.keys().any(func(ch: String) -> bool: return taken.has(ch)): continue
		taken.merge(k.set); notes.append("corrected: %s.f = %s -> %d, the last frame (spec.frames %d runs 0..%d)" % [name_of(k, i), JS.num(k.f), last, int(frames), last]); k.f = last

## value with every anchor:<from> ref, anchor field and w_<from>_l / _r channel (as a string or a key) renamed to `to`.
static func _rename_refs(v: Variant, from: String, to: String) -> Variant:
	if v is String: return "anchor:" + to if v == "anchor:" + from else "w_%s%s" % [to, v.right(2)] if v == "w_%s_l" % from or v == "w_%s_r" % from else v
	if v is Array: return v.map(func(x: Variant) -> Variant: return _rename_refs(x, from, to))
	if not v is Dictionary: return v
	var out := {}
	for k: String in v: out[_rename_refs(k, from, to)] = to if k == "anchor" and v[k] is String and v[k] == from else _rename_refs(v[k], from, to)
	return out

static func _rename_sided(spec: Dictionary, notes: Array) -> void:
	if not spec.get("anchors") is Dictionary: return
	var names: Array = spec.anchors.keys(); var plan := {}
	for name: String in names:
		if not name.ends_with("_l") and not name.ends_with("_r"): continue
		var to := name.left(-2) + ("_left" if name.ends_with("_l") else "_right")
		if not to in names and not to in plan.values(): plan[name] = to
	for from: String in plan:
		var to: String = plan[from]; var anchors := {}
		for field: String in spec.keys(): if field != "anchors": spec[field] = _rename_refs(spec[field], from, to)
		for n: String in spec.anchors: anchors[to if n == from else n] = spec.anchors[n]
		spec.anchors = anchors; notes.append("corrected: anchors.%s -> anchors.%s, and every ref to it (an anchor name may not end in _l or _r; the side goes on its weight channel, w_%s_l / w_%s_r)" % [from, to, to, to])

## The corrections, in place on spec; notes gets one line per correction (keys that differ only in their index share one).
static func mend_spec(spec: Dictionary, notes: Array) -> void:
	var said := []
	# keys past the end move to the last frame first, so a knee is mended on the pose that frame really has
	_clamp_last_keys(spec, said); _mend_knees(spec, said); _rename_sided(spec, said)
	for line: String in Common.merge_problems(said): if not line in notes: notes.append(line)
