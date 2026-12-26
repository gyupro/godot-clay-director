extends RefCounted
## Key thinning: takes keys out of the free stretches of a spec one frame at a time, compiles again each time and keeps a removal only when QA finds neither
## more groups nor more problems. Fewer keys are easier to change by hand. A compile whose take is kept does it, as in the original (clay_motion3.gd `install`). Never taken out: the first and last key, the first and last key of every free
## stretch, both keys of a hold, the key the motion starts at, the frames in `protect`, keys while a hand carries something, keys less than 14 frames apart
## between which a hand, a foot or the root is fast, and keys that turn a hinge. The ones that change the motion least go first.
## Ported from CozyClay 3.3.10 src/motion3/thin.js (AGPL-3.0-or-later). A compile here takes about five times the original's time, so the limit is five times its 10 s.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Spans := preload("res://addons/godot_clay/motion3/spans.gd")
const LIMIT_MS := 50000.0
const POS := 0.01
const POLE := 0.05
const ANGLE := 1.0
const SNAP := 14
const SNAP_SPEED := 1.5
const TARGETS := ["root", "foot_l", "foot_r", "hand_l", "hand_r"]
const BONES := ["Hips", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot", "LeftLeg", "RightLeg", "LeftForeArm", "RightForeArm"]

static func _set_of(k: Dictionary) -> Dictionary: return JS.dict(k.get("set"))
static func _numbers(v: Variant) -> bool: return v is Array and v.all(JS.is_num)

## Two keys read as the same pose: within 1 cm, 5 cm on a pole, 1 degree, on every channel both set.
static func same_pose(a: Dictionary, b: Dictionary) -> bool:
	var sa := _set_of(a); var sb := _set_of(b); var chs := sa.keys().filter(func(ch: Variant) -> bool: return sb.has(ch))
	return chs.size() > 0 and chs.all(func(ch: String) -> bool:
		var x: Variant = sa[ch]; var y: Variant = sb[ch]
		if x is Array and y is Array: return _numbers(x) and _numbers(y) and x.size() == y.size() and dist(x, y) <= (POLE if ch.begins_with("knee_") or ch.begins_with("elbow_") else POS)
		return absf(x - y) <= ANGLE if JS.is_num(x) and JS.is_num(y) else JS.same(x, y))
static func dist(a: Array, b: Array) -> float:
	var sum := 0.0
	for i in a.size(): sum += (a[i] - b[i]) * (a[i] - b[i])
	return sqrt(sum)

## How far the main joints of two compiles are from each other, RMS over the take, m.
static func rms(a: Dictionary, b: Dictionary) -> float:
	var sk: Object = a.motion.sk; var fa: Array = a.motion.frames; var fb: Array = b.motion.frames; var sum := 0.0; var count := 0; var ix := BONES.filter(func(n: String) -> bool: return sk.index.has(n)).map(func(n: String) -> int: return sk.index[n])
	for f in mini(fa.size(), fb.size()): for i: int in ix: sum += (fa[f].s.P[i] - fb[f].s.P[i]).length_squared(); count += 1
	return sqrt(sum / maxi(1, count))

static func problems(qa: Dictionary) -> int: var n := int(qa.get("problems", qa.get("groups", []).size())); return n if n else 0 if qa.get("ok") else int(qa.get("total", 0))
static func _worse(r: Dictionary, best: Dictionary) -> bool: return r.qa.groups.size() > best.qa.groups.size() or problems(r.qa) > problems(best.qa)
static func _without(spec: Dictionary, f: int) -> Dictionary: var out := spec.duplicate(); out["keys"] = JS.list(spec.get("keys")).filter(func(k: Dictionary) -> bool: return int(k.f) != f or Spans.is_fill_key(k)); return out

## Which frames of the spec's own keys may go, each with why the others stay: {authored: [f], free: [f]}. result: the spec's compile.
static func candidates(spec: Dictionary, result: Dictionary, protect := []) -> Dictionary:
	var keys := JS.list(spec.get("keys")).filter(func(k: Variant) -> bool: return not Spans.is_fill_key(k)); var by := {}
	for k: Dictionary in keys: by.get_or_add(int(k.f), []).append(k)
	var authored := by.keys(); authored.sort(); var n := authored.size()
	if n < 4: return {"authored": authored, "free": []}
	var frames: int = result.motion.frame_count; var c := Spans.classify(spec, result.motion.baked, frames); var objects := JS.dict(spec.get("objects")).values().filter(func(o: Variant) -> bool: return o is Dictionary)
	var carries := objects.filter(func(o: Dictionary) -> bool: return JS.has_field(o, "prop")).map(func(o: Dictionary) -> Array: return [o.grab if JS.is_num(o.get("grab")) else 0, o.release if JS.is_num(o.get("release")) else frames - 1])
	var kept := {authored[0]: true, authored[-1]: true}; for f: Variant in protect: kept[int(f)] = true
	for s: Dictionary in c.spans:
		var inside := authored.filter(func(f: int) -> bool: return s.kind == "free" and f >= s.f0 and f <= s.f1)
		if inside.size(): kept[inside[0]] = true; kept[inside[-1]] = true
	var same := func(f: int, g: int) -> bool: return by[f].any(func(a: Dictionary) -> bool: return by[g].any(func(b: Dictionary) -> bool: return same_pose(a, b)))
	for i in n: if (i > 0 and same.call(authored[i], authored[i - 1])) or (i < n - 1 and same.call(authored[i], authored[i + 1])): kept[authored[i]] = true
	# a fast move is the author's timing, and QA reads no weight in it; a key that drives a hinge stays too
	var hinges := objects.map(func(o: Dictionary) -> Variant: return o.get("channel")).filter(JS.truthy)
	var target := func(f: int, ch: String) -> Variant:
		for k: Dictionary in by[f]: if _set_of(k).get(ch) is Array: return k["set"][ch]
		return null
	for i in n:
		var f: int = authored[i]; if by[f].any(func(k: Dictionary) -> bool: return hinges.any(func(ch: Variant) -> bool: return _set_of(k).has(ch))): kept[f] = true
		if i == n - 1 or authored[i + 1] - f >= SNAP: continue
		var g: int = authored[i + 1]
		for ch: String in TARGETS: var a: Variant = target.call(f, ch); var b: Variant = target.call(g, ch); if a != null and b != null and dist(a, b) / (g - f) * 24.0 > SNAP_SPEED: kept[f] = true; kept[g] = true
	for f: int in authored: if f != authored[0] and not same.call(f, authored[0]): kept[f] = true; break
	return {"authored": authored, "free": authored.filter(func(f: int) -> bool: return f < c.kind.size() and f >= 0 and c.kind[f] == "free" and not kept.has(f) and not carries.any(func(s: Array) -> bool: return f >= s[0] and f <= s[1]))}

## {spec, result, thinned: {removed: [f], kept, before, after, ms, moved (m, RMS over the main joints), note, limitReached?}} or null when no key went (with the
## time limit reached: the same spec and `removed` empty; `moved`, `note` and `limitReached` are ours). spec: the compiled one; result: its compile (pipeline.gd's
## answer); compile: spec -> such an answer; opts: protect [frames], limitMs, within (m, ours: how far the motion may move from what it was, RMS over the main
## joints; without it a pose nobody but its author would miss goes too, since QA does not measure poses).
static func thin_spec(spec: Dictionary, result: Dictionary, compile: Callable, opts := {}) -> Variant:
	var t0 := Time.get_ticks_msec(); var ms: Variant = opts.get("limitMs"); var limit: float = ms if JS.is_num(ms) else LIMIT_MS
	if result.has("error"): return null
	if JS.list(spec.get("keys")).any(func(k: Variant) -> bool: return not k is Dictionary or not JS.is_num(k.get("f"))): return null
	var late := false; var within: float = opts.within if JS.is_num(opts.get("within")) else INF; var may := candidates(spec, result, JS.list(opts.get("protect"))); var tries := []; var before: int = may.authored.size()
	# what each one adds: the compile without it against this one; that compile's QA is the first removal's
	for f: int in may.free:
		if Time.get_ticks_msec() - t0 > limit: late = true; break
		var trial := _without(spec, f); var r: Dictionary = compile.call(trial)
		if r.has("error"): continue
		var cost := rms(result, r)
		if cost <= within: tries.append({"f": f, "trial": trial, "r": r, "cost": cost})
	var current := spec; var best := result; var removed := []
	for w: Dictionary in JS.sorted_by(tries, func(t: Dictionary) -> float: return t.cost):
		if Time.get_ticks_msec() - t0 > limit: late = true; break
		var trial: Dictionary = _without(current, w.f) if removed.size() else w.trial; var r: Dictionary = compile.call(trial) if removed.size() else w.r
		if r.has("error") or _worse(r, best) or (within != INF and rms(result, r) > within): continue
		current = trial; best = r; removed.append(w.f)
	if removed.is_empty() and not late: return null
	removed.sort(); var t := {"removed": removed, "kept": before - removed.size(), "before": before, "after": before - removed.size(), "ms": Time.get_ticks_msec() - t0, "moved": rms(result, best)}
	if late: t.limitReached = true
	t.note = _say(t, limit); return {"spec": current, "result": best, "thinned": t}

## QA does not measure poses, so a key set by hand can go too: whoever asked has to hear which ones went and what it did to the motion.
static func _say(t: Dictionary, limit: float) -> String:
	var out := "took out %d of %d keys QA does not miss (%s); the main joints moved by %.1f cm (RMS); \"thin\": false keeps every key" % [t.removed.size(), t.before, ", ".join(PackedStringArray(t.removed.map(func(f: int) -> String: return "f%d" % f))), t.moved * 100.0] if t.removed.size() else "took out no key"
	return out + ("; the search stopped at its limit of %s s, more keys might go (thin.limitMs)" % JS.num(limit / 1000.0) if t.get("limitReached") else "")
