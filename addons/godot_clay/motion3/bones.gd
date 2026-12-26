extends RefCounted
## Bone names as people write them -> the rig's bone. Ported from CozyClay 3.3.10 src/motion3/bones.js (AGPL-3.0-or-later).

const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const ALIAS := {"pelvis": "Hips", "hip": "Hips", "hips": "Hips", "root": "Hips", "chest": "Spine2", "upperchest": "Spine2", "torso": "Spine1", "belly": "Spine",
	"abdomen": "Spine", "neck": "Neck", "head": "Head"}
const PART := {"hand": "Hand", "wrist": "Hand", "foot": "Foot", "ankle": "Foot", "toe": "ToeBase", "toes": "ToeBase", "ball": "ToeBase", "arm": "Arm", "upperarm": "Arm",
	"forearm": "ForeArm", "lowerarm": "ForeArm", "elbow": "ForeArm", "shoulder": "Shoulder", "clavicle": "Shoulder", "thigh": "UpLeg", "upleg": "UpLeg",
	"upperleg": "UpLeg", "leg": "Leg", "lowerleg": "Leg", "shin": "Leg", "calf": "Leg", "knee": "Leg"}
const SIDE := {"l": "Left", "left": "Left", "r": "Right", "right": "Right"}

static var _gaps := RegEx.create_from_string("[\\s_.-]+")
static var _pre := RegEx.create_from_string("^(l|r|left|right)[\\s_.-]+(.+)$")
static var _pre_word := RegEx.create_from_string("^(left|right)(.+)$")
static var _post := RegEx.create_from_string("^(.+?)[\\s_.-]+(l|r|left|right)$")
static var _post_word := RegEx.create_from_string("^(.+?)(left|right)$")
static var _mixamo := RegEx.create_from_string("(?i)^mixamorig\\d*:")

static func _squash(s: String) -> String: return _gaps.sub(s.to_lower(), "", true)

static func _caseless(names: Array, name: String) -> String:
	for n: String in names: if n.to_lower() == name.to_lower(): return n
	return ""

static func _alias(names: Array, name: String) -> String:
	var flat := _squash(name)
	if ALIAS.has(flat): return _caseless(names, ALIAS[flat])
	var low := name.to_lower().strip_edges(); var m := _pre.search(low)
	if m == null: m = _pre_word.search(low)
	var side := m.get_string(1) if m else ""; var part := m.get_string(2) if m else ""
	if m == null:
		m = _post.search(low)
		if m == null: m = _post_word.search(low)
		if m == null: return ""
		side = m.get_string(2); part = m.get_string(1)
	return _caseless(names, SIDE[side] + PART.get(_squash(part), _squash(part)))

## {bone: the rig's own name or "", hint: "; did you mean ..." when there is none}. sk: a Skeleton (index, names).
static func resolve_bone(sk: Object, name: Variant) -> Dictionary:
	if not name is String or name == "": return {"bone": "", "hint": ""}
	if sk.index.has(name): return {"bone": name, "hint": ""}
	var bare := _mixamo.sub(name, "")
	for found: String in [_caseless(sk.names, name), _caseless(sk.names, bare), _alias(sk.names, bare)]: if found != "": return {"bone": found, "hint": ""}
	return {"bone": "", "hint": Vocab.did_you_mean(bare, sk.names)}
