extends RefCounted
## Where somebody looks. Living eyes rest on a spot and jump to the next one; both meet on it; they stay on it while the head moves; a large shift starts with the eyes, the head comes after, and often there is
## a blink on the way. On a face they go from eye to eye and now and then to the mouth; who speaks looks away more than who listens.
## Everything is a function of the take, of what is looked at and of `seed`: same input, same eyes.   AGPL-3.0-or-later (not in CozyClay)
##
##   var gaze := Gaze.new(sk, scale, seed, 24.0)
##   var looks := [Gaze.look(0, Callable or Vector3, "face"), Gaze.look(50, Vector3(1, 1.2, 0), "thing")]      written by hand, or
##   var looks := gaze.read(out, n, eyes, others)          what the measured eyes of a captured person mean: whom, or which way
##   var face := gaze.run(out, n, looks, {"head": true, "speaks": func(f: int) -> bool: return ...})      -> {"eyeLookOutLeft": [...], ..., "eyeBlinkLeft": [...]}, one value a frame
##
## out is a take ({hips, quats, P}, rig metres as in calm.gd and life.gd); places looked at are in the world's metres. "head": neck and head go along (out is changed); without it they stay as they were measured.
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Life := preload("res://addons/godot_clay/motion3/life.gd")
const EYES := Vector3(0, 0.089, 0.098)      # rig m from the head's joint to the point between the eyes, as in perform.gd
const APART := 0.033                        # rig m from there to each eye
const TURN := {"In": 32.0, "Out": 36.0, "Up": 24.0, "Down": 30.0}      # deg that a channel of 1 turns the ball
const FAR := {"side": 33.0, "up": 21.0, "down": 27.0}      # deg an eye goes at most
const REST := {"face": [0.40, 1.40], "thing": [0.60, 2.20], "way": [0.70, 2.40]}      # s on one spot
const SPOTS := [Vector2(0.032, 0.0), Vector2(-0.032, 0.0), Vector2(0.0, -0.070)]      # m on a face, from between the eyes: the eyes, the mouth
const EVERY := [2.4, 5.6]                   # s between two blinks
const CLOSE := [0.45, 0.95, 1.0, 0.70, 0.36, 0.12]      # a blink at 24 pictures a second
const EASY := 9.0                           # deg to the side that the eyes do alone; beyond it the head helps
const TWIST := 62.0                         # deg the head stands turned against the chest at most ...
const HELPS := 42.0                         # ... beyond this the chest turns with it ...
const CHEST := 14.0                         # ... by at most so much
const BEHIND := [100.0, 165.0]              # deg from the chest's way: nobody looks for what lies there with the head alone
const LETS := 3.5                           # frames, soft: how quickly he lets go of it
const NEAR := 14.0                          # deg: a measured look this close to somebody's face is meant for it
const SIDE := 1.5                           # to the side a reader is surer than up and down: a degree there counts more
const LENS := 5.0                           # ... and this close to the camera for the camera: few people in a film look there
const STAY := 0.35                          # s: whoever is looked at for a shorter time was only passed over
const HOLD := 7.0                           # deg a measured look has to go before it is a new one

var sk: Sk; var s: float; var fps := 24.0; var seed_ := 0

func _init(skeleton: Sk, scale: float, p_seed: int, p_fps := 24.0) -> void:
	sk = skeleton; s = scale; seed_ = p_seed; fps = p_fps

## From frame f on the eyes are on `at`: a place, or a function of the frame that gives it. kind: "face" (its middle between the eyes), "thing", or "way" (only a direction, somewhere out there).
static func look(f: int, at: Variant, kind := "thing") -> Dictionary:
	return {"f": f, "at": at, "kind": kind}

