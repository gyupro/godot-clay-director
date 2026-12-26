extends RefCounted
## The body a limb must stay out of: a signed distance grid per skinned bone in that bone's bind frame (outside positive, m)
## and, for the limbs, the skin radius along the bone. Ported from CozyClay 3.3.10 src/motion3/body.js (AGPL-3.0-or-later).
## body_distance answers Vector2(distance, bone index), bone -1 when nothing is near.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Native := preload("res://addons/godot_clay/native/native.gd")
const RIGS := "res://addons/godot_clay/motion3/rigs/"
const FAR := 0.1                  # read outside a grid: far enough that no probe counts it as touching
const OUT_MAX := 0.25
const HAND_CLEAR := 0.03          # how far a wrist target stays off the skin
const TRUNK := ["Spine", "Spine1", "Spine2", "Spine3", "Neck", "Head"]

class Grid extends RefCounted:
	var b: int; var lo: Vector3; var lo64: Array; var nx: int; var ny: int; var nz: int; var data: PackedFloat32Array; var centre: Vector3; var reach: float; var axis: int

class Body extends RefCounted:
	var step: float
	var grids: Array[Grid] = []
	var radii: Dictionary = {}    # bone -> [[t, r], ...]
	var skip: Dictionary = {}     # bone -> set of bones it may touch
	var joints: int
	var limbs: Array = []         # the last two as the compiled part takes them
	var core: Variant = null      # that part's copy (native/clay_rs/src/touch.rs), false when it has none

static var _fits: Dictionary = {}
static var _lock := Mutex.new()     # motions may be compiled on several threads, each with a skeleton of its own

## A shipped fit by model name, null for a model without one.
static func file_fit(model: String) -> Variant:
	_lock.lock()
	if not _fits.has(model):
		var path := RIGS + model + "-body.json"
		_fits[model] = JS.load_file(path)
	var fit: Variant = _fits[model]; _lock.unlock()
	return fit

## The fitted body of skeleton sk, or null for a rig without one. A registered rig makes its own on first use (sk.cache.body_make, rigs/index.gd).
static func body_for(sk: Sk) -> Body:
	if sk.cache.has("body"): return sk.cache.body
	var fit: Variant = sk.cache.body_make.call() if sk.cache.has("body_make") else file_fit(sk.model)
	var body: Body = null
	if fit != null:
		body = Body.new(); body.step = fit.step; body.joints = sk.rest_world_pos.size()
		for n: String in fit.grids:
			var g: Dictionary = fit.grids[n]; var o := Grid.new()
			o.b = sk.index[n]; o.lo = M.v3(g.min); o.lo64 = g.min; o.nx = int(g.dims[0]); o.ny = int(g.dims[1]); o.nz = int(g.dims[2])
			var half := Vector3(o.nx - 1, o.ny - 1, o.nz - 1) * body.step / 2.0
			o.centre = o.lo + half; o.reach = half.length(); o.data = _decode(g.data); o.axis = _axis_of(sk, o.b); body.grids.append(o)
		for n: String in fit.radii:
			var b: int = sk.index[n]; body.radii[b] = fit.radii[n]; body.skip[b] = _skip_of(sk, b)
			var flat := PackedFloat64Array()
			for tr: Array in body.radii[b]: flat.append(tr[0]); flat.append(tr[1])
			body.limbs.append([b, flat, PackedInt32Array(body.skip[b].keys()), _root_of(sk.names[b]), axis_end(sk, b)])
	sk.cache.body = body
	return body

## The compiled part's copy of the body, made on first use, or null.
static func core_of(body: Body) -> Object:
	var core := Native.core()
	if core == null: return null
	if body.core == null:
		var made: Object = core.touch_body(body.step, body.joints, body.grids.map(func(g: Grid) -> Array: return [g.b, g.lo, Vector3i(g.nx, g.ny, g.nz), g.data, g.centre, g.reach, g.axis]), body.limbs)
		body.core = made if made != null else false
	return body.core if body.core else null

