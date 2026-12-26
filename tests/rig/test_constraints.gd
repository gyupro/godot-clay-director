extends "res://tests/rig/lib.gd"
## Every bone constraint against Blender's on 20 seeded poses, whole and at 0.37, and four in a row; then what Blender does not say: cycles, bad input,
## curves as numbers, the inverse of a child.   License: AGPL-3.0-or-later (godot_clay).

const Armature := preload("res://addons/godot_clay/rig/armature.gd")
const Constraints := preload("res://addons/godot_clay/rig/constraints.gd")
const FCurve := preload("res://addons/godot_clay/rig/fcurve.gd")
const Pose := preload("res://addons/godot_clay/rig/pose.gd")
const RigMesh := preload("res://addons/godot_clay/rig/mesh.gd")
## Near, not equal: [m, degrees, share of a length] on frames whose axes are not square to each other (", uneven": sizes that differ per axis above a turned bone).
## These kinds make a turn of such a frame, and Blender's own way to one is not in its manual; what they make of square frames is equal.
const NEAR := {"copy_rotation": [0.025, 4.0, 0.01], "copy_transforms": [0.25, 20.0, 0.12], "limit_rotation": [0.13, 7.0, 0.05], "locked_track": [0.12, 17.0, 1e-4], "stretch_to": [0.18, 20.0, 0.05], "child_of": [0.14, 6.0, 1e-4],
	"transformation": [0.16, 12.0, 0.05], "pivot": [0.3, 0.01, 1e-4], "shrinkwrap, other": [0.025, 0.01, 1e-4], "shrinkwrap, by the normal": [0.16, 16.0, 1e-4], "action": [0.13, 12.0, 0.2], "four in a row": [0.2, 20.0, 0.06]}

var arm: RefCounted
var path := PackedVector3Array()
var ball: RefCounted
var act := {"bones": {"b": {"loc": [], "quat": [], "size": []}}}

func _initialize() -> void:
	var ref: Dictionary = load_json(arg("ref")); arm = Armature.from(ref.bones); arm.object = xf(ref.object)
	for b: Dictionary in ref.bones: frame("rest", arm.rest_at(arm.at(b.name)), xf(b.rest), b.name)
	for p: Array in ref.path: path.append(v3(p))
	var v := PackedVector3Array(); for p: Array in ref.ball.verts: v.append(v3(p))
	var t := PackedInt32Array(); for f: Array in ref.ball.tris: t.append_array([f[0], f[2], f[1]])
	ball = RigMesh.of(v, t)
	for ch: Array in [["loc", 0, 3], ["quat", 1, 4], ["size", 2, 3]]:
		for k: int in ch[2]:
			var keys := []; for f: String in ref.action: keys.append({"frame": f.to_float(), "value": ref.action[f][ch[1]][k]})
			act.bones.b[ch[0]].append(FCurve.from(keys))
	for i: int in ref.cases.size(): _case(ref.cases[i], i)
	_own(); print("[rig constraints]      said to be only near (slanted frames): %d solves" % warned); holds("says when slanted", warned > 0, "never"); done("rig constraints")

func rule(o: Dictionary, c: Dictionary, share: float) -> Dictionary:
	var r := o.duplicate(true); r.bone = "b"; r.influence = share; r.space = xf(c.space)
	if r.get("target") == "spot": r.target = xf(c.spot); r.erase("head_tail")
	for k in ["above", "offset"]: if r.get(k) is Array: r[k] = v3(r[k])
	if r.has("inverse"): r.inverse = xf(r.inverse)
	match r.type:
		"clamp_to", "follow_path": r.path = path
		"shrinkwrap": r.mesh = ball
		"action": r.action = act
	return r

var warned := 0
func _case(c: Dictionary, n: int) -> void:
	var p := Pose.new(arm)
	for b: String in c.pose: var i: int = arm.at(b); var q: Array = c.pose[b]; p.loc[i] = v3(q); p.rot[i] = Quaternion(q[4], q[5], q[6], q[3]).normalized(); p.size[i] = v3(q.slice(7))
	for share: String in c.want:
		var rules := []; for o: Dictionary in c.rules: rules.append(rule(o, c, share.to_float()))
		holds("sound", Constraints.check(arm, rules).is_empty(), str(Constraints.check(arm, rules)))
		Constraints.slanted_seen.clear(); var got: Array[Transform3D] = Constraints.solve(arm, p, rules, 0.0).frames(); var kind: String = c.kind; var said: Dictionary = Constraints.slanted_seen.duplicate()
		if rules.size() > 1 and not kind.ends_with("uneven") and _slants(p, rules): kind += ", uneven"
		if not kind.ends_with("uneven"): holds("silent when square", said.is_empty(), "%d %s: %s" % [n, kind, said])
		elif said: warned += 1
		elif NEAR.has(kind.trim_suffix(", uneven")) and maxf(got[arm.at("b")].origin.distance_to(xf(c.want[share][0]).origin), 0.0) > POS: holds("says when slanted", false, "%d %s" % [n, kind])
		var loose: Array = NEAR.get(kind.trim_suffix(", uneven"), [POS, ANGLE, SIZE]) if kind.ends_with("uneven") else [POS, ANGLE, SIZE]
		if c.kind.begins_with("shrinkwrap, by") and _on_edge(c): continue
		for k in 2: frame(kind, got[arm.at(["b", "c"][k])], xf(c.want[share][k]), "%d at %s %s: bone %s" % [n, share, JSON.stringify(c.rules), ["b", "c"][k]], loose[0], loose[1], loose[2])

