extends SceneTree
## motion3/telling.gd over a whole talk, as somebody who looks on sees it: the arm says something from the shoulder and not only from the elbow, every word in its own place; the hands go home when a line is over, are down while the
## other one has the word, and never stay up for long; a hand that turns back slows down or goes round; anger, sadness and joy show in the hands. (What people do who wait, their feet, and what has to be so before a walk:
## test_telling_wait.gd, which goes on from here; what one gesture and one stance has to keep to: test_telling.gd.)   License: AGPL-3.0-or-later.
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Act := preload("res://addons/godot_clay/motion3/act.gd")
const Written := preload("res://addons/godot_clay/motion3/written.gd")
const Speech := preload("res://addons/godot_clay/motion3/speech.gd")
const Telling := preload("res://addons/godot_clay/motion3/telling.gd")
var fails := 0; var sk: Sk; var J: Dictionary; var tag := "[m3 telling talk]"
var ratios := []; var places := []; var lifts := []; var longest := 0.0; var over_there := 0.0; var turns := []          # what every talk adds to

func _initialize() -> void: _begin(); _talking(); _end()
func _begin() -> void: sk = Sk.new(JSON.parse_string(FileAccess.get_file_as_string("res://addons/godot_clay/motion3/rigs/x-bot-tpose.json"))); J = sk.index
func _end() -> void: print("%s DONE fails=%d" % [tag, fails]); quit(1 if fails else 0)

func _talking() -> void:
	_talks(); _between_two_lines(); _moods()
	ratios.sort(); over("the upper arm goes with the forearm (degrees for each of its degrees, the middle of %d)" % ratios.size(), ratios[ratios.size() / 2], 0.45); over("... and in nearly every gesture", ratios[ratios.size() / 5], 0.25)
	var mid := Vector3.ZERO; var far := 0.0; var way := 0.0; var up := 0.0
	for p: Vector3 in places: mid += p / places.size()
	for p: Vector3 in places: far += p.distance_squared_to(mid) / places.size()
	for a: float in lifts: up += a / lifts.size()
	for a: float in lifts: way += (a - up) ** 2 / lifts.size()
	over("every word has its own place for the hand (m, how %d of them lie about their middle)" % places.size(), sqrt(far), 0.11); over("... and its own upper arm (deg about their middle)", sqrt(way), 4.0); over("... which is out from the body (deg from hanging, their middle)", up, 22.0)
	under("no hand stays up for long (s)", longest, 4.0); under("... or while only the other one speaks (s, a second after they begin)", over_there, 0.35)
	var slow := 0.0
	for x: float in turns: slow += x / turns.size()
	under("a hand that turns back slows down at the turn (its speed there against beside it, over %d turns)" % turns.size(), slow, 0.75)

## Everybody of a scene: in one call that lets them know of each other; a telling.gd without that has each for itself.
func _everybody(who: Dictionary, n: int) -> Dictionary:
	if Telling.new(sk, 1.0, 1).has_method("together"): return (Telling as GDScript).call("together", sk, who, n)
	var out := {}
	for id: String in who: var w: Dictionary = who[id]; var t := Telling.new(sk, w.take.scale, w.seed); t.run(w.take, n, {"speech": w.get("speech"), "other": who[w.other].get("speech") if w.has("other") else null, "act": w.act, "feel": w.get("feel", [])}); out[id] = t
	return out
func _person(n: int, tall: float, seed_: int, at := Vector2.ZERO) -> Dictionary: var act := Act.new(sk, tall, n); act.stand(0, at, 0); return {"take": Written.body(sk, act, n, seed_), "act": act, "seed": seed_}

## Two talks of twenty seconds: long lines one after the other, short answers, one who takes over.
func _talks() -> void:
	const N := 528
	for i in 2:
		var a := Speech.new(24.0); var b := Speech.new(24.0)
		for l: Array in [[a, 1.2, 4.4, "있잖아, 어제 집에 가는데 갑자기 비가 막 쏟아지는 거야."], [a, 4.8, 7.9, "그래서 막 뛰었는데, 저 앞에 어떤 고양이가 앉아 있더라고."], [a, 8.2, 11.4, "근데 걔가 나를 보더니, 도망도 안 가고 그냥 쳐다봐."], [b, 11.9, 12.6, "진짜로?"], [a, 12.9, 16.0, "응, 그래서 내가 우산을 씌워 줬거든, 정말이야."], [b, 16.4, 19.8, "그럼 우리 집으로 데려와, 우리 엄마는 고양이 좋아해."]]: l[0].say(l[3], l[1], l[2])
		var who := {"a": _person(N, 1.60, 40 + i), "b": _person(N, 1.78, 60 + i, Vector2(0, 1.4))}; who.a.speech = a; who.b.speech = b; who.a.other = "b"; who.b.other = "a"; var told := _everybody(who, N)
		for id: String in who: _looks_at(who[id].take, told[id], who[id].speech, b if id == "a" else a, N)

