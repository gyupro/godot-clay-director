extends RefCounted
## The way of a body over a list of footfalls (footfalls.gd): where hips, pelvis and feet are in every frame, from the first weight shift until all is quiet. The hips are a weight that falls away from the foot that carries it, so their
## speed never jumps, rises out of a turn and dies away into the stop by itself; their height follows from the knees people have as they stand on a leg, leave it and come down on the next; the foot rolls from heel to toes, and in the air
## the knee says how high it is.   License: AGPL-3.0-or-later (godot_clay; not in CozyClay).
##   var w := Footway.of(sk, plan)      {from: first frame, n, last: landing, end: quiet, hips [Vector2], y, yaw, osc (turn of the hips against it), swing (how far the chest goes against them, 1 as usual), roll, rest (roll that stays), lean, l, r: {at [ankle], pit, toe, fy, air: 0 .. 1 or -1 on the floor}}
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const F := preload("res://addons/godot_clay/motion3/footfalls.gd")
const FLAT := 0.30           # of a beat from the heel's touch until the foot lies flat
const LANDS := 10.0          # deg: the knee as the foot comes down
const BENT := 20.0           # ... and at most, where the other heel can come up far enough for it
const EARLY := 0.6           # frames before that the hips are at their lowest
const SINKS := 2.9           # m/s2 at the rig's height: quicker the hips do not begin to come down, or whoever walks drops onto every step
const EVENLY := 0.9          # how evenly a foot in the air gains and loses its speed: 0 most of it at the ends
const ASIDE := 1.1           # deg a m/s2: so far the trunk stays behind as somebody pushes off to the side, or stops there

var S: Array; var N: int; var who: Dictionary; var from: Dictionary; var beat: float; var f0: int; var a0: int; var n: int; var last: float; var ank: float; var hj: Vector3; var l1: float; var l2: float; var ball: Vector3; var heel := Vector3(0.0, 0.0, -0.045)
var H: PackedVector2Array; var yaw: PackedFloat64Array; var osc: PackedFloat64Array; var swings: PackedFloat64Array; var roll: PackedFloat64Array; var rest: PackedFloat64Array; var y: PackedFloat64Array; var legs := {}; var J := {}; var pl: Dictionary

static func of(sk: Sk, plan: Dictionary) -> Dictionary: return new(sk, plan).run()

func _init(sk: Sk, p: Dictionary) -> void:
	pl = p; S = p.steps.duplicate(true); N = S.size(); who = p.who; from = p.from; beat = INF; for q: Dictionary in S: beat = minf(beat, q.beat)
	f0 = int(p.f0); last = S[-1].on; a0 = f0 - 3; n = ceili(last) + F.SETTLE + 5 - a0
	var R := sk.rest_world_pos; var I: Dictionary = sk.index; ank = R[I.LeftFoot].y; hj = R[I.LeftUpLeg] - R[I.Hips]; l1 = R[I.LeftUpLeg].distance_to(R[I.LeftLeg]); l2 = R[I.LeftLeg].distance_to(R[I.LeftFoot]); ball = Vector3(0.0, -ank, R[I.LeftToeBase].z - R[I.LeftFoot].z); heel.y = -ank
	for k: String in ["l", "r"]:
		var own := [{"at": from[k], "yaw": from[k + "y"], "body": from.yaw, "on": -INF, "size": 0.0, "beat": S[0].beat, "big": 0.0, "i": -1, "from": from[k]}]
		for i in N: S[i].i = i; if S[i].k == k: own.append(S[i])
		for j in own.size():
			var q: Dictionary = own[j]; var x: Dictionary = own[j + 1] if j + 1 < own.size() else {}; q.next = x; q.leaves = x.off if x.size() else INF; q.meets = INF if x.is_empty() else S[x.i - 1].on if x.i > 0 else maxf(x.off - 0.42 * x.beat, lerpf(f0, x.off, 0.45)); q.from_ = float(f0) if q.i < 0 else -INF          # (nothing of a foot moves before the walk begins)
			q.lifts = 0.0; if x.is_empty(): continue
			x.back = smoothstep(0.1, 0.9, -(x.at - q.at).normalized().dot(F.fwd(x.body))) * minf(1.0, x.go / 0.25); var ahead := 0.0; if x.i > 0: var d: Vector2 = S[x.i - 1].at - q.at; var v := d.dot(F.fwd(q.body)); ahead = maxf(v, 0.4 * sqrt(maxf(0.0, d.length_squared() - v * v)))
			q.lifts = maxf(x.big * (1.0 - 0.7 * x.back), (0.9 if x.i < N - 1 else 0.72) * minf(1.0, ahead / F.SIZE))          # how far heel and knee come up before the foot leaves: as far as it goes ahead, or as the other one has come down ahead
		legs[k] = own
