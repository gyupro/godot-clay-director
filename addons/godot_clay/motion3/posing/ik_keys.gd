extends RefCounted
## The layer of hand-posed keys over a take (or over nothing): at a frame a track has the local turns of what was dragged there (a limb's three bones, one
## bone of a joint) and, for the hips, their place. Played by plain blending from key to key, never solved again.
## A key made over a take knows the take's own pose there (baseQ, basePos): it is a correction, laid on whatever the take does. Corrections form islands:
## full strength from the first key to the last of a run, easing out over `blend` frames beyond it (or the key's own `blend`); between islands the take is
## untouched. Fix keys (`fix`): {kf: true} plays key to key with `rest: true` marking where the take itself shows; {before, after, hold: {in, out}} is a band.
## Ported from CozyClay 3.3.10 src/motion/ik.js (ikBakeKeyframe, ikEvaluate), fix-keys.js, fix-weight.js and ik-key-json.js (AGPL-3.0-or-later).
##
##   layer  {keys: {frame: {track: key}}, tracked: {track: true}}      view = "original" shows the take without its fix keys
##   key    {q: [Quaternion, ...] | null, p: Vector3 | null, baseQ?, basePos?, chainP?, keepTranslations?, correctionRange?: {start, end}, blend?, pin?, fix?}

const PoseRig := preload("res://addons/godot_clay/motion3/posing/pose_rig.gd")
const UNIT := 0.01               # what a local position in a CozyClay key counts in (cm)
const PARTS := ["head", "torso", "leftArm", "rightArm", "leftLeg", "rightLeg", "other"]
const PART_OF := {"neck": "head", "head": "head", "hips": "torso", "spine": "torso", "chest": "torso", "leftFoot": "leftLeg", "leftKnee": "leftLeg", "rightFoot": "rightLeg", "rightKnee": "rightLeg"}

static func layer() -> Dictionary: return {"keys": {}, "tracked": {}}
static func touch(l: Dictionary, track: String) -> void: l.tracked[track] = true
static func frames(l: Dictionary) -> Array: var out: Array = l.keys.keys(); out.sort(); return out
static func remove(l: Dictionary, frame: int) -> void: l.keys.erase(frame)
static func is_fix_key(key: Variant) -> bool: return key is Dictionary and key.get("fix") is Dictionary and key.fix.get("kf", false)
static func is_rest_key(key: Variant) -> bool: return is_fix_key(key) and key.fix.get("rest", false)

static func _rig(ik: Dictionary) -> PoseRig: return ik.chains.values()[0].rig
static func _smooth(t: float) -> float: return t * t * (3.0 - 2.0 * t)

## Writes what the body shows now as the keys of `only` (or of every touched track) at a frame.
## o: base_q {track: [Quaternion, ...]} and base_pos {"hips": Vector3}: the take's own pose there, which makes the keys corrections.
static func bake(ik: Dictionary, l: Dictionary, frame: int, only: Variant = null, o := {}) -> void:
	var rig := _rig(ik); var ids: Array = l.tracked.keys() if only == null else Array(only)
	for id: String in ids:
		if only != null: touch(l, id)
		var c: Variant = ik.chains.get(id); var j: Variant = ik.joints.get(id); var key := {"q": null, "p": null}
		if c != null:
			key.q = c.bones.map(func(b: int) -> Quaternion: return rig.quat[b]); var base: Variant = o.get("base_q", {}).get(id)
			if base is Array and base.size() >= 3: key.baseQ = base.slice(0, 3)
			# a correction by turns alone does not freeze this frame's bone lengths onto its neighbours
			var was: Variant = c.get("clip")
			if not key.has("baseQ") or (was != null and was.frame == frame and range(3).any(func(i: int) -> bool: return rig.pos[c.bones[i]] != was.pos[i])): key.chainP = c.bones.map(func(b: int) -> Vector3: return rig.pos[b])
			key.keepTranslations = true
		elif j != null:
			key.q = [rig.quat[j.bone]]; key.p = rig.pos[j.bone]; var base: Variant = o.get("base_pos", {}).get(id)
			if base != null: key.basePos = base; key.q = null    # it says: move the root, and leaves the performance alone
		else: continue
		l.keys.get_or_add(frame, {})[id] = key

