extends RefCounted
## How a person gets from standing to standing again: one list of footfalls, and the way of the body over it. Turning before a walk, the walk, its bend, facing about at the end and the closing of the feet are one list; the feet
## close once, at the end. act.gd writes its keys from it, footway.gd says for every frame where the body is on it, stride.gd makes the body so.   License: AGPL-3.0-or-later (godot_clay; not in CozyClay).
##   var who := Footfalls.person(hash("iris"), 1.64)          what lasts: length of step, pace, width, toes out, sway, knees, hips, arms, left and right not alike
##   var pl := Footfalls.plan(sk, from, [to], h1, who, f0)    from: {l: Vector2, r: Vector2 (ankles), ly, ry (deg), yaw, roll, hips: [four places, frames f0 - 3 .. f0], y}, the places to go to one after the other without a stop, all in rig metres; h1: facing in the end, NAN: as it comes
##   var w := Footway.of(sk, pl)                              every frame of it
## Rig metres, degrees, frames of 1/24 s. fwd(yaw) = (sin, cos) in x, z; + turns to the person's left. A foot's place is its ankle's.
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const TALL := 1.809          # the rig's height
const STEP := 0.41           # of the height: somebody's usual step
const LONGEST := 0.46        # ... and the longest: with more the standing knee cannot come near to straight
const TOP := 2.05            # m/s at the rig's height: nobody walks quicker, he would run ...
const EASY := 0.83           # ... and from so much of it on more is asked for than is given, and the steps get up to a tenth shorter: legs swung as far as they go, that quickly, snap
const PACE := 12.3           # frames a step at 1.75 m
const SIZE := 0.742          # rig m: the step at which hips, heels and knees do what they do in a full walk
const OPENS := 66.0          # deg a foot may land turned outward from the one that stands ...
const CLOSES := 28.0         # ... and inward
const DOUBLE := 0.20         # of a step both feet are on the floor
const OWN := 0.07            # rig m a foot lands at least on its own side of the other one
const ASIDE := 0.50          # of a step: so far somebody goes with a step to the side ...
const BACK := 0.70           # ... and with one backwards
const KEEPS := [0.36, 0.92]  # of the height: about so far somebody goes to the side, or backwards, rather than turn there and back again
const HALF := [35.0, 55.0, 75.0]          # deg: who shall face as before may go half turned the way he goes
const BOTH := 0.012         # what it costs to turn there and back again, a deg
const SIDEWAYS := 2.2        # m/s2: how sharply somebody who walks goes round a corner
const FIRST := 0.80          # of a step: so far the first foot goes out of standing
const GROWS := 1.6           # so much longer than the one before a step gets at most, coming out of a turn
const SPARE := 0.026         # rig m: so much a foot is simply put further out
const WIDER := 0.05          # ... and so much more the foot on the inside of a turn, which goes out that way by itself
const FAR := 0.43            # of the height: so far a step may grow to save one, if the person's own is shorter
const LANDS := 0.6           # ... seen from the hips, which have made so much of the step's turn as it lands
const CLEAR := 0.0905        # rig m between the middle lines of two feet
const BEND := 60.0           # deg a way curves at most before it ends
const LAST := 0.70           # of a step: the last one before the feet close, at the usual speed ...
const SLOWS := 0.6           # ... and the shorter the quicker he comes, with the ones before it: who loses speed on long steps sinks between his feet
const PUSHES := 1.7          # frames: so much sooner the hips go over in a step straight to the side, where a leg pushes them and they do not only fall
const OPEN := 0.34           # of the height: so far one step aside goes, and the other foot comes after
const TURNED := 0.88         # half stances on which somebody turns, dm
const SHORT := 4.4           # how little somebody likes to go in smaller steps than his own
const MEETS := [0.50, 0.63]  # where the hips are between the two feet as one comes down, of the way
const SIDE := 0.76           # ... and of that at most to the side, off the whole foot
const LEAVES := 0.585        # rig m: so far the hips are from a foot at most as it leaves
const WAITS := [0.13, 0.15]  # of its own time: so much sooner, or later, a foot comes down at most where the hips have run ahead, or hang behind; what follows goes along with it ...
const EVEN := [0.84, 1.20]   # ... and against the steps beside it none is quicker or slower than that: one that is put off and one that is snatched is a limp
const LOADED := [0.022, 0.050]         # rig m the hips are to one side: from here on that leg bears somebody, and from there on all of him
const SETTLE := 15           # frames after the last landing until all is quiet
const CATCH := 9.81 / 0.97   # 1/s2: how fast a body falls away from the foot that carries it
const CURL := 0.0055         # rig m a frame, a frame: how sharply the hips turn upwards again at the usual pace; with a quicker one as much more as the steps are quicker, squared
const ROUND := 0.42          # rig m before and after a corner in which the way goes round it
const ARM := [-2.5, 10.0]    # deg: the upper arm's middle and swing at the usual pace ...
const FOREARM := [18.0, 7.0] # ... and the elbow's
# [part of the time, degrees]: the knee in the air, the foot in the air (of its pitch as it left; below 0 of its pitch as it lands), the knee that carries
const SWING := [[0.0, 0.10, 0.20, 0.30, 0.38, 0.50, 0.62, 0.72, 0.80, 0.90, 1.0], [37.0, 47.0, 54.5, 57.5, 55.5, 48.0, 38.0, 29.0, 21.5, 13.0, 6.0]]
const TIP := [[0.0, 0.14, 0.24, 0.36, 0.55, 0.66, 0.82, 1.0], [1.0, 1.12, 1.10, 0.80, 0.22, -0.05, -0.30, -0.34]]
const BEARS := [[0.0, 0.12, 0.25, 0.4, 0.55, 0.7, 0.85, 1.0], [12.0, 16.0, 17.5, 14.0, 9.5, 7.0, 7.5, 10.0]]
const LOOKS := 62.0          # deg: so far the head turns against the chest at most: nobody looks further round over his shoulder
const OTHER := {"l": "r", "r": "l"}
const SIGN := {"l": 1.0, "r": -1.0}

static func fwd(y: float) -> Vector2: var a := deg_to_rad(y); return Vector2(sin(a), cos(a))
static func left(y: float) -> Vector2: var a := deg_to_rad(y); return Vector2(cos(a), -sin(a))
static func sm(a: float, b: float, x: float) -> float: return smoothstep(a, b, x)

