extends SceneTree
## native/clay_rs/src/curves.rs against channels.gd and walk_pelvis.gd, bit for bit: channels of random keys, and random walks.   License: AGPL-3.0-or-later (godot_clay).
##   godot --headless --path . -s res://tests/motion3/test_native_curves.gd -- [how many of each]
const Native := preload("res://addons/godot_clay/native/native.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Walk := preload("res://addons/godot_clay/motion3/compiler/walk.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const NAMES := ["spine_yaw", "spine_pitch", "chest_roll", "head_yaw", "head_pitch", "aswing_l", "aswing_r", "abend_l", "wflex_r", "wtwist_l", "armw_l", "armw_r", "w_cup_l", "w_table_r", "hand_l", "hand_r", "elbow_r", "root", "yaw", "foot_l", "fpitch_r", "fingers_l"]

## Hands every call on and counts it: an empty answer lets the script do the work, which would look the same.
class Counted extends RefCounted:
	var core: Object; var calls := {}
	func note(name: String, empty: bool) -> void: var c: Array = calls.get_or_add(name, [0, 0]); c[0] += 1; c[1] += int(empty)
	func track_frames(x: Variant, y: Variant, holds: Variant, n: int, smooth: bool, flowing: bool, lag: float, most: float, gap: Variant, dx: Variant, dl: Variant, tx: Variant, tl: Variant, bumps: Variant) -> PackedFloat64Array:
		var r: PackedFloat64Array = core.track_frames(x, y, holds, n, smooth, flowing, lag, most, gap, dx, dl, tx, tl, bumps); note("track_frames" + (" bumps" if bumps.size() else ""), r.is_empty()); return r
	func walk_pelvis(ch: Array, spans: Variant, leg: Variant, f0: int, end: int, period: float, top: float) -> Array: var r: Array = core.walk_pelvis(ch, spans, leg, f0, end, period, top); note("walk_pelvis", r.is_empty()); return r
	func walk_trail(ch: Array, span: Variant, leg: Variant) -> PackedFloat64Array: var r: PackedFloat64Array = core.walk_trail(ch, span, leg); note("walk_trail", r.is_empty()); return r
	func walk_swing(ch: Array, xs: Variant, body: Variant) -> PackedFloat64Array: var r: PackedFloat64Array = core.walk_swing(ch, xs, body); note("walk_swing", r.is_empty()); return r

var fails := 0
func _initialize() -> void:
	var core := Native.core(); if core == null: print("[curves] no library: bash native/build.sh"); quit(1); return
	var asked := OS.get_cmdline_user_args(); var many := int(asked[0]) if asked.size() else 400; var r := RandomNumberGenerator.new(); r.seed = 11; var spy := Counted.new(); spy.core = core; Native._core = spy
	for i in many:
		var n := r.randi_range(1, 160); var keys := _keys(r, n); var flow := Ch.flow_options([null, false, {"lag": r.randf() * 9.0}, {"overlap": r.randf() * 2.0}, {"smooth": false}][i % 5], "seed %d" % i, {"l": [], "r": []})
		_both("channels %d, %d frames" % [i, n], func() -> Variant: return Ch.bake_channels(keys.duplicate(true), n, flow))
	for i in many:
		var gen := {"type": "walk", "f0": float(r.randi_range(0, 9)), "steps": r.randi_range(1, 9), "step": r.randf_range(0.12, 0.95), "period": float(r.randi_range(9, 30)), "firstStep": r.randf_range(0.2, 0.7), "heading": [r.randf_range(-180, 180), r.randf_range(-180, 180)], "vary": [0.0, 1.0, 2.0][i % 3], "turnDistance": r.randf_range(0.3, 3.0)}
		gen.swing = floorf(gen.period * r.randf_range(0.5, 0.8)); if i % 4 == 0: gen.halfWidth = r.randf_range(0.03, 0.14)
		var sk: Object = Rigs.skeleton_for(["x-bot-tpose", "y-bot-tpose"][i % 2]); var ank: float = sk.rest64[sk.index.LeftFoot][1]; var hips: Array = sk.rest64[sk.index.Hips].duplicate(); hips[1] -= r.randf() * 0.03; var h: float = gen.heading[0]
		var start := [{"f": 0.0, "set": {"root": hips, "yaw": h, "roll": r.randf_range(-3, 3), "foot_l": Walk.V.add([0.0, ank, 0.0], Walk.V.scale(Walk._left(h), 0.09)), "foot_r": Walk.V.add([0.0, ank, 0.0], Walk.V.scale(Walk._left(h), -0.09)), "fyaw_l": h, "fyaw_r": h}}]
		_both("walk %d %s" % [i, JSON.stringify(gen)], func() -> Variant: return Walk.walk(gen.duplicate(true), start, sk))
	# what no caller hands over: an answer, empty or not, never a stop
	var none := PackedFloat64Array(); var few := PackedFloat64Array([1.0, NAN, INF]); var tens := PackedFloat64Array(); tens.resize(16); var rows := range(11).map(func(_i: int) -> PackedFloat64Array: return few)
	for a: PackedFloat64Array in [none, few, tens]:
		for b: PackedFloat64Array in [none, few, tens]:
			for n: int in [-1, 0, 1, 7]:
				core.track_frames(a, b, PackedByteArray([1]), n, true, true, 1.0, 2.0, b, a, b, b, a, few); core.track_frames(a, b, PackedByteArray(), n, false, true, NAN, INF, a, none, b, a, few, b)
				for ch: Array in [[], [1, "x", null], rows]: core.walk_pelvis(ch, a, b, 0, n, 0.0, NAN); core.walk_pelvis(ch, a, b, n, 3, 14.0, 1.0); core.walk_trail(ch, a, b); core.walk_swing(ch, a, b)
	var idle := []; for name: String in spy.calls: if spy.calls[name][1] == spy.calls[name][0]: idle.append(name)
	for name: String in ["track_frames", "track_frames bumps", "walk_pelvis", "walk_trail", "walk_swing"]: if not spy.calls.has(name): idle.append(name)
	if idle.size(): fails += 1; print("[curves] FAIL never did the work: ", idle)
	print("[curves] calls, and how many of them left the work to the script: ", spy.calls); print("[curves] DONE fails=%d of %d" % [fails, 2 * many]); spy.core = null; core = null; Native._core = null; quit(1 if fails else 0)

static func _keys(r: RandomNumberGenerator, n: int) -> Array:
	var out := []
	for i in r.randi_range(1, 14):
		var set := {}; var f := float(r.randi_range(0, n)) if r.randf() < 0.9 else r.randf() * n
		for ch: String in NAMES:
			if r.randf() > 0.45: continue
			if ch in ["hand_l", "hand_r", "elbow_r", "root", "foot_l"]: set[ch] = [r.randfn(), r.randfn(), r.randfn()]
			elif ch == "fingers_l": set[ch] = {"fist": r.randf(), "point": float(r.randi_range(0, 1))}
			elif ch.begins_with("w_") or ch.begins_with("armw_"): set[ch] = float(r.randi_range(0, 1)) if r.randf() < 0.7 else r.randf()
			else: set[ch] = r.randfn() * 40.0 if r.randf() < 0.8 else 0.0
		var key := {"f": f, "set": set}; if r.randf() < 0.2 and set.size(): key.step = [set.keys()[0]]
		out.append(key)
	return out

func _both(name: String, make: Callable) -> void:
	Native.on = false; var a: Variant = make.call(); Native.on = true; var b: Variant = make.call()
	if var_to_bytes(a) != var_to_bytes(b): fails += 1; if fails < 6: print("[curves] FAIL ", name.left(300))
