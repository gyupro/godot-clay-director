## The steps of somebody who walks in a captured shot, found without seeing the feet: the head is lowest just after a heel comes down
## and highest over the standing leg, so its rise and fall gives the times; which foot it was comes from the ankles, as far as they are seen.
##
##   Steps.usual(...): where no rhythm can be read
##   Steps.landings(p.eyes, p.joints.l_ankle, p.joints.r_ankle, f0, f1, 24.0) -> {land: [[frame, "l" or "r"], ...], beat, share, sure, from, to}
##
## Points are [x, y, z] in metres (Y up) or null, one for each frame. land is empty for somebody who does not walk: too slow, too short, or without a
## steady rise and fall (share, 0 to 1, of the movement that one rhythm explains). sure: how clearly left and right were told apart, 0 = guessed.
## from, to: the frames the walk lasts, f0 and f1 for somebody who walks all through; who stands first or stops has them inside. Of several walks in the frames asked for the longest is taken:
## parts() gives the frames of each walk when somebody stops and goes on, to ask for one after the other.   AGPL-3.0-or-later
extends RefCounted

const SLOW := 0.4            # m/s: slower is no walk
const SLOWED := [1.45, 2.1, 3.0]   # ... but who goes slowly, or is filmed in slow motion, still makes steps: the same rhythm is looked for with the time so many times as fast
const EASY := 0.75           # m/s: nobody is looked at like that who goes faster
const STEPS_OF := [0.28, 0.95]     # m: how long a step of a body of 1.70 m is then
const BEAT := [0.32, 0.85]   # s from step to step
const STEADY := 0.80
const LIKELY := 0.60         # enough where the same person's beat is known from another walk of the shot, and this one has it too
const EARLY := 0.035         # s the heel is down before the head is lowest
const MOVES := 0.30          # m/s: from here on somebody who stood is on the way
const FULL := 0.4            # of the pace most of the walk has: slower is setting off or stopping, without the walk's rhythm

## known: the beat (frames) of another walk of theirs, 0 = none; then a less steady rhythm close to it will do.
static func landings(head: Array, left: Array, right: Array, f0: int, f1: int, fps := 24.0, known := 0.0) -> Dictionary:
	var out := _landings(head, left, right, f0, f1, fps, known)
	if out.land.size() >= 3: return out
	for by: float in SLOWED:
		var got := _landings(head, left, right, f0, f1, fps * by, known)
		if got.land.size() < 3 or got.share <= out.share: continue
		var at := _filled(head, got.from, got.to - got.from)
		if at.size() < 2: continue
		var way := at[-1] - at[0]; var pace: float = Vector2(way.x, way.z).length() / (at.size() - 1); var long: float = pace * got.beat
		if pace * fps < EASY and long > STEPS_OF[0] and long < STEPS_OF[1]: out = got
	return out
