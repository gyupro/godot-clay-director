extends RefCounted
## One camera for a whole shot of people who play their takes: one that stands and holds every pose of theirs, or one on rails that goes along with them.
## Ported from CozyClay 3.3.10: src/camera-travel.js, src/commands/shot-held.js.   License: AGPL-3.0-or-later (godot_clay).
## Everybody named is one crowd here: a motion whose frames hold all their joints in the world. It comes from their takes compiled again where a take keeps its
## spec (take.source, clay_motion3.gd), else from the poses as they are stored.
## state: framing.gd; also `motion_of`: func(character) -> {motion, joints? (shot_framing.gd placed_joints)} or null, for who has them already, `solids` (sightline.gd), and
## `kept`: {}, one a scene, for who asks more than once: the motions compiled here stay in it and are used again while the take, the person and the things are the same.
## Without one a command keeps them for itself only as long as it runs. The original compiles again every time; the answers are the same.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Way := preload("res://addons/godot_clay/stage/way.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Motion3 := preload("res://addons/godot_clay/motion3/clay_motion3.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Sight := preload("res://addons/godot_clay/motion3/sightline.gd")
const Still := preload("res://addons/godot_clay/motion3/shot_framing.gd")
const Lens := preload("res://addons/godot_clay/shots/lens.gd")
const Cuts := preload("res://addons/godot_clay/shots/cuts.gd")
const Follow := preload("res://addons/godot_clay/shots/follow.gd")
const Direction := preload("res://addons/godot_clay/shots/direction.gd")
const Framing := preload("res://addons/godot_clay/shots/framing.gd")
const DEG := PI / 180.0
const MARGIN := 1.1
const PAD := 0.12
const CLEAR := 0.25
const OFF := 0.05          # how far the rail may leave the place meant for the camera, as a share of its distance
const POINTS := 512
const MARKS := 8
const CUTS := 7
const SAMPLES := 24
const FOCAL := 35.0

# ---------------------------------------------------------------- the crowd
# the things of the stage as the bodies people walk round and a camera cannot see through
static func _bodies(state: Dictionary) -> Dictionary:
	return Scene.from_records(JS.list(state.get("objects")).map(func(o: Variant) -> Variant:
		if not o is Dictionary or o.has("size"): return o
		var size := Things.size_of(o); return o.merged({"size": [size.width, size.height, size.depth]})))
## The entry of state.kept for somebody while all it was made of is the same, else a new, empty one ({of}).
static func _kept(state: Dictionary, id: Variant, of: Dictionary) -> Dictionary:
	var all: Variant = state.get("kept")
	if not all is Dictionary: return {}
	if not (all.has(id) and all[id].of == of): all[id] = {"of": of.duplicate(true)}
	return all[id]
static func _played(c: Dictionary, state: Dictionary) -> Variant:
	if state.get("motion_of") is Callable: return state.motion_of.call(c)
	var take: Variant = Direction._take(c, state); var from: Dictionary = JS.dict(JS.field(take, "source"))
	if from.get("spec") is Dictionary:
		var size := float(from.get("size", 1.0)); var sk := Rigs.skeleton_at(str(from.get("model", Motion3.MODEL)), size)
		if sk == null: return null
		var made := _kept(state, c.id, {"source": from, "objects": JS.list(state.get("objects"))})
		if not made.has("motion"): var r := Motion3.compile_on(from.spec, sk, _bodies(state), {"lenient": true}); made["motion"] = r.get("motion") if not r.has("error") else null
		if made.motion == null: return null
		var stands := {"c": c, "placement": take.get("placement")}
		if not (made.has("stands") and made.stands == stands): made["stands"] = stands.duplicate(true); made["joints"] = Still.placed_joints(made.motion, take.get("placement"), c.merged({"scale": Direction.body_scale(c)}, true), size)
		return {"motion": made.motion, "joints": made.joints}
	if JS.field(take, "frameCount") == null: return null
	var had := {} if state.get("carry") is Callable and JS.truthy(c.get("parent")) else _kept(state, c.id, {"take": take, "c": c, "objects": JS.list(state.get("objects"))})          # who rides something moves with it
	if had.has("motion"): return {"motion": had.motion}
	var m := Motion.new(); m.fps = 24.0; m.frame_count = int(take.frameCount); m.scene = _bodies(state)
	for f in m.frame_count:
		var j := Direction.body(c, f, state); var p := PackedVector3Array()
		for i in range(0, j.size(), 3): p.append(Vector3(j[i], j[i + 1], j[i + 2]))
		if p.is_empty(): return null
		m.frames.append({"s": {"P": p}})
	had["motion"] = m; return {"motion": m}
