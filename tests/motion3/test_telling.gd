extends SceneTree
## motion3/telling.gd on two written people who talk (no sound, no footage): the trunk and head move with the words, the hands' strokes fall on the stressed syllables, nothing jumps, feet stay, wrists and arms stay
## a person's, a held hand and a walking person are left alone, the listener is not in step, the same input gives the same movement. A gesture does not stop and go, a held hand does not freeze, who only stands
## shifts the weight, breathes and never does it together with the other one. A hand comes up in a bow and not round a corner, every gesture has its own times, a shrug has shoulders, free hands do something now and then.
## What a whole talk looks like (the upper arm, hands that go home, two people beside each other, moods, small steps) is in test_telling_talk.gd.   License: AGPL-3.0-or-later.
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Act := preload("res://addons/godot_clay/motion3/act.gd")
const Written := preload("res://addons/godot_clay/motion3/written.gd")
const Speech := preload("res://addons/godot_clay/motion3/speech.gd")
const Telling := preload("res://addons/godot_clay/motion3/telling.gd")
const Posture := preload("res://addons/godot_clay/motion3/posture.gd")
const Obs := preload("res://addons/godot_clay/motion3/qa/wrist_obs.gd")
const Room := preload("res://addons/godot_clay/motion3/room.gd")
const N := 288
var fails := 0; var sk: Sk; var J: Dictionary

