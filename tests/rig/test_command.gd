extends "res://tests/rig/lib.gd"
## A character's sheet: what is refused and why, both sides, the demo's own sheet with its numbers (feet, goals, limits, elbows and knees), and the same
## twice.   License: AGPL-3.0-or-later (godot_clay).

const Bind := preload("res://addons/godot_clay/rig/bind.gd")
const Constraints := preload("res://addons/godot_clay/rig/constraints.gd")
const Export := preload("res://addons/godot_clay/rig/export.gd")
const Import := preload("res://addons/godot_clay/rig/import.gd")
const Measure := preload("res://addons/godot_clay/rig/measure.gd")
const RigMesh := preload("res://addons/godot_clay/rig/mesh.gd")
const Sheet := preload("res://addons/godot_clay/rig/sheet.gd")

func _initialize() -> void: _refused(); _small(); _demo(); _hold(); done("rig command")

func _refused() -> void:
	var bone := {"name": "a", "head": [0, 0, 0], "tail": [0, 1, 0]}
	for bad: Array in [["nowhere.json", "there is no"], [{"bones": [{"name": "a", "head": [0, 0]}]}, "head and tail"], [{"bones": [bone], "limits": {"z": {}}}, "no bone"], [{"bones": [bone], "skin": {"sizes": {"q": [1, 1]}}}, "none of its bones"],
		[{"bones": [bone], "rules": [{"bone": "a", "type": "wobble"}]}, "no such constraint"], [{"bones": [bone], "moves": {"m": {"keys": {"b": []}}}}, "no bone"], [{"bones": [bone], "mesh": "none.glb"}, "no mesh"], [{"from": "none.glb"}, "there is no"], [7, "an object"]]:
		var c := Sheet.read(bad[0]); holds("refused", c.bad.size() > 0 and bad[1] in str(c.bad), "%s: %s" % [bad[0], c.bad])
	holds("refused", "not known" in str(Sheet.read({"bones": [bone], "bonez": 1}).notes), "a word that is not known")

func _small() -> void:
	var c := Sheet.read({"bones": [{"name": "hip", "head": [0, 1, 0], "tail": [0, 1.2, 0]}, {"name": "leg.L", "head": [0.1, 1, 0], "tail": [0.1, 0.5, 0.02], "parent": "hip"}], "symmetrize": true, "limits": {"leg": {"min": [-10, -20, -30], "max": [40, 50, 60]}}, "skin": {"sizes": {"hip": [0.1, 0.1], "leg": [0.08, 0.05]}},
		"moves": {"m": {"keys": {"leg.L": [{"f": 1, "turn": [0, 0, 0]}, {"f": 11, "turn": [-90, 0, 0]}], "hip": [{"f": 1, "at": [0, 1, 0]}, {"f": 11, "at": [0, 1.3, 0.5], "turn": [0, 90, 0]}]}}}})
	holds("small", c.bad.is_empty(), str(c.bad)); var r: Dictionary = c.armature.bone("leg.R").ik; holds("small", range(3).all(func(k: int) -> bool: return r.min[k] == [-10, -50, -60][k] and r.max[k] == [40, 20, 30][k]), "limits of the right: %s" % r)
	var f: Array[Transform3D] = Sheet.pose_at(c, "m", 11).frames(); near("small", f[0].origin, Vector3(0, 1.3, 0.5), "at", 1e-6); near("small", f[0].basis.y, Vector3.UP, "the hip stays upright", 1e-6)
	near("small", f[c.armature.at("leg.L")].basis.y, Vector3(0.9992, 0.03997, 0), "forward is +X after a quarter turn to the left", 1e-4)       # -90 about x: from down to the front
	var m: RefCounted = c.parts[0].weights.mesh; var v := 0.0; var edges := {}
	for t in range(0, m.tris.size(), 3):
		v += m.verts[m.tris[t]].cross(m.verts[m.tris[t + 1]]).dot(m.verts[m.tris[t + 2]]) / -6.0
		for k in 3: var a: int = m.tris[t + k]; var b: int = m.tris[t + (k + 1) % 3]; edges[Vector2i(a, b)] = edges.get(Vector2i(a, b), 0) + 1
	holds("small", v > 0.0, "the skin's faces look outward (%.4f m3)" % v); holds("small", edges.keys().all(func(e: Vector2i) -> bool: return edges.has(Vector2i(e.y, e.x))), "the skin is closed")