## The takes of these people as one motion over the whole film, {motion, who}, or {} when one of them has none (all: false: when nobody has).
static func crowd(ids: Array, state: Dictionary, all := true) -> Dictionary:
	var parts := []
	for id: Variant in ids:
		var c: Variant = Rec.find(state.characters, id)
		if c == null: return {}
		var p: Variant = _played(c, state)
		if p != null and p.motion.frames.size(): parts.append({"c": c, "m": p.motion, "joints": p.get("joints")})
		elif all: return {}
	if parts.is_empty(): return {}
	var out := Motion.new(); out.fps = 24.0; out.frame_count = int(state.frameCount); var boxes := {}
	for f in out.frame_count:
		var points := PackedVector3Array(); var things := {}
		for i in parts.size():
			var m: Motion = parts[i].m; var k := clampi(f - m.f0, 0, m.frames.size() - 1); points.append_array(parts[i].joints[k] if parts[i].joints != null else m.frames[k].s.P); var now := Obj.objects_at(m, m.f0 + k)
			if i == 0: things = now.duplicate()
			for id: Variant in JS.dict(m.spec.get("objects")): if now.has(id): things[id] = now[id]
		out.frames.append({"s": {"P": points}}); boxes[f] = things
	out.bake = {"tracks": {"all": boxes, "kept": {}, "map": null}}; return {"motion": out, "who": parts.map(func(p: Dictionary) -> Dictionary: return p.c)}
static func _hidden(m: Motion, eye: Vector3, f: int, state: Dictionary) -> float: return Sight.blockers_at(m, eye, f, [], JS.dict(state.get("solids"))).share

# ---------------------------------------------------------------- one that stands
static func _frames_of(shot: Variant, count: int) -> Array: return Framing.sample_frames({"startFrame": int(shot.startFrame), "endFrameExclusive": int(shot.endFrame) + 1} if shot != null else null, count, SAMPLES)
static func _focal(intent: Variant, state: Dictionary) -> float: return intent.focalMm if JS.is_num(JS.field(intent, "focalMm")) else state.camera.focalMm if JS.is_num(JS.field(state.get("camera"), "focalMm")) else FOCAL
## The arguments of framing.gd draft with over: "shot" turned into one exact camera for every pose of the shot: {args, held?: {motion, frames, hidden, outOfFrame, askedDeg, chosenDeg}}.
static func resolve(args: Dictionary, state: Dictionary) -> Dictionary:
	if args.get("over") != "shot": return {"args": args}
	var intent: Variant = JS.field(args.get("framing"), "intent")
	if intent == null: return Framing.fail("INVALID_ARGUMENT", "over: \"shot\" fits a camera to the framing intent; framing.exact already names one.")
	if args.get("keyAtFrame") != null: return Framing.fail("INVALID_ARGUMENT", "over: \"shot\" holds one camera for the whole shot; keyAtFrame adds a key at one frame.")
	var all := crowd(JS.list(args.get("subjectIds")), state)
	if all.is_empty(): return Framing.fail("TARGET_NOT_READY", "over: \"shot\" reads every named subject's installed take; run motion.compile with install: true for each first, or frame one pose without over.")
	for bad: String in [Framing._word(Framing.FRACTIONS, intent.get("size"), "size"), Framing._word(Framing.LEVELS, intent.get("level"), "level"), Framing._word(Framing.ANGLES, intent.get("view"), "view")]: if bad != "": return Framing.fail("INVALID_ARGUMENT", bad)
	var shots: Array = state.shotDocument.shots; var frames := _frames_of(Rec.find(shots, args.shotId) if JS.truthy(args.get("shotId")) else Cuts.at(shots, state.frame), state.frameCount); var film: Dictionary = state.filmback; var focal := _focal(intent, state); var tan_v := tan(Lens.mm_to_fov(focal, film.sensorId, film.aspectRatio) / 2.0)
	var turn: float = (-1.0 if intent.get("side") is String and intent.side == "right" else 1.0) * Framing.ANGLES[intent.view]; var own := float(Rec.opt(all.who[0], "rot", 0.0))
	var fit: Variant = Still.fit_held(all.motion, frames, {"asked": own + turn, "mirror": own - turn, "fixedLens": intent.has("focalMm"), "tanV": tan_v, "aspect": film.aspectRatio, "solids": JS.dict(state.get("solids")), "fraction": Framing.FRACTIONS[intent.size], "levelShare": Framing.LEVELS[intent.level]})
	if fit == null: return Framing.fail("TARGET_NOT_READY", "The subject's take has no compiled frame in this shot.")
	var spot := func(v: Vector3) -> Dictionary: return {"x": v.x, "y": v.y, "z": v.z}
	return {"args": args.merged({"framing": {"exact": {"position": spot.call(fit.eye), "lookAt": spot.call(fit.lookAt), "focalMm": float(JS.round_i(focal * fit.lensFactor))}}}, true), "held": {"motion": all.motion, "frames": frames, "hidden": fit.hidden, "outOfFrame": fit.outOfFrame, "askedDeg": own + turn, "chosenDeg": fit.chosen}}
