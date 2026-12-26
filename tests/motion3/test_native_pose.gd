extends SceneTree
## native/clay_rs/src/pose.rs, arm.rs and limb.rs against the scripts on random bodies: a whole pose with its hooks, the elbow's search, a hand that takes hold,
## a socket's grasp. The same to the last bit, and how long each takes.   License: AGPL-3.0-or-later (godot_clay).
##   godot --headless --path . -s res://tests/motion3/test_native_pose.gd -- [how many, 400]
const Native := preload("res://addons/godot_clay/native/native.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const AO := preload("res://addons/godot_clay/motion3/compiler/arm_orient.gd")
const Hold := preload("res://addons/godot_clay/motion3/compiler/hold.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Socket := preload("res://addons/godot_clay/motion3/compiler/socket_grip.gd")
const Close := preload("res://addons/godot_clay/motion3/compiler/finger_close.gd")
const Same := preload("res://tests/motion3/test_native.gd")
const TURNS := {"head_yaw": 60, "head_pitch": 30, "head_roll": 15, "spine_yaw": 30, "spine_pitch": 40, "spine_roll": 15, "chest_yaw": 30, "chest_pitch": 20, "yaw": 200, "pitch": 30, "roll": 20, "arm_rest": 40, "arm_hang": 1, "abend_l": 170, "abend_r": 100, "aswing_l": 60, "aswing_r": 60,
	"fyaw_l": 180, "fpitch_r": 60, "fpitch_l": 60, "wtwist_l": 100, "wflex_l": 80, "wtwist_r": 60, "hangoff_l": 1}
var r := RandomNumberGenerator.new()
var bad := {}
var took := {}

func _v(k := 1.0) -> Vector3: return Vector3(r.randfn(), r.randfn(), r.randfn()) * k
func _b() -> Basis: return M.axis_rot(_v(), r.randf_range(-180, 180))
func _w() -> float: return [0.0, 1.0, r.randf()][r.randi() % 3]

func _initialize() -> void:
	if Native.core() == null: print("[pose] no library: bash native/build.sh"); quit(1); return
	var args := OS.get_cmdline_user_args(); var n := int(args[0]) if args.size() else 400; r.seed = 11; var bare: Dictionary = Rigs.rig_of("x-bot-tpose").duplicate(true); var sks: Array[Sk] = [Rigs.new_skeleton("x-bot-tpose"), Rigs.new_skeleton("y-bot-tpose")]
	# a rig without fingers and toes: they are points on the hand and the foot
	bare.bones = bare.bones.filter(func(b: Dictionary) -> bool: return not ("Hand" in b.name and not b.name.ends_with("Hand")) and not "Toe" in b.name and not b.name.ends_with("_End")); var was: Array = Rigs.rig_of("x-bot-tpose").bones
	for b: Dictionary in bare.bones: if b.parent >= 0: var up: String = was[b.parent].name; b.parent = bare.bones.find_custom(func(o: Dictionary) -> bool: return o.name == up)
	var tip := func(j: String) -> Array: return was.filter(func(b: Dictionary) -> bool: return b.name == j)[0].worldPos
	bare.model = "bare"; bare.tips = {"Head": tip.call("HeadTop_End"), "LeftHand": tip.call("LeftHandMiddle4"), "RightHand": tip.call("RightHandMiddle4"), "LeftFoot": tip.call("LeftToe_End"), "RightFoot": tip.call("RightToe_End")}; sks.append(Sk.new(bare))
	for sk in sks: print("[pose] %s: %d joints, %d points, %s" % [sk.model, sk.names.size(), sk.markers, "compiled" if L.rig_of(sk) else "NOT COMPILED"]); if L.rig_of(sk) == null: bad["rig " + sk.model] = 1
	for i in n: _one(sks[i % 3], i)
	for k: String in took: print("[pose] %-10s %7.1f us in GDScript, %6.1f us compiled" % [k, took[k][0] / took[k][2], took[k][1] / took[k][2]])
	for k: String in bad: print("[pose] FAIL %s: %s" % [k, bad[k]])
	print("[pose] DONE fails=%d" % bad.size()); sks.clear(); Native._core = null; quit(1 if bad.size() else 0)

func _both(name: String, make: Callable) -> Variant:
	Native.on = false; var t0 := Time.get_ticks_usec(); var a: Variant = make.call(); var t1 := Time.get_ticks_usec(); Native.on = true; var b: Variant = make.call(); var t2 := Time.get_ticks_usec()
	var all: Array = took.get_or_add(name, [0.0, 0.0, 0]); all[0] += t1 - t0; all[1] += t2 - t1; all[2] += 1
	var off := [0.0, "", 0]; Same._differ(a, b, "", off); if off[2] and not bad.has(name): bad[name] = "%d values, most %s at %s" % [off[2], off[0], off[1]]
	return a

func _one(sk: Sk, i: int) -> void:
	sk.cache.steep_feet = i % 4 == 0; sk.cache.easy_arms = i % 5 == 0; var c := {}; var presets := L.FINGER_PRESETS.keys() + ["no_such"]
	for ch: String in TURNS: if r.randi() % 3: c[ch] = r.randf_range(-1, 1) * TURNS[ch] if r.randi() % 5 else int(r.randf_range(-1, 1) * TURNS[ch])
	if i % 7 == 0: c.pitch = r.randf_range(-180, 180)
	var hips: Vector3 = sk.rest_world_pos[sk.index.Hips]; c.root = hips + _v(0.1); var exact := {"root": V.of(c.root + _v(1e-9))}; var hooks := {"soft_reach": i % 2 == 0, "fold_free": i % 3 == 0, "exact": exact}
	for k: String in ["l", "r"]:
		c["armw_" + k] = _w(); var side: String = Pose.SIDES[k]
		if r.randi() % 6: c["foot_" + k] = sk.rest_world_pos[sk.index[side + "Foot"]] + _v(0.15); if r.randi() % 2: exact["foot_" + k] = V.of(c["foot_" + k])
		if r.randi() % 2: c["knee_" + k] = _v()
		if r.randi() % 2: c["elbow_" + k] = _v() if r.randi() % 3 else [0.1, -1, 0.5]
		var f := {}; for j in r.randi() % 4: f[presets[r.randi() % presets.size()]] = _w() if j else 1
		if r.randi() % 5: c["fingers_" + k] = f
	var reach := {"l": _v(0.35), "r": _v(0.35)}; var turn := {"l": r.randf_range(-40, 40) if r.randi() % 2 else 0.0, "r": null}; var lever := {"l": {"out": 5.0 * r.randf(), "bend": r.randi() % 20}, "r": null}; var palms := {}
	for k: String in reach: if r.randi() % 3 == 0: palms[k] = {"w": 1.0 - _w() * 0.5, "palm": {"pos": hips + _v(0.3), "R": _b()}, "comfort": r.randi() % 2 == 0, "pin": ["", "palm", "wrist"][r.randi() % 3], "pole": _v() if r.randi() % 2 else null}
	hooks.hand_target = func(k: String, s: Sk.State, _d: Dictionary) -> Variant: return s.P[sk.index[Pose.SIDES[k] + "Arm"]] + reach[k]
	hooks.fk_arm = func(k: String) -> Variant: return lever[k]
	hooks.swivel = func(k: String) -> Variant: return turn[k]
	var palm := func(s: Sk.State, k: String) -> Dictionary: return {"pos": s.P[sk.index[Pose.SIDES[k] + "HandMiddle2"]], "R": L.palm_axes(sk, s, Pose.SIDES[k])}
	hooks.hold = func(k: String, _s: Sk.State) -> Variant: return palms[k].merged({"measure": palm.bind(k)}) if palms.has(k) else null
	var plain := func(o: Dictionary) -> Array: return [o.s.P, o.s.R, o.diag]
	_both("bare pose", func() -> Array: return plain.call(Pose.pose(sk, c)))
	_both("pose", func() -> Array: return plain.call(Pose.pose(sk, c, hooks)))
	Native.on = false; var s: Sk.State = Pose.pose(sk, c, hooks).s; Native.on = true
	var k: String = ["l", "r"][i % 2]; var side: String = Pose.SIDES[k]; var now: Dictionary = palm.call(s, k); var w := s.P[sk.index[side + "Hand"]] + _v(0.1); var goal := _b(); var way := _v()
	for opts: Dictionary in [{}, {"margin": 0.15}, {"comfort": true, "w": r.randf()}, {"toward": _v()}]: _both("swivel", func() -> Dictionary: return AO.swivel(sk, s, side, V.rows(goal) if i % 2 else goal, V.of(w) if i % 2 else w, way, AO.ELBOW_REST, opts))
	_both("grasp", func() -> Dictionary: return Socket.easiest(sk, s, side, now.pos + _at(i, 0.05), now, now.R * M.axis_rot(_at(i + 1), 40.0), i % 3 != 0, i % 5 != 0))
	# something in the hand, or beside it: what the fingers close on
	var held := []; var mid := (s.P[sk.index[side + "HandMiddle1"]] + s.P[sk.index[side + "HandIndex1"]]) * 0.5 + (now.R as Basis).z * r.randf_range(-0.01, 0.06)
	for j in 1 + r.randi() % 3: var size := Vector3(r.randf_range(0.01, 0.05), r.randf_range(0.02, 0.2), r.randf_range(0.01, 0.05)); held.append({"half": size if j % 2 else Vector3.ONE * size.x, "R": _b(), "renderer": ["sphere", "cylinder", "box", null][(i + j) % 4]}); held[-1].pos = mid + _v(0.03 * j) - held[-1].R * Vector3(0, held[-1].half.y, 0)
	var hand: Variant = {"entries": held.slice(0, 1), "stops": held.slice(1), "weight": 1.0 - _w() * 0.5, "preset": c.get("fingers_" + k)}
	_both("close", func() -> Array: var t := s.copy(); return [Close.close_on_shape(sk, t, side, hand), t.P, t.R])
static func _at(i: int, k := 1.0) -> Vector3: return Vector3(sin(i * 1.7), cos(i * 2.3), sin(i * 3.1)) * k
