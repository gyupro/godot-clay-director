extends RefCounted
## A camera made from the way its subject goes: free behind (or beside, or before) it, or on rails, which it rides by its own schedule. Every frame of a shot is
## worked out in one go from its first, so any frame is the same whichever was asked for before.
## Ported from CozyClay 3.3.10: src/camera-follow.js, camera-follow-bounds.js, dolly-spring.js.   License: AGPL-3.0-or-later (godot_clay).
## cam_follow.gd is the same crew of 3.2.2, which kept fixed top speeds (2.8 and 4 m/s); the rail itself is the same in both and used from there.
## subject: a frame {x, z, y?}.  A track: a frame {pos: {x, y, z}, yaw, pitch, s? (metres along the rail)}.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Old := preload("res://addons/godot_clay/cam_follow.gd")
const Cam := preload("res://addons/godot_clay/cam_math.gd")
const Move := preload("res://addons/godot_clay/shots/move.gd")
const DEFAULTS := {"distance": 3.0, "height": 1.6, "response": 0.7, "aimResponse": 0.35, "lead": 0.25, "aimHeight": 1.35, "pitchOffsetDeg": 0.0, "orbitOffsetDeg": 0.0, "railStartMode": "head", "lensHalfTan": INF, "dirBlend": 0.05, "searchWindow": 2.5, "distanceInfluence": 0.35}
const AIM_REACH := 0.25          # how far the aim may lie from the subject, as a share of the camera's distance
const LEAD_ROOM := 0.5           # and as a share of half the picture

static func _flat(d: Dictionary) -> float: return sqrt(d.x * d.x + d.z * d.z)
static func _knee(x: float) -> float: return 1.0 / sqrt(sqrt(1.0 + pow(x, 4.0)))
## The aim drawn back to the subject where it strays too far for this distance or this lens.
static func framed_aim(ax: float, az: float, who: Dictionary, px: float, pz: float, lead: float, half: float) -> Array:
	var ex: float = ax - who.x; var ez: float = az - who.z; var e := sqrt(ex * ex + ez * ez)
	if e < 1e-9: return [ax, az]
	var asked := minf(maxf(AIM_REACH, lead if is_finite(lead) else 0.0), 2.0 * AIM_REACH); var share := minf(asked, LEAD_ROOM * half) if half > 0.0 else asked
	var k := _knee(e / (share * maxf(sqrt(pow(px - who.x, 2.0) + pow(pz - who.z, 2.0)), 1e-3))); return [who.x + ex * k, who.z + ez * k]
static func _steer_lead(speed: float, omega: float, dt: float, distance: float) -> float: return 2.0 / omega - dt * (1.0 - _knee(speed * dt / (AIM_REACH * maxf(distance, 1e-3))))
static func _pace(x: PackedFloat64Array, z: PackedFloat64Array, f: int, dt: float) -> float:
	var step := func(i: int) -> float: var k := mini(maxi(1, i), x.size() - 1); return sqrt(pow(x[k] - x[k - 1], 2.0) + pow(z[k] - z[k - 1], 2.0)) / dt if k > 0 else 0.0
	var a: float = step.call(f - 1); var b: float = step.call(f); var c: float = step.call(f + 1); return maxf(minf(a, b), minf(maxf(a, b), c))
## The dolly's own corrections: a spring in steps small enough for it, how far it may be sent, and how it joins what is asked of it.
static func spring(pos: float, vel: float, target: float, omega: float, dt: float) -> Array:
	var n := maxi(1, ceili(omega * dt / 0.5)); var h := dt / n
	for i in n: vel += (omega * omega * (target - pos) - 2.0 * omega * vel) * h; pos += vel * h
	return [pos, vel]
