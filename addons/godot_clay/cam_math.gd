extends RefCounted
## addons/godot_clay/cam_math.gd — camera move math. Pure functions, no nodes.
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
##   src/camera-move.js      interpolateFraming ("dolly grip" A -> B), shortestArc, easeInOut, classifyMove, cameraMoveAt
##   src/shot.js             focal mm <-> vertical fov on the cropped filmback, deriveShot (shot size / level words)
##   src/monotone-cubic.js   monotoneCubicAt
##   src/speed-envelope.js   createTiming, timingProgress (the dolly's speed curve)
## This file and the files that use it are AGPL-3.0-or-later like their source.
##
## Conventions (same in three.js / CozyClay and Godot): Y up, metres, the camera looks down -Z, Euler order YXZ.
##   CozyClay  camera.rotation.set(pitch, yaw, 0)   ==   Godot  Basis.from_euler(Vector3(pitch, yaw, roll), EULER_ORDER_YXZ)
##   yaw = atan2(-dx, -dz) (+ turns left), pitch = atan2(dy, horizontal) (+ looks up), forward = (-sin yaw cos pitch, sin pitch, -cos yaw cos pitch)
## A framing here is a Dictionary of floats: { x, y, z, yaw, pitch, mm, roll }  (radians; mm = focal length on the 36 mm
## gate cropped to 16:9, which is CozyClay's default "fullFrame" filmback at 16:9: used height 20.25 mm).
## All math is done on float scalars (64 bit), not Vector3 (32 bit), so it matches the JavaScript to ~1e-12.

const SUBJECT_HEIGHT_M := 1.8
const FRAMING_PIVOT_Y := 1.3
const GATE_H := 36.0 / (16.0 / 9.0)        # 20.25 mm: usedSensorHeightMm("fullFrame", 16 / 9)

# classifyMove thresholds
const STILL_POS_M := 0.12
const STILL_ANGLE_DEG := 6.0
const DOLLY_M := 0.3
const CRANE_M := 0.4
const ORBIT_DEG := 20.0
const ZOOM_MM := 10.0
const VERTIGO_MM := 8.0
const VERTIGO_SIZE_DRIFT := 0.15

const SIZE_TABLE := [[2.8, "extreme close-up", "익스트림 클로즈업"], [1.6, "close-up", "클로즈업"], [1.15, "medium close-up", "미디엄 클로즈업"],
	[0.8, "medium shot", "미디엄 샷"], [0.52, "medium-wide shot", "미디엄 와이드"], [0.3, "wide shot", "와이드 샷"], [0.0, "extreme wide shot", "익스트림 와이드"]]
const LEVEL_TABLE := [[2.5, "overhead", "부감(머리 위)"], [1.8, "high angle", "하이 앵글"], [1.5, "eye level", "눈높이"], [1.25, "chest level", "가슴 높이"],
	[0.95, "hip level", "허리 높이"], [0.45, "knee level", "무릎 높이"], [-1.0e18, "ground level", "바닥 높이"]]
const MOVE_KO := {"static": "고정", "zoom-in": "줌 인", "zoom-out": "줌 아웃", "pan-left": "팬 왼쪽", "pan-right": "팬 오른쪽",
	"tilt-up": "틸트 업", "tilt-down": "틸트 다운", "dolly-zoom": "달리 줌(버티고)", "orbit": "오빗(돌아 들어가기)",
	"crane-up": "크레인 업", "crane-down": "크레인 다운", "push-in": "푸시 인(다가가기)", "pull-out": "풀 아웃(물러나기)", "tracking": "트래킹(따라 이동)"}


# ------------------------------------------------------------------ lens (shot.js)
static func mm_to_fov(mm: float) -> float:            # focalMmToFov: vertical fov, radians
	return 2.0 * atan(GATE_H / (2.0 * mm))


static func fov_to_mm(fov: float) -> float:           # fovToFocalMm
	return GATE_H / (2.0 * tan(fov / 2.0))


static func mm_to_fov_deg(mm: float) -> float:
	return rad_to_deg(mm_to_fov(mm))


# ------------------------------------------------------------------ angles (camera-move.js)
static func forward(yaw: float, pitch: float) -> Array:
	var cp := cos(pitch)
	return [-sin(yaw) * cp, sin(pitch), -cos(yaw) * cp]


static func aim_angles(px: float, py: float, pz: float, tx: float, ty: float, tz: float) -> Array:      # [yaw, pitch]
	var dx := tx - px
	var dy := ty - py
	var dz := tz - pz
	return [atan2(-dx, -dz), atan2(dy, maxf(sqrt(dx * dx + dz * dz), 1e-6))]


