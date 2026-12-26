extends "res://tests/motion3/lib.gd"
## compiler/{math,skeleton,limbs}.gd against CozyClay's own numbers (ref_joints.mjs).   License: AGPL-3.0-or-later.
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")

func _init() -> void:
	var rigs := {}
	for m: String in ["x-bot-tpose", "y-bot-tpose"]: rigs[m] = Sk.new(load_json("res://addons/godot_clay/motion3/rigs/%s.json" % m))
	var cases: Array = load_json(arg("ref"))
	for i in cases.size():
		var c: Dictionary = cases[i]; var sk: Sk = rigs[c.rig]; var s := sk.rest_state(); var a: Dictionary = c.args
		for t: Array in c.pre: var b: int = sk.index[t[0]]; sk.rotate_subtree(s, b, s.P[b], M.axis_rot(M.v3(t[1]), t[2]))
		var ret: Variant = null
		match c.op:
			"local": var l := sk.to_local(s); ret = l.quats; s = sk.fk(l.quats, l.hips)
			"two_bone": ret = L.two_bone(sk, s, sk.index[a.side + a.names[0]], sk.index[a.side + a.names[1]], sk.index[a.side + a.names[2]], M.v3(a.target), M.v3(a.pole), M.v3(a.bend), a.stop if a.stop else "")
			"orient_foot": L.orient_foot(sk, s, a.side, a.yaw, a.pitch, {"yaw": a.tilt.yaw, "R": M.axis_rot(M.v3(a.tilt.ax), a.tilt.deg)} if a.tilt else null)
			"wrist": L.wrist(sk, s, a.side, a.twist, a.flex)
			"swivel": L.swivel_elbow(sk, s, a.side, a.deg)
			"limit_fold": var f: int = sk.index[a.side + "ForeArm"]; sk.rotate_subtree(s, f, s.P[f], M.axis_rot(Vector3(0, 1, 0.2), a.deg)); L.limit_fold(sk, s, a.side)
			"asked_fold": ret = L.asked_fold(sk, s, a.side, M.v3(a.target))
			"fingers": L.fingers(sk, s, a.side, a.w)
			"palm_point": ret = L.palm_point(sk, a.side, a.g)
			"finger_reach": ret = L.finger_reach(sk, a.side, a.g, a.preset)
		var what := "#%d %s %s" % [i, c.rig, JSON.stringify(a).left(120)]
		for j in s.P.size():
			seen(c.op, "p", (s.P[j] - Vector3(c.P[3 * j], c.P[3 * j + 1], c.P[3 * j + 2])).length(), 1e-4, what)
			for row in 3: for col in 3: seen(c.op, "r", absf(s.R[j][col][row] - c.R[9 * j + 3 * row + col]), 1.7e-4, what)
		worst[c.op].n += 1
		if ret is float: seen(c.op, "v", absf(ret - c.ret), 0.01 if c.op == "asked_fold" else 1e-4, what)
		elif ret is Vector3: seen(c.op, "v", (ret - M.v3(c.ret)).length(), 1e-4, what)
		elif ret is Array:
			for j in ret.size(): for k in 4: seen(c.op, "v", absf(ret[j][k] - c.ret[4 * j + k]), 1e-4, what)
	done("m3 joints")
