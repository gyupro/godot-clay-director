extends RefCounted
## addons/godot_clay/tool/test_drive.gd — scripted run of the camera tool (arg clay_test=<scenario>): drives the same
## handlers the user's keys and mouse reach (synthetic input events where it matters), checks the result, writes
## pictures of the tool window into clay_out= and quits with exit code 0 (all checks passed) / 1.
##   smoke    any scene: open, scrub, one key, save
##   demo     res://demo/demo.tscn: push-in A -> B around the hero, a dutch shot, a rail with handheld, undo, play, save, stills
##   follow   res://demo/demo.tscn: follow cam on the walker, fitted from a hand-composed framing; save, stills
## (tests/run_all.sh runs all three off screen.)  License: AGPL-3.0-or-later (godot_clay).

const M := preload("res://addons/godot_clay/cam_math.gd")

var t: Control
var fails := 0


func chk(cond: bool, msg: String) -> void:
	print("[camtest] %s %s" % ["ok  " if cond else "FAIL", msg])
	if not cond:
		fails += 1


func wait(n: int = 4) -> void:
	for i in n:
		await t.get_tree().process_frame


func secs(s: float) -> void:
	await t.get_tree().create_timer(s).timeout


func key(code: Key, ctrl: bool = false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	e.ctrl_pressed = ctrl
	Input.parse_input_event(e)
	await wait(3)
	var e2 := InputEventKey.new()
	e2.keycode = code
	e2.physical_keycode = code
	e2.pressed = false
	Input.parse_input_event(e2)
	await wait(3)


func mouse(button: MouseButton, pressed: bool, pos: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	Input.parse_input_event(e)
	await wait(2)


func drag_to(pos: Vector2, rel: Vector2, mask: int) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = rel
	e.button_mask = mask
	Input.parse_input_event(e)
	await wait(2)


func fly_to(x: float, y: float, z: float, yaw_deg: float, pitch_deg: float, mm: float, roll_deg: float = 0.0) -> void:
	t._begin_free()
	t.fcam = M.framing(x, y, z, deg_to_rad(yaw_deg), deg_to_rad(pitch_deg), mm, deg_to_rad(roll_deg))
	t._touch()
	await wait(4)


func run(tool: Control) -> void:
	t = tool
	await wait(10)
	match str(t.args["test"]):
		"demo":
			await _demo()
		"follow":
			await _follow()
		_:
			await _smoke()
	print("[camtest] blocks: ", JSON.stringify(t.rig.blocks))
	print("[camtest] DONE fails=%d" % fails)
	await wait(3)
	t.get_tree().quit(1 if fails > 0 else 0)


func _smoke() -> void:
	t._goto((t.first + t.last) / 2)
	await wait(6)
	var n0: int = t.rig.blocks.size()
	var had: bool = t._cur() >= 0
	await key(KEY_K)
	chk(t.rig.blocks.size() == (n0 if had else n0 + 1), "K made a key (%d block(s))" % t.rig.blocks.size())
	await key(KEY_RIGHT)
	await key(KEY_S, true)
	chk(not t.unsaved, "saved")
	t._shot("smoke")


func _demo() -> void:
	var c: Vector2 = t.pic.position + t.pic.size * 0.5
	chk(t.first == 0 and t.last == 239 and t.cuts.size() == 3, "the scene's range 0..239 and 3 shots (%d..%d, %d)" % [t.first, t.last, t.cuts.size()])
	chk(t.cast_ids.has("hero") and t.cast_ids.has("walker"), "subjects from the scene: %s" % str(t.cast_ids))
	# 1. push-in A -> B
	t._goto(0)
	await wait(6)
	t._shot("1_open")
	var cam0: Dictionary = M.from_camera(t.stage.cam)
	chk(absf(cam0.z - 7.5) < 1e-3 and absf(cam0.y - 2.0) < 1e-3 and absf(M.mm_to_fov_deg(cam0.mm) - 40.0) < 1e-3, "before any block the picture is the scene's own Camera3D (z %.3f, fov %.2f)" % [cam0.z, M.mm_to_fov_deg(cam0.mm)])
	await key(KEY_K)                                         # key A = the scene's own camera at the first frame of the shot
	chk(t.rig.blocks.size() == 1 and int(t.rig.blocks[0].from) == 0 and int(t.rig.blocks[0].to) == 96, "K at f0 made a block over the shot 0..95: %s" % [str(t.rig.blocks[0].get("from")) + ".." + str(t.rig.blocks[0].get("to"))])
	var hero: Dictionary = t.rig.cast_at("hero", 50)
	print("[camtest] hero stands at ", hero)
	await key(KEY_END)
	chk(t.f == 95, "End = last frame of the block (%d)" % t.f)
	await fly_to(hero.x + 0.15, 1.5, hero.z + 2.0, 4.3, 0.0, 50.0)
	chk(t.view == "free", "free camera view")
	await key(KEY_K)                                         # key B
	chk((t.rig.blocks[0].keys as Array).size() == 2 and t.view == "result", "two keys, back in the result view")
	t._set_block_field("anchor", "hero", "")
	await key(KEY_HOME)
	var fr0: Dictionary = t.rig.framing_at(0)
	chk(absf(fr0.z - cam0.z) < 1e-3 and absf(fr0.mm - cam0.mm) < 0.05, "frame 0 = key A = the scene's camera (z %.3f, %.1f mm)" % [fr0.z, fr0.mm])
	t._goto(48)
	await wait(6)
	print("[camtest] move label: ", t.lbl_move.text.replace("\n", " | "))
	chk(t.lbl_move.text.contains("푸시 인"), "auto move name says push-in")
	var mid: Dictionary = M.from_camera(t.stage.cam)
	var want: Dictionary = t.rig.framing_at(48)
	chk(absf(mid.x - want.x) < 1e-3 and absf(mid.z - want.z) < 1e-3 and absf(mid.mm - want.mm) < 0.05, "the scene camera stands on the authored framing at f48 (z %.3f, %.1f mm)" % [mid.z, mid.mm])
	t._shot("2_pushin_mid")
	# mouse: right-drag looks around, wheel changes the lens, C returns to the result
	var yaw0: float = M.from_camera(t.stage.cam).yaw
	await mouse(MOUSE_BUTTON_RIGHT, true, c)
	await drag_to(c + Vector2(60, 10), Vector2(60, 10), MOUSE_BUTTON_MASK_RIGHT)
	await mouse(MOUSE_BUTTON_RIGHT, false, c + Vector2(60, 10))
	chk(t.view == "free" and absf(float(t.fcam.yaw) - yaw0) > 0.02, "right-drag turned the free camera (%.3f rad)" % (float(t.fcam.yaw) - yaw0))
	var mm0 := float(t.fcam.mm)
	await mouse(MOUSE_BUTTON_WHEEL_UP, true, c)
	chk(float(t.fcam.mm) > mm0, "wheel: %.1f -> %.1f mm" % [mm0, float(t.fcam.mm)])
	await key(KEY_C)
	chk(t.view == "result", "C = back to the result camera")
	# 2. dutch on the next shot (96..167)
	await key(KEY_PAGEDOWN)
	chk(t.f == 96, "PageDown = next cut (%d)" % t.f)
	var a: Dictionary = M.from_camera(t.stage.cam)
	chk(absf(a.z - cam0.z) < 1e-3, "outside every block the scene's own camera is back (z %.3f)" % a.z)
	await key(KEY_K)
	t._goto(167)
	await fly_to(a.x + 0.25, a.y - 0.25, a.z - 0.1, rad_to_deg(a.yaw) + 4.0, rad_to_deg(a.pitch) + 6.0, 45.0, 14.0)
	await key(KEY_K)
	chk(t.rig.blocks.size() == 2 and t.rig.blocks[1].keys[1].has("roll"), "second block with a dutch key")
	t._set_block_field("ease", "smooth", "inout")
	t._goto(150)
	await wait(6)
	t._shot("3_dutch")
	# 3. rail on the last shot (168..239), aiming at the hero; handheld on top
	t._goto(170)
	await wait(4)
	t._on_mode("rail")
	chk(t.rig.blocks.size() == 3 and not t.rig.prepared(t._cur()).ok, "rail block without points is not active yet")
	await fly_to(-5.0, 1.4, 5.0, -45.0, -1.4, 28.0)
	await key(KEY_P)
	await fly_to(-1.0, 1.6, 6.0, -10.0, -2.0, 28.0)
	await key(KEY_P)
	await fly_to(4.0, 2.2, 4.5, 40.0, -3.0, 28.0)
	await key(KEY_P)
	t._set_block_field("aim", "hero", "")
	t._set_block_field("ease", "inout", "linear")
	t._set_block_num("mm", 30.0)
	t._push_undo()
	t._on_shake(0.8)
	chk(t.rig.prepared(t._cur()).ok and (t.rig.blocks[t._cur()].path as Array).size() == 3, "rail with 3 points is active")
	await key(KEY_Z, true)                                   # undo the handheld, then put it back
	chk(not t.rig.blocks[t._cur()].has("shake"), "Ctrl+Z undid the last edit")
	t._push_undo()
	t._on_shake(0.8)
	t._goto(205)
	await wait(6)
	t._shot("4_rail")
	# 4. play, save, stills
	await key(KEY_Z)                                         # zoom the timeline to this shot
	t._goto(170)
	await wait(4)
	var f0: int = t.f
	var n0 := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_msec()
	t._toggle_play()
	await secs(2.0)
	var dt := (Time.get_ticks_msec() - t0) / 1000.0
	print("[camtest] playback: %d film frames and %d screen draws in %.2f s (film speed = %d / s); posing %.1f ms" % [t.f - f0, Engine.get_frames_drawn() - n0, dt, int(t.FPS), t.apply_ms])
	chk(t.playing and t.f > f0 + 20, "plays in film order (frame %d -> %d in %.2f s)" % [f0, t.f, dt])
	await key(KEY_SPACE)
	chk(not t.playing, "paused")
	await key(KEY_Z)
	await key(KEY_S, true)
	chk(not t.unsaved, "Ctrl+S saved")
	var text := FileAccess.get_file_as_string(t.sheet_path)
	var j: Variant = JSON.parse_string(text)
	chk(j is Dictionary and j.get("camera") is Array and j.camera.size() == 3, "the file on disk has 3 camera blocks")
	chk(FileAccess.file_exists(t.sheet_path + ".bak"), "previous file kept as .bak")
	var was: Variant = JSON.parse_string(FileAccess.get_file_as_string(t.sheet_path + ".bak"))
	if was is Dictionary and j is Dictionary:
		var rest: Dictionary = (j as Dictionary).duplicate()
		rest.erase("camera")
		(was as Dictionary).erase("camera")
		chk(rest.hash() == (was as Dictionary).hash(), "everything else in the file is unchanged (%d other members)" % rest.size())
	t._goto(200)
	await wait(4)
	await key(KEY_R)
	while t.busy:
		await wait(2)
	await wait(4)
	t._shot("5_stills_review")
	chk(t.review.visible, "stills review is shown")


func _follow() -> void:
	t._goto(120)
	await wait(6)
	t._shot("1_open")
	t._on_mode("follow")
	t._set_block_field("who", "walker", "")
	var i: int = t._cur()
	chk(i >= 0 and str(t.rig.blocks[i].mode) == "follow" and t.rig.prepared(i).ok, "follow block on shot %s..%s" % [str(t.rig.blocks[i].from), str(t.rig.blocks[i].to)])
	var c: Dictionary = t.rig.cast_at("walker", 120)
	print("[camtest] walker at f120: ", c)
	# compose by hand: in front of the walker, a little to the side, chest height, 40 mm, looking at the chest
	var px: float = c.x + sin(c.yaw + 0.5) * 2.6
	var pz: float = c.z + cos(c.yaw + 0.5) * 2.6
	var an := M.aim_angles(px, 1.45, pz, c.x, 1.3, c.z)
	await fly_to(px, 1.45, pz, rad_to_deg(an[0]), rad_to_deg(an[1]), 40.0)
	t._shot("2_composed")
	await key(KEY_K)                                         # fit the follow settings to this framing
	var b: Dictionary = t.rig.blocks[i]
	chk(absf(float(b.distance) - 2.6) < 0.02 and absf(float(b.height) - 1.45) < 0.011, "fitted: distance %.2f height %.2f orbit %.0f" % [b.distance, b.height, b.orbit])
	var fr: Dictionary = t.rig.framing_at(120)
	var d := sqrt(pow(fr.x - c.x, 2) + pow(fr.z - c.z, 2))
	chk(absf(d - 2.6) < 0.05, "the follow camera holds %.2f m at f120" % d)
	for ff in [96, 120, 140, 167]:
		var q: Dictionary = t.rig.cast_at("walker", ff)
		var g: Dictionary = t.rig.framing_at(ff)
		print("[camtest] f%d walker (%.2f, %.2f) cam (%.2f, %.2f, %.2f) dist %.2f" % [ff, q.x, q.z, g.x, g.y, g.z, sqrt(pow(g.x - q.x, 2) + pow(g.z - q.z, 2))])
	t._goto(140)
	await wait(6)
	t._shot("3_follow")
	await key(KEY_S, true)
	chk(not t.unsaved and FileAccess.file_exists(t.sheet_path), "saved into a new file")
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(t.sheet_path))
	chk(j is Dictionary and j.get("camera") is Array and j.camera.size() == 1 and str(j.camera[0].who) == "walker", "the new file has the follow block")
	await key(KEY_R)
	while t.busy:
		await wait(2)
	await wait(4)
	t._shot("4_stills_review")