func _initialize() -> void:
	sk = Sk.new(JSON.parse_string(FileAccess.get_file_as_string("res://addons/godot_clay/motion3/rigs/x-bot-tpose.json"))); J = sk.index
	var me := Speech.new(24.0); me.say("그러니까 내가 어제 말했잖아, 거기 정말 가지 말라고.", 1.5, 4.2); me.say("아니 진짜로, 우산을 안 가져왔다니까!", 5.0, 7.4)
	var you := Speech.new(24.0); you.say("어 안녕, 그냥 비 오는 거 보고 있었어.", 8.3, 10.8)
	var act := Act.new(sk, 1.70, N); act.stand(0, Vector2.ZERO, 0)
	var made := Written.body(sk, act, N, 5); ok("the body is written", made.error == "")
	var opts := {"speech": me, "other": you, "act": act}
	var one := made.duplicate(true); var t := Telling.new(sk, made.scale, 11); t.run(one, N, opts); var again := made.duplicate(true); Telling.new(sk, made.scale, 11).run(again, N, opts)
	ok("the same input, the same movement", one.quats == again.quats and one.P == again.P)
	var two := made.duplicate(true); Telling.new(sk, made.scale, 12).run(two, N, opts); ok("another person moves otherwise", one.quats != two.quats)
	var off := made.duplicate(true); Telling.new(sk, made.scale, 11).run(off, N, {"speech": me, "amount": 0.0}); ok("amount 0 leaves the take as it is", off.quats == made.quats)
	var A := states(made); var B := states(one); var s: float = made.scale
	over("speaking, the chest turns (deg)", spread(B, J.Spine2, 30, 180), 4.0); under("... and no more than a person who talks (deg)", spread(B, J.Spine2, 30, 180), 12.0)
	over("speaking, the head moves (deg)", spread(B, J.Head, 30, 180), 5.0); under("... but does not nod like a toy (deg)", spread(B, J.Head, 30, 180), 18.0)
	over("... more than without this layer (deg)", spread(B, J.Spine2, 30, 180) - spread(A, J.Spine2, 30, 180), 2.0)
	ok("some hands speak: %d strokes" % t.strokes.size(), t.strokes.size() >= 2)
	var late := 0.0
	for g: Dictionary in t.strokes:
		var h: int = J["LeftHand" if g.side == "l" else "RightHand"]; var peak := 0.0; var pf := 0
		for f in range(int(g.beat * 24.0) - 7, int(g.beat * 24.0) + 3):
			var v := B[f].P[h].distance_to(B[f - 1].P[h]); if v > peak: peak = v; pf = f
		var end := pf
		while end < N - 1 and B[end + 1].P[h].distance_to(B[end].P[h]) > 0.3 * peak: end += 1
		late = maxf(late, absf(end / 24.0 - g.beat))
	under("a stroke ends on its syllable (s)", late, 0.1)
	var jump := 0.0; var turn := 0.0; var slide := 0.0; var wrist := 0.0; var air := 0.0
	for f in range(1, N):
		for j in sk.names.size(): jump = maxf(jump, B[f].P[j].distance_to(B[f - 1].P[j]) * s)
		for j: String in ["Spine", "Spine2", "Neck", "Head", "LeftShoulder", "LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftHand", "RightHand"]: turn = maxf(turn, rad_to_deg(local(B[f], J[j]).angle_to(local(B[f - 1], J[j]))))
		for k: String in ["l", "r"]: var need := Obs.shown_need(sk, B[f], k); wrist = maxf(wrist, maxf(absf(need.flex) - 45.0, maxf(absf(need.dev) - 25.0, absf(need.twist) - 85.0)))
		var g := Room.gaps(sk, B[f], s); air = maxf(air, -minf(g[0], g[1]))
	slide = _slides(B, t.steps, s)
	under("no joint jumps (m a frame)", jump, 0.09); under("no joint snaps round (deg a frame)", turn, 17.0); under("the feet stay (mm)", slide * 1000.0, 1.5)
	under("wrists past a gesture's ease (deg)", wrist, 1.0); under("no arm in the trunk (mm)", air * 1000.0, 5.0)
	ok("the arms read as a person's", Posture.check(sk, one.P, sk.names.size()).is_empty())
	# a hand the act holds stays where it is
	var holds := Act.new(sk, 1.70, N); holds.stand(0, Vector2.ZERO, 0); holds.hand_at_body(10, 26, "r", "hold", Vector3(-0.15, 0.25, 0.32))
	var held := Written.body(sk, holds, N, 5); var told := held.duplicate(true); var th := Telling.new(sk, held.scale, 11); th.run(told, N, {"speech": me, "act": holds})
	ok("a held hand says nothing", th.strokes.all(func(g: Dictionary) -> bool: return g.side == "l"))
	var C := states(held); var D := states(told); var moved := 0.0
	for f in range(30, N): var a: Vector3 = C[f].R[J.Spine2].transposed() * (C[f].P[J.RightHand] - C[f].P[J.Spine2]); var b: Vector3 = D[f].R[J.Spine2].transposed() * (D[f].P[J.RightHand] - D[f].P[J.Spine2]); moved = maxf(moved, a.distance_to(b) * s)
	under("... and stays with the chest that holds it (m)", moved, 0.04)
	# who walks is left to the walk
	var goes := Act.new(sk, 1.70, N); goes.arrive(2, Vector2(0, 3), 0, 0, 3.0, 0.6); var walk := Written.body(sk, goes, N, 5); var talked := walk.duplicate(true); var tw := Telling.new(sk, walk.scale, 11); tw.run(talked, N, {"speech": me})
	var E := states(walk); var F := states(talked); var arms := 0.0
	for f in range(30, 70): arms = maxf(arms, E[f].P[J.RightHand].distance_to(F[f].P[J.RightHand]) * s)
	under("walking, the hand is as it was (m)", arms, 0.02)
	# the listener: moves, a little, and not in step
	var ear := made.duplicate(true); Telling.new(sk, made.scale, 23).run(ear, N, {"other": me}); var G := states(ear)
	over("the listener is not frozen (head, deg)", spread(G, J.Head, 30, 180), 3.0); under("... and calmer than who speaks (chest, deg)", spread(G, J.Spine2, 30, 180), spread(B, J.Spine2, 30, 180))
	var x := []; var y := []
	for f in range(36, 180): x.append(B[f].R[J.Head].get_rotation_quaternion().angle_to(B[f - 3].R[J.Head].get_rotation_quaternion())); y.append(G[f].R[J.Head].get_rotation_quaternion().angle_to(G[f - 3].R[J.Head].get_rotation_quaternion()))
	under("... never in step with who speaks (how alike, 1 = the same)", alike(x, y), 0.5)
	# what is felt shows in the body of somebody who says nothing
	var felt := made.duplicate(true); Telling.new(sk, made.scale, 11).run(felt, N, {"feel": [["surprise", 1.0, 3.0, 1.0], ["sadness", 1.0, 7.0, 2.0]]}); var H := states(felt)
	over("surprise lifts the shoulders (mm)", (H[84].P[J.LeftArm].y - A[84].P[J.LeftArm].y) * s * 1000.0, 5.0); over("sadness lets them sink (mm)", (A[204].P[J.LeftArm].y - H[204].P[J.LeftArm].y) * s * 1000.0, 5.0)
	_hand_speeds(one, t.strokes, "talking"); _offers(made); _two_hands(made); _stands(); _never_both(); _holds_on(); _many(made, act); _idle_hands(made, act); _comes_up(made)
	under("a shrug is not kept up (s from the word until the hands leave)", _shrugs(made, me), 0.75)
	print("[m3 telling] DONE fails=%d" % fails); quit(1 if fails else 0)

## A hand that says something: its speed against the chest runs on; it is not thrown, stopped and thrown again with every syllable.
func _speed(S: Array[Sk.State], j: int, s: float) -> PackedFloat64Array:
	var out := PackedFloat64Array([0.0]); var at := func(f: int) -> Vector3: return S[f].P[j] - S[f].P[J.Spine2]
	for f in range(1, S.size()): out.append((at.call(f) as Vector3).distance_to(at.call(f - 1)) * s * 24.0)
	return out
