extends "res://tests/motion3/lib.gd"
## What this port has and CozyClay has not. spec.fix.easeGrip: each take in which a hand holds something is made without it (that is the original's take, as the
## other sets show) and with it. With it no finger joint is further than 25 mm from the middle of its places a frame before and after, no other joint, no object and
## no frame of the settled hold moves, and QA finds nothing new. The arm hints: a hand raised by its weight alone is named, and the key they offer cures it.
## License: AGPL-3.0-or-later (godot_clay).   only=take_hold
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Pipe := preload("res://addons/godot_clay/motion3/pipeline.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Seat := preload("res://addons/godot_clay/motion3/seat.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Refs := preload("res://addons/godot_clay/motion3/refs.gd")
const Ease := preload("res://addons/godot_clay/motion3/fix/grip_ease.gd")
const Arms := preload("res://addons/godot_clay/motion3/arm_hints.gd")
const Shapes := preload("res://addons/godot_clay/motion3/shapes.gd")
const JUMP := 0.025
const INTO := 0.004      # m, what QA itself allows a holding finger to be in the thing (qa/grasp_checks.gd PEN)
const SAME := 1e-6
var refs := []; var made := []

func task(i: int) -> void:
	var c: Dictionary = refs[i / 2]; var sk := Rigs.skeleton_at(c.model, c.size); var spec: Dictionary = c.spec.duplicate(true); var on := i % 2 == 1
	if on and c.about == "ease": var fix: Dictionary = JS.dict(spec.get("fix")).duplicate(); fix[Ease.KEY] = true; spec.fix = fix
	if on and c.about == "arm":
		var hints := Arms.of(Pipe.compile_spec(spec, sk, Scene.read(c.records)).motion, c.size)
		for h: Dictionary in hints: if h.has("key"): spec.keys.append(h.key)
		spec.keys.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.f < b.f)
	made[i] = Pipe.compile_spec(spec, sk, Scene.read(c.records) if c.has("records") else Scene.from_json(JS.parse(c.scene)))

static func finger(name: String) -> bool: return "Hand" in name and not name.ends_with("Hand")

## The largest distance of a finger joint from the middle of its places a frame before and after: [in the world, in the hand's frame], each {d, at}.
func jumps(m: Variant, sk: Sk) -> Array:
	var out := [{"d": 0.0, "at": ""}, {"d": 0.0, "at": ""}]
	for f in range(1, m.frames.size() - 1): for j in sk.names.size():
		if not finger(sk.names[j]): continue
		var h: int = sk.index[sk.names[j].substr(0, sk.names[j].find("Hand")) + "Hand"]; var P := []; var L := []
		for g in [f - 1, f, f + 1]: var s: Sk.State = m.frames[g].s; P.append(s.P[j]); L.append(s.R[h].transposed() * (s.P[j] - s.P[h]))
		for w in 2: var p: Array = [P, L][w]; var d: float = (p[1] - (p[0] + p[2]) * 0.5).length(); if d > out[w].d: out[w] = {"d": d, "at": "%s f%d" % [sk.names[j], f]}
	return out

## How deep the fingers of a hand are in object id at their worst over frames a..b, m, past what their knuckles are in it (those belong to the hand, which
## goes where the spec sends it): {d, at, raw}.
func deepest(m: Variant, sk: Sk, side: String, id: String, a: int, b: int) -> Dictionary:
	var out := {"d": -INF, "at": "", "raw": -INF}; var skin: float = Ease.SKIN * sk.rig_scale("hand")
	for f in range(maxi(a, 0), mini(b, m.frames.size() - 1) + 1):
		var on := Ease.entries_at(m, id, f)
		for n: String in ["Thumb", "Index", "Middle", "Ring", "Pinky"]:
			var line := PackedVector3Array(); for i in [1, 2, 3, 4]: line.append(m.frames[f].s.P[sk.index["%sHand%s%d" % [side, n, i]]])
			for e: Dictionary in on:
				var deep := Shapes.chain_depth(e, line, skin); out.raw = maxf(out.raw, deep); var d := deep - maxf(0.0, skin - Shapes.signed_distance(e, line[0]))
				if d > out.d: out.d = d; out.at = "%s f%d" % [n, f]
	return out

## How much deeper than INTO and than the shape of the hold (frame `hold`) on the same hand a finger is over the frames a..b, m. The thing settles in the hand
## only in the frames after the grab, so on the way in the hold's own shape can be a little deeper in it than it will be.
func beyond(m: Variant, sk: Sk, side: String, id: String, a: int, b: int, hold: int) -> Dictionary:
	var out := {"d": 0.0, "at": ""}; var skin: float = Ease.SKIN * sk.rig_scale("hand")
	for n: String in ["Thumb", "Index", "Middle", "Ring", "Pinky"]:
		var g := Ease._finger(sk, side, n, m.frames[hold].s); var shape := Ease._line(g, Ease._shape_at(g, 1.0))
		for f in range(maxi(a, 0), mini(b, m.frames.size() - 1) + 1):
			var s: Sk.State = m.frames[f].s; var line := PackedVector3Array(); for j: int in g.ids: line.append(s.P[j])
			for e: Dictionary in Ease.entries_at(m, id, f):
				var d := Shapes.chain_depth(e, line, skin) - maxf(INTO, Shapes.chain_depth(e, Transform3D(s.R[g.hand], s.P[g.ids[0]]) * shape, skin))
				if d > out.d: out = {"d": d, "at": "%s f%d" % [n, f]}
	return out

