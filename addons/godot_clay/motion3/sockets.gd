extends RefCounted
## Grasp sockets: where and how a hand takes hold of an object. Ported from CozyClay 3.3.10 src/motion3/sockets.js
## (AGPL-3.0-or-later). A socket: {name, owner, at, axis, from, thumb, radius, rim, normal}, what it lacks being null.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const AXES: Array[Vector3] = [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)]
## A support hold's palm slides down between these gaps under the box, and rises this many frames before it lands.
const SUPPORT_CLEAR := 0.03
const SUPPORT_SLIDE := 0.1
const SUPPORT_LEAD := 6
const SUPPORT_MARGIN := 0.06
const SUPPORT_SKIN := 0.002

static func _flat(v: Vector3, n: Vector3) -> Vector3: return v - n * v.dot(n)
static func _any(n: Vector3) -> Vector3: return Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT

static func _own(scene: Dictionary, owner: String, prefix: String, out: Array) -> void:
	var grasp: Variant = scene.objects.get(owner, {}).get("grasp")
	if grasp == null: grasp = scene.get("others", {}).get(owner, {}).get("grasp")
	if not grasp is Dictionary: return
	for name: String in grasp:
		var g: Dictionary = grasp[name]; var s := {"name": prefix + name, "owner": owner, "radius": g.get("radius"), "rim": g.get("rim")}
		for k: String in ["at", "axis", "from", "thumb", "normal"]: s[k] = M.v3(g[k]) if g.get(k) != null else null
		out.append(s)

## Every socket of a body or group: the record's own by name, a part's as "<part>.<name>", a thin part's derived one by the part id.
static func sockets_of(scene: Dictionary, id: String) -> Array:
	var out := []; _own(scene, id, "", out)
	for part: String in Obj.parts_of(scene, id):
		if part != id: _own(scene, part, part + ".", out)
		var e: Dictionary = scene.objects[part]; var h: Vector3 = e.half; var long: int = e.thin
		var s := {"name": part, "owner": part, "at": Vector3(0, h.y, 0), "axis": null, "from": null, "thumb": null, "radius": null, "rim": null, "normal": null}
		if long >= 0: s.axis = AXES[long]; s.radius = minf(h[(long + 1) % 3], h[(long + 2) % 3]); out.append(s)
		elif e.disc: s.rim = h.x; s.normal = AXES[1]; out.append(s)
	return out

static func socket_named(scene: Dictionary, id: String, name: String) -> Variant:
	for s: Dictionary in sockets_of(scene, id): if s.name == name: return s
	return null

## A socket in world space on its owner's pose: {p, axis, from, thumb, radius, rim, normal}.
static func socket_world(s: Dictionary, pose: Dictionary) -> Dictionary:
	var at: Variant = s.get("at"); var out := {"p": pose.pos + pose.R * (at if at != null else Vector3.ZERO), "radius": s.get("radius"), "rim": s.get("rim")}
	for k: String in ["axis", "from", "thumb", "normal"]: out[k] = M.norm(pose.R * s[k]) if s.get(k) != null else null
	return out

## The point of a rim socket nearest q and the rim's direction there.
static func rim_point(w: Dictionary, q: Vector3) -> Dictionary:
	var v := _flat(q - w.p, w.normal); var r := M.norm(v if v.length() > 1e-6 else _flat(_any(w.normal), w.normal))
	return {"p": w.p + r * w.rim, "axis": M.norm((w.normal as Vector3).cross(r))}

## The outward normal of the face nearest p of the boxes {pos, R, half}, or null.
static func face_from(boxes: Array, p: Vector3) -> Variant:
	var best: Variant = null; var least := INF
	for b: Dictionary in boxes:
		var r: Basis = b.R; var q: Vector3 = (p - (b.pos + r * Vector3(0, b.half.y, 0))) * r; var out: Vector3 = q.abs() - b.half; var i := out.max_axis_index()
		if out[i] < least: least = out[i]; best = r[i] * (-1.0 if q[i] < 0 else 1.0)
	return best

## The side face of a support hold on half sizes `half`: {axis, sign, at}; lateral and shoulder in the body's axes.
static func support_face(half: Vector3, lateral: Vector3, shoulder: Vector3) -> Dictionary:
	var best := {}
	for axis: int in [0, 2]: for sg: float in [1.0, -1.0]: if best.is_empty() or sg * lateral[axis] > best.score: best = {"axis": axis, "sign": sg, "score": sg * lateral[axis]}
	var t: int = 2 - best.axis; var room := maxf(0.0, half[t] - SUPPORT_MARGIN); var at := Vector3.ZERO
	at[best.axis] = best.sign * (half[best.axis] + SUPPORT_SKIN); at[t] = clampf(shoulder[t], -room, room)
	return {"axis": best.axis, "sign": best.sign, "at": at}

