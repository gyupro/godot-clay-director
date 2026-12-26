extends RefCounted
## What the motion compiler and its checks collide with: each drawable object as an oriented box on its base pivot.
## Ported from CozyClay 3.3.10 src/motion3/scene.js (AGPL-3.0-or-later).
## scene = {objects: {id: {pos, R, half, renderer, name, ancestors, ancestor_poses, grasp, glow, thin, disc}}, groups, others, people}

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const THIN := 0.045

static func mat(rows: Array) -> Basis:
	return Basis(Vector3(rows[0][0], rows[1][0], rows[2][0]), Vector3(rows[0][1], rows[1][1], rows[2][1]), Vector3(rows[0][2], rows[1][2], rows[2][2]))

## The long axis of a thin body (its two other half sizes under THIN m: a can, a bar, a handle), else -1.
static func thin_axis(h: Array) -> int:
	var long := 0
	for i in [1, 2]: if h[i] > h[long]: long = i
	for i in 3: if i != long and not h[i] < THIN: return -1
	return long

static func _rows(r: Array) -> PackedFloat64Array: return PackedFloat64Array([r[0][0], r[0][1], r[0][2], r[1][0], r[1][1], r[1][2], r[2][0], r[2][1], r[2][2]])
static func _floats(v: Array) -> Array: return v.map(func(x: Variant) -> float: return float(x))
## Where a body or a group stands and how large it is, in 64 bits as it was written: the skills write their keys from it.
static func pos64(o: Dictionary) -> Array: return o.pos64 if o.has("pos64") else V.of(o.pos)
static func rot64(o: Dictionary) -> PackedFloat64Array: return o.rot64 if o.has("rot64") else V.rows(o.R)
static func half64(o: Dictionary) -> Array: return o.half64 if o.has("half64") else V.of(o.half)
## Signed distance from p to a body (negative inside), in 64 bits.
static func distance64(p: Array, o: Dictionary) -> float:
	var r := rot64(o); var h := half64(o); var v := V.sub(p, pos64(o)); var q := [r[0] * v[0] + r[3] * v[1] + r[6] * v[2], r[1] * v[0] + r[4] * v[1] + r[7] * v[2], r[2] * v[0] + r[5] * v[1] + r[8] * v[2]]
	var a: float = absf(q[0]) - h[0]; var b: float = absf(q[1] - h[1]) - h[1]; var c: float = absf(q[2]) - h[2]
	return V.ln([maxf(a, 0.0), maxf(b, 0.0), maxf(c, 0.0)]) + minf(maxf(a, maxf(b, c)), 0.0)

## One entry from the original's JSON shape. What depends on a written size (thin, disc) is read here, before it goes to 32 bits.
static func entry(o: Dictionary) -> Dictionary:
	var h: Array = o.half; var out := {"pos": M.v3(o.pos), "R": mat(o.R), "half": M.v3(h), "pos64": _floats(o.pos), "rot64": _rows(o.R), "half64": _floats(h), "ancestors": o.get("ancestors", []), "thin": thin_axis(h),
		"disc": o.get("renderer") == "cylinder" and h[1] < THIN and minf(h[0], h[2]) >= THIN and absf(h[0] - h[2]) < 0.1 * h[0]}
	for k: String in ["name", "renderer", "grasp", "glow", "ignore"]: if o.has(k): out[k] = o[k]
	if o.has("ancestorPoses"): out.ancestor_poses = o.ancestorPoses.map(func(p: Dictionary) -> Dictionary: return {"pos": M.v3(p.pos), "R": mat(p.R), "pos64": _floats(p.pos), "rot64": _rows(p.R)})
	return out

## A scene in the original's JSON shape -> the compiler's.
static func from_json(d: Variant) -> Dictionary:
	var out := {"objects": {}, "others": {}, "people": {}}
	if not d is Dictionary: return with_groups(out)
	for id: String in d.get("objects", {}): out.objects[id] = entry(d.objects[id])
	out.others = d.get("others", {})
	for id: String in d.get("people", {}):
		var p: Dictionary = d.people[id].duplicate(); p.P = PackedFloat64Array(p.P); p.frames = int(p.frames); out.people[id] = p
	return with_groups(out)