static func pull_reach(speed: float, omega: float, seconds: float) -> float: return maxf(0.0, speed) / (omega + (PI / seconds if seconds != 0.0 else INF))
static func joined(s: float, ahead: float, asked: float, end: float, omega: float, dt: float) -> Array:
	var step := asked - (s - ahead); var next := maxf(s, asked) if not ahead > 0.0 else minf(end, maxf(asked, s + step * exp(-omega * dt * ahead / step))) if step > 0.0 else s; return [next, next - asked]
static func _pitch(p: float, more: Variant) -> float: return clampf(p + clampf(float(more) if JS.is_num(more) else 0.0, -170.0, 170.0) * PI / 180.0, -Old.PITCH_LIMIT, Old.PITCH_LIMIT)
static func _xz(subject: Array) -> Array:
	var x := PackedFloat64Array(); var z := PackedFloat64Array()
	for p: Dictionary in subject: x.append(p.x); z.append(p.z)
	return [x, z]

## How fast a spring may answer: past 0.83 of a frame a single step a frame swings wider each time (in the original the height of a crane then runs away to 1e60 m
## for an answer of 0.12 s); such a one answers as fast as the frames allow. Below that nothing changes.
static func _quickness(response: float, dt: float) -> float: return minf(Old._omega(response), 0.82 / dt)
## Free, `distance` metres from the subject on the side the shot chose.
static func loose(subject: Array, fps: float, params := {}) -> Array:
	if subject.is_empty(): return []
	var p := DEFAULTS.merged(params, true); var dt := 1.0 / maxf(fps, 1.0); var way := _xz(subject); var x: PackedFloat64Array = way[0]; var z: PackedFloat64Array = way[1]; var first: Variant = p.get("initialDir")
	var dirs := Old.travel_directions(x, z, fps, [first.x, first.z] if first is Dictionary else null, p.dirBlend); var turn := (float(p.orbitOffsetDeg) if JS.is_num(p.orbitOffsetDeg) else 0.0) * PI / 180.0; var c := cos(turn); var s := sin(turn)
	var vel := Old._velocities(x, z, fps); var omega := _quickness(p.response, dt); var quick := _quickness(p.aimResponse, dt); var far: float = p.distance; var out := []
	var px := 0.0; var pz := 0.0; var py: float = p.height; var vx := 0.0; var vy := 0.0; var vz := 0.0; var ax := x[0]; var az := z[0]; var avx := 0.0; var avz := 0.0
	for f in x.size():
		var ox: float = -dirs[0][f] * c + dirs[1][f] * s; var oz: float = -dirs[0][f] * s - dirs[1][f] * c          # where the camera belongs, seen from the subject
		if f == 0: px = x[0] + ox * far; pz = z[0] + oz * far
		else:
			var ux: float = vel[0][f]; var uz: float = vel[1][f]; var pace := sqrt(ux * ux + uz * uz); var ahead := _steer_lead(pace, omega, dt, far); var wx := px; var wz := pz
			vx += (omega * omega * (x[f] + ox * far + ux * ahead - px) - 2.0 * omega * vx) * dt; vz += (omega * omega * (z[f] + oz * far + uz * ahead - pz) - 2.0 * omega * vz) * dt
			var cap := maxf(2.8, 2.0 * minf(pace, _pace(x, z, f, dt))); var speed := sqrt(vx * vx + vz * vz)
			if speed > cap: vx *= cap / speed; vz *= cap / speed
			var dx := px + vx * dt - x[f]; var dz := pz + vz * dt - z[f]; var r := sqrt(dx * dx + dz * dz)
			if r < 1e-6: dx = ox; dz = oz
			else: dx /= r; dz /= r
			px = x[f] + dx * far; pz = z[f] + dz * far; vx = (px - wx) / dt; vz = (pz - wz) / dt
			vy += (omega * omega * (p.height - py) - 2.0 * omega * vy) * dt; py += vy * dt
			avx += (quick * quick * (x[f] + ux * p.lead - ax) - 2.0 * quick * avx) * dt; ax += avx * dt; avz += (quick * quick * (z[f] + uz * p.lead - az) - 2.0 * quick * avz) * dt; az += avz * dt
		var pos := {"x": px, "y": py, "z": pz}; var a := framed_aim(ax, az, subject[f], px, pz, p.lead, p.lensHalfTan); var look := Move.aim(pos, {"x": a[0], "y": p.aimHeight, "z": a[1]}); out.append({"pos": pos, "yaw": look[0], "pitch": _pitch(look[1], p.pitchOffsetDeg)})
	return out

