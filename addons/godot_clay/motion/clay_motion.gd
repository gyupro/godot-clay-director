extends RefCounted
## addons/godot_clay/motion/clay_motion.gd — the motion system's front door: a cue sheet plays on figures.
## License: AGPL-3.0-or-later (godot_clay).
##
##   const ClayMotion := preload("res://addons/godot_clay/motion/clay_motion.gd")
##   var motion := ClayMotion.new()
##   motion.setup(sheet, { "hero": $Hero })      # figures already in the scene (ClayFigure.build(), or any humanoid rig)
##   motion.setup(sheet, {}, self)               # or: build a mannequin under `self` for every cast entry without a node
##   motion.apply(f)                             # every figure in the pose of frame f (any frame, any order)
##   motion.subject("hero", f)                   # feet, facing, eyes for the camera: give it to rig.subject_fn / clay_subject
##
## The sheet is godot_cartoon's cue sheet format (keys with the same meaning have the same names):
##   { "fps": 24, "frames": [first, last],
##     "cast":    { "<id>": { "pos": [x, y, z], "yaw": rad } | { "seat": "<seat>" }, + model, tint, scale, idle, sit_idle, walk },
##     "seats":   { "<name>": { "pos": [x, y, z], "yaw": rad, "h": seat top, "feet": "flat" | "tucked" | [half spread, forward] } },
##     "targets": { "<name>": [x, y, z] },
##     "surfaces": { "<name>": { "pos": [x, y, z], "size": [w, h, d], "yaw": rad } },     boxes a hand may lie on
##     "cues":    [ { "f", "who", move | turn | sit | stand | rise | do | look | reach ... } ] }
## Positions are in the space of the figures' parent. Everything is a pure function of the frame: apply(f) leaves the
## same pose whatever was shown before, and subject(id, f) reads no node at all.
## The figures have to be inside the scene tree when setup() is called (the AnimationTree looks its skeleton up by path).
##
## Sources: the cue format, the lower-body planner, look and reach follow godot_cartoon project/acting (the author's own
## project; each file here says what it took). Clips: motion_clips.gd (CC0 libraries, THIRD_PARTY.md).

const Actor := preload("res://addons/godot_clay/motion/motion_actor.gd")
const Clips := preload("res://addons/godot_clay/motion/motion_clips.gd")
const Surface := preload("res://addons/godot_clay/motion/motion_surface.gd")

var fps := 24.0
var sheet := {}
var actors := {}             # id -> motion_actor
var order: PackedStringArray = []
var targets := {}
var clips: Clips
var surface: Surface
var notes: PackedStringArray = []


static func load_sheet(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## figures: { id: Node3D }. A cast entry without a figure gets a mannequin (look/clay_figure.gd) under `parent`
## when one is given. options: { fps, clips: a motion_clips.gd to share, anim_dirs: [...], use_clips: false = no library }.
func setup(p_sheet: Dictionary, figures: Dictionary = {}, parent: Node3D = null, options: Dictionary = {}) -> void:
	sheet = p_sheet
	fps = float(options.get("fps", sheet.get("fps", 24.0)))
	targets = sheet.get("targets", {})
	surface = Surface.new()
	surface.add_sheet(sheet.get("surfaces", {}))
	if options.get("use_clips", true):
		clips = options.get("clips") if options.get("clips") != null else Clips.new(options.get("anim_dirs", []))
	var cast: Dictionary = sheet.get("cast", {})
	var nodes := {}
	for cid in cast:
		var c: Dictionary = cast[cid]
		var fig: Node3D = figures.get(cid)
		if fig == null and parent != null:
			var spec := {"name": str(cid), "model": str(c.get("model", "y-bot-tpose"))}
			for k: String in ["tint", "scale", "part_colours", "models_dir", "pose"]:
				if c.has(k):
					spec[k] = c[k]
			fig = load("res://addons/godot_clay/look/clay_figure.gd").build(spec)
			parent.add_child(fig)
		if fig == null:
			notes.append("cast '%s' has no figure" % cid)
			continue
		nodes[str(cid)] = fig
		actors[str(cid)] = Actor.new()
		order.append(str(cid))
	for cid in order:                                  # every actor exists before any is set up: targets may name them
		actors[cid].setup(cid, nodes[cid], cast[cid], sheet, self)
		notes.append_array(actors[cid].notes)
	if clips != null:
		notes.append_array(clips.notes)
		clips.free_sources()                           # the baked clips stay; the source scenes are not needed any more
	for n in notes:
		push_warning("ClayMotion: " + n)


func frame_range() -> Array:
	var fr: Array = sheet.get("frames", [0, 0])
	return [int(fr[0]), int(fr[1])]


## Poses every figure at frame f.
func apply(f: int) -> void:
	var again: Array = []
	for cid in order:
		actors[cid].evaluate(f)
		if actors[cid].dynamic:
			again.append(cid)
	for cid in again:                                  # they followed something of a figure that was posed after them
		actors[cid].evaluate(f)


## Where a figure stands at frame f, for the camera: { x, y, z, yaw, ex, ey, ez, vx, vy, vz } or null. A pure function.
func subject(id: String, f: int) -> Variant:
	if not actors.has(id):
		return null
	var out: Dictionary = actors[id].subject(f)
	var v: Vector3 = actors[id].velocity(f)
	out["vx"] = float(v.x)
	out["vy"] = float(v.y)
	out["vz"] = float(v.z)
	return out


func subjects() -> Array:
	return Array(order)


## targets the planner may use (known before any frame is evaluated): a target, "<seat>.front", "surface:<name>", a cast id
func static_point(name: String) -> Vector3:
	var p: Variant = fixed_point(name)
	if p != null:
		return p
	var cast: Dictionary = sheet.get("cast", {})
	if cast.has(name) and cast[name].has("pos"):
		var a: Array = cast[name].pos
		return Vector3(a[0], a[1], a[2])
	notes.append("unknown target '%s'" % name)
	push_warning("ClayMotion: unknown target '%s'" % name)
	return Vector3.ZERO


## a point that never moves: a target with three numbers, "<seat>.front", "surface:<name>". null = not one of those
func fixed_point(name: String) -> Variant:
	if targets.has(name) and targets[name] is Array and targets[name].size() == 3:
		return Vector3(targets[name][0], targets[name][1], targets[name][2])
	var seats: Dictionary = sheet.get("seats", {})
	if name.ends_with(".front") and seats.has(name.trim_suffix(".front")) and not order.is_empty():
		var a: RefCounted = actors[order[0]]
		if a.plan != null:
			return a.plan.seat_front(name.trim_suffix(".front"))
		var se: Dictionary = seats[name.trim_suffix(".front")]          # asked while the first plan is being built
		var yaw := float(se.get("yaw", 0.0))
		return Vector3(se.pos[0], se.pos[1], se.pos[2]) + Vector3(sin(yaw), 0, cos(yaw)) * 0.2
	if name.begins_with("surface:"):
		return surface.top_centre(name.substr(8))
	return null
