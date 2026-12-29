extends RefCounted
## A film in few words, for somebody who writes it in one go: `extends "res://demo/cozy/kit/sketch.gd"` and a func scene() that calls what is below.
## guide.txt says it shortly, for an agent.
## The idea (send the body, short words, look at once) is that of CozyClay 4.0's scene guide (AGPL-3.0-or-later); the code is ours. License:
## AGPL-3.0-or-later (godot_clay).
## Everything ends in the same set and the same film Dictionary as film(s) of README.md, so both ways draw alike. Metres, degrees, y is a thing's underside.
const Town := preload("res://demo/cozy/kit/town.gd")

var s: Town                    # the whole set builder: s.tree(..), s.house(..), s.effect(..)
var _film := {"frames": 120, "look": "clay", "floor": false, "shots": [], "cast": {}, "move": {}, "levels": {}, "show": {}}
var _frames_of := {}           # {id: where a group stands}: what is made in it is given in its frame
var _cuts := []                # [[from, Callable]]
var _strength := {}            # {id: Callable}
var _dice := RandomNumberGenerator.new()
var _bumps := FastNoiseLite.new()

func scene() -> void: pass
func draw(set_of: Town) -> Dictionary:
	s = set_of; _dice.seed = 7; _bumps.seed = 7; _bumps.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC; _bumps.frequency = 1.0; _bumps.fractal_octaves = 3
	scene(); var n: int = _film.frames; _cuts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in _cuts.size():
		var from: int = _cuts[i][0]; var to: int = _cuts[i + 1][0] if i + 1 < _cuts.size() else n; var what: Variant = _cuts[i][1]
		if what is Dictionary: _film.shots.append(what.merged({"from": from})); continue
		var keys := []
		for f in range(from, maxi(to, from + 1)):
			var c: Variant = what.call(f, (f - from) / maxf(1.0, to - from - 1.0))
			if not c is Array or c.size() < 6: s.said.append("shot from %d: give [x,y,z, tx,ty,tz, mm, roll], not %s" % [from, str(c)]); break
			keys.append({"f": f, "pos": c.slice(0, 3), "aim": c.slice(3, 6), "mm": c[6] if c.size() > 6 else 35.0, "roll": c[7] if c.size() > 7 else 0.0})
		if keys.size(): _film.shots.append({"from": from, "ease": "linear", "keys": keys})
	for id: String in _strength: _film.levels[id] = range(n).map(func(f: int) -> Array: return [f, float(_strength[id].call(f))])
	var made := _film; _film = {}; _cuts = []; _strength = {}; return made          # their functions hold this object: it must not hold them

# ------------------------------------------------------------------ the film
func length(frames: int) -> void: _film.frames = frames
## Any word of a film (README.md): film({"look": "toon"}).
func film(words: Dictionary) -> void: _film.merge(words, true)
## how(f, u) -> [x,y,z, tx,ty,tz, mm, roll], u running 0..1 through the shot; or a shot of README.md: {"mm", "pos", "aim": "sam:Head"}, {"follow": {..}}.
func shot(from: int, how: Variant) -> void: _cuts.append([from, how])
## "indoor" (dark but for your lamps, `level` of soft light from all around, in the colour of `back`) or a sky: day overcast golden dusk night studio. o:
## level, back, color, from [x, y, z], sun, haze 0..1.
func light(kind := "day", o := {}) -> void:
	var l := {"preset": kind}; var key := {}
	if kind == "indoor":
		var back := Color.html(o.get("back", "#2a2622")); var soft: Color = back.lerp(Color(back.v, back.v, back.v), 0.4)
		soft = soft / maxf(soft.v, 0.01) * 0.62; soft.a = 1.0
		l = {"preset": "night", "sky": "#" + back.darkened(0.8).to_html(false), "skyTop": "#000000", "ambient": minf(8.0 * float(o.get("level", 0.3)), 3.0),
				"exposure": maxf(1.0, 8.0 * float(o.get("level", 0.3)) / 3.0), "envLight": 0.0, "fill": 0.0, "hemiSky": "#" + soft.to_html(false),
				"hemiGround": "#" + soft.darkened(0.45).to_html(false), "ao": 0.8}
		key.intensity = float(o.get("sun", 0.0))
	elif o.has("level"): l.exposure = o.level
	if o.has("sun"): key.intensity = o.sun
	if o.has("color"): key.color = o.color
	if o.has("from"): key.merge(Town.xyz(Town.v3(o.from)))
	l.fog = float(o.get("haze", 0.0)) if o.has("haze") or kind == "indoor" else null; if l.fog == null: l.erase("fog")
	_film.light = l; _film.keyLight = key