## What lasts of a person. The seed comes from the name, or from whatever tells two people apart.
static func person(seed_: int, height: float) -> Dictionary:
	var r := RandomNumberGenerator.new(); r.seed = seed_; var s := height / TALL; var u := func(a: float, b: float) -> float: return r.randf_range(a, b)
	return {"seed": seed_, "s": s, "step": STEP * TALL * u.call(0.925, 1.05), "beat": PACE * sqrt(s / 0.967) * u.call(0.89, 1.14), "track": u.call(0.092, 0.122) / sqrt(s / 0.967), "out": {"l": u.call(5.0, 8.0), "r": u.call(5.0, 8.0)},
		"load": u.call(-1.5, 2.0), "turn": u.call(0.78, 1.2), "list": u.call(0.75, 1.25), "arm": u.call(0.78, 1.25), "lr": u.call(-0.018, 0.018), "side": "l" if u.call(0.0, 1.0) < 0.5 else "r", "stand": u.call(0.080, 0.098), "first": "l" if u.call(0.0, 1.0) < 0.5 else "r", "wait": u.call(0.0, 1.0)}

# ---------------------------------------------------------------- the list

## The middle between the feet: from place to place, round the corners between them, and round over the last `turn` m.
class Line:
	var from: Vector2; var long: float; var P := PackedVector2Array(); var H := PackedFloat64Array(); var M := 120; var corners := false
	## places: where it goes; h: the way it sets off, deg; ends(way of the last piece): [how far it bends there, over how many m]
	func _init(a: Vector2, places: Array, h: float, ends: Callable) -> void:
		from = a; corners = places.size() > 1; var b: Vector2 = a if not corners else places[-2]; var D: Vector2 = places[-1] - b; var hh := h
		if corners:
			var last := a; hh = h
			for i in places.size(): var d: Vector2 = places[i] - last; last = places[i]; hh = hh + wrapf(rad_to_deg(atan2(d.x, d.y)) - hh, -180.0, 180.0)
		var e: Array = ends.call(hh, D.length()); _bow(D, hh, e[0], e[1])
		if not corners: return
		var Q := PackedVector2Array(); var at := a
		for i in places.size() - 1:
			var q: Vector2 = places[i]; var k := maxi(1, ceili(q.distance_to(at) / 0.02)); for j in k: Q.append(at.lerp(q, float(j) / k) - a)
			at = q
		for p in P: Q.append(p + b - a)
		at = a
		for i in places.size() - 1:          # round the corner
			var q: Vector2 = places[i]; var next: Vector2 = places[i + 1]; var w := minf(ROUND, 0.45 * minf(q.distance_to(at), next.distance_to(q))); at = q; var c := 0; var near := INF
			for j in Q.size(): if Q[j].distance_to(q - a) < near: near = Q[j].distance_to(q - a); c = j
			var j0 := c; var j1 := c
			while j0 > 0 and Q[j0].distance_to(q - a) < w: j0 -= 1
			while j1 < Q.size() - 1 and Q[j1].distance_to(q - a) < w: j1 += 1
			var A := Q[j0]; var B := Q[j1]; var C := q - a
			for j in range(j0, j1 + 1): var u := float(j - j0) / (j1 - j0); Q[j] = A * (1.0 - u) * (1.0 - u) + C * 2.0 * u * (1.0 - u) + B * u * u
		_even(Q, h)
	func _bow(D: Vector2, h: float, bend: float, turn: float) -> void:
		long = D.length(); var L := long; var hh := h
		for i in 8:
			P = PackedVector2Array([Vector2.ZERO]); H = PackedFloat64Array([hh]); var ds := long / 120.0
			for q in range(1, 121): H.append(hh + bend * smoothstep(long - turn, long + 1e-6, q * ds)); var m := deg_to_rad((H[q] + H[q - 1]) * 0.5); P.append(P[q - 1] + Vector2(sin(m), cos(m)) * ds)
			var e := P[120]
			if L < 1e-6 or bend == 0.0 or e.distance_to(D) < 0.002: break
			hh += wrapf(rad_to_deg(atan2(D.x, D.y) - atan2(e.x, e.y)), -180.0, 180.0); long += L - e.length()
	## the same way in even pieces, and how it heads along it
	func _even(Q: PackedVector2Array, h: float) -> void:
		var S := PackedFloat64Array([0.0]); for i in range(1, Q.size()): S.append(S[-1] + Q[i].distance_to(Q[i - 1]))
		long = S[-1]; M = maxi(120, ceili(long / 0.03)); P = PackedVector2Array(); H = PackedFloat64Array(); var j := 0
		for i in M + 1:
			var x := long * i / M
			while j < S.size() - 2 and S[j + 1] < x: j += 1
			P.append(Q[j].lerp(Q[j + 1], clampf((x - S[j]) / maxf(1e-9, S[j + 1] - S[j]), 0.0, 1.0)))
		var last := h
		for i in M + 1: var d := P[mini(M, i + 1)] - P[maxi(0, i - 1)]; if d.length() > 1e-6: last += wrapf(rad_to_deg(atan2(d.x, d.y)) - last, -180.0, 180.0); H.append(last)
	func at(x: float) -> Vector2:
		if long < 1e-6: return from
		var q := clampf(x / long, 0.0, 1.0) * M; var i := mini(M - 1, int(q)); return from + P[i].lerp(P[i + 1], q - i)
	func head(x: float) -> float:
		if long < 1e-6: return H[0]
		var q := clampf(x / long, 0.0, 1.0) * M; var i := mini(M - 1, int(q)); return lerpf(H[i], H[i + 1], q - i)
	## The pace on the way: [step, frames a step] at x. Another one than before is taken up over two or three steps from the place where it is asked for.
	var marks := []; var paces := []
	func goes(places: Array, p: Array) -> void:
		paces = p; var x := 0.0; marks = [0.0]
		for i in mini(p.size(), places.size()) - 1:
			var near := INF; var on := x
			for j in M + 1: var d := (from + P[mini(j, P.size() - 1)]).distance_to(places[i]); if j * long / M >= x and d < near - 1e-6: near = d; on = j * long / M
			x = on; marks.append(x)
	func pace(x: float) -> Array:
		var v: Array = paces[0]
		for i in range(1, marks.size()): var z: float = (x - marks[i]) / maxf(v[0], paces[i][0]); var u := smoothstep(-0.7, 2.1, z); var less := smoothstep(-1.4, 1.2, z) if paces[i][0] < v[0] else u; v = [lerpf(v[0], paces[i][0], less), lerpf(v[1], paces[i][1], u)]          # (who slows down shortens his steps before he takes more time for them)
		return v
	## How far the way turns about x, deg.
	func sharp(x: float) -> float: return absf(head(x + 0.38) - head(x - 0.38)) if corners else 0.0

