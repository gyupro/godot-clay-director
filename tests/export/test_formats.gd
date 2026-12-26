extends "res://tests/export/lib.gd"
## Lists of shots as OpenTimelineIO and the camera of a shot as USD against CozyClay 3.3.10 (ref_formats.mjs), to the letter; our timelines are also read back
## by their own rules: what lies on the track adds up to the film.   License: AGPL-3.0-or-later (godot_clay).
const Otio := preload("res://addons/godot_clay/export/otio.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const Usd := preload("res://addons/godot_clay/export/usd_camera.gd")

func _initialize() -> void:
	var ref := reference()
	for r: Array in ref.numbers: letters("number", r[0], Usd.number(JS.parse_number(r[0])), r[1])
	for r: Array in ref.powers: letters("power", "%s ^ %s" % [r[0], r[1]], JS.num(V64.pw(JS.parse_number(r[0]), JS.parse_number(r[1]))), r[2])
	for i in ref.films.size():
		var r: Dictionary = ref.films[i]; var got: Variant = Otio.text(r.s, r.shots, r.name); letters("timeline", "%d" % i, got.error if got is Dictionary else got, r.text)
		if got is String: _adds_up(i, JSON.parse_string(got), r.shots)
		for k in r.cameras.size(): var cam: Variant = Usd.text(r.s, r.shots[k]); letters("camera", "%d.%d" % [i, k], cam.error if cam is Dictionary else cam, r.cameras[k])
	finish("formats")

func _adds_up(i: int, t: Dictionary, shots: Variant) -> void:
	var at := 0.0; var clips := []
	for item: Dictionary in t.tracks.children[0].children:
		if item.OTIO_SCHEMA == "Clip.1": clips.append([at, at + item.source_range.duration.value - 1.0])
		at += item.source_range.duration.value
	var want: Array = JS.sorted_by(JS.list(shots), func(s: Dictionary) -> float: return s.startFrame).map(func(s: Dictionary) -> Array: return [s.startFrame, s.endFrame]); check("adds up", "%d" % i, clips, want)
