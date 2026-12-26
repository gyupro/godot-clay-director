extends "res://tests/motion3/lib.gd"
## The stage's comparisons: each case of a reference is a call with what goes in and what the original gave.   License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")

func reference() -> Dictionary:
	var out: Variant = JS.load_file(arg("ref")); assert(out is Dictionary, "no reference: " + arg("ref")); return out
## Half a turn is 180 or -180 by the last bit of a sum: the same turn. The angles of `got` that are the other one of the two take the original's sign.
static func same_half(got: Variant, want: Variant) -> Variant:
	if got is Array and want is Array and got.size() == want.size(): return range(got.size()).map(func(i: int) -> Variant: return same_half(got[i], want[i]))
	if not (got is Dictionary and want is Dictionary): return got
	var out: Dictionary = got.duplicate()
	for k: String in ["rotX", "rot", "rotZ"]: if got.get(k) is float and want.get(k) is float and absf(absf(got[k]) - 180.0) < 1e-6 and absf(got[k] + want[k]) < 1e-6: out[k] = -got[k]
	return out
## Texts exactly equal, numbers to `tol`, the keys of an object in the original's order too when `order`. "" or where they part.
static func parts(got: Variant, want: Variant, tol := 1e-9, where := "", order := true) -> String:
	if want is String: return "" if got is String and got == want else "%s got %s want %s" % [where, got, want]
	if want is Array and got is Array and got.size() == want.size():
		for i in want.size(): var d := parts(got[i], want[i], tol, "%s[%d]" % [where, i], order); if d != "": return d
		return ""
	# `d.key = v` keeps the key as a StringName: the same key, but not to an array's ==
	if want is Dictionary and got is Dictionary and (got.keys().map(str) == want.keys().map(str) or not order and got.size() == want.size() and got.has_all(want.keys())):
		for k: Variant in want: var d := parts(got[k], want[k], tol, "%s.%s" % [where, k], order); if d != "": return d
		return ""
	if want is Dictionary and got is Dictionary: return "%s has the keys %s, want %s" % [where, got.keys(), want.keys()]
	if JS.is_num(want) and JS.is_num(got): _far = maxf(_far, absf(float(got) - float(want)) / maxf(1.0, absf(float(want))))
	return differs(got, want, tol, where)
static var _far := 0.0          # the largest difference between two numbers that parts() has met; of a number over 1, the share of it, as differs() counts it
func check(group: String, what: String, got: Variant, want: Variant, tol := 1e-9, order := true) -> void:
	_far = 0.0; var d := parts(got, want, tol, "", order); var w: Dictionary = worst.get_or_add(group, {"n": 0, "p": 0.0, "r": 0.0, "v": 0.0, "bad": []}); w.n += 1; w.v = maxf(w.v, _far); w.allowed = maxf(w.get("allowed", 0.0), tol)
	if d != "": worst[group].bad.append((what + d).left(int(arg("wide")) if arg("wide") != "" else 420)); if worst[group].bad.size() > (int(arg("most")) if arg("most") != "" else 3): worst[group].bad.pop_back(); worst[group].more = worst[group].get("more", 0) + 1
func finish(tag: String, note := "") -> void:
	if Watch.errors: print("[%s] FAIL %d script errors" % [tag, Watch.errors]); fails += 1
	for g: String in worst:
		var w: Dictionary = worst[g]; if w.has("more"): w.bad.append("and %d more" % w.more)
		var far := "off by at most %s, allowed %s" % [String.num_scientific(w.v), String.num_scientific(w.allowed)] if w.has("allowed") else "places within %.7f m, turns within %.7f" % [w.p, w.r]
		var ok: bool = w.bad.is_empty(); fails += 0 if ok else 1; print("[%s] %s %-28s %5d cases  %s%s" % [tag, "ok  " if ok else "FAIL", g, w.n, far, "" if ok else "   " + "; ".join(PackedStringArray(w.bad))])
	print("[%s] DONE fails=%d   %s" % [tag, fails, note]); quit(mini(fails, 100))
