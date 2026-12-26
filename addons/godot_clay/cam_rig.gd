extends RefCounted
## addons/godot_clay/cam_rig.gd — the camera engine: reads "camera" blocks and gives the framing of any frame.
## No scene, no nodes, no project assumptions: blocks in (a plain Array of Dictionaries, i.e. parsed JSON), a framing
## out. The only thing it asks the host for is where a named subject stands at a frame (subject_fn, see below).
## Built on cam_math.gd + cam_follow.gd (ported from CozyClay 3.2.2, AGPL-3.0-or-later: camera-move.js,
## camera-follow.js, camera-block.js / camera-direction.js for the block model: modes keys | follow | rail).
## This file is AGPL-3.0-or-later like its source.
##
##   const ClayRig := preload("res://addons/godot_clay/cam_rig.gd")
##   var rig := ClayRig.new()
##   rig.load_file("res://shots/camera.json")            # or rig.load_data(<Array of blocks | { "camera": [...] }>)
##   rig.subject_fn = func(id: String, f: int): ...      # where "<id>" stands at frame f (only for blocks that name one)
##   rig.apply_to($Camera3D, f)                          # false = no block owns frame f: the camera is left alone
##   rig.framing_at(f)                                   # { x, y, z, yaw, pitch, roll (radians), mm } or null
##
## subject_fn(id, f) returns null (unknown id) or one of
##   { "x", "y", "z" [, "yaw", "ex", "ey", "ez"] }   floats (64 bit, the exact form): feet, facing, eyes
##   { "pos": Vector3 | [x, y, z] [, "yaw": rad, "eye": Vector3 | [x, y, z] | "eye_height": m] }
##   Vector3 (feet) | Node3D (read as it is now: only right if the host has posed the scene at frame f)
## yaw: the subject faces (sin yaw, cos yaw) on the ground, i.e. its local +Z with rotation.y = yaw. Eyes default to
## EYE_HEIGHT above the feet. It must be a pure function of (id, f): follow / rail springs are integrated from the
## block's first frame over the subject's path and cached, which is what makes a random-access still equal the movie.
##
## "camera": [ block, ... ]          a block owns the camera in [from, to); outside every block framing_at() is null.
##                                   Where blocks overlap the later one wins.
##   common   "from", "to", "mode": "keys" | "follow" | "rail"  (default keys)
##            "roll": degrees (dutch) | [start, end]            "shake": 0..1 (handheld strength) | { "amp": m, "rot": deg, "freq": Hz, "seed": n }
##   keys     "keys": [ { "f", "pos": [x, y, z], "aim": [x, y, z] | "<subject id>" | "<target>"   or   "yaw", "pitch" (degrees),
##                        "mm", "roll"?: degrees, "ease"?: for the segment that starts here } ... ]     two or more framings
##            "interp": "dolly" (default: CozyClay's dolly grip, distance / azimuth / height around the anchor, the short
##                       way round) | "linear" (straight track) | "flow" (one move through all keys, no stop at the inner keys)
##            "ease":   "inout" (default, CozyClay) | "linear" | "in" | "out" | "smooth"
##            "anchor": "<subject id>" (where it stands at the frame) | "<target>" | [x, z] | [x, y, z]
##                      (default: the point the first and last keys look at)
##            "aim":    optional, see below: the head tracks this while the keys move the camera
##   follow   "who": "<subject id>", "distance" 3, "height" 1.6, "orbit" 0 (degrees: 0 behind, +-90 side, 180 front),
##            "response" 0.7 s, "aim_response" 0.35 s, "lead" 0.25 s, "aim_height" 1.35, "pitch_offset" 0 (degrees),
##            "max_speed" 2.8 m/s, "mm": n | [start, end]
##   rail     "path": [[x, z] | [x, y, z], ...] (two or more; y = the crane height at that point), "height": 1.6 or
##            "crane": [[t, height], ...]; "aim": who / what the head holds, or "who": a subject to keep `distance` to
##            (soft, "distance_influence" 0.35); neither = the camera looks along the rail ("pitch" degrees).
##            "ease" (default linear = CozyClay), "timing": { cuts, envelopes } (CozyClay speed envelope), "response",
##            "aim_response", "lead", "max_dolly_speed" 4, "start": "head" | "nearest", "mm": n | [start, end]
##   aim      "<subject id>" (eyes) | ["<id>", "<id>"] (their middle) | [x, y, z] | { "ids": [...], "height": world y, "dy": metres }
## Units: metres, degrees in the blocks (radians in framings), lens = focal mm on the 36 mm gate cropped to 16:9.
## The same file may carry "targets": { "<name>": [x, y, z] } (named points) and "cast": { "<id>": { "pos": [x, y, z] } }
## (subjects that never move), so a godot_cartoon cue sheet is valid input as it is.
## Everything is a pure function of the frame: noise is hashed from the frame number, springs see above.

