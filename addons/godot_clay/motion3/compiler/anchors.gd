extends RefCounted
## Hand-target anchors (world, body, bone, segment, object, landmark, prop, person) and hand-held props.
## Ported from CozyClay 3.3.10 src/motion3/compiler/anchors.js (AGPL-3.0-or-later). What cannot be resolved ends the compile:
## Motion.fail with the original's message, the point answered then being the hips.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Sockets := preload("res://addons/godot_clay/motion3/sockets.gd")
const Support := preload("res://addons/godot_clay/motion3/compiler/support_hold.gd")
const People := preload("res://addons/godot_clay/motion3/people.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const SIDES := {"l": "Left", "r": "Right"}
const ARMS := ["r", "l"]           # pose.gd solves the right arm, then the left
const HAND := {"l": "left", "r": "right"}
const MAX_NEST := 16

## Shoulder to wrist with the arm straight, m.
static func arm_reach(sk: Sk, k: String) -> float:
	var p := sk.rest_world_pos; var i := sk.index; var side: String = SIDES[k]
	return (p[i[side + "ForeArm"]] - p[i[side + "Arm"]]).length() + (p[i[side + "Hand"]] - p[i[side + "ForeArm"]]).length()

## The world point of anchor `name` on the (partial) pose s; side: the hand it is a target for while that hand is solved.
static func resolve_anchor(m: Motion, name: String, s: Sk.State, diag: Dictionary, c: Dictionary, side := "") -> Vector3:
	var a: Variant = m.spec.get("anchors", {}).get(name)
	if a == null: return _refuse(m, s, "unknown anchor \"%s\"" % name)
	var p := _point(m, a, name, s, diag, c, side)
	# a point off the root (a pocket) the pose put inside the skin goes out onto it
	if a.kind != "body" or m.keep_out == null: return p
	return Body.keep_out(m.keep_out.body, m.sk, s, Body.keep_out(m.keep_out.body, m.sk, s, p, Body.HAND_CLEAR, m.keep_out.skip), Body.HAND_CLEAR, m.keep_out.skip)

static func _refuse(m: Motion, s: Sk.State, message: String) -> Vector3: m.fail(message); return s.P[m.sk.index.Hips]

## The pose an object anchor's `local` is in at frame diag.frame: where the object is then; the hand that carries it keeps its rest pose.
static func object_frame(m: Motion, object: String, name: String, now: Dictionary, side := "") -> Dictionary:
	var f: int = now.diag.get("frame", -1); var hand := Obj.hand_of(m, object, f) if f >= 0 else ""; var pose: Variant = null
	if side != "" and hand != "" and ARMS.find(hand) > ARMS.find(side):
		m.fail("anchor \"%s\" is on \"%s\", which the %s hand holds at f%d; the right arm is solved before the left, so the right hand cannot follow it. Carry \"%s\" in the right hand (a right-hand prop) and put the left hand on it, or give the right hand another anchor" % [name, object, HAND[hand], f, object])
	elif f < 0 or (hand != "" and hand == side):
		pose = Obj.resting_at(m, object, f)
		if pose == null: pose = Obj.objects_at(m, maxi(f, 0)).get(object)
		if pose == null: pose = m.scene.groups.get(object)
	elif _enter(m, name, object, f): pose = Obj.object_pose_at(m, object, f, now); m.nest -= 1
	if pose == null: m.fail("anchor \"%s\" names unknown object \"%s\"" % [name, object]); return {"pos": now.s.P[m.sk.index.Hips], "R": Basis()}
	return pose

## Reading an object may solve another frame, whose hands read objects again: a chain deeper than MAX_NEST is a loop.
static func _enter(m: Motion, name: String, object: String, f: int) -> bool:
	if m.nest >= MAX_NEST: m.fail("anchor \"%s\" on \"%s\" at f%d reads a pose that needs this frame solved again (an anchor and carry loop); anchor the hand on a point that does not ride on the hand it moves" % [name, object, f]); return false
	if m.error != "": return false
	m.nest += 1
	return true

static func _point(m: Motion, a: Dictionary, name: String, s: Sk.State, diag: Dictionary, c: Dictionary, side: String) -> Vector3:
	var sk := m.sk; var i := sk.index; var off := Carried.opt_vec(a, "offset")
	match a.kind:
		"world": return M.v3(a.p)
		"body": return (c.root if c.get("root") != null else s.P[i.Hips]) + M.ry(c.get("yaw", 0.0)) * M.v3(a.p)
		"bone": return s.P[i[a.bone]] + off
		"segment":
			var p := s.P[i[a.from]]; var d := s.P[i[a.to]] - p; var t: float = a.get("t", 0.45 if a.get("reach") else 0.5)
			if not a.get("reach"): return p + d * t + off
			# slides toward `from` until the arm reaches
			var sh := s.P[i[SIDES[a.reach] + "Arm"]]; var r := 0.95 * arm_reach(sk, a.reach); var least: float = a.get("tMin", 0.15)
			while t >= least:
				if (p + d * t + off - sh).length() <= r: return p + d * t + off
				t -= 0.01
			return p + d * least + off
		"object":
			if a.get("grasp") and not a.has("local"): return anchor_socket(m, name, s, diag, c, side).p
			var o := object_frame(m, a.object, name, {"s": s, "diag": diag, "c": c}, side); return o.pos + o.R * Carried.opt_vec(a, "local")
		"landmark":
			var at: Variant = sk.landmarks.get(a.name)
			return Sk.bone_point(s, i.Head, at) if at is Vector3 else _refuse(m, s, "unknown landmark \"%s\"" % a.name)
		"prop":
			var p: Variant = _prop_on_carry(m, a, name, diag.get("frame", -1))
			if p == null: p = diag.get("props", {}).get(a.prop, {}).get(a.point)
			return p + off if p != null else _refuse(m, s, "anchor \"%s\" needs prop %s.%s, which is held by an arm solved later" % [name, a.prop, a.point])
		"person":
			var p: Variant = People.person_joint(m.scene, a.person, a.bone, diag.get("frame", 0))
			return p + off if p != null else _refuse(m, s, "anchor \"%s\" names person \"%s\" bone \"%s\", which the scene does not have (people: %s)" % [name, a.person, a.bone, People.people_list(m.scene)])
	return _refuse(m, s, "anchor \"%s\" has unknown kind \"%s\"" % [name, a.kind])

## A prop's point at a frame its hand does not hold what it carries: where the point sits on the object at the nearest grab or release.
static func _prop_on_carry(m: Motion, a: Dictionary, name: String, f: int) -> Variant:
	var props: Dictionary = m.spec.get("props", {}); var hand: String = props.get(a.prop, {}).get("hand", ""); var own: Dictionary = m.spec.get("objects", {}); var pick := ""; var at := 0
	if hand == "" or f < 0: return null
	for id: String in own:
		if not Carried.is_carried(own[id]) or props.get(own[id].prop, {}).get("hand") != hand: continue
		var span := Obj.span_of(m, own[id])
		if f >= span[0] and f <= span[1]: return null
		var t := span[0] if f < span[0] else span[1]
		if pick == "" or absi(f - t) < absi(f - at): pick = id; at = t
	if pick == "" or not _enter(m, name, pick, at): return null
	var there: Variant = Obj.frame_at(m, at).diag.get("props", {}).get(a.prop, {}).get(a.point); m.nest -= 1
	var was: Variant = Obj.object_pose_at(m, pick, at); var now: Variant = Obj.object_pose_at(m, pick, f)
	return now.pos + now.R * ((there - was.pos) * (was.R as Basis)) if there != null and was != null and now != null else null

## The socket (sockets.gd) an object anchor with `grasp` takes the hand by, in world space; picked once per compile.
static func anchor_socket(m: Motion, name: String, s: Sk.State, diag: Dictionary, c: Dictionary, side := "") -> Dictionary:
	var a: Dictionary = m.spec.anchors[name]; var now := {"s": s, "diag": diag, "c": c}; var sk := m.sk
	if a.grasp == "support" and m.scene.objects.has(a.object): return Support.support_at(m, name, a, now, side)
	var local: Variant = null
	if a.get("local"): var o := object_frame(m, a.object, name, now, side); local = o.pos + o.R * M.v3(a.local)
	var near: Vector3 = local if local != null else s.P[sk.index[SIDES[side] + "Arm" if side != "" else "Hips"]]
	if not m.sockets.has(name):
		var pick: Variant = null; var least := INF
		if a.get("socket"): pick = Sockets.socket_named(m.scene, a.object, a.socket)
		else:
			for k: Dictionary in Sockets.sockets_of(m.scene, a.object):
				var d := Sockets.socket_distance(Sockets.socket_world(k, object_frame(m, k.owner, name, now, side)), near)
				if d < least: least = d; pick = k
		m.sockets[name] = pick
	var sock: Variant = m.sockets[name]; var w: Dictionary
	if sock != null: w = Sockets.socket_world(sock, object_frame(m, sock.owner, name, now, side))
	else: w = {"p": local if local != null else object_frame(m, a.object, name, now, side).pos, "axis": null, "from": null, "thumb": null, "radius": null, "rim": null, "normal": null}
	if sock != null and sock.rim: w = _rim_hold(m, name, side, object_frame(m, sock.owner, name, now, side), w, near)
	elif local != null: w.p = local
	elif w.axis != null and w.radius != null and w.radius > 0:
		# a thick body holds its axis further off the finger middles than the grasp's point does: the point moves out toward the shoulder
		var out: float = w.radius - absf(Vocab.GRASP_POINTS.get(a.grasp, [0, 0, 0])[2]); var v: Vector3 = s.P[sk.index[SIDES.get(side, "Right") + "Arm"]] - w.p; v -= w.axis * v.dot(w.axis)
		if out > 1e-4 and v.length() > 1e-6: w.p += M.norm(v) * out
	if w.axis == null and w.from == null:
		# no axis and no side (a box, a wall): the palm faces against the nearest face
		w.from = Sockets.face_from(Obj.parts_of(m.scene, a.object).map(func(id: String) -> Dictionary: var at := object_frame(m, id, name, now, side); return {"pos": at.pos, "R": at.R, "half": m.scene.objects[id].half}), w.p)
	return w

## A rim socket held by hand `side`: the rim point nearest q the first time it is asked, kept in the rim's own axes.
static func _rim_hold(m: Motion, name: String, side: String, pose: Dictionary, w: Dictionary, q: Vector3) -> Dictionary:
	var key := name + "|" + side
	if side == "": for k: String in m.rims: if k.begins_with(name + "|") and not k.ends_with("|"): key = k; break
	if not m.rims.has(key): var r := Sockets.rim_point(w, q); m.rims[key] = {"at": (r.p - pose.pos) * (pose.R as Basis), "axis": r.axis * (pose.R as Basis)}
	return Sockets.socket_world(m.rims[key], pose)

## Points of every prop held by hand k, in world space, written to diag.props; only: the names that are asked for, null for all.
static func measure_props(m: Motion, k: String, s: Sk.State, diag: Dictionary, only: Variant = null) -> void:
	var props: Dictionary = m.spec.get("props", {}); var mine := props.keys().filter(func(name: String) -> bool: return props[name].get("hand") == k and (only == null or only.has(name)))
	if mine.is_empty(): return
	var ax := L.palm_axes(m.sk, s, SIDES[k])
	for name: String in mine:
		var origin := Carried.mean_of(s.P, m.sk, props[name].origin); var pts := {}; var own: Dictionary = props[name].get("points", {})
		for pn: String in own: pts[pn] = origin + ax * M.v3(own[pn])
		pts.origin = origin; pts.axes = ax; diag.get_or_add("props", {})[name] = pts
