extends RefCounted
## Room between the arms and the trunk. A forearm that a reading or a swing leads into the body (or so near that no cloth goes between the two) comes out of it: the whole arm turns at the shoulder,
## straight away from the trunk and by no more than is needed. The turn comes and goes over some frames, so nothing twitches, and an arm that has its room is not touched at all.   AGPL-3.0-or-later (not in CozyClay)
##   Room.run(sk, out, n, scale)                 out = {hips, quats, P} as in filmed.gd; returns the most either arm was turned, degrees
##   Room.gaps(sk, state, scale) -> [l, r]       how much air there is now (m of the picture; below 0 = inside)
## The hand has room from the legs in the same way: where it hangs or swings past a thigh it passes beside it, on the arm's own side, and does not go through.
## Not for somebody who sits with the hands on the lap: there the hand stays and the lap keeps it clear (hand_fit.gd).
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const ROOM := 0.025          # m: a shirt sleeve, a coat and its own sleeve
const MOST := 22.0           # degrees: who presses an arm to the body harder than that means it
const LEAD := 7              # frames over which the turn comes and goes
## Trunk of a dressed person at rest (the x-bot's rest pose, metres): bone, from, to, radius there and there.
const TRUNK := [["Hips", Vector3(0, 0.955, 0.005), Vector3(0, 1.04, 0.013), 0.156, 0.145], ["Spine1", Vector3(0, 1.10, 0.021), Vector3(0, 1.20, 0.027), 0.118, 0.106], ["Spine2", Vector3(0, 1.24, 0.024), Vector3(0, 1.31, 0.007), 0.110, 0.134]]
const FOREARM := [0.046, 0.034]
## Clothed legs (bone, its end, radius there and there) and the points of a hand with half its thickness, rig metres; CLOSE: what is left between the two.
const LEGS := [["UpLeg", "Leg", 0.092, 0.070], ["Leg", "Foot", 0.070, 0.058]]
const HAND := [["Hand", 0.026], ["HandIndex1", 0.014], ["HandMiddle1", 0.014], ["HandPinky1", 0.012], ["HandIndex4", 0.007], ["HandMiddle4", 0.007], ["HandPinky4", 0.006], ["HandThumb3", 0.009]]
const CLOSE := 0.004
const STEPS := 9

static func _nearest(p: Vector3, a: Vector3, b: Vector3) -> float:
	var v := b - a; return clampf((p - a).dot(v) / v.length_squared(), 0.0, 1.0)

## [air, the point of the arm, the way out] of one arm when it is turned at the shoulder by `turn`; with `room` a hand in a leg counts too, as an arm that lacks as much of its room as the hand has to go.
static func _worst(sk: Sk, st: Sk.State, side: String, turn: Basis, room := -1.0) -> Array:
	var sh := st.P[sk.index[side + "Arm"]]; var e := sh + turn * (st.P[sk.index[side + "ForeArm"]] - sh); var h := sh + turn * (st.P[sk.index[side + "Hand"]] - sh); var best := [INF, e, Vector3.ZERO]
	for c: Array in TRUNK:
		var b: int = sk.index[c[0]]; var R := st.R[b] * sk.rest_world_rot[b].transposed(); var a0: Vector3 = st.P[b] + R * (c[1] - sk.rest_world_pos[b]); var a1: Vector3 = st.P[b] + R * (c[2] - sk.rest_world_pos[b])
		for q in STEPS:
			var u := float(q) / (STEPS - 1); var p := e.lerp(h, u); var w := _nearest(p, a0, a1); var out := p - a0.lerp(a1, w); var d: float = out.length() - lerpf(c[3], c[4], w) - lerpf(FOREARM[0], FOREARM[1], u)
			if d < best[0]: best = [d, p, out.normalized()]
	if room < 0.0: return best
	var own := (st.R[sk.index.Hips] * sk.rest_world_rot[sk.index.Hips].transposed()).x.normalized() * (1.0 if side == "Left" else -1.0)
	for k: String in ["Left", "Right"]:
		for l: Array in LEGS:
			var a0 := st.P[sk.index[k + l[0]]]; var a1 := st.P[sk.index[k + l[1]]]; var along := (a1 - a0).normalized(); var upright := smoothstep(0.35, 0.7, -along.y)          # (a thigh that lies is a lap)
			if upright <= 0.0 or h.distance_to(a0.lerp(a1, _nearest(h, a0, a1))) > 0.32: continue
			var lat := (own - along * own.dot(along)).normalized()
			for q: Array in HAND:
				var p := sh + turn * (st.P[sk.index[side + q[0]]] - sh); var w := _nearest(p, a0, a1); var v := p - a0.lerp(a1, w); var r: float = lerpf(l[2], l[3], w) + q[1] + CLOSE; var far := v.length()
				if far >= r: continue
				var way := v / far if far > 0.001 else lat
				if k == side: way = (way + lat * (1.0 - 0.5 * way.dot(lat))).normalized()          # beside the own thigh, whether it hangs before or behind it; and never out between the legs
				var b := v.dot(way); var go := (sqrt(maxf(b * b - far * far + r * r, 0.0)) - b) * upright
				if room - go < best[0]: best = [room - go, p, way]
	return best

