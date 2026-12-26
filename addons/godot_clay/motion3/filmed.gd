extends RefCounted
## One filmed person through one shot, as a take: the capture (docs/acting.md, repaired by capture_clean.gd) is fitted to the rig, compiled, calmed, given breath and weight, and every finger is laid where the
## picture has it. Nothing here knows the footage: who sits, how tall somebody is and where they are is read from the capture where it is not told.   AGPL-3.0-or-later
##
##   var made := Filmed.new(rig).shot(cap, "anna", {"f0": 0, "f1": 72, "name": "1"}, {})      -> {P, quats, hips, scale, notes, spec, motion}, or {error}; {} for somebody never seen in it
##
## opts, all optional: height (m), at (Vector2), yaw (deg), seat (m, or null for standing), floor, ahead (m), feet ({l, r}: ankles of one who sits, m), head (size of the drawn head), skirt (cloth between the thighs), seed,
##   calm, life, fingers, lap (0 leaves that step out), lies_on(side) -> Callable (something other than the lap that holds the hand up), clasps: [{f0, f1, hand}] hands folded into each other, rise (0: a rise from a seat stays as it was read)

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Life := preload("res://addons/godot_clay/motion3/life.gd")
const Hang := preload("res://addons/godot_clay/motion3/hang.gd")
const Calm := preload("res://addons/godot_clay/motion3/calm.gd")
const HandFit := preload("res://addons/godot_clay/motion3/hand_fit.gd")
const Room := preload("res://addons/godot_clay/motion3/room.gd")
const Perform := preload("res://addons/godot_clay/motion3/perform.gd")
const RIG_HEIGHT := 1.809
const EYES := 0.925          # eyes over the floor, of the body's height, standing
const CHEST := 0.35          # eyes over the hips, sitting (upright 0.36, bent over 0.32)
const FOLDED := 0.20         # hips over the knees, of the body's height: less than this sits (standing 0.28)
var rig: Dictionary
func _init(p_rig: Dictionary) -> void: rig = p_rig

## What the capture says of somebody in frames f0 .. f1: {height, at, yaw, seat, floor, ahead, feet}; {} when hips or eyes are hardly seen.
static func read(p: Dictionary, f0: int, f1: int, height := 0.0) -> Dictionary:
	var hips := _seen(p.get("hips", []), f0, f1); var eyes := _seen(p.get("eyes", []), f0, f1)
	if hips.size() < 3 or eyes.size() < 3: return {}
	var j: Dictionary = p.get("joints", {}); var knees := _seen(j.get("l_knee", []), f0, f1); knees.append_array(_seen(j.get("r_knee", []), f0, f1)); var y := func(v: Array) -> float: return _middle(v.map(func(q: Vector3) -> float: return q.y))
	var hy: float = y.call(hips); var ey: float = y.call(eyes); var tall := height if height > 0.0 else ey / EYES; var sits := knees.size() > 5 and hy - (y.call(knees) as float) < FOLDED * tall
	if sits and height <= 0.0: tall = (ey - hy) / CHEST
	var c := (f0 + f1) / 2; var here: Vector3 = hips[hips.size() / 2]; var turns := []
	for f in range(maxi(f0, c - 6), mini(f1, c + 7)): if f < p.get("body_yaw", []).size() and p.body_yaw[f] != null: turns.append(p.body_yaw[f])
	var out := {"height": clampf(tall, 0.8, 2.2), "at": Vector2(here.x, here.z), "yaw": _middle(turns) if turns.size() else 0.0, "seat": null, "floor": 0.0, "ahead": 0.42}
	if sits:
		out.seat = maxf(0.1, hy - 0.095 * out.height / RIG_HEIGHT); var feet := _seen(j.get("l_ankle", []), f0, f1); feet.append_array(_seen(j.get("r_ankle", []), f0, f1))
		if feet.size() > 5: out.floor = maxf(0.0, y.call(feet) - 0.08); out.ahead = clampf(_middle(feet.map(func(q: Vector3) -> float: return (q - here).dot(Basis(Vector3.UP, deg_to_rad(out.yaw)).z))), 0.15, 0.7)
		if out.floor < 0.12: out.floor = 0.0
		var stay := {}          # the feet of one who sits stay where they are mostly seen
		for k: String in ["l", "r"]:
			var v := _seen(j.get(k + "_ankle", []), f0, f1)
			if v.size() > (f1 - f0) * 0.3: stay[k] = Vector3(_middle(v.map(func(q: Vector3) -> float: return q.x)), _middle(v.map(func(q: Vector3) -> float: return q.y)), _middle(v.map(func(q: Vector3) -> float: return q.z)))
		if stay.size(): out.feet = stay
	return out

## Does somebody sit in the shot? That is read in each shot by itself, whatever they do in another one. Who goes through it does not. Hips that never come up are on a seat: no standing body has them that low (taken for standing they squatted before
## their seat with the feet under them, and shuffled there); and so are hips that have the knees beside them all through it, as high as somebody's who stands: on a wall. Who gets up or sits down in it does not sit.
## told: how high the seat is that somebody is said to have (m), or null. It counts where the reading leaves it open, and not of hips that are as high as a standing body has them and far over that seat: somebody who sits on the floor
## in one capture and is said to sit in the next one too, but walks there, would leave their feet behind.
const LOW := 0.44          # of the body's height: hips under it (standing 0.53)
const UPRIGHT := 0.50      # ... and from here on they are as high as a standing body has them
const OFF_SEAT := 0.25     # m over the place that hips on the told seat have
static func sits(p: Dictionary, f0: int, f1: int, height: float, told: Variant = null) -> bool:
	var y := []; var over := []; var hips: Array = p.get("hips", []); var knees := [p.get("joints", {}).get("l_knee", []), p.get("joints", {}).get("r_knee", [])]
	for f in range(f0, mini(f1, hips.size())):
		if hips[f] == null: continue
		y.append(float(hips[f][1])); var up := []
		for k: Array in knees: if f < k.size() and k[f] != null: up.append(float(hips[f][1]) - float(k[f][1]))
		if up.size(): over.append(float(up.max()))
	if y.size() < 3: return told != null
	y.sort(); over.sort(); var low: bool = y[int(0.95 * (y.size() - 1))] < LOW * height or (over.size() * 3 > f1 - f0 and over[int(0.9 * (over.size() - 1))] < FOLDED * height)
	if walks(p, f0, f1): return low and told != null          # (one lens has somebody on a far seat drift to and fro)
	if low or told == null: return low
	return y[y.size() / 2] < UPRIGHT * height or y[y.size() / 2] - 0.095 * height / RIG_HEIGHT - float(told) < OFF_SEAT
## The seat of somebody who sits, where nobody said how high it is: {seat, floor, ahead, feet}.
static func seat_of(p: Dictionary, f0: int, f1: int, height: float) -> Dictionary:
	var r := read(p, f0, f1, height); if r.is_empty(): return {}
	if r.get("seat") == null: r.seat = maxf(0.1, _middle(_seen(p.hips, f0, f1).map(func(q: Vector3) -> float: return q.y)) - 0.095 * height / RIG_HEIGHT)          # (knees and feet under the picture)
	var out := {}; for k: String in ["seat", "floor", "ahead", "feet"]: if r.get(k) != null: out[k] = r[k]
	return out

## How tall somebody is, from every shot: standing ones say more than sitting ones.
static func height_of(p: Dictionary, shots: Array) -> float:
	var up := []; var down := []
	for s: Dictionary in shots: var r := read(p, int(s.f0), int(s.f1)); if not r.is_empty(): (up if r.seat == null else down).append(r.height)
	return _middle(up) if up.size() else _middle(down) if down.size() else 1.70

## Somebody whose hips go further than half a metre in the shot walks, also when they come back.
static func walks(p: Dictionary, f0: int, f1: int) -> bool:
	var h := _seen(p.get("hips", []), f0, f1); if h.size() < 2: return false
	var far := h.map(func(v: Vector3) -> float: return Vector2(v.x - h[0].x, v.z - h[0].z).length()); var end: float = far[-1]; far.sort(); return end > 0.5 or far[int(far.size() * 0.8)] > 0.5

