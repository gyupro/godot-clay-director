extends "res://demo/cozy/kit/nature.gd"
## Houses, shops, streets, lamps: the pieces of a town square by day and of a street at night. The set a film builds with is this class: it holds everything of nature.gd and set.gd as well.
## License: AGPL-3.0-or-later (godot_clay). A house stands with the middle of its front at `at` and looks along +Z before `rot`.
const IRON := "#1d1f22"
const GLASS := "#15171b"

static func _b(id: String, size: Array, at: Array, color: Variant, more := {}) -> Dictionary: return _p(id, "box", size, at, color, {"roundness": 0}.merged(more, true))
static func _row(n: int, step: Array) -> Dictionary: return {"repeat": {"count": n, "step": step}} if n > 1 else {}
static func _bays(w: float, n: int) -> Array: return [-w / 2 + w / n / 2, w / n]

## A house. o: size [8, 9, 7] (wide, high to the eaves, deep), floors 3, bays 4, wall, trim, door_floor (height of the ground floor, 3.2), windows [0.95, 1.5], shutters (a colour, or false), pane, balcony [floors that have one] or [], rail, flowers (a colour) with boxes under the windows, roof "gable" | "hip" | "flat", roof_color,
## front "plain" | "door" | "shop" | "none" (what is on the ground floor: shop() goes there), lit: [[floor, bay], ..] windows with light behind, lit_color.
func house(name: String, at: Variant, o := {}) -> String:
	var s: Array = _nums(o.get("size", [8.0, 9.0, 7.0])); var w: float = s[0]; var h: float = s[1]; var d: float = s[2]; var floors: int = o.get("floors", 3); var bays: int = o.get("bays", 4); var wall: Variant = o.get("wall", "#efe0c8"); var trim: Variant = o.get("trim", "#f2e8d8"); var low: float = o.get("door_floor", 3.2); var win: Array = _nums(o.get("windows", [0.95, 1.5]))
	var up := (h - low) / maxf(1.0, floors - 1.0); var bay := _bays(w, bays); var row := _row(bays, [bay[1], 0, 0]); var x: float = bay[0]; var shut: Variant = o.get("shutters", "#1f6b34"); var pane: Variant = o.get("pane", GLASS); var bal: Array = o.get("balcony", []); var parts := [_b("wall", [w, h, d], [0, h / 2, -d / 2], wall), _b("plinth", [w + 0.06, 0.5, 0.1], [0, 0.25, 0], shade(wall, -0.35)), _b("belt", [w + 0.08, 0.14, 0.12], [0, low - 0.1, 0], trim), _b("cornice", [w + 0.3, 0.2, d + 0.3], [0, h - 0.05, -d / 2], trim)]
	for f in range(1, floors):
		var y: float = low + up * (f - 1) + up * 0.12 + win[1] / 2; var tall: float = win[1]
		if f in bal: tall = win[1] + 0.55; y = low + up * (f - 1) + 0.12 + tall / 2
		parts.append(_b("frame%d" % f, [win[0] + 0.24, tall + 0.24, 0.08], [x, y, 0.02], trim, row)); parts.append(_b("pane%d" % f, [win[0], tall, 0.06], [x, y, 0.045], pane, row))
		if shut is String: for side: int in [-1, 1]: parts.append(_b("shutter%d%s" % [f, "l" if side < 0 else "r"], [win[0] * 0.48, tall + 0.06, 0.06], [x + side * (win[0] * 0.76 + 0.09), y, 0.06], shut, row))
		if f in bal: parts.append_array(_balcony("bal%d" % f, w * 0.98, low + up * (f - 1), 0.75, o.get("rail", IRON)))
		elif o.has("flowers"): parts.append(_b("box%d" % f, [win[0] + 0.1, 0.2, 0.24], [x, y - tall / 2 - 0.16, 0.18], "#7a4a2a", row)); parts.append(_p("green%d" % f, "blob", [win[0] + 0.1, 0.2, 0.26], [x, y - tall / 2 - 0.04, 0.18], "#3f7a2a", row)); parts.append(_p("bloom%d" % f, "blob", [win[0], 0.12, 0.2], [x, y - tall / 2 + 0.05, 0.2], o.flowers, {"detail": {"amount": 0.6, "scale": 9, "seed": f}}.merged(row)))
	var front: String = o.get("front", "door")
	if front == "door": parts.append(_b("doorframe", [1.4, 2.5, 0.1], [x, 1.25, 0.03], trim)); parts.append(_b("door", [1.1, 2.3, 0.08], [x, 1.15, 0.07], o.get("door", "#1d3a66"))); parts.append(_b("gframe", [win[0] + 0.24, win[1] + 0.24, 0.08], [x + bay[1], 1.7, 0.02], trim, _row(bays - 1, [bay[1], 0, 0]))); parts.append(_b("gpane", [win[0], win[1], 0.06], [x + bay[1], 1.7, 0.045], pane, _row(bays - 1, [bay[1], 0, 0])))
	elif front == "plain": parts.append(_b("gframe", [win[0] + 0.24, win[1] + 0.24, 0.08], [x, 1.7, 0.02], trim, row)); parts.append(_b("gpane", [win[0], win[1], 0.06], [x, 1.7, 0.045], pane, row))
	var rc: Variant = o.get("roof_color", "#b8432a"); var rise: float = o.get("rise", d * 0.32)
	match str(o.get("roof", "gable")):
		"gable": parts.append(_p("roof", "extrude", [d + 0.9, rise, w + 0.5], [0, h + rise / 2, -d / 2], rc, {"outline": [[-0.5, -0.5], [0.5, -0.5], [0, 0.5]], "rotation": [0, 90, 0], "roundness": 0}))
		"hip": parts.append(_p("roof", "convex", [w + 0.8, rise, d + 0.8], [0, h + rise / 2, -d / 2], rc, {"points": [[-0.5, -0.5, -0.5], [0.5, -0.5, -0.5], [0.5, -0.5, 0.5], [-0.5, -0.5, 0.5], [-0.5 + minf(d / w, 1.0) * 0.45, 0.5, 0], [0.5 - minf(d / w, 1.0) * 0.45, 0.5, 0.001]]}))
	var id := sculpt(name, at, parts, o)
	if o.has("lit"): var on := []; for q: Array in o.lit: on.append(_b("lit%d" % on.size(), [win[0], win[1], 0.03], [x + bay[1] * q[1], 1.7 if q[0] == 0 else low + up * (q[0] - 1) + up * 0.12 + win[1] / 2, 0.075], "#ffffff")); if on.size(): sculpt(id + "-lit", at, on, {"rot": o.get("rot", 0.0), "glow": {"color": o.get("lit_color", "#ffdf94"), "intensity": 0.9, "halo": 0}})
	return id