func far(knee: float) -> float: return sqrt(l1 * l1 + l2 * l2 + 2.0 * l1 * l2 * cos(deg_to_rad(knee)))
func knee_of(d: float) -> float: return rad_to_deg(acos(clampf((d * d - l1 * l1 - l2 * l2) / (2.0 * l1 * l2), -1.0, 1.0)))

func run() -> Dictionary:
	H = F.ground(pl, a0, n); _turns(); _height(); var out := {"from": a0, "n": n, "hips": H, "y": y, "yaw": yaw, "osc": osc, "swing": swings, "roll": roll, "rest": rest, "lean": _lean(), "tilt": _tilt(), "last": last, "end": ceili(last) + F.SETTLE}
	for k: String in ["l", "r"]: out[k] = _foot(k)
	return out

func _turns() -> void:
	var X := [f0 - 3.0, f0 + 1.0]; var Y := [from.yaw, from.yaw]; var b: float = from.yaw
	for q: Dictionary in S: X.append_array([q.off, q.on]); Y.append_array([lerpf(b, q.body, 0.16), lerpf(b, q.body, 0.68)]); b = q.body
	X.append_array([last + 4.0, a0 + n + 1.0]); Y.append_array([b, b])
	for i in range(1, X.size()): X[i] = maxf(X[i], X[i - 1] + 0.01)
	var raw := PackedFloat64Array(); var i := 0
	for j in n:
		var f := float(a0 + j)
		while i < X.size() - 2 and f >= X[i + 1]: i += 1
		raw.append(lerpf(Y[i], Y[i + 1], clampf((f - X[i]) / (X[i + 1] - X[i]), 0.0, 1.0)))
	yaw = F.soft(raw, 2.2); for j in 3: yaw[j] = from.yaw
	# the hips turn and drop with the size of the present step
	var o := PackedFloat64Array(); var sw := PackedFloat64Array(); var ro := PackedFloat64Array(); var to := [0.0]; var ends := [float(f0)]
	for m in N: ends.append(S[m].on); to.append(0.0 if m == N - 1 else -F.SIGN[S[m].k] * 4.7 * who.turn * _goes_round(S[m]))
	for j in n:
		var f := float(a0 + j); var v := 0.0; var l := 0.0; var g := 0.0
		for m in N:
			var a: float = S[m].off - 1.5 if m == 0 else ends[m]; var e: float = ends[m + 1]
			if (f >= a and f < e) or (f >= e and m == N - 1): var u := minf(1.0, (f - a) / (e - a)); v = lerpf(to[m], to[m + 1], u * u * (3.0 - 2.0 * u)); g = minf(1.3, absf(F.swing(S[m]))); l = -F.SIGN[S[m].k] * 4.4 * who.list * clampf(S[m].size * 0.9 * float(S[m].U) / who.step, 0.25, 1.1) * sin(PI * u ** 0.85) if u < 1.0 else 0.0
		o.append(v); ro.append(l); sw.append(g)
	osc = F.soft(o, 1.0); swings = F.soft(sw, 3.0); roll = F.soft(ro, 1.1); rest = PackedFloat64Array(); for j in n: var f := float(a0 + j); rest.append(smoothstep(last - 2.0, last + 9.0, f) * 1.1 * F.SIGN[who.side] + from.get("roll", 0.0) * (1.0 - smoothstep(f0, f0 + 9.0, f)))

