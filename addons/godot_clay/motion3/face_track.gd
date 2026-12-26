extends RefCounted
## The face at a frame: the 52 ARKit channels measured in footage, and where nobody measured, eyes that blink and rest on things as living
## eyes do. A pure function of the frame number and the person's name. Not in CozyClay. License: AGPL-3.0-or-later (godot_clay).

const EVERY := [2.4, 5.6]                               # s between two blinks
const CLOSE := [0.35, 0.95, 1.0, 0.72, 0.38, 0.12]      # a blink at 24 fps
var seed := 0; var fps := 24.0; var track := {}; var frames := 0; var _blinks := PackedInt32Array()

## p_track: {channel: [value or null a frame]}; heads: the head's world yaw a frame (deg), for the blink that goes with a big turn.
func _init(id: String, p_track: Dictionary, p_frames: int, p_fps := 24.0, heads := PackedFloat32Array()) -> void:
	seed = hash(id); track = p_track; frames = p_frames; fps = p_fps; var rng := RandomNumberGenerator.new(); rng.seed = seed; var t := rng.randf_range(0.4, EVERY[1]) * fps
	while t < frames: _blinks.append(int(t)); t += (rng.randf_range(EVERY[0], EVERY[1]) if rng.randf() > 0.12 else 0.35) * fps
	var last := -99
	for f in range(3, heads.size() - 6):
		if f - last > fps and absf(wrapf(heads[f + 6] - heads[f - 3], -180, 180)) > 28.0: _blinks.append(f); last = f

func measured(f: int) -> bool:
	for ch: String in track: if f < track[ch].size() and track[ch][f] != null: return true
	return false

func at(f: int) -> Dictionary:
	var out := {}
	if measured(f):
		for ch: String in track: if f < track[ch].size() and track[ch][f] != null: out[ch] = float(track[ch][f])
		return out
	var b := 0.0
	for s in _blinks: if f >= s and f < s + CLOSE.size(): b = maxf(b, CLOSE[f - s])
	out.eyeBlinkLeft = b; out.eyeBlinkRight = b
	# the eyes rest and jump: a new place every half to two seconds
	var step := int(f / (0.9 * fps)); var x := _noise(step, 1) * 0.22; var y := _noise(step, 2) * 0.12
	out["eyeLookOutLeft" if x > 0 else "eyeLookInLeft"] = absf(x); out["eyeLookInRight" if x > 0 else "eyeLookOutRight"] = absf(x)
	for side: String in ["Left", "Right"]: out[("eyeLookUp" if y > 0 else "eyeLookDown") + side] = absf(y)
	return out

func _noise(i: int, k: int) -> float: return fposmod(sin(float(i * 127 + k * 311 + seed % 9973)) * 43758.5453, 1.0) * 2.0 - 1.0
