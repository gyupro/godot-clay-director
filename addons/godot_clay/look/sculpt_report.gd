extends RefCounted
## One line about the gross faults of a sculpt, before anything is drawn: parts that touch nothing, that lie inside another or under the floor. By boxes, so roughly.
## Ported from CozyClay 3.3.10: src/sculpt-report.js.      License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Recipe := preload("res://addons/godot_clay/stage/recipe.gd")
const GAP := 0.01
const NAMED := 5
## How much of a shape's box is solid.
const SOLID := {"box": 1.0, "extrude": 0.9, "cylinder": 0.7, "blob": 0.7, "lathe": 0.7, "loft": 0.75, "convex": 0.6}

static func _inside(part: Dictionary, other: Dictionary) -> bool:
	if not SOLID.has(other.shape) or other.has("repeat") or is_same(part, other): return false
	var back := M4.invert_rigid(other.matrix); var limit: Array = other.size.map(func(v: float) -> float: return (v / 2.0) * SOLID[other.shape])
	return Recipe.copies(part).all(func(copy: Array) -> bool:
		var m := M4.mul(back, M4.mul(part.matrix, copy))
		for i in 8: var p := M4.at(m, [part.size[0] / 2.0 * (1 if i & 4 else -1), part.size[1] / 2.0 * (1 if i & 2 else -1), part.size[2] / 2.0 * (1 if i & 1 else -1)]); for k in 3: if absf(p[k]) > limit[k]: return false
		return true)
## A mirrored copy is not named when what it mirrors is.
static func _list(ids: Array) -> String:
	var shown := ids.filter(func(id: String) -> bool: return not (id.ends_with(Recipe.MIRROR) and id.trim_suffix(Recipe.MIRROR) in ids)); var more := shown.size() - NAMED
	return ", ".join(PackedStringArray(shown.slice(0, NAMED))) + (" +%d more" % more if more > 0 else "")
static func line(recipe: Dictionary, limit := 400) -> String:
	var drawn := Recipe.expand(recipe).filter(func(p: Dictionary) -> bool: return not p.has("op")); var boxes := drawn.map(Recipe.part_box); var cm := func(v: float) -> float: var r := JS.round_i(v * 100.0) / 100.0; return 0.0 if r == 0.0 else r
	var near := func(a: Array, b: Array) -> bool: return range(3).all(func(k: int) -> bool: return a[0][k] <= b[1][k] + GAP and b[0][k] <= a[1][k] + GAP)
	var every := range(drawn.size()); var id_of := func(i: int) -> String: return drawn[i].id
	var low := range(3).map(func(k: int) -> float: return cm.call(boxes.map(func(b: Array) -> float: return b[0][k]).min())); var high := range(3).map(func(k: int) -> float: return cm.call(boxes.map(func(b: Array) -> float: return b[1][k]).max()))
	var floating := every.filter(func(i: int) -> bool: return drawn.size() > 1 and not every.any(func(j: int) -> bool: return j != i and near.call(boxes[i], boxes[j]))).map(id_of)
	var hidden := every.filter(func(i: int) -> bool: return drawn.any(func(o: Dictionary) -> bool: return _inside(drawn[i], o))).map(id_of); var below := every.filter(func(i: int) -> bool: return boxes[i][0][1] < -GAP).map(id_of)
	var told := PackedStringArray(); for f: Array in [["floating (touch nothing)", floating], ["hidden inside another part", hidden], ["below the floor", below]]: if f[1].size(): told.append("%s: %s" % [f[0], _list(f[1])])
	if low[1] > GAP: told.append("lowest point is %s m above the base (y 0): lower the parts so it stands" % JS.num(low[1]))
	var flagged := "Box check: %s." % ("; ".join(told) if told.size() else "no floating, hidden or below-floor parts"); var all := "%s Spans %s m." % [flagged, ", ".join(PackedStringArray(range(3).map(func(k: int) -> String: return "%s %s..%s" % ["xyz"[k], JS.num(low[k]), JS.num(high[k])])))]
	if all.length() <= limit: return all
	return flagged if flagged.length() <= limit else flagged.left(maxi(0, limit - 1)) + "…"
