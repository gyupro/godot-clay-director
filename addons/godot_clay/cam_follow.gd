extends RefCounted
## addons/godot_clay/cam_follow.gd — follow camera and dolly rail. Pure functions, no nodes.
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later): src/camera-follow.js
##   travelDirections, buildFollowTrack (free follow: a steadicam behind the subject), buildRail (centripetal
##   Catmull-Rom), railPoint, craneHeightAt, buildRailFollowTrack (the camera rides a drawn rail), followFramingFromCamera.
## CozyClay integrates the springs offline over the whole clip at a fixed dt, so the track is a pure function of the
## subject's path and the parameters. The same here: a track is built once for a block (from its first frame) and
## read by frame number, so a random-access still equals the movie frame.
##
## A subject path is three PackedFloat64Array (x, y, z), one value per frame. A track is
## { x, y, z, yaw, pitch [, s] }: PackedFloat64Array per channel, one value per frame.

const M := preload("res://addons/godot_clay/cam_math.gd")

const DEFAULTS := {
	"distance": 3.0,          # metres the grip tries to hold between camera and subject
	"height": 1.6,            # camera height (metres)
	"response": 0.7,          # dolly response in seconds: larger = heavier, lazier camera
	"aimResponse": 0.35,      # operator aim response
	"lead": 0.25,             # seconds of subject velocity the operator leads the frame by
	"aimHeight": 1.35,        # where on the body the operator holds frame (metres)
	"pitchOffsetDeg": 0.0,
	"orbitOffsetDeg": 0.0,    # 0 behind, +-90 side, 180 front
	"maxSpeed": 2.8,          # cap on unconstrained steering (m/s)
	"railStartMode": "head",  # "head" = the first rail point, "nearest" = searched once
	"maxDollySpeed": 4.0,     # cap on rail-dolly travel (m/s)
	"dirBlend": 0.05,
	"searchWindow": 2.5,
	"distanceInfluence": 0.35,
}
const PITCH_LIMIT := 85.0 * PI / 180.0


static func _omega(response: float) -> float:        # critically damped: ~98 % of a step in `response` seconds
	return 4.6 / maxf(response, 0.05)


static func _offset_pitch(pitch: float, offset_deg: float) -> float:
	return clampf(pitch + clampf(offset_deg, -170.0, 170.0) * PI / 180.0, -PITCH_LIMIT, PITCH_LIMIT)