## gen: {step, period, swing, firstStep} the scene wants, or a list of them, one for each place: how he goes there; ends: {"l": [place, turn], "r": ...}: how the feet have to stand in the end; by: the frame in which the last one has to be down.
static func plan(sk: Sk, from: Dictionary, places: Array, h1: float, who: Dictionary, f0: float, turn := 0.9, gen_: Variant = {}) -> Dictionary:
	if gen_ is Array and places.size() > 1 and gen_.size() == places.size() and not gen_[0].has("kept"):          # the pace changes on the way: until then he walks as he would have without knowing of it
		for i in range(1, places.size()):
			if gen_[i].get("step") == gen_[i - 1].get("step") and gen_[i].get("period") == gen_[i - 1].get("period"): continue
			var some: Array = gen_.slice(0, i).map(func(q: Dictionary) -> Dictionary: var z := q.duplicate(); z.erase("ends"); z.erase("by"); return z); var had := plan(sk, from, places.slice(0, i), NAN, who, f0, turn, some)
			if had.has("error"): continue
			gen_ = gen_.duplicate(); gen_[0] = gen_[0].merged({"kept": {"first": had.steps[0].k, "along": had.along.filter(func(x: float) -> bool: return x < had.long - 2.7 * float(had.steps[-3].U if had.steps.size() > 2 else had.U))}}, true)
	var gens: Array = gen_ if gen_ is Array else [gen_]; var gen: Dictionary = gens[0]; var to: Vector2 = places[-1]; var a: Vector2 = (from.l + from.r) * 0.5; var y0: float = from.yaw; var s: float = who.s; var U := minf(float(gen.step) / s if gen.has("step") else float(who.step), LONGEST * TALL); var beat: float = gen.get("period", who.beat)
	var paces := []; for q: Dictionary in gens: paces.append(paced(minf(float(q.step) / s if q.has("step") else float(who.step), LONGEST * TALL), q.get("period", who.beat), s))
	U = paces[0][0]; beat = paces[0][1]; var L := (to - a).length(); var ways := []; var best := {}; var hurry := func(q: Array) -> float: return clampf(q[0] / q[1] * float(who.beat) / float(who.step), 1.0, 2.0)
	var quick := sm(1.08, 1.40, hurry.call(paces[0])); var late := sm(1.08, 1.40, hurry.call(paces[-1])); var c := {"from": from, "to": to, "y0": y0, "who": who, "brake": LAST / pow(hurry.call(paces[-1]), SLOWS), "quick": quick, "late": late, "paces": paces, "kept": gen.get("kept", {}).get("along", [])}
	if places.size() > 1 or L > 1e-6:          # turned the way he goes, and in the end to where he shall look; where that is about as far one way round as the other, both are tried
		var h := y0 + wrapf(rad_to_deg(atan2((places[0] - a).x, (places[0] - a).y)) - y0, -180.0, 180.0)
		for round_: float in [0.0, -360.0, 360.0]:
			var by := [0.0, 0.0, 0.0]          # (the way he comes there, how far he faces about, and the bow before that)
			var ends := func(way: float, long: float) -> Array:
				by[0] = way; by[1] = 0.0 if is_nan(h1) else wrapf(h1 - way, -180.0, 180.0); if round_ != 0.0: by[1] = by[1] + round_ if absf(by[1] + round_) < 195.0 else NAN
				if is_nan(by[1]): return [0.0, 0.1]
				by[2] = clampf(by[1], -BEND, BEND) * (1.0 - 0.6 * sm(100.0, 180.0, absf(by[1]))); return [by[2], minf(turn / s, long * 0.6)]          # who faces about does not walk a bow first
			var line := Line.new(a, places, h, ends); line.goes(places, paces)
			if is_nan(by[1]): continue
			var end: float = by[0] + by[1]; ways.append(c.merged({"end": end, "h": h, "direct": false, "U": U, "line": line, "more": 0.0035 * (absf(h - y0) + absf(by[1])) + BOTH * maxf(0.0, minf(absf(h - y0), absf(by[1])) if (h - y0) * by[1] < 0.0 else 0.0) + 0.035 * maxf(0.0, absf(end - y0) - 200.0)}))          # the second turn rather takes back the first than goes on round
	if places.size() == 1 and not is_nan(h1) and L < 1.2 * TALL:          # or as he stands, or half turned: some steps ahead, aside or back
		var end := y0 + wrapf(h1 - y0, -180.0, 180.0); var way := rad_to_deg(atan2((to - a).x, (to - a).y)); var line := Line.new(a, places, way, func(_w: float, _l: float) -> Array: return [0.0, 0.1]); line.goes(places, paces); var full := wrapf(way - (y0 + end) * 0.5, -180.0, 180.0) if L > 1e-6 else 0.0; var turns := [0.0]
		for d: float in HALF: if L > 0.36 * TALL and absf(full) > d - 5.0 and absf(full) < 150.0: turns.append(d * signf(full))
		if L > 0.45 * TALL and absf(full) >= 115.0 and absf(full) < 165.0: turns.append(full - 180.0 * signf(full))          # ... or with that shoulder drawn back, straight behind him
		for by: float in turns:
			var off := full - by; var aside := absf(sin(deg_to_rad(off))); var back := maxf(0.0, -cos(deg_to_rad(off))); var ahead := maxf(0.0, cos(deg_to_rad(off))); var reach := 1.0 / sqrt((ahead ** 2) + (aside / ASIDE) ** 2 + (back / BACK) ** 2)
			ways.append(c.merged({"end": end, "h": way, "direct": true, "mid": (y0 + end) * 0.5 + by if by != 0.0 else end, "U": U * reach, "aside": aside * signf(off), "line": line, "more": 0.0035 * (absf(end - y0) + 2.0 * absf(by)) + 2.0 * (L / TALL * sqrt((aside / KEEPS[0]) ** 2 + (back / KEEPS[1]) ** 2)) ** 4}))
	for q: Dictionary in ways:
		for first: String in ([gen.kept.first] if gen.has("kept") else [gen.firstStep] if gen.get("firstStep", "") in ["l", "r"] else ["l", "r"]):
			for n in range(2, int(q.line.long / (q.U * 0.5 * minf(1.0, paces[-1][0] / U))) + 9): var b := _build(q, first, n); if not b.is_empty() and (best.is_empty() or b.cost + q.more < best.cost): best = b; best.cost += q.more; best.way = q
	if best.is_empty(): return {"f0": f0, "error": "no footfalls from %s facing %.0f to %s facing %.0f" % [a, y0, to, h1]}
	var direct: bool = best.way.direct; var end: float = best.way.end; var line: Line = best.way.line
	# where each foot comes down
	var r := RandomNumberGenerator.new(); r.seed = hash([who.seed, roundi(f0), roundi(places[0].x * 100.0), roundi(places[0].y * 100.0), roundi(y0)]); var N: int = best.feet.size(); var feet := {"l": from.l, "r": from.r}; var yaws := {"l": from.ly, "r": from.ry}; var S := []
	var gap: float = r.randf_range(0.045, 0.11) / s * (1.0 if r.randf() < 0.35 else -1.0); var half: float = who.stand + r.randf_range(-0.008, 0.008)
	var rests := {}          # how the feet stand in the end: that is what was asked for, so the step before makes room for it
	for i in [N - 2, N - 1]: var k: String = best.feet[i]; rests[k] = [to + left(end) * SIGN[k] * half + fwd(end) * gap * (0.5 if i == N - 1 else -0.5), end + SIGN[k] * (who.out[k] + r.randf_range(0.0, 3.5))]
	if gen.has("ends"): rests = gen.ends
	for i in N:
		var k: String = best.feet[i]; var o: String = OTHER[k]; var sg: float = SIGN[k]; var th: float = best.turn[i]; var p: Vector2; var toe: float = who.out[k]
		if i >= N - 2: p = rests[k][0]; toe = (rests[k][1] - th) * sg
		else:
			var turned := 0.0 if direct else sm(12.0, 60.0, absf(th - line.head(best.along[i]))); var wide: float = lerpf(who.track * 0.5 + r.randf_range(-0.0045, 0.0045), TURNED * 0.1, turned)
			p = line.at(best.along[i] + (r.randf_range(-0.02, 0.02) + sg * who.lr) * best.unit) + left(th) * sg * wide; toe += r.randf_range(-1.3, 1.3)
		var side := left(lerpf(best.turn[i - 1] if i else y0, th, LANDS)); p += side * sg * maxf(0.0, OWN - (p - feet[o]).dot(side) * sg); var yaw := th + sg * toe; var set_: bool = i >= N - 2 and gen.has("ends"); if set_: p = gen.ends[k][0]; yaw = gen.ends[k][1]
		if i == N - 3:
			var on: Array = rests[o]; var beside := left(lerpf(th, end, LANDS)); p += beside * sg * maxf(0.0, OWN - (p - on[0]).dot(beside) * sg)
			for q in 16:
				var d := apart(p, yaw, on[0], on[1])
				if d >= CLEAR: break
				p += beside * sg * maxf(0.006, CLEAR + 0.0015 - d)
		for q in 0 if set_ else 16:          # heel, ball and toes clear of the foot that stands
			var d := apart(p, yaw, feet[o], yaws[o])
			if d >= CLEAR: break
			p += left(th) * sg * maxf(0.006, CLEAR + 0.0015 - d)
		var now: Array = line.pace(best.along[i]); S.append({"k": k, "at": p, "yaw": yaw, "body": th, "U": now[0], "beat": now[1]}); feet[k] = p; yaws[k] = yaw
	var both := clampf(1.0 - float(gen.swing) / float(gen.period) * 1.06, 0.14, 0.4) if gen.has("swing") and gen.has("period") else DOUBLE
	var pl := {"steps": S, "f0": f0, "beat": beat, "end": end, "to": to, "from": from, "unit": best.unit, "U": U, "who": who, "cost": best.cost, "how": best.way, "along": best.along, "long": line.long}; _sizes(pl); var t := f0 + (0.50 + 0.38 * float(who.wait)) * (1.0 - 0.14 * sm(20.0, 60.0, absf(best.turn[0] - y0))) * (1.0 + 0.45 * sm(LOADED[0], LOADED[1], _borne(from) * SIGN[best.feet[0]])) * maxf(beat, 0.8 * float(who.beat))          # the weight goes over at once, by the person's own way sooner or later; from the very leg that is to go it has further to go
	var hots := []
	for i in N:
		var q: Dictionary = S[i]; var hot: float = quick if i * 2 < N else late; hots.append(hot); q.time = float(q.beat) * ((0.76 + 0.24 * minf(1.0, q.go / (float(q.U) * (1.0 if i == 0 or i == N - 1 else 1.6)))) * (1.0 + r.randf_range(-0.02, 0.02)) + 0.30 * hot * (1.0 - minf(1.0, q.go / (float(q.U) * (0.75 if i == 0 else 1.9)))))
		if i == 0: q.off = t
	_timed(pl, both, hots)
	if gen.has("by") and S[-1].on > gen.by: var z: float = (gen.by - f0) / (S[-1].on - f0); pl.beat *= z; for q: Dictionary in S: q.beat *= z; q.off = f0 + (q.off - f0) * z; q.on = f0 + (q.on - f0) * z
	for i in N: var q: Dictionary = S[i]; q.pace = clampf(maxf(0.0, q.stride) * float(q.U) / float(who.step) * float(who.beat) / float(q.beat), 0.0, 1.8); q.sways = _sways(q, float(who.beat))
	pl.last = S[-1].on; return pl

