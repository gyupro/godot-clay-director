extends RefCounted
## The collision body of an adapted rig: the X Bot's fitted body (x-bot-tpose-body.json, body.gd) refitted to the rig's bones. Each bone's signed distance
## grid is resampled through a linear map in that bone's bind frame: along the bone by its length ratio, across it by the girth ratio (the stature's), for
## the trunk sideways by the hip (Hips, Spine) or shoulder width (Spine1, Spine2) ratio; the head scales whole. Without a mesh the girth is an estimate: a
## slender or heavy character reads the X Bot's build at its own height.
## Ported from CozyClay 3.3.10 src/motion3/rigs/adapt-body.js (AGPL-3.0-or-later).

const V := preload("res://addons/godot_clay/motion3/rigs/exact.gd")
const Pose := preload("res://addons/godot_clay/motion3/rigs/adapt_pose.gd")
const TRUNK := ["Spine", "Spine1", "Spine2", "Spine3", "Neck", "Head"]
const MOST := 127

## body.gd's bone axis: the trunk child, a hand's middle knuckle, else the first child.
static func _axis_of(ref: Pose.Ref, b: int) -> int:
	for j: int in ref.children[b]: if ref.names[j] in TRUNK: return j
	return ref.index[ref.names[b] + "Middle1"] if ref.names[b].ends_with("Hand") else ref.children[b][0]

static func _inverse(m: PackedFloat64Array) -> PackedFloat64Array:
	var A := m[4] * m[8] - m[5] * m[7]; var B := m[5] * m[6] - m[3] * m[8]; var C := m[3] * m[7] - m[4] * m[6]; var det := m[0] * A + m[1] * B + m[2] * C
	return PackedFloat64Array([A / det, (m[2] * m[7] - m[1] * m[8]) / det, (m[1] * m[5] - m[2] * m[4]) / det, B / det, (m[0] * m[8] - m[2] * m[6]) / det, (m[2] * m[3] - m[0] * m[5]) / det, C / det, (m[1] * m[6] - m[0] * m[7]) / det, (m[0] * m[4] - m[1] * m[3]) / det])

## g x I + (a - g) u u' + (w - g) l l' (u the unit bone axis, l the unit sideways axis across it, or empty).
static func _stretch(u: Array, a: float, g: float, l: Array, w: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for i in 3: for j in 3: out.append((g if i == j else 0.0) + (a - g) * u[i] * u[j] + ((w - g) * l[i] * l[j] if l.size() else 0.0))
	return out

## Grid g (min, dims, data at `step`) resampled through M, its distances times k: {min, dims, data in metres}.
static func _resample(g: Dictionary, step: float, M: PackedFloat64Array, k: float) -> Dictionary:
	var raw := Marshalls.base64_to_raw(g.data); var src := PackedFloat64Array(); src.resize(raw.size())
	for i in raw.size(): var v := raw[i]; src[i] = v - 256 if v > 127 else v
	var nx := int(g.dims[0]); var ny := int(g.dims[1]); var nz := int(g.dims[2]); var mi := _inverse(M); var lo := [INF, INF, INF]; var hi := [-INF, -INF, -INF]
	for c in 8:
		var p := V.apply(M, [0, 1, 2].map(func(i: int) -> float: return g.min[i] + ((c >> i) & 1) * (g.dims[i] - 1) * step))
		for i in 3: lo[i] = minf(lo[i], p[i]); hi[i] = maxf(hi[i], p[i])
	var dims := [0, 1, 2].map(func(i: int) -> int: return int(ceil((hi[i] - lo[i]) / step - 1e-6)) + 1); var mx: int = dims[0]; var my: int = dims[1]; var mz: int = dims[2]
	var out := PackedFloat32Array(); out.resize(mx * my * mz); var row := ny * nz; var gx: float = g.min[0]; var gy: float = g.min[1]; var gz: float = g.min[2]; var n := 0
	for x in mx: for y in my:
		var px: float = lo[0] + x * step; var py: float = lo[1] + y * step
		for z in mz:
			var pz: float = lo[2] + z * step
			var fx := clampf((mi[0] * px + mi[1] * py + mi[2] * pz - gx) / step, 0.0, nx - 1); var i := mini(nx - 2, int(fx)); var u := fx - i
			var fy := clampf((mi[3] * px + mi[4] * py + mi[5] * pz - gy) / step, 0.0, ny - 1); var j := mini(ny - 2, int(fy)); var v := fy - j
			var fz := clampf((mi[6] * px + mi[7] * py + mi[8] * pz - gz) / step, 0.0, nz - 1); var m := mini(nz - 2, int(fz)); var w := fz - m
			var a := (i * ny + j) * nz + m; var b := a + row
			var c00 := src[a] * (1.0 - u) + src[b] * u; var c01 := src[a + 1] * (1.0 - u) + src[b + 1] * u
			var c10 := src[a + nz] * (1.0 - u) + src[b + nz] * u; var c11 := src[a + nz + 1] * (1.0 - u) + src[b + nz + 1] * u
			var d := ((c00 * (1.0 - v) + c10 * v) * (1.0 - w) + (c01 * (1.0 - v) + c11 * v) * w) * k; var whole := floorf(d); out[n] = clampf(whole + 1.0 if d - whole >= 0.5 else whole, -MOST, MOST) / 1000.0; n += 1
	return {"min": lo, "dims": dims, "data": out}

## The fit (body.gd's shape) of a rig's bind `own`, made from the X Bot's bind `ref` and its fit.
static func refit(model: String, own: Pose.Ref, ref: Pose.Ref, fit: Dictionary) -> Dictionary:
	var ratio := func(a: String, b: String) -> float: return V.dist(own.at(a), own.at(b)) / V.dist(ref.at(a), ref.at(b))
	var girth: float = own.at("HeadTop_End")[1] / ref.at("HeadTop_End")[1]; var hips: float = ratio.call("LeftUpLeg", "RightUpLeg"); var chest: float = ratio.call("LeftArm", "RightArm"); var grids := {}; var radii := {}
	for name: String in fit.grids:
		var b: int = ref.index[name]; var c := _axis_of(ref, b); var back := V.flip(ref.R[b]); var u := V.unit(V.apply(back, V.sub(ref.P[c], ref.P[b]))); var a: float = ratio.call(name, ref.names[c])
		var side := V.apply(back, [1.0, 0.0, 0.0]); var across := V.sub(side, V.scale(u, V.dot(side, u))); var w := hips if name == "Hips" or name == "Spine" else chest if name == "Spine1" or name == "Spine2" else girth
		var l := V.unit(across) if (name in TRUNK or name == "Hips") and V.ln(across) > 1e-6 else []; var head := name == "Head"
		grids[name] = _resample(fit.grids[name], fit.step, _stretch(u, a, a, [], a) if head else _stretch(u, a, girth, l, w), a if head else minf(girth, w if l.size() else girth))
	for name: String in fit.radii: radii[name] = fit.radii[name].map(func(p: Array) -> Array: return [p[0], p[1] * girth])
	return {"model": model, "step": fit.step, "unit": fit.unit, "grids": grids, "radii": radii}
