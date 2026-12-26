extends "res://tests/motion3/test_telling_talk.gd"
## motion3/telling.gd over a long wait, as somebody who looks on sees it: two people beside each other are not each other in a mirror; free hands do many things for as long as they like and never the same twice running; a foot is set anew
## now and then, everybody stands in a stance of their own, the feet are back before a walk, and who holds on to something keeps them. (What helps here is in test_telling_talk.gd.)   License: AGPL-3.0-or-later.
func _initialize() -> void: tag = "[m3 telling wait]"; _begin(); _waits(); _walks_off(); _end()

## Two people beside each other who say nothing for forty seconds.
func _waits() -> void:
	const N := 960; var who := {"a": _person(N, 1.70, 7), "b": _person(N, 1.62, 8, Vector2(0, 1.4))}; who.a.other = "b"; who.b.other = "a"; var told := _everybody(who, N); var A: Telling = told.a; var B: Telling = told.b; var near := INF; var same := INF; var begin := INF; var row := 0; var kinds := {}; var lens := []; var first := INF
	for x: float in A.shifts: for y: float in B.shifts: near = minf(near, absf(x - y))
	over("two who stand side by side never shift their weight together (s between them)", near, 1.7)
	for x: Array in A.idles: for y: Array in B.idles: begin = minf(begin, absf(x[0] - y[0])); if x[2] == y[2]: same = minf(same, maxf(x[0], y[0]) - minf(x[1], y[1]))
	over("... nor do their hands begin something together (s)", begin, 1.0); over("... or do the same thing one soon after the other (s)", same, 8.0)
	for t: Telling in [A, B]: for i in t.idles.size(): kinds[t.idles[i][2]] = 1; lens.append(t.idles[i][1] - t.idles[i][0]); if i > 0 and t.idles[i][2] == t.idles[i - 1][2]: row += 1
	lens.sort(); ok("free hands do more than one thing in forty seconds: %s" % str(kinds.keys()), kinds.size() >= 3); ok("... never the same twice running", row == 0); over("... and some last long (s)", lens[-1], 9.0); under("... and some do not (s)", lens[0], 5.5)
	for id: String in who:
		var S := states(who[id].take, N)
		for q: Array in told[id].idles:
			if not q[2] in ["takes", "clasp", "cuff"] or q[0] < 0.2 or (q[0] + 2.6) * 24.0 > N: continue
			var when := []
			for side: String in ["Left", "Right"]:
				var at := func(f: int) -> Vector3: return S[f].R[J.Spine2].transposed() * (S[f].P[J[side + "Hand"]] - S[f].P[J.Spine2])
				var a := int(q[0] * 24.0); var b := int((q[0] + 2.45) * 24.0); var all: float = (at.call(a) as Vector3).distance_to(at.call(b)); var f := a
				while f < b and (at.call(f) as Vector3).distance_to(at.call(b)) > 0.25 * all: f += 1
				when.append(f / 24.0)
			first = minf(first, absf(when[0] - when[1]))
	over("one hand is there before the other one takes it (s)", first, 0.20)
	var gaps := []; var far := []; var rise := []; var wide := []
	for id: String in who:
		var t: Telling = told[id]; var S := states(who[id].take, N); var s: float = who[id].take.scale; var steps: Array = t.get("steps") if t.get("steps") != null else []; wide.append((S[0].P[J.LeftFoot] - S[0].P[J.RightFoot]) * s)
		for i in steps.size():
			var foot: int = J["LeftFoot" if steps[i][2] == "l" else "RightFoot"]; var a := maxi(0, int(steps[i][0] * 24.0) - 1); var b := mini(N - 1, int(steps[i][1] * 24.0) + 1); far.append(Vector2(S[a].P[foot].x - S[b].P[foot].x, S[a].P[foot].z - S[b].P[foot].z).length() * s); var top := 0.0
			for f in range(a, b): top = maxf(top, (S[f].P[foot].y - maxf(S[a].P[foot].y, S[b].P[foot].y)) * s)
			rise.append(top); if i > 0: gaps.append(steps[i][0] - steps[i - 1][0])
	ok("both set a foot anew now and then: %d steps, %s s apart" % [far.size(), str(gaps.map(func(x: float) -> float: return snappedf(x, 0.1)))], far.size() >= 3 and far.size() <= 9 and gaps.size() > 0 and gaps.min() > 7.5 and gaps.max() < 27.0)
	if far.size(): far.sort(); rise.sort(); over("... a few centimetres (m)", far[0], 0.03); under("... and no more (m)", far[-1], 0.13); over("... and off the floor (m)", rise[0], 0.008)
	over("no two stand alike (m between their feet's places)", (wide[0] as Vector3).distance_to(wide[1]), 0.02)

## Who has stood and shuffled is back on the act's own places when it lets them walk; and nobody steps while a hand holds on to something.
func _walks_off() -> void:
	const N := 480; var act := Act.new(sk, 1.70, N); act.stand(0, Vector2.ZERO, 0); act.walk_to(400, Vector2(0.4, 2.4)); var made := Written.body(sk, act, N, 5); var o := made.duplicate(true); var t := Telling.new(sk, made.scale, 21); t.run(o, N, {"act": act}); var A := states(made, N); var S := states(o, N); var off := 0.0; var was := 0.0; var go := 0
	for f in range(1, N): if go == 0 and minf(A[f].P[J.LeftFoot].distance_to(A[0].P[J.LeftFoot]), 9.0) + A[f].P[J.RightFoot].distance_to(A[0].P[J.RightFoot]) > 0.01: go = f
	for foot: String in ["LeftFoot", "RightFoot"]:
		for f in range(go, N): off = maxf(off, S[f].P[J[foot]].distance_to(A[f].P[J[foot]]) * made.scale)
		for f in range(0, go): was = maxf(was, S[f].P[J[foot]].distance_to(A[f].P[J[foot]]) * made.scale)
	over("before a walk the feet had places of their own (m)", was, 0.02); under("... and are back when it begins at frame %d (mm)" % go, off * 1000.0, 1.5)
	var holds := Act.new(sk, 1.70, N); holds.stand(0, Vector2.ZERO, 0); holds.hand_at(6, 22, "l", "rail", Vector3(0.38, 1.0, 0.25)); var h := Written.body(sk, holds, N, 5); var th := Telling.new(sk, h.scale, 21); th.run(h, N, {"act": holds}); var steps: Variant = th.get("steps"); ok("who holds on to something keeps the feet", steps == null or (steps as Array).is_empty())
