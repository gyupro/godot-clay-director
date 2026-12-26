extends "res://tests/motion3/lib.gd"
## Motions of CozyClay project files (take_source.gd, raw_track.gd) against CozyClay 3.3.10: each saved take, on bodies of other sizes too, cut, with hand fixes,
## and as a raw track, must play the same bones in the same place; broken files must be refused with the same words.   License: AGPL-3.0-or-later (godot_clay).
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Take := preload("res://addons/godot_clay/motion3/take.gd")
const IkKeys := preload("res://addons/godot_clay/motion3/posing/ik_keys.gd")
const Raw := preload("res://addons/godot_clay/motion3/raw_track.gd")
const Source := preload("res://addons/godot_clay/motion3/take_source.gd")
var jobs := []; var made := []

## The angle between two quaternions of two arrays, deg, from their parts: acos of a float dot is only good to 0.04.
func turn(a: Variant, b: Variant, i: int) -> float:
	var plus := 0.0; var minus := 0.0; for k in 4: plus += (a[i + k] - b[i + k]) ** 2; minus += (a[i + k] + b[i + k]) ** 2
	return rad_to_deg(2.0 * sqrt(minf(plus, minus)))

func work(i: int) -> void: made[i] = Source.load_source(JS.parse(jobs[i].saved))

func take(group: String, c: Dictionary, r: Dictionary) -> void:
	seen(group, "v", 1.0 if r.has("error") else 0.0, 0.5, "%s %s" % [c.name, str(r.get("error", "")).left(300)]); if r.has("error"): return
	var t: Dictionary = r.take; var w: Dictionary = c.take; var F := int(w.frameCount); var B: int = w.bones.size()
	seen(group, "v", absf(t.frameCount - F) + (0.0 if Array(t.bones) == w.bones else 1.0), 0.0, "%s %d frames for %d" % [c.name, t.frameCount, F]); if t.frameCount != F: return
	seen(group, "r", absf(t.placement.yaw - w.placement.yaw), 0.01, c.name + " yaw"); for k in 3: seen(group, "p", absf(t.placement.position[k] - w.placement.position[k]), 1e-4, c.name + " place")
	seen(group, "v", 1.0 if Rigs.skeleton_of(t) == null else 0.0, 0.5, c.name + ": there is a body for it")
	for f in F:
		seen(group, "p", (Take.hips_at(t, f) - Vector3(w.hips[f * 3], w.hips[f * 3 + 1], w.hips[f * 3 + 2])).length(), 1e-4, "%s hips f%d" % [c.name, f])
		for b in B: var i := (f * B + b) * 4; seen(group, "r", turn(t.rot, w.rot, i), 0.01, "%s %s f%d" % [c.name, w.bones[b], f])
	seen(group, "v", 0.0 if t.objects.keys() == w.objects.keys() else 1.0, 0.5, "%s objects %s for %s" % [c.name, t.objects.keys(), w.objects.keys()])
	for id: String in w.objects:
		var a: Dictionary = t.objects.get(id, {}); var o: Dictionary = w.objects[id]
		for k: String in ["pos", "vis", "hold", "world", "lvl"]:
			seen(group, "v", 1.0 if a.has(k) != (o.get(k) != null) else 0.0, 0.5, "%s %s has %s" % [c.name, id, k]); if a.has(k) and o.get(k) != null: for i in o[k].size(): seen(group, "p" if k == "pos" else "v", absf(a[k][i] - o[k][i]), 1e-4, "%s %s %s %d" % [c.name, id, k, i])
		if a.has("quat") and o.get("quat") != null: for f in F: seen(group, "r", turn(a.quat, o.quat, f * 4), 0.01, "%s %s turn f%d" % [c.name, id, f])

