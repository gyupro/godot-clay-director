extends RefCounted
## What may be left to the compiler before a spec is corrected and validated. A spec that uses none of it comes back as it is.
##   tempo   a key gives `after: "fast" | "normal" | "slow" | <frames>` instead of f: the previous key's frame plus a gap sized from how far its channels move
##   names   a key may carry `name`; a frame field written "@name" or "@name+3" reads that key's frame
##   frames  left out = "auto";  root [x, z]: the hips' height is the standing one, lowered by the reach fixes
##   look    a key's set.look ("object:<id>", "anchor:<name>", [x, y, z] or null) moves to spec.look (compiler/auto.gd)
## Ported from CozyClay 3.3.10 src/motion3/auto-spec.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const DESIGN := {"root": 0.9, "foot": 1.1, "hand": 1.2}   # m/s
const DEG := 110.0                 # deg/s
const OTHER := 0.5                 # s for a key with no measured move
const TEMPO := {"fast": 0.6, "normal": 1.0, "slow": 1.6}
const MIN_GAP := 4
const MAX_GAP := 96

static var _name := RegEx.create_from_string("^@([A-Za-z][\\w-]*)\\s*(?:([+-])\\s*(\\d+))?$")

## Seconds a key's move takes at normal tempo: the slowest of its channels against the state the keys before left.
static func _seconds(set_: Dictionary, state: Dictionary) -> float:
	var t := 0.0; var some := false
	for ch: String in set_:
		var v: Variant = set_[ch]; var was: Variant = state.get(ch); var fam := Vocab.family(ch)
		if v is Array and was is Array:
			if not DESIGN.has(fam): continue
			var a: Array = _ground(v) if fam == "root" else v; var b: Array = _ground(was) if fam == "root" else was; var sum := 0.0
			for i in a.size(): sum += pow(JS.number(a[i]) - (JS.number(b[i]) if i < b.size() and (b[i] is not float or not is_nan(b[i])) else 0.0), 2)
			# a place that is none: no time can be told from it, so this key and all after it stand at no frame
			if is_nan(sum): return NAN
			t = maxf(t, sqrt(sum) / DESIGN[fam]); some = true
		elif JS.is_num(v) and JS.is_num(was) and not (ch.begins_with("w_") or ch.begins_with("armw_") or ch.begins_with("arm_")): t = maxf(t, absf(v - was) / DEG); some = true
	return t if some else OTHER

static func _ground(v: Array) -> Array: var i := 1 if v.size() == 2 else 2; return [v[0] if v.size() else NAN, v[i] if i < v.size() else NAN]

static func _untimed(k: Variant) -> bool: return k is Dictionary and (k.has("after") or (not k.has("f") and k.get("set")))

## The keys with their frames, and the frames of the named ones in `names`.
static func _timed(keys: Array, fps: float, names: Dictionary) -> Array:
	if not keys.any(_untimed):
		for k: Variant in keys: if k is Dictionary and k.get("name") is String and JS.is_int(k.get("f")): names[k.name] = int(k.f)
		return keys
	var state := {}; var out := []; var prev := -1; var lost := false      # lost: a key whose time cannot be told, and all after it
	for key: Variant in keys:
		if not key is Dictionary: out.append(key); continue
		var rest: Dictionary = key.duplicate(); var after: Variant = key.get("after"); var set_ := JS.dict(key.get("set")); var f: Variant = key.get("f"); rest.erase("after"); rest.erase("name")
		if not JS.is_int(f):
			var s := 0.0 if JS.is_num(after) else _seconds(set_, state); lost = prev >= 0 and (lost or is_nan(s)); s = 0.0 if is_nan(s) else s
			var gap := JS.round_i(after) if JS.is_num(after) else JS.round_i(s * (TEMPO.get(after, 1.0) if after is String else 1.0) * fps)
			f = NAN if lost else prev + clampi(gap, MIN_GAP, MAX_GAP) if prev >= 0 else JS.round_i(after) if JS.is_num(after) else 0
		if not is_nan(f): f = int(f); prev = maxi(maxi(prev, 0), f)
		if key.get("name") is String: names[key.name] = f
		state.merge(set_, true); rest.f = f; out.append(rest)
	return out

## Every "@name[+n]" string outside key values as the frame it names.
static func _replace(v: Variant, names: Dictionary, in_set := false) -> Variant:
	if v is String and not in_set:
		var m := _name.search(v)
		if m == null or not names.has(m.get_string(1)): return v
		return names[m.get_string(1)] + (m.get_string(3).to_int() * (-1 if m.get_string(2) == "-" else 1) if m.get_string(2) != "" else 0)
	if v is Array: return v.map(func(x: Variant) -> Variant: return _replace(x, names, in_set))
	if not v is Dictionary: return v
	var out := {}
	for k: Variant in v: out[k] = _replace(v[k], names, in_set or (k is String and k == "set"))
	return out

static func _uses(k: Variant) -> bool:
	if not k is Dictionary: return false
	var set_ := JS.dict(k.get("set")); return _untimed(k) or k.has("name") or (set_.get("root") is Array and set_.root.size() == 2) or set_.has("look")

## spec with tempo, names, frames, root [x, z] and look resolved (spec itself when it used none of them).
static func auto_spec(spec: Variant, sk: Object) -> Variant:
	if not spec is Dictionary: return spec
	var own: bool = spec.get("keys") is Array and spec["keys"].any(_uses)
	if not own and spec.has("frames"): return spec
	var s: Dictionary = spec.duplicate()
	if not s.has("frames"): s.frames = "auto"
	if not own: return s
	var names := {}; var timed := _timed(s["keys"], float(s.fps) if JS.is_num(s.get("fps")) else 24.0, names); var look := JS.list(s.get("look")).duplicate(); var keys := []; var stand: float = sk.rest64[sk.index.Hips][1] if sk != null else 1.0
	for k: Variant in timed:
		if not k is Dictionary or not k.get("set") is Dictionary: keys.append(k); continue
		var rest: Dictionary = k.duplicate(); var set_: Dictionary = k.set.duplicate(); var r: Variant = set_.get("root"); rest.erase("name")
		if r is Array and r.size() == 2 and r.all(JS.is_num): set_.root = [r[0], stand, r[1]]
		if set_.has("look"):
			if set_.look == null or set_.look is String or JS.is_vec3(set_.look): look.append({"f": rest.get("f"), "at": set_.look})
			set_.erase("look")
		rest.set = set_
		if set_.size() or rest.get("step"): keys.append(rest)
	if look.size(): s.look = JS.sorted_by(look, func(l: Variant) -> float: return l.f if JS.is_num(JS.field(l, "f")) else 0.0)
	if names.size(): s = _replace(s, names)
	s["keys"] = keys
	return s

## What was written before skills expand: {keys, values, byChannel}, families without the side.
static func authored_of(spec: Variant) -> Dictionary:
	var by := {}; var values := 0; var keys := JS.list(JS.field(spec, "keys"))
	for k: Variant in keys: for ch: String in JS.dict(JS.field(k, "set")): var fam := Vocab.family(ch); fam = "w_<anchor>" if fam.begins_with("w_") and fam.length() > 2 else fam; by[fam] = by.get(fam, 0) + 1; values += 1
	return {"keys": keys.size(), "values": values, "byChannel": by}