const M := preload("res://addons/godot_clay/cam_math.gd")
const F := preload("res://addons/godot_clay/cam_follow.gd")
const EYE_HEIGHT := 1.58          # eyes above the feet when the host does not say

var fps := 24.0                   # frames per second of the frame numbers (set before the first framing_at)
var blocks: Array = []            # the raw blocks (a tool may edit these in place, then call invalidate())
var source := ""                  # where the blocks came from (a path, "data" or "")
var targets: Dictionary = {}      # named points: { "<name>": [x, y, z] }
var static_cast: Dictionary = {}  # subjects that never move: { "<id>": { "pos": [x, y, z] } }
var subject_fn: Callable = Callable()   # func(id: String, f: int) -> Variant, see the header
var override: Variant = null      # tool: a framing that replaces everything (the free camera)
var enabled := true               # tool: false = apply_to() ignores the blocks
var errors: Array = []
var _prep := {}


## blocks from parsed JSON: an Array of blocks, or a Dictionary with "camera" (and optionally "targets", "cast")
func load_data(data: Variant, src: String = "data") -> bool:
	var list: Variant = data
	if data is Dictionary:
		list = data.get("camera", [])
		if data.get("targets") is Dictionary:
			targets = data.targets
		if data.get("cast") is Dictionary:
			static_cast = data.cast
	if not (list is Array):
		push_warning("[camera] %s: \"camera\" is not an array of blocks: ignored" % src)
		return false
	blocks = list
	source = src
	invalidate()
	return true


func load_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		push_warning("[camera] no such file: %s" % path)
		return false
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if j == null:
		push_warning("[camera] %s is not JSON" % path)
		return false
	return load_data(j, path)


func invalidate() -> void:
	_prep.clear()
	errors.clear()


func block_index_at(f: int) -> int:
	for i in range(blocks.size() - 1, -1, -1):          # a later block wins
		var b: Variant = blocks[i]
		if b is Dictionary and b.has("from") and b.has("to") and f >= int(b.from) and f < int(b.to):
			return i
	return -1


## place a Camera3D for frame f. false = nothing owns the frame (the camera is not touched)
func apply_to(cam: Camera3D, f: int) -> bool:
	var fr: Variant = override
	if fr == null and enabled:
		fr = framing_at(f)
	if fr == null:
		return false
	M.apply_to(cam, fr)
	return true


## the authored framing at frame f (null = no block there, or the block is not usable)
func framing_at(f: int) -> Variant:
	var i := block_index_at(f)
	if i < 0:
		return null
	var p := prepared(i)
	if not p.ok:
		return null
	var b: Dictionary = blocks[i]
	var fr: Variant = null
	match str(p.mode):
		"keys":
			fr = _keys_at(b, p, f)
		"follow":
			fr = _track_at(b, p, f)
		"rail":
			fr = _track_at(b, p, f)
	if fr == null:
		return null
	fr = (fr as Dictionary).duplicate()
	if b.has("roll"):
		fr.roll = float(fr.get("roll", 0.0)) + deg_to_rad(_ramp(b.roll, 0.0, b, f))
	if b.has("shake"):
		_shake(fr, b.shake, f)
	return fr


## what the block at frame f is built around, for reports: { "name", "point": [x, y, z] } or null
func focus_at(f: int) -> Variant:
	var i := block_index_at(f)
	if i < 0 or not prepared(i).ok:
		return null
	var b: Dictionary = blocks[i]
	if b.has("aim"):
		var a: Variant = aim_point(b.aim, f)
		if a != null:
			return {"name": b.aim if b.aim is String else "aim", "point": a}
	if b.get("who") is String:
		var c: Variant = cast_at(b.who, f)
		if c != null:
			return {"name": b.who, "point": [c.x, float(c.y) + float(b.get("aim_height", 1.35)), c.z]}
	if str(b.get("mode", "keys")) == "keys":
		var an := anchor_at(b, prepared(i), f)
		return {"name": b.anchor if b.get("anchor") is String else "anchor", "point": [an[0], M.FRAMING_PIVOT_Y, an[1]]}
	return null