## How large the steps of a list are: go, the way of the foot; size, against the usual; stride, how far it lands ahead of the other foot; big, against a full stride;
## pace, how quick the person goes in it, 1 as usual.
static func _sizes(pl: Dictionary) -> void:
	var feet := {"l": pl.from.l, "r": pl.from.r}; var lies := {"l": pl.from.ly, "r": pl.from.ry}; var S: Array = pl.steps
	for i in S.size():
		var q: Dictionary = S[i]; var U: float = q.U; var go: Vector2 = q.at - feet[q.k]; q.from = feet[q.k]; q.lay = lies[q.k]; lies[q.k] = q.yaw; q.go = go.length(); q.size = minf(1.15, q.go / (U if i == 0 else 2.0 * U)); q.stride = (q.at - feet[OTHER[q.k]]).dot(fwd(q.body)) / U; q.big = minf(1.1, q.go / (2.0 * SIZE)); q.aside = minf(1.0, absf(go.dot(left(q.body))) / (0.7 * U)); feet[q.k] = q.at

## 1 for a step straight to the side, 0 for one that also goes ahead or back.
static func sideways(q: Dictionary) -> float: return sm(0.6, 0.95, q.aside) * sm(0.45, 0.15, absf(q.stride))

## Where the ground carries the body: over the foot that stands, from heel to toes; the hips fall away from there, and the way is the one with the fewest jerks that such a push can make. n frames of the hips from a0 on.
static func ground(pl: Dictionary, a0: int, n: int) -> PackedVector2Array:
	var S: Array = pl.steps; var N := S.size(); var from: Dictionary = pl.from; var who: Dictionary = pl.who; var f0: float = pl.f0; var E: Vector2 = pl.to + left(pl.end) * (0.017 / who.s) * SIGN[who.side]; var stands: String = OTHER[S[0].k]; var P0: Vector2 = from.hips[3]; var ph := PackedVector2Array()
	var on := func(i: int, t: float) -> Vector2:
		if i < 0: return from[stands] + fwd(from[stands + "y"]) * (0.045 + 0.075 * clampf((t - S[0].off) / (S[0].on - S[0].off), 0.0, 1.0) * minf(1.0, S[0].size))
		var q: Dictionary = S[i]; var e: float = S[i + 1].on if i < N - 1 else q.on + 6.0; var u := clampf((t - q.on) / (e - q.on), 0.0, 1.15); var z := minf(1.0, q.size); return q.at + fwd(q.yaw) * (0.062 + (0.030 * z if i < N - 2 else 0.0) + (u - 0.42) * 0.16 * z * (1.0 if i < N - 2 else 0.7))
	for f in range(a0, a0 + n):
		var p: Vector2 = P0.lerp(on.call(-1, f), smoothstep(f0 + 1.0, S[0].off - 1.0, f))
		for i in N:
			var push: float = PUSHES * sideways(S[i]) if i < N - 1 else 0.0; var w := smoothstep(S[i].on - 0.3 - push, S[i + 1].off + 0.6 - 0.5 * push if i < N - 1 else S[i].on + 7.0, f)
			if w > 0.0: p = p.lerp(on.call(i, f) if i < N - 1 else E, w)
		ph.append(p)
	var k: float = 24.0 * 24.0 / (CATCH / who.s); return held(ph, k, (k * 1.2) ** 2, PackedVector2Array(from.hips), PackedVector2Array([E, E, E, E]))

