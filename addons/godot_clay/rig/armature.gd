extends RefCounted
## A skeleton as plain data, edited with the tools of Blender's edit mode. License: AGPL-3.0-or-later (godot_clay).
##
##   var a := Armature.new(); a.add("hips", Vector3(0, 1, 0), Vector3(0, 1.2, 0)); a.extrude("hips", Vector3(0, 1.5, 0)); a.rest("hips")
##
## Metres and degrees, Y up, facing +Z, +X on the character's left. A bone is {name, head, tail, roll, parent ("" = none), connected} and, for the envelope
## weights, {head_radius, tail_radius, envelope}. Its own axes are Blender's: Y along the bone, X and Z turned about it by the roll, whose zero is the
## shortest turn from "straight back" (-Z here, +Y there): a bone keeps the number it has in Blender.
## Nothing is done halfway: a tool that cannot do what is asked changes nothing, returns "" or false and says why in `error`.

const LEAST := 1e-6       # a bone shorter than this has no direction (m)
const RADII := {"head_radius": 0.1, "tail_radius": 0.05, "envelope": 0.25}
const FORWARD := 2.5e-4   # so near to straight forward (sine) the shortest turn has no side of its own: half a turn about the up axis is taken

var bones: Array[Dictionary] = []
var object := Transform3D()     # where the armature stands in the world
var error := ""
var _at := {}                   # name -> index, made again after every change

## The armature of a list of such bones as they are, for check() to judge; what is left out gets its usual value.
static func from(list: Array) -> RefCounted:
	var a: RefCounted = load("res://addons/godot_clay/rig/armature.gd").new()
	for b: Dictionary in list:
		var o := {"name": "", "head": Vector3.ZERO, "tail": Vector3.ZERO, "roll": 0.0, "parent": "", "connected": false}; o.merge(RADII); o.merge(b, true)
		for k: String in ["head", "tail"]: if o[k] is Array: o[k] = Vector3(o[k][0], o[k][1], o[k][2])
		a.bones.append(o)
	a._index(); return a

func copy() -> RefCounted:
	var a := from(bones); a.object = object; return a

func size() -> int: return bones.size()
func names() -> PackedStringArray: return PackedStringArray(bones.map(func(b: Dictionary) -> String: return b.name))
func at(bone: String) -> int: return _at.get(bone, -1)
func has(bone: String) -> bool: return _at.has(bone)
func bone(called: String) -> Dictionary: return bones[_at[called]]
func parent_of(i: int) -> int: return _at.get(bones[i].parent, -1)
func length(called: String) -> float: var b := bone(called); return (b.tail - b.head).length()
func children(called: String) -> PackedStringArray: return PackedStringArray(bones.filter(func(b: Dictionary) -> bool: return b.parent == called).map(func(b: Dictionary) -> String: return b.name))

## The bone and everything under it, parents first.
func under(called: String) -> PackedStringArray:
	var out := PackedStringArray([called]); var i := 0
	while i < out.size(): out.append_array(children(out[i])); i += 1
	return out

## Indices, parents before children.
func order() -> PackedInt32Array:
	var out := PackedInt32Array(); var kids := []; kids.resize(bones.size()); var next := []
	for i in bones.size(): kids[i] = []
	for i in bones.size():
		var p := parent_of(i)
		if p < 0: next.append(i)
		else: kids[p].append(i)
	while next:
		var i: int = next.pop_front(); out.append(i); next.append_array(kids[i])
	return out

func _index() -> void:
	_at = {}
	for i in bones.size(): if not _at.has(bones[i].name): _at[bones[i].name] = i

func _refuse(why: String) -> bool: error = why; return false

func _know(called: String) -> bool: return true if _at.has(called) else _refuse("no bone \"%s\"" % called)

## A name nobody has yet: arm, arm.001, arm.002.
func free_name(wish: String) -> String:
	if not _at.has(wish): return wish
	var stem := _split(wish)[0] as String; var i := 1
	while _at.has("%s.%03d" % [stem, i]): i += 1
	return "%s.%03d" % [stem, i]

# ---- the tools ------------------------------------------------------------------------------------------------------
## A new bone; returns the name it got. connected: its head goes to the parent's tail.
func add(called: String, head: Vector3, tail: Vector3, roll := 0.0, parent := "", connected := false) -> String:
	error = ""
	if called == "": _refuse("a bone needs a name"); return ""
	if parent != "" and not _know(parent): return ""
	if parent != "" and connected: head = bone(parent).tail
	if not (head.is_finite() and tail.is_finite() and is_finite(roll)): _refuse("bone \"%s\": a number that is none" % called); return ""
	if head.distance_to(tail) < LEAST: _refuse("bone \"%s\" has no length" % called); return ""
	var b := {"name": free_name(called), "head": head, "tail": tail, "roll": roll, "parent": parent, "connected": connected and parent != ""}; b.merge(RADII)
	bones.append(b); _index(); return b.name