static func shortest_arc(a: float, b: float) -> float:        # signed shortest angular distance a -> b, in (-PI, PI]
	var d := fmod(b - a, TAU)
	if d > PI:
		d -= TAU
	if d <= -PI:
		d += TAU
	return d


static func ease_in_out(t: float) -> float:                   # CozyClay easeInOut: the classic film ease (cubic)
	return 4.0 * t * t * t if t < 0.5 else 1.0 - pow(-2.0 * t + 2.0, 3.0) / 2.0


## ease names of the cue sheet: "inout" (CozyClay, default) | "linear" | "in" | "out" | "smooth" (smoothstep)
static func ease_t(name: String, t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	match name:
		"linear":
			return t
		"in":
			return t * t * t
		"out":
			return 1.0 - pow(1.0 - t, 3.0)
		"smooth":
			return t * t * (3.0 - 2.0 * t)
	return ease_in_out(t)


static func framing(x: float, y: float, z: float, yaw: float, pitch: float, mm: float, roll: float = 0.0) -> Dictionary:
	return {"x": x, "y": y, "z": z, "yaw": yaw, "pitch": pitch, "mm": mm, "roll": roll}


## Subject-centred move coordinates of a framing: horizontal distance r, azimuth around the anchor, lens height and
## the world point the lens is aimed at (sampled at the subject's range).  camera-move.js decompose()
static func decompose(fr: Dictionary, ax: float, az: float) -> Dictionary:
	var dx: float = fr.x - ax
	var dz: float = fr.z - az
	var r := maxf(sqrt(dx * dx + dz * dz), 1e-6)
	var azimuth := atan2(dx, dz)
	var hy: float = fr.y - FRAMING_PIVOT_Y
	var rng := maxf(sqrt(r * r + hy * hy), 1e-6)
	var d := forward(fr.yaw, fr.pitch)
	return {"r": r, "azimuth": azimuth, "height": float(fr.y), "ax": fr.x + d[0] * rng, "ay": fr.y + d[1] * rng, "az": fr.z + d[2] * rng,
		"mm": float(fr.mm), "roll": float(fr.get("roll", 0.0))}


## camera-move.js interpolateFraming with the ease already applied (k = ease(t)): distance, azimuth (the short way
## around) and height blend in subject-centred coordinates, the aim point and the focal length blend linearly.
## k = 0 and k = 1 reproduce A and B. `straight` = lerp the position instead (a straight dolly track; not in CozyClay).
static func interpolate_k(a: Dictionary, b: Dictionary, ax: float, az: float, k: float, straight: bool = false) -> Dictionary:
	var A := decompose(a, ax, az)
	var B := decompose(b, ax, az)
	var r := lerpf(A.r, B.r, k)
	var azimuth: float = A.azimuth + shortest_arc(A.azimuth, B.azimuth) * k
	var px := ax + r * sin(azimuth)
	var py := lerpf(A.height, B.height, k)
	var pz := az + r * cos(azimuth)
	if straight:
		px = lerpf(a.x, b.x, k)
		pz = lerpf(a.z, b.z, k)
	var an := aim_angles(px, py, pz, lerpf(A.ax, B.ax, k), lerpf(A.ay, B.ay, k), lerpf(A.az, B.az, k))
	return framing(px, py, pz, an[0], an[1], lerpf(A.mm, B.mm, k), lerpf(A.roll, B.roll, k))


static func interpolate(a: Dictionary, b: Dictionary, ax: float, az: float, t: float, ease_name: String = "inout") -> Dictionary:
	return interpolate_k(a, b, ax, az, ease_t(ease_name, t))


## camera-move.js cameraMoveAt: keys = [{ f, fr (framing), ease? }] sorted by f. Holds before the first and after the
## last key; inside a segment it interpolates exactly like A -> B (every key eases in and out).
static func move_at(keys: Array, ax: float, az: float, f: float, ease_name: String = "inout", straight: bool = false) -> Variant:
	if keys.is_empty():
		return null
	if f <= float(keys[0].f):
		return keys[0].fr
	if f >= float(keys[keys.size() - 1].f):
		return keys[keys.size() - 1].fr
	for i in keys.size() - 1:
		var a: Dictionary = keys[i]
		var b: Dictionary = keys[i + 1]
		if f <= float(b.f):
			var t := (f - float(a.f)) / (float(b.f) - float(a.f))
			return interpolate_k(a.fr, b.fr, ax, az, ease_t(str(a.get("ease", ease_name)), t), straight)
	return keys[keys.size() - 1].fr


## Not in CozyClay (its keys stop at every key: camera-direction.js cameraKeyStops warns about it): one continuous
## move through all the keys. The same subject-centred coordinates, each run through a monotone cubic over the key
## frames; with `rest_ends` the move starts and ends at rest, interior keys are passed without stopping.
static func move_flow(keys: Array, ax: float, az: float, f: float, rest_ends: bool = true) -> Variant:
	if keys.is_empty():
		return null
	if keys.size() == 1 or f <= float(keys[0].f):
		return keys[0].fr
	if f >= float(keys[keys.size() - 1].f):
		return keys[keys.size() - 1].fr
	var D := []
	var az_un := 0.0
	for i in keys.size():
		var d := decompose(keys[i].fr, ax, az)
		if i == 0:
			az_un = d.azimuth
		else:
			az_un = D[i - 1].az_un + shortest_arc(D[i - 1].azimuth, d.azimuth)      # unwrapped: the short way from key to key
		d["az_un"] = az_un
		d["t"] = float(keys[i].f)
		D.append(d)
	var v := {}
	for ch in ["r", "az_un", "height", "ax", "ay", "az", "mm", "roll"]:
		var kn := []
		for d in D:
			kn.append([d.t, d[ch]])
		v[ch] = monotone_cubic(kn, f, rest_ends)
	var px: float = ax + v.r * sin(v.az_un)
	var pz: float = az + v.r * cos(v.az_un)
	var an := aim_angles(px, v.height, pz, v.ax, v.ay, v.az)
	return framing(px, v.height, pz, an[0], an[1], v.mm, v.roll)


# ------------------------------------------------------------------ monotone-cubic.js
## knots = [[t, value], ...] ascending by t. Hits every knot, never overshoots between two, two knots = straight lerp.
## rest_ends (not in CozyClay): zero slope at the first and the last knot.
static func monotone_cubic(knots: Array, x: float, rest_ends: bool = false) -> float:
	var last := knots.size() - 1
	var c := clampf(x, float(knots[0][0]), float(knots[last][0]))
	if c <= float(knots[0][0]):
		return float(knots[0][1])
	if c >= float(knots[last][0]):
		return float(knots[last][1])
	var i := 0
	while i < knots.size() - 2 and c > float(knots[i + 1][0]):
		i += 1
	var t0 := float(knots[i][0])
	var t1 := float(knots[i + 1][0])
	var h := t1 - t0
	if h < 1e-9:
		return float(knots[i + 1][1])
	var v0 := float(knots[i][1])
	var v1 := float(knots[i + 1][1])
	var d := _secant(knots, i, i + 1)
	var m0 := _mono(_secant(knots, i - 1, i), d) if i > 0 else (0.0 if rest_ends else d)
	var m1 := _mono(d, _secant(knots, i + 1, i + 2)) if i < knots.size() - 2 else (0.0 if rest_ends else d)
	var u := (c - t0) / h
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * v0 + (u3 - 2.0 * u2 + u) * h * m0 + (-2.0 * u3 + 3.0 * u2) * v1 + (u3 - u2) * h * m1


static func _secant(knots: Array, a: int, b: int) -> float:
	return (float(knots[b][1]) - float(knots[a][1])) / maxf(float(knots[b][0]) - float(knots[a][0]), 1e-9)


static func _mono(sa: float, sb: float) -> float:              # harmonic mean of neighbouring secants; zero across a local extremum
	return 0.0 if sa * sb <= 0.0 else (2.0 * sa * sb) / (sa + sb)


# ------------------------------------------------------------------ speed-envelope.js
const ENVELOPE_POINTS := 24


static func _env_value(env: Array, x: float) -> float:
	var p := clampf(x, 0.0, 1.0) * (env.size() - 1)
	var i := mini(env.size() - 2, int(floor(p)))
	var fr := p - i
	return float(env[i]) * (1.0 - fr) + float(env[i + 1]) * fr


static func _trapezoid(v: Array) -> float:
	var a := 0.0
	for i in v.size() - 1:
		a += (float(v[i]) + float(v[i + 1])) / 2.0
	return a


## createTiming: { "cuts": [{ "t", "d" }], "envelopes": [[speed multiples ...], ...] } -> a legal timing or null.
## cuts are time-distance pins inside (0, 1); every segment has an envelope of 24 values with mean 1.
static func create_timing(value: Variant) -> Variant:
	if not (value is Dictionary):
		return null
	var cuts := []
	for raw in value.get("cuts", []):
		if not (raw is Dictionary) or not raw.has("t") or not raw.has("d"):
			continue
		var t := float(raw.t)
		var d := float(raw.d)
		if not (t > 0.0 and t < 1.0 and d > 0.0 and d < 1.0):
			continue
		if not cuts.is_empty() and (t <= float(cuts[-1].t) + 1e-6 or d <= float(cuts[-1].d) + 1e-6):
			continue
		cuts.append({"t": t, "d": d})
	var raw_env: Array = value.get("envelopes", [])
	var envs := []
	for i in cuts.size() + 1:
		var raw: Array = raw_env[i] if i < raw_env.size() and raw_env[i] is Array else []
		var src: Array = raw if raw.size() >= 2 else [1.0, 1.0]
		var res := []
		for k in ENVELOPE_POINTS:                                  # resample
			res.append(maxf(0.0, _env_value(src, float(k) / (ENVELOPE_POINTS - 1))))
		var mean := _trapezoid(res) / (res.size() - 1)            # normalize: mean exactly 1; all-zero heals flat
		for k in res.size():
			res[k] = 1.0 if mean <= 1e-9 else float(res[k]) / mean
		envs.append(res)
	return {"cuts": cuts, "envelopes": envs}


static func _env_prefix(env: Array, x: float) -> float:
	var n := env.size()
	var total := _trapezoid(env)
	if total <= 1e-9:
		return clampf(x, 0.0, 1.0)
	var p := clampf(x, 0.0, 1.0) * (n - 1)
	var index := mini(n - 2, int(floor(p)))
	var fr := p - index
	var area := 0.0
	for i in index:
		area += (float(env[i]) + float(env[i + 1])) / 2.0
	var edge := float(env[index]) * (1.0 - fr) + float(env[index + 1]) * fr
	area += ((float(env[index]) + edge) / 2.0) * fr
	return area / total


## timingProgress: normalized time -> normalized distance. Monotone, pinned to (0, 0), (1, 1) and every cut. null = identity.
static func timing_progress(timing: Variant, u: float) -> float:
	var c := clampf(u, 0.0, 1.0)
	if timing == null:
		return c
	var bounds := [{"t": 0.0, "d": 0.0}]
	bounds.append_array(timing.cuts)
	bounds.append({"t": 1.0, "d": 1.0})
	var s := 0
	while s < bounds.size() - 2 and c > float(bounds[s + 1].t):
		s += 1
	var a: Dictionary = bounds[s]
	var b: Dictionary = bounds[s + 1]
	var span := float(b.t) - float(a.t)
	var local := (c - float(a.t)) / span if span > 1e-9 else 1.0
	return float(a.d) + (float(b.d) - float(a.d)) * _env_prefix(timing.envelopes[s], local)


# ------------------------------------------------------------------ shot vocabulary (shot.js deriveShot, the parts the tool shows)
static func _pick(table: Array, value: float) -> Array:
	for row in table:
		if value >= float(row[0]):
			return row
	return table[table.size() - 1]


## subject = { x, z, rot (facing, degrees) }.  Returns { size, size_ko, level, level_ko, distance, screen_fraction }
static func derive_shot(cx: float, cy: float, cz: float, subject: Dictionary, fov: float, height: float = SUBJECT_HEIGHT_M) -> Dictionary:
	var dx: float = cx - subject.x
	var dz: float = cz - subject.z
	var dy := cy - FRAMING_PIVOT_Y
	var horizontal := sqrt(dx * dx + dz * dz)
	var distance := maxf(sqrt(horizontal * horizontal + dy * dy), 1e-6)
	var sf := height / (2.0 * distance * tan(fov / 2.0))
	var sz := _pick(SIZE_TABLE, sf)
	var lv := _pick(LEVEL_TABLE, cy)
	return {"size": sz[1], "size_ko": sz[2], "level": lv[1], "level_ko": lv[2], "distance": distance, "screen_fraction": sf}


## camera-move.js classifyMove: name the move from the geometry of two framings.
## Returns { id, ko, tempo, from, to (derive_shot records), deltas }.
static func classify_move(a: Dictionary, b: Dictionary, subject: Dictionary, duration_s: float = 3.0, height: float = SUBJECT_HEIGHT_M) -> Dictionary:
	var A := decompose(a, subject.x, subject.z)
	var B := decompose(b, subject.x, subject.z)
	var shot_a := derive_shot(a.x, a.y, a.z, subject, mm_to_fov(a.mm), height)
	var shot_b := derive_shot(b.x, b.y, b.z, subject, mm_to_fov(b.mm), height)
	var deg := 180.0 / PI
	var dr: float = B.r - A.r
	var d_az: float = shortest_arc(A.azimuth, B.azimuth) * deg
	var dh: float = B.height - A.height
	var d_focal: float = B.mm - A.mm
	var d_focal24 := d_focal * (24.0 / GATE_H)
	var d_yaw := shortest_arc(a.yaw, b.yaw) * deg
	var d_pitch: float = (b.pitch - a.pitch) * deg
	var ex: float = b.x - a.x
	var ey: float = b.y - a.y
	var ez: float = b.z - a.z
	var pos_delta := sqrt(ex * ex + ey * ey + ez * ez)
	var size_drift: float = absf(shot_b.screen_fraction - shot_a.screen_fraction) / maxf(shot_a.screen_fraction, 1e-6)
	var arc: float = (absf(d_az) / deg) * ((A.r + B.r) / 2.0)
	var travel := sqrt(dr * dr + arc * arc + dh * dh)
	var speed := travel / maxf(duration_s, 0.1)
	var tempo := "" if travel < STILL_POS_M else ("slow" if speed < 0.35 else ("fast" if speed > 1.4 else ""))
	var still := pos_delta < STILL_POS_M
	var id := "tracking"
	if still and absf(d_yaw) < STILL_ANGLE_DEG and absf(d_pitch) < STILL_ANGLE_DEG and absf(d_focal24) < ZOOM_MM:
		id = "static"
	elif still and absf(d_focal24) >= ZOOM_MM:
		id = "zoom-in" if d_focal > 0.0 else "zoom-out"
	elif still:
		if absf(d_yaw) >= absf(d_pitch):
			id = "pan-left" if d_yaw > 0.0 else "pan-right"          # +yaw turns a YXZ camera left
		else:
			id = "tilt-up" if d_pitch > 0.0 else "tilt-down"
	elif absf(dr) >= DOLLY_M and absf(d_focal24) >= VERTIGO_MM and signf(d_focal) == signf(dr) and size_drift <= VERTIGO_SIZE_DRIFT:
		id = "dolly-zoom"
	elif absf(d_az) >= ORBIT_DEG:
		id = "orbit"
	elif absf(dh) >= CRANE_M and absf(dh) >= absf(dr) * 0.8:
		id = "crane-up" if dh > 0.0 else "crane-down"
	elif dr <= -DOLLY_M:
		id = "push-in"
	elif dr >= DOLLY_M:
		id = "pull-out"
	var ko: String = MOVE_KO[id]
	if tempo != "" and id != "static":
		ko = ("느린 " if tempo == "slow" else "빠른 ") + ko
	return {"id": id, "ko": ko, "tempo": tempo, "from": shot_a, "to": shot_b,
		"deltas": {"dr": dr, "dAzDeg": d_az, "dh": dh, "dFocal": d_focal, "dYawDeg": d_yaw, "dPitchDeg": d_pitch, "posDelta": pos_delta, "sizeDrift": size_drift}}


# ------------------------------------------------------------------ Godot side
static func basis_of(fr: Dictionary) -> Basis:
	return Basis.from_euler(Vector3(fr.pitch, fr.yaw, fr.get("roll", 0.0)), EULER_ORDER_YXZ)


static func apply_to(cam: Camera3D, fr: Dictionary) -> void:
	cam.transform = Transform3D(basis_of(fr), Vector3(fr.x, fr.y, fr.z))
	cam.fov = mm_to_fov_deg(fr.mm)


static func from_camera(cam: Camera3D) -> Dictionary:
	var e := cam.global_transform.basis.orthonormalized().get_euler(EULER_ORDER_YXZ)
	var p := cam.global_position
	return framing(p.x, p.y, p.z, e.y, e.x, fov_to_mm(deg_to_rad(cam.fov)), e.z)


## a deterministic hash -> [0, 1): integers only, the same on every machine
static func hash01(n: int, seed: int) -> float:
	var h := (n * 374761393 + seed * 668265263 + 1274126177) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h = (h ^ (h >> 16)) & 0xFFFFFFFF
	return float(h) / 4294967296.0


## smooth value noise in [-1, 1], a pure function of t
static func noise1(t: float, seed: int) -> float:
	var i := int(floor(t))
	var u := t - float(i)
	u = u * u * (3.0 - 2.0 * u)
	return lerpf(hash01(i, seed), hash01(i + 1, seed), u) * 2.0 - 1.0


static func fbm(t: float, seed: int) -> float:               # three octaves, about [-1, 1]
	return (noise1(t, seed) + 0.5 * noise1(t * 2.03 + 11.0, seed + 101) + 0.25 * noise1(t * 4.01 + 23.0, seed + 202)) / 1.75