func _hand_speeds(o: Dictionary, strokes: Array, who: String) -> void:
	var S := states(o); var leap := 0.0; var most := 0; var fast := 0.0
	for hand: String in ["LeftHand", "RightHand"]:
		var v := _speed(S, J[hand], o.scale)
		for f in range(1, S.size()): leap = maxf(leap, absf(v[f] - v[f - 1])); fast = maxf(fast, v[f])
		for g: Dictionary in strokes:
			if (g.side == "l") != (hand == "LeftHand"): continue
			var a := maxi(1, int((g.beat - 1.45) * 24.0)); var b := mini(S.size(), int((g.beat + 1.6) * 24.0)); var goes := 0; var on := false
			for f in range(a, b):
				if not on and v[f] > 0.20: on = true; goes += 1
				elif on and v[f] < 0.10: on = false
			most = maxi(most, goes)
	under("%s, a hand's speed never leaps (m/s from one frame to the next)" % who, leap, 0.32); under("... and it does not stop and go: starts in one gesture", most, 4); under("... nor is it thrown (m/s)", fast, 1.05)

## A hand held out for a while: it never freezes, and it goes home slowly.
func _offers(made: Dictionary) -> void:
	var o := made.duplicate(true); var t := Telling.new(sk, made.scale, 11); t.run(o, N, {"must": [{"at": 4.0, "kind": "offer", "side": "r", "hold": 1.5}]}); ok("the offer is made", t.strokes.size() == 1)
	var v := _speed(states(o), J.RightHand, made.scale); var least := INF; var home := 0.0
	for f in range(int(4.45 * 24), int(5.5 * 24) - 8):
		var mean := 0.0
		for q in 8: mean += v[f + q] / 8.0
		least = minf(least, mean)
	for f in range(int(5.4 * 24), int(8.5 * 24)): home = maxf(home, v[f])
	over("a hand held out drifts and breathes (cm/s in its stillest third of a second)", least * 100.0, 0.5); under("... and leaves slowly (m/s)", home, 0.75); _hand_speeds(o, t.strokes, "offering")

## The longest any shrug lasts among sixty people who say the same.
func _shrugs(made: Dictionary, me: Speech) -> float:
	var most := 0.0; var S := states(made); var hang := {"l": [], "r": []}; var still := PackedFloat64Array()
	for f in N: still.append(1.0); hang.l.append(0.0); hang.r.append(0.0)
	for i in 60:
		var t: Variant = Telling.new(sk, made.scale, i); var gest := {"l": {"pose": [], "w": [], "curl": [], "beat": [], "takes": [], "puts": []}, "r": {"pose": [], "w": [], "curl": [], "beat": [], "takes": [], "puts": []}}
		t._hands(S, N, still, hang, me, {}, gest, {"bend_l": [], "bend_r": []}, {"up_l": [], "up_r": [], "head_x": []}, {"up_l": [], "up_r": [], "turn": [], "head_x": [], "head_z": []})
		for g: Dictionary in t.strokes: if g.kind == "shrug": most = maxf(most, g.leaves - g.beat)
	return most if most > 0.0 else INF

## Both hands at once are not each other in a mirror, and they open: neither claws nor boards.
func _two_hands(made: Dictionary) -> void:
	var o := made.duplicate(true); var t := Telling.new(sk, made.scale, 11); t.run(o, N, {"must": [{"at": 4.0, "kind": "shrug", "side": "r", "hold": 0.5}]}); var S := states(o); var A := states(made); var apart := 0.0; var fingers := 0.0; var curl := 0.0; var was := 0.0
	var way := func(f: int, side: String, flip: float) -> Vector3: var c := S[f].R[J.Spine2] * sk.rest_world_rot[J.Spine2].transposed(); var d := c.transposed() * (S[f].P[J[side + "Hand"]] - S[f].P[J[side + "ForeArm"]]).normalized(); return Vector3(d.x * flip, d.y, d.z)
	for f in range(92, 112): apart = maxf(apart, rad_to_deg((way.call(f, "Left", 1.0) as Vector3).angle_to(way.call(f, "Right", -1.0))))
	for q: String in ["Index", "Middle", "Ring", "Pinky"]: var l := _bent(S[100], "Left", q); var r := _bent(S[100], "Right", q); fingers = maxf(fingers, absf(l - r)); curl += (l + r) / 8.0; was += (_bent(A[100], "Left", q) + _bent(A[100], "Right", q)) / 8.0
	over("both hands at once are not a mirror (forearms, deg)", apart, 8.0); over("... nor are their fingers (deg)", fingers, 5.0); under("a hand that gives opens (bend of the fingers against hanging)", curl / was, 0.75); over("... and is no board", curl / was, 0.2)
