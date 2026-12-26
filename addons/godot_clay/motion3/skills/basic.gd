extends RefCounted
## Basic skills: stand, walk, reach-and-grip. Each reads the channel state the earlier keys leave at its f0 and answers keys and whatever anchors,
## props, fits and checks it needs. Ported from CozyClay 3.3.10 src/motion3/skills/basic.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const Walk := preload("res://addons/godot_clay/motion3/compiler/walk.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Book := preload("res://addons/godot_clay/motion3/skills/book.gd")
const Info := preload("res://addons/godot_clay/motion3/skills/info.gd")
const Fit := preload("res://addons/godot_clay/motion3/skills/walk_fit.gd")
const Stance := preload("res://addons/godot_clay/motion3/skills/stance.gd")
const Human := preload("res://addons/godot_clay/motion3/skills/reach_human.gd")
const RETAKE := 12                  # frames after a reachGrip's release within which the spec's own armw key takes the arm again
const LETGO_OFF := 0.5              # a support hold's let-go: the share of the release that moves the hand off, and the share the weights stay on through
const LETGO_HOLD := 0.5
const LETGO_FALL := 1.0
const LETGO_FMIN := 1

static func or_num(d: Dictionary, key: String, other: float) -> float: return d[key] if d.get(key) != null else other

## standIdle({at: [x, z], heading, until}): a neutral standing pose, arms down. Without `at` (and no root keyed) before a reachGrip it stands
## within that hand's reach of the anchor; a stance in a scene body slides out of it. Either says so in `placed`.
static func stand_idle(ctx: Dictionary) -> Dictionary:
	var sk: Sk = ctx.sk; var args: Dictionary = ctx.args; var state: Dictionary = ctx.state; var x := sk.index; var p := sk.rest64; var ank: float = p[x.LeftFoot][1]
	var h := or_num(args, "heading", or_num(state, "yaw", 0.0)); var base: Variant = args.get("at"); var placed: Variant = null
	if base == null and state.get("root") != null: base = [state.root[0], state.root[2]]
	if base == null:
		var auto: Variant = Stance.reach_stance(ctx)
		if auto == null: return Book.refuse(ctx.tag, "needs args.at: [x, z] (no root is keyed before f0), or a reachGrip after it to stand within reach of")
		base = auto.at; h = auto.heading; placed = {"at": base, "heading": h, "why": "within reach of anchor %s" % auto.anchor}
	elif args.get("at") != null and ctx.get("place", true):
		var out: Variant = Stance.clear_stance(sk, ctx.scene, [base[0], base[-1]], h)
		if out != null: base = out.at; placed = {"at": base, "heading": h, "why": "moved %s m out of a scene body" % JS.num(out.moved)}
	# the feet 9 cm either side of the X Bot's hips: an adapted rig's stance follows its hip width
	var c := [float(base[0]), 0.0, float(base[-1])]; var w := 0.09 * sk.rig_scale("hips"); var foot := func(v: Array) -> Array: var q := V.add(c, V.ry(h, v)); q[1] = ank; return q
	var pose := {"root": [c[0], p[x.Hips][1] - 0.01, c[2]], "yaw": h, "pitch": 0.0, "roll": 0.0, "spine_yaw": 0.0, "spine_pitch": 0.0, "spine_roll": 0.0, "head_yaw": 0.0, "head_pitch": 0.0,
		"foot_l": foot.call([w, 0.0, -0.03]), "foot_r": foot.call([-w, 0.0, 0.03]), "fyaw_l": h, "fyaw_r": h, "fpitch_l": 0.0, "fpitch_r": 0.0, "knee_l": [0.05, 0.0, 1.0], "knee_r": [-0.05, 0.0, 1.0],
		"armw_l": 0.0, "armw_r": 0.0, "aswing_l": 0.0, "aswing_r": 0.0, "abend_l": 0.0, "abend_r": 0.0, "arm_hang": 1.0}
	var keys := [{"f": ctx.f0, "set": pose}]; var out := {"keys": keys, "end": ctx.f0}
	if args.get("until") != null: keys.append({"f": args.until, "set": pose.duplicate(true)}); out.end = args.until
	if placed != null: out.placed = placed
	return out

