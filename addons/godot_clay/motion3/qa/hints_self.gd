extends RefCounted
## What the self repair did about an arm in the body, for the BODY and FACE hints: moved out here and this much stays, left here (and why),
## or off for the take. Ported from CozyClay 3.3.10 src/motion3/qa/hints-self.js (AGPL-3.0-or-later).

const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const F := preload("res://addons/godot_clay/motion3/qa/fmt.gd")

## Whether "f<a>-f<b>" overlaps frames first..last.
static func overlaps(at: String, first: int, last: int) -> bool:
	var i := at.find("f"); var j := at.find("-f")
	return i >= 0 and j > i and int(at.substr(i + 1, j - i - 1)) <= last and int(at.substr(j + 2)) >= first

static func self_note(x: X, g: Dictionary, part: String) -> String:
	if not part.left(-2) in ["hand", "farm", "uarm"] or not part.right(2) in ["_l", "_r"]: return ""
	var fix: Variant = x.spec.get("fix"); var own: Variant = x.m.fixed.get("self")
	if (fix is bool and not fix) or (fix is Dictionary and fix.get("self") is bool and not fix.self): return "; fix.self is off for this take: turn it on to move the arm out (with its IK, or its FK angles)"
	if not own is Dictionary: return ""
	for l: Dictionary in own.get("left", []): if l.side == part.right(1) and overlaps(l.at, g.first, g.last): return "; fix.self left %s (%s)" % [l.at, l.why]
	for s: Dictionary in own.get("spans", []): if overlaps(s.at, g.first, g.last): return "; fix.self moved the arm out over %s (deepest %s -> %s m) and this stays" % [s.at, F.m3(s.depth[0]), F.m3(s.depth[1])]
	return ""