## The turns a key adds to the take's, one per bone; null unless it knows the take's own under each.
static func _deltas(key: Variant) -> Variant:
	if not key is Dictionary or key.get("q") == null or key.get("baseQ") == null: return null
	var out := []
	for i in key.q.size():
		if i >= key.baseQ.size() or key.baseQ[i] == null or key.q[i] == null: return null
		out.append((key.baseQ[i] as Quaternion).inverse() * (key.q[i] as Quaternion))
	return out
static func _with_deltas(key: Dictionary) -> Dictionary: return key.merged({"deltaQ": _deltas(key)}) if key.get("baseQ") != null else key

static func _near(keys: Dictionary, track: String, frame: float) -> Array:
	var a: Variant = null; var b: Variant = null
	for f: int in keys:
		if not keys[f].has(track): continue
		if f <= frame and (a == null or f > a): a = f
		if f >= frame and (b == null or f < b): b = f
	return [a, b]

## The key a track has at a frame, blended from its neighbours.
static func _sample(keys: Dictionary, track: String, frame: float, chain: Variant) -> Variant:
	var n := _near(keys, track, frame)
	if n[0] == null and n[1] == null: return null
	if n[0] == null or n[1] == null or n[0] == n[1]: return _with_deltas(keys[n[1] if n[0] == null else n[0]][track])
	var a: Dictionary = keys[n[0]][track]; var b: Dictionary = keys[n[1]][track]; var t: float = (frame - n[0]) / float(n[1] - n[0]); var da: Variant = _deltas(a); var db: Variant = _deltas(b)
	# a rest key next to a correction is a correction of nothing
	if da == null and is_rest_key(a): var x: Variant = _deltas(b); if x != null: da = x.map(func(_q: Quaternion) -> Quaternion: return Quaternion.IDENTITY)
	if db == null and is_rest_key(b): var x: Variant = _deltas(a); if x != null: db = x.map(func(_q: Quaternion) -> Quaternion: return Quaternion.IDENTITY)
	var pa: Variant = a.get("chainP"); var pb: Variant = b.get("chainP"); var bind: Variant = chain.bind if chain != null else null
	if pa == null and not a.get("keepTranslations"): pa = bind
	if pb == null and not b.get("keepTranslations"): pb = bind
	return {"keepTranslations": chain != null or (a.get("keepTranslations") == true and b.get("keepTranslations") == true),
		"chainP": range(pa.size()).map(func(i: int) -> Vector3: return (pa[i] as Vector3).lerp(pb[i], t)) if pa != null and pb != null else pa if pa != null else pb, "chainPWeight": 1.0 if pa != null and pb != null else 1.0 - t if pa != null else t,
		"deltaQ": range(da.size()).map(func(i: int) -> Quaternion: return _slerp(da[i], db[i], t)) if da != null and db != null and da.size() == db.size() else null,
		"q": _mix_q(a.get("q"), b.get("q"), t), "p": _mix_p(a.get("p"), b.get("p"), t), "basePos": (a.basePos as Vector3).lerp(b.basePos, t) if a.get("basePos") != null and b.get("basePos") != null else null}
static func _slerp(a: Quaternion, b: Quaternion, t: float) -> Quaternion: return a.normalized().slerp(b.normalized(), t)
static func _mix_q(a: Variant, b: Variant, t: float) -> Variant: return range(a.size()).map(func(i: int) -> Quaternion: return _slerp(a[i], b[i], t) if i < b.size() and b[i] != null else a[i]) if a != null and b != null else a if a != null else b
static func _mix_p(a: Variant, b: Variant, t: float) -> Variant: return (a as Vector3).lerp(b, t) if a != null and b != null else a if a != null else b

## Runs of keys near enough to be one correction: [first frame, last frame, blend before, blend after].
static func _islands(keys: Dictionary, track: String, blend: float) -> Array:
	var list := []; var ends := {}; var out := []; var id := func(r: Variant) -> String: return "%s:%s" % [r.start, r.end] if r != null else ""
	for f: int in keys: var k: Variant = keys[f].get(track); if k != null: list.append([f, k.get("blend") if k.get("blend") != null else blend, k.get("correctionRange")])
	if list.is_empty(): return out
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for x: Array in list: if x[2] != null: ends[id.call(x[2])] = x[0]
	var first: Array = list[0]; var prev: Array = list[0]; var until: int = ends.get(id.call(first[2]), first[0])
	for x: Array in list.slice(1):
		if x[0] > until and x[0] - prev[0] > maxf(prev[1], x[1]): out.append([first[0], prev[0], first[1], prev[1]]); first = x
		until = maxi(until, ends.get(id.call(x[2]), x[0])); prev = x
	out.append([first[0], prev[0], first[1], prev[1]]); return out