## Does one of the rules but the last leave the bone with axes that are not square?
func _slants(p: RefCounted, rules: Array) -> bool:
	for k in range(1, rules.size()):
		var b: Basis = Constraints.solve(arm, p, rules.slice(0, k), 0.0).frames()[arm.at("b")].basis; var x := b.x.normalized(); var y := b.y.normalized(); var z := b.z.normalized()
		if maxf(absf(x.dot(y)), maxf(absf(y.dot(z)), absf(z.dot(x)))) > 1e-4: return true
	return false

## Nearest to an edge the normal is one or the other triangle's: Blender's choice is as good as ours.
func _on_edge(c: Dictionary) -> bool:
	var p := Pose.new(arm); for b: String in c.pose: var i: int = arm.at(b); var q: Array = c.pose[b]; p.loc[i] = v3(q); p.rot[i] = Quaternion(q[4], q[5], q[6], q[3]).normalized(); p.size[i] = v3(q.slice(7))
	var o := Constraints.made(rule(c.rules[0], c, 1.0)); var hit: Array = Constraints._nearest(o, arm.object * p.frames()[arm.at("b")].origin); var on := 0
	for t in range(0, ball.tris.size(), 3): if Constraints.on_triangle(hit[0], ball.verts[ball.tris[t]], ball.verts[ball.tris[t + 1]], ball.verts[ball.tris[t + 2]]).distance_to(hit[0]) < 2e-6: on += 1
	return on > 1

func _own() -> void:
	var p := Pose.new(arm); p.loc[arm.at("root")] = Vector3(0.1, 0.2, 0.3); p.rot[arm.at("root")] = Quaternion(Vector3(1, 2, 3).normalized(), 0.7); p.rot[arm.at("t")] = Quaternion(Vector3.UP, 0.4)
	# a target under the bone itself: said, and no endless round
	var round_ := [{"bone": "b", "type": "copy_location", "target": "c"}, {"bone": "k", "type": "copy_location", "target": "b"}]; holds("own", "hangs on it" in str(Constraints.check(arm, round_)) and Constraints.solve(arm, p, round_).frames().size() == 5, "cycle")
	var two := [{"bone": "b", "type": "copy_rotation", "target": "t"}, {"bone": "t", "type": "copy_rotation", "target": "b"}]; holds("own", Constraints.solve(arm, p, two).frames() == Constraints.solve(arm, p, two).frames(), "each other's target")
	# a child stays where it is when its inverse is taken there
	var c := {"bone": "b", "type": "child_of", "target": "t"}; c.inverse = Constraints.inverse_of(arm, p, c); var a: Array[Transform3D] = Constraints.solve(arm, p, [c]).frames(); var was := p.frames()
	for i in 5: frame("own", a[i], was[i], "child of, bone %d" % i, 2e-6, 0.01)
	# a number that is a curve, a target that moves
	var f := FCurve.from([{"frame": 0, "value": 0.0}, {"frame": 10, "value": 1.0}])
	var goal := func(at: float) -> Transform3D: return Transform3D(Basis(), Vector3(at, 0, 0))
	var go := [{"bone": "k", "type": "copy_location", "target": goal, "influence": f}]
	near("own", arm.object * Constraints.solve(arm, p, go, 10).frames()[arm.at("k")].origin, Vector3(10, 0, 0), "at 10", 1e-5); frame("own", Constraints.solve(arm, p, go, 0).frames()[arm.at("k")], was[arm.at("k")], "at 0", 1e-6)
	var bad := Constraints.check(arm, [{"bone": "zz", "type": "floor"}, {"bone": "b", "type": "wobble"}, {"bone": "b", "type": "copy_rotation", "target": "t", "mix": "stir", "sped": 1}]); holds("own", bad.size() == 5, str(bad))
