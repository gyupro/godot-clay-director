extends SceneTree
## tests/test_effects.gd — addons/godot_clay/look/clay_effects.gd against CozyClay's own effects code, without a window (headless, no GPU):
##   node tests/effects_parity.mjs            writes out/test/effects_cases.json (expected values from simulate.js) and runs this
##   godot --headless --path . -s res://tests/test_effects.gd -- in=<cases.json>
##   1. presets / normalize   the preset names and normalizeEffect on odd inputs
##   2. atlas                 the generated sprite texture bytes against effect-meshes.js puffAtlas()
##   3. parity                every scenario's particles and ribbon quads (order, hashes, positions, sizes, colours, opacities, stats)
##   4. purity                a frame evaluates the same whatever was asked before; Transform3D poses == Dictionary poses
##   5. node                  create() + set_frame(): MultiMesh buffers hold evaluate()'s numbers, a fresh node == a scrubbed node
## Exit code 0 = all passed.  License: AGPL-3.0-or-later (godot_clay).

const Fx := preload("res://addons/godot_clay/look/clay_effects.gd")
const LIMIT := 1e-4

var fails := 0


func chk(cond: bool, msg: String) -> void:
	print("[fx] %s %s" % ["ok  " if cond else "FAIL", msg])
	if not cond:
		fails += 1


func _initialize() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var path: String = a.get("in", "res://out/test/effects_cases.json")
	if not FileAccess.file_exists(path):
		chk(false, "no cases file %s (run: node tests/effects_parity.mjs)" % path)
		quit(1)
		return
	var scr: GDScript = Fx
	if not scr.can_instantiate():
		chk(false, "clay_effects.gd does not compile")
		quit(1)
		return
	var c: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	await process_frame
	_presets_normalize(c)
	_atlas(c)
	_parity(c)
	_purity(c)
	_node(c)
	print("[fx] DONE fails=%d" % fails)
	quit(1 if fails > 0 else 0)


func _e(v: float) -> String:
	return String.num_scientific(v)


func _same(a: Variant, b: Variant) -> float:
	# max abs difference of two JSON-ish trees; INF when the shape or a non-number differs
	if a is Dictionary and b is Dictionary:
		var d := 0.0
		if a.size() != b.size():
			return INF
		for k in a:
			if not b.has(k):
				return INF
			d = maxf(d, _same(a[k], b[k]))
		return d
	if (a is float or a is int) and (b is float or b is int):
		return absf(float(a) - float(b))
	return 0.0 if typeof(a) == typeof(b) and a == b else INF


func _presets_normalize(c: Dictionary) -> void:
	chk(Array(Fx.presets()) == c.presets, "presets: %s" % str(Fx.presets()))
	chk(int(c.cap[0]) == Fx.EFFECT_PARTICLE_CAP and int(c.cap[1]) == Fx.EFFECT_SEGMENT_CAP, "caps %s" % str(c.cap))
	var bad := 0
	var worst := 0.0
	for n in c.normalize:
		var got := Fx.normalize(n["in"])
		var d := _same(got, n["out"])
		worst = maxf(worst, d if d != INF else 1e9)
		if not (d <= 1e-9):
			bad += 1
			print("[fx]   normalize differs for %s\n[fx]     want %s\n[fx]     got  %s" % [JSON.stringify(n["in"]), JSON.stringify(n["out"]), JSON.stringify(got)])
	chk(bad == 0, "normalize: %d odd records against normalizeEffect, %d differ (max abs diff %s)" % [c.normalize.size(), bad, str(worst)])


func _atlas(c: Dictionary) -> void:
	var want := Marshalls.base64_to_raw(c.atlas)
	var got := Fx.puff_atlas_data()
	var diff := 0
	var off1 := 0
	for i in want.size():
		var d := absi(int(want[i]) - int(got[i]))
		if d > 0:
			diff += 1
		if d > 1:
			off1 += 1
	chk(want.size() == got.size() and off1 == 0, "atlas: %d bytes, %d differ (%d by more than 1 level)" % [want.size(), diff, off1])
	var tex := Fx.puff_atlas()
	chk(tex != null and tex.get_width() == 128 and tex.get_height() == 128, "atlas: ImageTexture 128x128")


