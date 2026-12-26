extends RefCounted
## Arithmetic on pictures as RGBA bytes, first row on top: shrinking, sheets, dots, the light mosaic and the heavy blur of the clip for a video model, a soft edge.
## This is the slow, exact form; pixels_gpu.gd does the same on the graphics card for whole films.
## Ported from CozyClay 3.3.10: src/studio-contact-sheet.js, src/blurmove-ref.js, src/depth-plate.js (createDepthSoftener).   License: AGPL-3.0-or-later (godot_clay).
const CYCLE := 4          # of so many frames of a shot ..
const ON := 1          # .. the first so many are the mosaic, the others the blur
const MOSAIC := 96          # cells across
const BLUR := 32
const SIGMA := 25.0          # of the blur, in pixels at
const BASE := 1280          # so many across
const PLATE := 320          # the blur is worked out so wide
const DITHER := [5, 14, 3, 8, 0, 11, 6, 13, 10, 1, 12, 7, 15, 4, 9, 2]
const GAIN := 0.94
const EDGE := 11.5

static func _half_up(x: float) -> int: var whole := floorf(x); return int(whole) + (1 if x - whole >= 0.5 else 0)
## A number as a byte the way a clamped array of JavaScript keeps it: the nearest, a half to the even one.
static func byte(v: float) -> int:
	if not v > 0.0: return 0
	if v >= 255.0: return 255
	var whole := floorf(v); var rest := v - whole; var n := int(whole); return n + 1 if rest > 0.5 or rest == 0.5 and n % 2 == 1 else n

# ---------------------------------------------------------------- sheets
## Every pixel the mean of those it covers.
static func shrink(data: PackedByteArray, w: int, h: int, ow: int, oh: int) -> PackedByteArray:
	var out := PackedByteArray(); out.resize(ow * oh * 4)
	for y in oh:
		var y0 := y * h / oh; var y1 := maxi(y0 + 1, (y + 1) * h / oh)
		for x in ow:
			var x0 := x * w / ow; var x1 := maxi(x0 + 1, (x + 1) * w / ow); var r := 0; var g := 0; var b := 0; var a := 0; var n := float((y1 - y0) * (x1 - x0)); var o := (y * ow + x) * 4
			for sy in range(y0, y1): for i in range((sy * w + x0) * 4, (sy * w + x1) * 4, 4): r += data[i]; g += data[i + 1]; b += data[i + 2]; a += data[i + 3]
			out[o] = _half_up(r / n); out[o + 1] = _half_up(g / n); out[o + 2] = _half_up(b / n); out[o + 3] = _half_up(a / n)
	return out
## Pictures of one size row by row on one; an empty cell is black.
static func tile(tiles: Array, tw: int, th: int, columns := 3, rows := 2) -> Dictionary:
	var w := tw * columns; var h := th * rows; var row := PackedByteArray(); var out := PackedByteArray(); var empty := PackedByteArray(); empty.resize(tw * 4)
	for i in tw: empty[i * 4 + 3] = 255
	for y in h:
		row.clear()
		for c in columns: var k := y / th * columns + c; row.append_array((tiles[k] as PackedByteArray).slice(y % th * tw * 4, (y % th + 1) * tw * 4) if k < tiles.size() else empty)
		out.append_array(row)
	return {"data": out, "width": w, "height": h}
## Dots on a picture: [{x, y, r, color: [r, g, b], alpha, ring}]; a ring is a white line two pixels outside.
static func dots(data: PackedByteArray, w: int, h: int, list: Array) -> PackedByteArray:
	for d: Dictionary in list:
		var r: float = d.r; var ring: bool = d.get("ring", false); var alpha: float = d.get("alpha", 1.0); var cx := _half_up(d.x); var cy := _half_up(d.y); var reach := ceili(r) + (3 if ring else 0)
		for dy in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				var far := sqrt(float(dx * dx + dy * dy)); var x := cx + dx; var y := cy + dy; var on := far <= r
				if x < 0 or y < 0 or x >= w or y >= h or not (on or ring and absf(far - r - 2.0) <= 0.5): continue
				var i := (y * w + x) * 4
				for k in 3: var to: float = d.color[k] if on else 255.0; data[i + k] = _half_up(data[i + k] + (to - data[i + k]) * (alpha if on else 1.0)) & 255
	return data

