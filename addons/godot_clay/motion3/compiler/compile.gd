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

## The wrist target of hand k: its world point mixed with its anchors by weight, arcing around the torso between them.
static func _hand_target(m: Motion, c: Dictionary, f: int, k: String, s: Sk.State, diag: Dictionary) -> Vector3:
	diag.frame = f
	var terms := []; var total := 0.0; var end := "_" + k; var trans := 0.0
	for ch: String in c:
		if not ch.begins_with("w_") or not ch.ends_with(end) or not Ch.is_weight(ch) or not c[ch] > 1e-6: continue
		var name := ch.substr(2, ch.length() - 4); var p := Anchors.resolve_anchor(m, name, s, diag, c, k); terms.append([c[ch], p + c.get("fit_%s_%s" % [name, k], Vector3.ZERO)]); total += c[ch]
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

## What pose.gd asks while frame f is solved. in_fit: a pass that only places a fit's wrist; lead: with the object keys, the fit's own hand aside.
static func _hooks(m: Motion, c: Dictionary, f: int, in_fit: bool, lead: bool, exact: Dictionary, fit_side := "") -> Dictionary:
	var h := {"soft_reach": m.soft_reach, "fold_free": in_fit, "exact": exact, "swivel": func(k: String) -> Variant: return m.swivel[k].get(f),
		"hand_target": func(k: String, s: Sk.State, diag: Dictionary) -> Vector3: return _hand_target(m, c, f, k, s, diag),
		"after_arm": func(k: String, s: Sk.State, diag: Dictionary) -> void: Anchors.measure_props(m, k, s, diag)}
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

## One frame {s, diag, c} with every active fit solved in the spec's order; lead false leaves the object keys out.
static func solve_frame(m: Motion, c0: Dictionary, f: int, lead := true) -> Dictionary:
	var c := Idle.with_idle(c0, m.idle, f); var sk := m.sk; var exact := _exact(m, c0, f)
	for k: String in ["l", "r"]: if m.busy.get(k) != null: c["hangoff_" + k] = m.busy[k][f]
	for fit: Dictionary in m.spec.get("fits", []):
		var ch := "w_%s_%s" % [fit.anchor, fit.side]; var at := "fit_%s_%s" % [fit.anchor, fit.side]
		if not c.get(ch, 0.0) > 1e-4: continue
		var full := c.duplicate(); full["armw_" + fit.side] = 1.0
		for w: String in full: if w.ends_with("_" + fit.side) and Ch.is_weight(w): full[w] = 0.0
		full[ch] = 1.0
		# each pass adds what the effector still misses; a grasp fit wound past the straight arm aims at the anchor by its best pass instead
		var corr := Vector3.ZERO; var best := INF; var hand := Vector3.ZERO; var far := Vector3.ZERO; var grasp := Socket.grasp_anchor(m.spec, fit.anchor); var side: String = Pose.SIDES[fit.side]
		for i in PASSES:
			full[at] = corr
			var out := Pose.pose(sk, full, _hooks(m, full, f, true, lead, exact, fit.side)); var eff: Variant = _effector(sk, out.s, out.diag, fit.get("effector", {}))
			var goal := Anchors.resolve_anchor(m, fit.anchor, out.s, out.diag, full, fit.side) + Carried.opt_vec(fit, "offset")
			if eff == null or m.error != "": break
			var miss: Vector3 = goal - eff
			if miss.length() < best: best = miss.length(); hand = out.s.P[sk.index[side + "Hand"]] - eff
			far = goal - out.s.P[sk.index[side + "Arm"]]; corr += miss
			if miss.length() < LANDED: break
		if grasp and best < INF and (far + corr).length() > Anchors.arm_reach(sk, fit.side) + REACH_SLACK: corr = hand
		c[at] = corr
	var out := Pose.pose(sk, c, _hooks(m, c, f, false, lead, exact))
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
