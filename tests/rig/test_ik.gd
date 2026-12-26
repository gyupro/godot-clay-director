extends "res://tests/rig/lib.gd"
## Chains against Blender's: free ones joint by joint; those with limits by how near the end comes and by the limits; then goals that move, that are out
## of reach, on the root or on the line of the pole.   License: AGPL-3.0-or-later (godot_clay).

const Armature := preload("res://addons/godot_clay/rig/armature.gd")
const Constraints := preload("res://addons/godot_clay/rig/constraints.gd")
const Ik := preload("res://addons/godot_clay/rig/ik.gd")
const Pose := preload("res://addons/godot_clay/rig/pose.gd")
const NEAR := ["hinges with limits", "limits on all axes", "limits on all axes, more", "two free axes", "stiffness", "turned goal", "stretch"]       # the end as near as Blender's within 1 mm, the joints not the same

var late := []     # chains with limits on every axis that end more than 1 mm further from the goal than Blender's, by one way
var most := {}      # kind -> [how much further from the goal than Blender's, how far a joint is from Blender's]

func _initialize() -> void:
	var ref: Dictionary = load_json(arg("ref")); var path := PackedVector3Array(); for p: Array in ref.path: path.append(v3(p))
	for i: int in ref.cases.size(): _case(ref.cases[i], i)
	for k: String in most: print("[rig ik]      %-24s %3d chains: the end at most %.3f mm further from the goal than Blender's (%.3f nearer), a joint at most %.2f mm elsewhere" % [k, most[k][3], most[k][0] * 1000.0, most[k][2] * 1000.0, most[k][1] * 1000.0])
	for i: int in ref.spline.size():
		var c: Dictionary = ref.spline[i]; var a: RefCounted = Armature.from(c.bones); var r: Dictionary = c.rule.duplicate(); r.merge({"bone": "b3", "type": "spline_ik", "chain": 4, "path": path}); var got: Array[Transform3D] = Constraints.solve(a, posed(a, c.pose), [r]).frames()
		for k in 4: frame(c.kind, got[k], xf(c.want[k]), "%d bone %d" % [i, k])
	_moving(); _tracked(ref.tracks); print("[rig ik]      limits on every axis, one way: %d of 40 end more than 1 mm further than Blender's: %s" % [late.size(), ", ".join(late)]); holds("dead ends not more than they were", late.size() <= 1, str(late)); _hard(); _exact(); done("rig ik")

func posed(a: RefCounted, pose: Dictionary) -> RefCounted:
	var p := Pose.new(a)
	for b: String in pose: var q: Array = pose[b]; p.rot[a.at(b)] = Quaternion(q[1], q[2], q[3], q[0]).normalized()
	return p

func _case(c: Dictionary, n: int) -> void:
	var a: RefCounted = Armature.from(c.bones); var p := posed(a, c.pose); var r: Dictionary = c.rule.duplicate(); var last: String = c.bones[-1].name; r.merge({"bone": last, "type": "ik", "target": xf(c.goal), "use_rotation": c.kind == "turned goal"})
	if c.has("pole"): r.pole = Transform3D(Basis(), v3(c.pole))
	holds("sound", Constraints.check(a, [r]).is_empty(), str(Constraints.check(a, [r]))); var got: Array[Transform3D] = Constraints.solve(a, p, [r]).frames(); var tip: Vector3 = got[-1] * Vector3(0, a.length(last), 0)
	if not c.kind in NEAR:
		for k in got.size(): frame(c.kind, got[k], xf(c.want[k]), "%d bone %d %s" % [n, k, c.rule], POS, ANGLE)
		return
	var goal := xf(c.goal).origin; var more := tip.distance_to(goal) - v3(c.tip).distance_to(goal)
	if c.kind.begins_with("limits on all axes") and more > 1e-3:       # a dead end of the limits: counted, and the second way has to be as near as Blender's
		late.append("%d by %.1f mm" % [n, more * 1000.0]); r.again = true; got = Constraints.solve(a, p, [r]).frames(); tip = got[-1] * Vector3(0, a.length(last), 0); more = tip.distance_to(goal) - v3(c.tip).distance_to(goal)
	var m: Array = most.get_or_add(c.kind, [-INF, 0.0, 0.0, 0]); m[0] = maxf(m[0], more); m[2] = maxf(m[2], -more); m[3] += 1
	for k in got.size(): m[1] = maxf(m[1], got[k].origin.distance_to(xf(c.want[k]).origin))
	seen(c.kind, "p", maxf(0.0, more), 1e-3, "%d: the end is %.5f from the goal, Blender's %.5f" % [n, tip.distance_to(goal), v3(c.tip).distance_to(goal)])
	for k in got.size(): _kept(c.kind, a, got, k, "%d bone %d" % [n, k], p)