func run(out: Dictionary, n: int, looks: Array, o := {}) -> Dictionary:
	var face := {}
	for side: String in ["Left", "Right"]:
		for way: String in TURN:
			face["eyeLook" + way + side] = _zeros(n)
		face["eyeBlink" + side] = _zeros(n)
	if looks.is_empty() or n < 1: return face
	looks = looks.duplicate(); looks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.f < b.f)
	var rng := RandomNumberGenerator.new(); rng.seed = seed_
	var S := _states(out, n)
	if o.get("head", false):
		_heads(S, looks, n); _write(out, S)
	var spots := _spots(looks, n, o.get("speaks", Callable()), rng); var jumps := []
	var k := 0; var from := Vector3.ZERO; var long := 1.0          # the jump: the direction it leaves, and its length in frames
	for f in n:
		var mid := _between(S[f]); var fresh := false
		while k < spots.size() - 1 and spots[k + 1].f <= f:
			k += 1; fresh = true
		var to := (_place(spots[k], f, mid) - mid).normalized()
		if fresh:
			from = (_place(spots[k - 1], f, mid) - mid).normalized(); var deg := rad_to_deg(from.angle_to(to)); long = (0.021 + 0.0022 * deg) * fps
			jumps.append([f, deg, spots[k].first])
		if k > 0:
			var u := clampf((f + 1 - int(spots[k].f)) / maxf(long, 0.001), 0.0, 1.0)
			if u < 1.0: to = from.slerp(to, smoothstep(0.0, 1.0, u))
		var far := (_place(spots[k], f, mid) - mid).length(); _aim(S[f], mid + to * far, face, f)
	if o.get("blinks", true): _blinks(face, jumps, n, rng)
	return face

## The channels of both eyes for a take's frame f with the eyes on `to` (world m).
func _aim(st: Sk.State, to: Vector3, face: Dictionary, f: int) -> void:
	var R := _head(st); var P: Vector3 = st.P[sk.index.Head]
	for side: String in ["Left", "Right"]:
		var x := 1.0 if side == "Left" else -1.0; var d := R.transposed() * (to - (P + R * (EYES + Vector3(APART * x, 0, 0))) * s)
		var wide := rad_to_deg(atan2(d.x, d.z)); var yaw := _bound(wide, FAR.side, FAR.side) * (1.0 - smoothstep(100.0, 160.0, absf(wide))); var up := _bound(rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length())), FAR.up, FAR.down)
		var out := yaw * x          # away from the nose
		face[("eyeLookOut" if out > 0.0 else "eyeLookIn") + side][f] = absf(out) / (TURN.Out if out > 0.0 else TURN.In)
		face[("eyeLookUp" if up > 0.0 else "eyeLookDown") + side][f] = absf(up) / (TURN.Up if up > 0.0 else TURN.Down)

## The way each eye looks with these channels in frame f, world: [left place, left direction, right place, right direction].
func rays(out: Dictionary, f: int, face: Dictionary) -> Array:
	var st := _state(out, f); var R := _head(st); var P: Vector3 = st.P[sk.index.Head]; var back := []
	for side: String in ["Left", "Right"]:
		var x := 1.0 if side == "Left" else -1.0; var yaw: float = (face["eyeLookOut" + side][f] * TURN.Out - face["eyeLookIn" + side][f] * TURN.In) * x; var up: float = face["eyeLookUp" + side][f] * TURN.Up - face["eyeLookDown" + side][f] * TURN.Down
		back.append((P + R * (EYES + Vector3(APART * x, 0, 0))) * s); back.append(R * _toward(yaw, up))
	return back

