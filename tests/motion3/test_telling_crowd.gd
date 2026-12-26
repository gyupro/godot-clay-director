extends "res://tests/motion3/test_telling_talk.gd"
## motion3/telling.gd over many people, as somebody sees it who looks at a street or a party: most who wait do little with their hands and a few cannot keep them still, a hold lasts; whoever tells something uses the hands now and then and never in
## equal portions; the last one of a group is a person too; and everybody of a scene gets all this in one call (Telling.scene). (It is looked for in three frames a second: the plan is the same, and it costs next to nothing.)   License: AGPL-3.0-or-later.
const FEW := 3.0
const SOME := 8.0          # (of who tells something, to see when the hands are up)
const BOTHHANDS := ["takes", "clasp", "cross", "elbow", "cuff"]
const LINES := ["그러니까 내가 어제 말했잖아, 거기 가지 말라고.", "근데 문을 열어 보니까 아무도 없는 거야, 불도 다 꺼져 있고.", "그래서 한참 기다리다가 그냥 집으로 돌아왔어.", "내일은 꼭 같이 가자, 이번에는 늦지 말고.", "Well, I never told you that, and I am not going to.", "그 책은 도서관에 벌써 돌려줬어, 몰랐어?"]
func _initialize() -> void: tag = "[m3 telling crowd]"; _begin(); _waiters(); _tellers(); _groups(); _one_entry(); _end()

## So often does a hand of this person go somewhere in `long` seconds: into something and out of it again, two hands for two.
func _moves(t: Telling, long: float) -> int:
	var out := 0
	for q: Array in t.idles:
		if q[2] in ["says", "fingers", "swings"]: continue
		var one := 2 if q[2] in BOTHHANDS else 1; out += (one if q[0] > 0.0 else 0) + (one if q[1] < long else 0)
	return out

## Forty people who wait for twenty-five seconds, and sixteen who listen.
func _waiters() -> void:
	const LONG := 25.0; var n := int(LONG * FEW); var said := Speech.new(FEW); var t := 1.0; var i := 0
	while t < 21.0: said.say(LINES[i % 6], t, t + 3.1); t += 3.8; i += 1
	for who: String in ["wait", "listen"]:
		var per := []; var lens := []; var many := 40 if who == "wait" else 16; var sum := 0.0
		for q in many:
			var act := Act.new(sk, 1.70, n); act.stand(0, Vector2.ZERO, 0); var made := Written.body(sk, act, n, 5); var tell := Telling.new(sk, made.scale, hash("%s %d" % [who, q])); tell.run(made, n, {"act": act, "fps": FEW, "other": said if who == "listen" else null}); per.append(_moves(tell, LONG)); sum += per[-1]
			for x: Array in tell.idles: if x[2] in ["takes", "clasp", "cross", "elbow", "hip", "back"] and x[0] > 0.0: lens.append(minf(x[1], LONG) - x[0])
		per.sort(); lens.sort(); var none := per.filter(func(x: int) -> bool: return x < 2).size(); var mean := sum / many / LONG * 60.0
		over("%d people who %s: hands go somewhere now and then (times a minute each)" % [many, who], mean, 4.0); under("... and seldom", mean, 10.0); over("... many of them not at all, or once (%)", 100.0 * none / many, 25.0); over("... and some cannot keep them still (times a minute, the busiest tenth)", per[many * 9 / 10] / LONG * 60.0, 12.0)
		if lens.size() > 4: over("... what they do has no usual length (s between a short one and a long one)", lens[lens.size() * 9 / 10] - lens[lens.size() / 10], 6.0)

## Twelve who tell something for twenty seconds: which words get a hand, how long a hand is away from home, for how long it lies on its word, and which hand it is.
func _tellers() -> void:
	var r := RandomNumberGenerator.new(); r.seed = 77; var bare := 0; var all := 0; var spread := []; var stays := []; var same := 0; var strokes := 0; var most := 0.0
	for i in 12:
		var a := Speech.new(SOME); var t := 1.0; var q := 0; const LONG := 22.0; var n := int(LONG * SOME)
		while t < 18.0: var long := r.randf_range(2.6, 4.0); a.say(LINES[(i + q) % 6], t, t + long); t += long + r.randf_range(0.3, 1.2); q += 1
		var act := Act.new(sk, 1.70, n); act.stand(0, Vector2.ZERO, 0); var made := Written.body(sk, act, n, 5); var tell := Telling.new(sk, made.scale, hash("teller %d" % i)); tell.run(made, n, {"act": act, "fps": SOME, "speech": a})
		var lens := _ups(states(made, n), tell, n); var sides := {"l": 0, "r": 0}
		for g: Dictionary in tell.strokes:
			strokes += 1; sides[g.side] += 1; if g.home < LONG: stays.append(g.leaves - g.t)
		same += maxi(sides.l, sides.r)
		for p: Dictionary in a.phrases():
			if p.syllables < 3: continue
			all += 1; if not tell.strokes.any(func(g: Dictionary) -> bool: return absf(g.beat - p.beat) < 0.1): bare += 1
		lens.sort(); if lens.size() >= 3: spread.append(lens[-1] / lens[0])
		if lens.size(): most = maxf(most, lens[-1])
	spread.sort(); stays.sort()
	over("who tells something leaves many phrases without a hand (%% of %d)" % all, 100.0 * bare / all, 33.0); under("... but not nearly all of them", 100.0 * bare / all, 72.0)
	over("... a hand is up for longer and for shorter (the longest against the shortest time of one telling, the middle of them)", spread[spread.size() / 2], 3.0); over("... in one telling of four", spread[spread.size() * 3 / 4], 4.0); under("... and never too long (s)", most, 4.8)
	over("... lies on its word for longer and for shorter (s between a short and a long one)", stays[stays.size() * 9 / 10] - stays[stays.size() / 10], 0.6); under("... often only just (s, a quarter of them)", stays[stays.size() / 4], 0.30); over("... one hand does most of it (% of the words)", 100.0 * same / maxi(1, strokes), 65.0)