## The rail through drawn points [{x, z}], or null: {px, pz, cum, length}: cam_follow.gd's, with lengths to the last bit of the original's, for two places
## on a rail can be equally good and one bit then decides which of them the camera takes.
static func rail(points: Variant) -> Variant:
	var p := []
	for q: Variant in JS.list(points): if p.is_empty() or V64.hyp(q.x - p[-1][0], q.z - p[-1][1]) > 1e-6: p.append([float(q.x), float(q.z)])
	if p.size() < 2: return null
	var px := PackedFloat64Array([p[0][0]]); var pz := PackedFloat64Array([p[0][1]]); var cum := PackedFloat64Array([0.0]); var apart := func(a: Array, b: Array) -> float: return V64.hyp(b[0] - a[0], b[1] - a[1])
	for i in p.size() - 1:
		var a: Array = p[maxi(i - 1, 0)]; var b: Array = p[i]; var c: Array = p[i + 1]; var d: Array = p[mini(i + 2, p.size() - 1)]; var long: float = apart.call(b, c); var steps := maxi(2, ceili(long / 0.05))
		var t1: float = sqrt(apart.call(a, b)); t1 = t1 if t1 != 0.0 else 1e-6; var t2 := t1 + sqrt(long); var t3: float = t2 + sqrt(apart.call(c, d))
		for k in range(1, steps + 1): var q := Old._cr(a, b, c, d, 0.0, t1, t2, t3, t1 + (t2 - t1) * k / steps); px.append(q[0]); pz.append(q[1])
	for i in range(1, px.size()): cum.append(cum[i - 1] + V64.hyp(px[i] - px[i - 1], pz[i] - pz[i - 1]))
	return {"px": px, "pz": pz, "cum": cum, "length": cum[-1]}
static func rail_point(r: Dictionary, s: float) -> Dictionary: var p := Old.rail_point(r, s); return {"x": p[0], "z": p[1]}
static func crane_points(v: Variant) -> Variant:
	if not v is Dictionary: return null
	if v.get("points") is Array and v.points.size() >= 2: return v.points
	return [{"t": 0.0, "height": v.start}, {"t": 1.0, "height": v.end}] if JS.is_num(v.get("start")) and JS.is_num(v.get("end")) else null
## The height of a crane at this share of the rail; NAN when there is none.
static func crane_height(crane: Variant, progress: float) -> float: var marks: Variant = crane_points(crane); return NAN if marks == null else Cam.monotone_cubic(marks.map(func(m: Dictionary) -> Array: return [m.t, m.height]), clampf(progress, 0.0, 1.0))

static func _miss(r: Dictionary, s: float, x: float, z: float, distance: float) -> float: var p := Old.rail_point(r, s); return absf(V64.hyp(p[0] - x, p[1] - z) - distance)
## The place on the rail within `window` metres of s0 whose distance to x, z is nearest the wished one. (To the last bit: two places can be equally good.)
static func _wished(r: Dictionary, s0: float, x: float, z: float, window: float, step: float, distance: float) -> float:
	var best := s0; var least := _miss(r, s0, x, z, distance); var d := step
	while d <= window:
		for s: float in [s0 + d, s0 - d]:
			if s < 0.0 or s > r.length: continue
			var off := _miss(r, s, x, z, distance)
			if off < least - 1e-9: least = off; best = s
		d += step
	return best
