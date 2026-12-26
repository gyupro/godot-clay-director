extends "res://tests/stage/lib.gd"
## Sculpt recipes read, refused, placed, measured and edited (stage/recipe.gd) against CozyClay's own.
##   godot --headless --path . -s res://tests/stage/test_recipe.gd -- ref=out/stage/recipe.json      License: AGPL-3.0-or-later (godot_clay).
const Recipe := preload("res://addons/godot_clay/stage/recipe.gd")
func run(name: String, a: Array) -> Variant:
	match name:
		"read", "refused": return Recipe.normalize(a[0])
		"keep": return Recipe.normalize_keeping(a[0])
		"patch": return Recipe.patch(a[0], a[1])
		"patch_keep": return Recipe.patch_keeping(a[0], a[1])
		"expand": return Recipe.expand(a[0])
		"bounds": return Recipe.bounds(a[0])
		"standing_box": return Recipe.standing_box(a[0])
		"copies": return Recipe.copies(a[0])
		"seed": return Recipe.part_seed(a[0], a[1], int(a[2]))
		"example": return Recipe.example(a[0])
		"limits": return {"maxParts": Recipe.MAX_PARTS, "minExtent": Recipe.MIN_EXTENT, "maxExtent": Recipe.MAX_EXTENT, "maxOffset": Recipe.MAX_OFFSET, "maxDepth": Recipe.MAX_DEPTH, "maxScatterItems": Recipe.MAX_SCATTER, "maxRepeatCopies": Recipe.MAX_COPIES, "shapes": Recipe.SHAPES.keys()}
	return "no such call: " + name
func _initialize() -> void:
	var ref := reference(); var ordered := ["read", "expand", "patch"]
	for name: String in ref.calls: for i in ref.calls[name].size(): var c: Array = ref.calls[name][i]; check(name, "#%d: " % i, run(name, c[0]), c[1], 1e-9, name in ordered)
	finish("recipe")