func _bent(st: Sk.State, side: String, finger: String) -> float:
	var out := 0.0
	for i in [1, 2, 3]: var j := sk.at("%sHand%s%d" % [side, finger, i]); var p := sk.parent[j]; var bind := (sk.rest_world_rot[p].transposed() * sk.rest_world_rot[j]).orthonormalized().get_rotation_quaternion(); out += rad_to_deg(bind.angle_to(local(st, j)))
	return out

## Somebody who only stands there for forty seconds: weight from leg to leg, breath, no stillness, nothing that comes round again, feet where they are.
func _stands() -> void:
	var n := 960; var act := Act.new(sk, 1.70, n); act.stand(0, Vector2.ZERO, 0); var made := Written.body(sk, act, n, 5); var o := made.duplicate(true); var t := Telling.new(sk, made.scale, 7); t.run(o, n, {"act": act}); var s: float = made.scale; var S := states(o, n)
	var side := []; var ahead := []; var knee := []; var hip := []; var sh := []; var quiet := 0; var slide := 0.0; var jerk := 0.0; var high := []; var last := Vector3.ZERO
	for f in n:
		var st := S[f]; var mid := (st.P[J.LeftFoot] + st.P[J.RightFoot]) * 0.5; side.append((st.P[J.Hips].x - mid.x) * s); ahead.append((st.P[J.Hips].z - mid.z) * s); knee.append(_knee(st, "Right") - _knee(st, "Left")); hip.append(st.P[J.LeftUpLeg].y - st.P[J.RightUpLeg].y); sh.append(st.P[J.LeftArm].y - st.P[J.RightArm].y); high.append(st.P[J.LeftArm].y + st.P[J.RightArm].y - 2.0 * st.P[J.Spine2].y)
		if f == 0: continue
		var v := (st.P[J.Spine2] - S[f - 1].P[J.Spine2]) * s * 24.0; if v.length() < 0.004: quiet += 1
		if f > 1: jerk = maxf(jerk, (v - last).length())
		last = v
	slide = _slides(S, t.steps, s)
	over("standing, the hips go from leg to leg (m)", side.max() - side.min(), 0.035); under("... and no further (m)", side.max() - side.min(), 0.095); over("... and sway over the ankles (m)", ahead.max() - ahead.min(), 0.015); under("... not like a boat (m)", ahead.max() - ahead.min(), 0.06)
	var gaps := []; var on := 0; var from := 0; var middle: float = (side.max() + side.min()) * 0.5
	for f in n:
		var now := 1 if side[f] - middle > 0.008 else -1 if side[f] - middle < -0.008 else on
		if now == on: continue
		if on != 0: gaps.append((f - from) / 24.0)
		from = f; on = now
	ok("... every few seconds, not by the clock: %s s" % str(gaps.map(func(x: float) -> float: return snappedf(x, 0.1))), gaps.size() >= 3 and gaps.max() <= 20.0 and gaps.max() - gaps.min() > 1.0)
	over("the knee of the free leg eases (how much it goes with the weight)", alike(side, knee), 0.6); under("the shoulders tilt against the hips", alike(hip, sh), -0.3)
	under("the chest stands still (% of the time)", 100.0 * quiet / n, 12.0); under("... but never twitches (m/s from frame to frame)", jerk, 0.02); under("the feet stay (mm)", slide * 1000.0, 1.5); over("the breath lifts the shoulders (mm)", (high.max() - high.min()) * 500.0 * s, 4.0)
	var again := 0.0
	for lag in range(72, 480, 6): again = maxf(again, alike(side.slice(0, n - lag), side.slice(lag)) * alike(ahead.slice(0, n - lag), ahead.slice(lag)))
	under("nothing comes round again (how alike any later stretch is)", again, 0.6); under("nor are the arms posts: they hang otherwise after a while", -spread_way(S, J.LeftArm, J.LeftHand), -3.0)
## The furthest any foot goes (m) between two of its own small steps: it stands where it stands.
func _slides(S: Array[Sk.State], steps: Array, s: float) -> float:
	var far := 0.0
	for k: String in ["l", "r"]:
		var at: Variant = null; var foot: int = J["LeftFoot" if k == "l" else "RightFoot"]
		for f in S.size():
			if steps.any(func(q: Array) -> bool: return q[2] == k and f / 24.0 > q[0] - 0.02 and f / 24.0 < q[1] + 0.02): at = null; continue
			if at == null: at = S[f].P[foot]
			far = maxf(far, (at as Vector3).distance_to(S[f].P[foot]) * s)
	return far