## Somebody says a line, the other one a short one, and then the first one goes on: while the other one speaks the first one's hands are down, though they come up again soon.
func _between_two_lines() -> void:
	const N := 240; var held := 0.0
	for i in 4:
		var a := Speech.new(24.0); var b := Speech.new(24.0); a.say("그럼 우리 집으로 데려와, 우리 엄마는 고양이 좋아해.", 1.0, 4.2); b.say("진짜? 정말 그래도 돼?", 4.7, 6.9); a.say("당연하지, 걱정하지 마.", 7.3, 9.4)
		var who := {"a": _person(N, 1.80, 20 + i), "b": _person(N, 1.58, 30 + i, Vector2(0, 1.4))}; who.a.speech = a; who.b.speech = b; who.a.other = "b"; who.b.other = "a"; var told := _everybody(who, N); var S := states(who.a.take, N)
		for k: String in ["l", "r"]:
			var side := "Left" if k == "l" else "Right"; var up := 0
			for f in range(roundi(5.6 * 24.0), roundi(6.5 * 24.0)):
				var u := S[f].P[J[side + "ForeArm"]] - S[f].P[J[side + "Arm"]]; var w := S[f].P[J[side + "Hand"]] - S[f].P[J[side + "ForeArm"]]
				if u.angle_to(w) > deg_to_rad(50.0) and not told.a.idles.any(func(q: Array) -> bool: return q[2] != "says" and f / 24.0 > q[0] and f / 24.0 < q[1]): up += 1
			held = maxf(held, up / 24.0)
	under("nobody holds an arm out while the other one has the word between two lines of theirs (s, of 0.9)", held, 0.25)

## What a talk adds to the lists: windows of a second in which a hand goes somewhere, places on the words, how long a forearm is up, turns.
func _looks_at(o: Dictionary, tell: Telling, own: Speech, other: Speech, n: int) -> void:
	var S := states(o, n); var s: float = o.scale
	for k: String in ["l", "r"]:
		var side := "Left" if k == "l" else "Right"; var sg := 1.0 if k == "l" else -1.0; var H := PackedVector3Array(); var U := PackedVector3Array(); var F := PackedVector3Array(); var run := 0
		for f in n:
			var c := (S[f].R[J.Spine2] * sk.rest_world_rot[J.Spine2].transposed()).orthonormalized().transposed(); H.append(c * (S[f].P[J[side + "Hand"]] - S[f].P[J.Spine2]) * s * Vector3(sg, 1, 1)); U.append((c * (S[f].P[J[side + "ForeArm"]] - S[f].P[J[side + "Arm"]])).normalized()); F.append((c * (S[f].P[J[side + "Hand"]] - S[f].P[J[side + "ForeArm"]])).normalized())
		var idle := func(f: int) -> bool: return tell.idles.any(func(q: Array) -> bool: return q[2] != "says" and (q[3] == k or q[2] in ["takes", "clasp", "cross", "elbow", "cuff"]) and f / 24.0 > q[0] and f / 24.0 < q[1])
		for f in range(0, n - 24, 4): if H[f].distance_to(H[f + 24]) > 0.12 and not idle.call(f + 12): ratios.append(rad_to_deg(U[f].angle_to(U[f + 24])) / maxf(1.0, rad_to_deg(F[f].angle_to(F[f + 24]))))
		for g: Dictionary in tell.strokes: if g.side == k and g.t * 24.0 < n - 2: var f := roundi(g.t * 24.0); places.append(H[f]); lifts.append(rad_to_deg(U[f].angle_to(Vector3.DOWN)))
		var there := 0
		for f in n:
			var up: bool = U[f].angle_to(F[f]) > deg_to_rad(50.0) and not idle.call(f); run = run + 1 if up else 0; longest = maxf(longest, run / 24.0)
			var t := f / 24.0; there = there + 1 if up and other.speaks(t) and other.speaks(t - 1.0) and not own.speaks(t) and not own.speaks(t + 1.2) else 0; over_there = maxf(over_there, there / 24.0)
		var f := 4
		while f < n - 5:
			var v := func(g: int) -> Vector3: return (H[g + 1] - H[g]) * 24.0
			var b: Vector3 = (v.call(f - 3) + v.call(f - 2) + v.call(f - 1)) / 3.0; var c: Vector3 = (v.call(f + 1) + v.call(f + 2) + v.call(f + 3)) / 3.0
			if minf(b.length(), c.length()) < 0.18 or b.angle_to(c) < deg_to_rad(100.0): f += 1; continue
			var least := INF
			for g in range(f - 2, f + 3): least = minf(least, (v.call(g) as Vector3).length())
			turns.append(least / minf(b.length(), c.length())); f += 8

