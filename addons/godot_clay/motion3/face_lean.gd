extends RefCounted
## A held object brought to the face leans by default. Ported from CozyClay 3.3.10 src/motion3/face-lean.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const FACE_LEAN := 45.0
const FACE_NEAR := 0.25
const SIP := 0.3

## Entry o of a body `top` m tall (0: a group) with FACE_LEAN on its aim keys at the mouth; mouth_at(f) is the mouth without the keys.
static func face_leaned(o: Dictionary, top: float, mouth_at: Callable) -> Dictionary:
	if not (top > 0 and top <= SIP): return o
	var some := false; var keys := []
	for k: Dictionary in o.keys:
		if not k.get("aim") or k.has("lean") or k.has("roll") or not (M.v3(k.pos) + M.norm(M.v3(k.aim)) * top).distance_to(mouth_at.call(k.f)) < FACE_NEAR: keys.append(k); continue
		var leaned := k.duplicate(); leaned.lean = FACE_LEAN; leaned.leaned = true; keys.append(leaned); some = true
	if not some: return o
	var out := o.duplicate(); out.keys = keys
	return out
