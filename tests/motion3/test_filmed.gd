extends SceneTree
## From a filmed person to a take, on people whose true movement is known: acts written by hand are looked at by a made-up lens and a made-up reader that trembles, is wrong in depth and loses feet and hands;
## filmed.gd gets only that. How far is the body it makes from the one that was "filmed"?   License: AGPL-3.0-or-later.
##   godot --headless --path . -s res://tests/motion3/test_filmed.gd [-- only=walk (only=habit, only=gait: the parts after it alone; habit=wall|chair: those with that word) seeds=6 seed=2 (that tremble alone) verbose=1 without=life,calm keep=DIR (the made-up captures as files)]
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Act := preload("res://addons/godot_clay/motion3/act.gd")
const Clean := preload("res://addons/godot_clay/motion3/capture_clean.gd")
const Perform := preload("res://addons/godot_clay/motion3/perform.gd")
const Filmed := preload("res://addons/godot_clay/motion3/filmed.gd")
const Posture := preload("res://addons/godot_clay/motion3/posture.gd")
const Knees := preload("res://addons/godot_clay/motion3/knees.gd")
const Gait := preload("res://addons/godot_clay/motion3/gait.gd")
const M := Perform.M
const NAMES := {"head": "Head", "neck": "Neck", "l_shoulder": "LeftArm", "r_shoulder": "RightArm", "l_elbow": "LeftForeArm", "r_elbow": "RightForeArm", "l_wrist": "LeftHand", "r_wrist": "RightHand", "l_hip": "LeftUpLeg", "r_hip": "RightUpLeg",
	"l_knee": "LeftLeg", "r_knee": "RightLeg", "l_ankle": "LeftFoot", "r_ankle": "RightFoot"}
var N := 96
var rig: Dictionary; var rng := RandomNumberGenerator.new(); var fails := 0; var turn := 0

func _initialize() -> void:
	rig = JSON.parse_string(FileAccess.get_file_as_string("res://addons/godot_clay/motion3/rigs/x-bot-tpose.json")); var only := []          # only=walk,habit : these alone
	for a in OS.get_cmdline_user_args(): if a.begins_with("only="): only = Array(a.substr(5).split(","))
	var acts := {
		"walk": [1.62, func(a: Act) -> void: a.arrive(0, Vector2(0, 1.2), 0, 0, 4.2, 0.5), {"feet": 0.35}],
		"walk with a turn": [1.78, func(a: Act) -> void: a.arrive(0, Vector2(0.6, 0.8), 40, -35, 3.8, 1.6), {}],
		"turn on the spot": [1.70, func(a: Act) -> void: a.stand(0, Vector2(0, 0), 20); a.move(16, 70, Vector2(0.05, 0.1), 200, "l", 5), {}],
		"walk, stop, walk on": [1.70, func(a: Act) -> void: a.stand(0, Vector2(-0.4, -1.6), 10); var f: float = a.walk_to(8, Vector2(0.0, 0.6), 0.0); a.walk_to(f + 26, Vector2(1.5, 2.2), 40.0), {"frames": 216, "feet": 0.2}],
		"walk there and back": [1.58, func(a: Act) -> void: a.stand(0, Vector2(1.2, 0.6), -80); var f: float = a.walk_to(6, Vector2(-1.1, 0.9), -80.0); a.walk_to(f + 24, Vector2(1.0, 0.4), 90.0), {"frames": 224}],
		"sit and reach": [1.55, func(a: Act) -> void: a.sit(0, Vector2(0, 0), 15, 0.46, 0.42); a.look(12, 26, Vector3(1.5, 1.2, 2.0)); a.hand_at(20, 40, "r", "up", Vector3(-0.25, 1.15, 0.45)); a.drop(62, 80, "r"), {}],
		"both arms up": [1.86, func(a: Act) -> void: a.stand(0, Vector2(0, 0), 5); a.hand_at(14, 36, "l", "hl", Vector3(0.34, 2.02, 0.22)); a.hand_at(14, 36, "r", "hr", Vector3(-0.34, 2.02, 0.22)); a.drop(60, 82, "l"); a.drop(60, 82, "r"), {"lost": ["r_wrist", 66, 78]}],
	}
	var seeds := 1; for a in OS.get_cmdline_user_args(): if a.begins_with("seeds="): seeds = int(a.substr(6))
	var one := -1; for a in OS.get_cmdline_user_args(): if a.begins_with("seed="): one = int(a.substr(5))
	for k: int in (range(seeds) if one < 0 else [one]):          # another tremble, other frames lost
		turn = k
		for name: String in acts: if only.is_empty() or only.any(func(o: String) -> bool: return name.begins_with(o)): _try(name, acts[name])
	turn = 0
	if only.is_empty() or "habit" in only: _habits()
	if only.is_empty() or "gait" in only: _gaits()
	print("[filmed] FAILS=%d" % fails); quit(mini(fails, 100))

func _try(name: String, q: Array) -> void:
	rng.seed = hash(name) + turn; N = q[2].get("frames", 96); var sk := Sk.new(rig); var a := Act.new(sk, q[0], N); (q[1] as Callable).call(a); var m := Compile.compile_motion(a.spec, sk, Scene.from_json({"objects": {}}), {"fixes": false})
	if m.error != "": fails += 1; print("FAIL  %s: the act itself: %s" % [name, m.error]); return
	var s: float = q[0] / Filmed.RIG_HEIGHT; var truth := _played(sk, a, m, s); var cap := _film(sk, truth, s, q[2])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("keep="): DirAccess.make_dir_recursive_absolute(arg.substr(5)); var w := FileAccess.open("%s/%s.json" % [arg.substr(5), name.replace(" ", "_")], FileAccess.WRITE); w.store_string(JSON.stringify(cap)); w.close()
	var clean := Clean.new(cap); clean.clean(); clean.move(); clean.faces()
	var tall := Filmed.height_of(cap.people.somebody, cap.shots); var read := Filmed.read(cap.people.somebody, 0, N, tall); var got := Filmed.new(rig).shot(cap, "somebody", cap.shots[0], _told({"height": tall})); var bad := PackedStringArray()
	if not got.has("P"): fails += 1; print("FAIL  %s: no take %s" % [name, got.get("error", "")]); return
	var n := sk.names.size(); var off := {"trunk": [], "hands": [], "feet": [], "air": []}; var slide := 0.0; var stood := 0; var jumps := 0; var worst := ""
	for j: String in NAMES:
		var b: int = sk.index[NAMES[j]]; var set: Array = off["hands" if j.ends_with("wrist") else "trunk"] if not j.ends_with("knee") and not j.ends_with("elbow") and not j.ends_with("ankle") else []; var ours := []; var its := []
		for f in N: ours.append(got.P[f * n + b] * got.scale); its.append(truth[f].P[b] * s); set.append((ours[f] as Vector3).distance_to(its[f]) * 100.0)
		for f in range(2, N - 1):
			var step := (ours[f] as Vector3).distance_to(ours[f - 1]); var real := (its[f] as Vector3).distance_to(its[f - 1])
			if step - maxf((ours[f - 1] as Vector3).distance_to(ours[f - 2]), (ours[f + 1] as Vector3).distance_to(ours[f])) > 0.03 and step - real > 0.03: jumps += 1; worst += " %s f%d" % [j, f]
			# a foot that stands has a place the film gives away; when a lifted one passes by nobody sees who looks from the front, so that is only told, and held to a wide limit
			if j.ends_with("ankle"): off["feet" if real < 0.002 and its[f].y < 0.10 * s / 0.94 else "air"].append((ours[f] as Vector3).distance_to(its[f]) * 100.0)
			if j.ends_with("ankle") and real < 0.002 and (its[f + 1] as Vector3).distance_to(its[f]) < 0.002 and its[f].y < 0.10 * s / 0.94: slide += step * 100.0; stood += 1
	if "verbose=1" in OS.get_cmdline_user_args():          # cm a frame of each ankle, filmed and made; how far apart; the bend of knee and elbow
		print("[d] %s: read %s" % [name, read])
		for j: String in ["l_ankle", "r_ankle", "l_knee", "r_knee", "l_elbow", "r_elbow", "r_shoulder", "r_wrist"]:
			var b: int = sk.index[NAMES[j]]; var x := ""; var y := ""; var z := ""; var w := ""
			for f in range(1, N):
				var o: Vector3 = got.P[f * n + b] * got.scale; var t: Vector3 = truth[f].P[b] * s; var d := o - t
				x += " %.0f" % (100.0 * t.distance_to(truth[f - 1].P[b] * s)); y += " %.0f" % (100.0 * o.distance_to(got.P[(f - 1) * n + b] * got.scale)); z += " %.0f" % (d.length() * 100.0); w += " %.0f" % (o.y * 100.0)
			print("[d] %s %s\n   filmed%s\n   made  %s\n   apart %s\n   height%s" % [name, j, x, y, z, w])
		for k: String in ["Left", "Right"]:
			var rows := ["", "", "", ""]; var bent := func(P: PackedVector3Array, o: int) -> float: return rad_to_deg((P[o + sk.index[k + "Leg"]] - P[o + sk.index[k + "UpLeg"]]).angle_to(P[o + sk.index[k + "Foot"]] - P[o + sk.index[k + "Leg"]]))
			for f in N:
				rows[0] += " %.0f" % bent.call(truth[f].P, 0); rows[1] += " %.0f" % bent.call(got.P, f * n); rows[2] += " %.1f" % (100.0 * s * truth[f].P[sk.index[k + "UpLeg"]].y); rows[3] += " %.1f" % (100.0 * got.scale * got.P[f * n + sk.index[k + "UpLeg"]].y)
			print("[d] %s %s knee bent\n   filmed%s\n   made  %s\n   hip height, filmed%s\n   hip height, made  %s" % ([name, k] + rows))
		for r: Dictionary in Posture.check(sk, _flat(truth), n): print("[d] the filmed one itself: ", Posture.line(r))
	var spun := ""          # a foot follows its leg: it never points back, and never turns by more than 40 degrees in a frame
	for j: String in ["LeftFoot", "RightFoot"]:
		var b: int = sk.index[j]; var last := Basis()
		for f in N:
			var l: Array[Quaternion] = []
			for i in n: var o := (f * n + i) * 4; l.append(Quaternion(got.quats[o], got.quats[o + 1], got.quats[o + 2], got.quats[o + 3]).normalized())
			var st := sk.fk(l, got.hips[f]); var R: Basis = st.R[b]; var ahead: Vector3 = (st.R[sk.index.Hips] * sk.rest_world_rot[sk.index.Hips].transposed()).z; var turn := rad_to_deg((R * last.transposed()).orthonormalized().get_rotation_quaternion().get_angle()) if f > 0 else 0.0
			if spun == "" and (turn > 40.0 or ((R * sk.rest_world_rot[b].transposed()) * Vector3(0, 1, 1).normalized()).dot(ahead) < 0.0): spun = "%s f%d" % [j, f]
			last = R
	if spun != "": bad.append("a foot turns round: " + spun)
	var mean := func(v: Array) -> float: return v.reduce(func(x: float, y: float) -> float: return x + y, 0.0) / maxi(v.size(), 1)
	var notes: Array = Posture.check(sk, got.P, n); var own: Array = Posture.check(sk, _flat(truth), n); var sits: bool = name.begins_with("sit"); var t: float = mean.call(off.trunk); var h: float = mean.call(off.hands); var g: float = mean.call(off.feet); var air: float = mean.call(off.air); var sl := slide / maxi(stood, 1)
	if absf(tall / q[0] - 1.0) > 0.04: bad.append("height %.2f instead of %.2f" % [tall, q[0]])
	if (read.get("seat") != null) != sits: bad.append("taken for %s" % ("standing" if sits else "sitting"))
	var walks := name.begins_with("walk"); var body := ""
	if t > (6.0 if walks else 4.0): bad.append("trunk")          # in a walk gait.gd says what the trunk does, the film only where it goes
	if walks:          # and it has to be what people do: these are the ranges of measured walkers with some room
		var w := _gait(sk, got, n); body = "  chest against hips %.0f, free side sinks %.0f, nods %.0f deg, standing knee %.0f" % w
		if w[0] < 7.0 or w[0] > 22.0: bad.append("chest and hips turn as one" if w[0] < 7.0 else "chest turns too far")
		if w[1] < 4.0 or w[1] > 12.0: bad.append("hips do not tilt" if w[1] < 4.0 else "hips tilt too far")
		if w[2] > 6.5: bad.append("the chest nods")
		if w[3] > 16.0: bad.append("the standing knee stays bent")
	if h > 7.0: bad.append("hands")
	if g > 7.0: bad.append("feet")
	if air > 25.0: bad.append("feet in the air")
	if sl > 0.35: bad.append("feet slide")
	if jumps: bad.append("%d jumps:%s" % [jumps, worst])
	for r: Dictionary in notes:          # an elbow that the filmed one holds the same way is no fault of the taking over
		if not own.any(func(o: Dictionary) -> bool: return o.side == r.side and o.what == r.what and o.first <= r.last + 4 and o.last >= r.first - 4): bad.append(Posture.line(r))
	fails += int(bad.size() > 0); print("%s  %-17s height %.2f (%.2f)  trunk %.1f cm  hands %.1f  feet: standing %.1f, in the air %.1f, slide %.2f cm a frame%s%s" % ["FAIL" if bad.size() else "PASS", name, tall, q[0], t, h, g, air, sl, body, "   <- " + "; ".join(bad) if bad.size() else ""])

