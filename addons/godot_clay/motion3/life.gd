extends RefCounted
## Life in the parts of a body that the footage does not show. A fit to what is seen leaves the rest as stiff as a post: hips that slide along under the neck, a spine that never bends,
## collar bones that never lift, arms that are part of the chest. This puts in what a standing or sitting body does, and leaves what was measured where it was: the chest, the head, a hand that is seen, the feet.
##   hips and spine   the chest sways, the hips follow with a part of it, the spine bends in between; the turn is shared the same way; the weight goes slowly from one leg to the other
##   breath           chest and collar bones rise and fall; who speaks breathes in where the mouth rests. Of somebody who was written, not filmed (opts say neither seat nor walk), it is as deep as people on a screen
##                    breathe, and no two breaths are the same
##   collar bones     take what the seen shoulders do beyond the chest
##   arms             that hang are pendulums of their own weight under a moving shoulder, the forearm after the upper arm; of somebody who walks they go with the other side's leg
## Everything is a function of the take and of `seed`: same input, same movement.   AGPL-3.0-or-later (not in CozyClay)
##   var life := Life.new(sk, scale, seed); life.run(out, n, Life.read(person, f0, n, scale), {"seat": false, "walk": false})
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const FPS := 24.0
const FOLLOW := 0.55         # how much of the chest's sway unseen hips take, standing
const FOLLOW_SEAT := 0.12    # ... on a seat
const LATE := 0.21       # rad of turning that the chest does before the hips come along
const LAG := 0.035           # m: more than this the hips of somebody who stands never stay behind
const TURN := 0.40           # how much of the chest's turn they take
const SHIFT := 0.007         # m: the weight's slow way from leg to leg
const BREATHS := 0.25        # a second
const RISE := [1.3, 5.0]     # deg a breath lifts the collar bones: of who was filmed, and of a written person, where it has to be seen
const HANG := 5.2            # the hanging arm's own pace (radians a second: a pendulum of 36 cm)
const LOOSE := 0.30          # its damping, 1 = none of it swings
var sk: Sk; var s: float; var a_: PackedFloat64Array = []; var amount := 1.0

func _init(skeleton: Sk, scale: float, seed_: int) -> void:
	sk = skeleton; s = scale; var r := RandomNumberGenerator.new(); r.seed = seed_
	for i in 32: a_.append(r.randf() * TAU)

## What the capture says about the frames f0 .. f0 + n: how surely hips and arms are seen (0 to 1), where the shoulders are (rig m), how far the mouth is open.
static func read(p: Dictionary, f0: int, n: int, scale: float) -> Dictionary:
	var sure := func(name: String, i: int) -> float: var v: Array = p.get("joints", {}).get(name, []); var c: Array = p.get("joint_conf", {}).get(name, []); return 0.0 if f0 + i >= v.size() or v[f0 + i] == null else (1.0 if f0 + i >= c.size() or c[f0 + i] == null else float(c[f0 + i]))
	var out := {"hips": [], "l": [], "r": [], "l_shoulder": [], "r_shoulder": [], "mouth": []}; var jaw: Array = p.get("face", {}).get("jawOpen", [])
	for i in n:
		out.hips.append(smoothstep(0.35, 0.7, minf(sure.call("l_hip", i), sure.call("r_hip", i)))); out.mouth.append(float(jaw[f0 + i]) if f0 + i < jaw.size() and jaw[f0 + i] != null else 0.0)
		for k: String in ["l", "r"]:
			out[k].append(maxf(smoothstep(0.12, 0.3, sure.call(k + "_wrist", i)), smoothstep(0.2, 0.5, sure.call(k + "_elbow", i))))
			var v: Array = p.get("joints", {}).get(k + "_shoulder", []); out[k + "_shoulder"].append(null if sure.call(k + "_shoulder", i) < 0.5 else Vector3(v[f0 + i][0], v[f0 + i][1], v[f0 + i][2]) / scale)
	return out

