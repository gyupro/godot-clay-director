extends RefCounted
## The two actors of CozyClay's films on the bones of a rig, made of our own shapes: "cube" (white boxes, slit eyes, dark blue soles, thin lines; its hands are the original's two, half open and closed round a thin thing)
## and "robot" (the grey jointed mannequin of the older films, mannequin.gd: broad flat planes with soft edges, darker balls in the joints, segmented fingers). What they wear are recipes of the engine's soft parts on a bone.
## License: AGPL-3.0-or-later (godot_clay).
##   var man := Figure.build("cube", {"wear": ["chef_hat", "apron"]}); add_child(man); var p := Player.new(); p.setup(take, man, {}); p.apply(48)
##   var child := Figure.build("cube", {"size": 0.6, "head": 1.3})
## Kinds: cube, robot, any look of motion3/figure/looks.gd (man woman block capsule stick), and "x-bot" / "y-bot", the real files, when COZYCLAY names an installed CozyClay (else robot).
## o: name, size (the body's, 1 = 1.75 m; motions are compiled at the same size), head (1; a child 1.3), colour, joints (the robot's balls), paint {part of a joint's name: colour} (UpLeg, Leg, Foot, Spine2, Arm, Hand, Head ..),
## ink (false: no lines), eyes (false: none), hands of the cube "stiff" (the original's: open, and a fist round what is thin) | "mitten" (follows the take, four fingers as one) | "fingers" (follows the take, each its own), wear [name | recipe].
const RigModel := preload("res://addons/godot_clay/motion3/rig_model.gd")
const Looks := preload("res://addons/godot_clay/motion3/figure/looks.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")
const Recipe := preload("res://addons/godot_clay/stage/recipe.gd")
const SculptNode := preload("res://addons/godot_clay/stage/build/sculpt_node.gd")
const Player := preload("res://addons/godot_clay/motion3/player.gd")
const Mannequin := preload("res://demo/cozy/kit/mannequin.gd")
const RIG := "x-bot-tpose"
const WARES := ["chef_hat", "apron", "sunglasses", "helmet", "cap", "backpack", "scarf"]