func shot(cap: Dictionary, id: String, s: Dictionary, told: Dictionary) -> Dictionary:
	var p: Dictionary = cap.people[id]; var f0 := int(s.f0); var f1 := int(s.f1); var opts := told.duplicate()
	if not (told.has("height") and told.has("at") and told.has("yaw") and told.has("seat")): opts = read(p, f0, f1, told.get("height", 0.0)); opts.merge(told, true)
	if not opts.has("height") or not opts.has("at"): return {}          # not seen in this shot (their height may be known from another)
	var on_seat := sits(p, f0, f1, float(opts.height), told.get("seat"))
	if not on_seat: for k: String in ["seat", "floor", "ahead", "feet"]: opts.erase(k)
	elif told.get("seat") == null: opts.merge(seat_of(p, f0, f1, float(opts.height)), true)          # nobody said so, but they do all through the shot
	opts.cams = cap.camera.slice(f0, f1); if not opts.has("others"): opts.others = others(cap, id, f0, f1)
	var sk := Sk.new(rig); sk.cache.steep_feet = true; if not opts.has("seed"): opts.seed = hash("%s %s" % [id, s.name])
	if opts.get("seat") == null and on_(opts, "rise"): var tall := eyes_over(sk, float(opts.height), opts.get("head", 1.0)); p = sat_down(risen(p, f0, f1, opts.cams, float(opts.height), tall), f0, f1, opts.cams, float(opts.height), tall)
	var fit := Fit.new(sk, opts.height); var spec: Variant = fit.spec(p, f0, f1, opts)
	if spec == null: return {}
	var m := Compile.compile_motion(spec, sk, Scene.from_json({"objects": {}}), {"fixes": false})
	if m.error != "": return {"error": m.error}
	var out := unrolled(sk, m); var n: int = out.hips.size(); var notes := PackedStringArray(); var on := func(what: String) -> bool: return float(opts.get(what, 1)) != 0.0
	if on.call("calm"): Calm.run(sk, out, n, fit.s)          # the reader's tremble, before the hands are laid
	if on.call("life"):          # what the footage does not show moves as a body does
		var life := Life.new(sk, fit.s, int(opts.seed)); life.amount = float(opts.get("life", 1)); var seen := Life.read(p, f0, n, fit.s); for k: String in ["l", "r"]: seen[k] = led(seen[k])
		if on.call("hang") and not opts.has("seat"): var was: PackedFloat32Array = out.quats.duplicate(); Hang.run(sk, out, n, int(opts.seed), func(i: int, k: String) -> float: return seen[k][i]); softly(sk, out, was, n)          # an arm that nobody saw hangs as arms do
		life.run(out, n, seen, {"seat": opts.has("seat"), "walk": walks(p, f0, f1)})
	if on.call("room") and not opts.has("seat"):          # a forearm in the trunk comes out of it
		var was: PackedFloat32Array = out.quats.duplicate(); var by := Room.run(sk, out, n, fit.s); softly(sk, out, was, n, func(i: int, k: String) -> float: return hangs(out, sk, i, k))          # (a hand held up before the chest is where the picture has it)
		if by > 0.5: notes.append("arms %.0f deg off the trunk" % by)
	if on.call("fingers"):          # each finger where the picture has it
		for k: String in ["l", "r"]:
			var e: Array = HandFit.new(sk, fit.s, k).run(out, n, (p.get(k + "_fingers_px", []) as Array).slice(f0, f1), opts.cams)
			if e[2] > 0: notes.append("%s %.2f -> %.2f (%d) size %.2f" % [k, e[0], e[1], e[2], e[3]])
	if on.call("lap") and opts.has("seat"):
		for k: String in ["l", "r"]:
			var lap := Lap.new(sk, fit.s, k); var thing: Callable = opts.lies_on.call(k) if opts.has("lies_on") else Callable(); var up := 0.0
			if thing.is_valid(): var was: PackedFloat32Array = out.quats.duplicate(); up = lap.clear_lap(out, n, opts.cams, opts.get("skirt", false), func(_i: int) -> bool: return true, thing); softly(sk, out, was, n)          # (a book on the lap holds it up)
			else: up = lap.clear(out, n, opts.cams, opts.get("skirt", false), elbow_known(p, k, f0, n))
			if up > 0.004: notes.append("%s out of the lap %.0f mm" % [k, up * 1000.0])
	elif on.call("lap"):
		var was: PackedFloat32Array = out.quats.duplicate()
		for k: String in ["l", "r"]:
			var pts: Array = p.get(k + "_fingers_px", []); var shown := about(range(n).map(func(i: int) -> float: return 1.0 if pts.size() > f0 + i and pts[f0 + i] != null else 0.0)); var up := HandFit.new(sk, fit.s, k).clear_lap(out, n, opts.cams, opts.get("skirt", false), func(i: int) -> bool: return shown[i] > 0.0, opts.lies_on.call(k) if opts.has("lies_on") else Callable())
			if up > 0.004: notes.append("%s out of the lap %.0f mm" % [k, up * 1000.0])
		softly(sk, out, was, n)
	for r: Dictionary in opts.get("clasps", []):          # hands folded: "hand" is the one that is hardly seen
		if r.f0 >= f1 or r.f1 <= f0: continue
		var mine := HandFit.new(sk, fit.s, r.hand); var its := HandFit.new(sk, fit.s, "r" if r.hand == "l" else "l"); var then := func(i: int) -> bool: return f0 + i >= r.f0 and f0 + i < r.f1
		notes.append("%s into the other hand %.0f mm" % [r.hand, 1000.0 * mine.clasp(out, n, its, then)])
		if on.call("lap"): notes.append("both out of the lap %.0f mm" % (1000.0 * its.clear_lap(out, n, opts.cams, false, then, Callable(), mine)))
	out.scale = fit.s; out.notes = notes; out.error_cm = {}; out.spec = spec; out.motion = m
	for k: String in fit.error: out.error_cm[k] = 100.0 * fit.error[k][0] / fit.error[k][1]
	return out

## Where the bodies of the other people of the shot are in each frame: [[from, to, radius], ...], m: the trunk from the hips to the neck, and the head. A hand that was read too deep does not end in one of them.
const TRUNK_THICK := 0.12; const HEAD_THICK := 0.10      # m
static func others(cap: Dictionary, id: String, f0: int, f1: int) -> Array:
	var out := []; var at := func(list: Array, f: int) -> Variant: return Vector3(list[f][0], list[f][1], list[f][2]) if f < list.size() and list[f] != null else null
	for f in range(f0, f1):
		var here := []
		for who: String in cap.people:
			if who == id: continue
			var p: Dictionary = cap.people[who]; var hips: Variant = at.call(p.get("hips", []), f); var neck: Variant = at.call(p.get("joints", {}).get("neck", []), f); var eyes: Variant = at.call(p.get("eyes", []), f)
			if hips != null and neck != null: here.append([hips, neck, TRUNK_THICK])
			if neck != null and eyes != null: here.append([neck, Vector3(neck.x, eyes.y + 0.06, neck.z).lerp(Vector3(eyes.x, eyes.y + 0.06, eyes.z), 0.4), HEAD_THICK])
		out.append(here)
	return out

## How high the eyes of this body are over the floor when it stands, knees as easy as act.gd has them.
static func eyes_over(sk: Sk, height: float, head: Variant = 1.0) -> float:
	var big := float(head[0]) if head is Array else float(head); return height / RIG_HEIGHT * (sk.rest64[sk.index.Head][1] + Perform.EYES.y * big - 0.006)

## How surely an elbow was read where the hand was not, 0 to 1 a frame.
static func elbow_known(p: Dictionary, k: String, f0: int, n: int) -> Array:
	var sure := func(j: String, i: int) -> float: var v: Array = p.get("joints", {}).get(j, []); var c: Array = p.get("joint_conf", {}).get(j, []); var f := f0 + i; return 0.0 if f >= v.size() or v[f] == null else (1.0 if f >= c.size() or c[f] == null else float(c[f]))
	return led(range(n).map(func(i: int) -> float: return smoothstep(0.30, 0.45, sure.call(k + "_elbow", i)) * (1.0 - smoothstep(0.15, 0.35, sure.call(k + "_wrist", i)))))

static func on_(opts: Dictionary, what: String) -> bool: return float(opts.get(what, 1)) != 0.0