## On the rail, at its head when the shot begins and at its end when it ends, whatever the speed; in between the wish for `distance` may pull the dolly a little.
static func on_rail(subject: Array, fps: float, r: Variant, params := {}) -> Array:
	if subject.is_empty() or r == null or r.length < 1e-6: return []
	var p := DEFAULTS.merged(params, true); var dt := 1.0 / maxf(fps, 1.0); var way := _xz(subject); var x: PackedFloat64Array = way[0]; var z: PackedFloat64Array = way[1]; var vel := Old._velocities(x, z, fps); var omega := Old._omega(p.response); var lift := _quickness(p.response, dt); var quick := _quickness(p.aimResponse, dt)
	var long: float = r.length; var step := maxf(long / maxf(r.px.size() - 1, 1.0), 1e-3); var marks: Variant = crane_points(p.get("craneHeight")); var knots: Array = marks.map(func(m: Dictionary) -> Array: return [m.t, m.height]) if marks != null else []; var n := x.size()
	var height := func(arc: float) -> float: return Cam.monotone_cubic(knots, clampf(arc / long, 0.0, 1.0)) if knots.size() else p.height
	var s := _wished(r, Old._nearest_s(r, x[0], z[0]), x[0], z[0], long, step, p.distance) if p.railStartMode is String and p.railStartMode == "nearest" else 0.0; var pull := clampf(p.distanceInfluence, 0.0, 1.0); var timing: Variant = p.get("dollyTiming")
	var c := 0.0; var cv := 0.0; var ahead := s; var py: float = height.call(s); var vy := 0.0; var ax := x[0]; var az := z[0]; var avx := 0.0; var avz := 0.0; var was := 0.0; var out := []
	for f in n:
		if f > 0:
			var share := float(f) / maxi(n - 1, 1); var plan: float = long * Cam.timing_progress(timing, share); var reach := pull_reach((plan - was) / dt, omega, (n - 1) * dt); was = plan
			if pull > 0.0: var got := spring(c, cv, clampf((_wished(r, plan, x[f], z[f], p.searchWindow, step, p.distance) - plan) * pull, -reach, reach), omega, dt); c = got[0]; cv = got[1]
			var at := joined(s, ahead, minf(long, maxf(0.0, plan + c * pow(sin(PI * share), 2.0))), long, omega, dt); s = at[0]; ahead = at[1]
			vy += (lift * lift * (height.call(s) - py) - 2.0 * lift * vy) * dt; py += vy * dt
			avx += (quick * quick * (x[f] + vel[0][f] * p.lead - ax) - 2.0 * quick * avx) * dt; ax += avx * dt; avz += (quick * quick * (z[f] + vel[1][f] * p.lead - az) - 2.0 * quick * avz) * dt; az += avz * dt
		var on := Old.rail_point(r, s); var pos := {"x": on[0], "y": py, "z": on[1]}; var a := framed_aim(ax, az, subject[f], on[0], on[1], p.lead, p.lensHalfTan); var y: float = Rec.opt(subject[f], "y", p.aimHeight) if p.get("aimPerFrame") else p.aimHeight
		var look := Move.aim(pos, {"x": a[0], "y": y, "z": a[1]}); out.append({"pos": pos, "yaw": look[0], "pitch": _pitch(look[1], p.pitchOffsetDeg), "s": s})
	return out

## What a camera held by hand asks of a following one: {distance, height, pitchOffsetDeg, orbitOffsetDeg}. travel: the way the subject goes {x, z}.
static func from_camera(pos: Dictionary, pitch: float, who: Dictionary, aim_height := 1.35, travel: Variant = null) -> Dictionary:
	var dx: float = pos.x - who.x; var dz: float = pos.z - who.z; var far := sqrt(dx * dx + dz * dz); var own: float = Move.aim(pos, {"x": who.x, "y": aim_height, "z": who.z})[1]; var d: Dictionary = travel if travel is Dictionary and _flat(travel) > 1e-6 else {"x": 0.0, "z": 1.0}; var l := maxf(_flat(d), 1e-9); var bx: float = -d.x / l; var bz: float = -d.z / l; var o := maxf(far, 1e-9); dx /= o; dz /= o
	var tidy := func(v: float, places: int) -> float: return JS.parse_number(JS.fixed(v, places))
	return {"distance": tidy.call(clampf(far, 0.5, 15.0), 2), "height": tidy.call(maxf(pos.y, 0.2), 2), "pitchOffsetDeg": tidy.call(clampf((pitch - own) * 180.0 / PI, -170.0, 170.0), 1), "orbitOffsetDeg": tidy.call(clampf(atan2(bx * dz - bz * dx, bx * dx + bz * dz) * 180.0 / PI, -180.0, 180.0), 1)}