static func _pose_fn(by_id: Dictionary) -> Callable:
	return func(id: String, frame: int) -> Variant:
		var r: Dictionary = by_id[id]
		var m: Dictionary = r.move
		var f := float(frame)
		var q := Fx.euler_quat_deg(float(r.get("rotX", 0.0)) + m.drx * f, float(r.get("rot", 0.0)) + m.dry * f, float(r.get("rotZ", 0.0)) + m.drz * f)
		return {"p": [float(r.get("x", 0.0)) + m.vx * f / 24.0, float(r.get("y", 0.0)) + m.amp * sin(0.11 * f), float(r.get("z", 0.0)) + m.vz * f / 24.0], "q": [q[0], q[1], q[2], q[3]]}


func _scenario_pose(sc: Dictionary) -> Callable:
	if not sc.move:
		return Callable()
	var by_id := {}
	for r in sc.records:
		by_id[r.id] = r
	return _pose_fn(by_id)


func _parity(c: Dictionary) -> void:
	var worst_all := 0.0
	var t_total := 0
	for sc in c.scenarios:
		var pose := _scenario_pose(sc)
		var worst := {"pos": 0.0, "size": 0.0, "alpha": 0.0, "colour": 0.0, "streak": 0.0, "angle": 0.0, "stats": 0.0}
		var problems: Array = []
		var np := 0
		var ns := 0
		for ex in sc.expect:
			var t0 := Time.get_ticks_usec()
			var r := Fx.evaluate(sc.records, float(ex.frame), float(sc.fps), pose)
			t_total += Time.get_ticks_usec() - t0
			var tag := "f%s" % str(ex.frame)
			# stats
			for id in ex.stats:
				var w: Dictionary = ex.stats[id]
				if not r.stats.has(id):
					problems.append("%s: no stats for %s" % [tag, id])
					continue
				var g: Dictionary = r.stats[id]
				if int(w.alive) != int(g.alive) or int(w.clamped) != int(g.clamped):
					problems.append("%s %s: alive/clamped %s/%s want %s/%s" % [tag, id, g.alive, g.clamped, w.alive, w.clamped])
				for k in 3:
					worst.stats = maxf(worst.stats, absf(float(w.emitter[k]) - float(g.emitter[k])))
					if int(w.alive) > 0 and int(g.alive) > 0 and w.min[k] != null:
						worst.stats = maxf(worst.stats, absf(float(w.min[k]) - float(g.min[k])))
						worst.stats = maxf(worst.stats, absf(float(w.max[k]) - float(g.max[k])))
			# particles
			var wp: Array = ex.particles
			if int(r.particle_count) != wp.size():
				problems.append("%s: %d particles, want %d" % [tag, r.particle_count, wp.size()])
			else:
				var pa: PackedFloat64Array = r.particles
				for i in wp.size():
					var w: Array = wp[i]
					var o := i * Fx.PSTRIDE
					if int(w[15]) != int(pa[o + 15]) or int(w[16]) != int(pa[o + 16]) or int(w[14]) != int(pa[o + 14]) or int(w[5]) != int(pa[o + 5]) or int(w[6]) != int(pa[o + 6]):
						problems.append("%s: particle %d is (em %d, s %d, k %d, variant %d) want (%d, %d, %d, %d)" % [tag, i, pa[o + 14], pa[o + 15], pa[o + 16], pa[o + 5], w[14], w[15], w[16], w[5]])
						break
					for k in 3:
						worst.pos = maxf(worst.pos, absf(float(w[k]) - pa[o + k]))
						worst.colour = maxf(worst.colour, absf(float(w[7 + k]) - pa[o + 7 + k]))
						worst.streak = maxf(worst.streak, absf(float(w[11 + k]) - pa[o + 11 + k]))
					worst.size = maxf(worst.size, absf(float(w[3]) - pa[o + 3]))
					worst.alpha = maxf(worst.alpha, absf(float(w[10]) - pa[o + 10]))
					worst.angle = maxf(worst.angle, absf(float(w[4]) - pa[o + 4]))
					worst.angle = maxf(worst.angle, absf(float(w[17]) - pa[o + 17]))
				np += wp.size()
			# ribbon quads
			var ws: Array = ex.segments
			if int(r.segment_count) != ws.size():
				problems.append("%s: %d ribbon quads, want %d" % [tag, r.segment_count, ws.size()])
			else:
				var sa: PackedFloat64Array = r.segments
				for i in ws.size():
					var w: Array = ws[i]
					var o := i * Fx.SSTRIDE
					for k in 12:
						worst.pos = maxf(worst.pos, absf(float(w[k]) - sa[o + k]))
					worst.alpha = maxf(worst.alpha, absf(float(w[12]) - sa[o + 12]))
					worst.alpha = maxf(worst.alpha, absf(float(w[13]) - sa[o + 13]))
					for k in 3:
						worst.colour = maxf(worst.colour, absf(float(w[14 + k]) - sa[o + 14 + k]))
					if int(w[17]) != int(sa[o + 17]) or int(w[18]) != int(sa[o + 18]):
						problems.append("%s: ribbon quad %d additive/emitter differ" % [tag, i])
						break
				ns += ws.size()
		var m := 0.0
		for k in worst:
			m = maxf(m, worst[k])
		worst_all = maxf(worst_all, m)
		var detail := "pos %s size %s alpha %s colour %s streak %s angle %s stats %s" % [_e(worst.pos), _e(worst.size), _e(worst.alpha), _e(worst.colour), _e(worst.streak), _e(worst.angle), _e(worst.stats)]
		chk(problems.is_empty() and m <= LIMIT, "%s: %d frames, %d particles, %d quads | max abs diff %s" % [sc.name, sc.expect.size(), np, ns, detail])
		for p in problems.slice(0, 4):
			print("[fx]   ", p)
	chk(worst_all <= LIMIT, "parity: worst difference over everything %s (limit %s), evaluate() total %d ms" % [_e(worst_all), str(LIMIT), t_total / 1000])