func _goes_round(q: Dictionary) -> float: var v: float = q.stride * float(q.U) / who.step; var least := 0.45 * F.swing(q); return clampf(v if absf(v) > absf(least) else least, -0.7, 1.1)          # the hips with a step, 1 with a usual one ahead
## The trunk goes a little ahead as somebody sets off, and stays behind as he stops.
func _lean() -> PackedFloat64Array:
	var v := PackedFloat64Array(); var a := PackedFloat64Array(); var by: float = 24.0 * who.s
	for j in n: v.append((H[mini(n - 1, j + 1)] - H[maxi(0, j - 1)]).dot(F.fwd(yaw[j])) * 0.5 * by)
	v = F.soft(v, 4.0); for j in n: a.append((v[mini(n - 1, j + 1)] - v[maxi(0, j - 1)]) * 12.0)
	a = F.soft(a, 2.0); for j in n: a[j] = 1.3 * v[j] + clampf(1.6 * a[j], -1.8, 2.6)
	return a

## To the side it stays behind the hips as they are pushed off, over the leg that pushes, and goes on a little as they stop. + to the right.
func _tilt() -> PackedFloat64Array:
	var v := PackedFloat64Array(); var a := PackedFloat64Array(); var by: float = 24.0 * who.s
	for j in n: v.append((H[mini(n - 1, j + 1)] - H[maxi(0, j - 1)]).dot(F.left(yaw[j])) * 0.5 * by)
	v = F.soft(v, 3.0); for j in n: a.append(clampf((v[mini(n - 1, j + 1)] - v[maxi(0, j - 1)]) * 12.0 * ASIDE, -4.0, 4.0))
	return F.soft(a, 2.0)

func flat(q: Dictionary) -> Vector3: return Vector3(q.at.x, ank, q.at.y)
func turned(yy: float) -> Basis: return Basis(Vector3.UP, deg_to_rad(yy))
## The ankle with the heel p deg up over the ball (below 0: the toes up over the heel); e: how far the ball itself has come up over the tips of the toes; yy: turned on the ball
func posed(q: Dictionary, p: float, e := 0.0, yy := NAN) -> Vector3:
	var c := ball if p > 0.0 or (p == 0.0 and not is_nan(yy)) else heel; var R0 := turned(q.yaw); var R := R0 if is_nan(yy) else turned(yy); return flat(q) + R0 * c - R * (Basis(Vector3.RIGHT, deg_to_rad(p)) * c) + R * Vector3(0.0, e, e * 0.35)
func swivel(q: Dictionary, f: float) -> float:          # who turns goes round on the ball while the heel is up
	if q.next.is_empty(): return q.yaw
	var d := wrapf(q.next.yaw - q.yaw, -180.0, 180.0); var a := maxf(q.from_, q.meets - 0.42 * q.beat); var most: float = minf(26.0, 0.28 * (q.leaves - a) ** 2); return q.yaw + clampf(0.5 * signf(d) * maxf(0.0, absf(d) - 10.0), -most, most) * smoothstep(a, q.leaves, f)
func behind(q: Dictionary, f: float) -> float: var a := minf(q.meets, q.leaves - 0.21 * q.beat); return clampf((f - a) / maxf(0.01, q.leaves - a), 0.0, 1.0)          # 0 at the other foot's landing, 1 as this one leaves
func rises(q: Dictionary) -> float: return maxf(q.from_, maxf(q.on + 0.35 * q.beat, q.meets - 0.62 * q.beat))          # from when on its heel may come up
func much(q: Dictionary) -> float: return minf(1.0, 0.35 + 0.65 * q.lifts) * ((1.0 - 0.55 * q.next.back) * (1.0 - 0.6 * sideways(q.next)) if q.next.size() else 1.0)
func sideways(q: Dictionary) -> float: return F.sideways(q)          # who steps aside pushes from the whole foot, not from the toes
## How far the heel may be up when the hips have to stay as high as they are: at the other foot's landing, and from there on; who drives on hard, with the hips far ahead of this foot, comes up further.
func heel_up(q: Dictionary, f: float) -> float:
	var z := much(q); return minf(62.0, (28.0 + q.get("drives", 0.0)) * z * smoothstep(maxf(q.from_, q.meets - q.get("early", 0.30) * q.beat), q.meets, f) + 34.0 * behind(q, f) * z)