static func _params(params: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var p := DEFAULTS.duplicate()
	p.merge(extra, true)
	p.merge(params, true)
	return p


## Subject travel directions, one unit XZ vector per frame (EMA-smoothed velocity, the last real direction is held
## through stops; before the first move the first future step is probed). Returns [PackedFloat64Array dx, dz].
static func travel_directions(sx: PackedFloat64Array, sz: PackedFloat64Array, fps: float, init_dir: Variant = null, blend: float = 0.25) -> Array:
	var n := sx.size()
	var ox := PackedFloat64Array()
	var oz := PackedFloat64Array()
	ox.resize(n)
	oz.resize(n)
	var has := false
	var dx := 0.0
	var dz := 1.0
	if init_dir is Array and sqrt(float(init_dir[0]) * float(init_dir[0]) + float(init_dir[1]) * float(init_dir[1])) > 1e-6:
		var l := maxf(sqrt(float(init_dir[0]) * float(init_dir[0]) + float(init_dir[1]) * float(init_dir[1])), 1e-9)
		dx = float(init_dir[0]) / l
		dz = float(init_dir[1]) / l
		has = true
	var vx := 0.0
	var vz := 0.0
	for f in n:
		if f > 0:
			vx += ((sx[f] - sx[f - 1]) * fps - vx) * blend
			vz += ((sz[f] - sz[f - 1]) * fps - vz) * blend
		var sp := sqrt(vx * vx + vz * vz)
		if sp > 0.15:
			var l2 := maxf(sp, 1e-9)
			dx = vx / l2
			dz = vz / l2
			has = true
		if not has:
			for probe in range(f + 1, n):
				var ex := sx[probe] - sx[f]
				var ez := sz[probe] - sz[f]
				var el := sqrt(ex * ex + ez * ez)
				if el > 0.05:
					dx = ex / maxf(el, 1e-9)
					dz = ez / maxf(el, 1e-9)
					has = true
					break
			if not has:
				dx = 0.0
				dz = 1.0
				has = true
		ox[f] = dx
		oz[f] = dz
	return [ox, oz]


static func _velocities(sx: PackedFloat64Array, sz: PackedFloat64Array, fps: float) -> Array:
	var n := sx.size()
	var ox := PackedFloat64Array()
	var oz := PackedFloat64Array()
	ox.resize(n)
	oz.resize(n)
	var vx := 0.0
	var vz := 0.0
	for f in n:
		if f > 0:
			vx += ((sx[f] - sx[f - 1]) * fps - vx) * 0.25
			vz += ((sz[f] - sz[f - 1]) * fps - vz) * 0.25
		ox[f] = vx
		oz[f] = vz
	return [ox, oz]


static func _new_track(n: int, with_s: bool = false) -> Dictionary:
	var t := {}
	for k in (["x", "y", "z", "yaw", "pitch", "s"] if with_s else ["x", "y", "z", "yaw", "pitch"]):
		var a := PackedFloat64Array()
		a.resize(n)
		t[k] = a
	return t


## buildFollowTrack: the position target sits `distance` behind the smoothed travel direction (rotated by
## orbitOffsetDeg); a spring chooses the trailing direction, then the camera is projected onto the exact radius.
## The aim spring chases a lead point. params.initialDir = [x, z] (the subject's facing at the first frame).
static func build_follow_track(sx: PackedFloat64Array, sz: PackedFloat64Array, fps: float, params: Dictionary = {}) -> Dictionary:
	var p := _params(params)
	var n := sx.size()
	var tr := _new_track(n)
	if n == 0:
		return tr
	var dt := 1.0 / maxf(fps, 1.0)
	var dirs := travel_directions(sx, sz, fps, p.get("initialDir"), float(p.dirBlend))
	var ang := float(p.orbitOffsetDeg) * PI / 180.0
	var co := cos(ang)
	var si := sin(ang)
	var offx := PackedFloat64Array()
	var offz := PackedFloat64Array()
	offx.resize(n)
	offz.resize(n)
	for f in n:
		var bx: float = -dirs[0][f]
		var bz: float = -dirs[1][f]
		offx[f] = bx * co - bz * si
		offz[f] = bx * si + bz * co
	var vels := _velocities(sx, sz, fps)
	var omega := _omega(float(p.response))
	var aim_omega := _omega(float(p.aimResponse))
	var lag_comp := 2.0 / omega
	var dist := float(p.distance)
	var px := sx[0] + offx[0] * dist
	var pz := sz[0] + offz[0] * dist
	var py := float(p.height)
	var vx := 0.0
	var vz := 0.0
	var vy := 0.0
	var ax := sx[0]
	var az := sz[0]
	var avx := 0.0
	var avz := 0.0
	var max_speed := float(p.maxSpeed)
	for f in n:
		if f > 0:
			var prev_x := px
			var prev_z := pz
			var tx: float = sx[f] + offx[f] * dist + vels[0][f] * lag_comp
			var tz: float = sz[f] + offz[f] * dist + vels[1][f] * lag_comp
			vx += (omega * omega * (tx - px) - 2.0 * omega * vx) * dt
			vz += (omega * omega * (tz - pz) - 2.0 * omega * vz) * dt
			var speed := sqrt(vx * vx + vz * vz)
			if speed > max_speed:
				vx *= max_speed / speed
				vz *= max_speed / speed
			px += vx * dt
			pz += vz * dt
			var ox := px - sx[f]
			var oz := pz - sz[f]
			var radius := sqrt(ox * ox + oz * oz)
			if radius < 1e-6:
				ox = offx[f]
				oz = offz[f]
			else:
				ox /= radius
				oz /= radius
			px = sx[f] + ox * dist
			pz = sz[f] + oz * dist
			vx = (px - prev_x) / dt
			vz = (pz - prev_z) / dt
			var acc := omega * omega * (float(p.height) - py) - 2.0 * omega * vy
			vy += acc * dt
			py += vy * dt
			var aim_tx: float = sx[f] + vels[0][f] * float(p.lead)
			var aim_tz: float = sz[f] + vels[1][f] * float(p.lead)
			avx += (aim_omega * aim_omega * (aim_tx - ax) - 2.0 * aim_omega * avx) * dt
			ax += avx * dt
			avz += (aim_omega * aim_omega * (aim_tz - az) - 2.0 * aim_omega * avz) * dt
			az += avz * dt
		var an := M.aim_angles(px, py, pz, ax, float(p.aimHeight), az)
		tr.x[f] = px
		tr.y[f] = py
		tr.z[f] = pz
		tr.yaw[f] = an[0]
		tr.pitch[f] = _offset_pitch(an[1], float(p.pitchOffsetDeg))
	return tr


## the operator's aim alone (the aim spring of the follow / rail tracks): a damped look point that leads the subject.
## Returns [PackedFloat64Array x, y, z]. Used by blocks with "aim" in keys mode (the camera is keyed, the head tracks).
static func aim_track(sx: PackedFloat64Array, sy: PackedFloat64Array, sz: PackedFloat64Array, fps: float, aim_response: float = 0.35, lead: float = 0.25) -> Array:
	var n := sx.size()
	var ox := PackedFloat64Array()
	var oy := PackedFloat64Array()
	var oz := PackedFloat64Array()
	ox.resize(n)
	oy.resize(n)
	oz.resize(n)
	if n == 0:
		return [ox, oy, oz]
	var dt := 1.0 / maxf(fps, 1.0)
	var vels := _velocities(sx, sz, fps)
	var w := _omega(aim_response)
	var ax := sx[0]
	var ay := sy[0]
	var az := sz[0]
	var avx := 0.0
	var avy := 0.0
	var avz := 0.0
	for f in n:
		if f > 0:
			avx += (w * w * (sx[f] + vels[0][f] * lead - ax) - 2.0 * w * avx) * dt
			ax += avx * dt
			avy += (w * w * (sy[f] - ay) - 2.0 * w * avy) * dt
			ay += avy * dt
			avz += (w * w * (sz[f] + vels[1][f] * lead - az) - 2.0 * w * avz) * dt
			az += avz * dt
		ox[f] = ax
		oy[f] = ay
		oz[f] = az
	return [ox, oy, oz]


# ------------------------------------------------------------------ rail
static func _cr(p0: Array, p1: Array, p2: Array, p3: Array, t0: float, t1: float, t2: float, t3: float, t: float) -> Array:
	var a1 := _l2(p0, p1, t0, t1, t)
	var a2 := _l2(p1, p2, t1, t2, t)
	var a3 := _l2(p2, p3, t2, t3, t)
	var b1 := _l2(a1, a2, t0, t2, t)
	var b2 := _l2(a2, a3, t1, t3, t)
	return _l2(b1, b2, t1, t2, t)


static func _l2(a: Array, b: Array, ta: float, tb: float, t: float) -> Array:
	var w := 0.0 if tb - ta < 1e-9 else (t - ta) / (tb - ta)
	return [a[0] + (b[0] - a[0]) * w, a[1] + (b[1] - a[1]) * w]


## buildRail: centripetal Catmull-Rom through the control points [[x, z], ...], sampled at ~spacing metres.
## Returns { px, pz, cum (PackedFloat64Array), length } or null.
static func build_rail(control_points: Array, spacing: float = 0.05) -> Variant:
	var cps := []
	for p in control_points:
		var q := [float(p[0]), float(p[1])]
		if cps.is_empty() or sqrt(pow(q[0] - cps[-1][0], 2) + pow(q[1] - cps[-1][1], 2)) > 1e-6:
			cps.append(q)
	if cps.size() < 2:
		return null
	var px := PackedFloat64Array([cps[0][0]])
	var pz := PackedFloat64Array([cps[0][1]])
	for i in cps.size() - 1:
		var p0: Array = cps[maxi(i - 1, 0)]
		var p1: Array = cps[i]
		var p2: Array = cps[i + 1]
		var p3: Array = cps[mini(i + 2, cps.size() - 1)]
		var seg_len := sqrt(pow(p2[0] - p1[0], 2) + pow(p2[1] - p1[1], 2))
		var steps := maxi(2, int(ceil(seg_len / spacing)))
		var t0 := 0.0
		var d01 := sqrt(sqrt(pow(p1[0] - p0[0], 2) + pow(p1[1] - p0[1], 2)))      # hypot ** 0.5 (alpha = 0.5: centripetal)
		var t1 := t0 + d01
		if t1 == 0.0:                                                              # JS:  (t0 + d ** alpha) || (t0 + 1e-6)
			t1 = t0 + 1e-6
		var t2 := t1 + sqrt(seg_len)
		var t3 := t2 + sqrt(sqrt(pow(p3[0] - p2[0], 2) + pow(p3[1] - p2[1], 2)))
		if t3 == 0.0:
			t3 = t2 + 1e-6
		for s in range(1, steps + 1):
			var t := t1 + ((t2 - t1) * s) / steps
			var q2 := _cr(p0, p1, p2, p3, t0, t1, t2, t3, t)
			px.append(q2[0])
			pz.append(q2[1])
	var cum := PackedFloat64Array([0.0])
	for i in range(1, px.size()):
		cum.append(cum[i - 1] + sqrt(pow(px[i] - px[i - 1], 2) + pow(pz[i] - pz[i - 1], 2)))
	return {"px": px, "pz": pz, "cum": cum, "length": cum[cum.size() - 1]}


static func rail_point(rail: Dictionary, s: float) -> Array:
	var cum: PackedFloat64Array = rail.cum
	var target := clampf(s, 0.0, float(rail.length))
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if cum[mid] <= target:
			lo = mid
		else:
			hi = mid
	var span := cum[hi] - cum[lo]
	var w := 0.0 if span < 1e-9 else (target - cum[lo]) / span
	return [rail.px[lo] + (rail.px[hi] - rail.px[lo]) * w, rail.pz[lo] + (rail.pz[hi] - rail.pz[lo]) * w]


static func _nearest_s(rail: Dictionary, x: float, z: float) -> float:
	var best := 0.0
	var best_d := INF
	for i in rail.px.size():
		var d := sqrt(pow(rail.px[i] - x, 2) + pow(rail.pz[i] - z, 2))
		if d < best_d:
			best_d = d
			best = rail.cum[i]
	return best


## craneHeightAt: crane = [[t, height], ...] (t = arc progress 0..1, ascending); monotone cubic through the marks.
static func crane_height_at(crane: Array, progress: float) -> float:
	return M.monotone_cubic(crane, clampf(progress, 0.0, 1.0))


static func _dist_err(rail: Dictionary, s: float, x: float, z: float, distance: float) -> float:
	var rp := rail_point(rail, s)
	return absf(sqrt(pow(rp[0] - x, 2) + pow(rp[1] - z, 2)) - distance)


static func _best_s_near(rail: Dictionary, s0: float, x: float, z: float, window: float, penalty: float, step: float, distance: float) -> float:
	var best := s0
	var best_err := _dist_err(rail, s0, x, z, distance)
	var ds := step
	while ds <= window:
		for cand in [s0 + ds, s0 - ds]:
			if cand < 0.0 or cand > float(rail.length):
				continue
			var err: float = _dist_err(rail, cand, x, z, distance) + penalty * maxf(0.0, s0 - cand)
			if err < best_err - 1e-9:
				best_err = err
				best = cand
		ds += step
	return best


## buildRailFollowTrack: the camera lives ON the rail and traverses the authored arc over the clip; `distance` is a
## soft preference near the timed target (distanceInfluence, 0 = on schedule only). The operator aims at the subject
## (aim spring, lead). params: craneHeight [[t, h], ...] | null, dollyTiming (M.create_timing) | null, aimPerFrame
## (aim at the subject's own height sy[f] instead of aimHeight), ease (name; not in CozyClay: applied to the clip
## progress before the timing, "linear" = CozyClay).
static func build_rail_follow_track(sx: PackedFloat64Array, sy: PackedFloat64Array, sz: PackedFloat64Array, fps: float, rail: Variant, params: Dictionary = {}) -> Dictionary:
	var p := _params(params)
	var n := sx.size()
	var tr := _new_track(n, true)
	if n == 0 or rail == null or float(rail.length) < 1e-6:
		return _new_track(0, true)
	var dt := 1.0 / maxf(fps, 1.0)
	var vels := _velocities(sx, sz, fps)
	var omega := _omega(float(p.response))
	var aim_omega := _omega(float(p.aimResponse))
	var length := float(rail.length)
	var step := maxf(length / maxf(rail.px.size() - 1, 1), 1e-3)
	var lead_fraction := (2.0 / omega) / ((n - 1) * dt) if n > 1 else 0.0
	var crane: Variant = p.get("craneHeight")
	if not (crane is Array and crane.size() >= 2):
		crane = null
	var timing: Variant = p.get("dollyTiming")
	var ease_name := str(p.get("ease", "linear"))
	var dist := float(p.distance)
	var s := 0.0
	if str(p.railStartMode) == "nearest":
		s = _best_s_near(rail, _nearest_s(rail, sx[0], sz[0]), sx[0], sz[0], length, 0.0, step, dist)
	var s_vel := 0.0
	var py: float = crane_height_at(crane, s / length) if crane != null else float(p.height)
	var vy := 0.0
	var ax := sx[0]
	var az := sz[0]
	var avx := 0.0
	var avz := 0.0
	var influence := clampf(float(p.distanceInfluence), 0.0, 1.0)
	var max_dolly := maxf(0.0, float(p.maxDollySpeed))
	for f in n:
		if f > 0:
			var progress := float(f) / maxf(n - 1, 1)
			var authored_s := length * M.timing_progress(timing, M.ease_t(ease_name, progress))
			var correction := 0.0
			if influence > 0.0:
				var distance_s := _best_s_near(rail, authored_s, sx[f], sz[f], float(p.searchWindow), 0.0, step, dist)
				correction = (distance_s - authored_s) * influence * pow(sin(PI * progress), 2.0)
			var led_s := length * M.timing_progress(timing, M.ease_t(ease_name, minf(1.0, progress + lead_fraction)))
			var s_target := maxf(s, minf(length, led_s + correction))
			# cappedSpringStep: forward only, speed-capped before the position is integrated
			var acc := omega * omega * (s_target - s) - 2.0 * omega * s_vel
			s_vel = maxf(0.0, minf(s_vel + acc * dt, max_dolly))
			s = clampf(s + s_vel * dt, 0.0, length)
			var y_target: float = crane_height_at(crane, s / length) if crane != null else float(p.height)
			vy += (omega * omega * (y_target - py) - 2.0 * omega * vy) * dt
			py += vy * dt
			var aim_tx: float = sx[f] + vels[0][f] * float(p.lead)
			var aim_tz: float = sz[f] + vels[1][f] * float(p.lead)
			avx += (aim_omega * aim_omega * (aim_tx - ax) - 2.0 * aim_omega * avx) * dt
			ax += avx * dt
			avz += (aim_omega * aim_omega * (aim_tz - az) - 2.0 * aim_omega * avz) * dt
			az += avz * dt
		var rp := rail_point(rail, s)
		var aim_y: float = sy[f] if p.get("aimPerFrame", false) else float(p.aimHeight)
		var an := M.aim_angles(rp[0], py, rp[1], ax, aim_y, az)
		tr.x[f] = rp[0]
		tr.y[f] = py
		tr.z[f] = rp[1]
		tr.yaw[f] = an[0]
		tr.pitch[f] = _offset_pitch(an[1], float(p.pitchOffsetDeg))
		tr.s[f] = s
	return tr


## followFramingFromCamera: turn a hand-composed framing into follow settings (observations, not knobs).
## travel_dir = [x, z] of the subject's travel (null = +Z). Returns { distance, height, pitchOffsetDeg, orbitOffsetDeg }.
static func follow_framing_from_camera(px: float, py: float, pz: float, pitch: float, sx: float, sz: float, aim_height: float = 1.35, travel_dir: Variant = null) -> Dictionary:
	var planar := sqrt(pow(px - sx, 2) + pow(pz - sz, 2))
	var auto_pitch: float = M.aim_angles(px, py, pz, sx, aim_height, sz)[1]
	var cl := maxf(planar, 1e-9)
	var cx := (px - sx) / cl
	var cz := (pz - sz) / cl
	var dx := 0.0
	var dz := 1.0
	if travel_dir is Array and sqrt(pow(float(travel_dir[0]), 2) + pow(float(travel_dir[1]), 2)) > 1e-6:
		var l := sqrt(pow(float(travel_dir[0]), 2) + pow(float(travel_dir[1]), 2))
		dx = float(travel_dir[0]) / l
		dz = float(travel_dir[1]) / l
	var bx := -dx
	var bz := -dz
	var orbit := rad_to_deg(atan2(bx * cz - bz * cx, bx * cx + bz * cz))
	return {"distance": snappedf(clampf(planar, 0.5, 15.0), 0.01), "height": snappedf(maxf(py, 0.2), 0.01),
		"pitchOffsetDeg": snappedf(clampf(rad_to_deg(pitch - auto_pitch), -170.0, 170.0), 0.1), "orbitOffsetDeg": snappedf(clampf(orbit, -180.0, 180.0), 0.1)}
