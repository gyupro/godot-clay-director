extends RefCounted
## Things put where they belong by what they stand beside, on, between or in: a list of steps, each of which sees what the ones before it made; and what the end of it shows wrong.
## Ported from CozyClay 3.3.10: src/studio-agent-commands.js (arrangement, for objects), src/studio-local-frame.js, src/agent-arg-shapes.js, clampWarning of src/receipt-findings.js.      License: AGPL-3.0-or-later (godot_clay).
## state: {objects, characters, camera?: {position, lookAt}, frame?, floorY?}; ports: {bounds: func(entity, state) -> {min, max, points?, bones?, radii?} or null, takes?, models?} (facts.gd).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Made := preload("res://addons/godot_clay/stage/made.gd")
const Facts := preload("res://addons/godot_clay/stage/facts.gd")
const Coplanar := preload("res://addons/godot_clay/stage/coplanar.gd")
const EPS := 1e-8
const FURTHEST := 0.3          # how far a blocked thing may be moved on
const PLACES := ["world", "relativeTo", "between", "onObject"]
const NO_BOUNDS := "Its evaluated bounds are not available yet (a body or model still loading); wait a moment and send the same command again."
const ROUND_ONES := ["cutout", "sphere", "capsule", "cone", "empty", "sculpt"]          # nothing can stand on them

var state := {}
var ports := {}
var rows: Array:
	get: return state.objects
	set(v): state = state.merged({"objects": v}, true)
var made := {}                 # name: id of what this list made
var lifted := {}
var bad := {}

func _no(code: String, message: String) -> Dictionary:
	if bad.is_empty(): bad = {"code": code, "message": message}
	return {}
static func _short(t: String, most := 120) -> String: return t if t.length() <= most else t.left(most - 1) + "…"
static func _fourth(v: float) -> String: return JS.num(JS.parse_number(JS.fixed(v, 4)))
static func _at(o: Dictionary) -> Array: return [Facts._n(o, "x"), Facts._n(o, "y"), Facts._n(o, "z")]
static func _xyz(p: Array) -> Dictionary: return {"x": p[0], "y": p[1], "z": p[2]}
## The warning that a number asked for was moved to its limit, {} when none was.
static func clamped(id: String, asked: Dictionary, kept: Dictionary) -> Dictionary:
	var told := PackedStringArray()
	for k: String in asked:
		if not JS.is_num(asked[k]) or not JS.is_num(kept.get(k)) or absf(asked[k] - kept[k]) < 1e-9: continue
		var side := "minimum" if asked[k] < kept[k] else "maximum"; told.append("%s %s→%s (%s %s%s)" % [k, _fourth(asked[k]), _fourth(kept[k]), side, _fourth(kept[k]), " m" if k.length() == 1 else ""])
	return {"code": "CLAMPED", "id": id, "message": _short("Clamped: " + "; ".join(told))} if told.size() else {}
## The other spellings of a place, before the arguments are checked: {x, z} is {world: {x, y: 0, z}}.
static func spelled(args: Dictionary) -> Dictionary:
	if not args.get("ops") is Array: return args
	return args.merged({"ops": args.ops.map(func(op: Variant) -> Variant:
		var p: Variant = JS.field(op, "position"); if not p is Dictionary or PLACES.any(func(k: String) -> bool: return p.has(k)) or p.keys().any(func(k: String) -> bool: return not k in ["x", "y", "z"]): return op
		if not JS.is_num(p.get("x")) or not JS.is_num(p.get("z")) or p.has("y") and not JS.is_num(p.y): return op
		return op.merged({"position": {"world": {"x": p.x, "y": p.get("y", 0.0), "z": p.z}}}, true))}, true)

# --------------------------------------------------------------- who is meant ---

func _entity(id: Variant) -> Dictionary: var e: Variant = Facts.by_id(state, id); return e if e != null else _no("AMBIGUOUS_TARGET", "Target ID is not present in the admitted scene.")
func _name(e: Dictionary) -> String: return JS.text(e.get("name", "")) if Facts._is_thing(e) else Facts.name_of(e)
func _ref(ref: String, field: String, own: Variant) -> String:
	var id := ref
	if Facts.by_id(state, ref) == null:
		var named := Facts._all(state).filter(func(e: Dictionary) -> bool: return Made._plain(_name(e)) == Made._plain(ref))
		if named.size() > 1: _no("AMBIGUOUS_TARGET", "%s '%s' matches %d objects by name (%s); reference one by id." % [field, ref, named.size(), ", ".join(PackedStringArray(named.map(func(e: Dictionary) -> String: return e.id)))]); return ""
		if named.is_empty(): _no("AMBIGUOUS_TARGET", "%s '%s' not found; reference an existing id, or a part created EARLIER in this batch by its name (create it before it is referenced)." % [field, ref]); return ""
		id = named[0].id
	if JS.same(id, own): _no("INVALID_ARGUMENT", "%s '%s' is the object being placed; reference a different part." % [field, ref])
	return id