## Whom somebody captured looks at. eyes: {channel: [value or null a frame]} as a reader of pictures gives them, which tremble and are off by some degrees; others: {name: PackedVector3Array}, the points between
## the eyes of everybody else (world m, one a frame; Vector3.INF where nobody knows). A look that stays near a face is meant for that face; any other one rests on a direction until it clearly goes elsewhere.
## rest: what the reader gives for this person's eyes when they look straight ahead, deg (rest_for). lens: where the camera is; who looks right at it for a while means it.
func read(out: Dictionary, n: int, eyes: Dictionary, others: Dictionary, rest := Vector2.ZERO, lens := PackedVector3Array()) -> Array:
	var ways := []; var mids := PackedVector3Array(); var heads := []
	for f in n:
		var st := _state(out, f); var R := _head(st); heads.append(R); mids.append(_between(st)); var v: Variant = _angles(eyes, f)          # both eyes go together
		ways.append(null if v == null else R * _toward(v.x - rest.x, v.y - rest.y))
	ways = _steady(ways)
	var who := []; var now := ""
	for f in n:
		var best := NEAR; var name := ""
		if ways[f] != null:
			for id: String in others:
				var at: Vector3 = others[id][f]; if not at.is_finite(): continue
				var d := _off(heads[f], ways[f], 0.0) - _off(heads[f], at - mids[f], 0.0); var off := Vector2(d.x * SIDE, d.y).length() - (5.0 if id == now else 0.0)
				if off < best: best = off; name = id
			if f < lens.size() and lens[f].is_finite():
				var off := rad_to_deg((ways[f] as Vector3).angle_to(lens[f] - mids[f]))
				if off < LENS + (3.0 if now == "the lens" else 0.0) and off < best - (0.0 if now == "the lens" else 4.0): name = "the lens"          # in doubt it is the face beside the camera
		now = name; who.append(name)
	who = _kept(who, maxi(2, roundi(STAY * fps)))
	var looks := []; var f := 0
	while f < n:
		var g := f
		while g < n and who[g] == who[f]: g += 1
		if who[f] == "the lens": looks.append(look(f, func(i: int) -> Vector3: return lens[clampi(i, 0, lens.size() - 1)], "thing")); looks[-1].who = who[f]
		elif who[f] != "":
			var at: PackedVector3Array = others[who[f]]; looks.append(look(f, func(i: int) -> Vector3: return at[clampi(i, 0, at.size() - 1)], "face")); looks[-1].who = who[f]
		else: looks.append_array(_ways(ways, mids, f, g))
		f = g
	return looks

## How far off a reader of pictures is with this person's eyes, deg (+ left, up): what it gives when they look straight ahead. It differs by ten degrees and more from face to face and from view to view, and nothing in
## the picture says it outright. The middle of what was read is no measure: who holds the chin high and looks down at somebody has the eyes low all the time. So it is weighed: most readings are a few degrees
## too low; most looks go about level; and looks meet something: another's face, the lens. lens: where the camera is in each frame (world m), may be left out.
func rest_for(out: Dictionary, n: int, eyes: Dictionary, others: Dictionary, lens := PackedVector3Array()) -> Vector2:
	var side := []; var up := []; var level := []; var aims := []
	for f in range(0, n, 2):
		var a: Variant = _angles(eyes, f)
		if a == null: continue
		var st := _state(out, f); var R := _head(st); var mid := _between(st); var here := []
		for id: String in others: var at: Vector3 = others[id][f]; if at.is_finite(): here.append(_off(R, at - mid, 1.0))
		if f < lens.size() and lens[f].is_finite(): here.append(_off(R, lens[f] - mid, 0.35))
		side.append(a.x); up.append(a.y); level.append(a.y + rad_to_deg(asin(clampf(R.z.y, -1.0, 1.0)))); aims.append(here)
	if side.size() < 6: return Vector2.ZERO
	var mx := _median(side); var ml := _median(level); var best := INF; var pick := Vector2.ZERO
	for by in range(-20, 13):
		for bx in range(-8, 9):
			var cost := 0.5 * (pow(bx / 3.0, 2.0) + pow((mx - bx) / 12.0, 2.0) + pow((by + 4.0) / 6.0, 2.0) + pow((ml - by + 3.0) / 9.0, 2.0)); var met := 0.0
			if cost - 4.0 >= best: continue
			for i in aims.size():
				var hit := 0.0
				for q: Vector3 in aims[i]: var d := Vector2(side[i] - bx - q.x, up[i] - by - q.y).length_squared(); if d < 196.0: hit = maxf(hit, q.z * exp(-d / 32.0))
				met += log(1.0 + 7.0 * hit)
			cost -= 4.0 * met / aims.size() / log(8.0)
			if cost < best: best = cost; pick = Vector2(bx, by)
	return pick