## What a shot with one camera misses over its frames: {held, warning?}, or {} when nothing. drafted: framing.gd draft's answer; over: `held` of resolve.
static func missed(drafted: Dictionary, shot: Dictionary, state: Dictionary, over: Variant = null) -> Dictionary:
	if over == null and JS.list(shot.get("cameraKeys")).size() > 1: return {}
	var m: Motion = over.motion if over != null else crowd(drafted.details.subjectIds, state, false).get("motion")
	if m == null: return {}
	var g: Dictionary = drafted.details.framing; var film: Dictionary = state.filmback; var tan_v := tan(g.fovDeg * PI / 360.0); var eye := Vector3(g.pos.x, g.pos.y, g.pos.z); var look := eye + Vector3(-sin(g.yaw) * cos(g.pitch), sin(g.pitch), -cos(g.yaw) * cos(g.pitch))
	var frames: Array = over.frames if over != null else _frames_of(shot, state.frameCount); var off: Dictionary = over if over != null else Still.held_issues(m, {"eye": eye, "lookAt": look}, frames, {"tanV": tan_v, "aspect": film.aspectRatio, "solids": JS.dict(state.get("solids"))}); var bad: int = off.hidden.size() + off.outOfFrame.size()
	if over == null and bad == 0: return {}
	var out := {"held": {"frames": frames, "hidden": off.hidden, "outOfFrame": off.outOfFrame}}
	if over != null: out.held["askedDeg"] = over.askedDeg; out.held["chosenDeg"] = over.chosenDeg
	if bad == 0: return out
	var gone := span(m, frames); var said := []
	if off.hidden.size(): said.append("%d hidden" % off.hidden.size())
	if off.outOfFrame.size(): said.append("%d out of frame" % off.outOfFrame.size())
	var goes: bool = gone.size() > 0 and gone.extentM > Vector3(eye.x - gone.middle[0], eye.y - gone.middle[1], eye.z - gone.middle[2]).length() * tan_v * film.aspectRatio
	out["warning"] = {"code": "HELD_SHOT", "id": shot.id, "message": "Held camera misses %s of %d sampled frames (checks.held)%s." % [JS.joined(said, ", "), frames.size(), "; over: \"travel\" moves with them" if goes else ""]}; return out

# ---------------------------------------------------------------- one that goes along
static func _smooth(v: Array, w: int) -> Array:
	var out := []; var n := v.size()
	for i in n:
		var h := mini(w, mini(i, n - 1 - i)); var s := 0.0
		for k in range(i - h, i + h + 1): s += v[k]
		out.append(s / (2 * h + 1))
	return out
static func _path(m: Motion, frames: Array) -> Array:
	return frames.map(func(f: int) -> Variant:
		var own: Variant = m.own_frame(f)
		if own == null or own.s.P.is_empty(): return null
		var lo := Vector3.INF; var hi := -Vector3.INF
		for p: Vector3 in own.s.P: lo = lo.min(p); hi = hi.max(p)
		return {"f": f, "x": (float(lo.x) + hi.x) / 2.0, "z": (float(lo.z) + hi.z) / 2.0, "low": float(lo.y), "height": float(hi.y) - lo.y, "P": own.s.P})