func _with_refs(op: Dictionary, own: Variant) -> Dictionary:
	var out := op.duplicate(); var p: Variant = op.get("position"); var f: Variant = op.get("facing")
	if p != null:
		out.position = p.duplicate()
		for k: String in ["relativeTo", "onObject"]: if p.has(k): out.position[k] = _ref(p[k], k, own)
		if p.get("between") is Array: out.position.between = p.between.map(func(r: String) -> String: return _ref(r, "between", own))
		if p.get("support") is Dictionary: out.position.support = {"objectId": _ref(p.support.objectId, "support.objectId", own)}
	if f != null: for k: String in ["towardId", "awayFromId", "sameAsId"]: if f.has(k): out.facing = {k: _ref(f[k], "facing." + k, own)}; break
	return out

# ------------------------------------------------------------- where it stands ---

func _points(e: Dictionary) -> Array: var g := Facts.geometry(e, state, ports); return g.corners if g.size() else [_no("TARGET_NOT_READY", NO_BOUNDS)].slice(1)
static func _along(points: Array, axis: Array) -> Array:
	var lo := INF; var hi := -INF; for p: Array in points: var v := V64.dot(p, axis); lo = minf(lo, v); hi = maxf(hi, v)
	return [lo, hi]
static func _lowest(points: Array) -> float: return _along(points, [0.0, 1.0, 0.0])[0]
func _axis(spec: Dictionary, reference: Dictionary) -> Array:
	var ahead := [0.0, 0.0, 1.0]; var right := [1.0, 0.0, 0.0]
	if spec.basis == "subject": var a: float = reference.rot * M4.DEG; ahead = [V64.sn(a), 0.0, V64.cs(a)]; right = V64.cross(ahead, [0.0, 1.0, 0.0])
	elif spec.basis != "world":
		if state.get("camera") == null: _no("TARGET_NOT_READY", "Shot camera is unavailable."); return []
		ahead = V64.sub(Facts.xyz(state.camera.lookAt), Facts.xyz(state.camera.position)); ahead[1] = 0.0; var l := V64.ln(ahead)
		if l < EPS: _no("AMBIGUOUS_BASIS", "Shot camera has no horizontal forward direction."); return []
		ahead = ahead.map(func(v: float) -> float: return v / l); right = V64.cross(ahead, [0.0, 1.0, 0.0])
	var way: Array = right if spec.side in ["left", "right"] else ahead; return way.map(func(v: float) -> float: return -v) if spec.side in ["left", "behind"] else way
func _support(spec: Dictionary) -> Dictionary:
	var id: Variant = spec.onObject if spec.get("onObject") != null else spec.support.objectId if spec.get("support") is Dictionary else null
	if not JS.truthy(id): return {"y": Facts._n(state, "floorY"), "label": "floor"}
	var o := _entity(id); if bad.size(): return {}
	if not Facts._is_thing(o) or o.renderer in ROUND_ONES or JS.truthy(o.get("path")) or JS.truthy(o.get("attach")) or absf(o.rotX) > EPS or absf(o.rotZ) > EPS or Facts.hidden(o, state): return _no("TARGET_NOT_READY", "Support must be a stationary solid upright surface.")
	return {"y": o.y + Things.support_height(o) * o.scaleY, "label": "object:%s" % id, "object": o}
func _yaw(spec: Variant, e: Dictionary) -> float:
	if spec == null: return e.rot
	if spec.has("yawDeg"): return spec.yawDeg
	var other := _entity(spec.get("towardId", spec.get("awayFromId", spec.get("sameAsId")))); if bad.size(): return 0.0
	if spec.has("sameAsId"): return other.rot
	var dx: float = other.x - e.x; var dz: float = other.z - e.z; if V64.ln([dx, dz, 0.0]) < EPS: _no("AMBIGUOUS_BASIS", "Coincident targets have no facing direction."); return 0.0
	return V64.at2(dx, dz) / M4.DEG + (180.0 if spec.has("awayFromId") else 0.0)