static func gaps(sk: Sk, st: Sk.State, scale := 1.0) -> Array: return ["Left", "Right"].map(func(side: String) -> float: return _worst(sk, st, side, Basis())[0] * scale)

## How deep each hand is in a leg now (m of the picture, 0 = beside it).
static func in_legs(sk: Sk, st: Sk.State, scale := 1.0) -> Array:
	return ["Left", "Right"].map(func(side: String) -> float:
		var deep := 0.0
		for k: String in ["Left", "Right"]:
			for l: Array in LEGS:
				var a0 := st.P[sk.index[k + l[0]]]; var a1 := st.P[sk.index[k + l[1]]]
				for q: Array in HAND: var p := st.P[sk.index[side + q[0]]]; var w := _nearest(p, a0, a1); deep = maxf(deep, lerpf(l[2], l[3], w) + q[1] - p.distance_to(a0.lerp(a1, w)))
		return deep * scale)

static func _basis(v: Vector3) -> Basis: return Basis(v.normalized(), v.length()) if v.length() > 1e-6 else Basis()

## The turn (axis times angle) that leaves `room` of air, on top of the turn `had`.
static func _needed(sk: Sk, st: Sk.State, side: String, had: Vector3, room: float) -> Vector3:
	var sh := st.P[sk.index[side + "Arm"]]; var now := had
	for k in 6:
		var w := _worst(sk, st, side, _basis(now), room); var lack: float = room - w[0]
		if lack < 0.0005: break
		var arm: Vector3 = w[1] - sh; var axis := arm.cross(w[2]); var lever := axis.length()          # what the point moves outwards for a turn about it
		if lever < 0.05: break
		var more := Quaternion(axis / lever, minf(lack / lever, 0.2)) * _basis(now).get_rotation_quaternion(); now = more.get_axis() * more.get_angle()
	return now.limit_length(deg_to_rad(MOST))

static func run(sk: Sk, out: Dictionary, n: int, scale := 1.0, room := ROOM) -> float:
	var S: Array[Sk.State] = []; var nj := sk.names.size(); var most := 0.0; var touched := false
	for i in n:
		var l: Array[Quaternion] = []
		for j in nj: var o := (i * nj + j) * 4; l.append(Quaternion(out.quats[o], out.quats[o + 1], out.quats[o + 2], out.quats[o + 3]).normalized())
		S.append(sk.fk(l, out.hips[i]))
	for side: String in ["Left", "Right"]:
		var turn := PackedVector3Array(); turn.resize(n)
		for go in 4:          # what is still lacking, spread over the frames about it, until nothing lacks
			var lack := PackedVector3Array(); var any := false
			for i in n:
				var d := _needed(sk, S[i], side, turn[i], room / scale) - turn[i]; lack.append(d)
				if d.length() > 0.002: any = true
			if not any: break
			var wide := PackedVector3Array()
			for i in n:
				var best := Vector3.ZERO
				for j in range(maxi(0, i - LEAD), mini(n, i + LEAD + 1)):
					var v := lack[j] * (1.0 - smoothstep(0.0, 1.0, absf(j - i) / (LEAD + 1.0)))
					if v.length() > best.length(): best = v
				wide.append(best)
			for i in n:
				var sum := Vector3.ZERO; var all := 0.0
				for j in range(i - 5, i + 6): var g := exp(-0.5 * ((j - i) / 2.2) ** 2); sum += wide[clampi(j, 0, n - 1)] * g; all += g          # (before the first and after the last frame it stays as it is there)
				turn[i] = (turn[i] + sum / all).limit_length(deg_to_rad(MOST))
		for i in n:
			if turn[i].length() < 1e-5: continue
			var a: int = sk.index[side + "Arm"]; sk.rotate_subtree(S[i], a, S[i].P[a], _basis(turn[i])); most = maxf(most, turn[i].length()); touched = true
	if not touched: return 0.0
	var P := PackedVector3Array(); var quats := PackedFloat32Array(); var root := PackedVector3Array()
	for st: Sk.State in S:
		var l := sk.to_local(st); root.append(l.hips); P.append_array(st.P)
		for q: Quaternion in l.quats: quats.append_array([q.x, q.y, q.z, q.w])
	out.P = P; out.quats = quats; out.hips = root
	return rad_to_deg(most)
