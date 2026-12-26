extends RefCounted
## addons/godot_clay/motion/motion_plan.gd — the lower-body planner of one figure: root motion, body facing, walking
## with planted feet, turning on the spot, sitting down / getting up. Built ONCE from the cue sheet, then a pure
## function of the frame number (random access, deterministic): state(f) = where the hips are, foot(side, f) = where
## each ankle is in the world.
##
## Ported from godot_cartoon project/acting/motion.gd (the author's own project; walk / turn / sit / stand / rise kept
## as they are, frame counts scaled from its 24 fps to `fps`). Left out: chair roll and tow, kneel, sidestep, warp.
## Added here: segments that a clip drives ("gait" = a looping run cycle along the path, its phase locked to the
## distance covered; "clip" = a root-motion clip that carries the root), during which the feet belong to the clip.
## License: AGPL-3.0-or-later (godot_clay).
##
## The root is the floor point under the hips (standing: between the feet; seated: the seat point). Feet are world
## plants: a foot stays exactly where it landed until its next step, so nothing slides. Yaw 0 faces +Z.
##
## Cues (see docs/reference.md "모션"):
##   { f, who, move: "target" | [x, z] | [[x, z], ...], dur?, speed?, face?: yaw | "target", lead?: "L" | "R", gait?: clip }
##   { f, who, turn: yaw | "target", dur? }
##   { f, who, sit: "seat name" | { pos, yaw, h?, feet? }, dur? }     stand in front of the seat first ("<seat>.front")
##   { f, who, stand: true, dur? }                                    rise from the seat onto the tucked feet
##   { f, who, rise: 0..1, dur? }                                     hold a level between seated (0) and standing (1)

const INF := 1.0e9

var fps := 24.0
var K := 1.0                   # frames per godot_cartoon frame (fps / 24)
var hipY := 0.93
var ankleY := 0.105
var footX := 0.091
var foot_yaw := 0.10
var thigh := 0.41
var r0 := 0.09
var sc := 1.0                  # leg length relative to the reference figure (0.82 m)
var init := {}
var segs: Array = []
var plants := {"L": [], "R": []}
var seats := {}                # named seats from the cue sheet
var resolve: Callable          # name -> Vector3 (world), for move / turn targets


## def: { hipY (hip joint height), ankleY, footX (half stance width), footYaw, r0 (hip joint above a seat top) };
## cfg: the figure's "cast" entry { pos: [x, y, z], yaw } or { seat }; cues: this figure's lower-body cues. A `move`
## with `gait` carries _gait_speed (the clip's own speed), a `do` with a root-motion clip _traj (Callable(seconds) ->
## Transform3D, model space) and _len (seconds): the actor fills those in before setup.
func setup(def: Dictionary, cfg: Dictionary, cues: Array, p_seats: Dictionary, p_resolve: Callable, p_fps: float = 24.0) -> void:
	fps = p_fps
	K = fps / 24.0
	hipY = float(def.hipY)
	ankleY = float(def.ankleY)
	footX = float(def.footX)
	foot_yaw = float(def.get("footYaw", 0.10))
	thigh = (hipY - ankleY) * 0.5
	r0 = float(def.get("r0", 0.09))
	sc = (hipY - ankleY) / 0.82
	seats = p_seats
	resolve = p_resolve
	var st := {"pos": Vector3.ZERO, "yaw": 0.0, "u": 1.0, "seat": null}
	if cfg.has("seat"):
		var se := _seat(cfg.seat)
		st.seat = se
		st.u = 0.0
		st.pos = se.pos
		st.yaw = se.yaw
		for s in ["L", "R"]:
			plants[s].append(_plant(-INF, _seat_foot(se, s, se.fz), se.yaw + _sg(s) * 0.08))
	else:
		var a: Array = cfg.get("pos", [0, 0, 0])
		st.pos = Vector3(a[0], a[1], a[2])
		st.yaw = float(cfg.get("yaw", 0.0))
		for s in ["L", "R"]:
			plants[s].append(_plant(-INF, _stance_foot(st.pos, st.yaw, s), st.yaw + _sg(s) * foot_yaw))
	init = st
	var sorted := cues.duplicate()
	sorted.sort_custom(func(x, y): return float(x.f) < float(y.f))
	for q in sorted:
		var f0 := float(q.f)
		if not segs.is_empty():
			f0 = maxf(f0, float(segs[-1].f1))             # one thing at a time: a cue that starts early waits
		if q.has("move"):
			st = _walk(st, f0, q)
		elif q.has("turn"):
			st = _turn(st, f0, _yaw_of(q.turn, st.pos), float(q.get("dur", 14 * K)))
		elif q.has("sit"):
			st = _rise(st, f0, 0.0, float(q.get("dur", 30 * K)), _seat(q.sit))
		elif q.has("stand"):
			st = _rise(st, f0, 1.0, float(q.get("dur", 26 * K)), null)
		elif q.has("rise"):
			st = _rise(st, f0, float(q.rise), float(q.get("dur", 16 * K)), null)
		elif q.has("_traj"):
			st = _clip(st, f0, q)