static func _balcony(id: String, w: float, y: float, d: float, rail: Variant) -> Array:
	var n := clampi(roundi(w / 0.2), 2, 40); return [_b(id + "floor", [w, 0.12, d], [0, y, d / 2], "#d8cfc0"), _b(id + "top", [w, 0.05, 0.05], [0, y + 1.0, d - 0.04], rail), _b(id + "foot", [w, 0.04, 0.04], [0, y + 0.14, d - 0.04], rail), _b(id + "bars", [0.025, 0.9, 0.025], [-w / 2 + 0.03, y + 0.55, d - 0.04], rail, _row(n, [(w - 0.06) / (n - 1), 0, 0]))]
## A shop front to stand on a house's ground floor (same `at` and `rot`). o: width 6, height 2.9, color (of the wood), inside (what is seen behind the glass), sign (a word) with sign_color, door "left" | "right" | "" (an open one: open true), shelves 0 (with loaves on them), panes 3, awning (stripes [a, b] or one colour), awning_deep 1.2.
func shop(name: String, at: Variant, o := {}) -> String:
	var w: float = o.get("width", 6.0); var h: float = o.get("height", 2.9); var c: Variant = o.get("color", "#14592a"); var inside: Variant = o.get("inside", "#f2c98f"); var side: String = o.get("door", "right"); var dw := 1.3 if side != "" else 0.0; var k := 1.0 if side == "right" else -1.0; var gw := w - dw; var gx := -k * dw / 2; var parts := []; var z: float = o.get("deep", 0.5)
	parts.append(_b("sign", [w, 0.5, 0.16], [0, h - 0.25, 0.08], c)); parts.append(_b("sill", [gw, 0.5, 0.14], [gx, 0.35, 0.07], c)); parts.append(_b("back", [gw - 0.1, h - 1.0, 0.02], [gx, h / 2 + 0.05, 0.03], inside)); var panes: int = o.get("panes", 3); parts.append(_b("bars", [0.1, h - 0.9, 0.14], [gx - gw / 2 + 0.05, h / 2 + 0.05, 0.1], c, _row(panes + 1, [(gw - 0.1) / panes, 0, 0])))
	var n: int = o.get("shelves", 0); var r := dice(name)
	for i in n:
		var y := 0.75 + (h - 1.35) * i / maxf(1.0, n - 0.4); parts.append(_b("shelf%d" % i, [gw - 0.2, 0.04, 0.12], [gx, y, 0.1], "#7a4a2a")); var loaves := mini(9, int(gw / 0.42)); parts.append(_p("loaf%d" % i, "blob", [r.randf_range(0.26, 0.36), r.randf_range(0.13, 0.2), 0.12], [gx - gw / 2 + 0.36, y + 0.09, 0.1], "#b5702c", {"roundness": 0.6}.merged(_row(loaves, [(gw - 0.6) / maxf(1.0, loaves - 1.0), 0, 0]))))
	if side != "":
		var dx := k * (w - dw) / 2; parts.append(_b("dframe", [dw, h - 0.4, 0.1], [dx, (h - 0.4) / 2, 0.05], c)); parts.append(_b("dark", [dw - 0.26, h - 0.7, 0.03], [dx, (h - 0.7) / 2, 0.1], inside if o.get("open", false) else shade(c, 0.12)))
		if o.get("open", false): parts.append(_b("leaf", [0.06, h - 0.75, dw - 0.3], [dx - k * (dw / 2 - 0.15), (h - 0.75) / 2, 0.12 + (dw - 0.3) / 2], shade(c, 0.05)))
	var id := sculpt(name, at, parts, o)
	if o.has("sign"): frame_in(at, o.get("rot", 0.0), func() -> void: words(id + "-sign", o.sign, [0, h - 0.4, 0.17], 0.3, o.get("sign_color", "#e0b04a"), 0.02))
	if o.has("awning"): frame_in(at, o.get("rot", 0.0), func() -> void: awning(id + "-awning", [gx, h - 0.45, 0.12], {"width": gw + 0.3, "color": o.awning, "deep": o.get("awning_deep", 1.2)}))
	return id
