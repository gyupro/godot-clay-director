extends RefCounted
## Drawn frames straight into a film or into picture files. The graphics card hands each frame over when it is ready and meanwhile the next ones are drawn; ffmpeg packs them, on the card when it can (card.gd).
## Waiting for every single frame and packing it here took five times as long.   License: AGPL-3.0-or-later (godot_clay).
##   var film := Reel.new(); var bad := film.open("C:/out/a.mp4", port.size, 24.0)     "" or why not (ffmpeg is not there)
##   await film.add(port)                                                              the frame that is drawn next, in this order
##   bad = await film.done()                                                           waits for the last frame and for ffmpeg
const Card := preload("res://addons/godot_clay/cli/card.gd")
const PNG: Array[String] = ["-fps_mode", "passthrough", "-c:v", "png", "-compression_level", "1", "-pred", "sub", "-pix_fmt", "rgb24", "-start_number", "0"]          # path: "C:/out/%05d.png"
const AHEAD := 16          # this many frames at most lie in memory (1920x1080: 8 MB each)
var _pipe := {}
var _writer := Thread.new()
var _lock := Mutex.new()
var _full := Semaphore.new()
var _frames := {}          # {number: bytes}: what has come from the card and is not written yet
var _asked := 0
var _written := 0
var _broken := false
var _over := false

func open(path: String, size: Vector2i, fps := 24.0, codec: Array[String] = []) -> String:
	if codec.is_empty(): codec = Card.video()
	var say := ["-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", "%dx%d" % [size.x, size.y], "-r", str(fps), "-i", "-"]; say.append_array(codec); say.append(path)
	_pipe = OS.execute_with_pipe("ffmpeg", say); if _pipe.is_empty(): return "ffmpeg does not start: it has to be installed and in the PATH"
	_writer.start(_write); return ""

func add(port: SubViewport) -> void:
	var tree: SceneTree = Engine.get_main_loop()
	while _waiting() >= AHEAD and not _broken: await tree.process_frame
	await RenderingServer.frame_post_draw
	var n := _asked; _asked += 1; var card := RenderingServer.get_rendering_device()
	if card != null and card.texture_get_data_async(RenderingServer.texture_get_rd_texture(port.get_texture().get_rid()), 0, _come.bind(n)) == OK: return
	var img := port.get_texture().get_image(); img.convert(Image.FORMAT_RGBA8); _come(img.get_data(), n)          # the Compatibility renderer cannot hand over later

func done() -> String:
	var tree: SceneTree = Engine.get_main_loop()
	while _waiting() > 0 and not _broken: await tree.process_frame
	_over = true; _full.post(); _writer.wait_to_finish(); _pipe.stdio.close()
	while OS.is_process_running(_pipe.pid): await tree.process_frame
	var code := OS.get_process_exit_code(_pipe.pid); if code == 0 and not _broken: return ""
	return "ffmpeg ended with %d: %s" % [code, (_pipe.stderr as FileAccess).get_as_text().strip_edges().left(300)]

func _waiting() -> int: _lock.lock(); var n := _asked - _written; _lock.unlock(); return n
func _come(bytes: PackedByteArray, n: int) -> void: _lock.lock(); _frames[n] = bytes; _lock.unlock(); _full.post()
func _write() -> void:
	while true:
		_full.wait(); if _over: return
		while true:
			_lock.lock(); var bytes: PackedByteArray = _frames.get(_written, PackedByteArray()); _frames.erase(_written); _lock.unlock()
			if bytes.is_empty(): break
			if not _pipe.stdio.store_buffer(bytes): _broken = true
			_lock.lock(); _written += 1; _lock.unlock()
