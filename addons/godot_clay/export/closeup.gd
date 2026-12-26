extends RefCounted
## A close-up of one to four things: three pictures side by side from cameras of their own (three-quarter, the longer of front and side, top), with a plain figure
## beside them for size. Which things, where the cameras and the figure stand, what is written on it.
## Ported from CozyClay 3.3.10: src/closeup-framing.js, src/studio-closeup.js (without its drawing).   License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const MOST := 4
const PANE := {"width": 420, "height": 480}
const FOV := 30.0
const MARGIN := 1.1
const PAD := 0.02
const LEAST := 0.08
const HALF := 0.28          # of the figure, across
const GAP := 0.12
const TALL := 1.653          # metres, a figure of size 1 with its arms down (CozyClay's cube figure)
const LABELS := {"three-quarter": "three-quarter", "front": "front", "side": "side (from +x)", "top": "top (front down)"}

static func _fail(code: String, message: String) -> Dictionary: return {"error": message, "code": code}
## The things asked for (args.targets, else what the last command touched) with all that hangs off them: {targets, ids} or {error, code}.
static func targets(args: Dictionary, state: Dictionary, touched := []) -> Dictionary:
	var things: Array = JS.list(state.get("objects")); var there := func(id: Variant) -> bool: return Rec.index(things, id) >= 0
	var asked: Array = args.targets if args.get("targets") != null else touched.filter(there).slice(0, MOST)
	if asked.is_empty(): return _fail("INVALID_ARGUMENT", "visual \"closeup\" frames objects: send targets with 1 to 4 object ids.")
	if asked.size() > MOST: return _fail("INVALID_ARGUMENT", "visual \"closeup\" frames at most %d objects at once; %d were sent." % [MOST, asked.size()])
	for id: Variant in asked:
		if Rec.index(JS.list(state.get("characters")), id) >= 0: return _fail("INVALID_ARGUMENT", "visual \"closeup\" frames objects; %s is a character (a contact_sheet with views frames a character)." % JS.text(id))
		if not there.call(id): return _fail("STALE_TARGET", "visual \"closeup\": no object %s in this scene." % JS.text(id))
	var ids := {}
	for id: String in asked:
		ids[id] = true
		for o: Dictionary in Things.descendants(things, id): ids[o.id] = true
	return {"targets": asked, "ids": ids.keys()}
## Where the figure stands in a view, clear of the box {min: [x, y, z], max}.
static func spot(box: Dictionary, view := "three-quarter") -> Array:
	var off := GAP + HALF
	if view == "side": return [(box.min[0] + box.max[0]) / 2.0, 0.0, box.max[2] + off]
	return [box.min[0] - off, 0.0, (box.min[2] + box.max[2]) / 2.0 if view == "front" else box.max[2] + off]
static func _corners(a: Array, b: Array) -> Array:
	var out := []
	for x: float in [a[0], b[0]]: for y: float in [a[1], b[1]]: for z: float in [a[2], b[2]]: out.append([x, y, z])
	return out
## A camera that looks along -back and holds every point.
static func _fit(name: String, points: Array, back: Array, hint: Array, aspect: float) -> Dictionary:
	var right := V64.unit(V64.cross(hint, back)); var up := V64.cross(back, right); var mid := [0.0, 0.0, 0.0]
	for p: Array in points: mid = V64.add(mid, p)
	mid = V64.scale(mid, 1.0 / points.size()); var along := func(axis: Array) -> Array: return points.map(func(p: Array) -> float: return V64.dot(V64.sub(p, mid), axis))
	var xs: Array = along.call(right); var ys: Array = along.call(up); var zs: Array = along.call(back); var cx: float = (xs.min() + xs.max()) / 2.0; var cy: float = (ys.min() + ys.max()) / 2.0; var slope := tan(FOV / 2.0 * PI / 180.0); var far := -INF; var around := 0.0
	for i in points.size(): far = maxf(far, zs[i] + MARGIN * maxf(maxf(absf(xs[i] - cx) + PAD, LEAST) / aspect, maxf(absf(ys[i] - cy) + PAD, LEAST)) / slope); around = maxf(around, V64.ln(V64.sub(points[i], mid)))
	var target := V64.add(mid, V64.add(V64.scale(right, cx), V64.scale(up, cy)))
	return {"name": name, "eye": V64.add(target, V64.scale(back, far)), "target": target, "quaternion": V64.quat_of(PackedFloat64Array([right[0], up[0], back[0], right[1], up[1], back[1], right[2], up[2], back[2]])), "fovDeg": FOV,
		"near": maxf(0.01, minf(0.1, (far - zs.max()) * 0.5)), "far": maxf(100.0, far + (zs.max() - zs.min()) + around * 4.0)}
