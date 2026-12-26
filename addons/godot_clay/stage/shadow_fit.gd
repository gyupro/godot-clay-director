extends RefCounted
## The box of the key light's shadow for one camera: the things that can cast into what the camera sees out to 80 m, cut to that view, in steps, so edges do not crawl.
## Ported from CozyClay 3.3.10: src/stage-shadow-fit.js.   License: AGPL-3.0-or-later (godot_clay).
## Godot fits its own box to the camera and offers no other, so a stage takes from this how far the shadow has to reach and how wide its soft edge is in texels.
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const MAP := 2048
const TEXEL := 28.0 / MAP                       # metres a texel of the smallest box: the density the soft edge is given at
const BIAS := 0.0006 * 59.5                     # metres
const REACH := 80.0
const HALVES := [14.0, 16.0, 20.0, 24.0, 28.0, 32.0, 40.0, 48.0, 60.0]
const PAD := 0.5
const BONE_PAD := 0.35                          # how far a body reaches past its bones

## A camera: where it stands and looks (16 numbers), its projection (16 numbers, three.js's: depth -1..1) and its far plane.
static func camera(world: Array, fov: float, aspect: float, near: float, far: float) -> Dictionary:
	var top := near * tan(M4.DEG * 0.5 * fov); var h := 2.0 * top; var w := aspect * h
	return {"world": world, "far": far, "projection": [2.0 * near / w, 0.0, 0.0, 0.0, 0.0, 2.0 * near / h, 0.0, 0.0, 0.0, 0.0, -(far + near) / (far - near), -1.0, 0.0, 0.0, -2.0 * far * near / (far - near), 0.0]}
## Light space: the way from the world into the frame of a light at `from` that shines at `to`. It looks down its -z.
static func view_of(from: Array, to := [0.0, 0.0, 0.0]) -> Array:
	var z := V64.sub(from, to); if V64.dot(z, z) == 0.0: z = [0.0, 0.0, 1.0]
	z = V64.unit(z); var x := V64.cross([0.0, 1.0, 0.0], z)
	if V64.dot(x, x) == 0.0:
		if absf(z[1]) == 1.0: z[2] += 0.0001
		z = V64.unit(z); x = V64.cross([0.0, 1.0, 0.0], z)
	x = V64.unit(x); var y := V64.cross(z, x)
	return M4.inverse([x[0], x[1], x[2], 0.0, y[0], y[1], y[2], 0.0, z[0], z[1], z[2], 0.0, from[0], from[1], from[2], 1.0])

static func _project(m: Array, p: Array) -> Array:
	var w: float = 1.0 / (m[3] * p[0] + m[7] * p[1] + m[11] * p[2] + m[15]); return [(m[0] * p[0] + m[4] * p[1] + m[8] * p[2] + m[12]) * w, (m[1] * p[0] + m[5] * p[1] + m[9] * p[2] + m[13]) * w, (m[2] * p[0] + m[6] * p[1] + m[10] * p[2] + m[14]) * w]
## A plane (direction, constant) of the world seen from the light.
static func _plane(n: Array, constant: float, view: Array) -> Array:
	var at := M4.at(view, V64.scale(n, -constant)); var turned := V64.unit([view[0] * n[0] + view[4] * n[1] + view[8] * n[2], view[1] * n[0] + view[5] * n[1] + view[9] * n[2], view[2] * n[0] + view[6] * n[1] + view[10] * n[2]])
	return [turned, -V64.dot(at, turned)]
