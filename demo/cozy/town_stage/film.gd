extends RefCounted
## The square from above: the camera sinks, turns and ends behind a tree.   License: AGPL-3.0-or-later (godot_clay).
const Town := preload("res://demo/cozy/town/town.gd")
static func film(s) -> Dictionary: return Town.film(s, 289, [Town.over()], [
	{"sheet": "town_1.jpg", "grid": [2, 2], "step": [784, 367], "cell": [652, 367], "frames": [2, 120, 286]},
	{"sheet": "town_stage.jpg", "grid": [5, 4], "step": [313.6, 183.5], "cell": [313, 176], "frames": Town.TWENTY}])