## The act as somebody does it before the lens: frame by frame.
func _played(sk: Sk, a: Act, m: Variant, s: float) -> Array:
	var truth := []; var way := Filmed.unrolled(sk, m); Knees.tall(sk, way, N, s, a.led); var nj := sk.names.size()          # the filmed ones go and stand upright, as people do
	if a.walks.size(): Knees.run(sk, way, N, s, a.walks.map(func(w: Array) -> Array: return [int(w[0]) - 4, int(w[1]) + 8]))
	for f in N:
		var l: Array[Quaternion] = []
		for i in nj: var o := (f * nj + i) * 4; l.append(Quaternion(way.quats[o], way.quats[o + 1], way.quats[o + 2], way.quats[o + 3]).normalized())
		truth.append(sk.fk(l, way.hips[f]))
	return truth

## People in real footage do not oblige the reader: feet and hands leave the picture, somebody walks past, one lens does not see how far ahead a hand is. Each of these once made a person on the screen move as nobody does.
## name -> [height, act, how it is filmed (see _spoil), what the maker of the film says of them, how the body then has to move: a line for every number, [what, is, at least, at most]]
func _habits() -> void:
	var up := Vector3(-0.30, 1.22, 0.42); var held := Vector3(-0.12, 1.08, 0.34)
	var rises := func(a: Act) -> void:
		a.sit(0, Vector2(0, 0), 5, 0.46, 0.42); a.hold(34, ["root", "pitch", "spine_pitch", "foot_l", "foot_r"]); a.key(46, {"root": [0.0, 0.70, 0.22 / a.s], "pitch": 24.0, "spine_pitch": 10.0}); a.key(60, {"root": [0.0, a._hips - 0.01, 0.40 / a.s], "pitch": 0.0, "spine_pitch": 0.0})
		a.move(62, 88, Vector2(0.05, 0.95), 5, "l", 2)
	var gets_up := func(a: Act) -> void:
		a.sit(0, Vector2(0, 0), 5, 0.46, 0.42); a.hold(34, ["root", "pitch", "spine_pitch", "foot_l", "foot_r"]); a.key(46, {"root": [0.0, 0.70, 0.22 / a.s], "pitch": 24.0, "spine_pitch": 10.0}); a.key(60, {"root": [0.0, a._hips - 0.01, 0.40 / a.s], "pitch": 0.0, "spine_pitch": 0.0})
	var on_lap := func(a: Act) -> void: a.sit(0, Vector2(0, 0), 15, 0.46, 0.42); a.hand_at(0, 6, "r", "lap", Vector3(-0.05, 0.615, 0.30))
	var habits := {
		"a hand that leaves the picture": [1.70, func(a: Act) -> void: a.stand(0, Vector2(0, 0), 5); a.hand_at(8, 24, "r", "u", up), {"gone": [["r_wrist r_elbow", 50, 96]]}, {},
			func(b: Body) -> Array: return [["the hand's largest leap, cm", b.leap("RightHand", 40, 80), 0.0, 2.2], ["the elbow's", b.leap("RightForeArm", 40, 80), 0.0, 1.5]]],
		"a hand somebody walks past": [1.70, func(a: Act) -> void: a.stand(0, Vector2(0, 0), 5); a.hand_at(0, 6, "r", "u", held), {"gone": [["r_wrist r_elbow", 42, 62]], "guess": [["r_wrist r_elbow", 36, 42, Vector3(0, -0.14, 0)], ["r_wrist r_elbow", 61, 66, Vector3(0, -0.10, 0)]]}, {},
			func(b: Body) -> Array: return [["the hand sinks, cm", b.sinks("RightHand", 24, 34, 80), 0.0, 4.0]]],
		"sits, and nobody said so": [1.60, func(a: Act) -> void: a.sit(0, Vector2(0, 0), 15, 0.46, 0.42); a.look(12, 26, Vector3(1.5, 1.2, 2.0)), {"gone": [["l_ankle r_ankle", 0, 96]]}, {"seat": null},
			func(b: Body) -> Array: return [["feet before the hips, cm", b.ahead("LeftFoot", 60), 28.0, 60.0], ["the feet's way, cm", maxf(b.far("LeftFoot", 0, 95), b.far("RightFoot", 0, 95)), 0.0, 2.0]]],
		"a high wall, knees not seen": [1.75, func(a: Act) -> void: a.sit(0, Vector2(0, 0), 15, 1.0, 0.42, 0.5), {"gone": [["l_ankle r_ankle l_knee r_knee", 0, 96]]}, {"seat": 1.0, "ahead": 0.42, "floor": 0.0},
			func(b: Body) -> Array: return [["left knee bent, deg", b.bent("Left", 50), 55.0, 105.0], ["right knee", b.bent("Right", 50), 55.0, 105.0]]],
		"a high wall, one knee seen": [1.75, func(a: Act) -> void: a.sit(0, Vector2(0, 0), 15, 1.0, 0.42, 0.5), {"gone": [["l_ankle r_ankle r_knee", 0, 96]]}, {"seat": 1.0, "ahead": 0.42, "floor": 0.0},
			func(b: Body) -> Array: return [["one knee bent more than the other, deg", absf(b.bent("Right", 50) - b.bent("Left", 50)), 0.0, 12.0]]],
		"gets up and goes, feet out of the picture": [1.70, rises, {"gone": [["l_ankle r_ankle l_knee r_knee", 44, 96]]}, {"seat": null},
			func(b: Body) -> Array: return [["left foot off the hips at the end, cm", b.apart("LeftFoot", 95), 0.0, 26.0], ["right foot", b.apart("RightFoot", 95), 0.0, 26.0], ["hips off where they were filmed, cm", b.off("Hips", 60, 95), 0.0, 6.0]]],
		"walks up to the lens, hands read at wrong depths": [1.70, func(a: Act) -> void: a.arrive(0, Vector2(0.4, 1.4), 0, 0, 4.4, 0.5), {"deep": [["l_wrist", 0.16, 0.4], ["r_wrist", 0.16, 2.9]]}, {},
			func(b: Body) -> Array: return [["hands go with the other foot (1: always)", b.swings(14, 76), 0.75, 1.0], ["how far they open, cm", b.opens(14, 76), 12.0, 70.0]]],
		"stands, read too low, feet never seen": [1.75, func(a: Act) -> void: a.stand(0, Vector2(0, 0), 5); a.look(20, 34, Vector3(1.5, 1.4, 2.0)), {"gone": [["l_ankle r_ankle l_knee r_knee", 0, 96]], "low": 0.055}, {},
			func(b: Body) -> Array: return [["left knee bent, deg", b.bent("Left", 50), 0.0, 38.0], ["right knee", b.bent("Right", 50), 0.0, 38.0]]],
		"stands wide, feet read late": [1.75, func(a: Act) -> void: a.stand(0, Vector2(0, 0), 5, 1.7), {"late": 5}, {},
			func(b: Body) -> Array: return [["the left foot's way, cm", b.far("LeftFoot", 0, 20), 0.0, 1.5], ["the right foot's", b.far("RightFoot", 0, 20), 0.0, 1.5]]],
		"only stands, and both ankles are hardly made out at first": [1.75, func(a: Act) -> void: a.stand(0, Vector2(0, 0), 5); a.look(20, 34, Vector3(1.5, 1.4, 2.0)), {"drift": [["l_ankle", -20, 18, Vector3(0.11, 0.0, 0.03)], ["r_ankle", -20, 19, Vector3(0.10, 0.0, 0.05)]], "frames": 48}, {},
			func(b: Body) -> Array: return [["the left sole over the floor, cm", b.over("Left", 1, 47), 0.0, 1.0], ["the right one", b.over("Right", 1, 47), 0.0, 1.0], ["the left foot's way, cm", b.far("LeftFoot", 1, 47), 0.0, 2.0]]],
		"walks past, and only a foot that lies flat is said to be down": [1.78, func(a: Act) -> void: a.arrive(0, Vector2(0.4, 1.4), 0, 0, 4.6, 0.5), {"flat": 2}, {},
			func(b: Body) -> Array: return [["neither foot on the floor, cm", b.hangs(3, 92), 0.0, 1.5]]],
		"walks, and from the second step on no foot is said to be down": [1.78, func(a: Act) -> void: a.arrive(0, Vector2(0.4, 1.4), 0, 0, 4.6, 0.5), {"until": 32}, {},
			func(b: Body) -> Array: return [["neither foot on the floor, cm", b.hangs(3, 92), 0.0, 2.0], ["the left foot off the hips at most, cm", float(range(3, 92).map(func(f: int) -> float: return b.apart("LeftFoot", f)).max()), 0.0, 65.0]]],
		"gets up, and one lens has her shoot ahead": [1.70, func(a: Act) -> void: gets_up.call(a), {"swell": [34, 58, 80, 0.55, 0.20], "faint": [["l_ankle r_ankle", 36, 96]]}, {"seat": null},
			func(b: Body) -> Array: return [["neither foot on the floor, cm", b.hangs(4, 92), 0.0, 1.0], ["the hips past the front toes, cm", b.past(34, 90), -90.0, 10.0], ["and back again, cm", b.back(34, 90), 0.0, 4.0]]],
		"sits on a chair, knees read too high": [1.60, func(a: Act) -> void: a.sit(0, Vector2(0, 0), 15, 0.45, 0.50), {"shift": [["l_knee r_knee", Vector3(0, 0.055, 0)]], "frames": 40}, {"seat": 0.45, "floor": 0.0},
			func(b: Body) -> Array: return [["the left sole over the floor, cm", b.over("Left", 0, 39), 0.0, 1.0], ["the right one", b.over("Right", 0, 39), 0.0, 1.0], ["the left foot beside where it was filmed, cm", 100.0 * b.flat(b.at("LeftFoot", 20) - b.real("LeftFoot", 20)).length(), 0.0, 6.0]]],
		"sits, and a hand is read inside the thigh": [1.70, func(a: Act) -> void: on_lap.call(a), {"shift": [["r_wrist", Vector3(0, -0.075, 0)]], "frames": 60}, {"seat": 0.46, "floor": 0.0},
			func(b: Body) -> Array: return [["the hand in the thigh, cm", b.sunk("Right", 0, 59), -20.0, 0.5], ["the hand beside where it was filmed, as the lens sees it, cm", b.beside("RightHand", 24, 56), 0.0, 4.0]]],
		"sits, a hand on the lap": [1.70, func(a: Act) -> void: on_lap.call(a), {"frames": 60}, {"seat": 0.46, "floor": 0.0},
			func(b: Body) -> Array: return [["the hand beside where it was filmed, as the lens sees it, cm", b.beside("RightHand", 24, 56), 0.0, 4.0]]],
		"sits, a hand on the near thigh, its fingers in the picture, read too far off": [1.70, func(a: Act) -> void: a.sit(0, Vector2(0, 0), 15, 0.46, 0.42); a.hand_at(0, 6, "r", "lap", Vector3(-0.14, 0.60, 0.20)), {"behind": [["r_wrist", 0.08]], "fingers": "r", "frames": 60}, {"seat": 0.46, "floor": 0.0},
			func(b: Body) -> Array: return [["the hand in the thigh, cm", b.sunk("Right", 0, 59), -20.0, 0.5], ["the hand beside where it was filmed, as the lens sees it, cm", b.beside("RightHand", 24, 56), 0.0, 4.0]]],
		"sits far off, and the knees wander in the reading": [1.60, func(a: Act) -> void: a.sit(0, Vector2(0, 0), 15, 0.46, 0.42), {"wander": [["l_knee", 0.13, 0.0], ["r_knee", 0.13, 2.0]], "frames": 60}, {"seat": 0.46, "floor": 0.0},
			func(b: Body) -> Array: return [["the left knee's way, cm", b.far("LeftLeg", 0, 59), 0.0, 12.0], ["the right one's", b.far("RightLeg", 0, 59), 0.0, 12.0]]],
		"walks, read too low": [1.70, func(a: Act) -> void: a.arrive(0, Vector2(0.4, 1.4), 0, 0, 4.4, 0.5), {"low": 0.05}, {},
			func(b: Body) -> Array: return [["the standing knee bent, deg", b.stands_bent(20, 70), 2.0, 17.0], ["the hips go up and down, cm", b.bobs(20, 70), 1.0, 7.0]]],
		"gets up before a low lens, read too near": [1.70, func(a: Act) -> void: gets_up.call(a), {"lens": 0.55, "near": [36, 62, 86, 0.50, 0.30], "gone": [["l_ankle r_ankle l_knee r_knee", 50, 96]]}, {"seat": null},
			func(b: Body) -> Array: return [["the chest beside where the lens sees it, cm", b.aside("Spine2", 56, 95), 0.0, 6.0], ["the straighter knee bent, deg", b.straighter(60, 94), 0.0, 24.0], ["both knees at the end", maxf(b.bent("Left", 94), b.bent("Right", 94)), 0.0, 25.0], ["a foot changes its speed, cm", b.kicks(50, 92), 0.0, 5.0]]],
		"gets up before a low lens, and the film begins on the way": [1.70, func(a: Act) -> void: gets_up.call(a), {"lens": 0.55, "near": [36, 62, 86, 0.50, 0.30], "gone": [["l_ankle r_ankle l_knee r_knee", 54, 96]], "cut": [48, 96]}, {"seat": null},
			func(b: Body) -> Array: return [["the chest beside where the lens sees it, cm", b.aside("Spine2", 8, 47), 0.0, 6.0], ["the straighter knee bent, deg", b.straighter(12, 46), 0.0, 28.0], ["the hips go back again, cm", b.back(2, 46), 0.0, 6.0], ["a knee changes its speed, cm", maxf(b.leap("LeftLeg", 2, 44), b.leap("RightLeg", 2, 44)), 0.0, 6.0]]],
		"walks through a short film, legs never seen": [1.70, func(a: Act) -> void: a.arrive(0, Vector2(0.4, 1.4), 0, 0, 4.4, 0.5), {"gone": [["l_ankle r_ankle l_knee r_knee", 0, 96]], "cut": [34, 62]}, {},
			func(b: Body) -> Array: return [["a knee changes its speed, cm", maxf(b.leap("LeftLeg", 2, 24), b.leap("RightLeg", 2, 24)), 0.0, 7.0], ["neither foot on the floor, cm", b.hangs(0, 28), 0.0, 3.0], ["a stiff leg trails, frames", b.trails(0, 28), 0.0, 3.0], ["the chest beside where the lens sees it, cm", b.aside("Spine2", 0, 28), 0.0, 6.0]]],
		"strides fast through the film from its first frame, and stops": [1.86, func(a: Act) -> void: a.arrive(0, Vector2(0.4, 1.0), 90, 90, 4.6, 0.3, {"step": 0.90, "period": 13.0}), {"cut": [40, 88], "gone": [["l_ankle r_ankle", 42, 47]]}, {},
			func(b: Body) -> Array: return [["the foot that is in the air at the first frame goes on (1: as fast as it was filmed)", b.goes_on(1, 4), 0.80, 1.2], ["a foot changes its speed, cm", b.kicks(1, 44), 0.0, 8.0], ["the head beside where the lens sees it, cm", b.aside("Head", 0, 46), 0.0, 9.0]]],
		"sits, an elbow seen and its hand not": [1.70, func(a: Act) -> void: on_lap.call(a), {"gone": [["r_wrist", 0, 60]], "frames": 60}, {"seat": 0.46, "floor": 0.0},
			func(b: Body) -> Array: return [["the elbow beside where it was filmed, as the lens sees it, cm", b.aside("RightForeArm", 2, 58), 0.0, 6.0], ["the hand in the thigh, cm", b.sunk("Right", 0, 59), -30.0, 1.5]]],
		"stands, a hand read elsewhere for three frames": [1.70, func(a: Act) -> void: a.stand(0, Vector2(0, 0), 5), {"dart": [["l_wrist", 90, 93, Vector3(0.10, 0.12, 0.0)]]}, {},
			func(b: Body) -> Array: return [["the hand's largest leap, cm", b.leap("LeftHand", 82, 95), 0.0, 2.0], ["the hand beside where it was filmed, cm", b.aside("LeftHand", 86, 96), 0.0, 5.0]]],
		"waves a hand, all of it read": [1.70, func(a: Act) -> void: a.stand(0, Vector2(0, 0), 5); a.hand_at(8, 24, "r", "u", up); for i in 6: a.hand_at(28 + i * 8, 34 + i * 8, "r", "w%d" % i, up + Vector3(0.12 if i % 2 else -0.12, 0.0, 0.0)), {"clean": true}, {},
			func(b: Body) -> Array: return [["the hand beside where it was filmed, cm", b.aside("RightHand", 30, 74), 0.0, 6.0]]],
		"stands, read a hand's breadth too low, legs never seen": [1.75, func(a: Act) -> void: a.stand(0, Vector2(0, 0), 5); a.look(20, 34, Vector3(1.5, 1.4, 2.0)), {"gone": [["l_ankle r_ankle l_knee r_knee l_hip r_hip", 0, 96]], "low": 0.11}, {},
			func(b: Body) -> Array: return [["left knee bent, deg", b.bent("Left", 50), 0.0, 24.0], ["right knee", b.bent("Right", 50), 0.0, 24.0], ["the feet beside the hips, cm", maxf(b.apart("LeftFoot", 50), b.apart("RightFoot", 50)), 0.0, 20.0]]],
		"walks, and is said to sit, as she did in another film": [1.62, func(a: Act) -> void: a.arrive(0, Vector2(0, 1.2), 0, 0, 4.2, 0.5), {"steps": {"somebody": 0.15}}, {"seat": 0.15},
			func(b: Body) -> Array: return [["the hips off the middle of the feet, cm", b.strays(4, 92), 0.0, 35.0], ["neither foot on the floor, cm", b.hangs(3, 92), 0.0, 2.0], ["a foot changes its speed, cm", b.kicks(4, 92), 0.0, 8.0]]],
		"a second from the middle of a walk": [1.70, func(a: Act) -> void: a.arrive(0, Vector2(0.4, 1.4), 0, 0, 4.6, 0.5), {"cut": [38, 62], "steps": {}, "feet": 0.5}, {},
			func(b: Body) -> Array: return [["a knee changes its speed, cm", maxf(b.leap("LeftLeg", 1, 23), b.leap("RightLeg", 1, 23)), 0.0, 6.0], ["a foot, cm", b.kicks(1, 23), 0.0, 8.0], ["the hips off the middle of the feet, cm", b.strays(0, 24), 0.0, 20.0], ["the hips over the standing foot, off where they were filmed, cm", b.treads(4, 20), 0.0, 12.0]]],
		"less than a second of a walk, the feet hardly seen": [1.78, func(a: Act) -> void: a.arrive(0, Vector2(0.4, 1.4), 0, 0, 4.6, 0.5), {"cut": [30, 48], "steps": {}, "feet": 0.3}, {},
			func(b: Body) -> Array: return [["a knee changes its speed, cm", maxf(b.leap("LeftLeg", 1, 17), b.leap("RightLeg", 1, 17)), 0.0, 6.0], ["a foot, cm", b.kicks(1, 17), 0.0, 8.0], ["the hips off the middle of the feet, cm", b.strays(0, 18), 0.0, 20.0]]],
		"a second of a walk, the feet under the picture": [1.70, func(a: Act) -> void: a.arrive(0, Vector2(0.4, 1.4), 0, 0, 4.6, 0.5), {"cut": [36, 60], "steps": {}, "gone": [["l_ankle r_ankle", 0, 96]]}, {},
			func(b: Body) -> Array: return [["a knee changes its speed, cm", maxf(b.leap("LeftLeg", 1, 23), b.leap("RightLeg", 1, 23)), 0.0, 6.0], ["a foot, cm", b.kicks(1, 23), 0.0, 8.0], ["the higher foot over the floor, cm", b.lifts(0, 24), 3.0, 16.0]]],
		"a second of a walk across the picture, the feet seen": [1.78, func(a: Act) -> void: a.arrive(0, Vector2(1.9, 0.4), 90, 0, 4.0, 0.5), {"cut": [34, 58], "steps": {}}, {},
			func(b: Body) -> Array: return [["a knee changes its speed, cm", maxf(b.leap("LeftLeg", 1, 23), b.leap("RightLeg", 1, 23)), 0.0, 6.0], ["a foot, cm", b.kicks(1, 23), 0.0, 8.0], ["the hips over the standing foot, off where they were filmed, cm", b.treads(3, 21), 0.0, 8.0], ["the higher foot over the floor, cm", b.lifts(0, 24), 3.0, 16.0]]],
		"walks, and the body is read farther off than the feet": [1.70, func(a: Act) -> void: a.arrive(0, Vector2(0.4, 1.4), 0, 0, 4.4, 0.5), {"behind": [["l_shoulder r_shoulder neck head l_hip r_hip hips eyes", 0.09]], "steps": {}}, {},
			func(b: Body) -> Array: return [["both knees bent by more than 20 deg, of 100 frames", b.crouches(14, 76), 0.0, 33.0], ["at the landings the feet are off where they were filmed before the hips, cm", b.uneven(14, 80), 0.0, 4.0], ["the hips go up and down, cm", b.bobs(20, 70), 1.0, 5.5], ["a knee changes its speed, cm", maxf(b.leap("LeftLeg", 8, 84), b.leap("RightLeg", 8, 84)), 0.0, 6.0]]],
		"gets up, and one lens sees no lean": [1.70, func(a: Act) -> void: gets_up.call(a), {"upright": 1, "faint": [["l_ankle r_ankle", 60, 96]]}, {"seat": null},
			func(b: Body) -> Array: return [["the neck before the hips as they leave the seat, cm", b.bows(40, 52), 5.0, 25.0], ["and once up, cm", b.bows(70, 90), -8.0, 4.0], ["the head beside where the lens sees it, cm", b.aside("Head", 24, 90), 0.0, 6.0], ["the head's largest leap, cm", b.leap("Head", 20, 90), 0.0, 2.8]]],
		"a hand held before the chest, read in the trunk by a lens from the side": [1.70, func(a: Act) -> void: a.stand(0, Vector2(0, 0), 62); a.hand_at_body(0, 6, "l", "u", Vector3(0.05, 0.22, 0.30)), {"behind": [["l_wrist", 0.17]], "frames": 60}, {},
			func(b: Body) -> Array: return [["the wrist in the trunk, cm", b.in_trunk("LeftHand", 12, 56), -40.0, 1.0], ["the hand beside where the lens sees it, cm", b.aside("LeftHand", 12, 56), 0.0, 8.0]]],
		"throws the hair back, and the hand is read far behind the shoulder": [1.70, func(a: Act) -> void: a.stand(0, Vector2(0, 0), 5); a.hand_at(6, 20, "r", "u", Vector3(-0.33, 1.44, 0.08)), {"behind": [["r_wrist", 0.42]], "frames": 60}, {},
			func(b: Body) -> Array: return [["the hand behind its shoulder, cm", b.behind("Right", 22, 58), -60.0, 28.0], ["the hand beside where the lens sees it, cm", b.aside("RightHand", 22, 58), 0.0, 8.0]]],
		"a hand read in somebody who stands behind": [1.70, func(a: Act) -> void: a.stand(0, Vector2(0, 0), 5); a.hand_at(6, 20, "r", "u", Vector3(-0.33, 1.36, 0.10)), {"behind": [["r_wrist", 0.30]], "frames": 60, "others": [Vector2(-0.42, -0.26)]}, {},
			func(b: Body) -> Array: return [["the hand from the other one's middle, cm", b.clear_of("RightHand", Vector2(-0.42, -0.26), 22, 58), 14.0, 90.0], ["the hand beside where the lens sees it, cm", b.aside("RightHand", 22, 58), 0.0, 10.0]]],
		"a hand held up that is no longer seen": [1.70, func(a: Act) -> void: a.stand(0, Vector2(0, 0), 5); a.hand_at(0, 6, "r", "u", Vector3(-0.40, 1.50, 0.12)), {"gone": [["r_wrist r_elbow", 40, 96]]}, {},
			func(b: Body) -> Array: return [["over the hips a second after it was lost, cm", 100.0 * (b.at("RightHand", 66).y - b.at("Hips", 66).y), -40.0, 8.0], ["the hand's largest leap, cm", b.leap("RightHand", 36, 80), 0.0, 3.0], ["the elbow's", b.leap("RightForeArm", 36, 80), 0.0, 1.8], ["how far it goes out to the side on its way down, cm", b.wide("Right", 40, 80), 0.0, 30.0]]],
		"walks in slow motion, and no foot is said to be down": [1.70, func(a: Act) -> void: a.arrive(0, Vector2(0.4, 1.4), 0, 0, 3.4, 0.5, {"step": 0.64, "period": 30.0}), {"steps": {}, "frames": 144, "cut": [24, 126], "until": 0, "feet": 0.6}, {},
			func(b: Body) -> Array: return [["the standing foot slides, cm a frame", b.slides(2, 100), 0.0, 1.5], ["neither foot on the floor, cm", b.hangs(3, 98), 0.0, 2.0], ["a knee changes its speed, cm", maxf(b.leap("LeftLeg", 2, 99), b.leap("RightLeg", 2, 99)), 0.0, 3.5], ["a foot, cm", b.kicks(2, 99), 0.0, 5.0], ["the hips off the middle of the feet, cm", b.strays(2, 100), 0.0, 35.0], ["how often a foot swings", b.swung(0, 101), 3.0, 5.0], ["both knees bent by more than 20 deg, of 100 frames", b.crouches(2, 100), 0.0, 30.0]]],
		"walks slowly through a second of film, and no foot is said to be down": [1.70, func(a: Act) -> void: a.arrive(0, Vector2(0.4, 1.4), 0, 0, 3.4, 0.5, {"step": 0.55, "period": 24.0}), {"steps": {}, "until": 0, "feet": 0.6, "cut": [40, 72]}, {},
			func(b: Body) -> Array: return [["the standing foot slides, cm a frame", b.slides(1, 31), 0.0, 1.5], ["a foot changes its speed, cm", b.kicks(1, 31), 0.0, 6.0], ["the hips off the middle of the feet, cm", b.strays(0, 32), 0.0, 25.0], ["how often a foot swings", b.swung(0, 31), 1.0, 3.0]]],
		"fifteen frames of a walk": [1.70, func(a: Act) -> void: a.arrive(0, Vector2(0.4, 1.4), 0, 0, 3.2, 0.5, {"step": 0.50, "period": 16.0}), {"cut": [40, 55], "steps": {}, "feet": 0.5}, {},
			func(b: Body) -> Array: return [["a knee changes its speed, cm", maxf(b.leap("LeftLeg", 1, 14), b.leap("RightLeg", 1, 14)), 0.0, 6.0], ["a foot, cm", b.kicks(1, 14), 0.0, 8.0], ["the standing foot slides, cm a frame", b.slides(1, 14), 0.0, 1.5], ["the hips off the middle of the feet, cm", b.strays(0, 15), 0.0, 20.0]]],
		"sits down, and one lens has her come too near": [1.70, func(a: Act) -> void: gets_up.call(a), {"swell": [34, 58, 80, 0.55, 0.20], "faint": [["l_ankle r_ankle", 36, 96]], "backwards": true}, {"seat": null},
			func(b: Body) -> Array: return [["neither foot on the floor, cm", b.hangs(4, 92), 0.0, 1.0], ["the hips past the front toes, cm", b.past(6, 62), -90.0, 10.0], ["the hips come forward again on the way down, cm", b.comes(36, 62), 0.0, 6.0], ["a knee changes its speed, cm", maxf(b.leap("LeftLeg", 6, 90), b.leap("RightLeg", 6, 90)), 0.0, 5.0], ["a foot, cm", b.kicks(6, 90), 0.0, 5.0]]]}
	var one := ""; for a in OS.get_cmdline_user_args(): if a.begins_with("habit="): one = a.substr(6)
	var jobs := []; var takes := []
	for name: String in habits:
		if one != "" and not Array(one.split("|")).any(func(w: String) -> bool: return name.contains(w)): continue
		var q: Array = habits[name]; N = q[2].get("frames", 96); rng.seed = hash(name); var sk := Sk.new(rig); var a := Act.new(sk, q[0], N); (q[1] as Callable).call(a); var m := Compile.compile_motion(a.spec, sk, Scene.from_json({"objects": {}}), {"fixes": false})
		if m.error != "": fails += 1; print("FAIL  %s: the act itself: %s" % [name, m.error]); continue
		var s: float = q[0] / Filmed.RIG_HEIGHT; var truth := _played(sk, a, m, s); var cap := _film(sk, truth, s, {"fingers": q[2].get("fingers", ""), "lens": q[2].get("lens", 1.5), "feet": q[2].get("feet", 0.9)}); _spoil(cap, q[2]); var told: Dictionary = q[3].duplicate(); told.height = q[0]
		if q[2].has("backwards"): _backwards(cap); truth.reverse()
		if q[2].has("dart") or q[2].has("clean"): Clean.new(cap).clean()
		if q[2].has("cut"): cap.shots[0].f0 = q[2].cut[0]; cap.shots[0].f1 = q[2].cut[1]; truth = truth.slice(q[2].cut[0], q[2].cut[1]); N = truth.size()
		if q[2].has("steps"): var c := Clean.new(cap); c.seated = q[2].steps; if "tall" in c: c.set("tall", {"somebody": q[0]}); c.clean(); c.move()
		jobs.append({"name": name, "q": q, "n": N, "sk": sk, "s": s, "truth": truth, "cap": cap, "told": _told(told)})
	takes.resize(jobs.size()); var work := func(from: int) -> void:          # (two at a time, as the baker does)
		for i in range(from, jobs.size(), 2): takes[i] = Filmed.new(rig).shot(jobs[i].cap, "somebody", jobs[i].cap.shots[0], jobs[i].told)
	var other := Thread.new(); other.start(work.bind(1)); work.call(0); other.wait_to_finish()
	for k in jobs.size():
		var job: Dictionary = jobs[k]; var name: String = job.name; var q: Array = job.q; var sk: Sk = job.sk; var s: float = job.s; var truth: Array = job.truth; var cap: Dictionary = job.cap; var got: Dictionary = takes[k]; N = job.n
		if not got.has("P"): fails += 1; print("FAIL  %s: no take %s" % [name, got.get("error", "")]); continue
		var b := Body.new(); b.P = got.P; b.scale = got.scale; b.sk = sk; b.truth = truth; b.s = s; b.eye = Vector3(cap.camera[0].pos[0], cap.camera[0].pos[1], cap.camera[0].pos[2]); var bad := false; var line := PackedStringArray()
		for v: Array in (q[4] as Callable).call(b): var ok: bool = v[1] >= v[2] and v[1] <= v[3]; bad = bad or not ok; line.append("%s %.2f%s" % [v[0], v[1], "" if ok else " (allowed %s to %s)" % [v[2], v[3]]])
		fails += int(bad); print("%s  %s: %s" % ["FAIL" if bad else "PASS", name, "; ".join(line)])
		if "verbose=1" in OS.get_cmdline_user_args():
			print("[d] left knee bent %s\n[d] hip over foot %s\n[d] beside %s\n[d] right hand's leaps %s" % ["".join(range(0, N, 4).map(func(f: int) -> String: return " %.0f" % b.bent("Left", f))), "".join(range(0, N, 4).map(func(f: int) -> String: return " %.1f" % (100.0 * (b.at("LeftUpLeg", f) - b.at("LeftFoot", f)).y))),
				"".join(range(0, N, 4).map(func(f: int) -> String: return " %.1f" % (100.0 * b.flat(b.at("LeftUpLeg", f) - b.at("LeftFoot", f)).length()))), "".join(range(1, N - 1).map(func(f: int) -> String: return " %.1f" % b.leap("RightHand", f, f + 1)))])
			print("[d] soles over the floor, left %s\n[d] right %s\n[d] read down, left %s\n[d] right %s\n[d] right hand off by, cm %s" % ["".join(range(N).map(func(f: int) -> String: return " %.1f" % b.lies("Left", f))), "".join(range(N).map(func(f: int) -> String: return " %.1f" % b.lies("Right", f))), "".join(range(N).map(func(f: int) -> String: return "?" if cap.people.somebody.l_down[f] == null else str(int(cap.people.somebody.l_down[f])))), "".join(range(N).map(func(f: int) -> String: return "?" if cap.people.somebody.r_down[f] == null else str(int(cap.people.somebody.r_down[f])))),
				"".join(range(0, N, 6).map(func(f: int) -> String: return " (%.1f %.1f %.1f) sunk %.1f, filmed %.1f;" % [100.0 * (b.at("RightHand", f) - b.real("RightHand", f)).x, 100.0 * (b.at("RightHand", f) - b.real("RightHand", f)).y, 100.0 * (b.at("RightHand", f) - b.real("RightHand", f)).z, b.sunk("Right", f, f + 1), 100.0 * b.real("RightHand", f).y]))])
			for j: String in ["RightHand", "LeftFoot", "RightFoot", "Hips"]: print("[d] %s height, made  %s\n[d] %s height, filmed%s" % [j, "".join(range(0, N, 2).map(func(f: int) -> String: return " %.0f" % (100.0 * b.at(j, f).y))), j, "".join(range(0, N, 2).map(func(f: int) -> String: return " %.0f" % (100.0 * b.real(j, f).y)))])