## Fills scene.groups from the entries: {id: {pos, R, ancestors, children}}, a group having no body of its own.
static func with_groups(scene: Dictionary) -> Dictionary:
	var groups := {}
	for id: String in scene.objects:
		var up: Array = scene.objects[id].get("ancestors", []); var poses: Array = scene.objects[id].get("ancestor_poses", [])
		for i in up.size():
			var p: Dictionary = poses[i] if i < poses.size() else {"pos": Vector3.ZERO, "R": Basis()}
			var g: Dictionary = groups.get_or_add(up[i], {"pos": p.pos, "R": p.R, "pos64": pos64(p), "rot64": rot64(p), "ancestors": up.slice(i + 1), "children": []}); var child: String = up[i - 1] if i else id
			if not child in g.children: g.children.append(child)
	scene.groups = groups
	return scene

const NO_BODY := ["empty", "plane", "cutout"]

static func _r_of(o: Dictionary) -> PackedFloat64Array:
	var c := func(axis: int) -> PackedFloat64Array:
		var d := float(o.get(["rotX", "rot", "rotZ"][axis], 0.0)); var cols := [[1, 0, 0], [0, 1, 0], [0, 0, 1]].map(func(v: Array) -> Array: return [V.rx, V.ry, V.rz][axis].call(d, v)); return PackedFloat64Array([cols[0][0], cols[1][0], cols[2][0], cols[0][1], cols[1][1], cols[2][1], cols[0][2], cols[1][2], cols[2][2]])
	return V.mul(c.call(0), V.mul(c.call(1), c.call(2)))

## The scene of a list of objects as a person writes them: {id, name?, renderer? ("cube", "sphere", "cylinder", ... or "empty" for a group), pos [x, y, z] or
## x / y / z (the middle of the underside), size [w, h, d] (m), rot / rotX / rotZ (degrees), parent? (a group's id), hidden?, glow?, grasp?}. Poses are world ones.
static func from_records(list: Array) -> Dictionary:
	var by_id := {}; var out := {"objects": {}, "others": {}}
	for o: Variant in list: if o is Dictionary and o.get("id") is String: by_id[o.id] = o
	var place := func(o: Dictionary) -> Dictionary:
		var m := _r_of(o); return {"pos": o.pos if o.get("pos") is Array else [o.get("x", 0.0), o.get("y", 0.0), o.get("z", 0.0)], "R": [[m[0], m[1], m[2]], [m[3], m[4], m[5]], [m[6], m[7], m[8]]]}
	for id: String in by_id:
		var o: Dictionary = by_id[id]; var up := []; var p: Variant = by_id.get(o.get("parent"))
		if o.get("hidden"): continue
		while p != null and not p in up and not p.get("attach"): up.append(p); p = by_id.get(p.get("parent"))
		var size: Array = o.size if o.get("size") is Array else [1.0, 1.0, 1.0]; var e := {"renderer": o.get("renderer", "cube"), "ancestors": up.map(func(q: Dictionary) -> String: return q.id)}
		if o.get("grasp"): e.grasp = o.grasp
		if e.renderer in NO_BODY or not size.all(func(v: float) -> bool: return v > 0): out.others[id] = e; continue
		e.merge(place.call(o)); e.half = [size[0] / 2.0, size[1] / 2.0, size[2] / 2.0]
		if o.get("name") is String: e.name = o.name
		if up.size(): e.ancestorPoses = up.map(place)
		if o.get("glow"): e.glow = true
		out.objects[id] = e
	return from_json(out)

## A scene in any of the shapes a file may hold: a list of records, {id: record}, or the original's {objects, others, people}.
static func read(v: Variant) -> Dictionary:
	if v is Array: return from_records(v)
	if not v is Dictionary or v.is_empty(): return from_json(null)
	if v.get("objects") is Dictionary: return from_json(v) if v.objects.values().all(func(o: Variant) -> bool: return o is Dictionary and o.has("half")) else read(v.objects)
	return from_records(v.keys().map(func(id: String) -> Dictionary: return (v[id] as Dictionary).merged({"id": id}, true))) if v.values().all(func(o: Variant) -> bool: return o is Dictionary) else from_json(null)
