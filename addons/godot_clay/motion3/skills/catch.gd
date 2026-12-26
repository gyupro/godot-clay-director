extends RefCounted
## catchObject: a hand meets a flying thing where it can reach and gives with it. The thing flies as a free entry does (objects.<id>.fall {at, v});
## the skill samples that flight and picks the first frame its point is in front of the chest and SHELL m from the catching shoulder, no earlier
## than the hand can get there from f0. The open hand arrives ARRIVE frames before it, the fingers close and the carry takes it at that frame
## (fills: prop, grab, grasp). Then the hand gives with it along the incoming velocity over ABSORB frames, slowing to a stop, and eases back.
## side "both", or a thing over HEAVY kg, adds the left hand on its left side along the same path. A flight that never comes within reach is
## refused, naming its nearest frame and point. Ported from CozyClay 3.3.10 src/motion3/skills/catch.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Free := preload("res://addons/godot_clay/motion3/free_motion.gd")
const Load := preload("res://addons/godot_clay/motion3/load.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Book := preload("res://addons/godot_clay/motion3/skills/book.gd")
const Human := preload("res://addons/godot_clay/motion3/skills/reach_human.gd")
const Throw := preload("res://addons/godot_clay/motion3/skills/throw.gd")
const SHELL := [0.35, 0.65]
const FRONT := 0.15
const REACH := 10
const LONG := 20
const ARRIVE := 2
const ABSORB := 6
const BACK := 8
const HEAVY := 1.0

## A place of the flight (32 bits) in 64 where it is the plain parabola from where the thing stood: the anchors are rounded to the millimetre from it.
static func _in_flight(q: Array, rest: Dictionary, fall: Dictionary, t: float) -> Array:
	if not fall.v.all(JS.is_num) or fall.v.size() < 3: return q
	var e := V.add(Scene.pos64(rest), [fall.v[0] * t, fall.v[1] * t - 0.5 * Free.G * t * t, fall.v[2] * t]); return e if V.ln(V.sub(e, q)) < 1e-5 else q

static func catch_object(ctx: Dictionary) -> Dictionary:
	var args: Dictionary = ctx.args; var state: Dictionary = ctx.state; var sk: Sk = ctx.sk; var tag: String = ctx.tag; var id: String = JS.text(args.get("object")); var side: Variant = args.side if args.get("side") != null else "r"; var o: Variant = ctx.get("objects", {}).get(id); var fps: float = ctx.get("fps", 24.0); var f0: int = ctx.f0
	if not (side is String and side in ["r", "both"]): return Book.refuse(tag, "args.side must be \"r\" or \"both\", got %s" % JS.json(side))
	var fall: Variant = o.get("fall") if o is Dictionary else null
	if fall is Array: fall = fall[0] if fall.size() else null
	if not fall is Dictionary or not fall.get("v") is Array or not JS.is_num(fall.get("at")): return Book.refuse(tag, "args.object \"%s\" must fly: objects.%s.fall { at, v: [vx, vy, vz] }" % [id, id])
	var p := sk.rest64; var x := sk.index; var yaw: float = state.yaw if state.get("yaw") != null else 0.0; var hips: Array = state.root if state.get("root") != null else p[x.Hips]
	var shoulder := V.add(hips, V.ry(yaw, V.sub(p[x.RightArm], p[x.Hips]))); var head := V.add(hips, V.ry(yaw, V.sub(p[x.Head], p[x.Hips]))); var fwd := V.ry(yaw, [0.0, 0.0, 1.0])
	var flight := Motion.new(); flight.sk = sk; flight.spec = {"objects": {id: {"fall": o.fall}}, "fps": fps}; flight.scene = ctx.scene; flight.fps = fps
	var at := func(f: float) -> Variant: var pose: Variant = Free.free_pose_at(flight, id, f); return _in_flight(V.of(pose.pos), Free.rest_of(ctx.scene, id), fall, (f - fall.at) / fps) if pose != null else null
	# the first frame of the flight in front of the chest within the shell around the shoulder; else the nearest one
	var pick := {}; var near := {}
	for f in range(int(fall.at) + 1, int(ctx.frames)):
		var q: Variant = at.call(f)
		if q == null: break
		var d := V.ln(V.sub(q, shoulder)); var ahead := V.dot(V.sub(q, hips), fwd); var off: float = [0.0, SHELL[0] - d, d - SHELL[1], FRONT - ahead, hips[1] - 0.1 - q[1], q[1] - head[1]].max() if is_finite(d) else NAN
		if near.is_empty() or off < near.off: near = {"f": f, "p": q, "off": off}
		if off == 0: pick = {"f": f, "p": q}; break
	if near.is_empty(): return Book.refuse(tag, "args.object \"%s\" must fly: objects.%s.fall { at, v: [vx, vy, vz] }" % [id, id])
	if pick.is_empty(): return Book.refuse(tag, "%s never comes within reach of the right hand (in front of the chest, %s-%s m from the shoulder): nearest at f%d, [%s], %s m out; move the body (standIdle at) or the throw" % [id, JS.num(SHELL[0]), JS.num(SHELL[1]), near.f, ", ".join(PackedStringArray(Throw.r3(near.p).map(JS.num))), JS.fixed(near.off, 2)])
	# the hand needs REACH frames from f0: a later pick it would get to in time; else it comes late to where the thing was
	var contact := maxi(pick.f, f0 + REACH + ARRIVE); var point: Array = pick.p; var incoming := V.scale(V.sub(at.call(pick.f), at.call(pick.f - 1)), fps); var speed := V.ln(incoming); var mass := Load.mass_of({"objects": ctx.objects}, ctx.scene, id)
	var give := clampf(0.08 + 0.02 * mass * speed, 0.08, 0.15); var u := V.norm(incoming); var path := [point]
	for i in ABSORB: path.append(V.add(point, V.scale(u, give * (1.0 - pow(1.0 - float(i + 1) / ABSORB, 1.5)))))
	path.append(V.add(point, V.scale(u, give * 0.4)))
	var start := maxi(f0, contact - ARRIVE - LONG); var both: bool = side == "both" or mass > HEAVY; var radius := 0.0
	# the left hand (both hands, or a heavy thing) on its left side, its finger middles across the thing from the right's
	for k: String in Obj.parts_of(ctx.scene, id): radius = maxf(radius, Scene.half64(ctx.scene.objects[k]).max())
	var left := V.ry(yaw, [1.0, 0.0, 0.0]); var part := {"keys": [], "end": contact + ABSORB + BACK, "props": {}, "anchors": {}, "fits": [], "channels": [], "fills": {id: {"prop": id + "Catch", "grab": contact, "grasp": "spherical"}},
		"catch": {"contact": contact, "point": Throw.r3(point), "speed": JS.round_to(speed, 2), "give": JS.round_to(give, 3), "hands": 2 if both else 1}}
	for k: String in ["r", "l"] if both else ["r"]:
		var s := "Left" if k == "l" else "Right"; var prop := id + ("Catch" if k == "r" else "CatchL"); var off := [0.0, 0.0, 0.0] if k == "r" else V.scale(left, 2.0 * radius + 0.04); var armw := "armw_" + k; var fg := "fingers_" + k
		var was: Dictionary = state[fg] if state.get(fg) is Dictionary else {}; var open := was.merged({"spherical": 0.0}, true); var arm0: float = state[armw] if state.get(armw) != null else 0.0
		# the finger middles on the point at the catch, then on each point of the give: world anchors with a fit each, the weight handed from one to
		# the next frame by frame
		var w := func(i: int) -> String: return "w_%s%d_%s" % [prop, i, k]
		# the elbow down and out (body axes), so it swings out round the side, not in across the body
		part["keys"].append({"f": start, "set": {armw: arm0, w.call(0): 0.0, fg: open, "elbow_" + k: [-1.0 if k == "r" else 1.0, -0.5, -0.5]}})
		for t: Array in Human.transport_keys(contact - ARRIVE - start): part["keys"].append({"f": start + t[0], "set": {w.call(0): t[1], armw: arm0 + (1.0 - arm0) * t[2]}})
		part["keys"].append({"f": contact - ARRIVE, "set": {armw: 1.0, w.call(0): 1.0, fg: open.duplicate()}}); part["keys"].append({"f": contact, "set": {w.call(0): 1.0, fg: was.merged({"spherical": 1.0}, true)}})
		for i in range(1, path.size()):
			var last := i > ABSORB; part["keys"].append({"f": contact + ABSORB if last else contact + i - 1, "set": {w.call(i - 1): 1.0, w.call(i): 0.0}}); part["keys"].append({"f": contact + ABSORB + BACK if last else contact + i, "set": {w.call(i - 1): 0.0, w.call(i): 1.0}})
		part.props[prop] = {"hand": k, "origin": [s + "HandIndex2", s + "HandMiddle2"], "points": {"fingers": [0.0, 0.0, 0.0]}}
		for i in path.size(): var n := "%s%d" % [prop, i]; part.anchors[n] = {"kind": "world", "p": Throw.r3(V.add(path[i], off))}; part.fits.append({"side": k, "anchor": n, "effector": {"prop": prop, "point": "fingers"}}); part.channels.append(w.call(i))
	return part
