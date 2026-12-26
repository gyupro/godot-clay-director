extends SceneTree
## clay.sh rig build | bind | check | export: a character's sheet (rig/sheet.gd) from the command line. License: AGPL-3.0-or-later (godot_clay).
##
##   build   the bones: roll, parents, both sides; out: .json (the finished bones), .glb or .tscn (the skeleton)
##   bind    the skin on them; out: .glb or .tscn at rest
##   check   what cannot work, which bone is which, and the numbers of every move (rig/measure.gd); no file
##   export  all of it with its moves; out: .glb or .tscn
## The report is JSON in `json`; exit code 0 ok, 2 bad input, 3 it was read but cannot work.

const Export := preload("res://addons/godot_clay/rig/export.gd")
const Humanoid := preload("res://addons/godot_clay/rig/humanoid.gd")
const Measure := preload("res://addons/godot_clay/rig/measure.gd")
const Sheet := preload("res://addons/godot_clay/rig/sheet.gd")

func _initialize() -> void:
	var o := {}
	for a in OS.get_cmdline_user_args(): var cut := a.find("="); if cut > 0: o[a.left(cut)] = a.substr(cut + 1)
	var report := {"command": o.get("rig", ""), "ok": false}; var code := _run(o, report); report.ok = code == 0
	if o.has("json"):
		var f := FileAccess.open(o.json, FileAccess.WRITE); if f: f.store_string(JSON.stringify(report, "  "))
	print("[rig] ", report.command, " ", "ok" if code == 0 else "FAILED: %s" % [report.get("bad", [])]); quit(code)

func _run(o: Dictionary, report: Dictionary) -> int:
	var what: String = report.command
	if not what in ["build", "bind", "check", "export"]: report.bad = ["no such command: build | bind | check | export"]; return 2
	var c := Sheet.read(o.get("sheet", ""), {"build": "bones", "bind": "skin"}.get(what, "all")); report.bad = c.bad; report.notes = c.notes
	if c.armature == null: return 2
	var a: RefCounted = c.armature; report.bones = a.size()
	if c.bad: return 3
	if what == "check" or what == "build": var who := Humanoid.find(a); report.humanoid = {"bones": who.bones, "facing": snappedf(who.facing, 0.1), "notes": who.notes}
	if c.parts: report.skin = c.parts.map(func(p: Dictionary) -> Dictionary: return {"name": p.name, "places": p.weights.mesh.verts.size(), "bones_per_place": p.weights.most()})
	if what == "check":
		report.moves = {}
		for n: String in c.moves: report.moves[n] = Measure.move(c, n)
		return 0
	var out: String = o.get("out", "")
	if out == "": return 0
	if what == "build" and out.ends_with(".json"):
		var f := FileAccess.open(out, FileAccess.WRITE)
		if f == null: report.bad = ["cannot write %s" % out]; return 2
		f.store_string(JSON.stringify({"bones": a.bones.map(func(b: Dictionary) -> Dictionary: return {"name": b.name, "head": [b.head.x, b.head.y, b.head.z], "tail": [b.tail.x, b.tail.y, b.tail.z], "roll": b.roll, "parent": b.parent, "connected": b.connected})}, "  ")); report.out = out; return 0
	var moves := Sheet.animations(c) if what == "export" else {}; var why := ""
	if out.ends_with(".tscn"):
		var top := Sheet.scene(c, moves); var packed := PackedScene.new()
		if top == null or packed.pack(top) != OK or ResourceSaver.save(packed, out) != OK: why = "cannot write %s" % out
		if top: top.free()
	else: why = Export.save(out, a, c.parts, moves, c.fps)
	if why != "": report.bad = [why]; return 2
	report.out = out; report.animations = moves.keys(); return 0
