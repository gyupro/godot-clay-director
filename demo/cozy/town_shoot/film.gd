extends RefCounted
## The same delivery in cuts: high over the square, along beside the walker, at the stairs.   License: AGPL-3.0-or-later (godot_clay).
const Town := preload("res://demo/cozy/town/town.gd")
static func film(s) -> Dictionary: return Town.film(s, 288, Town.cuts(), [
	{"sheet": "town_2.jpg", "grid": [3, 2], "step": [522.67, 367], "cell": [523, 294], "frames": [4, 50, 62, 100, 150, 170]},
	{"sheet": "town_3.jpg", "grid": [3, 2], "step": [522.67, 367], "cell": [523, 294], "frames": [192, 210, 228, 242, 262, 284]},
	{"sheet": "town_shoot.jpg", "grid": [5, 4], "step": [313.6, 183.5], "cell": [313, 176], "frames": Town.TWENTY}])