## Limits and locks are kept, and the bones hang together.
func _kept(group: String, a: RefCounted, f: Array[Transform3D], k: int, what: String, p: RefCounted) -> void:
	var up := f[k - 1] if k > 0 else Transform3D(); var home: Transform3D = up * a.rest_local(k); var j: Dictionary = Ik.JOINT.duplicate(); j.merge(a.bones[k].get("ik", {}), true); var v := Ik.angles(home.basis.orthonormalized().transposed() * f[k].basis.orthonormalized()); var was := Ik.angles(Basis(p.rot[k]))
	if j.stretch == 0.0: near(group, f[k].origin, home.origin, what + " hangs on", 1e-5)
	for c in 3:
		if j.lock[c]: value(group, v[c], was[c], 0.02, "%s locked %s" % [what, "xyz"[c]])
		if j.min[c] != null: value(group, maxf(0.0, maxf(j.min[c] - v[c], v[c] - j.max[c])), 0.0, 0.02, "%s limit %s" % [what, "xyz"[c]])

func leg(bend := 5.0) -> RefCounted:
	var a := Armature.new(); a.add("thigh", Vector3(0, 0.9, 0), Vector3(0, 0.48, 0.03)); a.add("shin", Vector3.ZERO, Vector3(0, 0.08, 0), 0.0, "thigh", true); a.add("foot", Vector3.ZERO, Vector3(0, 0.02, 0.14), 0.0, "shin", true)
	a.bone("shin").ik = {"lock": [false, true, true], "min": [-bend, null, null], "max": [150.0, null, null]}; return a

## A goal on a round way, 1 cm at a time: no joint goes further than 5 cm, with limits and without, with a pole and without.
func _moving() -> void:
	for kind: Array in [["free", {}], ["pole", {"pole": Transform3D(Basis(), Vector3(0.1, 0.5, 2.0)), "pole_angle": 90.0}], ["limits", {}], ["exact", {"exact": true}]]:
		var a := leg()
		if kind[0] != "limits": a.bone("shin").erase("ik")
		var before: Array[Transform3D] = []; var worst := 0.0; var time := Time.get_ticks_usec(); var all := 0
		for i in 400:
			var t := TAU * i / 200.0; var goal := Vector3(0.1 * sin(t * 0.5), 0.25 + 0.15 * sin(t), 0.3 * cos(t)); var r := {"bone": "shin", "type": "ik", "chain": 2, "target": Transform3D(Basis(), goal)}; r.merge(kind[1]); var f: Array[Transform3D] = Constraints.solve(a, Pose.new(a), [r]).frames(); all += 1
			if before: for k in 3: worst = maxf(worst, f[k].origin.distance_to(before[k].origin))
			if kind[0] != "limits": near("moving", f[2].origin, goal, "%s, step %d" % [kind[0], i], 1.5e-4)
			for k in 3: holds("moving", f[k].is_finite(), "%s, step %d" % [kind[0], i])
			before = f
		seen("moving", "p", worst, 0.05, "%s: a joint jumps" % kind[0]); print("[rig ik]      a goal moving 1 cm a step, %-6s: a joint moves at most %.1f mm a step, %.2f ms a solve" % [kind[0], worst * 1000.0, (Time.get_ticks_usec() - time) / 1000.0 / all])

## Limits on every axis and a goal that goes 1 cm a step: how often the end is on it and how far a joint goes in a step, beside Blender's own numbers.
## Between two dead ends of the limits a joint has to jump, Blender's too. MARKS is what was measured: [steps over 5 cm, of these with the end on the goal];
## Blender's is [1, 0]. They are no aim, only what must not get worse. "played" is what a move is shown with (Constraints.played).
const MARKS := {"alone": [6, 2], "played": [2, 0]}
func _tracked(tracks: Array) -> void:
	for how: String in ["Blender", "alone", "again", "played"]:
		var on := 0; var all := 0; var jumps := 0; var worst := 0.0; var miss := 0.0; var held := 0; var both := 0.0
		for n in tracks.size():
			var t: Dictionary = tracks[n]; var a: RefCounted = Armature.from(t.bones); var p := posed(a, t.pose); var before := []; var was := false; var known := []; var bone: String = t.bones[-1].name; var end := Vector3(0, a.length(bone), 0)
			var way := [{"bone": bone, "type": "ik", "target": func(f: float) -> Transform3D: return Transform3D(Basis(), v3(t.steps[int(f)][0])), "again": how == "again"}]
			for i in t.steps.size():
				var s: Array = t.steps[i]; var goal := v3(s[0]); var now := s.slice(1).map(func(v: Array) -> Vector3: return v3(v))
				if how != "Blender":
					var got: RefCounted = Constraints.played(a, func(_f: float) -> RefCounted: return p, way, i, 0, known) if how == "played" else Constraints.solve(a, p, way, i)
					var f: Array[Transform3D] = got.frames(); now = [f[0].origin, f[1].origin, f[2].origin, f[2] * end]
					if how == "played" and i == 37: holds("a frame alone as in a row", var_to_bytes(Constraints.played(a, func(_f: float) -> RefCounted: return p, way, i, 0, []).rot) == var_to_bytes(got.rot), "chain %d" % n)
					if how == "played": for k in 3: _kept("played, limits", a, f, k, "%d step %d bone %d" % [n, i, k], p)
				var there: bool = now[3].distance_to(goal) < 1e-3; miss += now[3].distance_to(goal); all += 1; on += int(there); var far := 0.0
				if before: for j in 4: far = maxf(far, now[j].distance_to(before[j]))
				worst = maxf(worst, far); jumps += int(far > 0.05)
				if there and was: both = maxf(both, far); held += int(far > 0.05)
				before = now; was = there
		print("[rig ik]      limits on every axis, 1 cm a step, %-7s: on the goal %3d of %d, off it %5.1f mm in the mean; a joint goes more than 50 mm in a step %2d times, at most %.1f mm; of these on the goal %d, at most %.1f mm" % [how, on, all, miss / all * 1000.0, jumps, worst * 1000.0, held, both * 1000.0])
		if MARKS.has(how): holds("jumps not more than they were", jumps <= MARKS[how][0] and held <= MARKS[how][1], "%s: %d, on the goal %d" % [how, jumps, held])

