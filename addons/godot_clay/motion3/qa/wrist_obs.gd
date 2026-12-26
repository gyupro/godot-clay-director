extends RefCounted
## Measured, not judged (observations.wrist): how far each wrist bends while its hand holds something, and how high the upper arm goes.
## Ported from CozyClay 3.3.10 src/motion3/qa/wrist-obs.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const AO := preload("res://addons/godot_clay/motion3/compiler/arm_orient.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const HOLD := 0.5
const AT := 1.0
const LEVEL := 90
const SIDES := {"l": "Left", "r": "Right"}
const AXES := ["flex", "dev", "twist"]
const JOINT := {"twist": 1.0 - AO.FOREARM_SHARE, "flex": 1.0, "dev": 1.0}
const WRIST_UNITS := "wrist: deg on the frames a hand holds (a fit, a carry or a grip on); flex + toward the palm, dev + radial / - ulnar, twist at the wrist joint; [min, f, max, f], frames past the comfortable range and at the limit; grip: the grip a keyed carry of a thin body keeps (grip-choice.js), cost [it, today's] (comfort-priced wrist, reach and body over the keys); elevation [max deg, f] of the upper arm (90 level), raised: frames the elbow is over the shoulder"

static func weight_in(diag: Dictionary, key: String) -> float: var h: Variant = diag.get(key); return h.get("w", 0.0) if h is Dictionary else 0.0

## True when hand k holds something at index i.
static func holding(m: Motion, k: String, i: int) -> bool:
	var diag: Dictionary = m.frames[i].diag; var f := i + m.f0; var own: Dictionary = m.spec.get("objects", {})
	if weight_in(diag, "hold_" + k) > HOLD or weight_in(diag, "grip_" + k) > HOLD: return true
	for fit: Dictionary in m.spec.get("fits", []): if fit.side == k and Ch.num_at(m.baked, "w_%s_%s" % [fit.anchor, k], f) > HOLD: return true
	return own.keys().any(func(id: String) -> bool: return own[id].get("prop") and Obj.hand_of(m, id, f) == k)

## The turn the wrist of side k shows on pose s (arm_orient.gd's need).
static func shown_need(sk: Sk, s: Sk.State, k: String) -> Dictionary:
	var side: String = SIDES[k]; var h: int = sk.index[side + "Hand"]; var fa: int = sk.index[side + "ForeArm"]; var neutral := s.R[fa] * (sk.rest_world_rot[fa].transposed() * sk.rest_world_rot[h])
	return AO.wrist_need(neutral, s.R[h], M.norm(s.P[h] - s.P[fa]), neutral * s.R[h].transposed() * L.palm_axes(sk, s, side).y)

static func _outside(need: Dictionary, table: Dictionary, by: float) -> bool:
	return AXES.any(func(n: String) -> bool: return need[n] < table[n][0] * JOINT[n] + by or need[n] > table[n][1] * JOINT[n] - by)

## {hand_l?, hand_r?}, or null when no hand holds anything; frames are absolute.
static func observe_wrist(m: Motion) -> Variant:
	var res := {}; var sk := m.sk
	for k: String in ["l", "r"]:
		var row := {"frames": 0, "past": 0, "limit": 0, "raised": 0}; var a: int = sk.index[SIDES[k] + "Arm"]; var fa: int = sk.index[SIDES[k] + "ForeArm"]
		for i in m.frames.size():
			if not holding(m, k, i): continue
			var f := i + m.f0; var s: Sk.State = m.frames[i].s; var need := shown_need(sk, s, k); row.frames += 1
			for n: String in AXES:
				var v := JS.round_i(need[n])
				if not row.has(n): row[n] = [v, f, v, f]; continue
				var cur: Array = row[n]
				if v < cur[0]: cur[0] = v; cur[1] = f
				if v > cur[2]: cur[2] = v; cur[3] = f
			if _outside(need, AO.WRIST_COMFORT, -AT): row.past += 1
			if _outside(need, AO.WRIST_LIMITS, AT): row.limit += 1
			var up := JS.round_i(M.angle(s.P[fa] - s.P[a], Vector3.DOWN))
			if not row.has("elevation") or up > row.elevation[0]: row.elevation = [up, f]
			if up > LEVEL: row.raised += 1
		if row.frames: res["hand_" + k] = row
	# the grip a keyed carry chose for where it goes
	if m.hold != null: for g: Dictionary in m.hold.grips(m): if res.has("hand_" + g.hand): res["hand_" + g.hand].grip = {"object": g.id, "chose": g.name, "cost": [g.cost, g.today]}
	return res if res.size() else null