## A bone that grows out of another's tail; its roll follows the shortest turn from the old direction to the new one.
func extrude(from_bone: String, tail: Vector3) -> String:
	error = ""
	if not _know(from_bone): return ""
	var b := bone(from_bone); var z := rest(from_bone).basis.z
	var made := add(from_bone, b.tail, tail, 0.0, from_bone, true)
	if made: roll_to(made, Basis(Quaternion((b.tail - b.head).normalized(), (tail - b.tail).normalized())) * z)
	return made

## Cuts a bone into cuts + 1 equal ones. The first keeps the name, the last keeps the children.
func subdivide(called: String, cuts := 1) -> PackedStringArray:
	error = ""; var out := PackedStringArray()
	if not _know(called): return out
	if cuts < 1: _refuse("bone \"%s\": at least one cut" % called); return out
	var b := bone(called); var head: Vector3 = b.head; var tail: Vector3 = b.tail; var kids := children(called); var n := cuts + 1; out.append(called)
	if head.distance_to(tail) / n < LEAST: _refuse("bone \"%s\" is too short for %d cuts" % [called, cuts]); return PackedStringArray()
	b.tail = head.lerp(tail, 1.0 / n)
	for i in range(1, n):
		out.append(add(called, head.lerp(tail, float(i) / n), head.lerp(tail, float(i + 1) / n), b.roll, out[-1], true))
	bone(out[-1]).tail = tail
	for k in kids: bone(k).parent = out[-1]
	return out

## Copies the named bones to the other side (x -> -x), over the bones that are there already. Bones without a side in their name stay as they are.
func symmetrize(list: PackedStringArray) -> PackedStringArray:
	error = ""; var out := PackedStringArray()
	for n in list: if not _know(n): return out
	var pairs := []
	for n in list: if flip_name(n) != n: pairs.append([n, flip_name(n)])
	for p: Array in pairs:
		if not _at.has(p[1]): bones.append(bone(p[0]).duplicate()); bones[-1].name = p[1]; _index()
	for p: Array in pairs:
		var a := bone(p[0]); var b := bone(p[1]); var other := flip_name(a.parent) if a.parent != "" else ""
		b.merge(a, true); b.name = p[1]; b.head = (a.head as Vector3) * Vector3(-1, 1, 1); b.tail = (a.tail as Vector3) * Vector3(-1, 1, 1); b.roll = -a.roll
		if _at.has(other): b.parent = other
		if b.connected and (bone(b.parent).tail as Vector3).distance_to(b.head) > LEAST: b.connected = false
		out.append(p[1])
	return out

## keep_offset: the child stays where it is. Otherwise it is connected: it moves, with all that hangs on it, until its head is on the parent's tail.
func set_parent(child: String, parent: String, keep_offset := true) -> bool:
	error = ""
	if not _know(child): return false
	var b := bone(child)
	if parent == "": b.parent = ""; b.connected = false; return true
	if not _know(parent): return false
	if parent in under(child): return _refuse("bone \"%s\" cannot hang on \"%s\", which hangs on it" % [child, parent])
	if not keep_offset:
		var by: Vector3 = bone(parent).tail - b.head
		for n in under(child): var k := bone(n); k.head += by; k.tail += by
	b.connected = not keep_offset; b.parent = parent
	return true

func set_roll(called: String, degrees: float) -> bool:
	error = ""
	if not _know(called): return false
	bone(called).roll = degrees; return true

## Turns the bone about itself until its Z axis looks towards the vector as well as it can.
func roll_to(called: String, vector: Vector3) -> bool:
	error = ""
	if not _know(called): return false
	var b := bone(called); var y: Vector3 = (b.tail - b.head).normalized(); var side := vector - y * vector.dot(y)
	if side.length() < 1e-6 * vector.length() or vector.length() < 1e-12: return _refuse("bone \"%s\" points along that vector" % called)
	var z := basis_of(y, 0.0).z
	b.roll = rad_to_deg(atan2(z.cross(side).dot(y), z.dot(side))); return true

## The children go to the removed bone's parent and stay where they are.
func remove(called: String) -> bool:
	error = ""
	if not _know(called): return false
	var b := bone(called)
	for k in children(called): var c := bone(k); c.parent = b.parent; c.connected = false
	bones.remove_at(_at[called]); _index(); return true

func rename(called: String, to: String) -> String:
	error = ""
	if not _know(called) or to == "": return ""
	if called == to: return to
	var n := free_name(to)
	for k in children(called): bone(k).parent = n
	bone(called).name = n; _index(); return n

