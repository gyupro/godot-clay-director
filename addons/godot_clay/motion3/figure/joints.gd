extends RefCounted
## The 17 joints the drawn figures hang on: metres, Y up, facing +Z, +X on the figure's left. Every part of a look is built in rest world space (T-pose) and
## follows its joint rigidly. Ported from CozyClay 3.3.10 src/lowvis/rig17.js and looks/parts.js (AGPL-3.0-or-later).

const FILE := "res://addons/godot_clay/motion3/figure/rig17.json"
static var _read := {}

static func data() -> Dictionary:
	if _read.is_empty():
		var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE)); var out := {"names": [], "rest": {}, "turn": {}, "parent": {}, "tips": {}}
		for b: Dictionary in j.bones:
			out.names.append(b.name); out.rest[b.name] = _cm(b.worldPos); out.turn[b.name] = Quaternion(b.worldQuat[0], b.worldQuat[1], b.worldQuat[2], b.worldQuat[3]); out.parent[b.name] = j.bones[int(b.parent)].name if b.parent >= 0 else ""
		for k: String in j.tips: out.tips[k] = _cm(j.tips[k])
		_read = out
	return _read

static func _cm(a: Array) -> Vector3: return Vector3(a[0] * 0.01, a[1] * 0.01, a[2] * 0.01)
static func names() -> Array: return data().names
static func rest(joint: String) -> Vector3: return data().rest[joint]
static func tip(joint: String) -> Vector3: return data().tips[joint]
