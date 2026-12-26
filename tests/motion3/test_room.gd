extends SceneTree
## Arms keep off the trunk (room.gd): an arm pressed into the body comes out as far as a sleeve and a coat need, softly, and an arm that has its room stays exactly where it was.
##   godot --headless --path . -s res://tests/motion3/test_room.gd
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Act := preload("res://addons/godot_clay/motion3/act.gd")
const Filmed := preload("res://addons/godot_clay/motion3/filmed.gd")
const Room := preload("res://addons/godot_clay/motion3/room.gd")
const Written := preload("res://addons/godot_clay/motion3/written.gd")
const N := 72
var fails := 0
func _ok(good: bool, what: String) -> void:
	print("[room] %s  %s" % ["ok  " if good else "FAIL", what]); fails += 0 if good else 1

## The arms turned inwards at the shoulder by `deg` degrees over the frames about 36, a walk from footage that reads them too near.
func _pressed(sk: Sk, out: Dictionary, deg: float) -> void:
	var nj := sk.names.size(); var quats := PackedFloat32Array(); var P := PackedVector3Array()
	for i in N:
		var l: Array[Quaternion] = []
		for j in nj: var o := (i * nj + j) * 4; l.append(Quaternion(out.quats[o], out.quats[o + 1], out.quats[o + 2], out.quats[o + 3]).normalized())
		var st := sk.fk(l, out.hips[i]); var by := deg_to_rad(deg) * exp(-0.5 * ((i - 36) / 5.0) ** 2); var ahead := (st.R[sk.index.Spine2] * sk.rest_world_rot[sk.index.Spine2].transposed()).z.normalized()
		for q: Array in [["Left", -1.0], ["Right", 1.0]]: var a: int = sk.index[q[0] + "Arm"]; sk.rotate_subtree(st, a, st.P[a], Basis(ahead, by * q[1]))
		P.append_array(st.P)
		for q: Quaternion in sk.to_local(st).quats: quats.append_array([q.x, q.y, q.z, q.w])
	out.quats = quats; out.P = P

func _least(sk: Sk, out: Dictionary) -> float:
	var nj := sk.names.size(); var least := INF
	for i in N:
		var l: Array[Quaternion] = []
		for j in nj: var o := (i * nj + j) * 4; l.append(Quaternion(out.quats[o], out.quats[o + 1], out.quats[o + 2], out.quats[o + 3]).normalized())
		for g: float in Room.gaps(sk, sk.fk(l, out.hips[i])): least = minf(least, g)
	return least

## [how deep a hand is in a leg at worst, m; in how many frames by more than 3 mm]
func _in_legs(sk: Sk, out: Dictionary) -> Array:
	var nj := sk.names.size(); var most := 0.0; var count := 0
	for i in N:
		var l: Array[Quaternion] = []
		for j in nj: var o := (i * nj + j) * 4; l.append(Quaternion(out.quats[o], out.quats[o + 1], out.quats[o + 2], out.quats[o + 3]).normalized())
		var d: float = Room.in_legs(sk, sk.fk(l, out.hips[i])).max(); most = maxf(most, d); count += 1 if d > 0.003 else 0
	return [most, count]

## The largest change of speed of either hand between two frames, cm.
func _jerk(sk: Sk, out: Dictionary) -> float:
	var nj := sk.names.size(); var worst := 0.0
	for h: String in ["LeftHand", "RightHand"]:
		var b: int = sk.index[h]
		for i in range(1, N - 1): worst = maxf(worst, (out.P[(i + 1) * nj + b] - out.P[i * nj + b] * 2.0 + out.P[(i - 1) * nj + b]).length() * 100.0)
	return worst