## Two plain values alike to 1e-4 of the larger, "" or where they part.
func apart(a: Variant, b: Variant, at := "") -> String:
	if JS.is_num(a) and JS.is_num(b): return "" if absf(a - b) <= 1e-4 * maxf(1.0, absf(b)) else "%s: %s for %s" % [at, a, b]
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size() or not a.has_all(b.keys()): return "%s: has %s for %s" % [at, a.keys(), b.keys()]
		for k: Variant in b: var d := apart(a[k], b[k], "%s.%s" % [at, k]); if d != "": return d
		return ""
	if a is Array and b is Array and a.size() == b.size(): for i in b.size(): var d := apart(a[i], b[i], "%s[%d]" % [at, i]); if d != "": return d
	return "" if a is Array and b is Array and a.size() == b.size() or JS.json(a) == JS.json(b) else "%s: %s for %s" % [at, JS.json(a).left(80), JS.json(b).left(80)]

func _init() -> void:
	var d: Dictionary = load_json(arg("ref")); jobs = d.sources + d.raws; made.resize(jobs.size()); for m: String in ["x-bot-tpose", "y-bot-tpose"]: Rigs.skeleton_at(m, 1.0)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, jobs.size(), threads(), true))
	for i in jobs.size(): take("raw tracks" if jobs[i].has("code") else "saved takes", jobs[i], made[i])
	for c: Dictionary in d.sources: seen("a saved take", "v", 0.0 if JS.json(Source.normalize(JS.parse(c.saved))) == c.normal else 1.0, 0.5, c.name)
	for c: Dictionary in d.normal: seen("a saved take", "v", 0.0 if JS.json(Source.normalize(JS.parse(c.v))) == c.text else 1.0, 0.5, "%s: %s for %s" % [c.v.left(60), JS.json(Source.normalize(JS.parse(c.v))).right(200), c.text.right(200)])
	for c: Dictionary in d.raws:
		var sk := Rigs.skeleton_for(JS.parse(c.saved).rig); var back := Raw.decode(JS.parse(c.code), sk); seen("written back", "v", 0.0 if not back.has("error") and JS.json(Raw.encode(back)) == c.code and back.objects.keys() == c.objects else 1.0, 0.5, c.name)
	for c: Dictionary in d.broken: var r := Raw.decode(JS.parse(c.code), Rigs.skeleton_for(c.rig)); seen("broken files", "v", 0.0 if str(r.get("error", "")) == (c.error if c.error != null else "") else 1.0, 0.5, "%s: %s for %s" % [c.what, str(r.get("error", "taken")).left(200), str(c.error).left(200)])
	for i in d.fixes.size():
		var c: Dictionary = d.fixes[i]; var l: Variant = Source.fixes_of(JS.parse(c.saved), int(c.frames)); var got := {}; var want := {}; for f: int in l.keys: got[f] = IkKeys.to_json(l.keys[f])
		for row: Dictionary in c["keys"]: want[int(row.frame)] = row.tracks
		var off := apart(got, want); seen("hand fixes", "v", 0.0 if off == "" and l.pins.size() == 1 and want.values().all(func(e: Dictionary) -> bool: return l.tracked.has_all(e.keys())) else 1.0, 0.5, "%d %s" % [i, off.left(300)])
	for v: Variant in [null, {}, {"keys": []}, {"keys": 3, "pins": [1]}]: seen("hand fixes", "v", 0.0 if Source.fixes_of(v) == null else 1.0, 0.5, str(v))
	# ours: a project is searched for them, wherever they are; what is no motion is said, not thrown
	var doc := {"version": 9, "scenes": [{"stage": {"characters": [{"id": "a", "motionTake": JS.parse(d.sources[0].saved)}, {"id": "b", "motionTake": null}]}}, {"stage": {"characters": [{"id": "c", "subject": "Mina", "motionTake": JS.parse(d.raws[0].saved)}]}}]}
	var found := Source.in_document(doc); seen("in a project", "v", 0.0 if found.map(func(x: Dictionary) -> String: return x.id + x.name) == ["a", "cMina"] else 1.0, 0.5, str(found.map(func(x: Dictionary) -> String: return x.id + x.name)))
	for v: Variant in [null, {}, [], 3, {"schema": "cozyclay.take.v3"}]: seen("in a project", "v", 0.0 if Source.load_source(v).has("error") and Source.in_document(v).is_empty() else 1.0, 0.5, str(v))
	seen("in a project", "v", 0.0 if Source.open("res://no_such_file.json").is_empty() else 1.0, 0.5, "no file")
	done("m3 source")