# ---------------------------------------------------------------- the clip for a video model
static func rows_of(cols: int, w: int, h: int) -> int: return maxi(1, _half_up(float(cols * h) / w))
## The frame counted from the start of its shot.
static func within(frame: int, starts: Array) -> int:
	var from := 0
	for s: float in starts: if s <= frame and s >= from: from = int(s)
	return frame - from
static func is_mosaic(frame: int, starts: Array) -> bool: return within(frame, starts) % CYCLE < ON
static func _cells(src: PackedByteArray, w: int, h: int, cols: int, rows: int) -> PackedFloat32Array:
	var out := PackedFloat32Array(); out.resize(cols * rows * 3)
	for r in rows:
		var y0 := r * h / rows; var y1 := maxi(y0 + 1, (r + 1) * h / rows)
		for c in cols:
			var x0 := c * w / cols; var x1 := maxi(x0 + 1, (c + 1) * w / cols); var a := 0; var b := 0; var d := 0; var n := float((y1 - y0) * (x1 - x0)); var o := (r * cols + c) * 3
			for y in range(y0, y1): for i in range((y * w + x0) * 4, (y * w + x1) * 4, 4): a += src[i]; b += src[i + 1]; d += src[i + 2]
			out[o] = a / n; out[o + 1] = b / n; out[o + 2] = d / n
	return out
static func mosaic(src: PackedByteArray, w: int, h: int, cols := MOSAIC) -> PackedByteArray:
	var rows := rows_of(cols, w, h); var cells := _cells(src, w, h, cols, rows); var small := PackedByteArray(); small.resize(cells.size()); var out := PackedByteArray(); out.resize(w * h * 4)
	for i in cells.size(): small[i] = byte(cells[i])
	for y in h:
		var base := mini(rows - 1, y * rows / h) * cols; var i := y * w * 4
		for x in w: var o := (base + mini(cols - 1, x * cols / w)) * 3; out[i] = small[o]; out[i + 1] = small[o + 1]; out[i + 2] = small[o + 2]; out[i + 3] = 255; i += 4
	return out
static func cubic(t: float) -> float:
	var a := absf(t); return 1.5 * a * a * a - 2.5 * a * a + 1.0 if a <= 1.0 else -0.5 * a * a * a + 2.5 * a * a - 4.0 * a + 2.0 if a < 2.0 else 0.0
static func _enlarged(cells: PackedFloat32Array, cols: int, rows: int, w: int, h: int) -> PackedFloat32Array:
	var out := PackedFloat32Array(); out.resize(w * h * 3)
	for y in h:
		var fy := (y + 0.5) * rows / h - 0.5; var iy := floori(fy)
		for x in w:
			var fx := (x + 0.5) * cols / w - 0.5; var ix := floori(fx); var r := 0.0; var g := 0.0; var b := 0.0; var sum := 0.0; var to := (y * w + x) * 3
			for m in range(-1, 3):
				var yy := clampi(iy + m, 0, rows - 1); var wy := cubic(fy - (iy + m))
				for n in range(-1, 3): var o := (yy * cols + clampi(ix + n, 0, cols - 1)) * 3; var k := wy * cubic(fx - (ix + n)); r += cells[o] * k; g += cells[o + 1] * k; b += cells[o + 2] * k; sum += k
			out[to] = r / sum; out[to + 1] = g / sum; out[to + 2] = b / sum
	return out
## The widths of three boxes that make a gaussian together.
static func boxes(sigma: float, n := 3) -> Array:
	var low := floori(sqrt(12.0 * sigma * sigma / n + 1.0)); low -= 1 if low % 2 == 0 else 0
	var few := _half_up((12.0 * sigma * sigma - n * low * low - 4 * n * low - 3 * n) / (-4 * low - 4)); return range(n).map(func(i: int) -> int: return low if i < few else low + 2)
