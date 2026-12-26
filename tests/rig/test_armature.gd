extends "res://tests/rig/lib.gd"
## Rest frames and the edit tools against Blender's edit mode, and what a broken skeleton is told.   License: AGPL-3.0-or-later (godot_clay).

const Armature := preload("res://addons/godot_clay/rig/armature.gd")

func _initialize() -> void:
	var ref: Dictionary = load_json(arg("ref")); _rests(ref.rest); _tools(ref.cases); _names(ref.flip); _broken(); done("rig armature")

func _rests(rows: Array) -> void:
	var a: RefCounted = Armature.from(rows)
	# Blender's own Y axis leaves the bone by up to 0.02 degrees where it is nearly straight ahead
	for i in rows.size(): frame("rest" if i < 46 else "rest, ahead", a.rest(rows[i].name), xf(rows[i].rest), rows[i].name, POS, ANGLE if i < 46 else 0.025, SIZE if i < 46 else 3e-4)

func _tools(cases: Array) -> void:
	for c in cases.size():
		var a: RefCounted = Armature.from(cases[c].start)
		for s in (cases[c].steps as Array).size():
			var step: Dictionary = cases[c].steps[s]; var op: Array = step.op; var what := "case %d step %d %s" % [c, s, op]; var ok := true
			match op[0]:
				"extrude": ok = a.extrude(op[1], v3(op[2])) != ""
				"subdivide": ok = a.subdivide(op[1], op[2]).size() == op[2] + 1
				"symmetrize": a.symmetrize(PackedStringArray(op[1]))
				"set_parent": ok = a.set_parent(op[1], op[2], op[3])
				"set_roll": ok = a.set_roll(op[1], op[2])
				"roll_to": ok = a.roll_to(op[1], v3(op[2]))
				"remove": ok = a.remove(op[1])
			holds(op[0], ok, what + " refused: " + a.error); holds(op[0], a.check().is_empty(), what + " leaves %s" % [a.check()])
			var want := {}; for b: Dictionary in step.bones: want[b.name] = b
			holds(op[0], a.size() == want.size(), what + ": %s, want %s" % [a.names(), want.keys()])
			for n: String in want:
				if not a.has(n): holds(op[0], false, what + ": no " + n); continue
				var b: Dictionary = want[n]; var g: Dictionary = a.bone(n); near(op[0], g.head, v3(b.head), what + " head of " + n); near(op[0], g.tail, v3(b.tail), what + " tail of " + n)
				seen(op[0], "r", absf(wrapf(g.roll - b.roll, -180, 180)), ANGLE, what + " roll of " + n)
				holds(op[0], g.parent == b.parent and g.connected == b.connected, what + ": %s hangs on %s %s, want %s %s" % [n, g.parent, g.connected, b.parent, b.connected])

func _names(rows: Array) -> void:
	for r: Array in rows:
		if ":" in r[0]: holds("names", Armature.flip_name(r[0]) == "mixamorig:RightArm", r[0]); continue     # ours: Blender leaves it
		holds("names", Armature.flip_name(r[0]) == r[1], "%s -> %s, want %s" % [r[0], Armature.flip_name(r[0]), r[1]])

func _broken() -> void:
	var says := func(list: Array, part: String) -> void: var m: Array = Armature.from(list).check(); holds("broken", m.size() > 0 and m.any(func(t: String) -> bool: return part in t), "%s: %s" % [part, m])
	says.call([{"name": "a", "tail": Vector3.UP}, {"name": "b", "head": Vector3.UP, "tail": Vector3.UP}], "\"b\" has no length")
	says.call([{"name": "a", "tail": Vector3.UP}, {"name": "a", "tail": Vector3.DOWN}], "two bones are called \"a\"")
	says.call([{"name": "a", "tail": Vector3.UP, "parent": "c"}, {"name": "b", "tail": Vector3.UP, "parent": "a"}, {"name": "c", "tail": Vector3.UP, "parent": "b"}], "\"a\" hangs on itself")
	says.call([{"name": "a", "tail": Vector3.UP, "parent": "nobody"}], "\"nobody\", which is not there")
	says.call([{"name": "a", "tail": Vector3.UP}, {"name": "b", "head": Vector3.ONE, "tail": Vector3.ZERO, "parent": "a", "connected": true}], "\"b\" is connected")
	says.call([{"name": "a", "tail": Vector3(NAN, 0, 0)}], "\"a\": a number that is none")
	# a tool that refuses has changed nothing and names the bone
	var a := Armature.new(); a.add("a", Vector3.ZERO, Vector3.UP); a.add("b", Vector3.ZERO, Vector3.ONE, 0, "a", true); a.add("c", Vector3.ZERO, Vector3(2, 2, 2), 10, "b"); var before := var_to_bytes(a.bones)
	for f: Callable in [a.add.bind("d", Vector3.ONE, Vector3.ONE), a.add.bind("d", Vector3.ZERO, Vector3.ONE, 0.0, "zz"), a.extrude.bind("b", Vector3.ONE), a.extrude.bind("zz", Vector3.ONE), a.set_parent.bind("a", "c"), a.set_parent.bind("a", "a"),
			a.roll_to.bind("a", Vector3.UP), a.subdivide.bind("zz", 2), a.subdivide.bind("a", 0), a.symmetrize.bind(PackedStringArray(["a", "zz"])), a.remove.bind("zz")]:
		var r: Variant = f.call(); holds("broken", not r and a.error.contains("\"") and var_to_bytes(a.bones) == before, "%s gave %s, error '%s'" % [f.get_method(), r, a.error])
	holds("broken", a.add("a", Vector3.ZERO, Vector3.UP) == "a.001" and a.extrude("a.001", Vector3(0, 3, 0)) == "a.002" and a.check().is_empty(), "free names")
	holds("broken", a.order().size() == 5 and a.under("a") == PackedStringArray(["a", "b", "c"]), "order")