func run(out: Dictionary, n: int, seen: Dictionary, opts := {}) -> void:
	if n < 8 or amount <= 0.0: return
	var J: Dictionary = sk.index; var S: Array[Sk.State] = []; var nj := sk.names.size()
	for i in n:
		var l: Array[Quaternion] = []
		for j in nj: var o := (i * nj + j) * 4; l.append(Quaternion(out.quats[o], out.quats[o + 1], out.quats[o + 2], out.quats[o + 3]).normalized())
		S.append(sk.fk(l, out.hips[i]))
	var seat: bool = opts.get("seat", false); var walk: bool = opts.get("walk", false); var hips := _soft(seen.hips, 6.0); var arm := {"l": _soft(seen.l, 4.0), "r": _soft(seen.r, 4.0)}
	var feet := []; var hands := []; var was := []          # what stays: ankles, seen hands; and the arms' first directions
	for i in n:
		var st := S[i]; feet.append([st.P[J.LeftFoot], st.R[J.LeftFoot], st.P[J.RightFoot], st.R[J.RightFoot]]); hands.append([st.P[J.LeftHand], st.R[J.LeftHand], st.P[J.RightHand], st.R[J.RightHand]]); was.append([_held(st, J.LeftArm, J.LeftForeArm, J.LeftHand), _held(st, J.RightArm, J.RightForeArm, J.RightHand)])
	# hips and spine
	var at := []; var yaw := []; var turn := 0.0
	for i in n:
		var c := S[i].R[J.Spine2] * sk.rest_world_rot[J.Spine2].transposed(); var y := atan2(c.z.x, c.z.z); turn = y if i == 0 else turn + wrapf(y - turn, -PI, PI); yaw.append(turn); at.append(S[i].P[J.Hips])
	var mid := [_soft(at.map(func(v: Vector3) -> float: return v.x), 30.0), _soft(at.map(func(v: Vector3) -> float: return v.y), 30.0), _soft(at.map(func(v: Vector3) -> float: return v.z), 30.0)]; var ymid := _soft(yaw, 30.0)
	var deep := not (opts.has("seat") or opts.has("walk")); var breath := _breaths(n) if deep else _breath(seen.mouth, n); var chain: Array[int] = [J.Hips, J.Spine, J.Spine1, J.Spine2]
	if not walk:
		for i in n:
			var st := S[i]; var free: float = (1.0 - hips[i]) * amount; var part := FOLLOW_SEAT if seat else FOLLOW; var dev := Vector3(at[i].x - mid[0][i], 0.0, at[i].z - mid[2][i]); var side := Vector3(cos(ymid[i]), 0.0, -sin(ymid[i]))
			var lag := dev * (1.0 - part)
			if not seat and lag.length() > 0.0001: lag *= LAG / s * tanh(lag.length() * s / LAG) / lag.length()          # who takes a step or stops takes the hips along
			var go := -lag + (Vector3.ZERO if seat else side * (SHIFT / s * _drift(i, 0)))
			var u0: Vector3 = st.P[J.Spine2] - st.P[J.Hips]; var lean := _arc(u0.normalized(), (u0 - go * free).normalized()); var tw: float = -(1.0 - TURN) * LATE * tanh((yaw[i] - ymid[i]) / LATE) * free          # and who turns round turns the hips too
			var share := [1.2, 1.0, 0.6]; var twist := [1.0, 0.67, 0.33]
			for q in 3: st.R[chain[q]] = Basis(Vector3.UP, tw * twist[q]) * Basis(Quaternion.IDENTITY.slerp(lean, minf(share[q], 1.0)) * (Quaternion.IDENTITY.slerp(lean, 0.2) if q == 0 else Quaternion.IDENTITY)) * st.R[chain[q]]
			for q in range(2, -1, -1): st.P[chain[q]] = st.P[chain[q + 1]] - st.R[chain[q]] * sk.rest_local_pos[chain[q + 1]]
			for k: String in ["LeftUpLeg", "RightUpLeg"]: _carry(st, J[k])
	# breath and collar bones
	var lift := {"l": _lifts(S, seen.l_shoulder, "Left", n), "r": _lifts(S, seen.r_shoulder, "Right", n)}
	for i in n:
		var st := S[i]; var b: float = breath[i] * amount; var c := st.R[J.Spine2] * sk.rest_world_rot[J.Spine2].transposed(); var head := st.R[J.Head]
		sk.rotate_subtree(st, J.Spine1, st.P[J.Spine1], Basis(c.x.normalized(), deg_to_rad(-0.45 * b * (1.3 if deep else 1.0)))); sk.rotate_subtree(st, J.Spine2, st.P[J.Spine2], Basis(c.x.normalized(), deg_to_rad(-0.55 * b * (1.3 if deep else 1.0))))
		sk.rotate_subtree(st, J.Neck, st.P[J.Neck], Basis(c.x.normalized(), deg_to_rad(0.6 * b * (1.3 if deep else 1.0)))); sk.rotate_subtree(st, J.Head, st.P[J.Head], head * st.R[J.Head].transposed())
		for k: String in ["l", "r"]:
			var j: int = J[("Left" if k == "l" else "Right") + "Shoulder"]; var sg := 1.0 if k == "l" else -1.0; var v: Vector2 = lift[k][i]; var rise: float = lerpf(RISE[1], RISE[0], arm[k][i]) if deep else RISE[0]          # (a hand that holds on to something keeps its shoulder down)
			sk.rotate_subtree(st, j, st.P[j], Basis(c.z.normalized(), sg * (deg_to_rad(rise * b) + v.x)) * Basis(c.y.normalized(), -sg * v.y))
			if deep: var a: int = J[("Left" if k == "l" else "Right") + "Arm"]; sk.rotate_subtree(st, a, st.P[a], Basis(c.z.normalized(), -sg * deg_to_rad(rise * 0.92 * b * (1.0 - arm[k][i]))))          # the arm hangs from the shoulder that the breath lifts
	# arms
	for k: String in ["l", "r"]:
		var side := "Left" if k == "l" else "Right"; var sg := 1.0 if k == "l" else -1.0; var up: int = J[side + "Arm"]; var fore: int = J[side + "ForeArm"]; var hand: int = J[side + "Hand"]; var swing := [] if seat else (_stride(S, k, sg, n) if walk else _swing(S, up, fore, sg, n)); var c0: int = 0 if k == "l" else 2
		for i in n:
			var st := S[i]; var hold: float = arm[k][i]
			if hold < 0.999 and swing.size():
				var w := (1.0 - hold) * amount; var now := (st.P[fore] - st.P[up]).normalized(); var q := Quaternion.IDENTITY.slerp(_arc(now, swing[i][0]), w); sk.rotate_subtree(st, up, st.P[up], Basis(q))
				var c := st.R[J.Spine2] * sk.rest_world_rot[J.Spine2].transposed(); var ax := c.x.normalized()
				if walk:          # the forearm's own way, not one more than it had
					var f := (st.P[hand] - st.P[fore]).normalized(); sk.rotate_subtree(st, fore, st.P[fore], Basis(Quaternion.IDENTITY.slerp(_arc(f, swing[i][3]), w)))
				else: sk.rotate_subtree(st, fore, st.P[fore], Basis(ax, -w * swing[i][1]))
				if true: sk.rotate_subtree(st, hand, st.P[hand], Basis(ax, -w * swing[i][2]))
			if hold > 0.001 or seat:          # a hand that is seen (or lies on the lap) stays where it is
				var w: float = 1.0 if seat else hold; var to := st.P[hand].lerp(hands[i][c0], w); var way := Vector3.ZERO
				if true:          # and a nearly straight arm keeps the side its elbow had: half a centimetre at the shoulder would throw that elbow about by five
					var h: Array = was[i][0 if k == "l" else 1]; var from := to - st.P[up]; way = Quaternion(h[1], from.normalized()) * (h[2] as Vector3) * (w * h[3])
				_reach(st, up, fore, hand, to, Basis(Quaternion(st.R[hand].orthonormalized()).slerp(Quaternion((hands[i][c0 + 1] as Basis).orthonormalized()), w)), way)
	for side: String in ["Left", "Right"]: _untwist(S, J[side + "Arm"], J[side + "ForeArm"], n)
	for i in n:
		var st := S[i]; _reach(st, J.LeftUpLeg, J.LeftLeg, J.LeftFoot, feet[i][0], feet[i][1]); _reach(st, J.RightUpLeg, J.RightLeg, J.RightFoot, feet[i][2], feet[i][3])
	var P := PackedVector3Array(); var quats := PackedFloat32Array(); var root := PackedVector3Array()
	for st: Sk.State in S:
		var l := sk.to_local(st); root.append(l.hips); P.append_array(st.P)
		for q: Quaternion in l.quats: quats.append_array([q.x, q.y, q.z, q.w])
	out.P = P; out.quats = quats; out.hips = root

