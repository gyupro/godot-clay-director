extends RefCounted
## What hips, chest and head do in a walk. A camera sees feet and head well and the trunk under clothes badly; fitted to it, hips and chest turn as one plank and the knees never straighten. From when each foot
## lands, the trunk of a walker is known: the hips go over the standing foot and rise there, the free side sinks a little, the side whose foot lands is ahead, the chest turns against the hips, and the head stays
## quiet. What is slower than a stride (the way, where somebody turns or leans) stays as it was measured, and so does the head's direction.   AGPL-3.0-or-later (not in CozyClay)
##
##   Gait.apply(rows, steps, {"scale": s, "leg": rig m, "fps": 24.0, "seed": 1, "hips": Callable(row) -> [left, right hip joint]})
##   rows: [x, y, z (rig m), yaw, pitch, roll, spine_yaw, spine_pitch, spine_roll, head_yaw, head_pitch, head_roll] a frame (degrees; + is to the left, forward, left side up), changed in place
##   steps: {"l": [[first frame, last frame, ankle on the floor], ...], "r": ...} as perform.gd reads them. Sizes are for a step of 0.70 m and go with the step.
const WALK := 0.70
const SWAY := 0.021          # m to each side
const RISE := 0.021          # m over and under the middle
const TURN := 4.6            # deg, hips
const AGAINST := 3.2         # deg, chest, the other way
const LIST := 4.0            # deg, the free side sinks
const OVER := 1.4            # deg, the chest leans to the standing side
const NOD := 0.9             # deg, forward and back
const ASIDE := 9.0           # deg that the hips point away from the way at most, softly
const STANDING := 0.999      # the standing leg's length as the hips pass over the foot, a straight one being 1 (5 degrees of knee; the head, the breath and the soft edges take two or three more)
const LANDING := 0.9985      # ... as the heel comes down in front
const HEEL := [0.023, 0.014] # m: a foot that comes down on its heel has the ankle so far behind and above where it is when the foot lies flat
const ROUND := 5.0           # frames
const KEEP_WAY := 0.020      # m: how far the measured way has to leave its mean over a stride to be a corner or a stop and no swaying
const KEEP_TURN := 6.0       # deg, the same for turns and leans
const WAVES := [0.025, 9.0]  # m, deg: more than that comes back in no stride (in a short piece in which somebody stops, the stop itself was taken for the wave, and the body ran 14 cm beside the picture)
const LEAST := 0.17          # s from one landing to the next: quicker nobody walks
const LOW := [0.16, 0.07]     # m: hips that much lower than they are most of the time (first: sitting or half way up, second: up)
const GOING := [0.25, 0.80]  # m/s: below the first nobody walks, from the second on all of it holds
const TARDY := 0.85          # s from step to step: with steps that take longer (slow motion) these paces are as much slower

