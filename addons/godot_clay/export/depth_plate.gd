extends RefCounted
## The depth picture a shot hands on: which distances its 256 greys cover, how the relief of a surface is kept, how soft the edges are. It is made from the nearness
## of every pixel by ratio (0 sky .. 1 at the lens, half floats). First survey() over the frames of the shot, then settle(), then bytes() a frame.
## Ported from CozyClay 3.3.10: src/depth-plate.js and the ranges of src/render-passes.js. This is the slow, exact form; pixels_gpu.gd makes the plates of a film.
## License: AGPL-3.0-or-later (godot_clay).
const Pixels := preload("res://addons/godot_clay/export/pixels.gd")
const REACH_M := 40.0          # how far the greys go when nothing else is said
const SOFT := 0.6          # sigma of the edges in pixels of a picture 1080 high
const BINS := 1024
const CLIP := 0.01
const SURVEYED := 120          # frames of a shot that are counted
const BY_SURFACE := 0.5          # the share of the greys given by where the surfaces stand, the rest evenly by ratio
const RELIEF := 3.0          # so many times larger is a surface's own relief added
const REACH := 0.02          # nearer than this two pixels are one surface
const SPAN := 0.045          # of the picture's height: where a surface's level is read from
const STEP := 4
const CURVES := {"linear": 0, "inverse": 1, "log": 2, "ratio": 3}

# ---------------------------------------------------------------- distances and greys
static func _curve(v: Variant) -> int: return CURVES.get(v, 0) if v is String else 0
## The distance a byte of a depth picture stands for.
static func distance(grey: float, near: float, far: float, curve := "linear") -> float:
	var v := clampf(grey, 0.0, 255.0) / 255.0
	if curve == "log": return near * pow(far / near, 1.0 - v)
	var linear := v * 0.0773993808 if v < 0.04045 else pow(v * 0.9478672986 + 0.0521327014, 2.4)
	return 1.0 / (linear * (1.0 / near - 1.0 / far) + 1.0 / far) if curve == "inverse" else near + (far - near) * (1.0 - linear)
## The grey of a distance, 0 far .. 1 near.
static func grey(d: float, near: float, far: float, curve := "linear") -> float:
	if curve == "log" or curve == "ratio": return 1.0 - clampf(log(maxf(d, near) / near) / log(far / near), 0.0, 1.0)
	return clampf((1.0 / maxf(d, near) - 1.0 / far) / (1.0 / near - 1.0 / far), 0.0, 1.0) if curve == "inverse" else 1.0 - clampf((d - near) / maxf(far - near, 0.0001), 0.0, 1.0)
## The greys of a frame counted, every 16th pixel.
static func count(rgba: PackedByteArray, counts: PackedInt64Array) -> PackedInt64Array:
	if counts.is_empty(): counts.resize(256)
	for i in range(0, rgba.size(), 64): counts[rgba[i]] += 1
	return counts
## From where to where the counted surfaces reach, but for a hundredth at each end; a twentieth is given back.
static func range_of(counts: PackedInt64Array, near: float, far: float, curve: String, clip := CLIP) -> Dictionary:
	var total := 0
	for g in range(1, 256): total += counts[g]
	if total == 0: return {"near": near, "far": far}
	var low := 1; var high := 255; var seen := counts[low]
	while seen < total * clip and low < 255: low += 1; seen += counts[low]
	seen = counts[high]
	while seen < total * clip and high > 1: high -= 1; seen += counts[high]
	var nearest := maxf(near, distance(high + 0.5, near, far, curve)); var farthest := maxf(distance(low - 0.5, near, far, curve), nearest * 1.01); var give := pow(farthest / nearest, 0.05)
	return {"near": maxf(near, nearest / give), "far": farthest * give}
## The frames of a shot that are surveyed: about 120 of them, the last one always.
static func surveyed(from: int, to: int) -> Array:
	var step := maxi(1, ceili((to - from + 1) / float(SURVEYED))); var out := range(from, to + 1, step); if out.size() and out[-1] != to: out.append(to)
	return out

# ---------------------------------------------------------------- the plate of a shot
var width: int
var height: int
var counts := PackedInt64Array()
var tone := PackedFloat32Array()
var span := 1.0
func _init(w: int, h: int) -> void:
	width = w; height = h; counts.resize(BINS); tone.resize(BINS + 1)
	for i in BINS + 1: tone[i] = float(i) / BINS
## half: RGBA half floats of a frame (Image.FORMAT_RGBAH), or one a pixel (FORMAT_RH).
func _stride(half: PackedByteArray) -> int: return half.size() / (width * height)
static func _near(half: PackedByteArray, at: int) -> float: return 0.0 if half.decode_u16(at) & 0x7C00 == 0x7C00 else half.decode_half(at)
func survey(half: PackedByteArray) -> void:
	for i in range(0, half.size(), _stride(half) * 16): var t := _near(half, i); if t > 0.0: counts[mini(BINS - 1, floori(t * BINS))] += 1
