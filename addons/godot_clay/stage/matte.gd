extends RefCounted
## A picture's background taken away without a trained model: it is what grows inward from the frame's edge, or from clicked points, through colours close to the background's.
## Good for a thing or a person before a wall, not for a busy scene. Nothing leaves the computer.
## Ported from CozyClay 3.3.10: src/matte.js.      License: AGPL-3.0-or-later (godot_clay).
## pixels: {width, height, data: bytes, four a pixel, rows from the top}. A mask has 1 for background and 0 for what stays; a paint layer has a number above 0 to take away, below 0 to keep.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const FAR := 441.67               # from black to white
const LOCAL_SHARE := 0.42         # of the tolerance, between neighbours: a soft shadow is followed, the blended rim of a thing is not
const SEED_SHARE := 0.2           # as common as this beside the most common colour of the edge, or it is no background
const SPECK_SHARE := 0.05         # of the frame: smaller things that touch its edge are lines of a screenshot
const OPAQUE := 8

static func pixels_of(img: Image) -> Dictionary:
	var i := img.duplicate() as Image; if i.is_compressed(): i.decompress()
	i.clear_mipmaps(); i.convert(Image.FORMAT_RGBA8); return {"width": i.get_width(), "height": i.get_height(), "data": i.get_data()}
static func to_image(p: Dictionary) -> Image: return Image.create_from_data(p.width, p.height, false, Image.FORMAT_RGBA8, p.data)