## Walks laid out by hand, without a film: what gait.gd makes of the hips.
func _gaits() -> void:
	var go := func(steps: Dictionary, y: Callable) -> Array:
		var rows := []
		for i in 96: var r := PackedFloat64Array(); r.resize(12); r[1] = y.call(i); r[2] = i * 1.2 / 24.0; rows.append(r)
		Gait.apply(rows, steps, {"scale": 1.0, "leg": 0.87, "ankle": 0.08, "seed": 1, "hips": func(r: PackedFloat64Array) -> Array: return [Vector3(r[0] + 0.09, r[1], r[2]), Vector3(r[0] - 0.09, r[1], r[2])]}); return rows
	var paces := func(lands: Array) -> Dictionary:
		var out := {"l": [[0, 6, Vector3(0.08, 0.08, 0.0)]], "r": [[0, 6, Vector3(-0.08, 0.08, 0.0)]]}
		for q: Array in lands: out[q[1]].append([q[0], q[0] + 14, Vector3(0.08 if q[1] == "l" else -0.08, 0.08, q[0] * 0.05)])
		return out
	var both: Array = go.call(paces.call([[20, "l"], [20, "r"]]), func(_i: int) -> float: return 0.94); var whole: bool = both.all(func(r: PackedFloat64Array) -> bool: return Array(r).all(func(v: float) -> bool: return is_finite(v)))
	fails += int(not whole); print("%s  both feet come down in the same frame: the way %s" % ["PASS" if whole else "FAIL", "stays whole" if whole else "is lost (NaN)"])
	var from := func(i: int) -> float: return lerpf(0.55, 0.94, smoothstep(28.0, 44.0, i))
	var rose: Array = go.call(paces.call([[48, "l"], [60, "r"], [72, "l"], [84, "r"]]), from); var sat := 0.0; var up := 0.0
	for i in 24: sat = maxf(sat, absf(rose[i][1] - 0.55) * 100.0)
	for i in range(56, 88): up += (rose[i][1] - 0.94) * 100.0 / 32
	var well := sat < 2.0 and absf(up) < 4.0; fails += int(not well); print("%s  gets up and walks off: while they sit the hips are lifted by %.1f cm (at most 2), while they walk they are %.1f cm off (at most 4)" % ["PASS" if well else "FAIL", sat, up])

	# who strides and stops within the film: the hips go where they were read, and turn back under the chest over some frames
	var stop := func(i: int) -> float: return range(i).reduce(func(t: float, f: int) -> float: return t + 1.65 / 24.0 * (1.0 - smoothstep(20.0, 34.0, f)), 0.0)
	var strode := []; for i in 48: var r := PackedFloat64Array(); r.resize(12); r[1] = 0.94; r[2] = stop.call(i); r[3] = 65.0; strode.append(r)
	Gait.apply(strode, {"l": [[5, 17, Vector3(0.08, 0.08, 0.55)], [31, 47, Vector3(0.08, 0.08, 1.95)]], "r": [[0, 3, Vector3(-0.08, 0.08, 0.0)], [18, 47, Vector3(-0.08, 0.08, 1.40)]]}, {"scale": 1.0, "leg": 0.87, "ankle": 0.08, "seed": 1, "hips": func(r: PackedFloat64Array) -> Array: return [Vector3(r[0] + 0.09, r[1], r[2]), Vector3(r[0] - 0.09, r[1], r[2])]})
	var beside := 0.0; var jerk := 0.0
	for i in 48: beside = maxf(beside, absf(strode[i][2] - stop.call(i)) * 100.0); if i > 0 and i < 47: jerk = maxf(jerk, absf(strode[i + 1][3] - 2.0 * strode[i][3] + strode[i - 1][3]))
	var kept := beside < 7.0 and jerk < 4.0; fails += int(not kept); print("%s  strides from the first frame on and stops, turned aside: the hips are %.1f cm beside the reading at most (7 allowed), and their turning changes by %.1f deg in a frame (4)" % ["PASS" if kept else "FAIL", beside, jerk])