func tiptoe(q: Dictionary, f: float) -> float: return 0.0 if q.next.is_empty() or behind(q, f) <= 0.0 else 0.046 * minf(1.0, q.lifts * 1.1) * smoothstep(0.25, 1.0, behind(q, f))
func strike(q: Dictionary) -> float:          # heel first; who goes backwards comes down on the ball
	var go: float = (q.at - q.from).dot(F.fwd(q.yaw)); return 12.0 * clampf(-go / F.SIZE * 1.3 - 0.1, 0.0, 1.0) if go < 0.0 else -19.0 * clampf((q.at - q.from).dot(F.fwd(q.yaw)) / (2.0 * F.SIZE) * 1.02 - 0.05, 0.0, 1.05)
func pitch(q: Dictionary, f: float) -> float:          # of a foot on the floor, before the other one comes down
	if q.i >= 0 and f < q.on + FLAT * q.beat: return strike(q) * (1.0 - clampf((f - q.on) / (FLAT * q.beat), 0.0, 1.0)) ** 1.4
	return 0.0 if q.next.is_empty() else 17.0 * minf(1.0, q.lifts * 1.15) * smoothstep(maxf(q.from_, q.meets - 0.42 * q.beat), q.meets + 0.05 * q.beat if q.next.i > 0 else q.leaves, f)
func bears(q: Dictionary, f: float) -> float:
	if q.i < 0: return 8.5
	var u: float = (f - q.on) / q.beat; return 9.0 if u > 1.0 else 8.0 + (F.along(F.BEARS, u) + who.load * (1.0 if u < 0.45 else 0.3) - 8.0) * minf(1.0, q.size)
func on_floor(k: String, f: float) -> Dictionary: var q := latest(k, f); return q if f < q.leaves else {}
func latest(k: String, f: float) -> Dictionary:
	var own: Array = legs[k]; var i := own.size() - 1
	while i > 0 and own[i].on > f: i -= 1
	return own[i]
func hip(j: int, k: String, yy := 0.0) -> Vector3: return Vector3(H[j].x, yy, H[j].y) + turned(yaw[j] + osc[j]) * (Basis(Vector3.BACK, deg_to_rad(roll[j] + rest[j])) * Vector3(hj.x * F.SIGN[k], hj.y, hj.z))

## As high as the legs that stand allow with the knees people have at that moment, and never thrown.
func _under(ankle: Vector3, h: Vector3, knee: float) -> float: return sqrt(maxf(0.05, far(knee) ** 2 - (ankle.x - h.x) ** 2 - (ankle.z - h.z) ** 2)) + ankle.y - h.y          # so high the hips are over an ankle with that knee
func _curl() -> float: return F.CURL * maxf(1.0, F.PACE * sqrt(who.s / 0.967) / beat) ** 2
func _most(k: String, q: Dictionary, j: int) -> float:          # ... and so high at most, in frame j, over a foot on the floor
	var f := float(a0 + j); var p := pitch(q, f); var knee := bears(q, f) if f < q.meets else 9.0; var h := hip(j, k)
	if q.next.size() and f > rises(q): p = maxf(p, heel_up(q, f)); knee = maxf(knee, 9.0 + behind(q, f) * 27.0 * much(q))
	return minf(_under(posed(q, p, tiptoe(q, f), swivel(q, f)), h, knee), far(6.5) + ank - h.y)