# ------------------------------------------------------------------ surfaces
## A paint: a colour and what differs from plain clay. o: material, finish, opacity, glow (a number, or {color, intensity, halo}), mottle (a second colour
## in stains, or {color, much, size, grain}), size, grain.
func mat(color: Variant, o := {}) -> Dictionary: return {"color": color}.merged(o)
func _paint(m: Variant, more: Dictionary) -> Array:
	var d: Dictionary = (m as Dictionary).duplicate() if m is Dictionary else {"color": m}; var color: String = Town.hex(d.color); d.erase("color")
	var stain := {}
	if d.has("mottle") or d.has("grain"):
		var t: Variant = d.get("mottle", color)
		stain = (t.duplicate() if t is Dictionary else {"color": Town.hex(t)}).merged({"size": d.get("size", 0.4), "grain": d.get("grain", 0.0)})
	for k: String in ["mottle", "grain", "size"]: d.erase(k)
	if d.get("glow") is float or d.get("glow") is int: d.glow = {"color": color, "intensity": d.glow, "halo": 0.6}
	return [color, d.merged(more, true), stain]

# ------------------------------------------------------------------ things
## In the frame of the group `up` ("" or null: the world), runs one call of the set builder.
func _in(up: Variant, make: Callable) -> String:
	var was := s.base; if up is String and _frames_of.has(up): s.base = _frames_of[up]
	elif up is String and up != "": s.said.append("no group called '%s': make it with group() first" % up)
	var id: String = make.call(); s.base = was; return id
func _made(up: Variant, kind: String, size: Array, m: Variant, x: float, y: float, z: float, more: Dictionary) -> String:
	var p := _paint(m, more); var o: Dictionary = p[1]; var name: String = o.get("name", kind); o.erase("name"); if up is String and up != "": o.parent = up
	var id := _in(up, func() -> String: return s.add({"box": "cube", "ball": "sphere", "cyl": "cylinder", "cone": "cone", "sheet": "plane"}[kind], name, [x,
			y, z], size, p[0], o))
	if id != "" and p[2].size(): s.thing(id).mottle = p[2]
	return id
## A node to hang things on. They are placed in its frame and go where it goes.
func group(name: String, up: Variant = "", x := 0.0, y := 0.0, z := 0.0, yaw := 0.0) -> String:
	var id := _in(up, func() -> String: return s.group(name, [x, y, z], {"rot": yaw}.merged({"parent": up} if up is String and up != "" else {})))
	_frames_of[id] = (_frames_of[up] if up is String and _frames_of.has(up) else Transform3D()) * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), Vector3(x, y, z))
	return id
## Below, (x, y, z) is the middle of the underside; more: name, rot (yaw or [x, y, z]), mid (y is the middle instead), hidden.
func box(up: Variant, size: Array, m: Variant, x := 0.0, y := 0.0, z := 0.0, more := {}) -> String: return _made(up, "box", size, m, x, y, z, more)
func ball(up: Variant, r: Variant, m: Variant, x := 0.0, y := 0.0, z := 0.0, more := {}) -> String:
	return _made(up, "ball", [r * 2.0, r * 2.0, r * 2.0] if not r is Array else r.map(func(v: float) -> float: return v * 2.0), m, x, y, z, more)
## [radius at the top, radius at the bottom, height]
func cyl(up: Variant, size: Array, m: Variant, x := 0.0, y := 0.0, z := 0.0, more := {}) -> String:
	var a := float(size[0]); var b := float(size[1]); var h := float(size[2])
	if is_equal_approx(a, b): return _made(up, "cyl", [a * 2.0, h, a * 2.0], m, x, y, z, more)
	if a == 0.0: return _made(up, "cone", [b * 2.0, h, b * 2.0], m, x, y, z, more)
	var wide := maxf(a, b)
	return parts(up, more.get("name", "cyl"), [s.part("body", "lathe", [wide * 2.0, h, wide * 2.0], [0, h / 2.0, 0], _paint(m, {})[0], {"profile": [[0, 0],
			[b / wide, 0], [a / wide, 1], [0, 1]], "smooth": false})], x, y, z, _loose(m, more))
