extends RefCounted
## Overlap: a change breaks along the body's chains one link after another, one side trails the other, the distal swing settles.
## Ported from CozyClay 3.3.10 src/motion3/compiler/overlap.js (AGPL-3.0-or-later).
## A key point is {f: float, value, step, src}; a gap is a PackedFloat64Array per frame, empty for none.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const LINK := {"spine": 1.0, "chest": 2.5, "head": 3.5, "aswing": 3.0, "abend": 5.0, "wrist": 9.5, "hand": 0.0}
const CONTACT := 6.0
const SNAP := 6.0
const FULL := 24.0
const SIDE := [1.5, 3.0]
const OVERLAP_SLOPE := 0.5
const MOVE_SLOPE := 0.2
const TRAIL_SLOPE := 0.15
const SETTLE := {"frames": 8.0, "min": 6.0, "frac": 0.08, "max": 3.0}
static var _own_re := RegEx.create_from_string("^use\\[\\d+\\] (?!standIdle$)|\\bwalk(To)? (start|step \\d+|end)$")
static var _own: Dictionary = {}
static var _lock := Mutex.new()

## A skill times its own motion; standIdle only sets the pose the agent's keys start from.
static func own_timing(p: Variant) -> bool:
	if p == null or p.src == null: return false
	_lock.lock()
	if not _own.has(p.src): _own[p.src] = _own_re.search(p.src) != null
	var is_own: bool = _own[p.src]; _lock.unlock()
	return is_own

static func _link_of(ch: String) -> String:
	var i := ch.rfind("_"); var stem := ch.left(i); var end := ch.substr(i + 1)
	if stem in ["spine", "chest", "head"]: return stem if end in ["yaw", "pitch", "roll"] else ""
	if end != "l" and end != "r": return ""
	if stem in ["aswing", "abend"]: return stem
	return "wrist" if stem in ["wflex", "wtwist"] else "hand" if stem in ["hand", "armw", "elbow"] else ""

static func _unit(text: String) -> float: return JS.mix(JS.fnv(text)) * 2.0 - 1.0

## A delay a key at a time, eased between keys.
class Delay extends RefCounted:
	var x: PackedFloat64Array; var lam: PackedFloat64Array; var most: float
	func at(q: float) -> float:
		var n := x.size()
		if q <= x[0]: return lam[0]
		if q >= x[n - 1]: return lam[n - 1]
		var i := 0
		while q > x[i + 1]: i += 1
		return lam[i] + ((lam[i + 1] - lam[i]) * (q - x[i])) / (x[i + 1] - x[i])

static func _curve(x: PackedFloat64Array, lam: PackedFloat64Array, slope: PackedFloat64Array) -> Delay:
	var n := x.size(); var most := 0.0
	for i in range(1, n): lam[i] = minf(lam[i], lam[i - 1] + slope[i - 1])
	for i in range(n - 2, -1, -1): lam[i] = minf(lam[i], lam[i + 1] + slope[i])
	for v in lam: most = maxf(most, v)
	if not most > 0: return null
	var d := Delay.new(); d.x = x; d.lam = lam; d.most = most
	return d

## True when key i or a neighbour sits next to a frame the gap holds.
static func _near(gap: PackedFloat64Array, x: PackedFloat64Array, i: int) -> bool:
	if gap.is_empty(): return false
	for j in [i - 1, i, i + 1]:
		if j >= 0 and j < x.size() and x[j] == floor(x[j]) and x[j] >= 0 and x[j] < gap.size() and gap[int(x[j])] < 2: return true
	return false

static func _pt(pts: Array, i: int) -> Variant: return pts[i] if i < pts.size() else null

## The delay (frames) of a link, on top of its side's trail, or null.
static func overlap_delay(ch: String, pts: Array, amount: float, gap: PackedFloat64Array) -> Delay:
	var link := _link_of(ch); var n := pts.size()
	if link == "" or LINK[link] == 0.0 or not amount > 0 or n < 2: return null
	var x := PackedFloat64Array(); var lam := PackedFloat64Array(); var slope := PackedFloat64Array()
	for p: Dictionary in pts: x.append(p.f)
	for i in n:
		lam.append(0.0 if own_timing(pts[i]) or own_timing(_pt(pts, i + 1)) or _near(gap, x, i) else LINK[link] * minf(1.0, (x[i + 1] - x[i] if i < n - 1 else FULL) / FULL) * amount)
		if i < n - 1: slope.append((OVERLAP_SLOPE if pts[i].value == pts[i + 1].value else MOVE_SLOPE) * (x[i + 1] - x[i]))
	return _curve(x, lam, slope)