## What is made in `what` stands in the frame of a place and a yaw, itself inside the frame that holds now.
func frame_in(at: Variant, yaw: Variant, what: Callable) -> void: var was := base; base = was * Transform3D(Basis(Vector3.UP, deg_to_rad(float(yaw))), v3(at)); what.call(); base = was
## An awning that slopes away from a wall. o: width 4, deep 1.2, drop 0.5, color (one, or [a, b] for stripes), stripes 12.
func awning(name: String, at: Variant, o := {}) -> String:
	var w: float = o.get("width", 4.0); var d: float = o.get("deep", 1.2); var fall: float = o.get("drop", 0.5); var c: Variant = o.get("color", ["#c23a2e", "#f0e6d8"]); var two: bool = c is Array; var n: int = o.get("stripes", 12) if two else 1; var step := w / n; var tilt := rad_to_deg(atan2(fall, d)); var l := sqrt(d * d + fall * fall); var parts := []
	for i in (2 if two else 1): var many := (n + 1 - i) / 2 if two else 1; var more := _row(many, [step * 2, 0, 0]); var x := -w / 2 + step * (i + 0.5); var tone: Variant = c[i] if two else c; parts.append(_b("cloth%d" % i, [step, 0.03, l], [x, -fall / 2, d / 2], tone, {"rotation": [_r(tilt), 0, 0]}.merged(more))); parts.append(_b("skirt%d" % i, [step, 0.22, 0.03], [x, -fall - 0.1, d], tone, more))
	return sculpt(name, at, parts, o)