## s.centres, read by the compiled part where nobody has yet.
static func centres(core: Object, s: Sk.State) -> PackedVector3Array:
	if s.centres.is_empty(): s.centres = core.centres(s.P, s.R)
	return s.centres

## Millimetres as signed bytes (base64, or already numbers in a refitted fit) -> metres.
static func _decode(d: Variant) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if d is PackedFloat32Array: return d
	var raw := Marshalls.base64_to_raw(d); var core := Native.core()
	if core: return core.metres(raw)
	out.resize(raw.size())
	for i in raw.size(): var v := raw[i]; out[i] = (v - 256 if v > 127 else v) / 1000.0
	return out

## Itself, its parent, its children, and for an upper arm (thigh) the chest (spine) it hangs from.
static func _skip_of(sk: Sk, b: int) -> Dictionary:
	var out := {b: true, sk.parent[b]: true}; var n := sk.names[b]
	for c in sk.children[b]: out[c] = true
	if n == "LeftArm" or n == "RightArm": out[sk.parent[sk.parent[b]]] = true
	if n == "LeftUpLeg" or n == "RightUpLeg": out[sk.index.Spine] = true
	return out

static func _sample(body: Body, g: Grid, q: Vector3) -> float:
	var f := (q - g.lo) / body.step; var ny := g.ny; var nz := g.nz
	if f.x < 0 or f.y < 0 or f.z < 0 or f.x > g.nx - 1 or f.y > ny - 1 or f.z > nz - 1: return FAR
	var x := mini(g.nx - 2, int(f.x)); var y := mini(ny - 2, int(f.y)); var z := mini(nz - 2, int(f.z))
	var u: float = f.x - x; var v: float = f.y - y; var w: float = f.z - z
	var d := g.data; var a := (x * ny + y) * nz + z; var b := a + ny * nz
	var c00 := d[a] * (1 - u) + d[b] * u; var c01 := d[a + 1] * (1 - u) + d[b + 1] * u
	var c10 := d[a + nz] * (1 - u) + d[b + nz] * u; var c11 := d[a + nz + 1] * (1 - u) + d[b + nz + 1] * u
	return (c00 * (1 - v) + c10 * v) * (1 - w) + (c01 * (1 - v) + c11 * v) * w

## Drops the grid centres read for state s: a solver that moves s in place calls it, so later reads see where the bones are.
static func forget_centres(s: Sk.State) -> void: s.centres = PackedVector3Array()

## Signed distance (m) from p to the skin of every bone not in `skip` (a set), with the bone it came from.
static func body_distance(body: Body, s: Sk.State, p: Vector3, skip: Dictionary = {}) -> Vector2:
	var core := core_of(body)
	if core: return core.distance_at(s.P, s.R, centres(core, s), p, skip)
	if s.centres.is_empty():
		var c := PackedVector3Array()
		for g in body.grids: c.append(s.P[g.b] + s.R[g.b] * g.centre)
		s.centres = c
	var best := FAR; var bone := -1; var at := s.centres
	for i in at.size():
		var g := body.grids[i]
		if (p - at[i]).length() - g.reach > best or skip.has(g.b): continue
		var d := _sample(body, g, (p - s.P[g.b]) * s.R[g.b])
		if d < best: best = d; bone = g.b
	return Vector2(best, bone)

## Unit direction out of the skin at p (central differences), ZERO when flat.
static func body_normal(body: Body, s: Sk.State, p: Vector3, skip: Dictionary = {}, h := 0.01) -> Vector3:
	var core := core_of(body)
	if core: return core.normal_at(s.P, s.R, centres(core, s), p, skip, h)
	var g := Vector3.ZERO
	for k in 3:
		var e := Vector3.ZERO; e[k] = h
		g[k] = body_distance(body, s, p + e, skip).x - body_distance(body, s, p - e, skip).x
	return g.normalized() if g.length() > 1e-7 else Vector3.ZERO