func _height() -> void:
	var top := PackedFloat64Array()
	for k: String in ["l", "r"]:
		for q: Dictionary in legs[k]:
			if q.next.is_empty() or q.next.i < 1 or q.next.back > 0.3 or sideways(q.next) > 0.5: continue          # (who goes backwards leaves his front foot, flat)
			var x: Dictionary = S[q.next.i - 1]; var j := clampi(roundi(q.meets) - a0, 0, n - 1); var need := _under(posed(x, strike(x)), hip(j, x.k), BENT); var p := 28.0
			while p < 54.0 and _under(posed(q, p, 0.0, swivel(q, q.meets)), hip(j, k), 11.0) < need: p += 1.0
			q.drives = p / much(q) - 28.0; var curl := _curl(); q.early = 0.30          # ... and where the hips would still be too low just before that, the heel leaves the floor sooner
			while q.early < 0.56:
				var low := false; for i in range(maxi(0, ceili(q.meets - 0.6 * q.beat) - a0), j): low = low or _most(k, q, i) < need + curl * ((i - (q.meets - a0) + EARLY) ** 2 - EARLY ** 2) - 0.002
				if not low: break
				q.early += 0.05
	for j in n:
		var f := float(a0 + j); var most := INF
		for k: String in ["l", "r"]:
			var q := on_floor(k, f)
			if q.size(): most = minf(most, _most(k, q, j))
		top.append(most)
	var under := PackedFloat64Array(); var curl := _curl(); var lands := []
	for q: Dictionary in S:          # the leg that comes down is not quite straight, wherever between two frames that is, and the hips are then already on their way up: a body that still falls would break the knee
		var j := ceili(q.on) - a0; var w: float = ceilf(q.on) - q.on; var h: Vector3 = hip(j, q.k).lerp(hip(j - 1, q.k), w); var A := posed(q, strike(q)); lands.append([q.on - a0, sqrt(maxf(0.05, far(LANDS) ** 2 - (A.x - h.x) ** 2 - (A.z - h.z) ** 2)) + A.y - h.y])
	for j in n:
		var v := INF
		for z: Array in lands: v = minf(v, z[1] + curl * ((j - z[0] + EARLY) ** 2 - EARLY ** 2))
		for q in range(maxi(0, j - 14), mini(n, j + 15)): v = minf(v, top[q] + curl * (q - j) * (q - j))
		under.append(v)
	y = F.soft(_sinking(under), 1.0)
	for i in 6:
		var over := PackedFloat64Array(); var most := 0.0
		for j in n: over.append(maxf(0.0, y[j] - top[j])); most = maxf(most, over[j])
		for z: Array in lands: var j := int(z[0]); var o := lerpf(y[j], y[j + 1], z[0] - j) - float(z[1]); most = maxf(most, o); over[j] = maxf(over[j], o); over[j + 1] = maxf(over[j + 1], o)
		if most < 1e-5: break
		var wide := PackedFloat64Array()
		for j in n:
			var v := 0.0
			for q in range(maxi(0, j - 2), mini(n, j + 3)): v = maxf(v, over[q])
			wide.append(v)
		wide = F.soft(wide, 1.2); for j in n: y[j] -= wide[j]
	var off: float = from.y - y[3]; for j in n: y[j] += off * (1.0 - smoothstep(f0, f0 + 9.0, a0 + j))          # from the height he stood at
	for k: String in ["l", "r"]:
		var P := PackedVector3Array(); for j in n: P.append(hip(j, k, y[j]))
		J[k] = P

## The highest way under the one given that nowhere bends down more than SINKS.
func _sinking(top: PackedFloat64Array) -> PackedFloat64Array:
	var c := 0.5 * SINKS * maxf(1.0, _curl() / F.CURL) / 576.0; var hull := PackedInt32Array(); var g := func(j: int) -> float: return top[j] + c * j * j
	for j in top.size():
		while hull.size() > 1 and (g.call(hull[-1]) - g.call(hull[-2])) * (j - hull[-2]) >= (g.call(j) - g.call(hull[-2])) * (hull[-1] - hull[-2]): hull.resize(hull.size() - 1)
		hull.append(j)
	var out := top.duplicate()
	for i in hull.size() - 1:
		var a := hull[i]; var b := hull[i + 1]; for j in range(a + 1, b): out[j] = lerpf(g.call(a), g.call(b), float(j - a) / (b - a)) - c * j * j
	return out
func knee_at(k: String, j: int, a: Vector3, yy: float) -> Vector3:
	var h: Vector3 = J[k][j]; var d := a - h; var D := minf(d.length(), (l1 + l2) * 0.99999); var x := d.normalized(); var g := F.fwd(yaw[j] + osc[j]) + F.fwd(yy); var p := Vector3(g.x, 0.0, g.y); p = (p - x * p.dot(x)).normalized(); var l := (l1 * l1 - l2 * l2 + D * D) / (2.0 * D); return h + x * l + p * sqrt(maxf(0.0, l1 * l1 - l * l))

