extends RefCounted
## The plan of a scene from above: a metre grid, things with their outline, people with where they face, every shot's camera with what it sees, the line between
## two people and what stands in the way; first as shapes in metres, then as marks to draw (see storyboard.gd).
## Ported from CozyClay 3.3.10: src/plan-diagram.js.   License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Cuts := preload("res://addons/godot_clay/shots/cuts.gd")
const Framing := preload("res://addons/godot_clay/shots/framing.gd")
const Meta := preload("res://addons/godot_clay/export/shot_meta.gd")
const MARGIN := 1.5
const MOST := 30.0          # metres across
const LEAST := 6.0
const BODY := 0.3
const SIGHT := 3.0
const FOV := 40.0
const SIDES := {"left": "L", "right": "R", "on-axis": "on-axis"}
const HUES := ["#c9a46a", "#a8c47a", "#d39a8c", "#8fb7c9", "#c0a0d0", "#d6c06a"]
const LEGEND := [["character", "#6ea8e0"], ["object", "#d8c39a"], ["camera (filled: current shot)", "#d64034"], ["action line", "#3c7d3a"], ["blocked sight line", "#e0241b"]]

static func _mm(v: float) -> float: return JS.round_i(v * 1000.0) / 1000.0
static func _flat(x: float, z: float) -> Dictionary: return {"x": _mm(x), "z": _mm(z)}
static func _n(o: Dictionary, key: String, other: float) -> float: return float(Rec.opt(o, key, other))
static func _root(o: Dictionary, things: Array) -> Dictionary:
	var at := o
	for i in 64:
		var up: Variant = Rec.find(things, at.parent) if JS.truthy(at.get("parent")) else null
		if up == null: break
		at = up
	return at
static func _half(o: Dictionary) -> Array: var f: Dictionary = JS.dict(o.get("footprint")); return [_n(f, "width", 0.0) * _n(o, "scaleX", 1.0), _n(f, "depth", 0.0) * _n(o, "scaleZ", 1.0)]
static func _outline(o: Dictionary) -> Array:
	var size := _half(o); var w: float = size[0] / 2.0; var d: float = size[1] / 2.0; var yaw := _n(o, "rot", 0.0) * PI / 180.0; var c := cos(yaw); var s := sin(yaw)
	return [[-w, -d], [w, -d], [w, d], [-w, d]].map(func(p: Array) -> Dictionary: return _flat(o.x + p[0] * c + p[1] * s, o.z - p[0] * s + p[1] * c))
static func _hue(id: String) -> String:
	var sum := 0
	for i in id.length(): var c := id.unicode_at(i); sum += c if c < 0x10000 else 0xD800 + ((c - 0x10000) >> 10)
	return HUES[sum % HUES.size()]
static func _box(points: Array) -> Dictionary:
	var out := {"min": {"x": INF, "z": INF}, "max": {"x": -INF, "z": -INF}}
	for p: Dictionary in points: for a: String in ["x", "z"]: out.min[a] = minf(out.min[a], p[a]); out.max[a] = maxf(out.max[a], p[a])
	return out
## state: that of framing.gd. o: {width, height, currentShotId, aspect, sight: whether to look for what stands in the way} -> {width, height, scale, perMetre, view, currentShotId, primitives}
static func layout(state: Dictionary, o := {}) -> Dictionary:
	var width: float = o.get("width", 1280); var height: float = o.get("height", 720); var aspect: float = o.get("aspect", 16.0 / 9.0); var all: Array = state.objects; var shown := func(e: Dictionary) -> bool: return not Things.is_hidden(e, all, state.characters)
	var shots := JS.sorted_by(JS.list(JS.field(state.get("shotDocument"), "shots")), func(s: Dictionary) -> float: return s.startFrame); var now: Variant = o.currentShotId if o.get("currentShotId") != null else Rec.id_of(Cuts.at(shots, Rec.opt(state, "frame", 0))); var out := []
	# the widest first, so that a ground never covers what stands on it; what is carried has no place of its own on the floor
	for t: Dictionary in JS.sorted_by(all.filter(func(e: Dictionary) -> bool: return shown.call(e) and not JS.truthy(e.get("attach"))), func(e: Dictionary) -> float: var s := _half(e); return -s[0] * s[1]):
		var root := _root(t, all); var grouped: bool = root.id != t.id or all.any(func(c: Dictionary) -> bool: return c.get("parent") == t.id)
		out.append({"kind": "object", "id": t.id, "label": t.name if JS.truthy(t.get("name")) else t.id, "center": _flat(t.x, t.z), "corners": _outline(t), "groupId": root.id if grouped else null, "fill": _hue(root.id) if grouped else "#d8c39a"})
	for c: Dictionary in state.characters.filter(shown):
		var yaw := _n(c, "rot", 0.0) * PI / 180.0; out.append({"kind": "character", "id": c.id, "label": Meta.name_of(c), "x": _mm(c.x), "z": _mm(c.z), "radius": BODY, "facing": _flat(sin(yaw), cos(yaw))})
	for i in shots.size(): out += _camera(shots[i], i, shots[i].id == now, aspect, state, o.get("sight", true))
	var spots := func(things: bool) -> Array:
		var list := []
		for p: Dictionary in out:
			if p.kind == "object" and things: list.append(p.center); list += p.corners
			elif p.kind == "character": list.append(p)
			elif p.kind == "camera": list.append(p.position)
		return list
	var every: Array = spots.call(true); var acting: Array = spots.call(false); var box := _box(every if every.size() else [{"x": 0.0, "z": 0.0}]); var shape := width / height
	var across: float = box.max.x - box.min.x + 2.0 * MARGIN; var deep := maxf(box.max.z - box.min.z + 2.0 * MARGIN, LEAST)
	if across / deep < shape: across = deep * shape
	else: deep = across / shape
	var cap := minf(1.0, MOST / maxf(across, deep)); across *= cap; deep *= cap
	if cap < 1.0 and acting.size(): box = _box(acting)
	var x: float = (box.min.x + box.max.x) / 2.0; var z: float = (box.min.z + box.max.z) / 2.0; var view := {"minX": x - across / 2.0, "maxX": x + across / 2.0, "minZ": z - deep / 2.0, "maxZ": z + deep / 2.0}; var grid := {"kind": "grid", "stepM": 1, "labelStepM": 2}
	for k: String in view: grid[k] = _mm(view[k])
	return {"width": width, "height": height, "scale": _mm(width / across), "perMetre": width / across, "view": view, "currentShotId": now, "primitives": [grid] + out}
