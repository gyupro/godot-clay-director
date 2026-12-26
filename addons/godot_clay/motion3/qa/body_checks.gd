extends RefCounted
## BODY on the fitted skin: an upper arm, forearm or hand going into any other part of the body.
## Ported from CozyClay 3.3.10 src/motion3/qa/body-checks.js (AGPL-3.0-or-later).

const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const Floor := preload("res://addons/godot_clay/motion3/qa/floor.gd")
const ARM_BONES := ["LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftHand", "RightHand"]

static func body_checks(m: Motion, limits: Dictionary, push: Callable, allowed: Callable) -> void:
	var body := Body.body_for(m.sk)
	if body == null: return
	var bones := PackedInt32Array(ARM_BONES.map(func(n: String) -> int: return m.sk.index[n]))
	for f in m.frames.size():
		var hits := Body.limb_depths(body, m.sk, m.frames[f].s, bones)
		for i in bones.size():
			var b := bones[i]; var hit: Dictionary = hits[i]
			if hit.into < 0: continue
			var part := Floor.region_of(m.sk, b); var into := Floor.region_of(m.sk, hit.into); var own: Variant = allowed.call(part, into); var most: float = maxf(own if own != null else 0.0, limits.skin)
			if hit.depth > most: push.call("BODY", "%s into %s" % [part, into], f, hit.depth, most)
