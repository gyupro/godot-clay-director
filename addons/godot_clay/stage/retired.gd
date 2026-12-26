extends RefCounted
## Kinds an old scene can hold that are not made any more, as the cube that stands in for them.
## Ported from CozyClay 3.3.10: src/retired-kinds.js.   License: AGPL-3.0-or-later (godot_clay).
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const KINDS := {"chair": [0.6, 1.15, 0.6], "car": [1.8, 1.4, 4.5], "small-plane": [3.4, 1.4, 3.6]}      # width, height, depth they stood with

## Any other record comes back untouched.
static func retire(record: Dictionary) -> Dictionary:
	if not (record.get("renderer") is String and KINDS.has(record.renderer)): return record
	var size: Array = KINDS[record.renderer]; var single := Rec.num(record, "scale") if not (record.has("scaleX") or record.has("scaleY") or record.has("scaleZ")) else NAN
	var out := record.duplicate(); out.erase("scale")
	var cube := {"renderer": "cube"}
	for i in 3:
		var key: String = ["scaleX", "scaleY", "scaleZ"][i]; var n := Rec.num(record, key) if record.has(key) else (single if is_finite(single) else 1.0)
		cube[key] = (n if is_finite(n) else 1.0) * size[i]
	out.merge(cube.merged({"footprint": {"width": 1.0, "depth": 1.0}, "height": 1.0, "supportY": 1.0}), true); return out
