extends RefCounted
## What the three films of the square have in common: the place, the light, who walks there, and the cameras.   License: AGPL-3.0-or-later (godot_clay).
const Place := preload("res://demo/cozy/town/place.gd")
const Delivery := preload("res://demo/cozy/town/delivery.gd")
const G := Place.G
const TWENTY := [0, 14, 29, 43, 58, 72, 86, 101, 115, 130, 144, 158, 173, 187, 202, 216, 230, 245, 259, 274]

static func film(s, frames: int, shots: Array, ref: Array) -> Dictionary:
	s.light("golden", Place.SUN); Place.build(s); var two := Delivery.new(); two.put(s)
	return {"frames": frames, "far": 160.0, "shadow_distance": 60.0,
		"cast": two.cast(), "move": Place.falling().merged(two.move()), "shots": shots, "ref": ref}
## A camera at a place that looks along a yaw and a pitch (degrees; yaw 180 looks at the bakery); px: its focal length in pixels of a picture 1280 wide.
static func eye(f: int, x: float, y: float, z: float, yaw: float, pitch: float, px: float) -> Dictionary: var a := deg_to_rad(yaw); var b := deg_to_rad(pitch); return {"f": f, "pos": [x, y + G, z], "aim": [x + 10 * sin(a) * cos(b), y + G + 10 * sin(b), z + 10 * cos(a) * cos(b)], "mm": px * 20.25 / 720.0}
static func over() -> Dictionary: return {"name": "over the square", "from": 0, "smooth": true, "keys": [eye(0, -7.12, 15.38, 20.4, 163.5, -36.6, 655), eye(58, -6.28, 12.8, 17.94, 164.0, -34.9, 655), eye(120, -4.53, 9.87, 16.44, 169.4, -30.1, 655), eye(158, -2.9, 8.86, 16.89, 176.4, -26.2, 655), eye(216, -1.3, 7.9, 18.98, 182.9, -20.0, 655), eye(286, 0.15, 7.63, 21.45, 187.0, -16.8, 655)]}
## The bakery head on. The original shows a part of a wider picture here: the film gives the shot a "shift".
static func still() -> Dictionary: return {"name": "the bakery", "from": 0, "keys": [eye(0, 6.374, 1.503, 21.937, 177.4, 0, 1869)]}
static func cuts() -> Array: return [
	{"name": "high and wide", "from": 0, "smooth": true, "keys": [eye(0, 12.92, 8.1, 17.7, 222.3, -22.4, 835), eye(14, 12.62, 7.2, 16.75, 224.0, -20.9, 833), eye(29, 11.9, 5.75, 15.24, 226.0, -17.66, 828), eye(50, 10.4, 3.976, 13.68, 226.8, -12.8, 802), eye(56, 9.97, 3.5, 13.2, 227.0, -11.6, 800)]},
	{"name": "beside", "from": 57, "smooth": true, "keys": [eye(57, 11.12, 1.13, 9.42, 247.0, -0.9, 1120), eye(72, 10.97, 1.07, 8.86, 238.4, -0.8, 1120), eye(100, 10.98, 1.032, 7.974, 226.63, -0.49, 1130), eye(130, 10.86, 1.01, 7.08, 216.1, -0.3, 1120), eye(137, 10.84, 1.0, 6.85, 214.0, -0.3, 1120)]},
	{"name": "at the stairs", "from": 138, "keys": [eye(138, 9.374, 1.143, 3.402, 214.52, -3.926, 790)]}]
