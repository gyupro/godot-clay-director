extends RefCounted
## How a person's reach to grasp unfolds in time (reachGrip's keys): the wrist's speed is one bell that peaks early with a slow approach after
## it; the hand stays open wider than the thing and closes on it in that approach; the eyes (here the head, HEAD_SHARE of the way) go to the
## grasp point first. A wide thing, and one deep in on what it stands on, is closed on along the reach instead: the open fingers would sweep
## into it. Ported from CozyClay 3.3.10 src/motion3/skills/reach-human.js (AGPL-3.0-or-later), which names its sources.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const WARP := 0.65
const ARM_WARP := 0.75
const HEAD_SHARE := 0.75
const MARGIN := 0.025
const KNEE := 0.1
const OVER := 0.08
const BELOW := 0.12
const CLOSE := 0.4
const GAZE := 0.3
const TRANSPORT := [0.15, 0.3, 0.45, 0.6, 0.7, 0.8, 0.9]
const NEAR := 0.9
const SLOW := 0.7

static func _min_jerk(t: float) -> float: return t * t * t * (10.0 - 15.0 * t + 6.0 * t * t)
## The share of the way the hand has come at fraction t of the reach: the fast transport covers NEAR of it by SLOW of the time.
static func _transport(t: float, warp: float) -> float:
	var u := clampf(t, 0.0, 1.0); return NEAR * _min_jerk(pow(u / SLOW, warp)) if u < SLOW else NEAR + (1.0 - NEAR) * _min_jerk((u - SLOW) / (1.0 - SLOW))

## Inner keys of the transport for a reach of n frames: [frame from f0, the target's share, the arm's IK share].
static func transport_keys(n: float) -> Array:
	var out := []; var seen := {}
	for t: float in TRANSPORT:
		var f := JS.round_i(t * n)
		if f > 0 and f < n and not seen.has(f): seen[f] = true; out.append([f, _transport(f / n, WARP), _transport(f / n, ARM_WARP)])
	return out

static func _is_kind(a: Variant, kind: String) -> bool: return a is Dictionary and a.get("kind") == kind

## Whether the reach to anchor a takes the early-peaked transport: a thing at rest above the knees. A lower one keeps the plain ease (the arm
## alone, sped up early, sweeps the thigh and shin on the way).
static func early_transport(ctx: Dictionary, a: Variant) -> bool:
	var p: Variant = _rest_point(ctx, a); var sk: Sk = ctx.sk; return p != null and p[1] >= sk.rest64[sk.index.LeftLeg][1] + KNEE

## The world point an anchor rests at before the grab, or null for one that moves with a body.
static func _rest_point(ctx: Dictionary, a: Variant) -> Variant:
	if _is_kind(a, "world") and a.get("p") is Array: return JS.numbers3(a.p)
	var o: Variant = ctx.scene.objects.get(a.get("object")) if _is_kind(a, "object") else null
	if o == null or ([a.object] + o.get("ancestors", [])).any(func(id: String) -> bool: return _moves_by(ctx, id)): return null
	return V.add(Scene.pos64(o), V.apply(Scene.rot64(o), JS.numbers3(a.local) if a.get("local") != null else [0.0, Scene.half64(o)[1], 0.0]))

## Whether spec.objects moves record id before the reach is done (ctx.until).
static func _moves_by(ctx: Dictionary, id: String) -> bool:
	var o: Variant = ctx.get("objects", {}).get(id)
	if not o is Dictionary: return false
	if o.has("follow") or o.has("hinge"): return true
	var from := INF; var fall: Variant = o.get("fall")
	if o.get("keys") is Array: for k: Variant in o.keys: if k is Dictionary and JS.is_num(k.get("f")): from = minf(from, k.f)
	if fall is Dictionary and JS.is_num(fall.get("at")): from = minf(from, fall.at)
	return from < ctx.get("until", INF)

