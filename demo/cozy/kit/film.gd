extends Node
## Draws the films of demo/cozy. bash demo/cozy/run.sh <film> check|draw|sheet|film [key=value ..]; what a film may say is in README.md.
## License: AGPL-3.0-or-later (godot_clay).
##   check   no window: the set, the motions (compiled when they changed; again=1, only=<who>), what the checks say, the cameras; motions are kept in out/cc/<film>/takes
##   draw    frames=0..95:12 | 3,20,41 (default 9 across the film)  size=640x360   look= light= floor= theme= (instead of the film's own)  cam=x,y,z,tx,ty,tz[,mm] a camera of your own  cols=3: out/cc/<film>/draw/f0012.png and all of them in draw.png;  into=res://out/cc/mine/ writes into another folder
##           one=C:/any/sheet.jpg: that one file and no others;  tell=1: says what check says as well
##   sheet   the frames the film names in `ref` beside the pictures of the original: out/cc/<film>/sheet_<name>.png (ours in the original's grid) and both_<name>.png
##   words   what a motion spec may say (motion3/describe.gd): topic=essentials | skills | channels | goals | objects | anchors .. name=walkTo
##   film    from=.. to=.. part=600: straight into out/cc/<film>/part_<from>.mp4, a new file every `part` frames; between two of them others may have the graphics card (run.sh joins them)
const Play := preload("res://demo/cozy/kit/play.gd")
const Figure := preload("res://demo/cozy/kit/cube_figure.gd")
const Player := preload("res://addons/godot_clay/motion3/player.gd")
const Commands := preload("res://addons/godot_clay/stage/commands.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Travel := preload("res://addons/godot_clay/stage/travel.gd")
const Look := preload("res://addons/godot_clay/stage/thing_look.gd")
const Nodes := preload("res://addons/godot_clay/stage/build/thing_nodes.gd")
const Lights := preload("res://addons/godot_clay/stage/build/lights.gd")
const StageSet := preload("res://addons/godot_clay/stage/build/stage_set.gd")
const Finish := preload("res://addons/godot_clay/stage/build/finish.gd")
const Effects := preload("res://addons/godot_clay/look/clay_effects.gd")
const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
const Pictures := preload("res://addons/godot_clay/cli/pictures.gd")
const Reel := preload("res://addons/godot_clay/cli/reel.gd")
const REF := "res://out/cc/ref/"
var args := {}
var play := Play.new()
var out := ""
var port: SubViewport
var stage: Node3D
var cam: Camera3D
var nodes := {}
var lamps := {}
var smoke: Node3D
var actors := {}                    # {id: {figure, player}}

func run(given: PackedStringArray) -> int:
	for s: String in given: var i := s.find("="); if i > 0: args[s.left(i)] = s.substr(i + 1)
	var bad: String = await _run(); if bad != "": printerr("film: ", bad)
	print("done" if bad == "" else "FAILED"); return 0 if bad == "" else 2

func _run() -> String:
	if args.get("mode") == "words": var d: Variant = load("res://addons/godot_clay/motion3/describe.gd").describe(args.get("topic", "essentials"), args.name if args.get("name", "") != "" else null); print(d if d is String else JSON.stringify(d, "  ")); return ""
	var name: String = args.get("film", ""); var mode: String = args.get("mode", "check"); var t0 := Time.get_ticks_msec(); var other := {}; for k: String in ["look", "light", "floor", "theme"]: if args.has(k): other[k] = args[k]
	var bad := play.open(name, other); if bad != "": return bad
	out = args.get("into", Play.OUT + name).trim_suffix("/") + "/"; DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out)); bad = play.rehearse(args.get("again") == "1", args.get("only", "")); if bad != "": return bad
	if mode == "check": return _check(t0)
	if args.get("tell") == "1": _check(t0)          # the first part of a film says what check says, so nobody has to start Godot twice
	else: for s: String in play.said: print("! ", s.left(300))
	if DisplayServer.get_name() == "headless": return "pictures need a window: run without --headless"
	await _turn(); var t1 := Time.get_ticks_msec()
	await _put_up(_size("640x360" if mode in ["draw", "sheet"] else "%dx%d" % [play.film.get("size", [1280, 720])[0], play.film.get("size", [1280, 720])[1]]))
	match mode:
		"draw": bad = await _draw(_frames(args.get("frames", "")))
		"sheet": bad = await _sheets()
		"film": bad = await _parts(int(args.get("from", 0)), mini(int(args.get("to", play.frames - 1)), play.frames - 1), maxi(1, int(args.get("part", play.frames))))
		_: bad = "no mode called %s (check, draw, sheet, film)" % mode
	print("%s: %.1f s, of them %.1f with the graphics card" % [mode, (Time.get_ticks_msec() - t0) / 1000.0, (Time.get_ticks_msec() - t1) / 1000.0]); _over(); StageSet.remove(stage); port.free(); return bad
