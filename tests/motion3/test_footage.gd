extends SceneTree
## footage.gd on a small capture made here: two people, two shots, one of them in the second shot only.   License: AGPL-3.0-or-later.
##   godot --headless --path . -s res://tests/motion3/test_footage.gd
const Footage := preload("res://addons/godot_clay/motion3/footage.gd")
const Clean := preload("res://addons/godot_clay/motion3/capture_clean.gd")
const JOINTS := {"head": [0, 1.60, 0.0], "neck": [0, 1.42, -0.03], "l_shoulder": [0.14, 1.36, -0.05], "r_shoulder": [-0.14, 1.36, -0.05], "l_elbow": [0.20, 1.09, -0.08], "r_elbow": [-0.20, 1.09, -0.08], "l_wrist": [0.21, 0.83, 0.0], "r_wrist": [-0.21, 0.83, 0.0],
	"l_hip": [0.08, 0.92, 0], "r_hip": [-0.08, 0.92, 0], "l_knee": [0.09, 0.50, 0.01], "r_knee": [-0.09, 0.50, 0.01], "l_ankle": [0.10, 0.08, -0.03], "r_ankle": [-0.10, 0.08, -0.03]}
const N := 48
var fails := 0
func _ok(good: bool, what: String) -> void: fails += int(not good); print("%s  %s" % ["PASS" if good else "FAIL", what])

## Somebody who stands at x and sways a little, seen in the frames from .. to (to excluded).
func _person(x: float, from: int, to: int) -> Dictionary:
	var none := func() -> Array: var v := []; v.resize(N); return v
	var p := {"joints": {}, "joint_conf": {}, "px": {}, "face": {}}
	for k: String in ["head", "eyes", "hips", "body_yaw", "l_fingers", "r_fingers", "l_fingers_px", "r_fingers_px", "l_down", "r_down"]: p[k] = none.call()
	for j: String in JOINTS:
		p.joints[j] = none.call(); p.px[j] = none.call(); p.joint_conf[j] = []
		for f in N:
			var on := f >= from and f < to; p.joint_conf[j].append(0.9 if on else 0.0)
			if on: var v: Array = JOINTS[j]; p.joints[j][f] = [x + v[0] + 0.01 * sin(f * 0.1) * v[1], v[1], v[2]]; p.px[j][f] = [640.0 + (x + v[0]) * 300.0, 360.0 - (v[1] - 1.0) * 300.0]
	for f in range(from, to): p.head[f] = [0.0, 0.0, 0.0]; p.eyes[f] = [x + 0.016 * sin(f * 0.1), 1.67, 0.08]; p.hips[f] = [x, 0.97, 0.0]; p.body_yaw[f] = 0.0
	return p

## Five at the back whom nobody measured: they stand each their own way, and none like a photograph.
func _bystanders() -> void:
	if not Footage.new({}).has_method("bystander"): _ok(false, "nobody makes bystanders"); return
	var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Footage.RIG)); var sk: Object = Footage.Sk.new(rig); var nj: int = sk.names.size(); var stand := []; var still := INF; var walks := 0.0; var bad := ""
	for k in 5:
		var out: Dictionary = Footage.new({}).call("bystander", sk, 1.70, Vector2(k * 0.8, 0.0), 10.0, 53, hash("extra%d" % k)); if out.get("error", "") != "": _ok(false, out.error); return
		var pose := PackedVector3Array(); for j in nj: pose.append((out.P[j] - out.P[0] * Vector3(1, 0, 1)) * out.scale)
		stand.append(pose); var head: int = sk.index.Head; var way := 0.0; for f in range(1, 53): way += (out.P[f * nj + head] - out.P[(f - 1) * nj + head]).length() * out.scale * 100.0
		still = minf(still, way / 53.0 * 24.0)
		for side: String in ["LeftFoot", "RightFoot"]: var b: int = sk.index[side]; for f in 53: walks = maxf(walks, (out.P[f * nj + b] - out.P[b]).length() * out.scale * 100.0)
		for r: Dictionary in Footage.Posture.check(sk, out.P, nj): bad += " " + Footage.Posture.line(r)
	var alike := INF
	for a in 5:
		for b in a:
			var most := 0.0; for j in nj: most = maxf(most, stand[a][j].distance_to(stand[b][j]) * 100.0)
			alike = minf(alike, most)
	_ok(alike > 3.0, "five bystanders stand each their own way: the two most alike are %.1f cm apart at some joint (over 3)" % alike); _ok(still > 0.3, "none stands like a photograph: the stillest head goes %.2f cm a second (over 0.3)" % still)
	_ok(walks < 1.0, "their feet stay: %.2f cm (under 1)" % walks); _ok(bad == "", "and no arm or leg is wrong:%s" % bad)

