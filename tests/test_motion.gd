extends SceneTree
## tests/test_motion.gd — the motion system on the demo sheet (headless).   godot --headless --path . -s res://tests/test_motion.gd
## License: AGPL-3.0-or-later (godot_clay).
##   determinism   every frame posed in film order == the same frames posed in a scrambled order (every bone, bitwise)
##   foot plant    a planted foot moves < 1 mm during its stance (frames where a clip owns the legs are left out)
##   sanity        no NaN, the legs keep their length (no stretched joints), the seat is reached, the hand is on the box
##   camera        subject(id, f) is pure (no pose needed), matches the posed root, and moves when the figure does
const ClayMotion := preload("res://addons/godot_clay/motion/clay_motion.gd")

var fails := 0


func check(ok: bool, what: String) -> void:
	print("[motion] ", "ok   " if ok else "FAIL ", what)
	if not ok:
		fails += 1


func _initialize() -> void:
	await process_frame
	var sheet := ClayMotion.load_sheet("res://demo/motion_demo.json")
	for p: Dictionary in sheet.get("props", []):
		if p.get("surface", false):
			if not sheet.has("surfaces"):
				sheet["surfaces"] = {}
			sheet.surfaces[p.id] = {"pos": [p.pos[0], p.pos[1] + p.size[1] * 0.5, p.pos[2]], "size": p.size, "yaw": deg_to_rad(float(p.get("rot", 0.0)))}
	var world := Node3D.new()
	root.add_child(world)
	var m := ClayMotion.new()
	var before: Dictionary = m.subject("hero", 100) if m.actors.has("hero") else {}
	m.setup(sheet, {}, world)
	var a: RefCounted = m.actors["hero"]
	if not a.rigged:
		print("[motion] skipped: no mannequin file (COZYCLAY is not set): the figure is a proxy")
		quit(0)
		return
	var have_clips: bool = a.layers.size() > 0
	print("[motion] clips: ", a.layers.map(func(l): return "%s=%s" % [l.kind, l.clip.name]), "" if have_clips else "  (none: bash tools/fetch_anims.sh)")
	var fr := m.frame_range()
	var sk: Skeleton3D = a.sk
	var pure := {}
	for f in range(fr[0], fr[1] + 1):
		pure[f] = m.subject("hero", f)                  # asked before any frame is posed
	var snap := func() -> Array:
		var o: Array = [a.figure.transform]
		for b in sk.get_bone_count():
			o.append(sk.get_bone_global_pose(b))
		return o
	var seq := {}
	var clip_w := {}
	for f in range(fr[0], fr[1] + 1):
		m.apply(f)
		seq[f] = snap.call()
		clip_w[f] = float(a._mix(float(f)).legs)
	# ---- determinism
	var order: Array = range(fr[0], fr[1] + 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: int = order[i]
		order[i] = order[j]
		order[j] = t
	var diff := 0
	var worst := 0.0
	for f: int in order:
		m.apply(f)
		var r: Array = snap.call()
		for i in r.size():
			if r[i] != seq[f][i]:
				diff += 1
				worst = maxf(worst, ((r[i] as Transform3D).origin - (seq[f][i] as Transform3D).origin).length())
	check(diff == 0, "random access == film order: %d frames x %d bones, %d transforms differ (worst %.9f m)" % [order.size(), sk.get_bone_count(), diff, worst])
	# ---- sanity
	var nan := 0
	var stretch := 0.0
	for f in seq:
		for x: Transform3D in seq[f]:
			if not x.is_finite():
				nan += 1
		for side: String in ["L", "R"]:
			var lg: Dictionary = a.leg[side]
			var d1: float = (seq[f][lg.a + 1] as Transform3D).origin.distance_to((seq[f][lg.b + 1] as Transform3D).origin)
			var d2: float = (seq[f][lg.b + 1] as Transform3D).origin.distance_to((seq[f][lg.c + 1] as Transform3D).origin)
			stretch = maxf(stretch, maxf(absf(d1 - float(lg.l1)), absf(d2 - float(lg.l2))))
	check(nan == 0, "no NaN in %d frames" % seq.size())
	check(stretch < 1e-4, "thigh and shin keep their length (worst %.9f m)" % stretch)
	# ---- foot plant
	var worst_mm := 0.0
	var stances := 0
	var frames := 0
	for side: String in ["L", "R"]:
		var b: int = a.leg[side].c
		for stn: Dictionary in a.plan.stances(side):
			var p0: Variant = null
			for f in range(fr[0], fr[1] + 1):
				if float(f) < float(stn.f0) or float(f) > float(stn.f1) or float(clip_w[f]) > 0.0:
					continue
				var w: Vector3 = (seq[f][0] as Transform3D) * a.sk_in_fig * (seq[f][b + 1] as Transform3D).origin
				frames += 1
				if p0 == null:
					p0 = w
					stances += 1
				worst_mm = maxf(worst_mm, (w - (p0 as Vector3)).length() * 1000.0)
				worst_mm = maxf(worst_mm, (w - (stn.p as Vector3)).length() * 1000.0)
	check(worst_mm < 1.0 and stances > 8, "planted feet: %d stances, %d foot-frames, worst move %.4f mm (limit 1 mm)" % [stances, frames, worst_mm])
	# ---- the cues did what they say
	var seated: Dictionary = m.subject("hero", 200)
	var seat: Array = sheet.seats.chair.pos
	check(Vector2(seated.x - seat[0], seated.z - seat[2]).length() < 1e-4 and seated.ey < 1.4, "seated on the chair at f200 (eyes %.3f m)" % seated.ey)
	m.apply(190)
	var palm: Vector3 = a.socket("handL").origin
	var top: Variant = m.surface.top_at(palm + Vector3(0, 0.05, 0), 0.2, 0.2, 0.05)
	check(top != null and palm.y - float(top) > 0.0 and palm.y - float(top) < 0.06, "f190: the left wrist is %.1f mm over the box top" % ((palm.y - float(top)) * 1000.0 if top != null else -1.0))
	# ---- the camera's subject
	var bad := 0
	var moved := 0.0
	for f in range(fr[0], fr[1] + 1):
		var s: Dictionary = m.subject("hero", f)
		if s != pure[f]:
			bad += 1
		var o: Vector3 = (seq[f][0] as Transform3D).origin
		if Vector3(s.x, s.y, s.z).distance_to(o) > 1e-5:
			bad += 1
		moved = maxf(moved, Vector3(s.vx, s.vy, s.vz).length())
	check(bad == 0 and before.is_empty(), "subject(id, f) is pure and equals the posed root on %d frames" % seq.size())
	check(moved > 1.0, "the subject carries velocity (top speed %.2f m/s)" % moved)
	print("[motion] ", "ALL OK" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
