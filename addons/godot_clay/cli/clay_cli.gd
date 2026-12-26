extends Node
## addons/godot_clay/cli/clay_cli.gd — the command line check of a camera, for agents and scripts (no UI).
## Loads a scene and a camera file, and for each requested frame reports the framing as JSON and (with a rendering
## driver) writes a still PNG. Wrapper with plain flags: addons/godot_clay/bin/clay.sh (info | stills).
## License: AGPL-3.0-or-later (godot_clay; the camera engine is ported from CozyClay).
##
##   godot [--headless] --path <project> res://addons/godot_clay/cli/clay_cli.tscn -- clay_scene=res://x.tscn clay_camera=<file> ...
## Arguments (after `--`; all start with clay_ so they do not collide with the host project's own):
##   clay_scene=<res://...tscn>     the scene to load (required)
##   clay_camera=<file.json>        an array of blocks, or an object with "camera" (required). Absolute or res://
##   clay_frames=<spec>             "0,48,95" | "0..95" | "0..95:12" | "blocks" (first / middle / last frame of every
##                                  block, the default) | "keys" (every key frame and block end) | "all"
##   clay_out=<dir>                 write stills here: <prefix>_f0048.png. Needs a rendering driver (not --headless)
##   clay_prefix=<name>             default: the scene file's name
##   clay_size=<W>x<H>              picture size, default 1920x1080
##   clay_json=<file>               write the report here (it is also printed on one line starting with CLAY_JSON)
##   clay_anim=<name>               scenes without clay_apply(): seek this animation to f / fps
##   clay_first=<f> clay_last=<f>   frame range when the scene gives none
##   clay_settle=<n>                frames drawn before a still is grabbed (default 3)
##   clay_look=<name>               stills only, off by default: dress the scene in CozyClay's look before drawing
##                                  (look/clay_look.gd apply_stage). clay | studio | day | overcast | golden | dusk |
##                                  night | interior | stage.  clay_theme=light|dark, clay_look_output=export|viewport
##   clay_batch=<jobs.json>         BATCH: render many shots in this one launch (bin/clay.sh batch). The file is an array of jobs
##                                  (or {"jobs": [...]}); a job is { scene, camera, frames, out, prefix, size, look, theme, anim,
##                                  first, last, settle, extra: {motion_sheet: "res://x.json", ...} }. Keys left out fall back to the
##                                  clay_* arguments of this launch. Each job loads its scene fresh, the previous one is freed, and
##                                  a failing job is recorded and skipped. extra becomes the scene's "user args" (see ClayStage.user_args).
##                                  Report: { batch: true, jobs: [ <the single report> + {job, ok, seconds} ], errors }.
## Exit code: 0 ok, 2 bad arguments / scene / file, 3 a block could not be used (the report says which and why).
##
## Report: { scene, camera, fps, range, size, stills, errors, blocks: [{ i, from, to, mode, ok, error }],
##   frames: [{ f, authored, block, mode, pos, aim, focus, focus_dist, yaw, pitch, roll (degrees), mm, fov (vertical,
##             degrees), fov_h, move (keys blocks: CozyClay's name of the move), subjects: { id: { screen: [u, v]
##             (0..1 from the top left, of the eyes; null = behind the camera), dist (metres), in_frame } }, png }] }
## "aim" is a point on the actual view ray (at the distance of the block's focus when it has one), so pos -> aim is
## where the camera really looks, lag and handheld included. in_frame does not know about walls.

const M := preload("res://addons/godot_clay/cam_math.gd")
const ClayRig := preload("res://addons/godot_clay/cam_rig.gd")
const ClayStage := preload("res://addons/godot_clay/clay_stage.gd")
const IO := preload("res://addons/godot_clay/cam_io.gd")
const Pictures := preload("res://addons/godot_clay/cli/pictures.gd")
const Live := preload("res://addons/godot_clay/cli/live.gd")
const ALONE := 75                        ## the scene needs a Godot of its own (cli/stay.gd)

var args := {}
var report := {}
var extra_args := PackedStringArray()    ## what the scene gets as its arguments: all of them, in a batch this job's extra ones
var batch_mode := false
var _vp: SubViewport


## started as a scene of its own (clay_cli.tscn); clay.sh gives it to cli/stay.gd as a job
func _ready() -> void:
	if get_tree().current_scene == self:
		get_tree().quit(await run(OS.get_cmdline_user_args()))


func run(given: PackedStringArray) -> int:
	extra_args = given
	for a in given:
		var kv := a.split("=", true, 1)
		if kv[0].begins_with("clay_"):
			args[kv[0].substr(5)] = kv[1] if kv.size() > 1 else "1"
	if args.has("batch"):
		batch_mode = true
		return await _batch()
	return _finish(await _job())