## A foot comes down as the hips are about in the middle between the two: a little sooner where they have run ahead of it, as out of a corner, a little later where they hang behind, as before a stop. Whatever comes after goes along with
## it, so that no other step has to make up for it. both: the part of a step with both feet on the floor; hots: how much each step hurries (then the rear foot leaves sooner).
static func _timed(pl: Dictionary, both: float, hots: Array) -> void:
	var S: Array = pl.steps; var N := S.size(); var a0 := int(pl.f0) - 3; var T := S.map(func(q: Dictionary) -> float: return q.time); _clock(S, T, both, hots)
	for turn_ in 5:
		var n: int = ceili(S[-1].on) + SETTLE + 5 - a0; var H := ground(pl, a0, n)
		for i in N - 1:
			var q: Dictionary = S[i]; var b: Vector2 = S[i - 1].at if i else pl.from[OTHER[q.k]]; var d: Vector2 = q.at - b; var x: float = q.on - a0; var j := int(x); var v := (H[j + 1] - H[j - 1]) * 0.5; var fast := v.dot(d.normalized())
			if (q.stride < 0.25 and q.aside < 0.6) or d.length() < 0.2 * TALL or fast < 0.012: continue
			var part := (H[j].lerp(H[j + 1], x - j) - b).dot(d) / d.length_squared(); var side := sideways(q); var least := lerpf(MEETS[0], 0.55, side); var by := ((least if part < least else MEETS[1] if part > MEETS[1] else part) - part) * d.length() / fast          # (to the side the hips have to be further over, or they would have to sink between the legs)
			var want: float = T[i] + 0.7 * clampf(by, -1.5, 1.5); T[i] = clampf(want, (1.0 - WAITS[0]) * float(q.time), (1.0 + WAITS[1] + 0.10 * side) * float(q.time))
			if i > 1: T[i - 1] = clampf(T[i - 1] + 0.6 * (want - T[i]), (1.0 - WAITS[0]) * float(S[i - 1].time), (1.0 + WAITS[1]) * float(S[i - 1].time))          # what one step cannot give the one before it does
		for round_ in 6:
			for i in range(1, N - 1): var beside: float = (T[i - 1] + T[i + 1]) * 0.5 if i > 1 else T[i + 1]; if i < N - 2 or T[i] < T[i + 1]: T[i] = clampf(T[i], EVEN[0] * beside, EVEN[1] * beside)
		_clock(S, T, both, hots)
	var n: int = ceili(S[-1].on) + SETTLE + 5 - a0; var H := ground(pl, a0, n)
	for i in range(1, N):          # ... and the other one leaves before the hips have gone further from it than a leg on its toes reaches, or they would have to drop
		var q: Dictionary = S[i]; var over := sideways(S[i - 1]); if S[i - 1].stride < 0.25 and over < 0.5: continue
		var least: float = S[i - 1].on + 0.125 * float(q.beat); var gone := func(f: float) -> Vector2: var j := clampi(int(f) - a0, 0, n - 2); return H[j].lerp(H[j + 1], f - a0 - j) - q.from
		while q.off > least and (gone.call(q.off) as Vector2).length() > lerpf(LEAVES, (0.86 if over < 0.5 else SIDE) * LEAVES, 1.0 if over >= 0.5 else sm(20.0, 60.0, rad_to_deg(absf((gone.call(q.off) as Vector2).angle_to(fwd(q.lay)))))): q.off -= 0.1

static func _clock(S: Array, T: Array, both: float, hots: Array) -> void:          # T: how long each step takes, the first one from when its foot leaves on
	for i in S.size(): var b: float = both * (1.0 - 0.22 * float(hots[i])); S[i].on = (S[i - 1].on + T[i]) if i else S[0].off + T[0] * (1.0 - both); S[i].off = S[i - 1].on + b * T[i] if i else S[0].off

## [step (rig m), frames a step] of what is asked for: a walk has a top speed, and near it the steps get shorter.
static func paced(U: float, beat: float, s: float) -> Array:
	var v := U * s * 24.0 / beat; var top := TOP * sqrt(s); var easy := EASY * top
	if v <= easy: return [U, beat]
	var go := easy + (top - easy) * (1.0 - exp(-(v - easy) / (top - easy))); U *= 1.0 - 0.10 * sm(easy, 1.1 * top, v); return [U, U * s * 24.0 / go]