static func build(kind := "cube", o := {}) -> Node3D:
	if kind in ["x-bot", "y-bot"]: var real := _real(kind, o); if real != null: return real
	var size: float = o.get("size", 1.0); var robot := kind in ["robot", "x-bot", "y-bot"]; var sk: Sk = Rigs.skeleton_at(RIG, size); var k := sk.rig_scale("hips"); var parts := []
	if robot: parts = Mannequin.parts(sk, k)
	else: parts = RigModel.parts_on(sk, kind if kind in Looks.NAMES else "cube", k)
	if kind == "cube":          # a box is one piece on its own joint, as the original hangs it: cut between two bones it would tear open where they bend
		for p: Dictionary in parts:
			if p.list.size() < 2: continue
			var one: int = sk.at(p.joint); p.list = p.list.filter(func(l: Dictionary) -> bool: return l.bone == one); p.bones = p.bones.duplicate(); p.bones.fill(one)
	var look: String = "man" if robot else kind; var colours := Looks.colours(look, Color(Looks.TINT), null)
	if robot: colours = {"body": Color("#c9cacb"), "dark": Color("#8f9092"), "ink": Color("#2a2b2e"), "roughness": 0.55}
	if o.get("colour") is String: colours.body = Color(o.colour); if robot: colours.dark = colours.body.darkened(0.32)
	if o.get("joints") is String: colours.dark = Color(o.joints)
	if o.get("ink_colour") is String: colours.ink = Color(o.ink_colour)
	var own := {}; for w: Variant in o.get("wear", []): if w is Dictionary and w.has("parts"): own[sk.at(w.get("bone", "Head"))] = true
	if robot and ["Head", "Spine2", "Spine", "Hips"].all(func(b: String) -> bool: return own.has(sk.at(b))): parts = parts.filter(func(p: Dictionary) -> bool: return p.tone != "body" or not own.has(p.list[0].bone))          # a whole suit of plates takes the place of the body's own
	if float(o.get("head", 1.0)) != 1.0: _grow_head(parts, o.head)
	if o.get("eyes", true) == false or "sunglasses" in o.get("wear", []): parts = parts.filter(func(p: Dictionary) -> bool: return p.tone != "eye")
	var hands: String = o.get("hands", "stiff")
	if kind == "cube" and hands != "stiff": parts = parts.filter(func(p: Dictionary) -> bool: return p.hand.is_empty()) + _hands(sk, k, hands == "fingers")
	for joint: String in o.get("paint", {}): var c := Color(o.paint[joint]); for p: Dictionary in parts: if p.tone == "body" and (p.joint == joint or p.joint.trim_prefix("Left").trim_prefix("Right") == joint): p.geo.col = PackedColorArray(); p.geo.col.resize(p.geo.pos.size()); p.geo.col.fill(c)
	for p: Dictionary in parts: if p.ink.size(): p.ink = _lifted(p.ink, 0.0016 * k)
	var root := Node3D.new(); root.name = str(o.get("name", "Figure")).validate_node_name(); var bones := RigModel.skeleton_node(sk); root.add_child(bones); var skin := bones.create_skin_from_rest_transforms()
	var groups := {"Figure_Surface": parts.filter(func(p: Dictionary) -> bool: return p.hand.is_empty() and p.tone == "body"), "Figure_Joints": parts.filter(func(p: Dictionary) -> bool: return p.tone != "body")}
	for side: String in ["Left", "Right"]: for shape: String in ["Open", "Fist"]: groups["Figure_%s%s" % [side, shape]] = parts.filter(func(p: Dictionary) -> bool: return p.hand == [side, shape.to_lower()])
	for n: String in groups:
		if groups[n].is_empty(): continue
		RigModel._hang(bones, skin, n, RigModel._array_mesh(groups[n], colours), not n.ends_with("Fist")); var ink: ArrayMesh = RigModel._ink_mesh(groups[n], colours.get("ink", Color.BLACK)) if o.get("ink", not robot) else null
		if ink != null: RigModel._hang(bones, skin, n.replace("Figure_", "Ink_"), ink, not n.ends_with("Fist")).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.set_meta("clay_rig", sk.model); root.set_meta("clay_look_skip", true); root.set_meta("cozy_boxes", Mannequin.boxes(k) if robot else _boxes(parts)); root.set_meta("cozy_scale", k)
	for w: Variant in o.get("wear", []): put_on(root, w)
	return root
static func _real(kind: String, o: Dictionary) -> Node3D:
	if OS.get_environment("COZYCLAY") == "": return null
	return load("res://addons/godot_clay/motion3/figure.gd").build({"model": kind + "-tpose", "size": o.get("size", 1.0)})
## The box of each joint's parts at the bind, in metres: where things to wear find their place.
static func _boxes(parts: Array) -> Dictionary:
	var out := {}
	for p: Dictionary in parts:
		if p.tone != "body" and p.tone != "dark" or p.geo.pos.is_empty(): continue
		var b := AABB(p.geo.pos[0], Vector3.ZERO)
		for v: Vector3 in p.geo.pos: b = b.expand(v)
		out[p.joint] = b.merge(out[p.joint]) if out.has(p.joint) else b
	return out
static func _grow_head(parts: Array, by: float) -> void:
	var head := parts.filter(func(p: Dictionary) -> bool: return p.joint == "Head"); var b: AABB = _boxes(head).Head; var foot := Vector3(b.get_center().x, b.position.y, b.get_center().z); var t := Transform3D(Basis.from_scale(Vector3.ONE * by), foot - foot * by)
	for p: Dictionary in head: Looks._moved(p.geo, t); for i in p.ink.size(): p.ink[i] = t * p.ink[i]

