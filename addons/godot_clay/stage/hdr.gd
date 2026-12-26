extends RefCounted
## Pictures of light all around a stage: the four fields of stage.lighting, the three maps that are drawn by code, and files (.hdr, .exr, .png, .jpg).
## Ported from CozyClay 3.3.10: src/stage-hdr.js, src/stage-hdr-builtins.js, src/stage-hdr-image.js.   License: AGPL-3.0-or-later (godot_clay).
## A map is {width, height, image, srgb, horizon, brightest}: rows from straight down to straight up, columns around the horizon, azimuth 0 = +x, 90 = +z.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const MAX_BYTES := 32 * 1024 * 1024
const MAX_PIXELS := 4096 * 4096
const MAX_WIDTH := 2048
const WIDTH := 1024
const HEIGHT := 512
const FIELDS := ["hdr", "hdrRotation", "hdrIntensity", "hdrBackground"]
const TYPES := ["image/vnd.radiance", "image/x-exr", "image/png", "image/jpeg"]
const BUILTINS := {
	"builtin:night-street": {"name": "Night street", "brightest": [0.72, 0.2, 0.66], "note": "dark blue night sky, a building skyline with lit windows, two warm sodium street lamps (front right and back left) pooling light on wet asphalt, a dim moon"},
	"builtin:overcast-field": {"name": "Overcast field", "brightest": [-0.35, 0.66, -0.67], "note": "bright soft grey overcast sky (brighter overhead), a faint sun glow behind the clouds back left, a distant tree line and a green field"},
	"builtin:studio-softbox": {"name": "Studio softbox", "brightest": [-0.6, 0.4, 0.7], "note": "dark grey photo studio: a large white softbox front left, a tall strip light right, a soft overhead panel and a rim panel behind"}}
static var _id := RegEx.create_from_string("^hdr-[0-9a-f]{32}$")

static func is_file_id(v: Variant) -> bool: return v is String and _id.search(v) != null
static func is_map_id(v: Variant) -> bool: return v is String and (BUILTINS.has(v) or is_file_id(v))
static func wrapped(v: float) -> float: return fmod(fmod(v + 180.0, 360.0) + 360.0, 360.0) - 180.0
## The four fields, there and in range. No map is the default.
static func fields(d: Dictionary) -> Dictionary:
	var turn := Rec.finite(d, "hdrRotation", NAN); var bright := Rec.finite(d, "hdrIntensity", NAN)
	return {"hdr": d.hdr if is_map_id(d.get("hdr")) else null, "hdrRotation": JS.fixed(wrapped(turn), 3).to_float() if is_finite(turn) else 0.0, "hdrIntensity": clampf(bright, 0.0, 4.0) if is_finite(bright) else 1.0, "hdrBackground": d.hdrBackground if d.get("hdrBackground") is bool else true}

# --------------------------------------------------------------- the files ---

static func _text(b: PackedByteArray, from: int, n: int) -> String: return b.slice(from, mini(b.size(), from + n)).get_string_from_ascii()
## What kind of file the first bytes say, "" for none of ours.
static func sniff(b: PackedByteArray) -> String:
	if _text(b, 0, 10) == "#?RADIANCE" or _text(b, 0, 6) == "#?RGBE": return TYPES[0]
	if b.size() > 3 and b[0] == 0x76 and b[1] == 0x2f and b[2] == 0x31 and b[3] == 0x01: return TYPES[1]
	if b.size() > 3 and b[0] == 0x89 and _text(b, 1, 3) == "PNG": return TYPES[2]
	return TYPES[3] if b.size() > 2 and b[0] == 0xff and b[1] == 0xd8 and b[2] == 0xff else ""
## The size a float map says it has before it is read, [] for a picture or a broken head.
static func declared(type: String, b: PackedByteArray) -> Array:
	if type == TYPES[0]:
		var m := RegEx.create_from_string("\\n\\s*-Y\\s+(\\d+)\\s+\\+X\\s+(\\d+)\\s*\\n").search(b.slice(0, 8192).get_string_from_ascii()); return [m.get_string(2).to_int(), m.get_string(1).to_int()] if m else []
	if type != TYPES[1]: return []
	var at := 8; var next := func(from: int) -> int: var i := b.find(0, from); return i + 1 if i >= 0 else b.size()
	while at < mini(b.size(), 65536):
		var a: int = next.call(at); if a - at <= 1: return []
		var c: int = next.call(a); if c + 4 > b.size(): return []
		var n := b.decode_s32(c)
		if _text(b, at, a - at - 1) == "dataWindow" and n == 16: return [b.decode_s32(c + 12) - b.decode_s32(c + 4) + 1, b.decode_s32(c + 16) - b.decode_s32(c + 8) + 1] if c + 20 <= b.size() else []
		at = c + 4 + n
	return []
