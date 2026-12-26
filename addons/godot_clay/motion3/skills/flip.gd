extends RefCounted
## flip: a standing back or front tuck, or a cartwheel, from the standing pose keyed before f0. The root and the feet (and the cartwheel's hands) are
## keyed every frame from closed-form curves whose speeds join without a kink; the arms, spine and head are keyed at the phase edges.
## back / front: crouch, push-off (the heels roll up over the balls), a flight on a parabola under gravity with the knees tucked while the whole
## body turns 360 deg, a landing that takes up the fall, and the stand. cartwheel: the lead foot steps out, then the body rolls 360 deg toward
## args.side like a wheel whose spokes are the straddled legs and the arms overhead; a hand or foot whose spoke is down stays planted. Both end
## with the full angle and then 0 on the last two frames (the same pose), so a later key at 0 does not unwind it.
## Ported from CozyClay 3.3.10 src/motion3/skills/flip.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const WP := preload("res://addons/godot_clay/motion3/compiler/walk_pelvis.gd")
const Book := preload("res://addons/godot_clay/motion3/skills/book.gd")
const G := 9.81 / (24 * 24)         # m per frame^2 at the timeline's 24 fps
const CROUCH := 10
const PUSH := 5
const LAND := 6
const RISE := 14
const TOE_OFF := 50.0
const SIDE := {"l": 1.0, "r": -1.0}

static func soft(u: float) -> float: var t := clampf(u, 0.0, 1.0); return t * t * (3.0 - 2.0 * t)
static func mix(a: float, b: float, t: float) -> float: return a + (b - a) * t
static func mix3(a: Array, b: Array, t: float) -> Array: return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]
static func _window(u: float, a: float, b: float, c: float, d: float) -> float: return soft((u - a) / (b - a)) - soft((u - c) / (d - c))

## ry(yaw) rx(pitch) rz(roll) on a vector, and its inverse.
static func turn(h: float, pitch: float, roll: float, v: Array) -> Array: return V.ry(h, V.rx(pitch, V.rz(roll, v)))
static func unturn(h: float, pitch: float, roll: float, v: Array) -> Array: return V.rz(-roll, V.rx(-pitch, V.ry(-h, v)))
## The frame a body turned past 60 deg reads its poles and feet in (pose.gd tilt_frame), in 64 bits: [yaw, pitch, roll], or [] nearer upright.
static func tilt64(h: float, pitch: float, roll: float) -> Array:
	var p := Pose._wrap180(pitch); var r := Pose._wrap180(roll); var u := (maxf(absf(p), absf(r)) - Pose.TILT_FROM) / (Pose.TILT_FULL - Pose.TILT_FROM)
	if u <= 0: return []
	var w := 1.0 if u >= 1 else u * u * (3.0 - 2.0 * u); return [h, p * w, r * w]

## A pole the turned body holds as `local`, written as the channel pose.gd turns by its own frame.
static func _pole(h: float, pitch: float, roll: float, body_roll: float, local: Array) -> Array:
	var v := turn(h, pitch, body_roll, local); var t := tilt64(h, pitch, roll); return unturn(t[0], t[1], t[2], v) if t.size() else V.ry(-h, v)

## [fyaw, fpitch] that make pose.gd aim the foot where the turned body holds it at fpitch `fp` in its own frame: the toe direction solved back
## through the frame pose.gd reads the channels in. Nearer upright they pass as they are.
static func _foot_aim(b: Dictionary, k: String, pitch: float, roll: float, fp: float) -> Array:
	var t := tilt64(b.h, pitch, roll)
	if t.is_empty(): return [b.h, fp]
	var rest: Array = b.toe[k]; var d := unturn(t[0], t[1], t[2], turn(b.h, pitch, roll, V.rx(fp, rest))); var phi := V.at2(-rest[1], rest[2]); var deg := 180.0 / PI
	var p := asin(clampf(-d[1] / V.ln(d), -1.0, 1.0)) - phi; return [b.h + V.at2(d[0], d[2]) * deg, clampf(p * deg, -60.0, 90.0)]

