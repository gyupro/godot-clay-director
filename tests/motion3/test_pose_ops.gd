extends "res://tests/motion3/lib.gd"
## Whole-pose actions (posing/pose_ops.gd) against CozyClay 3.3.10's own (ref_pose_ops.mjs): flip, copy and paste between two bodies with every option, back to
## T-pose, with and without the bones held that no key stores. Then what is ours: fingers, stretched limbs, bodies with another rest, other names or a bone
## above the hips, and that a flipped pose can be keyed.   License: AGPL-3.0-or-later (godot_clay).
const PoseRig := preload("res://addons/godot_clay/motion3/posing/pose_rig.gd")
const Ops := preload("res://addons/godot_clay/motion3/posing/pose_ops.gd")
const Ik := preload("res://addons/godot_clay/motion3/posing/ik.gd")
const Keys := preload("res://addons/godot_clay/motion3/posing/ik_keys.gd")
const POS := 1e-4                # m
const TURN := 0.01               # degrees
const HELD := ["Spine2", "LeftToeBase", "RightToeBase"]
var names := {}; var at := {}; var rng := RandomNumberGenerator.new()

## The angle between two turns (degrees), from the chord: exact also for the smallest.
static func apart(q: Quaternion, w: Quaternion) -> float:
	var a := Vector4(q.x - w.x, q.y - w.y, q.z - w.z, q.w - w.w).length(); var b := Vector4(q.x + w.x, q.y + w.y, q.z + w.z, q.w + w.w).length(); return rad_to_deg(4.0 * asin(minf(1.0, minf(a, b) / 2.0)))
static func quat(a: Array, i := 0) -> Quaternion: return Quaternion(a[i], a[i + 1], a[i + 2], a[i + 3]).normalized()
static func cm(a: Array, i := 0) -> Vector3: return Vector3(a[i], a[i + 1], a[i + 2]) * 0.01
func pose(rig: PoseRig, model: String, s: Dictionary) -> void: for i in names[model].size(): rig.quat[at[model][i]] = quat(s.q, i * 4); rig.pos[at[model][i]] = cm(s.p, i * 3)
func held(rig: PoseRig) -> Array: return HELD.map(func(n: String) -> int: return rig.find(n))

func bones(group: String, what: String, rig: PoseRig, want: Array) -> void:
	for b: Dictionary in want: var i := rig.names.find(b.n); seen(group, "p", rig.pos[i].distance_to(cm(b.p)), POS, "%s %s" % [what, b.n]); seen(group, "r", apart(rig.quat[i], quat(b.q)), TURN, "%s %s" % [what, b.n])
## Two poses of like bodies; bones {of the first: of the second} when they are not the same ones.
func like(group: String, what: String, rig: PoseRig, was: Array, pos := 1e-6, turn := 1e-3, skip := []) -> void:
	for i in rig.names.size(): if not i in skip: seen(group, "p", rig.pos[i].distance_to(was[0][i]), pos, "%s %s" % [what, rig.names[i]]); seen(group, "r", apart(rig.quat[i], was[1][i]), turn, "%s %s" % [what, rig.names[i]])

func wild(rig: PoseRig, stretch := 0.0) -> void:
	for i in rig.names.size(): rig.quat[i] = Quaternion(Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized(), rng.randf_range(-0.7, 0.7)) * rig.bind_quat[i]; rig.pos[i] = rig.bind_pos[i] + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * stretch
	var h := rig.find("Hips"); rig.pos[h] = rig.bind_pos[h] + Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 0.2), rng.randf_range(-1, 1))

## The same body under a bone "Root", in a skeleton that lies on its back (z up), and with the bones called otherwise.
static func lying(rig: PoseRig, call_it := func(n: String) -> String: return n) -> PoseRig:
	var out := PoseRig.new(); out.add("Root", -1, Vector3(0.1, 0.2, 0.3), Quaternion(Vector3.RIGHT, PI / 2))
	for i in rig.names.size(): out.add(call_it.call(rig.names[i]), rig.parent[i] + 1, rig.bind_pos[i], rig.bind_quat[i])
	return out
## The same body whose rest has its arms hanging 50 degrees lower.
static func a_pose(rig: PoseRig) -> PoseRig:
	var out := PoseRig.new(); for i in rig.names.size(): out.add(rig.names[i], rig.parent[i], rig.bind_pos[i], rig.bind_quat[i])
	for s: Array in [["LeftArm", -50.0], ["RightArm", 50.0]]: var i := out.find(s[0]); var over := out.rot(i) * out.quat[i].inverse(); out.bind_quat[i] = (over.inverse() * Quaternion(Vector3.BACK, deg_to_rad(s[1])) * over * out.bind_quat[i]).normalized()
	out.rest(); return out

