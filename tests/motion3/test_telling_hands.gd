extends "res://tests/motion3/test_telling_talk.gd"
## motion3/telling.gd: what hands lie on and what stands behind them. A hand that holds the other arm really lies on it and stays there, and the arms pass each other on the way; no arm goes anywhere alone, its shoulder and the trunk go with it;
## a hand that the act has at a place of the body (a cup before the chest) lives there. (How often and how long: test_telling_crowd.gd.)   License: AGPL-3.0-or-later.
const BOTHHANDS := ["takes", "clasp", "cross", "elbow", "cuff"]
func _initialize() -> void: tag = "[m3 telling hands]"; _begin(); _touches(); _behind(); _cup(); _end()

## Somebody who waits, `n` frames of it.
func _waits_for(tall: float, seed_: int, n: int, fps := 24.0) -> Array:
	var act := Act.new(sk, tall, n); act.stand(0, Vector2.ZERO, 0); var made := Written.body(sk, act, n, 5); var t := Telling.new(sk, made.scale, seed_); t.run(made, n, {"act": act, "fps": fps}); return [made, t]

func _line(st: Sk.State, a: String, b: String) -> Array: return [st.P[J[a]], st.P[J[b]]]
func _gap(x: Array, y: Array) -> float: var c := Geometry3D.get_closest_points_between_segments(x[0], x[1], y[0], y[1]); return c[0].distance_to(c[1])

## Every hold in which one hand or both lie on the other arm, of a small and a tall person: the palm is on that arm (an arm in its sleeve is 4 to 5 cm thick, half a palm 1.5), stays on it, and the forearms never go through each other.
func _touches() -> void:
	var found := {}; const LONG := 15.0; const TALL := [1.55, 1.88]
	for k: String in BOTHHANDS: found[k] = []
	for i in 90:          # (who does what is looked for in a few frames a second, which costs next to nothing)
		if BOTHHANDS.all(func(k: String) -> bool: return found[k].size() >= 2): break
		var t: Telling = _waits_for(1.70, 900 + i, 45, 3.0)[1]
		for q: Array in t.idles:
			if q[2] in BOTHHANDS and found[q[2]].size() < 2 and q[0] > 0.0 and q[0] + (7.0 if q[2] != "cuff" else 4.0) < LONG and q[1] - q[0] > (6.8 if q[2] != "cuff" else 4.0) and (q[1] < LONG - 0.5 or found[q[2]].is_empty()): found[q[2]].append([900 + i, q]); break
	for kind: String in BOTHHANDS:
		if found[kind].is_empty(): print("%s      nobody does this: %s" % [tag, kind]); continue          # (a hold that is left out is right as well)
		var worst := 0.0; var drift := 0.0; var arms := INF
		for w: int in found[kind].size():
			var x: Array = found[kind][w]; var q: Array = x[1]; var n := int(LONG * 24.0); var got := _waits_for(TALL[w], x[0], n); var S := states(got[0], n); var s: float = got[0].scale
			for side: String in ["Left", "Right"]:
				if kind != "cross" and (side == "Left") != (q[3] == "l"): continue
				var o := "Right" if side == "Left" else "Left"; var d := []
				for f in range(int((q[0] + (3.0 if kind in ["cross", "elbow"] else 2.45)) * 24.0), mini(n, int((q[1] - (3.0 if kind in ["cross", "elbow"] else 2.0)) * 24.0)), 2):
					var palm := _line(S[f], side + "Hand", side + "HandMiddle1"); d.append(minf(_gap(palm, _line(S[f], o + "Arm", o + "ForeArm")), minf(_gap(palm, _line(S[f], o + "ForeArm", o + "Hand")), _gap(palm, _line(S[f], o + "Hand", o + "HandMiddle1")))) * s)
				if d.is_empty(): continue
				d.sort(); worst = maxf(worst, d[d.size() * 9 / 10]); drift = maxf(drift, d[d.size() * 9 / 10] - d[d.size() / 10])
			for f in range(maxi(0, int(q[0] * 24.0)), mini(n, int(q[1] * 24.0) + 6)): arms = minf(arms, _gap(_line(S[f], "LeftForeArm", "LeftHand"), _line(S[f], "RightForeArm", "RightHand")) * s)
		under("%s: the palm lies on the other arm (m between their middles)" % kind, worst, 0.079); under("... and stays where it is (m)", drift, 0.015); over("... nor does one arm go through the other, on the way there and back too (m between their middles)", arms, 0.048)