## Lines a hair outside the edges they draw: on them they flicker in and out of the surface.
static func _lifted(ink: PackedVector3Array, by: float) -> PackedVector3Array:
	var mid := Vector3.ZERO; var out := PackedVector3Array()
	for p in ink: mid += p / ink.size()
	for p in ink: var d := p - mid; out.append(p + Vector3(signf(d.x), signf(d.y), signf(d.z)) * by * 0.7)
	return out

# ------------------------------------------------------------------ parts
## A part that rides one bone.
static func _part(sk: Sk, bone: String, joint: String, geo: G.Geo, tone := "body", lines := true) -> Dictionary:
	var b := sk.at(bone); var bones := PackedInt32Array(); bones.resize(geo.pos.size() / 3); bones.fill(b); return {"geo": geo, "bones": bones, "tone": tone, "hand": [], "joint": joint, "ink": Looks.edges(geo) if lines else PackedVector3Array(), "list": [{"bone": b}], "edge": 1.0, "double": false}
## Box hands whose fingers have bones: a palm, two blocks for the four fingers (or for each of them), two for the thumb.
static func _hands(sk: Sk, k: float, each: bool) -> Array:
	var out := []
	for side: String in ["Left", "Right"]:
		var at := func(n: String) -> Vector3: return sk.rest_world_pos[sk.at(side + "Hand" + n)]
		var x := Vector3.RIGHT if side == "Left" else Vector3.LEFT; var wrist: Vector3 = at.call(""); var knuckle: Vector3 = at.call("Middle1"); var mid := (at.call("Index1") + at.call("Pinky1") as Vector3) / 2.0; mid.x = knuckle.x; mid.y = wrist.y; var from := Vector3(wrist.x, wrist.y, lerpf(wrist.z, mid.z, 0.4)) + x * 0.012 * k
		out.append(_part(sk, side + "Hand", side + "Hand", Looks._slab(from, mid - x * 0.004 * k, Vector2(0.034, 0.064) * k, Vector2(0.036, 0.086) * k, Vector3.UP)))
		var rows: Array = [["Middle", mid.z, 0.08]]
		if each: rows = ["Index", "Middle", "Ring", "Pinky"].map(func(f: String) -> Array: return [f, at.call(f + "1").z, 0.0185])
		for r: Array in rows:
			var a: Vector3 = at.call(r[0] + "1"); var b: Vector3 = at.call(r[0] + "2"); var c: Vector3 = at.call(r[0] + "4"); var w: float = r[2]
			a = Vector3(a.x, wrist.y, r[1]); b = Vector3(b.x, wrist.y, r[1]); c = Vector3(c.x, wrist.y, r[1]); out.append(_part(sk, side + "Hand" + r[0] + "1", side + "Hand", Looks._slab(a - x * 0.004 * k, b, Vector2(0.03, w) * k, Vector2(0.027, w * 0.98) * k, Vector3.UP))); out.append(_part(sk, side + "Hand" + r[0] + "2", side + "Hand", Looks._slab(b - x * 0.003 * k, c, Vector2(0.026, w * 0.97) * k, Vector2(0.021, w * 0.9) * k, Vector3.UP)))
		var t1: Vector3 = at.call("Thumb1"); var t2: Vector3 = at.call("Thumb2"); var s := 0.025 * k; var lie := ((t2 - t1).normalized() + x * 0.9).normalized(); t2 = t1 + lie * 0.034 * k; var t4 := t2 + (lie + x * 0.5).normalized() * 0.03 * k          # close to the palm, shorter than the rig's
		out.append(_part(sk, side + "HandThumb1", side + "Hand", Looks._slab(t1, t2, Vector2(s, s), Vector2(s, s), Vector3.UP))); out.append(_part(sk, side + "HandThumb2", side + "Hand", Looks._slab(t2, t4, Vector2(s, s) * 0.96, Vector2(s, s) * 0.8, Vector3.UP)))
	return out