## The few points that carry the shape of a line drawn by hand.
static func simplify(points: Variant, off := 0.12) -> Array:
	if not points is Array or points.size() <= 2: return points.duplicate() if points is Array else []
	var keep := {0: true, points.size() - 1: true}; var open := [[0, points.size() - 1]]
	while open.size():
		var span: Array = open.pop_back(); var a: Dictionary = points[span[0]]; var b: Dictionary = points[span[1]]; var x: float = b.x - a.x; var z: float = b.z - a.z; var l := maxf(sqrt(x * x + z * z), 1e-9); var worst := 0.0; var at := -1
		for i in range(span[0] + 1, span[1]):
			var d: float = absf((points[i].x - a.x) * z - (points[i].z - a.z) * x) / l
			if d > worst: worst = d; at = i
		if worst > off and at > 0: keep[at] = true; open.append([span[0], at]); open.append([at, span[1]])
	return range(points.size()).filter(func(i: int) -> bool: return keep.has(i)).map(func(i: int) -> Dictionary: return points[i])
## A bend of the rail at one mark of the crane: {startControls: the drawn points, one more where the mark has none near, weights, t0, radius}.
static func bend(points: Variant, base: Dictionary, marks: Array, index: int, most := 1 << 30) -> Variant:
	var from: Array = JS.list(points).map(func(p: Dictionary) -> Dictionary: return p.duplicate())
	if from.size() < 2: return null
	var gap := func(a: Dictionary, x: float, z: float) -> float: return sqrt(pow(a.x - x, 2.0) + pow(a.z - z, 2.0))
	var at := 0; var near := INF; var inner := index > 0 and index < marks.size() - 1
	for i in from.size():
		var d: float = gap.call(from[i], base.x, base.z)
		if d < near: near = d; at = i
	if inner and near > 0.25 and from.size() < most:
		var best := INF; var seg := 0
		for i in from.size() - 1:
			var a: Dictionary = from[i]; var x: float = from[i + 1].x - a.x; var z: float = from[i + 1].z - a.z; var u := clampf(((base.x - a.x) * x + (base.z - a.z) * z) / maxf(x * x + z * z, 1e-9), 0.0, 1.0); var d: float = gap.call(base, a.x + x * u, a.z + z * u)
			if d < best: best = d; seg = i
		var seed := {"x": base.x, "z": base.z}
		if base.has("y"): seed["y"] = base.y
		from.insert(seg + 1, seed); at = seg + 1
	var ts := [0.0]
	for i in range(1, from.size()): ts.append(ts[-1] + gap.call(from[i], from[i - 1].x, from[i - 1].z))
	var total := maxf(ts[-1], 1e-9); ts = ts.map(func(t: float) -> float: return t / total); var t0: float = ts[at]
	var r := maxf(0.15, minf(t0 - marks[index - 1].t if index > 0 else 1.0, marks[index + 1].t - t0 if index < marks.size() - 1 else 1.0))
	return {"startControls": from, "weights": range(ts.size()).map(func(i: int) -> float: return 0.0 if (inner and (i == 0 or i == ts.size() - 1)) or absf(ts[i] - t0) >= r else 0.5 * (1.0 + cos(PI * absf(ts[i] - t0) / r))), "t0": t0, "radius": r}