static func _base(ctx: Dictionary) -> Dictionary:
	var sk: Sk = ctx.sk; var args: Dictionary = ctx.args; var state: Dictionary = ctx.state; var x := sk.index; var p := sk.rest64
	if not state.get("foot_l") or not state.get("foot_r") or not state.get("root"): return Book.refuse(ctx.tag, "needs a standing pose keyed before f0 (use standIdle or another skill first)")
	var h: float = args.heading if args.get("heading") != null else state.yaw if state.get("yaw") != null else 0.0; var hips: Array = p[x.Hips]
	return {"h": h, "F": V.ry(h, [0.0, 0.0, 1.0]), "ank": p[x.LeftFoot][1], "y0": hips[1] - 0.01, "leg": V.ln(V.sub(p[x.LeftUpLeg], p[x.LeftLeg])) + V.ln(V.sub(p[x.LeftLeg], p[x.LeftFoot])),
		"arm": V.ln(V.sub(p[x.LeftArm], p[x.LeftForeArm])) + V.ln(V.sub(p[x.LeftForeArm], p[x.LeftHand])), "feet": {"l": state.foot_l.duplicate(), "r": state.foot_r.duplicate()}, "root": state.root.duplicate(),
		"hip_off": {"l": V.sub(p[x.LeftUpLeg], hips), "r": V.sub(p[x.RightUpLeg], hips)}, "shoulder": {"l": V.sub(p[x.LeftArm], hips), "r": V.sub(p[x.RightArm], hips)},
		"toe": {"l": V.sub(p[x.LeftToeBase], p[x.LeftFoot]), "r": V.sub(p[x.RightToeBase], p[x.RightFoot])}}

