extends RefCounted
## Somebody brings a parcel to the bakery, seen by a camera that stands still.   License: AGPL-3.0-or-later (godot_clay).
const Town := preload("res://demo/cozy/town/town.gd")
static func film(s) -> Dictionary: return Town.film(s, 288, [Town.still().merged({"shift": [197.9 / 1280.0, 115.0 / 720.0]})], [
	{"sheet": "town_4.jpg", "grid": [2, 2], "step": [784, 367], "cell": [652, 367], "frames": [10, 90, 150, 230]},
	{"sheet": "town_move.jpg", "grid": [5, 4], "step": [313.6, 183.5], "cell": [313, 176], "frames": Town.TWENTY}])