## One side's trail. channels: [{list, weight}], each of the arm's channels' keys, weight true for its IK weight.
static func side_trail(channels: Array, side: String, amount: float, seed: String, gap: PackedFloat64Array) -> Delay:
	var by_frame := {}; var moves := []
	for c: Dictionary in channels:
		var list: Array = c.list
		for p: Dictionary in list: if not by_frame.has(p.f) or own_timing(p): by_frame[p.f] = p
		for i in range(1, list.size()): if list[i - 1].value != list[i].value: moves.append([list[i - 1].f, list[i].f, c.weight])
	var frames := JS.sorted_by(by_frame.values(), func(p: Dictionary) -> float: return p.f); var n := frames.size()
	if not amount > 0 or n < 2: return null
	var x := PackedFloat64Array(); var lam := PackedFloat64Array(); var slope := PackedFloat64Array()
	for p: Dictionary in frames: x.append(p.f)
	for i in n:
		var f := x[i]; var v := 0.0
		if not (f == 0 or own_timing(frames[i]) or own_timing(_pt(frames, i + 1)) or _near(gap, x, i)):
			# the original hashes every digit of f; from the frame it was written at, a retime leaves a key's side as it was
			var u := _unit("%s|%s" % [seed, JS.num(JS.round_to(frames[i].at, 2))]); var short := minf(x[i + 1] - f if i < n - 1 else FULL, f - x[i - 1] if i > 0 else FULL)
			if ("l" if u < 0 else "r") == side and short >= SNAP: v = minf(SIDE[0] + (SIDE[1] - SIDE[0]) * absf(u), short / 3.0) * minf(1.0, amount)
		lam.append(v)
		if i == n - 1: break
		# free while the whole arm holds, slow across a move, never across a change of the IK weight
		var k := OVERLAP_SLOPE
		for m: Array in moves: if m[0] < x[i + 1] and m[1] > f: k = 0.0 if m[2] else minf(k, TRAIL_SLOPE)
		slope.append(k * (x[i + 1] - f))
	return _curve(x, lam, slope)

## The distal swing's follow-through: bumps [start, length, size] added by curve time where a move stops.
static func settle_bumps(ch: String, pts: Array, y: PackedFloat64Array, amount: float, end: int, clear: Callable) -> Array:
	var bumps := []; var stem := ch.left(-2)
	if not (stem in ["aswing", "abend", "wflex"] and ch.right(2) in ["_l", "_r"]) or not amount > 0: return bumps
	for i in range(1, pts.size()):
		var d := y[i] - y[i - 1]; var x: float = pts[i].f; var last := i == pts.size() - 1
		if absf(d) < 1 or own_timing(pts[i]) or own_timing(pts[i - 1]) or (not last and y[i + 1] != y[i]): continue
		var s := minf(minf(SETTLE.frames, 0.5 * (x - pts[i - 1].f)), INF if last else 0.5 * (pts[i + 1].f - x))
		var a := signf(d) * minf(SETTLE.max * (s / SETTLE.frames) * (s / SETTLE.frames), SETTLE.frac * absf(d)) * minf(1.0, amount)
		if stem == "abend" and y[i] + a < 0: a = minf(0.0, -y[i])
		if s >= SETTLE.min and absf(a) > 1e-3 and x + 0.75 * s <= end and clear.call(x - s / 4.0, x + 0.75 * s): bumps.append([x - s / 4.0, s, a])
	return bumps

static func bump_at(bumps: Array, t: float) -> float:
	var v := 0.0
	for b: Array in bumps:
		var u: float = (t - b[0]) / b[1]
		if u > 0 and u < 1: var h := u * (1.0 - u); v += b[2] * (64.0 * h * h * h)
	return v

## Per frame, how many frames away the nearest frame is on which any of these weights is on (INF: none).
static func ik_gap(weights: Array, n: int) -> PackedFloat64Array:
	var gap := PackedFloat64Array(); gap.resize(n); var last := -INF
	for f in n:
		for w: PackedFloat64Array in weights: if w[f] > 1e-3: last = f; break
		gap[f] = f - last
	var next := INF
	for f in range(n - 1, -1, -1):
		if gap[f] == 0: next = f
		gap[f] = minf(gap[f], next - f)
	return gap

## Per side, the frames its hand works on something: a carry, or a near, above or still goal that names a hand. {l, r}: [[a, b]].
static func hand_busy(spec: Dictionary) -> Dictionary:
	var out := {"l": [], "r": []}; var end := JS.round_i(spec.get("frames", 0)); var objects: Dictionary = spec.get("objects", {}); var props: Dictionary = spec.get("props", {})
	for o: Variant in objects.values():
		if not o is Dictionary or not JS.is_num(o.get("grab")): continue
		var k: Variant = props.get(o.get("prop"), {}).get("hand")
		if out.has(k): out[k].append([o.grab, o.release if JS.is_num(o.get("release")) else end])
	for g: Variant in spec.get("goals", []):
		if not g is Dictionary or not g.get("at") is Array or g.at.is_empty() or not (g.has("near") or g.has("above") or g.has("still")): continue
		if JSON.stringify(g).to_lower().contains("hand"): for k: String in out: out[k].append([g.at[0], g.at[-1]])
	return out

static func contact_gap(spans: Array, weights: Array, n: int, margin := CONTACT) -> PackedFloat64Array:
	var busy := PackedFloat64Array(); busy.resize(n)
	for s: Array in spans: for f in range(maxi(0, floori(s[0])), mini(n - 1, ceili(s[1])) + 1): busy[f] = 1.0
	for w: PackedFloat64Array in weights: for f in n: if w[f] > 1e-3: busy[f] = 1.0
	var gap := ik_gap([busy], n)
	for f in n: gap[f] = maxf(0.0, gap[f] - margin)
	return gap
