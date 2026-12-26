extends RefCounted
## A character skeleton in any supported naming convention (templates.gd), rest pose (T or A) and proportions, as a motion3 rig: the canonical Mixamo bones
## of x-bot-tpose.json, in its order and hierarchy, with this skeleton's joints, so every skill and spec compiles on it (index.gd makes it a model).
##   raw  {model?, units: "cm" | "m", bones: [{name, parent, localPos, localQuat [x, y, z, w]}], mesh?, landmarks?}. parent indexes bones (-1 a root). Extra
##        bones (twists, IK targets, a root above the hips, metacarpals, face bones) are skipped. landmarks (raw units and axes): {mouth, headEllipsoid:
##        {centre, radii}, sole: {ball, tip}}.
## The floor is the source's y 0 when the ankles stand 2 cm or more and at most 15% of the height above it; otherwise the ankle is put at 0.039 of the
## stature (Drillis & Contini 1966) and report.grounded says "estimated". The source's horizontal placement is kept.
## Ported from CozyClay 3.3.10 src/motion3/rigs/adapt.js (AGPL-3.0-or-later).

const V := preload("res://addons/godot_clay/motion3/rigs/exact.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Templates := preload("res://addons/godot_clay/motion3/rigs/templates.gd")
const Pose := preload("res://addons/godot_clay/motion3/rigs/adapt_pose.gd")
const Measure := preload("res://addons/godot_clay/motion3/rigs/adapt_measure.gd")
const X_BOT := "res://addons/godot_clay/motion3/rigs/x-bot-tpose.json"
const SIDES := ["Left", "Right"]
const REQUIRED := ["Hips", "Head", "LeftArm", "LeftForeArm", "LeftHand", "LeftUpLeg", "LeftLeg", "LeftFoot", "RightArm", "RightForeArm", "RightHand", "RightUpLeg", "RightLeg", "RightFoot"]
const CM := 100.0
const ANKLE_RATIO := 0.039
const MIN_ANKLE := 0.02
const MAX_ANKLE := 0.15
const MIN_STATURE := 0.1           # m; a stature outside these is a wrong raw.units, not a body
const MAX_STATURE := 10.0

static var _x_bot := {}; static var _ref: Pose.Ref = null; static var _lock := Mutex.new()

static func x_bot() -> Dictionary:
	_lock.lock()
	if _x_bot.is_empty(): _x_bot = JS.load_file(X_BOT); _ref = Pose.Ref.new(_x_bot)
	_lock.unlock(); return _x_bot
static func ref_pose() -> Pose.Ref: x_bot(); return _ref

static func _r6(v: float) -> float: return JS.round_to(v, 6)
static func _r6a(v: Array) -> Array: return v.map(_r6)

## Why raw is not a skeleton, or "".
static func _check(raw: Variant) -> String:
	if not raw is Dictionary or not raw.get("bones") is Array or raw.bones.is_empty(): return "adaptRig: raw.bones must be a non-empty array of { name, parent, localPos, localQuat }"
	if not raw.get("units") is String or not raw.units in ["cm", "m"]: return "adaptRig: raw.units must be \"cm\" or \"m\", got %s" % JS.raw(raw, "units")
	for i in raw.bones.size():
		var b: Variant = raw.bones[i]; var name := JS.json(b.name if b is Dictionary and b.get("name") != null else i)
		for row: Array in [["localPos", 3], ["localQuat", 4]]:
			if not b is Dictionary or not b.has(row[0]): continue
			var v: Variant = b[row[0]]
			if not (v is Array and v.size() == row[1] and v.all(JS.is_num)): return "adaptRig: bone %s %s must be %d finite numbers, got %s" % [name, row[0], row[1], "[%s]" % JS.joined(v, ", ") if v is Array else JS.json(v)]
		var p: Variant = JS.field(b, "parent")
		if not (JS.is_int(p) and p >= -1 and p < raw.bones.size() and p != i): return "adaptRig: bone %s parent must be an index into raw.bones (-1 for a root) other than its own (%d), got %s" % [name, i, JS.raw(b, "parent")]
	return ""

## The source's own landmarks in canonical metres.
static func _own(raw: Dictionary, B: PackedFloat64Array, dy: float) -> Dictionary:
	var l := JS.dict(raw.get("landmarks")); var k := 1.0 if raw.units == "m" else 0.01; var out := {}; var e := JS.dict(l.get("headEllipsoid")); var s := JS.dict(l.get("sole"))
	var point := func(p: Array) -> Array: return V.add(V.apply(B, V.scale(p, k)), [0.0, dy, 0.0])
	if l.get("mouth") is Array: out.mouth = point.call(l.mouth)
	if e.get("centre") and e.get("radii"):
		# each canonical radius is the source's along the source axis nearest it: an axis convention (Z-up) swaps them, a turn does not mix them
		var radii := []
		for r in 3:
			var m := 0
			for i in [1, 2]: if absf(B[r * 3 + i]) > absf(B[r * 3 + m]): m = i
			radii.append(e.radii[m] * k)
		out.headEllipsoid = {"centre": point.call(e.centre), "radii": radii}
	out.sole = {}
	for part: String in ["ball", "tip"]: if JS.is_num(s.get(part)): out.sole[part] = s[part] * k
	return out

## Puts the floor at y 0: shifts J; [dy, "source" | "estimated"]. ankle0: the source's ankle height.
static func _ground(J: Dictionary, ankle0: float) -> Array:
	var ankle: float = (J.LeftFoot[1] + J.RightFoot[1]) / 2.0; var above: float = J.HeadTop_End[1] - ankle; var own := ankle0 >= MIN_ANKLE and ankle0 <= MAX_ANKLE * (above + ankle0)
	var dy := (ankle0 if own else (ANKLE_RATIO * above) / (1.0 - ANKLE_RATIO)) - ankle
	for n: String in J: J[n] = V.add(J[n], [0.0, dy, 0.0])
	return [dy, "source" if own else "estimated"]

## The rig JSON's bones: canonical order and parents, bind in cm.
static func _bones(ref: Pose.Ref, J: Dictionary, R: Dictionary) -> Array:
	var out := []
	for j in ref.names.size():
		var n := ref.names[j]; var p := ref.parent[j]; var world := _r6a(V.scale(J[n], CM)); var turn := V.quat_of(R[n])
		if p < 0: out.append({"name": n, "parent": -1, "localPos": world, "localQuat": turn, "worldPos": world, "worldQuat": turn}); continue
		var pn := ref.names[p]; var back := V.flip(R[pn])
		out.append({"name": n, "parent": p, "localPos": _r6a(V.scale(V.apply(back, V.sub(J[n], J[pn])), CM)), "localQuat": V.quat_of(V.mul(back, R[n])), "worldPos": world, "worldQuat": turn})
	return out

## {rig (x-bot-tpose.json's shape), template, report: {template, detected: {id, score}, mapped: {canonical: source name}, missing: [canonical names made up],
## extra: [source names skipped], restPose: "T" | "A", grounded, axes, measured, retarget: {canonical: {source, offset}}}} or {error}.
## template: forces one of templates.gd's; else the best match is taken.
static func adapt_rig(raw: Variant, template := "") -> Dictionary:
	var bad := _check(raw)
	if bad != "": return {"error": bad}
	var ref := ref_pose(); var src := Pose.source_pose(raw)
	if src.has("error"): return src
	var names: Array = src.names; var detected := Templates.detect(names); var id: String = template if template != "" else detected.id; var t: Variant = Templates.templates().get(id)
	if t == null: return {"error": "adaptRig: no template \"%s\" (templates: %s)" % [id, ", ".join(PackedStringArray(Templates.IDS))]}
	var idx: Dictionary = Templates.map_bones(t, names).mapped; var lacking := REQUIRED.filter(func(n: String) -> bool: return not idx.has(n))
	if lacking.size(): return {"error": "adaptRig: the %s template finds no %s among the source bones" % [id, ", ".join(PackedStringArray(lacking))]}
	var B := Pose.facing_axes(func(n: String) -> Variant: return src.P[idx[n]] if idx.has(n) else null)
	if B.is_empty(): return {"error": "adaptRig: the toes point backward from the hips and shoulders (Left bones on the character's right): the source is mirrored or its Left and Right names are swapped"}
	var pose := {"J": {}, "SR": {}}; var J: Dictionary = pose.J
	for n: String in idx: J[n] = V.apply(B, src.P[idx[n]]); pose.SR[n] = V.mul(B, src.R[idx[n]])
	var ankle0: float = (J.LeftFoot[1] + J.RightFoot[1]) / 2.0; var arm_down := Pose.normalise(ref, pose); var r := Pose.ratios(ref, J, idx)
	Pose.fill_missing(ref, J, r); var g := _ground(J, ankle0); var stature: float = J.HeadTop_End[1]
	if not (stature >= MIN_STATURE and stature <= MAX_STATURE): return {"error": "adaptRig: the skeleton stands %s m read as raw.units \"%s\", outside %s to %s m: check raw.units" % [JS.num(_r6(stature)), raw.units, JS.num(MIN_STATURE), JS.num(MAX_STATURE)]}
	# a made-up ball stands on the floor as the X Bot's does; every toe segment lies as level as the X Bot's, because toe-off flattens it in one frame and a
	# sloped one would drag the heel. The source's own toe stays in report.retarget.
	for s: String in SIDES:
		var ball := s + "ToeBase"; var tip := s + "Toe_End"
		if not idx.has(ball): J[ball][1] = ref.at(ball)[1] * r.foot[s]
		J[tip][1] = J[ball][1] + (ref.at(tip)[1] - ref.at(ball)[1]) * r.foot[s]
	var R := Pose.canonical_frames(ref, J); var mapped := {}; var retarget := {}; var used := {}
	for i: int in idx.values(): used[i] = true
	for n: String in ref.names: if idx.has(n): mapped[n] = names[idx[n]]
	for n: String in idx: retarget[n] = {"source": names[idx[n]], "offset": _r6a(V.quat_of(V.mul(V.flip(R[n]), pose.SR[n])))}
	var rig := {"model": raw.get("model") if raw.get("model") else id + "-rig", "units": "cm", "mesh": raw.get("mesh"), "bones": _bones(ref, J, R), "landmarks": Measure.landmarks_for(ref, x_bot().landmarks, J, R, r, _own(raw, B, g[0]))}
	return {"rig": rig, "template": id, "report": {"template": id, "detected": detected, "mapped": mapped, "missing": ref.names.filter(func(n: String) -> bool: return not idx.has(n)), "extra": range(names.size()).filter(func(i: int) -> bool: return not used.has(i)).map(func(i: int) -> String: return names[i]),
		"restPose": "A" if arm_down > 20.0 else "T", "grounded": g[1], "axes": [0, 1, 2].map(func(i: int) -> Array: return [_r6(B[i * 3]), _r6(B[i * 3 + 1]), _r6(B[i * 3 + 2])]),
		"measured": Measure.measure(ref, J, r, {"upperArmDownDeg": JS.round_to(arm_down, 1), "girthScale": rig.landmarks.scale.girth}), "retarget": retarget}}
