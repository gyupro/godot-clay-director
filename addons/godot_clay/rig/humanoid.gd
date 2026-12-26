extends RefCounted
## Which bone of a character is which of motion3's: by the names people give them and, where the names say nothing, by where the bones are.
## License: AGPL-3.0-or-later (godot_clay).
##
##   var who := Humanoid.find(armature); who.bones.LeftArm; who.notes        # {bones: {motion3's name: bone}, by: {motion3's name: "name" or "shape"}, facing (degrees, 0 = +Z), notes}
##
## Names: Mixamo, Unreal, Rigify, VRM, Biped, Daz, Godot's own humanoid and what is like them. Shape: a body that stands upright (+Y) with its legs down, its
## arms anywhere from hanging to level, and toes or named sides to tell front from back. Nothing is guessed silently: `notes` says what is missing or odd.

const SIDES := ["Left", "Right"]
const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Pinky"]
const NEEDED := ["Hips", "Spine2", "Head", "LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand", "LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"]
## motion3's bone -> the words others use, put together without side, case, signs and leading zeros.
const MIDDLE := {"Hips": ["hips", "hip", "pelvis", "cog"], "Neck": ["neck", "neck1", "necklower"], "Head": ["head"]}
const LIMBS := {"Shoulder": ["shoulder", "clavicle", "collar", "collarbone"], "Arm": ["arm", "upperarm", "shldr", "shldrbend", "armupper", "uparm"], "ForeArm": ["forearm", "lowerarm", "elbow", "forearmbend", "armlower", "loarm"],
	"Hand": ["hand", "wrist"], "UpLeg": ["upleg", "thigh", "upperleg", "thighbend", "legupper", "hip"], "Leg": ["leg", "calf", "shin", "lowerleg", "knee", "leglower"], "Foot": ["foot", "ankle"], "ToeBase": ["toebase", "toe", "toes", "ball", "toe0", "toe1"]}
const DIGITS := {"Thumb": ["thumb"], "Index": ["index", "pointer", "fore"], "Middle": ["middle", "mid"], "Ring": ["ring"], "Pinky": ["pinky", "little", "small"]}
const SKIP := ["mixamorig", "def", "bip", "bip01", "bip001", "biped", "valve", "j", "b", "c", "cc", "base", "bone", "jnt", "joint", "rig", "sk", "armature", "character", "skeleton", "f"]       # words before the name that say nothing
const NOT := ["twist", "roll", "ik", "pole", "target", "helper", "ctrl", "mch", "org", "socket", "weapon", "corrective", "end", "leaf", "nub"]      # helpers

static var _parts := RegEx.create_from_string("[A-Z]+(?![a-z])|[A-Z]?[a-z]+|[0-9]+")

## {word, side ("Left", "Right", ""), helper} of a bone's name: "DEF-upper_arm.L.001" -> upperarm1, Left.
static func plain(n: String) -> Dictionary:
	var side := ""; var words := PackedStringArray(); var helper := false; var bare := n.substr(n.rfind(":") + 1)
	for m in _parts.search_all(bare):
		var w := m.get_string().to_lower()
		if w in ["l", "left", "lft"] and side == "": side = "Left"; continue
		if w in ["r", "right", "rgt"] and side == "": side = "Right"; continue
		for s: String in ["left", "right"]: if side == "" and w.begins_with(s) and w.length() > s.length(): side = s.capitalize(); w = w.substr(s.length())
		if w in NOT: helper = true
		if w.is_valid_int():
			w = str(w.to_int())
			if words.is_empty() or (w == "0" and words[-1] != "toe"): continue
		elif words.is_empty() and w in SKIP: continue
		words.append(w)
	return {"word": "".join(words), "words": words, "side": side, "helper": helper}

static func find(a: RefCounted) -> Dictionary:
	var out := {"bones": {}, "by": {}, "facing": 0.0, "notes": []}; var n: int = a.size(); var names := {}
	if n == 0: out.notes.append("no bones"); return out
	for i in n: names[i] = plain(a.bones[i].name)
	for want: String in MIDDLE: _named(a, names, out, want, MIDDLE[want], "")
	for side: String in SIDES: for part: String in LIMBS: _named(a, names, out, side + part, LIMBS[part], side)
	var body := _shape(a)
	for k: String in body.bones: if not out.bones.has(k): out.bones[k] = body.bones[k]; out.by[k] = "shape"
	_middle(a, out); _fingers(a, names, out); _judge(a, out, body); return out