## How strong a track's corrections are at a frame, 0..1.
static func weight(keys: Dictionary, track: String, frame: float, blend: float) -> float:
	var best := 0.0
	for i: Array in _islands(keys, track, blend):
		if frame >= i[0] and frame <= i[1]: return 1.0
		best = maxf(best, 1.0 - (i[0] - frame) / float(i[2]) if frame < i[0] else 1.0 - (frame - i[1]) / float(i[3]))
	return best

static func _band(fix: Dictionary, back: bool, gap: float, reach: float) -> float:
	if not fix.get("hold"): return _smooth(1.0 - gap / (reach + 1.0))
	var soft := minf(reach, fix.hold["in"] if back else fix.hold.out); var flat := reach - soft; return 1.0 if gap <= flat else _smooth(1.0 - (gap - flat) / (soft + 1.0))
## The band weight of a track, [weight, held?]; null when it has no fix key, or others beside them.
static func fix_weight(keys: Dictionary, track: String, frame: float, view := "fixed") -> Variant:
	var found := false; var best := 0.0
	for f: int in keys:
		var k: Variant = keys[f].get(track)
		if k == null: continue
		if not k.get("fix"): return null
		found = true; var gap := absf(frame - f); var reach: float = k.fix.get("before" if frame < f else "after", NAN); if gap <= reach: best = maxf(best, _band(k.fix, frame < f, gap, reach))
	return null if not found else 0.0 if view == "original" else best
## Whether the band that weighs most holds its pose (instead of adding to the take).
static func fix_held(keys: Dictionary, track: String, frame: float) -> bool:
	var best := 0.0; var held := false
	for f: int in keys:
		var k: Variant = keys[f].get(track)
		if k == null or not k.get("fix"): continue
		var gap := absf(frame - f); var reach: float = k.fix.get("before" if frame < f else "after", NAN)
		if is_nan(reach) or gap > reach: continue
		var w := _band(k.fix, frame < f, gap, reach); if w > best: best = w; held = true if k.fix.get("hold") else false
	return held

## What a track with key-to-key fix keys plays: {w, sampled, delta}; null when it has none (or others beside them).
static func fix_sample(keys: Dictionary, track: String, frame: float, view := "fixed") -> Variant:
	for f: int in keys: if keys[f].has(track) and not is_fix_key(keys[f][track]): return null
	var n := _near(keys, track, frame)
	if n[0] == null and n[1] == null: return null
	var fa: int = n[0] if n[0] != null else n[1]; var fb: int = n[1] if n[1] != null else n[0]; var a: Dictionary = keys[fa][track]; var b: Dictionary = keys[fb][track]; var t := 0.0 if fa == fb else _smooth((frame - fa) / float(fb - fa)); var wa := 0.0 if is_rest_key(a) else 1.0; var wb := 0.0 if is_rest_key(b) else 1.0; var w := 0.0 if view == "original" else wa + (wb - wa) * t
	if w <= 0.0: return {"w": 0.0, "sampled": null, "delta": null}
	if wa != wb: return {"w": w, "sampled": null, "delta": a if wa > 0.0 else b}
	if fa == fb: return {"w": w, "delta": null, "sampled": {"q": a.get("q"), "p": a.get("p"), "chainP": a.get("chainP"), "chainPWeight": 1.0, "keepTranslations": a.get("keepTranslations") == true}}
	var pa: Variant = a.get("chainP"); var pb: Variant = b.get("chainP"); return {"w": w, "delta": null, "sampled": {"q": _mix_q(a.get("q"), b.get("q"), t), "p": _mix_p(a.get("p"), b.get("p"), t), "chainP": range(pa.size()).map(func(i: int) -> Vector3: return (pa[i] as Vector3).lerp(pb[i], t)) if pa != null and pb != null else pa if pa != null else pb, "chainPWeight": 1.0, "keepTranslations": a.get("keepTranslations") == true or b.get("keepTranslations") == true}}

