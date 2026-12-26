extends SceneTree
## native/clay_rs/src/touch.rs against the scripts it stands for (body.gd, fix/self.gd, qa/), each function on many random poses and boxes, bit for bit.
## License: AGPL-3.0-or-later (godot_clay).   godot --headless --path . -s res://tests/motion3/test_native_touch.gd -- [poses]
const Native := preload("res://addons/godot_clay/native/native.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const T := preload("res://tests/motion3/test_native.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const Self := preload("res://addons/godot_clay/motion3/fix/self.gd")
const Finger := preload("res://addons/godot_clay/motion3/qa/finger_checks.gd")
const Collide := preload("res://addons/godot_clay/motion3/qa/finger_collide.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Hits := preload("res://addons/godot_clay/motion3/fix/self_hits.gd")
const Foot := preload("res://addons/godot_clay/motion3/qa/foot_checks.gd")
const Floor := preload("res://addons/godot_clay/motion3/qa/floor.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Support := preload("res://addons/godot_clay/motion3/qa/support.gd")
const Relaxed := preload("res://addons/godot_clay/motion3/qa/relaxed.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
var r := RandomNumberGenerator.new()
var bad := {}; var seen := {}; var firsts := {}

func _initialize() -> void:
	if Native.core() == null: print("[touch] no library: bash native/build.sh"); quit(1); return
	var args := OS.get_cmdline_user_args(); var poses := int(args[0]) if args.size() else 120; r.seed = 11
	for model: String in ["x-bot-tpose", "y-bot-tpose"]:
		var sk := Rigs.skeleton_for(model); var body := Body.body_for(sk); var m := Motion.new(); m.sk = sk; m.fps = 24.0
		for i in poses: m.frames.append(_frame(sk, i))
		var raw := PackedByteArray(range(256)); _same("body in metres", func() -> Variant: return Body._decode(Marshalls.raw_to_base64(raw)))
		for g in body.grids: for spacing: float in [Floor.SPACING, Floor.COARSE]: _same("points on the skin", func() -> Variant: return Floor._on_skin(g, body.step, spacing))
		for side: String in ["Left", "Right"]: _same("points on a foot", func() -> Variant: sk.cache.erase("foot_skin" + side); return Foot._foot_skin(sk, side))
		var four := ["LeftLeg", "LeftFoot", "RightLeg", "RightFoot", "LeftHand", "LeftHandMiddle3", "RightHand", "RightHandMiddle3", "LeftArm", "LeftForeArm", "Head", "Neck"]
		_same("take measures", func() -> Variant: return [G.seg_dists(sk, m.frames, four), G.angles(sk, m.frames, four), G.bends(sk, m.frames, ["LeftUpLeg", "LeftLeg", "LeftFoot"])])
		_same("general checks", func() -> Variant: m.scene = {"objects": {}, "groups": {}}; m.bake = {}; return Checks.general_checks(m, {}))
		for i in poses: for k: String in ["l", "r"]: _same("arm_hit", func() -> Variant: return Hits.arm_hit(m, body, i, k, {}))
		for i in poses: _pose(m, sk, body, i)
		_same("finger_checks", func() -> Variant: return Finger.finger_checks(m))
		for k: String in ["l", "r"]: _same("elbow plan", func() -> Variant: return Self._plan(m, body, k))
		m.scene = {"objects": _things(), "groups": {}}; m.bake = {}
		for x: String in m.scene.objects: _same("relaxed support", func() -> Variant: return [Relaxed._read_support(m, {"object": x}), Relaxed._read_support(m, {"object": x, "part": "hand_l", "tol": 0.3})])
	for name: String in seen: print("[touch] %s %-18s %6d compared, %d of them unlike the first%s" % ["FAIL" if bad.has(name) else "ok  ", name, seen[name][0], seen[name][1], "   %d differ, first %s" % [bad[name].size(), bad[name][0]] if bad.has(name) else ""])
	print("[touch] DONE fails=%d" % bad.size()); Native._core = null; quit(1 if bad.size() else 0)

## A pose with every joint turned at random, the arms and fingers most, near the floor.
func _frame(sk: Sk, i: int) -> Dictionary:
	var s := sk.rest_state(); var wild: float = [0.15, 0.5, 1.0][i % 3]
	for b in sk.names.size():
		var n := sk.names[b]; var most := 0.9 if n.contains("Hand") else 2.2 if n.contains("Arm") else 0.5
		sk.rotate_subtree(s, b, s.P[b], Basis(Vector3(r.randfn(), r.randfn(), r.randfn()).normalized(), r.randfn() * most * wild))
	var by := Vector3(r.randf() - 0.5, [0.0, -0.3, -0.9][i % 3] + r.randf() * 0.1, r.randf() - 0.5); var p := s.P
	for j in p.size(): p[j] += by
	s.P = p; return {"s": s, "c": {"armw_l": r.randf(), "armw_r": 1.0}, "diag": {}}
func _things() -> Dictionary:
	var out := {}
	for i in 14:
		var turn := Basis(Vector3.UP, r.randf() * 6.0) if i % 2 else Basis(Vector3(r.randfn(), r.randfn(), r.randfn()).normalized(), r.randf() * 6.0)
		out["b%d" % i] = {"pos": Vector3(r.randf() * 2.0 - 1.0, r.randf() * 1.4 - 0.4, r.randf() * 2.0 - 1.0), "R": turn, "half": Vector3(r.randf(), r.randf(), r.randf()) * 0.4 + Vector3.ONE * 0.01}
	return out

func _pose(m: Motion, sk: Sk, body: Body.Body, i: int) -> void:
	var s: Sk.State = m.frames[i].s; var x := sk.index; var at := s.P[r.randi() % s.P.size()] + Vector3(r.randfn(), r.randfn(), r.randfn()) * 0.05; var skip: Dictionary = [{}, body.skip[x.LeftHand], Body.wrist_body(sk).skip][i % 3]
	_same("body_distance", func() -> Variant: return Body.body_distance(body, s, at, skip), s)
	_same("body_normal", func() -> Variant: return Body.body_normal(body, s, at, skip), s)
	_same("keep_out", func() -> Variant: return Body.keep_out(body, sk, s, at, Body.HAND_CLEAR, skip), s)
	for b: int in body.radii:
		_same("limb_depth", func() -> Variant: return Body.limb_depth(body, sk, s, b), s)
		var end := Body.axis_end(sk, b); if end < 0: continue
		var a := V.add(V.of(s.P[b]), [r.randfn() * 0.03, r.randfn() * 0.03, r.randfn() * 0.03]); var c := V.of(s.P[end])
		_same("segment_depth", func() -> Variant: return [Body.segment_depth(body, sk, s, b, V.to(a), V.to(c)), Body.segment_depth64(body, sk, s, b, a, c)], s)
	m.scene = {"objects": _things() if i % 4 else {}, "groups": {}}; m.bake = {}; var issues := []; var push := func(kind: String, what: String, f: int, v: float, l: float) -> void: issues.append([kind, what, f, v, l])
	for k: String in ["l", "r"]: m.swivel[k] = {i: r.randf() * 40.0 - 20.0} if i % 2 else {}; _same("elbow costs", func() -> Variant: return Self._costs(m, body, k, i), s)
	_same("skin_carries", func() -> Variant: return Support.skin_carries(m, i))
	_same("floor_depths", func() -> Variant: return [Floor.floor_depths(sk, s), Floor.floor_parts(sk, s, 0.01)])
	_same("ground_sole", func() -> Variant: m.bake.erase("soles"); return [Ground.ground_sole(m, i, "Left"), Ground.ground_sole(m, i, "Right")])
	var limits := Checks.limits_of({}); var allow: Variant = [{"part": "hand_l", "object": "b*", "depth": 0.03}, {"part": "foot", "object": "b2", "depth": 0.002}] if i % 3 else null
	_same("world_checks", func() -> Variant: issues.clear(); Checks.world_checks(sk, m.frames[i], i, Ground.spheres(m, i), limits, allow, push); return issues.duplicate(true))
	for b: Dictionary in Ground.spheres(m, i): _same("foot_depths", func() -> Variant: return Foot.foot_depths(Foot.foot_probes(sk, s, "Left"), b.box))

func _same(name: String, make: Callable, s: Sk.State = null) -> void:
	Native.on = false; if s: Body.forget_centres(s)
	var a: Variant = make.call(); Native.on = true; if s: Body.forget_centres(s)
	var b: Variant = make.call(); var n: Array = seen.get_or_add(name, [0, 0]); n[0] += 1; if str(a) != firsts.get_or_add(name, str(a)): n[1] += 1
	var off := [0.0, "", 0]; T._differ(a, b, "", off); if off[2]: bad[name] = bad.get(name, []) + [off]
