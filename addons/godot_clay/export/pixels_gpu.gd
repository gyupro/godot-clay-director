extends RefCounted
## pixels.gd and depth_plate.gd on the graphics card, for films: shrinking and the mosaic are the same to the byte, the blur and the depth plate to one step of grey
## (the card counts with 32 bits). make() is null where there is no such card (--headless): then the slow form does it.   License: AGPL-3.0-or-later (godot_clay).
const Pixels := preload("res://addons/godot_clay/export/pixels.gd")
const DepthPlate := preload("res://addons/godot_clay/export/depth_plate.gd")
const SAME := DepthPlate.BINS + 1          # where the tables start: tone, how alike two samples are, weights beside a sample, kernel
const BESIDE := SAME + 257
const _HEAD := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer S { uint src[]; };
layout(set = 0, binding = 1, std430) restrict buffer O { uint dst[]; };
layout(set = 0, binding = 2, std430) restrict buffer A { float a[]; };
layout(set = 0, binding = 3, std430) restrict buffer B { float b[]; };
layout(set = 0, binding = 4, std430) restrict buffer C { float c[]; };
layout(set = 0, binding = 5, std430) restrict buffer D { float d[]; };
layout(set = 0, binding = 6, std430) restrict readonly buffer T { float t[]; };
layout(push_constant, std430) uniform P { ivec4 n; ivec4 m; vec4 f; };
uvec4 px(uint v) { return uvec4(v & 255u, v >> 8 & 255u, v >> 16 & 255u, v >> 24); }
uint pack(uvec4 v) { return v.x | v.y << 8 | v.z << 16 | v.w << 24; }
uint whole(float v) { return uint(roundEven(clamp(v, 0.0, 255.0))); }
float cubic(float v) { float q = abs(v); return q <= 1.0 ? 1.5 * q * q * q - 2.5 * q * q + 1.0 : q < 2.0 ? -0.5 * q * q * q + 2.5 * q * q - 4.0 * q + 2.0 : 0.0; }
float alike(float x, float y) { return t[SAME + min(256, int(floor(abs(x - y) / REACH * 64.0 + 0.5)))]; }
void main() { ivec2 g = ivec2(gl_GlobalInvocationID.xy); int x = g.x, y = g.y;
"""
const _PASSES := {
	"shrink": """	if (x >= n.z || y >= n.w) return;
	int y0 = y * n.y / n.w, y1 = max(y0 + 1, (y + 1) * n.y / n.w), x0 = x * n.x / n.z, x1 = max(x0 + 1, (x + 1) * n.x / n.z); uvec4 sum = uvec4(0u); uint many = uint((y1 - y0) * (x1 - x0));
	for (int j = y0; j < y1; j++) for (int i = x0; i < x1; i++) sum += px(src[j * n.x + i]);
	dst[y * n.z + x] = pack((sum * 2u + many) / (many * 2u));""",
	"cells": """	if (x >= n.z || y >= n.w) return;
	int y0 = y * n.y / n.w, y1 = max(y0 + 1, (y + 1) * n.y / n.w), x0 = x * n.x / n.z, x1 = max(x0 + 1, (x + 1) * n.x / n.z), o = (y * n.z + x) * 3; uvec4 sum = uvec4(0u); uint many = uint((y1 - y0) * (x1 - x0));
	for (int j = y0; j < y1; j++) for (int i = x0; i < x1; i++) sum += px(src[j * n.x + i]);
	for (int k = 0; k < 3; k++) { uint q = sum[k] / many, r = sum[k] % many * 2u; a[o + k] = float(sum[k]) / float(many); b[o + k] = float(q + (r > many || r == many && (q & 1u) == 1u ? 1u : 0u)); }""",
	"mosaic": """	if (x >= n.x || y >= n.y) return;
	int o = (min(n.w - 1, y * n.w / n.y) * n.z + min(n.z - 1, x * n.z / n.x)) * 3; dst[y * n.x + x] = pack(uvec4(uint(b[o]), uint(b[o + 1]), uint(b[o + 2]), 255u));""",
	"enlarge": """	if (x >= n.z || y >= n.w) return;
	float fy = (float(y) + 0.5) * float(n.y) / float(n.w) - 0.5, fx = (float(x) + 0.5) * float(n.x) / float(n.z) - 0.5; int iy = int(floor(fy)), ix = int(floor(fx)); vec4 sum = vec4(0.0);
	for (int j = -1; j <= 2; j++) for (int i = -1; i <= 2; i++) { int o = (clamp(iy + j, 0, n.y - 1) * n.x + clamp(ix + i, 0, n.x - 1)) * 3; sum += vec4(a[o], a[o + 1], a[o + 2], 1.0) * (cubic(fy - float(iy + j)) * cubic(fx - float(ix + i))); }
	int o = (y * n.z + x) * 3; c[o] = sum.x / sum.w; c[o + 1] = sum.y / sum.w; c[o + 2] = sum.z / sum.w;""",
	"box": """	if (x >= n.x || y >= n.y) return;
	vec3 sum = vec3(0.0); int o = (y * n.x + x) * 3;
	for (int k = -n.z; k <= n.z; k++) { int q = (n.w == 0 ? y * n.x + clamp(x + k, 0, n.x - 1) : clamp(y + k, 0, n.y - 1) * n.x + x) * 3; sum += n.w == 0 ? vec3(c[q], c[q + 1], c[q + 2]) : vec3(d[q], d[q + 1], d[q + 2]); }
	sum /= float(n.z * 2 + 1);
	if (n.w == 0) { d[o] = sum.x; d[o + 1] = sum.y; d[o + 2] = sum.z; } else { c[o] = sum.x; c[o + 1] = sum.y; c[o + 2] = sum.z; }""",
	"blurred": """	if (x >= n.x || y >= n.y) return;
	const int grain[16] = int[16](5, 14, 3, 8, 0, 11, 6, 13, 10, 1, 12, 7, 15, 4, 9, 2);
	float fy = clamp((float(y) + 0.5) * float(n.w) / float(n.y) - 0.5, 0.0, float(n.w - 1)), fx = clamp((float(x) + 0.5) * float(n.z) / float(n.x) - 0.5, 0.0, float(n.z - 1)); int y0 = int(floor(fy)), x0 = int(floor(fx)), y1 = min(n.w - 1, y0 + 1), x1 = min(n.z - 1, x0 + 1); uvec4 v = uvec4(255u);
	float add = ((float(grain[(y & 3) << 2 | x & 3]) + 0.5) / 16.0 - 0.5) * GAIN;
	for (int k = 0; k < 3; k++) { float s = mix(mix(c[(y0 * n.z + x0) * 3 + k], c[(y0 * n.z + x1) * 3 + k], fx - float(x0)), mix(c[(y1 * n.z + x0) * 3 + k], c[(y1 * n.z + x1) * 3 + k], fx - float(x0)), fy - float(y0)); v[k] = whole(s + add * clamp(min(s / EDGE, (255.0 - s) / EDGE), 0.0, 1.0)); }
	dst[y * n.x + x] = pack(v);""",
	"near": """	if (x >= n.x || y >= n.y) return;
	int i = y * n.x + x; uint h = (i & 1) == 0 ? src[i >> 1] & 65535u : src[i >> 1] >> 16; a[i] = (h & 0x7C00u) == 0x7C00u ? 0.0 : unpackHalf2x16(h).x;""",
	"samples": """	if (x >= n.z || y >= n.w) return;
	int at = min(n.y - 2, y * STEP + 2) * n.x + min(n.x - 2, x * STEP + 2), o = y * n.z + x; float v = a[at]; b[o] = v;
	c[o] = abs(a[at + 1] - v) < REACH && abs(a[at + n.x] - v) < REACH && abs(a[max(0, at - 1)] - v) < REACH && abs(a[max(0, at - n.x)] - v) < REACH ? 1.0 : 0.0;""",
	"level": """	if (x >= n.z || y >= n.w) return;
	int o = y * n.z + x, many = n.z * n.w, by = m.y == 0 ? 1 : n.z, i = m.y == 0 ? x : y, last = (m.y == 0 ? n.z : n.w) - 1; float mid = b[o], sum = m.y == 0 ? b[o] : d[o], weights = 1.0;
	for (int k = 1; k <= min(m.x, min(i, last - i)); k++) { int p = o - k * by, q = o + k * by; float w = t[BESIDE + k] * min(c[p] * alike(b[p], mid), c[q] * alike(b[q], mid)); sum += w * (m.y == 0 ? b[p] + b[q] : d[p] + d[q]); weights += 2.0 * w; }
	if (m.y == 0) d[o] = sum / weights; else d[many + o] = sum / weights;""",
	"grey": """	if (x >= n.x || y >= n.y) return;
	int at = y * n.x + x, many = n.z * n.w; float v = a[at]; dst[at] = 0u; if (!(v > 0.0)) return;
	float fy = clamp(float(y - 2) / float(STEP), 0.0, float(n.w - 1)), fx = clamp(float(x - 2) / float(STEP), 0.0, float(n.z - 1)); int y0 = min(n.w - 2, int(floor(fy))), x0 = min(n.z - 2, int(floor(fx))), o = y0 * n.z + x0; float ty = fy - float(y0), tx = fx - float(x0), sum = 0.0, relief = 0.0;
	for (int k = 0; k < 4; k++) { int q = o + (k & 1) + (k >> 1) * n.z; float w = c[q] * ((k & 1) == 0 ? 1.0 - tx : tx) * (k < 2 ? 1.0 - ty : ty) * alike(b[q], v); sum += w; relief += w * (b[q] - d[many + q]); }
	relief = sum > 1e-4 ? relief / sum : 0.0;
	float bin = min(float(BINS) - 1e-3, v * float(BINS)); int i = int(floor(bin)); float tone = t[i] + (t[i + 1] - t[i]) * (bin - float(i));
	bool on = abs(a[x > 0 ? at - 1 : at] - v) < REACH && abs(a[x < n.x - 1 ? at + 1 : at] - v) < REACH && abs(a[y > 0 ? at - n.x : at] - v) < REACH && abs(a[y < n.y - 1 ? at + n.x : at] - v) < REACH;
	dst[at] = whole((tone + (on ? RELIEF * relief / f.x : 0.0)) * 255.0);""",
	"soft": """	if (x >= n.x || y >= n.y) return;
	int at = y * n.x + x; float sum = 0.0;
	for (int k = -m.x; k <= m.x; k++) sum += t[BESIDE + m.z + k + m.x] * (m.y == 0 ? float(dst[y * n.x + clamp(x + k, 0, n.x - 1)] & 255u) : a[clamp(y + k, 0, n.y - 1) * n.x + x]);
	if (m.y == 0) a[at] = sum / f.y; else { uint v = whole(sum / f.y); dst[at] = v | v << 8 | v << 16 | 255u << 24; }""",
	"greys": """	if (x >= n.x || y >= n.y) return;
	int i = y * n.x + x; dst[i] = src[i] & 255u;"""}

var rd: RenderingDevice
var _made := {}          # pass -> [shader, pipeline]
var _held := []
var _sizes := []

## null where the machine has no graphics card Godot can count on.
static func make() -> RefCounted:
	var device := RenderingServer.create_local_rendering_device()
	if device == null: return null
	var p: RefCounted = (load("res://addons/godot_clay/export/pixels_gpu.gd") as GDScript).new(); p.rd = device; return p
func close() -> void:
	if rd == null: return
	_drop()
	for m: Array in _made.values(): rd.free_rid(m[1]); rd.free_rid(m[0])
	_made.clear(); rd.free(); rd = null
func _drop() -> void:
	for b: RID in _held: rd.free_rid(b)
	_held.clear(); _sizes.clear()
func _pass(name: String) -> Array:
	if not _made.has(name):
		var s := RDShaderSource.new(); var known := ""
		for k: Array in [["SAME", SAME], ["BESIDE", BESIDE], ["BINS", DepthPlate.BINS], ["STEP", DepthPlate.STEP], ["REACH", DepthPlate.REACH], ["RELIEF", DepthPlate.RELIEF], ["GAIN", Pixels.GAIN], ["EDGE", Pixels.EDGE]]: known += "#define %s %s\n" % [k[0], str(k[1]) if k[1] is int else String.num(k[1], 6).pad_decimals(6)]
		s.source_compute = _HEAD.replace("#version 450\n", "#version 450\n" + known) + _PASSES[name] + "\n}\n"
		var v := rd.shader_compile_spirv_from_source(s)
		if v.compile_error_compute != "": push_error("pixels_gpu %s: %s" % [name, v.compile_error_compute])
		var shader := rd.shader_create_from_spirv(v); _made[name] = [shader, rd.compute_pipeline_create(shader)]
	return _made[name]
## The buffers for a picture: kept from frame to frame while the sizes stay.
func _buffers(src: PackedByteArray, out: int, floats: int, table: PackedFloat32Array) -> void:
	src = src.duplicate() if src.size() % 4 else src
	while src.size() % 4: src.append(0)
	var sizes := [src.size(), out * 4, floats * 4, floats * 4, floats * 4, floats * 4, maxi(4, table.size() * 4)]
	if sizes != _sizes: _drop(); _sizes = sizes; _held = sizes.map(func(n: int) -> RID: return rd.storage_buffer_create(n))
	rd.buffer_update(_held[0], 0, src.size(), src)
	if table.size(): rd.buffer_update(_held[6], 0, table.size() * 4, table.to_byte_array())
## steps: [pass, across, down, [four numbers], [four more], [four fractions]]
func _run(steps: Array, out: int) -> PackedByteArray:
	var sets := []; var list := rd.compute_list_begin()
	for s: Array in steps:
		var p := _pass(s[0]); var u := _held.map(func(b: RID) -> RDUniform: var x := RDUniform.new(); x.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER; x.add_id(b); return x)
		for i in u.size(): u[i].binding = i
		var known := rd.uniform_set_create(Array(u, TYPE_OBJECT, "RDUniform", null), p[0], 0); sets.append(known)
		var push := PackedInt32Array(s[3] + (s[4] if s.size() > 4 else [0, 0, 0, 0])).to_byte_array(); push.append_array(PackedFloat32Array(s[5] if s.size() > 5 else [0, 0, 0, 0]).to_byte_array())
		rd.compute_list_bind_compute_pipeline(list, p[1]); rd.compute_list_bind_uniform_set(list, known, 0); rd.compute_list_set_push_constant(list, push, push.size()); rd.compute_list_dispatch(list, ceili(s[1] / 8.0), ceili(s[2] / 8.0), 1); rd.compute_list_add_barrier(list)
	rd.compute_list_end(); rd.submit(); rd.sync(); var got := rd.buffer_get_data(_held[1], 0, out * 4)
	for s: RID in sets: rd.free_rid(s)
	return got

func shrink(data: PackedByteArray, w: int, h: int, ow: int, oh: int) -> PackedByteArray: _buffers(data, ow * oh, 4, PackedFloat32Array()); return _run([["shrink", ow, oh, [w, h, ow, oh]]], ow * oh)
func mosaic(src: PackedByteArray, w: int, h: int, cols := Pixels.MOSAIC) -> PackedByteArray:
	var rows := Pixels.rows_of(cols, w, h); _buffers(src, w * h, maxi(cols * rows, Pixels.PLATE * Pixels.PLATE * 4) * 3, PackedFloat32Array()); return _run([["cells", cols, rows, [w, h, cols, rows]], ["mosaic", w, h, [w, h, cols, rows]]], w * h)
func blur(src: PackedByteArray, w: int, h: int, cols := Pixels.BLUR, sigma := Pixels.SIGMA) -> PackedByteArray:
	var rows := Pixels.rows_of(cols, w, h); var pw := mini(w, Pixels.PLATE); var ph := maxi(1, Pixels._half_up(float(pw * h) / w)); _buffers(src, w * h, maxi(maxi(cols * rows, pw * ph), Pixels.PLATE * Pixels.PLATE * 4) * 3, PackedFloat32Array())
	var steps := [["cells", cols, rows, [w, h, cols, rows]], ["enlarge", pw, ph, [cols, rows, pw, ph]]]
	for box: int in Pixels.boxes(sigma * pw / Pixels.BASE):
		if box >= 3: steps += [["box", pw, ph, [pw, ph, (box - 1) / 2, 0]], ["box", pw, ph, [pw, ph, (box - 1) / 2, 1]]]
	return _run(steps + [["blurred", w, h, [w, h, pw, ph]]], w * h)
func for_model(frame: int, rgba: PackedByteArray, w: int, h: int, starts: Array) -> PackedByteArray: return mosaic(rgba, w, h) if Pixels.is_mosaic(frame, starts) else blur(rgba, w, h)
static func _tables(p: Variant, h: int, sigma: float) -> Array:          # [table, radius of the level, radius of the kernel, the kernel's sum]
	var radius := DepthPlate.radius_of(h); var kernel := Pixels.kernel_of(sigma); var out := PackedFloat32Array(); out.resize(DepthPlate.BINS + 1)
	if p != null: out = p.tone.duplicate()
	out.append_array(DepthPlate.same_of()); out.append_array(DepthPlate.beside_of(radius)); out.append_array(kernel); var sum := 0.0
	for k in kernel: sum += k
	return [out, radius, kernel.size() / 2, sum]
static func _softly(w: int, h: int, t: Array) -> Array: return [["soft", w, h, [w, h, 0, 0], [t[2], 0, t[1] + 1, 0], [0, t[3], 0, 0]], ["soft", w, h, [w, h, 0, 0], [t[2], 1, t[1] + 1, 0], [0, t[3], 0, 0]]]
func soften(rgba: PackedByteArray, w: int, h: int, sigma: float) -> PackedByteArray: var t := _tables(null, h, sigma); _buffers(rgba, w * h, w * h, t[0]); return _run([["greys", w, h, [w, h, 0, 0]]] + _softly(w, h, t), w * h)
## bytes() of a settled depth_plate.gd; half: a half float a pixel (Image.FORMAT_RH).
func plate(p: RefCounted, half: PackedByteArray) -> PackedByteArray:
	var w: int = p.width; var h: int = p.height; var lw := ceili(w / float(DepthPlate.STEP)); var lh := ceili(h / float(DepthPlate.STEP))
	if lw < 2 or lh < 2: return p.bytes(half)
	var t := _tables(p, h, DepthPlate.SOFT * h / 1080.0); _buffers(half, w * h, maxi(w * h, lw * lh * 2), t[0]); var n := [w, h, lw, lh]
	return _run([["near", w, h, n], ["samples", lw, lh, n], ["level", lw, lh, n, [t[1], 0, 0, 0]], ["level", lw, lh, n, [t[1], 1, 0, 0]], ["grey", w, h, n, [0, 0, 0, 0], [p.span, 0, 0, 0]]] + _softly(w, h, t), w * h)