# ------------------------------------------------------------------ helpers the tool also uses
func prepared(i: int) -> Dictionary:
	if not _prep.has(i):
		_prep[i] = _prepare(blocks[i], i)
	return _prep[i]


## the host's answer in the exact form { x, y, z, yaw, ex, ey, ez } (floats)
static func normalize_subject(s: Variant) -> Variant:
	if s is Node3D:
		var t: Transform3D = s.global_transform
		s = {"pos": t.origin, "yaw": t.basis.get_euler(EULER_ORDER_YXZ).y}
	elif s is Vector3:
		s = {"pos": s}
	if not (s is Dictionary):
		return null
	var d: Dictionary = s
	if d.has("x") and d.has("ex") and d.has("yaw"):          # already exact: passed through untouched
		return d
	var o := {"x": 0.0, "y": 0.0, "z": 0.0, "yaw": float(d.get("yaw", 0.0))}
	if d.has("x"):
		o.x = float(d.x)
		o.y = float(d.get("y", 0.0))
		o.z = float(d.get("z", 0.0))
	elif d.get("pos") is Vector3 or (d.get("pos") is Array and d.pos.size() >= 3):
		o.x = float(d.pos[0])
		o.y = float(d.pos[1])
		o.z = float(d.pos[2])
	else:
		return null
	o["ex"] = float(d.get("ex", o.x))
	o["ey"] = float(d.get("ey", o.y + float(d.get("eye_height", EYE_HEIGHT))))
	o["ez"] = float(d.get("ez", o.z))
	if d.get("eye") is Vector3 or (d.get("eye") is Array and d.eye.size() >= 3):
		o.ex = float(d.eye[0])
		o.ey = float(d.eye[1])
		o.ez = float(d.eye[2])
	return o


## where a subject stands at frame f: { x, y, z, yaw, ex, ey, ez (eyes) } or null
func cast_at(id: String, f: int) -> Variant:
	if subject_fn.is_valid():
		var s: Variant = normalize_subject(subject_fn.call(id, f))
		if s != null:
			return s
	if static_cast.has(id) and static_cast[id] is Dictionary and static_cast[id].get("pos") is Array:
		var q: Array = static_cast[id].pos
		return {"x": float(q[0]), "y": float(q[1]), "z": float(q[2]), "yaw": 0.0, "ex": float(q[0]), "ey": float(q[1]) + EYE_HEIGHT, "ez": float(q[2])}
	return null


func is_cast(v: Variant, f: int = 0) -> bool:
	return v is String and cast_at(v, f) != null


## a ground point [x, z] for an anchor spec at frame f (null = unknown)
func ground_at(spec: Variant, f: int) -> Variant:
	if spec is Array:
		if spec.size() == 2:
			return [float(spec[0]), float(spec[1])]
		if spec.size() >= 3:
			return [float(spec[0]), float(spec[2])]
		return null
	if spec is String:
		var c: Variant = cast_at(spec, f)
		if c != null:
			return [c.x, c.z]
		if targets.has(spec) and targets[spec] is Array and targets[spec].size() == 3:
			return [float(targets[spec][0]), float(targets[spec][2])]
	return null


## a world point [x, y, z] for an aim spec at frame f (null = unknown)
func aim_point(spec: Variant, f: int) -> Variant:
	if spec is Dictionary:
		if spec.get("point") is Array:
			return aim_point(spec.point, f)
		var p: Variant = aim_point(spec.get("ids", []), f)
		if p == null:
			return null
		if spec.has("height"):
			p[1] = float(spec.height)
		p[1] += float(spec.get("dy", 0.0))
		return p
	if spec is Array:
		if spec.is_empty():
			return null
		if spec[0] is String:                                  # the middle of several subjects / targets
			var sx := 0.0
			var sy := 0.0
			var sz := 0.0
			for id in spec:
				var q: Variant = aim_point(id, f)
				if q == null:
					return null
				sx += q[0]
				sy += q[1]
				sz += q[2]
			return [sx / spec.size(), sy / spec.size(), sz / spec.size()]
		if spec.size() >= 3:
			return [float(spec[0]), float(spec[1]), float(spec[2])]
		return null
	if spec is String:
		var c: Variant = cast_at(spec, f)
		if c != null:
			return [c.ex, c.ey, c.ez]
		if targets.has(spec) and targets[spec] is Array and targets[spec].size() == 3:
			return [float(targets[spec][0]), float(targets[spec][1]), float(targets[spec][2])]
	return null