func ours() -> void:
	for model: String in names:
		var rig: PoseRig = PoseRig.of_rig(model); var ik: Dictionary = Ik.resolve(rig); var bare := func(tag: String) -> String: return "%s %s" % [model.left(1), tag]
		for k in 12:
			wild(rig, 0.02 if k % 2 else 0.0); var was := rig.hold(); var side := rig.rot(rig.find("Hips")) * rig.bind_quat[rig.find("Hips")].inverse() * Vector3.RIGHT; var spots := range(rig.names.size()).map(func(i: int) -> Vector3: return rig.at(i)); var hips: Vector3 = spots[rig.find("Hips")]
			Ops.flip(rig); var most := 0.0
			for i in rig.names.size(): var t := rig.names.find(Ops.other(rig.names[i])); var p: Vector3 = spots[i if t < 0 else t]; most = maxf(most, rig.at(i).distance_to(p - side * 2.0 * (p - hips).dot(side)))
			seen("mirror image", "p", most, 0.012, bare.call("flipped, a bone from the mirror image of its twin")); Ops.flip(rig); like("two flips", bare.call("two flips"), rig, was)
			var clip := Ops.copy(rig); var held_pose := rig.hold(); wild(rig); var here := rig.pos[rig.find("Hips")]; Ops.paste(rig, clip); var h := rig.find("Hips")
			like("paste", bare.call("pasted"), rig, held_pose, 0.0, 0.0, [h]); seen("paste", "r", apart(rig.quat[h], held_pose[1][h]), 0.0, "hips turn"); seen("paste", "p", rig.pos[h].distance_to(Vector3(here.x, held_pose[0][h].y, here.z)), 1e-6, "the hips stay where they are, seen from above")
			wild(rig); Ops.paste(rig, clip, {"stay_in_place": false}); like("paste", bare.call("pasted where it was"), rig, held_pose, 1e-7, 0.0)
			Ops.paste(rig, clip, {"stay_in_place": false, "reversed": true}); var turned := rig.hold(); rig.restore(held_pose); Ops.flip(rig); like("paste", bare.call("pasted reversed is flipped"), rig, turned, 1e-6, 1e-4)
			# the same body under another roof: every action must turn its bones the same way
			for low: PoseRig in [lying(rig), lying(rig, func(n: String) -> String: return n.replace("Left", "left_").replace("Right", "right_") if not ("Arm" in n or "Leg" in n or "Hand" in n or "Foot" in n or "Shoulder" in n or "Toe" in n) else "mixamorig1:" + n)]:
				var put := func(from: Array) -> void: low.rest(); for i in rig.names.size(): low.pos[i + 1] = from[0][i]; low.quat[i + 1] = from[1][i]
				var check := func(what: String) -> void: for i in rig.names.size(): seen("a lying skeleton", "p", low.pos[i + 1].distance_to(rig.pos[i]), 3e-6, "%s %s" % [what, rig.names[i]]); seen("a lying skeleton", "r", apart(low.quat[i + 1], rig.quat[i]), 1e-3, "%s %s" % [what, rig.names[i]])
				rig.restore(was); put.call(was); Ops.flip(rig); Ops.flip(low); check.call("flipped")
				var other := Ops.copy(rig); var low_clip := Ops.copy(low); wild(rig); put.call(rig.hold()); for o: Dictionary in [{"face_as_now": true}, {"reversed": true}, {"stay_in_place": false, "face_as_now": true, "hold": [rig.find("Spine2")]}]:
					var of_low := o.duplicate(); if o.has("hold"): of_low.hold = [low.find("Spine2")]
					Ops.paste(rig, other, o); Ops.paste(low, low_clip, of_low); check.call("pasted %s" % o)
			# keyed with every track and played back over another pose: what was on screen
			rig.restore(was); for i in rig.names.size(): if i != h: rig.pos[i] = rig.bind_pos[i]
			var free := Ops.unkeyed(ik); Ops.flip(rig, free); var shown := rig.hold(); var layer := Keys.layer(); Keys.bake(ik, layer, 10, ik.chains.keys() + ik.joints.keys())
			for i in rig.names.size(): if not i in free: rig.quat[i] = rig.bind_quat[i]
			Keys.evaluate(ik, layer, 10.0); like("keyed", bare.call("keyed and played"), rig, shown, 1e-6, 1e-3)
		wild(rig, 0.02); Ops.t_pose(rig); like("T-pose", bare.call("T-pose is the rest"), rig, [rig.bind_pos, rig.bind_quat], 0.0, 0.0)
		var kept := rig.find("Spine2"); wild(rig); var q := rig.quat[kept]; Ops.t_pose(rig, [kept]); seen("T-pose", "r", apart(q, rig.quat[kept]), 0.0, "a held bone stays"); print("[m3 pose_ops] %s: no key stores %s" % [model, ", ".join(PackedStringArray(Ops.unkeyed(ik).map(func(i: int) -> String: return rig.names[i])))])
		# a body whose rest is an A-pose takes the pose, not the turns: its limbs point where the other's do
		var hung := a_pose(rig)
		for k in 8:
			wild(rig); Ops.paste(hung, Ops.copy(rig), {"stay_in_place": false})
			for b: Array in [["LeftArm", "LeftForeArm"], ["LeftForeArm", "LeftHand"], ["RightArm", "RightForeArm"], ["RightForeArm", "RightHand"], ["LeftUpLeg", "LeftLeg"], ["LeftHand", "LeftHandIndex1"], ["RightHandRing2", "RightHandRing3"]]:
				var way := func(r: PoseRig) -> Vector3: return (r.at(r.find(b[1])) - r.at(r.find(b[0]))).normalized()
				seen("an A-pose rest", "v", rad_to_deg((way.call(rig) as Vector3).angle_to(way.call(hung))), 0.1, bare.call("%s points elsewhere, in degrees" % b[0]))
	var rig: PoseRig = PoseRig.of_rig(); rig.add("LeftHolster", rig.find("Hips"), Vector3(0.15, 0, 0), Quaternion(Vector3.UP, 0.4)); wild(rig); var own := rig.quat[-1]; Ops.flip(rig); seen("ours", "r", apart(own, rig.quat[-1]), 0.0, "a holster without a twin keeps its turn")
	for w: Array in [["LeftArm", "RightArm"], ["mixamorig:RightHandThumb1", "mixamorig:LeftHandThumb1"], ["arm_l", "arm_r"], ["upper_arm.L", "upper_arm.R"], ["L.arm", "R.arm"], ["hand.R.001", "hand.L.001"], ["thigh_left", "thigh_right"], ["LEFT_LEG", "RIGHT_LEG"], ["Head", ""], ["Neck", ""], ["tail_01", ""]]: seen("ours", "v", 0.0 if Ops.other(w[0]) == w[1] else 1.0, 0.5, "%s: %s, want %s" % [w[0], Ops.other(w[0]), w[1]])
	var box := PoseRig.new(); box.add("lid", -1, Vector3.UP, Quaternion.IDENTITY); seen("ours", "v", 0.0 if not Ops.flip(box) and Ops.copy(box).is_empty() and not Ops.paste(box, Ops.copy(rig)) and not Ops.paste(rig, {}) else 1.0, 0.5, "a thing without hips is refused")

