extends RefCounted
## The kit's small proof: a grown-up walks to a child beside a stream; a tree, a box, rocks and two shots.   License: AGPL-3.0-or-later (godot_clay).
static func film(s) -> Dictionary:
	s.ground("lawn", "grass", {"size": [30, 12], "at": [0, -7.3], "top": 0.34, "spots": 14}); s.ground("near", "grass", {"size": [30, 8], "at": [0, 5.6], "top": 0.34})
	s.bank("bank", [0, 0, -2.4], {"long": 30, "wide": 2.0, "height": 0.34}); s.water("stream", [0, 0.12, 0], {"size": [30, 5], "ripples": 7, "near": [[-3.6, 0.2, 0.8], [3.4, -0.6, 0.7]]})
	for i in 7: s.slab("stone", [(i - 3) * 0.72, 0.1, 0.5], {"size": [0.6, 0.12, 0.56]}.merged({"top": "#6aa02c"} if i == 3 else {}))
	s.rock("rock", [-3.6, 0.05, 0.2], {"size": [1.5, 1.0, 1.1], "moss": true}); s.rock("rock", [3.4, 0.05, -0.6], {"size": [1.2, 0.8, 1.0], "facets": true})
	s.tree("oak", [-3.0, 0.34, -4.2], {"height": 4.6}); s.tree("elm", [2.9, 0.34, -5.0], {"height": 4.9}); s.bush("bush", [5.2, 0.34, -4.0], {"flowers": "#d8486a"}); s.thicket("wood", [0, 0, -13], {"long": 44})
	s.box("crate", [1.35, 0.34, 2.1], [0.5, 0.42, 0.5], "#b5793a", {"material": "wood", "rot": 18})
	return {
		"frames": 126, "light": "day",
		"cast": {
			"adult": {"at": [-1.9, 0.34, 2.2], "yaw": 90, "touch": ["crate"], "spec": {"frames": "auto", "label": "walks up to the child", "use": [{"skill": "standIdle", "f0": 0, "args": {"at": [-1.9, 2.2], "heading": 90}}, {"skill": "walkTo", "f0": 8, "args": {"to": [0.2, 2.2], "steps": 5}}]}},
			"child": {"size": 0.6, "head": 1.3, "at": [0.85, 0.34, 2.25], "yaw": -90, "touch": ["crate"], "spec": {"frames": 126, "label": "stands and waits", "use": [{"skill": "standIdle", "f0": 0, "args": {"at": [0.85, 2.25], "heading": -90}}]}}},
		"shots": [
			{"name": "wide", "from": 0, "to": 69, "mm": 30, "keys": [{"f": 0, "pos": [0.6, 1.75, 7.2], "aim": [0, 1.0, 0]}, {"f": 69, "pos": [0.3, 1.65, 6.2]}]},
			{"name": "both", "from": 70, "to": 125, "mm": 50, "pos": [-1.5, 1.5, 5.4], "aim": {"of": "adult+child", "lag": 6}, "shake": 0.6}],
		"ref": [{"sheet": "stones_1.jpg", "grid": [3, 2], "frames": [10, 40, 70, 100, 130, 160], "at": [0, 30, 60, 80, 100, 124]}]}
