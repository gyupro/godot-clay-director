extends "res://tests/motion3/lib.gd"
## Takes against CozyClay's own (ref_take.mjs): baked bones, hips and object tracks, timing edits, the edited take, keys merged into it.
## License: AGPL-3.0-or-later (godot_clay).
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Take := preload("res://addons/godot_clay/motion3/take.gd")
const Edit := preload("res://addons/godot_clay/motion3/take_edit.gd")
const Baked := preload("res://addons/godot_clay/motion3/take_baked.gd")

func same(group: String, name: String, got: Variant, want: Variant, tol := 1e-6) -> void:
	var d := differs(got, want, tol, name); seen(group, "v", 0.0 if d == "" else 1.0, 0.5, d.left(500))

static func most(a: Variant, w: Array) -> float:
	var out := 0.0
	if a == null or a.size() != w.size(): return INF
	for i in w.size(): out = maxf(out, absf(a[i] - w[i]))
	return out
## Quaternions as turns: either sign.
static func turns(a: Variant, w: Array) -> float:
	var out := 0.0
	if a == null or a.size() != w.size(): return INF
	for i in range(0, w.size(), 4):
		var p := 0.0; var q := 0.0
		for k in 4: p = maxf(p, absf(a[i + k] - w[i + k])); q = maxf(q, absf(a[i + k] + w[i + k]))
		out = maxf(out, minf(p, q))
	return out

## Fingers that touch what they hold just so: they close by a search of 8 halvings, and the original's own lands a whole step (0.23 degrees) aside when the
## skin moves by half a micron. `slack` in the reference is how far. Only these may differ, and only that far.
const STEPS := {"support": ["RightHandPinky3"]}
var steps := {}
func compare(group: String, name: String, t: Dictionary, w: Dictionary, slack := {}) -> void:
	for k: String in ["schema", "fps", "frameCount", "rig", "bones", "placement"]: same(group, "%s %s" % [name, k], t.get(k), w[k])
	var n: int = t.bones.size()
	for b in n:
		var mine := []; var there := []
		for f in int(t.frameCount): var i := (f * n + b) * 4; mine.append_array(Array(t.rot.slice(i, i + 4))); there.append_array(w.rot.slice(i, i + 4))
		var d := turns(mine, there); var bone: String = t.bones[b]
		if d > 2e-4 and bone in STEPS.get(name, []) and d <= slack.get(bone, 0.0) + 1e-5: steps["%s %s" % [name, bone]] = maxf(d, steps.get("%s %s" % [name, bone], 0.0)); continue
		seen(group, "r", d, 2e-4, "%s %s" % [name, bone])
	seen(group, "p", most(t.hips, w.hips), 1e-4, name + " hips")
	same(group, name + " objects", t.objects.keys(), w.objects.keys())
	for id: String in w.objects:
		var a: Dictionary = t.objects.get(id, {}); var b: Dictionary = w.objects[id]; var ka := a.keys().map(func(k: Variant) -> String: return str(k)); var kb := b.keys(); ka.sort(); kb.sort(); same(group, "%s %s tracks" % [name, id], ka, kb)
		for k: String in b: if a.has(k): seen(group, "r" if k == "quat" else "p", turns(a[k], b[k]) if k == "quat" else most(a[k], b[k]), 2e-4 if k == "quat" else 1e-4, "%s %s.%s" % [name, id, k])

func _init() -> void:
	var ref: Dictionary = load_json(arg("ref")); var rigs := {}; var made := []
	for n: String in ["x-bot-tpose", "y-bot-tpose"]: rigs[n] = load_json("res://addons/godot_clay/motion3/rigs/%s.json" % n)
	for c: Dictionary in ref.takes:
		var sk := Sk.new(rigs[c.rig]); var m := Compile.compile_motion(c.spec, sk, Scene.from_json(c.scene), {"fixes": false}); var t := Take.bake(m, c.placement, {"label": c.name}); made.append(t); compare("bake", c.name, t, c.take, c.slack); worst.bake.n += 1
		same("bake", c.name + " hips_at", [-3.0, 4.4, 1e4].map(func(f: float) -> Array: var h := Take.hips_at(t, Take.frame_of(t, f)); return [h.x, h.y, h.z]), c.hips, 1e-4)
		# posed again from the take, the rig stands where it was compiled
		if c.placement.yaw == 0.0: var f := int(t.frameCount) / 2; var s := Take.pose(t, sk, f); var off := 0.0; for b in sk.names.size(): off = maxf(off, (s.P[b] - m.frames[f].s.P[b]).length()); seen("pose", "p", off, 1e-4, c.name)
	for e: Dictionary in ref.edits:
		var got := {"edit": e.before}
		match int(e.op):
			0, 1: got = {"edit": Edit.split(e.before, e.a + 0.4)}
			2: got = Edit.set_speed(e.before, e.id, e.v)
			3: got = {"edit": Edit.remove(e.before, e.id)}
			4: got = Edit.trim(e.before, int(e.a), int(e.b))
		same("edit", "op %d refusal" % e.op, got.get("error"), e.error); var edit: Array = got.get("edit", e.before); same("edit", "op %d" % e.op, edit, e.after); worst.edit.n += 1
		same("edit", "layout", [Edit.duration(edit), Edit.layout(edit), e.at.map(func(f: float) -> float: return Edit.to_source(edit, f)), Edit.remap_keys(e.keys, e.before, edit), Edit.speed_for(edit[0], e.b), Edit.is_identity(edit, int(e.before[0].sourceEnd) + 100000)], [e.duration, e.layout, e.toSource, e.remapped, e.fit, false])
		same("edit", "to_timeline", e.at.map(func(f: float) -> Variant: var x := Edit.to_timeline(edit, f); return x if x >= 0 else null), e.toTimeline)
	for r: Dictionary in ref.renders: compare("render", ref.takes[r.i].name, Edit.render(made[r.i].merged({"edit": r.edit})), r.take)
	for p: Dictionary in ref.patches:
		var t: Dictionary = made[p.i]; var got := Baked.source_patch(p, p.edit, int(t.frameCount)); same("merge", "patch", got, p.patch, 2e-6); compare("merge", ref.takes[p.i].name, Baked.apply(t.merged({"baked": [got]})), p.take, ref.takes[p.i].slack); worst.merge.n += 1
	for b: Dictionary in ref.bad: var e := Edit.normalize(b.v, 30); var n := Baked.normalize(b.v); same("bad", "edit", e if e.size() else null, b.edit); same("bad", "patch", n if n.size() else null, b.baked)
	same("bad", "one frame", [Edit.create(0), Edit.create(1), Edit.duration([]), Edit.duration(null)], [[], [{"id": "motion-0", "sourceStart": 0.0, "sourceEnd": 0.0, "speed": 1.0}], 0.0, 0.0]); done("m3 take", "   fingers a step of their search aside, as in the original: %s" % (", ".join(PackedStringArray(steps.keys().map(func(k: String) -> String: return "%s (%.4f)" % [k, steps[k]]))) if steps.size() else "none"))
