extends RefCounted
## Pictures written to files while the next ones are drawn: packing a PNG takes longer than drawing it, so the other threads do it.
## License: AGPL-3.0-or-later (godot_clay).
##   Pictures.hurry()                       once, before drawing: frames come as fast as they are done, not in step with the monitor
##   var files := Pictures.new()
##   files.save(img, "C:/out/f0001.png")    returns at once. img belongs to the file from then on: hand over a copy if you still draw on it
##   var bad := files.done()                waits for the last one. "" or what could not be written
const AHEAD := 12          # this many at most lie in memory (1920x1080: 6 to 8 MB each)
var _jobs := []
var _bad := ""

static func hurry() -> void:
	if DisplayServer.get_name() != "headless": DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

func save(img: Image, path: String) -> void:
	while _jobs.size() >= AHEAD: _finish(_jobs.pop_front())
	var job := {"path": path, "is": OK}; job.id = WorkerThreadPool.add_task(func() -> void: job["is"] = img.save_png(path)); _jobs.append(job)

func done() -> String:
	while _jobs.size(): _finish(_jobs.pop_front())
	return _bad

func _finish(job: Dictionary) -> void:
	WorkerThreadPool.wait_for_task_completion(job.id)
	if job["is"] != OK and _bad == "": _bad = "cannot write " + str(job.path)