static func _put(e: Dictionary, patch: Dictionary) -> Dictionary: return Things.update([e], e.id, patch)[0]
## {entity, relation}: relation is what holds between it and what it was put beside, {} when it was put by numbers.
func _place(e: Dictionary, op: Dictionary) -> Dictionary:
	var spec: Variant = op.get("position"); var now := e; var facing: Variant = op.get("facing")
	if spec == null or spec.get("world") != null:
		if spec != null: now = _put(now, spec.world)
		var yaw := _yaw(facing, now); return {} if bad.size() else {"entity": _put(now, {"rot": yaw}), "relation": {}}
	var under := _support(spec); if bad.size(): return {}
	var axis := []; var beside := {}; var at := {}
	if spec.get("relativeTo") != null:
		beside = _entity(spec.relativeTo); if bad.size(): return {}
		axis = _axis(spec, beside); if bad.size(): return {}
	if spec.get("between") != null:
		var a := _entity(spec.between[0]); var b := _entity(spec.between[1]); if bad.size(): return {}
		at = {"x": a.x + (b.x - a.x) * spec.fraction, "y": under.y, "z": a.z + (b.z - a.z) * spec.fraction}
	elif spec.get("onObject") != null: at = {"x": under.object.x + Facts._n(spec.get("offsetXZ"), "x"), "y": under.y, "z": under.object.z + Facts._n(spec.get("offsetXZ"), "z")}
	else: at = {"x": beside.x + axis[0], "y": under.y, "z": beside.z + axis[2]}
	now = _put(now, at); var settled := false
	# which way it looks and how wide it then is hang together: again until neither moves
	for i in 32:
		var before := now; var yaw := _yaw(facing, now); if bad.size(): return {}
		now = _put(now, {"rot": yaw})
		if axis.size():
			var theirs := _points(beside); var own := _points(now); if bad.size(): return {}
			var shift: float = _along(theirs, axis)[1] + spec.gapM - _along(own, axis)[0]; now = _put(now, {"x": now.x + axis[0] * shift, "z": now.z + axis[2] * shift})
		if V64.ln([now.x - before.x, now.z - before.z, now.rot - before.rot]) < EPS: settled = true; break
	if not settled: return _no("AMBIGUOUS_BASIS", "Facing and placement cannot satisfy the requested relation.")
	if JS.truthy(now.get("renderer")) and not JS.truthy(now.get("attach")) and not JS.truthy(now.get("path")) and (absf(now.rotX) > EPS or absf(now.rotZ) > EPS): now = _put(now, {"y": now.y + under.y - _lowest(_points(now))})
	var points := _points(now); if bad.size(): return {}
	if absf(_lowest(points) - under.y) > EPS: return _no("TARGET_NOT_READY", "Tilted or offset bounds cannot rest on the requested support.")
	var out := {"id": now.id, "spec": spec, "axis": axis, "support": under.label, "baseY": under.y}
	if axis.size():
		var gap: float = _along(points, axis)[0] - _along(_points(beside), axis)[1]; if absf(gap - spec.gapM) > EPS: return _no("INVALID_ARGUMENT", "Domain limits prevent the requested clearance.")
		out.merge({"actualGapM": gap, "requestedGapM": spec.gapM, "basis": spec.basis})
	return {"entity": now, "relation": out}
func _overlaps(e: Dictionary) -> Array: var r: Variant = Facts.overlaps(e, state, ports); return r if r != null else [_no("TARGET_NOT_READY", NO_BOUNDS)].slice(1)
## Moved on the way it was put, once, past what stands in it.
func _avoid(e: Dictionary, relation: Dictionary) -> Dictionary:
	var blocked := _overlaps(e); if bad.size() or blocked.is_empty(): return e
	var own := Facts._aabb(_points(e)); var far := -INF; var axis: Array = relation.axis
	for o: Dictionary in blocked:
		var least := INF
		for k: String in ["x", "z"]: var a: float = axis[0 if k == "x" else 2]; if absf(a) > EPS: least = minf(least, (o.bounds[k].max - own[k].min) / a if a > 0.0 else (o.bounds[k].min - own[k].max) / a)
		far = maxf(far, least)
	if far > FURTHEST + EPS: return _no("VERIFICATION_FAILED", "Avoidance needs more than the authorized 0.3 m adjustment.")
	var moved := _put(e, {"x": e.x + axis[0] * far, "z": e.z + axis[2] * far}); if _overlaps(moved).size(): return _no("VERIFICATION_FAILED", "The single outward avoidance adjustment is still blocked.")
	relation.actualGapM += far; relation.adjustmentM = far; return moved

