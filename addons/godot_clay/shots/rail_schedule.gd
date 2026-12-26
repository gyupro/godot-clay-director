extends RefCounted
## When a camera rides its rails: the frames of the shot, both ends counted, never fewer than ten.   Ported from CozyClay 3.3.10: src/camera-rail-schedule.js.
## License: AGPL-3.0-or-later (godot_clay).
## stored: null (an old shot: all of it) | {mode: "range", startFrame, endFrame} | {mode: "off"}.   resolved: {kind: none | too-short | off | range | legacy, startFrame, endFrame}
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const LEAST := 10

static func usable(rail: Variant) -> bool: return rail is Array and rail.size() >= 2 and rail.all(func(p: Variant) -> bool: return p is Dictionary and JS.is_num(p.get("x")) and JS.is_num(p.get("z")))
static func _field(d: Variant, key: String) -> Variant: return d.get(key) if d is Dictionary else null
static func _fit(from: Variant, to: Variant, count: Variant) -> Variant:
	if not (JS.is_num(from) and JS.is_num(to) and JS.is_num(count)): return null
	var last := floori(count) - 1
	if last < 0: return null
	var a := clampi(JS.round_i(from), 0, last); var b := clampi(JS.round_i(to), 0, last)
	if a > b: return null
	if b - a < LEAST - 1:
		if count < LEAST: return null
		b = mini(last, a + LEAST - 1); a = maxi(0, b - LEAST + 1)
	return {"startFrame": a, "endFrame": b}
static func whole(count: Variant) -> Variant: return {"startFrame": 0, "endFrame": floori(count) - 1} if JS.is_num(count) and count >= LEAST else null
## A rail drawn anew keeps the frames somebody chose.
static func for_new_rail(existing: Variant, count: Variant) -> Variant: return existing if existing is Dictionary and existing.get("mode") == "range" else whole(count)
static func clamped(r: Variant, count: Variant) -> Variant: return _fit(r.get("startFrame"), r.get("endFrame"), count) if r is Dictionary else null
static func moved(r: Variant, delta: Variant, count: Variant) -> Variant:
	if not r is Dictionary or not JS.is_num(delta) or not JS.is_num(count) or not JS.is_num(r.get("startFrame")) or not JS.is_num(r.get("endFrame")): return null
	var a := JS.round_i(r.startFrame); var b := JS.round_i(r.endFrame); var long := b - a + 1
	if a > b or long < LEAST or long > count: return null
	var last := floori(count) - 1
	if last < 0: return null
	var at := maxi(0, mini(a + JS.round_i(delta), last - long + 1)); return {"startFrame": at, "endFrame": at + long - 1}
static func resized(r: Variant, edge: Variant, frame: Variant, count: Variant) -> Variant:
	if not r is Dictionary or not edge in ["start", "end"] or not JS.is_num(frame) or not JS.is_num(count) or not JS.is_num(r.get("startFrame")) or not JS.is_num(r.get("endFrame")): return null
	var last := floori(count) - 1
	if last < 0: return null
	var a := clampi(JS.round_i(r.startFrame), 0, last); var b := clampi(JS.round_i(r.endFrame), 0, last)
	if a > b: return null
	var to := clampi(JS.round_i(frame), 0, last)
	if edge == "end": return null if a + LEAST - 1 > last else {"startFrame": a, "endFrame": maxi(a + LEAST - 1, to)}
	return null if b - LEAST + 1 < 0 else {"startFrame": mini(b - LEAST + 1, to), "endFrame": b}
static func resolve(rail_follow: Variant, rail: Variant, count: Variant) -> Dictionary:
	if not usable(rail): return {"kind": "none"}
	if not JS.is_num(count) or count < LEAST: return {"kind": "too-short"}
	if not JS.truthy(rail_follow): return {"kind": "legacy", "startFrame": 0, "endFrame": floori(count) - 1}
	if _field(rail_follow, "mode") == "range":
		var f: Variant = _fit(rail_follow.get("startFrame"), rail_follow.get("endFrame"), count)
		if f != null: return {"kind": "range", "startFrame": f.startFrame, "endFrame": f.endFrame}
	return {"kind": "off"}
static func active_at(s: Variant, frame: Variant) -> bool: return s is Dictionary and JS.is_num(frame) and s.get("kind") in ["range", "legacy"] and frame >= s.startFrame and frame <= s.endFrame
## Who moves the camera at this frame: "rail", "keys" or "none".
static func owner(follow: Variant, rail_usable: bool, s: Variant, frame: Variant) -> String:
	if not (follow is bool and follow) or not rail_usable: return "none"
	return "rail" if active_at(s, frame) else "keys" if s is Dictionary and s.get("kind") in ["range", "legacy"] else "none"
