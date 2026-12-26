extends "res://tests/motion3/lib.gd"
## body, compiler/{arm_orient,wrist_clamp,hold}.gd against CozyClay's own numbers (ref_hands.mjs).   License: AGPL-3.0-or-later.
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const B := preload("res://addons/godot_clay/motion3/body.gd")
const H := preload("res://addons/godot_clay/motion3/compiler/hold.gd")
const WC := preload("res://addons/godot_clay/motion3/compiler/wrist_clamp.gd")

func palm(sk: Sk, s: Sk.State, side: String) -> Dictionary: return {"pos": s.P[sk.index[side + "HandMiddle1"]], "R": L.palm_axes(sk, s, side)}
func goal(sk: Sk, s: Sk.State, a: Dictionary) -> Dictionary: return {"pos": M.v3(a.pos), "R": M.axis_rot(M.v3(a.ax), a.deg) * palm(sk, s, a.side).R}

func _init() -> void:
	var rigs := {}
	for m: String in ["x-bot-tpose", "y-bot-tpose"]: rigs[m] = Sk.new(load_json("res://addons/godot_clay/motion3/rigs/%s.json" % m))
	var cases: Array = load_json(arg("ref"))
	for i in cases.size():
		var c: Dictionary = cases[i]; var sk: Sk = rigs[c.rig]; var s := sk.rest_state(); var a: Dictionary = c.args; var ret: Variant = null
		for t: Array in c.pre: var b: int = sk.index[t[0]]; sk.rotate_subtree(s, b, s.P[b], M.axis_rot(M.v3(t[1]), t[2]))
		match c.op:
			"distance": ret = a.pts.map(func(p: Array) -> Array: var d := B.body_distance(B.body_for(sk), s, M.v3(p)); return [d.x, d.y])
			"keep_out": var w: Dictionary = B.wrist_body(sk); ret = a.pts.map(func(p: Array) -> Array: var o := B.keep_out(w.body, sk, s, M.v3(p), B.HAND_CLEAR, w.skip); return [o.x, o.y, o.z])
			"limb_depth":
				var body := B.body_for(sk); var ks: Array = body.skip.keys(); ks.sort()
				ret = ks.map(func(k: int) -> Array: var d := B.limb_depth(body, sk, s, k); return [d.depth, d.into])
			"clamp_wrist":
				var h: int = sk.index[a.side + "Hand"]; sk.rotate_subtree(s, h, s.P[h], M.axis_rot(M.v3(a.ax), a.deg)); var o: Variant = WC.clamp_wrist(sk, s, a.side)
				if o != null: ret = [o.need.twist, o.got.twist, o.need.flex, o.got.flex, o.need.dev, o.got.dev]
			"hold_hand":
				var diag := {"arm_miss_x": 0.01}
				H.hold_hand(sk, s, a.side, {"w": a.w, "palm": goal(sk, s, a), "measure": func(q: Sk.State) -> Dictionary: return palm(sk, q, a.side), "pole": M.v3(a.pole) if a.pole else null, "pin": a.pin, "comfort": a.comfort}, Vector3(0, 0, -1), diag, "x")
				var d: Dictionary = diag.hold_x; ret = [d.miss, d.twist, d.flex, d.dev, d.swivel, d.get("fold", -1.0), diag.arm_miss_x]
			"hold_cost": ret = [H.hold_cost(sk, s, a.side, goal(sk, s, a), palm(sk, s, a.side), a.shoulder)]
		var what := "#%d %s %s" % [i, c.rig, JSON.stringify(a).left(90)]
		for j in s.P.size():
			seen(c.op, "p", (s.P[j] - Vector3(c.P[3 * j], c.P[3 * j + 1], c.P[3 * j + 2])).length(), 1e-4, what)
			for row in 3: for col in 3: seen(c.op, "r", absf(s.R[j][col][row] - c.R[9 * j + 3 * row + col]), 1.7e-4, what)
		worst[c.op].n += 1
		if (ret == null) != (c.ret == null): seen(c.op, "v", INF, 0, what)
		elif ret != null: _values(c.op, ret, c.ret, 1e-4 if c.op in ["distance", "keep_out", "limb_depth"] else 0.01, what)
	done("m3 hands")

func _values(op: String, got: Array, want: Array, tol: float, what: String) -> void:
	for k in want.size():
		if want[k] is Array: _values(op, got[k], want[k], tol, "%s [%d]" % [what, k])
		else: seen(op, "v", absf(got[k] - want[k]) / maxf(1.0, absf(want[k])), tol, "%s [%d] %s want %s" % [what, k, got[k], want[k]])