## the framing of a block key (pos + aim | yaw / pitch in degrees, mm, roll in degrees)
func key_framing(k: Dictionary) -> Variant:
	if not (k.get("pos") is Array) or k.pos.size() < 3:
		return null
	var x := float(k.pos[0])
	var y := float(k.pos[1])
	var z := float(k.pos[2])
	var yaw := deg_to_rad(float(k.get("yaw", 0.0)))
	var pitch := deg_to_rad(float(k.get("pitch", 0.0)))
	if k.has("aim"):
		var a: Variant = aim_point(k.aim, int(k.get("f", 0)))
		if a == null:
			return null
		var an := M.aim_angles(x, y, z, a[0], a[1], a[2])
		yaw = an[0]
		pitch = an[1]
	return M.framing(x, y, z, yaw, pitch, maxf(float(k.get("mm", 35.0)), 1.0), deg_to_rad(float(k.get("roll", 0.0))))


## the dolly-grip anchor [x, z] of a keys block at frame f
func anchor_at(b: Dictionary, p: Dictionary, f: int) -> Array:
	if b.has("anchor"):
		var g: Variant = ground_at(b.anchor, f)
		if g != null:
			return g
	return p.auto_anchor


## the two keys around frame f in a prepared keys block: [a, b] (a == b on / outside the ends)
func segment_at(p: Dictionary, f: int) -> Array:
	var keys: Array = p.keys
	if keys.is_empty():
		return []
	if f <= int(keys[0].f):
		return [keys[0], keys[mini(1, keys.size() - 1)]]
	for i in keys.size() - 1:
		if f <= int(keys[i + 1].f):
			return [keys[i], keys[i + 1]]
	return [keys[maxi(keys.size() - 2, 0)], keys[keys.size() - 1]]


# ------------------------------------------------------------------ prepare (once per block, cached)
func _fail(i: int, msg: String) -> Dictionary:
	var s := "[camera] block %d: %s" % [i, msg]
	errors.append(s)
	push_warning(s)
	return {"ok": false, "mode": "", "error": msg}