## walkTo({to: [x, z]} | {heading: h | [h0, h1]}, steps, step, turnDistance, ...): the walk generator from the pose at f0. With `to` the heading
## turns toward the point and the step count covers the distance; with steps as well the stride is fitted (walk_fit.gd). Ends feet together
## 16 + steps * period + 18 frames after f0; a take that ends after the last step holds that pose to its end.
static func walk_to(ctx: Dictionary) -> Dictionary:
	var args: Dictionary = ctx.args; var state: Dictionary = ctx.state
	if state.get("foot_l") == null or state.get("foot_r") == null or state.get("root") == null: return Book.refuse(ctx.tag, "needs a standing pose keyed before f0 (use standIdle or another skill first)")
	# feet that are no places: the start is handed on as it is, for the validator to name with the key it came from
	for ch: String in ["foot_l", "foot_r"]:
		if not (state[ch] is Array and state[ch].size() >= 3 and state[ch].slice(0, 3).all(JS.is_num)): return {"keys": [{"f": ctx.f0, "set": {"foot_l": state.foot_l, "foot_r": state.foot_r}, "src": ctx.tag + " start"}, {"f": null, "set": {}, "src": ctx.tag + " end"}], "end": ctx.f0}
	var gen := {"type": "walk", "f0": ctx.f0}; gen.merge(args, true); gen.erase("to"); gen.erase("arrive"); var adjust: Variant = null
	var h0 := or_num(state, "yaw", 0.0); var step := or_num(args, "step", 0.5); var first := or_num(args, "firstStep", 0.4); var to: Variant = args.get("to")
	if to:
		var c0 := [(state.foot_l[0] + state.foot_r[0]) / 2.0, (state.foot_l[2] + state.foot_r[2]) / 2.0]; var dx: float = to[0] - c0[0]; var dz: float = to[-1] - c0[1]; var d := V.hyp(dx, dz)
		var h1 := V.at2(dx, dz) * 180.0 / PI
		while h1 - h0 > 180: h1 -= 360
		while h1 - h0 < -180: h1 += 360
		gen.heading = args.heading if args.get("heading") != null else [h0, h1]
		gen.steps = args.steps if args.get("steps") != null else maxi(2, 2 + JS.round_i((d - first) / step))
		if not gen.heading is Array: gen.heading = [h0, float(gen.heading)]
		# a place kilometres away (a slip in a number): thousands of steps no take can hold, which the original breaks on ("Maximum call stack size exceeded")
		if Info.walk_end(gen) > 20000: return Book.refuse(ctx.tag, "to %s is %s m away: %d steps, to f%d, and a take holds at most 20000 frames" % [Fit.xz_text(to), JS.num(Fit.r2(d)), int(gen.steps), int(Info.walk_end(gen))])
		if ctx.get("fit") != null and d > Fit.REACH_TOL: var r := Fit.fit_to(ctx, gen, c0, d, h1); gen = r.gen; adjust = r.get("adjust")
	if gen.get("heading") != null and not gen.heading is Array: gen.heading = [h0, float(gen.heading)]
	var refused := []; var keys := Walk.walk(gen, ctx["keys"], ctx.sk, ctx.tag, refused)
	if refused.size(): return {"error": refused[0]}
	var end := Info.walk_end(gen); var last: int = ctx.frames - 1; var more := {}
	if to:
		var at := Fit.walk_end_at(keys); var miss := V.hyp(at[0] - to[0], at[1] - to[-1])
		if miss > Fit.REACH_TOL: more.placed = {"at": at.map(Fit.r2), "heading": JS.round_i(gen.heading[1] if gen.get("heading") is Array else h0), "why": "ends %s m from to %s" % [JS.num(Fit.r2(miss)), Fit.xz_text(to)]}
	if adjust != null: more.adjust = adjust
	# the settle after the last step only holds the pose: a take that ends in it ends the walk there
	if end > last:
		var busy := -INF
		for k: Dictionary in keys: if k.f < end: busy = maxf(busy, k.f)
		if busy <= last: more.merge({"keys": keys.filter(func(k: Dictionary) -> bool: return k.f <= last), "end": last, "cut": "settle cut at f%d (hold to the end)" % last}); return more
	more.merge({"keys": keys, "end": end}); return more

## base when `props` has no other prop of that name (the same one again is fine), else base_<side>, base_<side>2, ...
static func _free_name(props: Dictionary, base: String, k: String, mine: Dictionary) -> String:
	var taken := func(n: String) -> bool: return props.get(n) != null and not JS.same(props[n], mine)
	if not taken.call(base): return base
	var name := "%s_%s" % [base, k]; var i := 2
	while taken.call(name): name = "%s_%s%d" % [base, k, i]; i += 1
	return name

