extends "res://tests/stage/lib.gd"
## Which lamp reaches whom, how bright a frame and the bodies in it are, against CozyClay 3.3.10 (ref_exposure.mjs).      License: AGPL-3.0-or-later (godot_clay).
const Tree3 := preload("res://addons/godot_clay/stage/tri_tree.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const Fit := preload("res://addons/godot_clay/stage/shadow_fit.gd")
const Facts := preload("res://addons/godot_clay/stage/light_facts.gd")

func image(d: Dictionary) -> Dictionary: return {"data": Marshalls.base64_to_raw(d.data), "width": int(d.width), "height": int(d.height)}
func whole(b: Dictionary) -> Dictionary:
	var out := {}; for k: String in b: out[k] = int(b[k]) if k != "id" else b[k]
	return out
func _init() -> void:
	var ref := reference()
	for i in ref.cases.size():
		var c: Dictionary = ref.cases[i]; var img := image(c.image); var bounds: Dictionary = c.bounds; var state: Dictionary = c.state; var w := "scene %d " % i; var before := JS.json(state)
		var bodies: Array = c.bodies.map(func(b: Dictionary) -> Dictionary: return b.merged({"tree": Tree3.new(PackedFloat32Array(b.tri))}))
		var lamps: Array = c.lamps.map(func(l: Dictionary) -> Dictionary:
			var out := l.duplicate(); if l.type != "point": out.aim = V64.unit(V64.sub(l.to, l.at)); out.shadow = {"view": Fit.view_of(l.at, l.to)}.merged(l.shadow)
			if l.type == "spot": out.shadow.wide = tan(l.angle)
			return out)
		var ports := {"bounds": func(e: Dictionary, _state: Dictionary) -> Variant: return bounds.get(e.id), "render": func(_frame: float) -> Dictionary: return img}
		if c.told: ports.drawn = func() -> Dictionary: return {"lamps": lamps, "bodies": bodies}
		check("the whole answer", w, Facts.checks(c.ids, state, ports), c.want); check("the state left alone", w, JS.json(state), before)
		var first: Dictionary = state.characters[0]; var b: Dictionary = bounds[first.id]; if c.mask == null: continue
		var mask := Facts.body_mask(b.bones, b.points, {"lens": Facts.shot_lens(state, img.width, img.height), "near": 0.01, "width": img.width, "height": img.height}, bodies, first.id)
		check("pixels of a body", w, range(mask.size()).filter(func(k: int) -> bool: return mask[k] == 1), c.mask)
	for i in ref.frames.size():
		var f: Array = ref.frames[i]; var r := Facts.frame_lighting(image(f[0]), f[1].map(whole)); check("a frame", str(i), r, f[2])
		var rows := range(r.subjects.size()).map(func(k: int) -> Dictionary:
			var s: Dictionary = r.subjects[k].duplicate(); if k == 0: s.luma = 17.0
			elif s.has("around"): s.luma = s.around
			return s)
		check("too dark", str(i), Facts.under_floor(r.merged({"subjects": rows}, true)), f[3])
	finish("exposure")