## Goals nothing can reach, on the root, on the line of the pole, a straight chain, bones turned right round: finite, whole bones, the end as near as it can be.
func _hard() -> void:
	for exact in [false, true]:
		for goal: Vector3 in [Vector3(0, 3, 0), Vector3(0, -3, 0), Vector3(5, 0.9, 0), Vector3(0, 0.9, 0), Vector3(0, 0.9, 1e-7), Vector3(0, 0.08, 0), Vector3(0, 0.5, 0), Vector3(0, 0.89, 0)]:
			for pole: Variant in [null, Vector3(0, -2, 0), Vector3(0, 0.9, 0), Vector3(0, 0.5, 3)]:
				var a := leg(); a.bone("shin").erase("ik"); var r := {"bone": "shin", "type": "ik", "chain": 2, "target": goal, "exact": exact}
				if pole != null: r.pole = pole
				var f: Array[Transform3D] = Constraints.solve(a, Pose.new(a), [r]).frames(); var tag := "goal %s pole %s exact %s" % [goal, pole, exact]; var hip := Vector3(0, 0.9, 0); var la: float = a.length("thigh"); var lb: float = a.length("shin"); var d := goal.distance_to(hip); var best := maxf(0.0, maxf(d - la - lb, absf(la - lb) - d))
				for k in 3: holds("hard", f[k].is_finite() and absf(f[k].basis.determinant() - 1.0) < 1e-3, tag)
				near("hard", f[1].origin, f[0] * Vector3(0, la, 0), tag, 1e-5); near("hard", f[2].origin, f[1] * Vector3(0, lb, 0), tag, 1e-5)
				if d > 1e-3: seen("hard", "p", f[2].origin.distance_to(goal) - best, 2e-4 if not exact else 1e-5, tag + ": the end")

## Two bones by the law of cosines: on the goal, and where the steps lead with a pole.
func _exact() -> void:
	seed(4)
	for i in 50:
		var a := leg(); a.bone("shin").erase("ik"); var p := Pose.new(a); p.rot[0] = Quaternion.from_euler(Vector3(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5), randf_range(-0.5, 0.5))); p.rot[1] = Quaternion(Vector3.RIGHT, randf_range(0.1, 0.6)); var goal := Vector3(0, 0.9, 0) + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized() * randf_range(0.1, 0.8)
		var r := {"bone": "shin", "type": "ik", "chain": 2, "target": goal, "pole": Vector3(randf_range(-1, 1), randf_range(0, 1), 2.0), "pole_angle": 90.0}; var s: Array[Transform3D] = Constraints.solve(a, p, [r]).frames(); r.exact = true; var e: Array[Transform3D] = Constraints.solve(a, p, [r]).frames()
		near("exact", e[2].origin, goal, "goal %d" % i, 2e-6); near("exact", e[1].origin, s[1].origin, "knee %d" % i, 2e-4)
		# a goal only a hair away: the end follows it, however little that is
		var hair: Vector3 = Vector3(0, 0.9, 0) + (e[2].origin - Vector3(0, 0.9, 0)).rotated(Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized(), deg_to_rad(randf_range(0.01, 0.3))); var q := Pose.from_frames(a, e); near("exact", Constraints.solve(a, q, [{"bone": "shin", "type": "ik", "chain": 2, "target": hair, "exact": true}]).frames()[2].origin, hair, "a hair away, %d" % i, 2e-6)