## One turn from a standing jump whose hips rise 0.5 m at the top: the curves are measured clean for that flip, so neither is an arg.
static func _tuck(ctx: Dictionary, b: Dictionary, kind: String) -> Dictionary:
	var full := -360.0 if kind == "back" else 360.0; var top := 0.5; var travel: float = ctx.args.travel if ctx.args.get("travel") != null else -0.25 if kind == "back" else 0.4; var h: float = b.h; var y0: float = b.y0
	var yt := y0 + 0.05; var yl := y0 - 0.02                          # the hips at take-off (toes pointed) and at touch-down
	var tf := maxi(10, JS.round_i(sqrt(2.0 * (top - 0.05) / G) + sqrt(2.0 * (yt + top - 0.05 - yl) / G)))
	var v0 := (yl - yt + (G * tf * tf) / 2.0) / tf; var vl := v0 - G * tf; var yc := yt - (v0 * PUSH) / 2.0; var bottom := yl + (vl * LAND) / 2.0; var vx := travel / (PUSH / 2.0 + tf + LAND / 2.0)
	var t0: int = ctx.f0; var tp := t0 + CROUCH; var ta := tp + PUSH; var td := ta + tf; var tl := td + LAND; var te := tl + RISE
	var land := func(k: String) -> Array: return V.add(b.feet[k], V.scale(b.F, travel))
	var ball := func(k: String) -> Array: return V.add(b.feet[k], V.ry(h, b.toe[k]))
	var hips_at := func(f: int) -> Array:
		var y: float; var x: float; var t := float(f)
		if f <= tp: y = mix(b.root[1], yc, soft((t - t0) / CROUCH)); x = 0.0
		elif f <= ta: t -= tp; y = yc + (v0 / PUSH) * t * t / 2.0; x = (vx / PUSH) * t * t / 2.0
		elif f <= td: t -= ta; y = yt + v0 * t - (G * t * t) / 2.0; x = (vx * PUSH) / 2.0 + vx * t
		elif f <= tl: t -= td; y = yl + vl * t - (vl / LAND) * t * t / 2.0; x = (vx * PUSH) / 2.0 + vx * tf + vx * t - (vx / LAND) * t * t / 2.0
		else: y = mix(bottom, y0, soft((t - tl) / RISE)); x = travel
		return V.add([b.root[0], y, b.root[2]], V.scale(b.F, x))
	# the turn starts 2 frames before take-off and ends 3 after touch-down
	var pitch_at := func(f: int) -> float: return full * soft((f - ta + 2.0) / (tf + 5.0))
	# in the air the feet ride the body: from where they left the floor, through the tuck, to where they land, all in its frame
	var local := func(f: int, p: Array) -> Array: return unturn(h, pitch_at.call(f), 0.0, V.sub(p, hips_at.call(f)))
	var off := {}; var on := {}; var keys := []
	for k: String in SIDE: off[k] = local.call(ta, WP.pivot(ball.call(k), h, TOE_OFF, b.feet[k])); on[k] = local.call(td, land.call(k))
	for f in range(t0, te + 2):
		var pitch: float = 0.0 if f > te else pitch_at.call(f); var hips: Array = hips_at.call(f); var u := float(f - ta) / tf; var air := f > ta and f < td; var tk := _window(u, 0.12, 0.34, 0.6, 0.82) if air else 0.0
		var pose := {"root": hips, "yaw": h, "pitch": pitch, "roll": 0.0, "armw_l": 0.0, "armw_r": 0.0, "fyaw_l": h, "fyaw_r": h}
		for k: String in SIDE:
			var foot: Array; var fp := 0.0
			if f <= tp: foot = b.feet[k]
			elif f <= ta: fp = TOE_OFF * soft(float(f - tp) / PUSH); foot = WP.pivot(ball.call(k), h, fp, b.feet[k])
			elif f < td:
				var a := 1.0 - soft(u / 0.2); var c := soft((u - 0.72) / 0.28); var mid := V.add(b.hip_off[k], mix3([0.0, -b.leg * 0.97, 0.0], [SIDE[k] * 0.02, -0.24, 0.16], tk))
				foot = V.add(hips, turn(h, pitch, 0.0, V.add(V.add(V.scale(off[k], a), V.scale(on[k], c)), V.scale(mid, 1.0 - a - c)))); fp = mix(mix(TOE_OFF, 30.0, soft(u / 0.2)), 0.0, soft((u - 0.7) / 0.3))
			else: foot = land.call(k)
			var aim := _foot_aim(b, k, pitch, 0.0, fp) if air else [h, fp]
			pose["foot_" + k] = foot.duplicate(); pose["fpitch_" + k] = aim[1]; pose["fyaw_" + k] = aim[0]; pose["knee_" + k] = _pole(h, pitch, 0.0, 0.0, [SIDE[k] * 0.05, 0.5 * tk, 1.0])
		keys.append({"f": f, "set": pose})
	# the arms, spine and head at the phase edges: back in the crouch, overhead at take-off, to the shins in the tuck, forward for the landing, down
	var head := [-12.0, 18.0] if kind == "back" else [10.0, 25.0]
	for q: Array in [[t0, 0.0, 0.0, 0.0, 0.0], [tp, -45.0, 15.0, 20.0, 0.0], [ta, 160.0, 5.0, -8.0, head[0]], [JS.round_i(ta + 0.3 * tf), 55.0, 85.0, 32.0, head[1]], [JS.round_i(ta + 0.62 * tf), 55.0, 85.0, 32.0, head[1]], [td, 75.0, 25.0, 22.0, 0.0], [tl, 70.0, 25.0, 28.0, 0.0], [te, 0.0, 0.0, 0.0, 0.0]]:
		keys.append({"f": q[0], "set": {"aswing_l": q[1], "aswing_r": q[1], "abend_l": q[2], "abend_r": q[2], "spine_pitch": q[3], "head_pitch": q[4]}})
	return {"keys": keys, "end": te + 1}