func settle() -> void:
	var total := 0; var first := 0; var last := BINS - 1
	for n in counts: total += n
	if total == 0: return
	var seen := counts[first]
	while seen < total * CLIP and first < BINS - 1: first += 1; seen += counts[first]
	seen = counts[last]
	while seen < total * CLIP and last > 0: last -= 1; seen += counts[last]
	var give := (last + 1 - first) * 0.05; var from := maxf(0.0, first - give); var to := minf(BINS, last + 1 + give); span = (to - from) / BINS; seen = 0
	for i in BINS + 1: tone[i] = (1.0 - BY_SURFACE) * clampf((i - from) / (to - from), 0.0, 1.0) + BY_SURFACE * (float(seen) / total); seen += counts[i] if i < BINS else 0
static func radius_of(h: int) -> int: return maxi(2, Pixels._half_up(SPAN * h / STEP / 2.0))
static func beside_of(radius: int) -> PackedFloat32Array: return PackedFloat32Array(range(radius + 1).map(func(k: int) -> float: return exp(-(k * k) / (2.0 * pow(radius / 2.0, 2.0)))))
static func same_of() -> PackedFloat32Array: return PackedFloat32Array(range(257).map(func(i: int) -> float: return 0.0 if i == 256 else exp(-pow(i / 64.0, 2.0) / 2.0)))
func bytes(half: PackedByteArray) -> PackedByteArray:
	var w := width; var h := height; var n := w * h; var stride := _stride(half); var near := PackedFloat32Array(); near.resize(n); var same := same_of(); var lw := ceili(w / float(STEP)); var lh := ceili(h / float(STEP))
	for i in n: near[i] = _near(half, i * stride)
	var low := PackedFloat32Array(); low.resize(lw * lh); var inside := PackedByteArray(); inside.resize(lw * lh); var level := low.duplicate(); var alike := func(a: float, b: float) -> float: return same[mini(256, Pixels._half_up(absf(a - b) / REACH * 64.0))]
	if lh > 1:          # a picture of one row of samples has no relief
		for y in lh:
			for x in lw:
				var at := mini(h - 2, y * STEP + 2) * w + mini(w - 2, x * STEP + 2); var t := near[at]; low[y * lw + x] = t
				inside[y * lw + x] = 1 if absf(near[at + 1] - t) < REACH and absf(near[at + w] - t) < REACH and absf(near[maxi(0, at - 1)] - t) < REACH and absf(near[maxi(0, at - w)] - t) < REACH else 0
		level = _level(_level(low, low, inside, alike, lw, 1, lh, lw), low, inside, alike, lh, lw, lw, 1)
		for i in level.size(): level[i] = low[i] - level[i]
	var out := PackedByteArray(); out.resize(n)
	for y in h:
		var fy := clampf((y - 2) / float(STEP), 0.0, lh - 1); var y0 := mini(lh - 2, floori(fy)); var ty := fy - y0
		for x in w:
			var at := y * w + x; var t := near[at]
			if not t > 0.0: continue
			var fx := clampf((x - 2) / float(STEP), 0.0, lw - 1); var x0 := mini(lw - 2, floori(fx)); var tx := fx - x0; var c := y0 * lw + x0; var relief := 0.0
			if c >= 0:
				var a: float = inside[c] * (1.0 - tx) * (1.0 - ty) * alike.call(low[c], t); var b: float = inside[c + 1] * tx * (1.0 - ty) * alike.call(low[c + 1], t); var d: float = inside[c + lw] * (1.0 - tx) * ty * alike.call(low[c + lw], t); var e: float = (inside[c + lw + 1] * tx * ty * alike.call(low[c + lw + 1], t)) if c + lw + 1 < low.size() else 0.0; var sum := a + b + d + e
				if sum > 1e-4: relief = (a * level[c] + b * level[c + 1] + d * level[c + lw] + (e * level[c + lw + 1] if e else 0.0)) / sum
			var bin := minf(BINS - 1e-3, t * BINS); var i := floori(bin); var curve := tone[i] + (tone[i + 1] - tone[i]) * (bin - i)
			# a pixel on an edge is a mix of two surfaces and has no relief of its own
			var whole := absf(near[at - 1 if x > 0 else at] - t) < REACH and absf(near[at + 1 if x < w - 1 else at] - t) < REACH and absf(near[at - w if y > 0 else at] - t) < REACH and absf(near[at + w if y < h - 1 else at] - t) < REACH
			out[at] = Pixels.byte((curve + (RELIEF * relief / span if whole else 0.0)) * 255.0)
	return Pixels.soften(out, w, h, SOFT * h / 1080.0)
## The level round each sample, read from samples of the same surface and in pairs, so that a slope has no relief.
func _level(from: PackedFloat32Array, low: PackedFloat32Array, inside: PackedByteArray, alike: Callable, n: int, step: int, lines: int, line: int) -> PackedFloat32Array:
	var out := PackedFloat32Array(); out.resize(from.size()); var radius := radius_of(height); var beside := beside_of(radius)
	for l in lines:
		for i in n:
			var at := l * line + i * step; var mid := low[at]; var acc := from[at]; var sum := 1.0
			for k in range(1, mini(radius, mini(i, n - 1 - i)) + 1):
				var a := at - k * step; var b := at + k * step; var weight: float = beside[k] * minf(inside[a] * alike.call(low[a], mid), inside[b] * alike.call(low[b], mid)); acc += weight * (from[a] + from[b]); sum += 2.0 * weight
			out[at] = acc / sum
	return out