## Who gets up rises over their own feet. How near somebody comes meanwhile is what one lens tells worst: somebody who rises can be read to shoot a metre forward and to come half of it back, while the head stays as large in the picture as it was,
## and the feet hang behind in the air. From the moment the hips leave the seat until they are up, both feet stay where they stood, and how far ahead the hips are follows from how high they are: behind the heels on the seat, over the feet when
## the legs are straight. From then on their own height says how near they are: on the line of sight to the eyes there is one place where they stand upright, and as far as that is ahead of the feet (and as was read) they have gone on; what was taken back again
## within the second was no way. What was read beyond that comes off the whole body along that line, the height with it (left as high as it was read further ahead, the body stands in a half squat, and lower than in the picture for the rest of the shot).
## tall: how high the eyes of this body are over the floor when it stands (m).
const STOOD_UP := 0.50          # of the body's height: hips over it are up
const OVER_FEET := 0.02         # m: hips before the ankles of one who stands
const SETTLES := 30             # frames after it in which a way ahead that is taken back again was none
const UP_BY := 0.06             # of the body's height: hips that come up by it within a second, in a shot that begins below the top, get up as well, though nobody saw them sit
const SLANT := [0.06, 0.12]     # how steeply the line of sight goes up or down: under the first the height says nothing about how near somebody is
static func risen(p: Dictionary, f0: int, f1: int, cams: Array, height: float, tall := 0.0, seen_low := false) -> Dictionary:
	var n := f1 - f0; var h := []; var e := []
	for i in n:
		for q: Array in [[h, "hips"], [e, "eyes"]]: var l: Array = p.get(q[1], []); var v: Variant = l[f0 + i] if f0 + i < l.size() else null; q[0].append(PackedFloat64Array([v[0], v[1], v[2]]) if v != null else null)
	if n < 24 or h.count(null) * 3 > n or e.count(null) * 3 > n: return p
	h = Perform._soft(Perform._filled(h), 1.5); e = Perform._soft(Perform._filled(e), 1.5); var c := -1; var run := 0
	for i in n:
		if h[i][1] < LOW * height: run += 1; continue
		if run >= 8: c = i; break
		run = 0
	var sat := c >= 0; var low := INF; var top := 0.0
	if not sat and seen_low: return p
	if not sat: c = 0          # the shot begins on the way up?
	for i in range(maxi(0, c - 30), c + (0 if sat else 1)): low = minf(low, h[i][1])
	for i in range(c, mini(n, c + (40 if sat else 24))): top = maxf(top, h[i][1])
	if top < STOOD_UP * height or (not sat and top - low < UP_BY * height): return p
	var a := c; var b := c; var seat := low if sat else minf(low, LOW * height)          # (a shot that begins on the way up began it on a seat)
	while a > 0 and h[a][1] > low + 0.06 * (top - low): a -= 1
	while b < n - 1 and h[b][1] < seat + SETS_OFF * (top - seat): b += 1
	var feet := {}; var mid := Vector3.ZERO; var turns := []
	for k: String in ["l", "r"]:
		var v := []; var from: Array = p.get("joints", {}).get(k + "_ankle", []); var sure: Array = p.get("joint_conf", {}).get(k + "_ankle", [])
		for i in range(maxi(0, a - 24), mini(n, a + 5)): var f := f0 + i; if f < from.size() and from[f] != null and (f >= sure.size() or sure[f] == null or sure[f] >= Perform.SEEN): v.append(Vector3(from[f][0], from[f][1], from[f][2]))
		if v.size() >= 3: feet[k] = Vector3(_middle(v.map(func(q: Vector3) -> float: return q.x)), _middle(v.map(func(q: Vector3) -> float: return q.y)), _middle(v.map(func(q: Vector3) -> float: return q.z))); mid += feet[k]
	for i in range(maxi(0, a - 6), b + 1): if f0 + i < p.get("body_yaw", []).size() and p.body_yaw[f0 + i] != null: turns.append(p.body_yaw[f0 + i])
	if feet.is_empty() or turns.is_empty(): return p
	mid /= feet.size(); var yaw := deg_to_rad(_middle(turns)); var way := Vector3(sin(yaw), 0.0, cos(yaw)); var g := PackedFloat64Array(); var want := PackedFloat64Array(); var rays := PackedVector3Array(); var may := PackedFloat64Array(); var most := 0.0
	for i in n:          # g: how far the hips were read before the feet; may: how far they are where the eyes are as high as they stand
		g.append((Vector3(h[i][0], h[i][1], h[i][2]) - mid).dot(way)); var lens: Array = cams[i].pos; var ray := (Vector3(e[i][0], e[i][1], e[i][2]) - Vector3(lens[0], lens[1], lens[2])).normalized(); rays.append(ray)
		var known := smoothstep(SLANT[0], SLANT[1], absf(ray.y)) if tall > 0.0 else 0.0; may.append(lerpf(g[i], minf(g[i], g[i] + (tall - BOWS - e[i][1]) / ray.y * ray.dot(way)), known) if known > 0.0 else g[i])
	var near := 0.0          # who is on the way up when the film begins was read with their feet as much too near as the rest of them: once up they stood before the lens by so much too low, on bent knees, and no less than over their feet
	if not sat and tall > 0.0: near = maxf(0.0, OVER_FEET - Array(may.slice(b, mini(n, b + SETTLES + 1))).min()) * smoothstep(SLANT[0], SLANT[1], absf(rays[b].y)) * smoothstep(0.35, 0.75, absf(rays[b].dot(way)))
	if near > 0.03:
		var by := Vector3(rays[b].x, 0.0, rays[b].z) * (-near / rays[b].dot(way))
		for k: String in feet: feet[k] += by
		for i in n: g[i] += near; may[i] += near
	else: near = 0.0
	var ends := func(v: PackedFloat64Array, i: int) -> float:
		var least := INF
		for j in range(i, mini(n, i + SETTLES + 1)): least = minf(least, v[j])
		return least
	var behind := minf(g[a], -0.05) if sat else g[a] - near; var gone: float = ends.call(g, b); var slant := smoothstep(SLANT[0], SLANT[1], absf(rays[b].y)) if tall > 0.0 else 0.0
	for i in n:
		if i < a: want.append(g[i]); continue
		var u := clampf((h[i][1] - seat) / (0.95 * (top - seat)), 0.0, 1.0)
		if i <= b: want.append(maxf(want[i - 1] if i > 0 else -INF, minf(g[i], lerpf(behind, OVER_FEET, pow(u, 0.8))))); continue
		var on: float = maxf(want[b], lerpf(want[b] + maxf(0.0, float(ends.call(g, i)) - gone), ends.call(may, i), slant)); want.append(minf(g[i], maxf(want[i - 1], on)))          # (who then goes the other way goes)
	var part := smoothstep(0.35, 0.75, absf(rays[b].dot(way))); var by := []
	var even: Array = Perform._soft(range(n).map(func(i: int) -> PackedFloat64Array: return PackedFloat64Array([want[i] - g[i] if i >= a else 0.0])), 1.5); var steps: Array = Perform._soft(range(n).map(func(i: int) -> PackedFloat64Array: return PackedFloat64Array([want[maxi(i, a)]])), GOES_ON)
	for i in n: var x: float = lerpf(even[i][0], steps[i][0] - g[i], smoothstep(a, b, i)); by.append(x * part); most = maxf(most, absf(by[-1]) if i >= a else 0.0)
	var bows := []; var neck: Array = p.get("joints", {}).get("neck", [])          # nobody comes off a seat with an upright back: the trunk goes forward, over the feet, just before the hips leave it, and comes up as they come over the feet. From the front one lens does not see it, so what is not read of it is put there, along the lens's own ray
	for i in n:
		var v: Variant = neck[f0 + i] if f0 + i < neck.size() else null; var is_: float = (Vector3(v[0], v[1], v[2]) - Vector3(h[i][0], h[i][1], h[i][2])).dot(way) if v != null else 0.0
		bows.append(PackedFloat64Array([maxf(0.0, clampf(0.8 * (-g[i] - by[i] - 0.08), 0.0, BOW) - maxf(0.0, is_)) * part * (smoothstep(a - 12.0, a, i) if sat else 1.0)]))
	bows = Perform._soft(bows, 2.0); for q: PackedFloat64Array in bows: most = maxf(most, q[0])
	if most < 0.03: return p
	var out := p.duplicate(); out.joints = p.joints.duplicate(); out.joint_conf = p.joint_conf.duplicate(); for k: String in ["hips", "eyes", "l_down", "r_down"]: if p.has(k): out[k] = p[k].duplicate()
	for j: String in p.joints: out.joints[j] = p.joints[j].duplicate(); if p.joint_conf.has(j): out.joint_conf[j] = p.joint_conf[j].duplicate()
	for i in range(maxi(0, a - 18), n):
		var d: Vector3 = rays[i] * (by[i] / rays[i].dot(way) if absf(rays[i].dot(way)) > 0.2 else 0.0); var f := f0 + i
		if tall > 0.0: d.y = minf(d.y, maxf(0.0, tall - e[i][1]))          # (nobody grows)
		if bows[i][0] > 0.001 and absf(rays[i].dot(way)) > 0.2:
			var up: float = maxf(0.1, neck[f][1] - h[i][1]) if f < neck.size() and neck[f] != null else 0.30 * height
			for j: String in ["eyes"] + out.joints.keys():
				var list: Array = out.eyes if j == "eyes" else out.joints[j]
				if not ["hip", "knee", "ankle", "heel", "toe"].any(func(z: String) -> bool: return z in j) and f < list.size() and list[f] != null: var on: Vector3 = rays[i] * (bows[i][0] / rays[i].dot(way) * clampf((list[f][1] - h[i][1]) / up, 0.0, 1.5)); list[f] = [list[f][0] + on.x, list[f][1] + on.y, list[f][2] + on.z]
		for list: Array in [out.hips, out.eyes] + out.joints.values(): if f < list.size() and list[f] != null: list[f] = [list[f][0] + d.x, list[f][1] + d.y, list[f][2] + d.z]
		for k: String in feet:
			var down: Array = out.get(k + "_down", []); var at: Array = out.joints[k + "_ankle"]; var sure: Array = out.joint_conf.get(k + "_ankle", [])
			if f >= at.size() or f >= sure.size(): continue
			var on: bool = i <= b and i >= a and (i - a < 0.8 * (b - a) or (f < down.size() and down[f] != false))          # (at the end of it one of them may go already)
			if on:
				at[f] = [feet[k].x, feet[k].y, feet[k].z]; sure[f] = 1.0
				if f < down.size(): down[f] = true
			elif i >= a and (at[f] == null or sure[f] == null or float(sure[f]) < Perform.SEEN):          # (feet that go under the picture's edge are guessed to go along with the body)
				at[f] = null; sure[f] = 0.0
				if f < down.size(): down[f] = null
	return out
## Who sits down does what one who gets up does, the other way round: the feet stand before the seat, where they stay, before the hips start down, and the hips go back and down over them, the trunk bent forward. So the film is run backwards for it, as
## far as somebody is seen on the seat at its end. (Without it they come to the seat leaning forward, the feet left half a metre behind them and up on the toes.)
static func sat_down(p: Dictionary, f0: int, f1: int, cams: Array, height: float, tall := 0.0) -> Dictionary:
	var back := cams.duplicate(); back.reverse(); var was := _backwards(p, f0, f1); var got := risen(was, f0, f1, back, height, tall, true); return p if is_same(was, got) else _backwards(got, f0, f1)
static func _backwards(p: Dictionary, f0: int, f1: int) -> Dictionary:
	var turned := func(v: Variant) -> Variant:
		if not v is Array or (v as Array).size() < f1: return v
		var w: Array = v.duplicate(); for i in f1 - f0: w[f0 + i] = v[f1 - 1 - i]
		return w
	var out := p.duplicate(); for k: String in ["hips", "eyes", "body_yaw", "l_down", "r_down"]: if out.has(k): out[k] = turned.call(out[k])
	for k: String in ["joints", "joint_conf"]: if out.has(k): out[k] = out[k].duplicate(); for j: String in out[k]: out[k][j] = turned.call(out[k][j])
	return out
