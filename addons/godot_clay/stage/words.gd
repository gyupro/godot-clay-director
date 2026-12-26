extends RefCounted
## Words standing in the set: a sign, a name on the side of a truck. The record and the box measured from it.
## Ported from CozyClay 3.3.10: src/text/text-record.js.   License: AGPL-3.0-or-later (godot_clay).
## x = 0 is the middle, y = 0 the bottom of the lowest line, the letters face +z and read towards +x; `size` is the height of a capital (m), depth 0 flat lettering.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const KIND := "text"
## How far each character from 32 to 126 of the typeface (Helvetiker Bold) moves on, in thousandths of the size.
const ADVANCE := [375, 307, 454, 1117, 800, 1213, 1007, 289, 486, 486, 828, 828, 303, 525, 303, 828, 828, 828, 828, 828, 828, 828, 828, 828, 828, 828, 304, 306, 828, 828, 828, 785, 1374, 1069, 938, 1043, 968, 824, 778, 1057, 953, 365, 760, 996, 763, 1135, 949, 1094, 838, 1096, 947, 915, 894, 926, 997,
	1399, 999, 931, 906, 444, 532, 446, 828, 828, 288, 786, 822, 828, 836, 808, 525, 839, 782, 326, 361, 771, 363, 1174, 782, 871, 824, 833, 513, 775, 511, 782, 828, 1150, 826, 828, 753, 599, 240, 597, 949]
const FONT := {"resolution": 1000.0, "ascent": 1090.0, "descent": 333.0}
const LINE_PITCH := 1.5
const WIDE := 1.25                # a Hangul or Han character, in sizes
const OTHER := 0.8
const FLAT_DEPTH := 0.005
const MAX_CHARS := 200
const MAX_LINES := 8
const ALIGNS := ["left", "center", "right"]
const DEFAULT := {"value": "Text", "size": 0.3, "depth": 0.0, "align": "center"}
const ENTRY := {"kind": KIND, "label": "Text", "group": "Text", "footprint": {"width": 1.0, "depth": FLAT_DEPTH}, "height": 0.3, "color": "#c2c6c8"}

static func _within(d: Dictionary, key: String, lo: float, hi: float) -> float: var n := Rec.num(d, key); return clampf(n, lo, hi) if is_finite(n) else DEFAULT[key]
static func normalize(v: Variant) -> Dictionary:
	var given: Dictionary = v if v is Dictionary else {}
	var lines: PackedStringArray = (given.value as String).replace("\r\n", "\n").replace("\r", "\n").split("\n").slice(0, MAX_LINES) if given.get("value") is String else PackedStringArray()
	var words := "\n".join(lines).left(MAX_CHARS)
	return {"value": words if Rec.trim(words) != "" else DEFAULT.value, "size": _within(given, "size", 0.02, 10.0), "depth": _within(given, "depth", 0.0, 2.0), "align": given.align if given.get("align") is String and given.align in ALIGNS else DEFAULT.align}

static func _wide(c: int) -> bool: return (c >= 0x1100 and c <= 0x11ff) or (c >= 0x2e80 and c <= 0xa4cf) or (c >= 0xac00 and c <= 0xd7af) or (c >= 0xf900 and c <= 0xfaff) or (c >= 0xff00 and c <= 0xffef)
static func advance(c: int) -> float: return ADVANCE[c - 32] / FONT.resolution if c >= 32 and c <= 126 else WIDE if _wide(c) else OTHER
## Whether the letters are solid: a depth, and every character in the typeface.
static func is_solid(text: Dictionary) -> bool:
	if not text.depth > 0.0: return false
	for i in text.value.length(): var c: int = text.value.unicode_at(i); if c != 10 and (c < 32 or c > 126): return false
	return true
## {width, height, rows: [{text, width, x: its left edge, baseline}]} in metres.
static func layout(text: Dictionary) -> Dictionary:
	var size: float = text.size; var lines: PackedStringArray = text.value.split("\n"); var widths := []; var width := -INF
	for line in lines:
		var sum := 0.0
		for i in line.length(): sum += advance(line.unicode_at(i))
		widths.append(sum * size); width = maxf(width, sum * size)
	width = maxf(width, size * 0.2); var descent: float = FONT.descent / FONT.resolution * size; var rows := []
	for i in lines.size(): rows.append({"text": lines[i], "width": widths[i], "x": -width / 2.0 if text.align == "left" else width / 2.0 - widths[i] if text.align == "right" else -widths[i] / 2.0, "baseline": descent + (lines.size() - 1 - i) * LINE_PITCH * size})
	return {"width": width, "height": (lines.size() - 1) * LINE_PITCH * size + (FONT.ascent + FONT.descent) / FONT.resolution * size, "rows": rows}

static func _r4(x: float) -> float: return JS.parse_number(JS.fixed(x, 4))
## What a text's record carries (nothing for any other): its words and the box measured from them.
static func fields(record: Dictionary) -> Dictionary:
	if not (record.get("renderer") is String and record.renderer == KIND): return {}
	var text := normalize(record.get("text")); var box := layout(text)
	return {"text": text, "footprint": {"width": _r4(box.width), "depth": _r4(maxf(text.depth, FLAT_DEPTH))}, "height": _r4(box.height), "supportY": _r4(box.height)}
static func patch(object: Dictionary, change: Dictionary) -> Dictionary:
	if object.get("renderer") != KIND or not (change.get("text") is Dictionary or change.get("text") is Array): return {}
	var out := fields({"renderer": KIND, "text": JS.dict(object.get("text")).merged(JS.dict(change.text), true)}); return {} if Rec.same(out.text, object.get("text")) else out