## The shortest turn from one unit direction to another. Quaternion(from, to) of the engine drops turns below about 0.08 degrees, and what goes slowly then goes in steps (a foot by 0.3 mm).
static func _arc(a: Vector3, b: Vector3) -> Quaternion:
	var c := a.cross(b); var d := a.dot(b)
	return Quaternion(a, b) if d < -0.999 else Quaternion(c.x, c.y, c.z, 1.0 + d).normalized()

## b and all that hangs from it follow their parent as they were turned against it.
func _carry(st: Sk.State, b: int) -> void:
	var to: Vector3 = st.P[sk.parent[b]] + st.R[sk.parent[b]] * sk.rest_local_pos[b]; var by := to - st.P[b]
	for j in sk.subtree[b]: st.P[j] += by

## An arm as it is: [from shoulder to hand, that direction, the side the elbow is on, how straight it is from 0 (120 degrees and less) to 1 (150 and more)].
static func _held(st: Sk.State, a: int, b: int, c: int) -> Array:
	var to := st.P[c] - st.P[a]; var x := to.normalized(); var out := st.P[b] - st.P[a]; out -= x * out.dot(x); return [to.length(), x, out.normalized(), smoothstep(120.0, 150.0, rad_to_deg((st.P[a] - st.P[b]).angle_to(st.P[c] - st.P[b])))]