## A hand on a post: it stays where it is until it is let go, and the change from the goal to the bones' own turns moves nothing.
func _hold() -> void:
	var c := Sheet.read("res://demo/rig_hold.json"); holds("hold", c.bad.is_empty(), str(c.bad)); var a: RefCounted = c.armature; var n := Measure.move(c, "all"); print("[rig command] the hand that holds on: %s" % JSON.stringify(n))
	var let: int = c.moves["all"].switches[0].f; var grip := Vector3.ZERO; var k: int = a.at("hand.R"); var far := 0.0; var on := 0.0; var after := 0.0; var last := Vector3.ZERO
	for f in range(1, int(c.moves["all"].to) + 1):
		var at: Vector3 = Sheet.pose_at(c, "all", f).frames()[k].origin
		if f == 1: grip = at
		elif f < let: far = maxf(far, at.distance_to(grip))
		elif f == let: on = at.distance_to(last)
		else: after = maxf(after, at.distance_to(last))
		last = at
	print("[rig command] while it holds the wrist moves %.3f mm; the frame it lets go %.3f mm; after that at most %.1f mm a frame" % [far * 1000.0, on * 1000.0, after * 1000.0])
	value("hold", far * 1000.0, 0.0, 1.0, "mm the wrist leaves its place while it holds"); value("hold", n.switches[0].jump_mm, 0.0, 0.1, "mm between the two ways at the switch"); value("hold", n.switches.size(), 1, 0, "switches"); holds("hold", after < 0.06 and after > 0.01, "the arm swings on")
	for b: String in n.limits: value("hold", n.limits[b].over, 0.0, 0.05, "%s: degrees past its limits" % b)
	# a chain that goes on from frame to frame (limits on every axis, no pole): let go and taken up again, it is where it was shown
	var held := {"min": [-50, -30, -50], "max": [50, 30, 50]}; var row := func(t: String, y: float, up: String) -> Dictionary: return {"name": t, "head": [0, y, 0], "tail": [0.02, y + 0.35, 0], "parent": up}
	var s := {"bones": [row.call("a", 0.0, ""), row.call("b", 0.35, "a"), row.call("c", 0.7, "b"), {"name": "goal", "head": [0.3, 0.8, 0.1], "tail": [0.3, 0.9, 0.1]}], "limits": {"b": held, "c": held}, "rules": [{"bone": "c", "type": "ik", "target": "goal"}],
		"moves": {"m": {"interpolation": "linear", "keys": {"goal": [{"f": 1, "at": [0.5, 0.7, 0.2]}, {"f": 40, "at": [-0.4, 0.8, 0.1]}, {"f": 60, "at": [-0.3, 0.5, 0.4]}], "a": [{"f": 1, "turn": [0, 0, 0]}], "b": [{"f": 1, "turn": [0, 0, 0]}], "c": [{"f": 1, "turn": [0, 0, 0]}]}, "switch": [{"bone": "c", "f": 31, "to": "fk"}, {"bone": "c", "f": 45, "to": "ik"}]}}}
	var g := Sheet.read(s); holds("hold", g.bad.is_empty() and Constraints.going_on(g.armature, g.rules).size() == 1, "a chain that goes on: %s" % [g.bad])
	var jumps: Array = Measure.move(g, "m").switches; print("[rig command] a chain that goes on, switched twice: ", jumps); for w: Dictionary in jumps: value("hold", w.jump_mm, 0.0, 0.1, "mm at the switch of a chain that goes on, to %s" % w.to)
	var alone := Sheet.read(s); holds("hold", var_to_bytes(Sheet.pose_at(alone, "m", 27).frames()) == var_to_bytes(Sheet.pose_at(g, "m", 27).frames()), "frame 27 alone as in a row")
	holds("hold", "needs the" in str(Sheet.read({"bones": [{"name": "a", "head": [0, 0, 0], "tail": [0, 1, 0]}], "moves": {"m": {"switch": [{"bone": "a", "f": 3, "to": "fk"}]}}}).bad), "a switch without a rule is refused")

