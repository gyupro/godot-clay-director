extends "res://tests/stage/lib.gd"
## Shared by the tests of shots and export.   License: AGPL-3.0-or-later (godot_clay).
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Ids := preload("res://addons/godot_clay/shots/ids.gd")
static var made := 0
## The names of new things as counted() of make.mjs writes them, from 1.
static func count_ids() -> void: made = 0; Ids.maker = func(what: String) -> String: made += 1; return "%s-new-%d" % [what, made]
## Two texts that have to be the same to the letter; says where they part.
func letters(group: String, what: String, got: Variant, want: Variant) -> void:
	var w: Dictionary = worst.get_or_add(group, {"n": 0, "p": 0.0, "r": 0.0, "v": 0.0, "bad": []}); w.n += 1
	if got is String and want is String and got == want or got == null and want == null: return
	var a := str(got); var b := str(want); var i := 0
	while i < mini(a.length(), b.length()) and a[i] == b[i]: i += 1
	var from := maxi(0, i - 90); w.bad.append("%s at %d: got …%s want …%s" % [what, i, a.substr(from, 190), b.substr(from, 190)]); if w.bad.size() > (int(arg("most")) if arg("most") != "" else 3): w.bad.pop_back(); w.more = w.get("more", 0) + 1
## Numbers (or lists of them) at most `by` apart: an amount. check() takes its tolerance as a share of every number over 1, which lets 0.8 mm through at 8 m for 1e-4.
func near(group: String, what: String, got: Variant, want: Variant, by: float) -> void:
	var off := apart(got, want); var w: Dictionary = worst.get_or_add(group, {"n": 0, "p": 0.0, "r": 0.0, "v": 0.0, "bad": []}); w.n += 1; w.v = maxf(w.v, off); w.allowed = maxf(w.get("allowed", 0.0), by)
	if off <= by: return
	w.bad.append(("%s got %s want %s" % [what, got, want]).left(420)); if w.bad.size() > (int(arg("most")) if arg("most") != "" else 3): w.bad.pop_back(); w.more = w.get("more", 0) + 1
static func apart(got: Variant, want: Variant) -> float:
	if got is Array and want is Array and got.size() == want.size(): return range(got.size()).reduce(func(m: float, i: int) -> float: return maxf(m, apart(got[i], want[i])), 0.0)
	return absf(float(got) - float(want)) if JS.is_num(got) and JS.is_num(want) and is_finite(got) else INF