## A direction in the head's frame as the reader's two angles, and what it counts as a thing to look at.
static func _off(R: Basis, to: Vector3, counts: float) -> Vector3: var v := (R.transposed() * to).normalized(); return Vector3(rad_to_deg(atan2(v.x, v.z)), rad_to_deg(asin(clampf(v.y, -1.0, 1.0))), counts)
static func _median(v: Array) -> float: var x := v.duplicate(); x.sort(); return (x[(x.size() - 1) / 2] + x[x.size() / 2]) * 0.5
## What was read of both eyes in frame f, deg (+ left, up); null when a part is missing. What is missing of one eye is taken from the other.
static func _angles(eyes: Dictionary, f: int) -> Variant:
	var v := {}
	for way: String in TURN:
		for x: float in [1.0, -1.0]:
			var a: Array = eyes.get("eyeLook" + way + ("Left" if x > 0.0 else "Right"), []); if f >= a.size() or a[f] == null: continue
			var to: String = way if way in ["Up", "Down"] else "left" if (way == "Out") == (x > 0.0) else "right"
			if not v.has(to): v[to] = []
			v[to].append(float(a[f]) * TURN[way])
	return null if v.size() < 4 else Vector2(_mean(v.left) - _mean(v.right), _mean(v.Up) - _mean(v.Down))

## Measured directions without anybody there, frames a to b: rests between jumps.
func _ways(ways: Array, mids: PackedVector3Array, a: int, b: int) -> Array:
	var looks := []; var from := a; var on: Variant = null; var away := 0; var least := maxi(2, roundi(0.12 * fps))
	for f in range(a, b + 1):
		if f < b and ways[f] == null: continue
		var goes: bool = f < b and on != null and rad_to_deg((on as Vector3).angle_to(ways[f])) > HOLD; away = away + 1 if goes else 0
		if f < b and on == null: on = _middle_way(ways, f, mini(b, f + 6))
		if f == b or away >= least:
			var end := f if f == b else f - away + 1; var way: Variant = _middle_way(ways, from, end)
			if way != null and end > from: var d: Vector3 = way; looks.append(look(from, func(i: int) -> Vector3: return mids[clampi(i, 0, mids.size() - 1)] + d * 3.0, "way"))
			if f < b: from = end; on = _middle_way(ways, end, mini(b, end + 6)); away = 0
	return looks

## What each look is made of: spots on it, and now and then a look aside.
func _spots(looks: Array, n: int, speaks: Callable, rng: RandomNumberGenerator) -> Array:
	var spots := []
	for i in looks.size():
		var l: Dictionary = looks[i]; var end: int = looks[i + 1].f if i + 1 < looks.size() else n; var f: int = l.f; var first := true; var last := -1; var rest: Array = REST[l.kind]
		while f < end:
			var spot := {"f": f, "at": l.at, "off": Vector2.ZERO, "aside": Vector2.ZERO, "first": first}; var long := rng.randf_range(rest[0], rest[1]); var pick := rng.randf(); var away := rng.randf(); var side := 1.0 if rng.randf() < 0.5 else -1.0; var wide := rng.randf_range(9.0, 16.0); var low := rng.randf_range(-7.0, 3.0); var talks: bool = speaks.is_valid() and speaks.call(f)
			if l.kind == "face":
				var on := 0 if pick < 0.42 else 1 if pick < 0.84 else 2
				if on == last: on = (on + 1) % 2
				spot.off = SPOTS[on]; last = on
				if not first and away < (0.34 if talks else 0.10): spot.aside = Vector2(side * wide, low); long = rng.randf_range(0.35, 0.90); last = -1
			else: spot.aside = Vector2(side * wide * 0.09, low * 0.12)          # a thing is looked over, not stared at
			spots.append(spot); f += maxi(3, roundi(long * fps)); first = false
			if end - f < roundi(0.25 * fps): break
	return spots

