extends "res://tests/motion3/lib.gd"
## Five moves an ordinary scene needs (demo/moves: walk with a turn, turn on the spot, sit and stand, both arms up, take hold): every joint of every frame,
## the issues, the goals and the fixes as CozyClay's own (ref_moves.mjs), on both bodies and at half and one and a half size. And, measured here over every
## frame of the port's take and not taken from its QA: how far a standing heel or ball moves in a frame and gets from where it came down, how far knees and
## elbows bend and which way, how far a joint is from the middle of its places a frame before and after (a jump), and what posture.gd says of the arms.
## License: AGPL-3.0-or-later (godot_clay).   only=walk_turn
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Pipe := preload("res://addons/godot_clay/motion3/pipeline.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Posture := preload("res://addons/godot_clay/motion3/posture.gd")
const POS := 1e-4                 # m a joint may be off
const SLIDE := 0.0015             # m in one whole stand (QA allows that much in every single frame)
const DOWN := 0.012               # m over the ground, as QA's
const BENT := 20.0                # deg: a joint straighter than this has no side it bends to
var refs := []; var results := []

func task(i: int) -> void:
	var c: Dictionary = refs[i]; var sk := Rigs.skeleton_at(c.model, c.size); var r := Pipe.compile_spec(c.spec, sk, Scene.read(c.scene)); results[i] = r
	if not r.has("error"): r.measured = measure(r.motion, sk, c.size)

static func angle(a: Vector3, b: Vector3) -> float: return rad_to_deg(a.angle_to(b)) if a.length() > 1e-9 and b.length() > 1e-9 else 0.0

func measure(m: Variant, sk: Sk, size: float) -> Dictionary:
	var out := {"step": 0.0, "slide": 0.0, "slides": "", "jump": 0.0, "jumps": "", "tip": 0.0, "tips": "", "turn": 0.0, "turns": "", "wrong": [], "knee": [999.0, 0.0], "elbow": [999.0, 0.0], "knee_side": 0.0, "elbow_side": 0.0}; var x := sk.index
	for side: String in ["Left", "Right"]:
		var last := {}; var from := {}
		for f in m.frames.size():
			var s: Sk.State = m.frames[f].s; var sole := Ground.ground_sole(m, f, side)
			for key: String in ["heel", "ball"]:
				var p: Vector3 = sole[key]; var before: Variant = last.get(key); last[key] = p
				if before == null or p.y >= DOWN * size or before.y >= DOWN * size or absf(p.y - before.y) >= 0.0005: from.erase(key); continue
				out.step = maxf(out.step, Vector2(p.x - before.x, p.z - before.z).length()); var start: Vector3 = from.get_or_add(key, before); var far := Vector2(p.x - start.x, p.z - start.z).length()
				if far > out.slide: out.slide = far; out.slides = "%s %s f%d" % [side.to_lower(), key, f]
			for joint: Array in [["knee", "UpLeg", "Leg", "Foot", x.Hips, Vector3.RIGHT], ["elbow", "Arm", "ForeArm", "Hand", x[side + "Arm"], Vector3.DOWN if side == "Left" else Vector3.UP]]:
				var a := s.P[x[side + joint[1]]]; var b := s.P[x[side + joint[2]]]; var c := s.P[x[side + joint[3]]]; var bend := angle(b - a, c - b); var ends: Array = out[joint[0]]
				ends[0] = minf(ends[0], bend); ends[1] = maxf(ends[1], bend)
				# a joint bends round its hinge: a knee's points to the body's own side, an elbow's is fixed in the upper arm; past 90 degrees off it bends backwards
				if bend > BENT: out[joint[0] + "_side"] = maxf(out[joint[0] + "_side"], angle((b - a).cross(c - b), L.carried(sk, s, joint[4], joint[5])))
	var n: int = m.frames.size(); var joints := sk.names.size(); var all := PackedVector3Array(); for f in n: for j in joints: all.append(m.frames[f].s.P[j])
	for f in range(1, n - 1): for j in joints:
		var name: String = sk.names[j]; var off := (all[f * joints + j] - (all[(f - 1) * joints + j] + all[(f + 1) * joints + j]) * 0.5).length(); var part := "tip" if "HandThumb" in name or "HandIndex" in name or "HandMiddle" in name or "HandRing" in name or "HandPinky" in name else "jump"
		if off > out[part]: out[part] = off; out[part + "s"] = "%s f%d" % [name, f]
	for f in n: for side: String in ["Left", "Right"]:
		var a := Posture.arm(sk, all, f * joints, side)
		if a.fold > Posture.BENT and a.turn > out.turn: out.turn = a.turn; out.turns = " (%s f%d)" % [side.to_lower(), f]
	if size == 1.0: out.wrong = Posture.check(sk, all, joints).map(func(r: Dictionary) -> String: return Posture.line(r)) # (its lengths are a grown body's)
	return out

func _init() -> void:
	var only := arg("only").split(",", false); for c: Dictionary in load_json(arg("ref")): if only.is_empty() or c.move in only: refs.append(c)
	refs = share(refs); results.resize(refs.size()); for c: Dictionary in refs: Rigs.skeleton_at(c.model, c.size)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(task, refs.size(), threads(), true))
	for i in refs.size():
		var c: Dictionary = refs[i]; var r: Dictionary = results[i]; worst.get_or_add(c.move, {"n": 0, "p": 0.0, "r": 0.0, "v": 0.0, "bad": []}).n += 1
		if r.has("error"): seen(c.move, "v", 1.0, 0.5, "%s: %s" % [c.name, str(r.error).left(300)]); continue
		var frames: Array = r.motion.frames; seen(c.move, "v", absf(frames.size() - c.P.size()), 0.0, c.name + " frames")
		for f in mini(frames.size(), c.P.size()): for j in c.bones.size(): var p: Array = c.P[f][j]; seen(c.move, "p", (frames[f].s.P[j] - Vector3(p[0], p[1], p[2])).length(), POS, "%s f%d %s" % [c.name, f, c.bones[j]])
		var fixed: Array = r.fixed.keys() if r.get("fixed") is Dictionary else []; fixed.sort()
		for d: String in [differs(r.qa.groups.map(func(g: Dictionary) -> Array: return [g.kind, g.subject, g.count, g.severity]), c.groups, 0.02, "issues"), differs(r.qa.goals.map(func(g: Dictionary) -> Array: return [g.name, g.ok]), c.goals, 0.0, "goals"), differs(fixed, c.fixed, 0.0, "fixed")]: seen(c.move, "v", 1.0 if d != "" else 0.0, 0.5, "%s %s" % [c.name, d.left(300)])
		var m: Dictionary = r.measured
		print("[m3 moves] %-18s %3d frames, %d issues; a standing foot moves %.2f mm in a frame, %.2f mm in a stand; largest jump %.1f mm (%s), of a finger %.1f mm (%s); knee %.0f..%.0f deg, %.0f off its hinge; elbow %.0f..%.0f deg, %.0f off its hinge, turned out at most %.0f deg%s%s" % [c.name, frames.size(), r.qa.groups.size(), m.step * 1000.0, m.slide * 1000.0, m.jump * 1000.0, m.jumps, m.tip * 1000.0, m.tips, m.knee[0], m.knee[1], m.knee_side, m.elbow[0], m.elbow[1], m.elbow_side, m.turn, m.turns, "".join(m.wrong.map(func(w: String) -> String: return "; " + w))])
		if c.size == 1.0: seen("no issues", "v", r.qa.groups.size(), 0.0, c.name); seen("no issues", "v", r.qa.goals.filter(func(g: Dictionary) -> bool: return not g.ok).size(), 0.0, c.name + " goals")
		seen("standing foot", "p", m.slide, SLIDE * maxf(1.0, c.size), c.name + " " + m.slides)
		seen("posture.gd", "v", m.wrong.size(), 0.0, c.name + " " + "; ".join(PackedStringArray(m.wrong)))
		for joint: String in ["knee", "elbow"]: seen(joint, "v", m[joint][1], L.KNEE_STOP if joint == "knee" else L.ELBOW_STOP, c.name + " folds"); seen(joint, "r", m[joint + "_side"], 90.0, c.name + " bends backwards")
	# the same move made once more leaves no object behind (a function kept in what it holds is never freed)
	var left := []
	for k in 3: task(0); results[0] = null; left.append(Performance.get_monitor(Performance.OBJECT_COUNT))
	seen("nothing left", "v", absf(left[2] - left[1]), 0.0, "objects after %s: %s" % [refs[0].name, left])
	done("m3 moves")
