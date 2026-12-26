extends RefCounted
## A picture's background marked by hand: strokes that take the colour they touch, an eraser that gives back, zoom, undo. Only what is marked, no window of its own.
## Ported from CozyClay 3.3.10: src/matte-editor.js.      License: AGPL-3.0-or-later (godot_clay).
## The box of the view is given in points (left, top, width, height) with `ratio` pixels to a point; pointers are told in points. picture() is what such a window shows.
signal changed(stats: Dictionary)
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const Matte := preload("res://addons/godot_clay/stage/matte.gd")
const PURPLE := [139, 92, 246]
const UNDERLAY := [26, 30, 32]
const PICTURE_SHARE := 0.38
const MAX_ZOOM := 16.0
const HISTORY := 7
const SIDE := 512                 # of the picture that is shown
const WHEEL := 1.15

var full := {}                    # the pixels, {} before load()
var shown := Vector2i.ZERO
var layer := PackedByteArray()    # 1 for what goes
var painted := 0
var zoom := 1.0
var tolerance := 0.18
var brush := 18.0
var erase := false
var box := {"left": 0.0, "top": 0.0, "width": 0.0, "height": 0.0}
var ratio := 1.0
var _centre := [0.0, 0.0]
var _past: Array[PackedByteArray] = []
var _step := -1
var _stroke := {}
var _pan := []
var _size := [1.0, 1.0]

func _init(img: Image = null, view := {}, pixel_ratio := 1.0) -> void:
	box.merge(view, true); ratio = clampf(pixel_ratio, 1.0, 3.0); if img != null: load_image(img)
func load_image(img: Image) -> void: load_pixels(Matte.pixels_of(img))
func load_pixels(pixels: Dictionary) -> void:
	full = pixels; var longer := maxi(full.width, full.height); shown = Vector2i(full.width, full.height); if longer > SIDE: var k := float(SIDE) / longer; shown = Vector2i(maxi(1, JS.round_i(full.width * k)), maxi(1, JS.round_i(full.height * k)))
	layer = PackedByteArray(); layer.resize(full.width * full.height); painted = 0; zoom = 1.0; _centre = [shown.x / 2.0, shown.y / 2.0]; _stroke = {}; _pan = []; _past = []; _step = -1; _remember(); _tell()
func can_undo() -> bool: return full.size() > 0 and _step > 0
func can_redo() -> bool: return full.size() > 0 and _step < _past.size() - 1
func stats() -> Dictionary: return {"painted": painted, "coverage": float(painted) / (full.width * full.height) if full.size() else 0.0, "zoom": zoom, "canUndo": can_undo(), "canRedo": can_redo()}

func _view() -> Array: return [maxf(1.0, JS.round_i(box.width * ratio)), maxf(1.0, JS.round_i(box.height * ratio))] if box.width > 0.0 and box.height > 0.0 else _size
## [scale, left, top] of the shown picture on the view. Where it is wider than the view, no ground shows beside it.
func _placement(view: Array) -> Array:
	var scale := minf(view[0] / shown.x, view[1] / shown.y) * zoom; var out := [scale]
	for k in 2:
		var drawn: float = shown[k] * scale
		if drawn <= view[k]: _centre[k] = shown[k] / 2.0; out.append((view[k] - drawn) / 2.0)
		else: var half: float = view[k] / 2.0 / scale; _centre[k] = clampf(_centre[k], half, shown[k] - half); out.append(view[k] / 2.0 - _centre[k] * scale)
	return out
func _tell() -> void:
	if full.size(): _size = _view(); _placement(_size)
	changed.emit(stats())
func _remember() -> void:
	_past = _past.slice(0, _step + 1); _past.append(layer.duplicate()); while _past.size() > HISTORY + 1: _past.pop_front()
	_step = _past.size() - 1
func _restore(index: int) -> bool: _step = index; layer = _past[_step].duplicate(); painted = layer.count(1); _tell(); return true
func _locate(x: float, y: float) -> Dictionary:
	var view := _view(); var place := _placement(view); var sx: float = (x - box.left) * ratio; var sy: float = (y - box.top) * ratio; var px: float = (sx - place[1]) / place[0]; var py: float = (sy - place[2]) / place[0]
	return {"view": view, "scale": place[0], "sx": sx, "sy": sy, "x": px * (float(full.width) / shown.x), "y": py * (float(full.height) / shown.y), "inside": px >= 0.0 and py >= 0.0 and px <= shown.x and py <= shown.y}
func _zoom_about(view: Array, sx: float, sy: float, factor: float) -> void:
	var before := _placement(view); var px: float = (sx - before[1]) / before[0]; var py: float = (sy - before[2]) / before[0]; zoom = clampf(zoom * factor, 1.0, MAX_ZOOM)
	var scale := minf(view[0] / shown.x, view[1] / shown.y) * zoom; _centre = [px - (sx - view[0] / 2.0) / scale, py - (sy - view[1] / 2.0) / scale]; _tell()
func _dab(x: float, y: float) -> int: _stroke.seeds.append({"x": x, "y": y}); var n := Matte.paint(layer, full, x, y, _stroke.radius, _stroke.value); painted += n if _stroke.value else -n; return n

