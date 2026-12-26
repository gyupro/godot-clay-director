extends RefCounted
## The bars for a review burnt into a frame: film and shot at the top, frame, timecode, lens and focus at the bottom, as marks to draw (see storyboard.gd).
## Ported from CozyClay 3.3.10: src/review-burn-in.js.   License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Review := preload("res://addons/godot_clay/shots/review.gd")

## o: {shot, frame, fps, focalMm, projectName, focusDistance}
static func of(o: Dictionary) -> Dictionary:
	var name: Variant = JS.field(o.get("shot"), "name"); var film: Variant = o.get("projectName"); var title := " / ".join(PackedStringArray([film, name].filter(JS.truthy).map(JS.text))); var mm: Variant = o.get("focalMm"); var far: Variant = o.get("focusDistance")
	var said := ["F " + JS.text(o.frame).lpad(4, "0"), Review.timecode(o.frame, o.get("fps", 24.0)), "%dmm" % JS.round_i(mm) if JS.is_num(mm) else "", "FOCUS %sm" % JS.fixed(far, 2) if JS.is_num(far) else ""]
	return {"title": title if title != "" else "CozyClay", "detail": "  ·  ".join(PackedStringArray(said.filter(func(s: String) -> bool: return s != "")))}
static func drawn(s: Dictionary, width: int, height: int) -> Array:
	var font := maxi(12, JS.round_i(height / 45.0)); var pad := JS.round_i(font * 0.65); var bar := font + pad * 2
	var text := func(t: String, x: float, y: float, align: String) -> Dictionary: return {"do": "text", "text": t, "color": "#ffffff", "at": [x, y], "align": align, "base": "middle", "size": font, "weight": 600, "mono": true}
	return [{"do": "rect", "color": "rgba(5, 7, 9, 0.72)", "at": [0, 0, width, bar]}, {"do": "rect", "color": "rgba(5, 7, 9, 0.72)", "at": [0, height - bar, width, bar]},
		text.call(s.title, pad, pad + font / 2.0, "left"), text.call(s.detail, width - pad, height - pad - font / 2.0, "right")]