const BOW := 0.18               # m the neck goes before the hips at most as somebody leaves a seat
const GOES_ON := 3.0            # frames: how softly somebody who is up sets off
const SETS_OFF := 0.78          # of the way up: from there on a foot may step
const BOWS := 0.02              # m: by so much the eyes of one who stands and steps are lower than they could be

## What a step did to the arms (was: the turns before it) comes and goes over some frames, whatever made it change its mind: a push that points left in one frame and right in the next threw a hand by 15 cm. share(frame,
## "l" or "r"), 0 to 1: how much of it an arm takes.
const SOFTLY := 3.0          # frames
static func softly(sk: Sk, out: Dictionary, was: PackedFloat32Array, n: int, share := Callable()) -> void:
	var nj := sk.names.size(); var now: PackedFloat32Array = out.quats; var r := int(ceilf(SOFTLY * 2.5)); var changed := false; var at := func(v: PackedFloat32Array, o: int) -> Quaternion: return Quaternion(v[o], v[o + 1], v[o + 2], v[o + 3]).normalized()
	for k: String in ["l", "r"]:
		var part := []
		if share.is_valid(): part = range(n).map(func(i: int) -> float: return share.call(i, k))
		for b: String in ["Arm", "ForeArm", "Hand"]:
			var j: int = sk.index[("Left" if k == "l" else "Right") + b]; var by := PackedVector3Array(); var most := 0.0
			for i in n:
				var o := (i * nj + j) * 4; var d: Quaternion = (at.call(now, o) as Quaternion) * (at.call(was, o) as Quaternion).inverse(); d = -d if d.w < 0.0 else d; var v := d.get_axis() * d.get_angle() if d.w < 0.9999999 else Vector3.ZERO; by.append(v); most = maxf(most, v.length())
			if most < 0.002: continue
			changed = true
			for i in n:
				var v := Vector3.ZERO; var all := 0.0
				for g in range(maxi(0, i - r), mini(n, i + r + 1)): var w := exp(-0.5 * ((g - i) / SOFTLY) ** 2); v += by[g] * w * (float(part[g]) if part.size() else 1.0); all += w
				v /= all; var o := (i * nj + j) * 4; var q: Quaternion = (Quaternion(v.normalized(), v.length()) if v.length() > 1e-6 else Quaternion.IDENTITY) * (at.call(was, o) as Quaternion); now[o] = q.x; now[o + 1] = q.y; now[o + 2] = q.z; now[o + 3] = q.w
	if not changed: return
	var P := PackedVector3Array()
	for i in n:
		var l: Array[Quaternion] = []
		for j in nj: l.append(at.call(now, (i * nj + j) * 4))
		P.append_array(sk.fk(l, out.hips[i]).P)
	out.quats = now; out.P = P
## 1 for a forearm that hangs, 0 for one that is held level or up.
static func hangs(out: Dictionary, sk: Sk, i: int, k: String) -> float:
	var side := "Left" if k == "l" else "Right"; var B := i * sk.names.size(); var d: Vector3 = (out.P[B + sk.index[side + "Hand"]] as Vector3) - out.P[B + sk.index[side + "ForeArm"]]; return smoothstep(0.35, 0.7, -d.y / maxf(d.length(), 1e-6))

## A reading missing for a moment does not make a hand an unseen one: every frame takes the largest value of the frames about it.
const NEAR := 8          # frames
static func about(v: Array, near := NEAR) -> Array: return range(v.size()).map(func(i: int) -> float: return (v.slice(maxi(0, i - near), i + near + 1) as Array).max())
## How far an arm is led by the picture, 0 to 1: it never comes or goes in one frame, or the arm would leap from the place it was seen at to the one it hangs in. And perform.gd takes 16 frames to let down an arm that is seen no more:
## until it is down it is led, or Life and Hang pulled at it as well and it fell and stopped dead.
const LET_DOWN := 11          # frames
static func led(v: Array) -> Array:
	var big := about(v, LET_DOWN); var n := v.size(); var out := []; var r := NEAR
	for i in n:
		var sum := 0.0; var all := 0.0
		for j in range(maxi(0, i - r), mini(n, i + r + 1)): var g := exp(-0.5 * ((j - i) / 3.2) ** 2); sum += g * float(big[j]); all += g
		out.append(sum / all)
	return out

## A compiled motion as flat rows: P (joints of a frame one after the other, rig metres), quats (local, x y z w), hips.
static func unrolled(sk: Sk, m: Variant) -> Dictionary:
	var out := {"P": PackedVector3Array(), "quats": PackedFloat32Array(), "hips": PackedVector3Array()}
	for fr: Dictionary in m.frames:
		var l := sk.to_local(fr.s); out.hips.append(l.hips); out.P.append_array(fr.s.P)
		for q: Quaternion in l.quats: out.quats.append_array([q.x, q.y, q.z, q.w])
	return out

static func _seen(v: Array, f0: int, f1: int) -> Array: return v.slice(f0, f1).filter(func(q: Variant) -> bool: return q != null).map(func(q: Array) -> Vector3: return Vector3(q[0], q[1], q[2]))
static func _middle(v: Array) -> float:
	var x := v.duplicate(); x.sort(); return x[x.size() / 2] if x.size() else 0.0

