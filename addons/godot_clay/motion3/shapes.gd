extends RefCounted
## The shape of a scene entry to a hand: a sphere and a cylinder are round, anything else is its oriented box.
## Ported from CozyClay 3.3.10 src/motion3/shapes.js (AGPL-3.0-or-later).

const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const EVEN := 0.05

## {kind: "sphere", r} | {kind: "cylinder", r, h} | {kind: "box"}
static func shape_of(entry: Variant) -> Dictionary:
	if entry == null or entry.get("half") == null: return {"kind": "box"}
	var h: Vector3 = entry.half; var kind: Variant = entry.get("renderer")
	if kind == "sphere":
		var r := (h.x + h.y + h.z) / 3.0
		return {"kind": "sphere", "r": r} if h[h.max_axis_index()] - h[h.min_axis_index()] <= EVEN * r else {"kind": "box"}
	if kind == "cylinder": return {"kind": "cylinder", "r": minf(h.x, h.z), "h": 2.0 * h.y}
	return {"kind": "box"}

static func _local(e: Dictionary, p: Vector3) -> Vector3: return (p - e.pos) * (e.R as Basis) - Vector3(0, e.half.y, 0)

## Signed distance of a point given in the shape's own frame (origin at its centre).
static func _at(s: Dictionary, half: Vector3, q: Vector3) -> float:
	if s.kind == "sphere": return q.length() - s.r
	if s.kind == "cylinder":
		var radial: float = sqrt(q.x * q.x + q.z * q.z) - s.r; var axial: float = absf(q.y) - s.h / 2.0
		return Vector2(maxf(radial, 0), maxf(axial, 0)).length() + minf(maxf(radial, axial), 0)
	var d := q.abs() - half
	return d.max(Vector3.ZERO).length() + minf(maxf(d.x, maxf(d.y, d.z)), 0)

static func signed_distance(e: Dictionary, p: Vector3) -> float: return _at(shape_of(e), e.half, _local(e, p))

static func normal_at(e: Dictionary, p: Vector3) -> Vector3:
	var s := shape_of(e); var b: Basis = e.R
	if s.kind == "box": return G.box_normal(p, e)
	var q := _local(e, p)
	if s.kind == "sphere": return b * (q / q.length()) if q.length() > 1e-9 else b * Vector3.UP
	var rq := sqrt(q.x * q.x + q.z * q.z); var radial: float = rq - s.r; var axial: float = absf(q.y) - s.h / 2.0
	var out := Vector3(q.x / rq, 0, q.z / rq) if rq > 1e-9 else Vector3.RIGHT; var cap := Vector3(0, -1.0 if q.y < 0 else 1.0, 0)
	var n := (out if radial > axial else cap) if radial <= 0 and axial <= 0 else out * maxf(radial, 0) + cap * maxf(axial, 0)
	return b * (n / n.length() if n.length() > 1e-9 else out)

static func closest_point(e: Dictionary, p: Vector3) -> Vector3: return p - normal_at(e, p) * signed_distance(e, p)

## How far a chain of capsules (points, `radius`) goes into the entry's shape: positive is the depth of its skin inside.
static func chain_depth(e: Dictionary, points: PackedVector3Array, radius: float) -> float:
	var s := shape_of(e); var near := INF; var half: Vector3 = e.half; var a := _local(e, points[0])
	for i in range(1, points.size()):
		var b := _local(e, points[i]); var d := b - a
		for k in 9: near = minf(near, _at(s, half, a + d * (k / 8.0)))
		a = b
	return radius - near

static func capsule_depth(e: Dictionary, a: Vector3, b: Vector3, radius: float) -> float: return chain_depth(e, PackedVector3Array([a, b]), radius)
