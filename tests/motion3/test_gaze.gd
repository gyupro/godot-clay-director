extends SceneTree
## Eyes (addons/godot_clay/motion3/gaze.gd): do both meet on what is looked at, do they rest and jump, stay on it while the head moves, start before the head, blink as often as people do; and is a trembling
## reading of somebody's eyes understood?   godot --headless --path . -s res://tests/motion3/test_gaze.gd      License: AGPL-3.0-or-later.
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Act := preload("res://addons/godot_clay/motion3/act.gd")
const Filmed := preload("res://addons/godot_clay/motion3/filmed.gd")
const Gaze := preload("res://addons/godot_clay/motion3/gaze.gd")
const TALL := 1.70
var sk: Sk; var s := TALL / Filmed.RIG_HEIGHT; var fails := 0

func _initialize() -> void:
	sk = Sk.new(JSON.parse_string(FileAccess.get_file_as_string("res://addons/godot_clay/motion3/rigs/x-bot-tpose.json")))
	var still := _take(240, func(_a: Act) -> void: pass); var turning := _take(120, func(a: Act) -> void: a.look(20, 60, Vector3(1.5, 1.5, 2.5)))
	var g := Gaze.new(sk, s, 5); var eye := g._between(g._state(still, 0)); var her := eye + Vector3(0.25, -0.05, 1.3)
	# a face in front: both eyes on it, rests and jumps
	var a := g.run(still, 240, [Gaze.look(0, her, "face")]); var off := 0.0; var cross := 0.0; var quiet := 0; var leaps := 0; var run := 0; var longest := 0; var before: Array = []
	for f in 240:
		var r := g.rays(still, f, a); var way := (r[1] + r[3] as Vector3).normalized(); off = maxf(off, rad_to_deg(way.angle_to(her - eye))); cross = maxf(cross, _miss(r))
		if before.size():
			var by := rad_to_deg(way.angle_to(before[0])); quiet += int(by < 0.3); leaps += int(by >= 0.3 and run == 0); run = run + 1 if by >= 0.3 else 0; longest = maxi(longest, run)
		before = [way]
	_say(cross < 0.004, "both eyes meet on the spot: at most %.1f mm apart there (4)" % (cross * 1000.0))
	_say(off < 20.0 and quiet > 239 * 0.85, "ten seconds with somebody in front: at most %.0f degrees away (20), at rest in %d %% of the frames (85)" % [off, quiet * 100 / 239])
	_say(leaps >= 6 and leaps <= 25 and longest <= 3, "%d jumps (6 to 25), none longer than %d frames (3)" % [leaps, longest])
	var blinks := 0
	for f in range(1, 240): blinks += int(a.eyeBlinkLeft[f] >= 0.95 and a.eyeBlinkLeft[f - 1] < 0.95)
	_say(blinks >= 1 and blinks <= 6, "%d blinks in ten seconds (1 to 6)" % blinks)
	# the head turns, the eyes stay
	var there := eye + Vector3(0.5, 0.0, 2.0); var b := g.run(turning, 120, [Gaze.look(0, there, "thing")], {"blinks": false}); var worst := 0.0; var moved := 0.0; var first := g._head(g._state(turning, 0)).z
	for f in 120:
		var r := g.rays(turning, f, b); var mid := g._between(g._state(turning, f)); worst = maxf(worst, rad_to_deg((r[1] + r[3] as Vector3).angle_to(there - mid))); moved = maxf(moved, rad_to_deg(first.angle_to(g._head(g._state(turning, f)).z)))
	_say(moved > 15.0 and worst < 3.0, "the head turns by %.0f degrees, the eyes stay within %.1f of the thing (3)" % [moved, worst])
	# a large shift: eyes first, head after, not all the way
	var own := {"hips": still.hips.duplicate(), "quats": still.quats.duplicate(), "P": still.P.duplicate()}; var side := eye + Vector3(1.6, -0.1, 1.2); var c := g.run(own, 120, [Gaze.look(0, eye + Vector3(0, 0, 2), "thing"), Gaze.look(40, side, "thing")], {"head": true}); var on := -1; var half := -1; var over := 0.0
	var h0 := g._head(g._state(own, 30)).z; var h1 := g._head(g._state(own, 100)).z; var jerk := 0.0; var was := h0
	for f in range(30, 120):
		var r := g.rays(own, f, c); var mid := g._between(g._state(own, f)); var h := g._head(g._state(own, f)).z; var eyes: Vector3 = (g._head(g._state(own, f)).transposed() * (r[1] + r[3] as Vector3)).normalized()
		if on < 0 and f >= 40 and absf(rad_to_deg(atan2(eyes.x, eyes.z))) > 12.0: on = f
		if half < 0 and h.angle_to(h0) > h1.angle_to(h0) * 0.5: half = f
		jerk = maxf(jerk, rad_to_deg(h.angle_to(was))); was = h
		if f > 80: over = maxf(over, rad_to_deg((r[1] + r[3] as Vector3).angle_to(side - mid)))
	var turned := rad_to_deg(h1.angle_to(h0)); _say(on >= 40 and on <= 42 and half > on + 2 and turned > 20.0 and turned < 50.0 and over < 3.5 and jerk < 12.0, "53 degrees to the side at frame 40: the eyes go at %d, the head is half way at %d and turns %.0f, at most %.1f a frame; then within %.1f of it" % [on, half, turned, jerk, over])
	# same input, same eyes
	var again := Gaze.new(sk, s, 5).run(still, 240, [Gaze.look(0, her, "face")]); var other := Gaze.new(sk, s, 6).run(still, 240, [Gaze.look(0, her, "face")]); _say(again == a and other != a, "same input gives the same eyes, another person others")
	# speaking looks away more than listening
	var share := func(talks: bool) -> float:
		var n := 0
		for q in 12:
			var x := Gaze.new(sk, s, 100 + q); var e := x.run(still, 240, [Gaze.look(0, her, "face")], {"blinks": false, "speaks": func(_f: int) -> bool: return talks})
			for f in range(0, 240, 3): var r := x.rays(still, f, e); n += int(rad_to_deg((r[1] + r[3] as Vector3).angle_to(her - eye)) > 7.0)
		return n / 960.0
	var talk: float = share.call(true); var hear: float = share.call(false); _say(talk > hear * 1.5 and talk < 0.45 and hear < 0.2, "looks away %d %% of the time speaking, %d %% listening" % [roundi(talk * 100), roundi(hear * 100)])
	# a reading that trembles and is some degrees off: whom does he mean?
	var rng := RandomNumberGenerator.new(); rng.seed = 11; var people := {"her": _fixed(her, 240), "him": _fixed(eye + Vector3(-1.1, 0.1, 1.2), 240), "far": _fixed(eye + Vector3(0.2, 0.0, -2.0), 240)}
	var truth := g.run(still, 240, [Gaze.look(0, her, "face"), Gaze.look(90, people.him[0], "face"), Gaze.look(170, eye + Vector3(0.0, -1.0, 1.2), "thing")], {"blinks": false}); var seen := {}
	for ch: String in truth: if ch.begins_with("eyeLook"): seen[ch] = truth[ch].map(func(v: float) -> Variant: return null if rng.randf() < 0.1 else maxf(0.0, v + rng.randfn(0.03, 0.10)))
	var looks := g.read(still, 240, seen, people); var right := 0; var aside := 0
	for f in 240:
		var l: Dictionary = looks[0]
		for q: Dictionary in looks: if q.f <= f: l = q
		var meant := "her" if f < 90 else "him" if f < 170 else ""; var whom: String = l.get("who", ""); var r := g.rays(still, f, truth)
		# (who looks at a face now and then looks past it: then nobody is right as well)
		var past: bool = meant != "" and rad_to_deg((r[1] + r[3] as Vector3).angle_to((people[meant][f] as Vector3) - eye)) > 8.0
		right += int(whom == meant or (past and whom == "")); aside += int(past)
	if right < 230: print("      ", " ".join(looks.map(func(q: Dictionary) -> String: return "f%d %s" % [q.f, q.get("who", "way")])))
	_say(right >= 216 and looks.size() <= 7, "a trembling reading of three looks: %d of 240 frames understood (216; in %d of them the eyes were truly past the face), %d looks (7)" % [right, aside, looks.size()])
	# a reader that takes everybody for looking down: who holds the chin high and looks down into the camera is not somebody looking up; what is not looked at must not pull either
	for tilt: float in [0.0, 14.0, -12.0]:
		var held := still.duplicate(true); var nj := sk.names.size(); var hd: int = sk.index.Head
		for f in 240: var o := (f * nj + hd) * 4; var q := Quaternion(held.quats[o], held.quats[o + 1], held.quats[o + 2], held.quats[o + 3]).normalized() * Quaternion(Vector3.RIGHT, deg_to_rad(-tilt)); held.quats[o] = q.x; held.quats[o + 1] = q.y; held.quats[o + 2] = q.z; held.quats[o + 3] = q.w
		var mid_ := g._between(g._state(held, 0)); var lens := _fixed(mid_ + Vector3(0.05, -0.05, 2.2), 240); var by := {"him": _fixed(mid_ + Vector3(-0.6, 0.1, 1.2), 240), "far": _fixed(mid_ + Vector3(0.9, -0.1, 0.9), 240)}
		var true_ := g.run(held, 240, [Gaze.look(0, lens[0], "thing"), Gaze.look(190, by.him[0], "face")], {"blinks": false}); var bias := Vector2(2.0, -10.0); var got := {}
		for ch: String in true_:
			if not ch.begins_with("eyeLook"): continue
			got[ch] = []; for f in 240: got[ch].append(0.0)
		for f in 240:
			var v: Vector2 = Gaze._angles(true_, f) + bias + Vector2(rng.randfn(0.0, 1.5), rng.randfn(0.0, 2.0))
			for side_: String in ["Left", "Right"]:
				var out_ := v.x if side_ == "Left" else -v.x; got["eyeLookOut" + side_][f] = maxf(0.0, out_) / Gaze.TURN.Out; got["eyeLookIn" + side_][f] = maxf(0.0, -out_) / Gaze.TURN.In; got["eyeLookUp" + side_][f] = maxf(0.0, v.y) / Gaze.TURN.Up; got["eyeLookDown" + side_][f] = maxf(0.0, -v.y) / Gaze.TURN.Down
		var rest := g.rest_for(held, 240, got, by, lens); var whom := g.read(held, 240, got, by, rest, lens); var said := whom.map(func(l: Dictionary) -> String: return "f%d %s" % [l.f, l.get("who", "way")])
		_say(rest.distance_to(bias) < 4.5 and whom[0].get("who", "") == "the lens" and whom[-1].get("who", "") == "him" and whom.size() <= 4, "head tilted by %d: a reader off by %.0f, %.0f is found to be off by %.0f, %.0f; looks: %s" % [tilt, bias.x, bias.y, rest.x, rest.y, ", ".join(said)])
	_say(g.run(still, 240, []).eyeLookUpLeft.size() == 240 and g.read(still, 240, {}, {}).is_empty(), "nothing to look at, nothing read: eyes at rest")
	print("[gaze] FAILS=%d" % fails); quit(mini(fails, 100))

func _say(ok: bool, what: String) -> void: fails += int(not ok); print("%s  %s" % ["PASS" if ok else "FAIL", what])
func _fixed(at: Vector3, n: int) -> PackedVector3Array:
	var v := PackedVector3Array(); v.resize(n); v.fill(at); return v

## How far the lines of the two eyes pass each other, m.
func _miss(r: Array) -> float:
	var a: Vector3 = r[1]; var b: Vector3 = r[3]; var c := a.cross(b); return absf((r[2] - r[0] as Vector3).dot(c.normalized())) if c.length() > 1e-6 else (r[2] - r[0] as Vector3).length()

func _take(n: int, what: Callable) -> Dictionary:
	var a := Act.new(sk, TALL, n); a.stand(0, Vector2.ZERO, 0); what.call(a); var m := Compile.compile_motion(a.spec, sk, Scene.from_json({"objects": {}}), {"fixes": false})
	if m.error != "": fails += 1; print("FAIL  the act itself: ", m.error)
	return Filmed.unrolled(sk, m)