static func _fast(p: Array, s: float) -> float: return p[0] * s * 24.0 / p[1]

## The list with n steps that begins with foot `first`, and what is wrong with it.
static func _build(c: Dictionary, first: String, n: int) -> Dictionary:
	var out: Dictionary = c.who.out; var line: Line = c.line; var from: Dictionary = c.from; var y0: float = c.y0; var end: float = c.end; var direct: bool = c.direct; var feet := []; var narrow := []; var aim := []
	for i in n: feet.append(first if i % 2 == 0 else OTHER[first]); narrow.append(1.0); aim.append(float(c.mid) if direct else line.head(line.long))
	var th := []; var w := []; var along := []; var unit := 0.0; var out0 := 0.0; var miss := []; var lies := {"l": from.ly, "r": from.ry}; var spun := []; var wide := []
	var m := PackedFloat64Array(); m.resize(n); m.fill(1.0); var hot: float = maxf(c.quick, c.late)          # m: a step against the first pace's
	var opens: bool = direct and n == 2 and absf(c.aside) > 0.7 and SIGN[first] == signf(c.aside) and line.long < OPEN * TALL          # one step aside, and the other foot after it
	for it in 14:
		# the body's turn at each landing: from the start as fast as feet may turn, from the end back the same way, and the two joined where the rest of the walk goes straight
		var A := []; var B := []; var ly := lies.duplicate(); B.resize(n)
		for i in n:
			var k: String = feet[i]; var prev: float = A[-1] if i else y0; var sg: float = SIGN[k]; var way := signf(aim[i] - prev) if aim[i] != prev else 1.0; var want: float = aim[i] + sg * out[k]; var most: float = ly[OTHER[k]] + way * (OPENS if sg == way else CLOSES)
			var t: float = (minf(want, most) if way > 0.0 else maxf(want, most)) - sg * out[k]
			if (t - prev) * way < 0.0: t = prev
			A.append(t); ly[k] = t + sg * out[k]
		B[n - 1] = end; B[n - 2] = end
		for i in range(n - 3, -1, -1):
			var k: String = feet[i]; var x: String = feet[i + 1]; var way := signf(B[i + 1] - aim[i]) if B[i + 1] != aim[i] else 1.0; var most: float = (OPENS if SIGN[x] == way else CLOSES) - way * (SIGN[x] * out[x] - SIGN[k] * out[k])
			B[i] = maxf(aim[i], B[i + 1] - most) if way > 0.0 else minf(aim[i], B[i + 1] + most)
		var join := -2; var least := INF
		for j in range(-1, n - 1):
			var x: String = feet[j + 1]; var o: String = OTHER[x]; var b0: float = A[j] if j >= 0 else y0; var stands: float = b0 + SIGN[o] * out[o] if j >= 0 else lies[o]; var way := signf(B[j + 1] - b0) if B[j + 1] != b0 else 1.0
			if absf(B[j + 1] - b0) >= 0.5 and (B[j + 1] + SIGN[x] * out[x] - stands) * way > (OPENS if SIGN[x] == way else CLOSES) + 0.5: continue
			var off := absf(j - n * 0.5) * 1e-4
			for i in n - 2: off += absf((A[i] if i <= j else B[i]) - aim[i])
			off += 4.0 * absf((A[n - 2] if n - 2 <= j else end) - end)          # both feet stand as he faces in the end
			if off < least: least = off; join = j
		if join == -2: return {}
		th = []
		for i in n: th.append(A[i] if i <= join else B[i])
		# how far the middle goes with each step: speed comes over two steps and goes over two; who is still turned away from the way, or pushes off to the side of his foot, goes little
		w = []; var cum := 0.0
		for i in n - 1:
			var g := 1.0
			if not direct:
				var o: String = OTHER[feet[i]]; var stands: float = th[i - 1] + SIGN[o] * out[o] if i else lies[o]; g = (1.0 - 0.86 * sm(12.0, 95.0, absf(th[i] - aim[i]))) * (1.0 - 0.60 * sm(40.0, 115.0, absf(aim[i] - stands)))
			elif absf(c.aside) > 0.5 and SIGN[feet[i]] != signf(c.aside): g = lerpf(1.0, 0.2, c.aside * c.aside)          # to the side one foot goes ahead and the other comes after
			if along.size(): var bent: float = maxf(line.sharp(along[i]), 0.8 * line.sharp((along[i] + (along[i - 1] if i else 0.0)) * 0.5)); g *= minf(1.0 - 0.40 * sm(20.0, 110.0, bent), sqrt(SIDEWAYS * 0.76 * c.who.s / deg_to_rad(maxf(bent, 1.0))) / _fast(line.pace(along[i]), c.who.s))          # slower round a corner, the more so the faster he comes
			var q: float = (FIRST - 0.18 * c.quick if cum < 0.3 else 0.95 - 0.15 * c.quick if cum < 1.2 else 1.0 - 0.06 * c.quick if cum < 2.1 else 1.0) * g * narrow[i]; w.append(q); cum += q
		if not direct: for i in range(1, n - 2): w[i] = maxf(w[i], 0.86 * minf(w[i - 1], w[i + 1]) * (1.0 - 0.7 * sm(8.0, 30.0, absf(th[i] - aim[i])) * (1.0 - sm(15.0, 40.0, line.sharp(along[i]) if along.size() else 0.0))))          # no short step between two longer ones, unless he turns with it
		if not direct and along.size():          # nobody takes his speed off before a corner, or gathers it after one, in one step
			for i in range(n - 4, -1, -1): w[i] = minf(w[i], w[i + 1] + lerpf(1.0 - 0.72 * sm(15.0, 45.0, line.sharp(along[i + 1])), 0.24, hot))
			for i in range(2, n - 1): w[i] = minf(w[i], w[i - 1] + lerpf(1.0 - 0.78 * sm(15.0, 45.0, maxf(line.sharp(along[i - 1]), maxf(absf(th[i] - th[i - 1]), absf(th[i - 1] - th[i - 2])))), 0.18, hot))
		cum = 0.0; w.append(0.0)
		for i in range(n - 2, -1, -1): w[i] = minf(w[i], c.brake + maxf(0.32, 1.0 - c.brake) * w[i + 1]); cum += w[i] * m[i]          # who is about to stop, or to turn on the spot, steps shorter, and begins with it the earlier the faster he goes
		var free := 0.0; var own := []          # what is too long or too short for the way is made up by the first, the last and the turning steps; the others are the person's own
		for i in n: own.append(w[i] > 0.92 or (i > 0 and i < n - 3 and absf(th[i] - aim[i]) < 12.0)); free += w[i] * m[i] if own[i] else 0.0
		if free > 0.0 and cum - free > 0.05:
			var z := clampf((line.long / clampf(line.long / cum, 0.98 * c.U, 1.02 * c.U) - free) / (cum - free), lerpf(0.74, 0.94, hot), lerpf(1.15, 1.0, hot)); cum = 0.0
			for i in n: w[i] = w[i] if own[i] else minf(0.97, w[i] * z); cum += w[i] * m[i]
		var kept: Array = c.kept; if kept.size() and kept.size() > n - 3: return {}
		for i in kept.size(): cum -= w[i] * m[i]
		unit = (line.long - (kept[-1] if kept.size() else 0.0)) / maxf(cum, 1e-6); along = []; var x0 := 0.0
		for i in n - 1: x0 = kept[i] if i < kept.size() else x0 + w[i] * m[i] * unit; along.append(x0)
		along.append(x0); var longer := 0.0
		for i in n: var z := float(line.pace(along[i])[0]) / float(c.paces[0][0]); longer = maxf(longer, absf(z - m[i])); m[i] = z          # (it counts from the next round on, so there has to be one)
		var next := aim.duplicate()
		if not direct:
			for i in n - 1: next[i] = line.head(along[i])
			next[n - 1] = end
		# legs do not cross, and nobody makes his longest step out of a turn
		var lay := {"l": from.l, "r": from.r}; miss = []; wide = []; var long := []; var done := 0.0; out0 = 0.0; var apart_ := []; spun = []
		for i in n:
			var k: String = feet[i]; var turned := 0.0 if direct else sm(12.0, 60.0, absf(th[i] - line.head(along[mini(i, n - 2)]))); var by: float = th[i] - (th[i - 1] if i else y0); var p: Vector2 = line.at(along[i]) + left(th[i]) * SIGN[k] * lerpf(c.who.track * 0.5, TURNED * 0.1, turned) if i < n - 2 else c.to + left(end) * SIGN[k] * c.who.stand
			if i == 0: out0 = p.distance_to(lay[k])
			apart_.append(p.distance_to(lay[OTHER[k]])); spun.append(turned)
			var d: Vector2 = p - lay[OTHER[k]]; var on := d.dot(fwd(th[i])) / TALL; wide.append(sqrt((on / (0.50 if on > 0.0 else 0.28)) ** 2 + (d.dot(left(th[i])) / TALL / (OPEN + 0.10 if opens else 0.27)) ** 2)); miss.append(maxf(0.0, OWN - d.dot(left(lerpf(th[i - 1] if i else y0, th[i], LANDS))) * SIGN[k] - (WIDER * sm(3.0, 14.0, absf(by)) if signf(by) == SIGN[k] else 0.0))); long.append(maxf(d.dot(fwd(th[i])), 0.0 if direct else d.dot(fwd(line.head(along[i])))) / maxf(1e-6, unit * m[i] * minf(0.86 if done < 0.3 else 0.98 if done < 1.1 else 1.06, 1.12 * (c.brake + maxf(0.32, 1.0 - c.brake) * w[i + 1]))) if i < n - 1 else 0.0); lay[k] = p
			if i < n - 1: done += w[i] * m[i]
		if it > 1:
			for i in n - 1:
				if long[i] > 1.02: narrow[i] = maxf(0.3, narrow[i] * maxf(0.8, 1.0 / long[i]))
				if wide[i] > 1.02: narrow[i] = maxf(0.15, narrow[i] * maxf(0.75, 1.0 / wide[i]))
				if miss[i] > SPARE: narrow[i] = maxf(0.15, narrow[i] * (1.0 - minf(0.5, (miss[i] - SPARE) * 2.2 + 0.02)))
		var even := true
		if it > 1 and not direct:          # out of a turn every step goes a little further than the one before it
			for i in range(2, n - 3):
				if maxf(spun[i - 1], spun[i - 2]) < 0.05: continue
				if apart_[i] < 0.98 * apart_[i - 1]: even = false; narrow[i - 1] = maxf(0.12, narrow[i - 1] * maxf(0.75, 0.97 * apart_[i] / apart_[i - 1]))
				elif apart_[i] > GROWS * apart_[i - 1] + 0.05: even = false; narrow[i] = maxf(0.6, narrow[i] * maxf(0.85, (GROWS * apart_[i - 1] + 0.04) / apart_[i]))
		var moved := 0.0
		for i in n: moved = maxf(moved, absf(next[i] - aim[i]))
		if moved < 0.5 and longer < 0.02 and wide.max() < 1.04 and miss.max() < SPARE + 0.002 and long.max() < 1.04 and even: break
		aim = next
	var q: float = unit / c.U; var far: float = unit / maxf(c.U * (1.03 - 0.03 * hot), minf(FAR * TALL, c.U * (1.06 - 0.06 * hot))); if opens: far = minf(1.0, far); q = 1.0; out0 = 0.0
	var cost := ((far - 1.0) * 17.0) ** 2 if far > 1.0 else (maxf(0.0, 1.0 - q) * SHORT * (lerpf(0.4, 1.0, sm(0.8, 2.8, line.long / c.U)) if direct else 1.0)) ** 2; cost += 0.33 * n + (maxf(0.0, out0 / c.U - FIRST - 0.06) * 9.0) ** 2          # nobody lunges out of standing
	if not direct: cost += 8.0 * c.late * maxf(0.0, w[n - 2] / c.brake - 1.0)          # who comes fast rather takes one step more than long ones as he stops
	for i in n: cost += (60.0 if i < n - 1 else 90.0) * maxf(0.0, miss[i] - SPARE * 0.7) + 14.0 * maxf(0.0, wide[i] - 1.03)          # legs reach less far to the side and back than ahead
	cost += 0.12 * maxf(0.0, absf(th[n - 2] - end) - 4.0) + maxf(0.0, absf(th[n - 2] - end) - 14.0)
	var by: float = (end if direct else line.head(0.0)) - y0; var rest: float = end - (th[n - 3] if n > 2 else y0)
	if SIGN[first] != signf(by): cost += 3.0 * sm(18.0, 50.0, absf(by))          # the inside foot goes first, the surer the further he turns
	if SIGN[feet[n - 2]] != signf(rest): cost += 0.4 * sm(10.0, 40.0, absf(rest)) * sm(0.05, 0.6, line.long)          # (on the spot the foot that opened closes, and no other step is made for it)
	cost += 3.4 * sm(LOADED[0], LOADED[1], _borne(from) * SIGN[first])          # who stands on one leg goes with the other one
	if first != c.who.first: cost += 0.25 if absf(by) < 20.0 and not (direct and absf(c.aside) > 0.3) else 0.05
	if direct and SIGN[first] != signf(c.aside): cost += 0.4 * sm(0.3, 0.8, absf(c.aside))          # who steps aside opens with the foot of that side; drawing the other one in first is a step for nothing
	return {"cost": cost, "feet": feet, "turn": th, "along": along, "unit": unit, "w": w, "narrow": narrow, "miss": miss, "aim": aim, "m": m}