## A body that was made, and the one that was filmed, in metres of the world.
class Body:
	var P: PackedVector3Array; var scale: float; var sk: Sk; var truth: Array; var s: float; var eye: Vector3
	func at(j: String, f: int) -> Vector3: return P[f * sk.names.size() + sk.index[j]] * scale
	func real(j: String, f: int) -> Vector3: return truth[f].P[sk.index[j]] * s
	func leap(j: String, a: int, b: int) -> float: return 100.0 * float(range(a, b).map(func(f: int) -> float: return (at(j, f + 1) - 2.0 * at(j, f) + at(j, f - 1)).length()).max())          # how much its speed changes in one frame
	func sinks(j: String, still: int, a: int, b: int) -> float: return 100.0 * (at(j, still).y - float(range(a, b).map(func(f: int) -> float: return at(j, f).y).min()))
	func far(j: String, a: int, b: int) -> float: return 100.0 * float(range(a, b).map(func(f: int) -> float: return at(j, f).distance_to(at(j, a))).max())
	func off(j: String, a: int, b: int) -> float: return 100.0 * float(range(a, b).map(func(f: int) -> float: return at(j, f).distance_to(real(j, f))).max())
	func beside(j: String, a: int, b: int) -> float: return 100.0 * float(range(a, b).map(func(f: int) -> float: var d := at(j, f) - real(j, f); return Vector2(d.x, d.y).length()).max())          # (the lens looks along z)
	func aside(j: String, a: int, b: int) -> float: return 100.0 * float(range(a, b).map(func(f: int) -> float: var t := real(j, f) - eye; return ((at(j, f) - eye).normalized() * t.length() - t).length()).max())          # beside its place in the picture, at the depth where it was filmed
	func kicks(a: int, b: int) -> float: return maxf(leap("LeftFoot", a, b), leap("RightFoot", a, b))
	func straighter(a: int, b: int) -> float: return float(range(a, b).map(func(f: int) -> float: return minf(bent("Left", f), bent("Right", f))).max())
	func trails(a: int, b: int) -> int: return range(a, b).filter(func(f: int) -> bool: return ["Left", "Right"].any(func(k: String) -> bool: return bent(k, f) < 9.0 and ahead(k + "Foot", f) < -20.0 and lies(k, f) > 3.0)).size()          # frames in which a straight leg hangs in the air behind
	func lands_bent(a: int, b: int) -> float:          # the knee of a foot that comes down in front, at its worst
		var most := 0.0
		for k: String in ["Left", "Right"]: for f in range(a, b): if lies(k, f) < 1.2 and lies(k, f - 1) >= 1.2 and ahead(k + "Foot", f) > 12.0: most = maxf(most, bent(k, f))
		return most
	func goes_on(a: int, b: int) -> float:          # how fast the quicker foot goes there against the filmed one
		var way := func(at_: Callable, j: String) -> float: return range(a, b).reduce(func(t: float, f: int) -> float: return t + (at_.call(j, f) - at_.call(j, f - 1)).length(), 0.0)
		var j := "LeftFoot" if way.call(real, "LeftFoot") > way.call(real, "RightFoot") else "RightFoot"; return way.call(at, j) / maxf(1e-6, way.call(real, j))
	func behind(k: String, a: int, b: int) -> float: return 100.0 * float(range(a, b).map(func(f: int) -> float: return flat(at(k + "Arm", f) - at(k + "Hand", f)).dot(front(f))).max())
	func clear_of(j: String, who: Vector2, a: int, b: int) -> float: return 100.0 * float(range(a, b).map(func(f: int) -> float: return flat(at(j, f)).distance_to(who) if at(j, f).y < 1.7 else 1.0).min())
	func wide(k: String, a: int, b: int) -> float: return 100.0 * float(range(a, b).map(func(f: int) -> float: var d := flat(at(k + "Hand", f) - at(k + "Arm", f)); return absf(d.dot(front(f).orthogonal()))).max())
	func slides(a: int, b: int) -> float:          # how fast the stiller one of the feet on the floor goes over it, at its worst: one of them stands (0 where neither is on it: hangs() tells that)
		var most := 0.0
		for f in range(a, b):
			var on := ["Left", "Right"].filter(func(k: String) -> bool: return maxf(lies(k, f), lies(k, f + 1)) < 2.0).map(func(k: String) -> float: return 100.0 * flat(at(k + "ToeBase", f + 1) - at(k + "ToeBase", f)).length())
			if on.size(): most = maxf(most, on.min())
		return most
	func swung(a: int, b: int) -> float:          # how often a foot is lifted and set down elsewhere, or is on its way at an end
		var n := 0
		for k: String in ["Left", "Right"]:
			var up := false; var from := at(k + "Foot", a)
			for f in range(a, b + 1):
				var high := lies(k, f) > 2.0
				if up and not high and flat(at(k + "Foot", f) - from).length() > 0.12: n += 1
				if not high: from = at(k + "Foot", f)
				up = high
			if up: n += 1
		return n
	func comes(a: int, b: int) -> float:          # how far the hips go forward from the farthest back they had been
		var way := front(b); var least := INF; var out := 0.0
		for f in range(a, b): var d := 100.0 * flat(at("Hips", f)).dot(way); least = minf(least, d); out = maxf(out, d - least)
		return out
	func strays(a: int, b: int) -> float: return 100.0 * float(range(a, b).map(func(f: int) -> float: return flat(at("Hips", f) - (at("LeftFoot", f) + at("RightFoot", f)) * 0.5).length()).max())
	func lifts(a: int, b: int) -> float: return float(range(a, b).map(func(f: int) -> float: return maxf(lies("Left", f), lies("Right", f))).max())
	func bows(a: int, b: int) -> float: return float(range(a, b).map(func(f: int) -> float: return ahead("Neck", f)).max())
	func crouches(a: int, b: int) -> float: return 100.0 * range(a, b).filter(func(f: int) -> bool: return minf(bent("Left", f), bent("Right", f)) > 20.0).size() / (b - a)
	func treads(a: int, b: int) -> float: return 100.0 * float(range(a, b).map(func(f: int) -> float: var k := "Left" if lies("Left", f) < lies("Right", f) else "Right"; return flat(at("Hips", f) - at(k + "Foot", f) - real("Hips", f) + real(k + "Foot", f)).length()).max())
	func uneven(a: int, b: int) -> float:          # at the landings: how far the middle of the feet is before the hips, against where it was filmed; the mean of all
		var way := func(f: int) -> Vector2: return flat(real("LeftUpLeg", f) - real("RightUpLeg", f)).normalized().rotated(PI * 0.5)
		var v := []
		for k: String in ["Left", "Right"]: for f in range(a, b): if lies(k, f) < 1.2 and lies(k, f - 1) >= 1.2 and ahead(k + "Foot", f) > 12.0: v.append(0.5 * (ahead("LeftFoot", f) + ahead("RightFoot", f)) - 50.0 * flat(real("LeftFoot", f) + real("RightFoot", f) - 2.0 * real("Hips", f)).dot(way.call(f)))
		return absf(v.reduce(func(t: float, q: float) -> float: return t + q, 0.0) / v.size()) if v.size() else INF
	func in_trunk(j: String, a: int, b: int) -> float:          # how deep a point is in the trunk, a stick of 13 cm from the hips to the chest
		return float(range(a, b).map(func(f: int) -> float: var h := at("Hips", f); var ab := at("Spine2", f) - h; var u := clampf((at(j, f) - h).dot(ab) / ab.length_squared(), 0.0, 1.0); return 100.0 * (0.12 - at(j, f).distance_to(h + ab * u))).max())
	func flat(v: Vector3) -> Vector2: return Vector2(v.x, v.z)
	func over(k: String, a: int, b: int) -> float: return float(range(a, b).map(func(f: int) -> float: return lies(k, f)).max())
	func lies(k: String, f: int) -> float: return 100.0 * minf(at(k + "ToeBase", f).y - sk.rest64[sk.index[k + "ToeBase"]][1] * scale, at(k + "Foot", f).y - sk.rest64[sk.index[k + "Foot"]][1] * scale)          # the lower one of toes and heel over the floor
	func hangs(a: int, b: int) -> float: return float(range(a, b).map(func(f: int) -> float: return minf(lies("Left", f), lies("Right", f))).max())
	func bobs(a: int, b: int) -> float: var v := range(a, b).map(func(f: int) -> float: return 100.0 * at("Hips", f).y); return float(v.max()) - float(v.min())
	func past(a: int, b: int) -> float: return float(range(a, b).map(func(f: int) -> float: return -maxf(ahead("LeftToeBase", f), ahead("RightToeBase", f))).max())
	func back(a: int, b: int) -> float:          # how far the hips go back from the farthest they had come
		var way := front(a); var most := -INF; var out := 0.0
		for f in range(a, b): var d := 100.0 * flat(at("Hips", f)).dot(way); most = maxf(most, d); out = maxf(out, most - d)
		return out
	func sunk(k: String, a: int, b: int) -> float:          # how deep the wrist or the knuckles are in a thigh
		var most := -INF
		for f in range(a, b):
			for j: String in [k + "Hand", k + "HandMiddle1"]:
				for l: String in ["Left", "Right"]: var h := at(l + "UpLeg", f); var ab := at(l + "Leg", f) - h; var u := clampf((at(j, f) - h).dot(ab) / ab.length_squared(), 0.0, 1.0); most = maxf(most, 100.0 * (0.085 - 0.025 * u - at(j, f).distance_to(h + ab * u)))
		return most
	func stands_bent(a: int, b: int) -> float: var v := range(a, b).map(func(f: int) -> float: return minf(bent("Left", f), bent("Right", f))); v.sort(); return v[v.size() / 4]
	func apart(j: String, f: int) -> float: return 100.0 * flat(at(j, f) - at("Hips", f)).length()
	func front(f: int) -> Vector2: return flat(at("LeftUpLeg", f) - at("RightUpLeg", f)).normalized().rotated(PI * 0.5)
	func ahead(j: String, f: int) -> float: return 100.0 * flat(at(j, f) - at("Hips", f)).dot(front(f))
	func bent(k: String, f: int) -> float: return rad_to_deg((at(k + "Leg", f) - at(k + "UpLeg", f)).angle_to(at(k + "Foot", f) - at(k + "Leg", f)))
	func opens(a: int, b: int) -> float: var v := range(a, b).map(func(f: int) -> float: return 100.0 * flat(at("LeftHand", f) - at("RightHand", f)).dot(front(f))); return float(v.max()) - float(v.min())
	func swings(a: int, b: int) -> float:          # how well the hands' way ahead of each other goes with the feet's
		var x := range(a, b).map(func(f: int) -> float: return flat(at("LeftHand", f) - at("RightHand", f)).dot(front(f))); var y := range(a, b).map(func(f: int) -> float: return flat(at("RightFoot", f) - at("LeftFoot", f)).dot(front(f)))
		var mean := func(v: Array) -> float: return v.reduce(func(t: float, q: float) -> float: return t + q, 0.0) / v.size()
		var mx: float = mean.call(x); var my: float = mean.call(y); var xy := 0.0; var xx := 0.0; var yy := 0.0
		for i in x.size(): xy += (x[i] - mx) * (y[i] - my); xx += (x[i] - mx) ** 2; yy += (y[i] - my) ** 2
		return xy / sqrt(maxf(xx * yy, 1e-12))

