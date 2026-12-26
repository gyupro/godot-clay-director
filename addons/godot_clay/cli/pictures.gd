extends RefCounted
## Pictures written to files while the next ones are drawn: packing a PNG takes longer than drawing it, so other threads do it.
## License: AGPL-3.0-or-later (godot_clay).
##   Pictures.hurry()                             once, before drawing: frames come as fast as they are done, not in step with the monitor
##   var files := Pictures.new()
##   await files.shot(port, "C:/out/f0001.png")   what `port` shows in the frame drawn next. All of one size. The files are there after done()
##   files.save(img, "C:/out/f0001.png")          an image: returns at once. img belongs to the file from then on: hand over a copy if you still draw on it
##   var bad := await files.done()                waits for the last one. "" or what could not be written
const Reel := preload("res://addons/godot_clay/cli/reel.gd")
const AHEAD := 12          # this many images at most lie in memory (1920x1080: 6 to 8 MB each)
var _jobs := []
var _bad := ""
var _reel: Reel          # ffmpeg packs pictures on all threads at once; without it they go the way of save()
var _alone := false
var _names := PackedStringArray()
var _room := ""

static func hurry() -> void:
	if DisplayServer.get_name() != "headless": DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

func shot(port: SubViewport, path: String) -> void:
	if _reel == null and not _alone:
		_room = "%s/.shots_%d" % [path.get_base_dir(), OS.get_process_id()]; _reel = Reel.new()
		if DirAccess.make_dir_recursive_absolute(_room) != OK or _reel.open(_room + "/%05d.png", port.size, 24.0, Reel.PNG) != "": _reel = null; _alone = true; DirAccess.remove_absolute(_room)
	if _alone: await RenderingServer.frame_post_draw; save(port.get_texture().get_image(), path); return
	_names.append(path); await _reel.add(port)

func save(img: Image, path: String) -> void:
	while _jobs.size() >= AHEAD: _finish(_jobs.pop_front())
	var job := {"path": path, "is": OK}; job.id = WorkerThreadPool.add_task(func() -> void: job["is"] = img.save_png(path)); _jobs.append(job)

func done() -> String:
	while _jobs.size(): _finish(_jobs.pop_front())
	if _reel != null:
		var bad: String = await _reel.done(); if _bad == "": _bad = bad
		for i in _names.size(): if DirAccess.rename_absolute("%s/%05d.png" % [_room, i], _names[i]) != OK and _bad == "": _bad = "cannot write " + _names[i]
		DirAccess.remove_absolute(_room); _reel = null; _names.clear()
	return _bad

func _finish(job: Dictionary) -> void:
	WorkerThreadPool.wait_for_task_completion(job.id)
	if job["is"] != OK and _bad == "": _bad = "cannot write " + str(job.path)