# ------------------------------------------------------------------ to wear
## Puts something on a figure: a name of WARES, {"what": name, "color": .., "trim": ..}, or a recipe of its own: {"bone": "Head", "parts": [..], "at": [x, y, z]}: the parts' positions are metres from
## the middle of that joint's box (Head Neck Spine2 Spine Hips LeftArm ..) at the bind, the figure in its T-pose looking along +Z, plus `at`. On a figure of another size it shrinks with it.
static func put_on(figure: Node3D, what: Variant) -> void:
	var w: Dictionary = what if what is Dictionary else {"what": what}; var boxes: Dictionary = figure.get_meta("cozy_boxes", {}); var k: float = figure.get_meta("cozy_scale", 1.0)
	if boxes.is_empty(): return
	if w.has("parts"): _hang_on(figure, w.get("bone", "Head"), (boxes.get(w.get("bone", "Head"), AABB()) as AABB).get_center() + _v(w.get("at", [0, 0, 0])) * k, w.parts, k); return
	var h: AABB = boxes.Head; var s := h.size; var c := h.get_center(); var P := func(id: String, shape: String, size: Array, at: Array, color: Variant, more := {}) -> Dictionary: return {"id": id, "shape": shape, "size": size, "position": at, "color": str(color)}.merged(more, true)
	match str(w.what):
		"chef_hat":          # a band down to the eyes and one soft puff on it
			var white: String = w.get("color", "#f1efe9"); _hang_on(figure, "Head", Vector3(c.x, h.end.y, c.z), [P.call("band", "box", [s.x * 1.07, s.y * 0.5, s.z * 1.07], [0, -s.y * 0.17, 0], white, {"roundness": 0.05}), P.call("puff", "box", [s.x * 1.42, s.y * 1.08, s.z * 1.42], [0, s.y * 0.6, 0], white, {"roundness": 0.42})], 1.0)
		"cap": var red: String = w.get("color", "#b8322a"); _hang_on(figure, "Head", Vector3(c.x, h.end.y, c.z), [P.call("crown", "box", [s.x * 1.1, s.y * 0.4, s.z * 1.1], [0, 0, 0], red, {"roundness": 0.5}), P.call("peak", "box", [s.x * 0.95, s.y * 0.06, s.z * 0.5], [0, -s.y * 0.13, s.z * 0.72], w.get("trim", red), {"roundness": 0.4})], 1.0)
		"sunglasses":
			var black: String = w.get("color", "#0b0b0d"); var z := s.z / 2; _hang_on(figure, "Head", c, [P.call("l", "box", [s.x * 0.4, s.y * 0.26, 0.018], [s.x * 0.25, s.y * 0.04, z + 0.01], black, {"roundness": 0.15}), P.call("r", "box", [s.x * 0.4, s.y * 0.26, 0.018], [-s.x * 0.25, s.y * 0.04, z + 0.01], black, {"roundness": 0.15}), P.call("bridge", "box", [s.x * 0.2, s.y * 0.05, 0.014], [0, s.y * 0.1, z + 0.01], black, {"roundness": 0}), P.call("sides", "box", [0.01, s.y * 0.06, s.z * 0.8], [s.x / 2 + 0.005, s.y * 0.1, s.z * 0.11], black, {"roundness": 0, "mirror": true})], 1.0)
		"helmet":
			var red: String = w.get("color", "#b3201c"); var dark: String = w.get("trim", "#101114"); _hang_on(figure, "Head", c, [P.call("shell", "box", [s.x * 1.3, s.y * 1.3, s.z * 1.34], [0, s.y * 0.06, -s.z * 0.03], red, {"roundness": 0.62}), P.call("visor", "box", [s.x * 1.16, s.y * 0.46, s.z * 0.5], [0, s.y * 0.08, s.z * 0.5], w.get("visor", "#15181d"), {"roundness": 0.5, "finish": "gloss"}), P.call("chin", "box", [s.x * 1.0, s.y * 0.36, s.z * 0.5], [0, -s.y * 0.4, s.z * 0.46], dark, {"roundness": 0.5}), P.call("stripe", "box", [s.x * 0.24, s.y * 1.32, s.z * 1.36], [0, s.y * 0.07, -s.z * 0.04], dark, {"roundness": 0.62}), P.call("hinge", "cylinder", [s.y * 0.2, 0.02, s.y * 0.2], [s.x * 0.66, s.y * 0.08, s.z * 0.16], dark, {"rotation": [0, 0, 90], "mirror": true})], 1.0)
		"scarf": var red: String = w.get("color", "#b8322a"); var n: AABB = boxes.Neck; _hang_on(figure, "Neck", n.get_center(), [P.call("round", "torus", [n.size.x * 2.1, n.size.z * 2.1, 0.06 * k], [0, 0, 0.01 * k], red, {"rotation": [90, 0, 0]}), P.call("end", "box", [0.07 * k, 0.24 * k, 0.025 * k], [0.05 * k, -0.13 * k, n.size.z * 0.95 + 0.03 * k], red, {"rotation": [-4, 0, 6], "roundness": 0.3})], 1.0)
		"backpack": var red: String = w.get("color", "#3f6fa8"); var b: AABB = boxes.Spine2; _hang_on(figure, "Spine2", Vector3(b.get_center().x, b.get_center().y - 0.05 * k, b.position.z - 0.07 * k), [P.call("bag", "box", [b.size.x * 0.86, 0.34 * k, 0.14 * k], [0, 0, 0], red, {"roundness": 0.35}), P.call("pocket", "box", [b.size.x * 0.6, 0.14 * k, 0.05 * k], [0, -0.07 * k, -0.08 * k], red, {"roundness": 0.4}), P.call("strap", "box", [0.035 * k, 0.24 * k, b.size.z + 0.02 * k], [b.size.x * 0.3, 0.06 * k, b.size.z / 2 + 0.075 * k], w.get("trim", "#24384f"), {"roundness": 0.1, "mirror": true})], 1.0)
		"apron":          # a stiff front on the chest with its neck band, and a skirt to the knees that hangs from the hips in one piece
			var cloth: String = w.get("color", "#eeebe4"); var pocket: String = w.get("trim", "#d9cfc6"); var b: AABB = boxes.Spine2; var p: AABB = boxes.Hips; var top := p.end.y - 0.04 * k; var bib := b.end.y - 0.02 * k - top; var mid := p.get_center()
			_hang_on(figure, "Spine2", Vector3(b.get_center().x, top + bib / 2, b.end.z + 0.016 * k), [P.call("bib", "box", [b.size.x * 1.08, bib, 0.016 * k], [0, 0, 0], cloth, {"roundness": 0.05}), P.call("strap", "box", [0.026 * k, 0.21 * k, 0.012 * k], [b.size.x * 0.42, bib / 2 + 0.07 * k, -0.075 * k], cloth, {"roundness": 0, "rotation": [-42, 0, 6], "mirror": true})], 1.0)
			_hang_on(figure, "Hips", Vector3(mid.x, top, mid.z + 0.022 * k), [P.call("skirt", "box", [p.size.x * 1.75, 0.57 * k, p.size.z * 1.2], [0, -0.285 * k, 0], cloth, {"roundness": 0.03}), P.call("belt", "box", [p.size.x * 1.79, 0.034 * k, p.size.z * 1.26], [0, -0.017 * k, 0], cloth, {"roundness": 0.03}), P.call("pocket", "box", [0.2 * k, 0.15 * k, 0.014 * k], [0.02 * k, -0.2 * k, p.size.z * 0.6 + 0.002 * k], pocket, {"roundness": 0.05})], 1.0)
		_: push_warning("cube_figure: nothing to wear is called '%s' (%s)" % [w.what, ", ".join(PackedStringArray(WARES))])