## What the footage holds back. gone: [names, from, to] not read at all; guess: [names, from, to, where to] read without being sure, further and further off; deep: [name, m, where the wave starts] put too near and too far by turns;
## low: m the whole body is read too low; late: frames in which feet that stand are said not to; drift: [name, from, to, where to] an ankle that goes away and comes back in the reading, and is not said to be down; shift: [names, m];
## wander: [name, m, where the wave starts] to the sides, in the picture as well; swell: [from, at its most, to, m, m that are left] the whole body too near to the lens; faint: [names, from, to] read without being sure; flat: frames at both ends of a stand that are not said to be down; until: frame from which on no foot is; behind: [names, m] farther from the lens than they are; fingers: "r", "l", "lr" the hands whose 21 points are read; frames: how long the film is;
## lens: m how high the lens stands; steps: the capture goes through capture_clean.gd whole, which lays the feet; who -> how high a seat somebody is said to have; feet: the part of the frames that shows them; upright: the trunk's lean is not read; near: as swell, but along the line of sight, as a lens that sees no depth has it: the picture stays; dart: [name, from, to, m] read elsewhere, further off and back again, in the picture as well; clean: the capture goes through capture_clean.gd; cut: [from, to] only these frames are filmed;
## others: [[x, z]] people who stand there as well; backwards: all of it is run from its end to its beginning, truth and reading
func _spoil(cap: Dictionary, how: Dictionary) -> void:
	var p: Dictionary = cap.people.somebody; var c: Array = cap.camera[0].pos; var pos := Vector3(c[0], c[1], c[2]); var moved := func(list: Array, f: int, by: Callable) -> void: if list[f] != null: var v: Vector3 = by.call(Vector3(list[f][0], list[f][1], list[f][2])); list[f] = [v.x, v.y, v.z]
	for q: Array in how.get("deep", []): for f in N: moved.call(p.joints[q[0]], f, func(v: Vector3) -> Vector3: return v + (v - pos).normalized() * float(q[1]) * sin(f * 0.10 + float(q[2])))
	for q: Array in how.get("guess", []):
		for j: String in q[0].split(" "):
			for f in range(q[1], q[2]): moved.call(p.joints[j], f, func(v: Vector3) -> Vector3: return v + (q[3] as Vector3) * (float(f - q[1] + 1) / (q[2] - q[1]))); p.joint_conf[j][f] = minf(p.joint_conf[j][f], 0.2)
	if how.has("low"):
		for list: Array in p.joints.values() + [p.hips, p.eyes]: for f in N: moved.call(list, f, func(v: Vector3) -> Vector3: return v - Vector3(0, how.low, 0))
	for q: Array in how.get("gone", []):
		for j: String in q[0].split(" "): for f in range(q[1], q[2]): p.joints[j][f] = null; p.joint_conf[j][f] = 0.0; p.px[j][f] = null; if j.ends_with("ankle"): p[j[0] + "_down"][f] = null
	var eased := func(f: int, a: int, b: int) -> float: return smoothstep(a, a + 6.0, f) * smoothstep(b, b - 6.0, f)
	for q: Array in how.get("drift", []):
		for f in N: moved.call(p.joints[q[0]], f, func(v: Vector3) -> Vector3: return v + (q[3] as Vector3) * float(eased.call(f, q[1], q[2])))
		for f in range(maxi(0, q[1]), q[2]): p[q[0][0] + "_down"][f] = false
	for q: Array in how.get("shift", []): for j: String in q[0].split(" "): for f in N: moved.call(p.joints[j], f, func(v: Vector3) -> Vector3: return v + (q[1] as Vector3))
	if how.has("upright"):          # however the trunk leans, it is read as far before the hips as in the first second
		var far := func(v: Array) -> float: return Vector2(v[0] - pos.x, v[2] - pos.z).length()
		for list: Array in [p.joints.neck, p.joints.head, p.joints.l_shoulder, p.joints.r_shoulder, p.eyes]:
			var leans := range(N).map(func(f: int) -> float: return far.call(list[f]) - far.call(p.hips[f]) if list[f] != null and p.hips[f] != null else 0.0)
			var mean := func(a: int, b: int) -> float: return leans.slice(maxi(0, a), mini(N, b)).reduce(func(t: float, x: float) -> float: return t + x, 0.0) / (mini(N, b) - maxi(0, a))
			var sat: float = mean.call(0, 24)
			for f in N: var by: float = mean.call(f - 3, f + 4) - sat; moved.call(list, f, func(v: Vector3) -> Vector3: return v - Vector3(v.x - pos.x, v.y - pos.y, v.z - pos.z) * (by / Vector2(v.x - pos.x, v.z - pos.z).length()))
	for q: Array in how.get("behind", []): for j: String in q[0].split(" "): for f in N: moved.call(p[j] if j in ["hips", "eyes"] else p.joints[j], f, func(v: Vector3) -> Vector3: return v + (v - pos).normalized() * float(q[1]))
	for q: Array in how.get("wander", []):
		for f in N:
			var by := float(q[1]) * sin(f * TAU / 50.0 + float(q[2])); moved.call(p.joints[q[0]], f, func(v: Vector3) -> Vector3: return v + Vector3(by, absf(by) * 0.3, 0))
			if p.px[q[0]][f] != null: p.px[q[0]][f] = [p.px[q[0]][f][0] + by * 200.0, p.px[q[0]][f][1] - absf(by) * 60.0]
	if how.has("swell"):          # nearer to the lens by q[3] m at q[1], and still by q[4] m from q[2] on
		var q: Array = how.swell; var by := PackedFloat64Array(); for f in N: by.append(lerpf(0.0, q[3], smoothstep(q[0], q[1], f)) if f <= q[1] else lerpf(q[3], q[4], smoothstep(q[1], q[2], f)))
		for list: Array in p.joints.values() + [p.hips, p.eyes]: for f in N: moved.call(list, f, func(v: Vector3) -> Vector3: return v + ((pos - v) * Vector3(1, 0, 1)).normalized() * by[f])
	if how.has("near"):
		var q: Array = how.near; var by := PackedFloat64Array(); for f in N: by.append(lerpf(0.0, q[3], smoothstep(q[0], q[1], f)) if f <= q[1] else lerpf(q[3], q[4], smoothstep(q[1], q[2], f)))
		for list: Array in p.joints.values() + [p.hips, p.eyes]: for f in N: moved.call(list, f, func(v: Vector3) -> Vector3: return pos + (v - pos) * (1.0 - by[f] / 5.2))
	for q: Array in how.get("dart", []):
		var far: float = (Vector3(p.eyes[0][0], p.eyes[0][1], p.eyes[0][2]) - pos).length()
		for f in range(q[1], q[2]):
			moved.call(p.joints[q[0]], f, func(v: Vector3) -> Vector3: return v + (q[3] as Vector3) * sin(PI * (f - q[1] + 0.7) / (q[2] - q[1] + 0.7))); p.joint_conf[q[0]][f] = 0.6
			var by: Vector3 = (q[3] as Vector3) * sin(PI * (f - q[1] + 0.7) / (q[2] - q[1] + 0.7)) * 30.0 / 36.0 * 1280.0 / far; if p.px[q[0]][f] != null: p.px[q[0]][f] = [p.px[q[0]][f][0] + by.x, p.px[q[0]][f][1] - by.y]
	for q: Array in how.get("faint", []): for j: String in q[0].split(" "): for f in range(q[1], q[2]): p.joint_conf[j][f] = minf(p.joint_conf[j][f], 0.2); if j.ends_with("ankle"): p[j[0] + "_down"][f] = null
	for k: String in (["l", "r"] if how.has("flat") else []):          # said to be down only while it lies flat: not in the first frames nor in the last ones of a stand
		var was: Array = p[k + "_down"].duplicate()
		for f in N: if was[f] == true and range(f - int(how.flat), f + int(how.flat) + 1).any(func(g: int) -> bool: return g >= 0 and g < N and was[g] == false): p[k + "_down"][f] = false
	for i in how.get("others", []).size():
		var who: Vector2 = how.others[i]; var o := {"joints": {}, "joint_conf": {}, "px": {}, "eyes": [], "hips": [], "head": [], "body_yaw": []}
		for q: Array in [["neck", 1.43], ["head", 1.60]]: o.joints[q[0]] = []; o.joint_conf[q[0]] = []; o.px[q[0]] = []; for f in N: o.joints[q[0]].append([who.x, q[1], who.y]); o.joint_conf[q[0]].append(0.9); o.px[q[0]].append(null)
		for f in N: o.eyes.append([who.x, 1.60, who.y + 0.09]); o.hips.append([who.x, 0.95, who.y]); o.head.append([0.0, 0.0, 0.0]); o.body_yaw.append(0.0)
		cap.people["other%d" % i] = o
	for f in range(int(how.get("until", N)), N): p.l_down[f] = false; p.r_down[f] = false
	for f in int(how.get("late", 0)): p.l_down[f] = false; p.r_down[f] = false

