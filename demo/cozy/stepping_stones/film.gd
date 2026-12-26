extends RefCounted
## An adult and a child cross a park river on stepping stones; on the mossy one the child is lifted and carried to the block at the other bank.   License: AGPL-3.0-or-later (godot_clay).
const N := 240
const Place := preload("res://demo/cozy/stepping_stones/place.gd")
const People := preload("res://demo/cozy/stepping_stones/people.gd")

static func film(s) -> Dictionary:
	Place.build(s)
	return {
		"frames": N, "cast": People.cast(),
		"shots": [
			{"name": "wide", "from": 0, "fov": 35.115, "pos": [0.177, 1.484, 7.577], "aim": [0.324, 0.479, -1.846]},
			{"name": "closer", "from": 96, "fov": 28.409, "pos": [0.132, 1.182, 5.514], "aim": [0.181, 0.827, -3.958]},
			{"name": "from the bank", "from": 164, "fov": 35.115, "pos": [4.618, 1.261, 4.357], "aim": [-0.244, 0.351, -3.729]}],
		"ref": [{"sheet": "stones_1.jpg", "grid": [3, 2], "step": [522.67, 367], "cell": [522, 294], "frames": [10, 48, 80, 100, 112, 124]},
			{"sheet": "stones_2.jpg", "grid": [3, 2], "step": [522.67, 367], "cell": [522, 294], "frames": [134, 146, 156, 170, 200, 232]},
			{"sheet": "stones_a.jpg", "grid": [5, 4], "step": [313.6, 183.5], "cell": [313, 176], "frames": range(0, 120, 6)},
			{"sheet": "stones_b.jpg", "grid": [5, 4], "step": [313.6, 183.5], "cell": [313, 176], "frames": range(120, 240, 6)}]}
