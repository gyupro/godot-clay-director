extends "res://tests/export/lib.gd"
## What a shot says of itself, its prompts and the facts and prompt of the AI video reference against CozyClay 3.3.10 (ref_prompt.mjs), to the letter.
## License: AGPL-3.0-or-later (godot_clay).
const Meta := preload("res://addons/godot_clay/export/shot_meta.gd")
const Prompt := preload("res://addons/godot_clay/export/prompt.gd")
const Reference := preload("res://addons/godot_clay/export/reference.gd")
const Otio := preload("res://addons/godot_clay/export/otio.gd")

func _initialize() -> void:
	var ref := reference()
	for r: Dictionary in ref.names: letters("name", str(r.c), Meta.name_of(r.c), r.name); letters("name", str(r.c), Meta.described(r.c.get("subject")), r.who)
	for i in ref.subjects.size(): check("who is described", "%d" % i, Prompt.subjects(ref.subjects[i].list, ref.subjects[i].other), ref.subjects[i].want)
	for i in ref.metas.size():
		var r: Dictionary = ref.metas[i]; letters("shot says", "%d" % i, Rec.json(Meta.of(r.o)), Rec.json(r.want))
		for t: Dictionary in r.texts: letters("shot's prompt", "%d %s" % [i, t.target], Prompt.shot(r.use, t.target, t.own), t.text)
	for r: Dictionary in ref.lenses: letters("lens word", str(r.fov), Prompt.lens_word_of_fov(r.fov, r.film.sensorId, r.film.aspectRatio), r.want)
	for r: Dictionary in ref.spoken: letters("thing's name", r.s, Reference.spoken(r.s), r.say); check("thing's name", r.s + " of the menu", Reference._by_menu(r.s), r.menu)
	for t: Dictionary in ref.takes: t.rot = PackedFloat32Array(t.rot); t.hips = PackedFloat32Array(t.hips); t.frameCount = int(t.frameCount)
	for i in ref.films.size(): _film("%d" % i, ref.films[i], ref.takes)
	for r: Dictionary in ref.packs:
		var got := Reference.entries(PackedByteArray([1, 2]), r.fps, int(r.frames), int(r.shots), {"width": 1280, "height": 720}, {"cast": [], "setting": "", "shots": []} if r.more > 0.0 else null); check("pack", "names", got.filter(func(e: Dictionary) -> bool: return e.name != "scene-facts.json").map(func(e: Dictionary) -> String: return e.name), r.files.map(func(f: Array) -> String: return f[0])); letters("pack", "read me", got[-1].data, r.files[-1][1])
	finish("prompt")

func _film(name: String, r: Dictionary, takes: Array) -> void:
	var s: Dictionary = r.s; var plays: Dictionary = r.plays; var cast := {"characters": s.characters, "objects": s.objects, "shots": s.shots, "frameCount": int(r.scene.frameCount), "fps": 24.0, "take_of": func(c: Dictionary) -> Variant: return takes[int(plays[c.id])] if plays.has(c.id) else null}
	var facts := Reference.of_film({"shots": s.shots, "scene": r.scene, "cast": cast, "film": s.filmback, "output": r.output, "fps": 24.0, "setting": r.setting, "actions": r.actions}); letters("film's prompt", name, Reference.text(facts) + "\n", r.files[0]); letters("film's facts", name, Otio.lines(facts) + "\n", r.files[1])
	check("frames to look at", name, Reference.beat_frames(s.shots, 24.0, 0.3, 12) if int(name) % 3 == 0 else Reference.beat_frames(s.shots, 24.0), r.beats)
	for p: Dictionary in r.paras: letters("film's paragraph", "%s %s" % [name, p.mode], Prompt.paragraph({"shot": s.shots[0], "scene": r.scene, "cast": cast, "film": s.filmback, "mode": p.mode, "environment": "a street", "style": "", "cameraMove": "Pan left", "customMove": "", "aspect": "16:9", "active": s.characters[0], "picture": p.picture}), p.text)