static func apply(rows: Array, steps: Dictionary, o: Dictionary) -> void:
	var n := rows.size(); var fps: float = o.get("fps", 24.0); var s: float = o.scale; var lands := landings(steps, n)
	if lands.size() < 2 or n < 12: return
	var rng := RandomNumberGenerator.new(); rng.seed = int(o.get("seed", 0)); var own := func() -> float: return rng.randf_range(0.86, 1.14)
	var gaps := []; for i in range(1, lands.size()): gaps.append(lands[i][0] - lands[i - 1][0])
	gaps = gaps.filter(func(g: float) -> bool: return g >= LEAST * fps); gaps.sort()          # both feet that come down together (somebody comes into sight, or hops) are no step
	if gaps.is_empty(): return
	var usual: float = gaps[(gaps.size() - 1) / 2]; gaps = gaps.filter(func(g: float) -> bool: return g < 2.5 * usual)          # who stops and goes on has a long gap that is no step
	var beat: float = gaps.reduce(func(t: float, g: float) -> float: return t + g, 0.0) / gaps.size(); var stride := maxi(8, roundi(2.0 * beat)); var slowed := maxf(1.0, beat / fps / TARDY); var ph := phase(lands, n, beat)
	var slow := []; var walks := Vector2i(int(lands[0][0] - beat), int(lands[-1][0] + beat))
	for c in 12:
		var v := PackedFloat64Array(rows.map(func(r: PackedFloat64Array) -> float: return r[c])); var mean_ := _slow(v, stride); slow.append(mean_ if c == 1 or c > 8 else _kept(v, mean_, ph, walks, KEEP_WAY / s if c < 3 else KEEP_TURN, WAVES[0] / s if c < 3 else WAVES[1]))
	var going := PackedFloat64Array(); var way := PackedFloat64Array(); var far := 0.0; var walked := 0
	for i in n:
		var a := maxi(0, i - 3); var b := mini(n - 1, i + 3); var d := Vector2(slow[0][b] - slow[0][a], slow[2][b] - slow[2][a]) * s / (b - a) * fps; going.append(smoothstep(GOING[0], GOING[1], d.length() * slowed))
		if d.length() * slowed > 0.2: far += d.length(); walked += 1
		var to := rad_to_deg(atan2(d.x, d.y)) if d.length() * slowed > 0.2 else float(slow[3][i]); way.append(to)
	var step := clampf(far / maxi(1, walked) * beat / fps, 0.2, 1.0); var big := step / WALK * float(o.get("amount", 1.0))
	var sway: float = SWAY * own.call() * lerpf(1.0, big, 0.3) / s; var rise: float = RISE * big * big * own.call() / s; var turn: float = TURN * big * own.call(); var against: float = AGAINST * big * own.call(); var list: float = LIST * lerpf(1.0, big, 0.6) * own.call(); var over: float = OVER * own.call(); var nod: float = NOD * big * own.call()
	var mean := func(c: int) -> float: return Array(slow[c]).reduce(func(t: float, v: float) -> float: return t + v, 0.0) / n
	var tall: Array = Array(slow[1]).duplicate(); tall.sort(); var top: float = tall[int(0.8 * (n - 1))]; var up := PackedFloat64Array(); var sum := 0.0; var high := 0.0          # who gets up in the shot, or sits down, walks only where they are up
	for i in n: up.append(smoothstep(LOW[0], LOW[1], (top - slow[1][i]) * s)); sum += up[i]; high += slow[1][i] * up[i]
	high /= maxf(sum, 1e-6); var lean: float = mean.call(4); var bent: float = mean.call(7); var look := []
	for c in [9, 10, 11]: look.append(_gauss(PackedFloat64Array(rows.map(func(r: PackedFloat64Array) -> float: return r[c - 6] + r[c - 3] + r[c])), 2.5))          # the head in the world
	var fresh := []; var round_ := PackedFloat64Array()
	for i in n:
		var p: float = ph[i] * TAU; var yaw0: float = slow[3][i]; var w := deg_to_rad(way[i]); var off := wrapf(yaw0 - way[i], -180.0, 180.0); var kept: float = ASIDE * tanh(off / ASIDE); var r := PackedFloat64Array(); r.resize(12)
		var side: float = sway * sin(p - 0.04 * TAU); var ahead: float = 0.008 / s * big * sin(2.0 * p - 0.10 * TAU)          # + to the left; quickest while both feet stand
		r[0] = slow[0][i] + cos(w) * side + sin(w) * ahead; r[2] = slow[2][i] - sin(w) * side + cos(w) * ahead; r[1] = high - rise * cos(2.0 * (p - 0.05 * TAU))
		var hip: float = -turn * cos(p); var chest: float = against * cos(p - 0.03 * TAU); r[3] = yaw0 + hip; r[6] = slow[6][i] + chest - hip; round_.append((kept - off) * going[i] * up[i])
		var sink: float = list * sin(p + 0.11 * TAU); r[5] = slow[5][i] * 0.5 + sink; r[8] = (slow[8][i] + slow[5][i] * 0.5) * 0.5 - sink - over * sin(p - 0.02 * TAU)
		var bow: float = nod * cos(2.0 * (p - 0.02 * TAU)); r[4] = lerpf(slow[4][i], lean, 0.6) + bow * 0.4; r[7] = lerpf(slow[7][i], bent, 0.6) + bow * 0.6
		for c in 3: r[9 + c] = look[c][i] - r[3 + c] - r[6 + c]
		fresh.append(r)
	# as high as the standing leg reaches when it is nearly straight, and as low as the leg in front needs to come down on its heel
	var tops := []; var downs := []; var leg: float = o.leg
	for k: String in steps:
		for q: Array in steps[k]:
			var foot: Vector3 = q[2]; var pass_at := -1; var least := INF
			for i in range(maxi(0, q[0]), mini(n, int(q[1]) + 1)):
				var h: Vector3 = o.hips.call(fresh[i])[0 if k == "l" else 1]; var d := Vector2(h.x - foot.x, h.z - foot.z).length()
				if d < least: least = d; pass_at = i
			if pass_at < 0 or least > 0.12 or going[pass_at] * up[pass_at] < 0.5: continue
			for i: int in [q[0], pass_at]:
				if i <= 0 or i >= n: continue
				var h: Vector3 = o.hips.call(fresh[i])[0 if k == "l" else 1]; var d := Vector2(h.x - foot.x, h.z - foot.z).length(); var over_foot: bool = i == pass_at; d -= 0.0 if over_foot else HEEL[0] / s; (tops if over_foot else downs).append(float(o.ankle) + (0.0 if over_foot else HEEL[1] / s) + sqrt(maxf(0.0, (leg * (STANDING if over_foot else LANDING)) ** 2 - d * d)) - h.y)
	var raise := 0.0; var more := 0.0; var bow := cos(0.10 * TAU); var over_it := cos(0.44 * TAU)          # what the bounce has at a landing, and as the hips pass over the foot
	if tops.size(): raise = _part(tops, 0.5)
	if tops.size() and downs.size():
		var low := _part(downs, 0.6); more = clampf((raise - low) / (bow - over_it), -0.6 * rise, 0.0); raise = minf(raise + more * over_it, low + more * bow + 0.036 / s)          # a foot read some centimetres too far ahead would else pull the whole body down and bend the standing knee; and the hips never go deeper between two steps than they do anyway: with that they bobbed by 6 cm, and both knees were bent in every second frame
	for i in n:
		fresh[i][1] += raise - more * cos(2.0 * (ph[i] * TAU - 0.05 * TAU)); var g: float = going[i] * up[i]
		for c in 12: rows[i][c] = lerpf(rows[i][c], fresh[i][c], g)
	round_ = _gauss(round_, ROUND)          # hips that walk one way under a chest that looks another turn under it over a third of a second as somebody stops (65 degrees went in three frames, and the standing knee was thrown aside)
	for i in n: rows[i][3] += round_[i]; rows[i][6] -= 0.6 * round_[i]; rows[i][9] -= 0.4 * round_[i]