# ------------------------------------------------------------------ helpers
static func _sg(s: String) -> float:
	return 1.0 if s == "L" else -1.0


static func _ease(u: float) -> float:
	var x := clampf(u, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func _fwd(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))


static func _left(yaw: float) -> Vector3:
	return Vector3(cos(yaw), 0, -sin(yaw))


static func _plant(f0: float, p: Vector3, yaw: float, pitch: float = 0.0) -> Dictionary:
	return {"f0": f0, "f1": INF, "p": p, "yaw": yaw, "pitch": pitch}


func _stance_foot(pos: Vector3, yaw: float, s: String) -> Vector3:
	return pos + _left(yaw) * (_sg(s) * footX) + Vector3(0, ankleY, 0)


func _seat_foot(se: Dictionary, s: String, fz: float) -> Vector3:
	return se.pos + _left(se.yaw) * (_sg(s) * float(se.fx)) + _fwd(se.yaw) * fz + Vector3(0, ankleY, 0)


## seat spec -> { pos (floor point under the hips), yaw, h (seat top), fz (feet forward when settled), fzt (tucked), fx }
func _seat(spec: Variant) -> Dictionary:
	var q: Dictionary = seats[spec] if spec is String else spec
	var a: Array = q.pos
	var se := {"pos": Vector3(a[0], a[1], a[2]), "yaw": float(q.get("yaw", 0.0)), "h": float(q.get("h", 0.485)),
		"fzt": thigh * 0.55, "fz": thigh * 0.96, "fx": footX * 1.15 * float(q.get("spread", 1.0))}
	var ft: Variant = q.get("feet", "flat")
	if ft is String:
		if ft == "tucked":
			se.fz = se.fzt
	else:
		se.fx = float(ft[0])
		se.fz = float(ft[1])
	se.fzt = minf(se.fzt, se.fz)
	return se


## the point to stand on before sitting down / after getting up
func seat_front(spec: Variant) -> Vector3:
	var se := _seat(spec)
	return se.pos + _fwd(se.yaw) * float(se.fzt)


func _rise_pose(se: Dictionary, u: float) -> Dictionary:
	var ysit: float = float(se.h) + r0 - hipY
	return {"pos": se.pos + _fwd(se.yaw) * (float(se.fzt) * _ease(u * 1.7)),
		"hips_y": lerpf(ysit, 0.0, _ease((u - 0.1) / 0.9)), "lean": 0.36 * sin(PI * clampf(u, 0.0, 1.0))}


func _pt(name: String) -> Vector3:
	if name.ends_with(".front") and seats.has(name.trim_suffix(".front")):
		return seat_front(name.trim_suffix(".front"))
	return resolve.call(name)


func _yaw_of(v: Variant, from: Vector3) -> float:
	if v is String:
		var t: Vector3 = _pt(v)
		return atan2(t.x - from.x, t.z - from.z)
	return float(v)


func _step(s: String, f_lift: float, f_land: float, p: Vector3, yaw: float, pitch: float = 0.0) -> void:
	var last: Dictionary = plants[s][-1]
	f_lift = maxf(f_lift, float(last.f0) + 0.5)
	f_land = maxf(f_land, f_lift + 2.0)
	last.f1 = f_lift
	plants[s].append(_plant(f_land, p, yaw, pitch))


func _foot_off(s: String, p: Vector3) -> float:
	var q: Vector3 = plants[s][-1].p
	return Vector2(q.x - p.x, q.z - p.z).length()


