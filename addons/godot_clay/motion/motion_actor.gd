extends RefCounted
## addons/godot_clay/motion/motion_actor.gd — one figure's performance for one frame = a pure function of
## (cue sheet, clip library, frame number). License: AGPL-3.0-or-later (godot_clay).
##
## Layers, in this order (each one starts from what the one before left in the skeleton):
##   1 clips         library clips, retargeted to this skeleton, in an AnimationTree that is sought by frame
##                   (seek_request = seconds, advance(0)): an idle, a seated idle, the walk cycle locked to the planned
##                   footfalls, run cycles locked to the distance covered, `do` clips with their fades
##   2 lower body    motion_plan.gd: the root (position, facing), hip height, lean; the legs are solved onto the
##                   planned foot plants, so a standing foot does not move (hips come down if a leg cannot reach)
##   3 look          spine, neck and head turn toward the look target
##   4 reach         arms solved to world points, the palm laid on a surface
## The cue format, and the parts of this file that follow godot_cartoon project/acting/actor.gd (the author's own
## project): the classification of cues, look (eased from target to target with a little overshoot, the spine
## helping), reach layers (dur / hold / out / release / straight), eye_world(), sockets. That file drives a 23-bone
## cartoon rig through pose parameters; this one writes a humanoid skeleton (Mixamo's, or any that
## motion_retarget.bone_map() can name) bone by bone.
##
## Cues of one figure ("who": id or "all"):
##   lower body      move turn sit stand rise                         -> motion_plan.gd
##   { f, do: clip, dur? | until?, in?, out?, speed?, from?, amount?, legs?: "clip" | "plant" }
##   { f, look: target | [x, y, z] | null, dur?, head?, body? }
##   { f, reach: "L" | "R" | "both", to: target, dur?, hold?, out?, off?, contact?: "top" | "guard", straight? }
##   { f, reach: ..., release: true, dur? }

const Plan := preload("res://addons/godot_clay/motion/motion_plan.gd")
const Retarget := preload("res://addons/godot_clay/motion/motion_retarget.gd")
const IK := preload("res://addons/godot_clay/motion/motion_ik.gd")

const MOTION_KEYS := ["move", "turn", "sit", "stand", "rise"]
const DEF_POLE := Vector3(0.45, -0.55, -0.9)      # elbow: outward, down, back (x mirrored for the right arm)
const PALM_CLEAR := 0.022                         # palm centre above the surface it lies on (half a hand's thickness)
const INF := 1.0e9

var id := ""
var stage: RefCounted            # motion_stage.gd: targets, seats, surfaces, the other actors, the clip library
var figure: Node3D
var sk: Skeleton3D
var rigged := false
var fps := 24.0
var K := 1.0
var cfg := {}
var plan: Plan
var notes: PackedStringArray = []

var B := {}                      # profile bone name -> bone index
var map: BoneMap
var sk_in_fig := Transform3D.IDENTITY   # skeleton space -> figure space
var s := 1.0                     # metres per skeleton unit
var rest_g: Array[Transform3D] = []
var rest_q: Array[Quaternion] = []      # global rest rotations
var base_pose: Array[Transform3D] = []  # the pose the figure was handed over in (arms down)
var eye_h := 1.58
var leg := {}                    # side -> { a0, b0, c0, l1, l2 }
var arm := {}
var palm0 := {}                  # side -> wrist to palm centre, rest, skeleton space

var do_cues: Array = []
var look_cues: Array = []
var reach_cues := {"L": [], "R": []}
var layers: Array = []           # [{ kind, clip, cue }]: slot i of the tree
var player: AnimationPlayer
var tree: AnimationTree

var cur_f := -1
var st := {}
var fig_xf := Transform3D.IDENTITY
var dynamic := false             # this frame used a point that another figure owns: evaluate once more after them


static func _sg(side: String) -> float:
	return 1.0 if side == "L" else -1.0