## The value below which that part of v lies, between two of them where it falls between: with few steps the one in the middle of five and the fourth of six are not the same thing.
static func _part(v: Array, part: float) -> float:
	v.sort(); var at := part * (v.size() - 1); var i := int(at); return lerpf(v[i], v[mini(i + 1, v.size() - 1)], at - i)

## The landings in order, one foot after the other: [frame, "l" or "r"]. A foot that stands from the first frame on has not landed.
static func landings(steps: Dictionary, n: int) -> Array:
	var all := []
	for k: String in steps: for q: Array in steps[k]: if q[0] > 0 and q[0] < n: all.append([float(q[0]), k])
	all.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0]); var out := []
	for q: Array in all: if out.is_empty() or out[-1][1] != q[1]: out.append(q)
	return out

## Where in the stride each frame is: whole numbers where the left foot lands, halves where the right one does.
static func phase(lands: Array, n: int, beat: float) -> PackedFloat64Array:
	var out := PackedFloat64Array(); var p0 := 0.0 if lands[0][1] == "l" else 0.5; var k := 0
	for i in n:
		while k < lands.size() - 1 and i >= lands[k + 1][0]: k += 1
		var a: float = lands[k][0]; var long: float = lands[k + 1][0] - a if k < lands.size() - 1 and i >= a else beat; out.append(p0 + 0.5 * k + 0.5 * (i - a) / maxf(long, 1.0))
	return _gauss(out, 1.5)

