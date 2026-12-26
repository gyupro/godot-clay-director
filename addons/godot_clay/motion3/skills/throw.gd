extends RefCounted
## throwObject: the hand throws what it carries at a point. From the pose at f0 the arm winds up behind the shoulder, swings forward and lets go, then
## follows through. The launch is closed form: the arc's launch angle and the speed that carries the object from where the hand lets it go to
## args.to under gravity. The last frame before the release and the release frame put the wrist one frame's travel apart along that velocity, and
## the fall the skill writes leaves at it. It writes the carry's release and fall (fills: fields the spec's own entry leaves out) and a goal:
## the object near args.to at its landing. Ported from CozyClay 3.3.10 src/motion3/skills/throw.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Free := preload("res://addons/godot_clay/motion3/free_motion.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Book := preload("res://addons/godot_clay/motion3/skills/book.gd")
const ARC := {"low": 20.0, "high": 50.0}
const WIND := 10
const SWING := 8
const FOLLOW := 10
const SETTLE_FRAMES := 8
const TOL := 0.25
# the wrist at the release: ahead of the shoulder along the throw and up; the thing held rides PALM m ahead of the wrist
const AHEAD := 0.42
const UP := 0.22
const PALM := 0.09
const BACK := 0.12
const OUT := 0.25
const LOWER := 0.4
# the last frames before the release, back from it: their steps as shares of the launch step, and the turn per frame
const RAMP_STEPS := [1.0, 0.75, 0.5, 0.3]
const TURN := 25.0
const WIDE := 0.12
const REACH_SHARE := 0.95
const DEFAULT_ELBOW := [0.0, -1.0, -0.3]     # an arm with no elbow key

static func r3(v: Array) -> Array: return v.map(func(x: float) -> float: return JS.round_to(x, 3))

## How far the root of scene body or group `id` sits above its lowest point at rest (m).
static func _lift_of(scene: Dictionary, id: String) -> float:
	var parts := Obj.parts_of(scene, id)
	if parts.is_empty(): return 0.0
	var root: Array; var low := INF
	if scene.objects.has(id): root = Scene.pos64(scene.objects[id])
	else:
		var up: Array = scene.objects[parts[0]].get("ancestor_poses", [])
		if up.is_empty(): return 0.0
		root = Scene.pos64(up[0])
	for k: String in parts: low = minf(low, Scene.pos64(scene.objects[k])[1])
	return root[1] - low

## Channel `ch` at frame f from the keys a skill sees: linear between the keys either side, held past them.
static func _keyed_at(keys: Array, ch: String, f: float, other: Variant) -> Variant:
	var lo: Variant = null; var hi: Variant = null
	for k: Dictionary in keys:
		if not k.get("set") is Dictionary or not k.set.has(ch): continue
		if k.f <= f and (lo == null or k.f >= lo.f): lo = k
		if k.f > f and (hi == null or k.f < hi.f): hi = k
	if lo == null and hi == null: return other
	if lo == null or hi == null: return (hi if lo == null else lo).set[ch]
	var t: float = (f - lo.f) / float(hi.f - lo.f); var a: Variant = lo.set[ch]; var b: Variant = hi.set[ch]
	return V.add(a, V.scale(V.sub(b, a), t)) if a is Array else a + (b - a) * t

