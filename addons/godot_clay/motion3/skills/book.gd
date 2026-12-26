extends RefCounted
## Skill plumbing: a key book that tracks the channel state while a skill writes keys, and the placement of choreography written in a
## template frame (a car's own frame, driver side on +X) into the scene: translate, turn by a yaw, mirror left and right for the other side.
## Ported from CozyClay 3.3.10 src/motion3/skills/book.js (AGPL-3.0-or-later). A skill that cannot run answers {error}.

const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const MIRRORED := ["yaw", "roll", "spine_yaw", "spine_roll", "head_yaw", "head_roll", "fyaw_l", "fyaw_r", "wtwist_l", "wtwist_r", "wflex_l", "wflex_r"]
const POINTS := ["root", "foot_l", "foot_r", "hand_l", "hand_r"]
const POLES := ["knee_l", "knee_r", "elbow_l", "elbow_r"]
const YAWS := ["yaw", "fyaw_l", "fyaw_r"]

static func clone(v: Variant) -> Variant: return v.duplicate(true) if v is Array or v is Dictionary else v
static func swap_side(name: String) -> String:
	var n := name.left(-2) + "_r" if name.ends_with("_l") else name.left(-2) + "_l" if name.ends_with("_r") else name
	return "Right" + n.substr(4) if n.begins_with("Left") else "Left" + n.substr(5) if n.begins_with("Right") else n

## The skill's own refusal.
static func refuse(tag: String, msg: String) -> Dictionary: return {"error": "MOTION_SPEC_INVALID: %s: %s" % [tag, msg]}

## What is wrong when args.<arg> does not name a body of the scene, or {}.
static func no_box(ctx: Dictionary, arg: String, id: Variant) -> Dictionary: return {} if id is String and ctx.scene.objects.has(id) else refuse(ctx.tag, "args.%s \"%s\" is not a scene object" % [arg, "undefined" if id == null else str(id)])

## Yaw (deg) of a scene box about +Y.
static func yaw_of(r: PackedFloat64Array) -> float: return V.at2(r[2], r[8]) * 180.0 / PI

## Where a template stands: its points p go to origin + ry(yaw) (mirror ? [-x, y, z] : p); `negate` lists further channels (hinge angles)
## whose sign turns with the mirror, `names` the anchors that swap.
class Frame extends RefCounted:
	const Own := preload("res://addons/godot_clay/motion3/skills/book.gd")
	const V := preload("res://addons/godot_clay/motion3/v64.gd")
	var origin := [0.0, 0.0, 0.0]; var yaw := 0.0; var mirror := false; var negate := []; var names := {}

	func dir(v: Array) -> Array: return [-v[0], v[1], v[2]] if mirror else v.duplicate()
	func point(p: Array) -> Array: return V.add(origin, V.ry(yaw, dir(p)))

	## A channel's name in the placed frame: sides swap and anchors rename when mirrored.
	func channel(ch: String) -> String:
		if not mirror: return ch
		if Own.Ch.is_weight(ch): var a := ch.substr(2, ch.length() - 4); return "w_%s_%s" % [names.get(a, a), "r" if ch.ends_with("_l") else "l"]
		return Own.swap_side(ch) if ch.ends_with("_l") or ch.ends_with("_r") else ch

	func place(given: Dictionary) -> Dictionary:
		var out := {}
		for ch: String in given:
			var v: Variant = Own.clone(given[ch])
			if ch in Own.POINTS: v = point(v)
			elif ch in Own.POLES: v = dir(v)
			elif v is float or v is int:
				if mirror and (ch in Own.MIRRORED or ch in negate): v = -v
				if ch in Own.YAWS: v += yaw
			out[channel(ch)] = v
		return out

## Keys relative to f0: at(12, set) writes frame f0 + 12. `at` and `step` take template values and place them; `hold` writes the current
## (already placed) values again.
class Book extends RefCounted:
	const Own := preload("res://addons/godot_clay/motion3/skills/book.gd")
	var state: Dictionary; var keys := []; var frame: Frame; var f0: int; var pace := 1.0
	func _init(s: Dictionary, first := 0, fr: Frame = null) -> void: state = s; f0 = first; frame = fr if fr else Frame.new()
	func _f(f: float) -> int: return f0 + (int(f) if pace == 1.0 else int(floor(f * pace + 0.5)))
	func at(f: float, given: Dictionary) -> void: _at(_f(f), given)
	func hold(f: float, names: Array) -> void: _hold(_f(f), names)
	func step(f: float, ch: String, value: Variant) -> void:
		var n := frame.channel(ch); var g := _f(f)
		keys.append({"f": g - 1, "set": {n: Own.clone(state[n])}}); state[n] = value; keys.append({"f": g, "set": {n: value}, "step": [n]})
	func _at(f: int, given: Dictionary) -> void: var placed := frame.place(given); state.merge(placed.duplicate(true), true); keys.append({"f": f, "set": placed})
	func _hold(f: int, names: Array) -> void:
		var out := {}
		for ch: String in names: var n := frame.channel(ch); if state.has(n): out[n] = Own.clone(state[n])
		keys.append({"f": f, "set": out})