## How far the hips are over one of the two feet somebody stands on: + the left one, rig m from the middle.
static func _borne(from: Dictionary) -> float: var d: Vector2 = from.l - from.r; return (from.hips[3] - (from.l + from.r) * 0.5).dot(d.normalized())

## How near the middle lines of two feet lie, heel to toe.
static func apart(p: Vector2, y: float, q: Vector2, z: float) -> float:
	var a := fwd(y); var b := fwd(z); var c := Geometry2D.get_closest_points_between_segments(p - a * 0.045, p + a * 0.165, q - b * 0.045, q + b * 0.165); return c[0].distance_to(c[1])

## How far the arms swing with a step, and the chest against the hips: 1 at the usual pace. Who strolls hardly swings them, who hurries does; in steps back they go the other way round, less far, and to the side and in turning they still answer
## the weight that goes from foot to foot.
static func swing(q: Dictionary) -> float: return q.sways
static func _sways(q: Dictionary, beat: float) -> float:
	var slow := minf(1.0, beat / float(q.beat)); return float(q.pace) ** 0.85 - 0.62 * clampf(-float(q.stride) / 0.6, 0.0, 1.0) * slow + lerpf(0.34, 0.62, q.aside) * slow * (1.0 - sm(0.10, 0.40, absf(q.stride))) * minf(1.0, float(q.go) / (0.7 * float(q.U)))

