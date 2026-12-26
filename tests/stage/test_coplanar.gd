extends "res://tests/stage/lib.gd"
## Faces that lie in each other (stage/coplanar.gd) against CozyClay's own.
##   godot --headless --path . -s res://tests/stage/test_coplanar.gd -- ref=out/stage/coplanar.json      License: AGPL-3.0-or-later (godot_clay).
const Coplanar := preload("res://addons/godot_clay/stage/coplanar.gd")

func _initialize() -> void:
	var ref := reference(); var i := 0
	for s: Array in ref.sets: check("which come out on top", "#%d" % i, Coplanar.ranks(s[0]), s[1]); check("planes shared, named", "#%d" % i, Coplanar.conflicts(s[0]), s[2]); i += 1
	finish("coplanar")