# ------------------------------------------------------------------ builders (each returns the state after the cue)
func _walk(st: Dictionary, f0: float, q: Dictionary) -> Dictionary:
	var pts: Array = [st.pos]
	var mv: Variant = q.move
	if mv is String:
		pts.append(_pt(mv))
	elif mv[0] is Array or mv[0] is String:
		for e in mv:
			pts.append(_pt(e) if e is String else Vector3(e[0], st.pos.y, e[1]))
	else:
		pts.append(Vector3(mv[0], st.pos.y, mv[1]))
	for i in pts.size():
		pts[i] = Vector3(pts[i].x, st.pos.y, pts[i].z)
	# round the corners (Chaikin, ends kept), then resample every 2 cm
	for it in 3:
		if pts.size() < 3:
			break
		var np: Array = [pts[0]]
		for i in range(0, pts.size() - 1):
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			if i > 0:
				np.append(a.lerp(b, 0.25))
			if i < pts.size() - 2:
				np.append(a.lerp(b, 0.75))
		np.append(pts[-1])
		pts = np
	var P: Array = [pts[0]]
	var S: Array = [0.0]
	for i in range(1, pts.size()):
		var a2: Vector3 = P[-1]
		var b2: Vector3 = pts[i]
		var dl := a2.distance_to(b2)
		var n2 := maxi(1, int(ceil(dl / 0.02)))
		for k in range(1, n2 + 1):
			P.append(a2.lerp(b2, float(k) / n2))
			S.append(S[-1] + dl / n2)
	var L: float = S[-1]
	var end: Dictionary = st.duplicate()
	end.seat = null
	end.u = 1.0
	if L < 0.04:
		if q.has("face"):
			return _turn(st, f0, _yaw_of(q.face, st.pos), float(q.get("dur", 14 * K)))
		return end
	var has_face := q.has("face")
	var yaw_end := _path_yaw(P, S, L)
	var face := _yaw_of(q.face, P[-1]) if has_face else yaw_end
	end.pos = P[-1]
	end.yaw = float(st.yaw) + wrapf(face - float(st.yaw), -PI, PI)
	if q.has("gait"):
		# a clip's cycle carries the figure: no footfalls are planned, the feet are the clip's until the end of the path
		var vg := float(q.get("speed", float(q.get("_gait_speed", 2.6))))
		var Tg := maxf(float(q.get("dur", round(L / vg * fps + 6.0 * K))), 8.0 * K)
		for s in ["L", "R"]:
			_step(s, f0, f0 + Tg, _stance_foot(end.pos, end.yaw, s), end.yaw + _sg(s) * foot_yaw)
		segs.append({"kind": "gait", "f0": f0, "f1": f0 + Tg, "a": st, "b": end, "P": P, "S": S, "L": L, "ramp": clampf(5.0 * K / Tg, 0.06, 0.3),
			"face": face, "has_face": has_face, "gait": str(q.gait), "blend": float(q.get("blend", 5 * K))})
		return end
	var v := float(q.get("speed", 1.2)) * sc
	var T := float(q.get("dur", round(L / v * fps + 9.0 * K)))
	T = maxf(T, 8.0 * K)
	var v_eff := L / (T / fps)
	var sl := 0.66 * sc * clampf(v_eff / (1.2 * sc), 0.55, 1.15)
	var n := maxi(1, int(round(L / sl)))
	var ramp := clampf(7.0 * K / T, 0.08, 0.3)
	var yaw0 := _path_yaw(P, S, 0.2)
	var lead: String = q.get("lead", "L" if wrapf(yaw0 - float(st.yaw), -PI, PI) > 0.5 else "R")
	var tk: Array = [f0]
	for k in range(1, n + 1):
		tk.append(f0 + T * _trap_inv((k - 0.5) / n, ramp))
	tk.append(f0 + T)
	var sides: Array = []
	for k in range(1, n + 2):
		var s: String = lead if k % 2 == 1 else ("R" if lead == "L" else "L")
		sides.append(s)
		var arc := minf(float(k) / n, 1.0) * L
		var yw := _path_yaw(P, S, arc)
		if k >= n:
			yw = face if has_face else yaw_end
		var base := _path_pt(P, S, arc)
		var p := base + _left(yw) * (_sg(s) * footX) + Vector3(0, ankleY, 0)
		var lift: float = f0 if k == 1 else tk[k - 1] + 0.15 * (tk[k] - tk[k - 1])
		_step(s, lift, tk[k], p, yw + _sg(s) * foot_yaw * 0.7)
	segs.append({"kind": "walk", "f0": f0, "f1": f0 + T, "a": st, "b": end, "P": P, "S": S, "L": L, "ramp": ramp, "tk": tk,
		"sides": sides, "face": face, "has_face": has_face, "amp": clampf(L / n / (0.66 * sc), 0.3, 1.1)})
	return end


