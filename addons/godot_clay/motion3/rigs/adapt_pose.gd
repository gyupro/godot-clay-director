extends RefCounted
## Rest-pose work for adapt.gd: a source skeleton's bind joints brought onto the canonical (Mixamo X Bot) bind the compiler assumes, in metres and 64 bits.
##   source_pose       forward kinematics of the raw bones (any axis convention, any root above the hips)
##   facing_axes       up (feet to head, snapped to the nearest world axis within 25 deg), left (hips and shoulders), forward; toes that point backward
##                     from that (Left and Right swapped, a mirrored export) are refused
##   normalise         each arm, leg and foot turned at its root joint onto the X Bot's bind direction; a foot keeps its own pitch
##   fill_missing      canonical bones the source lacks, at the X Bot's proportions
##   canonical_frames  each bone's bind rotation: the X Bot's, turned by the least rotation onto this bone; hips by their hip line, a hand by its knuckles
## Ported from CozyClay 3.3.10 src/motion3/rigs/adapt-pose.js (AGPL-3.0-or-later).

const V := preload("res://addons/godot_clay/motion3/rigs/exact.gd")
const CM := 0.01
const SIDES := ["Left", "Right"]
const TRUNK := ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"]

## The bind of a rig JSON in 64 bits: what the adapter reads of the X Bot.
class Ref extends RefCounted:
	var names: Array[String] = []; var index := {}; var parent := PackedInt32Array(); var children: Array[Array] = []; var subtree: Array[Array] = []; var P: Array = []; var R: Array[PackedFloat64Array] = []
	func _init(rig: Dictionary) -> void:
		for b: Dictionary in rig.bones:
			index[b.name] = names.size(); names.append(b.name); parent.append(int(b.parent)); children.append([]); subtree.append([])
			P.append((b.worldPos as Array).map(func(v: float) -> float: return v * CM)); R.append(V.mat(b.worldQuat))
		for i in names.size(): if parent[i] >= 0: children[parent[i]].append(i)
		for i in names.size(): var a := i; while a >= 0: subtree[a].append(i); a = parent[a]
	func at(n: String) -> Array: return P[index[n]]

static func _lerp(a: Array, b: Array, t: float) -> Array: return V.add(a, V.scale(V.sub(b, a), t))
static func _flat(v: Array) -> Array: return [v[0], 0.0, v[2]]
static func _across(v: Array, axis: Array) -> Array: return V.sub(v, V.scale(axis, V.dot(v, axis)))

## The least rotation taking direction a onto direction b.
static func swing(a: Array, b: Array) -> PackedFloat64Array:
	var axis := V.cross(a, b); var c := V.dot(V.unit(a), V.unit(b)); var la := V.ln(a); var lb := V.ln(b)
	if la < 1e-9 or lb < 1e-9: return V.eye()
	if V.ln(axis) > 1e-12 * la * lb: return V.axis_mat(axis, V.angle(a, b))
	return V.eye() if c > 0 else V.axis_mat(V.cross(a, [1.0, 0.0, 0.0] if absf(a[0]) < 0.9 else [0.0, 1.0, 0.0]), 180.0)

static func unit4(q: Array) -> Array: return V.qunit(q)

## World bind of raw bones: {names, P (m), R}, or {error}.
static func source_pose(raw: Dictionary) -> Dictionary:
	var k := 1.0 if raw.units == "m" else 0.01; var bones: Array = raw.bones; var n := bones.size(); var P := []; var R := []; P.resize(n); R.resize(n)
	for i in n:
		var up := []; var j := i
		while j >= 0 and P[j] == null:
			if up.size() > n: return {"error": "adaptRig: bone \"%s\" is its own ancestor" % bones[j].name}
			up.append(j); j = int(bones[j].parent)
		up.reverse()
		for b: int in up:
			var L := V.mat(unit4(bones[b].get("localQuat", [0.0, 0.0, 0.0, 1.0]))); var t := V.scale(bones[b].get("localPos", [0.0, 0.0, 0.0]), k); var p := int(bones[b].parent)
			R[b] = L if p < 0 else V.mul(R[p], L); P[b] = t if p < 0 else V.add(P[p], V.apply(R[p], t))
	return {"names": bones.map(func(b: Dictionary) -> String: return str(b.name)), "P": P, "R": R}

static func _snap(v: Array) -> Array:
	var k := 0
	for i in [1, 2]: if absf(v[i]) > absf(v[k]): k = i
	var out := [0.0, 0.0, 0.0]; out[k] = signf(v[k]); return out if absf(v[k]) >= V.cosine(25.0 * PI / 180.0) else v