## Two bones reach for a place and the end takes a turn; the middle joint stays in the plane it bent in, or goes towards `side` (across the limb; the longer, the more: 1 = that way alone).
func _reach(st: Sk.State, a: int, b: int, c: int, to: Vector3, turn: Basis, side := Vector3.ZERO) -> void: reach(sk, st, a, b, c, to, turn, side)
static func reach(sk: Sk, st: Sk.State, a: int, b: int, c: int, to: Vector3, turn: Basis, side := Vector3.ZERO) -> void:
	var A := st.P[a]; var l1 := A.distance_to(st.P[b]); var l2 := st.P[b].distance_to(st.P[c]); var way := to - A; var d := clampf(way.length(), absf(l1 - l2) + 1e-4, (l1 + l2) * 0.9995); var x := way.normalized(); var bend := st.P[b] - A; bend -= x * bend.dot(x)
	if side != Vector3.ZERO: side -= x * side.dot(x); bend = bend.normalized() * (1.0 - minf(1.0, side.length())) + side
	if bend.length() < 1e-5: bend = x.cross(Vector3.RIGHT)
	var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d); var mid := A + x * along + bend.normalized() * sqrt(maxf(0.0, l1 * l1 - along * along))
	sk.rotate_subtree(st, a, A, Basis(_arc((st.P[b] - A).normalized(), (mid - A).normalized()))); sk.rotate_subtree(st, b, st.P[b], Basis(_arc((st.P[c] - st.P[b]).normalized(), (A + x * d - st.P[b]).normalized()))); sk.rotate_subtree(st, c, st.P[c], turn * st.R[c].transposed())

## A nearly straight arm says nothing of the way its elbow faces, so the turn of the upper arm round itself can leap there. The bent frames about it say: their turn runs through, the forearm stays as it is.
func _untwist(S: Array[Sk.State], up: int, fore: int, n: int) -> void:
	var tw := []; var sure := []; var ax := []; var c: int = sk.index.Spine2; var way0 := (sk.rest_world_pos[fore] - sk.rest_world_pos[up]).normalized(); var last := 0.0
	for i in n:
		var st := S[i]; var chest := st.R[c] * sk.rest_world_rot[c].transposed(); var axis := (st.P[fore] - st.P[up]).normalized(); var plain := Basis(_arc((chest * way0).normalized(), axis)) * chest * sk.rest_world_rot[up]; var d := (st.R[up] * plain.transposed()).orthonormalized().get_rotation_quaternion()
		var t := 2.0 * atan2(Vector3(d.x, d.y, d.z).dot(axis), d.w); t = wrapf(t, -PI, PI) if i == 0 else last + wrapf(t - last, -PI, PI); last = t; tw.append(t); ax.append(axis)
		var hand: int = sk.index[(sk.names[fore] as String).replace("ForeArm", "Hand")]; sure.append(smoothstep(12.0, 40.0, rad_to_deg(axis.angle_to((st.P[hand] - st.P[fore]).normalized()))))
	const WIDE := 5.0; var r := int(WIDE * 3.0)
	for i in n:
		var t := 0.0; var w := 0.0
		for g in range(maxi(0, i - r), mini(n, i + r + 1)): var k: float = exp(-0.5 * (g - i) * (g - i) / (WIDE * WIDE)) * (sure[g] + 0.02); t += tw[g] * k; w += k
		var by: float = (t / w - tw[i]) * (1.0 - sure[i])
		if absf(by) < 1e-4: continue
		S[i].R[up] = Basis(ax[i], by) * S[i].R[up]