static func _root_of(n: String) -> float:
	return 0.5 if n == "LeftArm" or n == "RightArm" else 0.3 if n == "LeftUpLeg" or n == "RightUpLeg" else 0.0

## Where limb bone b's axis ends: its child joint, for a hand the middle finger's knuckle; -1 for none.
static func axis_end(sk: Sk, b: int) -> int:
	if sk.names[b].ends_with("Hand"): return sk.at(sk.names[b] + "Middle1")
	return sk.children[b][0] if sk.children[b].size() else -1

static func _axis_of(sk: Sk, b: int) -> int:
	for j in sk.children[b]: if j < sk.names.size() and sk.names[j] in TRUNK: return j
	return axis_end(sk, b)

## Point p moved out of the body (bones not in skip) until its skin distance is at least `clear`, along the line from the axis
## of the bone it is in; p itself when it is clear already.
static func keep_out(body: Body, sk: Sk, s: Sk.State, p: Vector3, clear: float, skip: Dictionary = {}) -> Vector3:
	var core := core_of(body)
	if core: return core.kept_out(s.P, s.R, centres(core, s), p, clear, skip)
	var hit := body_distance(body, s, p, skip); var hb := int(hit.y)
	if hit.x >= clear or hb < 0: return p
	var a := s.P[hb]; var end := _axis_of(sk, hb); var ab := (s.P[end] if end >= 0 else a) - a
	var t := clampf((p - a).dot(ab) / ab.dot(ab), 0.0, 1.0) if ab.dot(ab) > 1e-9 else 0.0
	var off := p - (a + ab * t); var dir := off / off.length() if off.length() > 1e-4 else body_normal(body, s, p, skip)
	if dir == Vector3.ZERO: return p
	var only := {}
	for g in body.grids: if g.b != hb: only[g.b] = true
	var lo := 0.0; var hi := 0.02
	while body_distance(body, s, p + dir * hi, only).x < clear and hi < OUT_MAX: lo = hi; hi = minf(OUT_MAX, hi * 2.0)
	for i in 10:
		var mid := (lo + hi) / 2.0
		if body_distance(body, s, p + dir * mid, only).x >= clear: hi = mid
		else: lo = mid
	return p + dir * hi

## What a wrist target keeps out of: the body but the arms, head and neck. {body, skip}, or null without a body.
static func wrist_body(sk: Sk) -> Variant:
	if not sk.cache.has("wrist_body"):
		var body := body_for(sk); var skip := {}
		for b in sk.names.size():
			var n := sk.names[b]
			if n.ends_with("Arm") or n.ends_with("Hand") or n.ends_with("Neck") or n.contains("Head"): skip[b] = true
		sk.cache.wrist_body = {"body": body, "skip": skip} if body else null
	return sk.cache.wrist_body

## How deep (m) limb bone b would go into the rest of the body were its axis a-c, 0 when clear.
static func segment_depth(body: Body, sk: Sk, s: Sk.State, b: int, a: Vector3, c: Vector3) -> float:
	var core := core_of(body)
	if core: return core.segment(s.P, s.R, centres(core, s), b, a, c)
	var worst := 0.0; var root := _root_of(sk.names[b])
	for tr: Array in body.radii.get(b, []):
		if tr[0] < root: continue
		var d := body_distance(body, s, a + (c - a) * float(tr[0]), body.skip[b])
		if d.y >= 0: worst = maxf(worst, float(tr[1]) - d.x)
	return worst

