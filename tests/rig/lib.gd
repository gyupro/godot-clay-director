extends "res://tests/motion3/lib.gd"
## Shared by the rig tests: like the motion3 ones, with frames compared as places (m), axes (degrees) and lengths (share).   License: AGPL-3.0-or-later.

const POS := 1e-4       # m
const ANGLE := 0.01     # degrees
const SIZE := 1e-4      # share of a length

static func v3(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])

## 12 numbers: the columns x, y, z and the origin.
static func xf(a: Array) -> Transform3D: return Transform3D(Basis(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8])), Vector3(a[9], a[10], a[11]))

static func degrees(a: Vector3, b: Vector3) -> float: return rad_to_deg(atan2(a.cross(b).length(), a.dot(b)))

func near(group: String, got: Vector3, want: Vector3, what: String, tol := POS) -> void: seen(group, "p", got.distance_to(want), tol, what)

func value(group: String, got: float, want: float, tol: float, what: String) -> void: seen(group, "v", absf(got - want), tol, what)

## A bone's frame: its place, the angle of each axis and the length of each axis, so that scaled and sheared ones are compared too.
func frame(group: String, got: Transform3D, want: Transform3D, what: String, pos := POS, angle := ANGLE, size := SIZE) -> void:
	near(group, got.origin, want.origin, what, pos)
	for k in 3:
		var a := got.basis[k]; var b := want.basis[k]
		if b.length() > 1e-6: seen(group, "r", degrees(a, b), angle, "%s axis %d" % [what, k])
		seen(group, "v", absf(a.length() - b.length()) / maxf(1.0, b.length()), size, "%s axis %d" % [what, k])

## A statement that has to hold; `what` says which when it does not.
func holds(group: String, ok: bool, what: String) -> void: seen(group, "v", 0.0 if ok else INF, 0.0, what)