## The rows [left, up, forward] of the source as a matrix (a canonical point is it x the source point), or an empty one when the toes point backward.
## pos(name) gives a source joint, null for a bone the source lacks.
static func facing_axes(pos: Callable) -> PackedFloat64Array:
	var up := _snap(V.unit(V.sub(pos.call("Head"), V.scale(V.add(pos.call("LeftFoot"), pos.call("RightFoot")), 0.5))))
	var line := func(a: String, b: String) -> Array: return V.unit(_across(V.sub(pos.call(a), pos.call(b)), up))
	var left := V.unit(V.add(line.call("LeftUpLeg", "RightUpLeg"), line.call("LeftArm", "RightArm"))); var forward := V.cross(left, up); var toes := [0.0, 0.0, 0.0]; var any := false
	for s: String in SIDES: if pos.call(s + "ToeBase") != null: toes = V.add(toes, _across(V.sub(pos.call(s + "ToeBase"), pos.call(s + "Foot")), up)); any = true
	if any and V.dot(toes, forward) <= 0: return PackedFloat64Array()
	return PackedFloat64Array(left + up + forward)

## Turns canonical bone `name`'s subtree about its joint by m: joints and source frames.
static func _turn(ref: Ref, pose: Dictionary, name: String, m: PackedFloat64Array) -> void:
	var J: Dictionary = pose.J; var pivot: Array = J[name]
	for j: int in ref.subtree[ref.index[name]]:
		var n := ref.names[j]
		if J.has(n): J[n] = V.add(pivot, V.apply(m, V.sub(J[n], pivot)))
		if pose.SR.has(n): pose.SR[n] = V.mul(m, pose.SR[n])

static func _align_bone(ref: Ref, pose: Dictionary, a: String, b: String) -> void:
	if pose.J.has(a) and pose.J.has(b): _turn(ref, pose, a, swing(V.sub(pose.J[b], pose.J[a]), V.sub(ref.at(b), ref.at(a))))

static func _align_hand(ref: Ref, pose: Dictionary, s: String) -> void:
	var h := s + "Hand"; var m := h + "Middle1"; var i := h + "Index1"; var p := h + "Pinky1"; var J: Dictionary = pose.J
	if not J.has(m): return
	_align_bone(ref, pose, h, m)
	if not J.has(i) or not J.has(p): return
	var axis := V.unit(V.sub(ref.at(m), ref.at(h))); _turn(ref, pose, h, swing(_across(V.sub(J[i], J[p]), axis), _across(V.sub(ref.at(i), ref.at(p)), axis)))

## Brings the limbs of pose {J, SR} onto the X Bot's bind directions; answers how far the upper arms hung below horizontal before (deg, the mean).
static func normalise(ref: Ref, pose: Dictionary) -> float:
	var J: Dictionary = pose.J; var down := 0.0
	for s: String in SIDES: var d := V.sub(J[s + "ForeArm"], J[s + "Arm"]); down += rad_to_deg(atan2(-d[1], V.hyp(d[0], d[2]))) / 2.0
	for s: String in SIDES:
		var f := s + "Foot"; var t := s + "ToeBase"; var source_foot: Variant = V.sub(J[t], J[f]) if J.has(t) else null
		_align_bone(ref, pose, s + "Arm", s + "ForeArm"); _align_bone(ref, pose, s + "ForeArm", s + "Hand"); _align_hand(ref, pose, s)
		_align_bone(ref, pose, s + "UpLeg", s + "Leg"); _align_bone(ref, pose, s + "Leg", f)
		if source_foot == null: continue
		_turn(ref, pose, f, swing(V.sub(J[t], J[f]), source_foot)); _turn(ref, pose, f, swing(_flat(V.sub(J[t], J[f])), _flat(V.sub(ref.at(t), ref.at(f)))))
	return down

## Length ratio (this skeleton / X Bot) of a joint chain.
static func _chain(ref: Ref, J: Dictionary, names: Array) -> float:
	var a := 0.0; var b := 0.0
	for i in range(1, names.size()): a += V.dist(J[names[i]], J[names[i - 1]]); b += V.dist(ref.at(names[i]), ref.at(names[i - 1]))
	return a / b

