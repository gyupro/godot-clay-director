extends RefCounted
## Compact numbers for the QA hints (millimetre precision).
## Ported from CozyClay 3.3.10 src/motion3/qa/fmt.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")

static func m3(x: float) -> String: return JS.num(JS.round_to(x, 3))
## [+0.021, 0, -0.004]
static func vec(v: Variant) -> String:
	var list: Array = [v.x, v.y, v.z] if v is Vector3 else v
	return "[%s]" % ", ".join(list.map(func(x: float) -> String: return ("+" if JS.round_to(x, 3) > 0 else "") + m3(x)))
static func whole(x: float) -> String: return str(JS.round_i(x))
