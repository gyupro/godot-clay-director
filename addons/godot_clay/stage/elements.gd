extends RefCounted
## The limits of a scene's fields.   Ported from CozyClay 3.3.10: src/world-scale.js and, of src/studio-elements.js, the entries that clamp a stored value
## (object.position, object.rotation, object.scale, stage.keyLight.*, stage.lighting.*); its notes for an AI agent and its undo groups are left out.
## License: AGPL-3.0-or-later (godot_clay).

## How large a scene may be: "room" is the usual one, "large" holds an exterior at full size. Set it before a scene is read.
const WORLDS := {
	"room": {"position": 240.0, "scale": 100.0, "pathHeight": 60.0, "railHeight": 240.0, "cameraFar": 100.0, "horizon": {"near": 55.0, "far": 95.0}},
	"large": {"position": 3000.0, "scale": 3000.0, "pathHeight": 3000.0, "railHeight": 3000.0, "cameraFar": 6000.0, "horizon": {"near": 3300.0, "far": 5700.0}},
}
static var world_name := "room"
static var world: Dictionary = WORLDS.room
static func set_world(name: String) -> bool:
	if not WORLDS.has(name): return false
	world_name = name; world = WORLDS[name]; return true

const SCALE_MIN := 0.01
const ANGLE_MIN := -180.0
const ANGLE_MAX := 180.0
const STAGE := {
	"keyLight.x": [-30.0, 30.0], "keyLight.y": [0.5, 30.0], "keyLight.z": [-30.0, 30.0], "keyLight.intensity": [0.0, 4.0], "keyLight.warmth": [0.0, 1.0],
	"lighting.ambient": [0.0, 3.0], "lighting.fill": [0.0, 3.0], "lighting.fog": [0.0, 1.0], "lighting.exposure": [0.2, 3.0], "lighting.shadowSoftness": [0.0, 1.0],
	"lighting.envLight": [0.0, 2.0], "lighting.ao": [0.0, 1.0], "lighting.hdrRotation": [-180.0, 180.0], "lighting.hdrIntensity": [0.0, 4.0],
}

## Degrees folded into -180 (in) .. 180 (out).
static func wrap_angle(deg: float) -> float: return fmod(fmod(deg + 180.0, 360.0) + 360.0, 360.0) - 180.0
## One transform channel of a record kept inside the world.
static func limit(channel: String, v: float) -> float:
	match channel:
		"x", "z": return clampf(v, -world.position, world.position)
		"y": return clampf(v, 0.0, world.position)
		"rot", "rotX", "rotZ": return wrap_angle(v)
	return clampf(v, SCALE_MIN, world.scale)
const CHANNELS := ["x", "y", "z", "rot", "rotX", "rotZ", "scaleX", "scaleY", "scaleZ"]