## Everything that needs no graphics card is done: run.sh stands in line for it now and says when it is our turn. The turns of one job are counted: <turn>.0.ask, <turn>.0.go, <turn>.0.over, <turn>.1.ask ..
var _turns := 0
func _turn() -> void:
	if not args.has("turn"): return
	FileAccess.open("%s.%d.ask" % [args.turn, _turns], FileAccess.WRITE).close()
	while not FileAccess.file_exists("%s.%d.go" % [args.turn, _turns]): await get_tree().create_timer(0.05).timeout
func _over() -> void: if args.has("turn"): FileAccess.open("%s.%d.over" % [args.turn, _turns], FileAccess.WRITE).close(); _turns += 1
func _size(other: String) -> Vector2i: var s: PackedStringArray = str(args.get("size", other)).split("x"); return Vector2i(int(s[0]), int(s[1]))
func _frames(text: String) -> Array:
	var n := play.frames
	if text == "": return range(9).map(func(i: int) -> int: return roundi(i * (n - 1) / 8.0))
	if ".." in text: var a := text.split(".."); var b := a[1].split(":"); return range(int(a[0]), mini(int(b[0]), n - 1) + 1, maxi(1, int(b[1]) if b.size() > 1 else 1))
	return Array(text.split(",")).map(func(s: String) -> int: return clampi(int(s), 0, n - 1))

