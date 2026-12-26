extends "res://tests/motion3/lib.gd"
## The channel layers and the walk against CozyClay's own numbers (ref_channels.mjs).   License: AGPL-3.0-or-later.
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const O := preload("res://addons/godot_clay/motion3/compiler/overlap.gd")
const Idle := preload("res://addons/godot_clay/motion3/compiler/idle.gd")
const Steady := preload("res://addons/godot_clay/motion3/compiler/head_steady.gd")
const Lead := preload("res://addons/godot_clay/motion3/compiler/head_lead.gd")
const Auto := preload("res://addons/godot_clay/motion3/compiler/auto.gd")
const Walk := preload("res://addons/godot_clay/motion3/compiler/walk.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")

## Largest difference between two values of any shape; INF when their shapes differ.
func off(a: Variant, b: Variant) -> float:
	if a == null or b == null: return 0.0 if a == null and b == null else INF
	if b is bool or b is String: return 0.0 if a == b else INF
	if b is float or b is int: return absf(float(a) - float(b)) / maxf(1.0, absf(b) / 100.0)
	if a is Vector3: a = [a.x, a.y, a.z]
	if a.size() != b.size(): return INF
	var d := 0.0
	if b is Dictionary: for k: String in b: d = maxf(d, off(a.get(k), b[k]))
	else: for i in b.size(): d = maxf(d, off(a[i], b[i]))
	return d

func tracks(group: String, got: Dictionary, want: Dictionary, what: String) -> void:
	for ch: String in want:
		if not got.has(ch): seen(group, "v", INF, 0, what + " no " + ch); continue
		var worst_f := 0; var w := 0.0; var t: Variant = got[ch]
		for f in want[ch].size(): var d := off(Ch.at(t, f), want[ch][f]); if d > w: w = d; worst_f = f
		seen(group, "v", w, 1e-5, "%s %s f%d got %s want %s" % [what, ch, worst_f, Ch.at(t, worst_f), want[ch][worst_f]])
	if got.size() != want.size(): seen(group, "v", INF, 0, "%s channels %s want %s" % [what, got.keys(), want.keys()])

func _init() -> void:
	var rigs := {}; var ms := {}
	for m: String in ["x-bot-tpose", "y-bot-tpose"]: rigs[m] = Sk.new(load_json("res://addons/godot_clay/motion3/rigs/%s.json" % m))
	var cases: Array = load_json(arg("ref"))
	for i in cases.size():
		var c: Dictionary = cases[i]; var sk: Sk = rigs[c.rig]; var spec: Dictionary = c.spec; var n := int(spec.frames); var what := "#%d %s" % [i, c.rig]; var t0 := Time.get_ticks_usec()
		var keys := Walk.expand_generators(spec, sk); ms[c.op] = ms.get(c.op, 0) + Time.get_ticks_usec() - t0
		if c.op == "walk":
			if keys.size() != c.keys.size(): seen("walk keys", "v", INF, 0, "%s %d keys want %d" % [what, keys.size(), c.keys.size()])
			else: for j in keys.size(): seen("walk keys", "v", maxf(off(keys[j].set, c.keys[j].set), maxf(absf(keys[j].f - c.keys[j].f), 0.0 if keys[j].get("src") == c.keys[j].get("src") else INF)), 1e-6, "%s key %d %s" % [what, j, c.keys[j].get("src")])
			worst["walk keys"].n += 1
		var objects := {}
		for id: String in c.scene.objects: var o: Dictionary = c.scene.objects[id]; objects[id] = {"pos": M.v3(o.pos), "half": M.v3(o.half), "R": Basis()}
		var flow := Ch.flow_options(spec.get("flow"), spec.label, O.hand_busy(spec)); t0 = Time.get_ticks_usec(); var baked := Ch.bake_channels(keys, n, flow); ms.bake = ms.get("bake", 0) + Time.get_ticks_usec() - t0
		tracks(c.op + " bake", baked, c.plain, what)
		Steady.steady_head(baked, keys, n); Lead.lead_head(baked, keys, n, flow.head_lead)
		var busy := Idle.busy_hands(baked, spec, n, spec.fps); var auto: Variant = Auto.auto_layer(baked, keys, n, spec.fps, {"spec": spec, "sk": sk, "scene": {"objects": objects}, "busy": busy, "objects_at": func(_f: int) -> Dictionary: return objects})
		tracks(c.op + " layers", baked, c.baked, what)
		var idle := Idle.idle_layer(baked, spec, sk, n)
		seen(c.op + " idle", "v", off(busy, c.busy), 1e-5, what + " busy"); seen(c.op + " idle", "v", off(auto, c.auto), 0, "%s auto %s want %s" % [what, auto, c.auto])
		seen(c.op + " idle", "v", off(idle if idle.size() else null, c.idle), 1e-5, what + " idle"); var f := int(n * 0.7); var got := Idle.with_idle(Ch.channels_at(baked, f), idle, f)
		for ch: String in c.c: seen(c.op + " idle", "v", off(got.get(ch), c.c[ch]), 1e-5, "%s frame %d %s got %s want %s" % [what, f, ch, got.get(ch), c.c[ch]])
		for g: String in [" bake", " layers", " idle"]: worst[c.op + g].n += 1
	print("[m3 channels] ms in all: ", ms.keys().map(func(k: String) -> String: return "%s %.0f" % [k, ms[k] / 1000.0]))
	done("m3 channels")