static func _named(a: RefCounted, names: Dictionary, out: Dictionary, want: String, words: Array, side: String) -> void:
	var best := -1; var rank := 99
	for i: int in names:
		var p: Dictionary = names[i]; var r := words.find(p.word)
		if r < 0 or p.side != side or p.helper: continue
		if r < rank: rank = r; best = i
	if best >= 0 and not a.bones[best].name in out.bones.values(): out.bones[want] = a.bones[best].name; out.by[want] = "name"

## The spine is what lies between the hips and the bone the arms and the neck hang on, however many bones that are.
static func _middle(a: RefCounted, out: Dictionary) -> void:
	if not out.bones.has("Hips") or not out.bones.has("Head"): return
	var up := _path(a, out.bones.Hips, out.bones.Head); var arms := []
	for side: String in SIDES: if out.bones.has(side + "Arm"): arms.append(_path(a, out.bones.Hips, out.bones[side + "Arm"]))
	if up.is_empty() or arms.is_empty(): return
	var chest := 0
	for k in up.size(): if up[k] in arms[0]: chest = k
	var spine := up.slice(1, chest + 1); var neck := up.slice(chest + 1, up.size() - 1)
	if neck.size() and not out.bones.has("Neck"): out.bones.Neck = neck[0]; out.by.Neck = "shape"
	var s := spine.size(); var pick := {} if s == 0 else {"Spine2": spine[-1]} if s == 1 else {"Spine": spine[0], "Spine2": spine[-1]} if s == 2 else {"Spine": spine[0], "Spine1": spine[s / 2], "Spine2": spine[-1]}
	for k: String in pick: out.bones[k] = pick[k]; out.by[k] = "name" if out.by.get("Hips") == "name" else "shape"
	for side: String in SIDES:       # a bone between the chest and the upper arm is the shoulder
		if out.bones.has(side + "Shoulder") or not out.bones.has(side + "Arm"): continue
		var way := _path(a, up[chest], out.bones[side + "Arm"]); if way.size() > 2: out.bones[side + "Shoulder"] = way[1]; out.by[side + "Shoulder"] = "shape"

## The bones from one down to another, both ends with them; [] when the second does not hang on the first.
static func _path(a: RefCounted, from: String, to: String) -> PackedStringArray:
	var out := PackedStringArray([to])
	while out[-1] != from:
		var up: String = a.bone(out[-1]).parent
		if up == "": return PackedStringArray()
		out.append(up)
	out.reverse(); return out

# ---- fingers --------------------------------------------------------------------------------------------------------
static func _fingers(a: RefCounted, names: Dictionary, out: Dictionary) -> void:
	for side: String in SIDES:
		if not out.bones.has(side + "Hand"): continue
		var hand: String = out.bones[side + "Hand"]; var under: PackedStringArray = a.under(hand); var rows := {}; var named := false
		for b in under:
			var p: Dictionary = names[a.at(b)]
			for f: String in DIGITS:
				if b != hand and not "metacarpal" in p.words and DIGITS[f].any(func(w: String) -> bool: return w in p.words): rows.get_or_add(f, []).append(b); named = true
		if not named: rows = _by_place(a, hand, out)
		for f: String in rows:
			for k in mini(4, rows[f].size()): var want := "%sHand%s%d" % [side, f, k + 1]; out.bones[want] = rows[f][k]; out.by[want] = "name" if named else "shape"

## Chains of two or more under the hand: the thumb begins nearest to the wrist, the others lie side by side from the front to the back.
static func _by_place(a: RefCounted, hand: String, out: Dictionary) -> Dictionary:
	var chains := []; var rows := {}; var home: Vector3 = a.bone(hand).head
	for c: String in a.children(hand):
		var row := [c]
		while a.children(row[-1]).size() == 1: row.append(a.children(row[-1])[0])
		if row.size() > 3 and home.distance_to(a.bone(row[1]).head) < 0.75 * home.distance_to(a.bone(row[2]).head) and row.size() == 5: row.pop_front()      # the bone in the palm
		if row.size() >= 2: chains.append(row)
	if chains.size() < 3 or chains.size() > 5: return rows
	chains.sort_custom(func(x: Array, y: Array) -> bool: return home.distance_to(a.bone(x[0]).head) < home.distance_to(a.bone(y[0]).head))
	var rest := chains.slice(1); var thumb: Vector3 = a.bone(chains[0][0]).head; rest.sort_custom(func(x: Array, y: Array) -> bool: return thumb.distance_to(a.bone(x[0]).head) < thumb.distance_to(a.bone(y[0]).head))
	rows.Thumb = chains[0]; var called := ["Index", "Middle", "Ring", "Pinky"] if rest.size() == 4 else ["Index", "Middle", "Pinky"] if rest.size() == 3 else ["Index", "Pinky"]
	for k in rest.size(): rows[called[k]] = rest[k]
	return rows

