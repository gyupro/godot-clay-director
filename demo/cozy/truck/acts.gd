extends RefCounted
## What the two people do, as motion specs.   License: AGPL-3.0-or-later (godot_clay).
const Place := preload("res://demo/cozy/truck/place.gd")
const FLOOR := 0.56          # the cab's
## A point of the truck where it waits, as the driver's specs count it (from the cab's floor).
static func at(x: float, y: float, z: float) -> Array: return [x + Place.START.x, y - FLOOR, z + Place.START.z]
static func _grip(side: String, f0: int, reach := 12, on := "", elbow := [0.5, -1, -0.1]) -> Dictionary: return {"skill": "reachGrip", "f0": f0, "args": {"anchor": "rim" + side, "side": side, "reach": reach, "hold": 900, "elbow": [elbow[0] if side == "l" else -elbow[0], elbow[1], elbow[2]], "define": {"kind": "object", "object": on if on != "" else "grip-" + side}}}
const SIT := {"skill": "sitInSeat", "f0": 0, "args": {"seat": "seat", "floor": 0.0}}
static func _legs() -> Dictionary: return {"foot_l": at(Place.SEAT.x + 0.13, FLOOR + 0.13, -0.38), "foot_r": at(Place.SEAT.x - 0.13, FLOOR + 0.13, -0.38), "knee_l": [0.35, 0.3, 1], "knee_r": [-0.35, 0.3, 1]}
static func _keys(rows: Array) -> Array: return rows.map(func(r: Array) -> Dictionary: return {"f": r[0], "set": r[1]})

## Lights a cigarette, breathes out, a hand on the wheel, draws again. From frame 0.
static func smokes(kit: Dictionary) -> Dictionary:
	return {"frames": 291, "label": "smokes at the wheel", "fix": {"retime": false, "self": true}, "anchors": {"swing": {"kind": "body", "p": [0.19, 0.27, 0.26]}, "lpocket": {"kind": "body", "p": [0.31, -0.03, 0.12]}, "hold": {"kind": "body", "p": [-0.16, 0.12, 0.24]}, "mouthOut": {"kind": "body", "p": [-0.12, 0.45, 0.24]}}, "use": [SIT, {"skill": "smokeCigarette", "f0": 1, "args": {"kit": kit, "until": 290}}, _grip("l", 121, 20)],
		"keys": _keys([[0, _legs().merged({"w_swing_l": 0, "armw_l": 0, "armw_r": 0, "aswing_l": 12, "aswing_r": 12, "abend_l": 30, "abend_r": 30, "spine_pitch": -6, "head_pitch": 4})], [81, {"w_swing_l": 0}], [91, {"w_flame_l": 0, "w_swing_l": 1, "w_lpocket_l": 0, "wtwist_l": -40, "wflex_l": -25, "elbow_l": [0.5, -1, 0]}], [101, {"w_swing_l": 0, "w_lpocket_l": 1, "wtwist_l": 0, "wflex_l": 0, "elbow_l": [0.2, -1, -0.35]}], [105, {"elbow_l": [0.2, -1, -0.35]}], [114, {"elbow_l": [0.2, -1, -0.35]}], [121, {"armw_l": 1, "w_lpocket_l": 1}], [124, {"w_lpocket_l": 1}], [139, {"w_lpocket_l": 0}], [250, {"armw_l": 1, "w_riml_l": 1}], [290, {"armw_l": 1, "w_riml_l": 1}]])}
## Drives off with one hand on the wheel and tells somebody something with the other. From frame 340.
static func talks() -> Dictionary:
	return {"frames": 90, "label": "talks", "use": [SIT, _grip("l", 0, 8)], "keys": _keys([
		[0, _legs().merged({"spine_pitch": -6, "head_pitch": 4, "head_yaw": 0, "armw_r": 1, "hand_r": at(-0.6, 1.24, -0.72), "elbow_r": [-0.5, -1, -0.2], "fingers_r": {"relaxed": 1}, "wflex_r": 0, "wtwist_r": 0})],
		[44, {"hand_r": at(-0.6, 1.3, -0.74), "head_yaw": 0}], [54, {"hand_r": at(-0.57, 1.45, -0.72), "wflex_r": -20, "head_yaw": -8, "head_pitch": 1}],
		[62, {"hand_r": at(-0.57, 1.46, -0.7), "wflex_r": -8, "head_yaw": -6, "head_pitch": 3}], [68, {"hand_r": at(-0.56, 1.5, -0.74), "wflex_r": -26, "wtwist_r": 15, "head_yaw": -10, "head_pitch": -1, "spine_pitch": -4}],
		[74, {"hand_r": at(-0.57, 1.46, -0.7), "wflex_r": -10, "head_pitch": 4}], [80, {"hand_r": at(-0.57, 1.5, -0.72), "wflex_r": -28, "head_pitch": -1, "head_yaw": -10}], [88, {"hand_r": at(-0.6, 1.32, -0.74), "wflex_r": 0, "wtwist_r": 0, "head_yaw": 0, "head_pitch": 3, "spine_pitch": -6}]])}