static func _landings(head: Array, left: Array, right: Array, f0: int, f1: int, fps: float, known: float) -> Dictionary:
	var none := {"land": [], "beat": 0.0, "share": 0.0, "sure": 0.0, "from": f0, "to": f1}; var n := f1 - f0; var at := _filled(head, f0, n)
	if at.is_empty() or n < fps * 1.0: return none
	var part := _going(at, fps); var g0: int = part[0]; var g1: int = part[1]; var h0: int = part[2]; var h1: int = part[3]; var long := h1 - h0          # g: on the way, h: at full pace, where the rhythm is read
	if long < fps * 1.0: return none
	var edge := maxi(2, roundi(fps * 0.25)); var way := _mean(at, h1 - edge, h1) - _mean(at, h0, h0 + edge); way.y = 0.0
	if way.length() < SLOW * (long - edge) / fps: return none
	way = way.normalized(); var y := PackedFloat64Array()
	for p: Vector3 in at: y.append(p.y)
	var fine := _soft(y, 0.05 * fps); var coarse := _soft(y, 0.29 * fps); var bob := PackedFloat64Array(); var all := 0.0
	for i in n: bob.append(fine[i] - coarse[i]); all += bob[i] * bob[i] if i >= h0 and i < h1 else 0.0
	if all < 1e-9: return none
	var best := 0.0; var beat := 0.0; var low := 0.0; var t: float = maxf(BEAT[0] * fps, 0.85 * known); var slowest: float = minf(BEAT[1] * fps, 1.15 * known) if known > 0.0 else BEAT[1] * fps
	while t <= slowest:
		var c := 0.0; var s := 0.0
		for i in range(h0, h1): c += bob[i] * cos(TAU * i / t); s += bob[i] * sin(TAU * i / t)
		var share := sqrt((c * c + s * s) / (all * long * 0.5))
		if share > best: best = share; beat = t; low = fposmod(atan2(s, c) / TAU * t + t * 0.5, t)
		t += 0.01 * fps
	if best < (LIKELY if known > 0.0 else STEADY): none.share = best; return none
	var times := []; var k := low
	while k < g0 + (0.15 * beat if g0 > 0 else 0.0): k += beat          # who stood first lands for the first time half a step or more after setting off
	while k < g1:          # each step by itself: the lowest place near where the rhythm has it
		var a := maxi(1, ceili(k - 0.25 * beat)); var b := mini(n - 2, floori(k + 0.25 * beat)); var here := k
		if a <= b:
			var m := a
			for i in range(a, b + 1): if bob[i] < bob[m]: m = i
			var u := bob[m - 1]; var w := bob[m + 1]; var bend := u - 2.0 * bob[m] + w
			if bob[m] <= u and bob[m] <= w: here = m + (clampf(0.5 * (u - w) / bend, -0.5, 0.5) if bend > 1e-12 else 0.0)
		times.append(here); k += beat
	if times.size() > 2 and g0 > 0 and times[0] < h0 + 0.75 * beat: times[0] = times[1] - beat          # setting off and stopping the body sinks and leans too: there the rhythm says more than the lowest place
	if times.size() > 2 and g1 < n and times[-1] > h1 - 0.25 * beat: times[-1] = times[-2] + beat
	var sum := 0.0; var size := 0.0          # the foot that lands is the one ahead
	var off := 0.0; var seen := 0          # off: how far before the head the feet are read on the whole
	var alone := func(f: int, foot: Array) -> float: return (_v(foot[f0 + f]) - at[f]).dot(way)
	for foot: Array in [left, right]: for f in range(g0, g1): if foot[f0 + f] != null: off += alone.call(f, foot); seen += 1
	off = off / seen if seen > 7 else 0.0
	for i in times.size():
		for f in range(roundi(times[i]) - 2, roundi(times[i]) + 3):
			if f < 0 or f >= n or (left[f0 + f] == null and right[f0 + f] == null): continue
			var ahead: float = alone.call(f, left) - off if right[f0 + f] == null else off - alone.call(f, right) if left[f0 + f] == null else (_v(left[f0 + f]) - _v(right[f0 + f])).dot(way)          # one foot seen without the other is ahead of the body or behind it: feet that are seen now and then are seldom seen both at once
			sum += ahead * (1.0 if i % 2 == 0 else -1.0); size += absf(ahead)
	var land := []
	for i in times.size(): land.append([f0 + times[i] - EARLY * fps, "l" if (i % 2 == 0) == (sum >= 0.0) else "r"])
	return {"land": land, "beat": beat, "share": best, "sure": absf(sum) / size if size > 0.0 else 0.0, "from": f0 + g0, "to": f0 + g1}

