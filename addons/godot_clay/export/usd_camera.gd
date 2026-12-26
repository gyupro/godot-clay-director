extends RefCounted
## The camera of one shot as a USD layer (.usda): one camera with a place, a turn and a lens for every frame.
## Ported from CozyClay 3.3.10: src/usd-camera.js.   License: AGPL-3.0-or-later (godot_clay).   A refusal: {error}
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const Lens := preload("res://addons/godot_clay/shots/lens.gd")
const Sample := preload("res://addons/godot_clay/shots/sample.gd")
const Otio := preload("res://addons/godot_clay/export/otio.gd")
const MM := 100.0          # a USD camera measures its lens in tenths of a stage unit, and the unit is a metre

# Whether x · 10^k is d or more, d a whole number, to the last bit. A number in limbs of nine digits, the smallest first.
static func _reaches(x: float, k: int, d: int) -> bool:
	var q := 0; var a := [0]; var b := [d]
	while x != floorf(x): x *= 2.0; q += 1
	while x > 4e18: x /= 2.0; q -= 1
	a[0] = int(x); _times(a, 1)
	for i in absi(k): _times(a if k > 0 else b, 10)
	for i in absi(q): _times(b if q > 0 else a, 2)
	_times(a, 1); _times(b, 1)
	if a.size() != b.size(): return a.size() > b.size()
	for i in range(a.size() - 1, -1, -1): if a[i] != b[i]: return a[i] > b[i]
	return true
static func _times(v: Array, by: int) -> void:
	var over := 0
	for i in v.size(): over += v[i] * by; v[i] = over % 1000000000; over /= 1000000000
	while over > 0: v.append(over % 1000000000); over /= 1000000000
## A number with 15 digits that count, no zeros behind and no -0.
static func number(v: float) -> String:
	if absf(v) < 1e-12: return "0"
	var s := JS.num(absf(v)); var e := 0
	if "e" in s: e = s.get_slice("e", 1).to_int(); s = s.get_slice("e", 0)
	var places: int = (s.length() - s.find(".") - 1 if "." in s else 0) - e; var digits := s.replace(".", "").lstrip("0"); var over := digits.length() - 15          # |v| = digits / 10^places
	if over <= 0: return JS.num(v)
	while digits.ends_with("0"): digits = digits.left(-1); places -= 1; over -= 1          # so that it fits 63 bits
	if over <= 0: return JS.num(v)
	var kept := digits.left(15).to_int(); var rest := digits.substr(15)
	if rest[0] > "5" or rest[0] == "5" and (rest.substr(1).rstrip("0") != "" or _reaches(absf(v), places, digits.to_int())): kept += 1
	return JS.num(JS.parse_number("%s%de%d" % ["-" if v < 0.0 else "", kept, over - places]))
static func _tuple(v: Array) -> String: return "(%s)" % ", ".join(PackedStringArray(v.map(number)))
## The turn as USD writes it (w, x, y, z): yaw on Y, then pitch on X, then roll on Z.
static func _turn(yaw: float, pitch: float, roll: float) -> Array:
	var cx := V64.cs(pitch / 2.0); var sx := V64.sn(pitch / 2.0); var cy := V64.cs(yaw / 2.0); var sy := V64.sn(yaw / 2.0); var cz := V64.cs(roll / 2.0); var sz := V64.sn(roll / 2.0)
	return [cx * cy * cz + sx * sy * sz, sx * cy * cz + cx * sy * sz, cx * sy * cz - sx * cy * sz, cx * cy * sz - sx * sy * cz]
static func _frames(scene: Dictionary, shot: Dictionary, from: int, to: int) -> Dictionary:
	var out := []
	for f in range(from, to + 1):
		var at := Sample.at(scene, shot, f); var c: Variant = at.camera
		if at.frame != f: return {"error": "Camera frame %d is outside the scene range" % f}          # past its end the last camera would stand still, unasked
		if c == null: return {"error": "Shot has no camera at frame %d" % f}
		for r: Array in [["pos.x", c.pos.x], ["pos.y", c.pos.y], ["pos.z", c.pos.z], ["yaw", c.yaw], ["pitch", c.pitch], ["focalMm", c.focalMm]]: if not JS.is_num(r[1]): return {"error": "Camera %s at frame %d must be finite" % [r[0], f]}
		out.append({"frame": f, "place": [c.pos.x, c.pos.y, c.pos.z], "mm": c.focalMm, "turn": _turn(c.yaw, c.pitch, Rec.finite(c, "rollDeg", 0.0) * PI / 180.0)})
	return {"rows": out}
## One value a frame, the first one also as what holds without a time.
static func _over_time(what: String, rows: Array, say: Callable) -> Array: return ["    %s = %s" % [what, say.call(rows[0])], "    %s.timeSamples = {" % what] + rows.map(func(r: Dictionary) -> String: return "        %d: %s," % [r.frame, say.call(r)]) + ["    }"]

## The .usda file of a shot, or {error}. scene: sample.gd's.
static func text(scene: Dictionary, shot: Variant) -> Variant:
	var of := Otio.facts(scene, shot)
	if of.has("error"): return of
	var all := _frames(scene, shot, int(of.range.startFrame), int(of.range.endFrame))
	if all.has("error"): return all
	var rows: Array = all.rows; var high: float = of.lens.verticalApertureMm; var ratio: Variant = JS.field(scene.get("filmback"), "aspectRatio"); var wide := minf(Lens.format(of.lens.sensorId).widthMm, high * (float(ratio) if JS.is_num(ratio) and ratio > 0.0 else Lens.ASPECT)); var mm := func(r: Dictionary) -> String: return number(r.mm)
	var short := func(r: Dictionary) -> String: return number(r.mm / MM)
	return "\n".join(PackedStringArray(["#usda 1.0", "(", "    defaultPrim = \"Camera\"", "    metersPerUnit = 1", "    upAxis = \"Y\"", "    timeCodesPerSecond = %d" % of.range.fps, "    startTimeCode = %d" % of.range.startFrame, "    endTimeCode = %d" % of.range.endFrame, ")", "",
		"# UsdGeomCamera optical lengths are tenths of a stage unit. On this metre", "# stage the schema values are millimetres / 100; cozyclay:*Mm records the", "# authored millimetres explicitly.", "def Camera \"Camera\"", "{"]
		+ _over_time("custom float cozyclay:focalLengthMm", rows, mm) + ["    custom float cozyclay:horizontalApertureMm = " + number(wide), "    custom string cozyclay:sensorId = " + Rec.quote(of.lens.sensorId), "    custom float cozyclay:verticalApertureMm = " + number(high)]
		+ _over_time("float focalLength", rows, short) + ["    float horizontalAperture = " + number(wide / MM), "    token projection = \"perspective\"", "    float verticalAperture = " + number(high / MM)]
		+ _over_time("quatf xformOp:orient", rows, func(r: Dictionary) -> String: return _tuple(r.turn)) + _over_time("double3 xformOp:translate", rows, func(r: Dictionary) -> String: return _tuple(r.place)) + ["    uniform token[] xformOpOrder = [\"xformOp:translate\", \"xformOp:orient\"]", "}"])) + "\n"
