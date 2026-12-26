extends RefCounted
## Carried objects: GRAB (picked up from afar), CATCH (missed in the air), COLLIDE (the body or another body in one) and REACH off their
## keys. Ported from CozyClay 3.3.10 src/motion3/qa/object-checks.js (AGPL-3.0-or-later). <id> is the spec.objects key.

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const KeyChecks := preload("res://addons/godot_clay/motion3/qa/key_checks.gd")
const NEAR_SUPPORT := 3
const CATCH_GAP := 0.03

static func centre(b: Dictionary) -> Vector3: return b.pos + b.R * Vector3(0, b.half.y, 0)

## Overlap of two boxes (separating axes): {depth, axis}, depth > 0 when they overlap and axis the unit way that moves a out of b by it.
## side: the exit is taken on that side.
static func box_overlap(a: Dictionary, b: Dictionary, side: Variant = null) -> Dictionary:
	var d := centre(a) - centre(b); var ra: Basis = a.R; var rb: Basis = b.R; var ha: Vector3 = a.half; var hb: Vector3 = b.half; var axes := [ra.x, ra.y, ra.z, rb.x, rb.y, rb.z]; var best := {"depth": INF, "axis": Vector3.UP}; var way: Vector3 = side if side != null else d
	for i in 3: for j in 3: axes.append(ra[i].cross(rb[j]))
	for raw: Vector3 in axes:
		if raw.length() < 1e-6: continue
		var l := raw.normalized(); var reach := (l * ra).abs().dot(ha) + (l * rb).abs().dot(hb)
		if reach - absf(d.dot(l)) <= 0: return {"depth": reach - absf(d.dot(l)), "axis": l}
		var out := -l if way.dot(l) < 0 else l; var depth := reach - d.dot(out)
		if depth < best.depth: best = {"depth": depth, "axis": out}
	return best

## True when hand k's palm, between its index and middle finger, is inside one of the boxes.
static func _palm_in(sk: Sk, s: Sk.State, k: String, boxes: Array) -> bool:
	var side: String = Carried.SIDES[k]; var p := (s.P[sk.index[side + "HandIndex2"]] + s.P[sk.index[side + "HandMiddle2"]]) * 0.5
	return boxes.any(func(b: Dictionary) -> bool: return G.sd_box(p, b) <= 0)

## True while entry o's record is shown at timeline frame f.
static func _shown(m: Motion, o: Dictionary, f: int) -> bool: return not o.get("visible") or Ch.num_at(m.baked, str(o.visible), f) > 0.5

## The part boxes of id where the hand finds it: its scene pose, or where a fall before the grab left it.
static func _resting(m: Motion, id: String, f: int) -> Array:
	return Obj.parts_of(m.scene, id).map(func(p: String) -> Dictionary:
		var out: Dictionary = m.scene.objects[p].duplicate(); var at: Variant = Obj.resting_at(m, p, f)
		if at != null: out.pos = at.pos; out.R = at.R
		return out)

## The prop origin to the nearest part of id where it rests before the grab, at timeline frame f (0 inside), or null outside the window.
static func grab_gap(m: Motion, id: String, f: int) -> Variant:
	var fr: Variant = m.own_frame(f); var gap := INF
	if fr == null: return null
	var p := Carried.prop_origin(m.sk, m.spec, fr.s, m.spec.objects[id].prop)
	for b: Dictionary in _resting(m, id, f): gap = minf(gap, G.sd_box(p, b))
	return maxf(0.0, gap)

## The scene body right below id at its grab, or "".
static func _support_of(m: Motion, id: String, grab: int) -> String:
	var parts := _resting(m, id, grab); var low := INF; var c := Vector3.ZERO; var best := ""; var gap := INF; var objs := Obj.objects_at(m, grab)
	if parts.is_empty(): return ""
	for b: Dictionary in parts: low = minf(low, b.pos.y - absf(b.R.x.y) * b.half.x - absf(b.R.z.y) * b.half.z); c += centre(b)
	c /= parts.size()
	for oid: String in objs:
		if objs[oid].has("carried") or objs[oid].get("half") == null: continue
		var d := G.sd_box(Vector3(c.x, low - 0.01, c.z), objs[oid])
		if d <= 0.02 and d < gap: best = oid; gap = d
	return best

