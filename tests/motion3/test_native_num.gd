extends SceneTree
## native/clay_rs/src/num.rs against motion3/v64.gd and Godot's own Vector3 and Basis, bit for bit.   License: AGPL-3.0-or-later (godot_clay).
const Native := preload("res://addons/godot_clay/native/native.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
func _initialize() -> void:
	var c := Native.core(); if c == null: print("[num] no library: bash native/build.sh"); quit(1); return
	var r := RandomNumberGenerator.new(); r.seed = 7; var bad := {}; var n := 60000; var names := ["hyp", "at2", "sn", "cs", "tn", "ex", "pw"]
	for i in n:
		var wide: float = [1.0, 7.0, 0.01, 400.0, 1e-6, 90000.0][i % 6]; var x := (r.randf() * 2.0 - 1.0) * wide; var y := (r.randf() * 2.0 - 1.0) * minf(wide, 7.0)
		if i % 50 == 0: x = [0.0, 1.0, 0.5, PI / 2.0, PI][i / 50 % 5]
		if i % 70 == 0: y = [0.0, 1.0, 2.0, -1.0, 0.5][i / 70 % 5]
		if i % 7 == 0: x = snappedf(x, 0.01)
		var want := PackedFloat64Array([V.hyp(x, y), V.at2(y, x), V.sn(x), V.cs(x), V.tn(x), V.ex(y), V.pw(absf(x), y)]); var got: PackedFloat64Array = c.num_probe(x, y)
		for k in 7: if want[k] != got[k] and not (is_nan(want[k]) and is_nan(got[k])): bad[names[k]] = bad.get(names[k], []) + [[x, y, want[k], got[k]]]
		if i % 4: continue
		var a := Basis(Vector3(r.randf(), r.randf(), r.randf()).normalized(), r.randf() * 6.0); var b := Basis(Vector3(r.randf(), -r.randf(), r.randf()).normalized(), r.randf() * 6.0); var v := Vector3(r.randfn(), r.randfn(), r.randfn()); var out: Array = c.basis_probe(a, b, v, y)
		var is_: Array = [a * v, v * a, a * b, v / y, v.normalized(), v.length(), v.dot(a * v), v.cross(a * v), a.transposed()]
		for k in is_.size(): if var_to_bytes(is_[k]) != var_to_bytes(out[k]) and is_[k] != out[k] and y != 0.0: bad["32 bits %d" % k] = bad.get("32 bits %d" % k, []) + [[is_[k], out[k]]]
	for k: String in bad: print("[num] FAIL %s: %d of %d, first %s" % [k, bad[k].size(), n, str(bad[k][0])])
	print("[num] DONE fails=%d" % bad.size()); c = null; Native._core = null; quit(1 if bad.size() else 0)