func _purity(c: Dictionary) -> void:
	var sc: Dictionary = c.scenarios[c.scenarios.size() - 2]   # the cap scenario (frames 200, 300)
	var pose := _scenario_pose(sc)
	var f1 := Fx.evaluate(sc.records, 300.0, 24.0, pose)
	var other := Fx.evaluate(sc.records, 200.0, 24.0, pose)
	var f2 := Fx.evaluate(sc.records, 300.0, 24.0, pose)
	chk(f1.particles == f2.particles and f1.segments == f2.segments and f1.particles != other.particles, "purity: frame 300 after frame 200 == frame 300 first (%d particles)" % f1.particle_count)
	# a Transform3D pose (float32) gives the same smoke as the double Dictionary pose
	var mv: Dictionary = c.scenarios[9]
	var recs: Array = [mv.records[0], mv.records[2]]
	var by_id := {}
	for r in mv.records:
		by_id[r.id] = r
	var dict_fn := _pose_fn(by_id)
	var tf_fn := func(id: String, frame: int) -> Variant:
		var d: Dictionary = dict_fn.call(id, frame)
		var q: Array = d.q
		return Transform3D(Basis(Quaternion(q[0], q[1], q[2], q[3])), Vector3(d.p[0], d.p[1], d.p[2]))
	var ra := Fx.evaluate(recs, 40.0, 24.0, dict_fn)
	var rb := Fx.evaluate(recs, 40.0, 24.0, tf_fn)
	var worst := 0.0
	if ra.particle_count == rb.particle_count:
		for i in ra.particles.size():
			if i % Fx.PSTRIDE < 14:
				worst = maxf(worst, absf(ra.particles[i] - rb.particles[i]))
	else:
		worst = INF
	chk(worst < 1e-3 and ra.particle_count > 0, "Transform3D pose_fn == Dictionary pose_fn (%d particles, max diff %s, float32 poses)" % [ra.particle_count, str(worst)])
	chk(Fx.evaluate([], 10.0, 24.0).particle_count == 0 and Fx.evaluate([{"id": "x", "effect": {"preset": "smoke"}, "y": 1.0}], 100.0, 0.0).particle_count > 0, "no records -> nothing; fps 0 -> 24")


