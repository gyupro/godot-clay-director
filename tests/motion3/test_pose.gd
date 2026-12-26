extends "res://tests/motion3/lib.gd"
## compiler/{pose,finger_close}, shapes and qa/geometry.gd against CozyClay's own numbers (ref_pose.mjs).   License: AGPL-3.0-or-later.
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const P := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const B := preload("res://addons/godot_clay/motion3/body.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Sh := preload("res://addons/godot_clay/motion3/shapes.gd")

func palm(sk: Sk, s: Sk.State, side: String) -> Dictionary: return {"pos": s.P[sk.index[side + "HandMiddle1"]], "R": L.palm_axes(sk, s, side)}
func opt(v: Variant) -> Variant: return M.v3(v) if v is Array else v

func hooks(sk: Sk, h: Dictionary, o: Dictionary) -> Dictionary:
	var wb: Dictionary = B.wrist_body(sk)
	for k: String in ["l", "r"]: if h[k].get("grasp"): h[k].grasp.entries = h[k].grasp.entries.map(entry)
	var out := {"hand_target": func(k: String, _s: Sk.State, _d: Dictionary) -> Variant: return M.v3(h[k].target), "push": func(k: String) -> Variant: return opt(h[k].get("push")), "skin_push": func(k: String) -> Variant: return opt(h[k].get("skin")),
		"swivel": func(k: String) -> Variant: return h[k].get("swivel"), "fk_arm": func(k: String) -> Variant: return h[k].get("fk"), "soft_reach": o.soft, "fold_free": o.foldFree, "held_shapes": func(k: String, _s: Sk.State) -> Variant: return h[k].get("grasp"),
		"hold": func(k: String, s: Sk.State) -> Variant:
			var q: Variant = h[k].get("hold"); var side: String = P.SIDES[k]
			return {"w": q.w, "palm": {"pos": M.v3(q.pos), "R": M.axis_rot(M.v3(q.ax), q.deg) * palm(sk, s, side).R}, "measure": func(z: Sk.State) -> Dictionary: return palm(sk, z, side)} if q else null}
	if o.keep: out.keep_out = func(_k: String, s: Sk.State, t: Vector3) -> Vector3: return B.keep_out(wb.body, sk, s, t, B.HAND_CLEAR, wb.skip)
	return out

func entry(e: Dictionary) -> Dictionary:
	return {"renderer": e.renderer, "pos": M.v3(e.pos), "half": M.v3(e.half), "R": Basis(M.v3(e.R[0]), M.v3(e.R[1]), M.v3(e.R[2])).transposed()}

# A finger closes by 8 halvings of up to 70 degrees: the original's own answer is good to 0.27 degrees (0.005), and a depth
# within rounding of the touching depth may fall on either side of a halving.
# Everything else is held to 0.01 degrees.
func _init() -> void:
	var rigs := {}; var us := 0; var frames := 0
	for m: String in ["x-bot-tpose", "y-bot-tpose"]: rigs[m] = Sk.new(load_json("res://addons/godot_clay/motion3/rigs/%s.json" % m))
	var cases: Array = load_json(arg("ref"))
	for i in cases.size():
		var c: Dictionary = cases[i]; var sk: Sk = rigs[c.rig]; var hk := hooks(sk, c.h, c.opts) if c.get("h") else {}; var t0 := Time.get_ticks_usec()
		var out := P.pose(sk, c.c, hk); var s: Sk.State = out.s; var what := "#%d %s" % [i, c.rig]; us += Time.get_ticks_usec() - t0; frames += 1
		for j in s.P.size():
			seen(c.op, "p", (s.P[j] - Vector3(c.P[3 * j], c.P[3 * j + 1], c.P[3 * j + 2])).length(), 1e-4, what + " joint " + (sk.names[j] if j < sk.names.size() else str(j)))
			for row in 3: for col in 3: seen(c.op, "r", absf(s.R[j][col][row] - c.R[9 * j + 3 * row + col]), 0.005 if c.op == "pose+grasp" else 1.7e-4, what)
		worst[c.op].n += 1
		if c.op == "geometry":
			var es: Array = c.es.map(entry); var pts: Array = c.pts.map(func(p: Array) -> Vector3: return M.v3(p)); var got: Array = []; var put := func(v: Vector3) -> void: got.append_array([v.x, v.y, v.z])
			for q: String in ["Left", "Right"]: for v: Vector3 in G.sole_points(sk, s, q).values(): put.call(v)
			for f: Array in G.finger_capsules(sk, s, "Left"): put.call(f[1]); put.call(f[2]); got.append(f[3])
			got.append_array([G.ankle_y(sk), G.head_depth(sk, s, s.P[sk.index.Head] + Vector3.ONE * 0.03), G.seg_dist(s.P[5], s.P[9], s.P[20], s.P[30])])
			for e: Dictionary in es: for p: Vector3 in pts: got.append(Sh.signed_distance(e, p)); put.call(Sh.normal_at(e, p)); put.call(Sh.closest_point(e, p)); got.append(G.sd_box(p, e))
			if got.size() != c.ret.size(): seen(c.op, "v", INF, 0, "%d values, want %d" % [got.size(), c.ret.size()]); continue
			for k in got.size(): seen(c.op, "v", absf(got[k] - c.ret[k]), 1e-4, "%s [%d]" % [what, k])
			continue
		for k: String in c.diag:
			var want: Variant = c.diag[k]; var got: Variant = out.diag.get(k)
			if got == null: seen(c.op, "v", INF, 0, what + " no " + k)
			elif k.begins_with("closed"): seen(c.op, "v", 0.0 if got == Array(want, TYPE_STRING, "", null) else INF, 0, "%s %s %s want %s" % [what, k, got, want])
			elif want is Array: for q in 5: seen(c.op, "v", absf([got.miss, got.twist, got.flex, got.dev, got.swivel][q] - want[q]) / maxf(1, absf(want[q])), 0.01, "%s %s[%d] %s want %s" % [what, k, q, [got.miss, got.twist, got.flex, got.dev, got.swivel], want])
			else: seen(c.op, "v", absf(got - want) / maxf(1, absf(want)), 1e-4, what + " " + k)
		if out.diag.size() != c.diag.size(): seen(c.op, "v", INF, 0, "%s diag %s want %s" % [what, out.diag.keys(), c.diag.keys()])
	print("[m3 pose] %.2f ms a pose" % (us / 1000.0 / frames))
	done("m3 pose")