static func _border(w: int, h: int, stride: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for x in range(0, w, stride): out.append(x); out.append((h - 1) * w + x)
	for y in range(0, h, stride): out.append(y * w); out.append(y * w + w - 1)
	return out
## {seeds: colours of the background, three numbers each, starts: the pixels it grows from}.
static func seeds(pixels: Dictionary, points: Variant = null) -> Dictionary:
	var data: PackedByteArray = pixels.data; var w: int = pixels.width; var h: int = pixels.height; var out := PackedInt32Array(); var starts := PackedInt32Array()
	if points is Array and points.size():
		for p: Dictionary in points: var at := clampi(JS.round_i(p.y), 0, h - 1) * w + clampi(JS.round_i(p.x), 0, w - 1); starts.append(at); for k in 3: out.append(data[at * 4 + k])
		return {"seeds": out, "starts": starts}
	starts = _border(w, h, maxi(1, JS.round_i(mini(w, h) / 64.0))); var groups := {}; var largest := 0
	for at in starts:                                                       # alike by the top four bits; each group remembers a colour really seen
		var key := ((data[at * 4] >> 4) << 8) | ((data[at * 4 + 1] >> 4) << 4) | (data[at * 4 + 2] >> 4)
		if groups.has(key): groups[key][0] += 1
		else: groups[key] = [1, at]
	for g: Array in groups.values(): largest = maxi(largest, g[0])
	for g: Array in groups.values(): if g[0] >= largest * SEED_SHARE: for k in 3: out.append(data[g[1] * 4 + k])
	return {"seeds": out, "starts": starts}
## The background as a new mask. within: a mask outside of which it does not grow, or null.
static func background(pixels: Dictionary, points: Variant = null, tolerance := 0.18, within: Variant = null) -> PackedByteArray:
	var data: PackedByteArray = pixels.data; var w: int = pixels.width; var count: int = w * pixels.height; var mask := PackedByteArray(); mask.resize(count); if count == 0: return mask
	var from := seeds(pixels, points); var colours: PackedInt32Array = from.seeds; if colours.is_empty(): return mask
	var wide := tolerance * FAR; var most := wide * wide; var step := (wide * LOCAL_SHARE) * (wide * LOCAL_SHARE); var fence: PackedByteArray = within if within != null else PackedByteArray(); var fenced := within != null
	var near := PackedByteArray(); near.resize(count); var queue := PackedInt32Array(); queue.resize(count); var tail := 0; var n := colours.size()      # near: 1 for a colour of the background, 2 for another, 0 not asked yet
	for at: int in from.starts:
		if mask[at] or fenced and not fence[at]: continue
		if _nearest(data, at * 4, colours) > most: continue
		mask[at] = 1; queue[tail] = at; tail += 1
	var head := 0
	while head < tail:
		var a := queue[head]; head += 1; var x := a % w; var r := data[a * 4]; var g := data[a * 4 + 1]; var b := data[a * 4 + 2]
		for side in 4:
			var to := a
			if side == 0:
				if x == 0: continue
				to -= 1
			elif side == 1:
				if x == w - 1: continue
				to += 1
			elif side == 2:
				if a < w: continue
				to -= w
			else:
				if a >= count - w: continue
				to += w
			if mask[to] or fenced and not fence[to]: continue
			var o := to * 4
			if data[o + 3] != 0:
				if near[to] == 2: continue
				var dr := data[o] - r; var dg := data[o + 1] - g; var db := data[o + 2] - b; if dr * dr + dg * dg + db * db > step: continue
				if near[to] == 0:
					var ok := false
					for i in range(0, n, 3):
						var sr := data[o] - colours[i]; var sg := data[o + 1] - colours[i + 1]; var sb := data[o + 2] - colours[i + 2]
						if sr * sr + sg * sg + sb * sb <= most: ok = true; break
					near[to] = 1 if ok else 2
					if not ok: continue
			mask[to] = 1; queue[tail] = to; tail += 1
	return mask
static func _nearest(data: PackedByteArray, o: int, colours: PackedInt32Array) -> float:
	var best := INF
	for i in range(0, colours.size(), 3): var r := data[o] - colours[i]; var g := data[o + 1] - colours[i + 1]; var b := data[o + 2] - colours[i + 2]; best = minf(best, r * r + g * g + b * b)
	return best
## Fills a disc of a layer (which is changed) with a value: how many cells became another.
static func paint(layer: Variant, size: Dictionary, x: float, y: float, radius: float, value := 1) -> int:
	var cx := JS.round_i(x); var cy := JS.round_i(y); var r := maxf(0.5, radius); var reach := floori(r); var changed := 0
	for row in range(maxi(0, cy - reach), mini(size.height - 1, cy + reach) + 1):
		for column in range(maxi(0, cx - reach), mini(size.width - 1, cx + reach) + 1):
			if (column - cx) * (column - cx) + (row - cy) * (row - cy) > r * r: continue
			var cell: int = row * size.width + column; if layer[cell] == value: continue
			layer[cell] = value; changed += 1
	return changed
## A copy of a mask with a paint layer, which may be coarser, laid over it.
static func combine(auto: PackedByteArray, layer: Variant, w: int, h: int, paint_w := 0, paint_h := 0) -> PackedByteArray:
	var out := auto.duplicate(); if layer == null: return out
	if paint_w == 0: paint_w = w
	if paint_h == 0: paint_h = h
	for y in h:
		var row := mini(paint_h - 1, y * paint_h / h) * paint_w
		for x in w: var cell: int = layer[row + mini(paint_w - 1, x * paint_w / w)]; out[y * w + x] = 1 if cell > 0 else 0 if cell < 0 else out[y * w + x]
	return out

## One pixel off the rim where three more stand behind it: a thing loses its halo, a strip three pixels thick stays.
static func _trim(mask: PackedByteArray, w: int, h: int) -> PackedByteArray:
	var out := mask.duplicate(); var wide := w + 6; var kept := PackedByteArray(); kept.resize(wide * (h + 6))
	for y in h: for x in w: if not mask[y * w + x]: kept[(y + 3) * wide + x + 3] = 1
	for y in h:
		for x in w:
			var c := (y + 3) * wide + x + 3; if not kept[c]: continue
			for d: int in [1, -1, wide, -wide]: if not kept[c - d] and kept[c + d] and kept[c + 2 * d] and kept[c + 3 * d]: out[y * w + x] = 1; break
	return out
static func _feather(alpha: PackedFloat64Array, w: int, h: int) -> PackedFloat64Array:
	var out := alpha.duplicate()
	for y in h:
		for x in w:
			var i := y * w + x; var own := alpha[i]; var sum := own; var n := 1
			if x > 0: sum += alpha[i - 1]; n += 1
			if x < w - 1: sum += alpha[i + 1]; n += 1
			if y > 0: sum += alpha[i - w]; n += 1
			if y < h - 1: sum += alpha[i + w]; n += 1
			out[i] = sum / n
	return out
static func _specks(data: PackedByteArray, w: int, h: int) -> int:
	var count := w * h; var seen := PackedByteArray(); seen.resize(count); var limit := count * SPECK_SHARE; var cleared := 0
	for i in count: if data[i * 4 + 3] < OPAQUE: seen[i] = 1
	for start in _border(w, h, 1):
		if seen[start]: continue
		seen[start] = 1; var group := PackedInt32Array([start]); var head := 0
		while head < group.size():
			var p := group[head]; head += 1; var x := p % w
			if x > 0 and not seen[p - 1]: seen[p - 1] = 1; group.append(p - 1)
			if x < w - 1 and not seen[p + 1]: seen[p + 1] = 1; group.append(p + 1)
			if p >= w and not seen[p - w]: seen[p - w] = 1; group.append(p - w)
			if p < count - w and not seen[p + w]: seen[p + w] = 1; group.append(p + w)
		if group.size() >= limit: continue
		for p in group: data[p * 4 + 3] = 0
		cleared += group.size()
	return cleared
## The picture with the mask taken away, its rim trimmed and softened: {width, height, data, removed: pixels}.
static func apply(pixels: Dictionary, mask: PackedByteArray, shrink := 1.0, feather := 1.0) -> Dictionary:
	var w: int = pixels.width; var h: int = pixels.height; var data: PackedByteArray = pixels.data.duplicate(); var count := w * h; if count == 0: return {"data": data, "width": w, "height": h, "removed": 0}
	for pass_ in JS.round_i(shrink): mask = _trim(mask, w, h)
	var alpha := PackedFloat64Array(); alpha.resize(count); var removed := 0
	for i in count:
		if mask[i]: removed += 1
		else: alpha[i] = data[i * 4 + 3]
	for pass_ in JS.round_i(feather): alpha = _feather(alpha, w, h)
	for i in count: data[i * 4 + 3] = floori(alpha[i] + 0.5)
	removed += _specks(data, w, h); return {"data": data, "width": w, "height": h, "removed": removed}
static func remove_background(pixels: Dictionary, points: Variant = null, tolerance := 0.18, shrink := 1.0, feather := 1.0, mask: Variant = null) -> Dictionary: return apply(pixels, mask if mask != null else background(pixels, points, tolerance), shrink, feather)
## The smallest box round what is at least so opaque, {x, y, width, height}, or null.
static func bounds(pixels: Dictionary, threshold := OPAQUE) -> Variant:
	var data: PackedByteArray = pixels.data; var w: int = pixels.width; var left := w; var top: int = pixels.height; var right := -1; var bottom := -1
	for y: int in pixels.height: for x in w: if data[(y * w + x) * 4 + 3] >= threshold: left = mini(left, x); right = maxi(right, x); top = mini(top, y); bottom = y
	return null if right < 0 else {"x": left, "y": top, "width": right - left + 1, "height": bottom - top + 1}
static func crop(pixels: Dictionary, box: Dictionary) -> Dictionary:
	var out := PackedByteArray()
	for row: int in box.height: var from: int = ((box.y + row) * pixels.width + box.x) * 4; out.append_array(pixels.data.slice(from, from + box.width * 4))
	return {"data": out, "width": box.width, "height": box.height}
## A picture without its background: {image, height_scale (its height beside the whole picture's), removed (share)} or {error}.
## options: points [{x, y}], tolerance 0.18, mask, paint, paintWidth, paintHeight, shrink 1, feather 1, trim true.
static func cut_out(img: Image, options := {}) -> Dictionary:
	var source := pixels_of(img); var w: int = source.width; var h: int = source.height; var given: Variant = options.get("mask")
	if given != null and given.size() != w * h: return {"error": "That mask was made for a different picture."}
	var mask: PackedByteArray = given if given != null else background(source, options.get("points"), options.get("tolerance", 0.18)); mask = combine(mask, options.get("paint"), w, h, options.get("paintWidth", w), options.get("paintHeight", h))
	var done := apply(source, mask, options.get("shrink", 1.0), options.get("feather", 1.0)); var box: Variant = bounds(done); if box == null: return {"error": "That removed the whole picture; try a lower tolerance."}
	var result := done if options.get("trim") == false else crop(done, box); return {"image": to_image(result), "height_scale": float(result.height) / h if h else 1.0, "removed": float(done.removed) / (w * h)}
## A mask as a picture, white for background, and back.
static func mask_image(mask: PackedByteArray, w: int, h: int) -> Image:
	var out := PackedByteArray(); out.resize(w * h); for i in w * h: out[i] = 255 if mask[i] else 0
	return Image.create_from_data(w, h, false, Image.FORMAT_L8, out)
static func mask_of(img: Image) -> Dictionary:
	var p := pixels_of(img); var out := PackedByteArray(); out.resize(p.width * p.height); for i in out.size(): out[i] = 1 if p.data[i * 4] > 127 else 0
	return {"mask": out, "width": p.width, "height": p.height}