## The same for those who sit, on a chair and on a wall, with and without a word about where they look: hands on the thighs, soles where they were, and something always moves.
func _sitters() -> void:
	if not Footage.new({}).has_method("seated"): _ok(false, "nobody makes bystanders who sit"); return
	var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Footage.RIG)); var sk: Object = Footage.Sk.new(rig); var nj: int = sk.names.size(); var n := 96; var still := INF; var chest := INF; var walks := 0.0; var bad := ""; var lap := 0.0; var into := -INF; var heads := INF; var leap := 0.0
	for k in 6:
		var x := {} if k % 2 else {"head": [[0, 30, 6], [95, 34, 6]]}; var seat: float = [0.45, 0.85, 0.15][k % 3]
		var out: Dictionary = Footage.new({}).call("seated", sk, 1.62 + 0.04 * k, Vector2(k * 0.8, 0.0), 10.0, seat, 0.42, 0.0, n, hash("sits%d" % k), x); if out.get("error", "") != "": _ok(false, out.error); return
		var at := func(j: String, f: int) -> Vector3: return out.P[f * nj + sk.index[j]] * out.scale * 100.0
		var way := func(j: String, a: int, b: int) -> float: return range(a, b).reduce(func(t: float, f: int) -> float: return t + (at.call(j, f + 1) - at.call(j, f)).length(), 0.0)
		for a in range(0, n - 49, 24): still = minf(still, way.call("Head", a, a + 48) / 2.0); chest = minf(chest, range(a, a + 48).map(func(f: int) -> float: return (at.call("Neck", f) - at.call("Neck", a)).length()).max())
		for side: String in ["Left", "Right"]:
			for f in n:
				walks = maxf(walks, (at.call(side + "Foot", f) - at.call(side + "Foot", 0)).length()); var h: Vector3 = at.call(side + "UpLeg", f); var ab: Vector3 = at.call(side + "Leg", f) - h; var u: float = clampf((at.call(side + "Hand", f) - h).dot(ab) / ab.length_squared(), 0.0, 1.0); var d: float = (at.call(side + "Hand", f) - h - ab * u).length()
				lap = maxf(lap, d); into = maxf(into, 8.5 - 2.5 * u - d); if f > 0 and f < n - 1: leap = maxf(leap, maxf((at.call(side + "Hand", f + 1) - 2.0 * at.call(side + "Hand", f) + at.call(side + "Hand", f - 1)).length(), 2.0 * (at.call("Head", f + 1) - 2.0 * at.call("Head", f) + at.call("Head", f - 1)).length()))
		for r: Dictionary in Footage.Posture.check(sk, out.P, nj): bad += " " + Footage.Posture.line(r)
	_ok(still > 0.3 and chest > 0.5, "who sits and was not read lives: the stillest head goes %.2f cm a second (over 0.3), the stillest collar is %.2f cm elsewhere within two (over 0.5)" % [still, chest]); _ok(walks < 1.0, "their feet stay: %.2f cm (under 1)" % walks)
	_ok(lap < 18.0 and into < 1.0, "their hands lie on the thighs: at most %.1f cm from the bone (18), %.1f cm inside (under 1)" % [lap, into]); _ok(leap < 1.0 and bad == "", "nothing jerks (%.2f cm, under 1) and no arm or leg is wrong:%s" % [leap, bad])