## many jobs, one Godot launch (see clay_batch in the header)
func _batch() -> int:
	var base := args.duplicate()
	var jobs: Variant = _read_json(_abs(str(args["batch"])))
	if jobs is Dictionary and (jobs as Dictionary).has("jobs"):
		jobs = jobs["jobs"]
	if not (jobs is Array) or (jobs as Array).is_empty():
		report = {"batch": true, "jobs": [], "errors": []}
		return _finish(2, "cannot read a list of jobs from %s" % str(args["batch"]))
	var all := []
	var worst := 0
	var failed := 0
	for i in (jobs as Array).size():
		var j: Variant = jobs[i]
		args = base.duplicate()
		extra_args = PackedStringArray()
		if j is Dictionary:
			for k in j:
				if k == "extra" and j[k] is Dictionary:
					for ek in j[k]:
						extra_args.append("%s=%s" % [ek, str(j[k][ek])])
				else:
					args[str(k)] = str(j[k])
		args.erase("batch")
		args.erase("json")
		var t0 := Time.get_ticks_msec()
		var code := await _job()
		var r: Dictionary = report.duplicate()
		r["job"] = i
		r["ok"] = code == 0
		r["seconds"] = snappedf(float(Time.get_ticks_msec() - t0) / 1000.0, 0.01)
		if code != 0:
			failed += 1
			if not r.has("error") and not (r.get("errors", []) as Array).is_empty():
				r["error"] = str(r.errors[0])
			printerr("[clay] job %d (%s) failed, exit %d: %s" % [i, str(r.get("scene", "")), code, str(r.get("error", ""))])
		print("[clay] job %d/%d done (%s) %s s" % [i + 1, (jobs as Array).size(), str(args.get("prefix", args.get("scene", ""))), str(r["seconds"])])
		worst = maxi(worst, code)
		all.append(r)
	args = base
	report = {"batch": true, "count": all.size(), "failed": failed, "jobs": all, "errors": []}
	return _finish(worst)


func _read_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	return JSON.parse_string(f.get_as_text())


func _abs(p: String) -> String:
	return p if p.begins_with("res://") or p.begins_with("user://") or p.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(p)


## ends one job: records the message, returns the code (a batch goes on, a single launch quits in _ready)
func _fail(code: int, msg: String) -> int:
	report["error"] = msg
	printerr("[clay] ", msg)
	_free_job()
	return code


## frees the job's SubViewport and with it the scene (a batch goes on to the next job)
func _free_job() -> void:
	if _vp != null and is_instance_valid(_vp):
		_vp.get_parent().remove_child(_vp)
		_vp.queue_free()
	_vp = null


func _finish(code: int, msg: String = "") -> int:
	if msg != "":
		report["error"] = msg
		printerr("[clay] ", msg)
	if args.has("json"):
		DirAccess.make_dir_recursive_absolute(_abs(str(args["json"])).get_base_dir())
		var fo := FileAccess.open(_abs(str(args["json"])), FileAccess.WRITE)
		if fo != null:
			fo.store_string(report_text(report))
			fo.close()
	print("CLAY_JSON ", IO.to_json(report))
	return code


## the report as JSON text: one block / one frame per line, numbers with at most four decimals
static func report_text(r: Dictionary) -> String:
	var parts := PackedStringArray()
	for k in r:
		if (k == "frames" or k == "blocks" or k == "jobs") and r[k] is Array and not (r[k] as Array).is_empty():
			var rows := PackedStringArray()
			for e in r[k]:
				rows.append("    " + IO.to_json(e))
			parts.append("  %s: [\n%s\n  ]" % [JSON.stringify(k), ",\n".join(rows)])
		else:
			parts.append("  %s: %s" % [JSON.stringify(k), IO.to_json(r[k])])
	return "{\n" + ",\n".join(parts) + "\n}\n"


static func parse_frames(spec: String, rig: RefCounted, first: int, last: int) -> Array:
	var out := []
	match spec:
		"all":
			out = range(first, last + 1)
		"blocks", "keys":
			for b in rig.blocks:
				if not (b is Dictionary) or not b.has("from") or not b.has("to"):
					continue
				var a := int(b.from)
				var z := int(b.to) - 1
				out.append_array([a, z])
				if spec == "blocks":
					out.append((a + z) / 2)
				else:
					for k in b.get("keys", []):
						if k is Dictionary and k.has("f"):
							out.append(int(k.f))
		_:
			for part in spec.split(",", false):
				if part.contains(".."):
					var st := 1
					var body := part
					if part.contains(":"):
						st = maxi(int(part.get_slice(":", 1)), 1)
						body = part.get_slice(":", 0)
					var a2 := int(body.get_slice("..", 0))
					var z2 := int(body.get_slice("..", 1))
					for f in range(a2, z2 + 1, st):
						out.append(f)
				elif part.strip_edges().is_valid_int():
					out.append(int(part))
	var seen := {}
	var uniq := []
	for f in out:
		if not seen.has(f):
			seen[f] = true
			uniq.append(f)
	uniq.sort()
	return uniq