## How far a collar bone lifts (x) and comes forward (y), radians: what the seen shoulder does round its own middle place beyond what the chest takes along.
func _lifts(S: Array[Sk.State], want: Array, side: String, n: int) -> Array:
	var up := []; var out := []; var J: Dictionary = sk.index; var long: float = S[0].P[J[side + "Arm"]].distance_to(S[0].P[J[side + "Shoulder"]])
	for i in n:
		if want[i] == null: up.append(null); continue
		var c := S[i].R[J.Spine2] * sk.rest_world_rot[J.Spine2].transposed(); var d: Vector3 = c.transposed() * ((want[i] as Vector3) - S[i].P[J[side + "Arm"]]); up.append(Vector2(d.y, d.z) / long)
	if up.count(null) * 2 > n:
		for i in n: out.append(Vector2.ZERO)
		return out
	var last := Vector2.ZERO
	for i in n:
		if up[i] != null: last = up[i]; break
	for i in n:
		if up[i] == null: up[i] = last
		else: last = up[i]
	var a := _soft(up.map(func(v: Vector2) -> float: return v.x), 2.0); var b := _soft(up.map(func(v: Vector2) -> float: return v.y), 2.5); var a0 := _mean(a); var b0 := _mean(b)
	for i in n: out.append(Vector2(clampf(a[i] - a0, -0.10, 0.22), clampf(b[i] - b0, -0.15, 0.15)) * amount)
	return out

## Breath: 1 = in. The slow wave of rest; where somebody speaks it runs with the speech: a quick one in before the mouth opens, a slow one out while it goes on.
func _breath(mouth: Array, n: int) -> PackedFloat64Array:
	var out := PackedFloat64Array(); var talk := _soft(mouth, 5.0); var starts := []; var quiet := 99
	for i in n:
		if talk[i] > 0.09: if quiet > 7: starts.append(i)
		if talk[i] > 0.09: quiet = 0
		else: quiet += 1
	for i in n:
		var t := i / FPS * BREATHS * TAU + a_[1]; var v := 0.5 + 0.5 * sin(t + 0.35 * sin(t)); var w := 0.0; var x := 0.0
		for b: int in starts:
			var d := i - b
			if d <= -10 or d >= 60: continue
			var u: float = smoothstep(-10.0, 0.0, d) * (1.0 - smoothstep(0.0, 60.0, d))
			if u > x: x = u; w = smoothstep(-10.0, -6.0, d) * (1.0 - smoothstep(44.0, 60.0, d))
		out.append(lerpf(v, 1.25 * x, w))
	return _soft(Array(out), 1.5)

## The breath of somebody who only stands there: in, a little slower out, a rest; each as long and as deep as it likes, now and then a deep one.
func _breaths(n: int) -> PackedFloat64Array:
	var r := RandomNumberGenerator.new(); r.seed = hash("breath %.6f" % a_[1]); var list := []; var at := -r.randf_range(0.0, 4.5); var out := PackedFloat64Array()
	while at < n / FPS: var long := r.randf_range(3.1, 4.9); var deep := r.randf_range(0.7, 1.15) * (1.45 if r.randf() < 0.12 else 1.0); list.append([at, long, deep]); at += long
	for i in n:
		var v := 0.0; var t := i / FPS
		for b: Array in list: var u: float = (t - b[0]) / b[1]; if u > 0.0 and u < 1.0: v += b[2] * smoothstep(0.0, 0.40, u) * (1.0 - smoothstep(0.38, 0.94, u))
		out.append(v)
	return _soft(Array(out), 2.0)