## Lays the layer on the body as it is posed at a frame. blend 0: the keys are the pose and hold for ever (nothing plays below them); above 0: corrections
## over a take that has posed the body for this frame just before.
static func evaluate(ik: Dictionary, l: Dictionary, frame: float, blend := 0.0) -> void:
	var rig := _rig(ik); var keys: Dictionary = l.keys; var view: String = l.get("view", "fixed")
	for c: Dictionary in ik.chains.values(): c.clip = {"frame": frame, "pos": c.bones.map(func(b: int) -> Vector3: return rig.pos[b])}
	for id: String in l.tracked:
		if id == "placement": continue
		var c: Variant = ik.chains.get(id); var j: Variant = ik.joints.get(id); var fix: Variant = fix_sample(keys, id, frame, view); var s: Variant = (_with_deltas(fix.delta) if fix.delta != null else fix.sampled) if fix != null else _sample(keys, id, frame, c)
		if s == null or is_rest_key(s): continue
		var w := 1.0
		if fix != null: w = fix.w
		elif blend > 0.0: var own: Variant = fix_weight(keys, id, frame, view); w = own if own != null else weight(keys, id, frame, blend)
		if w <= 0.0: continue
		var adds: Variant = s.get("deltaQ") if blend > 0.0 and (fix.delta != null if fix != null else not fix_held(keys, id, frame)) else null
		if c != null: _lay_chain(rig, c, s, w, adds)
		elif j != null: _lay_joint(rig, j, s, w, adds if fix == null or fix.delta != null else null, blend > 0.0, blend > 0.0 and s.get("deltaQ") != null and not fix_held(keys, id, frame))

static func _lay_chain(rig: PoseRig, c: Dictionary, s: Dictionary, w: float, adds: Variant) -> void:
	if s.get("chainP") != null: for i in 3: if i < s.chainP.size() and s.chainP[i] != null: rig.pos[c.bones[i]] = rig.pos[c.bones[i]].lerp(s.chainP[i], w * float(s.get("chainPWeight", 1.0)))
	# a key of before translations were kept was solved at the bind's lengths and is played there
	if not s.get("keepTranslations"): for i in 3: rig.pos[c.bones[i]] = c.bind[i] if w >= 1.0 else rig.pos[c.bones[i]].lerp(c.bind[i], w)
	if adds != null:
		for i in mini(3, adds.size()): if adds[i] != null: rig.turn(c.bones[i], rig.quat[c.bones[i]] * (_slerp(adds[i], Quaternion.IDENTITY, 1.0 - w) if w < 1.0 else adds[i]))
	elif s.get("q") != null:
		for i in mini(3, s.q.size()): if s.q[i] != null: rig.turn(c.bones[i], s.q[i] if w >= 1.0 else _slerp(rig.quat[c.bones[i]], s.q[i], w))

static func _lay_joint(rig: PoseRig, j: Dictionary, s: Dictionary, w: float, _adds: Variant, over: bool, corrects: bool) -> void:
	var b: int = j.bone
	if s.get("p") == null: rig.pos[b] = rig.pos[b].lerp(j.bind, w)
	if s.get("q") != null and s.q.size() and s.q[0] != null:
		if corrects and s.deltaQ[0] != null: rig.turn(b, rig.quat[b] * _slerp(s.deltaQ[0], Quaternion.IDENTITY, 1.0 - w))
		else: rig.turn(b, s.q[0] if w >= 1.0 else _slerp(rig.quat[b], s.q[0], w))
	if s.get("p") != null:
		if over and s.get("basePos") != null: rig.pos[b] += ((s.p as Vector3) - (s.basePos as Vector3)) * w
		else: rig.pos[b] = s.p if w >= 1.0 else rig.pos[b].lerp(s.p, w)

## The body part a track belongs to.
static func part_of(track: String) -> String: return PART_OF.get(track, "leftArm" if track.begins_with("left") else "rightArm" if track.begins_with("right") else "other")