## An old street lamp: a turned iron post with a lantern. o: height 3.4, color, glass (its glow's colour, "" for an unlit one), shine 1.6, halo 1.2, light (true: a real lamp that shines on the street; 16 at most in a film), power 14, range 9.
func lantern(name: String, at: Variant, o := {}) -> String:
	var h: float = o.get("height", 3.4); var c: Variant = o.get("color", IRON); var g: String = o.get("glass", "#ffdf9a"); var y := h - 0.62
	var id := sculpt(name, at, [_p("foot", "lathe", [0.36, 0.5, 0.36], [0, 0.25, 0], c, {"profile": [[1, 0], [1, 0.12], [0.62, 0.3], [0.55, 0.7], [0.3, 1]]}), _p("post", "cylinder", [0.11, y - 0.4, 0.11], [0, 0.4 + (y - 0.4) / 2, 0], c, {"taper": 0.25}), _p("ring", "blob", [0.18, 0.1, 0.18], [0, h * 0.62, 0], c, {"roundness": 0.2}), _p("cup", "cylinder", [0.3, 0.08, 0.3], [0, y, 0], c), _b("bars", [0.025, 0.42, 0.025], [0.14, y + 0.25, 0.14], c, {"repeat": {"count": 4, "turn": [0, 90, 0], "pivot": [0, y, 0]}}), _p("hat", "convex", [0.46, 0.2, 0.46], [0, y + 0.55, 0], c, {"points": [[-0.5, -0.5, -0.5], [0.5, -0.5, -0.5], [0.5, -0.5, 0.5], [-0.5, -0.5, 0.5], [-0.1, 0.5, 0], [0.1, 0.5, 0]]}), _p("knob", "blob", [0.06, 0.1, 0.06], [0, y + 0.68, 0], c)], o)
	var top := v3(at) + Vector3(0, y + 0.05, 0); box(id + "-glass", top, [0.24, 0.4, 0.24], "#fff3d6" if g != "" else "#cfd6da", {"rot": o.get("rot", 0.0)}.merged({"glow": {"color": g, "intensity": o.get("shine", 1.6), "halo": o.get("halo", 1.2)}} if g != "" else {}))
	if o.get("light", false): lamp(id + "-light", "point", top + Vector3(0, 0.2, 0), {"color": g, "intensity": o.get("power", 14.0), "range": o.get("range", 9.0)})
	return id
## A road lamp: a tall pole with an arm over the road (along local +Z) and a flat head. o: height 6, arm 1.4, color, glass (the colour of its glow, "" off), shine 2, halo 3.5, light (true: a real spot straight down), power 500, angle 50, range 18.
func road_lamp(name: String, at: Variant, o := {}) -> String:
	var h: float = o.get("height", 6.0); var arm: float = o.get("arm", 1.4); var c: Variant = o.get("color", "#6d6a66"); var g: String = o.get("glass", "#fff0d0")
	var id := sculpt(name, at, [_p("pole", "cylinder", [0.14, h, 0.14], [0, h / 2, 0], c, {"taper": 0.35}), _b("arm", [0.06, 0.06, arm], [0, h - 0.05, arm / 2], c), _b("head", [0.22, 0.1, 0.5], [0, h, arm + 0.1], c)], o)
	frame_in(at, o.get("rot", 0.0), func() -> void:
		if g != "": box(id + "-glass", [0, h - 0.085, arm + 0.1], [0.18, 0.035, 0.42], "#fff6e0", {"glow": {"color": g, "intensity": o.get("shine", 2.0), "halo": o.get("halo", 3.5)}})
		if o.get("light", false): lamp(id + "-light", "spot", [0, h - 0.12, arm + 0.1], {"color": g, "intensity": o.get("power", 500.0), "angle": o.get("angle", 50.0), "softness": 0.6, "range": o.get("range", 18.0), "shadow": o.get("shadow", false)})); return id
