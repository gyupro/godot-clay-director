extends RefCounted
## The walk generator: footsteps along a curving path from the pose the earlier keys leave at f0, as ordinary keys. Ported from
## CozyClay 3.3.10 src/motion3/compiler/walk.js (AGPL-3.0-or-later). gen: {type: "walk", f0, steps 8, step 0.5, period 20,
## swing 14, halfWidth, lift 0.08, heading [h0, h1], turnDistance 0.4, pelvisHigh, pelvisLow, firstStep 0.4, armSwing, vary 1}.
## Not in the original: firstHeel 0.35, how long the heel of the first step takes to come up, in periods; firstLift 1, how high that foot is thrown up behind, as a part of the others; strike 1, how high the toes are when a heel comes down, as a part of the original's 4 to 6 degrees; turnFrom 0, how far along the path the turn begins (a walk that goes straight, then rounds a corner).
## `refused` takes the message of a walk that cannot be made.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Rhythm := preload("res://addons/godot_clay/motion3/compiler/gait_rhythm.gd")
const Native := preload("res://addons/godot_clay/native/native.gd")
const WP := preload("res://addons/godot_clay/motion3/compiler/walk_pelvis.gd")
const STRIKE_DF := [6.0, 4.0]
const TOE_OFF := 50.0
const STRIDE_REF := 1.1
const ELBOW := [18.0, 3.0]
const ELBOW_SWING := [6.0, 3.0]
const WRIST := 8.0
const LIST := 4.5
const SWAY := 0.26
const PELVIS_TURN := 4.5
const CHEST_TURN := 5.5
const MID_SLOW := 0.015
const STRIKE_AHEAD := [0.52, 0.64]
const HEEL_OFF := 0.3
const HEEL_MIN := 4
const ARM_SWING := 6.4
const ARM_FALL := 0.8
const SIDE_AT := 0.92
const LEAN_AT := [0.2, 0.6]
const WALK_LEAN := 0.9
const EARLY_AT := 0.18
const EARLY_FWD := 0.35
const EARLY_LIFT := 0.18
const KICK_STROLL := 0.55
const KICK_AIR := 10.0
const LAND_AT := 0.22
const LAND_BACK := 0.12
const LAND_ABOVE := 0.03
const PITCH_MAX := 50.0
const KEPT := 16                    # walks a skeleton remembers
const HOLD_ALL := ["root", "yaw", "roll", "foot_l", "foot_r", "fyaw_l", "fyaw_r", "spine_yaw", "spine_roll", "spine_pitch", "aswing_l", "aswing_r", "abend_l", "abend_r", "wflex_l", "wflex_r", "head_yaw"]

static func _fwd(h: float) -> Array: return V.ry(h, [0.0, 0.0, 1.0])
static func _left(h: float) -> Array: return V.ry(h, [1.0, 0.0, 0.0])

## Last keyed value of every channel at or before frame f.
static func state_at(keys: Array, f: float) -> Dictionary:
	var st := {}
	for k: Dictionary in JS.sorted_by(keys, func(x: Dictionary) -> float: return x.f): if k.f <= f: st.merge(k.set, true)
	return st

## A wave at [mid-swing, strike] peaking `peak` steps before the strike, its larger key 1; dm: mid-swing's steps before the strike.
static func _wave(peak: float, dm: float) -> Array:
	var a := V.cs(PI * (peak - dm)); var b := V.cs(PI * peak); var m := maxf(absf(a), absf(b)); return [a / m, b / m]