static func _v(v: Variant) -> Vector3: return v if v is Vector3 else Vector3(v[0], v[1], v[2])
static func _hang_on(figure: Node3D, bone: String, at: Vector3, parts: Array, k: float) -> void:
	var bones: Skeleton3D = figure.get_node("Skeleton"); var i := bones.find_bone(bone); var got := Recipe.normalize({"version": 1, "parts": parts}); if not got.get("ok", true) or not got.has("recipe"): push_error("cube_figure: what is worn on %s: %s" % [bone, str(got).left(300)]); return
	var hold := BoneAttachment3D.new(); hold.name = "Wear_%s_%d" % [bone, figure.get_node("Skeleton").get_child_count()]; bones.add_child(hold); hold.bone_name = bone; var node := SculptNode.build(got.recipe); node.transform = bones.get_bone_global_rest(i).affine_inverse() * Transform3D(Basis.from_scale(Vector3.ONE * k), at); hold.add_child(node)

# ------------------------------------------------------------------ poses by hand
const EASY := {"LeftArm": [0, 0, -76], "RightArm": [0, 0, 76], "LeftForeArm": [-14, 0, 0], "RightForeArm": [-14, 0, 0]}          # arms hanging, for a figure without a motion
## A pose is {bone: [x, y, z]}: degrees round the world's axes as the figure stands in its T-pose, on top of its parent's turn: {"LeftArm": [0, 0, -76]} lowers the left arm, {"Head": [15, 0, 0]} nods.
## The rotations of all bones of a pose, as a take holds them.
static func _local(sk: Sk, turns: Dictionary) -> Array:
	var out := []
	for b in sk.names.size():
		var r: Basis = sk.rest_world_rot[b]; var up: int = sk.parent[b]; var own: Basis = (sk.rest_world_rot[up] as Basis).transposed() * r if up >= 0 else r; var v: Variant = turns.get(sk.names[b])
		if v != null: own = own * r.transposed() * Basis.from_euler(_v(v) * PI / 180.0, EULER_ORDER_XYZ) * r
		out.append(own.get_rotation_quaternion())
	return out