## The film run from its end.
static func _backwards(cap: Dictionary) -> void:
	for p: Dictionary in cap.people.values():
		for k: String in p: if p[k] is Array: p[k].reverse()
		for k: String in ["joints", "joint_conf", "px"]: for j: String in p[k]: p[k][j].reverse()

## A walk's trunk in frames 20 .. 70, degrees between its extremes: chest against hips about the upright, the hips' tilt to the side, the chest forward and back; and how far the straighter knee is bent at its straightest, the middle of all steps.
static func _gait(sk: Sk, got: Dictionary, n: int) -> Array:
	var twist := []; var list := []; var nod := []; var knee := []; var J: Dictionary = sk.index
	for f in range(20, 71):
		var l: Array[Quaternion] = []
		for j in n: var o := (f * n + j) * 4; l.append(Quaternion(got.quats[o], got.quats[o + 1], got.quats[o + 2], got.quats[o + 3]).normalized())
		var st := sk.fk(l, got.hips[f]); var H: Basis = st.R[J.Hips] * sk.rest_world_rot[J.Hips].transposed(); var C: Basis = st.R[J.Spine2] * sk.rest_world_rot[J.Spine2].transposed(); var ahead := Vector3(H.z.x, 0, H.z.z).normalized()
		twist.append(rad_to_deg(wrapf(atan2(C.z.x, C.z.z) - atan2(H.z.x, H.z.z), -PI, PI))); list.append(rad_to_deg(asin(clampf(H.x.y, -1, 1)))); nod.append(rad_to_deg(atan2(C.y.dot(ahead), C.y.y))); var least := 180.0
		for k: String in ["Left", "Right"]: least = minf(least, rad_to_deg((st.P[J[k + "Leg"]] - st.P[J[k + "UpLeg"]]).angle_to(st.P[J[k + "Foot"]] - st.P[J[k + "Leg"]])))
		knee.append(least)
	knee.sort(); return [twist.max() - twist.min(), list.max() - list.min(), nod.max() - nod.min(), knee[knee.size() / 4]]

