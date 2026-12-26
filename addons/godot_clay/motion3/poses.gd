extends RefCounted
## Named key poses: a key {f, pose: "sit_floor", at?: [x, z], face?: deg, set?} stands for the channels below, fitted to the rig (heights scale with
## its rest hips, the ankle sits at its own height), turned by face and moved by at; set overrides single channels.
## Ported from CozyClay 3.3.10 src/motion3/poses.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Y_HIPS := 0.99792            # Y Bot's rest hips and ankle height: the poses are written on it
const Y_ANKLE := 0.10492
const POINTS := ["root", "foot_l", "foot_r", "hand_l", "hand_r"]
## Every body channel a pose leaves out is its neutral value: nothing left over from a key before holds past the pose.
const NEUTRAL := {"pitch": 0, "roll": 0, "spine_yaw": 0, "spine_pitch": 0, "spine_roll": 0, "head_yaw": 0, "head_pitch": 0, "head_roll": 0, "fyaw_l": 0, "fyaw_r": 0, "fpitch_l": 0, "fpitch_r": 0}
const SAYS := {"stand": "standing, arms down", "ready": "athletic stance, knees bent (before a run, a jump, a catch)", "crouch": "half squat, hips at knee height", "squat": "deep squat, heels down",
	"sit_floor": "sitting on the floor, legs out, hands on the floor behind", "kneel": "kneeling on both knees, upright, knees on the floor", "kneel_one": "on the right knee (on the floor), left foot forward", "lunge": "lunge, left foot forward"}

static func _legs(x: float, y: float, z: float, kx: float, ky: float, kz: float) -> Dictionary: return {"foot_l": [x, y, z], "foot_r": [-x, y, z], "knee_l": [kx, ky, kz], "knee_r": [-kx, ky, kz]}
static func _arms(bend: float, swing := 0.0) -> Dictionary: return {"armw_l": 0, "armw_r": 0, "abend_l": bend, "abend_r": bend, "aswing_l": swing, "aswing_r": swing}

## The channels of a pose in Y Bot units (metres, character space, +Z forward).
static func _set_of(name: String) -> Dictionary:
	match name:
		"stand": return {"root": [0, 0.99, 0]}.merged(_legs(0.1, 0.105, 0, 0.1, 0, 1)).merged(_arms(10))
		"ready": return {"root": [0, 0.9, -0.03]}.merged(_legs(0.14, 0.105, 0.02, 0.15, 0.1, 1)).merged({"spine_pitch": 10}).merged(_arms(35, 10))
		"crouch": return {"root": [0, 0.6, -0.1]}.merged(_legs(0.13, 0.105, 0.05, 0.08, 0.29, 0.96)).merged({"spine_pitch": 20}).merged(_arms(20, -25))
		"squat": return {"root": [0, 0.42, -0.12]}.merged(_legs(0.16, 0.105, 0.05, 0.25, 0.3, 0.92)).merged({"spine_pitch": 30}).merged(_arms(40, 20))
		"sit_floor": return {"root": [0, 0.16, -0.1]}.merged(_legs(0.19, 0.105, 0.6, 0.06, 0.29, 0.96)).merged({"spine_pitch": 5, "armw_l": 1, "armw_r": 1, "hand_l": [0.3, 0.1, -0.28], "hand_r": [-0.3, 0.1, -0.28]})
		"kneel": return {"root": [0, 0.5, 0]}.merged(_legs(0.12, 0.11, -0.42, 0.1, -0.6, 0.8)).merged(_arms(15))
		"kneel_one": return {"root": [0, 0.52, -0.05], "foot_l": [0.13, 0.105, 0.32], "foot_r": [-0.13, 0.11, -0.42], "knee_l": [0.1, 0.3, 1], "knee_r": [-0.1, -0.6, 0.8]}.merged(_arms(20))
	return {"root": [0, 0.72, 0], "foot_l": [0.12, 0.105, 0.4], "foot_r": [-0.12, 0.17, -0.45], "knee_l": [0.1, 0.2, 1], "knee_r": [-0.1, -0.2, 1], "fpitch_r": 30, "spine_pitch": 5}.merged(_arms(20))

## The channels of a named pose on this rig, turned by face (deg) and moved by at [x, z]; what is wrong with it goes to `refused`.
static func pose_channels(name: String, sk: Object, at := [0, 0], face := 0.0, refused := []) -> Dictionary:
	if not SAYS.has(name): refused.append("MOTION_SPEC_INVALID: pose \"%s\" is not a pose (poses: %s)" % [name, ", ".join(PackedStringArray(SAYS.keys()))]); return {}
	var hips: float = sk.rest64[sk.index.Hips][1] if sk != null else Y_HIPS; var ankle: float = sk.rest64[sk.index.LeftFoot][1] if sk != null else Y_ANKLE; var k := hips / Y_HIPS; var out := {}
	var set_ := NEUTRAL.merged(_set_of(name), true); var c := cos(face * PI / 180.0); var s := sin(face * PI / 180.0)
	for ch: String in set_:
		if not ch in POINTS: out[ch] = set_[ch]; continue
		var v: Array = set_[ch]; var x: float = v[0] * k; var y: float = ankle + (v[1] - 0.105) * k if ch.begins_with("foot_") else v[1] * k; var z: float = v[2] * k
		out[ch] = [x * c + z * s + at[0], y, -x * s + z * c + at[1]].map(func(n: float) -> float: return JS.fixed(n, 4).to_float())
	out.yaw = face
	return out

## A spec whose keys name poses, with each such key's channels written out (the pose's, then key.set over them); others as sent.
static func expand_poses(spec: Variant, sk: Object, refused := []) -> Variant:
	var named := func(k: Variant) -> bool: return k is Dictionary and k.get("pose") is String
	if not spec is Dictionary or not spec.get("keys") is Array or not spec["keys"].any(named): return spec
	return spec.merged({"keys": spec["keys"].map(func(k: Variant) -> Variant:
		if not named.call(k): return k
		var rest: Dictionary = k.duplicate(); var own := JS.dict(k.get("set")); var at: Variant = k.get("at", [0, 0]); var face: Variant = k.get("face", 0)
		for f: String in ["pose", "at", "face", "set"]: rest.erase(f)
		if not (at is Array and at.size() >= 2 and at.slice(0, 2).all(JS.is_num)): refused.append("MOTION_SPEC_INVALID: a pose's at must be [x, z] in metres, got %s" % JS.fmt(at)); at = [0, 0]
		if not JS.is_num(face): refused.append("MOTION_SPEC_INVALID: a pose's face must be degrees (yaw), got %s" % JS.fmt(face)); face = 0
		var set_ := pose_channels(k.pose, sk, at, face, refused)
		# fyaw is a world heading: a key that turns the body with set.yaw turns the feet with it unless it keys them
		if JS.is_num(own.get("yaw")): for f: String in ["fyaw_l", "fyaw_r"]: set_[f] = own.yaw
		rest.set = set_.merged(own, true); return rest)}, true)
