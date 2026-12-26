extends RefCounted
## Between two poses made by hand: the keyed frames on either side of one, the pose a share of the way from one to the other (to be keyed as any other),
## and where a character stands between its placement keys ({x, z, rot} at a frame; the track "placement" of a key layer keeps them as p {x, y: rot, z}).
## Ported from CozyClay 3.3.10 src/motion/pose-breakdown.js and placement-keys.js (AGPL-3.0-or-later).

const PoseRig := preload("res://addons/godot_clay/motion3/posing/pose_rig.gd")
const TRACK := "placement"

## {before, after, weight} of the nearest keyed frames on both sides; empty when one side has none.
static func neighbours(keyed: Array, frame: float) -> Dictionary:
	var a := keyed.filter(func(f: float) -> bool: return f < frame); var b := keyed.filter(func(f: float) -> bool: return f > frame)
	return {"before": a.max(), "after": b.min(), "weight": (frame - a.max()) / float(b.min() - a.max())} if a.size() and b.size() else {}

## Puts a body `weight` of the way from one held pose to another (PoseRig.hold).
static func blend(rig: PoseRig, before: Array, after: Array, weight: float) -> void:
	var t := clampf(weight, 0.0, 1.0)
	for i in rig.names.size(): rig.pos[i] = (before[0][i] as Vector3).lerp(after[0][i], t); rig.quat[i] = (before[1][i] as Quaternion).slerp(after[1][i], t).normalized()

## A placement a share of the way between two.
static func placement(a: Dictionary, b: Dictionary, weight: float) -> Dictionary: var t := clampf(weight, 0.0, 1.0); return {"x": lerpf(a.x, b.x, t), "z": lerpf(a.z, b.z, t), "rot": lerpf(a.rot, b.rot, t)}

## The placement keys of a layer's keys ({frame: {track: key}}), in frame order: [{frame, x, z, rot}].
static func rows(keys: Dictionary) -> Array:
	var out := []
	for f: int in keys: var k: Variant = keys[f].get(TRACK); if k != null and k.get("p") != null: out.append({"frame": f, "x": k.p.x, "z": k.p.z, "rot": k.p.y})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.frame < b.frame); return out
static func key(at: Dictionary) -> Dictionary: return {"q": null, "p": Vector3(at.x, at.rot, at.z)}

## Where the character stands at a frame: straight from key to key, turning the short way round, holding before the first and after the last. Empty: no keys.
static func sample(list: Array, frame: float) -> Dictionary:
	if list.is_empty(): return {}
	var n := -1
	for i in list.size(): if list[i].frame >= frame: n = i; break
	if n == 0 or list.size() == 1 or n < 0: var r: Dictionary = list[-1] if n < 0 else list[0]; return {"x": r.x, "z": r.z, "rot": r.rot}
	var a: Dictionary = list[n - 1]; var b: Dictionary = list[n]; var t: float = (frame - a.frame) / float(b.frame - a.frame)
	return {"x": lerpf(a.x, b.x, t), "z": lerpf(a.z, b.z, t), "rot": a.rot + (fmod(fmod(b.rot - a.rot, 360.0) + 540.0, 360.0) - 180.0) * t}
