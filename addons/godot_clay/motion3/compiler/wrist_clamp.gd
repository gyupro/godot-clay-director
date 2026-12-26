extends RefCounted
## The wrist an elbow turn leaves: past its limits it stops there and the hand turns on with the elbow.
## Ported from CozyClay 3.3.10 src/motion3/compiler/wrist-clamp.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const AO := preload("res://addons/godot_clay/motion3/compiler/arm_orient.gd")

## {need, got} in degrees when it turned the hand, null when the wrist was within its limits.
static func clamp_wrist(sk: Sk, s: Sk.State, side: String) -> Variant:
	var h: int = sk.index[side + "Hand"]; var fa: int = sk.index[side + "ForeArm"]
	var ax_t := M.norm(s.P[h] - s.P[fa]); var neutral := s.R[fa] * (sk.rest_world_rot[fa].transposed() * sk.rest_world_rot[h])
	var need := AO.wrist_need(neutral, s.R[h], ax_t, neutral * (s.R[h].transposed() * L.palm_axes(sk, s, side).y)); var got := AO.clamped(need)
	if AO.TURNS.all(func(k: String) -> bool: return absf(need[k] - got[k]) < 1e-6): return null
	sk.rotate_subtree(s, h, s.P[h], AO.turned(need, got, ax_t, neutral) * s.R[h].transposed())
	return {"need": need, "got": got}