func _node(c: Dictionary) -> void:
	var sc: Dictionary = c.scenarios[9]   # moving emitters, particles + a ribbon
	var by_id := {}
	for r in sc.records:
		by_id[r.id] = r
	var pose := _pose_fn(by_id)
	var n: Node3D = Fx.create(sc.records, 24.0)
	n.set("pose_fn", pose)
	root.add_child(n)
	chk(n.get_child_count() == 2 and n.get_child(0) is MultiMeshInstance3D and n.get_child(1) is MultiMeshInstance3D, "node: Particles + Ribbons MultiMeshInstance3D children")
	var pi: MultiMeshInstance3D = n.get_child(0)
	var ri: MultiMeshInstance3D = n.get_child(1)
	chk(pi.top_level and pi.multimesh.use_colors and not pi.multimesh.use_custom_data and ri.multimesh.use_custom_data and pi.multimesh.instance_count == Fx.EFFECT_PARTICLE_CAP and ri.multimesh.instance_count == Fx.EFFECT_SEGMENT_CAP, "node: top_level, colours, custom data on the ribbons, capacity = caps")
	chk(pi.material_override is ShaderMaterial and ri.material_override is ShaderMaterial and (pi.material_override as ShaderMaterial).shader != null and (pi.material_override as ShaderMaterial).shader.code.contains("blend_premul_alpha") and (ri.material_override as ShaderMaterial).shader.code.contains("blend_premul_alpha"), "node: both shaders load, premultiplied alpha")
	n.call("set_frame", 77.0)
	var ev: Dictionary = n.get("last_eval")
	var pn := int(ev.particle_count)
	var sn := int(ev.segment_count)
	chk(pi.multimesh.visible_instance_count == pn and ri.multimesh.visible_instance_count == sn and pn > 0 and sn > 0, "node: set_frame(77): %d particles, %d ribbon quads visible" % [pn, sn])
	var buf: PackedFloat32Array = n.get("particle_buffer")
	var rbuf: PackedFloat32Array = n.get("ribbon_buffer")
	var pa: PackedFloat64Array = ev.particles
	var sa: PackedFloat64Array = ev.segments
	var worst := 0.0
	for i in pn:
		var o := i * Fx.PSTRIDE
		var b := i * Fx.P_FLOATS
		# transform: rows (col0, col1, col2, origin): streak | size angle variant | additive | position
		var want := [pa[o + 11], pa[o + 3], pa[o + 6], pa[o], pa[o + 12], pa[o + 4], 0.0, pa[o + 1], pa[o + 13], pa[o + 5], 0.0, pa[o + 2], pa[o + 7], pa[o + 8], pa[o + 9], pa[o + 10]]
		for k in 16:
			worst = maxf(worst, absf(buf[b + k] - want[k]) / maxf(1.0, absf(want[k])))
	for i in sn:
		var o := i * Fx.SSTRIDE
		var b := i * Fx.R_FLOATS
		for r in 3:
			for k in 4:
				worst = maxf(worst, absf(rbuf[b + r * 4 + k] - sa[o + k * 3 + r]))
		for k in 4:
			worst = maxf(worst, absf(rbuf[b + 12 + k] - sa[o + 14 + k]))
		worst = maxf(worst, absf(rbuf[b + 16] - sa[o + 12]) + absf(rbuf[b + 17] - sa[o + 13]))
	chk(worst < 1e-5, "node: MultiMesh buffers hold evaluate()'s numbers (max rel diff %s, float32)" % str(worst))
	# scrubbing: frame 77 after 200 and 10 equals frame 77 on a fresh node
	var m: Node3D = Fx.create(sc.records, 24.0)
	m.set("pose_fn", pose)
	root.add_child(m)
	m.call("set_frame", 200.0)
	m.call("set_frame", 10.0)
	m.call("set_frame", 77.0)
	var same := (m.get("particle_buffer") as PackedFloat32Array) == buf and (m.get("ribbon_buffer") as PackedFloat32Array) == rbuf
	chk(same, "node: set_frame(77) after 200 and 10 == a fresh node at 77 (bit for bit)")
	n.call("set_lighting", Color(1, 1, 1), [{"color": Color(2, 2, 2), "dir": Vector3(0.3, 1, 0.2)}], [{"color": Color(1, 1, 1), "pos": Vector3(0, 2, 0), "distance": 10.0, "decay": 2.0}])
	n.call("set_fog_linear", Color(0.5, 0.6, 0.7), 5.0, 40.0)
	n.call("set_fog_exp2", Color(0.5, 0.6, 0.7), 0.02)
	n.call("clear_fog")
	n.call("set_opacity", 0.5)
	chk(true, "node: set_lighting / set_fog_* / set_opacity run")
	# timing of a heavy frame
	var cap_sc: Dictionary = c.scenarios[c.scenarios.size() - 2]
	var h: Node3D = Fx.create(cap_sc.records, 24.0)
	root.add_child(h)
	var t0 := Time.get_ticks_usec()
	h.call("set_frame", 300.0)
	var ms := (Time.get_ticks_usec() - t0) / 1000
	chk(int((h.get("last_eval") as Dictionary).particle_count) <= Fx.EFFECT_PARTICLE_CAP, "node: heavy frame (rain + snow + dust + smoke, capped to %d) set_frame in %d ms" % [(h.get("last_eval") as Dictionary).particle_count, ms])
	n.free()
	m.free()
	h.free()