# ---------------------------------------------------------------- sums

static func soft(v: PackedFloat64Array, wide: float) -> PackedFloat64Array:
	var r := ceili(wide * 2.5); var g := PackedFloat64Array(); var n := v.size(); var out := PackedFloat64Array(); out.resize(n); for i in range(-r, r + 1): g.append(exp(-0.5 * (i / wide) ** 2))
	for i in n:
		var a := 0.0; var b := 0.0
		for q in range(maxi(0, i - r), mini(n, i + r + 1)): var k := g[q - i + r]; a += v[q] * k; b += k
		out[i] = a / b
	return out

## Places x with x - k x'' near `ph` and little jerk; the first and the last ones are given. Seven diagonals, solved by a banded root.
static func held(ph: PackedVector2Array, k: float, mu: float, first: PackedVector2Array, last: PackedVector2Array) -> PackedVector2Array:
	var n := ph.size(); var M: Array[PackedFloat64Array] = []; var bx := PackedFloat64Array(); var by := PackedFloat64Array(); bx.resize(n); by.resize(n); var a := first.size(); var e := n - last.size()
	for d in 4: var z := PackedFloat64Array(); z.resize(n); M.append(z)
	var fall := [-k, 1.0 + 2.0 * k, -k]; var jerk := [-1.0, 3.0, -3.0, 1.0]
	for f in range(1, n - 1):
		for i in 3:
			bx[f - 1 + i] += fall[i] * ph[f].x; by[f - 1 + i] += fall[i] * ph[f].y
			for q in range(i, 3): M[q - i][f - 1 + i] += fall[i] * fall[q]
	for f in n - 3: for i in 4: for q in range(i, 4): M[q - i][f + i] += mu * jerk[i] * jerk[q]
	var X := PackedVector2Array(); X.resize(n); for i in a: X[i] = first[i]
	for i in range(e, n): X[i] = last[i - e]
	for i in range(a, e):
		for d in range(1, 4):
			if i - d >= 0 and i - d < a: bx[i] -= M[d][i - d] * X[i - d].x; by[i] -= M[d][i - d] * X[i - d].y
			if i + d >= e and i + d < n: bx[i] -= M[d][i] * X[i + d].x; by[i] -= M[d][i] * X[i + d].y
	for j in range(a, e):
		var s := M[0][j]
		for d in range(1, 4): if j - d >= a: s -= M[d][j - d] ** 2
		s = sqrt(s); M[0][j] = s
		for d in range(1, 4):
			if j + d >= e: break
			var v := M[d][j]
			for p in range(1, 4 - d): if j - p >= a: v -= M[p][j - p] * M[d + p][j - p]
			M[d][j] = v / s
	for j in range(a, e):
		for d in range(1, 4): if j - d >= a: bx[j] -= M[d][j - d] * bx[j - d]; by[j] -= M[d][j - d] * by[j - d]
		bx[j] /= M[0][j]; by[j] /= M[0][j]
	for j in range(e - 1, a - 1, -1):
		for d in range(1, 4): if j + d < e: bx[j] -= M[d][j] * bx[j + d]; by[j] -= M[d][j] * by[j + d]
		bx[j] /= M[0][j]; by[j] /= M[0][j]; X[j] = Vector2(bx[j], by[j])
	return X

## Through the keys [places, values], smooth and never beyond them.
static func along(keys: Array, x: float) -> float:
	var K: Array = keys[0]; var V: Array = keys[1]; var last := K.size() - 1; x = clampf(x, K[0], K[last]); var i := 0
	while i < last - 1 and x >= K[i + 1]: i += 1
	var h: float = K[i + 1] - K[i]; var t: float = (x - K[i]) / h; var u: float = 1.0 - t; var m: float = (V[i + 1] - V[i]) / h
	return V[i] * (1.0 + 2.0 * t) * u * u + _slope(K, V, i, m, last) * h * t * u * u + V[i + 1] * t * t * (3.0 - 2.0 * t) - _slope(K, V, i + 1, m, last) * h * t * t * u
static func _slope(K: Array, V: Array, q: int, m: float, last: int) -> float:
	if q == 0 or q == last: return m
	var a: float = (V[q] - V[q - 1]) / (K[q] - K[q - 1]); var b: float = (V[q + 1] - V[q]) / (K[q + 1] - K[q]); return 0.0 if a * b <= 0.0 else 2.0 * a * b / (a + b)
