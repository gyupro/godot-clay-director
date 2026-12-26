extends RefCounted
## A whole capture of filmed people as takes, one a person, for any footage: the capture is cleaned, everybody is fitted in every shot they are seen in, and the eyes are given their looks.
## Who sits, how tall somebody is, where they stand and how they walk is read from the capture; what somebody knows better is told in `people`.   AGPL-3.0-or-later (not in CozyClay)
##
##   var f := Footage.new(cap); var takes := f.run()                 -> {who: {id, scale, frames, joints, P, quats, hips, shown, face}}; f.notes: what was found, a line for each person and shot
##   Footage.new(cap).run({"who": ["anna"], "shots": ["1"], "people": {"anna": {"height": 1.62, "skirt": true}}, "eyes": true, "threads": 6})
##
## people: the options of filmed.gd for one person, and "hidden" (joint -> frames in which something stands before it). From the command line: clay.sh perform --capture cap.json --out DIR
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Clean := preload("res://addons/godot_clay/motion3/capture_clean.gd")
const Filmed := preload("res://addons/godot_clay/motion3/filmed.gd")
const Gaze := preload("res://addons/godot_clay/motion3/gaze.gd")
const Posture := preload("res://addons/godot_clay/motion3/posture.gd")
const Act := preload("res://addons/godot_clay/motion3/act.gd")
const Written := preload("res://addons/godot_clay/motion3/written.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Life := preload("res://addons/godot_clay/motion3/life.gd")
const RIG := "res://addons/godot_clay/motion3/rigs/x-bot-tpose.json"
var cap: Dictionary; var rig: Dictionary; var notes := PackedStringArray(); var warnings := PackedStringArray()
var _jobs := []; var _done := {}; var _lock := Mutex.new(); var _told := {}

func _init(p_cap: Dictionary) -> void: cap = p_cap; rig = JSON.parse_string(FileAccess.get_file_as_string(RIG))

## What a capture has to have before anything can be made of it; "" when it is sound.
static func check(c: Variant) -> String:
	if not c is Dictionary: return "the capture is not a JSON object"
	for k: String in ["people", "camera", "shots", "frames"]: if not (c as Dictionary).has(k): return "the capture has no \"%s\"" % k
	if not c.people is Dictionary or (c.people as Dictionary).is_empty(): return "the capture shows nobody"
	var n := int(c.frames)
	if n < 1 or (c.camera as Array).size() < n: return "the capture has %d frames but a camera for %d" % [n, (c.camera as Array).size()]
	for s: Dictionary in c.shots: if int(s.f0) < 0 or int(s.f1) > n or int(s.f1) <= int(s.f0): return "shot %s lies outside the %d frames" % [s.get("name", "?"), n]
	for id: String in c.people: for k: String in ["eyes", "hips", "joints"]: if not c.people[id].has(k): return "%s has no \"%s\"" % [id, k]
	return ""

func run(o := {}) -> Dictionary:
	var who: Array = o.get("who", cap.people.keys()); var only: Array = o.get("shots", []); _told = o.get("people", {}); var clean := Clean.new(cap)
	for id: String in cap.people:
		var p: Dictionary = cap.people[id]; var tall: float = _told.get(id, {}).get("height", Filmed.height_of(p, cap.shots)); clean.tall[id] = tall
		if _told.get(id, {}).get("seat") != null: clean.seated[id] = _told[id].seat
		if _told.get(id, {}).has("hidden"): clean.hidden[id] = _told[id].hidden
		_told[id] = _told.get(id, {}).duplicate(); _told[id].erase("hidden"); _told[id].height = tall
	clean.clean(); clean.move(); clean.faces()
	for id: String in who:
		if not cap.people.has(id): warnings.append("%s is not in the capture" % id); continue
		for s: Dictionary in cap.shots: if only.is_empty() or str(s.name) in only: _jobs.append([id, s])
	_jobs.sort_custom(func(a: Array, b: Array) -> bool: return a[1].f1 - a[1].f0 > b[1].f1 - b[1].f0)
	if _jobs.size(): var g := WorkerThreadPool.add_group_task(_one, _jobs.size(), int(o.get("threads", 6)), true); WorkerThreadPool.wait_for_group_task_completion(g)
	var takes := {}
	for id: String in who:
		if not cap.people.has(id): continue
		var t := _joined(id)
		if t.is_empty(): warnings.append("%s: too little is seen to make a take" % id)
		else: takes[id] = t
	if o.get("eyes", true): notes.append_array(eyes(takes, cap, rig))
	return takes

func _one(i: int) -> void:
	var id: String = _jobs[i][0]; var s: Dictionary = _jobs[i][1]; var out := Filmed.new(rig).shot(cap, id, s, _told[id]); _lock.lock(); _done["%s:%d" % [id, int(s.f0)]] = out; _lock.unlock()

## The shots of one person in a row, as long as the clip; shown = 0 where they are not seen.
func _joined(id: String) -> Dictionary:
	var sk := Sk.new(rig); var n := sk.names.size(); var total := int(cap.frames); var any := false
	var t := {"id": id, "scale": float(_told[id].height) / Filmed.RIG_HEIGHT, "frames": total, "joints": n, "P": PackedVector3Array(), "quats": PackedFloat32Array(), "hips": PackedVector3Array(), "shown": PackedByteArray(), "face": cap.people[id].get("face", {})}
	t.P.resize(total * n); t.quats.resize(total * n * 4); t.hips.resize(total); t.shown.resize(total)
	for s: Dictionary in cap.shots:
		var d: Dictionary = _done.get("%s:%d" % [id, int(s.f0)], {})
		if d.has("error"): warnings.append("%s, shot %s: %s" % [id, s.name, d.error])
		if not d.has("P"): continue
		any = true; var f0 := int(s.f0); t.scale = d.scale; var line := "%s, shot %s: %.2f m tall" % [id, s.name, _told[id].height]; var fit := PackedStringArray()
		for k: String in d.error_cm: fit.append("%s %.1f" % [k, d.error_cm[k]])
		notes.append(line + ("; " + "; ".join(d.notes) if d.notes.size() else "") + "; fit in cm: " + ", ".join(fit))
		for r: Dictionary in Posture.check(sk, d.P, n): r.first += f0; r.last += f0; r.worst += f0; warnings.append("%s, shot %s: %s" % [id, s.name, Posture.line(r)])
		for f in range(f0, int(s.f1)):
			var i := f - f0; t.shown[f] = 1; t.hips[f] = d.hips[i]
			for j in n: t.P[f * n + j] = d.P[i * n + j]
			for j in n * 4: t.quats[f * n * 4 + j] = d.quats[i * n * 4 + j]
	return t if any else {}

## Somebody at the back of a shot whom nobody measured. They stood there like photographs, and five of them like five prints of one: each stands their own way, the weight on one leg and the other foot set out, a hand or both before them or both
## hanging, and lives on as a written person does (written.gd): breath, weight that goes from leg to leg, a head that is never quite still. who they are (seed_) says how, so they stand alike in every shot.
## x, what is known of them: head [[frame, where the face looks in the world, down] ...]; hands: "hang", "front" (one over the other), "holds" (both, something at the belt), "one"; without it their own way.
## cams, the lens of every frame, where it is known: a hand that nobody saw does not reach into the picture beside a body that is outside of it, right before the lens; such a one has the arms hanging.
const HANDS := {"front": [Vector3(0.028, 0.015, 0.205), Vector3(-0.030, 0.040, 0.225)], "holds": [Vector3(0.055, 0.150, 0.265), Vector3(-0.055, 0.150, 0.265)], "one": [Vector3(0.085, 0.130, 0.215), Vector3(-0.085, 0.130, 0.215)]}          # m from the hips: left, right
static func bystander(sk: Sk, height: float, at: Vector2, yaw: float, n: int, seed_: int, x := {}, f0 := 0, cams := []) -> Dictionary:
	var out := _bystander(sk, height, at, yaw, n, seed_, x, f0)
	if out.error == "" and not x.has("hands") and ["l", "r"].any(func(k: String) -> bool: return reaches_in(sk, out, n, k, cams)): var y := x.duplicate(); y.hands = "hang"; out = _bystander(sk, height, at, yaw, n, seed_, y, f0)
	return out
## Whether hand k is in the picture while the trunk of its owner is not, in more than a frame or two.
static func reaches_in(sk: Sk, out: Dictionary, n: int, k: String, cams: Array) -> bool:
	var nj := sk.names.size(); var side := "Left" if k == "l" else "Right"; var count := 0; var s: float = out.scale
	for i in mini(n, cams.size()):
		var c: Dictionary = cams[i]; var B := i * nj; var shows := func(j: String, wide: float) -> bool: var p := in_picture(c, (out.P[B + sk.index[j]] as Vector3) * s); return p.z > 0.05 and absf(p.x) < 1.0 + wide and absf(p.y) < 1.0 + wide
		if not shows.call("Spine2", 0.0) and (shows.call(side + "Hand", 0.03) or shows.call(side + "HandMiddle3", 0.03)): count += 1
	return count > 2
## A place of the world in the picture: x and y from -1 to 1 (right and up), z how far away it is.
static func in_picture(c: Dictionary, p: Vector3) -> Vector3:
	var pos := Vector3(c.pos[0], c.pos[1], c.pos[2]); var v := (p - pos) * (Basis.looking_at(Vector3(c.aim[0], c.aim[1], c.aim[2]) - pos) * Basis(Vector3.BACK, deg_to_rad(c.get("roll", 0.0)))); var k: float = c.mm / 36.0 * 2.0; return Vector3(v.x * k, v.y * k * 16.0 / 9.0, 0.0) / maxf(-v.z, 1e-3) + Vector3(0.0, 0.0, -v.z)
static func _bystander(sk: Sk, height: float, at: Vector2, yaw: float, n: int, seed_: int, x: Dictionary, f0: int) -> Dictionary:
	var a := Act.new(sk, height, n); var r := dice(seed_); var on := 1.0 if r.randf() < 0.5 else -1.0; var free := "r" if on > 0.0 else "l"; var wide := r.randf_range(0.80, 1.25); a.stand(0, at, yaw, wide); var set: Dictionary = a.keys[0].set; var turn := deg_to_rad(yaw)
	set["foot_" + free] = a._foot(at, yaw, free, wide + r.randf_range(0.0, 0.7), r.randf_range(-0.06, 0.15)); set["fyaw_" + free] = yaw + on * -r.randf_range(6.0, 36.0)
	var side := on * r.randf_range(0.022, 0.042); set.root = [set.root[0] + side * cos(turn), set.root[1] - absf(side) * 0.07, set.root[2] - side * sin(turn)]; set.roll = on * r.randf_range(1.0, 3.2); set.spine_roll = -set.roll * 1.1; set.spine_pitch = r.randf_range(-1.5, 5.0); set.spine_yaw = r.randf_range(-9.0, 9.0)
	var way: String = x.get("hands", ["hang", "hang", "hang", "front"][r.randi() % 4]); var one := "l" if r.randf() < 0.5 else "r"
	for k: String in ["l", "r"]: if HANDS.has(way) and (way != "one" or k == one): a.hand_at_body(0, 0, k, way + "_" + k, HANDS[way][0 if k == "l" else 1], {"fingers": "relaxed"})
	heads(a, x, f0, yaw); r = dice(seed_ + f0); stirs(a, n, r, x.has("head"))
	if x.has("head"): _nods(a, n, dice(seed_ + f0 + 1), x, f0, yaw)
	var t := r.randf_range(4.0, 22.0)
	while t < n - 10:          # the weight goes over, a little or to the other leg
		var long := r.randf_range(18.0, 34.0); var to := (on if r.randf() < 0.6 else -on) * r.randf_range(0.008, 0.042); to = side + (signf(to - side) if to != side else -on) * maxf(absf(to - side), SHIFTS); a.shift(t, t + long, to - side, signf(to) * r.randf_range(0.8, 3.0)); side = to; t += long + r.randf_range(20.0, 80.0)
	return Written.body(sk, a, n, seed_ + f0)
const SHIFTS := 0.015        # m the weight goes over at least: to a place next to where it was is no shift, and one of them stood still for three seconds
## The same of somebody who sits: seat, floor (m), ahead (m of the feet before the hips). The hands lie on the thighs, each a little elsewhere; the breath goes through chest and shoulders; and now and then the trunk leans a little another way over the
## seat, and the head nods or turns, also where it is known which way it looks. (Only the breath of somebody who was filmed was left to them: in five seconds the chest moved by a millimetre, and the arms hung down through what they sat on.)
static func seated(sk: Sk, height: float, at: Vector2, yaw: float, seat: float, ahead: float, floor_y: float, n: int, seed_: int, x := {}, f0 := 0) -> Dictionary:
	var r := dice(seed_); var told: bool = x.has("head"); var base := {"spine_pitch": r.randf_range(1.0, 7.0), "spine_roll": r.randf_range(-2.0, 2.0)}; var out := {}; var a: Act; var lies := {}
	if not told: base.spine_yaw = r.randf_range(-7.0, 7.0)
	for go in 2:          # first the legs, then the hands on them
		a = Act.new(sk, height, n if go else 2); a.sit(0, at, yaw, seat, ahead, floor_y); Filmed.Fit.new(sk, height)._shins({}, 0, 0, null, {"seat": seat, "floor": floor_y}, a.keys[0].set); a.keys[0].set.merge(base, true)
		if go:
			for k: String in lies: a.hand_at_body(0, 0, k, "lap_" + k, lies[k], {"fingers": "relaxed", "wtwist": 62.0 if k == "l" else -62.0})
			heads(a, x, f0, yaw); var d := dice(seed_ + f0); stirs(a, n, d, told); _leans(a, n, d, base, x, f0, yaw)
		var m := Compile.compile_motion(a.spec, sk, Scene.from_json({"objects": {}}), {"fixes": false})
		if m.error != "": return {"error": m.error}
		out = Filmed.unrolled(sk, m)
		if go == 0:
			var J: Dictionary = sk.index; var turn := Basis(Vector3.UP, deg_to_rad(yaw)); var hips: Vector3 = out.P[J.Hips]
			for k: String in ["l", "r"]: var side := "Left" if k == "l" else "Right"; var thigh: Vector3 = out.P[J[side + "Leg"]] - out.P[J[side + "UpLeg"]]; var far := lerpf(r.randf_range(0.64, 0.82), 0.96, smoothstep(0.1, 0.6, thigh.y / thigh.length())); var q: Vector3 = (out.P[J[side + "UpLeg"]] as Vector3) + thigh * far + Vector3.UP * 0.115; lies[k] = (turn.inverse() * (q - hips) + Vector3((-1.0 if k == "l" else 1.0) * r.randf_range(-0.01, 0.03), 0.0, 0.0)) * a.s
	var over := []; over.resize(n); over.fill({"pos": [at.x, 100.0, at.y]})
	for k: String in ["l", "r"]: Filmed.Lap.new(sk, a.s, k).clear(out, n, over, false)
	var seen := Life.read({}, 0, n, a.s); for k: String in ["l", "r"]: (seen[k] as Array).fill(1.0)
	Life.new(sk, a.s, seed_ + f0).run(out, n, seen, {}); out.scale = a.s; out.error = ""; return out
## Now and then somebody who sits leans a little another way, and nods.
static func _leans(a: Act, n: int, r: RandomNumberGenerator, base: Dictionary, x: Dictionary, f0: int, yaw: float) -> void:
	var told: bool = x.has("head"); var t := r.randf_range(3.0, 16.0); var on := -1.0 if r.randf() < 0.5 else 1.0
	while t < n - 10:
		var long := r.randf_range(20.0, 40.0); on = -on; var to := {"spine_pitch": float(base.spine_pitch) + on * r.randf_range(3.0, 5.0), "spine_roll": float(base.spine_roll) - on * r.randf_range(1.2, 3.4)}
		if not told: to.spine_yaw = float(base.spine_yaw) + r.randf_range(-5.0, 5.0)
		a.hold(t, to.keys()); a.key(t + long, to); t += long + r.randf_range(8.0, 30.0)
	if told: _nods(a, n, r, x, f0, yaw)
## Somebody of whom it is known where they look: a nod or a small turn now and then, there and back again. (Who stands had only a tilt of the head: they went by half a centimetre in a second, a photograph among those who move.)
static func _nods(a: Act, n: int, r: RandomNumberGenerator, x: Dictionary, f0: int, yaw: float) -> void:
	var t := r.randf_range(minf(10.0, 0.08 * n), minf(40.0, 0.30 * n))          # (in a short shot sooner, or it is over before)
	var looks := func(f: float) -> Dictionary:          # where the head is known to look then
		var h: Array = x.head; var i := 0
		while i < h.size() - 1 and f0 + f >= h[i + 1][0]: i += 1
		var q: Array = h[mini(i + 1, h.size() - 1)]; var u := clampf((f0 + f - h[i][0]) / maxf(1.0, q[0] - h[i][0]), 0.0, 1.0); var by: float = wrapf(h[i][1] + wrapf(q[1] - h[i][1], -180.0, 180.0) * u - yaw, -180.0, 180.0)
		return {"head_yaw": clampf(by * 0.82, -72.0, 72.0), "head_pitch": lerpf(h[i][2], q[2], u)}
	while t < n - 24:          # a nod, there and back again
		var long := r.randf_range(7.0, 11.0); var nod: Dictionary = looks.call(t + long); nod.head_yaw += r.randf_range(-5.0, 5.0); nod.head_pitch += r.randf_range(2.0, 5.0); var rest := t + long + r.randf_range(8.0, 14.0)
		a.key(t, looks.call(t)); a.key(t + long, nod); a.key(rest, looks.call(rest)); t = rest + r.randf_range(24.0, 80.0)
static func dice(seed_: int) -> RandomNumberGenerator: var r := RandomNumberGenerator.new(); r.seed = seed_; return r
static func heads(a: Act, x: Dictionary, f0: int, yaw: float) -> void:
	for h: Array in x.get("head", []): var by: float = wrapf(h[1] - yaw, -180.0, 180.0); a.key(h[0] - f0, {"spine_yaw": by * 0.18, "head_yaw": clampf(by * 0.82, -72.0, 72.0), "head_pitch": h[2]})
## A head is never quite still: it tilts, nods a little, and where nothing says where it looks it glances aside and back.
static func stirs(a: Act, n: int, r: RandomNumberGenerator, told: bool) -> void:
	var t := r.randf_range(0.0, 10.0)
	while t < n - 8:
		var long := r.randf_range(7.0, 16.0)
		if told: a.hold(t, ["head_roll"]); a.key(t + long, {"head_roll": r.randf_range(-4.0, 4.0)})
		else: a.hold(t, ["head_yaw", "head_pitch", "head_roll"]); a.key(t + long, {"head_yaw": r.randf_range(-16.0, 16.0), "head_pitch": r.randf_range(-3.0, 6.0), "head_roll": r.randf_range(-3.5, 3.5)})
		t += long + r.randf_range(8.0, 40.0)

## Living eyes for takes that hold a measured face: whom each one looks at is read from the measured eyes and from where everybody's head is (gaze.gd). Heads, lids and blinks stay as measured. Returns a line for each person and shot.
static func eyes(takes: Dictionary, c: Dictionary, p_rig: Dictionary) -> PackedStringArray:
	var sk := Sk.new(p_rig); var nj := sk.names.size(); var told := PackedStringArray()
	for s: Dictionary in c.shots:
		var f0 := int(s.f0); var f1 := int(s.f1); var n := f1 - f0; var part := {}; var at_ := {}; var g := {}; var lens := PackedVector3Array(); for f in range(f0, f1): var q: Array = c.camera[f].pos; lens.append(Vector3(q[0], q[1], q[2]))
		for id: String in takes:
			var t: Dictionary = takes[id]
			if t.shown[f0] == 0: continue
			part[id] = {"hips": (t.hips as PackedVector3Array).slice(f0, f1), "quats": (t.quats as PackedFloat32Array).slice(f0 * nj * 4, f1 * nj * 4)}; g[id] = Gaze.new(sk, t.scale, hash("%s %s" % [id, s.name]), float(c.fps)); var at := PackedVector3Array()
			for f in n: at.append(g[id]._between(g[id]._state(part[id], f)))
			at_[id] = at
		for id: String in part:
			var face: Dictionary = takes[id].get("face", {})
			if not face.has("eyeLookInLeft"): continue
			var seen := {}; var others := at_.duplicate(); others.erase(id)
			for ch: String in face: if ch.begins_with("eyeLook"): seen[ch] = (face[ch] as Array).slice(f0, f1)
			var known: int = seen.eyeLookInLeft.size() - seen.eyeLookInLeft.count(null)
			if known * 4 < n: told.append("%s, shot %s: eyes seen in only %d of %d frames, left as they are" % [id, s.name, known, n]); continue
			var mouth: Array = (face.get("jawOpen", []) as Array).slice(f0, f1); var speaks := func(f: int) -> bool: return range(maxi(0, f - 8), mini(mouth.size(), f + 9)).any(func(i: int) -> bool: return mouth[i] != null and mouth[i] > 0.18)
			var rest: Vector2 = g[id].rest_for(part[id], n, seen, others, lens); var looks: Array = g[id].read(part[id], n, seen, others, rest, lens); var now: Dictionary = g[id].run(part[id], n, looks, {"blinks": false, "speaks": speaks}); var off := 0.0; var count := 0
			for f in n:
				if seen.eyeLookInLeft[f] == null: continue
				var d0: float = (seen.eyeLookOutLeft[f] - seen.eyeLookOutRight[f]) * 18.0 - (seen.eyeLookInLeft[f] - seen.eyeLookInRight[f]) * 16.0; var d1: float = (now.eyeLookOutLeft[f] - now.eyeLookOutRight[f]) * 18.0 - (now.eyeLookInLeft[f] - now.eyeLookInRight[f]) * 16.0; off += absf(d1 - d0); count += 1
			told.append("%s, shot %s: looks at %s   (%.0f degrees to the side from the measured eyes on average; straight ahead was read as %.0f, %.0f)" % [id, s.name, ", ".join(looks.map(func(l: Dictionary) -> String: return "%s from frame %d" % [l.get("who", "nobody"), f0 + l.f])), off / maxi(count, 1), rest.x, rest.y])
			for ch: String in seen: for f in n: face[ch][f0 + f] = now[ch][f]
			var meant: Array = face.get("meant_look", []); meant.resize(int(takes[id].frames))
			for f in n: meant[f0 + f] = 1.0
			face.meant_look = meant          # the head takes these as they are, not as a reader's
	return told

static func save(takes: Dictionary, dir: String) -> String:
	if DirAccess.make_dir_recursive_absolute(dir) != OK: return "cannot make the folder %s" % dir
	for id: String in takes:
		var f := FileAccess.open("%s/%s.take" % [dir, id.validate_filename()], FileAccess.WRITE)
		if f == null: return "cannot write into %s" % dir
		f.store_var(takes[id]); f.close()
	return ""