static func _ease(u: float) -> float:
	var x := clampf(u, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null


func setup(p_id: String, p_figure: Node3D, p_cfg: Dictionary, sheet: Dictionary, p_stage: RefCounted) -> void:
	id = p_id
	figure = p_figure
	cfg = p_cfg
	stage = p_stage
	fps = stage.fps
	K = fps / 24.0
	sk = _find_skeleton(figure)
	var def := {"hipY": 0.93, "ankleY": 0.105, "footX": 0.091}
	if sk != null:
		map = Retarget.bone_map(sk)
		B = Retarget.indices(sk, map)
		rigged = true
		for need: String in ["Hips", "Spine", "Head", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
				"LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand"]:
			if not B.has(need):
				rigged = false
				notes.append("%s: the skeleton has no %s bone: only the root moves" % [id, need])
				break
	if rigged:
		var n: Node = sk
		sk_in_fig = Transform3D.IDENTITY
		while n != figure and n != null:
			sk_in_fig = (n as Node3D).transform * sk_in_fig
			n = n.get_parent()
		s = sk_in_fig.basis.get_scale().y
		for b in sk.get_bone_count():
			rest_g.append(sk.get_bone_global_rest(b))
			rest_q.append(sk.get_bone_global_rest(b).basis.get_rotation_quaternion())
			base_pose.append(sk.get_bone_pose(b))
		for side: String in ["L", "R"]:
			var nm := "Left" if side == "L" else "Right"
			leg[side] = _limb_rest(B[nm + "UpperLeg"], B[nm + "LowerLeg"], B[nm + "Foot"])
			arm[side] = _limb_rest(B[nm + "UpperArm"], B[nm + "LowerArm"], B[nm + "Hand"])
			var w0 := rest_g[B[nm + "Hand"]].origin
			var mid: Vector3 = rest_g[B[nm + "MiddleProximal"]].origin if B.has(nm + "MiddleProximal") else w0 + Vector3(_sg(side) * 0.1, 0, 0)
			palm0[side] = (mid - w0) * 0.6 + Vector3(0, -0.015, 0)
		var hip: Vector3 = sk_in_fig * leg.L.a0
		var ank: Vector3 = sk_in_fig * leg.L.c0
		def = {"hipY": hip.y, "ankleY": ank.y, "footX": absf(ank.x)}
		eye_h = (sk_in_fig * rest_g[B.Head].origin).y + 0.09 * s
	# cues
	var mcues: Array = []
	var clips: RefCounted = stage.clips
	for q0: Dictionary in sheet.get("cues", []):
		if not q0.has("who") or (str(q0.who) != id and str(q0.who) != "all"):
			continue
		var q := q0.duplicate()
		var is_motion := false
		for mk: String in MOTION_KEYS:
			if q.has(mk):
				is_motion = true
		if is_motion:
			if q.has("gait"):
				var gc: Variant = _clip(str(q.gait))
				if gc == null:
					notes.append("%s f%s: no clip '%s' for the gait: walking instead" % [id, str(q.f), str(q.gait)])
					q.erase("gait")
				else:
					q["gait"] = gc.name
					q["_gait_speed"] = float(gc.speed) * s
					_layer("gait", gc, {})
			mcues.append(q)
		elif q.has("reach"):
			for side: String in (["L", "R"] if str(q.reach) == "both" else [str(q.reach)]):
				reach_cues[side].append(q)
		elif q.has("do"):
			var c: Variant = _clip(str(q.do))
			if c == null:
				notes.append("%s f%s: no clip '%s' (bash tools/fetch_anims.sh, or see clips.json)" % [id, str(q.f), str(q.do)])
				continue
			q["_clip"] = c
			do_cues.append(q)
		elif q.has("look"):
			look_cues.append(q)
	do_cues.sort_custom(func(x, y): return float(x.f) < float(y.f))
	look_cues.sort_custom(func(x, y): return float(x.f) < float(y.f))
	for side: String in ["L", "R"]:
		reach_cues[side].sort_custom(func(x, y): return float(x.f) < float(y.f))
	look_cues.push_front({"f": -100000, "look": null})
	for i in do_cues.size():
		var q: Dictionary = do_cues[i]
		var c: Dictionary = q._clip
		var rate := float(q.get("speed", 1.0))
		q["_rate"] = rate
		q["_f0"] = float(q.f)
		var f1 := INF
		if q.has("until"):
			f1 = float(q.until)
		elif q.has("dur"):
			f1 = float(q.f) + float(q.dur)
		elif not c.loop:
			f1 = float(q.f) + round((float(c.length) - float(q.get("from", 0.0))) / rate * fps)
		elif i + 1 < do_cues.size():
			f1 = float(do_cues[i + 1].f) + float(do_cues[i + 1].get("in", 6 * K))
		q["_f1"] = f1
		q["_legs"] = str(q.get("legs", "clip" if c.root_motion or _feet_travel(c) > 0.08 else "plant"))
		if c.root_motion and f1 < INF:
			var root_anim: Animation = c.root
			var scale := s
			q["_traj"] = func(t: float) -> Transform3D:
				return Transform3D(Basis(root_anim.rotation_track_interpolate(1, t)), root_anim.position_track_interpolate(0, t) * scale)
			q["_len"] = float(c.length)
			q["dur"] = f1 - float(q.f)
			mcues.append(q)
		_layer("do", c, q)
	plan = Plan.new()
	plan.setup(def, cfg, mcues, sheet.get("seats", {}), stage.static_point, fps)
	for sg: Dictionary in plan.segs:                   # a root-motion clip starts when the planner lets it (one thing at a time)
		if sg.kind == "clip":
			for q: Dictionary in do_cues:
				if q.get("_traj") == sg.traj:
					q["_f1"] = float(q._f1) + float(sg.f0) - float(q._f0)
					q["_f0"] = float(sg.f0)
	if rigged:
		_build_tree()


func _limb_rest(a: int, b: int, c: int) -> Dictionary:
	var a0 := rest_g[a].origin
	var b0 := rest_g[b].origin
	var c0 := rest_g[c].origin
	return {"a": a, "b": b, "c": c, "a0": a0, "b0": b0, "c0": c0, "l1": a0.distance_to(b0), "l2": b0.distance_to(c0)}


func _clip(name: String) -> Variant:
	if not rigged or stage.clips == null:
		return null
	return stage.clips.clip(name, sk, map, str(sk.get_parent().get_path_to(sk)), "%s/%d" % [str(figure.get_meta("clay_figure", "rig")), sk.get_bone_count()])


# how far the feet wander in a clip that stays on the spot (skeleton units): decides who owns the legs by default
static func _feet_travel(c: Dictionary) -> float:
	var worst := 0.0
	for side: String in ["L", "R"]:
		var a: PackedVector3Array = c.feet[side]
		for p in a:
			worst = maxf(worst, Vector2(p.x - a[0].x, p.z - a[0].z).length())
			worst = maxf(worst, absf(p.y - a[0].y))
	return worst


func _layer(kind: String, c: Dictionary, cue: Dictionary) -> void:
	if kind != "do":
		for l: Dictionary in layers:
			if l.kind == kind and l.clip.name == c.name:
				return
	layers.append({"kind": kind, "clip": c, "cue": cue})


# ------------------------------------------------------------------ the clip layer: an AnimationTree sought by frame
func _build_tree() -> void:
	# slot order = blend order: base pose, idle, seated idle, walk cycle, gaits, then the `do` cues in time order
	var head: Array = []
	for pair: Array in [["idle", "idle"], ["sit", "sit_idle"], ["walk", "walk"]]:
		var nm: Variant = cfg.get(pair[1], pair[1])
		var c: Variant = _clip(str(nm)) if nm != null and str(nm) != "" else null
		if c != null:
			head.append({"kind": pair[0], "clip": c, "cue": {}})
	var gaits := layers.filter(func(l): return l.kind == "gait")
	var dos := layers.filter(func(l): return l.kind == "do")
	layers = head + gaits + dos
	var lib := AnimationLibrary.new()
	var base := Animation.new()
	base.length = 1.0
	for pb: String in B:
		var b: int = B[pb]
		var tr := base.add_track(Animation.TYPE_ROTATION_3D)
		base.track_set_path(tr, NodePath(str(sk.get_parent().get_path_to(sk)) + ":" + sk.get_bone_name(b)))
		base.rotation_track_insert_key(tr, 0.0, base_pose[b].basis.get_rotation_quaternion())
	lib.add_animation("_base", base)
	for l: Dictionary in layers:
		if not lib.has_animation(l.clip.name):
			lib.add_animation(l.clip.name, l.clip.anim)
	var parent := sk.get_parent()
	player = AnimationPlayer.new()
	player.name = "ClayMotionPlayer"
	parent.add_child(player)
	player.root_node = player.get_path_to(parent)
	player.add_animation_library("", lib)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var bt := AnimationNodeBlendTree.new()
	var last := ""
	for i in layers.size() + 1:
		var an := AnimationNodeAnimation.new()
		an.animation = "_base" if i == 0 else layers[i - 1].clip.name
		bt.add_node("a%d" % i, an)
		var ts := AnimationNodeTimeSeek.new()
		bt.add_node("s%d" % i, ts)
		bt.connect_node("s%d" % i, 0, "a%d" % i)
		if i == 0:
			last = "s0"
		else:
			bt.add_node("b%d" % i, AnimationNodeBlend2.new())
			bt.connect_node("b%d" % i, 0, last)
			bt.connect_node("b%d" % i, 1, "s%d" % i)
			last = "b%d" % i
	bt.connect_node("output", 0, last)
	tree = AnimationTree.new()
	tree.name = "ClayMotionTree"
	parent.add_child(tree)
	tree.root_node = tree.get_path_to(parent)
	tree.tree_root = bt
	tree.anim_player = tree.get_path_to(player)
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true


# seconds into a clip, wrapped or clamped
static func _clip_time(c: Dictionary, t: float) -> float:
	var n: float = c.length
	return fposmod(t, n) if c.loop else clampf(t, 0.0, n)


## Seeks every slot to this frame. Returns { hips: Vector3 (what the clips add to the hip position, skeleton space),
## legs: 0..1 (how much the clips own the legs) }.
func _mix(f: float) -> Dictionary:
	var hips := Vector3.ZERO
	var legs := 0.0
	var rest_hips := sk.get_bone_rest(B.Hips).origin
	tree.set("parameters/s0/seek_request", 0.0)
	for i in layers.size():
		var l: Dictionary = layers[i]
		var c: Dictionary = l.clip
		var w := 0.0
		var t := 0.0
		var own_hips := false
		var own_legs := false
		match l.kind:
			"idle":
				w = 1.0
				t = f / fps
			"sit":
				w = 1.0 - _ease(float(st.u) * 1.2) if st.seat != null else 0.0
				t = f / fps
			"walk":
				if st.walk != null:
					w = clampf(float(st.amp), 0.0, 1.0)
					var side: String = st.walk.side
					var t1: float = c.contact[side]
					var t0: float = c.contact["R" if side == "L" else "L"]
					if t1 <= t0:
						t1 += float(c.length)
					t = lerpf(t0, t1, float(st.walk.ph))
			"gait":
				if st.gait != null and st.gait.name == c.name:
					w = float(st.clip)
					t = float(st.gait.arc) / maxf(float(c.speed) * s, 0.05)
					own_hips = true
					own_legs = true
			"do":
				var q: Dictionary = l.cue
				var f0: float = q._f0
				var f1: float = q._f1
				if f >= f0 and f < f1:
					var d_in := maxf(float(q.get("in", 6 * K)), 1.0)
					var d_out := maxf(float(q.get("out", 8 * K)), 1.0)
					w = _ease((f - f0 + 1.0) / d_in) * (1.0 - _ease((f - (f1 - d_out)) / d_out)) * float(q.get("amount", 1.0))
					t = float(q.get("from", 0.0)) + (f - f0) / fps * float(q._rate)
					own_hips = true
					own_legs = q._legs == "clip"
		tree.set("parameters/b%d/blend_amount" % (i + 1), w)
		if w <= 0.0:
			continue
		t = _clip_time(c, t)
		tree.set("parameters/s%d/seek_request" % (i + 1), t)
		hips *= 1.0 - w                       # a later slot lies over the earlier ones
		legs *= 1.0 - w
		if own_hips:
			var pt: int = c.anim.find_track(NodePath(str(sk.get_parent().get_path_to(sk)) + ":" + sk.get_bone_name(B.Hips)), Animation.TYPE_POSITION_3D)
			if pt >= 0:
				hips += (c.anim.position_track_interpolate(pt, t) - rest_hips) * w
		if own_legs:
			legs += w
	tree.advance(0.0)
	return {"hips": hips, "legs": legs}


# ------------------------------------------------------------------ bones
func _gq(b: int) -> Quaternion:
	return sk.get_bone_global_pose(b).basis.get_rotation_quaternion()


func _parent_q(b: int) -> Quaternion:
	var p := sk.get_bone_parent(b)
	return _gq(p) if p >= 0 else Quaternion.IDENTITY


## sets a bone's rotation in skeleton space, `k` of the way from where it is
func _set_gq(b: int, q: Quaternion, k: float = 1.0) -> void:
	var local := (_parent_q(b).inverse() * q).normalized()
	if k < 1.0:
		local = sk.get_bone_pose_rotation(b).slerp(local, k)
	sk.set_bone_pose_rotation(b, local)


## turns a bone (and what hangs from it) by q in skeleton space
func _turn(b: int, q: Quaternion) -> void:
	_set_gq(b, q * _gq(b))


func _pos(b: int) -> Vector3:
	return sk.get_bone_global_pose(b).origin


# ------------------------------------------------------------------ points
func eye_world(f: float) -> Vector3:
	var x: Dictionary = st if f == float(cur_f) and not st.is_empty() else plan.state(f)
	return x.pos + Vector3(0, eye_h + float(x.hips_y) + float(x.bob), 0) + Plan._fwd(x.yaw) * (0.35 * float(x.lean))


## Feet, facing and eyes at frame f for the camera: { x, y, z, yaw, ex, ey, ez } (64-bit floats). Nothing is read from
## the scene: only the plan, so any frame may be asked in any order.
func subject(f: int) -> Dictionary:
	var x := plan.state(float(f))
	var p: Vector3 = x.pos
	var e := p + Vector3(0, eye_h + float(x.hips_y) + float(x.bob), 0) + Plan._fwd(x.yaw) * (0.35 * float(x.lean))
	return {"x": float(p.x), "y": float(p.y), "z": float(p.z), "yaw": float(x.yaw), "ex": float(e.x), "ey": float(e.y), "ez": float(e.z)}


## metres per second at frame f (central difference over the plan)
func velocity(f: int) -> Vector3:
	return (plan.state(float(f) + 0.5).pos - plan.state(float(f) - 0.5).pos) * fps


## world transform of a socket in the pose of the frame last evaluated:
## root hips chest head handL handR elbowL elbowR shoulderL shoulderR footL footR kneeL kneeR
func socket(name: String) -> Variant:
	if name == "root":
		return fig_xf
	if not rigged:
		return null
	var side := "Left" if name.ends_with("L") else "Right"
	var bone := ""
	match name:
		"hips", "pelvis":
			bone = "Hips"
		"chest":
			bone = "UpperChest" if B.has("UpperChest") else "Spine"
		"head":
			bone = "Head"
		"handL", "handR":
			bone = side + "Hand"
		"elbowL", "elbowR":
			bone = side + "LowerArm"
		"shoulderL", "shoulderR":
			bone = side + "UpperArm"
		"footL", "footR":
			bone = side + "Foot"
		"kneeL", "kneeR":
			bone = side + "LowerLeg"
	if bone == "" or not B.has(bone):
		return null
	return fig_xf * sk_in_fig * sk.get_bone_global_pose(B[bone])


## a named point in the world at the current frame: [x, y, z], a target, "<seat>.front", "surface:<name>",
## "<cast id>" (their eyes), "<cast id>.<socket>". null = unknown.
func _point(name: Variant) -> Variant:
	if name is Array and name.size() >= 3:
		return Vector3(name[0], name[1], name[2])
	if name is Vector3:
		return name
	if not (name is String):
		return null
	var nm: String = name
	var fixed: Variant = stage.fixed_point(nm)
	if fixed != null:
		return fixed
	var dot := nm.find(".")
	var who := nm if dot < 0 else nm.substr(0, dot)
	if stage.actors.has(who):
		var o: RefCounted = stage.actors[who]
		if dot < 0:
			return o.eye_world(float(cur_f))
		if o != self:
			dynamic = true
		var sx: Variant = o.socket(nm.substr(dot + 1))
		return sx.origin if sx != null else null
	return null


# ------------------------------------------------------------------ the frame
func evaluate(f: int) -> void:
	dynamic = false
	cur_f = f
	st = plan.state(float(f))
	fig_xf = Transform3D(Basis(Vector3.UP, float(st.yaw)), st.pos)
	figure.transform = fig_xf
	if not rigged:
		return
	var to_sk := (fig_xf * sk_in_fig).affine_inverse()
	var mix := _mix(float(f))
	var plant := 1.0 - clampf(float(mix.legs), 0.0, 1.0)
	# ---- hips: the planner's height and sway, what the clips add, the lean
	var hips: int = B.Hips
	var up := Vector3(float(st.sway), float(st.hips_y) + float(st.bob), 0.0) / s
	var level := _ease(float(st.u)) if st.seat != null else 1.0       # a standing clip's hip travel means nothing in a seat
	var hp: Vector3 = sk.get_bone_rest(hips).origin + up + mix.hips * level
	sk.set_bone_pose_position(hips, hp)
	var lean := float(st.lean)
	if st.walk != null and not layers.any(func(l): return l.kind == "walk"):
		_walk_arms()
	if absf(lean) > 1e-6:
		_turn(hips, Quaternion(Vector3.RIGHT, lean * 0.5))
		_turn(B.Spine, Quaternion(Vector3.RIGHT, lean * 0.5))
	# ---- legs onto the planned feet
	if plant > 0.0:
		var feet := {}
		for side: String in ["L", "R"]:
			var ft: Dictionary = plan.foot(side, float(f))
			feet[side] = {"p": to_sk * (ft.p as Vector3), "yaw": wrapf(float(ft.yaw) - float(st.yaw), -PI, PI), "pitch": float(ft.pitch)}
		# a planted foot never leaves the floor: when a leg cannot reach it, the hips come down
		for it in 3:
			var need := 0.0
			for side: String in ["L", "R"]:
				var lg: Dictionary = leg[side]
				var leg_max: float = (float(lg.l1) + float(lg.l2)) * 0.998
				var dv: Vector3 = feet[side].p - _pos(lg.a)
				if dv.length() > leg_max:
					var hz := Vector2(dv.x, dv.z).length()
					need = maxf(need, absf(dv.y) - sqrt(maxf(leg_max * leg_max - hz * hz, 0.0004)))
			if need < 0.0005:
				break
			hp.y -= minf(need, 0.25) * plant
			sk.set_bone_pose_position(hips, hp)
		for side: String in ["L", "R"]:
			_solve_leg(side, feet[side], plant)
	# ---- look
	_look(float(f))
	# ---- reach
	for side: String in ["L", "R"]:
		_solve_arm(side, float(f), to_sk)


func _solve_leg(side: String, ft: Dictionary, k: float) -> void:
	var lg: Dictionary = leg[side]
	var a := _pos(lg.a)
	var target: Vector3 = ft.p
	if k < 1.0:
		target = _pos(lg.c).lerp(target, k)
	var yr: float = ft.yaw
	var pole := Vector3(sin(yr * 0.6) + _sg(side) * 0.06, 0.0, cos(yr * 0.6))
	var j := IK.two_bone(a, target, lg.l1, lg.l2, pole)
	var r := IK.limb(lg.a0, lg.b0, lg.c0, Vector3.BACK, a, j[0], j[1], pole)
	_set_gq(lg.a, Quaternion(r[0] as Basis) * rest_q[lg.a], k)
	_set_gq(lg.b, Quaternion(r[1] as Basis) * rest_q[lg.b], k)
	_set_gq(lg.c, Quaternion(Vector3.UP, yr) * Quaternion(Vector3.RIGHT, float(ft.pitch)) * rest_q[lg.c], k)
	var toes := ("Left" if side == "L" else "Right") + "Toes"
	if B.has(toes):
		_set_gq(B[toes], Quaternion(Vector3.UP, yr) * rest_q[B[toes]], k)


# without a walk clip the arms still swing a little
func _walk_arms() -> void:
	for side: String in ["L", "R"]:
		var b: int = arm[side].a
		_turn(b, Quaternion(Vector3.RIGHT, -0.32 * _sg(side) * float(st.arm)))


func _look_dir(target: Variant) -> Vector2:
	if target == null or (target is bool and not target) or (target is String and target == "ahead"):
		return Vector2.ZERO
	if target is Array and target.size() == 2:               # [yaw, pitch] relative to straight ahead
		return Vector2(target[0], target[1])
	var pt: Variant = _point(target)
	if pt == null:
		return Vector2.ZERO
	var v: Vector3 = pt - eye_world(float(cur_f))
	return Vector2(wrapf(atan2(v.x, v.z) - float(st.yaw), -PI, PI), atan2(-v.y, Vector2(v.x, v.z).length()))


func _look(f: float) -> void:
	var li := 0
	for i in look_cues.size():
		if float(look_cues[i].f) <= f:
			li = i
	var lc: Dictionary = look_cues[li]
	var lp: Dictionary = look_cues[maxi(li - 1, 0)]
	var d1 := _look_dir(lc.look)
	var d0 := _look_dir(lp.look)
	var xl := f - float(lc.f)
	var dur := float(lc.get("dur", 8 * K))
	var wh := 1.0 if li == 0 else _ease((xl + 1.0) / dur)
	var hd := d0.lerp(d1, wh)
	if li > 0 and xl > 0.0:                                  # a touch of overshoot and settle on quick head turns
		hd += (d1 - d0) * 0.08 * sin(clampf(xl / dur, 0.0, 2.0) * PI) * (1.0 if xl < dur else exp(-(xl - dur) / (4.0 * K)))
	var body := lerpf(float(lp.get("body", 0.2)), float(lc.get("body", 0.2)), wh)
	var share := lerpf(float(lp.get("head", 1.0)), float(lc.get("head", 1.0)), wh)
	if hd.length() < 1e-5:
		return
	# necks have limits: the spine takes `body` of the turn, neck and head the rest up to about 60 degrees
	var chest_yaw := clampf(hd.x * body, -0.7, 0.7)
	var head_yaw := clampf((hd.x - chest_yaw) * share, -1.05, 1.05)
	var pitch := clampf(hd.y * share, -0.6, 0.6)
	var chest: int = B.get("UpperChest", B.Spine)
	_turn(chest, Quaternion(Vector3.UP, chest_yaw))
	if B.has("Neck"):
		_turn(B.Neck, Quaternion(Vector3.UP, head_yaw * 0.35))
		_turn(B.Head, Quaternion(Vector3.UP, head_yaw * 0.65))
	else:
		_turn(B.Head, Quaternion(Vector3.UP, head_yaw))
	if absf(pitch) > 1e-6:
		var ax := Quaternion(Vector3.UP, chest_yaw + head_yaw) * Vector3.RIGHT
		_turn(chest, Quaternion(Quaternion(Vector3.UP, chest_yaw) * Vector3.RIGHT, pitch * 0.1))
		if B.has("Neck"):
			_turn(B.Neck, Quaternion(ax, pitch * 0.35))
			_turn(B.Head, Quaternion(ax, pitch * 0.55))
		else:
			_turn(B.Head, Quaternion(ax, pitch * 0.9))


## hand-to-target layers from the reach cues of one arm: [[cue, weight]]
func _reach_layers(f: float, side: String) -> Array:
	var out: Array = []
	var list: Array = reach_cues[side]
	for i in list.size():
		var q: Dictionary = list[i]
		if f < float(q.f) or q.get("release", false):
			continue
		var d_in := float(q.get("dur", 10 * K))
		var f_end := INF
		if q.has("hold"):
			f_end = float(q.f) + d_in + float(q.hold)
		elif i + 1 < list.size():
			f_end = float(list[i + 1].f)
		var d_out := float(q.get("out", 12 * K))
		if i + 1 < list.size() and float(list[i + 1].f) <= f_end + 0.5:
			d_out = float(list[i + 1].get("dur", 10 * K))       # the hand goes straight on to the next thing (or lets go)
		var w := _ease((f - float(q.f)) / d_in) * (1.0 - _ease((f - f_end) / d_out))
		# the next reach says "straight": this one stays whole under it while that fades in
		if i + 1 < list.size() and f >= float(list[i + 1].f) and f < float(list[i + 1].f) + d_out and list[i + 1].get("straight", false) and not list[i + 1].get("release", false):
			w = _ease((f - float(q.f)) / d_in)
		if w > 0.0:
			out.append([q, w])
	return out


func _solve_arm(side: String, f: float, to_sk: Transform3D) -> void:
	var ls := _reach_layers(f, side)
	if ls.is_empty():
		return
	var am: Dictionary = arm[side]
	var sg := _sg(side)
	var sh := _pos(am.a)
	var goal := Vector3.ZERO
	var hand_q := Quaternion.IDENTITY
	var flat := 0.0                # how much of the goal wants the palm flat on a top
	var guard := false
	var total := 0.0
	var first := true
	for e: Array in ls:
		var q: Dictionary = e[0]
		var w: float = e[1]
		var pt: Variant = _point(q.get("to"))
		if pt == null:
			continue
		var p: Vector3 = pt
		var contact: String = str(q.get("contact", ""))
		var off: Array = q.get("off", [0.12 if str(q.reach) == "both" else 0.0, 0.0, 0.0])
		p += fig_xf.basis * Vector3(float(off[0]) * sg, float(off[1]), float(off[2]))
		var lie := contact == "top" or contact == "true"
		if lie and stage.surface != null:
			var top: Variant = stage.surface.top_at(p, 0.3, 0.3)
			if top != null:
				p.y = float(top) + PALM_CLEAR * s
		guard = guard or lie or contact == "guard"
		var pl: Vector3 = to_sk * p                      # where the palm centre goes, skeleton space
		# the hand: fingers along the way from the shoulder, palm down when it lies on something
		var dirv := pl - sh
		var hq: Quaternion
		var wrist: Vector3
		if lie:
			var fd := Vector3(dirv.x, 0.0, dirv.z)
			fd = fd.normalized() if fd.length() > 1e-5 else Vector3.BACK
			hq = Quaternion(Vector3.UP, atan2(fd.x, fd.z) - atan2(sg, 0.0))
			wrist = pl - hq * (palm0[side] as Vector3)
		else:
			hq = Quaternion(Vector3(sg, 0, 0), dirv.normalized()) if dirv.length() > 1e-5 else Quaternion.IDENTITY
			wrist = pl - hq * (palm0[side] as Vector3)
		goal = wrist if first else goal.lerp(wrist, w)
		hand_q = hq if first else hand_q.slerp(hq, w)
		flat = (1.0 if lie else 0.0) if first else lerpf(flat, 1.0 if lie else 0.0, w)
		total = 1.0 - (1.0 - total) * (1.0 - w)
		first = false
	if first or total <= 0.0:
		return
	# never through a top on the way: the palm stays over whatever lies under it (hand contact, "guard")
	if guard and stage.surface != null:
		var world: Vector3 = (fig_xf * sk_in_fig) * (goal + hand_q * (palm0[side] as Vector3))
		var top: Variant = stage.surface.top_at(world, 0.12, 0.3, 0.03)
		if top != null and world.y < float(top) + PALM_CLEAR * s:
			goal.y += (float(top) + PALM_CLEAR * s - world.y) / s
	var el := _pos(am.b)
	var wr := _pos(am.c)
	var pole_fk := el - (sh + (wr - sh) * ((el - sh).dot(wr - sh) / maxf((wr - sh).length_squared(), 1e-12)))
	var pole_def := Vector3(DEF_POLE.x * sg, DEF_POLE.y, DEF_POLE.z)
	var pole := pole_def if pole_fk.length() < 1e-4 else pole_fk.normalized().lerp(pole_def.normalized(), total)
	var j := IK.two_bone(sh, goal, am.l1, am.l2, pole)
	var r := IK.limb(am.a0, am.b0, am.c0, Vector3.FORWARD, sh, j[0], j[1], pole)
	_set_gq(am.a, Quaternion(r[0] as Basis) * rest_q[am.a], total)
	_set_gq(am.b, Quaternion(r[1] as Basis) * rest_q[am.b], total)
	# the hand: straight on from the forearm, or flat; half of its turn about the forearm goes into the forearm
	var straight := _gq(am.b) * (rest_q[am.b].inverse() * rest_q[am.c])
	var want := straight.slerp(hand_q * rest_q[am.c], flat)
	var axis := (_gq(am.b) * (sk.get_bone_rest(am.c).origin)).normalized()
	var tw := IK.twist(want * straight.inverse(), axis)
	_turn(am.b, Quaternion.IDENTITY.slerp(tw, 0.5 * total))
	_set_gq(am.c, want, total)