## A road along local Z with its middle at `at`. o: long 60, wide 7, color, dashes (colour or false), edge (a line at each side: colour or false), dash [2, 3] (long, gap), walks 2 (width of the pavement on both sides, 0 none; [left, right]), walk_color, curb 0.14, cross [z, ..] zebra crossings.
func street(name: String, at: Variant, o := {}) -> String:
	var l: float = o.get("long", 60.0); var w: float = o.get("wide", 7.0); var c: Variant = o.get("color", "#4a4a4d"); var line: Variant = o.get("dashes", "#e8e4d8"); var dash: Array = _nums(o.get("dash", [2.0, 3.0])); var walk: Variant = o.get("walks", 2.0); var sides: Array = walk if walk is Array else [walk, walk]; var up: float = o.get("curb", 0.14); var parts := [_b("road", [w, 0.02, l], [0, 0.01, 0], c)]
	if line is String:
		var step: float = dash[0] + dash[1]; var n := int(l / step); var groups := ceili(n / 60.0)
		for i in groups: var many := mini(60, n - i * 60); parts.append(_b("dash%d" % i, [0.13, 0.006, dash[0]], [0, 0.022, -l / 2 + step * (i * 60 + 0.5)], line, _row(many, [0, 0, step])))
	if o.get("edge") is String: for k: int in [-1, 1]: parts.append(_b("edge%s" % ("l" if k < 0 else "r"), [0.1, 0.006, l], [k * (w / 2 - 0.25), 0.022, 0], o.edge))
	for i in o.get("cross", []).size(): var z: float = o.cross[i]; var n := int((w - 0.4) / 0.95); parts.append(_b("zebra%d" % i, [0.5, 0.006, 2.6], [-(n - 1) * 0.475, 0.023, z], o.get("cross_color", "#e8e4d8"), _row(n, [0.95, 0, 0])))
	for i in 2:
		var ww: float = sides[i]; var k := -1.0 if i == 0 else 1.0
		if ww > 0: parts.append(_b("walk%d" % i, [ww, up, l], [k * (w / 2 + ww / 2 + 0.12), up / 2, 0], o.get("walk_color", "#8a867e"))); parts.append(_b("curb%d" % i, [0.14, up + 0.015, l], [k * (w / 2 + 0.07), up / 2, 0], shade(o.get("walk_color", "#8a867e"), 0.12)))
	return sculpt(name, at, parts, o)
## Square paving: a slab with grooves across it. o: size [20, 20], tile 2.4, color, groove (colour), wide 0.06, turn (degrees the pattern is turned; the slab stays), top 0.04 (its height).
func paving(name: String, at: Variant, o := {}) -> String:
	var s: Array = _nums(o.get("size", [20, 20])); var t: float = o.get("tile", 2.4); var c: Variant = o.get("color", "#c4ae98"); var g: Variant = o.get("groove", shade(c, -0.38)); var top: float = o.get("top", 0.04); var wide: float = o.get("wide", 0.06); var parts := [_b("slab", [s[0], top, s[1]], [0, top / 2, 0], c)]; var turn: float = deg_to_rad(o.get("turn", 0.0)); var far: float = Vector2(s[0], s[1]).length(); var i := 0
	for way in 2:
		var dir := Vector2(cos(turn + way * PI / 2), sin(turn + way * PI / 2)); var side := Vector2(-dir.y, dir.x)
		for k in range(-int(far / t / 2), int(far / t / 2) + 1):
			var cut := _clip(side * (k * t + t * 0.5), dir, s); if cut.is_empty() or parts.size() >= 48: continue
			var mid: Vector2 = (cut[0] + cut[1]) / 2; parts.append(_b("groove%d" % i, [cut[0].distance_to(cut[1]), 0.004, wide], [_r(mid.x), top + 0.001, _r(mid.y)], g, {"rotation": [0, _r(-rad_to_deg(dir.angle())), 0]})); i += 1
	return sculpt(name, at, parts, o)
static func _clip(p: Vector2, d: Vector2, s: Array) -> Array:
	var lo := -INF; var hi := INF
	for k in 2:
		var half: float = s[k] / 2.0; if absf(d[k]) < 1e-6: if absf(p[k]) > half: return []
		else: continue
		var a: float = (-half - p[k]) / d[k]; var b: float = (half - p[k]) / d[k]; lo = maxf(lo, minf(a, b)); hi = minf(hi, maxf(a, b))
	return [p + d * lo, p + d * hi] if hi - lo > 0.2 else []