func pointer_down(x: float, y: float, pan := false) -> void:
	if full.is_empty(): return
	var hit := _locate(x, y); if not hit.inside: return
	if pan: _pan = [x, y]; return
	_stroke = {"value": 0 if erase else 1, "before": layer.duplicate(), "seeds": [], "x": hit.x, "y": hit.y, "radius": maxf(1.0, ((brush / 2.0) * ratio / hit.scale) * (float(full.width) / shown.x))}; if _dab(hit.x, hit.y): _tell()
func pointer_move(x: float, y: float) -> void:
	if full.is_empty(): return
	if _pan.size(): var scale: float = _placement(_view())[0]; _centre[0] -= ((x - _pan[0]) * ratio) / scale; _centre[1] -= ((y - _pan[1]) * ratio) / scale; _pan = [x, y]; _tell(); return
	if _stroke.is_empty(): return
	var hit := _locate(x, y); var dx: float = hit.x - _stroke.x; var dy: float = hit.y - _stroke.y; var steps := maxi(1, ceili(V64.hyp(dx, dy) / maxf(1.0, _stroke.radius * 0.4))); var n := 0
	for i in range(1, steps + 1): n += _dab(_stroke.x + (dx * i) / steps, _stroke.y + (dy * i) / steps)
	_stroke.x = hit.x; _stroke.y = hit.y; if n: _tell()
## The end of a stroke: the colour it touched grows as the automatic way does. The eraser gives back only what was marked before it.
func pointer_up() -> void:
	if full.size() and _stroke.size():
		var s := _stroke; _stroke = {}; var grown := Matte.background(full, s.seeds, tolerance, s.before if s.value == 0 else null); for i in grown.size(): if grown[i]: layer[i] = s.value
		if layer != s.before: painted = layer.count(1); _remember(); _tell()
	_pan = []
func wheel(x: float, y: float, up: bool) -> void: if full.size(): var hit := _locate(x, y); _zoom_about(hit.view, hit.sx, hit.sy, WHEEL if up else 1.0 / WHEEL)
func zoom_by(factor: float) -> void: if full.size(): var v := _view(); _zoom_about(v, v[0] / 2.0, v[1] / 2.0, factor)
func fit() -> void: zoom = 1.0; _centre = [shown.x / 2.0, shown.y / 2.0]; _tell()
func set_mask(mask: PackedByteArray, w: int, h: int) -> bool:
	if full.is_empty() or w != full.width or h != full.height or mask.size() != layer.size(): return false
	for i in mask.size(): layer[i] = 1 if mask[i] else 0
	painted = layer.count(1); _remember(); _tell(); return true
## Marks the background by itself; how many pixels were not marked before.
func auto_detect(value: Variant = null) -> int:
	if full.is_empty(): return 0
	if value != null: set_tolerance(value)
	var grown := Matte.background(full, null, tolerance); var added := 0; for i in grown.size(): if grown[i] and not layer[i]: layer[i] = 1; added += 1
	painted += added; if added: _remember()
	_tell(); return added
func set_tolerance(v: float) -> void: tolerance = clampf(v, 0.01, 0.9)
func set_brush(v: float) -> void: brush = clampf(v if v else 2.0, 2.0, 200.0)
func clear() -> void: if full.size(): layer.fill(0); painted = 0; _remember(); _tell()
func undo() -> bool: return _restore(_step - 1) if can_undo() else false
func redo() -> bool: return _restore(_step + 1) if can_redo() else false
## What Matte.cut_out takes, or null when nothing is marked.
func options() -> Variant: return null if full.is_empty() or painted == 0 else {"mask": layer.duplicate(), "maskWidth": full.width, "maskHeight": full.height}
## The picture as it is shown, what goes in violet, and where it lies on the view: {image, scale, left, top}.
func picture() -> Dictionary:
	var img := Matte.to_image(full); if shown != img.get_size(): img.resize(shown.x, shown.y, Image.INTERPOLATE_BILINEAR)
	var from := img.get_data(); var sx := float(full.width) / shown.x; var sy := float(full.height) / shown.y
	for y in shown.y:
		var row: int = mini(full.height - 1, floori(y * sy)) * full.width
		for x in shown.x:
			var i := (y * shown.x + x) * 4; var a := from[i + 3] / 255.0; var gone := layer[row + mini(full.width - 1, floori(x * sx))] == 1
			for c in 3: var v := _clamped(from[i + c] * a + UNDERLAY[c] * (1.0 - a)); from[i + c] = _clamped(v * PICTURE_SHARE + PURPLE[c] * (1.0 - PICTURE_SHARE)) if gone else v
			from[i + 3] = 255
	var place := _placement(_view()); return {"image": Image.create_from_data(shown.x, shown.y, false, Image.FORMAT_RGBA8, from), "scale": place[0], "left": place[1], "top": place[2]}
## As a byte array of the browser rounds: half to the even one.
static func _clamped(v: float) -> int: var f := floori(v); var d := v - f; return clampi(f + (1 if d > 0.5 or d == 0.5 and f % 2 == 1 else 0), 0, 255)
