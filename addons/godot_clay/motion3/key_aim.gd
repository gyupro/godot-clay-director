extends RefCounted
## Aim keys: a held-object key may give the world direction its +Y points (aim, roll?, lean?) in place of a quaternion.
## Ported from CozyClay 3.3.10 src/motion3/key-aim.js (AGPL-3.0-or-later). Rotations here are [x, y, z, w] in 64 bits: the search for the
## easiest roll ends on steps of 0.05 degree, and which one it takes hangs on costs that differ by a millionth.

const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Q := preload("res://addons/godot_clay/motion3/compiler/quat.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const ROLLS := 24
const STEP := 360.0 / ROLLS
const TURN := 0.2
const GOLDEN := 12
const AZIMUTHS := 8

static func quat(a: Array) -> Quaternion: return Q.qnorm(Quaternion(a[0], a[1], a[2], a[3]))
static func _turn(a: Array, b: Array) -> float: return 2.0 * acos(minf(1.0, absf(V.qdot(a, b))))

## Where a leaning key puts the object: it pivots about its top, so a cup's rim stays at the lips and its foot swings.
static func lean_pos(key: Dictionary, q: Array, top: float) -> Array:
	return V.add(key.pos, V.scale(V.sub(V.norm(key.aim), V.up_of(q)), top)) if key.get("lean") and key.lean > 0 and key.get("aim") and top > 0 else key.pos

static func _leaned_aims(d: Array, lean: float) -> Array:
	var side := V.norm(V.cross(d, [0.0, 1.0, 0.0] if absf(d[1]) < 0.9 else [1.0, 0.0, 0.0])); var up := V.cross(d, side); var out := [d]
	for deg: float in [lean / 2.0, lean]: for j in AZIMUTHS:
		var a := TAU * j / AZIMUTHS; var t := deg_to_rad(minf(deg, 45.0)); out.append(V.norm(V.add(V.scale(d, cos(t)), V.scale(V.add(V.scale(side, cos(a)), V.scale(up, sin(a))), sin(t)))))
	return out

## The turn onto `aim` the shortest way from `from`, then r degrees about it.
class Aimed extends RefCounted:
	var d: Array; var q0: Array
	func _init(from: Quaternion, aim: Array) -> void: var q := V.qnorm(V.quat(from)); d = aim; q0 = V.qmul(V.arc_quat(V.norm(V.up_of(q)), aim), q)
	func at(r: float) -> Array: return V.qmul(V.axis_quat(d, r), q0)

## The pick per key: candidates' own cost plus a TURN price on the squared turn between neighbours, cheapest path.
static func _chain(cands: Array) -> PackedInt32Array:
	var totals := PackedFloat64Array(cands[0].map(func(c: Dictionary) -> float: return c.cost)); var back := []
	for i in range(1, cands.size()):
		var next := PackedFloat64Array(); var from := PackedInt32Array()
		for c: Dictionary in cands[i]:
			var best := INF; var pick := -1
			for j in cands[i - 1].size():
				var a := _turn(cands[i - 1][j].q, c.q); var x := totals[j] + TURN * a * a
				if x < best: best = x; pick = j
			next.append(best + c.cost); from.append(pick)
		back.append(from); totals = next
	var k := 0
	for j in totals.size(): if totals[j] < totals[k]: k = j
	var picks := PackedInt32Array(); picks.resize(cands.size())
	for i in range(cands.size() - 1, -1, -1):
		picks[i] = k
		if i: k = back[i - 1][k]
	return picks

static func golden(f: Callable, lo: float, hi: float) -> float:
	var g := (sqrt(5.0) - 1.0) / 2.0; var a := lo; var b := hi; var c := b - g * (b - a); var d := a + g * (b - a); var fc: float = f.call(c); var fd: float = f.call(d)
	for i in GOLDEN:
		if fc < fd: b = d; d = c; fd = fc; c = b - g * (b - a); fc = f.call(c)
		else: a = c; c = d; fc = fd; d = a + g * (b - a); fd = f.call(d)
	return (a + b) / 2.0

## The rotation [x, y, z, w] of each key (sorted by f): its own, or an aim key's resolved. plain(i) is the plain carry's turn at key i;
## strain(i, q), when given, the arm's cost of holding key i so, which picks the roll of aim keys without one.
static func key_rots(keys: Array, plain: Callable, strain := Callable()) -> Array:
	var at := []; var cands := []; var priced := strain.is_valid()
	for i in keys.size():
		var k: Dictionary = keys[i]; var a := {"fixed": null, "rolled": null}
		if not k.has("aim"): a.fixed = V.qnorm(k.rot); cands.append([{"q": a.fixed, "cost": 0.0}]); at.append(a); continue
		var from: Quaternion = plain.call(i); var aim := V.norm(k.aim); var list := []
		if k.get("lean") and k.lean > 0 and priced:
			var rolls := [float(k.roll)] if k.has("roll") else range(ROLLS).map(func(j: int) -> float: return j * STEP - 180.0)
			for d: Array in _leaned_aims(aim, k.lean):
				var turned := Aimed.new(from, d)
				for r: float in rolls: var q := turned.at(r); list.append({"q": q, "cost": strain.call(i, q), "r": r, "rolled": turned})
			a.leans = k.has("roll")
		elif k.has("roll") or not priced:
			a.fixed = Aimed.new(from, aim).at(k.get("roll", 0.0)); list.append({"q": a.fixed, "cost": 0.0})
		else:
			a.rolled = Aimed.new(from, aim)
			for j in ROLLS: var r := j * STEP - 180.0; var q: Array = a.rolled.at(r); list.append({"q": q, "cost": strain.call(i, q), "r": r})
		cands.append(list); at.append(a)
	var picks := _chain(cands); var chosen := []; var rots := []; var prev: Variant = null
	for i in keys.size(): chosen.append(cands[i][picks[i]])
	# a leaning key keeps the direction it picked; its roll is refined like any other unless given
	for i in keys.size(): if at[i].has("leans"): at[i] = {"fixed": chosen[i].q, "rolled": null} if at[i].leans else {"fixed": null, "rolled": chosen[i].rolled}
	for i in keys.size():
		if not keys[i].has("aim"): rots.append(keys[i].rot); prev = at[i].fixed; continue
		var q: Array
		if at[i].fixed != null: q = at[i].fixed
		else:
			var near := []
			if i > 0: near.append(chosen[i - 1].q)
			if i + 1 < keys.size(): near.append(chosen[i + 1].q)
			var cost := func(r: float) -> float:
				var qr: Array = at[i].rolled.at(r); var sum: float = strain.call(i, qr)
				for n: Array in near: var a := _turn(n, qr); sum += TURN * a * a
				return sum
			q = at[i].rolled.at(golden(cost, chosen[i].r - STEP / 2.0, chosen[i].r + STEP / 2.0))
		var rot := q.map(func(v: float) -> float: return JS.round_to(v, 5))
		if prev != null and V.qdot(rot, prev) < 0: rot = rot.map(func(v: float) -> float: return -v)
		rots.append(rot); prev = V.qnorm(rot)
	return rots