## Where a spot is in frame f, seen from mid.
func _place(spot: Dictionary, f: int, mid: Vector3) -> Vector3:
	var at: Vector3 = spot.at.call(f) if spot.at is Callable else spot.at; var d := at - mid; var fwd := d.normalized(); var side := Vector3.UP.cross(fwd)
	if side.length() < 0.01: return at
	side = side.normalized(); var up := fwd.cross(side); var far := d.length(); var off: Vector2 = spot.off; var aside: Vector2 = spot.aside
	return at + side * (off.x + far * tan(deg_to_rad(aside.x))) + up * (off.y + far * tan(deg_to_rad(aside.y)))

## Neck and head go to what is looked at, later and slower than the eyes and not all the way: less up and down than to the side, and less for a glance than for a long look, but always so far that the eyes reach the place.
## What counts to the side is how far the head stands turned against the chest in the end, with what it is turned already: TWIST at most; of more than HELPS the chest takes a part (hands that hold or reach stay where they are), and what
## lies BEHIND somebody - a while as he turns about - is let go, and looked at again as it comes in reach.
func _heads(S: Array[Sk.State], looks: Array, n: int) -> void:
	var J: Dictionary = sk.index; var side := PackedFloat64Array(); var up := PackedFloat64Array(); var own := PackedFloat64Array(); var lost := PackedFloat64Array(); var last := 0.0
	for f in n:
		var st := S[f]; var R := _head(st); var mid := _between(st); var turn := Vector2.ZERO; var h := _heading(R); var c := _heading(st.R[J.Spine2] * sk.rest_world_rot[J.Spine2].transposed()); var stands := wrapf(h - c, -180.0, 180.0); var gone := 0.0
		for i in looks.size():
			var l: Dictionary = looks[i]
			if i > 0 and f <= l.f: break
			var at: Vector3 = l.at.call(f) if l.at is Callable else l.at; var d := R.transposed() * (at - mid); var yaw := rad_to_deg(atan2(d.x, d.z)); var high := rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length()))
			var stay: float = ((looks[i + 1].f if i + 1 < looks.size() else n) - l.f) / fps; var part := lerpf(0.6, 1.0, smoothstep(0.6, 2.4, stay)); var held := smoothstep(0.6, 2.4, stay) if l.kind == "face" else 0.0; var side_ := maxf(maxf(0.0, absf(yaw) - EASY) * 0.85 * part, absf(yaw) - FAR.side + 5.0); var up_ := maxf(maxf(0.0, absf(high) - lerpf(7.0, 2.0, held)) * lerpf(0.55 * part, 0.85, held), absf(high) - (FAR.up if high > 0.0 else FAR.down) + 5.0)
			var past := absf(wrapf(rad_to_deg(atan2(at.x - mid.x, at.z - mid.z)) - c, -180.0, 180.0)); var off := smoothstep(BEHIND[0], BEHIND[1], past); var goal := Vector2(clampf(signf(yaw) * side_, -TWIST - CHEST - stands, TWIST + CHEST - stands) * (1.0 - off), clampf(signf(high) * up_, -32.0, 26.0) * (1.0 - off))
			if i == 0: turn = goal; gone = off; continue
			var long := (0.26 + 0.0065 * (goal - turn).length()) * fps; var u := clampf((f - l.f - 0.05 * fps) / long, 0.0, 1.0); u = u * u * u * (u * (6.0 * u - 15.0) + 10.0); turn = turn.lerp(goal, u); gone = lerpf(gone, off, u)
		side.append(turn.x); up.append(turn.y); own.append(stands); lost.append(gone)
	if Array(lost).max() > 0.0:          # it goes from one shoulder to the other in no jump
		var x := _soft(side, LETS); var y := _soft(up, LETS); var near := PackedFloat64Array()
		for f in n: near.append(1.0 if Array(lost.slice(maxi(0, f - 8), f + 9)).max() > 0.0 else 0.0)
		near = _soft(near, 3.0); for f in n: side[f] = lerpf(side[f], x[f], near[f]); up[f] = lerpf(up[f], y[f], near[f])
	for f in n:
		var st := S[f]; var all := own[f] + side[f]; var chest := signf(all) * minf(CHEST, maxf(0.0, absf(all) - HELPS) * 0.6); var most := all - chest; most = signf(most) * (absf(most) if absf(most) < TWIST - 12.0 else TWIST - 12.0 * exp(-(absf(most) - TWIST + 12.0) / 12.0)); var turn := Vector2(most - own[f], up[f])
		if absf(chest) > 0.01: _twist(st, chest)
		if turn.length() < 0.01 and absf(chest) <= 0.01: continue
		var R := _head(st)
		for part: Array in [["Neck", 0.42], ["Head", 0.58]]:
			var axis := R.x; axis.y = 0.0; var A := Basis(axis.normalized(), -deg_to_rad(turn.y * part[1])); A = Basis(Vector3.UP, deg_to_rad(turn.x * part[1])) * A; sk.rotate_subtree(st, J[part[0]], st.P[J[part[0]]], A)

