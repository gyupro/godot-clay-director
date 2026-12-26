extends RefCounted
## A body over its feet, for steps no walk skill knows: from stone to stone, up a plank, a half turn on the spot. The film says which foot goes where and when; out come the keys of a motion spec:
## feet that roll over ball and heel on ground of any height and slope, hips over the foot that carries, a height the knees asked for can have. motion3 does the rest.
## License: AGPL-3.0-or-later (godot_clay).
##   var s := Steps.new({"frames": 96, "size": 1.0, "yaw": 90, "l": [0, 0.1], "r": [0, -0.1], "ground": func(x, z): return [height, rise along +X in degrees], "knee": [[0, 14], [40, 30]]})
##   s.go("l", 8, 18, [0.6, 0.1]); s.go("r", 19, 28, [0.6, -0.1], {"yaw": 60, "lift": 0.1})
##   spec.keys = s.keys({"spine_pitch": [[0, 6], [20, 12]], "root": ..})        rows [[frame, value], ..] or a Callable(frame), one key a frame
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Channels := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const SIDES := ["l", "r"]
const BONE := {"l": "Left", "r": "Right"}
var sk: Sk
var n := 0
var size := 1.0
var o := {}
var feet := {"l": [], "r": []}          # [{f0, f1, at (ankle on the flat, world), rise, yaw, lift, off, strike, pre, flat}], the first where the foot stands at frame 0
var roots := PackedVector3Array()       # the hips of every frame, once worked out
var turns := PackedFloat64Array()
var lists := PackedFloat64Array()

func _init(opts: Dictionary) -> void:
	o = opts; n = o.frames; size = o.get("size", 1.0); sk = Rigs.skeleton_at("x-bot-tpose", size)
	for k: String in SIDES: feet[k].append(_stand(o[k], o.get("yaw", 0.0)).merged({"f0": -99, "f1": -99, "flat": 0}))
func _rest(j: String) -> Vector3: return sk.rest_world_pos[sk.at(j)]
func ground(x: float, z: float) -> Array: return o.ground.call(x, z) if o.has("ground") else [0.0, 0.0]
## Where the ankle is over a foot that stands flat at a place, and the foot's own pitch there.
func _stand(at: Array, yaw: float) -> Dictionary:
	var g := ground(at[0], at[1]); var a := deg_to_rad(float(g[1])); return {"at": Vector3(at[0] - sin(a) * _rest("LeftFoot").y, g[0] + cos(a) * _rest("LeftFoot").y, at[1]), "rise": -float(g[1]) * sin(deg_to_rad(yaw)), "yaw": yaw}
## A step: the foot leaves the ground at f0 and comes down at f1. w: yaw, lift 0.09 (how high), off 32 (heel up as it leaves), strike 7 (toes up as it lands), pre 5 (frames the heel comes up before), flat 3 (frames until it lies).
func go(side: String, f0: int, f1: int, at: Array, w := {}) -> void: feet[side].append(_stand(at, w.get("yaw", feet[side][-1].yaw)).merged({"f0": f0, "f1": f1, "lift": 0.09 * size, "off": 32.0, "strike": 7.0, "pre": 5, "flat": 3}).merged(w, true))

static func glide(u: float) -> float: u = clampf(u, 0.0, 1.0); return u * u * (3.0 - 2.0 * u)
## Rows [[frame, value], ..] as one smooth line that never passes a value it was given; a Callable is asked, a number stays.
static func line(v: Variant, f: float) -> float:
	if v is Callable: return v.call(f)
	if not v is Array: return float(v)
	if f <= v[0][0]: return v[0][1]
	if f >= v[-1][0]: return v[-1][1]
	var x := PackedFloat64Array(); var y := PackedFloat64Array(); for r: Array in v: x.append(r[0]); y.append(r[1])
	var m := Channels._slopes(x, y); var i := x.bsearch(f, false) - 1; var h := x[i + 1] - x[i]; return Channels._hermite(h, (f - x[i]) / h, y[i], m[i], y[i + 1], m[i + 1])