## gen -> keys, each naming its step in src. Empty, its reason in `refused`, when the walk cannot start.
static func walk(gen: Dictionary, keys: Array, sk: Sk, tag := "walk", refused := []) -> Array:
	var out := []; var from := [tag + " start"]; var at := func(f: float, set: Dictionary) -> void: out.append({"f": f, "set": set, "src": from[0]})
	var f0: float = gen.f0; var st := state_at(keys, f0); var vary: Variant = gen.get("vary")
	if st.get("foot_l") == null or st.get("foot_r") == null or st.get("root") == null: refused.append("MOTION_SPEC_INVALID: walk needs foot_l, foot_r and root keyed before f0"); return []
	if vary != null and not (JS.is_num(vary) and vary >= 0 and vary <= 2): refused.append("MOTION_SPEC_INVALID: %s vary must be a number from 0 (every step the same) to 2, got %s" % [tag, JSON.stringify(vary)]); return []
	# an "auto" length, a fit and the compile ask for the same walk one after the other: nothing but this decides it
	var made: Dictionary = sk.cache.get_or_add("walks", {}); var asked := [gen.duplicate(true), st.duplicate(true), tag, Native.core() != null]
	if made.has(asked): return made[asked].duplicate(true)
	var rest := func(j: String) -> Array: return sk.rest64[sk.index[j]]
	var ank: float = rest.call("LeftFoot")[1]; var stand_y: float = rest.call("Hips")[1]; var foot_rest := {"l": V.sub(rest.call("LeftToeBase"), rest.call("LeftFoot")), "r": V.sub(rest.call("RightToeBase"), rest.call("RightFoot"))}
	var sole := sk.sole_heel(); var heel_off := [0.0, sole[1] - ank, -sole[0]]; var flat_at := {"l": -INF, "r": -INF}
	var leg := V.ln(V.sub(rest.call("LeftLeg"), rest.call("LeftUpLeg"))) + V.ln(V.sub(rest.call("LeftFoot"), rest.call("LeftLeg"))); var hip_drop: float = stand_y - rest.call("LeftUpLeg")[1]
	var step0: float = gen.get("step", 0.5); var hw: float = gen.get("halfWidth", 0.08 * sk.rig_scale("hips"))
	var hips_at := func(h: float) -> float: return sqrt(maxf(0.0, (0.98 * leg) * (0.98 * leg) - h * h)) + ank + hip_drop - stand_y
	var w := {"steps": 8, "step": step0, "period": 20.0, "swing": 14.0, "halfWidth": hw, "lift": 0.08, "turnDistance": 0.4, "firstStep": 0.4, "pelvisHigh": minf(-0.005, hips_at.call(V.hyp(0.03, hw - 0.035))), "pelvisLow": hips_at.call(V.hyp(step0 / 2.0, hw)), "vary": 1.0}
	w.merge(gen, true)
	var period: float = w.period; var half: float = w.halfWidth; var pace: float = (w.step / period) / (0.5 / 20.0); var brisk := WP.brisk(pace); var arm_swing: float = gen.get("armSwing", clampf(ARM_SWING * pace, 4, 22))
	var chest_at := clampf(0.66 - 0.18 * pace, 0.2, 0.48); var pelvis_at := clampf(0.32 - 0.11 * pace, 0, 0.45); var side_sway := clampf(2.8 - 0.45 * pace, 1.2, 3); var dip_by := clampf(4.7 - 1.1 * pace, 1.8, 4); var walk_lean := clampf(WALK_LEAN * pace, 0, 3)
	var elbow: float = ELBOW[0] + ELBOW[1] * minf(pace, 2.5); var elbow_swing: float = ELBOW_SWING[0] + ELBOW_SWING[1] * minf(pace, 2.5)
	var h: Array = w.heading if w.get("heading") else [st.get("yaw", 0.0), st.get("yaw", 0.0)]; var h0: float = h[0]; var h1: float = h[1]
	var hs := func(s: float) -> float: return h0 + (h1 - h0) * WP.ease01((s - w.get("turnFrom", 0.0)) / w.turnDistance)
	var c0 := V.scale(V.add(st.foot_l, st.foot_r), 0.5); c0[1] = 0.0; var path := [c0]
	# 40 m at most, a centimetre at a time, as far as somebody asks
	var c := func(s: float) -> Array:
		var at_cm := clampi(JS.round_i(s / 0.01), 0, 4000)
		for i in range(path.size() - 1, at_cm): path.append(V.add(path[i], V.scale(_fwd(hs.call(i * 0.01)), 0.01)))
		return path[at_cm]
	var foot_at := func(s: float, k: String) -> Array: var p := V.add(c.call(s), V.scale(_left(hs.call(s)), (1.0 if k == "l" else -1.0) * half)); p[1] = ank; return p
	var stance := {"l": -0.07, "r": 0.07}; var state := {"foot_l": st.foot_l, "foot_r": st.foot_r, "fyaw_l": st.get("fyaw_l", h0), "fyaw_r": st.get("fyaw_r", h0)}
	var r0: float = st.get("roll", 0.0); var sr0: float = st.get("spine_roll", 0.0); var sp0: float = st.get("spine_pitch", 0.0)
	var ground := {"l": [{"a": f0, "b": INF, "strike": false}], "r": [{"a": f0, "b": INF, "strike": false}]}; var held := {}
	for ch: String in HOLD_ALL: held[ch] = st[ch] if st.get(ch) != null else state[ch] if state.has(ch) else h0 if ch == "yaw" else 0.0
	at.call(f0, held)
	var s_last: float = stance.r; var prev := []; var steps := int(w.steps)
	var seed := "|".join(PackedStringArray([f0, w.steps, w.step, period, w.swing, w.firstStep, h0, h1].map(func(x: float) -> String: return JS.num(x)))) + "|%s|%s" % [JS.fixed(c0[0], 3), JS.fixed(c0[2], 3)]
	var r := Rhythm.walk_rhythm(w, s_last, func(a: float, b: float) -> float: return hs.call(b) - hs.call(a), seed)
	for i in steps:
		from[0] = "%s step %d" % [tag, i + 1]
		var k := "l" if i % 2 == 0 else "r"; var other := "r" if k == "l" else "l"; var last := i == steps - 1; var sg := 1.0 if k == "l" else -1.0
		var s_new: float = s_last if last else s_last + r.inc[i]; var air: float = r.air[i]; var ts: float = f0 + 16.0 + r.lift[i]; var tl := ts + air; var tm := ts + floorf(air / 2.0); var stride: float = s_new - stance[k]
		# gait initiation: the weight goes over the stance foot before the first heel comes up
		if i == 0:
			var pre := V.add(c.call(stance[other]), V.scale(_left(h0), -sg * half * 0.75)); pre[1] = st.root[1]
			at.call(ts - 4, {"root": pre, "yaw": h0}); at.call(ts, {"arm_hang": 1.0})
		var size := clampf(absf(stride) / STRIDE_REF, 0.3, 1.15); var toe_off := TOE_OFF * (0.55 + 0.45 * size) * (0.8 if last else 1.0)
		# forefoot rocker: the heel comes up before lift-off and the foot rolls over the ball
		var ankle: Array = state["foot_" + k]; var yw: float = state["fyaw_" + k]; var ball := V.add(ankle, V.ry(yw, foot_rest[k]))
		var t_heel := maxf(maxf(ts - maxi(HEEL_MIN, JS.round_i((float(gen.get("firstHeel", 0.35)) if i == 0 else HEEL_OFF) * period)), flat_at[k] + 1), f0 + 1)
		ground[k][-1].merge({"b": ts, "heel": t_heel, "ball": ball, "yw": yw, "flat": ankle}, true)
		var f := t_heel
		while f <= ts: var d := toe_off * pow((f - t_heel) / maxf(1.0, ts - t_heel), 1.8); at.call(f, {"foot_" + k: WP.pivot(ball, yw, d, ankle), "fpitch_" + k: d, "fyaw_" + k: yw}); f += 1
		# swing: the foot rises behind first, level at mid-swing, and comes down onto the heel from above
		var lead := maxi(1, JS.round_i(LAND_AT * air)); var mid: Array = foot_at.call((stance[k] + s_new) / 2.0, k); mid[1] += r.height[i]
		var off := WP.pivot(ball, yw, minf(toe_off, PITCH_MAX), ankle); var rise := V.add(off, V.scale(V.sub(mid, off), EARLY_FWD))
		rise[1] = off[1] + EARLY_LIFT * size * minf(1.0, (air / KICK_AIR) * (air / KICK_AIR)) * (KICK_STROLL + (1.0 - KICK_STROLL) * brisk) * (r.height[i] / w.lift) * (float(gen.get("firstLift", 1.0)) if i == 0 else 1.0)
		var outward := V.scale(_left(hs.call(stance[other])), sg); var foot: Array = state["foot_" + other]
		var side := func(p: Array) -> float: return (p[0] - foot[0]) * outward[0] + (p[2] - foot[2]) * outward[2]
		var inside: float = side.call(mid) - side.call(rise)
		if inside > 0: rise[0] += outward[0] * inside; rise[2] += outward[2] * inside
		var early := ts + maxi(2, JS.round_i(EARLY_AT * air))
		if not last and early < tm - 1: at.call(early, {"foot_" + k: rise, "fpitch_" + k: 0.7 * minf(toe_off, PITCH_MAX)})
		at.call(tm, {"foot_" + k: mid, "fyaw_" + k: hs.call((stance[k] + s_new) / 2.0), "fpitch_" + k: 0.0})
		# at the strike the hips are past the middle of the stride; between strikes they cross the floor at an even pace
		var s_land: float = stance[other] + (STRIKE_AHEAD[0] + (STRIKE_AHEAD[1] - STRIKE_AHEAD[0]) * brisk) * (s_new - stance[other])
		var s_mid: float = stance[other] + 0.03 if prev.is_empty() else prev[1] + (s_land - prev[1]) * ((tm - prev[0]) / (tl - prev[0])) - MID_SLOW * absf(stride) / 2.0
		var pm := V.add(c.call(s_mid), V.scale(_left(hs.call(s_mid)), -sg * (0.015 if i == 0 else 0.032))); pm[1] = stand_y + w.pelvisHigh
		var low: float = gen.pelvisLow if gen.get("pelvisLow") != null else minf(w.pelvisLow, hips_at.call(V.hyp(r.inc[i] / 2.0, hw))) if r.inc[i] > step0 else w.pelvisLow
		var pl: Array = c.call(s_land).duplicate(); pl[1] = stand_y + (w.pelvisHigh if last else low); prev = [tl, s_land]
		# heel rocker: the toes come up before the strike, then the foot rolls down about the heel to flat
		var land: Array = foot_at.call(s_new, k); var lyaw: float = hs.call(s_new); var heel := V.add(land, V.ry(lyaw, heel_off)); var strike: float = -(STRIKE_DF[0] + (STRIKE_DF[1] - STRIKE_DF[0]) * brisk) * (0.5 if last else 1.0) * float(gen.get("strike", 1.0)); var n_flat := maxi(2, JS.round_i(0.2 * period))
		var above := V.add(WP.pivot(heel, lyaw, strike, land), V.scale(_fwd(lyaw), -LAND_BACK * absf(stride))); above[1] += LAND_ABOVE
		if not last and lead > 1 and tl - lead > tm + 1: at.call(tl - lead, {"foot_" + k: above, "fpitch_" + k: 0.6 * strike})
		for j in n_flat + 1: var d := strike * (1.0 - WP.ease01(float(j) / n_flat)); at.call(tl + j, {"foot_" + k: WP.pivot(heel, lyaw, d, land), "fpitch_" + k: d, "fyaw_" + k: lyaw})
		flat_at[k] = tl + n_flat; ground[k].append({"a": tl, "b": INF, "strike": true}); state["foot_" + k] = land; state["fyaw_" + k] = lyaw; stance[k] = s_new
		var swing: float = (0.0 if last else [0.0, 0.3, 0.7][i] if i < 3 else 1.0) * r.arm[i]; var sp := clampf(size, 0.4, 1.1); var ramp := 0.0 if last else 0.5 if i == 0 else 1.0; var list := LIST * sp * ramp * -sg
		# the upper body leads the legs: arms, turns and side sway are waves keyed at mid-swing and at the strike
		var dm := (tl - tm) / period; var pelvis := _wave(-pelvis_at, dm).map(func(v: float) -> float: return -PELVIS_TURN * sp * sg * swing * v); var chest := _wave(chest_at, dm).map(func(v: float) -> float: return CHEST_TURN * sp * sg * swing * v)
		var sway := _wave(SIDE_AT, dm).map(func(v: float) -> float: return -signf(list) * side_sway * sp * ramp * v); var arm := _wave(dm, dm); arm[1] *= ARM_FALL
		var arm_at := func(v: float) -> Dictionary: return {"aswing_l": -0.85 * arm_swing * sg * swing * v, "aswing_r": arm_swing * sg * swing * v, "abend_l": swing * (elbow - sg * elbow_swing * v), "abend_r": swing * (elbow + sg * elbow_swing * v)}
		var a := {"root": pm, "yaw": hs.call(s_mid) + pelvis[0], "roll": r0 + list, "spine_roll": sr0 - list * (1.0 + SWAY) + sway[0], "spine_yaw": chest[0] - pelvis[0]}; a.merge(arm_at.call(arm[0])); a.merge({"wflex_l": WRIST * swing, "wflex_r": WRIST * swing}); at.call(tm, a)
		var b := {"root": pl, "yaw": hs.call(s_land) + pelvis[1], "roll": r0, "spine_roll": sr0 + sway[1], "spine_yaw": chest[1] - pelvis[1]}; b.merge(arm_at.call(arm[1])); b.head_yaw = 0.0; at.call(tl, b)
		var lean := sp0 + walk_lean * ramp; var dip := dip_by * sp * ramp
		at.call(maxf(f0 + 1, tl - JS.round_i(LEAN_AT[1] * period)), {"spine_pitch": lean - 0.6 * dip}); at.call(maxf(f0 + 1, tl - JS.round_i(LEAN_AT[0] * period)), {"spine_pitch": lean + dip})
		s_last = s_new
	var t_end: float = f0 + 16.0 + steps * period + 18.0; var settle := 0
	for k: Dictionary in out: settle = maxi(settle, int(k.f))
	if gen.get("pelvisHigh") == null and gen.get("pelvisLow") == null:
		WP.fit_swing(out, settle, ground); WP.fit_pelvis(sk, out, int(f0), settle, period, pace, ground, tag + " start"); WP.fit_trail(sk, out, settle, period, pace, ground); WP.fit_swing(out, settle, ground, sk)
		for k: Dictionary in out: k.erase("swung")
	from[0] = tag + " end"
	at.call(t_end, state_at(out, t_end))
	if made.size() >= KEPT: made.clear()
	made[asked] = out.duplicate(true)
	return out

static var _fill := RegEx.create_from_string("^(fill(#|$)|pass$)")

## The spec's own keys (named keys[i]) and its walks as keys; [] with the reason in `refused` when one cannot be made.
static func expand_generators(spec: Dictionary, sk: Sk, refused := []) -> Array:
	var keys := []; var own: Array = spec.get("keys", [])
	for i in own.size():
		var k: Dictionary = own[i]; var s: Variant = k.get("src")
		if s and _fill.search(s) == null: keys.append(k); continue
		var named := k.duplicate(); named.src = "keys[%d]" % i
		if s and s != "pass": named.fill = true
		keys.append(named)
	var gens: Array = spec.get("generators", [])
	for i in gens.size():
		if gens[i].get("type") != "walk": refused.append("MOTION_SPEC_INVALID: generators[%d] has unknown type \"%s\" (only \"walk\")" % [i, gens[i].get("type")]); return []
		var more := walk(gens[i], keys, sk, "generators[%d] walk" % i, refused)
		if refused.size(): return []
		keys.append_array(more)
	return keys
