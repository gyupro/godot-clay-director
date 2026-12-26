extends "res://tests/stage/lib.gd"
## The command that scores a sculpt against pictures (commands.gd sculpt.compare) against CozyClay 3.3.10's own (ref_score.mjs), and the same with the picture as a file of this computer and a real sheet.      License: AGPL-3.0-or-later (godot_clay).
const Commands := preload("res://addons/godot_clay/stage/commands.gd")

func sum_of(b: PackedByteArray) -> String: var h := HashingContext.new(); h.start(HashingContext.HASH_SHA256); h.update(b); return h.finish().hex_encode()
func _init() -> void:
	var ref := reference(); var files := {}; for id: String in ref.files: files[id] = Marshalls.base64_to_raw(ref.files[id])
	var real: Callable = Commands.sheet_url; var stand_in := func(s: Dictionary) -> String: return "data:image/png;base64," + sum_of(s.data) + "x".repeat(int(s.width * s.height))
	var i := 0; var tried := false; var way := arg("ref").get_base_dir().path_join("score.png")
	for c: Array in ref.cases:
		var what := str(i); var want: Dictionary = c[2]; var scene := {"id": "s", "objects": c[0].duplicate(true), "stage": {}, "characters": [], "files": files}; Commands.sheet_url = stand_in; i += 1
		var got := Commands.run(scene, "sculpt.compare", c[1].duplicate(true)); check("nothing is changed", what, scene.objects, c[0])
		if want.has("refused"): check("refused", what, [got.get("code"), got.get("message")], [want.refused, want.message]); continue
		if not got.ok: check("scored", what, got, want.answer); continue
		got.erase("ok"); var sheet: Variant = got.output.get("sheetDataUrl"); check("the sheet", what, sheet, want.answer.output.get("sheetDataUrl")); got.output.erase("sheetDataUrl"); want.answer.output.erase("sheetDataUrl"); check("the answer", what, got, want.answer, 1e-9, false)
		if tried or not c[1].has("reference"): continue
		tried = true; Commands.sheet_url = real; var ask: Dictionary = c[1].duplicate(true); var r: Dictionary = ask.reference; var f := FileAccess.open(way, FileAccess.WRITE); f.store_buffer(files[r.assetId] if r.has("assetId") else Marshalls.base64_to_raw(r.dataUrl.get_slice(",", 1))); f.close()
		ask.reference = {"file": way}; var said := Commands.run(scene, "sculpt.compare", ask); if not said.ok: check("a picture from a file", what, said, {}); continue
		check("a picture from a file", what, said.summary, want.answer.summary); var img := Image.new(); check("a real sheet opens", what, img.load_png_from_buffer(Marshalls.base64_to_raw(said.output.sheetDataUrl.get_slice(",", 1))), OK)
	finish("score", "%d pictures" % i)