## The spine turns by deg from the hips up. A free arm goes along; a hand that is not beside the body - it holds, reaches, shows something - stays where it is.
func _twist(st: Sk.State, deg: float) -> void:
	var J: Dictionary = sk.index; var held := {}
	for k: String in ["Left", "Right"]: var h: int = J[k + "Hand"]; held[k] = [st.P[h], st.R[h], smoothstep(34.0, 50.0, rad_to_deg((st.P[h] - st.P[J[k + "Arm"]]).angle_to(Vector3.DOWN)))]
	for b: Array in [["Spine", 0.25], ["Spine1", 0.35], ["Spine2", 0.40]]: sk.rotate_subtree(st, J[b[0]], st.P[J[b[0]]], Basis(Vector3.UP, deg_to_rad(deg * b[1])))
	for k: String in held:
		var w: float = held[k][2]; if w <= 0.0: continue
		var h: int = J[k + "Hand"]; Life.reach(sk, st, J[k + "Arm"], J[k + "ForeArm"], h, st.P[h].lerp(held[k][0], w), Basis(st.R[h].get_rotation_quaternion().slerp((held[k][1] as Basis).get_rotation_quaternion(), w)))
static func _heading(R: Basis) -> float: return rad_to_deg(atan2(R.z.x, R.z.z))
static func _soft(v: PackedFloat64Array, wide: float) -> PackedFloat64Array:
	var out := PackedFloat64Array(); var r := ceili(wide * 2.5)
	for i in v.size():
		var a := 0.0; var b := 0.0
		for q in range(maxi(0, i - r), mini(v.size(), i + r + 1)): var k := exp(-0.5 * ((q - i) / wide) ** 2); a += v[q] * k; b += k
		out.append(a / b)
	return out

## Blinks: with a large shift often one that starts with it, else every few seconds.
func _blinks(face: Dictionary, jumps: Array, n: int, rng: RandomNumberGenerator) -> void:
	var at := []; var last := -roundi(rng.randf_range(0.3, 3.0) * fps); var next := last + roundi(rng.randf_range(EVERY[0], EVERY[1]) * fps); var j := 0
	for f in n:
		var with := false
		while j < jumps.size() and jumps[j][0] <= f:
			var chance := rng.randf(); with = with or chance < clampf((jumps[j][1] - 12.0) / 30.0, 0.0, 0.9); j += 1
		if (with and f - last > 0.5 * fps) or f >= next:
			at.append(f); last = f; next = f + roundi((rng.randf_range(EVERY[0], EVERY[1]) if rng.randf() > 0.12 else 0.4) * fps)
	for b: int in at:
		for f in range(b, mini(n, b + ceili(CLOSE.size() * fps / 24.0))):
			var x := (f - b) * 24.0 / fps; var i := mini(int(x), CLOSE.size() - 1); var v := lerpf(CLOSE[i], CLOSE[i + 1] if i + 1 < CLOSE.size() else 0.0, x - i)
			for side: String in ["Left", "Right"]: face["eyeBlink" + side][f] = maxf(face["eyeBlink" + side][f], v)