static func _camera(shot: Dictionary, i: int, current: bool, aspect: float, state: Dictionary, sight: bool) -> Array:
	var cam: Variant = Framing._camera_of(shot, state)
	if cam == null: return []
	var keys: Array = JS.list(shot.get("cameraKeys")); var fov: Variant = JS.field(JS.field(keys[0], "framing"), "fovDeg") if keys.size() else null; var half := atan(tan(float(fov if fov != null else FOV) * PI / 360.0) * aspect); var at: Dictionary = cam.position; var to: Dictionary = cam.lookAt; var heading := atan2(to.x - at.x, to.z - at.z)
	var edge := func(a: float) -> Dictionary: return _flat(at.x + sin(a) * SIGHT, at.z + cos(a) * SIGHT)
	var entry := {"kind": "camera", "shotId": shot.id, "label": "S%d" % (i + 1), "current": current, "position": _flat(at.x, at.z), "lookAt": _flat(to.x, to.z), "halfFovRad": _mm(half), "frustum": [edge.call(heading - half), edge.call(heading + half)], "cameraSide": null}; var out := [entry]
	if not current: return out
	var ids: Array = JS.list(shot.get("subjectIds")); var two := Framing.pair(ids, at, state)
	if two.size() == 2:
		var a: Dictionary = two[0]; var b: Dictionary = two[1]; entry.cameraSide = SIDES.get(Framing.side(a, b, at))
		out.append({"kind": "actionLine", "shotId": shot.id, "subjectIds": [a.id, b.id], "a": _flat(a.x, a.z), "b": _flat(b.x, b.z), "distanceM": _mm(sqrt((b.x - a.x) * (b.x - a.x) + (b.z - a.z) * (b.z - a.z))), "cameraSide": entry.cameraSide})
	for who: Dictionary in Framing.leading(ids, state) if sight else []:
		var box: Variant = Framing.world_box(who, state)
		for hit: Dictionary in Framing._hiders(who, at, state, box) if box != null else []:
			var by: Variant = Rec.find(state.objects, hit.byObjectId)
			out.append({"kind": "occluder", "shotId": shot.id, "subjectId": hit.subjectId, "byObjectId": hit.byObjectId, "corners": _outline(by) if by != null and not JS.truthy(by.get("attach")) else [], "segment": {"from": _flat(at.x, at.z), "to": _flat((box.min.x + box.max.x) / 2.0, (box.min.z + box.max.z) / 2.0)}})
	return out

