extends RefCounted
## Spring secondary motion of a carried or free object: a damped pendulum hung on its anchor, stepped from frame 0.
## Ported from CozyClay 3.3.10 src/motion3/compiler/spring.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Q := preload("res://addons/godot_clay/motion3/compiler/quat.gd")
const RANGE := {"length": [0.05, 2.0], "stiffness": [0.0, 500.0], "damping": [0.0, 1.0]}
const DAMPING := 0.5
const G := 9.81
const MOST := PI / 3.0
const MIN_LENGTH := 0.05

## The resting state: swing th and rate w toward +X and +Z, and the anchor one and two frames ago.
static func rest() -> Dictionary: return {"th": Vector2.ZERO, "w": Vector2.ZERO, "p1": null, "p2": null}

static func step(state: Dictionary, p: Vector3, o: Dictionary) -> Dictionary:
	var dt: float = 1.0 / o.fps; var k: float = o.stiffness; var c: float = 2.0 * o.damping * sqrt(k); var l: float = maxf(o.length, MIN_LENGTH); var ax := 0.0; var az := 0.0
	if state.p1 != null and state.p2 != null:
		ax = (p.x - 2.0 * state.p1.x + state.p2.x) * o.fps * o.fps; az = (p.z - 2.0 * state.p1.z + state.p2.z) * o.fps * o.fps
	var w := Vector2((state.w.x + (-k * state.th.x - ax / l) * dt) / (1.0 + c * dt), (state.w.y + (-k * state.th.y - az / l) * dt) / (1.0 + c * dt))
	return {"th": state.th + w * dt, "w": w, "p1": p, "p2": state.p1}

static func options(spring: Dictionary, fps: float, fallback := MIN_LENGTH) -> Dictionary:
	var length := maxf(MIN_LENGTH, spring.get("length", fallback))
	return {"fps": fps, "stiffness": float(spring.get("stiffness", G / length)), "damping": float(spring.get("damping", DAMPING)), "length": length}

static func swing_of(state: Dictionary) -> Vector2: return state.th.clamp(Vector2(-MOST, -MOST), Vector2(MOST, MOST))

## Pose turned by swing th about its own base, in world axes.
static func swung(pose: Dictionary, th: Vector2) -> Dictionary:
	if th == Vector2.ZERO: return pose
	var out := pose.duplicate(); out.R = M.mat_from_quat(Q.qnorm(Q.qexp(Vector3(-th.y, 0, th.x)) * M.quat_from_mat(pose.R)))
	return out

## Half the longest side of the box around the corners.
static func length_of(corners: PackedVector3Array) -> float:
	if corners.is_empty(): return MIN_LENGTH
	var lo := corners[0]; var hi := corners[0]
	for c in corners: lo = lo.min(c); hi = hi.max(c)
	var size := hi - lo
	return maxf(MIN_LENGTH, size[size.max_axis_index()] / 2.0)
