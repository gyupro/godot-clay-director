extends RefCounted
## What carries a body whose soles are off the ground: any skin but the feet within NEAR of the ground under it, or a hand within NEAR of
## a scene body. Ported from CozyClay 3.3.10 src/motion3/qa/support.js (AGPL-3.0-or-later).

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Floor := preload("res://addons/godot_clay/motion3/qa/floor.gd")
const NEAR := 0.05
const HAND_REACH := 0.25
const SINK := 0.05
const UPRIGHT := 0.99
const SKIN_REACH := 0.2           # no skin lies farther below the lowest joint

## How high (x, low, z) stands over box b's top when the vertical through it meets the top, else NAN.
static func _over_top(m: Motion, i: int, b: Dictionary, p: Vector3) -> float:
	var r: Basis = b.box.R; var pos: Vector3 = b.box.pos; var half: Vector3 = b.box.half
	if not r.y.y > UPRIGHT: var g := Ground.ground_y(m, i, p); return p.y - g if g > 0 else NAN
	var x := p.x - pos.x; var z := p.z - pos.z
	if not (absf(r.x.x * x + r.x.z * z) <= half.x and absf(r.z.x * x + r.z.z * z) <= half.z): return NAN
	# a tilted top slopes along its own up, so its height is read at the point, not at its centre
	var top := pos + r.y * 2.0 * half.y; return p.y - (top.y - (r.y.x * (p.x - top.x) + r.y.z * (p.z - top.z)) / r.y.y)

## True when the skin carries the body at index i.
static func skin_carries(m: Motion, i: int) -> bool:
	var sk := m.sk; var s: Sk.State = m.frames[i].s; var low := INF; var core := Floor.core_skin(sk, Floor.COARSE)
	if core: return core.carries(s.P, s.R, Ground.packed(m, i))
	for p in s.P: low = minf(low, p.y)
	low -= SKIN_REACH
	if low < NEAR and Floor.visit_skin(sk, s, func(_part: String, p: Vector3, r: float) -> bool: return p.y - r < NEAR): return true
	var boxes := Ground.spheres(m, i)
	if boxes.is_empty(): return false
	var held := boxes.filter(func(b: Dictionary) -> bool: return ["LeftHand", "RightHand"].any(func(j: String) -> bool: return (s.P[sk.index[j]] - b.c).length() < b.r + HAND_REACH))
	var on_body := func(_part: String, p: Vector3, r: float) -> bool: return held.any(func(b: Dictionary) -> bool: return G.sd_box(p, b.box) - r < NEAR)
	if held.size() and Floor.visit_skin(sk, s, on_body, func(part: String) -> bool: return part.begins_with("hand_") or part.begins_with("fingers_")): return true
	var high := -INF
	for b: Dictionary in boxes: high = maxf(high, b.c.y + b.r)
	high += NEAR
	return low < high and Floor.visit_skin(sk, s, func(_part: String, p: Vector3, r: float) -> bool:
		if not p.y - r < high: return false
		for b: Dictionary in boxes: var h := _over_top(m, i, b, Vector3(p.x, p.y - r, p.z)); if h > -SINK and h < NEAR: return true
		return false)