## The rig's relaxed hand opening, thumb tip to index tip (m).
static func _open_hand(sk: Sk) -> float:
	if not sk.cache.has("open_hand"): var s := sk.rest_state(); L.fingers(sk, s, "Right", {}); sk.cache.open_hand = (s.P[sk.index.RightHandThumb4] - s.P[sk.index.RightHandIndex4]).length() if sk.index.has("RightHandThumb4") and sk.index.has("RightHandIndex4") else NAN
	return sk.cache.open_hand

## The id of the scene body anchor a reaches for (its object, or the body its world point lies in), or "".
static func _body_of(ctx: Dictionary, a: Variant) -> String:
	var objects: Dictionary = ctx.scene.objects
	if _is_kind(a, "object"): return a.object if objects.has(a.get("object")) else ""
	if not _is_kind(a, "world") or not a.get("p") is Array: return ""
	var best := ""; var d := INF
	for id: String in objects: var e := Scene.distance64(a.p, objects[id]); if e <= 0.01 and e < d: best = id; d = e
	return best

## Whether, OVER m short of point p toward the character (root r), the hand is still above a surface within BELOW m under p.
static func _over_support(ctx: Dictionary, p: Array, r: Array, own: String) -> bool:
	var dx: float = r[0] - p[0]; var dz: float = r[2] - p[2]; var d := V.hyp(dx, dz)
	if d < 1e-6: return false
	var q := [p[0] + (dx / d) * OVER, p[1], p[2] + (dz / d) * OVER]; var top := V.sub(q, [0.0, BELOW, 0.0])
	return ctx.scene.objects.keys().any(func(id: String) -> bool:
		var o: Dictionary = ctx.scene.objects[id]
		return id != own and Scene.distance64(q, o) > 0 and Scene.distance64(top, o) <= 0)

## Whether the hand stays open on the way to the thing anchor a reaches for: it fits the open hand with MARGIN, and the last OVER m to it are
## not over the surface it rests on.
static func holds_open(ctx: Dictionary, a: Variant, state: Dictionary) -> bool:
	var id := _body_of(ctx, a)
	if id == "": return false
	var o: Dictionary = ctx.scene.objects[id]; var h := Scene.half64(o); var p: Variant = _rest_point(ctx, a)
	if p == null: p = V.add(Scene.pos64(o), V.apply(Scene.rot64(o), [0.0, h[1], 0.0]))
	if 2.0 * h.min() + MARGIN > _open_hand(ctx.sk): return false
	return not (state.get("root") is Array and _over_support(ctx, p, state.root, id))

## The head's yaw and pitch that turn the gaze HEAD_SHARE of the way onto anchor a from the pose at f0, or null when the anchor moves with a
## body or the pose has no root.
static func gaze_at(ctx: Dictionary, a: Variant, state: Dictionary) -> Variant:
	var p: Variant = _rest_point(ctx, a); var r: Variant = state.get("root"); var sk: Sk = ctx.sk
	if p == null or not r is Array: return null
	var eye := [r[0], r[1] + sk.rest64[sk.index.Head][1] - sk.rest64[sk.index.Hips][1], r[2]]; var d := V.sub(p, eye); var flat := V.hyp(d[0], d[2])
	if flat < 0.05: return null
	var yaw: float = V.at2(d[0], d[2]) * (180.0 / PI) - state.get("yaw", 0.0) - state.get("spine_yaw", 0.0)
	while yaw > 180: yaw -= 360
	while yaw < -180: yaw += 360
	var down: float = V.at2(-d[1], flat) * (180.0 / PI) - state.get("pitch", 0.0) - state.get("spine_pitch", 0.0)
	return {"head_yaw": clampf(HEAD_SHARE * yaw, -60, 60), "head_pitch": clampf(HEAD_SHARE * down, -30, 50)}

## Whether keys before this skill already move the head within [a, b]: a keyed look wins.
static func head_keyed(keys: Array, a: float, b: float) -> bool: return keys.any(func(k: Dictionary) -> bool: return k.f >= a and k.f <= b and k.get("set") is Dictionary and (k.set.has("head_yaw") or k.set.has("head_pitch")))