## The hands of one who sits lie on the lap: not in it, and not over it either. The wrist comes out of the thigh by as much as it is in it, upwards (to the side only where it hangs beside the thigh, or between knees that are apart), or along the lens's
## ray where that looks down on the lap, so that it stays where the picture has it; and then the hand turns at the wrist until the fingers lie on the thigh and not in it. One that is out already is not touched. (Lifted until the last
## finger tip was out, hands hung a hand's breadth over the lap, and rose and sank with every bend of a finger; sent out between the thighs, one crossed the lap by 13 cm.)
class Lap extends HandFit:
	const THIGH := [0.090, 0.072]          # rig m: a clothed one, at the hip and at the knee
	const FOLD := [0.012, 0.003]           # ... and the cloth that gathers on top
	const THICK := [0.014, 0.006]          # the hand at the wrist, and at a finger
	const FAR_OUT := 0.13                  # m the wrist goes at most
	const ROUND := 0.42                    # ... on its way round an elbow that stays
	const TILT := 45.0                     # degrees the hand turns at most
	const SINKS := 0.018                   # m a finger may press into the cloth
	## bound: how surely an elbow was read whose hand was not, 0 to 1 a frame: that elbow stays, and the forearm turns about it. (A hand that nobody saw, brought out of the lap by 16 cm, swung an elbow that everybody saw out to the shoulder and back.)
	var bound := []; var over := []
	func clear(out: Dictionary, n: int, cams: Array, skirt: bool, p_bound := []) -> float:
		bound = p_bound
		var nj := sk.names.size(); var J: Dictionary = sk.index; var fingers := _bones().slice(1); var fa: int = sk.parent[hd]; var knuckle: int = ids[1][0]; var most := 0.0; var ways := []; var laps := []; var along_ := []; over.clear()
		for i in n:          # the thighs that lie: [from, to, radius there and there, the way up out of it, the way to the outside]
			var B := i * nj; var all := []; var a := [out.P[B + J.LeftUpLeg], out.P[B + J.RightUpLeg]]; var b := [out.P[B + J.LeftLeg], out.P[B + J.RightLeg]]
			for q in 2:
				var along: Vector3 = (b[q] - a[q]).normalized(); var top := Vector3.UP - along * along.y; var lat: Vector3 = a[q] - a[1 - q]; lat = (lat - along * lat.dot(along)).normalized()
				if top.length() > 0.45: top = top.normalized(); all.append([a[q] + top * FOLD[0], b[q] + top * FOLD[1], THIGH[0], THIGH[1], top, lat])
			if skirt and all.size() == 2: all.append([(all[0][0] + all[1][0]) * 0.5, (all[0][1] + all[1][1]) * 0.5, THIGH[0], THIGH[1], (all[0][4] + all[1][4]).normalized(), Vector3.ZERO])
			laps.append(all); var way := Vector3.UP; var fore := Vector3.ZERO; var p: Vector3 = ((out.P[B + hd] as Vector3) + out.P[B + knuckle]) * 0.5; var near := INF
			for c: Array in all:
				var ab: Vector3 = c[1] - c[0]; var u := clampf((p - (c[0] as Vector3)).dot(ab) / ab.length_squared(), 0.0, 1.0); var v := p - ((c[0] as Vector3) + ab * u); var far := v.length() - lerpf(c[2], c[3], u)
				if far >= near: continue
				near = far; way = c[4]; fore = ab.normalized()
				if v.dot(c[5]) > 0.6 * v.length() and v.dot(c[4]) < 0.25 * v.length(): way = c[5]          # beside the thigh
				elif all.size() == 2 and v.dot(c[5]) < 0.0 and v.dot(c[5]) < -v.dot(c[4]):          # on the inside: between knees that are apart, if that is nearer than the top
					var o: Array = all[1] if c == all[0] else all[0]; var q := (o[0] as Vector3).lerp(o[1], u)
					if q.distance_to((c[0] as Vector3) + ab * u) > 2.0 * lerpf(c[2], c[3], u) + 0.06: way = -c[5]
			var eye: Array = cams[i].pos; var ray := (Vector3(eye[0], eye[1], eye[2]) / s - p).normalized(); var c_ := ray.dot(way); way = way.lerp(ray, smoothstep(0.25, 0.55, c_ / sqrt(maxf(1e-6, 1.0 - c_ * c_)))).normalized()
			ways.append(way * (0.01 + maxf(0.0, THIGH[0] - near))); along_.append(fore)
		var even := []
		for i in n:
			var sum := Vector3.ZERO; var ahead := Vector3.ZERO
			for g in range(maxi(0, i - 30), mini(n, i + 31)): var w := exp(-0.5 * ((g - i) / 12.0) ** 2); sum += (ways[g] as Vector3) * w; ahead += (along_[g] as Vector3) * w
			even.append(sum.normalized() if sum.length() > 1e-6 else Vector3.UP); over.append((even[-1] + ahead.normalized()).normalized())
		var deep := func(i: int, p: Vector3, thick: float) -> float:
			var worst := -INF
			for c: Array in laps[i]: var ab: Vector3 = c[1] - c[0]; var u := clampf((p - (c[0] as Vector3)).dot(ab) / ab.length_squared(), 0.0, 1.0); worst = maxf(worst, lerpf(c[2], c[3], u) + thick - p.distance_to((c[0] as Vector3) + ab * u))
			return worst
		var go := PackedFloat64Array(); go.resize(n); var bend := PackedFloat64Array(); bend.resize(n)
		for round_ in 2:          # the wrist and the forearm behind it
			var need := []
			for i in n:
				var B := i * nj; var w: Vector3 = out.P[B + hd]; var e: Vector3 = out.P[B + fa]; var at := go[i]; var best := INF; var x := go[i]
				var end := lerpf(FAR_OUT, ROUND, bound[i] if i < bound.size() else 0.0) / s
				while x <= end and laps[i].size():
					var by: Vector3 = _turned(i, w, e, even[i] * x); var d := maxf(deep.call(i, w + by, THICK[0]), deep.call(i, w.lerp(e, 0.3) + by * 0.7, THICK[0]))
					if d < best - 0.0002: best = d; at = x
					if d <= 0.0005: break
					x += 0.003
				need.append(Vector3(at - go[i], 0, 0))
			var soft: Array = _steady(need, 6, 5.0)
			for i in n: go[i] += soft[i].x
		for round_ in 2:          # then the fingers: the hand turns, and what no turn does lifts it a little more
			var turn := []; var more := []
			for i in n:
				var B := i * nj; var w: Vector3 = out.P[B + hd]; var by: Vector3 = _turned(i, w, out.P[B + fa], even[i] * go[i]); var ahead: Vector3 = ((out.P[B + knuckle] as Vector3) - w).normalized(); var axis: Vector3 = ahead.cross(even[i]); var at := bend[i]; var best := INF; var a := bend[i]
				if axis.length() < 0.1 or laps[i].is_empty(): turn.append(Vector3.ZERO); more.append(Vector3.ZERO); continue
				while a <= TILT:
					var R := Basis(axis.normalized(), deg_to_rad(a)); var d := -INF
					for j: int in fingers: d = maxf(d, deep.call(i, w + by + R * ((out.P[B + j] as Vector3) - w), THICK[1]))
					if d < best - 0.0005: best = d; at = a
					if d <= SINKS * 0.4 / s: break
					a += 3.0
				turn.append(Vector3(at - bend[i], 0, 0)); more.append(Vector3(clampf(best - SINKS / s, 0.0, 0.04 / s), 0, 0) if round_ == 1 else Vector3.ZERO)
			var soft: Array = _steady(turn, 6, 5.0); var lift: Array = _steady(more, 6, 5.0)
			for i in n: bend[i] += soft[i].x; go[i] += lift[i].x
		for i in n:
			if go[i] > 1e-4 or bend[i] > 0.05: most = maxf(most, go[i]); _lay(out, i * nj, _turned(i, out.P[i * nj + hd], out.P[i * nj + fa], even[i] * go[i]), even[i], bend[i], bound[i] if i < bound.size() else 0.0)
		return most * s
	## How a wrist w goes by `by`, about the elbow e where that one is bound.
	func _turned(i: int, w: Vector3, e: Vector3, by: Vector3) -> Vector3:
		if i >= bound.size() or bound[i] <= 0.0: return by
		var arm_ := w - e; var axis := arm_.normalized().cross(over[i])          # (a forearm that hangs straight down is not lifted out of the lap: it swings forward and up, onto the thigh)
		if axis.length() < 0.02: return by * (1.0 - bound[i])
		return by.lerp(arm_.rotated(axis.normalized(), minf(by.length() / arm_.length(), arm_.angle_to(over[i]))) - arm_, bound[i])
	## The elbow about the line from shoulder to wrist back to where it was (share: how much of it), the hand turned as H.
	func _back(out: Dictionary, B: int, was: Vector3, share: float, H: Basis) -> void:
		var P: PackedVector3Array = out.P; var quats: PackedFloat32Array = out.quats; var fa: int = sk.parent[hd]; var ua: int = sk.parent[fa]; var A := P[B + ua]; var u := (P[B + hd] - A).normalized(); var p := P[B + fa] - A; var q := was - A; p -= u * p.dot(u); q -= u * q.dot(u)
		if p.length() < 1e-4 or q.length() < 1e-4: return
		var turn := Basis(u, p.signed_angle_to(q, u) * share); var base := Basis(); for j: int in chain: if j != ua and j != fa and j != hd: base = base * _q(out, B + j)
		var RA := base * _q(out, B + ua); var RF := RA * _q(out, B + fa); RA = turn * RA; RF = turn * RF
		_keep(quats, B + ua, base.transposed() * RA); _keep(quats, B + fa, RA.transposed() * RF); _keep(quats, B + hd, RF.transposed() * H); P[B + fa] = A + turn * (P[B + fa] - A); out.P = P; out.quats = quats
	## The hand moved and turned at the wrist, its knuckles towards `to`.
	func _lay(out: Dictionary, B: int, by: Vector3, to: Vector3, degrees: float, stays := 0.0) -> void:
		var H := Basis(); for j: int in chain: H = H * _q(out, B + j)
		var from: Vector3 = out.P[B + hd]; var axis: Vector3 = ((out.P[B + int(ids[1][0])] as Vector3) - from).normalized().cross(to); var R := Basis(axis.normalized(), deg_to_rad(degrees)) if axis.length() > 0.1 else Basis(); var was: Vector3 = out.P[B + sk.parent[hd]]; var at := _reach(out, B, from + by, R * H)
		if stays > 0.0: _back(out, B, was, stays, R * H)
		var P: PackedVector3Array = out.P
		for j: int in _bones(): if j != hd: P[B + j] = at + R * (P[B + j] - from)
		out.P = P

