extends "res://tests/export/doing.gd"
## Storyboard, plan, close-up, sheets, review bars, keyframe pack, zip bytes and file names against CozyClay 3.3.10 (ref_sheets.mjs): the marks to draw one by one,
## texts and archives to the byte. The archives of the test are left in out/test/export/zips for another program to open (run.sh).
## License: AGPL-3.0-or-later (godot_clay).
const Names := preload("res://addons/godot_clay/export/names.gd")
const Zip := preload("res://addons/godot_clay/export/zip.gd")
const Sizes := preload("res://addons/godot_clay/export/sizes.gd")
const Storyboard := preload("res://addons/godot_clay/export/storyboard.gd")
const Plan := preload("res://addons/godot_clay/export/plan.gd")
const Closeup := preload("res://addons/godot_clay/export/closeup.gd")
const Slate := preload("res://addons/godot_clay/export/slate.gd")
const Pack := preload("res://addons/godot_clay/export/pack.gd")

static func _bytes(a: Array) -> PackedByteArray: return PackedByteArray(a.map(func(x: float) -> int: return int(x)))
func _initialize() -> void:
	var ref := reference()
	for r: Dictionary in ref.slugs: letters("pack's name", str(r.t), Pack.file({"index": 3 if r.name.begins_with("cozyclay-shot-3") else 1, "title": r.t}), r.name)
	for r: Dictionary in ref.names: letters("file's name", str(r.t).left(20), Names.clean(r.t), r.clean); letters("file's name", str(r.t).left(20) + " third", Names.numbered(JS.text(r.t), 3), r.third)
	var there := {"a.mp4": true, "a (1).mp4": true}; letters("free name", "third", Names.free_name("x/a.mp4", func(n: String) -> bool: return there.has(n)), "a (2).mp4"); letters("free name", "own", Names.free_name("b.mp4", func(n: String) -> bool: return there.has(n)), "b.mp4"); letters("free name", "none", Names.free_name("b.mp4", func(_n: String) -> bool: return true), "")
	var dir := "res://out/test/export/zips"; DirAccess.make_dir_recursive_absolute(dir)
	for i in ref.zips.size():
		var r: Dictionary = ref.zips[i]; var z := Zip.build(r.entries.map(func(e: Dictionary) -> Dictionary: return {"name": e.name, "data": e.text if e.has("text") else _bytes(e.bytes)})); check("zip", "%d long" % i, z.size(), r.long)
		var h := HashingContext.new(); h.start(HashingContext.HASH_SHA256); h.update(z); letters("zip", "%d" % i, h.finish().hex_encode(), r.sum); var f := FileAccess.open("%s/%d.zip" % [dir, i], FileAccess.WRITE); f.store_buffer(z); f.close()
	for i in ref.packs.size():
		var r: Dictionary = ref.packs[i]; var o: Dictionary = r.o; var png := PackedByteArray([137, 80, 78]); var got := Pack.entries({"shot": o.shot, "fps": o.fps, "first": png, "last": png if o.last else null, "clip": {"data": png, "ext": o.clip} if o.clip != null else null, "camera": o.camera, "prompt": o.prompt, "folder": o.get("folder")})
		check("pack", "%d files" % i, got.map(func(e: Dictionary) -> String: return e.name), r.want.map(func(e: Array) -> String: return e[0]))
		for k in mini(got.size(), r.want.size()):
			if r.want[k][1] is String: letters("pack", "%d %s" % [i, got[k].name], got[k].data, r.want[k][1])
			else: check("pack", "%d %s" % [i, got[k].name], Array(got[k].data), r.want[k][1])
	for r: Dictionary in ref.captions: letters("caption", r.t.left(30), Storyboard.line(r.t), r.line); letters("caption", r.t.left(30) + " folded", Storyboard.caption(r.t), r.fold)
	for i in ref.boards.size():
		var r: Dictionary = ref.boards[i]; var size := func(p: Variant) -> Variant: return [p.width, p.height] if p != null else null
		var got := Storyboard.drawn(r.shots.map(func(s: Dictionary) -> Dictionary: return s.merged({"image": size.call(s.get("image")), "stylized": size.call(s.get("stylized"))}, true)), r.get("columns", 3), r.get("cell", Storyboard.CELL)); _marks("storyboard", "%d" % i, got.marks, r.want.marks); check("storyboard", "%d size" % i, [got.width, got.height], [r.want.width, r.want.height])
	for r: Dictionary in ref.sizes: check("sizes", str(r.k), Sizes.of(r.k), r.want)
	for r: Dictionary in ref.clips: check("sizes", "%s x %s" % [r.w, r.h], Sizes.clip(r.w, r.h), r.want)
	for r: Dictionary in ref.grids:
		var g := Sizes.grid(int(r.f), int(r.v)); check("grid", "%d %d" % [r.f, r.v], g, r.g)
		if r.side != null: check("grid", "%d %d side" % [r.f, r.v], [Sizes.view_side(g), Sizes.view_side(g, 700)], [r.side, r.small])
	for r: Dictionary in ref.cells: check("cell", str([r.w, r.h]), Sizes.cell(int(r.w), int(r.h), int(r.columns), int(r.rows), int(r.most)), r.want)
	for i in ref.plans.size():
		var r: Dictionary = ref.plans[i]; var got := Plan.layout(state_of(r.s), r.o); var marks := Plan.drawn(got); got.erase("perMetre"); check("plan", "%d" % i, got, r.want); _marks("plan drawn", "%d" % i, marks, r.marks)
	for i in ref.near.size():
		var r: Dictionary = ref.near[i]; check("close-up", "%d figure" % i, ["three-quarter", "front", "side", "top"].map(func(v: String) -> Array: return Closeup.spot(r.box, v)), r.spots); check("close-up", "%d" % i, Closeup.cameras(r.box, r.get("aspect", 420.0 / 480.0), ref.tall), r.want)
	for i in ref.targets.size():
		var r: Dictionary = ref.targets[i]; var got := Closeup.targets(r.args, r.s, r.touched)
		if r.want.has("error"): letters("close-up of what", "%d" % i, got.get("error"), r.want.error); check("close-up of what", "%d code" % i, got.get("code"), r.want.code)
		else: check("close-up of what", "%d" % i, got, r.want)
	for i in ref.slates.size():
		var r: Dictionary = ref.slates[i]; var got := Slate.of(r.o); check("review bars", "%d" % i, got, r.want); _marks("review bars", "%d" % i, Slate.drawn(got, int(r.w), int(r.h)), r.marks)
	finish("sheets")
func _marks(group: String, what: String, got: Array, want: Array) -> void:
	check(group, what + " marks", got.size(), want.size())
	for k in mini(got.size(), want.size()): check(group, "%s.%d %s" % [what, k, want[k].do], got[k], want[k], 1e-9, false)