## The same lines said by the same person who feels nothing much, who is angry, who is sad, who is glad.
func _moods() -> void:
	const N := 276; var got := {}; const FEEL := {"calm": [], "angry": [["anger", 0.9, 0.6, 10.0]], "sad": [["sadness", 0.9, 0.6, 10.0]], "glad": [["smile", 0.95, 0.6, 10.0]]}
	for q in 2:
		for m: String in FEEL:
			var a := Speech.new(24.0); a.say("그러니까 내가 어제 말했잖아, 거기 정말 가지 말라고.", 1.2, 4.2); a.say("근데 왜 또 갔어, 내 말이 그렇게 우스워?", 4.6, 7.4); a.say("한 번만 더 그러면, 나 진짜 너랑 말 안 할 거야.", 7.9, 10.9)
			var p := _person(N, 1.68, 80 + q); p.speech = a; p.feel = FEEL[m]; var tell: Telling = _everybody({"a": p}, N).a; var S := states(p.take, N); var s: float = p.take.scale; var x: Dictionary = got.get_or_add(m, {"fast": 0.0, "goes": 0.0, "turn": 0.0, "hold": 0.0, "n": 0, "high": 0.0, "both": 0}); if q == 0 or m == "calm": _looks_at(p.take, tell, a, Speech.new(24.0), N)
			for side: String in ["LeftHand", "RightHand"]:
				var top := 0.0
				for f in range(25, N): var v := (S[f].P[J[side]] - S[f].P[J.Spine2] - S[f - 1].P[J[side]] + S[f - 1].P[J.Spine2]).length() * s; top = maxf(top, v * 24.0); x.goes += v * 0.5
				x.fast = maxf(x.fast, top)
			for f in range(30, N - 24, 2): for g in range(f + 12, f + 49, 6): if g < N: x.turn = maxf(x.turn, rad_to_deg(S[f].R[J.Spine2].orthonormalized().get_rotation_quaternion().angle_to(S[g].R[J.Spine2].orthonormalized().get_rotation_quaternion())))
			for g: Dictionary in tell.strokes: x.hold += g.leaves - g.t; x.n += 1; x.high += S[mini(N - 1, roundi(g.t * 24.0))].P[J["LeftHand" if g.side == "l" else "RightHand"]].y * s / 1.68; x.both += 1 if g.kind in ["both", "frame", "shrug"] else 0
	for m: String in got: var x: Dictionary = got[m]; x.hold /= maxf(1.0, x.n); x.high /= maxf(1.0, x.n); print(tag + "      %s: fastest hand %.2f m/s, hands go %.1f m, chest %.1f deg in 2 s, %d words with a hand (%d with both), each held %.2f s, hand at %.2f of the height" % [m, x.fast, x.goes, x.turn, x.n, x.both, x.hold, x.high])
	var calm: Dictionary = got.calm
	over("who is angry has quicker hands than the same one calm", got.angry.fast / calm.fast, 1.12); over("... they go further", got.angry.goes / calm.goes, 1.15); under("... and are held for less", got.angry.hold / calm.hold, 0.85); over("... with more of the trunk behind them", got.angry.turn / calm.turn, 1.2)
	under("who is sad has slower hands", got.sad.fast / calm.fast, 0.85); under("... that go less", got.sad.goes / calm.goes, 0.75); under("... and fewer words with a hand", float(got.sad.n) / calm.n, 0.8); under("... and those lower", got.sad.high / calm.high, 0.98)
	over("who is glad uses both hands more than who is sad", got.glad.both - got.sad.both, 1.0)

func ok(what: String, good: bool) -> void:
	if not good: fails += 1
	print("%s %s %s" % [tag, "ok  " if good else "FAIL", what])
func under(what: String, v: float, most: float) -> void: ok("%s: %.3f, at most %.3f" % [what, v, most], v <= most)
func over(what: String, v: float, least: float) -> void: ok("%s: %.3f, at least %.3f" % [what, v, least], v >= least)
func states(o: Dictionary, n: int) -> Array[Sk.State]:
	var S: Array[Sk.State] = []; var nj := sk.names.size()
	for f in n:
		var l: Array[Quaternion] = []
		for j in nj: var k := (f * nj + j) * 4; l.append(Quaternion(o.quats[k], o.quats[k + 1], o.quats[k + 2], o.quats[k + 3]).normalized())
		S.append(sk.fk(l, o.hips[f]))
	return S
