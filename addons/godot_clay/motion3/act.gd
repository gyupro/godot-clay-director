extends RefCounted
## Writing a person's motion spec by hand, in the world's metres and a figure's own height: stand, sit, step, turn, walk, look, reach.
## Every call adds keys; what a call moves is held from the keys before it, so calls read in the order things happen.
## License: AGPL-3.0-or-later (godot_clay).
##
##   var a := Act.new(sk, 1.70, 528); a.stand(0, Vector2(0, 1), 90); a.look(24, 34, Vector3(2, 1.6, 1)); a.walk_to(40, Vector2(2, 1), 90, {})

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Walk := preload("res://addons/godot_clay/motion3/compiler/walk.gd")
const Channels := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const WP := preload("res://addons/godot_clay/motion3/compiler/walk_pelvis.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Limbs := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Figure := preload("res://addons/godot_clay/motion3/figure.gd")
const Footfalls := preload("res://addons/godot_clay/motion3/footfalls.gd")
const Lead := preload("res://addons/godot_clay/motion3/compiler/head_lead.gd")
const Steady := preload("res://addons/godot_clay/motion3/compiler/head_steady.gd")
const Footway := preload("res://addons/godot_clay/motion3/footway.gd")
const EYE := 1.683
const EASE := 0.005       # who stands has the knees nearly straight: the hips are so much lower than with straight legs (rig m; 10 degrees of knee)
const ELBOW := 11.0          # deg: an arm that hangs is never quite straight, and one that sets out to reach would have to bend at once
const CLEAR := 0.185      # a swinging foot keeps this far from the standing one (rig m)

var sk: Sk; var s: float                    # figure size over the rig's
var walks := []                            # [first frame, the frame it stands again, the list of its footfalls (footfalls.gd)] of every walk
var who := ""                              # the person's name: how somebody walks comes from it; left out, from the height and the place first stood at
var near := []                             # ids of people made before this one, to reach or to keep clear of
var keys := []; var objects := {}          # objects: the scene's, in the original's JSON shape, rig metres
var spec: Dictionary: get = _sent          # what the compiler gets
var _ank: float; var _hips: float; var _half: float

func _init(p_sk: Sk, height: float, frames: int, fps := 24) -> void:
	sk = p_sk; sk.cache.steep_feet = true; sk.cache.easy_arms = true; s = Figure.scale_of(height); _ank = sk.rest64[sk.index.LeftFoot][1]; _hips = sk.rest64[sk.index.Hips][1]; _half = 0.085
	_spec = {"schema": "cozyclay.motion-spec.v1", "fps": fps, "frames": frames, "keys": keys, "anchors": {}, "props": {}, "fits": [], "objects": {}}

## The keys kept here tell of the body as a whole, for whoever reads them: scenes, gaze, the next walk. On the way the hips also turn and drop with every step, under a chest that does what its own keys say.
var _spec := {}; var _sent_for := []
func _sent() -> Dictionary:
	if _sent_for == [keys.size(), walks.size()]: return _spec
	_sent_for = [keys.size(), walks.size()]; _spec.keys = keys
	if walks.is_empty(): return _spec
	var last := 0; var chest := keys.filter(func(k: Dictionary) -> bool: return k.set.has("spine_yaw") or k.set.has("spine_roll")).map(func(k: Dictionary) -> Dictionary: return {"f": k.f, "set": {"spine_yaw": k.set.get("spine_yaw"), "spine_roll": k.set.get("spine_roll")}})
	for w: Array in walks: last = maxi(last, int(w[2].way.end) + 1)
	var told := Channels.bake_channels(chest, last + 1, Channels.flow_options({"overlap": false, "lag": false})); var out := []
	for k: Dictionary in keys:
		var src := str(k.get("src", "")); var q := k
		if src.begins_with("act ") and not src.ends_with("start"):
			var way: Dictionary = walks[int(src.get_slice(" ", 1)) - 1][2].way; var j := int(k.f) - int(way.from); q = k.duplicate(true); q.set.yaw += way.osc[j]; q.set.roll += way.roll[j]
			q.set.spine_yaw = (told.spine_yaw[int(k.f)] if told.has("spine_yaw") else 0.0) - way.osc[j]; q.set.spine_roll = (told.spine_roll[int(k.f)] if told.has("spine_roll") else 0.0) - way.roll[j]
		elif (k.set.has("spine_yaw") or k.set.has("spine_roll")) and walks.any(func(w: Array) -> bool: return k.f > w[0] and k.f <= minf(w[2].way.end, w[2].get("cut", INF))): q = k.duplicate(true); q.set.erase("spine_yaw"); q.set.erase("spine_roll")
		out.append(q)
	_spec.keys = out; _leads(out, last + 1); return _spec

## The head goes ahead of a turn. The compiler lets it, but in no walk that somebody looks about in or was looking about before; and it begins with it as the feet do, while people look where they will go before they take the first step. What
## is missing of it is for stride.gd to add; who is told to look at something in the middle of a turn keeps looking there.
const SETS := 9.0            # frames in which the head begins to go ahead, and comes back
func _leads(sent: Array, n: int) -> void:
	var few := []
	for k: Dictionary in sent:
		var set := {}; for c: String in ["yaw", "spine_yaw", "head_yaw"]: if k.set.get(c) != null: set[c] = k.set[c]
		if set.size(): few.append({"f": k.f, "set": set})
	var b := Channels.bake_channels(few, n, Channels.flow_options({"overlap": false, "lag": false}))
	if not b.has("yaw"): return
	var none := PackedFloat64Array(); none.resize(n); var has := {"yaw": b.yaw, "spine_yaw": b.get("spine_yaw", none), "head_yaw": none.duplicate()}; Lead.lead_head(has, sent, n); var looks: PackedFloat64Array = b.get("head_yaw", none); var trunk: PackedFloat64Array = b.yaw.duplicate(); for f in n: trunk[f] += has.spine_yaw[f]
	var body := trunk.duplicate()          # the body's turn without the sway of the steps: in a walk what was planned, and what the chest was told besides
	for w: Array in walks:
		var way: Dictionary = w[2].way; var j0 := int(w[0]) - int(way.from); if j0 < 0 or j0 >= int(way.n) or int(w[0]) >= n: continue
		var round_ := 360.0 * roundf((trunk[int(w[0])] - way.yaw[j0]) / 360.0); for f in range(int(w[0]), int(minf(n, minf(int(way.from) + int(way.n), minf(w[2].quiet, w[2].get("cut", INF)) + 1.0)))): body[f] = way.yaw[f - int(way.from)] + round_
	var H: PackedFloat64Array = has.head_yaw; var made := H.duplicate()          # what the compiler does with the head by itself, and what comes of it: a walk that begins as another ends goes on from there
	for f in n: trunk[f] -= body[f]
	trunk = Lead._heading(trunk, Steady.walk_spans(sent).map(func(s: Array) -> Array: return [ceili(s[0]), floori(s[1])])); for f in n: trunk[f] += body[f]
	for w: Array in walks:
		var pl: Dictionary = w[2]; var L: Array = pl.steps; var v := PackedFloat64Array(); var a := int(pl.way.from); var end := int(minf(pl.quiet, pl.get("cut", INF))); var on := func(F: PackedFloat64Array, f: int, q: int, x: float) -> float: return F[clampi(f, 0, n - 1)] + (F[clampi(f, 0, n - 1)] - F[clampi(f + q, 0, n - 1)]) * 4.0 * (1.0 - exp(-x / 4.0))          # as the head goes on from f by itself
		for j in int(pl.way.n):
			var f := a + j; if f < int(w[0]) or f >= n: v.append(H[clampi(f, 0, n - 1)]); continue
			var far := lerpf(9.0, 5.0, smoothstep(L[0].off, L[1].on, f)); var x := minf(n - 1.0, f + far); var i := mini(n - 2, int(x)); var goes := clampf(lerpf(trunk[i], trunk[i + 1], x - i) - trunk[f], -Lead.MAX, Lead.MAX) * (1.0 - smoothstep(4.0, 16.0, absf(looks[f])) * smoothstep(L[0].on - 1.0, L[0].on + 5.0, f))
			var b0 := f - int(w[0]) + 1.0; var b1 := end + 1.0 - f; goes = lerpf(on.call(made, int(w[0]) - 1, -1, b0), goes, smoothstep(0.0, SETS, b0)); v.append(lerpf(on.call(H, end + 1, 1, maxf(0.0, b1)), goes, smoothstep(0.0, SETS, b1)))          # it takes the head over from the compiler as it turns by then, and gives it back so
		v = Footfalls.soft(v, 1.5); pl.lead = PackedFloat64Array(); for j in v.size(): pl.lead.append(v[j] - H[clampi(a + j, 0, n - 1)]); if a + j >= int(w[0]) and a + j <= mini(end, n - 1): made[a + j] = v[j]

func key(f: float, set: Dictionary) -> void: keys.append({"f": f, "set": set})
func now(f: float) -> Dictionary: return Walk.state_at(keys, f)
## How far hand k is led at frame f, 0 (hangs) to 1.
var _arm := {"of": -1}
func led(f: float, k: String) -> float:
	var a := [-INF, 0.0]; var b := [INF, 0.0]; var ch := "armw_" + k
	if _arm.of != keys.size():          # a walk has a key for every frame: only those that say something of an arm are looked through
		_arm = {"of": keys.size(), "l": keys.filter(func(q: Dictionary) -> bool: return q.set.has("armw_l")), "r": keys.filter(func(q: Dictionary) -> bool: return q.set.has("armw_r"))}
	for q: Dictionary in _arm[k]:
		if q.f <= f and q.f >= a[0]: a = [q.f, float(q.set[ch])]
		if q.f > f and q.f < b[0]: b = [q.f, float(q.set[ch])]
	return a[1] if b[0] == INF or a[0] == -INF else lerpf(a[1], b[1], smoothstep(a[0], b[0], f))
## How far hand k is at a place that does not go along with the body (a point of the world, a thing) at frame f, 0 to 1.
func fixed(f: float, k: String) -> float:
	var st := now(f); var most := 0.0
	for ch: String in st:
		if not (ch.begins_with("w_") and ch.ends_with("_" + k)): continue
		var a: Dictionary = _spec.anchors.get(ch.substr(2, ch.length() - 4), {}); if a.get("kind", "body") != "body": most = maxf(most, float(st[ch]))
	return most
func hold(f: float, channels: Array) -> void:
	var st := now(f); var set := {}
	for ch: String in channels: if st.get(ch) != null: set[ch] = st[ch]
	if set.size(): key(f, set)
func rig(p: Vector3) -> Array: return [p.x / s, p.y / s, p.z / s]

func _foot(at: Vector2, yaw: float, side: String, wide := 1.0, ahead := 0.0) -> Array:
	var a := deg_to_rad(yaw); var d := (_half if side == "l" else -_half) * wide
	return [at.x / s + d * cos(a) + ahead * sin(a), _ank, at.y / s - d * sin(a) + ahead * cos(a)]

func stand(f: float, at: Vector2, yaw: float, wide := 1.0) -> void:
	_cut(f); key(f, {"root": [at.x / s, _hips - EASE, at.y / s], "yaw": yaw, "pitch": 0.0, "roll": 0.0, "spine_yaw": 0.0, "spine_pitch": 0.0, "spine_roll": 0.0, "head_yaw": 0.0, "head_pitch": 0.0, "head_roll": 0.0,
		"foot_l": _foot(at, yaw, "l", wide, -0.02), "foot_r": _foot(at, yaw, "r", wide, 0.03), "fyaw_l": yaw + 9.0, "fyaw_r": yaw - 9.0, "fpitch_l": 0.0, "fpitch_r": 0.0, "knee_l": [0.06, 0.0, 1.0], "knee_r": [-0.06, 0.0, 1.0],
		"armw_l": 0.0, "armw_r": 0.0, "aswing_l": 0.0, "aswing_r": 0.0, "abend_l": ELBOW, "abend_r": ELBOW, "arm_hang": 1.0,
		"fingers_l": {"rest": 1.0}, "fingers_r": {"rest": 1.0}, "wflex_l": 6.0, "wflex_r": 6.0})          # a hand with nothing to do is half closed, never spread

## Sitting at `at` on a seat `seat` m high, the ankles `ahead` m in front, on ground `floor` (null: dangling `ahead` m out, `drop` under the seat).
func sit(f: float, at: Vector2, yaw: float, seat: float, ahead: float, floor_y := 0.0, wide := 1.1) -> void:
	stand(f, at, yaw, wide); var a := deg_to_rad(yaw); var st: Dictionary = keys[-1].set; st.root = [at.x / s, seat / s + 0.095, at.y / s]; st.arm_hang = 0.0
	for k: String in ["l", "r"]: var p := _foot(at, yaw, k, wide, ahead / s); p[1] = floor_y / s + _ank; st["foot_" + k] = p; st["knee_" + k] = [0.10 if k == "l" else -0.10, 0.6, 1.0]

## One foot goes to its place under a body at `at` facing yaw, between f0 and f1: the heel peels up over the ball, the foot swings in one soft curve
## clear of the other leg and comes down flat and gently. wide: how far out it lands, in stances. A key for every frame: with a few keys and eased ways between them the foot went round corners and fell
## its last centimetre in one frame, which throws a nearly straight knee by five.
const PEEL := 0.36           # the part of a step in which the heel comes up
func step(f0: float, f1: float, side: String, at: Vector2, yaw: float, lift := 0.05, wide := 1.0) -> void:
	var c := "foot_" + side; var cy := "fyaw_" + side; var cp := "fpitch_" + side; hold(f0, [c, cy, cp]); var st := now(f0); var a: Array = st[c]; var y0: float = st[cy]; var b := _foot(at, yaw, side, wide); var y1 := y0 + wrapf(yaw + (9.0 if side == "l" else -9.0) - y0, -180, 180)
	var o: Array = st["foot_" + ("r" if side == "l" else "l")]; var from := Vector2(a[0], a[2]); var to := Vector2(b[0], b[2]); var other := Vector2(o[0], o[2]); var far := from.distance_to(to); var up := minf(26.0, 12.0 + far * 60.0)
	var peel := _peeled(side, a, y0, up); var off := Vector2(peel[0], peel[2]); var push := _round(off, to, other) if far > 0.02 else Vector2.ZERO; var f := floorf(f0) + 1.0
	while f < f1:
		var u := (f - f0) / (f1 - f0); var set := {}
		if u <= PEEL: var deg := up * smoothstep(0.0, 1.0, u / PEEL); set = {c: _peeled(side, a, y0, deg), cy: y0, cp: deg}
		else:
			var v := (u - PEEL) / (1.0 - PEEL); var w := v * v * v * (v * (6.0 * v - 15.0) + 10.0); var bow := sin(PI * v) ** 2; var q := off.lerp(to, w) + push * bow
			set = {c: [q.x, _ank + (peel[1] - _ank) * (1.0 - smoothstep(0.0, 0.6, v)) + lift * bow, q.y], cy: lerpf(y0, y1, w), cp: up * (1.0 - smoothstep(0.0, 0.62, v)) - 3.0 * bow * smoothstep(0.45, 0.75, v)}
		key(f, set); f += 1.0
	key(f1, {c: b, cy: y1, cp: 0.0})

## How far aside, half way, a foot has to go so that it stays CLEAR of the standing one (near its two ends as near as it stands there).
func _round(from: Vector2, to: Vector2, other: Vector2) -> Vector2:
	var way := (to - from).normalized(); var side := way.orthogonal(); var most := 0.0
	if (from.lerp(to, 0.5) - other).dot(side) < 0.0: side = -side
	for i in range(1, 12):
		var v := i / 12.0; var bow := sin(PI * v) ** 2; var w := v * v * v * (v * (6.0 * v - 15.0) + 10.0); var d := from.lerp(to, w) - other; var clear := lerpf(lerpf(minf(CLEAR, from.distance_to(other)), minf(CLEAR, to.distance_to(other)), w), CLEAR, bow)
		var along := d.dot(way)
		if bow > 0.2 and d.length() < clear and absf(along) < clear: most = maxf(most, (sqrt(clear * clear - along * along) - d.dot(side)) / bow)
	return side * minf(most, CLEAR)

## Where the ankle is when the heel is `deg` up about the ball of the foot.
func _peeled(k: String, ankle: Array, yaw: float, deg: float) -> Array:
	var side: String = {"l": "Left", "r": "Right"}[k]; var rest := V.sub(sk.rest64[sk.index[side + "ToeBase"]], sk.rest64[sk.index[side + "Foot"]]); return WP.pivot(V.add(ankle, V.ry(yaw, rest)), yaw, deg, ankle)

## How high the hips can be over (x, z) facing yaw at frame f with both ankles in reach, at most `most`.
func _reachable(f: float, x: float, z: float, yaw: float, most: float) -> float:
	var st := now(f); var y := most; var a := deg_to_rad(yaw)
	for k: String in ["l", "r"]:
		var side: String = {"l": "Left", "r": "Right"}[k]; var up := V.sub(sk.rest64[sk.index[side + "UpLeg"]], sk.rest64[sk.index.Hips]); var leg := 0.0
		for pair: Array in [[side + "UpLeg", side + "Leg"], [side + "Leg", side + "Foot"]]: leg += V.ln(V.sub(sk.rest64[sk.index[pair[1]]], sk.rest64[sk.index[pair[0]]]))
		var p: Array = st["foot_" + k]; var d := Vector2(x + up[0] * cos(a) + up[2] * sin(a) - p[0], z - up[0] * sin(a) + up[2] * cos(a) - p[2]).length(); leg *= 0.994
		y = minf(y, p[1] + sqrt(maxf(0.04, leg * leg - d * d)) - up[1])
	return y

## The whole body to `at` facing yaw in steps, `first` foot first; way: how far it turns (deg, + to its left) when not the short way.
## Right after a walk the hips keep the speed they have.
func move(f0: float, f1: float, at: Vector2, yaw: float, first := "l", steps := 2, lift := 0.05, way := NAN) -> void:
	_cut(f0); var last := -INF
	for k: Dictionary in keys: if k.set.has("root") and k.f <= f0: last = maxf(last, k.f)
	if f0 - last > 4.0: hold(f0, ["root", "yaw", "roll"])
	var st := now(f0); var y0: float = st.yaw; var turn := wrapf(yaw - y0, -180, 180) if is_nan(way) else way; var from := Vector2(st.root[0], st.root[2]) * s; var each := (f1 - f0) / (1.0 + 0.72 * (steps - 1)); var side := first; var mids := []
	for i in steps:
		var a := f0 + i * each * 0.72; var u := 1.0 if i >= steps - 2 else (float(i + 1) / steps) ** 0.8
		step(a, a + each, side, at if u == 1.0 else from.lerp(at, u), y0 + turn * u, lift, 1.0 if u == 1.0 else 1.5); mids.append([a + each * 0.55, side]); side = "r" if side == "l" else "l"
	for m: Array in mids:
		# the hips lean over the foot that stands while the other is in the air
		var t: float = (m[0] - f0) / (f1 - f0); var u := t * t * (3.0 - 2.0 * t); var y := y0 + turn * u; var c := from.lerp(at, u if f0 - last > 4.0 else 1.0 - (1.0 - t) ** 2.1) / s; var sway := (-0.026 if m[1] == "l" else 0.026); var a := deg_to_rad(y); var x := c.x + sway * cos(a); var z := c.y - sway * sin(a)
		key(m[0], {"root": [x, _reachable(m[0], x, z, y, _hips - 0.018), z], "yaw": y})
	key(f1 + 3, {"root": [at.x / s, _hips - EASE, at.y / s], "yaw": y0 + turn})

## Weight from one leg to the other: hips `side` m to the left (+) or right, over f0..f1.
func shift(f0: float, f1: float, side: float, roll := 0.0, down := 0.0) -> void:
	_cut(f0); hold(f0, ["root", "roll", "spine_roll"]); var st := now(f0); var a := deg_to_rad(st.yaw); var r: Array = st.root
	key(f1, {"root": [r[0] + side * cos(a), _hips - EASE - down - absf(side) * 0.07, r[2] - side * sin(a)], "roll": roll, "spine_roll": -roll * 1.1})

## The gaze to a world point: head most of the way, the chest a little. lean: extra pitch of the head (deg, + down).
func look(f0: float, f1: float, target: Vector3, more := {}) -> void:
	var st := now(f1); hold(f0, ["head_yaw", "head_pitch", "head_roll", "spine_yaw"]); var r: Array = st.root; var eye := Vector3(r[0], r[1] + EYE - _hips, r[2]) * s + Vector3(0, 0, 0); var d := target - eye; var flat := Vector2(d.x, d.z).length()
	var total := clampf(wrapf(rad_to_deg(atan2(d.x, d.z)) - st.yaw, -180, 180), -105, 105); var chest: float = total * more.get("chest", 0.16); var down := rad_to_deg(atan2(-d.y, maxf(0.05, flat)))
	key(f1, {"spine_yaw": chest, "head_yaw": clampf(total - chest, -Footfalls.LOOKS, Footfalls.LOOKS), "head_pitch": clampf(down * 0.9 + more.get("pitch", 0.0), -45, 55), "head_roll": more.get("roll", 0.0)})

## Words land on the head: small nods at the frames given, `deg` each.
func nods(frames: Array, deg := 4.0, length := 7.0) -> void:
	for f: float in frames: hold(f - length * 0.5, ["head_pitch"]); var p: float = now(f - length * 0.5).get("head_pitch", 0.0); key(f, {"head_pitch": p + deg}); key(f + length * 0.7, {"head_pitch": p})

## Up on the toes: the heels come up `deg` about the balls of the feet.
func tiptoe(f0: float, f1: float, deg: float) -> void:
	_cut(f0); hold(f0, ["foot_l", "foot_r", "fpitch_l", "fpitch_r", "root"]); var st := now(f0); var set := {}; var rise := 0.0
	for k: String in ["l", "r"]:
		var p := _peeled(k, st["foot_" + k], st["fyaw_" + k], deg)
		rise = p[1] - _ank; set["foot_" + k] = p; set["fpitch_" + k] = deg
	var a := deg_to_rad(st.yaw); set.root = [st.root[0] + 0.045 * sin(a), _hips - EASE + rise, st.root[2] + 0.045 * cos(a)]; key(f1, set)

## Where the hips are at frame f by the keys alone (world m).
func path(f: float) -> Vector3:
	var a: Variant = null; var b: Variant = null
	for k: Dictionary in keys:
		if not k.set.has("root"): continue
		if k.f <= f and (a == null or k.f >= a.f): a = k
		if k.f > f and (b == null or k.f < b.f): b = k
	var u: Array = (a if a != null else b).set.root; var v: Array = (b if b != null else a).set.root; var t: float = 0.0 if a == null or b == null else (f - a.f) / (b.f - a.f)
	return Vector3(lerpf(u[0], v[0], t), lerpf(u[1], v[1], t), lerpf(u[2], v[2], t)) * s

## From where it stands to `to`, ending with the feet there and facing h1 (as it came, when left out). `to` may be a list of places: past all of them without a stop, round the corners, and to the last. Turning first, the walk, its bend
## over the last `turn` m, facing about at the end and closing the feet are one list of footfalls (footfalls.gd); a place a few steps behind or beside, with the same facing, is reached in steps back or aside. gen: {step (m), period, swing
## (frames)} where the scene wants others than the person's own. Gives the frame in which it stands again; the weight settles for half a second after that. A walk that begins as the one before it ends goes on without a stop: the two
## become one; who shall stand between them gets some frames (more than AT_ONCE).
const AT_ONCE := 4.0          # frames
const ABOUT := 120.0          # deg: with a sharper corner than this he stops there and turns about
func walk_to(f0: float, to: Variant, h1 := NAN, turn := 0.9, gen := {}) -> float:
	f0 = floorf(f0); var places: Array = Array(to) if to is Array or to is PackedVector2Array else [to]; var st := now(f0)
	if st.get("foot_l") == null or st.get("foot_r") == null or st.get("root") == null: push_error("walk_to at frame %.0f: nobody stands there yet" % f0); return f0
	if places.is_empty(): return f0
	var asked := {"f0": f0, "places": places, "h1": h1, "turn": turn, "gens": []}; for p: Vector2 in places: asked.gens.append(gen)
	if _goes_on(asked):
		var had: Dictionary = walks[-1][2].asked; _forget(walks.size() - 1); walks.pop_back(); _sent_for = []
		asked.f0 = had.f0; asked.places = had.places + places; asked.gens = had.gens.duplicate(); for p: Vector2 in places: asked.gens.append((had.gens[-1] as Dictionary).merged(gen, true))          # what is not said again stays as it was; each stretch has its own pace
		f0 = had.f0; st = now(f0)
	else: _cut(f0)
	var from := Vector2(st.foot_l[0] + st.foot_r[0], st.foot_l[2] + st.foot_r[2]) * 0.5 * s; var at := from; var way := []; var gens := []
	for i in asked.places.size(): var p: Vector2 = asked.places[i]; if p.distance_to(at) >= 0.05: way.append(p); gens.append(asked.gens[i]); at = p
	if way.is_empty():
		if is_nan(h1) or absf(wrapf(h1 - float(st.yaw), -180.0, 180.0)) < 8.0: return f0
		way = [asked.places[-1]]; gens = [asked.gens[-1]]
	for i in range(1, way.size()):          # nobody walks round so sharp a corner: he comes to stand there, and turns about
		if _bent(way[i - 1] - (way[i - 2] if i > 1 else from), way[i] - way[i - 1]) > ABOUT:
			var rest := way.slice(i); asked.places = way.slice(0, i); asked.gens = gens.slice(0, i); asked.h1 = NAN; var there := _goes(Footfalls.plan(sk, _stands(f0), asked.places.map(func(p: Vector2) -> Vector2: return p / s), NAN, _me(), f0, turn, asked.gens), asked); return walk_to(there, rest, h1, turn, gens[-1])
	asked.places = way; asked.gens = gens; return _goes(Footfalls.plan(sk, _stands(f0), way.map(func(p: Vector2) -> Vector2: return p / s), h1, _me(), f0, turn, asked.gens), asked)

## Whether a walk is the last one going on: it begins as that one ends, nothing else has moved the body since, and where that one was told to face is about where this one goes.
func _goes_on(asked: Dictionary) -> bool:
	if walks.is_empty() or walks[-1][2].has("cut") or not walks[-1][2].has("asked") or asked.f0 < walks[-1][1] - 1.0 or asked.f0 > walks[-1][1] + AT_ONCE: return false
	var had: Dictionary = walks[-1][2].asked; var last: Vector2 = had.places[-1]; var goes: Vector2 = asked.places[0] - last; var from: Vector2 = had.places[-2] if had.places.size() > 1 else _feet(had.f0); var came := last - from
	if goes.length() < 0.3 or came.length() < 0.3 or _bent(came, goes) > ABOUT: return false
	if not is_nan(had.h1) and absf(wrapf(rad_to_deg(atan2(goes.x, goes.y)) - had.h1, -180.0, 180.0)) > 45.0: return false
	var tag := "act %d walk" % walks.size(); return not keys.any(func(k: Dictionary) -> bool: return k.f > had.f0 and k.set.has("root") and not str(k.get("src", "")).begins_with(tag))

func _bent(a: Vector2, b: Vector2) -> float: return absf(rad_to_deg(a.angle_to(b)))
func _feet(f: float) -> Vector2: var st := now(f); return Vector2(st.foot_l[0] + st.foot_r[0], st.foot_l[2] + st.foot_r[2]) * 0.5 * s
## How somebody stands at frame f, as footfalls.gd wants it.
func _stands(f: float) -> Dictionary:
	var st := now(f); var hips := []; var few := keys.filter(func(k: Dictionary) -> bool: return k.f <= f and k.set.get("root") != null).slice(-8).map(func(k: Dictionary) -> Dictionary: return {"f": maxf(0.0, k.f - f + 60.0), "set": {"root": k.set.root}}); var r: Array = Channels.bake_channels(few, 61, Channels.flow_options({"overlap": false, "lag": false})).root
	for i in range(57, 61): hips.append(Vector2(r[0][i], r[2][i]))          # (as the body goes from key to key, not as the last key says)
	return {"l": Vector2(st.foot_l[0], st.foot_l[2]), "r": Vector2(st.foot_r[0], st.foot_r[2]), "ly": float(st.get("fyaw_l", st.yaw)), "ry": float(st.get("fyaw_r", st.yaw)), "yaw": float(st.yaw), "roll": float(st.get("roll", 0.0)), "hips": hips, "y": float(st.root[1])}

## The keys of walk i go; gives the place in the list where they began, and the first of them.
func _forget(i: int) -> Array:
	var tag := "act %d walk" % (i + 1); var at := keys.size(); var first := {}; var kept := []
	for j in keys.size():
		if not str(keys[j].get("src", "")).begins_with(tag): kept.append(keys[j])
		elif first.is_empty(): at = j; first = keys[j]
	keys.assign(kept); _sent_for = []; _arm = {"of": -1}; return [at, first]

## Whoever was not given a name walks as the person of this seed, which is the one of the id in the scene (written.gd hands it on): with that person's own steps, beat and first foot from the same start to the same stand, and there no
## later than walk_to said.
var _knows := 0
func known(seed_: int) -> void:
	if who != "" or walks.is_empty() or seed_ == _knows: return
	_knows = seed_
	for i in walks.size():
		var w: Array = walks[i]; var pl: Dictionary = w[2]; if pl.get("cut", INF) < pl.last: continue          # somebody else has gone on from the middle of it
		var asked: Dictionary = pl.asked; var had := _forget(i); var ends := {}; for q: Dictionary in pl.steps.slice(-2): ends[q.k] = [q.at, q.yaw]
		var me := Footfalls.person(seed_, s * Footfalls.TALL); me.beat = minf(me.beat, float(pl.who.beat)); me.side = pl.who.side; me.stand = pl.who.stand          # (the last stand is the one the scene has gone on from)
		var new_ := Footfalls.plan(sk, _stands(asked.f0) if i else pl.from, asked.places.map(func(p: Vector2) -> Vector2: return p / s), asked.h1, me, asked.f0, asked.turn, asked.gens.map(func(g: Dictionary) -> Dictionary: return g.merged({"ends": ends, "by": asked.get("by", pl.last)})))
		if new_.has("error"): new_ = pl
		asked.by = asked.get("by", pl.last); if pl.has("cut"): new_.cut = pl.cut
		_goes(new_, asked, i, had)

## A walk that ends with the feet at `to`: from `length` m before it, facing h0, turning to h1 over the last `turn` m. Sets the standing pose at f0 and gives the place. cut: the frame after which somebody else has the body.
func arrive(f0: float, to: Vector2, h0: float, h1: float, length: float, turn: float, gen := {}, cut := INF) -> Vector2:
	var by := clampf(wrapf(h1 - h0, -180.0, 180.0), -Footfalls.BEND, Footfalls.BEND) * (1.0 - 0.6 * smoothstep(100.0, 180.0, absf(wrapf(h1 - h0, -180.0, 180.0)))); var bend := minf(turn, length * 0.6); var gone := Vector2.ZERO; f0 = floorf(f0)
	for i in 120: gone += Footfalls.fwd(h0 + by * smoothstep(length - bend, length, (i + 0.5) / 120.0 * length)) * length / 120.0
	var start := to - gone; stand(f0, start, h0); walk_to(f0, to, h1, turn, gen)
	if cut < INF and walks.size():
		var w: Array = walks[-1]; keys.assign(keys.filter(func(k: Dictionary) -> bool: return k.f <= cut or not str(k.get("src", "")).begins_with("act %d walk " % walks.size())))
		w[1] = minf(w[1], cut); w[2].cut = cut
	return start

func _me() -> Dictionary:
	var seed_ := hash(who)
	if who == "":
		for k: Dictionary in keys: if k.set.has("root"): seed_ = hash([roundi(s * 1000.0), roundi(k.set.root[0] * 100.0), roundi(k.set.root[2] * 100.0)]); break
	var me := Footfalls.person(seed_, s * Footfalls.TALL); if who == "": me.beat = Footfalls.PACE * sqrt(s * Footfalls.TALL / 1.75) * 1.07          # whoever it will be (known) is there in time
	return me

## The keys of a list of footfalls: hips, turn and feet in every frame, from the first shift of the weight until all is quiet; head, chest and arms sparely. Every walk has its own name in `src`, by which the compiler knows it.
const SWINGS := [Footfalls.ARM[0], Footfalls.ARM[1], Footfalls.FOREARM[0] - 3.0, Footfalls.FOREARM[1] * 1.27]          # deg: middle and swing of the upper arm, then of the elbow
const NEAR := 80.0          # deg down: free arms swing as close to the body as hang.gd leaves them, not as far off as the compiler's
const TRAIL := [3.0, 1.0]          # frames before the landing the upper arm and the elbow are keyed
const KEPT := ["root", "yaw", "roll", "foot_l", "foot_r", "fyaw_l", "fyaw_r", "fpitch_l", "fpitch_r", "spine_yaw", "spine_roll", "spine_pitch", "aswing_l", "aswing_r", "abend_l", "abend_r", "head_yaw"]
func _goes(pl: Dictionary, asked: Dictionary, again := -1, had := []) -> float:
	if pl.has("error"): push_error("a walk that cannot be made: %s" % pl.error); return pl.get("f0", 0.0)
	var f0: float = pl.f0; var w := Footway.of(sk, pl); var tag := "act %d walk" % ((walks.size() if again < 0 else again) + 1); var S: Array = pl.steps; var last: float = S[-1].on; var stands := ceilf(last) + 1.0; var st := now(f0); var set := {}; var out := []; var cut: float = pl.get("cut", INF); pl.way = w; pl.asked = asked; pl.quiet = float(w.end)
	for ch: String in KEPT: if st.get(ch) != null: set[ch] = st[ch]
	if again >= 0: for ch: String in had[1].set: if not ch in ["root", "yaw", "roll", "spine_roll", "foot_l", "foot_r", "fyaw_l", "fyaw_r"]: set[ch] = had[1].set[ch]
	var arms: float = (st if again < 0 else set).get("arm_rest", 72.0); set.arm_hang = 1.0; set.arm_rest = arms; out.append({"f": f0, "set": set, "src": tag + " start"}); var i := 0
	for j in range(int(f0) + 1 - int(w.from), int(w.end) - int(w.from) + 1):
		var f := float(w.from + j); var src := tag + " end"; set = {"root": [w.hips[j].x, w.y[j], w.hips[j].y], "yaw": w.yaw[j], "roll": w.rest[j]}; while i < S.size() - 1 and f > ceilf(S[i].on): i += 1
		for k: String in ["l", "r"]: var at: Vector3 = w[k].at[j]; set["foot_" + k] = [at.x, at.y, at.z]; set["fyaw_" + k] = w[k].fy[j]; set["fpitch_" + k] = w[k].pit[j]
		if f <= ceilf(last): src = "%s step %d" % [tag, i + 1]
		for q in S.size():          # the arms as they swing in the end (stride.gd): against the legs, the elbow bent ahead and nearly straight behind; keyed ahead by what the compiler lets them trail
			var own: String = S[q].k; var other: String = Footfalls.OTHER[own]; var big: float = 0.0 if q == S.size() - 1 else Footfalls.swing(S[q]) * float(pl.who.arm); var some := minf(1.0, absf(big))
			if f == ceilf(S[q].on) - TRAIL[0]: set.merge({"aswing_" + own: SWINGS[0] * some - SWINGS[1] * big, "aswing_" + other: SWINGS[0] * some + SWINGS[1] * big})
			if f == ceilf(S[q].on) - TRAIL[1]: set.merge({"abend_" + own: lerpf(ELBOW, SWINGS[2], some) - SWINGS[3] * big, "abend_" + other: lerpf(ELBOW, SWINGS[2], some) + SWINGS[3] * big})
		if f == ceilf(S[i].on):
			set.spine_pitch = 0.0
			if i == 0: set.merge({"spine_yaw": 0.0, "head_yaw": 0.0, "arm_rest": maxf(arms, NEAR)})          # who sets off looks where he goes; what he is told to look at later stays
		if f == ceilf(last): set.arm_rest = maxf(arms, NEAR)
		if f == w.end: set.spine_roll = -1.1 * float(w.rest[j]); set.arm_rest = arms
		if f <= cut: out.append({"f": f, "set": set, "src": src})
	if again < 0: keys.append_array(out); walks.append([f0, stands, pl]); return stands
	for q in out.size(): keys.insert(had[0] + q, out[q])
	walks[again] = [f0, minf(stands, cut), pl]; _sent_for = []; return walks[again][1]

## Whatever comes next takes the body as it is at frame f: of a walk that is not quite quiet yet the keys after that go.
func _cut(f: float) -> void:
	if walks.is_empty() or f >= walks[-1][2].quiet: return
	keys.assign(keys.filter(func(k: Dictionary) -> bool: return k.f <= f or not str(k.get("src", "")).begins_with("act "))); walks[-1][1] = minf(walks[-1][1], f); walks[-1][2].cut = minf(walks[-1][2].get("cut", INF), f)

## Hand k to a point fixed to the body, `p` from the hips in the body's own frame (+x its left, +z ahead, m).
func hand_at_body(f0: float, f1: float, k: String, name: String, p: Vector3, more := {}) -> void:
	_spec.anchors[name] = {"kind": "body", "p": rig(p)}; _to(f0, f1, k, name, more)
## Hand k to a world point.
func hand_at(f0: float, f1: float, k: String, name: String, p: Vector3, more := {}) -> void:
	_spec.anchors[name] = {"kind": "world", "p": rig(p)}; _to(f0, f1, k, name, more)
## Hand k onto a scene object, its palm or fingers on it (grasp: palm, power, pinch, ...); local: where, in the object's own frame.
func grip(f0: float, f1: float, k: String, name: String, object: String, grasp: String, local: Variant = null, more := {}) -> void:
	var a := {"kind": "object", "object": object, "grasp": grasp}
	if local != null: a.local = rig(local)
	_spec.anchors[name] = a; var side: String = {"l": "Left", "r": "Right"}[k]; var eff := {}
	if grasp in ["palm", "support"]:
		var pp := Limbs.palm_point(sk, side, grasp); _spec.props[name + "Grip"] = {"hand": k, "origin": [side + "HandIndex1", side + "HandMiddle1"], "points": {"fingers": [pp.x, pp.y, pp.z]}}
	else:
		var g: Array = Limbs.GRASP_POINTS.get(grasp, [0, 0, 0]); _spec.props[name + "Grip"] = {"hand": k, "origin": [side + "HandIndex2", side + "HandMiddle2"], "points": {"fingers": [g[0], g[1], -g[2] if k == "r" else g[2]]}}
	eff = {"prop": name + "Grip", "point": "fingers"}; _spec.fits.append({"side": k, "anchor": name, "effector": eff})
	_to(f0, f1, k, name, {"fingers": {"palm": "flat", "power": "grip", "pinch": "cigarette", "spherical": "spherical"}.get(grasp, "grip")}.merged(more, true))

func _to(f0: float, f1: float, k: String, name: String, more: Dictionary) -> void:
	var w := "w_%s_%s" % [name, k]; var st := now(f0); var from := {"armw_" + k: st.get("armw_" + k, 0.0), "fingers_" + k: st.get("fingers_" + k, {"relaxed": 1.0}), w: 0.0}; var set := {w: 1.0, "armw_" + k: 1.0, "fingers_" + k: {more.get("fingers", "relaxed"): 1.0}}
	for ch: String in st: if ch.begins_with("w_") and ch.ends_with("_" + k) and ch != w and st[ch] > 0.0: from[ch] = st[ch]; set[ch] = 0.0
	for ch: String in ["elbow", "wflex", "wtwist"]: if more.has(ch): from[ch + "_" + k] = st.get(ch + "_" + k, 0.0 if ch != "elbow" else [0.0, -1.0, -0.3]); set[ch + "_" + k] = more[ch]
	if f1 <= f0: key(f0, set) ; return
	key(f0, from); key(f1, set)

## The hand lets go and the arm falls back to the side.
func drop(f0: float, f1: float, k: String) -> void:
	var st := now(f0); var a := {"armw_" + k: st.get("armw_" + k, 0.0), "fingers_" + k: st.get("fingers_" + k, {"relaxed": 1.0})}; var b := {"armw_" + k: 0.0, "fingers_" + k: {"rest": 1.0}}
	for ch: String in st: if ch.begins_with("w_") and ch.ends_with("_" + k) and st[ch] > 0.0: a[ch] = st[ch]; b[ch] = 0.0
	key(f0, a); key(f1, b)

## A body the hands may touch: a box, its pivot in the middle of its base; world m, yaw deg.
func box(id: String, base: Vector3, half: Vector3, R := Basis()) -> void:
	objects[id] = {"pos": rig(base), "half": rig(half), "R": [[R.x.x, R.y.x, R.z.x], [R.x.y, R.y.y, R.z.y], [R.x.z, R.y.z, R.z.z]], "ancestors": [], "renderer": "box"}