func _knee(st: Sk.State, k: String) -> float: return 180.0 - rad_to_deg((st.P[J[k + "UpLeg"]] - st.P[J[k + "Leg"]]).angle_to(st.P[J[k + "Foot"]] - st.P[J[k + "Leg"]]))
func spread_way(S: Array[Sk.State], a: int, b: int) -> float:
	var most := 0.0; var way := func(f: int) -> Vector3: return S[f].P[b] - S[f].P[a]
	for f in range(0, S.size(), 24): for g in range(f + 24, S.size(), 24): most = maxf(most, rad_to_deg((way.call(f) as Vector3).angle_to(way.call(g))))
	return most

## Two who talk to each other never shift their weight at the same time, whatever they say, and each of them does it often enough.
func _never_both() -> void:
	var near := INF; var longest := 0.0; var shortest := INF; var r := RandomNumberGenerator.new(); r.seed = 5
	for i in 30:
		var a := Speech.new(24.0); var b := Speech.new(24.0); var t := r.randf_range(0.5, 3.0)
		for q in 8: var long := r.randf_range(0.9, 3.0); (a if q % 2 == 0 else b).say("그러니까 내가 말했잖아", t, t + long); t += long + r.randf_range(0.3, 2.5)
		var A := Telling.new(sk, 1.0, 3 * i)._moments(a, b, t, []); var B := Telling.new(sk, 1.0, 3 * i + 1)._moments(b, a, t, [])
		for x: float in A: for y: float in B: near = minf(near, absf(x - y))
		for l: Array in [A, B]: for q in range(1, l.size()): longest = maxf(longest, l[q] - l[q - 1]); shortest = minf(shortest, l[q] - l[q - 1])
	over("two people never shift their weight together (s between them)", near, 1.5); over("nobody does it all the time (s)", shortest, 4.0); under("... or never (s)", longest, 17.0)
	var alone := Telling.new(sk, 1.0, 1)._moments(null, null, 40.0, []); var by := Telling.new(sk, 1.0, 1)._moments(null, null, 40.0, alone); near = INF
	for x: float in alone: for y: float in by: near = minf(near, absf(x - y))
	over("who is told of others keeps clear of them (s)", near, 1.5)

## A hand on something that does not move with the body stays on it, however the body stands.
func _holds_on() -> void:
	var act := Act.new(sk, 1.70, N); act.stand(0, Vector2.ZERO, 0); act.hand_at(6, 22, "l", "rail", Vector3(0.38, 1.0, 0.25)); var made := Written.body(sk, act, N, 5); var o := made.duplicate(true); Telling.new(sk, made.scale, 11).run(o, N, {"act": act}); var A := states(made); var S := states(o); var off := 0.0; var hips := 0.0
	for f in range(30, N): off = maxf(off, S[f].P[J.LeftHand].distance_to(A[f].P[J.LeftHand]) * made.scale); hips = maxf(hips, S[f].P[J.Hips].distance_to(A[f].P[J.Hips]) * made.scale)
	under("a hand on a rail stays on it (mm)", off * 1000.0, 3.0); over("... while the body moves (mm)", hips * 1000.0, 15.0)