func _init() -> void:
	var d: Dictionary = load_json(arg("ref")); names = d.names; rng.seed = 5; var rigs := {}
	for model: String in names: var rig: PoseRig = PoseRig.of_rig(model); rigs[model] = rig; at[model] = names[model].map(func(n: String) -> int: return rig.names.find(n)); assert(not -1 in at[model])
	for r: Dictionary in d.rests: var rig: PoseRig = rigs[r.model]; wild(rig); Ops.t_pose(rig, held(rig) if r.skipHeld else []); bones("T-pose", r.model, rig, r.bones)
	for i in d.cases.size():
		var c: Dictionary = d.cases[i]; var a: PoseRig = rigs[c.from]; pose(a, c.from, c.a); var clip := Ops.copy(a); var b: PoseRig = rigs[c.to]; var hold: Array = held(b) if c.hold else []; var what := "%d %s to %s %s" % [i, c.from.left(1), c.to.left(1), c.opts]
		pose(b, c.to, c.b); Ops.paste(b, clip, {"reversed": c.opts.reversed, "stay_in_place": c.opts.stayInPlace, "face_as_now": c.opts.faceAsNow, "hold": hold}); bones("paste" if c.from == c.to else "paste on another", what, b, c.pasted)
		pose(b, c.to, c.b); Ops.flip(b, hold); bones("flip", "%d %s" % [i, c.to.left(1)], b, c.flipped)
	ours(); done("m3 pose_ops")
