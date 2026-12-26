extends SceneTree
## focus.gd: on which face the lens is sharp, how it goes over to another, what a cut does.   License: AGPL-3.0-or-later.
##   godot --headless --path . -s res://tests/motion3/test_focus.gd
const Focus := preload("res://addons/godot_clay/focus.gd")
var fails := 0
func _ok(good: bool, what: String) -> void: fails += int(not good); print("%s  %s" % ["PASS" if good else "FAIL", what])
func _still(p: Vector3, n: int) -> Array: var v := []; v.resize(n); v.fill(p); return v

func _initialize() -> void:
	var n := 60; var cams := []; for f in n: cams.append({"pos": [0, 1.5, 0], "aim": [0, 1.5, -3], "mm": 35.0, "roll": 0.0})
	var near := Vector3(0.3, 1.55, -2.0); var far := Vector3(-0.5, 1.6, -4.0)
	var o := Focus.track(cams, {"far": _still(far, n), "near": _still(near, n)})
	_ok(o.who[0] == "near" and o.who[59] == "near" and absf(o.focus[30] - 2.0) < 1e-3, "the nearest face in the picture: %s at %.3f m (2.000)" % [o.who[30], o.focus[30]])
	o = Focus.track(cams, {"far": _still(far, n), "near": _still(near, n)}, [], {"near": _still(Vector3(0, 0, -1), n), "far": _still(Vector3(0, 0, 1), n)})
	_ok(o.who[30] == "far", "of two, one of whom shows the back of the head: the other")
	o = Focus.track(cams, {"beside": _still(Vector3(3.0, 1.5, -1.5), n), "far": _still(far, n)}); _ok(o.who[30] == "far" and absf(o.focus[30] - 4.0) < 1e-3, "who stands beside the picture does not count")
	# somebody comes nearer than the first one and stays
	var comes := []; for f in n: comes.append(Vector3(0.1, 1.55, -lerpf(6.0, 1.2, smoothstep(10.0, 40.0, f))))
	o = Focus.track(cams, {"stands": _still(Vector3(-0.3, 1.6, -2.5), n), "comes": comes}); var turns := 0; var most := 0.0
	for f in range(1, n): turns += int(o.who[f] != o.who[f - 1]); most = maxf(most, absf(o.focus[f] - o.focus[f - 1]))
	_ok(o.who[0] == "stands" and o.who[59] == "comes" and turns == 1, "somebody comes past another: one change (%d), %s to %s" % [turns, o.who[0], o.who[59]])
	_ok(most < 0.30, "and the focus is pulled, it does not leap: %.2f m a frame at most" % most)
	# two equal faces that tremble: no flicker
	var rng := RandomNumberGenerator.new(); rng.seed = 4; var a := []; var b := []
	for f in n: a.append(Vector3(-0.4, 1.6, -2.5 + rng.randfn(0, 0.08))); b.append(Vector3(0.4, 1.6, -2.5 + rng.randfn(0, 0.08)))
	o = Focus.track(cams, {"a": a, "b": b}); turns = 0
	for f in range(1, n): turns += int(o.who[f] != o.who[f - 1])
	_ok(turns == 0, "two equal faces that tremble: %d changes" % turns)
	# a cut: right at once, and what one shot shows says nothing about the next
	var cut := []; for f in n: cut.append(near if f < 30 else Vector3(0.3, 1.55, -5.0))
	o = Focus.track(cams, {"one": cut}, [0, 30]); _ok(absf(o.focus[29] - 2.0) < 1e-3 and absf(o.focus[30] - 5.0) < 1e-3, "at a cut it is right at once: %.2f, %.2f" % [o.focus[29], o.focus[30]])
	# lost for a while, and nobody at all
	var gone: Array = _still(near, n); for f in range(20, 35): gone[f] = null
	o = Focus.track(cams, {"one": gone}); _ok(absf(o.focus[27] - 2.0) < 1e-3, "a face hidden for a while keeps the focus: %.2f" % o.focus[27])
	o = Focus.track(cams, {"one": _still(Vector3(0, 1.5, 3.0), n)}); _ok(o.focus[10] == 0.0, "nobody before the lens: 0"); o = Focus.track(cams, {}); _ok(o.focus.size() == n and o.focus[0] == 0.0, "no heads: 0")
	var same: Dictionary = Focus.track(cams, {"a": a, "b": b, "c": comes}); _ok(str(same) == str(Focus.track(cams, {"c": comes, "b": b, "a": a})), "the same input, in whatever order: the same focus")
	var stop := Focus.focus_f(2.0, 50.0, 0.15); var spot := 0.05 * 0.05 / stop * 0.15 / ((2.0 - 0.05) * 2.15); _ok(absf(spot - 0.000036) < 1e-7, "a stop for 15 cm behind the focus at 50 mm: f/%.1f, a spot of %.4f mm" % [stop, spot * 1000.0])
	print("[focus] FAILS=%d" % fails); quit(mini(fails, 100))