## A dark block at night with some lit windows on its front (+Z) and, with `side`, on the wall that looks along +X. o: size [12, 14, 10], color, grid [columns, rows], lit: how many of 100 are lit (30), warm / cold (two colours), window [1.1, 1.5], seed, side false.
func block(name: String, at: Variant, o := {}) -> String:
	var s: Array = _nums(o.get("size", [12.0, 14.0, 10.0])); var grid: Array = o.get("grid", [5, 4]); var win: Array = _nums(o.get("window", [1.1, 1.5])); var r := dice(o.get("seed", name)); var tones := {"warm": [], "cold": []}; var c: Variant = o.get("color", "#1c1d22"); var id := box(name, _back(at, s[2] / 2.0, o), s, c, o)
	for wall in (2 if o.get("side", false) else 1):
		var long: float = s[2] if wall else s[0]
		for x: int in grid[0]: for y: int in grid[1]:
			if r.randi_range(0, 99) >= int(o.get("lit", 30)): continue
			var u: float = -long / 2 + long * (x + 0.5) / grid[0]; var v: float = 2.6 + (s[1] - 3.6) * (y + 0.5) / grid[1]; var list: Array = tones["cold" if r.randf() < o.get("cool", 0.25) else "warm"]
			if list.size() < 48: list.append(_b("w%d" % list.size(), [win[0], win[1], 0.04] if wall == 0 else [0.04, win[1], win[0]], [u, v, 0.02] if wall == 0 else [s[0] / 2 + 0.02, v, -s[2] / 2 + u], "#ffffff"))
	for tone: String in tones: if tones[tone].size(): sculpt("%s-%s" % [id, tone], at, tones[tone], {"rot": o.get("rot", 0.0), "glow": {"color": o.get(tone, "#ffe29a" if tone == "warm" else "#cfe4ff"), "intensity": o.get("bright", 0.9), "halo": 0}})
	return id
static func _back(at: Variant, by: float, o: Dictionary) -> Vector3: return v3(at) - Basis(Vector3.UP, deg_to_rad(float(o.get("rot", 0.0)))) * Vector3(0, 0, by)
## A power pole. o: height 8, color, arms 2, stripes (true: yellow and black round its foot), box (true: a transformer).
func pole(name: String, at: Variant, o := {}) -> String:
	var h: float = o.get("height", 8.0); var c: Variant = o.get("color", "#5b5048"); var parts := [_p("pole", "cylinder", [0.28, h, 0.28], [0, h / 2, 0], c, {"taper": 0.25})]
	for i in int(o.get("arms", 2)): parts.append(_b("arm%d" % i, [1.7, 0.1, 0.1], [0, h - 0.45 - i * 0.6, 0.12], c)); parts.append(_p("cap%d" % i, "cylinder", [0.08, 0.14, 0.08], [-0.75, h - 0.33 - i * 0.6, 0.12], "#8f8f94", _row(4, [0.5, 0, 0])))
	if o.get("stripes", false): parts.append(_p("bandb", "cylinder", [0.32, 1.25, 0.32], [0, 1.2, 0], "#141414")); parts.append(_p("bandy", "cylinder", [0.335, 0.25, 0.335], [0, 0.72, 0], "#f0a020", _row(3, [0, 0.45, 0])))
	if o.get("box", false): parts.append(_p("tank", "cylinder", [0.5, 0.8, 0.5], [0.42, h - 2.2, 0], "#6a6f74"))
	return sculpt(name, at, parts, o)
## Cables that hang from point to point, [[x, y, z], ..] in the world. o: sag 0.5, thick 0.03, color, count 1 and gap [0.5, 0, 0] for several beside each other.
func cables(name: String, points: Array, o := {}) -> String:
	var parts := []; var sag: float = o.get("sag", 0.5); var gap := v3(o.get("gap", [0.5, 0, 0]))
	for i in points.size() - 1:
		for k in int(o.get("count", 1)):
			var a := v3(points[i]) + gap * k; var b := v3(points[i + 1]) + gap * k; var pts := range(9).map(func(j: int) -> Vector3: var t := j / 8.0; return a.lerp(b, t) - Vector3(0, 4.0 * sag * t * (1 - t), 0)); var lo: Vector3 = pts[0]; var hi: Vector3 = pts[0]
			for p: Vector3 in pts: lo = lo.min(p); hi = hi.max(p)
			var th: float = o.get("thick", 0.03); var size := (hi - lo).max(Vector3.ZERO) + Vector3.ONE * th * 1.02; var mid := (lo + hi) / 2; var path := pts.map(func(p: Vector3) -> Array: var q := (p - mid) / (size - Vector3.ONE * th); return [clampf(q.x, -0.5, 0.5), clampf(q.y, -0.5, 0.5), clampf(q.z, -0.5, 0.5)])
			parts.append(_p("c%d_%d" % [i, k], "tube", [size.x, size.y, size.z], [mid.x, mid.y, mid.z], o.get("color", "#141417"), {"path": path, "thickness": th}))
	return sculpt(name, [0, 0, 0], parts, o)