## Why a file cannot be used, "" when it can.
static func problem(n: int, type: String, size: Array) -> String:
	if n > MAX_BYTES: return "that file is %s MB; an HDR environment can be at most 32 MB" % JS.fixed(n / 1048576.0, 1)
	if type == "": return "that file is not an HDR environment CozyClay can load (Radiance .hdr, OpenEXR .exr, or an equirectangular .png / .jpg)"
	if type in TYPES.slice(0, 2) and size.is_empty(): return "that HDR file has no readable image size"
	return "that HDR is %d x %d; the limit is 16 megapixels (4096 x 4096)" % size if size and size[0] * size[1] > MAX_PIXELS else ""
static func id_of(b: PackedByteArray) -> String: var h := HashingContext.new(); h.start(HashingContext.HASH_SHA256); h.update(b); return "hdr-" + h.finish().hex_encode().left(32)

# ------------------------------------------------------ the maps by code ---

static func _smooth(v: float) -> float: var t := clampf(v, 0.0, 1.0); return t * t * (3.0 - 2.0 * t)
static func _hash(a: int, b: int, by: int) -> float:
	var h := ((a * 0x27d4eb2d) ^ (b * 0x165667b1) ^ (by * 0x9e3779b1)) & 0xffffffff
	h = ((h ^ (h >> 15)) * 0x85ebca6b) & 0xffffffff; h = ((h ^ (h >> 13)) * 0xc2b2ae35) & 0xffffffff; return (h ^ (h >> 16)) / 4294967296.0
static func _noise(az: float, knots: int, by: int) -> float: var x := (az + 180.0) / 360.0 * knots; var i := int(floorf(x)); var t := _smooth(x - i); return _hash(i % knots, 0, by) * (1.0 - t) + _hash((i + 1) % knots, 0, by) * t
static func _unit(az: float, el: float) -> Array: var a := az * PI / 180.0; var e := el * PI / 180.0; return [cos(e) * cos(a), sin(e), cos(e) * sin(a)]
static func _spot(d: Array, c: Array, k: float) -> float: return exp((d[0] * c[0] + d[1] * c[1] + d[2] * c[2] - 1.0) / k)
static func _wide(deg: float) -> float: return 1.0 - cos(deg * PI / 180.0)
static func _off(az: float, c: float) -> float: return fmod(fmod(az - c + 180.0, 360.0) + 360.0, 360.0) - 180.0
static func _panel(az: float, el: float, a: float, e: float, w: float, h: float) -> float: return _smooth((w - absf(_off(az, a)) * cos(e * PI / 180.0)) / 1.5) * _smooth((h - absf(el - e)) / 1.5)
static func _add(o: Array, r: float, g: float, b: float, k: float) -> void: if k > 0.0: o[0] += r * k; o[1] += g * k; o[2] += b * k
static func _mix(a: Array, b: Array, t: float) -> Array: return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]

static func _street(az: float, el: float, d: Array, s: Dictionary) -> Array:
	var o: Array
	if el >= 0.0:
		o = _mix([0.03, 0.028, 0.042], [0.004, 0.006, 0.016], sqrt(el / 90.0)); var block := int(floorf((az + 180.0) / 9.0))
		if el < 16.0 and el < 3.0 + 13.0 * _hash(block, 1, 7) * (0.5 + 0.5 * _hash(block, 2, 7)):
			o = [0.007, 0.007, 0.01]; var u := (az + 180.0) / 1.1; var v := el / 1.5; var lit := _hash(int(floorf(u)), int(floorf(v)), 11)
			if lit < 0.3 and absf(fmod(u, 1.0) - 0.5) < 0.28 and absf(fmod(v, 1.0) - 0.5) < 0.24:
				if lit < 0.2: _add(o, 0.42, 0.3, 0.15, 1.0)
				else: _add(o, 0.2, 0.22, 0.28, 1.0)
		_add(o, 3.2, 3.4, 3.8, _spot(d, s.moon, s.m)); _add(o, 0.03, 0.035, 0.05, _spot(d, s.moon, s.haze))
	else:
		o = [0.006, 0.006, 0.0075]
		for k in 2:
			var c := _off(az, 42.5 if k == 0 else -140.5); _add(o, 0.09, 0.05, 0.018, exp(-(c * c) / (2.0 * 22.0 * 22.0)) * _smooth((-el - 2.0) / 10.0) * exp(-maxf(0.0, -el - 18.0) / 18.0))
			_add(o, 0.6, 0.33, 0.1, exp(-(c * c) / 4.0) * _smooth(-el / 2.0) * exp(el / 10.0) * (1.0 if k == 0 else 0.8))
	_add(o, 70.0, 38.0, 12.0, _spot(d, s.a, s.lamp)); _add(o, 55.0, 30.0, 9.5, _spot(d, s.b, s.lamp)); _add(o, 0.9, 0.5, 0.17, _spot(d, s.a, s.pool) + 0.8 * _spot(d, s.b, s.pool)); return o