func _demo() -> void:
	var time := Time.get_ticks_msec(); var c := Sheet.read("res://demo/rig_demo.json"); holds("demo", c.bad.is_empty(), str(c.bad)); print("[rig command] the demo's sheet: %d bones, %d places, read in %d ms; %s" % [c.armature.size(), c.parts[0].weights.mesh.verts.size(), Time.get_ticks_msec() - time, c.notes])
	time = Time.get_ticks_msec(); var n := Measure.move(c, "all"); print("[rig command] measured in %d ms: %s" % [Time.get_ticks_msec() - time, JSON.stringify(n)])
	for b: String in n.goals: value("demo", n.goals[b][0], 0.0, 1.0, "%s: mm from its goal" % b)
	for b: String in n.limits: value("demo", n.limits[b].over, 0.0, 0.05, "%s: degrees past its limits" % b)
	value("demo", n.floor.lowest_mm, 0.0, 8.0, "mm of the lowest place from the floor"); value("demo", n.floor.slide_mean_mm, 0.0, 1.0, "mm a frame the soles slide")
	for j: String in n.joints: holds("demo", n.joints[j].volume > 0.8, "%s keeps its volume: %s" % [j, n.joints[j]])
	_walk(c)
	var again := Sheet.read("res://demo/rig_demo.json")
	for f in [1, 50, 120, 200, 281]: holds("demo", var_to_bytes(Sheet.pose_at(c, "all", f).frames()) == var_to_bytes(Sheet.pose_at(again, "all", f).frames()), "the same twice, frame %d" % f)
	holds("demo", var_to_bytes(c.parts[0].weights.w) == var_to_bytes(again.parts[0].weights.w), "the same weights twice")

## A whole stride of the demo's walk (24 frames) as a person walks: the leg nearly straight when the heel comes down and when the body is over the foot, the
## heel up before the toes leave, the hips highest over the standing leg, chest and arms against the legs.
func _walk(c: Dictionary) -> void:
	var a: RefCounted = c.armature; var poses := {}; for f in range(47, 75): poses[f] = Sheet.pose_at(c, "all", f).frames()
	var of := func(f: int, b: String) -> Transform3D: return poses[f][a.at(b)]
	var knee := func(f: int, q: String) -> float: return rad_to_deg((of.call(f, "thigh." + q) as Transform3D).basis.y.angle_to((of.call(f, "shin." + q) as Transform3D).basis.y))
	var heel := func(f: int, q: String) -> float: return rad_to_deg(asin(a.rest("foot." + q).basis.y.y) - asin((of.call(f, "foot." + q) as Transform3D).basis.y.y))
	var hips := range(47, 71).map(func(f: int) -> float: return (of.call(f, "hips") as Transform3D).origin.y * 1000.0); var told := []
	for w: Array in [["L", "R", 47], ["R", "L", 59]]:
		var q: String = w[0]; var t: int = w[2]; var air: float = range(t - 12 if q == "R" else t + 15, (t if q == "R" else t + 24)).map(func(f: int) -> float: return knee.call(f, q)).max()
		var z := func(b: String) -> Vector3: return (of.call(t, b) as Transform3D).basis.z
		var turned := rad_to_deg(absf(Vector2(z.call("chest").x, z.call("chest").z).angle_to(Vector2(z.call("hips").x, z.call("hips").z))))
		told.append("%s: knee %.1f at the heel, %.1f over the foot, %.1f in the air, heel up %.1f, chest against hips %.1f" % [q, knee.call(t, q), knee.call(t + 6, q), air, heel.call(t + 14, q) if t + 14 < 75 else 0.0, turned])
		value("walk", knee.call(t, q), 6.5, 3.5, "degrees the knee is bent when the heel comes down, " + q); value("walk", knee.call(t + 6, q), 14.0, 4.0, "degrees with the body over the foot, " + q); value("walk", air, 57.5, 2.5, "degrees in the air, " + q)
		value("walk", heel.call(t + 14, q), 52.5, 7.5, "degrees the heel is up when the toes leave, " + q); value("walk", turned, 11.0, 4.0, "degrees the chest is turned against the hips")
		var hand := func(s: String) -> float: return (of.call(t, "hand." + s) as Transform3D).origin.z - (of.call(t, "upper_arm." + s) as Transform3D).origin.z
		holds("walk", hand.call(q) < -0.05 and hand.call(w[1]) > 0.05, "the arms go against the legs: %.2f %.2f" % [hand.call(q), hand.call(w[1])])
	value("walk", hips.max() - hips.min(), 40.0, 10.0, "mm the hips go up and down"); var top: int = hips.find(hips.max()) % 12; var foot: int = hips.find(hips.min()) % 12; told.append("hips %.1f mm, highest %d and lowest %d frames after the heel" % [hips.max() - hips.min(), top, foot])
	holds("walk", top in [5, 6, 7] and foot in [0, 1, 2], "highest over the standing leg, lowest just after the heel: %d %d" % [top, foot]); print("[rig command] the walk: ", "; ".join(told))