## Both hands on the wheel, sees somebody, brakes, is thrown forward; later looks up. From frame 425.
static func brakes() -> Dictionary:
	return {"frames": 295, "label": "brakes, looks up", "use": [SIT, _grip("l", 0, 10, "grip-low", [1, -0.3, -0.1]), _grip("r", 0, 10, "", [1, -0.3, -0.1])], "keys": _keys([
		[0, _legs().merged({"spine_pitch": -11, "head_pitch": 10, "head_yaw": 0})], [22, {"head_yaw": -7, "head_pitch": 5}], [34, {"head_yaw": 0, "head_pitch": 10, "spine_pitch": -11}], [40, {"head_pitch": 2, "spine_pitch": -13, "foot_r": at(Place.SEAT.x - 0.13, FLOOR + 0.13, -0.4)}],
		[45, {"foot_r": at(Place.SEAT.x - 0.05, FLOOR + 0.12, -0.33), "spine_pitch": -11, "head_pitch": -2}], [54, {"spine_pitch": -12, "head_pitch": 1}], [60, {"spine_pitch": 12, "head_pitch": 12}], [68, {"spine_pitch": 3, "head_pitch": 2}], [74, {"spine_pitch": 2, "head_pitch": 0}], [78, {"spine_pitch": 10, "head_pitch": 16, "head_yaw": 14}], [92, {"spine_pitch": 3, "head_pitch": 6, "head_yaw": 6}],
		[129, {"spine_pitch": 2, "head_pitch": 4, "head_yaw": 0}], [137, {"spine_pitch": -9, "head_pitch": -3}], [150, {"spine_pitch": -5, "head_pitch": 3}], [240, {"spine_pitch": -4, "head_pitch": 7, "head_yaw": -4}], [250, {"spine_pitch": -4, "head_pitch": 5, "head_yaw": -4}], [284, {"spine_pitch": -8, "head_pitch": -14, "head_yaw": 3}], [294, {"spine_pitch": -8, "head_pitch": -16, "head_yaw": 3}]])}

## Walks slowly over the road, eyes on a phone, and stands still in the lane to read. From frame 162 to the hit at 501.
static func strolls() -> Dictionary:
	return {"frames": 340, "label": "walks with a phone", "use": [{"skill": "standIdle", "f0": 0, "args": {"at": [-6.6, Place.CROSS], "heading": 90}}, {"skill": "walkTo", "f0": 4, "args": {"to": [0.26, Place.CROSS], "steps": 17, "step": 0.4036, "period": 18, "swing": 10, "armSwing": 9}}],
		"anchors": {"view": {"kind": "body", "p": [-0.05, 0.18, 0.27]}}, "keys": _keys([[0, {"armw_r": 1, "w_view_r": 1, "elbow_r": [-0.4, -1, -0.2], "fingers_r": {"grip": 0.7}, "wtwist_r": 60, "wflex_r": -10, "head_pitch": 30, "spine_pitch": 6}], [339, {"armw_r": 1, "w_view_r": 1, "head_pitch": 30, "spine_pitch": 6}]])}

static func _soft(x: float) -> float: return smoothstep(0.0, 1.0, x)
static func _along(rows: Array, k: float) -> Variant:          # [[frame, number or Vector3], ..]
	for i in rows.size() - 1: if k < rows[i + 1][0]: return lerp(rows[i][1], rows[i + 1][1], _soft((k - rows[i][0]) / float(rows[i + 1][0] - rows[i][0])))
	return rows[-1][1]
## Thrown by the truck (frame 0 is the hit, 500 of the film): flies on the back, turns flat round in the air, slides to a halt with the feet to the pavement, and from 88 on is drawn up into the light.
## The engine's hitReaction flies too low for it, so the way of the hips is written here: a throw with 3.5 m/s upwards and 7 along the road, then a slide.
const FLY := 0.9
static func hips(k: float) -> Vector3:
	var t := maxf(0.0, k - 1.0) / 24.0; if t < FLY: return Vector3(0.26 + 2.05 * t, 0.86 + 3.54 * t - 4.905 * t * t, Place.CROSS + 0.18 + 6.9 * t)
	var u := minf(t - FLY, 0.68); var way := 5.0 * u - 3.68 * u * u; var p := Vector3(2.105 + 0.35 * way, 0.16 + (0.06 * sin(PI * u / 0.26) if u < 0.26 else 0.0), Place.CROSS + 6.39 + 0.94 * way)
	var r := clampf((k - 86.0) / 75.0, 0.0, 1.0); return Vector3(lerpf(p.x, Place.DISC.x, _soft(r * 2.0)), p.y + 7.2 * r * r, lerpf(p.z, Place.DISC.z, _soft(r * 2.0)))
