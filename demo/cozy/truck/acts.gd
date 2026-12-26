extends RefCounted
## What the two people do, as motion specs.   License: AGPL-3.0-or-later (godot_clay).
const Place := preload("res://demo/cozy/truck/place.gd")
const FLOOR := 0.83          # the cab's
## A point of the truck where it waits, as the driver's specs count it (from the cab's floor).
static func at(x: float, y: float, z: float) -> Array: return [x + Place.START.x, y - FLOOR, z + Place.START.z]
static func _grip(side: String, f0: int, reach := 12) -> Dictionary: return {"skill": "reachGrip", "f0": f0, "args": {"anchor": "rim" + side, "side": side, "reach": reach, "hold": 900, "elbow": [0.5 if side == "l" else -0.5, -1, -0.1], "define": {"kind": "object", "object": "grip-" + side}}}
const SIT := {"skill": "sitInSeat", "f0": 0, "args": {"seat": "seat", "floor": 0.0}}
static func _legs() -> Dictionary: return {"foot_l": at(0.66, FLOOR + 0.09, -0.6), "foot_r": at(0.26, FLOOR + 0.09, -0.6), "knee_l": [0.35, 0.3, 1], "knee_r": [-0.35, 0.3, 1]}
static func _keys(rows: Array) -> Array: return rows.map(func(r: Array) -> Dictionary: return {"f": r[0], "set": r[1]})

## Lights a cigarette, breathes out, a hand on the wheel, draws again. From frame 0.
static func smokes(kit: Dictionary) -> Dictionary:
	return {"frames": 292, "label": "smokes at the wheel", "fix": {"retime": false}, "use": [SIT, {"skill": "smokeCigarette", "f0": 1, "args": {"kit": kit, "until": 290}}, _grip("l", 121, 14)],
		"anchors": {"lpocket": {"kind": "body", "p": [0.29, -0.06, 0.02]}, "hold": {"kind": "body", "p": [-0.15, 0.16, 0.26]}},
		"keys": _keys([[0, _legs().merged({"armw_l": 0, "armw_r": 0, "aswing_l": 12, "aswing_r": 12, "abend_l": 30, "abend_r": 30, "spine_pitch": -6, "head_pitch": 4})], [250, {"armw_l": 1, "w_riml_l": 1}]])}
## Drives off with one hand on the wheel and tells somebody something with the other. From frame 340.
static func talks() -> Dictionary:
	return {"frames": 90, "label": "talks", "use": [SIT, _grip("l", 0, 8)], "keys": _keys([
		[0, _legs().merged({"spine_pitch": -6, "head_pitch": 4, "head_yaw": 0, "armw_r": 1, "hand_r": at(0.24, 1.5, -0.86), "elbow_r": [-0.5, -1, -0.2], "fingers_r": {"relaxed": 1}, "wflex_r": 0, "wtwist_r": 0})],
		[30, {"hand_r": at(0.22, 1.52, -0.86), "head_yaw": 0}], [42, {"hand_r": at(0.14, 1.74, -0.72), "wflex_r": -25, "head_yaw": -10, "head_pitch": 0}], [50, {"hand_r": at(0.12, 1.66, -0.74), "wflex_r": -5}],
		[58, {"hand_r": at(0.12, 1.72, -0.86), "wflex_r": -20, "head_yaw": -6, "head_pitch": 2}], [66, {"hand_r": at(0.1, 1.83, -0.9), "wflex_r": -38, "wtwist_r": 20, "head_yaw": -16, "head_pitch": -4, "spine_pitch": -3}],
		[72, {"hand_r": at(0.08, 1.76, -0.85), "wflex_r": -12, "head_pitch": 6}], [78, {"hand_r": at(0.09, 1.85, -0.88), "wflex_r": -36, "head_pitch": -3, "head_yaw": -12}], [86, {"hand_r": at(0.2, 1.62, -0.84), "wflex_r": 0, "wtwist_r": 0, "head_yaw": 0, "head_pitch": 3, "spine_pitch": -6}]])}
