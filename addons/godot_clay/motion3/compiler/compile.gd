extends RefCounted
## Motion spec -> baked frames: the same spec and scene give the same frames. Ported from CozyClay 3.3.10
## src/motion3/compiler/compile.js (AGPL-3.0-or-later). What cannot be compiled is said in Motion.error.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const O := preload("res://addons/godot_clay/motion3/compiler/overlap.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Idle := preload("res://addons/godot_clay/motion3/compiler/idle.gd")
const Steady := preload("res://addons/godot_clay/motion3/compiler/head_steady.gd")
const Lead := preload("res://addons/godot_clay/motion3/compiler/head_lead.gd")
const Auto := preload("res://addons/godot_clay/motion3/compiler/auto.gd")
const Walk := preload("res://addons/godot_clay/motion3/compiler/walk.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Anchors := preload("res://addons/godot_clay/motion3/compiler/anchors.gd")
const Grip := preload("res://addons/godot_clay/motion3/compiler/grip.gd")
const Socket := preload("res://addons/godot_clay/motion3/compiler/socket_grip.gd")
const Held := preload("res://addons/godot_clay/motion3/compiler/held.gd")
const Keys := preload("res://addons/godot_clay/motion3/object_keys.gd")
const Load := preload("res://addons/godot_clay/motion3/load.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const Fix := preload("res://addons/godot_clay/motion3/fix/index.gd")
const GripEase := preload("res://addons/godot_clay/motion3/fix/grip_ease.gd")
const SCHEMA := "cozyclay.motion-spec.v1"
const REACH_SLACK := 0.02          # how far past the straight arm a grasp fit's wrist target may end
const PASSES := 6
const LANDED := 1e-6               # a pass that misses by less moves nothing a later one would

## How much hand k is on a measured target at channels c: a fit of its own, or another hand's fit on a prop k holds (fix/self.js).
static func fit_weight(spec: Dictionary, c: Dictionary, k: String) -> float:
	var w := 0.0
	for fit: Dictionary in spec.get("fits", []):
		var a: Variant = spec.get("anchors", {}).get(fit.anchor)
		if fit.side == k or (a is Dictionary and a.get("kind") == "prop" and spec.get("props", {}).get(a.prop, {}).get("hand") == k): w = maxf(w, c.get("w_%s_%s" % [fit.anchor, fit.side], 0.0))
	return minf(1.0, w)

static func _effector(sk: Sk, s: Sk.State, diag: Dictionary, eff: Dictionary) -> Variant:
	return diag.get("props", {}).get(eff.prop, {}).get(eff.point) if eff.get("prop") else Carried.mean_of(s.P, sk, eff.get("joints", ["RightHandIndex2", "RightHandMiddle2"]))

## The anchors' weights among channels c by hand, in their order: [channel, the anchor's name, the channel of what a fit adds]. The names are read once a frame.
static func _weights_in(c: Dictionary) -> Dictionary:
	var out := {"l": [], "r": []}
	for ch: String in c: if ch.begins_with("w_") and Ch.is_weight(ch): var name := ch.substr(2, ch.length() - 4); out[ch.right(1)].append([ch, name, "fit" + ch.substr(1)])
	return out

## resolve_anchor, asked once a frame and hand for what no pass over the frame moves (`still`: the points of hand k so far): a point of the world, or one on a thing
## that nobody carries and that follows nobody. Its reach reads the shoulder, which stays where the trunk has it.
static func _point_of(m: Motion, name: String, s: Sk.State, diag: Dictionary, c: Dictionary, k: String, still: Dictionary) -> Vector3:
	if still.has(name): return still[name]
	var p := Anchors.resolve_anchor(m, name, s, diag, c, k); var known: Dictionary = m.cache.get_or_add("still", {})
	if not known.has(name): known[name] = _stands(m, m.spec.get("anchors", {}).get(name))
	if known[name]: still[name] = p
	return p
static func _stands(m: Motion, a: Variant) -> bool:
	if not a is Dictionary or a.get("kind") != "object" or a.get("grasp") == "support": return a is Dictionary and a.get("kind") == "world"
	return ([a.object] + Obj.parts_of(m.scene, a.object)).all(func(id: String) -> bool: var by := Obj.mover_of(m.spec, m.scene, id); var o: Variant = m.spec.get("objects", {}).get(by) if by != "" else null; return not (Carried.is_carried(o) or Carried.is_follow(o)))

## The wrist target of hand k: its world point mixed with its anchors (`on`: _weights_in of k) by weight, arcing around the torso between them.
static func _hand_target(m: Motion, c: Dictionary, f: int, k: String, s: Sk.State, diag: Dictionary, on: Array, still: Dictionary) -> Vector3:
	diag.frame = f
	var terms := []; var total := 0.0; var trans := 0.0
	for a: Array in on:
		var x: Variant = c[a[0]]; if not x > 1e-6: continue
		var p := _point_of(m, a[1], s, diag, c, k, still); terms.append([x, p + c.get(a[2], Vector3.ZERO)]); total += x
	if total > 1: for t: Array in terms: t[0] /= total
	total = minf(total, 1.0); var own: Variant = c.get("hand_" + k); var target: Vector3 = (own if own != null else s.P[m.sk.index["LeftHand" if k == "l" else "RightHand"]]) * (1.0 - total)
	for t: Array in terms: target += t[1] * t[0]; trans = maxf(trans, JS.smoothstep01(minf(1.0, minf(t[0], 1.0 - t[0]) * 3.0)))
	if not trans > 0: return target
	var a := s.P[m.sk.index.Spine]; var u := s.P[m.sk.index.Neck] - a; var q := a + u * clampf((target - a).dot(u) / u.dot(u), 0.0, 1.0); var r: float = m.spec.get("detourRadius", 0.25); var dv := target - q; var d := dv.length()
	if d < r: var fwd := M.ry(c.get("yaw", 0.0)) * Vector3(0, 0, 1); target += (q + M.norm((dv / d if d > 1e-6 else fwd) + fwd * 0.6) * r - target) * trans
	return target

## A plain wrist target inside the body goes out onto its skin, twice at most, by the arm's share on a plain target.
static func _keep_out(m: Motion, s: Sk.State, target: Vector3, free: float) -> Vector3:
	for i in 2:
		if not free > 1e-3: break
		var moved := Body.keep_out(m.keep_out.body, m.sk, s, target, Body.HAND_CLEAR, m.keep_out.skip)
		if moved == target: break
		target += (moved - target) * free
	return target

## The props whose points a pass that only places a wrist may read: those a fit, an anchor or a thing that follows one names (null: all).
static func _asked_props(m: Motion) -> Variant:
	if m.cache.has("asked_props"): return m.cache.asked_props
	var out: Variant = {}
	for fit: Dictionary in m.spec.get("fits", []): out[fit.get("effector", {}).get("prop")] = true
	for a: Variant in m.spec.get("anchors", {}).values(): if a is Dictionary: out[a.get("prop")] = true
	if m.spec.get("objects", {}).values().any(func(o: Variant) -> bool: return Carried.is_follow(o)): out = null
	m.cache.asked_props = out
	return out

## What pose.gd asks while frame f is solved. on: _weights_in(c); still: _point_of's for either hand; in_fit: a pass that only places a fit's wrist; lead: with the object keys, the fit's own hand aside.
static func _hooks(m: Motion, c: Dictionary, f: int, on: Dictionary, still: Dictionary, in_fit: bool, lead: bool, exact: Dictionary, fit_side := "") -> Dictionary:
	var h := {"soft_reach": m.soft_reach, "fold_free": in_fit, "exact": exact, "swivel": func(k: String) -> Variant: return m.swivel[k].get(f),
		"hand_target": func(k: String, s: Sk.State, diag: Dictionary) -> Vector3: return _hand_target(m, c, f, k, s, diag, on[k], still[k]),
		"after_arm": func(k: String, s: Sk.State, diag: Dictionary) -> void: Anchors.measure_props(m, k, s, diag, _asked_props(m) if in_fit else null)}
	if lead and m.hold: h.hold = func(k: String, s: Sk.State) -> Variant: return null if k == fit_side else m.hold.lead(m, k, f, s, c)
	if in_fit: return h
	var free := func(k: String) -> float: return (1.0 - fit_weight(m.spec, c, k)) * clampf(c.get("armw_" + k, 0.0), 0.0, 1.0)
	h.push = func(k: String) -> Variant: return m.push[k].get(f)
	h.skin_push = func(k: String) -> Variant: return m.skin_push[k].get(f)
	h.fk_arm = func(k: String) -> Variant: return m.fk_arm[k].get(f)
	h.grip = func(k: String, s: Sk.State, diag: Dictionary) -> void: Grip.grip_hand(m, s, Pose.SIDES[k], k, c, f, diag)
	h.sag = func(k: String, s: Sk.State, target: Vector3) -> Variant: return Load.sag_of(m, k, f, s, target, free.call(k))
	if m.keep_out != null: h.keep_out = func(k: String, s: Sk.State, target: Vector3) -> Vector3: return _keep_out(m, s, target, free.call(k))
	if m.grasp:
		h.held_shapes = func(k: String, s: Sk.State) -> Variant: return Held.held_for(m, c, f, k, s)
		h.finger_weights = func(k: String) -> Variant: return Held.carry_fingers(m, c, f, k)
	return h

## The hips and ankle targets of frame f in 64 bits, where c0 still holds the baked ones.
static func _exact(m: Motion, c0: Dictionary, f: int) -> Dictionary:
	var out := {}; var idle: Variant = m.idle[f] if f < m.idle.size() else null
	for ch: String in ["root", "foot_l", "foot_r"]:
		if not c0.get(ch) is Vector3 or not m.baked.has(ch) or c0[ch] != Ch.vec_at(m.baked, ch, f): continue
		out[ch] = Ch.vec64_at(m.baked, ch, f)
		if idle != null and idle.has(ch): out[ch] = V.add(out[ch], V.of(idle[ch]))
	return out

## Whether what fit's effector and anchor read hangs on nothing but the trunk and its own arm. A person's joint, a point of the world or the head, and an
## object no other hand and no bone takes along.
static func _apart(m: Motion, fit: Dictionary) -> bool:
	var eff: Dictionary = fit.get("effector", {}); var a: Variant = m.spec.get("anchors", {}).get(fit.anchor); var own: Dictionary = m.spec.get("objects", {}); var props: Dictionary = m.spec.get("props", {}); var side: String = Pose.SIDES[fit.side]
	if not a is Dictionary or not a.get("kind") in ["world", "landmark", "person", "object"]: return false
	if eff.get("prop"):
		if props.get(eff.prop, {}).get("hand") != fit.side: return false
	elif not eff.get("joints", ["Right"]).all(func(j: String) -> bool: return j.begins_with(side)): return false
	if a.kind != "object": return true
	for id: Variant in [a.object] + Obj.parts_of(m.scene, a.object):
		var entry: Variant = own.get(Obj.mover_of(m.spec, m.scene, id)); if entry == null: continue
		if Carried.is_follow(entry) or Carried.is_carried(entry) and props.get(entry.prop, {}).get("hand") != fit.side: return false
	return true

## Whether the passes that place fit's wrist can leave the legs and the other arm out. What that arm picks for good when it is first asked (a socket, a rim, a
## face) it has to have picked: each of its anchors has been through a whole pass. Object keys plan the hands together, so with them nothing is left out.
static func _alone(m: Motion, c: Dictionary, fit: Dictionary, on: Dictionary) -> bool:
	if m.hold: return false
	var apart: Dictionary = m.cache.get_or_add("fits_apart", {}); var id := "%s|%s|%s" % [fit.anchor, fit.side, fit.get("effector")]
	if not apart.has(id): apart[id] = _apart(m, fit)
	if not apart[id]: return false
	var met: Dictionary = m.cache.get_or_add("anchors_met", {}); return on["l" if fit.side == "r" else "r"].all(func(w: Array) -> bool: return not c[w[0]] > 1e-6 or met.has(w[0]))

## One frame {s, diag, c} with every active fit solved in the spec's order; lead false leaves the object keys out.
static func solve_frame(m: Motion, c0: Dictionary, f: int, lead := true) -> Dictionary:
	var c := Idle.with_idle(c0, m.idle, f); var sk := m.sk; var exact := _exact(m, c0, f)
	for k: String in ["l", "r"]: if m.busy.get(k) != null: c["hangoff_" + k] = m.busy[k][f]
	var on := _weights_in(c); var still := {"l": {}, "r": {}}
	for fit: Dictionary in m.spec.get("fits", []):
		var ch := "w_%s_%s" % [fit.anchor, fit.side]; var at := "fit_%s_%s" % [fit.anchor, fit.side]
		if not c.get(ch, 0.0) > 1e-4: continue
		var full := c.duplicate(); full["armw_" + fit.side] = 1.0
		for w: Array in on[fit.side]: full[w[0]] = 0.0
		full[ch] = 1.0; var alone := _alone(m, full, fit, on)
		if alone: full.erase("foot_l"); full.erase("foot_r")
		var hooks := _hooks(m, full, f, on, still, true, lead, exact, fit.side); hooks.kept = {"side": fit.side}
		if alone: hooks.arm_order = [fit.side]
		# each pass adds what the effector still misses; a grasp fit wound past the straight arm aims at the anchor by its best pass instead
		var corr := Vector3.ZERO; var best := INF; var hand := Vector3.ZERO; var far := Vector3.ZERO; var grasp := Socket.grasp_anchor(m.spec, fit.anchor); var side: String = Pose.SIDES[fit.side]
		for i in PASSES:
			full[at] = corr
			var out := Pose.pose(sk, full, hooks); var eff: Variant = _effector(sk, out.s, out.diag, fit.get("effector", {}))
			var goal := _point_of(m, fit.anchor, out.s, out.diag, full, fit.side, still[fit.side]) + Carried.opt_vec(fit, "offset")
			if eff == null or m.error != "": break
			var miss: Vector3 = goal - eff
			if miss.length() < best: best = miss.length(); hand = out.s.P[sk.index[side + "Hand"]] - eff
			far = goal - out.s.P[sk.index[side + "Arm"]]; corr += miss
			if miss.length() < LANDED: break
		if grasp and best < INF and (far + corr).length() > Anchors.arm_reach(sk, fit.side) + REACH_SLACK: corr = hand
		c[at] = corr
	var out := Pose.pose(sk, c, _hooks(m, c, f, on, still, false, lead, exact))
	if m.error == "" and m.hold == null: var met: Dictionary = m.cache.get_or_add("anchors_met", {}); for k: String in on: for w: Array in on[k]: if c[w[0]] > 1e-6: met[w[0]] = true
	out.diag.frame = f; out.c = c
	return out

## Bakes `keys` anew: the channels, the layers over them and what is read off them.
static func rebake(m: Motion, keys: Array) -> void:
	m.keys = keys; m.bake = {}; var n := m.frame_count
	var label: Variant = m.spec.get("label"); var flow := Ch.flow_options(m.spec.get("flow"), JS.text(label) if label != null else "", O.hand_busy(m.spec)); m.baked = Ch.bake_channels(keys, n, flow)
	Steady.steady_head(m.baked, keys, n); Lead.lead_head(m.baked, keys, n, flow.head_lead)
	m.busy = Idle.busy_hands(m.baked, m.spec, n, m.fps)
	m.auto = Auto.auto_layer(m.baked, keys, n, m.fps, {"spec": m.spec, "sk": m.sk, "scene": m.scene, "busy": m.busy, "objects_at": func(f: int) -> Dictionary: return Obj.objects_at(m, f)})
	m.idle = Idle.idle_layer(m.baked, m.spec, m.sk, n)

## Solves the given frames inside the window, again when they were solved before; stops at the first thing that cannot be compiled.
static func solve(m: Motion, frames: Array) -> void:
	for f: int in frames:
		if f < m.f0 or f >= m.f0 + m.frames.size(): continue
		m.frames[f - m.f0] = solve_frame(m, Ch.channels_at(m.baked, f), f)
		if m.error != "": return

static func all_frames(m: Motion) -> Array: return range(m.f0, m.f0 + m.frames.size())

## Compiles spec for skeleton sk in scene (scene.gd). opts: window [a, b] (only those frames), keys (in place of the walks' expansion),
## fixes false (no auto-fixes), self_repair false.
static func compile_motion(spec: Dictionary, sk: Sk, scene: Dictionary, opts := {}) -> Motion:
	var m := Motion.new(); m.spec = spec; m.sk = sk; m.scene = scene; m.fps = spec.get("fps", 30); var frames: Variant = spec.get("frames")
	if spec.get("schema") != SCHEMA: m.fail("schema must be " + SCHEMA); return m
	if not JS.is_num(frames) or JS.round_i(frames) < 1 or JS.round_i(frames) > 20000: m.fail("frames must be 1..20000"); return m
	m.frame_count = JS.round_i(frames); var fix := Fix.fix_options(spec.get("fix")); m.grasp = fix.grasp; m.soft_reach = fix.reach; m.keep_out = Body.wrist_body(sk) if fix.self else null
	var window: Array = opts.get("window", [0, m.frame_count - 1]); m.f0 = maxi(0, window[0]); m.frames.resize(maxi(0, mini(m.frame_count - 1, window[1]) - m.f0 + 1))
	m.hold = Keys.make(m)
	var refused := []; var keys: Array = opts.keys if opts.has("keys") else Walk.expand_generators(spec, sk, refused)
	if refused.size(): m.error = refused[0]; return m
	rebake(m, keys)
	solve(m, all_frames(m))
	var off: Variant = opts.get("fixes")
	if m.error != "" or (off is bool and not off): return m
	m.fixed = Fix.apply_fixes(m, fix, {"whole": not opts.has("window"), "repair": opts.get("self_repair", true)})
	# a retime maps the key frames only once it is done: the keyed frames of a carry again on the final map
	if m.hold and m.time_map != null: solve(m, all_frames(m))
	# ours, off by default: the fingers eased onto what they take
	var soft := GripEase.frames_of(spec.get("fix")); var eased: Variant = GripEase.apply(m, soft) if soft and m.error == "" else null
	if eased != null: m.fixed[GripEase.KEY] = eased
	return m
