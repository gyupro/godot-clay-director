extends RefCounted
## What hangs on somebody: where a bone is at a frame of that person's take, and a thing's numbers turned over when it goes on a bone or comes off it.
## Ported from CozyClay 3.3.10: src/stage-attach-frames.js, src/effects/attach-history.js, src/effects/emitter.js.   License: AGPL-3.0-or-later (godot_clay).
## The original reads the bone off the posed rig and works its place at another frame back from there; here every frame is read off the take, so it is the same
## whichever frame was shown before. A bone gives its place and its turn, never a size: a thing in a small hand keeps its own.
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Travel := preload("res://addons/godot_clay/stage/travel.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
## Read only when something hangs on somebody: it brings what takes are made with, and a scene of things alone starts much sooner without.
static var _take: GDScript
static func _takes() -> GDScript:
	if _take == null: _take = load("res://addons/godot_clay/motion3/take.gd")
	return _take
const BONES := {"hips": "Hips", "spine": "Spine", "chest": "Spine1", "neck": "Neck", "head": "Head", "leftShoulder": "LeftArm", "leftElbow": "LeftForeArm", "leftHand": "LeftHand", "rightShoulder": "RightArm", "rightElbow": "RightForeArm", "rightHand": "RightHand",
	"leftKnee": "LeftLeg", "leftFoot": "LeftFoot", "rightKnee": "RightLeg", "rightFoot": "RightFoot"}

## Where somebody stands: {position, yaw (degrees), scale}, a take's own placement when `place` is empty.
static func body(take: Dictionary, place := {}) -> Transform3D:
	var p: Dictionary = place if place.size() else take.get("placement", {}); var at: Array = p.get("position", [0.0, 0.0, 0.0]); return Transform3D(Basis(Vector3.UP, deg_to_rad(float(p.get("yaw", 0.0)))).scaled(Vector3.ONE * float(p.get("scale", 1.0))), Vector3(at[0], at[1], at[2]))
## The frame a thing on a bone lives in at a frame of the take. bone null: the whole body, the hips' place with the way the person faces.
static func at(take: Dictionary, bone: Variant, frame: float, place := {}) -> Transform3D:
	var up := body(take, place); var turn := up.basis.orthonormalized(); var sk := Rigs.skeleton_for(take.rig); var s: Variant = _takes().pose(take, sk, clampi(JS.round_i(frame), 0, int(take.frameCount) - 1)); var j: int = sk.index[BONES[bone if bone != null else "hips"]]
	return Transform3D(turn * s.R[j] if bone != null else turn, up * s.P[j])

## A pose as the nine numbers of a record, to a millionth; {} for one that has none.
static func numbers(world: Array) -> Dictionary:
	var d := M4.decompose(world); var e := M4.euler_quat(d[1]).map(func(a: float) -> float: return a / M4.DEG); var out := {}; var all: Array = d[0] + e + d[2]
	for i in 9: out[["x", "y", "z", "rotX", "rot", "rotZ", "scaleX", "scaleY", "scaleZ"][i]] = JS.round_to(all[i], 6)
	return out if all.all(func(v: float) -> bool: return is_finite(v)) else {}
## The numbers with which a thing that is at `world` now stays there in the frame of a bone ([] for the world itself).
static func placement(world: Array, bone_frame := []) -> Dictionary: return numbers(M4.mul(M4.inverse(bone_frame), world) if bone_frame.size() else world)
## Those numbers put into the record as they are: in the frame of a bone they may lie under the floor.
static func put(objects: Array, id: String, numbers_now: Dictionary) -> Array:
	var o: Variant = Rec.find(objects, id); if o == null or numbers_now.keys().all(func(k: String) -> bool: return o.get(k) == numbers_now[k]): return objects
	return objects.map(func(r: Dictionary) -> Dictionary: return r.merged(numbers_now, true) if r.id == id else r)

## Where the effects of a scene come out at each frame, for clay_effects.gd's pose_fn: on a way, moved by the take, or off a bone of the person at that frame.
## people: {id: {take, place?}}. now: the frame that is shown; what hangs on a whole body (bone null) comes out where that body is now, as in the original.
static func emitters(objects: Array, take := {}, people := {}, now := 0.0) -> Callable:
	var things := Travel.by_id(objects)
	return func(id: String, frame: int) -> Dictionary:
		var o: Dictionary = things[id]; var m: Array; var hold: Variant = o.get("attach")
		if hold == null: m = Travel.matrix_at(things, id, frame, take)
		elif people.has(hold.characterId): var who: Dictionary = people[hold.characterId]; m = M4.mul(M4.from_transform(at(who.take, hold.get("bone"), frame if hold.get("bone") != null else now, who.get("place", {}))), Travel.authored(o))
		var d := M4.decompose(m if m.size() else Travel.authored(o)); return {"p": d[0], "q": d[1], "level": Travel.level(id, frame, take) if Travel.shown(id, frame, take, things) else 0.0}