static func throw_object(ctx: Dictionary) -> Dictionary:
	var args: Dictionary = ctx.args; var state: Dictionary = ctx.state; var sk: Sk = ctx.sk; var tag: String = ctx.tag; var id: String = JS.text(args.get("object")); var k: Variant = args.side if args.get("side") != null else "r"; var o: Variant = ctx.get("objects", {}).get(id)
	if not (k is String and k in ["l", "r"]): return Book.refuse(tag, "args.side must be \"l\" or \"r\", got %s" % JS.json(k))
	var held: Variant = ctx.get("props", {}).get(o.get("prop")) if o is Dictionary and o.get("prop") else null
	if not held is Dictionary or held.get("hand") != k: return Book.refuse(tag, "args.object \"%s\" must be carried by the %s hand (objects.%s.prop on a prop with hand \"%s\")" % [id, "right" if k == "r" else "left", id, k])
	if not args.get("to") is Array or args.to.size() != 3: return Book.refuse(tag, "args.to must be [x, y, z] world m (where it lands)")
	var theta: float = ARC["high" if args.get("arc") is String and args.arc == "high" else "low"] * PI / 180.0; var fps: float = ctx.get("fps", 24.0); var side := "Left" if k == "l" else "Right"; var f0: int = ctx.f0
	# the shoulder where the body stands at frame f (the rest pose's offset from the hips, turned by the keyed yaw, on the keyed root): every hand
	# point is placed off it at its own frame
	var p := sk.rest64; var x := sk.index; var off := V.sub(p[x[side + "Arm"]], p[x.Hips]); var seen: Array = ctx["keys"]
	var shoulder_at := func(f: int) -> Array: return V.add(_keyed_at(seen, "root", f, state.root if state.get("root") != null else p[x.Hips]), V.ry(_keyed_at(seen, "yaw", f, state.yaw if state.get("yaw") != null else 0.0), off))
	var release := f0 + WIND + SWING; var shoulder: Array = shoulder_at.call(release); var flat := [args.to[0] - shoulder[0], 0.0, args.to[2] - shoulder[2]]; var dist := V.ln(flat)
	if dist < 0.5: return Book.refuse(tag, "args.to is %s m from the shoulder; throw it at least 0.5 m" % JS.fixed(dist, 2))
	var dir := V.scale(flat, 1.0 / dist); var out := V.scale([dir[2], 0.0, -dir[0]], -1.0 if k == "r" else 1.0)
	# out on the hand's side of the shoulder: over it, the swing up to the release would pass the hand through the head
	var wrist := V.add(shoulder, V.add(V.add(V.scale(dir, AHEAD), V.scale(out, WIDE)), [0.0, UP, 0.0])); var from := V.add(wrist, V.scale(dir, PALM))
	var land: float = args.to[1] + _lift_of(ctx.scene, id); var d := V.ln([args.to[0] - from[0], 0.0, args.to[2] - from[2]]); var dy: float = land - from[1]; var den := 2.0 * V.cs(theta) * V.cs(theta) * (d * tan(theta) - dy)
	if not den > 0: return Book.refuse(tag, "args.to is too high for a %s arc from the hand; use arc \"high\" or a lower point" % (JS.text(args.arc) if args.get("arc") != null else "low"))
	var speed := sqrt((Free.G * d * d) / den); var v := V.add(V.scale(dir, speed * V.cs(theta)), [0.0, speed * V.sn(theta), 0.0])
	var flight: float = (v[1] + sqrt(v[1] * v[1] + 2.0 * Free.G * maxf(0.0, from[1] - land))) / Free.G; var landed: int = mini(ctx.frames - 1, release + ceili(flight * fps) + SETTLE_FRAMES)
	# the wind-up goes back out on the hand's side (not behind the back); the elbow out on that side from the wind-up to the release
	var hand := "hand_%s" % k; var armw := "armw_%s" % k; var elbow := "elbow_%s" % k; var sx := -1.0 if k == "r" else 1.0; var out_pole := [sx, -0.2, -0.3]; var down_pole := [sx * 0.5, -1.0, -0.3]
	var at := func(f: int, local: Array) -> Array: return V.add(shoulder_at.call(f), local)
	var wind: Array = at.call(f0 + WIND, V.add(V.add(V.scale(dir, -BACK), V.scale(out, OUT)), [0.0, -0.05, 0.0]))
	# the swing builds up to the launch speed over the frames before the release. It is built off the shoulder, going back from the release: each
	# step is RAMP_STEPS of the hand's launch step against the shoulder, turned up and back over it by TURN deg a frame, so the wrist leaves at v in
	# the world; a point past REACH_SHARE of the arm is drawn in to it
	var axis := V.norm(V.cross([0.0, 1.0, 0.0], dir)); var swing := []; var reach := REACH_SHARE * (V.ln(V.sub(p[x[side + "ForeArm"]], p[x[side + "Arm"]])) + V.ln(V.sub(p[x[side + "Hand"]], p[x[side + "ForeArm"]])))
	var vrel := V.sub(v, V.scale(V.sub(shoulder, shoulder_at.call(release - 1)), fps)); var hat := V.norm(vrel); var rel_speed := V.ln(vrel); var pt := V.sub(wrist, shoulder)
	for i in RAMP_STEPS.size():
		pt = V.sub(pt, V.scale(V.apply(V.mat(V.axis_quat(axis, TURN * i)), hat), (RAMP_STEPS[i] * rel_speed) / fps)); var l := V.ln(pt)
		swing.append([release - 1 - i, V.scale(pt, reach / l) if l > reach else pt])
	# after the release it slows over three frames, going on and down, then crosses low in front
	var on := V.add(wrist, V.scale(v, 0.45 / fps)); var through: Array = at.call(release + 3, V.add(V.scale(dir, 0.46), [0.0, -0.1, 0.0])); var follow: Array = at.call(release + FOLLOW, V.add(V.add(V.scale(dir, 0.3), V.scale(out, -0.15)), [0.0, -LOWER, 0.0]))
	# the hand keeps its grip on the thing through the swing and opens as it lets go
	var fg := "fingers_%s" % k; var preset: String = Vocab.GRASP_FINGERS.get(o.get("grasp"), "grip"); var was: Dictionary = state[fg] if state.get(fg) is Dictionary else {}; var open := was.merged({preset: 0.0}, true)
	# the elbow pole as it stands at f0: a first elbow key at the wind-up would be held back to frame 0 and turn the elbow before the throw
	var first := {armw: state[armw] if state.get(armw) != null else 0.0, fg: was.merged({preset: 1.0}, true), elbow: state[elbow] if state.get(elbow) != null else DEFAULT_ELBOW.duplicate()}
	if state.get(hand): first[hand] = state[hand]
	var keys := [{"f": f0, "set": first}, {"f": release, "set": {fg: was.merged({preset: 1.0}, true)}}, {"f": release + 3, "set": {fg: open}}, {"f": f0 + WIND, "set": {armw: 1.0, hand: r3(wind), elbow: out_pole}}]
	for q: Array in swing: keys.append({"f": q[0], "set": {armw: 1.0, hand: r3(at.call(q[0], q[1]))}})
	keys.append_array([{"f": release, "set": {armw: 1.0, hand: r3(wrist), elbow: out_pole.duplicate()}}, {"f": release + 1, "set": {armw: 1.0, hand: r3(on)}}, {"f": release + 3, "set": {armw: 1.0, hand: r3(through)}}, {"f": release + FOLLOW, "set": {armw: 1.0, hand: r3(follow), elbow: down_pole}}])
	var target := id + "Target"
	return {"keys": keys, "end": release + FOLLOW, "anchors": {target: {"kind": "world", "p": r3([args.to[0], land, args.to[2]])}}, "fills": {id: {"release": release, "fall": {"at": release, "v": r3(v)}}},
		"goals": [{"name": id + " lands at the target", "near": ["object:" + id, "anchor:" + target], "at": landed, "tol": TOL}],
		"throw": {"release": release, "speed": JS.round_to(speed, 2), "v": r3(v), "flight": JS.round_to(flight, 2)}}