# --------------------------------------------- in the frame of what carries it ---

static func _tilt(a: Dictionary) -> float: return absf(a.x) + absf(a.z)
## Degrees of a turn; of the two ways to write it the one that pitches and rolls less.
static func _degrees(q: Array) -> Dictionary:
	var e := M4.euler_quat(q); var a := {"x": e[0] / M4.DEG, "y": e[1] / M4.DEG, "z": e[2] / M4.DEG}; var wrap := func(v: float) -> float: return fmod(fmod(v + 540.0, 360.0) + 360.0, 360.0) - 180.0
	var b := {"x": wrap.call(a.x + 180.0), "y": wrap.call(180.0 - a.y), "z": wrap.call(a.z + 180.0)}; return b if _tilt(b) < _tilt(a) - 1e-9 else a
static func local_to_world(parent: Dictionary, position: Dictionary, turn: Dictionary) -> Dictionary:
	var q := Things.turn_of(parent); return {"position": _xyz(V64.add(M4.quat_turn(q, Facts.xyz(position)), _at(parent))), "rotationDeg": _degrees(M4.quat_mul(q, M4.quat_euler(turn.x * M4.DEG, turn.y * M4.DEG, turn.z * M4.DEG)))}
static func world_to_local(parent: Dictionary, o: Dictionary) -> Dictionary:
	var q := M4.quat_inv(Things.turn_of(parent)); return {"position": _xyz(M4.quat_turn(q, V64.sub(_at(o), _at(parent)))), "rotationDeg": _degrees(M4.quat_mul(q, Things.turn_of(o)))}
## Where a thing is in the frame that carries it, null for one that stands by itself.
static func local_place(o: Dictionary, objects: Array) -> Variant:
	var tidy := func(p: Dictionary) -> Dictionary: return {"x": Rec.tidy(p.x), "y": Rec.tidy(p.y), "z": Rec.tidy(p.z)}
	if o.get("attach") != null: return {"position": tidy.call(_xyz(_at(o))), "rotationDeg": tidy.call({"x": Facts._n(o, "rotX"), "y": Facts._n(o, "rot"), "z": Facts._n(o, "rotZ")})}
	var parent: Variant = Rec.find(objects, o.parent) if JS.truthy(o.get("parent")) else null; if parent == null or parent.get("attach") != null or o.get("path") != null: return null
	var l := world_to_local(parent, o); return {"position": tidy.call(l.position), "rotationDeg": tidy.call(l.rotationDeg)}
static func _ride(o: Dictionary) -> String: return "%s's %s" % [o.attach.characterId, o.attach.bone if o.attach.get("bone") != null else "root"]
static func _less(op: Dictionary) -> Dictionary: var out := op.duplicate(); out.erase("space"); out.erase("facing"); return out
func _on_bone(op: Dictionary, e: Dictionary) -> Dictionary:
	var own: bool = op.get("space") == "parent"; var p: Variant = op.get("position"); var f: Variant = op.get("facing"); var turn: Variant = op.get("rotationDeg")
	if not own and (p != null or turn != null or f != null): return _no("INVALID_ARGUMENT", "%s rides %s: its position and rotation are stored in that frame. Give space \"parent\" to set them there (metres and degrees, the bone's unscaled frame), or object.detach it first." % [e.id, _ride(e)])
	if not own: return op
	if p != null and p.get("world") == null: return _no("INVALID_ARGUMENT", "space \"parent\" takes position {world:{x,y,z}} as metres in %s frame; relativeTo, between and onObject resolve in world space." % _ride(e))
	if f != null and not f.has("yawDeg"): return _no("INVALID_ARGUMENT", "space \"parent\" takes facing {yawDeg} only (local yaw); towardId, awayFromId and sameAsId are world-space.")
	if p == null and turn == null and f == null and op.get("scale") == null: return _no("INVALID_ARGUMENT", "space \"parent\" applies to position, rotationDeg, facing or scale; none was given.")
	var out := _less(op); if f != null and turn == null: out.rotationDeg = {"x": Facts._n(e, "rotX"), "y": f.yawDeg, "z": Facts._n(e, "rotZ")}
	return out