## Ten people say long lines: how every hand comes up, holds and goes, what the shoulders do, how the hand rolls, and how long nothing happens.
func _many(made: Dictionary, act: Act) -> void:
	const LINES := ["그러니까 내가 어제 말했잖아, 거기 가지 말라고.", "정말? 나 우산 있는데, 같이 갈래?", "아니 진짜로 그런 게 아니라니까, 내 말 좀 들어 봐.", "어 안녕, 그냥 비 오는 거 보고 있었어.", "그 책은 도서관에 돌려줬어, 근데 왜 자꾸 물어봐?"]
	var r := RandomNumberGenerator.new(); r.seed = 4; var s: float = made.scale; var dips := []; var bends := []; var ups := []; var stays := []; var held := INF; var least_up := INF; var roll := 0.0; var who := ""; var bare := 0; var longs := 0; var fast := 0.0; var leap := 0.0
	for i in 10:
		var a := Speech.new(24.0); var b := Speech.new(24.0); var t := r.randf_range(1.3, 2.4); a.say(LINES[i % 5], t, t + r.randf_range(2.4, 3.4)); b.say(LINES[(i + 2) % 5], 5.9, 7.2); a.say(LINES[(i + 3) % 5], 7.7, 7.7 + r.randf_range(2.4, 3.2))
		var must := [{"at": 5.2, "kind": "shrug"}] if i % 3 == 0 else [{"at": 5.0, "kind": "open", "hold": 1.0}] if i % 3 == 1 else []
		var o := made.duplicate(true); var tell := Telling.new(sk, s, 100 + i); tell.run(o, N, {"speech": a, "other": b, "act": act, "must": must}); var S := states(o); var V := {"l": _ways(S, J.LeftHand, s), "r": _ways(S, J.RightHand, s)}; var strike := {"l": PackedByteArray(), "r": PackedByteArray()}
		for k: String in strike: strike[k].resize(N)
		for g: Dictionary in tell.strokes:
			var at := roundi(g.t * 24.0); var v: PackedVector3Array = V[g.side]; var fresh := not tell.idles.any(func(q: Array) -> bool: return q[3] == g.side and absf(q[1] - g.from) < 0.03)
			for f in range(maxi(0, at - 16), mini(N, at + 6)): for k: String in strike: strike[k][f] = 1
			if at > N - 4: continue
			if fresh: ups.append(g.t - g.from); stays.append(g.leaves - g.t)
			if fresh and g.kind != "beat": var x := _corner(v, maxi(1, int(g.from * 24.0)), at); dips.append(x[0]); bends.append(x[1]); if x[1] > 50.0 or x[0] < 0.6: who += " #%d %s %s f%d-%d: %.0f deg at f%d, %.2f" % [i, g.kind, g.side, int(g.from * 24.0), at, x[1], x[2], x[0]]
			if g.leaves - g.t > 0.55 and g.leaves * 24.0 < N: for f in range(at + 5, int(g.leaves * 24.0) - 5): held = minf(held, (v[f].length() + v[f + 1].length() + v[f + 2].length() + v[f + 3].length() + v[f + 4].length() + v[f + 5].length()) / 6.0)
			if g.kind == "shrug":
				var high := func(f: int) -> float: return (S[f].P[J.LeftArm].y + S[f].P[J.RightArm].y) * 0.5 - S[f].P[J.Spine2].y
				var before := 0.0; var top := -INF; var f0 := maxi(0, at - 34)
				for f in range(f0, f0 + 12): before += high.call(f) / 12.0
				for f in range(at - 8, mini(N, at + 8)): top = maxf(top, high.call(f))
				least_up = minf(least_up, (top - before) * s)
		for l: Array in a.lines:          # a line of two phrases whose first one has a hand: is some hand up in the second of them?
			var ph := a.phrases().filter(func(p: Dictionary) -> bool: return p.from > l[0] - 0.1 and p.to < l[1] + 0.1 and p.syllables > 2)
			if ph.size() < 2 or not tell.strokes.any(func(g: Dictionary) -> bool: return absf(g.beat - ph[0].beat) < 0.05): continue
			longs += 1; var at := int(ph[-1].beat * 24.0); if at < N and minf(_drop(S[at], "Left"), _drop(S[at], "Right")) > 0.42 / s: bare += 1
		for k: String in ["l", "r"]:
			var side := "Left" if k == "l" else "Right"; var was := 0.0; var last := 0.0
			for f in range(1, N):
				var now := rad_to_deg(_palm_way(S[f], side).angle_to(_palm_way(S[f - 1], side)))
				if f > 1 and strike[k][f] == 0: roll = maxf(roll, absf(now - was))
				was = now; var w: float = V[k][f].length(); fast = maxf(fast, w); if f > 1: leap = maxf(leap, absf(w - last))
				last = w
	if who != "": print("[m3 telling]      ways with a bend:", who)
	dips.sort(); bends.sort(); ups.sort(); stays.sort()
	ok("ten people make %d gestures that begin at rest" % ups.size(), ups.size() >= 16)
	over("a hand does not stop before its stroke: least speed against the hump beside it, the worst", dips[0], 0.40); over("... and in most", dips[dips.size() / 4], 0.50)
	under("nor does it go round a corner: turn of its way in 4 frames (deg), the worst", bends[-1], 65.0); under("... and most", bends[bends.size() * 3 / 4], 50.0)
	over("no two gestures have the same time: coming up, a slow one against a quick one", ups[ups.size() * 9 / 10] / ups[ups.size() / 10], 1.4); over("... and the slowest against the quickest", ups[-1] / ups[0], 1.7); over("... holding (s between short and long)", stays[stays.size() * 9 / 10] - stays[stays.size() / 10], 0.3)
	over("a hand that is held up never freezes (cm/s in its stillest quarter of a second)", held * 100.0, 2.0); over("a shrug lifts the shoulders (m)", least_up, 0.025)
	under("the hand rolls evenly: change of its turning outside a stroke (deg a frame)", roll, 3.0); under("nobody throws a hand (m/s)", fast, 1.05); under("... nor does its speed leap (m/s a frame)", leap, 0.30)
	ok("a longer line often goes on with a hand up in its second phrase, and not always: %d of %d without" % [bare, longs], longs >= 4 and bare < longs)

