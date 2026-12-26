extends RefCounted
## Film formats and lenses: what part of the film a picture of this shape uses, and the angle a lens sees on it.
## Ported from CozyClay 3.3.10: src/shot.js (the lens part), src/shot-lens.js, src/shot-frame.js, src/shot-guides.js, SHOT_ASPECT_PRESETS of src/stage-startup-defaults.js.
## License: AGPL-3.0-or-later (godot_clay).
## cam_math.gd knows only a 36 mm wide film and 16:9; for that pair both give the same.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const FORMATS := {
	"super16": {"id": "super16", "label": "Super 16", "widthMm": 12.52, "heightMm": 7.41}, "super35": {"id": "super35", "label": "Super 35", "widthMm": 24.89, "heightMm": 18.66},
	"fullFrame": {"id": "fullFrame", "label": "Full Frame", "widthMm": 36.0, "heightMm": 24.0}, "65mm": {"id": "65mm", "label": "65mm", "widthMm": 52.63, "heightMm": 23.01}}
const FORMAT := "fullFrame"
const ASPECT := 16.0 / 9.0
## The shapes of a delivered picture and the size each is drawn in.
const ASPECTS := {"16:9": 16.0 / 9.0, "2.39:1": 2.39, "9:16": 9.0 / 16.0, "1:1": 1.0, "4:3": 4.0 / 3.0, "12:7": 12.0 / 7.0, "fal 480P": 832.0 / 480.0}
const SIZES := {"16:9": [1920, 1080], "2.39:1": [2390, 1000], "9:16": [1080, 1920], "1:1": [1080, 1080], "4:3": [1440, 1080], "12:7": [1536, 896], "fal 480P": [1664, 960]}
const PRIMES := [14, 18, 24, 28, 35, 50, 85, 100, 135]

static func aspect_ratio(name: Variant) -> float: return ASPECTS[name] if name is String and ASPECTS.has(name) else ASPECT
static func format(id: Variant) -> Dictionary: return FORMATS[id] if id is String and FORMATS.has(id) else FORMATS[FORMAT]
## The height in mm that a picture of this shape uses: a narrow one keeps the full height, a wide one loses top and bottom.
static func used_height(id: Variant = FORMAT, aspect: Variant = ASPECT) -> float:
	var f := format(id); return minf(f.heightMm, f.widthMm / (float(aspect) if JS.is_num(aspect) and aspect > 0.0 else ASPECT))
## fov: how much the lens sees from top to bottom, in radians.
static func fov_to_mm(fov: float, id: Variant = FORMAT, aspect: Variant = ASPECT) -> float: return used_height(id, aspect) / (2.0 * V64.tn(fov / 2.0))
static func mm_to_fov(mm: float, id: Variant = FORMAT, aspect: Variant = ASPECT) -> float: return 2.0 * V64.at2(used_height(id, aspect) / (2.0 * mm), 1.0)
static func nearest_prime(fov: float, id: Variant = FORMAT, aspect: Variant = ASPECT) -> int:
	var exact := fov_to_mm(fov, id, aspect); var best: int = PRIMES[0]
	for mm: int in PRIMES: if absf(mm - exact) < absf(best - exact): best = mm
	return best

## The largest part of a rectangle {x, y, w, h} with this shape, in its middle.
static func fit(rect: Dictionary, aspect: float) -> Dictionary:
	var w: float = rect.w; var h := w / aspect
	if h > rect.h: h = rect.h; w = h * aspect
	return {"x": rect.x + (rect.w - w) / 2.0, "y": rect.y + (rect.h - h) / 2.0, "w": w, "h": h}

const GUIDES := ["off", "thirds", "golden", "center", "safe"]
static func next_guide(mode: Variant) -> String: return GUIDES[(GUIDES.find(mode) + 1) % GUIDES.size()]
## Lines and frames to compose by, in hundredths of the picture: {lines: [{x1, y1, x2, y2}], rects: [{x, y, width, height, kind}]}.
static func guide(mode: Variant) -> Dictionary:
	var line := func(a: float, b: float, c: float, d: float) -> Dictionary: return {"x1": a, "y1": b, "x2": c, "y2": d}
	var split := func(lo: float, hi: float) -> Dictionary: return {"lines": [line.call(lo, 0.0, lo, 100.0), line.call(hi, 0.0, hi, 100.0), line.call(0.0, lo, 100.0, lo), line.call(0.0, hi, 100.0, hi)], "rects": []}
	var golden := 100.0 * (1.0 - 1.0 / 1.61803398875)
	match mode:
		"thirds": return split.call(100.0 / 3.0, 200.0 / 3.0)
		"golden": return split.call(golden, 100.0 - golden)
		"center": return {"lines": [line.call(50.0, 0.0, 50.0, 100.0), line.call(0.0, 50.0, 100.0, 50.0), line.call(0.0, 0.0, 100.0, 100.0), line.call(100.0, 0.0, 0.0, 100.0)], "rects": []}
		"safe": return {"lines": [], "rects": [{"x": 5.0, "y": 5.0, "width": 90.0, "height": 90.0, "kind": "action"}, {"x": 10.0, "y": 10.0, "width": 80.0, "height": 80.0, "kind": "title"}]}
	return {"lines": [], "rects": []}