static func support_height(low: float, press: float, gap: float) -> float:
	var t := clampf(gap / SUPPORT_SLIDE, 0.0, 1.0); return maxf(low + maxf(0.0, SUPPORT_CLEAR - gap), press + (low - press) * (t * t * (3.0 - 2.0 * t)))

static func bottom_points(pose: Dictionary, half: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for x in [-1, 0, 1]: for z in [-1, 0, 1]: out.append(pose.pos + pose.R * Vector3(x * half.x, 0, z * half.z))
	return out

## The highest point of a base-pivot box.
static func top_of(b: Dictionary, h: Vector3) -> float:
	var r: Basis = b.R; return b.pos.y + r.y.y * h.y + absf(r.x.y) * h.x + absf(r.y.y) * h.y + absf(r.z.y) * h.z

## How far points (a body's bottom) stand above what is under them: {gap, on: the body's id or null for the ground}.
static func gap_under(scene: Dictionary, own: Array, pts: PackedVector3Array, bodies: Dictionary) -> Dictionary:
	var bottom := INF
	for p in pts: bottom = minf(bottom, p.y)
	var gap := bottom; var on: Variant = null
	for oid: String in bodies:
		var e: Variant = scene.objects.get(oid); var b: Dictionary = bodies[oid]
		if oid in own or e == null or b.get("R") == null: continue
		if top_of(b, e.half) > bottom + 0.005: continue
		var box := {"pos": b.pos, "R": b.R, "half": e.half}
		for p in pts:
			var d := G.sd_box(p, box)
			if d < gap: gap = d; on = oid
	return {"gap": maxf(0.0, gap), "on": on}

static func socket_distance(w: Dictionary, q: Vector3) -> float:
	var v: Vector3 = q - w.p
	if w.rim != null: var r: float = _flat(v, w.normal).length() - w.rim; var up := v.dot(w.normal); return sqrt(up * up + r * r)
	return _flat(v, w.axis).length() if w.axis != null else v.length()

## fwd made perpendicular to v; any perpendicular when it runs along v.
static func _across(fwd: Vector3, v: Vector3) -> Vector3:
	var d := _flat(fwd, v); return M.norm(d if d.length() > 1e-3 else _flat(_any(v), v))

## The palm frame (columns d, l, n) a grasp takes on world socket w, the forearm along fwd, the body turned yaw degrees.
static func socket_palm(side: String, w: Dictionary, type: String, fwd: Vector3, yaw := 0.0) -> Basis:
	var right := side == "Right"; var sg := 1.0 if right else -1.0; var from: Variant = w.get("from"); var axis: Variant = w.get("axis"); var down: Variant = w.get("down")
	# a support hold: the palm against the face, the fingers down it toward the bottom edge
	if type == "support" and from != null and down != null and _flat(down, from).length() > 1e-3:
		var ns: Vector3 = from * sg; var ds := M.norm(_flat(down, ns)); return Basis(ds, ns.cross(ds), ns)
	if axis != null and type != "palm" and not (from != null and _flat(axis, from).length() < 1e-3):
		var thumb: Variant = w.get("thumb")
		if from != null:
			var nf: Vector3 = from * sg; var l0 := M.norm(_flat(axis, nf)); var pick := func(l: Vector3) -> float: return l.dot(thumb) if thumb != null else l.cross(nf).dot(fwd)
			var lf := l0 if pick.call(l0) >= pick.call(-l0) else -l0
			return Basis(lf.cross(nf), lf, nf)
		var da := _across(fwd, axis); var medial := M.ry(yaw) * Vector3(sg, 0, 0); var vy := absf(da.y)
		var want: Vector3 = thumb if thumb != null else _flat(Vector3(0, 1.0 - vy, 0) + medial * vy, da); var la := M.norm(_flat(axis, da))
		if la.dot(want) < 0: la = -la
		return Basis(da, la, da.cross(la))
	var n: Vector3 = (from if from != null else -fwd) * sg; var d := _across(fwd, n)
	return Basis(d, n.cross(d), n)