## How far the middle of the crowd goes: {extentM (across the floor it covers), middle: [x, y, z]}; {} without poses.
static func span(m: Motion, frames: Array) -> Dictionary:
	var rows := _path(m, frames).filter(func(r: Variant) -> bool: return r != null); var n := rows.size()
	if n == 0: return {}
	var x := rows.map(func(r: Dictionary) -> float: return r.x); var z := rows.map(func(r: Dictionary) -> float: return r.z); var sum := [0.0, 0.0, 0.0]
	for r: Dictionary in rows: sum[0] += r.x; sum[1] += r.low + r.height / 2.0; sum[2] += r.z
	return {"extentM": sqrt(pow(x.max() - x.min(), 2.0) + pow(z.max() - z.min(), 2.0)), "middle": [sum[0] / n, sum[1] / n, sum[2] / n]}
## The points {x, z} that carry the shape of a line, at most `most`; the turn of a line that comes back on itself is kept.
static func _carrying(p: Array, off: float, most: int) -> Array:
	var away := func(q: Dictionary, a: Dictionary, b: Dictionary) -> float: var x: float = b.x - a.x; var z: float = b.z - a.z; var l := x * x + z * z; var t := clampf(((q.x - a.x) * x + (q.z - a.z) * z) / l, 0.0, 1.0) if l > 0.0 else 0.0; return sqrt(pow(q.x - a.x - t * x, 2.0) + pow(q.z - a.z - t * z, 2.0))
	while true:
		var kept := {0: true, p.size() - 1: true}; var open := [[0, p.size() - 1]]
		while open.size():
			var s: Array = open.pop_back(); var worst := off; var at := -1
			for i in range(s[0] + 1, s[1]):
				var d: float = away.call(p[i], p[s[0]], p[s[1]])
				if d > worst: worst = d; at = i
			if at > 0: kept[at] = true; open.append([s[0], at]); open.append([at, s[1]])
		if kept.size() <= most: var out := kept.keys(); out.sort(); return out
		off *= 1.5
	return []

## A way as it is walked, by metres instead of time.
class Walked:
	var way: Array
	var cum := PackedFloat64Array()
	var weight := PackedFloat64Array()
	var total := 0.0
	var n := 0
	func _init(w: Array) -> void:
		way = w; n = w.size(); cum.append(0.0)
		for i in range(1, n): cum.append(cum[i - 1] + sqrt(pow(w[i].x - w[i - 1].x, 2.0) + pow(w[i].z - w[i - 1].z, 2.0)))
		total = cum[n - 1]
		for i in n: weight.append((cum[mini(n - 1, i + 1)] - cum[maxi(0, i - 1)]) / 2.0)
	func _first(s: float) -> int:
		var lo := 0; var hi := n - 1
		while hi - lo > 1:
			var k := (lo + hi) >> 1
			if cum[k] <= s: lo = k
			else: hi = k
		return lo
	func _at(s: float) -> Array: var lo := _first(s); var hi := mini(n - 1, lo + 1); var l := cum[hi] - cum[lo]; var t := clampf((s - cum[lo]) / l, 0.0, 1.0) if l > 0.0 else 0.0; return [way[lo].x + (way[hi].x - way[lo].x) * t, way[lo].z + (way[hi].z - way[lo].z) * t]
	func _within(s: float, reach: float) -> Array: return range(_first(maxf(0.0, s - reach)), mini(n - 1, _first(minf(total, s + reach)) + 1) + 1)
	func _over(v: Array, reach: float) -> Array:
		var out := []
		for i in n:
			var sum := 0.0; var all := 0.0
			for k: int in _within(cum[i], reach): sum += v[k] * weight[k]; all += weight[k]
			out.append(sum / all if all > 1e-9 else v[i])
		return out
	## Each value carried on to its neighbours, a metre less for every metre walked.
	func spread(v: Array) -> Array:
		var most: float = v.max(); var out := []
		for i in n:
			var best: float = v[i]
			for k: int in _within(cum[i], most): best = maxf(best, v[k] - absf(cum[k] - cum[i]))
			out.append(best)
		return out
	## Where the walk goes at each frame (degrees, 0 to +z), read over `reach` metres to either side; [] for one who never leaves the spot.
	func headings(reach: float) -> Array:
		var raw := []; var known := []
		for i in n:
			var a := _at(maxf(0.0, cum[i] - reach)); var b := _at(minf(total, cum[i] + reach)); var x: float = b[0] - a[0]; var z: float = b[1] - a[1]; var goes := sqrt(x * x + z * z) > 1e-6; raw.append(atan2(x, z) / DEG if goes else null)
			if goes: known.append(i)
		if known.is_empty(): return []
		var out := []
		for i in n:
			var h: Variant = raw[i]
			if h == null: h = raw[known.reduce(func(best: int, k: int) -> int: return k if absi(k - i) < absi(best - i) else best, known[0])]
			if i > 0: h = out[i - 1] + fmod(fmod(h - out[i - 1] + 180.0, 360.0) + 360.0, 360.0) - 180.0
			out.append(float(h))
		return _over(_over(out, reach / 2.0), reach / 2.0)