static func thrown() -> Dictionary:
	var keys := []; var k := 0
	while k <= 164:
		var yaw: float = _along([[0, 90.0], [10, 196.0], [27, 112.0], [88, 112.0], [164, 40.0]], k); var pitch: float = _along([[0, 0.0], [10, -84.0], [16, -104.0], [24, -74.0], [30, -90.0], [92, -90.0], [116, -80.0], [164, -84.0]], k); var roll: float = _along([[0, 0.0], [8, 16.0], [22, -6.0], [34, 8.0], [92, 8.0], [120, -7.0], [144, 6.0], [164, 0.0]], k)
		var hips := hips(k); var turn := Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Basis(Vector3.BACK, deg_to_rad(roll)); var foot := {}
		for s: Array in [["l", [[0, Vector3(0.1, -0.93, 0)], [8, Vector3(0.16, -0.6, 0.42)], [16, Vector3(0.24, -0.6, 0.5)], [22, Vector3(0.26, -0.72, 0.42)], [31, Vector3(0.38, -0.84, -0.04)], [92, Vector3(0.38, -0.84, -0.04)], [116, Vector3(0.24, -0.8, -0.26)]]], ["r", [[0, Vector3(-0.1, -0.93, 0)], [6, Vector3(-0.12, -0.86, -0.18)], [14, Vector3(-0.16, -0.82, 0.12)], [21, Vector3(-0.22, -0.66, 0.5)], [33, Vector3(-0.52, -0.74, -0.04)], [92, Vector3(-0.52, -0.74, -0.04)], [116, Vector3(-0.22, -0.78, -0.34)]]]]:
			var p: Vector3 = hips + turn * (_along(s[1], k) as Vector3) * 0.88; p.y = maxf(p.y, 0.1); foot["foot_" + s[0]] = [p.x, p.y, p.z]; foot["fyaw_" + s[0]] = yaw; foot["fpitch_" + s[0]] = _along([[0, 0.0], [12, 30.0], [30, -40.0], [92, -40.0], [116, 25.0]], k) if absf(pitch) > 30 else 0.0; foot["knee_" + s[0]] = [0.12 if s[0] == "l" else -0.12, -sin(deg_to_rad(pitch)), maxf(0.05, cos(deg_to_rad(pitch)))]
		keys.append({"f": k, "set": foot.merged({"root": [hips.x, hips.y, hips.z], "yaw": yaw, "pitch": pitch, "roll": roll, "armw_l": 0, "armw_r": 0, "spine_pitch": _along([[0, 4.0], [4, -18.0], [12, 6.0], [21, 34.0], [30, -4.0], [92, 0.0], [112, -20.0]], k), "spine_yaw": _along([[0, 0.0], [9, 18.0], [22, -8.0], [34, 6.0], [92, 6.0], [116, 0.0]], k), "head_pitch": _along([[0, 26.0], [4, -24.0], [12, 10.0], [22, 30.0], [29, -10.0], [92, -6.0], [112, -34.0]], k), "head_yaw": _along([[0, 0.0], [24, 0.0], [36, 34.0], [92, 34.0], [116, 0.0]], k),
			"arm_rest": _along([[0, 72.0], [6, 40.0], [22, 20.0], [32, 26.0], [92, 26.0], [114, 14.0]], k), "aswing_l": _along([[0, 0.0], [8, 88.0], [15, 150.0], [22, 70.0], [32, 4.0], [92, 4.0], [114, -30.0]], k), "aswing_r": _along([[0, 40.0], [8, 128.0], [15, 70.0], [22, 100.0], [31, 6.0], [92, 6.0], [116, -26.0]], k),
			"abend_l": _along([[0, 12.0], [8, 30.0], [22, 24.0], [32, 34.0], [92, 34.0], [114, 22.0]], k), "abend_r": _along([[0, 90.0], [8, 24.0], [22, 40.0], [32, 60.0], [92, 60.0], [114, 26.0]], k), "fingers_l": {"relaxed": 1}, "fingers_r": {"relaxed": 1}})})
		k += 2 if k < 40 or k > 86 else 8 if k < 80 else 2
	return {"frames": 166, "label": "thrown, lies, is drawn up", "fix": false, "flow": false, "keys": keys}