static func _trap(x: float, r: float) -> float:
	var vm := 1.0 / (1.0 - r)
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	if x < r:
		return vm * x * x / (2.0 * r)
	if x < 1.0 - r:
		return vm * (x - r * 0.5)
	return 1.0 - vm * (1.0 - x) * (1.0 - x) / (2.0 * r)


static func _trap_inv(y: float, r: float) -> float:
	var lo := 0.0
	var hi := 1.0
	for i in 24:
		var m := (lo + hi) * 0.5
		if _trap(m, r) < y:
			lo = m
		else:
			hi = m
	return (lo + hi) * 0.5


static func _path_i(S: Array, a: float) -> int:
	var lo := 0
	var hi := S.size() - 1
	while hi - lo > 1:
		var m := (lo + hi) >> 1
		if float(S[m]) <= a:
			lo = m
		else:
			hi = m
	return lo


static func _path_pt(P: Array, S: Array, a: float) -> Vector3:
	a = clampf(a, 0.0, float(S[-1]))
	var i := _path_i(S, a)
	var d := float(S[i + 1]) - float(S[i])
	return P[i].lerp(P[i + 1], 0.0 if d < 1e-9 else (a - float(S[i])) / d)


static func _path_yaw(P: Array, S: Array, a: float) -> float:
	var L: float = S[-1]
	var p0 := _path_pt(P, S, clampf(a - 0.12, 0.0, L))
	var p1 := _path_pt(P, S, clampf(a + 0.12, 0.0, L))
	return atan2(p1.x - p0.x, p1.z - p0.z)


func _turn(st: Dictionary, f0: float, yaw_b: float, dur: float) -> Dictionary:
	var end: Dictionary = st.duplicate()
	var dy := wrapf(yaw_b - float(st.yaw), -PI, PI)
	end.yaw = float(st.yaw) + dy
	if absf(dy) > 0.2 and float(st.u) > 0.9:
		var s1 := "L" if dy > 0.0 else "R"
		var s2 := "R" if dy > 0.0 else "L"
		_step(s1, f0, f0 + dur * 0.5, _stance_foot(st.pos, end.yaw, s1), end.yaw + _sg(s1) * foot_yaw)
		_step(s2, f0 + dur * 0.5, f0 + dur, _stance_foot(st.pos, end.yaw, s2), end.yaw + _sg(s2) * foot_yaw)
	segs.append({"kind": "turn", "f0": f0, "f1": f0 + dur, "a": st, "b": end})
	return end


func _rise(st: Dictionary, f0: float, u_b: float, dur: float, new_seat: Variant) -> Dictionary:
	var a: Dictionary = st.duplicate()
	if new_seat != null:
		a.seat = new_seat
	if a.seat == null:
		return st
	var se: Dictionary = a.seat
	var end: Dictionary = a.duplicate()
	end.u = u_b
	end.pos = _rise_pose(se, u_b).pos
	end.yaw = float(st.yaw) + wrapf(float(se.yaw) - float(st.yaw), -PI, PI)
	var off: Vector3 = st.pos - _rise_pose(se, float(st.u)).pos
	var delay := 0.0
	if float(st.u) < 0.05 and u_b > 0.05:
		# getting up: pull the feet back under the seat edge first
		if float(se.fz) > float(se.fzt) + 0.04:
			_step("L", f0, f0 + 6.0 * K, _seat_foot(se, "L", se.fzt), se.yaw + 0.08)
			_step("R", f0 + 4.0 * K, f0 + 10.0 * K, _seat_foot(se, "R", se.fzt), se.yaw - 0.08)
			delay = minf(5.0 * K / dur, 0.3)
	elif float(st.u) > 0.05:
		var k := 0.0
		for s in ["L", "R"]:
			var tp := _seat_foot(se, s, se.fzt)
			if _foot_off(s, tp) > 0.05:
				_step(s, f0 + k * 5.0 * K, f0 + (k * 5.0 + 7.0) * K, tp, se.yaw + _sg(s) * 0.08)
				k += 1.0
	if u_b < 0.05 and float(se.fz) > float(se.fzt) + 0.04:
		# settled: the feet slide out to where they rest
		_step("L", f0 + dur + 5.0 * K, f0 + dur + 12.0 * K, _seat_foot(se, "L", se.fz), se.yaw + 0.08)
		_step("R", f0 + dur + 10.0 * K, f0 + dur + 17.0 * K, _seat_foot(se, "R", se.fz), se.yaw - 0.08)
	segs.append({"kind": "rise", "f0": f0, "f1": f0 + dur, "a": a, "b": end, "off": off, "delay": delay, "u0": float(st.u), "yaw0": float(st.yaw)})
	return end