func _check(t0: int) -> String:
	var lit: Dictionary = Lights.pick(play.set_of.scene.objects); print("%s: %d frames, %d fps, %d things, %d of %d lamps drawn, %d with a shadow" % [play.name, play.frames, int(play.fps), play.things.size(), lit.drawn.size(), lit.drawn.size() + lit.left_out.size(), lit.shadows.size()])
	for r: String in play.report: print(r)
	var last := -1
	for f in range(0, play.frames, 4):
		var c := play.camera(f); var i := play.shot_index(f)
		if i != last: var s: Dictionary = play.film.get("shots", [{}])[i] if play.film.has("shots") else {}; print("shot %d %s from %d: %.1f mm at (%.2f %.2f %.2f)" % [i + 1, s.get("name", ""), int(s.get("from", 0)), 12.0 / tan(deg_to_rad(c.fov) / 2.0) * 27.0 / 32.0, c.pos.x, c.pos.y, c.pos.z]); last = i
		if c.pos.y < 0.05: play.said.append("the camera is under the floor at frame %d (%.2f)" % [f, c.pos.y])
	for s: String in play.said: print("! ", s.left(300))
	print("check: %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0)); return ""

# ------------------------------------------------------------------ the stage
func _put_up(size: Vector2i) -> void:
	port = SubViewport.new(); port.size = size; port.msaa_3d = Viewport.MSAA_4X; port.positional_shadow_atlas_size = 4096; port.render_target_update_mode = SubViewport.UPDATE_ALWAYS; port.own_world_3d = true; get_tree().root.add_child(port); Pictures.hurry(); await get_tree().process_frame
	stage = Node3D.new(); port.add_child(stage); cam = Camera3D.new(); port.add_child(cam); cam.make_current(); cam.near = 0.05; cam.far = float(play.film.get("far", 200.0)); var film := play.film; var objects: Array = play.set_of.scene.objects; var files: Dictionary = play.set_of.scene.get("files", {})
	nodes = Nodes.build(stage, objects, files); lamps = Lights.build(stage, objects, nodes); var look: String = film.get("look", "toon")
	for id: String in film.get("cast", {}):          # the drawn look draws a figure's lines itself, as thin as every other line
		var who: Dictionary = film.cast[id]; var f := Figure.build(who.get("figure", "cube"), (who if who.has("ink") or look != "toon" else who.merged({"ink": false})).merged({"name": id}, true)); stage.add_child(f); var p := Player.new(); var bad := p.setup(play.cast[id].take.merged({"objects": {}}, true), f, {}); p.keep_place = true
		if bad != "": printerr("film: ", id, ": ", bad)
		actors[id] = {"figure": f, "player": p}
	var fx := objects.filter(func(o: Dictionary) -> bool: return o.get("renderer") == "effect")
	if fx.size():
		smoke = Effects.create(fx, play.fps); smoke.pose_fn = _emitter; stage.add_child(smoke)
	var floor: Variant = film.get("floor", true); var opts := {"theme": film.get("theme", "light" if look == "greybox" else "dark"), "grid": floor is String and floor == "grid", "deck": floor is not bool or floor, "maps": files, "own_curve": true, "shadow_distance": film.get("shadow_distance", 40.0)}
	var room := StageSet.build(stage, play.stage, opts); var deck := room.get_node_or_null("Deck")
	if floor is String and floor.begins_with("#") and deck != null: for k: String in ["deck_color", "deck_emissive"]: deck.material_override.set_shader_parameter(k, Color.html(floor))
	if look == "toon": Finish.dress(stage)
## Where an effect comes out at a frame, on whatever carries it: a hand, a car, a motion.
func _emitter(id: String, f: int) -> Dictionary: var o: Dictionary = play.things[id]; var d := M4.decompose(Nodes.world(play.things, o, f, play.take, play.people())); return {"p": d[0], "q": d[1], "level": Travel.level(id, f, play.take) if Travel.shown(id, f, play.take, play.things) else 0.0}
var _movers: Variant = null          # after the first picture only these are placed again
func _set_frame(f: int) -> void:
	var objects: Array = play.set_of.scene.objects
	for id: String in actors:
		var a: Dictionary = actors[id]; a.figure.visible = play.here(id, f); a.player.apply(f)
		a.figure.transform = play.body(id, f); var held: Array = play.fists(id, f); Figure.RigModel.set_grip(a.figure, held[0], held[1])
		var bones := Player.find_skeleton(a.figure); if bones != null: bones.force_update_all_bone_transforms()
	var them := play.people(); Nodes.place(nodes, objects, f, play.take, them, [], _movers); if _movers == null: _movers = Nodes.moving(objects, play.take)
	Lights.place(lamps, objects, f, play.take, them)
	if smoke != null: smoke.set_frame(f)
	if args.has("cam"): var c: Array = Array(str(args.cam).split(",")).map(func(s: String) -> float: return float(s)); var p := Vector3(c[0], c[1], c[2]); cam.transform = Transform3D(Basis.looking_at((Vector3(c[3], c[4], c[5]) - p).normalized(), Vector3.UP if absf((Vector3(c[3], c[4], c[5]) - p).normalized().y) < 0.99 else Vector3.FORWARD), p); cam.fov = rad_to_deg(Play.Lens.mm_to_fov(c[6] if c.size() > 6 else 28.0))
	else: var c := play.camera(f); cam.transform = Transform3D(c.basis, c.pos); cam.fov = c.fov; _aside(c.shift, c.fov)
## The picture is a part of a wider one: the lens looks at a place `shift` (parts of its width and height) right and down of its middle.
var _is_aside := false
var _told := false
func _aside(shift: Vector2, fov: float) -> void:
	if shift != Vector2.ZERO: var tall := 2.0 * cam.near * tan(deg_to_rad(fov) / 2.0); cam.set_frustum(tall, Vector2(-shift.x * tall * port.size.x / port.size.y, shift.y * tall), cam.near, cam.far); _is_aside = true
	elif cam.projection == Camera3D.PROJECTION_FRUSTUM and not _is_aside and not _told: _told = true; print("film: the film turns the camera's lens aside itself. The word for it is \"shift\": [right, down] of a shot (parts of the width and height). Glows follow the lens by themselves: do not set them aside")
	elif _is_aside: cam.projection = Camera3D.PROJECTION_PERSPECTIVE; _is_aside = false
var _warm := false
func _picture(f: int) -> Image:
	_set_frame(f)
	for i in (2 if _warm else 10): await get_tree().process_frame
	await RenderingServer.frame_post_draw; _warm = true; return port.get_texture().get_image()

# ------------------------------------------------------------------ pictures
## The file of a picture in the film's folder. One of the same name in the other format is from an earlier time: it goes, so that nobody looks at the old one.
func _named(name: String) -> String:
	var p := ProjectSettings.globalize_path(out + name); for e in ["png", "webp"]: if e != Pictures.ending() and FileAccess.file_exists(p + "." + e): DirAccess.remove_absolute(p + "." + e)
	return p + "." + Pictures.ending()
func _write(img: Image, name: String) -> void: var p := _named(name); if Pictures.write(img, p) != OK: printerr("cannot write ", p)
func _draw(list: Array) -> String:
	if args.has("one"):          # only the pictures side by side, as a JPEG: what mcp.py hands to an agent
		var some := []; for f: int in list: var img: Image = await _picture(f); _number(img, f); some.append(img)
		var n := int(args.get("cols", 1 if some.size() == 1 else 2 if some.size() in [2, 4] else 3)); return "" if _tiles(some, n, mini(some[0].get_width(), 1920 / n)).save_jpg(args.one, 0.86) == OK else "cannot write " + args.one
	var to := ProjectSettings.globalize_path(out + "draw"); DirAccess.make_dir_recursive_absolute(to); var all := []; var files := Pictures.new()
	for f: int in list: var img: Image = await _picture(f); files.save(img.duplicate(), _named("draw/f%04d" % f)); _number(img, f); all.append(img)
	var bad := await files.done(); if bad != "": return bad
	var cols := int(args.get("cols", clampi(ceili(sqrt(all.size())), 1, 5))); _write(_tiles(all, cols, mini(all[0].get_width(), 1920 / cols)), "draw"); print("%d pictures in %s, together in %sdraw.%s" % [all.size(), out + "draw", out, Pictures.ending()]); return ""
## A long film in parts: prepared once, and the graphics card is given back and asked for again between two parts.
func _parts(a: int, b: int, part: int) -> String:
	for f in range(a, b + 1, part):
		if f > a: _over(); await _turn()
		var bad := await _reel(f, mini(f + part - 1, b)); if bad != "": return bad
	return ""
func _reel(a: int, b: int) -> String:
	var film := Reel.new(); var bad := film.open(ProjectSettings.globalize_path(out + "part_%05d.mp4" % a), port.size, play.fps); if bad != "": return bad
	await _picture(a)          # the first one waits until everything is on the card
	for f in range(a, b + 1):
		_set_frame(f)
		for i in int(args.get("settle", 0)): await get_tree().process_frame
		await film.add(port)
	return await film.done()
## ref: [{"sheet": "stones_1.jpg", "grid": [3, 2], "frames": [10, 40, ..], "cell": [523, 294] (default: 16:9 cells), "at": [frame of ours, ..] when it is another one, "part": [x, y, w, h] the part of our picture theirs shows, 0..1}]; every pair is kept in pairs/
func _sheets() -> String:
	var refs: Array = play.film.get("ref", []); if refs.is_empty(): return "film.ref names no pictures of the original"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out + "pairs"))
	for r: Dictionary in refs:
		var theirs := Image.load_from_file(ProjectSettings.globalize_path(REF + r.sheet)); if theirs == null: return "no picture %s" % r.sheet
		theirs.convert(Image.FORMAT_RGB8); var grid: Array = r.grid; var step := Vector2(theirs.get_width() / float(grid[0]), theirs.get_height() / float(grid[1])); var cell := Vector2i(int(step.x), int(minf(step.x * 9.0 / 16.0, step.y))) if not r.has("cell") else Vector2i(int(r.cell[0]), int(r.cell[1])); var w := int(clampf(1920.0 / int(grid[0]), 320, 640)); var size := Vector2i(w, w * cell.y / cell.x); var mine := []; var both := []; var row := []
		if r.has("step"): step = Vector2(r.step[0], r.step[1])
		for i in r.frames.size():
			var f := int(r.at[i] if r.has("at") else r.frames[i]); if f >= play.frames: continue
			var img: Image = await _picture(f); img.convert(Image.FORMAT_RGB8)
			var pair := "pairs/%s_%04d_" % [str(r.sheet).get_basename(), int(r.frames[i])]
			if r.has("part"): img = img.get_region(Rect2i(Vector2i(int(r.part[0] * img.get_width()), int(r.part[1] * img.get_height())), Vector2i(int(r.part[2] * img.get_width()), int(r.part[3] * img.get_height()))))
			_write(img, pair + "ours")
			img.resize(size.x, size.x * img.get_height() / img.get_width(), Image.INTERPOLATE_LANCZOS); _number(img, f); mine.append(img)
			var c := Vector2i(int(step.x * (i % int(grid[0]))), int(step.y * (i / int(grid[0])))); var part := theirs.get_region(Rect2i(c, cell)); _write(part, pair + "ref"); part.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS); both.append(part); row.append(img)
			if row.size() == int(grid[0]) or i == r.frames.size() - 1:
				while row.size() < int(grid[0]): var none := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGB8); both.append(none); row.append(none)
				both.append_array(row); row = []
		var n: String = str(r.sheet).get_basename(); _write(_tiles(mine, int(grid[0]), size.x), "sheet_" + n); _write(_tiles(both, int(grid[0]), size.x), "both_" + n); print("%sboth_%s.%s: the original's rows above ours" % [out, n, Pictures.ending()])
	return ""