## The rail for a camera that goes along over these frames. o: {tanV, aspect, fraction (of the height the crowd fills), levelShare, turnDeg (the view, off the way they
## go), state (what stands in the way), limit, maxHeight, aim_at: func(frame) -> {x, y, z} or null}. {travels: false, extentM, holdsM} when a camera that stands holds them,
## else {travels: true, points, height (m, or marks of a crane), dollyTiming, distanceM, extentM, holdsM, nearerM, nearerFrames, clamped}; {} without poses.
static func plan(m: Motion, frames: Array, o: Dictionary) -> Dictionary:
	var rows := _path(m, frames); var n := rows.size(); var tall := 0.1
	if n == 0 or rows.has(null): return {}
	for r: Dictionary in rows: tall = maxf(tall, r.height)
	var far: float = span(m, frames).extentM; var holds: float = tall / o.fraction * o.aspect * 0.5
	if far <= holds: return {"travels": false, "extentM": far, "holdsM": holds}
	var aims := rows.map(func(r: Dictionary) -> Dictionary: var at: Variant = o.aim_at.call(r.f) if o.get("aim_at") is Callable else null; return at if at != null else {"x": r.x, "y": r.low + r.height / 2.0, "z": r.z}); var w := 12
	var cx := _smooth(aims.map(func(a: Dictionary) -> float: return a.x), w); var cz := _smooth(aims.map(func(a: Dictionary) -> float: return a.z), w); var low := _smooth(rows.map(func(r: Dictionary) -> float: return r.low), w); var walk := Walked.new(range(n).map(func(i: int) -> Dictionary: return {"x": cx[i], "z": cz[i]}))
	# one distance for the whole shot: what the frame that needs most asks; the way they go is read over that much of it, first over what the size alone asks
	var az := []; var least: float = tall / (2.0 * o.fraction * o.tanV); var distance := least
	for turn in 2:
		var way := walk.headings(distance)
		if way.is_empty(): return {}
		az = way.map(func(h: float) -> float: return h + o.turnDeg); distance = least
		for i in n:
			var bx := sin(az[i] * DEG); var bz := cos(az[i] * DEG); var a: Dictionary = aims[i]
			for p: Vector3 in rows[i].P: var x: float = p.x - a.x; var z: float = p.z - a.z; distance = maxf(distance, x * bx + z * bz + MARGIN * maxf((absf(x * bz - z * bx) + PAD) / (o.aspect * o.tanV), (absf(p.y - a.y) + PAD) / o.tanV))
	var eye_at := func(i: int, d: float) -> Array: return [cx[i] + sin(az[i] * DEG) * d, clampf(low[i] + tall * o.levelShare, 0.1, o.get("maxHeight", 240.0)), cz[i] + cos(az[i] * DEG) * d]
	# a wall where the camera would stand: it comes in as far as shows them, a metre nearer for a metre walked at the most
	var blocked := []; blocked.resize(n); blocked.fill(0.0); var step := maxi(1, JS.round_i(n / 48.0))
	var shows := func(i: int, d: float) -> bool: var e: Array = eye_at.call(i, d); return _hidden(m, Vector3(e[0], e[1], e[2]), rows[i].f, o.get("state", {})) < CLEAR
	for i in range(0, n, step):
		if shows.call(i, distance): continue
		for k: float in [0.85, 0.7, 0.55, 0.4, 0.3]:
			if not shows.call(i, distance * k): continue
			for j in range(maxi(0, i - step + 1), mini(n, i + step)): blocked[j] = maxf(blocked[j], distance * (1.0 - k))
			break
	var near := walk.spread(blocked); var limit: float = o.get("limit", INF) - 0.1; var clamped := false; var eyes := []
	for i in n: var e: Array = eye_at.call(i, distance - near[i]); var x := clampf(e[0], -limit, limit); var z := clampf(e[2], -limit, limit); clamped = clamped or x != e[0] or z != e[2]; eyes.append({"x": x, "y": e[1], "z": z})
	var kept := _carrying(eyes, OFF * distance, POINTS); var points := kept.map(func(i: int) -> Dictionary: return {"x": JS.parse_number(JS.fixed(eyes[i].x, 3)), "z": JS.parse_number(JS.fixed(eyes[i].z, 3))}); var rail: Variant = Follow.rail(points)
	if rail == null: return {}
	# where on the rail the camera is at each frame: the nearest place between the two points around it, never going back
	var mark := [0]; var j := 0; var along := []
	for k in range(1, points.size()):
		while j < rail.px.size() - 1 and sqrt(pow(rail.px[j] - points[k].x, 2.0) + pow(rail.pz[j] - points[k].z, 2.0)) > 1e-6: j += 1
		mark.append(j)
	for k in kept.size() - 1:
		for i in range(kept[k] + 1 if k else 0, kept[k + 1] + 1):
			var best := INF; var place: float = rail.cum[mark[k]]
			for q in range(mark[k], mark[k + 1]):
				var ax: float = rail.px[q]; var ay: float = rail.pz[q]; var x: float = rail.px[q + 1] - ax; var z: float = rail.pz[q + 1] - ay; var l := x * x + z * z; var t := clampf(((eyes[i].x - ax) * x + (eyes[i].z - ay) * z) / l, 0.0, 1.0) if l > 0.0 else 0.0; var off := sqrt(pow(eyes[i].x - ax - t * x, 2.0) + pow(eyes[i].z - ay - t * z, 2.0))
				if off < best: best = off; place = rail.cum[q] + t * (rail.cum[q + 1] - rail.cum[q])
			along.append(maxf(along[-1] if along.size() else 0.0, place))
	var d := along.map(func(s: float) -> float: return s / rail.length); var at := func(u: float) -> float: var x := clampf(u, 0.0, 1.0) * (n - 1); var lo := floori(x); var hi := mini(n - 1, lo + 1); return d[lo] + (d[hi] - d[lo]) * (x - lo)
	# pins of time and place, as many as give each sample of the speed a frame, and the speed of the walk between them
	var cuts := []; var parts := clampi(JS.round_i((n - 1) / float(Way.N)), 1, CUTS + 1)
	for k in range(1, parts):
		var i := JS.round_i(float(k * (n - 1)) / parts); var t := i / float(n - 1); var last: Dictionary = cuts[-1] if cuts.size() else {"t": 0.0, "d": 0.0}
		if d[i] > last.d + 0.01 and d[i] < 0.99 and t > last.t + Way.CUT_GAP and t < 1.0 - Way.CUT_GAP: cuts.append({"t": t, "d": d[i]})
	var ends := [0.0] + cuts.map(func(c: Dictionary) -> float: return c.t) + [1.0]; var envelopes := []
	for k in ends.size() - 1:
		var gap: float = (ends[k + 1] - ends[k]) / (Way.N - 1); var h := maxf(0.5 / maxi(1, n - 1), gap / 2.0)
		envelopes.append(range(Way.N).map(func(q: int) -> float: var u: float = ends[k] + gap * q; var a := maxf(0.0, u - h); var b := minf(1.0, u + h); return maxf(0.0, (at.call(b) - at.call(a)) / (b - a))))
	var ys := eyes.map(func(e: Dictionary) -> float: return e.y); var marks := []
	if ys.max() - ys.min() >= OFF * distance:
		for i: int in _carrying(range(n).map(func(i: int) -> Dictionary: return {"x": d[i] * rail.length, "z": ys[i]}), OFF * distance, MARKS): marks.append({"t": clampf(d[i], 0.0, 1.0), "height": ys[i]})
		var all := marks; marks = range(all.size()).filter(func(k: int) -> bool: return k == 0 or all[k].t > all[k - 1].t + 1e-3).map(func(k: int) -> Dictionary: return all[k])
	var nearer := range(n).filter(func(i: int) -> bool: return near[i] > 0.05); var height: Variant = marks
	if marks.size() < 2: height = ys[0]
	return {"travels": true, "points": points, "height": height, "dollyTiming": Way._timing({"cuts": cuts, "envelopes": envelopes}), "distanceM": distance, "extentM": far, "holdsM": holds, "nearerM": maxf(0.0, near.max()), "nearerFrames": [rows[nearer[0]].f, rows[nearer[-1]].f] if nearer.size() else null, "clamped": clamped}