static func _r(v: float, step: float = 0.0001) -> float:
	return snappedf(v, step)


## the report entry of one frame; fr = the authored framing or null (then the camera is read as it stands)
static func describe(rig: RefCounted, stage: RefCounted, f: int, fr: Variant, aspect: float) -> Dictionary:
	var authored := fr != null
	if fr == null:
		fr = M.from_camera(stage.cam)
	var i: int = rig.block_index_at(f)
	var e := {"f": f, "authored": authored, "block": i if authored else -1, "mode": str(rig.blocks[i].get("mode", "keys")) if authored else ""}
	var fw := M.forward(fr.yaw, fr.pitch)
	var dist := 3.0
	var focus: Variant = rig.focus_at(f) if authored else null
	if focus != null:
		var p: Array = focus.point
		dist = maxf((float(p[0]) - float(fr.x)) * fw[0] + (float(p[1]) - float(fr.y)) * fw[1] + (float(p[2]) - float(fr.z)) * fw[2], 0.05)
		e["focus"] = str(focus.name)
		e["focus_dist"] = _r(sqrt(pow(float(p[0]) - float(fr.x), 2) + pow(float(p[1]) - float(fr.y), 2) + pow(float(p[2]) - float(fr.z), 2)))
	e["pos"] = [_r(fr.x), _r(fr.y), _r(fr.z)]
	e["aim"] = [_r(float(fr.x) + fw[0] * dist), _r(float(fr.y) + fw[1] * dist), _r(float(fr.z) + fw[2] * dist)]
	e["yaw"] = _r(rad_to_deg(fr.yaw), 0.001)
	e["pitch"] = _r(rad_to_deg(fr.pitch), 0.001)
	e["roll"] = _r(rad_to_deg(float(fr.get("roll", 0.0))), 0.001)
	e["mm"] = _r(fr.mm, 0.01)
	var fov := M.mm_to_fov(fr.mm)
	e["fov"] = _r(rad_to_deg(fov), 0.001)
	e["fov_h"] = _r(rad_to_deg(2.0 * atan(tan(fov * 0.5) * aspect)), 0.001)
	if authored and e.mode == "keys":
		var p2: Dictionary = rig.prepared(i)
		if (p2.keys as Array).size() >= 2:
			var seg: Array = rig.segment_at(p2, f)
			var an: Array = rig.anchor_at(rig.blocks[i], p2, f)
			e["move"] = str(M.classify_move(seg[0].fr, seg[1].fr, {"x": an[0], "z": an[1], "rot": 0.0}, maxf(float(int(seg[1].f) - int(seg[0].f)) / float(rig.fps), 0.1)).id)
	var subs := {}
	var inv := M.basis_of(fr).inverse()
	var th := tan(fov * 0.5)
	for id in stage.subject_ids():
		var c: Variant = rig.cast_at(str(id), f)
		if c == null:
			continue
		var d: Vector3 = inv * Vector3(float(c.ex) - float(fr.x), float(c.ey) - float(fr.y), float(c.ez) - float(fr.z))
		var depth := -d.z
		var u := 0.5 + 0.5 * d.x / (maxf(absf(depth), 1e-6) * th * aspect)
		var v := 0.5 - 0.5 * d.y / (maxf(absf(depth), 1e-6) * th)
		if depth > 0.05:
			subs[str(id)] = {"screen": [_r(u, 0.001), _r(v, 0.001)], "dist": _r(d.length(), 0.001), "in_frame": u >= 0.0 and u <= 1.0 and v >= 0.0 and v <= 1.0}
		else:                                               # behind the camera: no place on the screen
			subs[str(id)] = {"screen": null, "dist": _r(d.length(), 0.001), "in_frame": false}
	e["subjects"] = subs
	return e