## without=life,calm: the steps after the fit that are left out, to see which one a fault comes from
static func _told(o: Dictionary) -> Dictionary:
	for a in OS.get_cmdline_user_args(): if a.begins_with("without="): for what in a.substr(8).split(","): o[what] = 0
	return o

static func _flat(truth: Array) -> PackedVector3Array:
	var P := PackedVector3Array()
	for st: Sk.State in truth: P.append_array(st.P)
	return P

## What a lens five metres off and a reader of single pictures make of it: 2 px of tremble, depth wrong by a slow 4 cm, a tenth of the joints lost; how.feet: the part of the frames that shows the feet; how.lost: [joint, from, to]
func _film(sk: Sk, truth: Array, s: float, how: Dictionary) -> Dictionary:
	var mid: Vector3 = truth[N / 2].P[sk.index.Hips] * s; var pos := Vector3(mid.x + 0.6, how.get("lens", 1.5), mid.z + 5.2); var aim := Vector3(mid.x, 0.95, mid.z); var view := Basis.looking_at(aim - pos); var mm := 30.0; var k := mm / 36.0 * 1280.0; var blank := func() -> Array: var v := []; v.resize(N); return v
	var p := {"joints": {}, "joint_conf": {}, "px": {}, "head": blank.call(), "eyes": blank.call(), "hips": blank.call(), "body_yaw": blank.call(), "face": {}, "l_fingers": blank.call(), "r_fingers": blank.call(), "l_fingers_px": blank.call(), "r_fingers_px": blank.call(), "l_down": blank.call(), "r_down": blank.call()}
	var wave := rng.randf_range(0.0, TAU); var read := func(x: Vector3, f: int, tremble: float) -> Array:          # -> [px, where the reader puts it]
		var v := view.transposed() * (x - pos); var px := Vector2(640.0 + k * v.x / -v.z, 360.0 - k * v.y / -v.z) + Vector2(rng.randfn(0, tremble), rng.randfn(0, tremble)); var far := -v.z + 0.04 * sin(f * 0.11 + wave) + rng.randfn(0, 0.006)
		return [px, pos + view * Vector3((px.x - 640.0) / k * far, (360.0 - px.y) / k * far, -far)]
	for j: String in NAMES:
		p.joints[j] = blank.call(); p.joint_conf[j] = []; p.px[j] = blank.call(); var seen: float = how.get("feet", 0.9) if j.ends_with("ankle") else 0.9; var lost: Array = how.get("lost", ["", 0, 0])
		for f in N:
			if rng.randf() > seen or (j == lost[0] and f >= lost[1] and f < lost[2]): p.joint_conf[j].append(0.0); continue
			var r: Array = read.call(truth[f].P[sk.index[NAMES[j]]] * s, f, 2.0); p.px[j][f] = [r[0].x, r[0].y]; p.joints[j][f] = [r[1].x, r[1].y, r[1].z]; p.joint_conf[j].append(rng.randf_range(0.55, 0.95))
	for f in N:
		var st: Sk.State = truth[f]; var h: int = sk.index.Head; var R: Basis = st.R[h] * sk.rest_world_rot[h].transposed(); var e: Array = read.call((st.P[h] + R * Perform.EYES) * s, f, 1.0); p.eyes[f] = [e[1].x, e[1].y, e[1].z]
		var yaw := rad_to_deg(atan2(R.z.x, R.z.z)); var pitch := rad_to_deg(asin(clampf(-R.z.y, -1, 1))); var L: Basis = (M.ry(yaw) * M.rx(pitch)).transposed() * R; p.head[f] = [yaw + rng.randfn(0, 1.0), pitch + rng.randfn(0, 1.0), -rad_to_deg(atan2(L.x.y, L.x.x)) + rng.randfn(0, 0.7)]
		var hp: Array = read.call(st.P[sk.index.Hips] * s, f, 3.0); p.hips[f] = [hp[1].x, hp[1].y, hp[1].z]; var H: Basis = st.R[sk.index.Hips] * sk.rest_world_rot[sk.index.Hips].transposed(); p.body_yaw[f] = rad_to_deg(atan2(H.z.x, H.z.z)) + rng.randfn(0, 3.0)
		for side: String in how.get("fingers", ""):          # their 21 points: the wrist, then thumb to little finger
			var hand: String = NAMES[side + "_wrist"]; var pts := [read.call(st.P[sk.index[hand]] * s, f, 0.7)[0]]
			for d: String in ["Thumb", "Index", "Middle", "Ring", "Pinky"]: for i in 4: pts.append(read.call(st.P[sk.index[hand + d + str(i + 1)]] * s, f, 0.7)[0])
			p[side + "_fingers_px"][f] = pts.map(func(v: Vector2) -> Array: return [v.x, v.y])
		for side: String in ["l", "r"]:
			var b: int = sk.index[NAMES[side + "_ankle"]]; if p.joints[side + "_ankle"][f] != null: p[side + "_down"][f] = f > 0 and (st.P[b] as Vector3).distance_to(truth[f - 1].P[b]) * s < 0.006
	var cams := []
	for f in N: cams.append({"pos": [pos.x, pos.y, pos.z], "aim": [aim.x, aim.y, aim.z], "mm": mm, "roll": 0.0})
	return {"fps": 24, "frames": N, "shots": [{"name": "1", "f0": 0, "f1": N}], "camera": cams, "people": {"somebody": p}}
