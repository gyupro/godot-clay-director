extends SceneTree
## Steps found from the rise and fall of the head (addons/godot_clay/motion3/steps.gd): made-up walkers whose landings are known, and people who do not walk.
##   godot --headless --path . -s res://tests/motion3/test_steps.gd      License: AGPL-3.0-or-later.
const Steps := preload("res://addons/godot_clay/motion3/steps.gd")
const Walkers := preload("res://tests/motion3/walkers.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
var rng := RandomNumberGenerator.new(); var fails := 0

func _initialize() -> void:
	rng.seed = 7; var worst := 0.0; var wrong := 0; var lost := 0; var steps := 0; var walkers := 0
	for i in 60:
		var fps: float = [24.0, 25.0, 30.0][i % 3]; var c := _walker(fps, rng.randf_range(0.40, 0.66), rng.randf_range(2.5, 6.0), {"seen": 1.0 if i % 4 else 0.35}); var got: Dictionary = Steps.landings(c.head, c.l, c.r, 10, 10 + c.n, fps); walkers += 1
		if got.land.is_empty(): lost += 1; continue
		for q: Array in c.land:
			if q[0] < 13 or q[0] > 7 + c.n: continue          # at the very ends a step is seen by half
			var near: Array = got.land[0]
			for g: Array in got.land: if absf(g[0] - q[0]) < absf(near[0] - q[0]): near = g
			steps += 1; worst = maxf(worst, absf(near[0] - q[0]) / fps * 1000.0); wrong += int(near[1] != q[1])
	_say(lost == 0 and wrong == 0 and worst < 70.0, "%d walkers, %d steps: %d walkers not found, %d steps on the wrong foot, at most %.0f ms off (allowed 70)" % [walkers, steps, lost, wrong, worst])
	worst = 0.0; wrong = 0; lost = 0; steps = 0; var extra := 0; var off := 0.0
	for i in 60:          # who stands first, or stops, or both
		var how := {"starts": rng.randf_range(0.5, 2.0) if i % 3 != 1 else 0.0, "stops": rng.randf_range(0.5, 2.0) if i % 3 != 0 else 0.0}; var c := _walker(24.0, rng.randf_range(0.40, 0.62), float(how.starts) + float(how.stops) + rng.randf_range(2.2, 4.5), how); var got: Dictionary = Steps.landings(c.head, c.l, c.r, 10, 10 + c.n, 24.0)
		if got.land.is_empty(): lost += 1; continue
		off = maxf(off, maxf(absf(got.from - c.from), absf(got.to - c.to)) / 24.0)
		for q: Array in c.land:
			if q[0] < 13 or q[0] > 7 + c.n: continue
			var near: Array = got.land[0]
			for g: Array in got.land: if absf(g[0] - q[0]) < absf(near[0] - q[0]): near = g
			if absf(near[0] - q[0]) > 5.0 and q[0] > c.to - 14: continue          # the last, small step before the stop may be missing: whoever lays the feet closes it
			steps += 1; worst = maxf(worst, absf(near[0] - q[0]) / 24.0 * 1000.0); wrong += int(near[1] != q[1])
		for g: Array in got.land:
			if g[0] > 13 and not c.land.any(func(q: Array) -> bool: return absf(q[0] - g[0]) < 5.0): extra += 1; print("      nobody lands at %.1f; walks %d to %d; true %s" % [g[0], c.from, c.to, " ".join(c.land.map(func(q: Array) -> String: return "%.1f" % q[0]))])
	_say(lost == 0 and wrong == 0 and extra == 0 and worst < 130.0 and off < 0.6, "60 who start or stop, %d steps: %d not found, %d on the wrong foot, %d too many, at most %.0f ms off (allowed 130), start and stop at most %.2f s off (0.6)" % [steps, lost, wrong, extra, worst, off])
	worst = 0.0; wrong = 0; lost = 0; steps = 0; var uncut := 0; var cuts := 0
	for i in 60:          # who stops and goes on: two walks, each found by itself
		var beat := rng.randf_range(0.42, 0.60); var c := _twice(beat, rng.randf_range(0.5, 1.2), rng.randf_range(0.5, 1.2)); var parts: Array = Steps.parts(c.head, 10, 10 + c.n, 24.0)
		if parts.size() != 2 or parts[0][1] != parts[1][0] or parts[0][1] < c.rest[0] - 6 or parts[0][1] > c.rest[1] + 6: uncut += 1; continue
		var read := parts.map(func(q: Array) -> Dictionary: return Steps.landings(c.head, c.l, c.r, q[0], q[1], 24.0))
		for w in 2:
			if read[w].land.is_empty() and read[1 - w].land.size(): read[w] = Steps.landings(c.head, c.l, c.r, parts[w][0], parts[w][1], 24.0, read[1 - w].beat)
			if read[w].land.is_empty(): lost += 1; continue
			for q: Array in c.land:
				if q[0] < maxi(13, parts[w][0]) or q[0] >= mini(7 + c.n, parts[w][1]) or absf(q[0] - c.rest[0]) < 14.0: continue          # the last, small step before the stop is closed by whoever lays the feet
				var near: Array = read[w].land[0]
				for g: Array in read[w].land: if absf(g[0] - q[0]) < absf(near[0] - q[0]): near = g
				steps += 1; worst = maxf(worst, absf(near[0] - q[0]) / 24.0 * 1000.0); wrong += int(near[1] != q[1])
	_say(uncut == 0 and lost == 0 and wrong == 0 and worst < 130.0, "60 who stop and go on, %d steps: %d not cut in the rest, %d walks not found, %d steps on the wrong foot, at most %.0f ms off (allowed 130)" % [steps, uncut, lost, wrong, worst])
	for i in 60:          # one walk, or none, stays one
		var c := _walker(24.0, rng.randf_range(0.40, 0.62), rng.randf_range(3.0, 6.0), [{}, {"starts": 1.2}, {"stops": 1.2}, {"starts": 0.8, "stops": 0.8}, {"stands": true}][i % 5]); cuts += int(Steps.parts(c.head, 10, 10 + c.n, 24.0) != [[10, 10 + c.n]])
	_say(cuts == 0, "60 with one walk or none: %d cut" % cuts)
	var still := 0
	for i in 40: var c := _walker(24.0, 0.5, 4.0, {"stands": true}); still += int(not Steps.landings(c.head, c.l, c.r, 10, 10 + c.n, 24.0).land.is_empty())
	_say(still == 0, "40 people who stand and sway: %d taken for walkers" % still)
	var glide := 0
	for i in 40: var c := _walker(24.0, 0.5, 4.0, {"glides": true}); glide += int(not Steps.landings(c.head, c.l, c.r, 10, 10 + c.n, 24.0).land.is_empty())
	_say(glide == 0, "40 people the lens drives past, without steps: %d taken for walkers" % glide)
	var a := _walker(24.0, 0.5, 3.0, {}); var none: Array = []; none.resize(a.head.size()); var blind: Dictionary = Steps.landings(a.head, none, none, 10, 10 + a.n, 24.0)
	_say(blind.land.size() > 3 and blind.sure == 0.0, "feet never seen: %d steps, left and right guessed (sure %.1f)" % [blind.land.size(), blind.sure]); _say(Steps.landings(none, none, none, 0, 40, 24.0).land.is_empty() and Steps.landings([], [], [], 0, 0, 24.0).land.is_empty(), "nobody seen, no frames: no steps")
	wrong = 0; steps = 0
	for i in 60:          # feet that a coat shows in one frame of eight, hardly ever both at once
		var c := _walker(24.0, rng.randf_range(0.40, 0.62), rng.randf_range(3.0, 5.0), {}); for k: String in ["l", "r"]: for f in c[k].size(): if rng.randf() > 0.125: c[k][f] = null
		var got: Dictionary = Steps.landings(c.head, c.l, c.r, 10, 10 + c.n, 24.0)
		for q: Array in c.land:
			if got.land.is_empty() or q[0] < 13 or q[0] > 7 + c.n: continue
			var near: Array = got.land[0]
			for g: Array in got.land: if absf(g[0] - q[0]) < absf(near[0] - q[0]): near = g
			steps += 1; wrong += int(near[1] != q[1])
	_say(wrong <= 0.05 * steps, "60 whose feet are seen in one frame of eight, %d steps: %d on the wrong foot (one of 20 allowed)" % [steps, wrong])
	_short(); _slowly(); _behind(); print("[steps] FAILS=%d" % fails); quit(mini(fails, 100))

## A second and less out of the middle of a walk: nobody is left without steps, and they are the ones that were filmed.
func _short() -> void:
	if not Steps.new().has_method("usual"): _say(false, "a walk of a second gets no steps where no rhythm can be read"); return
	for seen: float in [1.0, 0.4]:
		var none := 0; var wrong := 0; var steps := 0; var off := 0.0; var worst := 0.0
		for i in 60:
			var beat := rng.randf_range(0.44, 0.62); var c := _walker(24.0, beat, 3.0, {"seen": seen}); var a := rng.randi_range(24, 36); var b := a + rng.randi_range(14, 26); var got: Dictionary = Steps.landings(c.head, c.l, c.r, a, b, 24.0)
			if got.land.is_empty(): got = Steps.new().call("usual", c.head, c.l, c.r, a, b, 24.0, 1.65)
			if got.land.is_empty(): none += 1; continue
			for g: Array in got.land:
				if g[0] < a or g[0] >= b: continue
				var near: Array = c.land[0]
				for q: Array in c.land: if absf(g[0] - q[0]) < absf(near[0] - g[0]): near = q
				steps += 1; wrong += int(near[1] != g[1]); off += absf(near[0] - g[0]) / 24.0 * 1000.0; worst = maxf(worst, absf(near[0] - g[0]) / 24.0 * 1000.0)
		_say(none == 0 and wrong <= 0.1 * steps and off / maxi(1, steps) < 90.0, "60 walks of 0.6 to 1.1 s, feet seen in %.0f of 100 frames: %d without steps, %d of %d on the wrong foot (one of 10 allowed), %.0f ms off (90), at most %.0f" % [100.0 * seen, none, wrong, steps, off / maxi(1, steps), worst])
	var stood := 0; var rode := 0
	for i in 40: var c := _walker(24.0, 0.5, 3.0, {"stands": true}); stood += int(not Steps.new().call("usual", c.head, c.l, c.r, 24, 48, 24.0).land.is_empty())
	for i in 40:          # carried past the lens on their feet
		var c := _walker(24.0, 0.5, 3.0, {"glides": true}); for f in range(10, 10 + c.n): if c.head[f] != null: for k: String in ["l", "r"]: c[k][f] = [c.head[f][0] + rng.randfn(0.0, 0.03), 0.1, c.head[f][2] + rng.randfn(0.0, 0.03)]
		rode += int(not Steps.new().call("usual", c.head, c.l, c.r, 24, 48, 24.0).land.is_empty())
	_say(stood == 0 and rode == 0, "of 40 who stand %d are given steps, and %d of 40 whose feet are seen to stay under them as they are carried along" % [stood, rode])

## A slow walk, or one in slow motion: a step takes a second or more, and it is still a step. Whoever is carried along as slowly, or only drifts in the reading, makes none.
func _slowly() -> void:
	var steps_of := func(c: Dictionary, a: int, b: int) -> Dictionary:
		var got: Dictionary = Steps.landings(c.head, c.l, c.r, a, b, 24.0); return got if got.land.size() else Steps.usual(c.head, c.l, c.r, a, b, 24.0, 1.65)
	for seen: float in [1.0, 0.4]:
		var none := 0; var wrong := 0; var steps := 0; var off := 0.0; var longer := 0
		for i in 60:
			var beat := rng.randf_range(0.95, 1.5); var c := _walker(24.0, beat, rng.randf_range(3.6, 6.0), {"seen": seen, "fast": rng.randf_range(0.48, 0.72) / beat}); var got: Dictionary = steps_of.call(c, 10, 10 + c.n)
			if got.land.is_empty(): none += 1; continue
			longer += int(absf(got.beat / 24.0 / beat - 1.0) > 0.25)
			for q: Array in c.land:
				if q[0] < 10 + 0.3 * beat * 24.0 or q[0] > 10 + c.n - 0.3 * beat * 24.0: continue
				var near: Array = got.land[0]
				for g: Array in got.land: if absf(g[0] - q[0]) < absf(near[0] - q[0]): near = g
				steps += 1; wrong += int(near[1] != q[1]); off += absf(near[0] - q[0]) / (beat * 24.0)
		_say(none == 0 and wrong <= 0.1 * steps and off < 0.15 * steps and longer <= 6, "60 slow walks, a step in 0.95 to 1.5 s, feet seen in %.0f of 100 frames: %d without steps, %d of %d on the wrong foot (one of 10 allowed), %.0f %% of a step off (15), %d with another rhythm (6)" % [100.0 * seen, none, wrong, steps, 100.0 * off / maxi(1, steps), longer])
	var rode := 0; var swayed := 0
	for i in 40:
		var c := _walker(24.0, 1.1, 4.0, {"glides": true, "fast": rng.randf_range(0.20, 0.55)}); for f in range(10, 10 + c.n): if c.head[f] != null: for k: String in ["l", "r"]: c[k][f] = [c.head[f][0] + rng.randfn(0.0, 0.03), 0.1, c.head[f][2] + rng.randfn(0.0, 0.03)]
		rode += int(not steps_of.call(c, 10, 10 + c.n).land.is_empty())
	for i in 40:
		var c := _walker(24.0, 1.1, 4.0, {"stands": true})
		for f in range(10, 10 + c.n): if c.head[f] != null: c.head[f][0] += 0.25 * (f - 10.0) / c.n
		swayed += int(not steps_of.call(c, 10, 10 + c.n).land.is_empty())
	_say(rode == 0 and swayed == 0, "of 40 carried along slowly, their feet under them, %d are given steps, and %d of 40 who stand and drift by 25 cm in the reading" % [rode, swayed])

## Those who walk through the back by numbers read from the picture: a foot lands about as far before the hips as the other one is left behind them, also where hips and landings do not agree.
func _behind() -> void:
	var sk: Object = Sk.new(JSON.parse_string(FileAccess.get_file_as_string("res://addons/godot_clay/motion3/rigs/x-bot-tpose.json"))); var rows := []
	rows.append({"who": "made up", "f0": 0, "f1": 60, "from": [0.0, 6.0], "to": [3.3, 6.0], "land": range(-1, 6).map(func(i: int) -> Array: return [i * 13, "l" if i % 2 else "r", i * 0.73 + 0.10])}); var most := 0.0; var who := ""; var off := 0.0
	for r: Dictionary in rows:
		var p: Dictionary = Walkers.person(sk, 0.93, r, 70); var v := []
		for q: Array in r.land:
			var f := ceili(q[0]); var k: String = q[1]; var o := "r" if k == "l" else "l"
			if f < int(r.f0) or f >= int(r.f1) or p.joints[k + "_ankle"][f] == null or p.joints[o + "_ankle"][f] == null: continue
			var way := (Vector3(r.to[0], 0, r.to[1]) - Vector3(r.from[0], 0, r.from[1])).normalized(); var h: Array = p.hips[f]; var a: Array = p.joints[k + "_ankle"][f]; var b: Array = p.joints[o + "_ankle"][f]
			v.append(((a[0] + b[0]) * 0.5 - h[0]) * way.x + ((a[2] + b[2]) * 0.5 - h[2]) * way.z)
		var d: float = 200.0 * absf(v.reduce(func(t: float, x: float) -> float: return t + x, 0.0) / maxi(1, v.size())); if d > most: most = d; who = r.who
		for f: int in [int(r.f0), int(r.f1) - 1]: var h: Array = p.hips[f]; var to: Array = r.from if f == int(r.f0) else r.to; off = maxf(off, 100.0 * Vector2(h[0] - to[0], h[2] - to[1]).length())
	_say(most < 12.0, "%d walkers in the back: at the landings the foot in front is at most %.0f cm farther from the hips than the one behind (%s; 12 allowed)" % [rows.size(), most, who]); _say(off < 16.0, "and their hips are at most %.0f cm from where they were read (16)" % off)

func _say(ok: bool, what: String) -> void: fails += int(not ok); print("%s  %s" % ["PASS" if ok else "FAIL", what])

## Somebody who walks, rests and walks on another way: one walker after the other, the second set where the first one stopped. rest: the frames the pause lasts.
func _twice(beat: float, halt: float, wait: float) -> Dictionary:
	var a := _walker(24.0, beat, halt + rng.randf_range(2.4, 4.0), {"stops": halt}); var b := _walker(24.0, beat * rng.randf_range(0.95, 1.05), wait + rng.randf_range(2.4, 4.0), {"starts": wait})
	var known := func(q: Variant) -> bool: return q != null
	var e: Array = a.head.filter(known)[-1]; var s: Array = b.head.filter(known)[0]; var by := [e[0] - s[0], e[1] - s[1], e[2] - s[2]]
	for k: String in ["head", "l", "r"]: for f in b.n: var q: Variant = b[k][10 + f]; a[k].append(null if q == null else [q[0] + by[0], q[1] + (by[1] if k == "head" else 0.0), q[2] + by[2]])
	return {"head": a.head, "l": a.l, "r": a.r, "land": a.land + b.land.map(func(q: Array) -> Array: return [q[0] + a.n, q[1]]), "n": a.n + b.n, "rest": [a.to, b.from + a.n]}

## head, ankles and true landings of somebody; `long` seconds from frame 10 on
func _walker(fps: float, beat: float, long: float, how: Dictionary) -> Dictionary:
	var n := roundi(long * fps); var head := []; var l := []; var r := []; var land := []; var turn := rng.randf_range(-PI, PI); var way := Vector3(sin(turn), 0, cos(turn)); var fast: float = 0.0 if how.has("stands") else rng.randf_range(0.8, 1.7); fast = how.get("fast", fast); var up := rng.randf_range(0.010, 0.028)
	var first := rng.randf_range(0.0, beat); var side := rng.randi() % 2; var drift := rng.randf_range(-0.012, 0.012); var tall := rng.randf_range(1.4, 1.7); var seen: float = how.get("seen", 1.0)
	var set_off: float = how.get("starts", 0.0); var halt: float = long - float(how.get("stops", 0.0)); var gone := 0.0
	if set_off > 0.0: first = set_off + beat
	for f in 10: head.append(null); l.append(null); r.append(null)
	for f in n:
		var t := f / fps; var part := 1.0          # how much of the full pace: a step to get going, a step to stop
		if set_off > 0.0: part = minf(part, smoothstep(set_off, set_off + beat, t))
		if halt < long: part = minf(part, smoothstep(halt, halt - beat, t))
		gone += fast * part / fps; var at := way * (fast * t) if set_off <= 0.0 and halt >= long else way * gone; var u := (t - first) / beat; var bob := 0.0 if how.has("stands") or how.has("glides") else -up * cos(TAU * (u - 0.035 / beat)) * part
		var y := tall + bob + drift * t + rng.randfn(0.0, 0.0025) + (0.004 * sin(t * 1.7) if how.has("stands") or how.has("glides") else 0.0)
		head.append([at.x, y, at.z] if rng.randf() > 0.08 else null)
		var k := floori(u); var v := u - k; var ahead := (0.5 - v) * fast * part * beat * 1.2 * (1.0 if (k + side) % 2 == 0 else -1.0)          # > 0: the left foot leads
		for s: Array in [[l, 0.5], [r, -0.5]]:
			var p: Vector3 = at + way * (ahead * s[1] + rng.randfn(0.0, 0.04)); s[0].append([p.x, 0.1, p.z] if rng.randf() < seen else null)
	var k := 0
	while first + k * beat < minf(long, halt): land.append([10 + (first + k * beat) * fps, "l" if (k + side) % 2 == 0 else "r"]); k += 1
	return {"head": head, "l": l, "r": r, "land": land, "n": n, "from": 10 + set_off * fps, "to": 10 + minf(long, halt) * fps}