## The steps of somebody who clearly walks, in a piece too short for a rhythm or without one: nobody goes at a walker's pace on feet that hang behind. How long a step takes is known from the pace and the size of the body; when it lands and which foot
## it is, from what was seen of the ankles (the foot in front, the foot in the air) and from the head. As landings() gives it, share 0; empty for somebody who does not go further than about a step.
## Who goes slower than BRISK takes longer steps than the pace says, up to SLOWEST: nobody shuffles along by hand's breadths, and in slow motion a step takes as long as it was slowed. Where both ankles were seen for longer than a step they say how long.
const BRISK := 0.6           # m/s
const CREEPS := 0.12         # m/s: slower is no going
const LEAST := 0.38          # m: the shortest step of a body of 1.70 m that goes somewhere
const SLOWEST := 1.6         # s from step to step
const USUAL := [0.95, 0.70]  # steps a second of a body of 1.70 m: at the least, and more for every m/s
static func usual(head: Array, left: Array, right: Array, f0: int, f1: int, fps := 24.0, height := 1.70) -> Dictionary:
	var none := {"land": [], "beat": 0.0, "share": 0.0, "sure": 0.0, "from": f0, "to": f1}; var n := f1 - f0; var at := _filled(head, f0, n)
	if at.is_empty() or n < fps * 0.3: return none
	var part := _going(at, fps); if part[1] - part[0] < 0.5 * n: part = _going(at, fps * 2.1)          # (who goes so slowly that it counts as rest)
	var g0: int = part[0]; var g1: int = part[1]; var h0: int = part[2]; var h1: int = part[3]; var edge := maxi(1, roundi(fps * 0.1))
	if h1 - h0 < fps * 0.3: return none
	var way := _mean(at, h1 - edge, h1) - _mean(at, h0, h0 + edge); way.y = 0.0; var pace := way.length() * fps / (h1 - h0 - edge)
	if pace < CREEPS or (pace < BRISK and pace * (h1 - h0) / fps < LEAST * height / 1.70): return none
	way = way.normalized(); var big := sqrt(height / 1.70); var beat: float = clampf(fps * big / (USUAL[0] + USUAL[1] * pace / big), BEAT[0] * fps, BEAT[1] * fps); if pace < BRISK: beat = clampf(LEAST * height / 1.70 / pace * fps, beat, SLOWEST * fps)
	var y := PackedFloat64Array()
	for p: Vector3 in at: y.append(p.y)
	var fine := _soft(y, 0.05 * fps); var coarse := _soft(y, 0.29 * fps); var rows := []          # [frame, how far the left foot is ahead of the right one or null, how much higher it is or null, the head's rise and fall]
	var off := 0.0; var seen := 0
	for foot: Array in [left, right]: for f in range(g0, g1): if f0 + f < foot.size() and foot[f0 + f] != null: off += (_v(foot[f0 + f]) - at[f]).dot(way); seen += 1
	off = off / seen if seen > 7 else 0.0; var both := []          # feet that stay side by side make no steps, whatever carries them
	for f in range(g0, g1): if f0 + f < left.size() and f0 + f < right.size() and left[f0 + f] != null and right[f0 + f] != null: both.append((_v(left[f0 + f]) - _v(right[f0 + f])).dot(way))
	both.sort(); if both.size() > 0.4 * (g1 - g0) and both.size() > maxf(7.0, 1.3 * beat) and both[int(0.9 * (both.size() - 1))] - both[int(0.1 * (both.size() - 1))] < 0.25: return none
	for f in range(g0, g1):
		var l: Variant = left[f0 + f] if f0 + f < left.size() else null; var r: Variant = right[f0 + f] if f0 + f < right.size() else null; var d: Variant = null; var up: Variant = null
		if l != null and r != null: d = (_v(l) - _v(r)).dot(way); up = _v(l).y - _v(r).y
		elif l != null: d = 2.0 * ((_v(l) - at[f]).dot(way) - off)
		elif r != null: d = -2.0 * ((_v(r) - at[f]).dot(way) - off)
		rows.append([float(f), d, up, fine[f] - coarse[f]])
	var best := -INF; var first := 0.0; var clear := 0.0; var beats := [beat]; var usual_ := beat
	if pace < BRISK and both.size() > 1.2 * beat: for i in range(1, 12): var longer := beat * pow(1.08, i); if longer <= SLOWEST * fps and longer * pace / fps < 0.75 * height / 1.70: beats.append(longer)
	for long: float in beats: for i in int(8.0 * long):          # the left foot lands at t
		var t := 0.25 * i; var sums := [0.0, 0.0, 0.0]; var own := [0.0, 0.0, 0.0]; var has := [0, 0, 0]; var like := [0.0, 0.0, 0.0]
		for q: Array in rows:
			var u: float = PI * (q[0] - t) / long; var by := [cos(u), -sin(u), -cos(2.0 * (u - PI * EARLY * fps / long))]
			for c in 3: if q[c + 1] != null: sums[c] += float(q[c + 1]) * by[c]; own[c] += float(q[c + 1]) ** 2; like[c] += by[c] ** 2; has[c] += 1
		var sum := 0.0
		for c in 3: sum += sums[c] / sqrt(maxf(1e-12, own[c] * like[c])) * minf(1.0, has[c] / long) * [1.0, 1.0, 0.5][c]
		if long > usual_: sum -= 0.10 * log(long / usual_)
		if sum > best: best = sum; first = t; beat = long; clear = clampf(sums[0] / sqrt(maxf(1e-12, own[0] * like[0])), 0.0, 1.0) * minf(1.0, has[0] / long)
	var land := []; var k := first - 2.0 * beat; var left_ := true
	while k < g1:
		if k >= g0 + (0.15 * beat if g0 > 0 else 0.0): land.append([f0 + k, "l" if left_ else "r"])
		k += beat; left_ = not left_
	return {"land": land, "beat": beat, "share": 0.0, "sure": clear, "from": f0 + g0, "to": f0 + g1}