## The way of a hand against the chest, m/s for every frame.
func _ways(S: Array[Sk.State], j: int, s: float) -> PackedVector3Array:
	var out := PackedVector3Array([Vector3.ZERO])
	for f in range(1, S.size()): out.append((S[f].P[j] - S[f].P[J.Spine2] - S[f - 1].P[j] + S[f - 1].P[J.Spine2]) * s * 24.0)
	return out
## Between leaving its rest (frame a) and the end of the stroke (b): [the least speed between two humps against the smaller of them, the most its way turns within four frames].
func _corner(v: PackedVector3Array, a: int, b: int) -> Array:
	var peak := maxi(a + 2, b - 8); var dip := 1.0; var turn := 0.0; var top := a; var where := 0
	for f in range(peak, mini(v.size(), b + 2)): if v[f].length() > v[peak].length(): peak = f
	for f in range(a, mini(a + 6, peak - 6)): if v[f].length() < v[top].length(): top = f          # (what the hanging arm was still doing when it left)
	a = top
	for c in range(a + 2, peak):
		var l := 0.0; var r := 0.0
		for f in range(a, c): l = maxf(l, v[f].length())
		for f in range(c, peak + 1): r = maxf(r, v[f].length())
		if l > 0.12: dip = minf(dip, v[c].length() / minf(l, r))
	for f in range(a, peak - 6): if v[f].length() > v[top].length(): top = f
	for f in range(maxi(a, top - 2), mini(peak, v.size() - 5)): if v[f].length() > 0.08 and v[f + 4].length() > 0.08 and rad_to_deg(v[f].angle_to(v[f + 4])) > turn: turn = rad_to_deg(v[f].angle_to(v[f + 4])); where = f + 2
	return [dip, turn, where]
func _drop(st: Sk.State, side: String) -> float: return st.P[J[side + "Arm"]].y - st.P[J[side + "Hand"]].y
func _palm_way(st: Sk.State, side: String) -> Vector3: var h := st.P[J[side + "Hand"]]; return (st.P[J[side + "HandIndex1"]] - h).cross(st.P[J[side + "HandPinky1"]] - h).normalized()
## The furthest that any of these go within n frames from f (m).
func _goes(S: Array[Sk.State], f: int, n: int, s: float, which: Array) -> float:
	var most := 0.0
	for j: String in which:
		var box := AABB(S[f].P[J[j]], Vector3.ZERO)
		for g in range(f + 1, f + n): box = box.expand(S[g].P[J[j]])
		most = maxf(most, box.size.length() * s)
	return most

## Free hands of who only stands: something small every now and then, never both people at once; and a wrist that is taken is really held, from outside.
func _idle_hands(made: Dictionary, act: Act) -> void:
	var s: float = made.scale; var far := 0.0; var into := INF; var belly := 0.0; var seen := 0; var kinds := {}; var quiet := []; var first := []; var haste := 0.0; var wrong := []; var kick := 0.0; var past := INF; var long_held := 0
	for i in 16:
		var o := made.duplicate(true); var tell := Telling.new(sk, s, 300 + i); tell.run(o, N, {"act": act}); var S := states(o)
		for f in range(0, N - 71, 12): quiet.append(_goes(S, f, 72, s, ["Hips", "Spine2", "LeftHand", "RightHand"]))
		first.append(_goes(S, 0, 72, s, ["Hips", "Spine2"])); wrong.append_array(Posture.check(sk, o.P, sk.names.size()))
		for hand: String in ["LeftHand", "RightHand"]: for v: float in _speed(S, J[hand], s): haste = maxf(haste, v)
		for e: String in ["LeftForeArm", "RightForeArm"]: var v := _speed(S, J[e], s); for f in range(1, v.size()): kick = maxf(kick, absf(v[f] - v[f - 1]))
		for q: Array in tell.idles:
			kinds[q[2]] = kinds.get(q[2], 0) + 1
			if not q[2] in ["takes", "clasp", "cuff"]: continue
			var h := "Left" if q[3] == "l" else "Right"; var k := "Right" if h == "Left" else "Left"; seen += 1
			for f in range(maxi(0, int(q[0] * 24.0)), mini(N, int((q[1] + 0.3) * 24.0))): past = minf(past, _apart(S[f]) * s)
			for f in range(maxi(0, int((q[0] + 2.45) * 24.0)), mini(N, int((q[1] - 1.7) * 24.0))):
				long_held += 1
				var at := S[f].P[J[k + "Hand"]]; var ax := S[f].P[J[k + "ForeArm"]] - at; var palm := (S[f].P[J[h + "Hand"]] + S[f].P[J[h + "HandMiddle1"]]) * 0.5; var u := clampf((palm - at).dot(ax) / ax.length_squared(), 0.0, 1.0); var d := palm.distance_to(at + ax * u) * s; far = maxf(far, d); into = minf(into, d); var g := Room.gaps(sk, S[f], s); belly = maxf(belly, -minf(g[0], g[1]))
	ok("free hands of sixteen people do many things, and take a wrist or a sleeve: %s" % str(kinds), kinds.size() >= 6 and seen >= 3 and kinds.values().max() <= 8)
	ok("... with arms that read as a person's %s" % str(wrong).left(160), wrong.is_empty()); quiet.sort(); first.sort(); over("no 3 seconds in which hips, chest and hands all stay where they are (m; filmed people: 17 %% of all are under 0.04, 5 %% under 0.02)" % [], quiet[0], 0.02); over("... and trunk and hips are on their way when the film begins (first 3 s, m), the stillest", first[0], 0.015); over("... and in most", first[first.size() / 2], 0.03)
	under("... and nobody does it in haste (m/s)", haste, 0.85); under("... nor with an elbow that starts at once (m/s from one frame to the next)", kick, 0.08)
	under("a wrist that is taken is held (m from the middle of the palm to the arm)", far, 0.075); over("... and not run through (m)", into, 0.035); over("... for a while (frames each)", float(long_held) / maxi(1, seen), 20.0); over("... and on the way there and back the two hands pass each other, not through (m between their middles)", past, 0.016); under("... nor do the arms lie in the body (mm)", belly * 1000.0, 5.0)