func _prepare(bv: Variant, i: int) -> Dictionary:
	if not (bv is Dictionary) or not bv.has("from") or not bv.has("to"):
		return _fail(i, "needs \"from\" and \"to\"")
	var b: Dictionary = bv
	var mode := str(b.get("mode", "keys"))
	var from := int(b.from)
	var n := int(b.to) - from
	if n <= 0:
		return _fail(i, "\"to\" must be after \"from\"")
	match mode:
		"keys":
			var keys := []
			for k in b.get("keys", []):
				if not (k is Dictionary) or not k.has("f"):
					continue
				var fr: Variant = key_framing(k)
				if fr == null:
					return _fail(i, "key at f %s: needs pos [x, y, z] and aim (a point / subject id / target) or yaw + pitch" % str(k.get("f")))
				var e := {"f": int(k.f), "fr": fr}
				if k.has("ease"):
					e["ease"] = str(k.ease)
				keys.append(e)
			if keys.is_empty():
				return _fail(i, "no keys")
			keys.sort_custom(func(a, c): return int(a.f) < int(c.f))
			var p := {"ok": true, "mode": mode, "keys": keys, "auto_anchor": _auto_anchor(keys), "aim": null}
			if b.has("aim"):
				p.aim = _aim_track(b, from, n)
				if p.aim == null:
					return _fail(i, "aim: unknown subject id / target / point")
			return p
		"follow":
			var who: Variant = b.get("who")
			if not is_cast(who, from):
				return _fail(i, "follow needs \"who\": a subject id the host knows")
			var path := _cast_path(who, from, n, false)
			var c0: Dictionary = cast_at(who, from)
			var tr := F.build_follow_track(path[0], path[2], fps, {
				"distance": float(b.get("distance", 3.0)), "height": float(b.get("height", 1.6)), "response": float(b.get("response", 0.7)),
				"aimResponse": float(b.get("aim_response", 0.35)), "lead": float(b.get("lead", 0.25)), "aimHeight": float(b.get("aim_height", 1.35)),
				"pitchOffsetDeg": float(b.get("pitch_offset", 0.0)), "orbitOffsetDeg": float(b.get("orbit", 0.0)), "maxSpeed": float(b.get("max_speed", 2.8)),
				"initialDir": [sin(float(c0.yaw)), cos(float(c0.yaw))]})
			return {"ok": true, "mode": mode, "track": tr, "path": path}
		"rail":
			var pts: Array = b.get("path", [])
			var cps := []
			var ys := []
			for q in pts:
				if q is Array and q.size() == 2:
					cps.append([float(q[0]), float(q[1])])
					ys.append(null)
				elif q is Array and q.size() >= 3:
					cps.append([float(q[0]), float(q[2])])
					ys.append(float(q[1]))
			var rail: Variant = F.build_rail(cps)
			if rail == null:
				return _fail(i, "rail needs \"path\" with two or more different points")
			var crane: Variant = null
			if b.get("crane") is Array and b.crane.size() >= 2:
				crane = b.crane
			elif not ys.has(null):                                  # [x, y, z] points: the crane follows their heights
				crane = []
				var acc := 0.0
				var total := 0.0
				for k in range(1, cps.size()):
					total += sqrt(pow(cps[k][0] - cps[k - 1][0], 2) + pow(cps[k][1] - cps[k - 1][1], 2))
				for k in cps.size():
					if k > 0:
						acc += sqrt(pow(cps[k][0] - cps[k - 1][0], 2) + pow(cps[k][1] - cps[k - 1][1], 2))
					var t := acc / maxf(total, 1e-9)
					if crane.is_empty() or t > float(crane[-1][0]) + 1e-6:
						crane.append([t, ys[k]])
				if crane.size() < 2:
					crane = null
			var params := {"height": float(b.get("height", 1.6)), "response": float(b.get("response", 0.7)), "aimResponse": float(b.get("aim_response", 0.35)),
				"lead": float(b.get("lead", 0.25)), "aimHeight": float(b.get("aim_height", 1.35)), "maxDollySpeed": float(b.get("max_dolly_speed", 4.0)),
				"railStartMode": str(b.get("start", "head")), "craneHeight": crane, "dollyTiming": M.create_timing(b.get("timing")), "ease": str(b.get("ease", "linear")),
				"distance": float(b.get("distance", 3.0)), "distanceInfluence": float(b.get("distance_influence", 0.35)), "pitchOffsetDeg": float(b.get("pitch_offset", 0.0))}
			var path: Array
			var look := "subject"
			if b.has("aim"):
				var ap: Variant = _aim_path(b.aim, from, n)
				if ap == null:
					return _fail(i, "aim: unknown subject id / target / point")
				path = ap
				params["aimPerFrame"] = true
				params["distanceInfluence"] = 0.0
				params["pitchOffsetDeg"] = 0.0
			elif is_cast(b.get("who"), from):
				path = _cast_path(b.who, from, n, false)
			else:
				look = "tangent"
				path = _const_path(cps[0][0], 0.0, cps[0][1], n)
				params["distanceInfluence"] = 0.0
			var tr2 := F.build_rail_follow_track(path[0], path[1], path[2], fps, rail, params)
			if tr2.x.size() != n:
				return _fail(i, "rail is too short")
			if look == "tangent":
				var pitch := deg_to_rad(float(b.get("pitch", 0.0)))
				for k in n:
					var s: float = tr2.s[k]
					var a := F.rail_point(rail, maxf(s - 0.1, 0.0))
					var c := F.rail_point(rail, minf(s + 0.1, float(rail.length)))
					tr2.yaw[k] = atan2(-(c[0] - a[0]), -(c[1] - a[1]))
					tr2.pitch[k] = pitch
			return {"ok": true, "mode": mode, "track": tr2, "rail": rail, "path": path}
	return _fail(i, "unknown mode \"%s\" (keys | follow | rail)" % mode)


func _auto_anchor(keys: Array) -> Array:
	var sx := 0.0
	var sz := 0.0
	var ends := [keys[0].fr, keys[keys.size() - 1].fr]
	for fr in ends:
		var d := 3.0
		if float(fr.pitch) < -0.05:                         # looking down: where the view ray meets the framing pivot height
			var hit := (float(fr.y) - M.FRAMING_PIVOT_Y) / sin(-float(fr.pitch))
			if hit > 0.5 and hit < 12.0:
				d = hit
		var fw := M.forward(fr.yaw, fr.pitch)
		sx += float(fr.x) + fw[0] * d
		sz += float(fr.z) + fw[2] * d
	return [sx / 2.0, sz / 2.0]