# ---- by shape -------------------------------------------------------------------------------------------------------
## {bones, forward} from the places of the bones alone; empty where the body cannot be read.
static func _shape(a: RefCounted) -> Dictionary:
	var out := {"bones": {}, "forward": Vector3.ZERO}; var low := INF; var high := -INF
	for b: Dictionary in a.bones: low = minf(low, minf(b.head.y, b.tail.y)); high = maxf(high, maxf(b.head.y, b.tail.y))
	var tall := high - low
	if tall < 1e-3: return out
	# hips: the bone from which two chains or more go down to the floor from well above it
	var hips := ""; var legs := []
	for i: int in a.order():
		var b: String = a.bones[i].name; var down := []
		for c: String in a.children(b):
			var way := _to(a, c, func(x: Dictionary) -> float: return -minf(x.head.y, x.tail.y))
			if way.size() >= 3 and a.bone(c).head.y - low > 0.35 * tall and a.bone(way[-1]).head.y - low < 0.15 * tall: down.append(way)
		if down.size() == 2: hips = b; legs = down; break
	if hips == "": return out
	var middle: Vector3 = a.bone(hips).head
	# up from there to the highest place near the middle, and the two chains that leave it sideways
	var top := PackedStringArray()
	for c: String in a.children(hips):
		if c == legs[0][0] or c == legs[1][0]: continue
		var way := _to(a, c, func(x: Dictionary) -> float: return x.head.y - 2.0 * Vector2(x.head.x - middle.x, x.head.z - middle.z).length()); if way.size() > top.size(): top = way
	if top.size() < 2: return out
	var chest := ""; var arms := []
	for b in top:
		var out_ := []
		for c: String in a.children(b):
			if c in top: continue
			var way := _to(a, c, func(x: Dictionary) -> float: return Vector2(x.head.x - middle.x, x.head.z - middle.z).length() - 0.7 * (x.head.y - a.bone(b).head.y))
			if way.size() >= 3 and a.bone(way[-1]).head.distance_to(a.bone(c).head) > 0.2 * tall: out_.append(way)
		if out_.size() == 2: chest = b; arms = out_
	if chest == "": return out
	# front: where the feet point, seen from the ankles
	var ankles := []; var forward := Vector3.ZERO
	for way: PackedStringArray in legs:
		var foot := way.size() - 1
		for k in way.size(): if a.bone(way[k]).head.y - low < 0.12 * tall: foot = k; break
		ankles.append(foot); var toe: Vector3 = a.bone(way[-1]).tail - a.bone(way[foot]).head; forward += Vector3(toe.x, 0, toe.z)
	if forward.length() < 0.03 * tall: return out
	forward = forward.normalized(); out.forward = forward; var left := Vector3.UP.cross(forward)
	out.bones.Hips = hips; out.bones.Head = _head(a, top, chest)
	for pair: Array in [[legs, "leg"], [arms, "arm"]]:
		var ways: Array = pair[0]; var first: float = (a.bone(ways[0][-1]).head - a.bone(ways[1][-1]).head).dot(left)
		for k in 2:
			var side := "Left" if (first > 0.0) == (k == 0) else "Right"; var way: PackedStringArray = ways[k]
			if pair[1] == "leg":
				out.bones[side + "Foot"] = way[ankles[k]]; out.bones[side + "UpLeg"] = _start(a, way, ankles[k]); out.bones[side + "Leg"] = _bend(a, way, way.find(out.bones[side + "UpLeg"]), ankles[k])
				var toe: PackedStringArray = a.children(way[ankles[k]]); if toe.size(): out.bones[side + "ToeBase"] = way[ankles[k] + 1] if ankles[k] + 1 < way.size() else toe[0]
			else:
				var hand := way.size() - 1
				for q in way.size(): if a.children(way[q]).size() >= 3: hand = q; break
				if hand == way.size() - 1 and hand >= 4: hand = 3       # a hand without fingers of its own: shoulder, upper arm, lower arm, hand
				if hand < 2: continue
				var start := 1 if hand >= 3 else 0; out.bones[side + "Hand"] = way[hand]; out.bones[side + "Arm"] = way[start]; out.bones[side + "ForeArm"] = _bend(a, way, start, hand)
	return out