## The camera of one shot at each of its frames as it is played: [{frame, pos, yaw, pitch, fovDeg, ..}].
static func track(shot: Dictionary, cast: Dictionary, film: Dictionary, fov: float) -> Array:
	var ids: Array = JS.list(shot.get("subjectIds")); var look := func(id: Variant, f: int) -> Variant: return Direction.aim_point(id, f, cast)
	var on := range(int(cast.frameCount)).map(func(f: int) -> Dictionary: var p: Variant = look.call(ids[0], f) if ids.size() else null; return p if p != null else {"x": 0.0, "z": 0.0}); var all := Direction.cameras({"shots": [shot], "track": on, "fps": float(cast.fps), "film": film, "fov": fov, "yaw_of": func(_s: Dictionary) -> float: return 0.0, "aim_at": look, "body_at": func(_f: int) -> Variant: return null}); var out := []
	for f in range(int(shot.startFrame), int(shot.endFrame) + 1): if f < all.size() and all[f] != null: out.append({"frame": f, "fovDeg": fov}.merged(all[f], true))
	return out
## What such a track shows of the crowd: {frames, inPicture, clipped, behindCamera, hidden (the first six frames of each), hiddenFrames, sampled, screenFraction [least, most], middle, derivedSize}.
static func shows(m: Motion, cams: Array, o: Dictionary) -> Dictionary:
	var clipped := []; var behind := []; var hidden := []; var shares := []; var every := maxi(1, JS.round_i(cams.size() / 24.0)); var sampled := 0
	for k in cams.size():
		var c: Dictionary = cams[k]; var own: Variant = m.own_frame(c.frame)
		if own == null or own.s.P.is_empty(): continue
		var t := tan(c.get("fovDeg", 45.0) * DEG / 2.0); var cp := cos(c.pitch); var ahead := [-sin(c.yaw) * cp, sin(c.pitch), -cos(c.yaw) * cp]; var right := [cos(c.yaw), 0.0, -sin(c.yaw)]; var up := Framing._cross(right, ahead); var eye := [c.pos.x, c.pos.y, c.pos.z]; var lo := INF; var hi := -INF; var is_behind := false; var out := false
		for p: Vector3 in own.s.P:
			var v := [p.x - eye[0], p.y - eye[1], p.z - eye[2]]; var deep := Framing._dot(v, ahead); var x: float = Framing._dot(v, right) / (maxf(deep, 1e-6) * t * o.aspect); var y := Framing._dot(v, up) / (maxf(deep, 1e-6) * t); lo = minf(lo, y); hi = maxf(hi, y); is_behind = is_behind or deep <= 0.0; out = out or deep <= 0.0 or absf(x) > 1.0 or absf(y) > 1.0
		if is_behind: behind.append(c.frame)
		if out: clipped.append(c.frame)
		shares.append((hi - lo) / 2.0)
		if k % every: continue
		sampled += 1
		if _hidden(m, Vector3(eye[0], eye[1], eye[2]), c.frame, o.get("state", {})) >= Sight.HIDDEN_SHARE: hidden.append(c.frame)
	var n := shares.size(); shares.sort(); var middle: float = shares[n / 2] if n else 0.0; var two := func(v: float) -> float: return JS.parse_number(JS.fixed(v, 2))
	return {"frames": n, "inPicture": n - clipped.size(), "clipped": clipped.slice(0, 6), "behindCamera": behind.slice(0, 6), "hidden": hidden.slice(0, 6), "hiddenFrames": hidden.size(), "sampled": sampled, "screenFraction": [two.call(shares[0]), two.call(shares[-1])] if n else [0.0, 0.0], "middle": JS.parse_number(JS.fixed(middle, 3)), "derivedSize": Framing.size_of(middle)}