# a root-motion clip carries the root: q._traj(seconds) -> Transform3D in model space, q._len seconds, q.speed
func _clip(st: Dictionary, f0: float, q: Dictionary) -> Dictionary:
	var rate := float(q.get("speed", 1.0))
	var dur := float(q.get("dur", round(float(q._len) / rate * fps)))
	var end: Dictionary = st.duplicate()
	var seg := {"kind": "clip", "f0": f0, "f1": f0 + dur, "a": st, "b": end, "traj": q._traj, "rate": rate, "len": float(q._len), "blend": float(q.get("blend", 5 * K))}
	var tr := _clip_xf(seg, f0 + dur)
	end.pos = tr.origin
	end.yaw = float(st.yaw) + tr.basis.get_euler().y
	for s in ["L", "R"]:
		_step(s, f0, f0 + dur, _stance_foot(end.pos, end.yaw, s), end.yaw + _sg(s) * foot_yaw)
	segs.append(seg)
	return end


# the root during a clip segment: origin = world position, basis = the clip's own turn (about Y)
func _clip_xf(sg: Dictionary, f: float) -> Transform3D:
	var t := minf((f - float(sg.f0)) / fps * float(sg.rate), float(sg.len))
	var tr: Transform3D = sg.traj.call(t)
	var a: Dictionary = sg.a
	return Transform3D(Basis(Vector3.UP, tr.basis.get_euler().y), a.pos + Basis(Vector3.UP, float(a.yaw)) * Vector3(tr.origin.x, 0.0, tr.origin.z))


# ------------------------------------------------------------------ evaluation
## { pos, yaw, u, seat, hips_y, lean, seated, bob, sway, ptwist, arm, amp, clip (0..1: how much a clip owns the legs),
##   walk: { k, ph, side } | null, gait: { name, arc } | null }
func state(f: float) -> Dictionary:
	var sg: Dictionary = {}
	for q in segs:
		if float(q.f0) <= f:
			sg = q
		else:
			break
	var st: Dictionary
	var gait := {"bob": 0.0, "sway": 0.0, "ptwist": 0.0, "arm": 0.0, "amp": 0.0, "clip": 0.0, "walk": null, "gait": null}
	var extra_y := 0.0
	var extra_lean := 0.0
	if sg.is_empty():
		st = init.duplicate()
	elif f >= float(sg.f1):
		st = sg.b.duplicate()
		if sg.kind == "rise" and float(sg.b.u) < 0.05:
			var x := (f - float(sg.f1)) / (12.0 * K)          # the seat gives a little, then comes back
			if x < 1.0:
				extra_y = -0.014 * sin(PI * x) * (1.0 - x)
				extra_lean = -0.05 * sin(PI * x) * (1.0 - x)
	else:
		var t := (f - float(sg.f0)) / (float(sg.f1) - float(sg.f0))
		var a: Dictionary = sg.a
		var b: Dictionary = sg.b
		st = b.duplicate()
		match sg.kind:
			"walk", "gait":
				var arc: float = _trap(t, sg.ramp) * float(sg.L)
				st.pos = _path_pt(sg.P, sg.S, arc)
				var T: float = float(sg.f1) - float(sg.f0)
				var yaw: float = lerp_angle(float(a.yaw), _path_yaw(sg.P, sg.S, minf(arc + 0.2, float(sg.L))), _ease((f - float(sg.f0)) / minf(14.0 * K, T * 0.4)))
				if sg.has_face:
					yaw = lerp_angle(yaw, float(sg.face), _ease((f - (float(sg.f1) - 12.0 * K)) / (12.0 * K)))
				st.yaw = yaw
				if sg.kind == "gait":
					gait.clip = minf(_ease((f - float(sg.f0)) / float(sg.blend)), _ease((float(sg.f1) - f) / float(sg.blend)))
					gait.gait = {"name": sg.gait, "arc": arc}
				else:
					var tk: Array = sg.tk
					var k := 1
					while k < tk.size() - 1 and f >= float(tk[k]):
						k += 1
					var ph := clampf((f - float(tk[k - 1])) / maxf(float(tk[k]) - float(tk[k - 1]), 1e-3), 0.0, 1.0)
					var sw := 1.0 if sg.sides[k - 1] == "R" else -1.0
					var amp: float = float(sg.amp) * minf(1.0, minf((f - float(sg.f0)) / (8.0 * K), (float(sg.f1) - f) / (8.0 * K)))
					gait.amp = amp
					gait.bob = (-0.024 + 0.034 * sin(PI * ph)) * amp * sc
					gait.sway = -sw * 0.016 * amp * sin(PI * ph)       # over the standing foot
					gait.ptwist = sw * 0.10 * amp * -cos(PI * ph)
					gait.arm = sw * amp * -cos(PI * ph)
					gait.walk = {"k": k, "ph": ph, "side": sg.sides[k - 1], "n": tk.size() - 1}
					extra_lean = 0.035 * amp
			"turn":
				st.yaw = lerp_angle(float(a.yaw), float(b.yaw), _ease(t))
				extra_y = -0.012 * sin(PI * t)
			"rise":
				var tt := _ease((t - float(sg.delay)) / (1.0 - float(sg.delay)))
				var u := lerpf(float(sg.u0), float(b.u), tt)
				st.u = u
				var den := float(sg.u0) - float(b.u)
				var w := 0.0 if absf(den) < 1e-6 else clampf((u - float(b.u)) / den, 0.0, 1.0)
				st.pos = _rise_pose(b.seat, u).pos + sg.off * w
				st.yaw = lerp_angle(float(sg.yaw0), float(b.yaw), _ease(t * 1.5))
			"clip":
				var tr := _clip_xf(sg, f)
				st.pos = tr.origin
				st.yaw = float(a.yaw) + tr.basis.get_euler().y
				gait.clip = minf(_ease((f - float(sg.f0)) / float(sg.blend)), _ease((float(sg.f1) - f) / float(sg.blend)))
	var hy := extra_y
	var lean := extra_lean
	if st.seat != null:
		var rp := _rise_pose(st.seat, float(st.u))
		hy += float(rp.hips_y)
		lean += float(rp.lean)
	st.hips_y = hy
	st.lean = lean
	st.seated = st.seat != null and float(st.u) < 0.3
	st.merge(gait)
	return st