## Steps up along local -Z, the lowest at `at`. o: count 3, width 2.4, deep 0.35, rise 0.17, color, sides (true: each step also goes round at both ends).
func steps(name: String, at: Variant, o := {}) -> String:
	var n: int = o.get("count", 3); var w: float = o.get("width", 2.4); var d: float = o.get("deep", 0.35); var u: float = o.get("rise", 0.17); var parts := []; var round: bool = o.get("sides", false)
	for i in n: var deep: float = d * (n - i) + o.get("landing", 0.6); parts.append(_b("step%d" % i, [w + (d * 2 * (n - 1 - i) if round else 0.0), u, deep], [0, u * (i + 0.5), -d * i - deep / 2], o.get("color", "#c4b29c")))
	return sculpt(name, at, parts, o)
## A park bench that looks along +Z. o: width 1.7, wood, iron.
func bench(name: String, at: Variant, o := {}) -> String:
	var w: float = o.get("width", 1.7); var c: Variant = o.get("wood", "#b5702c"); var iron: Variant = o.get("iron", IRON); return sculpt(name, at, [_b("seat", [w, 0.04, 0.11], [0, 0.44, 0.2], c, _row(4, [0, 0, -0.125])), _b("back", [w, 0.11, 0.035], [0, 0.6, -0.27], c, {"rotation": [-10, 0, 0]}.merged(_row(3, [0, 0.14, -0.025]))), _b("leg", [0.06, 0.44, 0.46], [-w / 2 + 0.14, 0.21, 0], iron, _row(2, [w - 0.28, 0, 0])), _b("stay", [0.05, 0.55, 0.05], [-w / 2 + 0.14, 0.66, -0.3], iron, {"rotation": [-10, 0, 0]}.merged(_row(2, [w - 0.28, 0, 0])))], o)
## A café table with chairs round it. o: chairs 4, wood, parasol (a colour, or false), rim (the colour of its edge).
func table(name: String, at: Variant, o := {}) -> String:
	var c: Variant = o.get("wood", "#d08a3a"); var parts := [_p("top", "cylinder", [0.75, 0.04, 0.75], [0, 0.73, 0], "#efe6d6"), _p("leg", "cylinder", [0.06, 0.72, 0.06], [0, 0.36, 0], IRON), _p("foot", "cylinder", [0.42, 0.04, 0.42], [0, 0.02, 0], IRON)]; var n: int = o.get("chairs", 4); var round := {"repeat": {"count": n, "turn": [0, 360.0 / n, 0], "pivot": [0, 0, 0]}} if n > 1 else {}
	if n > 0: parts.append(_b("seat", [0.4, 0.05, 0.4], [0, 0.45, 0.72], c, round)); parts.append(_b("back", [0.4, 0.34, 0.04], [0, 0.72, 0.92], c, round)); for q: Array in [[-0.17, 0.55], [0.17, 0.55], [-0.17, 0.9], [0.17, 0.9]]: parts.append(_b("l%d%d" % [int(q[0] > 0), int(q[1] > 0.7)], [0.03, 0.44, 0.03], [q[0], 0.22, q[1]], IRON, round))
	if o.get("parasol") is String: parts.append(_p("mast", "cylinder", [0.05, 2.3, 0.05], [0, 1.15, 0], "#7a4a2a")); parts.append(_p("shade", "cylinder", [2.5, 0.42, 2.5], [0, 2.36, 0], o.parasol, {"taper": 0.96})); parts.append(_p("rim", "cylinder", [2.52, 0.12, 2.52], [0, 2.1, 0], o.get("rim", "#a8322a")))
	return sculpt(name, at, parts, o)