## Whether scene body id stands on the ground at frame f, where its own keys put it or, unmoved, where the scene has it. False when it moves some
## other way (a fall, a hinge, a group's keys): not known here.
static func _on_ground(ctx: Dictionary, id: String, f: float) -> bool:
	var o: Variant = ctx.scene.objects.get(id); var own: Dictionary = ctx.get("objects", {}); var e: Variant = own.get(id)
	if o == null or o.get("ancestors", []).any(func(g: String) -> bool: return own.get(g) != null): return false
	var keys := []
	if e is Dictionary and e.get("keys") is Array: keys = JS.sorted_by(e.keys.filter(func(k: Variant) -> bool: return k is Dictionary and JS.is_num(k.get("f")) and k.get("pos") is Array), func(k: Dictionary) -> float: return k.f)
	if e is Dictionary and (keys.is_empty() or e.has("fall") or e.keys().any(func(k: String) -> bool: return not k in ["keys", "visible", "level"])): return false
	var at := Scene.pos64(o); var r := Scene.rot64(o); var h := Scene.half64(o)
	if keys.size():
		var k: Dictionary = keys[0]; var n: Variant = null
		for q: Dictionary in keys:
			if q.f <= f: k = q
			elif n == null: n = q
		var t := maxf(0.0, (f - k.f) / (n.f - k.f)) if n != null and n.f > k.f else 0.0; at = V.add(k.pos, V.scale(V.sub((n if n != null else k).pos, k.pos), t))
		if k.get("rot"): r = V.mat(k.rot)
	var pts := []; var bottom := INF; var mine := Obj.parts_of(ctx.scene, id)
	for a in [-1.0, 0.0, 1.0]: for c in [-1.0, 0.0, 1.0]: pts.append(V.add(at, V.apply(r, [a * h[0], 0.0, c * h[2]]))); bottom = minf(bottom, pts[-1][1])
	for oid: String in ctx.scene.objects:
		if oid == id or oid in mine: continue
		var b: Dictionary = ctx.scene.objects[oid]; var br := Scene.rot64(b); var bh := Scene.half64(b)
		if Scene.pos64(b)[1] + br[4] * bh[1] + absf(br[3]) * bh[0] + absf(br[4]) * bh[1] + absf(br[5]) * bh[2] > bottom + 0.005: continue
		if pts.any(func(q: Array) -> bool: return Scene.distance64(q, b) < bottom): return false
	return true

## What a hand on `obj` may touch: the object, or for a group (no body of its own) every part under it.
static func _touchable(scene: Dictionary, obj: String) -> Array:
	if obj == "": return []
	if scene.objects.has(obj) or obj.begins_with("person:"): return [obj]
	var parts := Obj.parts_of(scene, obj); return parts if parts.size() else [obj]

