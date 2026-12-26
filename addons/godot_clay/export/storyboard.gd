extends RefCounted
## The storyboard of a film: a cell a shot with its picture, name, length and line, as marks: {"do": "rect" "picture" "text" "line" "fill" "frame", "at": [x, y, ...], "color", ...}, to be drawn in this order. Nothing here draws them yet.
## Ported from CozyClay 3.3.10: src/storyboard.js, src/shell/storyboard-caption.js.   License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const LONGEST := 90          # letters under a cell
const FOLDED := 64          # letters a cell of 480 px holds in one line
const INSET := 0.5          # the clay picture beside a finished one, as a share of it
const CELL := {"width": 320, "height": 180}
const PAD := 8

static func line(text: String) -> String: return Rec.cut(text, FOLDED - 1) + "…" if Rec.units(text) > FOLDED else text
## The shot and lens lines of a prompt in one.
static func caption(prompt: String) -> String:
	var keep := Array(prompt.split("\n")).filter(func(l: String) -> bool: return l.begins_with("SHOT:") or l.begins_with("LENS:"))
	return line(" · ".join(PackedStringArray(keep.map(func(l: String) -> String: return Rec.trim(l.substr(l.find(":") + 1))))))
static func _under(s: Dictionary) -> String:
	var own := Rec.trim(s.caption) if s.get("caption") is String else ""; return Rec.cut(own if own != "" else JS.text(s.prompt) if s.get("prompt") != null else "", LONGEST)
## shots: [{title, durationSeconds, prompt, caption?, image: [width, height]?, stylized: [width, height]?}] -> {width, height, marks}
static func drawn(shots: Array, columns: float = 3, cell := CELL) -> Dictionary:
	var across := maxi(1, floori(columns)); var w: float = cell.width; var h: float = cell.height; var wide := across * w; var high := maxi(1, ceili(float(shots.size()) / across)) * h; var top := JS.round_i(h * 0.6)
	var marks := [{"do": "rect", "color": "#101014", "at": [0, 0, wide, high]}]
	for i in shots.size():
		var s: Dictionary = shots[i]; var x := i % across * w; var y := i / across * h; var full := JS.truthy(s.get("stylized")); var size: Variant = s.stylized if full else s.get("image"); var room := [w - PAD * 2, top - PAD]
		if size == null: marks.append({"do": "rect", "color": "#2a2a32", "at": [x + PAD, y + PAD, room[0], room[1]]})
		else:
			var k := minf(room[0] / float(size[0]), room[1] / float(size[1])); var dw: float = size[0] * k; var dh: float = size[1] * k; var dx: float = x + PAD + (room[0] - dw) / 2.0; var dy: float = y + PAD + (room[1] - dh) / 2.0
			marks.append({"do": "picture", "of": i, "which": "stylized" if full else "image", "at": [dx, dy, dw, dh]})
			if full and s.get("image") != null: marks.append({"do": "picture", "of": i, "which": "image", "at": [dx + dw - dw * INSET, dy + dh - dh * INSET, dw * INSET, dh * INSET]})
		var under := func(text: String, down: int, color: String) -> void: marks.append({"do": "text", "text": text, "color": color, "at": [x + PAD, y + top + down], "align": "left", "base": "top", "size": 12})
		under.call(JS.text(s.title) if s.get("title") != null else "", 16, "#f2f2f5"); under.call(JS.said(s, "durationSeconds") + "s", 30, "#9a9aa5"); under.call(_under(s), 44, "#9a9aa5")
	return {"width": wide, "height": high, "marks": marks}