## Both hands on the wheel, sees somebody, brakes, is thrown forward; later looks up. From frame 425.
static func brakes() -> Dictionary:
	return {"frames": 295, "label": "brakes, looks up", "use": [SIT, _grip("l", 0, 10), _grip("r", 0, 10)], "keys": _keys([
		[0, _legs().merged({"spine_pitch": -5, "head_pitch": 6, "head_yaw": 0})], [22, {"head_yaw": -7, "head_pitch": 5}], [34, {"head_yaw": 0, "head_pitch": 6, "spine_pitch": -5}], [40, {"head_pitch": -3, "spine_pitch": -9, "foot_r": at(0.26, FLOOR + 0.13, -0.62)}],
		[45, {"foot_r": at(0.3, FLOOR + 0.12, -0.52), "spine_pitch": -7, "head_pitch": -2}], [52, {"spine_pitch": 13, "head_pitch": 12}], [62, {"spine_pitch": 3, "head_pitch": 2}], [74, {"spine_pitch": 2, "head_pitch": 0}], [78, {"spine_pitch": 10, "head_pitch": 16, "head_yaw": 14}], [92, {"spine_pitch": 3, "head_pitch": 6, "head_yaw": 6}],
		[129, {"spine_pitch": 2, "head_pitch": 4, "head_yaw": 0}], [137, {"spine_pitch": -9, "head_pitch": -3}], [150, {"spine_pitch": -5, "head_pitch": 3}], [240, {"spine_pitch": -4, "head_pitch": 9, "head_yaw": -4}], [250, {"spine_pitch": -4, "head_pitch": 7, "head_yaw": -4}], [284, {"spine_pitch": -9, "head_pitch": -20, "head_yaw": 4}], [294, {"spine_pitch": -9, "head_pitch": -22, "head_yaw": 4}]])}

## Walks slowly over the road, eyes on a phone. From frame 162 to the hit at 500.
static func strolls() -> Dictionary:
	return {"frames": 340, "label": "walks with a phone", "use": [{"skill": "standIdle", "f0": 0, "args": {"at": [-8.9, Place.CROSS], "heading": 90}}, {"skill": "walkTo", "f0": 2, "args": {"to": [1.42, Place.CROSS], "steps": 19, "step": 0.543, "period": 16, "swing": 11, "armSwing": 9}}],
		"anchors": {"view": {"kind": "body", "p": [-0.06, 0.3, 0.3]}}, "keys": _keys([[0, {"armw_r": 1, "w_view_r": 1, "elbow_r": [-0.4, -1, -0.2], "fingers_r": {"grip": 0.7}, "wtwist_r": 60, "wflex_r": -10, "head_pitch": 30, "spine_pitch": 6}], [339, {"armw_r": 1, "w_view_r": 1, "head_pitch": 30, "spine_pitch": 6}]])}

static func _soft(x: float) -> float: return smoothstep(0.0, 1.0, x)
static func _along(rows: Array, k: float) -> Variant:          # [[frame, number or Vector3], ..]
	for i in rows.size() - 1: if k < rows[i + 1][0]: return lerp(rows[i][1], rows[i + 1][1], _soft((k - rows[i][0]) / float(rows[i + 1][0] - rows[i][0])))
	return rows[-1][1]
## Thrown by the truck (frame 0 is the hit, 500 of the film), flies, slides to a halt on the back, and from 88 on is drawn up into the light. The engine's hitReaction flies too low for it, so the way of the
## hips is written here: a throw with 4 m/s upwards and 9 along the road, then a slide.
const FLY := 0.98
static func _hips(k: float) -> Vector3:
	var t := k / 24.0; if t < FLY: return Vector3(1.42 + 1.1 * t, 0.98 + 4.0 * t - 4.905 * t * t, Place.CROSS + 0.2 + 9.0 * t)
	var u := minf(t - FLY, 0.76); var way := 4.6 * u - 3.026 * u * u; var p := Vector3(2.5 + 0.13 * way, 0.13 + (0.09 * sin(PI * u / 0.3) if u < 0.3 else 0.0) + 0.06 * (1.0 - _soft(u / 0.3)), Place.CROSS + 9.02 + way)
	var r := clampf((k - 88.0) / 73.0, 0.0, 1.0); return Vector3(lerpf(p.x, Place.DISC.x, _soft(r * 2.0)), p.y + 9.3 * r * r, lerpf(p.z, Place.DISC.z, _soft(r * 2.0)))
