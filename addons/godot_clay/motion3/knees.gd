extends RefCounted
## How fast a walker's knee straightens and gives. A leg that is a hair too long for its step goes from bent to straight in one frame and gives way in the next; the swing of a real one straightens over a quarter
## of a second and the knee yields softly under the weight. Here no knee straightens or yields faster than it can: where a foot stands the hips come down for it (a centimetre is a lot of knee when the leg is nearly
## straight), where it is in the air the foot comes a little less far, and goes round the corners of its way. Knees only get more bent, never straighter; feet that stand stay where they are.   AGPL-3.0-or-later (not in CozyClay)
## Before that the hips come up (Knees.tall): the keys of a written body carry them two to six centimetres lower than its legs reach, so its people stand, go and stop with bent knees, as if they crouched. People stand and
## land on a leg that is nearly straight, give by some fifteen degrees and go over a nearly straight leg again. The hips now go as high as the legs allow, on a way a body can take. Who sits, kneels or squats stays down.
##   Knees.tall(sk, out, n, scale, led)       led(frame, "l" or "r"): how far a hand is held where it is, 0 to 1 (act.gd); returns the most the hips came up (m of the picture)
##   Knees.run(sk, out, n, scale, parts)      out = {hips, quats, P} as in filmed.gd; parts: [[first, end), ...] frames to look at, all when empty; returns the most the hips came down (m of the picture)
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Life := preload("res://addons/godot_clay/motion3/life.gd")
const STRAIGHTEN := 15.0     # degrees a frame at 24 a second: a knee on its way to the next step
const YIELD := 6.0           # ... that takes the weight
const SOFT := 0.35           # the last of the straightening goes this much slower than the first
const MOST := 0.035          # m: further down the hips do not go
const ROUND := 4             # how often a foot in the air is led between its neighbours
const FPS := 24.0
const STRAIGHT := 8.0        # degrees a leg keeps when it reaches furthest
const SWINGS := 0.0030       # m a frame, a frame at 24 a second: how sharply the hips turn upwards again after a step (1.7 m/s2)
const DOWN := [0.085, 0.14]  # m: who is that much lower than the legs reach means it (first: still raised, second: left alone)

static func tall(sk: Sk, out: Dictionary, n: int, scale := 1.0, led := Callable(), fps := FPS) -> float:
	if n < 8: return 0.0
	var J: Dictionary = sk.index; var nj := sk.names.size(); var S: Array[Sk.State] = []; var quick := fps / FPS; var most := 0.0; var room := PackedFloat64Array(); var top := PackedFloat64Array()
	for i in n:
		var l: Array[Quaternion] = []
		for j in nj: var o := (i * nj + j) * 4; l.append(Quaternion(out.quats[o], out.quats[o + 1], out.quats[o + 2], out.quats[o + 3]).normalized())
		S.append(sk.fk(l, out.hips[i])); var least := INF          # how much higher the hips could be, by the leg that is stretched most
		for side: String in ["Left", "Right"]:
			var a := S[i].P[J[side + "UpLeg"]]; var b := S[i].P[J[side + "Leg"]]; var c := S[i].P[J[side + "Foot"]]; var far := _far(a.distance_to(b), b.distance_to(c), STRAIGHT); var flat := Vector2(a.x - c.x, a.z - c.z).length()
			least = minf(least, sqrt(maxf(far * far - flat * flat, 0.0)) + c.y - a.y)
		room.append(least); top.append(out.hips[i].y + least)
	var under := []; var r := int(12 * quick)
	for i in n:
		var v := INF
		for k in range(maxi(0, i - r), mini(n, i + r + 1)): v = minf(v, top[k] + SWINGS / scale / (quick * quick) * (k - i) * (k - i))
		under.append(v)
	var way := Life._soft(under, 1.3 * quick); var wish := []
	for i in n: wish.append(maxf(0.0, minf(way[i], top[i]) - out.hips[i].y) * (1.0 - smoothstep(DOWN[0], DOWN[1], room[i] * scale)))
	var up := Life._soft(wish, 0.9 * quick)
	for i in n:
		var by := minf(up[i], maxf(0.0, room[i]))
		if by < 1e-5: continue
		var st := S[i]; var feet := [st.P[J.LeftFoot], st.R[J.LeftFoot], st.P[J.RightFoot], st.R[J.RightFoot]]; most = maxf(most, by * scale); var hands := [st.P[J.LeftHand], st.R[J.LeftHand], st.P[J.RightHand], st.R[J.RightHand]]
		for j in nj: st.P[j].y += by
		Life.reach(sk, st, J.LeftUpLeg, J.LeftLeg, J.LeftFoot, feet[0], feet[1]); Life.reach(sk, st, J.RightUpLeg, J.RightLeg, J.RightFoot, feet[2], feet[3])
		if led.is_valid():
			for q in 2:
				var w: float = led.call(i, "l" if q == 0 else "r"); var side: String = ["Left", "Right"][q]
				if w > 0.001: Life.reach(sk, st, J[side + "Arm"], J[side + "ForeArm"], J[side + "Hand"], st.P[J[side + "Hand"]].lerp(hands[q * 2], w), hands[q * 2 + 1])
	if most > 0.0: write(sk, out, S)
	return most