func _head(st: Sk.State) -> Basis: return (st.R[sk.index.Head] * sk.rest_world_rot[sk.index.Head].transposed()).orthonormalized()
func _between(st: Sk.State) -> Vector3: return (st.P[sk.index.Head] + _head(st) * EYES) * s
func _state(out: Dictionary, f: int) -> Sk.State:
	var nj := sk.names.size(); var l: Array[Quaternion] = []
	for j in nj:
		var o := (f * nj + j) * 4; l.append(Quaternion(out.quats[o], out.quats[o + 1], out.quats[o + 2], out.quats[o + 3]).normalized())
	return sk.fk(l, out.hips[f])
func _states(out: Dictionary, n: int) -> Array[Sk.State]:
	var S: Array[Sk.State] = []
	for f in n: S.append(_state(out, f))
	return S
func _write(out: Dictionary, S: Array[Sk.State]) -> void:
	var P := PackedVector3Array(); var quats := PackedFloat32Array(); var root := PackedVector3Array()
	for st: Sk.State in S:
		var l := sk.to_local(st); root.append(l.hips); P.append_array(st.P)
		for q: Quaternion in l.quats: quats.append_array([q.x, q.y, q.z, q.w])
	out.P = P; out.quats = quats; out.hips = root

## Up to four fifths of the most it goes an eye goes all the way, then ever less.
static func _bound(deg: float, plus: float, minus: float) -> float:
	var most := plus if deg > 0.0 else minus; var x := absf(deg); var free := most * 0.8
	return deg if x <= free else signf(deg) * (free + (most - free) * (1.0 - exp(-(x - free) / (most - free))))
static func _toward(yaw: float, up: float) -> Vector3:
	var a := deg_to_rad(yaw); var b := deg_to_rad(up); return Vector3(sin(a) * cos(b), sin(b), cos(a) * cos(b))
static func _zeros(n: int) -> Array:
	var v := []; v.resize(n); v.fill(0.0); return v
static func _mean(v: Array) -> float:
	var t := 0.0
	for x: float in v: t += x
	return t / maxi(1, v.size())

## The middle of the directions a .. b, null when none is known.
static func _middle_way(ways: Array, a: int, b: int) -> Variant:
	var t := Vector3.ZERO
	for f in range(a, b): if ways[f] != null: t += ways[f]
	return null if t.length() < 0.001 else t.normalized()

## Each direction becomes the one of the five about it that lies nearest to all of them: a jump stays a jump, a single wrong reading goes.
static func _steady(ways: Array) -> Array:
	var out := []
	for f in ways.size():
		var about := []
		for i in range(maxi(0, f - 3), mini(ways.size(), f + 4)): if ways[i] != null: about.append(ways[i])
		if ways[f] == null or about.size() < 3: out.append(ways[f]); continue
		var best: Vector3 = ways[f]; var least := INF
		for a: Vector3 in about:
			var sum := 0.0
			for b: Vector3 in about: sum += a.angle_to(b)
			if sum < least: least = sum; best = a
		out.append(best)
	return out

## Runs of names shorter than `least` frames go to the run before them (the first one to the one after it).
static func _kept(who: Array, least: int) -> Array:
	var runs := []
	for f in who.size():
		if runs.size() and runs[-1][0] == who[f]: runs[-1][1] += 1
		else: runs.append([who[f], 1])
	var out := []; var i := 0
	while i < runs.size():
		if runs[i][1] >= least or runs.size() == 1: i += 1; continue
		var to := i - 1 if i > 0 else 1; runs[to][1] += runs[i][1]; runs.remove_at(i)
		if to > i: to -= 1
		if to + 1 < runs.size() and runs[to][0] == runs[to + 1][0]: runs[to][1] += runs[to + 1][1]; runs.remove_at(to + 1)
		i = maxi(0, to)
	for r: Array in runs: for k in int(r[1]): out.append(r[0])
	return out
