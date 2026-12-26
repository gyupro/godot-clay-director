extends RefCounted
## What the self repair reads on a frame: an arm part in the character's own torso, hips, neck, head or thigh deeper than QA allows (BODY on
## the fitted skin, FACE on a hand's probes in the head). A hand the take keeps on something on purpose is the take's to keep.
## Ported from CozyClay 3.3.10 src/motion3/fix/self-hits.js (AGPL-3.0-or-later). i is an index of m.frames.

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const Floor := preload("res://addons/godot_clay/motion3/qa/floor.gd")
const TARGET := ["torso_lo", "torso_hi", "shoulder_l", "shoulder_r", "hips", "neck", "head", "thigh_l", "thigh_r"]
const OTHER := {"l": ["uarm_r", "farm_r"], "r": ["uarm_l", "farm_l"]}     # a hand on the other hand is QA's SELF (hands_past)
const CLASP := 0.12               # hands whose keyed targets are this near are keyed together
const ON_BODY := ["body", "bone", "segment", "landmark"]
const ON := 0.05                  # an anchor weight, a fit or a carry at least this much is the take's contact
const IK_MIN := 0.05
const FACE_R := 0.022
const ON_SKIN := 0.04

static func _limit_of(spec: Dictionary, part: String, into: String) -> float:
	var checks: Dictionary = spec.get("checks", {}); var own: Variant = Checks.allowance(checks.get("allow"), part, into)
	return maxf(own if own != null else 0.0, checks.get("limits", {}).get("skin", Checks.LIMITS.skin))

## Whether checks.contacts entry e is on at frame f with channels c.
static func _active(e: Dictionary, f: int, c: Dictionary) -> bool:
	var w: Variant = e.get("when")
	return f >= w[0] and f <= w[1] if w is Array else c.get(w, 0.0) > 0.5 if w else true

## True when text names hand k or a prop it holds.
static func _names_hand(spec: Dictionary, text: Variant, k: String) -> bool:
	if not text is String: return false
	var t: String = text; var bare := "hand_" + k; var at := t.find(bare)
	if t.contains(Pose.SIDES[k] + "Hand"): return true
	while at >= 0:
		var next := t.substr(at + bare.length(), 1)
		if next == "" or not (next == "_" or next.is_valid_identifier() or next.is_valid_int()): return true
		at = t.find(bare, at + 1)
	var props: Dictionary = spec.get("props", {})
	for p: String in props: if props[p].get("hand") == k and (t.contains("prop:" + p) or t.begins_with(p + ".")): return true
	return false

## How the take holds hand k on frame fr at timeline frame f: {hold: "body", "pinned", "fk" or "" (free), held: how much of its place is the
## take's, 0..1}.
static func hand_hold(spec: Dictionary, fr: Dictionary, f: int, k: String, clasp := false) -> Dictionary:
	var c: Dictionary = fr.c; var fit := Compile.fit_weight(spec, c, k); var anchored := 0.0; var anchors := 0; var body := fit >= ON; var end := "_" + k; var contact := 0.0
	for ch: String in c:
		if not ch.begins_with("w_") or not ch.ends_with(end) or not Ch.is_weight(ch) or not c[ch] > 0: continue
		anchored += c[ch]; anchors += 1
		if c[ch] >= ON: var a: Variant = spec.get("anchors", {}).get(ch.substr(2, ch.length() - 4)); if a is Dictionary and a.get("kind") in ON_BODY: body = true
	for e: Dictionary in spec.get("checks", {}).get("contacts", []): if _active(e, f, c) and (_names_hand(spec, e.get("point"), k) or _names_hand(spec, e.get("target"), k)): contact = 1.0
	# a blend travels between contacts, not on either one: its route may clear the whole hand
	var own: Variant = fr.diag.get("hold_" + k); var travel := anchors > 1 and fit < 1; var fixed := maxf(own.w if own != null else 0.0, maxf(contact, 1.0 if clasp else 0.0)); var held := minf(1.0, maxf(fit, maxf(0.0 if travel else anchored, fixed)))
	return {"hold": "body" if body and not travel else "fk" if Pose.turn_weight(c.get("armw_" + k, 0.0)) < IK_MIN else "pinned" if fixed >= ON or (not travel and held >= ON) else "", "held": held}

## True when hand k's wrist or middle knuckle is on the skin of the torso, hips, neck, head or a thigh; with `arm` on the other arm too.
static func hand_on_body(m: Motion, body: Body.Body, i: int, k: String, arm := false) -> bool:
	var s: Sk.State = m.frames[i].s; var b: int = m.sk.index[Pose.SIDES[k] + "Hand"]
	for j: int in [b, Body.axis_end(m.sk, b)]:
		var h := Body.body_distance(body, s, s.P[j], body.skip[b])
		if h.y < 0 or not h.x < ON_SKIN: continue
		var part := Floor.region_of(m.sk, int(h.y))
		if part in TARGET or (arm and part in OTHER[k]): return true
	return false

static func _near(m: Motion, j: int) -> bool:
	var c: Dictionary = m.frames[j].c; var a: Variant = c.get("hand_l"); var b: Variant = c.get("hand_r")
	return a is Vector3 and b is Vector3 and c.get("armw_l", 0.0) >= 0.5 and c.get("armw_r", 0.0) >= 0.5 and (a - b).length() <= CLASP

