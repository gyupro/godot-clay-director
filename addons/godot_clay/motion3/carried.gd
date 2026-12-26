extends RefCounted
## Scene objects a hand carries (spec.objects[id] = {prop, grab?, release?, at?, along?, visible?}), rigid poses {pos, R} and hinges.
## Ported from CozyClay 3.3.10 src/motion3/carried.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const SIDES := {"l": "Left", "r": "Right"}
const MOVES := ["prop", "follow", "pivot", "axis", "channel", "keys", "fall"]

static func is_carried(o: Variant) -> bool: return o is Dictionary and o.get("prop") is String
static func is_follow(o: Variant) -> bool: return o is Dictionary and not is_carried(o) and o.has("follow")
## An entry that only shows, hides or dims its record.
static func is_switch(o: Variant) -> bool: return o is Dictionary and not MOVES.any(func(k: String) -> bool: return o.has(k))
static func moves_record(o: Variant) -> bool: return o is Dictionary and not is_switch(o)

static func opt_vec(o: Dictionary, key: String, d := Vector3.ZERO) -> Vector3:
	var v: Variant = o.get(key); return M.v3(v) if v is Array else v if v is Vector3 else d

static func mean_of(points: PackedVector3Array, sk: Sk, joints: Array) -> Vector3:
	var sum := Vector3.ZERO
	for b: String in joints: sum += points[sk.index[b]]
	return sum / joints.size()

## The point the hand holds the prop by on pose s.
static func prop_origin(sk: Sk, spec: Dictionary, s: Sk.State, prop: String) -> Vector3: return mean_of(s.P, sk, spec.props[prop].origin)

## The same as the bind pose has it against the hand bone: closing fingers do not move it.
static func _hand_origin(sk: Sk, prop: Dictionary, s: Sk.State) -> Vector3:
	var h: int = sk.index[SIDES[prop.hand] + "Hand"]
	return Sk.bone_point(s, h, sk.rest_world_rot[h].transposed() * (mean_of(sk.rest_world_pos, sk, prop.origin) - sk.rest_world_pos[h]))

## World {pos, R} of a carried record on pose s; fixed: the origin rides the hand bone (seat.gd).
static func carried_pose(sk: Sk, spec: Dictionary, s: Sk.State, o: Dictionary, fixed := false) -> Dictionary:
	var ax := L.palm_axes(sk, s, SIDES[spec.props[o.prop].hand]); var origin := _hand_origin(sk, spec.props[o.prop], s) if fixed else prop_origin(sk, spec, s, o.prop)
	var y := M.norm(ax * opt_vec(o, "along", Vector3(0, 0, 1))); var x := ax.x - y * ax.x.dot(y)
	if x.length() < 1e-6: x = ax.y - y * ax.y.dot(y)
	x = M.norm(x)
	return {"pos": origin + ax * opt_vec(o, "at"), "R": Basis(x, y, x.cross(y))}

## a * b for rigid poses.
static func compose(a: Dictionary, b: Dictionary) -> Dictionary: var r: Basis = a.R; return {"pos": a.pos + r * b.pos, "R": r * b.R}
## b in a's frame.
static func relative(a: Dictionary, b: Dictionary) -> Dictionary: var t: Basis = (a.R as Basis).transposed(); return {"pos": t * (b.pos - a.pos), "R": t * b.R}
static func invert(p: Dictionary) -> Dictionary: var t: Basis = (p.R as Basis).transposed(); return {"pos": -(t * p.pos), "R": t}

## A record at `rest` turned by hinge {pivot, axis, channel} at frame f.
static func hinge_pose(hinge: Dictionary, rest: Dictionary, baked: Dictionary, f: int) -> Dictionary:
	var angle := Ch.num_at(baked, hinge.channel, f); var r := M.axis_rot(opt_vec(hinge, "axis", Vector3.UP), angle); var pivot := opt_vec(hinge, "pivot")
	return {"pos": pivot + r * (rest.pos - pivot), "R": r * rest.get("R", Basis()), "angle": angle}