## What the camera sees, in light space: its reach sideways and up, and the planes that close it.
static func seen(cam: Dictionary, view: Array) -> Dictionary:
	var c: Array = cam.projection; var back := [1.0 / c[0], 0.0, 0.0, 0.0, 0.0, 1.0 / c[5], 0.0, 0.0, 0.0, 0.0, 0.0, 1.0 / c[14], 0.0, 0.0, -1.0, c[10] / c[14]]; var eye: Array = cam.world.slice(12, 15); var k := minf(1.0, REACH / cam.far); var box := {"x0": INF, "x1": -INF, "y0": INF, "y1": -INF, "planes": []}
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				var p := M4.at(cam.world, _project(back, [x, y, z])); if z == 1.0: p = V64.add(V64.scale(V64.sub(p, eye), k), eye)
				p = M4.at(view, p); box.x0 = minf(box.x0, p[0]); box.x1 = maxf(box.x1, p[0]); box.y0 = minf(box.y0, p[1]); box.y1 = maxf(box.y1, p[1])
	var m := M4.mul(cam.projection, M4.inverse(cam.world))
	for side: Array in [[0, -1.0], [0, 1.0], [1, 1.0], [1, -1.0]]:
		var r: int = side[0]; var s: float = side[1]; var n := [m[3] + s * m[r], m[7] + s * m[4 + r], m[11] + s * m[8 + r]]; var l := V64.ln(n); box.planes.append(_plane(V64.scale(n, 1.0 / l), (m[15] + s * m[12 + r]) / l, view))
	var ahead := V64.unit(V64.scale(cam.world.slice(8, 11), -1.0)); var away := V64.scale(ahead, -1.0); var end := V64.add(V64.scale(away, -minf(REACH, cam.far)), eye)
	box.planes.append(_plane(away, -V64.dot(end, away), view)); return box
## Whether a ball (light space) can cast into the view: the line through it along the light meets the view, and the ball is not behind all of it.
static func casts_into(box: Dictionary, at: Array, radius: float) -> bool:
	var far := -INF; var near := INF
	for p: Array in box.planes:
		var n: Array = p[0]; var rest: float = n[0] * at[0] + n[1] * at[1] + p[1] + radius * V64.hyp(n[0], n[1])
		if absf(n[2]) < 1e-6:
			if rest < 0.0: return false
		elif n[2] > 0.0: far = maxf(far, -rest / n[2])
		else: near = minf(near, -rest / n[2])
	return far <= near and at[2] + radius >= far
static func _snap(v: float, step: float) -> float: return floorf(v / step) * step

## The fitted box, or {} when nothing in front of the light can cast into the view: {left, right, bottom, top, near, far, radius, normalBias, bias, half}.
## balls: [[x, y, z, radius], ...] of the world: every shown thing that casts, and for a body each bone with BONE_PAD. cam: camera(), or {} for no cut.
static func fit(from: Array, balls: Array, cam := {}, radius := 1.0, normal_bias := 0.02) -> Dictionary:
	var view := view_of(from); var box := seen(cam, view) if cam else {}; var c := {}
	for ball: Array in balls:
		var p := M4.at(view, ball); var r: float = ball[3]; if box and not casts_into(box, p, r): continue
		if c.is_empty(): c = {"x0": INF, "x1": -INF, "y0": INF, "y1": -INF, "z0": INF, "z1": -INF}
		c.x0 = minf(c.x0, p[0] - r); c.x1 = maxf(c.x1, p[0] + r); c.y0 = minf(c.y0, p[1] - r); c.y1 = maxf(c.y1, p[1] + r); c.z0 = minf(c.z0, p[2] - r); c.z1 = maxf(c.z1, p[2] + r)
	if c.is_empty(): return {}
	var x0: float = maxf(c.x0, box.get("x0", -INF)); var x1: float = minf(c.x1, box.get("x1", INF)); var y0: float = maxf(c.y0, box.get("y0", -INF)); var y1: float = minf(c.y1, box.get("y1", INF))
	var need := maxf(x1 - x0, y1 - y0) / 2.0 + PAD; var half: float = HALVES[-1]
	for size: float in HALVES: if size >= need: half = size; break
	var texel := 2.0 * half / MAP; var left := _snap((x0 + x1) / 2.0 - half, texel); var bottom := _snap((y0 + y1) / 2.0 - half, texel); var near := floorf(-(c.z1 + PAD)); var far := ceilf(REACH - c.z0); var k := texel / TEXEL
	return {"left": left, "right": left + 2.0 * half, "bottom": bottom, "top": bottom + 2.0 * half, "near": near, "far": far, "radius": radius / k, "normalBias": normal_bias * maxf(1.0, k), "bias": -(BIAS * maxf(1.0, k)) / (far - near), "half": half}