func _in_parent(op: Dictionary, e: Dictionary) -> Dictionary:
	var fresh: bool = op.op == "create"; var p: Variant = op.get("position"); var f: Variant = op.get("facing"); var turn: Variant = op.get("rotationDeg")
	if fresh and not op.has("parent"): return _no("INVALID_ARGUMENT", "space \"parent\" needs `parent` on a create: an existing object id, or the name of an object created earlier in this batch.")
	if not fresh and not JS.truthy(e.get("parent")): return _no("INVALID_ARGUMENT", "space \"parent\" needs an object that already has a parent; group it under one first, or omit space for world coordinates.")
	var id: Variant = (op.parent if Rec.find(rows, op.parent) != null else made.get(Made._plain(op.parent))) if fresh else e.parent; var parent: Variant = Rec.find(rows, id)
	if parent == null: return _no("AMBIGUOUS_TARGET", "space \"parent\": the parent is neither an existing object id nor an object created earlier in this batch.")
	if parent.get("attach") != null: return _no("CAPABILITY_MISSING", "space \"parent\": %s rides %s, and a record grouped under it does not follow it; put the object on that frame with object.attach { local }." % [parent.id, _ride(parent)])
	if p == null and turn == null and f == null: return _no("INVALID_ARGUMENT", "space \"parent\" applies to position, rotationDeg or facing; none was given.")
	if p != null and p.get("world") == null: return _no("INVALID_ARGUMENT", "space \"parent\" takes position {world:{x,y,z}} as local metres from the parent pivot; relativeTo, between and onObject resolve in world space, so omit space for them.")
	if f != null and not f.has("yawDeg"): return _no("INVALID_ARGUMENT", "space \"parent\" takes facing {yawDeg} only (local yaw); towardId, awayFromId and sameAsId are world-space.")
	var zero := {"x": 0.0, "y": 0.0, "z": 0.0}; var now := {"position": zero, "rotationDeg": zero} if fresh else world_to_local(parent, e)
	var asked: Variant = turn if turn != null else now.rotationDeg.merged({"y": f.yawDeg}, true) if f != null else zero if fresh else null
	var world := local_to_world(parent, p.world if p != null else now.position, asked if asked != null else now.rotationDeg); var out := _less(op)
	if p != null: out.position = {"world": world.position}
	if asked != null: out.rotationDeg = world.rotationDeg
	return out

# ------------------------------------------------------------------ the steps ---

static func _patch(op: Dictionary) -> Dictionary:
	var out := {}; if op.has("name"): out.name = Made._plain(op.name)
	for k: String in ["color", "hidden"]: if op.has(k): out[k] = op[k]
	if op.has("scale"): out.merge({"scaleX": op.scale.x, "scaleY": op.scale.y, "scaleZ": op.scale.z})
	if op.get("rotationDeg") != null: out.merge({"rotX": op.rotationDeg.x, "rot": op.rotationDeg.y, "rotZ": op.rotationDeg.z})
	return out
func _taken(name: Variant, own: Variant = null) -> bool:
	var holder: Variant = Made.name_holder(rows, name, own); if holder != null: _no("DUPLICATE_NAME", Made.taken_text(name, holder))
	return holder != null
func _create(op: Dictionary) -> Dictionary:
	if JS.truthy(op.get("name")) and _taken(op.name): return {}
	var parent: Variant = null
	if op.has("parent"):
		parent = op.parent if Rec.find(rows, op.parent) != null else made.get(Made._plain(op.parent))
		if parent == null: return _no("AMBIGUOUS_TARGET", "Create parent '%s' is neither an existing object id nor an object created earlier in this batch; create the parent first." % op.parent)
	var e := Things.create(op.source.kind, rows); if e.is_empty(): return _no("INVALID_ARGUMENT", "Unsupported object library kind.")
	rows = rows + [e]; if parent != null: rows = Things.set_parent(rows, e.id, parent); e = Rec.find(rows, e.id)          # in its group before it is placed: one body then
	return e
