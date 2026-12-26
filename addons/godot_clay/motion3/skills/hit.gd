extends RefCounted
## hitReaction: a body thrown by a hit (a car, a shove, a blow) and coming to rest on the floor, from the pose at f0. Deterministic physics on the
## root: launched along the push at `speed` (m/s) and up, it flies under gravity, lands when the hips reach lying height, then slides to a stop on
## floor friction. The body turns to fall along the push (on its back when pushed from the front), the trunk and head whip on a damped spring
## against the shove, the arms flail and trail, the legs follow the hips and the whole body lies still at the end.
## Ported from CozyClay 3.3.10 src/motion3/skills/impact.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const People := preload("res://addons/godot_clay/motion3/people.gd")
const Book := preload("res://addons/godot_clay/motion3/skills/book.gd")
const Flip := preload("res://addons/godot_clay/motion3/skills/flip.gd")
const G := 9.81
const FPS := 24.0
const MU := 0.75
const LIE := {"back": 0.16, "front": 0.11}     # the root's height lying on the back or face down, the trunk's skin just on the floor
const TURN := 0.25
const ONSET := 0.12
const LIFT_OFF := 0.25
# the landing: the fall stops over CUSHION s at one deceleration, the trunk sinking SINK m into its own give, and springs back over SETTLE s
const CUSHION := 3.0 / FPS
const SINK := 0.03
const SETTLE := 0.25

## Distance covered by a speed that builds up over ONSET s (a hit pushes for about a tenth of a second, not one frame).
static func _ramp(t: float) -> float: return t - ONSET * (1.0 - V.ex(-t / ONSET))
static func _log1p(x: float) -> float: return log(1.0 + x)
## A foot held off the floor eases onto it instead of being cut at it.
static func _soft_floor(y: float, lie: float, w: float) -> float: return lie + w * _log1p(V.ex((y - lie) / w))
static func _smooth(x: float) -> float: var t := clampf(x, 0.0, 1.0); return t * t * t * (t * (6.0 * t - 15.0) + 10.0)
static func _r3(v: Array) -> Array: return v.map(func(x: float) -> float: return JS.round_to(x, 3))
static func _r1(x: float) -> float: return JS.round_to(x, 1)

## Where the earlier keys have a vec3 channel at frame f, read straight between the keys around it; null when they do not key it.
static func _track(keys: Array, ch: String, f: float) -> Variant:
	var a: Variant = null; var b: Variant = null
	for k: Dictionary in keys:
		var v: Variant = k.set.get(ch) if k.get("set") is Dictionary else null
		if not v is Array: continue
		if k.f <= f and (a == null or k.f >= a[0]): a = [k.f, v]
		if k.f > f and (b == null or k.f < b[0]): b = [k.f, v]
	if a == null: return null
	return a[1] if b == null else Flip.mix3(a[1], b[1], (f - a[0]) / float(b[0] - a[0]))

## The push direction [x, z] (unit) from args.dir, or from args.from (object:<id> | person:<id>) toward the hips; {error} for neither.
static func _push_of(ctx: Dictionary, root: Array) -> Dictionary:
	var args: Dictionary = ctx.args; var scene: Dictionary = ctx.scene; var d: Variant = args.get("dir"); var from: Variant = args.get("from")
	if not d and from is String:
		var kind: String = from.get_slice(":", 0); var id: String = from.substr(kind.length() + 1); var at: Variant = null
		if kind == "object" and scene.objects.has(id): at = Scene.pos64(scene.objects[id])
		elif kind == "person": var j: Variant = People.person_joint(scene, id, "Hips", ctx.f0); at = V.of(j) if j is Vector3 else j
		if at == null: return Book.refuse(ctx.tag, "args.from \"%s\" must be object:<id> of a scene body or person:<id> of a character with an installed take" % from)
		d = [root[0] - at[0], root[2] - at[2]]
	if not d is Array or d.size() != 2 or not d.all(JS.is_num) or not V.hyp(d[0], d[1]) > 1e-6: return Book.refuse(ctx.tag, "needs args.dir: [x, z] (the way the body is thrown) or args.from: object:<id> | person:<id> (what hits it)")
	var n := V.hyp(d[0], d[1]); return {"dir": [d[0] / n, d[1] / n]}