## A pot with a round bush. o: pot (colour), size 0.45, leaf, flowers (a colour).
func planter(name: String, at: Variant, o := {}) -> String:
	var k: float = o.get("size", 0.45); var parts := [_p("pot", "lathe", [k, k * 0.9, k], [0, k * 0.45, 0], o.get("pot", "#c2622c"), {"profile": [[0.72, 0], [0.92, 0.8], [1, 0.82], [1, 1], [0.86, 1]]}), _p("leaves", "blob", [k * 1.25, k * 1.2, k * 1.25], [0, k * 1.4, 0], o.get("leaf", LEAF), {"material": "foliage", "detail": {"amount": 0.4, "scale": 5, "seed": 3}})]
	if o.has("flowers"): for i in 7: var a := TAU * i / 7.0; parts.append(_p("bloom%d" % i, "blob", [k * 0.24, k * 0.2, k * 0.24], [cos(a) * k * 0.5, k * (1.6 + 0.24 * (i % 2)), sin(a) * k * 0.5], o.flowers))
	return sculpt(name, at, parts, o)
## A round fountain. o: size 4.4, stone, water.
func fountain(name: String, at: Variant, o := {}) -> String:
	var k: float = o.get("size", 4.4); var c: Variant = o.get("stone", "#d8b48c"); return sculpt(name, at, [_p("wall", "lathe", [k, 0.62, k], [0, 0.31, 0], c, {"smooth": false, "profile": [[0.97, 0], [0.97, 0.8], [1, 0.82], [1, 1]]}), _p("hollow", "cylinder", [k * 0.88, 0.6, k * 0.88], [0, 0.45, 0], c, {"op": "subtract", "parent": "wall"}), _p("water", "cylinder", [k * 0.88, 0.05, k * 0.88], [0, 0.45, 0], o.get("water", "#3d5a62")), _p("stem", "lathe", [k * 0.2, 1.5, k * 0.2], [0, 0.95, 0], c, {"profile": [[1, 0], [1, 0.16], [0.6, 0.2], [0.5, 0.8], [0.8, 1]]}), _p("bowl", "lathe", [k * 0.42, 0.34, k * 0.42], [0, 1.8, 0], c, {"profile": [[0.25, 0], [0.7, 0.4], [1, 0.85], [1, 1], [0.9, 1]]}), _p("full", "cylinder", [k * 0.36, 0.02, k * 0.36], [0, 1.965, 0], o.get("water", "#3d5a62")), _p("top", "lathe", [k * 0.12, 0.75, k * 0.12], [0, 2.25, 0], c, {"profile": [[0.6, 0], [0.4, 0.5], [1, 0.8], [0.5, 1], [0, 1]]})], o)
## A wheel whose axle is local X and whose hub is at `at`. o: r 0.35, wide 0.2, tyre, rim (colour), spokes 0. Give it to film.move with {"roll": r}.
func wheel(name: String, at: Variant, o := {}) -> String:
	var r: float = o.get("r", 0.35); var w: float = o.get("wide", 0.2); var lie := {"rotation": [0, 0, 90]}; var n: int = o.get("spokes", 0); var parts := [_p("tyre", "torus", [r * 2, r * 2, minf(w, r * 0.8)], [0, 0, 0], o.get("tyre", "#17181a"), {"rotation": [0, 90, 0]})] if n else [_p("tyre", "cylinder", [r * 2, w, r * 2], [0, 0, 0], o.get("tyre", "#17181a"), lie), _p("rim", "cylinder", [r * 1.2, w + 0.02, r * 1.2], [0, 0, 0], o.get("rim", "#8f959b"), lie)]
	for i in n: parts.append(_b("spoke%d" % i, [0.016, r * 1.9, 0.016], [0, 0, 0], o.get("rim", "#8f959b"), {"rotation": [180.0 * i / n, 0, 0]}))
	parts.append(_p("hub", "cylinder", [r * 0.3, w + 0.05, r * 0.3], [0, 0, 0], shade(o.get("rim", "#8f959b"), -0.3), lie)); if n == 0: for i in 3: parts.append(_b("nut%d" % i, [w + 0.03, r * 0.16, r * 0.9], [0, 0, 0], shade(o.get("rim", "#8f959b"), -0.45), {"rotation": [60.0 * i, 0, 0]}))
	return sculpt(name, at, parts, o)