static func _short(label: String) -> String: return Rec.cut(label, 23) + "…" if Rec.units(label) > 24 else label
## The plan as marks over a picture of its width and height.
static func drawn(l: Dictionary) -> Array:
	var out := []; var view: Dictionary = l.view; var per: float = l.perMetre; var w: float = l.width; var h: float = l.height; var px := func(p: Dictionary) -> Array: return [(p.x - view.minX) * per, (p.z - view.minZ) * per]
	var line := func(points: Array, color: String, wide: float, more := {}) -> void: var m := {"do": "line", "color": color, "width": wide, "points": points}; m.merge(more); out.append(m)
	var area := func(points: Array, color: String) -> void: out.append({"do": "fill", "color": color, "points": points})
	var disc := func(at: Array, r: float, fill: String, edge: String, wide: float) -> void:
		if fill != "": out.append({"do": "fill", "color": fill, "circle": [at[0], at[1], r]})
		if edge != "": out.append({"do": "line", "color": edge, "width": wide, "circle": [at[0], at[1], r]})
	var text := func(t: String, x: float, y: float, color: String, align := "left") -> void: out.append({"do": "text", "text": t, "color": color, "at": [x, y], "align": align, "base": "middle", "size": 13, "weight": 500, "halo": [3, "rgba(250, 248, 242, 0.9)"]})
	out.append({"do": "rect", "color": "#f7f5ef", "at": [0, 0, w, h]})
	for p: Dictionary in l.primitives:
		match p.kind:
			"grid":
				for x in range(ceili(view.minX), floori(view.maxX) + 1):
					var at: float = px.call({"x": x, "z": 0})[0]; line.call([[at, 0], [at, h]], "#9a968c" if x == 0 else "#e8e5dc" if x % 2 else "#d9d5ca", 1.5 if x == 0 else 1.0)
					if x % 2 == 0: text.call("x %d" % x, at + 3, h - 10, "#6d695f")
				for z in range(ceili(view.minZ), floori(view.maxZ) + 1):
					var at: float = px.call({"x": 0, "z": z})[1]; line.call([[0, at], [w, at]], "#9a968c" if z == 0 else "#e8e5dc" if z % 2 else "#d9d5ca", 1.5 if z == 0 else 1.0)
					if z % 2 == 0: text.call("z %d" % z, 4, at - 8, "#6d695f")
				var o: Array = px.call({"x": 0, "z": 0}); disc.call(o, 5, "", "#5c584f", 2); text.call("0", o[0] + 8, o[1] + 10, "#5c584f")
			"object":
				var c: Array = p.corners.map(px); var at: Array = px.call(p.center)
				if range(4).any(func(i: int) -> bool: return p.corners[i].x != p.corners[(i + 2) % 4].x or p.corners[i].z != p.corners[(i + 2) % 4].z): area.call(c, p.fill); line.call(c, "#8a7350", 1.5, {"closed": true})
				text.call(_short(p.label), at[0], at[1], "#4a3b22", "center")
			"character":
				var at: Array = px.call(p); var r: float = p.radius * l.scale; var f: Array = px.call({"x": p.x + p.facing.x * (p.radius + 0.35), "z": p.z + p.facing.z * (p.radius + 0.35)}); var head := atan2(f[1] - at[1], f[0] - at[0])
				disc.call(at, r, "#6ea8e0", "#2f6aa8", 2); line.call([at, f], "#2f6aa8", 2)
				area.call([f, [f[0] - 8 * cos(head - 0.5), f[1] - 8 * sin(head - 0.5)], [f[0] - 8 * cos(head + 0.5), f[1] - 8 * sin(head + 0.5)]], "#2f6aa8")
				# the name stands behind: two who face each other keep theirs apart
				var behind := -1 if p.facing.x >= 0.0 else 1; text.call(_short(p.label), at[0] + behind * (r + 4), at[1] - r - 6, "#1f4f80", "right" if behind < 0 else "left")
			"camera":
				var at: Array = px.call(p.position); var cone: Array = [at] + p.frustum.map(px); var edge := "#d64034" if p.current else "#7d7a73"
				area.call(cone, "rgba(214, 64, 52, 0.22)" if p.current else "rgba(120, 120, 120, 0.14)"); line.call(cone, edge, 2.0 if p.current else 1.25, {"closed": true}); line.call([at, px.call(p.lookAt)], edge, 1)
				disc.call(at, 6, "#d64034" if p.current else "#ffffff", "" if p.current else edge, 1); text.call("%s (%s)" % [p.label, p.cameraSide] if p.cameraSide != null else p.label, at[0] + 9, at[1] + 12, "#b02d22" if p.current else "#55524b")
			"actionLine":
				var a: Array = px.call(p.a); var b: Array = px.call(p.b); line.call([a, b], "#3c7d3a", 2, {"dash": [8, 6]}); text.call(JS.fixed(p.distanceM, 2) + " m", (a[0] + b[0]) / 2, (a[1] + b[1]) / 2 - 12, "#2d5f2b", "center")
			"occluder":
				if p.corners.size(): line.call(p.corners.map(px), "#e0241b", 3, {"closed": true})
				line.call([px.call(p.segment.from), px.call(p.segment.to)], "#e0241b", 2)
	var lx := w - 236; var ly := 12; var box := [lx, ly, 224, LEGEND.size() * 20 + 12]
	out += [{"do": "rect", "color": "rgba(255, 255, 255, 0.92)", "at": box}, {"do": "frame", "color": "#c9c4b8", "width": 1, "at": box}]
	for i in LEGEND.size(): out += [{"do": "rect", "color": LEGEND[i][1], "at": [lx + 10, ly + 12 + i * 20, 14, 10]}, {"do": "text", "text": LEGEND[i][0], "color": "#333", "at": [lx + 32, ly + 17 + i * 20], "align": "left", "base": "middle", "size": 13, "weight": 500}]
	return out