## One thing made or changed: its warnings of limits go to `clamps`, what it was put beside to `relations`.
func _step(raw: Dictionary, e: Dictionary, avoid: bool, clamps: Array, relations: Array) -> void:
	var op := _with_refs(raw, raw.get("id")); if bad.size(): return
	if op.op == "create": e = _create(op)
	elif op.has("name"): _taken(op.name, e.id)
	if bad.size(): return
	var rides := JS.truthy(e.get("attach")); if rides: op = _on_bone(op, e)
	elif op.get("space") == "parent": op = _in_parent(op, e)
	if bad.size(): return
	e = _put(e, _patch(op)); var placed := _place(e, op); if bad.size(): return
	e = placed.entity; var relation: Dictionary = placed.relation; var world: Variant = JS.field(op.get("position"), "world"); var asked := JS.dict(world).duplicate()
	if rides: e = e.merged(JS.dict(world), true)
	else:
		var low := NAN if JS.truthy(e.get("path")) else _lowest(_points(e)); var y: Variant = Facts.lift_off_deck(e, world != null or relation.get("support") == "floor", low, Facts._n(state, "floorY")); if bad.size(): return
		lifted.erase(e.id); if y != null: lifted[e.id] = true; e = _put(e, {"y": y}); asked.erase("y")
	if op.has("scale"): asked.merge({"scaleX": op.scale.x, "scaleY": op.scale.y, "scaleZ": op.scale.z})
	var moved := clamped(e.id, asked, e); if moved.size(): clamps.append(moved)
	if avoid and relation.get("axis", []).size():
		e = _avoid(e, relation); if bad.size(): return
		e = _put(e, {"rot": _yaw(op.get("facing"), e)}); var beside := _entity(op.position.relativeTo); if bad.size(): return
		relation.actualGapM = _along(_points(e), relation.axis)[0] - _along(_points(beside), relation.axis)[1]
		if relation.actualGapM < op.position.gapM - EPS: _no("VERIFICATION_FAILED", "Avoidance cannot preserve the requested facing and minimum clearance."); return
	var old: Dictionary = Rec.find(rows, e.id); var patch := {}; for k: String in e: if Rec.raw(e, k) != Rec.raw(old, k): patch[k] = e[k]
	var spot := {}; if rides: for k: String in ["x", "y", "z"]: if patch.has(k): spot[k] = patch[k]; patch.erase(k)
	rows = Things.update(rows, e.id, patch); if spot.size(): rows = rows.map(func(o: Dictionary) -> Dictionary: return o.merged(spot, true) if o.id == e.id else o)
	if relation.size(): relations.append(relation)
	if op.op == "create" and JS.truthy(op.get("name")): made[Made._plain(op.name)] = e.id
func _regroup(op: Dictionary) -> void:
	var to: Variant = op.parentId if op.op == "group" else null
	if to != null and Rec.find(rows, to) == null: _no("AMBIGUOUS_TARGET", "Group parent is unavailable."); return
	for child: String in op.childIds:
		var e: Variant = Rec.find(rows, child); if e == null: _no("AMBIGUOUS_TARGET", "Group child is unavailable."); return
		if e.get("attach") != null: _no("CAPABILITY_MISSING", "Attached grouping requires world transform conversion."); return
		if to != null and Things.descendants(rows, child).any(func(o: Dictionary) -> bool: return o.id == to): _no("INVALID_ARGUMENT", "Grouping would create a cycle."); return
		rows = Things.set_parent(rows, child, to)
func _coplanar(touched: Array) -> Array:
	var out := []; var roots := {}
	for o: Dictionary in rows: if o.id in touched: var root: String = Facts._root_of(o.id, state); if root != o.id or rows.any(func(c: Dictionary) -> bool: return JS.same(c.get("parent"), o.id)): roots[root] = true
	for root: String in roots:
		for pair: Dictionary in Coplanar.conflicts(rows.filter(func(o: Dictionary) -> bool: return Facts._root_of(o.id, state) == root)):
			if not pair.a in touched and not pair.b in touched: continue
			var planes := pair.planes.map(func(p: Dictionary) -> String: return "%s coincide at %s" % [p.face, "%s=%s" % [p.axis, JS.num(p.at)] if p.axis != null else "offset %s" % JS.num(p.at)]) as Array
			out.append({"code": "COPLANAR_FACES", "id": pair.b, "message": ("%s and %s %s" % [_called(pair.a), _called(pair.b), ", ".join(PackedStringArray(planes))]).left(120)})
	return out.slice(0, 2) + ([{"code": "COPLANAR_FACES", "count": out.size() - 2, "message": "%d more coplanar face pairs omitted" % (out.size() - 2)}] if out.size() > 2 else [])
