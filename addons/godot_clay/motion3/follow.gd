extends RefCounted
## Follow entries: a record rides a point of the body at every frame. Ported from CozyClay 3.3.10 src/motion3/follow.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Q := preload("res://addons/godot_clay/motion3/compiler/quat.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Refs := preload("res://addons/godot_clay/motion3/refs.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")

static func _aim_dir(m: Motion, f: int, aim: Variant, from: Vector3, now: Variant) -> Vector3:
	if aim is Array: return M.norm(M.v3(aim))
	if aim == "face": var fr: Dictionary = now if now != null else m.own_frame(f); return M.norm(L.carried(m.sk, fr.s, m.sk.index.Head, Vector3(0, 0, 1)))
	var to: Variant = null if aim == "up" else Refs.ref_point(m, f, aim, now); var d: Vector3 = to - from if to != null else Vector3.UP
	return M.norm(d) if d.length() > M.EPS else Vector3.UP

## World pose of the record a follow entry puts at frame f (outside the window the nearest frame in it), or null when its ref has no point there.
## now: frame f while it is being solved.
static func follow_pose(m: Motion, o: Dictionary, f: int, now: Variant = null) -> Variant:
	var ff := f if now != null else clampi(f, m.f0, m.f0 + m.frames.size() - 1); var p: Variant = Refs.ref_point(m, ff, o.follow, now)
	if p == null: return null
	var r := M.mat_from_quat(Q.arc_quat(Vector3.UP, _aim_dir(m, ff, o.get("aim", "up"), p, now)))
	return {"pos": p + r * Carried.opt_vec(o, "offset"), "R": r}