static func _boxed(from: PackedFloat32Array, n: int, step: int, lines: int, line: int, radius: int) -> PackedFloat32Array:
	var out := PackedFloat32Array(); out.resize(from.size()); var span := float(radius * 2 + 1)
	for l in lines:
		for ch in 3:
			var acc := 0.0; var at := (l * line) * 3 + ch; var s := step * 3
			for k in range(-radius, radius + 1): acc += from[at + clampi(k, 0, n - 1) * s]
			for i in n: out[at + i * s] = acc / span; acc += from[at + mini(n - 1, i + radius + 1) * s] - from[at + maxi(0, i - radius) * s]
	return out
static func blur(src: PackedByteArray, w: int, h: int, cols := BLUR, sigma := SIGMA) -> PackedByteArray:
	var rows := rows_of(cols, w, h); var pw := mini(w, PLATE); var ph := maxi(1, _half_up(float(pw * h) / w)); var plate := _enlarged(_cells(src, w, h, cols, rows), cols, rows, pw, ph); var out := PackedByteArray(); out.resize(w * h * 4)
	for box: int in boxes(sigma * pw / BASE):
		var r := (box - 1) / 2
		if r >= 1: plate = _boxed(_boxed(plate, pw, 1, ph, pw, r), ph, pw, pw, 1, r)
	for y in h:
		var fy := clampf((y + 0.5) * ph / h - 0.5, 0.0, ph - 1); var y0 := floori(fy); var y1 := mini(ph - 1, y0 + 1); var ty := fy - y0; var i := y * w * 4
		for x in w:
			var fx := clampf((x + 0.5) * pw / w - 0.5, 0.0, pw - 1); var x0 := floori(fx); var x1 := mini(pw - 1, x0 + 1); var tx := fx - x0; var a := (y0 * pw + x0) * 3; var b := (y0 * pw + x1) * 3; var c := (y1 * pw + x0) * 3; var d := (y1 * pw + x1) * 3; var grain: float = ((DITHER[(y & 3) << 2 | x & 3] + 0.5) / 16.0 - 0.5) * GAIN
			for ch in 3:
				var top := plate[a + ch] + (plate[b + ch] - plate[a + ch]) * tx; var v := top + (plate[c + ch] + (plate[d + ch] - plate[c + ch]) * tx - top) * ty
				out[i + ch] = byte(v + grain * maxf(0.0, minf(1.0, minf(v / EDGE, (255.0 - v) / EDGE))))
			out[i + 3] = 255; i += 4
	return out
## The frame as the clip has it. starts: the first frames of the shots.
static func for_model(frame: int, rgba: PackedByteArray, w: int, h: int, starts: Array) -> PackedByteArray: return mosaic(rgba, w, h) if is_mosaic(frame, starts) else blur(rgba, w, h)

# ---------------------------------------------------------------- soft edges
static func _softly(from: PackedFloat32Array, n: int, step: int, lines: int, line: int, kernel: PackedFloat32Array, sum: float) -> PackedFloat32Array:
	var out := PackedFloat32Array(); out.resize(from.size()); var r := kernel.size() / 2
	for l in lines:
		var at := l * line
		for i in n:
			var acc := 0.0
			for k in range(-r, r + 1): acc += kernel[k + r] * from[at + clampi(i + k, 0, n - 1) * step]
			out[at + i * step] = acc / sum
	return out
static func kernel_of(sigma: float) -> PackedFloat32Array: var r := maxi(1, ceili(sigma * 3.0)); return PackedFloat32Array(range(-r, r + 1).map(func(i: int) -> float: return exp(-(i * i) / (2.0 * sigma * sigma))))
## Greys (a byte a pixel, or the first channel of RGBA) under a gaussian of sigma pixels, as RGBA.
static func soften(grey: PackedByteArray, w: int, h: int, sigma: float) -> PackedByteArray:
	var kernel := kernel_of(sigma); var sum := 0.0; var n := w * h; var stride := grey.size() / n; var a := PackedFloat32Array(); a.resize(n); var out := PackedByteArray(); out.resize(n * 4)
	for k in kernel: sum += k
	for i in n: a[i] = grey[i * stride]
	a = _softly(_softly(a, w, 1, h, w, kernel, sum), h, w, w, 1, kernel, sum)
	for i in n: var v := byte(a[i]); var o := i * 4; out[o] = v; out[o + 1] = v; out[o + 2] = v; out[o + 3] = 255
	return out