## the ankle of one foot in the world: { p, yaw, pitch }
func foot(s: String, f: float) -> Dictionary:
	var pl: Array = plants[s]
	var i := 0
	for k in pl.size():
		if float(pl[k].f0) <= f:
			i = k
		else:
			break
	var a: Dictionary = pl[i]
	if f <= float(a.f1) or i == pl.size() - 1:
		var out := {"p": a.p, "yaw": a.yaw, "pitch": a.pitch, "planted": true}
		if i < pl.size() - 1 and float(a.f1) - f < 4.0 * K:
			var far := clampf((Vector2(pl[i + 1].p.x - a.p.x, pl[i + 1].p.z - a.p.z).length() - 0.2) / 0.3, 0.0, 1.0)
			var k2 := (1.0 - (float(a.f1) - f) / (4.0 * K)) * far          # the heel peels off before the foot leaves
			out.pitch = float(a.pitch) + 0.3 * k2
			out.p = a.p + Vector3(0, 0.022 * k2, 0)
			out.planted = k2 <= 0.0
		return out
	var b: Dictionary = pl[i + 1]
	var t := clampf((f - float(a.f1)) / (float(b.f0) - float(a.f1)), 0.0, 1.0)
	var e := _ease(t)
	var dist := Vector2(b.p.x - a.p.x, b.p.z - a.p.z).length()
	var far2 := clampf((dist - 0.2) / 0.3, 0.0, 1.0)
	var p: Vector3 = a.p.lerp(b.p, e)
	p.y += clampf(0.022 + 0.1 * dist, 0.02, 0.085) * sin(PI * pow(t, 0.85)) + 0.022 * far2 * (1.0 - t) * (1.0 - t)
	var pitch := lerpf(float(a.pitch), float(b.pitch), e) + far2 * (0.5 * sin(TAU * t) * (1.0 - 0.35 * t) + 0.3 * (1.0 - t) * (1.0 - t))
	return {"p": p, "yaw": lerp_angle(float(a.yaw), float(b.yaw), e), "pitch": pitch, "planted": false}


## the stance intervals of one foot: [{ f0, f1, p }] (f1 = INF for the last), for tests and reports
func stances(s: String) -> Array:
	var out: Array = []
	for pl in plants[s]:
		out.append({"f0": float(pl.f0), "f1": float(pl.f1) - 4.0 * K if float(pl.f1) < INF else INF, "p": pl.p})
	return out