class Wheel extends RefCounted:
	const Own := preload("res://addons/godot_clay/motion3/skills/flip.gd")
	const V := preload("res://addons/godot_clay/motion3/v64.gd")
	const W := 12
	const ROT := 34
	const REC := 14
	var b: Dictionary; var h: float; var t0: int; var tr: int; var tc: int; var te: int; var rs: float; var lead: String; var trail: String; var raw := []; var blur := []; var plants := {"foot": {"l": [], "r": []}, "hand": {"l": [], "r": []}}

	func _init(base: Dictionary, f0: int, side: Variant) -> void:
		b = base; h = b.h; t0 = f0; tr = t0 + W; tc = tr + ROT; te = tc + REC; rs = 1.0 if side is String and side == "r" else -1.0; lead = "r" if rs > 0 else "l"; trail = "l" if lead == "r" else "r"

	## Spokes from the hips in the body's frame (x the body's left): the legs straddled, the arms overhead and apart.
	func spoke(part: String, k: String) -> Array: return V.add(b.hip_off[k], [Own.SIDE[k] * 0.3, -b.leg * 0.93, 0.0]) if part == "foot" else V.add(b.shoulder[k], [Own.SIDE[k] * 0.32, b.arm * 0.88, 0.0])
	func roll_at(f: int) -> float: return 0.0 if f <= tr else rs * 360.0 * Own.soft(float(f - tr) / ROT) if f <= tc else rs * 360.0
	func from_hips(f: int, part: String, k: String) -> Array: return Own.turn(h, 0.0, roll_at(f), spoke(part, k))
	func end(f: int, hips: Array, part: String, k: String) -> Array: return V.add(hips, from_hips(f, part, k))
	func hips_at(f: int) -> Array: return blur[f - t0] if f <= tc else V.add(blur[tc - t0], [0.0, (b.y0 - blur[tc - t0][1]) * Own.soft(float(f - tc) / REC), 0.0])

	## The hips' path: over the trail foot, then turning about each end in the order they touch down, as a wheel on its spokes. The path turns at
	## each touch-down, so it is blurred over a few frames (the planted ends absorb it). Answers where the lead foot steps to.
	func roll() -> Array:
		var floor_y := {"foot": b.ank, "hand": 0.1}; var order := [["foot", lead], ["hand", lead], ["hand", trail], ["foot", trail], ["foot", lead]]
		var hips0 := V.sub(b.feet[trail], V.ry(h, spoke("foot", trail))); var step_to := end(tr, hips0, "foot", lead); step_to[1] = b.ank
		var at := 0; var pivot: Array = b.feet[lead].duplicate(); var from := tr; plants.foot[trail].append({"a": t0, "b": tr, "p": b.feet[trail]})
		for f in range(t0, te + 2):
			if f <= tr: raw.append(Own.mix3(b.root, hips0, Own.soft(float(f - t0) / W))); continue
			if f == tr + 1: pivot = step_to.duplicate()
			var hips := V.sub(pivot, from_hips(f, order[at][0], order[at][1])); var next: Variant = order[at + 1] if at + 1 < order.size() else null
			if next != null and f <= tc:
				var e := end(f, hips, next[0], next[1]); var ground: float = floor_y[next[0]]
				if e[1] <= ground:
					# the end touched between the frames: pivot where it crossed the floor, so the hips do not jump
					var ep := end(f - 1, raw[-1], next[0], next[1]); var h1: float = ep[1] - ground; var h2: float = e[1] - ground; var cross := Own.mix3(ep, e, h1 / (h1 - h2) if h1 > 0 else 1.0)
					plants[order[at][0]][order[at][1]].append({"a": from, "b": f, "p": pivot}); at += 1; from = f; pivot = [cross[0], ground, cross[2]]; hips = V.sub(pivot, from_hips(f, next[0], next[1]))
			raw.append(hips)
		plants[order[at][0]][order[at][1]].append({"a": from, "b": te + 1, "p": pivot})
		# the trail foot that landed stays down to the end too
		var last: Array = order[-2]
		if at >= order.size() - 1: plants[last[0]][last[1]][-1].b = te + 1
		for i in raw.size():
			var s := [0.0, 0.0, 0.0]; var w := 0.0
			for d in range(-3, 4): var g := V.ex(-(d * d) / 4.0); s = V.add(s, V.scale(raw[clampi(i + d, 0, raw.size() - 1)], g)); w += g
			blur.append(V.scale(s, 1.0 / w))
		return step_to

	## A planted end the turning body has rolled away from is drawn toward its hip or shoulder until the limb reaches it.
	func reach(p: Array, from: Array, n: float) -> Array: var v := V.sub(p, from); var d := V.ln(v); return V.add(from, V.scale(v, n / d)) if d > n else p

	## A hand or foot near its plant: easing onto it over the 6 frames before, held, then let go by following the body from where it left the floor
	## toward its spoke, so it lifts without a jolt.
	func touch(part: String, k: String, f: int, free: Array) -> Array:
		for r: Dictionary in plants[part][k]:
			if f >= r.a - 6 and f <= r.b: return Own.mix3(free, r.p, Own.soft((f - r.a + 6) / 6.0))
			if f > r.b and f <= r.b + 10:
				var left := Own.unturn(h, 0.0, roll_at(r.b), V.sub(r.p, hips_at(r.b))); var follow := V.add(hips_at(f), Own.turn(h, 0.0, roll_at(f), Own.mix3(left, spoke(part, k), Own.soft((f - r.b - 1) / 9.0))))
				return Own.mix3(r.p, follow, Own.soft((f - r.b) / 8.0))
		return free
	func planted(part: String, k: String, f: int) -> bool: return plants[part][k].any(func(r: Dictionary) -> bool: return f >= r.a and f <= r.b)