## Whether somebody sits is read in each shot. Who is told to have a seat and goes through the shot goes.
func _seats() -> void:
	var stands := _hips(0.90, 0.0, 0.42); var walks := _hips(0.90, 0.04, 0.42); var chair := _hips(0.55, 0.0, 0.05); var wall := _hips(0.98, 0.0, 0.05); var got := []
	for q: Array in [[stands, 0.15], [walks, 0.15], [stands, null], [chair, null], [chair, 0.45], [wall, null], [wall, 0.85], [stands, 0.80]]: got.append(Footage.Filmed.new(Footage.new({}).rig).call("sits", q[0], 0, 48, 1.7, q[1]))
	_ok(got == [false, false, false, true, true, true, true, true], "who stands or walks does not sit, though they are said to; who sits on a chair or on a wall does, though nobody says so; and where both would do, what is said counts: %s" % [got])

## Hands nobody saw: made-up ones do not reach into the picture beside a body that is outside of it; and the hand of one in front, lost and then read faintly in one behind, goes back.
func _hands() -> void:
	var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Footage.RIG)); var sk: Object = Footage.Sk.new(rig); var nj: int = sk.names.size(); var most := 0; var in_all := 0; var lens := func(pos: Vector3, aim: Vector3) -> Dictionary: return {"pos": [pos.x, pos.y, pos.z], "aim": [aim.x, aim.y, aim.z], "mm": 35.0, "roll": 0.0}
	var seen := func(c: Dictionary, p: Vector3) -> Vector2: var pos := Vector3(c.pos[0], c.pos[1], c.pos[2]); var v := (p - pos) * Basis.looking_at(Vector3(c.aim[0], c.aim[1], c.aim[2]) - pos); return Vector2(v.x, v.y) / -v.z * float(c.mm) / 36.0 * 1280.0 + Vector2(640.0, 0.0)
	var takes_lens := (Footage as Script).get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "bystander" and m.args.size() > 8)
	for k in 12:          # looked at from the side, so that the picture's edge is a hand's breadth before the chest
		var cams := []; for f in 48: cams.append(lens.call(Vector3(4.0, 1.1, 0.16 + 4.0 * 18.0 / 35.0), Vector3(0.0, 1.1, 0.16 + 4.0 * 18.0 / 35.0)))
		var a := [sk, 1.70, Vector2.ZERO, 0.0, 48, hash("edge%d" % k), {}, 0]; if takes_lens: a.append(cams)
		var out: Dictionary = Footage.new({}).callv("bystander", a); if out.get("error", "") != "": _ok(false, out.error); return
		var n := 0
		for f in 48:
			var x := func(j: String) -> float: return seen.call(cams[f], out.P[f * nj + sk.index[j]] * out.scale).x
			var inside := func(v: float) -> bool: return v > 0.0 and v < 1280.0
			n += int(not inside.call(x.call("Spine2")) and (inside.call(x.call("LeftHand")) or inside.call(x.call("RightHand"))))
		most = maxi(most, n); in_all += int(n > 2)
	_ok(most <= 2, "of 12 bystanders right outside of the picture %d reach into it with a hand, the worst in %d of 48 frames (2 allowed)" % [in_all, most])
	var cap := func(conf: float) -> Dictionary:
		var c := {"fps": 24, "frames": N, "shots": [{"name": "1", "f0": 0, "f1": N}], "camera": [], "people": {"near": _person(0.0, 0, N), "far": _person(0.35, 0, N)}}
		for f in N: c.camera.append(lens.call(Vector3(0.1, 1.4, 4.0), Vector3(0.1, 1.2, 0.0)))
		for list: Array in [c.people.far.eyes, c.people.far.hips] + c.people.far.joints.values(): for f in N: list[f][2] -= 0.6
		var o: Dictionary = c.people.near; var b: Dictionary = c.people.far
		for f in N:
			var hand := Vector3(0.22 + 0.004 * f, 1.35, 0.15); o.joints.l_wrist[f] = [hand.x, hand.y, hand.z]; var at: Vector2 = seen.call(c.camera[f], hand); b.joints.r_wrist[f] = null; b.px.r_wrist[f] = null; b.joint_conf.r_wrist[f] = 0.0
			for w: Dictionary in [o, b]: for j: String in ["neck", "head", "l_wrist"]: var q: Array = w.joints[j][f]; var v: Vector2 = seen.call(c.camera[f], Vector3(q[0], q[1], q[2])); w.px[j][f] = [v.x, 360.0 - v.y]
			if f >= 30: b.joints.r_wrist[f] = [hand.x, hand.y, hand.z - 0.7]; b.px.r_wrist[f] = [at.x, 360.0 - at.y]; b.joint_conf.r_wrist[f] = conf
			if f >= 30: o.joints.l_wrist[f] = null; o.px.l_wrist[f] = null; o.joint_conf.l_wrist[f] = 0.0
		Clean.new(c).clean(); return c
	var lent: Dictionary = cap.call(0.3); var own: Dictionary = cap.call(0.85); var back := range(31, 40).filter(func(f: int) -> bool: return lent.people.far.joints.r_wrist[f] == null and lent.people.near.joints.l_wrist[f] != null).size(); var kept := range(31, 40).filter(func(f: int) -> bool: return own.people.far.joints.r_wrist[f] != null).size()
	_ok(back == 9 and kept == 9, "a hand lost in front and read faintly in who stands behind goes back to its owner in %d of 9 frames; one that is read surely there stays in %d of 9" % [back, kept])