static func _turned(yaw: float, pitch: float, v: Vector3) -> Vector3: return Basis(Vector3.UP, deg_to_rad(yaw)) * (Basis(Vector3.RIGHT, deg_to_rad(pitch)) * v)
## A standing foot tipped by d degrees over its ball (d > 0) or its heel (d < 0): where the ankle is.
func _tipped(p: Dictionary, d: float) -> Vector3:
	var hl := sk.sole_heel(); var ank := _rest("LeftFoot"); var arm := _rest("LeftToeBase") + Vector3(0, 0, o.get("toe", 0.0) * size) - ank if d > 0.0 else Vector3(0, hl[1] - ank.y, -hl[0]); var on: Vector3 = p.at + _turned(p.yaw, p.rise, arm); return on - _turned(p.yaw, p.rise + d, arm)
## {at: ankle, pitch, yaw, load: 1 it carries .. 0 in the air}
func foot(side: String, f: float) -> Dictionary:
	var list: Array = feet[side]; var i := 0
	while i + 1 < list.size() and f >= list[i + 1].f0 - list[i + 1].pre: i += 1
	var q: Dictionary = list[i]; if i == 0: return {"at": q.at, "pitch": q.rise, "yaw": q.yaw, "load": 1.0}
	var p: Dictionary = list[i - 1]
	if f <= q.f0: var u: float = (f - q.f0 + q.pre) / float(q.pre); var d: float = q.off * pow(u, 1.7); return {"at": _tipped(p, d), "pitch": p.rise + d, "yaw": p.yaw, "load": 1.0 - glide(u)}
	if f < q.f1:
		var u: float = (f - q.f0) / float(q.f1 - q.f0); var a := _tipped(p, q.off); var b := _tipped(q, -q.strike); var s := lerpf(u, glide(u), 0.75); var at := a.lerp(b, s); at.y = lerpf(a.y, b.y, glide(u * 1.05)) + q.lift * pow(sin(PI * pow(u, 0.85)), 1.2)
		return {"at": at, "pitch": lerpf(p.rise + q.off, q.rise - q.strike, glide(u * 1.25)), "yaw": lerpf(p.yaw, q.yaw, glide(u)), "load": 0.0}
	var u: float = (f - q.f1) / maxf(1.0, q.flat); var d: float = -q.strike * (1.0 - glide(u)); return {"at": _tipped(q, d), "pitch": q.rise + d, "yaw": q.yaw, "load": glide((f - q.f1 + 1.0) / (q.flat + 2.0))}