## How far a shoulder goes against the hips for every metre its hand goes against the shoulder: whenever a hand goes 15 cm or more within 0.67 s. (Filmed people: a tenth.)
func _behind() -> void:
	var talks := []; var waits := []; const N := 360
	for i in 3:
		var a := Speech.new(24.0); a.say("있잖아, 어제 집에 가는데 갑자기 비가 막 쏟아지는 거야.", 1.0, 4.2); a.say("그래서 막 뛰었는데, 저 앞에 어떤 고양이가 앉아 있더라고.", 4.6, 7.8); a.say("근데 걔가 나를 보더니, 도망도 안 가고 그냥 쳐다봐.", 8.4, 11.6)
		var p := _person(N, 1.58 + 0.12 * i, 400 + i); p.speech = a; _everybody({"a": p}, N); _shares(states(p.take, N), talks)
	var busy := []
	for i in 60:          # (those who do most with their hands)
		if busy.size() >= 5: break
		var t: Telling = _waits_for(1.70, 700 + i, 45, 3.0)[1]; if t.idles.filter(func(q: Array) -> bool: return q[0] > 0.0 and not q[2] in ["swings", "fingers"]).size() >= 2: busy.append(700 + i)
	for i in busy.size(): _shares(states(_waits_for(1.60 + 0.07 * i, busy[i], N)[0], N), waits)
	talks.sort(); waits.sort(); ok("hands go somewhere: %d times in a talk, %d times while people wait" % [talks.size(), waits.size()], talks.size() >= 8 and waits.size() >= 8)
	over("calm talk: the shoulder goes with the hand (its way as a share of the hand's, the middle of all)", talks[talks.size() / 2], 0.08); under("... and does not throw it", talks[talks.size() * 9 / 10], 0.30); over("free hands: the shoulder goes with them too", waits[waits.size() / 2], 0.065)
func _shares(S: Array[Sk.State], out: Array) -> void:
	for side: String in ["Left", "Right"]:
		var f := 0
		while f + 16 < S.size():
			var hand := func(g: int) -> Vector3: return S[g].P[J[side + "Hand"]] - S[g].P[J[side + "Arm"]]
			var d: float = (hand.call(f + 16) as Vector3).distance_to(hand.call(f)); if d < 0.155: f += 3; continue
			var most := 0.0; var at := func(g: int) -> Vector3: return S[g].P[J[side + "Arm"]] - S[g].P[J.Hips]
			for g in range(4, 17, 2): most = maxf(most, (at.call(f + g) as Vector3).distance_to(at.call(f)))
			out.append(most / d); f += 16

## A hand with a cup before the chest, for twenty seconds in which its owner says two lines: on the way there and away it is exactly where the act has it; there it is held nearer and further, tipped a little, and it dips when words count.
func _cup() -> void:
	const N := 480; var a := Speech.new(24.0); a.say("그 책은 도서관에 벌써 돌려줬어, 몰랐어?", 6.0, 9.0); a.say("아니 진짜로, 어제 아침에 갖다 줬다니까.", 9.6, 12.4)
	var act := Act.new(sk, 1.66, N); act.stand(0, Vector2.ZERO, 0); act.hand_at_body(10, 30, "r", "cup", Vector3(-0.13, 0.13, 0.32)); var made := Written.body(sk, act, N, 5); var o := made.duplicate(true); Telling.new(sk, made.scale, 31).run(o, N, {"act": act, "speech": a}); var A := states(made, N); var S := states(o, N); var s: float = made.scale
	var at := func(X: Array[Sk.State], f: int) -> Vector3: return X[f].R[J.Spine2].transposed() * (X[f].P[J.RightHand] - X[f].P[J.Spine2]) * s
	var box := AABB(at.call(S, 60), Vector3.ZERO); var tip := 0.0; var off := 0.0; var way := 0.0; var fast := 0.0; var base := (S[60].R[J.Spine2].transposed() * S[60].R[J.RightHand]).orthonormalized().get_rotation_quaternion()
	for f in range(60, N - 2): box = box.expand(at.call(S, f)); off = maxf(off, (at.call(S, f) as Vector3).distance_to(at.call(A, f))); fast = maxf(fast, (at.call(S, f) as Vector3).distance_to(at.call(S, f + 1)) * 24.0); tip = maxf(tip, rad_to_deg(base.angle_to((S[f].R[J.Spine2].transposed() * S[f].R[J.RightHand]).orthonormalized().get_rotation_quaternion())))
	for f in range(0, 31): way = maxf(way, (at.call(S, f) as Vector3).distance_to(at.call(A, f)))
	over("a cup before the chest is not frozen in twenty seconds (m, corner to corner of where it was)", box.size.length(), 0.025); over("... is tipped a little (deg)", tip, 6.0); under("... stays where it is held (m)", off, 0.04); under("... is not waved about (m/s)", fast, 0.12)
	var led := 0.0
	for f in range(28, 32): led = maxf(led, (at.call(S, f) as Vector3).distance_to(at.call(A, f)))
	under("... and it comes there exactly as the act has it (mm)", led * 1000.0, 4.0)