## True on a clasp: both IK hands keyed together, on this frame and on the nearest keys either side that set a hand.
static func clasp_at(m: Motion, i: int) -> bool:
	var had: Variant = m.cache.get("clasps")
	# read again when a fix pass bakes the keys anew
	if had == null or not is_same(had.keys, m.keys) or not is_same(had.baked, m.baked):
		var n := m.frames.size(); var at := {}; var on := PackedByteArray(); on.resize(n)
		for x: Dictionary in m.keys: if x.get("set", {}).has("hand_l") or x.get("set", {}).has("hand_r"): at[float(x.f) - m.f0] = true
		var keys := at.keys(); keys.sort()
		for j in n:
			var a := float(j); var b := float(j)
			for x: float in keys: if x <= j: a = x
			for x: float in keys: if x >= j: b = x; break
			# a key a retime moved off the frame grid is on no frame
			a = maxf(0.0, a); b = minf(n - 1, b); on[j] = 1 if _near(m, j) and a == floorf(a) and _near(m, int(a)) and b == floorf(b) and _near(m, int(b)) else 0
		had = {"keys": m.keys, "baked": m.baked, "at": on}; m.cache.clasps = had
	return had.at[i] == 1

## The deepest probe of hand k in the head: {depth, past, p}, or null without a head.
static func _face_hit(m: Motion, s: Sk.State, k: String) -> Variant:
	var end := m.sk.at(Pose.SIDES[k] + "HandMiddle3"); var depth := -INF; var at := Vector3.ZERO
	if end < 0 or m.sk.landmarks.get("head_radii") == null: return null
	var a := s.P[m.sk.index[Pose.SIDES[k] + "Hand"]]; var in_head := G.head_depths(m.sk, s, a, s.P[end], 5); var best := -1
	for i in 5: var d := in_head[i] + FACE_R; if d > depth: depth = d; best = i
	if best >= 0: at = a + (s.P[end] - a) * (best / 4.0)
	return {"depth": depth, "p": at, "past": depth - m.spec.get("checks", {}).get("limits", {}).get("headAllow", Checks.LIMITS.headAllow)}

## The deepest hit of side k's arm: {b, part, into, depth, past (> 0 is a hit QA reads), p, hold, seen}, or null when no part is in a target.
## seen: every BODY and FACE subject QA reports of that arm here. known: the subjects reported before; a new one is read in any body part.
static func arm_hit(m: Motion, body: Body.Body, i: int, k: String, known: Variant = null) -> Variant:
	var fr: Dictionary = m.frames[i]; var s: Sk.State = fr.s; var seen := []; var best := {}
	var arm := ["Arm", "ForeArm", "Hand"]; var bones := PackedInt32Array(arm.map(func(n: String) -> int: return m.sk.index[Pose.SIDES[k] + n])); var hits := Body.limb_depths(body, m.sk, s, bones)
	var head: Variant = _face_hit(m, s, k)
	# most frames have nothing to tell, whatever the hand holds
	if hits.all(func(h: Dictionary) -> bool: return h.into < 0) and (head == null or not (head.depth > 0 or head.past > 0)): return null
	var clasp := clasp_at(m, i); var hold: String = hand_hold(m.spec, fr, m.f0 + i, k, clasp).hold
	for at in 3:
		var n: String = arm[at]; var b := bones[at]; var h: Dictionary = hits[at]; var part := Floor.region_of(m.sk, b); var into := Floor.region_of(m.sk, h.into) if h.into >= 0 else ""
		var past: float = h.depth - _limit_of(m.spec, part, into) if into != "" else -INF; var face: Variant = head if n == "Hand" else null; var name := "BODY %s into %s" % [part, into]
		if past > 0: seen.append(name)
		if face != null and face.past > 0: seen.append("FACE %s into head" % part)
		if (hold == "body" and n == "Hand") or (clasp and (into in OTHER[k] or into == ("hand_r" if k == "l" else "hand_l"))): continue
		if (into in TARGET or into in OTHER[k] or (known != null and past > 0 and not known.has(name))) and (best.is_empty() or past > best.past): best = {"b": b, "part": part, "into": into, "depth": h.depth, "past": past, "p": h.p, "hold": hold}
		if face != null and face.depth > 0 and (best.is_empty() or face.past > best.past): best = {"b": b, "part": part, "into": "head", "depth": face.depth, "past": face.past, "p": face.p, "hold": hold}
	if best.is_empty(): return {"past": -INF, "depth": 0.0, "hold": hold, "seen": seen} if seen.size() else null
	best.seen = seen
	return best

## How far the two hands go into each other past QA's SELF limit.
static func hands_past(m: Motion, i: int) -> float:
	var p: PackedVector3Array = m.frames[i].s.P; var x := m.sk.index; var checks: Dictionary = m.spec.get("checks", {}); var own: Variant = Checks.allowance(checks.get("allow"), "hand_l", "hand_r"); var r := 0.0
	for c: Array in G.capsules_for(m.sk): if c[0] == "hand_l": r = c[3]
	return 2.0 * r - G.seg_dist(p[x.LeftHand], p[x.LeftHandMiddle3], p[x.RightHand], p[x.RightHandMiddle3]) - maxf(own if own != null else 0.0, checks.get("limits", {}).get("hands", Checks.LIMITS.hands))