func _const_path(x: float, y: float, z: float, n: int) -> Array:
	var ax := PackedFloat64Array()
	var ay := PackedFloat64Array()
	var az := PackedFloat64Array()
	ax.resize(n)
	ay.resize(n)
	az.resize(n)
	ax.fill(x)
	ay.fill(y)
	az.fill(z)
	return [ax, ay, az]


func _cast_path(id: String, from: int, n: int, eyes: bool) -> Array:
	var out := _const_path(0.0, 0.0, 0.0, n)
	for k in n:
		var c: Dictionary = cast_at(id, from + k)
		out[0][k] = c.ex if eyes else c.x
		out[1][k] = c.ey if eyes else c.y
		out[2][k] = c.ez if eyes else c.z
	return out


func _aim_path(spec: Variant, from: int, n: int) -> Variant:
	var out := _const_path(0.0, 0.0, 0.0, n)
	for k in n:
		var q: Variant = aim_point(spec, from + k)
		if q == null:
			return null
		out[0][k] = q[0]
		out[1][k] = q[1]
		out[2][k] = q[2]
	return out


func _aim_track(b: Dictionary, from: int, n: int) -> Variant:
	var ap: Variant = _aim_path(b.aim, from, n)
	if ap == null:
		return null
	return F.aim_track(ap[0], ap[1], ap[2], fps, float(b.get("aim_response", 0.35)), float(b.get("lead", 0.25)))


# ------------------------------------------------------------------ evaluate
func _ramp(v: Variant, def: float, b: Dictionary, f: int) -> float:
	if v is Array and v.size() >= 2:
		var u := (f - float(b.from)) / maxf(float(b.to) - 1.0 - float(b.from), 1.0)
		return lerpf(float(v[0]), float(v[1]), M.ease_t(str(b.get("ease", "inout")), u))
	if v is float or v is int:
		return float(v)
	return def


func _keys_at(b: Dictionary, p: Dictionary, f: int) -> Variant:
	var an := anchor_at(b, p, f)
	var interp := str(b.get("interp", "dolly"))
	var ease_name := str(b.get("ease", "inout"))
	var fr: Variant
	if interp == "flow":
		fr = M.move_flow(p.keys, an[0], an[1], float(f), ease_name != "linear")
	else:
		fr = M.move_at(p.keys, an[0], an[1], float(f), ease_name, interp == "linear")
	if fr != null and p.aim != null:
		var k := clampi(f - int(b.from), 0, p.aim[0].size() - 1)
		fr = (fr as Dictionary).duplicate()
		var a2 := M.aim_angles(fr.x, fr.y, fr.z, p.aim[0][k], p.aim[1][k], p.aim[2][k])
		fr.yaw = a2[0]
		fr.pitch = a2[1]
	return fr


func _track_at(b: Dictionary, p: Dictionary, f: int) -> Variant:
	var tr: Dictionary = p.track
	var k := clampi(f - int(b.from), 0, tr.x.size() - 1)
	return M.framing(tr.x[k], tr.y[k], tr.z[k], tr.yaw[k], tr.pitch[k], maxf(_ramp(b.get("mm"), 35.0, b, f), 1.0), 0.0)


func _shake(fr: Dictionary, sh: Variant, f: int) -> void:
	var amp := 0.0
	var rot := 0.0
	var freq := 1.2
	var sd := 1
	if sh is Dictionary:
		amp = float(sh.get("amp", 0.012))
		rot = float(sh.get("rot", 0.35))
		freq = float(sh.get("freq", 1.2))
		sd = int(sh.get("seed", 1))
	elif sh is float or sh is int:
		amp = 0.012 * float(sh)
		rot = 0.35 * float(sh)
	if amp == 0.0 and rot == 0.0:
		return
	var t := float(f) / fps * freq
	var bs := M.basis_of(fr)
	var off: Vector3 = bs.x * (amp * M.fbm(t, sd * 10 + 1)) + bs.y * (amp * M.fbm(t, sd * 10 + 2)) + bs.z * (amp * 0.5 * M.fbm(t, sd * 10 + 3))
	fr.x = float(fr.x) + off.x
	fr.y = float(fr.y) + off.y
	fr.z = float(fr.z) + off.z
	var r := deg_to_rad(rot)
	fr.yaw = float(fr.yaw) + r * M.fbm(t * 1.3, sd * 10 + 4)
	fr.pitch = float(fr.pitch) + r * M.fbm(t * 1.3, sd * 10 + 5)
	fr.roll = float(fr.get("roll", 0.0)) + r * 0.5 * M.fbm(t * 0.9, sd * 10 + 6)