func eased(c: Dictionary, a: Dictionary, b: Dictionary) -> void:
	var sk := Rigs.skeleton_at(c.model, c.size); var m: Variant = a.motion; var e: Variant = b.motion; var n: int = m.frames.size(); var held := {}; var seated := 0
	seen("ease", "v", absf(n - e.frames.size()), 0.0, c.name + " frames"); seen("ease", "v", 1.0 if a.fixed.has(Ease.KEY) else 0.0, 0.5, c.name + ": it is off unless asked for")
	for id: String in m.spec.get("objects", {}):
		var o: Variant = m.spec.objects[id]
		if not Seat.seats_in_hand(m.spec, o, m.scene, id): continue
		var span := Obj.span_of(m, o); seated += 1; for f in range(mini(span[0] + Seat.SETTLE, span[1]), mini(span[1], n - 1) + 1): held["%s%d" % [m.spec.props[o.prop].hand, f]] = true
	seen("ease", "v", 1.0 if b.fixed.has(Ease.KEY) != (seated > 0) else 0.0, 0.5, "%s: %d objects held on the grasp path, the fix says %s" % [c.name, seated, b.fixed.get(Ease.KEY)])
	for id: String in m.spec.get("objects", {}):
		if not Seat.seats_in_hand(m.spec, m.spec.objects[id], m.scene, id): continue
		var span := Obj.span_of(m, m.spec.objects[id]); var side: String = "Left" if m.spec.props[m.spec.objects[id].prop].hand == "l" else "Right"; var settled := mini(span[0] + Seat.SETTLE, span[1])
		for part: Array in [["before the hold", span[0] - 30, settled - 1], ["the hold", settled, span[1]], ["after it", span[1] + 1, span[1] + 24]]:
			var was_in := deepest(m, sk, side, id, part[1], part[2]); var now_in := deepest(e, sk, side, id, part[1], part[2]); print("[m3 own] %-16s fingers in %s, %s: %.1f mm (%s) -> %.1f mm (%s), with the knuckles %.1f -> %.1f" % [c.name, id, part[0], was_in.d * 1000, was_in.at, now_in.d * 1000, now_in.at, was_in.raw * 1000, now_in.raw * 1000])
			# no deeper than the original's; and really outside where the spec aims at the thing's side, so that the palm is
			if part[0] != "the hold": seen("not through it", "p", maxf(0.0, now_in.raw - maxf(0.0, was_in.raw)), SAME, "%s %s %s" % [c.name, part[0], now_in.at]); if c.name.begins_with("take_side"): var over := beyond(e, sk, side, id, part[1], part[2], settled if part[0] == "before the hold" else span[1]); seen("not through it", "p", over.d, SAME, "%s %s: past 4 mm and past the hold's own shape there, %s" % [c.name, part[0], over.at])
	var moved := 0
	for f in mini(n, e.frames.size()): for j in sk.names.size():
		var d: float = (m.frames[f].s.P[j] - e.frames[f].s.P[j]).length(); var name: String = sk.names[j]; var side := "l" if name.begins_with("Left") else "r"
		if not finger(name): seen("the rest", "p", d, SAME, "%s f%d %s" % [c.name, f, name])
		elif held.has("%s%d" % [side, f]): seen("the hold", "p", d, SAME, "%s f%d %s" % [c.name, f, name])
		elif d > SAME: moved += 1
	for id: String in m.scene.objects: for f in mini(n, e.frames.size()):
		var x: Variant = Obj.object_pose_at(m, id, f); var y: Variant = Obj.object_pose_at(e, id, f)
		if x != null and y != null: seen("objects", "p", (x.pos - y.pos).length(), SAME, "%s f%d %s" % [c.name, f, id])
	var was := jumps(m, sk); var now := jumps(e, sk); var says := func(r: Dictionary) -> String: return "%d issues (%s)" % [r.qa.total, ", ".join(PackedStringArray(r.qa.groups.map(func(g: Dictionary) -> String: return "%s %s %d" % [g.kind, g.subject, g.count])))]
	print("[m3 own] %-16s finger jump %.0f mm (%s) -> %.0f mm (%s); in the hand's frame %.0f -> %.0f mm (%s); %s -> %s; %s" % [c.name, was[0].d * 1000, was[0].at, now[0].d * 1000, now[0].at, was[1].d * 1000, now[1].d * 1000, now[1].at, says.call(a).left(260), says.call(b).left(260), b.fixed.get(Ease.KEY)])
	if seated > 0: seen("finger jump", "p", now[1].d, JUMP * maxf(1.0, c.size), "%s in the hand's frame, %s" % [c.name, now[1].at]); if c.name.begins_with("take_"): seen("finger jump", "p", now[0].d, JUMP * maxf(1.0, c.size), "%s %s" % [c.name, now[0].at])
	for g: Dictionary in b.qa.groups:
		var before: Array = a.qa.groups.filter(func(x: Dictionary) -> bool: return x.kind == g.kind); var new: bool = before.is_empty() or g.severity > before.map(func(x: Dictionary) -> float: return x.severity).max() + 0.01
		var off := surface_gap(b, g) if new and g.kind == "CONTACT" else -1.0
		if off >= 0: print("[m3 own] %s: %s f%d-f%d is new: until the grab QA measures to the middle of the object, where the original's fist is; the eased fingers are at most %.1f cm off its surface" % [c.name, g.subject, g.first, g.last, off * 100]); new = off > g.limit
		seen("ease QA", "v", 1.0 if new else 0.0, 0.5, "%s: %s %s %d is new" % [c.name, g.kind, g.subject, g.count])
	# last, since it eases the take again
	var t0 := Time.get_ticks_usec(); Ease.apply(b.motion, 5); print("[m3 own] %-16s easing takes %.2f s" % [c.name, (Time.get_ticks_usec() - t0) / 1e6])

