extends RefCounted
## People who only walk through the back of a shot, by a few numbers read from the picture, given in the form of a measured person, so that the same fit makes their take.
## row: from, to = [x, z] of the hips at the first and the last frame: the course (how far along it they are follows from them and from the landings, see _together); land = [[frame, "l"|"r", x of the ankle along the way]...], every landing in order, also the ones before and after;
## reach = how far the hands swing (1 = freely, 0.3 = one holds a strap); head = [[frame, yaw, down]...].        License: AGPL-3.0-or-later (godot_clay)

const AHEAD := 0.03          # m: a foot that carries the body is that far before the hips in the middle of its step
## Hips and landings are read from the picture each by itself, and nobody walks for long with the body before the feet or behind them: half-way between two landings the hips are over the foot that stands. (Read 20 cm apart, each foot came down
## hardly in front of the body and hung half a metre behind it.) So both meet half-way. Gives how far along the way the hips are, [at frame 0, more in a frame], and moves the landings (along the way too).
static func _together(land: Array, a0: Vector3, a1: Vector3, way: Vector3, f0: int, f1: int) -> Array:
	var t := []; var x := []; var pace := a0.distance_to(a1) / (f1 - 1 - f0)
	for i in land.size() - 1:
		var on: float = (land[i][0] + land[i + 1][0]) * 0.5
		if on > f0 - 14.0 and on < f1 + 14.0: t.append(on); x.append((land[i][2] - a0.x) / way.x - AHEAD)
	var n := t.size(); var mt := 0.0; var mx := 0.0; var a := 0.0; var b := 0.0
	for i in n: mt += t[i] / n; mx += x[i] / n
	for i in n: a += (t[i] - mt) * (x[i] - mx); b += (t[i] - mt) ** 2
	var at: float = mx - mt * a / b; var off := func(f: float) -> float: return 0.5 * (pace * (f - f0) - at - a / b * f)
	for i in land.size(): var on: float = (land[i][0] + land[i + 1][0]) * 0.5 if i + 1 < land.size() else 1.5 * land[i][0] - 0.5 * land[i - 1][0]; land[i] = [land[i][0], land[i][1], (land[i][2] - a0.x) / way.x + float(off.call(on))]
	return [(at - pace * f0) * 0.5, (a / b + pace) * 0.5]

static func person(sk: Object, s: float, r: Dictionary, frames: int) -> Dictionary:
	var p := {"joints": {}, "joint_conf": {}, "hips": [], "body_yaw": [], "head": [], "eyes": [], "l_down": [], "r_down": [], "face": {}}
	for k: String in ["hips", "body_yaw", "head", "eyes", "l_down", "r_down"]: p[k].resize(frames)
	var names := {"neck": "Neck", "head": "Head", "l_shoulder": "LeftArm", "r_shoulder": "RightArm", "l_ankle": "LeftFoot", "r_ankle": "RightFoot", "l_elbow": "LeftForeArm", "r_elbow": "RightForeArm", "l_wrist": "LeftHand", "r_wrist": "RightHand"}
	for n: String in names: var a := []; a.resize(frames); p.joints[n] = a
	var rest := func(n: String) -> Vector3: var q: Array = sk.rest64[sk.index[n]]; return Vector3(q[0], q[1], q[2]) * s
	var a0 := Vector3(r.from[0], 0, r.from[1]); var a1 := Vector3(r.to[0], 0, r.to[1]); var f0 := int(r.f0); var f1 := int(r.f1); var way := (a1 - a0).normalized(); var yaw := rad_to_deg(atan2(way.x, way.z)); var left := Vector3.UP.cross(way)
	var hip: Vector3 = rest.call("Hips"); var up: float = rest.call("LeftArm").distance_to(rest.call("LeftForeArm")); var fore: float = rest.call("LeftForeArm").distance_to(rest.call("LeftHand")); var land: Array = r.land.duplicate(); var free: float = r.get("reach", 1.0)
	var goes := _together(land, a0, a1, way, f0, f1)
	for f in range(f0, f1):
		var at: Vector3 = a0 + way * (goes[0] + goes[1] * f); var j := 0
		while j < land.size() - 2 and f >= land[j + 1][0]: j += 1
		# u: from one landing (0) to the next (1); the foot that landed last is in front
		var u := clampf(float(f - land[j][0]) / (land[j + 1][0] - land[j][0]), 0.0, 1.0); var front := 1.0 if land[j][1] == "l" else -1.0; var turn := front * cos(u * PI)
		var low: float = -0.022 * s * (0.5 + 0.5 * cos(u * TAU)) - 0.006; var side := front * sin(u * PI) * 0.018
		var h := at + Vector3.UP * (hip.y + low - 0.012) + left * side; p.hips[f] = _a(h); p.body_yaw[f] = yaw - turn * 5.0
		var chest := Basis(Vector3.UP, deg_to_rad(yaw + turn * 6.0)); var lean := chest * Basis(Vector3.RIGHT, 0.045)      # the shoulders turn against the hips
		for n: String in ["neck", "head", "l_shoulder", "r_shoulder"]: p.joints[n][f] = _a(h + lean * (rest.call(names[n]) - hip))
		var d := 1.0
		for k: String in ["l", "r"]:
			var swing := -turn * d * 0.36 * free; var sh := _v(p.joints[k + "_shoulder"][f]); var bend := 0.30 + 0.22 * maxf(0.0, swing) + (1.0 - free) * 0.35
			var B := chest * Basis(Vector3.BACK, d * 0.10); var e := sh + B * Vector3(0, -cos(swing), sin(swing)) * up; p.joints[k + "_elbow"][f] = _a(e); p.joints[k + "_wrist"][f] = _a(e + B * Vector3(0, -cos(swing + bend), sin(swing + bend)) * fore)
			# the last landing of this foot, and when it leaves the ground: a quarter of a step after the other one has come down
			var i := j if land[j][1] == k else j - 1; var off: float = 1e9
			if i + 1 < land.size(): var next: float = land[i + 2][0] if i + 2 < land.size() else land[i + 1][0] + 13.0; off = land[i + 1][0] + 0.24 * (next - land[i + 1][0])
			p[k + "_down"][f] = i >= 0 and f <= off
			if i >= 0 and f <= off: var stand: Vector3 = a0 + way * land[i][2] + left * d * 0.055; stand.y = rest.call("LeftFoot").y; p.joints[k + "_ankle"][f] = _a(stand)
			d = -1.0
		var t := [yaw, 3.0]; var keys: Array = r.get("head", [])
		for n in keys.size(): if f >= keys[n][0]: var q: Array = keys[mini(n + 1, keys.size() - 1)]; var v: float = 0.0 if q[0] == keys[n][0] else clampf(float(f - keys[n][0]) / (q[0] - keys[n][0]), 0.0, 1.0); t = [lerpf(keys[n][1], q[1], smoothstep(0.0, 1.0, v)), lerpf(keys[n][2], q[2], v)]
		p.head[f] = [t[0], t[1], 0.0]
	return p

static func _a(v: Vector3) -> Array: return [v.x, v.y, v.z]
static func _v(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