# ---- frames ---------------------------------------------------------------------------------------------------------
## The bone's rest frame in the armature's space.
func rest(called: String) -> Transform3D: return rest_at(_at[called])
func rest_at(i: int) -> Transform3D: var b := bones[i]; return Transform3D(basis_of(b.tail - b.head, b.roll), b.head)
func rests() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in bones.size(): out.append(rest_at(i))
	return out

## The rest frame in the parent's (or the armature's, for a bone without one): what Skeleton3D calls the bone's rest.
func rest_local(i: int) -> Transform3D:
	var p := parent_of(i); return rest_at(i) if p < 0 else rest_at(p).affine_inverse() * rest_at(i)

## The axes of a bone in direction d: the shortest turn from -Z to d, then the roll about d.
static func basis_of(d: Vector3, roll: float) -> Basis:
	var l := sqrt(float(d.x) * d.x + float(d.y) * d.y + float(d.z) * d.z); var x := d.x / l; var y := d.y / l; var z := d.z / l; var flat := x * x + y * y
	var bx := Vector3(-1, 0, 0); var bz := Vector3(0, 1, 0)
	if z < 0.0 or flat > FORWARD * FORWARD:
		var t := 1.0 - z if z < 0.5 else flat / (1.0 + z)      # 1 - z without losing digits
		bx = Vector3(1.0 - x * x / t, -x * y / t, x); bz = Vector3(-x * y / t, 1.0 - y * y / t, y)
	var c := cos(deg_to_rad(roll)); var s := sin(deg_to_rad(roll))
	return Basis(bx * c - bz * s, Vector3(x, y, z), bx * s + bz * c)

# ---- judging --------------------------------------------------------------------------------------------------------
## What makes this no skeleton, a line for each; [] when it is one.
func check() -> Array:
	var out := []; var seen := {}
	for b in bones:
		var n: String = b.name
		if n == "": out.append("a bone without a name")
		elif seen.has(n): out.append("two bones are called \"%s\"" % n)
		seen[n] = true
		if not ((b.head as Vector3).is_finite() and (b.tail as Vector3).is_finite() and is_finite(b.roll)): out.append("bone \"%s\": a number that is none" % n)
		elif (b.head as Vector3).distance_to(b.tail) < LEAST: out.append("bone \"%s\" has no length" % n)
		if b.parent == "": continue
		if not _at.has(b.parent): out.append("bone \"%s\" hangs on \"%s\", which is not there" % [n, b.parent]); continue
		if b.connected and (bone(b.parent).tail as Vector3).distance_to(b.head) > 1e-4: out.append("bone \"%s\" is connected but does not start at the tail of \"%s\"" % [n, b.parent])
		var up: String = b.parent; var steps := 0
		while up != "" and up != n and _at.has(up) and steps <= bones.size(): up = bone(up).parent; steps += 1
		if up == n: out.append("bone \"%s\" hangs on itself (by \"%s\")" % [n, b.parent])
	return out

# ---- names of the two sides -----------------------------------------------------------------------------------------
## [stem, number] of "arm.L.001": ["arm.L", ".001"].
static func _split(n: String) -> Array:
	var dot := n.rfind("."); var tail := n.substr(dot + 1)
	return [n.substr(0, dot), n.substr(dot)] if dot > 0 and tail != "" and tail.is_valid_int() and not tail[0] in "+-" else [n, ""]

## The name on the other side, or the same name when it has none: .L .R _l _r at either end, Left and Right at either end, before a number like .001.
## Blender does the same; only what stands before a colon ("rig:LeftArm") is passed over here and stops it there.
static func flip_name(n: String) -> String:
	var colon := n.rfind(":"); var lead := n.substr(0, colon + 1); var parts := _split(n.substr(colon + 1)); var s: String = parts[0]; var end: String = lead + "|" + parts[1]
	const SWAP := {"l": "r", "r": "l", "L": "R", "R": "L"}
	if s.length() >= 3:
		if s[-1] in SWAP and s[-2] in ".-_ ": s = s.left(-1) + SWAP[s[-1]]; return end.replace("|", s)
		if s[0] in SWAP and s[1] in ".-_ ": s = SWAP[s[0]] + s.substr(1); return end.replace("|", s)
	for pair: Array in [["right", "left"], ["left", "right"]]:
		var w: String = pair[0]; var o: String = pair[1]
		if s.length() <= 5: break
		if s.to_lower().begins_with(w): return end.replace("|", _like(s.left(w.length()), o) + s.substr(w.length()))
		if s.to_lower().ends_with(w): return end.replace("|", s.left(-w.length()) + _like(s.right(w.length()), o))
	return n

static func _like(model: String, word: String) -> String:
	if model[1] == model[1].to_upper(): return word.to_upper()
	return word.capitalize() if model[0] == model[0].to_upper() else word