func _called(id: Variant) -> String: var e: Variant = Facts.by_id(state, id); return _name(e) if e != null else JS.text(id)

## args: {ops, collisionPolicy: "report" | "avoid"} as the schema leaves them. {objects, affectedIds, checks, warnings, details} or {error: {code, message}}; `now` is left as it is.
static func run(args: Dictionary, now: Dictionary, with := {}) -> Dictionary: var a := new(); a.state = now.duplicate(); a.ports = with; var out := a._run(args); return {"error": a.bad} if a.bad.size() else out
func _run(args: Dictionary) -> Dictionary:
	var before := rows; var clamps := []; var relations := []; var avoid: bool = args.get("collisionPolicy") == "avoid"
	for op: Dictionary in args.ops:
		var e: Variant = Rec.find(rows, op.id) if JS.truthy(op.get("id")) else {}
		if e == null: return _no("AMBIGUOUS_TARGET", "Edited target '%s' is not present in the draft; ids of parts created in this batch are not known yet, so use the part name in position references and create it before it is referenced." % op.id)
		if op.op in ["create", "update"]: _step(op, e, avoid, clamps, relations)
		elif op.op == "remove": rows = Things.remove(rows, op.id)
		else: _regroup(op)
		if bad.size(): return {}
	var seen := {}; for o: Dictionary in before + rows: seen[o.id] = true
	var touched := seen.keys().filter(func(id: String) -> bool: return Rec.raw({"o": Rec.find(before, id)}, "o") != Rec.raw({"o": Rec.find(rows, id)}, "o")); var met := []
	for id: String in touched: var e: Variant = Facts.by_id(state, id); if e != null: met.append_array(_overlaps(e))
	if bad.size(): return {}
	for r: Dictionary in relations:
		if r.spec.get("relativeTo") == null: continue
		var beside := _entity(r.spec.relativeTo); if bad.size(): return {}
		var axis := _axis(r.spec, beside); if bad.size(): return {}
		var own: Variant = Rec.find(rows, r.id); if own == null: return _no("crash", "gone")
		var gap: float = _along(_points(own), axis)[0] - _along(_points(beside), axis)[1]; if bad.size(): return {}
		if not r.has("adjustmentM") and absf(gap - r.spec.gapM) > EPS: return _no("STALE_SCENE", "A relative reference changed during the atomic batch.")
		if gap < r.spec.gapM - EPS: return _no("VERIFICATION_FAILED", "The final batch no longer satisfies its minimum clearance.")
		r.actualGapM = gap
	if avoid and met.size(): return _no("VERIFICATION_FAILED", "The final batch is still blocked after its outward adjustments.")
	var warnings := clamps.slice(0, 3) + Facts.lift_warnings(lifted.keys().filter(func(id: String) -> bool: return Rec.find(rows, id) != null), _called)
	for m: Dictionary in met.slice(0, 5): warnings.append({"code": "FOOTPRINT_OVERLAP", "id": m.id, "message": ("%s overlaps %s by %s m" % [_called(m.of), _called(m.id), JS.num(JS.parse_number(JS.fixed(m.depth, 2)))]).left(120)})
	if met.size() > 5: warnings.append({"code": "FOOTPRINT_OVERLAP", "count": met.size() - 5, "message": "%d more footprint overlaps omitted" % (met.size() - 5)})
	warnings.append_array(_coplanar(touched)); var on := relations.filter(func(r: Dictionary) -> bool: return JS.truthy(r.get("adjustmentM"))); if on.size(): warnings.append({"code": "OUTWARD_ADJUSTMENT", "count": on.size()})
	var named := []; var most := 0.0; for m: Dictionary in met: most = maxf(most, m.depth); if not m.id in named: named.append(m.id)
	var checks := {"coverage": "same-frame-world-AABB-proxies", "overlapIds": named.slice(0, 100), "maximumFootprintOverlapM": most}
	if relations.size() == 1:
		var r: Dictionary = relations[0]; checks.merge({"support": r.support, "baseY": r.baseY, "relationSatisfied": true}); if r.axis.size(): checks.merge({"basis": r.basis, "requestedGapM": r.requestedGapM, "actualGapM": r.actualGapM})
	return {"objects": before if Rec.same(rows, before) else rows, "affectedIds": touched, "checks": checks, "warnings": warnings, "details": relations.map(func(r: Dictionary) -> Dictionary: var d := r.duplicate(); d.erase("axis"); return d)}