## A take out of poses: keys [{f, pose, hips [x, y, z] (how far the body is moved), ease}], `frames` long. For what stands still or stirs a little in the background; a real movement is a motion spec.
static func pose_take(keys: Array, frames := 1, fps := 24.0, size := 1.0, pace := Callable()) -> Dictionary:
	var sk: Sk = Rigs.skeleton_at(RIG, size); var rot := PackedFloat32Array(); var hips := PackedFloat32Array(); var home: Vector3 = sk.rest_world_pos[sk.at("Hips")]; var made := keys.map(func(k: Dictionary) -> Array: return [int(k.get("f", 0)), _local(sk, k.get("pose", EASY)), home + _v(k.get("hips", [0, 0, 0])) * sk.rig_scale("hips"), k.get("ease", "easeInOut")])
	for f in frames:
		var i := 0
		while i + 1 < made.size() and f >= made[i + 1][0]: i += 1
		var a: Array = made[i]; var b: Array = made[mini(i + 1, made.size() - 1)]; var t := clampf((f - a[0]) / float(b[0] - a[0]), 0.0, 1.0) if b[0] > a[0] else 0.0; if pace.is_valid(): t = pace.call(a[3], t)
		for j in sk.names.size(): var q: Quaternion = (a[1][j] as Quaternion).slerp(b[1][j], t); rot.append_array([q.x, q.y, q.z, q.w])
		var h: Vector3 = (a[2] as Vector3).lerp(b[2], t); hips.append_array([h.x, h.y, h.z])
	return {"schema": "cozyclay.take.v3", "fps": fps, "frameCount": frames, "rig": sk.model, "bones": sk.names.duplicate(), "rot": rot, "hips": hips, "objects": {}, "placement": {"position": [0.0, 0.0, 0.0], "yaw": 0.0}, "source": {"model": RIG, "size": size}}
## One pose straight onto a figure.
static func set_pose(figure: Node3D, turns: Dictionary, size := 1.0) -> void:
	var p := Player.new(); p.setup(pose_take([{"pose": turns}], 1, 24.0, size), figure, {}); p.keep_place = true; p.apply(0)