## The way down from a bone to the one under it for which `good` is most.
static func _to(a: RefCounted, from: String, good: Callable) -> PackedStringArray:
	var best := from; var most := -INF
	for b: String in a.under(from): var v: float = good.call(a.bone(b)); if v > most + 1e-5: most = v; best = b
	return _path(a, from, best)

## Of the bones after the chest the head is the one from which the face goes up: the last with something above it, or the last at all.
static func _head(a: RefCounted, top: PackedStringArray, chest: String) -> String:
	var after := top.slice(top.find(chest) + 1)
	if after.is_empty(): return top[-1]
	for k in range(after.size() - 1, -1, -1): if a.children(after[k]).size() > 1: return after[k]
	return after[-2] if after.size() >= 3 and a.length(after[-1]) < 0.7 * a.length(after[-2]) else after[-1]

static func _start(a: RefCounted, way: PackedStringArray, foot: int) -> String:
	var k := 0       # a short bone out to the side comes before the thigh
	if foot >= 3 and a.bone(way[0]).head.distance_to(a.bone(way[1]).head) < 0.3 * a.bone(way[1]).head.distance_to(a.bone(way[2]).head): k = 1
	return way[k]

## The joint nearest to the middle of the way between two others.
static func _bend(a: RefCounted, way: PackedStringArray, from: int, to: int) -> String:
	var all := 0.0; var at := PackedFloat32Array([0.0]); var best := from + 1; var least := INF
	for k in range(from, to): all += a.bone(way[k]).head.distance_to(a.bone(way[k + 1]).head); at.append(all)
	for k in range(from + 1, to): if absf(at[k - from] - all * 0.5) < least: least = absf(at[k - from] - all * 0.5); best = k
	return way[best]

# ---- judging --------------------------------------------------------------------------------------------------------
static func _judge(a: RefCounted, out: Dictionary, body: Dictionary) -> void:
	var missing := NEEDED.filter(func(k: String) -> bool: return not out.bones.has(k)); var b: Dictionary = out.bones; var at := func(k: String) -> Vector3: return a.bone(b[k]).head
	if missing: out.notes.append("not found: " + ", ".join(missing))
	var forward := Vector3.ZERO
	if b.has("LeftUpLeg") and b.has("RightUpLeg"): var l: Vector3 = at.call("LeftUpLeg") - at.call("RightUpLeg"); forward = Vector3(l.x, 0, l.z).cross(Vector3.UP).normalized()
	var toes := Vector3.ZERO
	for side: String in SIDES: if b.has(side + "ToeBase") and b.has(side + "Foot"): var t: Vector3 = at.call(side + "ToeBase") - at.call(side + "Foot"); toes += Vector3(t.x, 0, t.z)
	if toes.length() > 1e-3 and forward != Vector3.ZERO and toes.normalized().dot(forward) < 0.0: out.notes.append("the toes point back from where left and right say the front is: are the sides swapped?")
	if forward == Vector3.ZERO: forward = body.forward if body.forward != Vector3.ZERO else Vector3.BACK; out.notes.append("which way it faces is not sure")
	out.facing = rad_to_deg(atan2(forward.x, forward.z)) + 0.0
	for k: String in body.bones: if out.by.get(k) == "name" and b[k] != body.bones[k] and not k in ["Head"]: out.notes.append("%s is \"%s\" by name, but \"%s\" by its place" % [k, b[k], body.bones[k]])
	for side: String in SIDES:
		for pair: Array in [["Arm", "ForeArm"], ["ForeArm", "Hand"], ["UpLeg", "Leg"], ["Leg", "Foot"]]:
			if b.has(side + pair[0]) and b.has(side + pair[1]) and _path(a, b[side + pair[0]], b[side + pair[1]]).is_empty(): out.notes.append("%s does not hang on %s" % [b[side + pair[1]], b[side + pair[0]]])
	if b.has("Hips") and b.has("Head") and at.call("Head").y <= at.call("Hips").y: out.notes.append("it does not stand upright: the head is not above the hips")