static func thrown() -> Dictionary:
	var keys := []; var k := 0
	while k <= 164:
		var yaw: float = _along([[0, 90.0], [9, 180.0], [88, 180.0], [164, 262.0]], k); var pitch: float = _along([[0, 0.0], [10, -84.0], [16, -104.0], [24, -74.0], [30, -90.0], [92, -90.0], [116, -80.0], [164, -84.0]], k); var roll: float = _along([[0, 0.0], [8, 16.0], [22, -6.0], [34, 8.0], [92, 8.0], [120, -7.0], [144, 6.0], [164, 0.0]], k)
		var hips := _hips(k); var turn := Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Basis(Vector3.BACK, deg_to_rad(roll)); var foot := {}
		for s: Array in [["l", [[0, Vector3(0.1, -0.93, 0)], [8, Vector3(0.16, -0.6, 0.42)], [16, Vector3(0.24, -0.6, 0.5)], [22, Vector3(0.26, -0.72, 0.42)], [31, Vector3(0.24, -0.62, -0.03)], [92, Vector3(0.24, -0.62, -0.03)], [116, Vector3(0.24, -0.8, -0.26)]]], ["r", [[0, Vector3(-0.1, -0.93, 0)], [6, Vector3(-0.12, -0.86, -0.18)], [14, Vector3(-0.16, -0.82, 0.12)], [21, Vector3(-0.22, -0.66, 0.5)], [33, Vector3(-0.3, -0.84, -0.03)], [92, Vector3(-0.3, -0.84, -0.03)], [116, Vector3(-0.22, -0.78, -0.34)]]]]:
			var p: Vector3 = hips + turn * (_along(s[1], k) as Vector3); p.y = maxf(p.y, 0.1); foot["foot_" + s[0]] = [p.x, p.y, p.z]; foot["fyaw_" + s[0]] = yaw; foot["fpitch_" + s[0]] = _along([[0, 0.0], [12, 30.0], [30, -40.0], [92, -40.0], [116, 25.0]], k) if absf(pitch) > 30 else 0.0; foot["knee_" + s[0]] = [0.12 if s[0] == "l" else -0.12, -sin(deg_to_rad(pitch)), maxf(0.05, cos(deg_to_rad(pitch)))]
		keys.append({"f": k, "set": foot.merged({"root": [hips.x, hips.y, hips.z], "yaw": yaw, "pitch": pitch, "roll": roll, "armw_l": 0, "armw_r": 0, "spine_pitch": _along([[0, 4.0], [4, -18.0], [12, 6.0], [21, 34.0], [30, -4.0], [92, 0.0], [112, -20.0]], k), "spine_yaw": _along([[0, 0.0], [9, 18.0], [22, -8.0], [34, 6.0], [92, 6.0], [116, 0.0]], k), "head_pitch": _along([[0, 26.0], [4, -24.0], [12, 10.0], [22, 30.0], [29, -10.0], [92, -6.0], [112, -34.0]], k), "head_yaw": _along([[0, 0.0], [24, 0.0], [36, 34.0], [92, 34.0], [116, 0.0]], k),
			"arm_rest": _along([[0, 72.0], [6, 40.0], [22, 20.0], [32, 26.0], [92, 26.0], [114, 14.0]], k), "aswing_l": _along([[0, 0.0], [8, 88.0], [15, 150.0], [22, 70.0], [32, 4.0], [92, 4.0], [114, -30.0]], k), "aswing_r": _along([[0, 40.0], [8, 128.0], [15, 70.0], [22, 100.0], [31, 6.0], [92, 6.0], [116, -26.0]], k),
			"abend_l": _along([[0, 12.0], [8, 30.0], [22, 24.0], [32, 34.0], [92, 34.0], [114, 22.0]], k), "abend_r": _along([[0, 90.0], [8, 24.0], [22, 40.0], [32, 60.0], [92, 60.0], [114, 26.0]], k), "fingers_l": {"relaxed": 1}, "fingers_r": {"relaxed": 1}})})
		k += 2 if k < 40 or k > 86 else 8 if k < 80 else 2
	return {"frames": 166, "label": "thrown, lies, is drawn up", "fix": false, "flow": false, "keys": keys}