static func _tiles(all: Array, cols: int, w: int) -> Image:
	var h := 0
	for i: Image in all:
		i.convert(Image.FORMAT_RGB8); if i.get_width() != w: i.resize(w, i.get_height() * w / i.get_width(), Image.INTERPOLATE_LANCZOS)
		h = maxi(h, i.get_height())
	var sheet := Image.create_empty(cols * w, ceili(all.size() / float(cols)) * h, false, Image.FORMAT_RGB8)
	for i in all.size(): sheet.blit_rect(all[i], Rect2i(0, 0, w, all[i].get_height()), Vector2i(i % cols * w, i / cols * h))
	return sheet
## The frame's number in the corner, in our own little digits.
const DIGITS := ["75557", "26227", "71747", "71717", "55711", "74717", "74757", "71111", "75757", "75717"]
static func _number(img: Image, f: int) -> void:
	var text := str(f); var k := maxi(2, img.get_width() / 240); img.fill_rect(Rect2i(0, 0, (text.length() * 4 + 1) * k, 7 * k), Color(0, 0, 0))
	for i in text.length():
		var rows: String = DIGITS[int(text[i])]
		for y in 5: for x in 3: if int(rows[y]) & (4 >> x): img.fill_rect(Rect2i((i * 4 + 1 + x) * k, (1 + y) * k, k, k), Color(0.95, 0.85, 0.2))