## Somebody of the scene comes up from one side: the body turns to them.
func _comes_up(made: Dictionary) -> void:
	var s: float = made.scale; var turned := []
	for side: float in [1.0, -1.0]:
		var hips := PackedVector3Array()
		for f in N: hips.append(Vector3(0.9 * side, 1.0, 1.4 + 3.0 * maxf(0.0, 1.0 - f / 72.0)) / s)
		var o := made.duplicate(true); Telling.new(sk, s, 11).run(o, N, {"others": [{"hips": hips, "scale": s}]}); var c := states(o)[100].R[J.Spine2] * sk.rest_world_rot[J.Spine2].transposed(); turned.append(rad_to_deg(atan2(c.z.x, c.z.z)))
	over("who is met turns to them (deg between somebody from the left and from the right)", turned[0] - turned[1], 10.0)

## How near two hands come to each other: the least way between the lines through their palms and fingers (rig m).
func _apart(st: Sk.State) -> float:
	var l := []; var least := INF
	for side: String in ["Left", "Right"]:
		l.append([])
		for f: String in ["Index", "Middle", "Ring", "Pinky"]: for x: Array in [["", f + "1"], [f + "1", f + "2"], [f + "2", f + "3"]]: l[-1].append([st.P[J[side + "Hand" + x[0]]], st.P[J[side + "Hand" + x[1]]]])
	for a: Array in l[0]:
		for b: Array in l[1]: var c := Geometry3D.get_closest_points_between_segments(a[0], a[1], b[0], b[1]); least = minf(least, c[0].distance_to(c[1]))
	return least

func ok(what: String, good: bool) -> void:
	if not good: fails += 1
	print("[m3 telling] %s %s" % ["ok  " if good else "FAIL", what])
func under(what: String, v: float, most: float) -> void: ok("%s: %.3f, at most %.3f" % [what, v, most], v <= most)
func over(what: String, v: float, least: float) -> void: ok("%s: %.3f, at least %.3f" % [what, v, least], v >= least)
func states(o: Dictionary, n := N) -> Array[Sk.State]:
	var S: Array[Sk.State] = []; var nj := sk.names.size()
	for f in n:
		var l: Array[Quaternion] = []
		for j in nj: var k := (f * nj + j) * 4; l.append(Quaternion(o.quats[k], o.quats[k + 1], o.quats[k + 2], o.quats[k + 3]).normalized())
		S.append(sk.fk(l, o.hips[f]))
	return S
func local(st: Sk.State, j: int) -> Quaternion: return (st.R[sk.parent[j]].transposed() * st.R[j]).orthonormalized().get_rotation_quaternion()
## The largest turn of a joint between any two frames from a to b.
func spread(S: Array[Sk.State], j: int, a: int, b: int) -> float:
	var most := 0.0
	for f in range(a, b, 3): for g in range(f + 3, b, 3): most = maxf(most, rad_to_deg(S[f].R[j].orthonormalized().get_rotation_quaternion().angle_to(S[g].R[j].orthonormalized().get_rotation_quaternion())))
	return most
func alike(x: Array, y: Array) -> float:
	var mx := 0.0; var my := 0.0; var xy := 0.0; var xx := 0.0; var yy := 0.0
	for i in x.size(): mx += x[i] / x.size(); my += y[i] / x.size()
	for i in x.size(): xy += (x[i] - mx) * (y[i] - my); xx += (x[i] - mx) ** 2; yy += (y[i] - my) ** 2
	return xy / sqrt(maxf(xx * yy, 1e-12))