func _loose(m: Variant, more: Dictionary) -> Dictionary:
	var o: Dictionary = _paint(m, more)[1]
	for k: String in ["material", "finish", "name"]: o.erase(k)
	return o
## A straight round stick between two points.
func stick(up: Variant, from: Array, to: Array, thick: float, m: Variant, more := {}) -> String:
	var p := _paint(m, more); var o: Dictionary = p[1]; if up is String and up != "": o.parent = up
	return _in(up, func() -> String: return s.stick(o.get("name", "stick"), from, to, thick, p[0], o))
## One body of soft parts: [s.part(id, shape, size, middle, color, {..}), ..] (README.md: sculpt).
func parts(up: Variant, name: String, list: Array, x := 0.0, y := 0.0, z := 0.0, more := {}) -> String:
	var o := more.duplicate(); if up is String and up != "": o.parent = up
	return _in(up, func() -> String: return s.sculpt(name, [x, y, z], list, o))
## A lamp that shines. o: type "point" | "spot" | "directional", aim [x, y, z], angle, shadow, flicker 0..1.
func lamp(up: Variant, x: float, y: float, z: float, color := "#ffc787", strength := 8.0, reach := 8.0, o := {}) -> String:
	var l := {"color": color, "intensity": strength, "range": reach, "shadow": true}.merged(o, true); var type: String = l.get("type", "point")
	l.erase("type"); var more := {"parent": up} if up is String and up != "" else {}
	return _in(up, func() -> String: return s.lamp(l.get("name", "lamp"), type, [x, y, z], l, more))
func words(up: Variant, text: String, m: Variant, x: float, y: float, z: float, size := 0.3, more := {}) -> String:
	var o: Dictionary = more.duplicate(); if up is String and up != "": o.parent = up
	return _in(up, func() -> String: return s.words(o.get("name", "words"), text, [x, y, z], size, _paint(m, {})[0], o.get("depth", 0.02), o))
## Somebody: the words of `cast` (README.md).
func person(name: String, o := {}) -> String: _film.cast[name] = o; return name

# ------------------------------------------------------------------ what changes
## how(f) -> [dx, dy, dz, rx, ry, rz]: from where it was put, turned about its own origin (what is under a group goes along).
func move(id: String, how: Callable) -> void:
	var o := s.thing(id); if o.is_empty(): s.said.append("move: nothing is called '%s'" % id); return
	var home := Transform3D(Basis.from_euler(Vector3(o.get("rotX", 0.0), o.get("rot", 0.0), o.get("rotZ", 0.0)) * PI / 180.0, EULER_ORDER_XYZ), Vector3(o.x,
			o.get("y", 0.0), o.z))
	_film.move[id] = {"fn": func(f: int) -> Transform3D:
		var c: Array = how.call(f); c = c + [0, 0, 0, 0, 0, 0].slice(c.size())
		return home * Transform3D(Basis.from_euler(Vector3(c[3], c[4], c[5]) * PI / 180.0, EULER_ORDER_XYZ), Vector3(c[0], c[1], c[2]))}
## how(f) -> 0..4: a lamp's strength, or that of a thing that glows.
func level(id: String, how: Callable) -> void: _strength[id] = how
## Frames it is seen in: show(id, [[0, 40], [90, 120]]).
func show(id: String, spans: Array) -> void: _film.show[id] = spans

# ------------------------------------------------------------------ numbers
## A value by [[frame, value], ..], soft at every key.
static func track(f: float, keys: Array) -> float:
	for i in range(1, keys.size()):
		if f < keys[i][0]: return lerpf(keys[i - 1][1], keys[i][1], smoothstep(keys[i - 1][0], keys[i][0], f)) if f > keys[i - 1][0] else float(keys[i - 1][1])
	return float(keys[-1][1])
static func mix(a: float, b: float, t: float) -> float: return lerpf(a, b, t)
static func smooth(a: float, b: float, x: float) -> float: return smoothstep(a, b, x)
## The same numbers every time.
func rand(a := 0.0, b := 1.0) -> float: return _dice.randf_range(a, b)
func noise(x: float, y := 0.0, z := 0.0) -> float: return clampf(_bumps.get_noise_3d(x, y, z) * 0.5 + 0.5, 0.0, 1.0)