## What is left of v without anything that comes back every stride: the mean over one stride about each frame, the walk going on at both ends as it went.
static func _slow(v: PackedFloat64Array, stride: int) -> PackedFloat64Array:
	var n := v.size(); var t := mini(stride, n - 1); var first := v[t] - v[0]; var last := v[n - 1] - v[n - 1 - t]; var mid := (first + last) * 0.5; var own := smoothstep(0.1, 0.4, absf(first - last) / maxf(1e-6, maxf(absf(first), absf(last))))
	first = lerpf(mid, first, own); last = lerpf(mid, last, own); var at := func(i: int) -> float:          # (who stops in the shot does not go on after it, nor did they come out of a rest: at half the pace at both ends the body ran ten centimetres ahead of its feet)
		var by := 0.0
		while i < 0: i += t; by -= first
		while i >= n: i -= t; by += last
		return v[i] + by
	var out := PackedFloat64Array()
	for i in n:
		var sum := 0.0
		for d in t: sum += float(at.call(i + d - t / 2)) + float(at.call(i - d + t / 2))
		out.append(sum / (2.0 * t))
	return _gauss(out, 2.0)

## The mean over a stride cuts corners: who turns or stops within one is late and slow in it. So what comes back every stride is taken out as one wave and its double, the same through the whole walk, and where
## the rest leaves the mean by clearly more than `least` it is followed.
static func _kept(v: PackedFloat64Array, slow: PackedFloat64Array, ph: PackedFloat64Array, walks: Vector2i, least: float, most := INF) -> PackedFloat64Array:
	var n := v.size(); var wave := PackedFloat64Array([0, 0, 0, 0]); var count := 0
	for i in range(maxi(0, walks.x), mini(n, walks.y + 1)):
		count += 1
		for q in 4: wave[q] += (v[i] - slow[i]) * (sin(ph[i] * TAU * (1 + q / 2)) if q % 2 == 0 else cos(ph[i] * TAU * (1 + q / 2)))
	for q: int in [0, 2]: var big := 2.0 * Vector2(wave[q], wave[q + 1]).length() / maxi(1, count); if big > most: wave[q] *= most / big; wave[q + 1] *= most / big
	var rest := PackedFloat64Array()
	for i in n:
		var x := v[i]
		for q in 4: x -= 2.0 * wave[q] / maxi(1, count) * (sin(ph[i] * TAU * (1 + q / 2)) if q % 2 == 0 else cos(ph[i] * TAU * (1 + q / 2)))
		rest.append(x)
	rest = _gauss(rest, 3.0); var out := PackedFloat64Array()
	for i in n: var d := rest[i] - slow[i]; out.append(slow[i] + d * d * d / (d * d + least * least))
	return _gauss(out, 1.5)

static func _gauss(v: PackedFloat64Array, width: float) -> PackedFloat64Array:
	var n := v.size(); var reach := ceili(width * 3.0); var out := PackedFloat64Array()
	for i in n:
		var a := 0.0; var w := 0.0
		for d in range(-reach, reach + 1):
			var e := exp(-0.5 * (d / width) ** 2); var j := i + d; w += e
			a += e * (v[j] if j >= 0 and j < n else 2.0 * v[0] - v[mini(n - 1, -j)] if j < 0 else 2.0 * v[n - 1] - v[maxi(0, 2 * n - 2 - j)])
		out.append(a / w)
	return out
