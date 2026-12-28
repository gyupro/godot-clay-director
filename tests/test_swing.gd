extends SceneTree
## Hair and cloth that swing (swing/swing.gd): the compiled part against the script to the last bit, nothing stretches, nothing goes through the floor.
## License: AGPL-3.0-or-later (godot_clay). godot --headless --path . -s res://tests/test_swing.gd
const Swing := preload("res://addons/godot_clay/swing/swing.gd")
const Native := preload("res://addons/godot_clay/native/native.gd")
const BONES := [["Hips", "", Vector3(0, 0.95, 0)], ["Spine", "Hips", Vector3(0, 1.03, 0)], ["Spine1", "Spine", Vector3(0, 1.20, 0)], ["Spine2", "Spine1", Vector3(0, 1.32, 0)], ["Neck", "Spine2", Vector3(0, 1.47, -0.03)],
	["Head", "Neck", Vector3(0, 1.60, -0.01)], ["LeftShoulder", "Spine2", Vector3(0.035, 1.45, -0.034)], ["LeftArm", "LeftShoulder", Vector3(0.152, 1.44, -0.055)], ["LeftForeArm", "LeftArm", Vector3(0.43, 1.44, -0.055)],
	["LeftHand", "LeftForeArm", Vector3(0.70, 1.44, -0.055)], ["RightShoulder", "Spine2", Vector3(-0.035, 1.45, -0.034)], ["RightArm", "RightShoulder", Vector3(-0.152, 1.44, -0.055)], ["RightForeArm", "RightArm", Vector3(-0.43, 1.44, -0.055)],
	["RightHand", "RightForeArm", Vector3(-0.70, 1.44, -0.055)], ["LeftUpLeg", "Hips", Vector3(0.08, 0.93, 0)], ["LeftLeg", "LeftUpLeg", Vector3(0.082, 0.53, 0)], ["RightUpLeg", "Hips", Vector3(-0.08, 0.93, 0)], ["RightLeg", "RightUpLeg", Vector3(-0.082, 0.53, 0)]]
var fails := 0

func _ok(good: bool, what: String) -> void:
	if not good: fails += 1; print("[swing] FAIL ", what)

func _ring(rows: int, cols: int, top: float, step: float, r0: float, r1: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for r in rows: for c in cols: var a := TAU * c / cols; var w := lerpf(r0, r1, float(r) / (rows - 1)); out.append(Vector3(sin(a) * w, top - r * step, cos(a) * w))
	return out

func _figure() -> RefCounted:
	var skel := Skeleton3D.new(); root.add_child(skel); var at := {}
	for b: Array in BONES: var i := skel.add_bone(b[0]); at[b[0]] = b[2]; skel.set_bone_parent(i, skel.find_bone(b[1])); skel.set_bone_rest(i, Transform3D(Basis(), (b[2] as Vector3) - at.get(b[1], Vector3.ZERO)))
	var sw: RefCounted = Swing.new(skel)
	sw.add_sheet("skirt", 6, 20, _ring(6, 20, 1.02, 0.09, 0.15, 0.30), range(20).map(func(_c: int) -> Dictionary: return {"Hips": 1.0}), true)
	sw.add_sheet("cape", 6, 14, _open(6, 14), range(14).map(func(_c: int) -> Dictionary: return {"Spine2": 1.0}), false, {"under": ["skirt"]})
	for k in 5:
		var x := (k - 2) * 0.035; var lock := PackedVector3Array()
		for r in 11: lock.append(Vector3(x * (1.0 + r * 0.08), 1.70 - r * 0.045, -0.11 - 0.006 * r))
		sw.add_chain("lock%d" % k, lock, "Head", {"under": ["cape"]})
	return sw

func _open(rows: int, cols: int) -> PackedVector3Array:      # over the shoulders and the back, open in front
	var out := PackedVector3Array()
	for r in rows: for c in cols: var a := lerpf(0.7, TAU - 0.7, float(c) / (cols - 1)); var w := 0.13 + 0.035 * r; out.append(Vector3(sin(a) * w, 1.44 - r * 0.07, cos(a) * w - 0.02))
	return out

func _poses(sw: RefCounted, n: int, cut: int) -> Array:
	var out := []; var stand: Array = sw._stand
	for f in n:
		var t := f / 24.0; var q := []
		for j in stand.size(): q.append(((stand[j] as Quaternion) * Quaternion(Vector3(sin(j * 1.7), cos(j * 2.3), sin(j * 0.9 + 1.0)).normalized(), 0.2 * sin(t * (2.0 + 0.3 * (j % 5)) + j))).normalized())
		q[0] = Quaternion(Vector3.UP, t * 1.4 + (2.2 if f >= cut else 0.0)); q[5] = Quaternion(Vector3.UP, 0.9 * sin(t * 2.6)); out.append([q, Vector3(0.3 * sin(t), 0.95 + 0.06 * absf(sin(t * 3.0)), 0.5 * t)])
	return out

func _initialize() -> void:
	var compiled := Native.core() != null; if not compiled: print("[swing] the compiled part is not here: only the script is looked at")
	for wind: Vector3 in [Vector3.ZERO, Vector3(1.5, 0.0, 0.6)]:
		var sw := _figure(); sw.wind = wind; var poses := _poses(sw, 72, 40); Native.on = false; _ok(sw.bake(poses, [40]), "bake"); var by_script: float = sw.took; var was := {}
		for k: String in sw.nets: was[k] = [sw.nets[k].H.duplicate(), sw.nets[k].R.duplicate()]
		for k: String in sw.nets:
			var net: Object = sw.nets[k]; var least := 9.0; var most := 0.0; var low := 9.0
			for i in net.H.size():
				low = minf(low, net.H[i].y); var c: int = i % net.n; if c >= net.cols: var l: float = net.H[i].distance_to(net.H[i - net.cols]) / net.LV[c]; least = minf(least, l); most = maxf(most, l)
			_ok(least > 0.97 and most < 1.03, "%s: a piece is %.3f to %.3f of its length" % [k, least, most]); _ok(low > 0.0, "%s: %.3f m, under the floor" % [k, low])
		if not compiled: continue
		Native.on = true; sw.bake(poses, [40]); var off := 0
		for k: String in sw.nets: for i in sw.nets[k].H.size(): if sw.nets[k].H[i] != was[k][0][i] or sw.nets[k].R[i] != was[k][1][i]: off += 1
		_ok(off == 0, "%d points of the compiled part are not the script's" % off); print("[swing] 72 frames, wind %.1f m/s: script %.2f s, compiled %.3f s" % [wind.length(), by_script, sw.took])
	print("[swing] DONE fails=%d" % fails); quit(1 if fails else 0)