func _over(q: Dictionary) -> Vector3: return q.at + _turned(q.yaw, 0.0, Vector3(0, 0, 0.05 * size))
## The hips of every frame. o: toe (metres past the ball the heel comes up over: 0.07 for feet that are one stiff box), knee (bend of the leg that carries, degrees), sway 0.7 (how far they go over the foot that carries), soft 3 (frames they are smoothed over), ahead, aside (metres along and across the way they face), sink; rows, numbers or Callables.
func work_out() -> void:
	if roots.size(): return
	var raw := []; var a := (_rest("LeftLeg") - _rest("LeftUpLeg")).length(); var b := (_rest("LeftFoot") - _rest("LeftLeg")).length(); var hip := _rest("LeftUpLeg") - _rest("Hips"); var mid := PackedVector3Array(); var soft: float = o.get("soft", 3.0)
	for f in n:
		var l := foot("l", f); var r := foot("r", f); var all: float = maxf(0.05, l.load + r.load); var w: float = r.load / all if l.load + r.load > 0.05 else 0.5; raw.append([l, r])
		var c: Vector3 = _over(l).lerp(_over(r), lerpf(0.5, w, line(o.get("sway", 0.7), f))); mid.append(c); turns.append(lerpf(l.yaw, r.yaw, 0.5))
	mid = smooth(mid, soft); var yaws := smooth_numbers(turns, soft); var high := PackedFloat64Array(); turns = PackedFloat64Array()
	for f in n:
		var l: Dictionary = raw[f][0]; var r: Dictionary = raw[f][1]; var fwd := _turned(yaws[f], 0, Vector3.BACK); var left := _turned(yaws[f], 0, Vector3.RIGHT); var gap: float = (l.at - r.at).dot(fwd)
		mid[f] += fwd * line(o.get("ahead", 0.0), f) + left * line(o.get("aside", 0.0), f)
		turns.append(yaws[f] - clampf(gap / size, -0.6, 0.6) * 12.0); lists.append((l.load - r.load) * 2.2)          # the hips turn with the leg in front and drop a little on the free side
		var knee: float = line(o.get("knee", 14.0), f); var reach := sqrt(a * a + b * b + 2.0 * a * b * cos(deg_to_rad(knee))); var top := 99.0
		for k in 2: var q: Dictionary = raw[f][k]; var h: Vector3 = mid[f] + left * hip.x * (1.0 if k == 0 else -1.0); var out := Vector2(h.x - q.at.x, h.z - q.at.z).length(); top = minf(top, q.at.y + sqrt(maxf(0.01, reach * reach - out * out)) - hip.y + (1.0 - q.load) * 0.35 * size)
		high.append(top - line(o.get("sink", 0.0), f))
	high = smooth_numbers(high, o.get("soft_y", soft)); lists = smooth_numbers(lists, 2.0); turns = smooth_numbers(turns, 1.5)
	for f in n: roots.append(Vector3(mid[f].x, high[f], mid[f].z))
static func smooth_numbers(v: PackedFloat64Array, s: float) -> PackedFloat64Array:
	var out := PackedFloat64Array(); var k := ceili(s * 2.5)
	for f in v.size():
		var sum := 0.0; var all := 0.0
		for i in range(-k, k + 1): var w := exp(-i * i / (2.0 * s * s)); sum += v[clampi(f + i, 0, v.size() - 1)] * w; all += w
		out.append(sum / all)
	return out
static func smooth(v: PackedVector3Array, s: float) -> PackedVector3Array:
	var c := [PackedFloat64Array(), PackedFloat64Array(), PackedFloat64Array()]; for p in v: for i in 3: c[i].append(p[i])
	c = c.map(func(x: PackedFloat64Array) -> PackedFloat64Array: return smooth_numbers(x, s)); var out := PackedVector3Array()
	for f in v.size(): out.append(Vector3(c[0][f], c[1][f], c[2][f]))
	return out

## Every channel of a frame. more: {channel: rows | Callable | number}; a Callable may answer a vector or a map. What is not given: hips, feet as worked out above.
func channels(f: int, more := {}) -> Dictionary:
	work_out(); var out := {"root": roots[f], "yaw": turns[f], "roll": lists[f], "spine_roll": -lists[f] * 0.8, "spine_yaw": 0.0}
	for k: String in SIDES: var q := foot(k, f); out["foot_" + k] = q.at; out["fpitch_" + k] = q.pitch; out["fyaw_" + k] = q.yaw
	for ch: String in more: var v: Variant = more[ch]; out[ch] = v.call(f) if v is Callable else line(v, f) if v is Array and v[0] is Array else v
	return out
func keys(more := {}, every := 1) -> Array:
	var out := []
	for f in n:
		if f % every and f != n - 1: continue
		var c := channels(f, more); for ch: String in c: if c[ch] is Vector3: c[ch] = [snappedf(c[ch].x, 1e-5), snappedf(c[ch].y, 1e-5), snappedf(c[ch].z, 1e-5)]
		out.append({"f": f, "set": c})
	return out
## Where the joints are at a frame with these channels: {joint: place in the world}, and each joint's turn by turn(..).
func body(c: Dictionary) -> Sk.State: return Pose.pose(sk, c).s
func joint(s: Sk.State, name: String) -> Vector3: return s.P[sk.at(name)]