static func _field(az: float, el: float, d: Array, s: Dictionary) -> Array:
	if el < 0.0:
		var g := _mix([0.13, 0.155, 0.1], [0.085, 0.125, 0.045], _smooth(-el / 25.0)); _add(g, 0.012, 0.015, 0.004, _hash(int(floorf((az + 180.0) * 2.0)), int(floorf(-el * 2.0)), 3) - 0.5); return g
	var k := (1.0 + 2.0 * sin(el * PI / 180.0)) / 3.0; var o := [0.8 * k, 0.83 * k, 0.88 * k]; _add(o, 0.9, 0.85, 0.74, _spot(d, s.sun, s.s)); if el > 3.0: return o
	var crown := 0.5 + 1.8 * _noise(az, 52, 5) + 0.7 * _noise(az, 225, 6); return _mix(o, [0.032, 0.046, 0.028], _smooth((crown - el) / 0.25)) if el < crown else o
static func _studio(az: float, el: float, d: Array, s: Dictionary) -> Array:
	var o: Array = [0.018, 0.018, 0.02] if el >= 0.0 else _mix([0.032, 0.032, 0.034], [0.022, 0.022, 0.024], _smooth(-el / 60.0))
	_add(o, 5.0, 4.9, 4.7, _panel(az, el, 130.6, 23.5, 16.0, 12.0) * (0.92 + 0.08 * _spot(d, s.key, s.k))); _add(o, 2.2, 2.3, 2.5, _panel(az, el, 13.0, 15.0, 4.0, 22.0)); _add(o, 2.0, 2.0, 2.0, _panel(az, el, -84.0, 19.0, 10.0, 14.0)); _add(o, 0.5, 0.5, 0.5, _smooth((el - 66.0) / 6.0)); return o

## A map drawn by code: RGBA floats, linear light. The rows are shared out among the processor's cores.
static func pixels(id: String, w := WIDTH, h := HEIGHT) -> PackedFloat32Array:
	var draw: Callable = {"builtin:night-street": _street, "builtin:overcast-field": _field, "builtin:studio-softbox": _studio}[id]; var rows := []; rows.resize(h)
	var s := {"a": _unit(42.5, 11.6), "b": _unit(-140.5, 12.8), "moon": _unit(-60.0, 48.0), "m": _wide(0.45), "haze": _wide(9.0), "lamp": _wide(1.3), "pool": _wide(5.0), "sun": _unit(-118.0, 40.0), "s": _wide(14.0), "key": _unit(130.6, 23.5), "k": _wide(8.0)}
	var row := func(y: int) -> void:
		var el := ((y + 0.5) / h - 0.5) * 180.0; var out := PackedFloat32Array(); out.resize(w * 4)
		for x in w: var az := ((x + 0.5) / w - 0.5) * 360.0; var c: Array = draw.call(az, el, _unit(az, el), s); out[x * 4] = maxf(0.0, c[0]); out[x * 4 + 1] = maxf(0.0, c[1]); out[x * 4 + 2] = maxf(0.0, c[2]); out[x * 4 + 3] = 1.0
		rows[y] = out
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(row, h)); var all := PackedFloat32Array()
	for r: PackedFloat32Array in rows: all.append_array(r)
	return all

# ------------------------------------------------------- what a map says ---

static func _at(img: Image, srgb: bool, x: int, y: int) -> Color: var c := img.get_pixel(x, y); return c.srgb_to_linear() if srgb else c
## The mean colour within three degrees of the horizon: what a floor fades into.
static func horizon(img: Image, srgb := false) -> Array:
	var w := img.get_width(); var h := img.get_height(); var band := maxi(1, JS.round_i(3.0 / 180.0 * h)); var a := maxi(0, h / 2 - band); var b := mini(h, (h + 1) / 2 + band); var r := 0.0; var g := 0.0; var u := 0.0
	for y in range(a, b):
		for x in w: var c := _at(img, srgb, x, y); r += c.r; g += c.g; u += c.b
	return [r, g, u].map(func(v: float) -> float: return JS.fixed(v / ((b - a) * w), 5).to_float())