## One foot through all of it: flat, over the ball and the toes, through the air, onto the heel.
func _foot(k: String) -> Dictionary:
	var A := PackedVector3Array(); var pit := PackedFloat64Array(); var fy := PackedFloat64Array(); var toe := PackedFloat64Array(); var air := PackedFloat64Array(); var pp := 0.0; A.resize(n); pit.resize(n); fy.resize(n); toe.resize(n); air.resize(n); air.fill(-1.0); var hips: PackedVector3Array = J[k]; var o: String = F.OTHER[k]
	var bent := 0.0
	for j in n:
		var f := float(a0 + j); var q := on_floor(k, f)
		if q.is_empty(): pp = 0.0; bent = 0.0; continue
		var p := pitch(q, f); var e := tiptoe(q, f); var sv := swivel(q, f)
		if q.next.size() and p >= 0.0 and f > rises(q):          # the heel comes up as far as the knee asks
			var t := behind(q, f); var z := much(q); var knee := bears(q, f) if t <= 0.0 else 10.0 + t * 27.0 * z; var early: float = minf(0.24 * q.beat, q.meets - q.from_); pp = maxf(pp, (5.0 + 30.0 * q.lifts ** 1.5) * clampf((f - q.meets + early) / maxf(0.01, q.leaves - q.meets + early), 0.0, 1.0) ** 1.6); p = pp
			if posed(q, p, e, sv).distance_to(hips[j]) > far(knee):
				var a := pp; var b := maxf(pp + 1.0, heel_up(q, f) + 4.0)
				for i in 14:
					var m := (a + b) * 0.5
					if posed(q, m, e, sv).distance_to(hips[j]) > far(knee): a = m
					else: b = m
				p = b
		if q.next.size() and p >= 0.0 and f > q.meets - 0.35 * q.beat:          # once it has begun to give for the next step the knee does not straighten again as the hips come up: the heel goes on up instead
			var now := knee_of(posed(q, p, e, sv).distance_to(hips[j])); bent = maxf(0.0, bent - 4.0 * sideways(q.next))          # (only a leg that pushes to the side does, evenly)
			if now < bent:
				var a := p; var b := p + 32.0
				for i in 12:
					var m := (a + b) * 0.5
					if knee_of(posed(q, m, e, sv).distance_to(hips[j])) < bent: a = m
					else: b = m
				p = a; now = knee_of(posed(q, p, e, sv).distance_to(hips[j]))
			bent = maxf(bent, now)
		pp = maxf(0.0, p); A[j] = posed(q, p, e, sv); pit[j] = p; fy[j] = sv; toe[j] = p if p <= 0.0 else rad_to_deg(asin(clampf(e / 0.093, 0.0, 0.9)))
	for q: Dictionary in legs[k]: if q.next.size(): _swing(k, o, q, q.next, A, pit, fy, toe, air, hips)
	return {"at": A, "pit": pit, "fy": fy, "toe": toe, "air": air}

