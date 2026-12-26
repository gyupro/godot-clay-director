extends "res://tests/export/doing.gd"
## The words for pictures and moves, framings asked for in words, what a camera shows and every command on lists of shots against CozyClay 3.3.10 (ref_framing.mjs).
## License: AGPL-3.0-or-later (godot_clay).
const Words := preload("res://addons/godot_clay/shots/words.gd")

func _initialize() -> void:
	var ref := reference()
	for i in ref.pictures.size():
		var r: Dictionary = ref.pictures[i]; var tall: float = r.tall if r.tall != null else 1.8; var p := Words.picture(r.pos, r.who, r.fov, tall, r.film); check("picture", "%d" % i, p, r.want); letters("picture", "%d slate" % i, Words.slate(p), r.slate)
	for i in ref.moves.size(): var r: Dictionary = ref.moves[i]; check("move", "%d" % i, Words.move(r.a, r.b, r.who, r.seconds, r.tall, r.film), r.want)
	for i in ref.sequences.size(): var r: Dictionary = ref.sequences[i]; letters("moves in a row", "%d" % i, Words.move_slate(r.list), r.slate); letters("moves in a row", "%d said" % i, Words.move_phrase(r.list), r.phrase)
	for i in ref.prompts.size(): var r: Dictionary = ref.prompts[i]; letters("paragraph", "%d %s" % [i, Rec.json(r.o).left(300)], Words.compose(r.o), r.want)
	for r: Dictionary in ref.spoken: check("spoken", str(r.w), Words.intent({"intent": {"size": r.w, "level": r.w, "view": r.w, "side": r.w}}).intent, r.want)
	for r: Dictionary in ref.shapes: check("named", str(r.a), Words.frame_args(r.a), r.want, 1e-9, false)
	for r: Dictionary in ref.samples: check("frames of a sheet", str([r.count, r.range, r.most]), Framing.sample_frames(r.range, int(r.count), int(r.most)), r.want)
	for i in ref.checked.size(): _checked(i, ref.checked[i])
	for i in ref.framed.size():
		var r: Dictionary = ref.framed[i]; count_ids(); var want: Dictionary = JSON.parse_string(r.want); var st := state_of(r.s); var got := Do.run("shot.frame", st, r.args); answered("framed", "%d %s" % [i, r.args.framing.intent], got, want.got); after("framed", "%d" % i, got.get("state", st), want.after)
	for i in ref.chains.size():
		var r: Dictionary = ref.chains[i]; count_ids(); var st := state_of(r.s); var both: Dictionary = JSON.parse_string(r.text); var want: Array = both.got
		for k in both.steps.size():
			var s: Dictionary = both.steps[k]; var before := Rec.json(Do.shots_of(st)); var kept := st; var got := Do.run(s.op, st, s.args); var name := "%d.%d" % [i, k]; answered(s.op, name, got, want[k].got); st = got.get("state", st); after(s.op, name, st, want[k].after)
			if Rec.json(Do.shots_of(kept)) != before: letters("state given stays", name + " " + s.op, "changed", "as it was")
			else: letters("state given stays", name, "", "")
			if Rec.json(Do.shots_of(st)) != Rec.json(want[k].after.shots): break          # one thing gone wrong is told once
	Ids.maker = Callable(); finish("framing")

func _checked(i: int, r: Dictionary) -> void:
	var st := state_of(r.s); var name := "%d" % i; var who: Array = r.who
	var fits := func(what: String, got: Variant, want: Variant) -> void:
		if want is Dictionary and want.has("error"): answered(what, name, got, want)
		else: check(what, name, got, want, 1e-9, false)
	fits.call("what is seen", Framing.checks_of(who, st), r.checks)
	fits.call("over frames", Framing.checks_over(who, st, r.frames.map(func(f: float) -> int: return int(f)), func(f: int) -> Variant:
		if f == 50: return null
		var c: Dictionary = st.camera; return st.merged({"frame": f, "camera": c.merged({"position": c.position.merged({"x": c.position.x + f * 0.03}, true)}, true)}, true)), r.over)
	for k in st.characters.size():
		var c: Dictionary = st.characters[k]; check("what hides", "%s.%d" % [name, k], Framing.hidden_from(c, st.camera.position, st), r.hides[k], 1e-9, false); var b: Variant = Framing.world_box(c, st); check("box", "%s.%d" % [name, k], {"min": b.min, "max": b.max} if b != null else null, r.box[k])
	fits.call("where all stand", Framing.facts(st, r.asked.get("shotIds"), r.asked.get("first", [])), r.facts)