static func hit_reaction(ctx: Dictionary) -> Dictionary:
	var sk: Sk = ctx.sk; var args: Dictionary = ctx.args; var state: Dictionary = ctx.state; var x := sk.index; var p := sk.rest64; var f0: int = ctx.f0
	if not state.get("root"): return Book.refuse(ctx.tag, "needs a pose keyed before f0 (standIdle, a walk, ...)")
	# the hit takes the body where the earlier motion has it at f0, a foot in the air going on at its speed
	var tracked: Variant = _track(ctx["keys"], "root", f0); var root0: Array = tracked if tracked != null else state.root.duplicate(); var from := {}
	for k: String in ["l", "r"]:
		var at: Variant = _track(ctx["keys"], "foot_" + k, f0); var was: Variant = _track(ctx["keys"], "foot_" + k, f0 - 1)
		if at != null: from[k] = [at, V.sub(at, was) if was != null else [0.0, 0.0, 0.0]]
	var yaw0: float = state.yaw if state.get("yaw") != null else 0.0; var push := _push_of(ctx, root0)
	if push.has("error"): return push
	var dx: float = push.dir[0]; var dz: float = push.dir[1]; var given: Variant = args.speed if args.get("speed") != null else 4.0
	if not JS.is_num(given) or not given > 0: return Book.refuse(ctx.tag, "args.speed must be a launch speed above 0 m/s, got %s" % JS.json(given))
	var speed: float = given; var up := minf(2.5, maxf(0.8, 0.3 * speed)); var facing := V.ry(yaw0, [0.0, 0.0, 1.0])
	# pushed against the way it faces (a hit from the front) it lands on its back; "land" overrides
	var back: bool = args.land is String and args.land == "back" if args.get("land") != null else dx * facing[0] + dz * facing[2] <= 0
	var head := V.at2(dx, dz) * 180.0 / PI; var turn := fmod((head + 180.0 if back else head) - yaw0 + 540.0, 360.0) - 180.0; var pitch_t := -90.0 if back else 90.0
	var lie: float = LIE.back if back else LIE.front; var y0: float = root0[1]
	var fall := func(t: float) -> float: return y0 + up * _ramp(t) - 0.5 * G * t * t
	var vel := func(t: float) -> float: return up * (1.0 - V.ex(-t / ONSET)) - G * t
	# the cushion starts at t1 where the fall, slowed evenly to rest over CUSHION, ends just at lying height
	var lo := 0.0; var hi := (up + sqrt(up * up + 2.0 * G * maxf(0.0, y0 - lie))) / G + 1.0
	for i in 60:
		var m := (lo + hi) / 2.0
		if fall.call(m) + vel.call(m) * CUSHION / 2.0 > lie - SINK or vel.call(m) > 0: lo = m
		else: hi = m
	var t1 := lo; var v1 := minf(0.0, vel.call(t1)); var y1: float = fall.call(t1); var land_t := t1 + CUSHION; var t_slide := speed / (MU * G); var t_rest := land_t + t_slide
	var ankle: float = p[x.LeftFoot][1]; var hips_y: float = p[x.Hips][1]; var sg := 1.0 if back else -1.0; var leg := 0.9 * V.ln(V.sub(p[x.LeftFoot], p[x.Hips])); var end := f0 + ceili((t_rest + 0.6) * FPS); var keys := []; var weak := minf(1.0, speed / 4.0)
	for f in range(f0, end + 1):
		var t := (f - f0) / FPS; var flying := t < land_t; var ts := minf(maxf(0.0, t - land_t), t_slide); var run := speed * _ramp(t) if flying else speed * _ramp(land_t) + speed * ts - 0.5 * MU * G * ts * ts
		var y: float = fall.call(t) if t < t1 else y1 + v1 * (t - t1) - v1 / (2.0 * CUSHION) * (t - t1) * (t - t1) if t < land_t else lie - SINK * (1.0 - _smooth((t - land_t) / SETTLE))
		var root := [root0[0] + dx * run, y, root0[2] + dz * run]; var tilt := maxf(0.35, 0.9 * land_t); var yaw := yaw0 + turn * _smooth(t / maxf(TURN, tilt)); var pitch := pitch_t * _smooth(t / tilt)
		# the trunk and head whip against the shove (a damped spring), the arms flail and trail, all settling by the rest
		var whip := _smooth(t / ONSET) * V.ex(-t / 0.18) * V.sn(2.0 * PI * t / 0.55); var flail := _smooth(t / 0.3) * V.ex(-t / 0.45) * V.sn(2.0 * PI * t / 0.6); var lying := _smooth((t - land_t) / 0.3)
		# legs bend in the air and lie out: on the back a little bent, knees up, toes up; face down straight, toes down
		var leg_y := -(hips_y - ankle) + 0.06 * (1.0 - lying) + (0.03 if back else 0.01) * lying; var off := _smooth(t / LIFT_OFF)
		# face down the feet ride a little off the floor while the body slides, so they are not taken for planted feet
		var ground := ankle + 0.01 + (0.04 if not back and not flying and ts < t_slide else 0.0)
		# a foot left behind is drawn in within the leg's reach of the hips (a soft cap, in as the foot lifts), so the leg is pulled, not torn
		var foot := func(k: String, side: float, z: float) -> Array:
			var q := V.add(root, V.ry(yaw, V.rx(pitch, [side, leg_y, z]))); var cap: float = root[1] - 0.05
			if back: q[1] = cap - 0.05 * _log1p(V.ex((cap - q[1]) / 0.05))          # the heels stay below the hips, so the knees bend up
			q[1] = _soft_floor(q[1], ground, 0.03)
			if not from.has(k): return q
			var a: Array = from[k][0]; var w := V.add(a, V.scale(from[k][1], (f - f0) * (1.0 - off))); w[1] = maxf(a[1], w[1]); q = Flip.mix3(w, q, off)
			var d := V.sub(q, root); var n := V.ln(d); var m := leg - 0.02 * _log1p(V.ex((leg - n) / 0.02)); return V.add(root, V.scale(d, 1.0 + (m / n - 1.0) * off)) if n > 1e-9 else q
		# the knee points along the body's forward pitched with it, square to the leg; a pole is read in the yaw frame, tilted past 60 degrees of
		# pitch, so that tilt (lean) is taken back out of the knee poles (and half of it, face down, out of the foot pitch)
		var tf := Flip.tilt64(0.0, pitch, 0.0); var up0 := Flip.turn(tf[0], tf[1], tf[2], [0.0, 1.0, 0.0]) if tf.size() else [0.0, 1.0, 0.0]; var lean := V.at2(up0[2], up0[1]) * 180.0 / PI
		var knee := V.rx(-lean, [0.0, -V.sn(pitch * PI / 180.0), maxf(0.05, V.cs(pitch * PI / 180.0))]); var toes := _r1(-50.0 * lying if back else -0.5 * lean); var reach := (0.1 if back else 0.0) * lying
		var pose := {"root": _r3(root), "yaw": _r1(yaw), "pitch": _r1(pitch), "roll": 0.0, "foot_l": _r3(foot.call("l", 0.11, 0.04 + 0.1 * flail * off - reach)), "foot_r": _r3(foot.call("r", -0.11, 0.04 - 0.1 * flail * off - reach)),
			"fyaw_l": _r1(yaw), "fyaw_r": _r1(yaw), "fpitch_l": toes, "fpitch_r": toes, "knee_l": _r3([0.05, knee[1], knee[2]]), "knee_r": _r3([-0.05, knee[1], knee[2]]),
			"spine_pitch": _r1(sg * 22.0 * whip * weak), "spine_yaw": 0.0, "spine_roll": _r1(10.0 * flail * (1.0 - lying)), "head_pitch": _r1(sg * 30.0 * whip * weak + (-8.0 if back else 8.0) * lying), "head_roll": _r1(12.0 * lying),
			"arm_rest": _r1(72.0 - 22.0 * lying), "aswing_l": _r1(sg * 45.0 * flail + 8.0 * lying), "aswing_r": _r1(-sg * 35.0 * flail - 8.0 * lying), "abend_l": _r1(25.0 + 30.0 * flail * flail), "abend_r": _r1(30.0 + 25.0 * flail * flail)}
		if f == f0: pose.merge({"armw_l": 0.0, "armw_r": 0.0, "fingers_l": {"relaxed": 1.0}, "fingers_r": {"relaxed": 1.0}}, true)
		keys.append({"f": f, "set": pose})
	return {"keys": keys, "end": end}
