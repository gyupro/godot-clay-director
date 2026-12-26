extends RefCounted
## What somebody noted on a shot: remarks and strokes on a frame, and whether the slate is drawn into the picture.
## Ported from CozyClay 3.3.10: src/shot-review.js.   License: AGPL-3.0-or-later (godot_clay).
## {burnIn, comments: [{id, frame, text, resolved}], annotations: [{id, frame, color, points: [[x, y] shares of the picture]}]}
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
static var _colour := RegEx.create_from_string("^#[0-9a-fA-F]{6}\\z")

static func _text(v: Variant, most: int) -> String: return Rec.trim(v).left(most) if v is String else ""
static func _unit(v: Variant) -> bool: return JS.is_num(v) and v >= 0.0 and v <= 1.0
static func _within(row: Variant, from: float, to: float) -> bool: return row is Dictionary and JS.is_int(row.get("frame")) and row.frame >= from and row.frame <= to
static func repair(v: Variant, from := 0.0, to := 9007199254740991.0) -> Variant:
	if not v is Dictionary: return null
	var notes := []; var strokes := []
	for row: Variant in JS.list(v.get("comments")):
		var said := _text(row.get("text"), 1000) if row is Dictionary else ""
		if not _within(row, from, to) or said == "": continue
		var id := _text(row.get("id"), 100); notes.append({"id": id if id != "" else "comment-" + JS.num(row.frame), "frame": row.frame, "text": said, "resolved": row.get("resolved") is bool and row.resolved})
	for row: Variant in JS.list(v.get("annotations")):
		if not _within(row, from, to) or not row.get("points") is Array: continue
		var points: Array = row.points.filter(func(p: Variant) -> bool: return p is Array and p.size() == 2 and p.all(_unit)).slice(0, 512).map(func(p: Array) -> Array: return [p[0], p[1]])
		if points.size() < 2: continue
		var id := _text(row.get("id"), 100); strokes.append({"id": id if id != "" else "stroke-" + JS.num(row.frame), "frame": row.frame, "color": row.color if row.get("color") is String and _colour.search(row.color) else "#ffbf47", "points": points})
	notes = notes.slice(-200); strokes = strokes.slice(-100); var burn: bool = v.get("burnIn") is bool and v.burnIn
	return {"burnIn": burn, "comments": notes, "annotations": strokes} if burn or notes.size() or strokes.size() else null
static func at(review: Variant, frame: float) -> Dictionary:
	var on := func(row: Dictionary) -> bool: return row.frame == frame
	return {"comments": JS.list(JS.field(review, "comments")).filter(on), "annotations": JS.list(JS.field(review, "annotations")).filter(on)}
static func timecode(frame: float, fps := 24.0) -> String:
	var f := maxi(0, JS.round_i(frame)); var per := maxi(1, JS.round_i(fps)); var s := f / per; return "%02d:%02d:%02d:%02d" % [s / 3600, s / 60 % 60, s % 60, f % per]
