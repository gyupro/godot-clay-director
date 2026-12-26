extends RefCounted
## Keeps a whole body in the picture of a camera that only follows a point of it: a stride, a crouch, an arm up. First the head turns as far as the joints ask,
## then, where the body is too big for the lens, the camera goes back; both eased over the frames around, so that nothing jerks.
## Ported from CozyClay 3.3.10: src/camera-hold-body.js.   License: AGPL-3.0-or-later (godot_clay).
## Inside, a camera is [x, y, z, yaw, pitch] and a body a PackedFloat64Array of its joints, three numbers each.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const MARGIN := 0.92          # the share of the half picture the joints may reach
const STEP := 0.04
const STEPS := 80
const TILT := 1.5
const NEAR := 0.05

static func joints(v: Variant) -> PackedFloat64Array:
	if v is PackedFloat64Array: return v
	var out := PackedFloat64Array()
	if v is PackedVector3Array: for p: Vector3 in v: out.append(p.x); out.append(p.y); out.append(p.z)
	elif v is Array: for p: Array in v: out.append(p[0]); out.append(p[1]); out.append(p[2])
	return out
## Where the joints lie in the picture, [left, right, low, high] with -1..1 for its edges; [] when one is behind the lens. tv: the tangent of half the lens.
static func box(c: Array, pts: PackedFloat64Array, tv: float, aspect: float) -> Array:
	var cy := cos(c[3]); var sy := sin(c[3]); var cp := cos(c[4]); var sp := sin(c[4]); var fx := -sy * cp; var fz := -cy * cp; var ux := sy * sp; var uz := cy * sp; var px: float = c[0]; var py: float = c[1]; var pz: float = c[2]          # (right is cy, 0, -sy; up is right x forward)
	var x0 := INF; var x1 := -INF; var y0 := INF; var y1 := -INF
	for i in range(0, pts.size(), 3):
		var x := pts[i] - px; var y := pts[i + 1] - py; var z := pts[i + 2] - pz; var deep := x * fx + y * sp + z * fz
		if deep <= NEAR: return []
		var a := (x * cy - z * sy) / (deep * tv * aspect); var b := (x * ux + y * cp + z * uz) / (deep * tv)
		if a < x0: x0 = a
		if a > x1: x1 = a
		if b < y0: y0 = b
		if b > y1: y1 = b
	return [x0, x1, y0, y1]
static func _holds(b: Array, m: float) -> bool: return b.size() > 0 and b[0] >= -m and b[1] <= m and b[2] >= -m and b[3] <= m
static func _into(lo: float, hi: float, m: float) -> float: return (lo + hi) / 2.0 if hi - lo > 2.0 * m else hi - m if hi > m else lo + m if lo < -m else 0.0
static func _aim(c: Array, pts: PackedFloat64Array, tv: float, aspect: float, m: float, steps: int) -> Array:
	var out := c.duplicate()
	for i in steps:
		var b := box(out, pts, tv, aspect)
		if b.is_empty(): return out
		var dx := _into(b[0], b[1], m); var dy := _into(b[2], b[3], m)
		if absf(dx) < 1e-4 and absf(dy) < 1e-4: return out
		out[3] -= atan(dx * tv * aspect); out[4] = clampf(out[4] + atan(dy * tv), -TILT, TILT)
	return out
## The aim the search comes to rest at, or [].
static func _rest(c: Array, pts: PackedFloat64Array, tv: float, aspect: float, m: float) -> Array:
	var out := _aim(c, pts, tv, aspect, m, 60); var b := box(out, pts, tv, aspect); return out if b.size() and absf(_into(b[0], b[1], m)) < 1e-4 and absf(_into(b[2], b[3], m)) < 1e-4 else []
static func _middle(pts: PackedFloat64Array) -> Array:
	var x := 0.0; var z := 0.0; var n := pts.size() / 3
	for i in range(0, pts.size(), 3): x += pts[i]; z += pts[i + 2]
	return [x / n, z / n]
static func _back(c: Array, mid: Array, by: float) -> Array:
	if not by > 0.0: return c
	var x: float = c[0] - mid[0]; var z: float = c[2] - mid[1]; var l := sqrt(x * x + z * z); return [c[0] + (x / l if l > 1e-6 else 1.0) * by, c[1], c[2] + (z / l if l > 1e-6 else 0.0) * by, c[3], c[4]]
## [the camera that holds this frame's joints, how far it went back].
static func _fit(c: Array, pts: PackedFloat64Array, tv: float, aspect: float, dolly: bool, m: float) -> Array:
	var mid := _middle(pts); var far := sqrt(pow(c[0] - mid[0], 2.0) + pow(c[2] - mid[1], 2.0)); var by := 0.0; var out := _aim(c, pts, tv, aspect, m, 12); var k := 0
	while dolly and k < STEPS and not _holds(box(out, pts, tv, aspect), m): by += STEP * maxf(far + by, 0.5); out = _aim(_back(c, mid, by), pts, tv, aspect, m, 12); k += 1
	return [out, by]