## A layer's fix keys by body part: {part: [{frame, rest, tracks}]}, in frame order.
static func parts(keys: Dictionary) -> Dictionary:
	var by := {}; var out := {}
	for f: int in keys:
		var group := {}
		for track: String in keys[f]:
			var k: Dictionary = keys[f][track]
			if not is_fix_key(k): continue
			var g: Dictionary = group.get_or_add(part_of(track), {"frame": f, "rest": true, "tracks": []}); g.tracks.append(track)
			if not k.fix.get("rest"): g.rest = false
		for p: String in group: by.get_or_add(p, []).append(group[p])
	for p: String in PARTS: if by.has(p): by[p].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.frame < b.frame); out[p] = by[p]
	return out

## Band fixes as key-to-key ones of the same shape: a rest key one frame outside each end, a held band's pose on the two frames it held between.
static func bands_to_keys(keys: Dictionary, last := 1 << 40) -> Dictionary:
	if not keys.values().any(func(e: Dictionary) -> bool: return e.values().any(func(k: Dictionary) -> bool: return k.get("fix") is Dictionary and not k.fix.get("kf"))): return keys
	var out := {}; var put := func(f: int, track: String, k: Dictionary) -> void: if f >= 0 and f <= last and not out.get(f, {}).has(track): out.get_or_add(f, {})[track] = k
	for f: int in keys: out[f] = keys[f].duplicate()
	for f: int in keys: for track: String in keys[f]:
		var k: Dictionary = keys[f][track]
		if not k.get("fix") is Dictionary or k.fix.get("kf"): continue
		var before := int(k.fix.get("before", 0)); var after := int(k.fix.get("after", 0)); var fix := {"id": k.fix.get("id"), "takeId": k.fix.get("takeId"), "kf": true}; var pose := k.duplicate(); pose.erase("fix"); pose.erase("blend"); out[f][track] = pose.merged({"fix": fix})
		if k.fix.get("hold"): put.call(f - before + mini(before, int(k.fix.hold.get("in", 0))), track, pose.merged({"fix": fix.duplicate()})); put.call(f + after - mini(after, int(k.fix.hold.get("out", 0))), track, pose.merged({"fix": fix.duplicate()}))
		for end: int in [f - before - 1, f + after + 1]: put.call(end, track, {"fix": fix.merged({"rest": true})})
	return out

## Keys as CozyClay's JSON has them (character.setIkKey) and back. Its local positions are centimetres, these metres; a placement is metres and degrees in both.
static func to_json(entry: Dictionary) -> Dictionary:
	var out := {}; var q := func(v: Quaternion) -> Dictionary: return {"x": v.x, "y": v.y, "z": v.z, "w": v.w}
	for track: String in entry:
		var k: Dictionary = entry[track]; var o := {}; var unit := 1.0 if track == "placement" else UNIT; var p := func(v: Vector3) -> Dictionary: return {"x": v.x / unit, "y": v.y / unit, "z": v.z / unit}
		for n: String in ["q", "baseQ"]: if k.get(n) != null: o[n] = k[n].map(q)
		for n: String in ["p", "basePos"]: if k.get(n) != null: o[n] = p.call(k[n])
		if k.get("chainP") != null: o.chainP = k.chainP.map(p)
		for n: String in ["keepTranslations", "correctionRange", "blend", "pin", "fix"]: if k.get(n) != null and k[n] is not bool or k.get(n) == true: o[n] = k[n]
		out[track] = o
	return out
static func from_json(entry: Dictionary) -> Dictionary:
	var out := {}; var q := func(v: Dictionary) -> Quaternion: return Quaternion(v.x, v.y, v.z, v.w).normalized()
	for track: String in entry:
		var o: Dictionary = entry[track]; var unit := 1.0 if track == "placement" else UNIT; var k := {}; var p := func(v: Dictionary) -> Vector3: return Vector3(v.x, v.y, v.z) * unit
		k = {"q": o.q.map(q) if o.get("q") != null else null, "p": p.call(o.p) if o.get("p") != null else null}
		if o.get("baseQ") != null: k.baseQ = o.baseQ.map(q)
		if o.get("basePos") != null: k.basePos = p.call(o.basePos)
		if o.get("chainP") != null: k.chainP = o.chainP.map(p)
		for n: String in ["keepTranslations", "correctionRange", "blend", "pin", "fix"]: if o.get(n) != null: k[n] = o[n]
		out[track] = k
	return out