## Frames f0 .. f1 cut in the middle of every rest between two walks: [[first, end), ...], one part when there is no such rest. A walk is a second long and half a metre far; a rest lasts 0.7 s, so that each part has some of it.
static func parts(head: Array, f0: int, f1: int, fps := 24.0) -> Array:
	var out := []; var from := f0; var at := _filled(head, f0, f1 - f0); var last := []
	if at.size():
		for q: Array in _stretches(at, fps)[0]:
			var way := at[q[1] - 1] - at[q[0]]
			if q[1] - q[0] < fps or Vector2(way.x, way.z).length() < 0.5: continue
			if last.size() and q[0] - last[1] >= 0.7 * fps: var cut: int = f0 + (last[1] + q[0]) / 2; out.append([from, cut]); from = cut
			last = q
	out.append([from, f1]); return out

## The longest stretch in which the head is on its way, and the part of it at full pace: [first, end, first, end). A stop of less than half a second does not end it, and what starts or ends within 0.3 s of the shot's edge goes on beyond it.
static func _going(at: PackedVector3Array, fps: float) -> Array:
	var n := at.size(); var got := _stretches(at, fps); var fast: PackedFloat64Array = got[1]; var best := [0, 0]
	for q: Array in got[0]: if q[1] - q[0] > best[1] - best[0]: best = q
	if best[1] == 0: return [0, 0, 0, 0]
	var own := fast.slice(best[0], best[1]); own.sort(); var pace := FULL * own[int(own.size() * 0.7)]; var h: Array = best.duplicate()
	while h[0] < h[1] and fast[h[0]] < pace: h[0] += 1
	while h[1] > h[0] and fast[h[1] - 1] < pace: h[1] -= 1
	for q: Array in [best, h]:
		if q[0] < 0.3 * fps: q[0] = 0
		if n - q[1] < 0.3 * fps: q[1] = n
	return best + h

## [every stretch in which the head is on its way, its speed (m/s) in each frame]
static func _stretches(at: PackedVector3Array, fps: float) -> Array:
	var n := at.size(); var x := PackedFloat64Array(); var z := PackedFloat64Array(); var all := []; var open := -1; var last := -1; var d := maxi(1, roundi(0.08 * fps)); var fast := PackedFloat64Array()
	for p: Vector3 in at: x.append(p.x); z.append(p.z)
	x = _soft(x, 0.10 * fps); z = _soft(z, 0.10 * fps)
	for i in n: var a := maxi(0, i - d); var b := mini(n - 1, i + d); fast.append(Vector2(x[b] - x[a], z[b] - z[a]).length() * fps / maxi(1, b - a))
	for i in n + 1:
		if i < n and fast[i] > MOVES: open = i if open < 0 else open; last = i
		elif open >= 0 and (i == n or i - last > 0.5 * fps):
			all.append([open, last + 1]); open = -1
	return [all, fast]

static func _v(p: Variant) -> Vector3: return p if p is Vector3 else Vector3(p[0], p[1], p[2])
static func _mean(at: PackedVector3Array, a: int, b: int) -> Vector3:
	var s := Vector3.ZERO
	for i in range(a, b): s += at[i]
	return s / (b - a)
## Frames f0 .. f0 + n - 1, gaps bridged straight; empty when less than 60 % is known.
static func _filled(points: Array, f0: int, n: int) -> PackedVector3Array:
	var out := PackedVector3Array(); var known := []
	for i in n: if f0 + i < points.size() and points[f0 + i] != null: known.append(i)
	if known.size() < 0.6 * n or known.size() < 2: return out
	var j := 0
	for i in n:
		while j < known.size() - 1 and known[j + 1] <= i: j += 1
		var a: int = known[j]; var b: int = known[mini(j + 1, known.size() - 1)]; var u := 0.0 if i <= a or a == b else float(i - a) / (b - a); out.append(_v(points[f0 + a]).lerp(_v(points[f0 + b]), clampf(u, 0.0, 1.0)))
	return out
static func _soft(x: PackedFloat64Array, wide: float) -> PackedFloat64Array:
	var out := PackedFloat64Array(); var n := x.size(); var r := ceili(wide * 3.5)
	for i in n:
		var s := 0.0; var w := 0.0
		for j in range(maxi(0, i - r), mini(n, i + r + 1)): var g := exp(-0.5 * pow((i - j) / wide, 2.0)); s += g * x[j]; w += g
		out.append(s / w)
	return out
