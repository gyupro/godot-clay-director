extends SceneTree
## tests/parity.gd — evaluates addons/godot_clay/cam_math.gd + cam_follow.gd on the cases written by tests/parity.mjs.
##   godot --headless --path . -s res://tests/parity.gd -- in=<cases.json> out=<godot.json>
## (bash tests/parity.sh runs both sides and compares.)
const M := preload("res://addons/godot_clay/cam_math.gd")
const F := preload("res://addons/godot_clay/cam_follow.gd")


func _fr(d: Dictionary) -> Dictionary:
	return M.framing(d.x, d.y, d.z, d.yaw, d.pitch, d.mm)


func _flat(r: Dictionary) -> Array:
	return [r.x, r.y, r.z, r.yaw, r.pitch, M.mm_to_fov_deg(r.mm)]


func _track(t: Dictionary) -> Array:
	var o := []
	for i in t.x.size():
		var row := [t.x[i], t.y[i], t.z[i], t.yaw[i], t.pitch[i]]
		if t.has("s"):
			row.append(t.s[i])
		o.append(row)
	return o


func _init() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1]
	var c: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a["in"]))
	var g := {"interp": [], "classify": []}
	for p in c.interp:
		var rows := []
		for t in p.ts:
			rows.append(_flat(M.interpolate(_fr(p.a), _fr(p.b), p.anchor[0], p.anchor[1], t)))
		g.interp.append(rows)
	for p in c.classify:
		var r := M.classify_move(_fr(p.a), _fr(p.b), {"x": p.anchor[0], "z": p.anchor[1], "rot": p.rot}, p.dur)
		g.classify.append({"id": r.id, "tempo": r.tempo, "from": r.from.size, "to": r.to.size, "level": r.from.level, "dr": r.deltas.dr, "dAzDeg": r.deltas.dAzDeg, "sizeDrift": r.deltas.sizeDrift})
	var keys := []
	for k in c.moveAt.keys:
		keys.append({"f": int(k.f), "fr": _fr(k.fr)})
	g["moveAt"] = []
	for f in c.moveAt.frames:
		g.moveAt.append(_flat(M.move_at(keys, c.moveAt.anchor[0], c.moveAt.anchor[1], f)))
	var sx := PackedFloat64Array()
	var sy := PackedFloat64Array()
	var sz := PackedFloat64Array()
	for s in c.follow.subject:
		sx.append(s[0])
		sy.append(s[1])
		sz.append(s[2])
	g["follow"] = _track(F.build_follow_track(sx, sz, c.follow.fps, c.follow.params))
	var rail: Dictionary = F.build_rail(c.rail.cps)
	g["rail_length"] = rail.length
	g["rail_npts"] = rail.px.size()
	var p1: Dictionary = c.rail.p1
	p1["dollyTiming"] = M.create_timing(p1.dollyTiming)
	g["rail1"] = _track(F.build_rail_follow_track(sx, sy, sz, c.rail.fps, rail, p1))
	g["rail2"] = _track(F.build_rail_follow_track(sx, sy, sz, c.rail.fps, rail, c.rail.p2))
	var tm: Variant = M.create_timing(c.misc.rawTiming)
	g["mono"] = []
	g["timing"] = []
	g["ease"] = []
	for x in c.misc.xs:
		g.mono.append(M.monotone_cubic(c.misc.knots, x))
		g.timing.append(M.timing_progress(tm, x))
		g.ease.append(M.ease_in_out(x))
	g["fov"] = []
	for mm in [12, 24, 35, 50, 85, 200]:
		g.fov.append(M.mm_to_fov_deg(mm))
	g["arcs"] = []
	for ab in [[3.0, -3.0], [-3.0, 3.0], [0.1, 6.2], [1.0, 4.2], [0.0, PI]]:
		g.arcs.append(M.shortest_arc(ab[0], ab[1]))
	var q: Dictionary = c.misc.ffc
	var ff := F.follow_framing_from_camera(q.cam[0], q.cam[1], q.cam[2], q.pitch, q.subj[0], q.subj[1], q.aimHeight, q.dir)
	g["ffc"] = [ff.distance, ff.height, ff.pitchOffsetDeg, ff.orbitOffsetDeg]
	var fo := FileAccess.open(a["out"], FileAccess.WRITE)
	fo.store_string(JSON.stringify(g, "", false, true))
	fo.close()
	print("[parity] wrote ", a["out"])
	quit()