static func _cartwheel(ctx: Dictionary, b: Dictionary) -> Dictionary:
	var w := Wheel.new(b, ctx.f0, ctx.args.get("side")); var h: float = b.h; var step_to := w.roll(); var landed := {}; var keys := []; var t0 := w.t0; var tr := w.tr; var tc := w.tc
	# where the feet stand after the roll: a planted one where it is, else under its spoke at the roll's end
	for k: String in SIDE: var p: Array = w.plants.foot[k][-1].p.duplicate() if w.planted("foot", k, tc) else w.end(tc, w.hips_at(tc), "foot", k); p[1] = b.ank; landed[k] = p
	for f in range(t0, w.te + 2):
		var turned := w.roll_at(f); var roll := 0.0 if f == w.te + 1 else turned; var hips := w.hips_at(f); var pose := {"root": hips, "yaw": h, "pitch": 0.0, "roll": roll}; var rolling := f > tr and f <= tc
		for k: String in SIDE:
			var foot: Array
			if f <= tr and k == w.lead: var u := soft((f - t0 - 1.0) / (Wheel.W - 4)); foot = V.add(mix3(b.feet[k], step_to, u), [0.0, 0.07 * V.sn(PI * u), 0.0])
			elif f > tc: foot = landed[k].duplicate()
			else: foot = w.reach(mix3(w.touch("foot", k, f, w.end(f, hips, "foot", k)), landed[k], soft((f - tc + 4) / 4.0)), V.add(hips, turn(h, 0.0, turned, b.hip_off[k])), b.leg * 0.995)
			var aim := _foot_aim(b, k, 0.0, turned, 0.0) if rolling else [h, 0.0]; var spoke := w.end(f, hips, "hand", k)
			pose["foot_" + k] = foot; pose["fyaw_" + k] = aim[0]; pose["fpitch_" + k] = aim[1]; pose["knee_" + k] = _pole(h, 0.0, roll, turned, [SIDE[k] * 0.05, 0.0, 1.0])
			pose["hand_" + k] = w.reach(w.touch("hand", k, f, spoke) if rolling else spoke, V.add(hips, turn(h, 0.0, turned, b.shoulder[k])), b.arm * 0.995); pose["elbow_" + k] = _pole(h, 0.0, roll, turned, [SIDE[k] * 0.4, 0.0, -1.0])
			pose["armw_" + k] = 0.0 if f <= tr else soft((f - tr) / 6.0) if f <= tc else 1.0 - soft((f - tc) / 8.0)
		# the FK arms overhead along the hand spokes, so the hand eases onto its IK target without a jump
		pose.arm_rest = mix(72.0, -56.0, soft(float(f - t0) / Wheel.W)) if f <= tr else -56.0 if f <= tc else mix(-56.0, 72.0, soft(float(f - tc) / Wheel.REC))
		keys.append({"f": f, "set": pose})
	return {"keys": keys, "end": w.te + 1}

## flip({kind: "back" | "front" | "cartwheel", travel, side, heading})
static func flip(ctx: Dictionary) -> Dictionary:
	var kind: Variant = ctx.args.kind if ctx.args.get("kind") != null else "back"
	if not (kind is String and kind in ["back", "front", "cartwheel"]): return Book.refuse(ctx.tag, "kind must be \"back\", \"front\" or \"cartwheel\", got %s" % JS.json(kind))
	var b := _base(ctx)
	if b.has("error"): return b
	return _cartwheel(ctx, b) if kind == "cartwheel" else _tuck(ctx, b, kind)