static func _look(yaw: float, up: float) -> Array: return [sin(V64.rad(yaw)) * cos(V64.rad(up)), sin(V64.rad(up)), cos(V64.rad(yaw)) * cos(V64.rad(up))]
## The three cameras: [{name, eye, target, quaternion, fovDeg, near, far}].
static func cameras(box: Dictionary, aspect: float = float(PANE.width) / PANE.height, tall := TALL) -> Array:
	var size: Array = V64.sub(box.max, box.min); var strip := minf(2.0 * HALF, maxf(0.2, size.max() / 2.0)); var top := minf(tall, maxf(box.max[1], 0.25))
	# of the figure only the side toward the box: a small thing stands by an arm and a shin
	var seen := func(view: String) -> Array:
		var at := spot(box, view); var toward := [0.0, -1.0] if view == "side" else [1.0, 0.0 if view == "front" else -1.0]
		var span := func(c: float, k: float) -> Array: var a := c + k * (HALF - strip); var b := c + k * HALF; return [minf(a, b), maxf(a, b)] if k else [c - HALF, c + HALF]
		var x: Array = span.call(at[0], toward[0]); var z: Array = span.call(at[2], toward[1]); return _corners(box.min, box.max) + _corners([x[0], 0.0, z[0]], [x[1], top, z[1]])
	var second := "front" if size[0] >= size[2] else "side"; var level := [0.0, 1.0, 0.0]
	return [_fit("three-quarter", seen.call("three-quarter"), _look(35.0, 20.0), level, aspect), _fit(second, seen.call(second), _look(0.0, 8.0) if second == "front" else _look(90.0, 8.0), level, aspect), _fit("top", _corners(box.min, box.max), level, [0.0, 0.0, -1.0], aspect)]
## What is written on it, as marks (see storyboard.gd).   wide: func(text) -> its width in pixels
static func drawn(names: Array, tall: float, wide: Callable) -> Array:
	var out := []
	for i in names.size():
		var x: int = i * PANE.width; var text: String = LABELS[names[i]] + ("" if names[i] == "top" else ", figure %s m" % JS.fixed(tall, 2))
		out += [{"do": "rect", "color": "rgba(0,0,0,0.55)", "at": [x + 6, 6, wide.call(text) + 12, 20]}, {"do": "text", "text": text, "color": "#fff", "at": [x + 12, 21], "align": "left", "base": "alphabetic", "size": 13, "weight": 600}]
		if i: out.append({"do": "rect", "color": "#16181d", "at": [x - 1, 0, 2, PANE.height]})
	return out
## What the picture shows, in numbers.
static func said(found: Dictionary, box: Dictionary, names: Array, frame: int, tall := TALL) -> Dictionary:
	var r := func(v: Array) -> Array: return v.map(func(x: float) -> float: return JS.round_i(x * 100.0) / 100.0)
	var at := {}
	for n: String in names: if n != "top": at[n] = r.call(spot(box, n))
	return {"kind": "closeup", "targets": found.targets, "drawn": found.ids, "views": names, "layout": "%dx1, left to right" % names.size(), "frame": frame, "bounds": {"min": r.call(box.min), "max": r.call(box.max), "size": r.call(V64.sub(box.max, box.min))}, "figure": {"heightM": tall, "at": at}}
