extends SceneTree
## Walking about (addons/godot_clay/motion3/act.gd, walk_to): from standing to a place ahead, beside or behind, near or far, to face any way there; then on to the next one. Do the feet end where they should, do they stay where they
## stand, does nothing leap, are the arms and knees those of a walker, and does every walk get through?
##   bash tests/run_all.sh (step 2d), or:  $GODOT --headless --path . -s res://tests/motion3/test_walks.gd [-- only=<words> out=<folder for the takes>]      AGPL-3.0-or-later
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Act := preload("res://addons/godot_clay/motion3/act.gd")
const Written := preload("res://addons/godot_clay/motion3/written.gd")
const Posture := preload("res://addons/godot_clay/motion3/posture.gd")
const TALL := 1.70
var fails := 0; var sk: Sk; var a_ := {}

func _initialize() -> void:
	sk = Sk.new(JSON.parse_string(FileAccess.get_file_as_string("res://addons/godot_clay/motion3/rigs/x-bot-tpose.json")))
	for q in OS.get_cmdline_user_args(): var w := q.split("=", true, 1); a_[w[0]] = w[1]
	# name: [[x, z, faces there or NAN], ...] from (0, 0) facing 0; between two of them half a second
	var ways := {
		"ahead": [[0.0, 2.5, NAN]], "one step": [[0.0, 0.5, NAN]], "beside": [[2.0, 0.1, NAN]], "behind": [[0.2, -2.2, NAN]], "ahead, to face the side": [[0.3, 2.4, 80.0]], "ahead, to face back": [[-0.4, 2.0, 170.0]],
		"there and back": [[0.4, 2.0, NAN], [0.0, 0.0, 0.0]], "round a table": [[1.4, 0.6, NAN], [1.5, 2.2, NAN], [0.0, 2.4, 180.0]], "a turn alone": [[0.0, 0.0, 130.0]]}
	for name: String in ways: if not a_.has("only") or name.contains(a_.only): _try(name, ways[name])
	print("[walks] FAILS=%d" % fails); quit(mini(fails, 100))

## How far a foot that is down goes from frame i to the next. A foot rolls over its heel and over its ball, and then the ankle moves although nothing slides: what counts is the point of ankle, heel and ball that moves least.
func _rolls(at: Callable, i: int, foot: String, s: float) -> float:
	var ball := foot.replace("Foot", "ToeBase"); var least := INF; var heels := []; var c := sk.index[foot] as int; var rest := (sk.rest_world_pos[sk.index[ball]] - sk.rest_world_pos[c]); var low := asin(rest.normalized().y); var sole := sk.sole_heel()
	for f: int in [i, i + 1]:
		var a: Vector3 = at.call(f, foot); var d: Vector3 = (at.call(f, ball) as Vector3) - a; var ahead := Vector3(d.x, 0.0, d.z).normalized(); var turn := asin(d.normalized().y) - low; var back := Vector2(-float(sole[0]), float(sole[1]) - sk.rest_world_pos[c].y).rotated(turn) * s; heels.append(a + ahead * back.x + Vector3.UP * back.y)
		if f > i: least = minf((heels[1] as Vector3).distance_to(heels[0]), minf(a.distance_to(at.call(i, foot)), (at.call(f, ball) as Vector3).distance_to(at.call(i, ball))))
	return least