## reachGrip({anchor, side, reach = 20, hold = 22, release = 12, elbow, fingers = "grip", define, orient = true}): the hand goes to the anchor
## (defined elsewhere, or by `define`) over `reach` frames with the fingers closing, holds, and lets go. Adds a fit of the fingertips on the
## anchor (on a body it also turns the hand into a grip) and a contact check. A take that ends during the release holds the grip to its end.
static func reach_grip(ctx: Dictionary) -> Dictionary:
	var args: Dictionary = ctx.args; var state: Dictionary = ctx.state; var k: String = str(args.get("side")); var f0: int = ctx.f0; var sk: Sk = ctx.sk
	if k != "l" and k != "r": return Book.refuse(ctx.tag, "args.side must be \"l\" or \"r\", got %s" % JS.got(args, "side"))
	if not args.get("anchor") is String or args.anchor.ends_with("_l") or args.anchor.ends_with("_r"): return Book.refuse(ctx.tag, "args.anchor must name an anchor (not ending in _l/_r)")
	var name: String = args.anchor; var reach := or_num(args, "reach", 20); var hold := or_num(args, "hold", 22); var release := or_num(args, "release", 12)
	# an anchor that takes a grasp closes the hand to that grasp's fingers
	var target: Variant = args.define if args.get("define") != null else ctx.get("anchors", {}).get(name); var grasp: String = str(target.grasp) if target is Dictionary and target.get("grasp") != null else ""
	var preset: String = args.fingers if args.get("fingers") != null else Vocab.GRASP_FINGERS.get(grasp, "grip")
	var w := "w_%s_%s" % [name, k]; var fg := "fingers_" + k; var armw := "armw_" + k; var el := "elbow_" + k; var was_fk := not or_num(state, armw, 0.0) > 0.5
	# a take that ends before the hand lets go cuts the hold or the release: the grip holds to the last frame
	var last: int = ctx.frames - 1; var cut := f0 + reach <= last and f0 + reach + hold + release > last; var held := minf(reach + hold, last - f0)
	for c: Array in [[w, 0.0], [fg, {preset: 0.0}], [armw, 0.0]]: if not state.has(c[0]): state[c[0]] = c[1]
	# the head looks at what the hand goes for unless the keys already move it; read before the keys move state
	var end := reach + hold + release; var rc := ctx.duplicate(); rc.until = f0 + reach
	var look: Variant = null if Human.head_keyed(ctx["keys"], f0, f0 + end) else Human.gaze_at(rc, target, state)
	var head := {"head_yaw": or_num(state, "head_yaw", 0.0), "head_pitch": or_num(state, "head_pitch", 0.0)} if look != null else {}
	var b := Book.Book.new(state, f0); var held_ch := [w, fg, armw, el] + (["head_yaw", "head_pitch"] if look != null else [])
	b.hold(0, held_ch)
	# the transport's early-peaked bell; on a thing the open hand clears, the fingers stay open to CLOSE of the reach, then close
	var w0: float = state[w]; var a0: float = state[armw]
	if Human.early_transport(rc, target): for t: Array in Human.transport_keys(reach): b.at(t[0], {w: w0 + (1.0 - w0) * t[1], armw: a0 + (1.0 - a0) * t[2]})
	var close := JS.round_i(Human.CLOSE * reach)
	if close > 0 and close < reach and Human.holds_open(rc, target, state): b.hold(close, [fg])
	if look != null: b.at(maxi(1, JS.round_i(Human.GAZE * reach)), look)
	var on := {w: 1.0, fg: state[fg].merged({preset: 1.0}, true), armw: 1.0}
	if args.get("elbow"): on[el] = args.elbow
	b.at(reach, on); b.hold(held, held_ch)
	# an arm the spec's own keys take by IK again just after the release keeps its IK weight through it, or it would fall and rise again
	var end_f := f0 + end; var retaken: bool = ctx["keys"].any(func(key: Dictionary) -> bool: return str(key.get("src", "")).begins_with("keys[") and key.f > end_f - release and key.f <= end_f + RETAKE and or_num(key.set, armw, 0.0) > 0.5)
	# a support hold lets go before the arm falls: letgo_<anchor>_<k> moves its anchor off the face while the weights stay on, then they fall
	var let_go := "letgo_%s_%s" % [name, k] if grasp == "support" and not cut and not retaken and not _on_ground(ctx, str(target.get("object", "")), end_f) else ""; var fin := end
	if let_go != "":
		var off := maxi(1, JS.round_i(LETGO_OFF * release)); var keep := mini(off, JS.round_i(LETGO_HOLD * release)); fin = minf(held + keep + maxi(JS.round_i(LETGO_FALL * release), LETGO_FMIN), last - f0)
		b.at(held, {let_go: 0.0}); b.at(held + minf(off, fin - held), {let_go: 1.0})
		if keep > 0 and held + keep < fin: b.hold(held + keep, [w, armw])
	if not cut:
		var done := {w: 0.0, fg: state[fg].merged({preset: 0.0}, true)}
		if was_fk and not retaken: done[armw] = 0.0
		done.merge(head, true)
		if let_go != "": done[let_go] = 1.0
		b.at(fin, done)
	# back on the face for the next reach onto it
	if let_go != "" and f0 + fin + 1 <= last: b.at(fin + 1, {let_go: 0.0})
	# the fingers' prop is <anchor>Grip unless the spec has a prop of that name of its own. A grasp that presses a face puts the palm's own point
	# on it, off the knuckles; every other grasp holds at the finger middles
	var side := "Left" if k == "l" else "Right"; var grip: Dictionary
	if grasp in Vocab.PALM_GRASPS: var pp := L.palm_point(sk, side, grasp); grip = {"hand": k, "origin": [side + "HandIndex1", side + "HandMiddle1"], "points": {"fingers": V.of(pp)}}
	else:
		var gp: Array = Vocab.GRASP_POINTS.get(grasp, [0.0, 0.0, 0.0]).duplicate()
		if k == "r" and grasp != "": gp[2] = -gp[2]
		grip = {"hand": k, "origin": [side + "HandIndex2", side + "HandMiddle2"], "points": {"fingers": gp}}
	var prop := _free_name(ctx.get("props", {}), name + "Grip", k, grip); var fit := {"side": k, "anchor": name, "effector": {"prop": prop, "point": "fingers"}}
	if args.get("orient") is bool and not args.orient: fit.orient = false
	# the hand may touch what it grips: an object, or the other person whose joint the anchor is on
	var kind: Variant = target.get("kind") if target is Dictionary else null; var obj := str(target.object) if kind == "object" and target.get("object") else "person:" + str(target.get("person")) if kind == "person" else ""
	var out := {"keys": b.keys, "end": last if cut else int(f0 + end), "anchors": {name: args.define} if args.get("define") else {}, "props": {prop: grip}, "fits": [fit],
		# a let-go moves the hand off on purpose with the weight still on: its contact is the hold's frames
		"checks": {"contacts": [{"name": "fingers on " + name, "point": "prop:%s.fingers" % prop, "target": "anchor:" + name, "tol": 0.04, "when": [f0 + reach, f0 + held] if let_go != "" else w}],
			"allow": _touchable(ctx.scene, obj).map(func(object: String) -> Dictionary: return {"part": "hand", "object": object, "depth": 0.04})}}
	if cut: out.cut = "%s cut at f%d (hold to the end)" % ["hold" if held < reach + hold else "release", last]
	if let_go != "": out.channels = [let_go]
	return out
