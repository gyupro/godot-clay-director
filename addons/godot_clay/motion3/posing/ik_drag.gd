extends RefCounted
## One drag of a handle, from the first move to the keys it leaves: only the parts it moved are keyed, over a take as a correction of it (at one frame, or
## the same correction at both ends of a range). Ported from CozyClay 3.3.10 src/motion/ik-drag.js (AGPL-3.0-or-later).
##
##   var drag := Drag.new(ik, "leftHand", {"bodies": all, "active": "anna"})     # on the first move
##   drag.to(point); body.write(skeleton)                                         # on every move
##   layer.keys[frame] = Drag.bake(ik, frame, drag.moved, raw)                    # at the end; raw.call(frame): the body posed by the take alone

const PoseRig := preload("res://addons/godot_clay/motion3/posing/pose_rig.gd")
const Ik := preload("res://addons/godot_clay/motion3/posing/ik.gd")
const Keys := preload("res://addons/godot_clay/motion3/posing/ik_keys.gd")
const Capsules := preload("res://addons/godot_clay/motion3/posing/capsules.gd")
const Blockers := preload("res://addons/godot_clay/motion3/posing/blockers.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const PART := {"UpperArm": "uarm", "ForeArm": "farm", "Hand": "hand", "Thigh": "thigh", "Shin": "shin", "Foot": "foot"}
const STOPPED := "stopped at the other character's body; hold Alt while dragging to pass through"

var ik := {}; var track := ""; var chain := {}; var mid := false; var moved := {}; var floor_y := 0.0; var hint := ""      # hint: set once the handle was stopped
var projector: Blockers.Projector = null; var last: Variant = null; var _own := []; var _start := []

## track: a hand, foot, elbow or knee. o: bodies {id: PoseRig}, active, skip (ids that do not block), allow (a take's checks.allow, its "person:<id>" entries).
func _init(solver: Dictionary, handle: String, o := {}) -> void:
	ik = solver; track = handle; mid = Ik.MID.has(handle); chain = ik.chains.get(Ik.MID.get(handle, handle), {})
	if chain.is_empty() or not o.has("bodies"): return
	var shapes := Blockers.people(o.bodies, o.get("active", ""), o.get("skip", [])); var allow: Variant = o.get("allow")
	if shapes.is_empty(): return
	_own = Capsules.build(chain.rig).get("list", []).filter(func(c: Capsules.Capsule) -> bool: return c.chain == chain.id and c.hand == "")
	if _own.is_empty(): return
	projector = Blockers.Projector.new(shapes, func(part: String, id: String) -> float: var may: Variant = Checks.allowance(allow, qa_part(part), "person:" + Blockers.person_of(id)); return may if may != null else 0.0)
	last = _handle()

static func qa_part(id: String) -> String: return PART[id.substr(4 if id.begins_with("left") else 5)] + ("_l" if id.begins_with("left") else "_r")
func _handle() -> Vector3: return chain.rig.at(chain.bones[1 if mid else 2])
func _shown() -> Array:
	for c: Capsules.Capsule in _own: c.a = chain.rig.at(c.bones[0]); c.b = chain.rig.at(c.bones[-1])
	return _own
func _back() -> void: for i in 3: chain.rig.quat[chain.bones[i]] = _start[i]
func _solve(p: Vector3) -> void:
	if mid: Ik.solve_mid(chain, p)
	else: Ik.solve(chain, p, {"exact": true})
func _probe(p: Vector3) -> Array: _back(); _solve(p); return _shown()

## Where the handle may go for a wish: over the floor, then out of the others. through (Alt): past them, this once.
func clamped(p: Vector3, through := false) -> Vector3:
	var want := Ik.over_floor(track, p, chain.heights, floor_y)
	if projector == null or through: return want
	_start = chain.bones.map(func(b: int) -> Quaternion: return chain.rig.quat[b]); var from := {"at": _handle(), "capsules": _shown().map(func(c: Capsules.Capsule) -> Capsules.Capsule: var d := Capsules.Capsule.new(); d.id = c.id; d.a = c.a; d.b = c.b; d.radius = c.radius; return d)}
	var out := projector.project(want, _probe, last, from); _back()
	if out.depth == 0.0: last = out.target
	if out.target != want: hint = STOPPED
	return out.target
## Moves the handle to a wish and the limb with it. Answers where it went.
func to(p: Vector3, through := false) -> Vector3: var at := clamped(p, through); _solve(at); moved[chain.id] = true; return at

## The chains whose bones `write` changed.
static func changed_by(solver: Dictionary, write: Callable) -> Array:
	var rig: PoseRig = solver.chains.values()[0].rig; var was := rig.hold(); write.call()
	return solver.chains.keys().filter(func(id: String) -> bool: return solver.chains[id].bones.any(func(b: int) -> bool: return rig.quat[b] != was[1][b] or rig.pos[b] != was[0][b]))

## The take's own pose of `ids` at a frame, {q: {track: [turns]}, p: {track: place}}; the body is left as it was.
static func _base(solver: Dictionary, ids: Array, raw: Callable, frame: int) -> Dictionary:
	var rig: PoseRig = solver.chains.values()[0].rig; var held := rig.hold(); var out := {"q": {}, "p": {}}; raw.call(frame)
	for id: String in ids:
		if solver.chains.has(id): out.q[id] = solver.chains[id].bones.map(func(b: int) -> Quaternion: return rig.quat[b])
		elif solver.joints.has(id): out.q[id] = [rig.quat[solver.joints[id].bone]]; out.p[id] = rig.pos[solver.joints[id].bone]
	rig.restore(held); return out

## Whether two turns differ at all (32 bits tell a tenth of a millionth apart: from the chord, not from a cosine near 1).
static func _turned(a: Quaternion, b: Quaternion) -> bool:
	var u := Vector4(a.x, a.y, a.z, a.w); var v := Vector4(b.x, b.y, b.z, b.w); return minf((u - v).length(), (u + v).length()) > 1e-7

## The keys a drag of `ids` leaves at a frame, {track: key}: corrections of the take with `raw`, else the pose itself. Empty: nothing.
static func bake(solver: Dictionary, frame: int, ids: Variant, raw := Callable()) -> Dictionary:
	var list: Array = ids.keys() if ids is Dictionary else ids
	if list.is_empty(): return {}
	var base := _base(solver, list, raw, frame) if raw.is_valid() else {}; var l := Keys.layer(); Keys.bake(solver, l, frame, list, {"base_q": base.q} if base.size() else {}); var out: Dictionary = l.keys.get(frame, {})
	if base.is_empty(): return out
	for id: String in out:
		if solver.chains.has(id): continue
		var k: Dictionary = out[id]; var was: Quaternion = base.q[id][0]; k.basePos = base.p[id]
		if k.q != null and _turned(k.q[0], was): k.baseQ = [was]
		else: k.q = null
	return out

## The correction of one frame (`entry`, from bake) at both ends of a range: {frame: {track: key}}, each marked with the range.
static func bake_range(solver: Dictionary, entry: Dictionary, from: float, to_: float, ids: Variant, raw := Callable()) -> Dictionary:
	var ends := [roundi(from), roundi(to_)]; ends.sort(); var out := {}; var rig: PoseRig = solver.chains.values()[0].rig; var held := rig.hold(); var span := {"start": ends[0], "end": ends[1]}; var list: Array = ids.keys() if ids is Dictionary else ids
	for frame: int in ends:
		var keys := entry
		if raw.is_valid(): raw.call(frame); _correct(solver, entry); keys = bake(solver, frame, list, raw)
		out[frame] = {}; for id: String in keys: out[frame][id] = (keys[id] as Dictionary).merged({"correctionRange": span.duplicate()}, true)
	rig.restore(held); return out
static func _correct(solver: Dictionary, entry: Dictionary) -> void:
	for id: String in entry:
		var k: Dictionary = entry[id]; var bones: Array = solver.chains[id].bones if solver.chains.has(id) else [solver.joints[id].bone] if solver.joints.has(id) else []; var rig: PoseRig = solver.chains.values()[0].rig
		if k.get("q") != null and k.get("baseQ") != null: for i in mini(bones.size(), k.baseQ.size()): rig.turn(bones[i], rig.quat[bones[i]] * (k.baseQ[i] as Quaternion).inverse() * (k.q[i] as Quaternion))
		if bones.size() == 1 and k.get("p") != null and k.get("basePos") != null: rig.pos[bones[0]] += (k.p as Vector3) - (k.basePos as Vector3)