func _try(name: String, way: Array) -> void:
	var a := Act.new(sk, TALL, 1000); a.stand(0, Vector2.ZERO, 0.0); var f := 12.0; var there := []; var bad := PackedStringArray()
	for w: Array in way: f = a.walk_to(f, Vector2(w[0], w[1]), w[2]); there.append([f, w]); f += 12.0
	var n := int(f) + 12; var out := Written.body(sk, a, n, 7, {"tall": a_.get("tall", "1") != "0"})
	if out.error != "": fails += 1; print("FAIL  %s: %s" % [name, out.error]); return
	var nj := sk.names.size(); var P: PackedVector3Array = out.P; var at := func(i: int, j: String) -> Vector3: return P[i * nj + sk.index[j]] * a.s
	var miss := 0.0; var face := 0.0; var slide := 0.0; var stood := 0; var leaps := PackedStringArray()
	for t: Array in there:
		var i := mini(n - 1, int(t[0]) + 6); var mid: Vector3 = (at.call(i, "LeftFoot") + at.call(i, "RightFoot")) * 0.5; miss = maxf(miss, Vector2(mid.x, mid.z).distance_to(Vector2(t[1][0], t[1][1])))
		if not is_nan(t[1][2]): var x: Vector3 = at.call(i, "LeftUpLeg") - at.call(i, "RightUpLeg"); face = maxf(face, absf(rad_to_deg(wrapf(atan2(-x.z, x.x) - deg_to_rad(t[1][2]), -PI, PI))))
	for j: String in ["LeftFoot", "RightFoot", "LeftLeg", "RightLeg", "LeftForeArm", "RightForeArm", "LeftHand", "RightHand", "Head", "Hips"]:
		var v := []
		for i in range(1, n): v.append((at.call(i, j) as Vector3).distance_to(at.call(i - 1, j)))
		for i in range(1, v.size() - 1): if v[i] > 1.3 * maxf(v[i - 1], v[i + 1]) + 0.02: leaps.append("%s f%d (%.0f, %.0f, %.0f cm)" % [j, i + 1, v[i - 1] * 100.0, v[i] * 100.0, v[i + 1] * 100.0])
		if j.ends_with("Foot"): for i in v.size(): if (at.call(i, j) as Vector3).y < 0.094 * a.s + 0.004 and (at.call(i + 1, j) as Vector3).y < 0.094 * a.s + 0.004: slide += _rolls(at, i, j, a.s); stood += 1
	var snap := 0.0; var where := ""
	for q: String in ["Left", "Right"]:
		var bent := PackedFloat64Array()
		for i in n: bent.append(rad_to_deg((at.call(i, q + "Leg") - at.call(i, q + "UpLeg") as Vector3).angle_to(at.call(i, q + "Foot") - at.call(i, q + "Leg"))))
		for i in range(1, n): var by: float = absf(bent[i] - bent[i - 1]) * (1.0 if minf(bent[i], bent[i - 1]) < 12.0 else 0.6); if by > snap: snap = by; where = "%s f%d %.0f to %.0f" % [q, i, bent[i - 1], bent[i]]
	if snap > 16.0: bad.append("a knee snaps: %s degrees" % where)
	# a leg lands nearly straight, and nobody walks or stops with the hips far below where they stand
	var lands := []; var low := INF
	for q: String in ["Left", "Right"]:
		for i in range(2, n - 1):
			var v0 := (at.call(i - 1, q + "Foot") as Vector3).distance_to(at.call(i - 2, q + "Foot")) * 24.0; var v1 := (at.call(i + 1, q + "Foot") as Vector3).distance_to(at.call(i, q + "Foot")) * 24.0
			if v0 > 1.2 and v1 < 0.6 and (lands.is_empty() or i - int(lands[-1][0]) > 5 or lands[-1][2] != q): lands.append([i, rad_to_deg((at.call(i, q + "Leg") - at.call(i, q + "UpLeg") as Vector3).angle_to(at.call(i, q + "Foot") - at.call(i, q + "Leg"))), q])
	for i in n: low = minf(low, (at.call(i, "Hips") as Vector3).y)
	var dip := 100.0 * ((at.call(0, "Hips") as Vector3).y - low); var landing := 0.0
	for l: Array in lands: landing += float(l[1]) / lands.size()
	if landing > 20.0: bad.append("lands on bent legs, %.0f degrees" % landing)
	if dip > 7.5: bad.append("the hips sink by %.1f cm" % dip)
	print("      %s: %d steps, knee where a foot lands %.0f degrees on average, hips at most %.1f cm below standing" % [name, lands.size(), landing, dip])
	var notes: Array = Posture.check(sk, P, nj); slide = 100.0 * slide / maxi(stood, 1)
	if miss > 0.03: bad.append("ends %.0f cm off" % (miss * 100.0))
	if face > 12.0: bad.append("faces %.0f degrees off" % face)
	if slide > 0.12: bad.append("the feet slide")
	if leaps.size(): bad.append("leaps: " + ", ".join(leaps.slice(0, 5)))
	for x: Variant in notes: bad.append(str(x) if x is String else Posture.line(x))
	fails += int(bad.size() > 0); print("%s  %-24s %3d frames; there within %.1f cm, facing it within %.0f degrees; standing feet %.2f cm a frame%s" % ["FAIL" if bad.size() else "PASS", name, n, miss * 100.0, face, slide, "" if bad.is_empty() else "   <- " + "; ".join(bad)])
	if a_.has("verbose"):
		var yaw := PackedStringArray(); var knee := PackedStringArray()
		for i in n:
			var x: Vector3 = at.call(i, "LeftUpLeg") - at.call(i, "RightUpLeg"); yaw.append("%.0f" % rad_to_deg(atan2(-x.z, x.x))); var kn := PackedStringArray()
			for q: String in ["Left", "Right"]: kn.append("%.0f" % rad_to_deg((at.call(i, q + "Leg") - at.call(i, q + "UpLeg") as Vector3).angle_to(at.call(i, q + "Foot") - at.call(i, q + "Leg"))))
			knee.append("/".join(kn))
		for q: String in ["LeftLeg", "RightLeg", "LeftFoot", "RightFoot"]:
			var way_ := PackedStringArray(); var up_ := PackedStringArray()
			for i in range(1, n): way_.append("%.1f" % (100.0 * (at.call(i, q) as Vector3).distance_to(at.call(i - 1, q)))); up_.append("%.1f" % (100.0 * (at.call(i, q) as Vector3).y))
			print("way of ", q, " ", " ".join(way_.slice(18, 44))); print("height of ", q, " ", " ".join(up_.slice(18, 44)))
		print("yaw  ", " ".join(yaw)); print("knees ", " ".join(knee)); print("keys of yaw ", a.keys.filter(func(k: Dictionary) -> bool: return k.set.has("yaw")).map(func(k: Dictionary) -> String: return "f%.1f %.0f" % [k.f, k.set.yaw]))
	if a_.has("out"):
		DirAccess.make_dir_recursive_absolute("res://" + a_.out); var shown := PackedByteArray(); shown.resize(n); shown.fill(1); var w := FileAccess.open("res://%s/%s.take" % [a_.out, name.replace(" ", "_").replace(",", "")], FileAccess.WRITE)
		w.store_var({"id": "elle", "scale": a.s, "frames": n, "joints": nj, "P": out.P, "quats": out.quats, "hips": out.hips, "shown": shown}); w.close()
