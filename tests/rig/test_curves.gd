extends "res://tests/rig/lib.gd"
## F-curves against Blender: every interpolation and easing at 200 frames, handles moved by their neighbours, the modifiers alone and stacked.
## A value may be off by 1e-5 of what the curve spans.   License: AGPL-3.0-or-later (godot_clay).

const FCurve := preload("res://addons/godot_clay/rig/fcurve.gd")
const Modifier := preload("res://addons/godot_clay/rig/fmodifier.gd")
const SHARE := 1e-5

func _initialize() -> void:
	var ref: Dictionary = load_json(arg("ref"))
	for group: String in ["ease", "handles", "modifiers"]: for i: int in ref[group].size(): _case(group, ref[group][i], i)
	_edit(ref.edit); _noise(ref.noise); _odd(); done("rig curves")

func _case(group: String, c: Dictionary, n: int) -> void:
	var v: RefCounted = FCurve.from(c.keys, c); var name: String = c.name; var lo := INF; var hi := -INF; var tag := group
	if group == "handles": tag = "handles: " + name
	elif group == "modifiers": tag = name.get_slice(" ", 0).get_slice(",", 0)
	for y: float in c.values: lo = minf(lo, y); hi = maxf(hi, y)
	for k: Dictionary in c.keys: lo = minf(lo, k.value); hi = maxf(hi, k.value)
	var span := maxf(hi - lo, 1e-3); holds("sound", v.check().all(func(l: String) -> bool: return "first one" in l), "%s %d: %s" % [name, n, v.check()])
	_handles(tag, v, c.handles, "%s %d" % [name, n])
	for i: int in c.at.size():
		if absf(c.values[i]) > 50.0 and "tan" in str(c.modifiers): continue      # so near a pole Blender's own 32 bits are too few
		seen(tag, "v", absf(v.value(c.at[i]) - c.values[i]) / span, SHARE, "%s %d at %.4f: got %.6f want %.6f" % [name, n, c.at[i], v.value(c.at[i]), c.values[i]])

func _handles(tag: String, v: RefCounted, want: Array, what: String) -> void:
	holds(tag, v.keys.size() == want.size(), "%s: %d keys, want %d" % [what, v.keys.size(), want.size()])
	for i in mini(v.keys.size(), want.size()):
		var k: Dictionary = v.keys[i]; var got := [k.frame, k.value, k.lx, k.ly, k.rx, k.ry]
		for q in 6:
			if tag.ends_with("round") and ((i == 0 and q in [2, 3]) or (i == want.size() - 1 and q > 3)): continue      # beyond a curve that goes round no handle counts
			seen(tag, "v", absf(got[q] - want[i][q]) / maxf(1.0, absf(want[i][q])), 2e-5, "%s key %d %s/%s %s: got %.5f want %.5f" % [what, i, k.left_type, k.right_type, ["frame", "value", "lx", "ly", "rx", "ry"][q], got[q], want[i][q]])

func _edit(c: Dictionary) -> void:
	var v: RefCounted = FCurve.from(c.keys)
	for s: Dictionary in c.steps:
		if s.op[0] == "insert": v.insert(s.op[1], s.op[2])
		else: holds("edit", v.remove(s.op[1]), str(s.op))
		_handles("edit", v, s.handles, str(s.op))
	var b: RefCounted = v.bake(-12, 45)
	for f in range(-12, 46): value("edit", b.value(f), v.value(f), 1e-12, "baked %d" % f)

## Another noise than Blender's, so not its values: as wide, as steep, in the middle, the same twice, moved and stretched as asked.
func _noise(list: Array) -> void:
	for n: Dictionary in list:
		var m := {"type": "noise", "scale": 4.0, "strength": 1.0, "depth": int(n.depth)}; var c: RefCounted = FCurve.from([{"frame": 0, "value": 0}], {"modifiers": [m]}); var v := PackedFloat64Array(); var sum := 0.0; var sq := 0.0; var steep := 0.0; var lo := INF; var hi := -INF
		for i in range(-3000, 3000): var y: float = c.value(i / 3.0); v.append(y); sum += y; sq += y * y; lo = minf(lo, y); hi = maxf(hi, y)
		for i in range(1, v.size()): steep = maxf(steep, absf(v[i] - v[i - 1]) * 3.0)
		sum /= v.size(); var spread := sqrt(sq / v.size() - sum * sum)
		print("[rig curves]      noise, depth %d: mean %.4f (%.4f), spread %.4f (%.4f), %.3f..%.3f (%.3f..%.3f), steepest %.3f (%.3f)" % [n.depth, sum, n.mean, spread, n.spread, lo, hi, n.low, n.high, steep, n.steepest])
		value("noise", sum, n.mean, 0.03, "mean"); value("noise", spread / n.spread, 1.0, 0.25, "spread"); holds("noise", hi <= 0.5 and lo >= -0.5 and steep < 2.0 * n.steepest, "range")
		var moved: RefCounted = FCurve.from([{"frame": 0, "value": 0}], {"modifiers": [m.merged({"offset": 7.0})]}); var wide: RefCounted = FCurve.from([{"frame": 0, "value": 0}], {"modifiers": [m.merged({"scale": 8.0}, true)]})
		for i in 40: value("noise", moved.value(i * 0.7 + 7.0), c.value(i * 0.7), 1e-9, "moved"); value("noise", wide.value(i * 1.4), c.value(i * 0.7), 1e-9, "stretched"); value("noise", c.value(i * 0.7), c.copy().value(i * 0.7), 0.0, "twice")

## No key, one key, two keys on one frame, before the first and after the last, and words that are none.
func _odd() -> void:
	var c := FCurve.new(); value("odd", c.value(3), 0.0, 0.0, "no key"); c.insert(5, 2.0); value("odd", c.value(-100), 2.0, 0.0, "one key"); value("odd", c.value(100), 2.0, 0.0, "one key")
	c.extrapolation = "linear"; value("odd", c.value(100), 2.0, 1e-12, "one key, linear"); c.extrapolation = "constant"
	c = FCurve.from([{"frame": 0, "value": 0}, {"frame": 5, "value": 1}, {"frame": 5, "value": 3}, {"frame": 9, "value": 2}]); holds("odd", c.keys.size() == 3 and c.value(5) == 3.0 and is_finite(c.value(4.999)), "two on one frame: %s" % [c.keys.size()])
	holds("odd", c.insert(5.004, 1.0) == 1 and c.keys.size() == 3 and c.value(5) == 1.0 and not c.remove(7), "near enough to be the same key")
	for t: String in Modifier.KINDS:
		var one := FCurve.new(); one.modifiers.append(Modifier.made({"type": t})); one.update(); holds("odd", is_finite(one.value(3)), t + " on no key"); one.insert(5, 2.0); holds("odd", is_finite(one.value(3)) and is_finite(one.value(8)), t + " on one key")
	var bad: Array = FCurve.from([{"frame": 0, "value": 0, "interpolation": "wavy"}], {"modifiers": [{"type": "limits"}, {"type": "smooth"}, {"type": "wobble"}]}).check()
	holds("odd", bad.size() == 3 and "wavy" in bad[0] and "first one" in bad[1] and "wobble" in bad[2], str(bad))