## The hanging arm: [where the upper arm points, how much further the forearm bends, the hand], from the way its shoulder went.
func _swing(S: Array[Sk.State], up: int, fore: int, sg: float, n: int) -> Array:
	var p := []; var d := []
	for i in n: p.append(S[i].P[up] * s); d.append((S[i].P[fore] - S[i].P[up]).normalized())
	var still := Vector3.ZERO
	for w: Vector3 in d: still += w
	still = still.normalized(); var out := []; var y: Vector3 = d[0]; var v := Vector3.ZERO; var e := 0.0; var ev := 0.0; var h := 0.0; const SUB := 4; const LEAD := 36; var dt := 1.0 / FPS / SUB
	for f in range(-LEAD, n):
		var i := absi(f) if absi(f) < n else n - 1; var i0 := clampi(i - 1, 0, n - 1); var i1 := clampi(i + 1, 0, n - 1); var acc: Vector3 = (p[i1] - 2.0 * p[i] + p[i0]) * FPS * FPS if i0 < i and i < i1 else Vector3.ZERO
		acc = acc.limit_length(9.0); var c := S[i].R[sk.index.Spine2] * sk.rest_world_rot[sk.index.Spine2].transposed(); var idle := c.x.normalized() * (0.018 * _drift(f, 4 + int(sg))) + c.z.normalized() * (0.022 * _drift(f, 7 + int(sg))); var rest: Vector3 = ((d[i] as Vector3).lerp(still, 0.5) + idle).normalized()
		for q in SUB:
			var pull := (rest - y) * HANG * HANG - v * 2.0 * LOOSE * HANG - (acc - y * acc.dot(y)) / 0.36; v += pull * dt; v -= y * v.dot(y); y = (y + v * dt).normalized()
			var fw := acc.dot(c.z) + v.dot(c.z) * 2.2; ev += ((0.05 * fw + 0.030 * _drift(f, 10 + int(sg)) - e) * 64.0 - ev * 9.0) * dt; e += ev * dt; h += (e * 1.3 + 0.03 * _drift(f, 13 + int(sg)) - h) * 5.0 * dt
		if f < 0: continue
		var off: Vector3 = y - d[i]; var inward := -sg * off.dot(c.x)
		if inward > 0.03: off += c.x * sg * (inward - 0.03)          # not into the body
		out.append([((d[i] as Vector3) + off.limit_length(0.22)).normalized(), clampf(e, -0.05, 0.20), clampf(h, -0.12, 0.22)])
	return out

## The arms of somebody who walks: [the upper arm's way, 0, the hand's bend, the forearm's way]. An arm goes forward with the foot of the other side, about 13 degrees each way at a brisk pace, less in short
## steps; the forearm goes further and a little later, and bends more in front than behind.
func _stride(S: Array[Sk.State], k: String, sg: float, n: int) -> Array:
	var own: int = sk.index["LeftFoot" if k == "l" else "RightFoot"]; var other: int = sk.index["RightFoot" if k == "l" else "LeftFoot"]; var x := []; var out := []; var a0 := deg_to_rad(1.0 + 1.5 * sin(a_[20 + int(sg)]))
	for i in n: var c := S[i].R[sk.index.Spine2] * sk.rest_world_rot[sk.index.Spine2].transposed(); var ahead := Vector3(c.z.x, 0, c.z.z).normalized(); x.append(clampf((S[i].P[other] - S[i].P[own]).dot(ahead) * s / 0.62, -1.3, 1.3))
	x = _soft(x, 2.0)
	for i in n:
		var c := S[i].R[sk.index.Spine2] * sk.rest_world_rot[sk.index.Spine2].transposed(); var ahead := Vector3(c.z.x, 0, c.z.z).normalized(); var aside := Vector3.UP.cross(ahead) * sg; var u: float = a0 + deg_to_rad(13.0) * x[maxi(0, i - 1)]; var f: float = deg_to_rad(15.0) + deg_to_rad(17.0) * x[maxi(0, i - 2)]
		out.append([(Vector3.DOWN * cos(u) + ahead * sin(u) + aside * 0.17).normalized(), 0.0, deg_to_rad(3.0) * x[maxi(0, i - 4)], (Vector3.DOWN * cos(f) + ahead * sin(f) + aside * 0.05).normalized()])
	return out

## A slow wander between about -1 and 1, its own for every use.
func _drift(f: int, k: int) -> float: var t := f / FPS; return 0.55 * sin(t * 0.83 + a_[k % 16]) + 0.3 * sin(t * 1.61 + a_[(k + 5) % 16 + 16]) + 0.15 * sin(t * 3.07 + a_[(k + 11) % 16])

static func _mean(v: PackedFloat64Array) -> float:
	var t := 0.0
	for x in v: t += x
	return t / maxi(1, v.size())

## A Gaussian over the frames, as far to one side as to the other.
static func _soft(v: Array, wide: float) -> PackedFloat64Array:
	var n := v.size(); var out := PackedFloat64Array(); var r := int(ceilf(wide * 2.5)); var g := PackedFloat64Array()
	for i in r + 1: g.append(exp(-0.5 * i * i / (wide * wide)))
	for i in n:
		var t := 0.0; var w := 0.0
		for k in range(maxi(-r, -i), mini(r, n - 1 - i) + 1): t += float(v[i + k]) * g[absi(k)]; w += g[absi(k)]
		out.append(t / w)
	return out