## segment_depth with the axis in 64 bits ([x, y, z]), for a search that compares costs made of it.
static func segment_depth64(body: Body, sk: Sk, s: Sk.State, b: int, a: Array, c: Array) -> float:
	var core := core_of(body)
	if core: return core.segment64(s.P, s.R, centres(core, s), b, PackedFloat64Array([a[0], a[1], a[2], c[0], c[1], c[2]]))
	var worst := 0.0; var root := _root_of(sk.names[b]); var skip: Dictionary = body.skip[b]
	for tr: Array in body.radii.get(b, []):
		var t: float = tr[0]
		if t < root: continue
		var px: float = a[0] + (c[0] - a[0]) * t; var py: float = a[1] + (c[1] - a[1]) * t; var pz: float = a[2] + (c[2] - a[2]) * t
		if s.centres.is_empty(): body_distance(body, s, Vector3(px, py, pz))
		var best := FAR; var p := Vector3(px, py, pz); var at := s.centres
		for i in at.size():
			var g := body.grids[i]
			if (p - at[i]).length() - g.reach > best + 1e-6 or skip.has(g.b): continue
			var o := s.P[g.b]; var r := s.R[g.b]; var x := px - o.x; var y := py - o.y; var z := pz - o.z
			best = minf(best, _sample64(g, (x * r.x.x + y * r.x.y + z * r.x.z - g.lo.x) / body.step, (x * r.y.x + y * r.y.y + z * r.y.z - g.lo.y) / body.step, (x * r.z.x + y * r.z.y + z * r.z.z - g.lo.z) / body.step))
		if best < FAR: worst = maxf(worst, float(tr[1]) - best)
	return worst

static func _sample64(g: Grid, fx: float, fy: float, fz: float) -> float:
	var ny := g.ny; var nz := g.nz
	if fx < 0 or fy < 0 or fz < 0 or fx > g.nx - 1 or fy > ny - 1 or fz > nz - 1: return FAR
	var x := mini(g.nx - 2, int(fx)); var y := mini(ny - 2, int(fy)); var z := mini(nz - 2, int(fz)); var u := fx - x; var v := fy - y; var w := fz - z
	var d := g.data; var a := (x * ny + y) * nz + z; var b := a + ny * nz
	var c00 := d[a] * (1 - u) + d[b] * u; var c01 := d[a + 1] * (1 - u) + d[b + 1] * u
	var c10 := d[a + nz] * (1 - u) + d[b + nz] * u; var c11 := d[a + nz + 1] * (1 - u) + d[b + nz + 1] * u
	return (c00 * (1 - v) + c10 * v) * (1 - w) + (c01 * (1 - v) + c11 * v) * w

## How far limb bone b's skin goes into the rest of the body at state s: {depth, p, into, r?}.
static func limb_depth(body: Body, sk: Sk, s: Sk.State, b: int) -> Dictionary:
	if core_of(body): return limb_depths(body, sk, s, PackedInt32Array([b]))[0]
	var worst := {"depth": 0.0, "p": null, "into": -1}; var end := axis_end(sk, b)
	if not body.radii.has(b) or end < 0: return worst
	var a := s.P[b]; var axis := s.P[end] - a; var root := _root_of(sk.names[b])
	for tr: Array in body.radii[b]:
		if tr[0] < root: continue
		var p := a + axis * float(tr[0]); var d := body_distance(body, s, p, body.skip[b]); var depth: float = tr[1] - d.x
		if d.y >= 0 and depth > worst.depth: worst = {"depth": depth, "p": p, "into": int(d.y), "r": float(tr[1])}
	return worst

## limb_depth of each of `bones`.
static func limb_depths(body: Body, sk: Sk, s: Sk.State, bones: PackedInt32Array) -> Array:
	var core := core_of(body); var out := []
	if core == null:
		for b in bones: out.append(limb_depth(body, sk, s, b))
		return out
	var got: PackedFloat64Array = core.limbs_in(s.P, s.R, centres(core, s), bones)
	for i in range(0, got.size(), 6):
		if got[i + 1] < 0: out.append({"depth": 0.0, "p": null, "into": -1})
		else: out.append({"depth": got[i], "p": Vector3(got[i + 2], got[i + 3], got[i + 4]), "into": int(got[i + 1]), "r": got[i + 5]})
	return out