## Size ratios to the X Bot read off the joints present: {body, head, width, arm: {Left, Right}, leg, hand, foot}.
static func ratios(ref: Ref, J: Dictionary, mapped: Dictionary) -> Dictionary:
	var body := _chain(ref, J, ["Hips", "Head"]); var arm := {}; var leg := {}; var hand := {}; var foot := {}
	for s: String in SIDES:
		arm[s] = _chain(ref, J, [s + "Arm", s + "ForeArm", s + "Hand"]); leg[s] = _chain(ref, J, [s + "UpLeg", s + "Leg", s + "Foot"])
		var knuckle := ""
		for k: String in ["HandRing1", "HandIndex1", "HandMiddle1"]: if mapped.has(s + k): knuckle = s + k
		hand[s] = _chain(ref, J, [s + "Hand", knuckle]) if knuckle != "" else arm[s]
		foot[s] = _chain(ref, J, [s + "Foot", s + "ToeBase"]) if mapped.has(s + "ToeBase") else leg[s]
	return {"body": body, "arm": arm, "leg": leg, "hand": hand, "foot": foot, "head": _chain(ref, J, ["Head", "HeadTop_End"]) if mapped.has("HeadTop_End") else body, "width": V.dist(J.LeftArm, J.RightArm) / V.dist(ref.at("LeftArm"), ref.at("RightArm"))}

static var _finger := RegEx.create_from_string("^(Left|Right)Hand(Thumb|Index|Middle|Ring|Pinky)(\\d)$")

## Adds every canonical joint J lacks. r: ratios.
static func fill_missing(ref: Ref, J: Dictionary, r: Dictionary) -> void:
	var cum := [0.0]
	for i in range(1, TRUNK.size()): cum.append(cum[i - 1] + V.dist(ref.at(TRUNK[i]), ref.at(TRUNK[i - 1])))
	for i in range(1, TRUNK.size() - 1):
		if J.has(TRUNK[i]): continue
		var b := i + 1
		while not J.has(TRUNK[b]): b += 1
		J[TRUNK[i]] = _lerp(J[TRUNK[i - 1]], J[TRUNK[b]], (cum[i] - cum[i - 1]) / (cum[b] - cum[i - 1]))
	for j in ref.names.size():
		var n := ref.names[j]
		if J.has(n): continue
		var s := "Left" if n.begins_with("Left") else "Right"; var f := _finger.search(n)
		if f and f.get_string(3) == "4":
			var a := "%sHand%s2" % [s, f.get_string(2)]; var b := "%sHand%s3" % [s, f.get_string(2)]
			if J.has(a) and J.has(b): var k := V.dist(J[b], J[a]) / V.dist(ref.at(b), ref.at(a)); J[n] = V.add(J[b], V.scale(V.unit(V.sub(J[b], J[a])), V.dist(ref.at(n), ref.at(b)) * k)); continue
		if n.ends_with("Shoulder"): J[n] = V.add(J[s + "Arm"], V.scale(V.sub(ref.at(n), ref.at(s + "Arm")), r.width)); continue
		var p := ref.names[ref.parent[j]]; var k: float = r.hand[s] if f else r.foot[s] if "Toe" in n else r.head if n == "HeadTop_End" else r.body
		J[n] = V.add(J[p], V.scale(V.sub(ref.at(n), ref.at(p)), k))

## The bone a canonical bone points along: a hand's middle knuckle, else its first child; -1 for none.
static func _axis_child(ref: Ref, j: int) -> int: return ref.index[ref.names[j] + "Middle1"] if ref.names[j].ends_with("Hand") else ref.children[j][0] if ref.children[j].size() else -1

## Bind world rotation of every canonical bone for joints J.
static func canonical_frames(ref: Ref, J: Dictionary) -> Dictionary:
	var R := {}
	for j in ref.names.size():
		var n := ref.names[j]; var c := _axis_child(ref, j)
		if c < 0: var p := ref.parent[j]; R[n] = V.mul(V.mul(R[ref.names[p]], V.flip(ref.R[p])), ref.R[j]); continue
		var d0 := V.sub(ref.P[c], ref.P[j]); var d1 := V.sub(J[ref.names[c]], J[n]); var second := ["LeftUpLeg", "RightUpLeg"] if n == "Hips" else [n + "Index1", n + "Pinky1"] if n.ends_with("Hand") else []
		R[n] = V.mul(V.align(d0, V.sub(ref.at(second[0]), ref.at(second[1])), d1, V.sub(J[second[0]], J[second[1]])) if second.size() else swing(d0, d1), ref.R[j])
	return R