## The furthest the fingers of a CONTACT group are from the surface of the object they come to, in its frames before the grab; -1: not such a group.
func surface_gap(r: Dictionary, g: Dictionary) -> float:
	var most := -1.0; var spec: Dictionary = r.motion.spec
	for k: Dictionary in r.expanded.get("checks", {}).get("contacts", []):
		var at: Variant = spec.anchors.get(str(k.target).trim_prefix("anchor:")) if g.subject.begins_with(str(k.name) + ":") and str(k.target).begins_with("anchor:") else null
		if at == null or at.get("kind") != "object" or not spec.get("objects", {}).has(at.object) or g.last >= Obj.span_of(r.motion, spec.objects[at.object])[0]: continue
		for f in range(int(g.first), int(g.last) + 1): var d: Variant = Refs.ref_distance(r.motion, f, k.point, "object:" + str(at.object)); most = maxf(most, d if d != null else INF)
	return most

func arm(c: Dictionary, a: Dictionary, b: Dictionary) -> void:
	var hints := Arms.of(a.motion, c.size); var after := Arms.of(b.motion, c.size); seen("arm hints", "v", absf(hints.size() - 2), 0.0, "%s: up and down again, %s" % [c.name, JS.json(hints).left(400)]); seen("arm hints", "v", after.size(), 0.0, "%s with their keys: %s" % [c.name, JS.json(after).left(400)])
	for h: Dictionary in hints: seen("arm hints", "v", 0.0 if h.what == "folded" and h.has("key") and "one key" in h.get("hint", "") else 1.0, 0.5, c.name + " " + JS.json(h).left(300)); print("[m3 own] %s: %s. %s" % [c.name, h.says, h.get("hint", "no remedy")])

func _init() -> void:
	var only := arg("only").split(",", false); for c: Dictionary in load_json(arg("ref")): if only.is_empty() or c.name.get_slice(" ", 0) in only: refs.append(c)
	made.resize(refs.size() * 2); for c: Dictionary in refs: Rigs.skeleton_at(c.model, c.size)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(task, made.size(), threads(), true))
	for i in refs.size():
		var c: Dictionary = refs[i]; var a: Dictionary = made[i * 2]; var b: Dictionary = made[i * 2 + 1]; var bad: String = str(a.get("error", b.get("error", ""))); seen(c.about, "v", 1.0 if bad != "" else 0.0, 0.5, "%s %s" % [c.name, bad.left(300)]); if worst.has(c.about): worst[c.about].n += 1
		if bad == "": if c.about == "ease": eased(c, a, b)
		if bad == "": if c.about == "arm": arm(c, a, b)
	var sk := Rigs.skeleton_at("x-bot-tpose", 1.0)
	for v: Variant in [["true", false], [[], false], [null, false], [5, true], [0, true], [99, true], [false, true]]:
		var r := Pipe.compile_spec({"schema": "cozyclay.motion-spec.v1", "fps": 24, "frames": 4, "use": [{"skill": "standIdle", "f0": 0, "args": {"at": [0, 0], "heading": 0}}], "fix": {"easeGrip": v[0]}}, sk, Scene.read([])); seen("asked", "v", 0.0 if r.has("error") != v[1] and (v[1] or "easeGrip" in str(r.error)) else 1.0, 0.5, "easeGrip %s: %s" % [JS.json(v[0]), str(r.get("error", "taken")).left(200)])
	done("m3 own")