func _initialize() -> void:
	var sk := Sk.new(JSON.parse_string(FileAccess.get_file_as_string("res://addons/godot_clay/motion3/rigs/x-bot-tpose.json"))); var a := Act.new(sk, 1.7, N); a.stand(0, Vector2.ZERO, 30)
	var m := Compile.compile_motion(a.spec, sk, Scene.from_json({"objects": {}}), {"fixes": false}); var out := Filmed.unrolled(sk, m)
	var free := out.duplicate(true); var had := _least(sk, free); var by := Room.run(sk, free, N)
	_ok(had > Room.ROOM and by == 0.0 and free.quats == out.quats, "arms with %.1f cm of air stay as they are (turned by %.2f degrees)" % [had * 100.0, by])
	for deg: float in [10.0, 16.0]:
		var near := out.duplicate(true); _pressed(sk, near, deg); var before := _least(sk, near); var jerk := _jerk(sk, near); by = Room.run(sk, near, N); var after := _least(sk, near)
		_ok(before < 0.01 and after > Room.ROOM - 0.003, "pressed in by %.0f degrees: %.1f cm of air become %.1f (turned by %.1f degrees)" % [deg, before * 100.0, after * 100.0, by])
		_ok(_jerk(sk, near) < jerk + 0.35, "and the hands do not twitch: change of speed %.2f cm a frame at most (%.2f before)" % [_jerk(sk, near), jerk])
	for deg: float in [6.0, 12.0]:          # hands that go into the thighs: standing, and swinging past them in a walk
		for walk: bool in [false, true]:
			var o := out
			if walk: var b := Act.new(sk, 1.7, N); b.arrive(2, Vector2(0.0, 0.0), 0, 0, 2.6, 0.6); o = Filmed.unrolled(sk, Compile.compile_motion(b.spec, sk, Scene.from_json({"objects": {}}), {"fixes": false}))
			var near := o.duplicate(true); _pressed(sk, near, deg); var before := _in_legs(sk, near); var jerk := _jerk(sk, near); by = Room.run(sk, near, N); var after := _in_legs(sk, near)
			_ok(before[0] > 0.01 and after[0] < 0.004, "%s, hands %.0f mm in a thigh (%d frames): %.1f mm after (%d frames, turned by %.1f degrees)" % ["walking" if walk else "standing", before[0] * 1000.0, before[1], after[0] * 1000.0, after[1], by])
			_ok(_jerk(sk, near) < jerk + 0.5, "   and they do not twitch: change of speed %.2f cm a frame at most (%.2f before)" % [_jerk(sk, near), jerk])
	for seed_: int in [1, 2, 3]:          # arms with nothing to do hang beside the body, the back of the hand turned a little to the front; an arm that is led stays where it is put
		var b := Act.new(sk, 1.7, N); b.stand(0, Vector2.ZERO, 30); b.hand_at(20, 40, "r", "up", Vector3(-0.25, 1.25, 0.45)); var hung := Written.body(sk, b, N, seed_); var kept := Written.body(sk, b, N, seed_, {"hang": false}); var nj := sk.names.size(); var apart := 0.0; var wide := 0.0; var turned := 0.0
		for i in N:
			var P := func(o: Dictionary, j: String) -> Vector3: return o.P[i * nj + sk.index[j]]
			var x: Vector3 = (P.call(hung, "LeftArm") - P.call(hung, "RightArm") as Vector3).normalized(); var d: Vector3 = (P.call(hung, "LeftForeArm") - P.call(hung, "LeftArm") as Vector3).normalized(); wide = maxf(wide, rad_to_deg(asin(d.dot(x))))
			var thumb: Vector3 = (P.call(hung, "LeftHandIndex1") - P.call(hung, "LeftHandPinky1") as Vector3).normalized(); turned = maxf(turned, rad_to_deg(asin(clampf(-thumb.dot(x), -1.0, 1.0))))
			if i >= 40: apart = maxf(apart, (P.call(hung, "RightHand") as Vector3).distance_to(P.call(kept, "RightHand")))
		_ok(wide < 12.0 and turned > 8.0 and turned < 45.0 and apart < 0.02 and _in_legs(sk, hung)[0] < 0.004, "hanging, person %d: upper arm out by %.0f degrees at most, hand turned in by %.0f, %.1f mm in a leg; a led hand moves %.1f mm" % [seed_, wide, turned, _in_legs(sk, hung)[0] * 1000.0, apart * 1000.0])
	print("[room] FAILS=%d" % fails); quit(fails)