static func run(sk: Sk, out: Dictionary, n: int, scale := 1.0, parts := [], fps := FPS) -> float:
	if n < 4: return 0.0
	var J: Dictionary = sk.index; var nj := sk.names.size(); var S: Array[Sk.State] = []; var legs := []; var quick := fps / FPS
	for i in n:
		var l: Array[Quaternion] = []
		for j in nj: var o := (i * nj + j) * 4; l.append(Quaternion(out.quats[o], out.quats[o + 1], out.quats[o + 2], out.quats[o + 3]).normalized())
		S.append(sk.fk(l, out.hips[i]))
	for side: String in ["Left", "Right"]:
		var a: int = J[side + "UpLeg"]; var b: int = J[side + "Leg"]; var c: int = J[side + "Foot"]; var l1 := S[0].P[a].distance_to(S[0].P[b]); var l2 := S[0].P[b].distance_to(S[0].P[c]); var was := PackedFloat64Array(); var stands := PackedFloat64Array(); var flies := PackedFloat64Array()
		for i in n:
			was.append(rad_to_deg((S[i].P[b] - S[i].P[a]).angle_to(S[i].P[c] - S[i].P[b]))); var i0 := maxi(0, i - 1); var i1 := mini(n - 1, i + 1)
			var speed := minf(S[i].P[c].distance_to(S[i0].P[c]) if i > 0 else INF, S[i].P[c].distance_to(S[i1].P[c]) if i < n - 1 else INF) * scale * fps; stands.append(1.0 - smoothstep(0.7, 1.8, speed)); flies.append(smoothstep(0.35, 1.1, speed))
		var want := was.duplicate()
		for i in range(1, n): var w: float = want[i - 1]; want[i] = maxf(want[i], w - STRAIGHTEN / quick * lerpf(SOFT, 1.0, smoothstep(8.0, 40.0, w)))
		for i in range(n - 2, -1, -1): want[i] = maxf(want[i], want[i + 1] - YIELD / quick * (1.0 if stands[i + 1] > 0.5 else 4.0))
		legs.append({"a": a, "b": b, "c": c, "l1": l1, "l2": l2, "want": want, "was": was, "stands": stands, "flies": flies})
	var need := PackedFloat64Array(); need.resize(n); var inside := PackedByteArray(); inside.resize(n); inside.fill(1 if parts.is_empty() else 0)
	for p: Array in parts: for i in range(maxi(0, int(p[0])), mini(n, int(p[1]))): inside[i] = 1
	for leg: Dictionary in legs:
		leg.long = PackedFloat64Array()
		for i in n:
			var far := _far(leg.l1, leg.l2, leg.want[i] if inside[i] else leg.was[i]); leg.long.append(far); var way: Vector3 = S[i].P[leg.a] - S[i].P[leg.c]
			if inside[i]: need[i] = maxf(need[i], minf(MOST / scale, maxf(0.0, way.length() - far) / maxf(0.5, way.normalized().y)) * leg.stands[i])
	# a foot in the air goes round its corners: off the toes, over the middle, down to the heel
	for leg: Dictionary in legs:
		var at := PackedVector3Array()
		for i in n: at.append(S[i].P[leg.c])
		for turn in ROUND:
			var last := at.duplicate()
			for i in range(1, n - 1): if inside[i]: at[i] = last[i].lerp((last[i - 1] + last[i + 1]) * 0.5, 0.6 * leg.flies[i])
		leg.at = at
	# the hips go down and come up again over some frames
	var drop := PackedFloat64Array(); var most := 0.0; var wide := 2.5 * quick; var r := int(ceilf(wide * 3.0))
	for i in n:
		var d := 0.0
		for k in range(maxi(0, i - r), mini(n, i + r + 1)): d = maxf(d, need[k] * exp(-0.5 * (k - i) * (k - i) / (wide * wide)))
		drop.append(d)
	drop = Life._soft(Array(drop), 1.2 * quick)
	for i in n: most = maxf(most, drop[i] * scale)
	var moved := false
	for i in n:
		var st := S[i]; var feet := []; var turn := false
		for leg: Dictionary in legs: feet.append([leg.at[i], st.R[leg.c]]); turn = turn or (st.P[leg.a] - st.P[leg.c]).length() > leg.long[i] + 1e-5 or st.P[leg.c] != leg.at[i]
		if drop[i] < 1e-5 and not turn: continue
		moved = true
		for j in nj: st.P[j].y -= drop[i]
		for q in 2:
			var leg: Dictionary = legs[q]; var to: Vector3 = feet[q][0]; var way := to - st.P[leg.a]
			if way.length() > leg.long[i]: to = st.P[leg.a] + way.normalized() * lerpf(leg.long[i], way.length(), leg.stands[i])          # a foot that stands is not moved for a knee
			Life.reach(sk, st, leg.a, leg.b, leg.c, to, feet[q][1])
	if moved: write(sk, out, S)
	return most

## How far the ankle is from the hip joint with the knee bent by deg.
static func _far(l1: float, l2: float, deg: float) -> float: return sqrt(l1 * l1 + l2 * l2 + 2.0 * l1 * l2 * cos(deg_to_rad(deg)))

static func write(sk: Sk, out: Dictionary, S: Array[Sk.State]) -> void:
	var P := PackedVector3Array(); var quats := PackedFloat32Array(); var root := PackedVector3Array()
	for st: Sk.State in S:
		var l := sk.to_local(st); root.append(l.hips); P.append_array(st.P)
		for q: Quaternion in l.quats: quats.append_array([q.x, q.y, q.z, q.w])
	out.P = P; out.quats = quats; out.hips = root