## How long a hand is up every time it is (s): 18 cm and more above where it hangs. Idle hands are left out.
func _ups(S: Array[Sk.State], tell: Telling, n: int) -> Array:
	var out := []
	for k: String in ["l", "r"]:
		var side := "Left" if k == "l" else "Right"; var run := 0; var hangs := 0.0
		var low := func(f: int) -> float: return (S[f].P[J[side + "Arm"]].y - S[f].P[J[side + "Hand"]].y) * tell.s
		for f in n: hangs = maxf(hangs, low.call(f))
		for f in n + 1:
			var up := false
			if f < n: up = low.call(f) < hangs - 0.18 and not tell.idles.any(func(q: Array) -> bool: return q[2] != "says" and (q[3] == k or q[2] in BOTHHANDS) and f / SOME > q[0] and f / SOME < q[1])
			if up: run += 1
			elif run > 0: out.append(run / SOME); run = 0
	return out

## Five in a row, six times: the one whose turn is last does as much as the one whose turn is first.
func _groups() -> void:
	const LONG := 25.0; var n := int(LONG * FEW); var per := [0.0, 0.0, 0.0, 0.0, 0.0]
	for i in 6:
		var who := {}
		for j in 5: var act := Act.new(sk, 1.60 + 0.06 * j, n); act.stand(0, Vector2(-1.8 + 0.9 * j, 0.0), 0); var id := "p%d" % j; who[id] = {"take": Written.body(sk, act, n, 7 * j + i), "act": act, "seed": hash("%s in %d" % [id, i])}
		var told: Dictionary = Telling.together(sk, who, n, {"fps": FEW})
		for j in 5: per[j] += told["p%d" % j].idles.size() / 6.0
	print("%s      five in a row, things each does in 25 s, by their place in the list: %s" % [tag, str(per)])
	over("the last two of five do as much as the first two (their share)", (per[3] + per[4]) / maxf(0.01, per[0] + per[1]), 0.55); over("... and the last one does something", per[4], 0.4)

## A scene in one call, with nothing but the takes: they are changed, once; who is not well written is passed over; who walks keeps the walk.
func _one_entry() -> void:
	var has := (Telling as GDScript).get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "scene"); ok("there is one call for a scene: Telling.scene", has)
	if not has: return
	const N := 192; var takes := {}
	for i in 3: var act := Act.new(sk, 1.60 + 0.1 * i, N); act.stand(0, Vector2(0.9 * i, 0), 0); takes["s%d" % i] = Written.body(sk, act, N, 5 + i)
	var goes := Act.new(sk, 1.70, N); goes.arrive(2, Vector2(3, 7), 3, 0, 6.5, 0.0); takes.goes = Written.body(sk, goes, N, 9); takes.bad = {"error": "nobody"}
	var was := {}
	for id: String in takes: if id != "bad": was[id] = takes[id].duplicate(true)
	var told: Dictionary = (Telling as GDScript).call("scene", sk, takes, N); var moved := 0
	for id: String in ["s0", "s1", "s2"]: if takes[id].quats != was[id].quats: moved += 1
	ok("everybody who stands has it, from the takes alone: %d of 3" % moved, moved == 3 and told.size() == 4)
	var A := states(was.goes, N); var B := states(takes.goes, N); var off := 0.0; var w: float = was.goes.scale
	for f in range(24, 120, 3): for j: String in ["LeftFoot", "RightFoot", "LeftHand", "RightHand", "Hips"]: off = maxf(off, A[f].P[J[j]].distance_to(B[f].P[J[j]]) * w)
	under("who walks through it is left to the walk (m)", off, 0.02)
	var once: PackedFloat32Array = takes.s0.quats.duplicate(); (Telling as GDScript).call("scene", sk, takes, N); ok("a second call changes nothing", takes.s0.quats == once)