## The highest within w frames, then the mean of those: smooth and never less than asked.
static func _ease_up(v: PackedFloat64Array, w: int) -> PackedFloat64Array:
	var n := v.size(); var top := PackedFloat64Array(); var out := PackedFloat64Array()
	for i in n:
		var m := 0.0
		for k in range(maxi(0, i - w), mini(n - 1, i + w) + 1): if v[k] > m: m = v[k]
		top.append(m)
	for i in n: out.append(_mean(top, i, w))
	return out
static func _mean(v: PackedFloat64Array, i: int, w: int) -> float:
	var s := 0.0
	for k in range(-w, w + 1): s += v[clampi(i + k, 0, v.size() - 1)]
	return s / (2 * w + 1)
static func _ease_both(v: PackedFloat64Array, w: int) -> PackedFloat64Array:
	var up := PackedFloat64Array(); var down := PackedFloat64Array()
	for x in v: up.append(maxf(x, 0.0)); down.append(maxf(-x, 0.0))
	up = _ease_up(up, w); down = _ease_up(down, w)
	for i in up.size(): up[i] -= down[i]
	return up
static func _wrap(a: float) -> float: return atan2(sin(a), cos(a))

## track: a frame {pos, yaw, pitch, ..}; bodies: the joints of that frame or null. o: {fovDeg, aspect, dolly (may the camera move), fps, margin, easeSeconds}.
## Frames that roll the picture stay as they are.
static func hold(track: Array, bodies: Array, o: Dictionary) -> Array:
	var aspect: float = o.aspect if JS.is_num(o.get("aspect")) else 0.0
	if not aspect > 0.0: return track
	var n := track.size(); var on := []; var tv := PackedFloat64Array(); var pts := []; var m: float = o.get("margin", MARGIN); var dolly: bool = o.get("dolly", true); var cams := []; var any := false
	for f in n:
		var s: Variant = track[f]; var fov: Variant = (s.fovDeg if JS.is_num(s.get("fovDeg")) else o.get("fovDeg")) if s != null else null; pts.append(joints(bodies[f]) if f < bodies.size() else PackedFloat64Array()); tv.append(tan(fov * PI / 360.0) if JS.is_num(fov) else NAN)
		on.append(s != null and not s.get("rollDeg") and not pts[f].is_empty() and is_finite(tv[f])); cams.append([s.pos.x, s.pos.y, s.pos.z, s.yaw, s.pitch] if on[f] else []); any = any or on[f]
	if not any: return track
	var w := maxi(1, JS.round_i(o.get("easeSeconds", 0.4) * o.get("fps", 24.0))); var by := PackedFloat64Array()
	for f in n: by.append(_fit(cams[f], pts[f], tv[f], aspect, true, m)[1] if dolly and on[f] else 0.0)
	by = _ease_up(by, w); var tilts := PackedFloat64Array(); var pans := PackedFloat64Array(); var moved := []
	for f in n:
		moved.append(_back(cams[f], _middle(pts[f]), by[f]) if on[f] else []); var a: Array = _rest(moved[f], pts[f], tv[f], aspect, m) if on[f] else []
		tilts.append(a[4] - moved[f][4] if a.size() else 0.0); pans.append(_wrap(a[3] - moved[f][3]) if a.size() else 0.0)
	tilts = _ease_both(tilts, w); pans = _ease_both(pans, w); var out := []; var loose := []; var some := false
	for f in n:
		if not on[f]: out.append([]); loose.append(false); continue
		var c: Array = moved[f].duplicate(); c[3] += pans[f]; c[4] += tilts[f]; var ok := _holds(box(c, pts[f], tv[f], aspect), m)
		if not ok:
			var got: Array = _fit(c, pts[f], tv[f], aspect, dolly, m)[0]; ok = _holds(box(got, pts[f], tv[f], aspect), m)
			if ok: c = got
			else:
				var still := _rest(got, pts[f], tv[f], aspect, m)
				if still.size(): c = still; ok = _holds(box(c, pts[f], tv[f], aspect), m)
		out.append(c); loose.append(not ok); some = some or not ok
	if some:
		# what no aim holds takes the mean of the turns around it, over fewer frames the nearer one is that holds
		var reach := PackedInt32Array(); var d := w; var pan := PackedFloat64Array(); var tilt := PackedFloat64Array()
		for f in n: d = d + 1 if loose[f] else 0; reach.append(mini(w, d)); pan.append(_wrap(out[f][3] - moved[f][3]) if on[f] else 0.0); tilt.append(out[f][4] - moved[f][4] if on[f] else 0.0)
		d = w
		for f in range(n - 1, -1, -1): d = d + 1 if loose[f] else 0; reach[f] = mini(reach[f], d)
		for f in n: if loose[f]: var own: float = moved[f][4]; out[f] = [out[f][0], out[f][1], out[f][2], moved[f][3] + _mean(pan, f, reach[f]), maxf(minf(-TILT, own), minf(maxf(TILT, own), own + _mean(tilt, f, reach[f])))]
	return range(n).map(func(f: int) -> Variant: return track[f].merged({"pos": {"x": out[f][0], "y": out[f][1], "z": out[f][2]}, "yaw": out[f][3], "pitch": out[f][4]}, true) if on[f] else track[f])