static func object_checks(m: Motion, checks := {}) -> Array:
	var own: Dictionary = m.spec.get("objects", {}); var ids := own.keys().filter(func(id: String) -> bool: return Carried.is_carried(own[id])); var issues := []; var push := Sev.pusher(issues); var f0 := m.f0; var sk := m.sk
	if ids.is_empty(): return issues
	var limits := Checks.limits_of(checks); var allow: Variant = checks.get("allow")
	# checks.allow names the carried id or one of its parts, on either side
	var most := func(parts: Array, objs: Array) -> float:
		for p: String in parts: for x: String in objs: var v: Variant = Checks.allowance(allow, p, x); if v != null: return v
		return limits.allow
	for id: String in ids:
		var o: Dictionary = own[id]; var span := Obj.span_of(m, o); var grab := span[0]; var release := span[1]; var k: String = m.spec.get("props", {}).get(o.prop, {}).get("hand", "")
		if o.has("grab") and grab > 0 and m.own_frame(grab) != null and _shown(m, o, grab - 1):
			var gap: float = grab_gap(m, id, grab); var falls: Variant = o.get("fall", [])
			var flying: bool = (falls if falls is Array else [falls]).any(func(x: Dictionary) -> bool: return x.get("v") is Array and x.get("at") != null and x.at < grab)
			if flying: if gap > CATCH_GAP: push.call("CATCH", "%s missed by %.1f cm" % [id, gap * 100.0], grab - f0, gap, CATCH_GAP)
			if not flying and gap > limits.grab: push.call("GRAB", "%s: hand %.1f cm from it at grab" % [id, gap * 100.0], grab - f0, gap, limits.grab)
		var support := _support_of(m, id, grab) if o.has("grab") else ""
		for i in m.frames.size():
			var f := i + f0; var boxes: Variant = Obj.object_boxes_at(m, id, f)
			if boxes == null or not _shown(m, o, f): continue
			var s: Sk.State = m.frames[i].s; var names: Array = [id] + boxes.map(func(b: Dictionary) -> String: return b.id); var balls: Array = boxes.map(func(b: Dictionary) -> Array: return [b, centre(b), b.half.length()]); var skip := ["hand_" + k, "farm_" + k]
			for j: String in ["l", "r"]:
				var h: Variant = m.frames[i].diag.get("hold_" + j)
				if h is Dictionary and h.get("second") is String and h.second == id and (h.w >= 0.5 or _palm_in(sk, s, j, boxes)): skip.append("hand_" + j)
			for c: Array in G.capsules_for(sk):
				if c[0] in skip: continue
				var a := s.P[sk.index[c[1]]]; var b := s.P[sk.index[c[2]]]; var mid := (a + b) * 0.5; var reach: float = c[3] + (b - a).length() / 2.0; var l: float = most.call([c[0]], names); var pen := -INF
				for q: Array in balls:
					if reach - ((mid - q[1]).length() - q[2]) <= l: continue
					for p in G.seg_points(a, b): pen = maxf(pen, c[3] - G.sd_box(p, q[0]))
				if pen > l: push.call("COLLIDE", "%s x %s" % [c[0], id], i, pen, l)
			if f < grab: continue
			for e: Dictionary in Ground.spheres(m, i):
				if e.id == support and (absi(f - grab) <= NEAR_SUPPORT or (o.has("release") and absi(f - release) <= NEAR_SUPPORT)): continue
				var l: float = most.call(names, [e.id]); var depth := -INF
				for q: Array in balls: if (q[1] - e.c).length() < q[2] + e.r + l: depth = maxf(depth, box_overlap(q[0], e.box).depth)
				if depth > l: push.call("COLLIDE", "%s x %s" % [id, e.id], i, depth, l)
	KeyChecks.key_issues(m, limits, push)
	return issues