func _swing(k: String, o: String, q: Dictionary, x: Dictionary, A: PackedVector3Array, pit: PackedFloat64Array, fy: PackedFloat64Array, toe: PackedFloat64Array, air: PackedFloat64Array, hips: PackedVector3Array) -> void:
	var a: float = x.off; var b: float = x.on; var j0 := ceili(a - 1e-6) - 1 - a0; var p0 := pit[j0]; p0 = minf(75.0, p0 + maxf(0.0, p0 - pit[j0 - 1]) * (a - a0 - j0) * 0.8); var p1 := strike(x); var bent := p0 - toe[j0]; var ya := swivel(q, a); var A0 := posed(q, p0, tiptoe(q, a), ya); var A1 := posed(x, p1)
	var joint := func(t: float) -> Vector3: var i := clampi(int(t) - a0, 0, n - 2); return hips[i].lerp(hips[i + 1], t - a0 - i)
	var K0 := knee_of((joint.call(a) as Vector3).distance_to(A0)); var K1 := knee_of((joint.call(b) as Vector3).distance_to(A1)); var d := A1 - A0; var go := Vector2(d.x, d.z).length(); var much_: float = (0.42 + 0.58 * minf(1.0, go / 1.1)) * (1.0 - 0.45 * x.back); var by := wrapf(x.yaw - ya, -180.0, 180.0)
	var soon := lerpf(0.45, 0.8, minf(1.0, go / 0.9)); var side := Vector3(d.z, 0.0, -d.x) / maxf(go, 1e-6); var mine := Vector2(side.x, side.z).dot(F.left((q.body + x.body) * 0.5)); var sg := 0.0; if absf(mine) > 0.35: sg = F.SIGN[k] * signf(mine)          # the foot goes round on its own side
	var had := clampf((A[j0] - A[maxi(0, j0 - 1)]).dot(d) * (b - a) / maxf(1e-4, d.length_squared()), 0.05, 0.9)          # the ankle leaves with the speed it has as the foot rolls off, and gains evenly: no snatch as the toes let go
	var place := func(j: int, t: float, push: float, c: float) -> Vector3:          # the ankle; its height comes from the knee
		var g := A0 + d * (t * t * (3.0 - 2.0 * t) + had * t * (1.0 - t) ** 2 - 0.10 * t * t * (1.0 - t) - EVENLY * t * t * (1.0 - t) ** 2 * (1.0 - 2.0 * t)) + side * push * sin(PI * 0.5 * (t / c if t < c else (1.0 - t) / (1.0 - c))) ** 2
		var knee := 9.0 + (F.along(F.SWING, t) - 9.0) * much_ + (K0 - 9.0 - 28.0 * much_) * (1.0 - smoothstep(0.0, 0.55, t)) + (K1 - 9.0 + 3.0 * much_) * smoothstep(0.4, 0.95, t); var h := hips[j]; g.y = h.y - sqrt(maxf(0.02, far(maxf(knee, 4.0)) ** 2 - (g.x - h.x) ** 2 - (g.z - h.z) ** 2))
		var tp := F.along(F.TIP, t); var R := Basis(Vector3.RIGHT, deg_to_rad(tp * p0 if tp > 0.0 else -tp / 0.34 * p1)); g.y = maxf(g.y, 0.017 * smoothstep(0.0, 1.0 - soon if soon < 0.7 else 0.3, t) * (1.0 - smoothstep(soon, 1.0, t)) - minf((R * ball).y, (R * heel).y)); return g
	var from_ := maxi(0, j0 + 1); var to := mini(n - 1, ceili(b) - 1 - a0); var c := 0.5; var amp := 0.0
	for i in 4:
		var worst := 0.0; var most := 0.0
		for j in range(from_, to + 1):
			var t: float = (a0 + j - a) / (b - a)
			if t < 0.06 or t > 0.94: continue
			var g: Vector3 = place.call(j, t, amp, c); var yy := ya + by * smoothstep(0.08, 0.85, t); var s := latest(o, a0 + j); var foot := flat(s); var near := _apart(Vector2(g.x, g.z), yy, s.at, s.yaw); var need: float = 0.094 - near[0]; var v: Vector2 = near[1]
			var ka := knee_at(k, j, g, yy); var kb := knee_at(o, j, foot, s.yaw); var pair := Geometry3D.get_closest_points_between_segments(ka, g, kb, foot); var shin := 0.112 - pair[0].distance_to(pair[1])
			if shin > need: need = shin; v = Vector2(pair[0].x - pair[1].x, pair[0].z - pair[1].z)
			if need <= 0.0: continue
			if sg == 0.0: sg = signf(v.dot(Vector2(side.x, side.z))); sg = sg if sg != 0.0 else 1.0
			if i == 0 and need > most: most = need; c = clampf(t, 0.3, 0.7)
			worst = maxf(worst, need / (maxf(0.1, sin(PI * 0.5 * (t / c if t < c else (1.0 - t) / (1.0 - c))) ** 2) if i else 1.0))
		if worst <= 0.001: break
		amp = clampf(amp + sg * worst, -0.17, 0.17)
	for j in range(from_, to + 1):
		var t: float = (a0 + j - a) / (b - a); var tp := F.along(F.TIP, t); A[j] = place.call(j, t, amp, c); pit[j] = tp * p0 if tp > 0.0 else -tp / 0.34 * p1; fy[j] = ya + by * smoothstep(0.08, 0.85, t); toe[j] = pit[j] - bent * (1.0 - smoothstep(0.0, 0.35, t)) - maxf(0.0, p1) * smoothstep(0.6, 1.0, t); air[j] = t
func _apart(p: Vector2, yy: float, q: Vector2, z: float) -> Array: var a := F.fwd(yy); var b := F.fwd(z); var c := Geometry2D.get_closest_points_between_segments(p - a * 0.045, p + a * 0.165, q - b * 0.045, q + b * 0.165); return [c[0].distance_to(c[1]), c[0] - c[1]]