## The fit as perform.gd has it, and what it does not know of people in footage:
## - feet that go out of the picture while their owner goes on: they followed nothing any more, and somebody who got up and went a step ahead stood there like a ladder against a wall, the feet where the seat was.
##   They step after the body.
## - arms of somebody who walks towards the lens or away from it. How far ahead a hand is, is what one lens sees worst: read so, both arms drift from behind the body to before it and swing with no step. Where the hand is in the
##   picture stays; how far ahead it is comes from the step: with the other foot, as arms go.
class Fit extends Perform:
	const BLIND := 8          # frames without either foot, from which on the feet follow the body
	const LOST := 16          # frames in which both are read and neither is said to stand: nobody who walks takes as long
	const LEFT := 0.17        # rig m a foot lies behind before it steps
	const SWING_OF := 0.37    # of the way the legs open: how far the hands go
	const MIDDLE := 0.055     # m: a hand that swings has its middle so far before the shoulder
	const ACROSS := [0.55, 0.85]          # how much along the lens's ray somebody walks: under the first the picture shows the swing itself
	const DOWN := [0.60, 0.78]            # how much of its length an arm hangs down: a lifted one is where it was read
	var way: Variant = null; var arm := "l"; var read_ := {}; var seen_ := {}
	func _init(p_sk: Sk, height: float) -> void: super(p_sk, height)

	func _legs(p: Dictionary, f0: int, n: int, path: Variant, opts: Dictionary) -> Act:
		way = path; read_ = {}; var a := super(p, f0, n, path, opts)
		if walking and Gait.landings(seen_, n).size() < 2: stepped = seen_          # a step or two that were not seen are no walk: the body goes as it was seen to go
		if opts.get("seat") != null: _shins(p, f0, n, path, opts, a.keys[0].set)
		if path == null or walking or opts.get("seat") != null: return a
		raised = 0.0; for q: PackedFloat64Array in path: raised = maxf(raised, q[1] - a._hips + 0.004)
		_sunk(p, f0, n, path, a)
		return a

	## The shins of somebody who sits higher than they are long hang from the seat, or stand on what is there. A knee that nobody read (behind the other one, or under the picture) left that leg stretched like a stick from the wall down to the floor;
	## now it does as the other one does, and where neither was read both hang.
	func _shins(p: Dictionary, f0: int, n: int, path: Variant, opts: Dictionary, set: Dictionary) -> void:
		var known := {}
		for k: String in ["l", "r"]: known[k] = opts.get("feet", {}).has(k) or range(n).any(func(i: int) -> bool: return _joint(p, k + "_knee", f0 + i) != null)
		if known.l and known.r: return
		var at: Array = path[0] if path != null else [set.root[0], set.root[1], set.root[2], set.yaw]; var B := M.ry(at[3]); var hip := {}; var mid := _v(sk.rest64[sk.index.Hips]); var flip := func(v: Vector3) -> Vector3: return Vector3(-v.x, v.y, v.z)
		for k: String in ["l", "r"]: hip[k] = Vector3(at[0], at[1], at[2]) + B * (_v(sk.rest64[sk.index["LeftUpLeg" if k == "l" else "RightUpLeg"]]) - mid)
		var thigh := _bone("LeftUpLeg", "LeftLeg"); var shin := _bone("LeftLeg", "LeftFoot"); var ground: float = float(opts.get("floor", 0.0)) / s + sk.rest64[sk.index.LeftFoot][1]
		for k: String in ["l", "r"]:
			if known[k]: continue
			var o := "r" if k == "l" else "l"; var foot: Vector3
			if known[o]:
				foot = hip[k] + B * (flip.call(B.transposed() * (_v(set["foot_" + o]) - hip[o])) as Vector3)
				if set.has("knee_" + o): var d: Array = set["knee_" + o]; set["knee_" + k] = [-d[0], d[1], d[2]]
			elif hip[k].y - thigh * 0.2 - shin < ground: continue          # (the feet reach the floor)
			else: foot = hip[k] + B * Vector3(0.02 if k == "l" else -0.02, -0.20 * thigh - 0.985 * shin, 0.975 * thigh + 0.12 * shin)
			set["foot_" + k] = [foot.x, maxf(foot.y, ground), foot.z]

	## Wrist and elbow as perform.gd sorts them, and what it makes of one that somebody walks past. The reader does not see it vanish: it guesses for some frames, lower and lower, before it gives up, and again before it is sure. Those guesses are left
	## out; and a hand that comes out again where it was has been there all the while. (Sent to its place of rest and fetched back within the second, it dipped as if the arm twitched.)
	const GONE := 4           # frames without a reading that are more than a flicker
	const WHILE := 48         # ... and up to here somebody only went past
	const FADED := 0.7        # of what it was sure of about the gap: less is a guess
	const SAME := 0.22        # m: from here on it did move
	func _steady(p: Dictionary, name: String, f0: int, n: int, cams := []) -> Array:
		var out := super(p, name, f0, n, cams); var i := 0
		if way == null: return out
		var stay := func(q: Vector3, a: int, b: int) -> Vector3: return Vector3(way[b][0], way[b][1], way[b][2]) + M.ry(way[b][3]) * (M.ry(way[a][3]).transposed() * (q - Vector3(way[a][0], way[a][1], way[a][2])))          # a place on the body, some frames on
		while i < n:
			if out[i] != null: i += 1; continue
			var a := i - 1
			while i < n and out[i] == null: i += 1
			var b := i
			if a < 0 or b >= n or b - a <= GONE: continue
			var sure_a := 0.0; var sure_b := 0.0; var a0 := a; var b0 := b
			for j in 16: sure_a = maxf(sure_a, out[a - j][1] if a - j >= 0 and out[a - j] != null else 0.0); sure_b = maxf(sure_b, out[b + j][1] if b + j < n and out[b + j] != null else 0.0)
			while a0 > 0 and a - a0 < 10 and (out[a0] == null or out[a0][1] < FADED * sure_a): a0 -= 1
			while b0 < n - 1 and b0 - b < 10 and (out[b0] == null or out[b0][1] < FADED * sure_b): b0 += 1
			if out[a0] == null or out[b0] == null: continue
			if b0 - a0 > WHILE: continue
			var from: Array = out[a0]; var to: Array = out[b0]
			var off: Vector3 = to[0] - stay.call(from[0], a0, b0)
			if off.length() * s > 2.0 * SAME: continue
			if b0 < cams.size(): var c: Array = cams[b0].pos; var ray: Vector3 = (to[0] - Vector3(c[0], c[1], c[2]) / s).normalized(); off -= ray * off.dot(ray)          # (how far away it is, is read badly about a gap)
			if off.length() * s > SAME: continue
			for j in range(a0 + 1, b0): var u := smoothstep(0.0, 1.0, float(j - a0) / (b0 - a0)); out[j] = [(stay.call(from[0], a0, j) as Vector3).lerp(stay.call(to[0], b0, j), u), SEEN]
			i = b0 + 1
		return out

	## Somebody whose feet nobody sees, and whose hips are read some centimetres lower than they stand, is not on bent knees like a skier: how far down the floor is, is what was read badly. As perform.gd takes the feet along when the
	## hips are too high, they go down with them here. Clearly lower hips mean it.
	const SUNK := [0.07, 0.12]          # m the hips are lower: up to the first all of it is the floor's, from the second on nothing
	func _sunk(p: Dictionary, f0: int, n: int, path: Variant, a: Act) -> void:
		var known := 0; var y := PackedFloat64Array()
		for i in n: y.append(path[i][1]); known += 1 if _joint(p, "l_ankle", f0 + i) != null or _joint(p, "r_ankle", f0 + i) != null else 0
		if known * 10 > n: return
		if range(n).filter(func(i: int) -> bool: return _joint(p, "l_knee", f0 + i) != null or _joint(p, "r_knee", f0 + i) != null).size() * 10 <= n: _under(n, path, a); return
		y.sort(); var by := a._hips - a.EASE - y[int(0.6 * (n - 1))]; by *= 1.0 - smoothstep(SUNK[0], SUNK[1], by * s)
		for i in n:          # never so far that a leg is pulled straight where the body leans over the feet or steps
			var st := a.now(i)
			for k: String in ["l", "r"]:
				var side := "Left" if k == "l" else "Right"; var far := (_bone(side + "UpLeg", side + "Leg") + _bone(side + "Leg", side + "Foot")) * 0.98; var hip := Vector3(path[i][0], path[i][1], path[i][2]) + M.ry(path[i][3]) * (_v(sk.rest64[sk.index[side + "UpLeg"]]) - _v(sk.rest64[sk.index.Hips])); var foot := _v(st["foot_" + k])
				by = minf(by, foot.y - hip.y + sqrt(maxf(0.0, far * far - Vector2(hip.x - foot.x, hip.z - foot.z).length_squared())))
		if by * s < 0.003: return
		var had := []
		for key: Dictionary in a.keys:
			for k: String in ["foot_l", "foot_r"]:
				if not key.set.has(k): continue
				var v: Array = key.set[k]
				if had.any(func(w: Array) -> bool: return is_same(w, v)): continue
				had.append(v); v[1] -= by

	## Of somebody who stands and whose legs are not seen at all, knees and all, nothing says how high the floor is but the body: it lies where the legs are as good as straight, a little further down where one leans or steps, in every stretch of the
	## shot. (One value for all of it, given up from twelve centimetres on, and held back by the one frame in which a foot stepped, left people in the pose of skiers.) Hips as low as on a seat mean it.
	const HARDLY := [0.20, 0.30]          # m: hips so much lower than they stand are no reading of a standing body
	func _under(n: int, path: Variant, a: Act) -> void:
		var y := []; var feet := []; var by := []; var stands: float = a._hips - a.EASE
		for i in n: y.append(PackedFloat64Array([path[i][1]])); feet.append(a.now(i))
		y = _soft(y, 4.0)
		for i in n:
			var down: float = stands - y[i][0]; down *= 1.0 - smoothstep(HARDLY[0], HARDLY[1], down * s); var low := down; var u := maxi(0, i - 4); var w := mini(n - 1, i + 4); var pace := Vector2(path[w][0] - path[u][0], path[w][2] - path[u][2]).length() * s * 24.0 / maxi(1, w - u)
			for k: String in ["l", "r"]:
				var side := "Left" if k == "l" else "Right"; var far := (_bone(side + "UpLeg", side + "Leg") + _bone(side + "Leg", side + "Foot")) * lerpf(0.996, 0.982, smoothstep(0.1, 0.5, pace)); var hip := Vector3(path[i][0], path[i][1], path[i][2]) + M.ry(path[i][3]) * (_v(sk.rest64[sk.index[side + "UpLeg"]]) - _v(sk.rest64[sk.index.Hips])); var foot := _v(feet[i]["foot_" + k])
				low = minf(low, a._ank - hip.y + sqrt(maxf(0.0, far * far - Vector2(hip.x - foot.x, hip.z - foot.z).length_squared())))
			by.append(low)
		var least := range(n).map(func(i: int) -> PackedFloat64Array: return PackedFloat64Array([by.slice(maxi(0, i - 5), i + 6).min()])); least = _soft(least, 3.0); var first: Dictionary = a.keys[0].set
		for key: Dictionary in a.keys: for ch: String in ["foot_l", "foot_r", "fyaw_l", "fyaw_r", "fpitch_l", "fpitch_r"]: key.set.erase(ch)
		for i in n:
			var set := {}
			for k: String in ["l", "r"]:
				var v: Array = feet[i]["foot_" + k]; var high: float = maxf(0.0, v[1] - a._ank - raised); set["foot_" + k] = [v[0], a._ank - least[i][0] + high, v[2]]
				for ch: String in ["fyaw_", "fpitch_"]: set[ch + k] = feet[i].get(ch + k, 0.0)
			if i == 0: first.merge(set, true)
			else: a.key(i, set)
		var home: Dictionary = a.keys.pop_front(); a.keys.sort_custom(func(x: Dictionary, z: Dictionary) -> bool: return x.f < z.f); a.keys.push_front(home)
	var raised := 0.0         # how much perform.gd took the feet up with the body

	## Where the shot begins the reader has nothing before it: a foot "comes down" a few frames in, a hand's breadth from where it was seen first. It stood there.
	func _stood(p: Dictionary, f0: int) -> void:
		for k: String in ["l", "r"]:
			var list: Array = read_[k]
			if list.is_empty() or list[0][0] < 1 or list[0][0] > 8: continue
			for i in 4:
				var v: Variant = _joint(p, k + "_ankle", f0 + i, FAINT)
				if v == null: continue
				if Vector2(v[0].x - list[0][2].x, v[0].z - list[0][2].z).length() < 0.15: list[0][0] = 0
				break

	## The heel of a foot that has just come down may have to rise at once, when the body is over it already: it did so in one frame, and the knee leapt by 7 cm. It takes its time.
	const RISES := 7          # frames
	func _rolled(k: String, rows: Array, feet: Array) -> void:
		var n := rows.size(); var foot := "foot_" + k; var stands := []
		if feet.any(func(f: Dictionary) -> bool: return not f.has(foot)): super(k, rows, feet); return
		for i in range(1, n):
			if _v(feet[i][foot]).distance_to(_v(feet[i - 1][foot])) > 0.001 or absf(float(feet[i].get("fpitch_" + k, 0.0))) > 0.5: continue
			if stands.size() and stands[-1][1] == i - 1: stands[-1][1] = i
			else: stands.append([i - 1, i])
		super(k, rows, feet)
		for q: Array in stands:
			var a: int = q[0] + _roll(stands, q, k); var long := mini(RISES, (int(q[1]) - a) / 2)
			if q[0] < 1 or long < 2: continue
			var at := _v(feet[a][foot]); var tip: float = feet[a].get("fpitch_" + k, 0.0)
			for i in range(a + 1, mini(n, a + long)):
				var u := smoothstep(0.0, 1.0, float(i - a) / long); var to := at.lerp(_v(feet[i][foot]), u); feet[i][foot] = [to.x, to.y, to.z]; feet[i]["fpitch_" + k] = lerpf(tip, feet[i].get("fpitch_" + k, 0.0), u)
		_evened(k, rows, feet, stands)

	## A foot that leaves the floor gathers speed over some frames. One that goes from 3 to 12 cm a frame between two pictures was put together from two readings.
	## Only the frames about such a dart are evened, and only as long as it is one; a foot that stands is not touched, but for the last two frames on its toes.
	const DART := 0.032          # m a frame, by which a foot's way changes from one frame to the next in the air (where it lands it may stop faster: the heel meets the floor)
	const PULLED := 0.988          # of its length: a leg behind the body is pulled straight. The heel is as high as it goes and the reader still has the foot on the floor; it lets go now, or the knee snapped straight and bent again within three frames
	func _evened(k: String, rows: Array, feet: Array, stands: Array) -> void:
		var n := rows.size(); var foot := "foot_" + k; var tip := "fpitch_" + k; var side := "Left" if k == "l" else "Right"; var far := _bone(side + "UpLeg", side + "Leg") + _bone(side + "Leg", side + "Foot"); var toe := _v(sk.rest64[sk.index[side + "ToeBase"]]) - _v(sk.rest64[sk.index[side + "Foot"]]); toe.y = -sk.rest64[sk.index[side + "Foot"]][1]
		var free := range(n).map(func(i: int) -> bool: return i > 0 and i < n - 1 and not stands.any(func(q: Array) -> bool: return i >= q[0] and i <= q[1] - (2 if q[1] < n - 1 else 0))); var lands := {}
		for q: Array in stands: for i in range(q[0] - 1, q[0] + 2): lands[i] = true
		for turn in 16:
			var at := feet.map(func(f: Dictionary) -> Vector3: return _v(f[foot])); var up := feet.map(func(f: Dictionary) -> float: return float(f.get(tip, 0.0))); var darts := {}
			for i in range(1, n - 1): if (at[i + 1] - 2.0 * at[i] + at[i - 1]).length() * s > DART and not lands.has(i): for j in 3: darts[i - 1 + j] = true
			darts = darts.keys().filter(func(i: int) -> bool: return free[i]).reduce(func(d: Dictionary, i: int) -> Dictionary: d[i] = true; return d, {})
			if darts.is_empty(): break
			for i: int in darts:
				var to: Vector3 = at[i] * 0.5 + (at[i - 1] + at[i + 1]) * 0.25; var deg: float = up[i] * 0.5 + (up[i - 1] + up[i + 1]) * 0.25; var hip: Vector3 = _points(rows[i], feet[i])[k + "_hip"]
				if (to - hip).length() > 0.985 * far and (to - hip).length() > (at[i] - hip).length(): to = hip + (to - hip).normalized() * maxf(0.985 * far, (at[i] - hip).length())
				to.y = maxf(to.y, -(M.rx(deg) * toe).y); feet[i][foot] = [to.x, to.y, to.z]; feet[i][tip] = deg
		for q: Array in stands:
			var b: int = q[1]
			if b > n - 4 or b - int(q[0]) < 8: continue
			var hips := range(b - 5, b + 3).map(func(i: int) -> Vector3: return _points(rows[i], feet[i])[k + "_hip"])
			if not range(2, 7).any(func(j: int) -> bool: return float(feet[b - 5 + j].get(tip, 0.0)) > 40.0 and (_v(feet[b - 5 + j][foot]) - hips[j]).length() > PULLED * far): continue
			for j in 8: var i := b - 5 + j; var to := _within(_v(feet[i][foot]), hips[j], far, lerpf(1.02, 0.984, smoothstep(-1.0, 2.0, j) * smoothstep(8.0, 6.0, j))); to.y = maxf(to.y, -(M.rx(float(feet[i].get(tip, 0.0))) * toe).y); feet[i][foot] = [to.x, to.y, to.z]

	func _contacts(p: Dictionary, k: String, f0: int, n: int) -> Array:
		if read_.is_empty():
			read_ = {"l": super(p, "l", f0, n), "r": super(p, "r", f0, n)}
			if read_.l.is_empty() or read_.r.is_empty(): var made := _unseen(p, f0, n); if made.size(): read_ = made; seen_ = read_.duplicate(true); return read_[k]
			_stood(p, f0); seen_ = read_.duplicate(true); _follow(p, f0, n)
		return read_[k]

	## The steps of somebody who goes through the shot while nobody sees their feet, and of whom no rhythm could be read (a piece too short for it): they walk under the body at the beat of its pace, and they walked before the shot and go on after it. (From
	## two feet side by side at the first frame the body went off, one leg behind it like a stick, until its foot was let go of and shot after it.)
	const PASSES := 0.45      # m/s: hips that go faster, for as long as a step takes, are carried by steps
	func _unseen(p: Dictionary, f0: int, n: int) -> Dictionary:
		if way == null or n < 6 or range(n).filter(func(i: int) -> bool: return _joint(p, "l_ankle", f0 + i) != null or _joint(p, "r_ankle", f0 + i) != null).size() * 5 > n: return {}
		var fast := range(n).map(func(i: int) -> float: return _pace(i, n)); var run := 0; var best := 0
		for v: float in fast: run = run + 1 if v > PASSES else 0; best = maxi(best, run)
		if best < 8 or Vector2(way[n - 1][0] - way[0][0], way[n - 1][2] - way[0][2]).length() * s < 0.35 and best < 14: return {}
		var all := {}; var good := -INF
		for first: String in ["r", "l"]: for late in [0, 4, 8]:          # which foot goes when: against the arms, as far as those were seen
			var one := _goes(n, first, late - 40); var by := _against(p, f0, n, one)
			if by > good + 1e-6: good = by; all = one
		var out := {"l": [], "r": []}
		for k: String in ["l", "r"]:
			for i in all[k].size():          # and those next to the shot, from where a foot comes that is in the air at its first frame, and where it goes
				var q: Array = all[k][i]
				if (q[1] >= 0 and q[0] < n) or (q[1] < 0 and i + 1 < all[k].size() and all[k][i + 1][0] > 0) or (q[0] >= n and i > 0 and all[k][i - 1][1] < n - 1): out[k].append(q)
			if out[k][0][1] < 0: edges[k + "0"] = out[k][0][1]
			else: out[k][0][0] = maxi(0, out[k][0][0])
			if out[k][-1][0] >= n: edges[k + "1"] = out[k][-1][0]
		return out
	## Steps under the way of the body from frame t0 on, foot `last` the one that stepped before: {"l": [[first frame, last frame, ankle], ...], "r"}.
	func _goes(n: int, last: String, t0: int) -> Dictionary:
		var all := {"l": [], "r": []}; var now := {}; var t := t0
		for k: String in ["l", "r"]: now[k] = [-99, t - 1, _home(k, t if k == last else t - 8, n)]; all[k].append(now[k])
		while t < n + 30:
			var beat := clampf(24.0 / (0.95 + 0.70 * _pace(t, n)), 10.5, 17.0); var land := t + roundi(0.8 * beat); var most := LEFT * 0.8; var side := ""; var to := Vector3.ZERO
			for k: String in ["l", "r"]:
				var home := _home(k, land + roundi(0.55 * beat), n); var off := Vector2(home.x - now[k][2].x, home.z - now[k][2].z).length() + (0.05 if k != last else 0.0)
				if off > most: most = off; side = k; to = home
			if side == "": t += 1; continue
			now[side][1] = t; now[side] = [land, land, to]; all[side].append(now[side]); last = side; t += maxi(roundi(beat), land - t + 1)
		for k: String in ["l", "r"]: now[k][1] = maxi(int(now[k][1]), n + 40)
		return all
	## How well arms that were seen go against such steps: an arm is ahead while the other side's foot is.
	func _against(p: Dictionary, f0: int, n: int, all: Dictionary) -> float:
		var sum := 0.0
		for i in n:
			var y := deg_to_rad(way[i][3]); var on := Vector3(sin(y), 0.0, cos(y)); var foot := {}
			for k: String in ["l", "r"]:
				for j in all[k].size():
					var q: Array = all[k][j]
					if i <= q[1]: foot[k] = (q[2] as Vector3).dot(on) if j == 0 or i >= q[0] else lerpf((all[k][j - 1][2] as Vector3).dot(on), (q[2] as Vector3).dot(on), float(i - all[k][j - 1][1]) / (q[0] - all[k][j - 1][1])); break
			for k: String in ["l", "r"]:
				var w: Variant = _joint(p, k + "_wrist", f0 + i); var o: Variant = _joint(p, k + "_shoulder", f0 + i)
				if w != null and o != null: sum += ((w[0] as Vector3 - o[0]).dot(on) * s - 0.04) * (foot.r - foot.l) * (1.0 if k == "l" else -1.0)
		return sum
	func _pace(i: int, n: int) -> float: var a := _way_at(i - 3, n); var b := _way_at(i + 3, n); return Vector2(b[0] - a[0], b[2] - a[2]).length() * s * 4.0
	## Where foot k stands under the body as it is about frame i.
	func _home(k: String, i: int, n: int) -> Vector3:
		var c := PackedFloat64Array([0, 0, 0, 0])
		for j in 9: var q := _way_at(i + j - 4, n); for d in 4: c[d] += q[d] / 9.0
		var foot: Array = sk.rest64[sk.index["LeftFoot" if k == "l" else "RightFoot"]]; var home := Vector3(c[0], 0.0, c[2]) + M.ry(c[3]) * Vector3(foot[0] * 0.7, 0.0, foot[2] - sk.rest64[sk.index.Hips][2]); home.y = foot[1]; return home

	func _follow(p: Dictionary, f0: int, n: int) -> void:
		if way == null or read_.l.is_empty() or read_.r.is_empty(): return
		var i := 0; var blind := range(n).map(func(f: int) -> bool: return not _seen_down(p, f0 + f)); var gone := blind.duplicate()
		while i < n:          # and where the reader has them, but says of neither that it stands, for longer than a step takes, while the body goes on
			var a := i
			while i < n and not ["l", "r"].any(func(k: String) -> bool: return read_[k].any(func(q: Array) -> bool: return i >= q[0] and i <= q[1])): i += 1
			if i - a >= LOST and Vector2(way[i - 1][0] - way[a][0], way[i - 1][2] - way[a][2]).length() * s > 0.4: for f in range(a, i): blind[f] = true
			i += 1
		i = 0
		while i < n:
			var a := i
			while i < n and blind[i]: i += 1
			if i - a >= BLIND and a > 0: _after(a, i, n)
			elif i - a >= BLIND and i < n and not false in gone.slice(0, i): _before(i, n)          # (one that is read at the first frame, though it does not stand, is on its way: _walk() knows that)
			i += 1
	static func _seen_down(p: Dictionary, f: int) -> bool:
		for k: String in ["l_down", "r_down"]:
			var v: Array = p.get(k, [])
			if f < v.size() and v[f] != null: return true
		return false

	## A shot that begins with both feet out of the picture, up to frame b: the same, with the time run backwards. (They were put where they were first seen, and somebody who came to a seat stood for a second leaning, the feet at the seat, half a metre behind them.)
	func _before(b: int, n: int) -> void:
		var turned := func() -> void:
			for k: String in ["l", "r"]:
				for q: Array in read_[k]: var first: int = q[0]; q[0] = n - 1 - int(q[1]); q[1] = n - 1 - first
				read_[k].reverse()
		var was: Array = way; way = was.duplicate(); way.reverse(); var had := edges; edges = {}; turned.call(); _after(n - b, n, n); turned.call(); way = was
		for k: String in ["l", "r"]: if edges.has(k + "1"): had[k + "0"] = n - 1 - int(edges[k + "1"])
		edges = had
	## Frames a to b, both feet out of the picture: a foot that lies behind goes where the body will be, one after the other.
	func _after(a: int, b: int, n: int) -> void:
		var now := {}; var free := a; var went := {}
		for k: String in ["l", "r"]:
			for q: Array in read_[k]: if q[0] <= a: now[k] = q
			if not now.has(k): return
		for i in range(a, b):
			if i < free: continue
			var c := PackedFloat64Array([0, 0, 0, 0]); var land := i + STEP_TIME; for k: String in ["l", "r"]: if i == a and not went.has(k) and int(now[k][1]) < a - 1: land = clampi(int(now[k][1]) + roundi(lerpf(STEP_TIME + 2.0, STEP_TIME - 2.0, smoothstep(0.20, 0.40, _lag(k, i, now[k][2], n)))), i + 3, land)          # (a foot that had left before they went out of sight is on its way already, and the sooner down the farther the body has left it behind)
			var most := LEFT; var side := ""; var to := Vector3.ZERO
			for j in 15:
				var q := _way_at(land + j, n)
				for d in 4: c[d] += q[d] / 15.0
			for k: String in ["l", "r"]:
				var foot: Array = sk.rest64[sk.index["LeftFoot" if k == "l" else "RightFoot"]]; var home := Vector3(c[0], 0.0, c[2]) + M.ry(c[3]) * Vector3(foot[0], 0.0, foot[2] - sk.rest64[sk.index.Hips][2]); home.y = foot[1]
				var off := Vector2(home.x - now[k][2].x, home.z - now[k][2].z).length()
				if off > LEFT and int(now[k][1]) < a - 1 and not went.has(k): off += 0.06          # one that was on its way goes first
				if off > most: most = off; side = k; to = home
			if side == "": continue
			if b < n and land + 3 > b: break          # where they are seen again the picture says it
			if int(now[side][1]) >= a - 1 or went.has(side): now[side][1] = i
			var q := [land, land, to]; read_[side].insert(_place_of(read_[side], now[side]) + 1, q); now[side] = q; went[side] = true; free = land + 1
			if land >= n: edges[side + "1"] = land; q[1] = land + 6
		for k: String in ["l", "r"]:
			if b == n: now[k][1] = maxi(int(now[k][1]), n - 1)
			elif went.has(k): now[k][1] = maxi(int(now[k][1]), b - STEP_TIME)
	## How far the foot is behind its place under the body as the body is some frames on, m.
	func _lag(k: String, i: int, at: Vector3, n: int) -> float: var home := _home(k, i + 6, n); return Vector2(home.x - at.x, home.z - at.z).length() * s
	static func _place_of(list: Array, q: Array) -> int:
		for i in list.size(): if is_same(list[i], q): return i
		return list.size() - 1
	func _way_at(i: int, n: int) -> PackedFloat64Array:
		if i < 0: var o: PackedFloat64Array = way[0].duplicate(); var then: PackedFloat64Array = way[mini(8, n - 1)]; for c in 4: o[c] += (then[c] - way[0][c]) / mini(8, n - 1) * i * (1.0 if c != 3 else 0.0); return o
		if i < n: return way[i]
		var q: PackedFloat64Array = way[n - 1].duplicate(); var was: PackedFloat64Array = way[maxi(0, n - 9)]
		for c in 4: q[c] += (way[n - 1][c] - was[c]) / mini(8, n - 1) * (i - n + 1)
		return q

	func _arm(p: Dictionary, k: String, f0: int, n: int, rows: Array, feet: Array, keys: Array, opts: Dictionary) -> void:
		arm = k; super(p, k, f0, n, rows, feet, keys, opts)
	func _outside(data: Array, rows: Array, feet: Array, opts: Dictionary) -> Array: return super(_swings(data, rows, feet, opts), rows, feet, opts)

	## The hands (data: rows of the wrist's place and more) of somebody who walks along the lens's ray.
	func _swings(data: Array, rows: Array, feet: Array, opts: Dictionary) -> Array:
		var much := float(opts.get("swing", 1.0))
		if not walking or way == null or not opts.has("cams") or much <= 0.0: return data
		var n := data.size(); var side := "Left" if arm == "l" else "Right"; var other := "r" if arm == "l" else "l"; var long := _bone(side + "Arm", side + "ForeArm") + _bone(side + "ForeArm", side + "Hand"); var wave := []; var from := PackedVector3Array(); var ahead := PackedVector3Array()
		for i in n:
			if not feet[i].has("foot_l") or not feet[i].has("foot_r"): return data
			var at := _points(rows[i], feet[i]); var a := maxi(0, i - 4); var b := mini(n - 1, i + 4); var pace := Vector2(way[b][0] - way[a][0], way[b][2] - way[a][2]).length() * s * 24.0 / maxi(1, b - a); var fw: Vector3 = M.ry(rows[i][3]) * Vector3.BACK
			from.append(at.state.P[sk.index[side + "Arm"]]); ahead.append(fw)
			var open: float = ((_v(feet[i]["foot_" + other]) - at[other + "_hip"]) - (_v(feet[i]["foot_" + arm]) - at[arm + "_hip"])).dot(fw) * 0.5; wave.append(PackedFloat64Array([open, smoothstep(0.2, 0.7, pace)]))
		wave = _soft(wave, 2.0); var by := []
		for i in n:
			var w := Vector3(data[i][0], data[i][1], data[i][2]); var c: Array = opts.cams[i].pos; var ray := (w - Vector3(c[0], c[1], c[2]) / s).normalized(); var along := ray.dot(ahead[i])
			var part: float = smoothstep(ACROSS[0], ACROSS[1], absf(along)) * smoothstep(DOWN[0], DOWN[1], (from[i].y - w.y) / long) * clampf(wave[i][1], 0.0, 1.0); var to := w
			if part > 0.0:          # (an arm that swings goes round the shoulder: its hand comes up a little at both ends)
				to = w + ray * ((MIDDLE / s + wave[i][0] * SWING_OF * much - (w - from[i]).dot(ahead[i])) / along) - from[i]; to = w.lerp(from[i] + to * minf(1.0, 0.985 * long / to.length()), part)
			by.append(PackedFloat64Array([to.x - w.x, to.y - w.y, to.z - w.z]))
		by = _soft(by, 1.0)
		for i in n: for q in 3: data[i][q] += by[i][q]
		return data