func _job() -> int:
	var headless := DisplayServer.get_name() == "headless"
	var size := Vector2i(1920, 1080)
	if args.has("size"):
		var q := str(args["size"]).split("x")
		if q.size() == 2 and int(q[0]) > 0 and int(q[1]) > 0:
			size = Vector2i(int(q[0]), int(q[1]))
	report = {"scene": str(args.get("scene", "")), "camera": str(args.get("camera", "")), "size": [size.x, size.y], "stills": false, "errors": [], "blocks": [], "frames": []}
	if not args.has("scene") or not args.has("camera"):
		return _fail(2, "clay_scene=<res://...tscn> and clay_camera=<file.json> are required")
	if args.has("out") and headless:
		return _fail(2, "stills need a rendering driver: run without --headless (bin/clay.sh stills ...)")
	if not Live.scene(str(args["scene"])):
		return ALONE
	var scene: Variant = ClayStage.open_scene(str(args["scene"]), extra_args)
	if scene == null:
		return _fail(2, "cannot load the scene %s" % str(args["scene"]))
	var vp := SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if args.has("out") else SubViewport.UPDATE_DISABLED
	var rv := get_viewport()
	vp.msaa_3d = rv.msaa_3d
	vp.screen_space_aa = rv.screen_space_aa
	vp.use_taa = rv.use_taa
	vp.use_debanding = rv.use_debanding
	add_child(vp)
	_vp = vp
	var files := Pictures.new()
	if args.has("out"):
		Pictures.hurry()
	if args.has("look") and not headless:
		scene.set_meta("clay_look_external", true)      # a scene that dresses itself can leave it to the CLI
	vp.add_child(scene)
	await get_tree().process_frame
	if scene.has_method("clay_error") and str(scene.call("clay_error")) != "":
		return _fail(2, "the scene could not start: %s" % str(scene.call("clay_error")))
	if args.has("look") and not headless:
		# loaded only when asked for: without clay_look nothing of the look is touched
		var look_script: Script = load("res://addons/godot_clay/look/clay_look.gd")
		var preset := str(args["look"])
		if preset in ["clay", "on", "1", "true", ""]:
			preset = "studio"
		if not look_script.lighting_presets().has(preset):
			return _fail(2, "clay_look=%s: not a look (clay, %s)" % [preset, ", ".join(look_script.lighting_presets())])
		var look_opts := {"preset": preset, "theme": str(args.get("theme", "light")), "output": str(args.get("look_output", "export"))}
		look_script.apply_stage(scene, look_opts)
		report["look"] = look_opts
		await get_tree().process_frame
	var opts := {}
	for k in ["anim", "first", "last"]:
		if args.has(k):
			opts[k] = args[k]
	var stage := ClayStage.new()
	stage.setup(scene, opts)
	var rig := ClayRig.new()
	if not rig.load_file(_abs(str(args["camera"]))):
		return _fail(2, "cannot read camera blocks from %s" % _abs(str(args["camera"])))
	stage.bind(rig)
	if not stage.has_range and not rig.blocks.is_empty():
		var lo := 1 << 30
		var hi := -(1 << 30)
		for b in rig.blocks:
			if b is Dictionary and b.has("from") and b.has("to"):
				lo = mini(lo, int(b.from))
				hi = maxi(hi, int(b.to) - 1)
		if lo <= hi:
			stage.first = lo
			stage.last = hi
	report["fps"] = stage.fps
	report["range"] = [stage.first, stage.last]
	report["stills"] = args.has("out")
	var frames := parse_frames(str(args.get("frames", "blocks")), rig, stage.first, stage.last)
	if frames.is_empty():
		return _fail(2, "no frames: clay_frames=%s" % str(args.get("frames", "blocks")))
	var out_dir := ""
	var prefix := str(args.get("prefix", str(args["scene"]).get_file().get_basename()))
	if args.has("out"):
		out_dir = _abs(str(args["out"]))
		DirAccess.make_dir_recursive_absolute(out_dir)
	var aspect := float(size.x) / float(size.y)
	for f in frames:
		var fr: Variant = rig.framing_at(f)                 # first: it may walk the scene through the block to record subjects
		stage.apply(f)
		if fr != null:
			M.apply_to(stage.cam, fr)
		var e := describe(rig, stage, f, fr, aspect)
		if out_dir != "":
			for k in maxi(int(args.get("settle", "3")), 1):
				await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			var path := "%s/%s_f%04d.%s" % [out_dir, prefix, f, Pictures.ending()]
			if img == null:
				report.errors.append("could not write %s" % path)
			else:
				files.save(img, path)
				e["png"] = path
		report.frames.append(e)
	var unwritten := await files.done()
	if unwritten != "":
		report.errors.append(unwritten)
	for i in rig.blocks.size():
		var b: Variant = rig.blocks[i]
		var p: Dictionary = rig.prepared(i)
		report.blocks.append({"i": i, "from": int(b.get("from", 0)) if b is Dictionary else 0, "to": int(b.get("to", 0)) if b is Dictionary else 0,
			"mode": str(b.get("mode", "keys")) if b is Dictionary else "", "ok": bool(p.ok), "error": str(p.get("error", ""))})
	report.errors.append_array(rig.errors)
	_free_job()
	await get_tree().process_frame
	return 3 if not rig.errors.is_empty() else 0