## Where the brightest light of a map is: the middle of everything within a tenth of its peak.
static func brightest(img: Image, srgb := false) -> Array:
	var w := img.get_width(); var h := img.get_height(); var luma := PackedFloat32Array(); luma.resize(w * h); var peak := 0.0; var sx := 0.0; var sy := 0.0; var sz := 0.0
	for i in luma.size(): var c := _at(img, srgb, i % w, i / w); luma[i] = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b; peak = maxf(peak, luma[i])
	for i in luma.size():
		if luma[i] < 0.9 * peak: continue
		var az := ((i % w + 0.5) / w - 0.5) * TAU; var el := ((i / w + 0.5) / h - 0.5) * PI; var c := cos(el); sx += c * c * cos(az); sy += c * sin(el); sz += c * c * sin(az)
	var l := sqrt(sx * sx + sy * sy + sz * sz); if l == 0.0: l = 1.0
	return [sx, sy, sz].map(func(v: float) -> float: return JS.fixed(v / l, 2).to_float() + 0.0)

static var _maps := {}
## The map of an id, {} when there is none. file: the path of what the id stands for, for a file's own.
static func map(id: Variant, file := "") -> Dictionary:
	if not is_map_id(id): return {}
	if _maps.has(id): return _maps[id]
	var out := {}
	if BUILTINS.has(id): var img := Image.create_from_data(WIDTH, HEIGHT, false, Image.FORMAT_RGBAF, pixels(id).to_byte_array()); img.convert(Image.FORMAT_RGBAH); out = {"width": WIDTH, "height": HEIGHT, "image": img, "srgb": false, "horizon": horizon(img), "brightest": BUILTINS[id].brightest}
	elif file != "": out = read(FileAccess.get_file_as_bytes(file), file)
	if out.has("image"): _maps[id] = out
	return out if out.has("image") else {}
## A file's map, or {error}. Godot reads .hdr and .exr from a path only: bytes without one go through a file in user://.
static func read(b: PackedByteArray, file := "") -> Dictionary:
	var type := sniff(b); var why := problem(b.size(), type, declared(type, b)); if why != "": return {"error": why}
	var img := Image.new(); var ending: String = {TYPES[0]: "hdr", TYPES[1]: "exr"}.get(type, ""); var bad: int
	if ending == "": bad = img.load_png_from_buffer(b) if type == TYPES[2] else img.load_jpg_from_buffer(b)
	else:
		var from := file
		if from.get_extension().to_lower() != ending: from = "user://%s.%s" % [id_of(b), ending]; var f := FileAccess.open(from, FileAccess.WRITE); f.store_buffer(b); f.close()
		bad = img.load(from); if from != file: DirAccess.remove_absolute(ProjectSettings.globalize_path(from))
	if bad != OK or img.is_empty(): return {"error": "that file could not be decoded (%s)" % error_string(bad)}
	var srgb := ending == ""; img.convert(Image.FORMAT_RGBA8 if srgb else Image.FORMAT_RGBAF); img = _fit(img); img.flip_y()
	# Godot divides the bytes of a .hdr by 256, three.js by 255
	if ending == "hdr": var f := img.get_data().to_float32_array(); for i in f.size(): f[i] *= 256.0 / 255.0; img = Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBAF, f.to_byte_array())
	return {"width": img.get_width(), "height": img.get_height(), "image": img, "srgb": srgb, "horizon": horizon(img, srgb), "brightest": brightest(img, srgb)}
## At most MAX_WIDTH wide, by the smallest whole factor, each pixel the mean of those it stands for.
static func _fit(img: Image) -> Image:
	var k := ceili(img.get_width() / float(MAX_WIDTH)); if k <= 1: return img
	if img.get_format() == Image.FORMAT_RGBA8: img.resize(MAX_WIDTH, maxi(1, JS.round_i(img.get_height() * float(MAX_WIDTH) / img.get_width())), Image.INTERPOLATE_BILINEAR); return img
	var w := img.get_width() / k; var h := maxi(1, img.get_height() / k); var from := img.get_data().to_float32_array(); var wide := img.get_width(); var rows := []; rows.resize(h)
	var row := func(y: int) -> void:
		var out := PackedFloat32Array(); out.resize(w * 4)
		for i in w * 4:
			var sum := 0.0
			for j in k * k: sum += from[((y * k + j / k) * wide + i / 4 * k + j % k) * 4 + i % 4]
			out[i] = sum / (k * k)
		rows[y] = out
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(row, h)); var all := PackedFloat32Array()
	for r: PackedFloat32Array in rows: all.append_array(r)
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBAF, all.to_byte_array())
