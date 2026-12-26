extends RefCounted
## Pictures written to files while the next ones are drawn: packing one takes longer than drawing it, so other threads do it.
## License: AGPL-3.0-or-later (godot_clay).
##   Pictures.hurry()                             once, before drawing: frames come as fast as they are done, not in step with the monitor
##   var files := Pictures.new()
##   await files.shot(port, "C:/out/f0001.png")   what `port` shows in the frame drawn next. All of one size. The files are there after done()
##   files.save(img, "C:/out/f0001.png")          an image: returns at once. img belongs to the file from then on: hand over a copy if you still draw on it
##   var bad := await files.done()                waits for the last one. "" or what could not be written
##   Pictures.ending()                            "png" or "webp": what CLAY_PICTURES says, for files whose names are made here. A name that somebody gave keeps its own ending
## Both keep every pixel. PNG is written fastest; WebP is up to a third smaller (240 of 1920x1080: 3.4 s and 112 MB, 4.9 s and 74 MB; small busy ones gain little). Pictures.write(img, path) writes a single one, whichever it is.
const Reel := preload("res://addons/godot_clay/cli/reel.gd")
const AHEAD := 16          # this many images at most lie in memory (1920x1080: 6 to 8 MB each)
const PACK := "rendering/textures/webp_compression/"
var _jobs := []
var _coming := 0          # asked from the graphics card and not here yet
var _bad := ""
var _reel: Reel          # ffmpeg packs pictures on all threads at once; without it they go the way of save()
var _alone := false
var _names := PackedStringArray()
var _room := ""

static func hurry() -> void:
	if DisplayServer.get_name() != "headless": DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

static func ending() -> String: return "webp" if OS.get_environment("CLAY_PICTURES").to_lower() == "webp" else "png"
static func write(img: Image, path: String) -> Error:
	if path.get_extension().to_lower() != "webp": return img.save_png(path)
	ProjectSettings.set_setting(PACK + "compression_method", 0); ProjectSettings.set_setting(PACK + "lossless_compression_factor", 25)          # more packs a third tighter and takes seven times as long
	if img.get_format() != Image.FORMAT_RGB8 and img.detect_alpha() == Image.ALPHA_NONE: img.convert(Image.FORMAT_RGB8)
	return img.save_webp(path)

func shot(port: SubViewport, path: String) -> void:
	if path.get_extension().to_lower() == "webp":
		var tree: SceneTree = Engine.get_main_loop()
		while _coming + _jobs.size() >= AHEAD:
			if _jobs.size() and WorkerThreadPool.is_task_completed(_jobs[0].id): _finish(_jobs.pop_front())
			else: await tree.process_frame
		await RenderingServer.frame_post_draw; var size := port.size; var card := RenderingServer.get_rendering_device(); _coming += 1
		var come := func(bytes: PackedByteArray) -> void: _coming -= 1; save(Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, bytes), path)
		if card == null or card.texture_get_data_async(RenderingServer.texture_get_rd_texture(port.get_texture().get_rid()), 0, come) != OK: _coming -= 1; save(port.get_texture().get_image(), path)
		return
	if _reel == null and not _alone:
		_room = "%s/.shots_%d" % [path.get_base_dir(), OS.get_process_id()]; _reel = Reel.new()
		if DirAccess.make_dir_recursive_absolute(_room) != OK or _reel.open(_room + "/%05d.png", port.size, 24.0, Reel.PNG) != "": _reel = null; _alone = true; DirAccess.remove_absolute(_room)
	if _alone: await RenderingServer.frame_post_draw; save(port.get_texture().get_image(), path); return
	_names.append(path); await _reel.add(port)

func save(img: Image, path: String) -> void:
	while _jobs.size() >= AHEAD: _finish(_jobs.pop_front())
	var job := {"path": path, "is": OK}; job.id = WorkerThreadPool.add_task(func() -> void: job["is"] = write(img, path), true); _jobs.append(job)

func done() -> String:
	while _coming > 0: await (Engine.get_main_loop() as SceneTree).process_frame
	while _jobs.size(): _finish(_jobs.pop_front())
	if _reel != null:
		var bad: String = await _reel.done(); if _bad == "": _bad = bad
		for i in _names.size(): if DirAccess.rename_absolute("%s/%05d.png" % [_room, i], _names[i]) != OK and _bad == "": _bad = "cannot write " + _names[i]
		DirAccess.remove_absolute(_room); _reel = null; _names.clear()
	return _bad

func _finish(job: Dictionary) -> void:
	WorkerThreadPool.wait_for_task_completion(job.id)
	if job["is"] != OK and _bad == "": _bad = "cannot write " + str(job.path)