## Hips that high, going that far a frame, the knees that much lower.
func _hips(high: float, goes: float, knees: float) -> Dictionary:
	var p := {"hips": [], "joints": {"l_knee": [], "r_knee": []}}
	for f in 48:
		p.hips.append([0.0, high, f * goes])
		for k: String in ["l_knee", "r_knee"]: p.joints[k].append([0.0, high - knees, f * goes + 0.3])
	return p

func _initialize() -> void:
	var cams := []; for f in N: cams.append({"pos": [0, 1.4, 4.0], "aim": [0, 1.2, 0], "mm": 35.0, "roll": 0.0})
	var cap := {"fps": 24, "frames": N, "shots": [{"name": "1", "f0": 0, "f1": 20}, {"name": "2", "f0": 20, "f1": N}], "camera": cams, "people": {"anna": _person(-0.4, 0, N), "bert": _person(0.4, 20, N)}}
	_ok(Footage.check(cap) == "", "the capture is sound: \"%s\"" % Footage.check(cap)); var made := Footage.new(cap); var takes := made.run()
	_ok(takes.has("anna") and takes.has("bert"), "a take for both: %s %s" % [takes.keys(), made.warnings])
	if takes.size() == 2:
		_ok((takes.anna.shown as PackedByteArray).count(1) == N, "one is there all through: %d frames" % (takes.anna.shown as PackedByteArray).count(1)); _ok((takes.bert.shown as PackedByteArray).count(1) == N - 20 and takes.bert.shown[19] == 0 and takes.bert.shown[20] == 1, "the other from the second shot on: %d frames" % (takes.bert.shown as PackedByteArray).count(1))
		_ok(takes.bert.quats.size() == N * int(takes.bert.joints) * 4 and takes.bert.hips.size() == N, "and the take is as long as the clip")
	_bystanders(); _sitters(); _seats(); _hands()
	print("[footage] FAILS=%d" % fails); quit(mini(fails, 100))
