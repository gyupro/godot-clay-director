extends RefCounted
## CozyClay 3.3's figures, drawn by hand instead of read from a file, so a take can be shown without any model file: `cube` (the default: a cube head with bar
## eyes, stacked boxes, a dark sole), `block` (a drawing-class blockout), `box`, `capsule`, `stick`, and the jointed mannequins `man` and `woman`.
## Each look is a list of parts {joint, geo, tone, hand?, ink?}: geo in rest world space (metres, T-pose, facing +Z), three's winding; tone: "body", "dark",
## "sole", "eye", "line"; hand: [side, "open" | "fist"]; ink: whether its edges are drawn as lines; marks: extra lines as pairs of points.
## Ported from CozyClay 3.3.10 src/lowvis/looks (AGPL-3.0-or-later). rig_model.gd hangs the parts on the bones of a rig.

const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")
const Hull := preload("res://addons/godot_clay/look/sculpt_loft.gd")
const J := preload("res://addons/godot_clay/motion3/figure/joints.gd")
const Mannequin := preload("res://addons/godot_clay/motion3/figure/mannequin.gd")
const UP := Vector3.UP
const OUT := Vector3.RIGHT
const FRONT := Vector3.BACK          # +Z: the way the figure faces

const NAMES := ["cube", "block", "box", "capsule", "stick", "man", "woman"]
const DEFAULT := "cube"
## The body a look stands for, as a share of the rig's own (1.82 m), and how tall it stands with the arms down at the rig's own body (m).
const BODY := {"cube": 0.943}
const STANDS := {"block": 1.7385, "box": 1.8104, "capsule": 1.8111, "stick": 1.8046, "man": 1.7679, "woman": 1.7635, "cube": 1.7524}
const GREY := "#c2c6c8"
const TINT := "#c9b7a4"

static func parts(look: String) -> Array:
	match look:
		"block": return _block(MAN)
		"box": return _box()
		"capsule": return _capsules()
		"stick": return _stick()
		"man", "woman": return Mannequin.parts(look)
	return _cube(CUBE)

static func _lean(base: String, tint: Color, k: float) -> Color: return Color(base).srgb_to_linear().lerp(tint.srgb_to_linear(), k).linear_to_srgb()
static func _dim(c: Color, k: float) -> Color: var l := c.srgb_to_linear(); return Color(l.r * k, l.g * k, l.b * k).linear_to_srgb()

## The colours of a look's tones for a character's tint; colour (or null): the character's own colour, which only the block look wears whole.
static func colours(look: String, tint := Color(TINT), colour: Variant = null) -> Dictionary:
	match look:
		"block": return {"body": colour if colour is Color else _lean(GREY, tint, 0.12), "dark": _lean("#45484b", tint, 0.06), "ink": Color("#4b4e51"), "roughness": 0.8}
		"man", "woman": return {"body": _lean(GREY, tint, 0.12), "dark": _lean("#45484b", tint, 0.06), "line": _lean(GREY, tint, 0.12), "roughness": 0.7}
		"box", "capsule": return {"body": tint, "dark": _dim(tint, 0.42), "roughness": 0.66}
		"stick": return {"body": _dim(tint, 0.7), "dark": _dim(tint, 0.3), "roughness": 1.0}
	return {"body": Color("#f4f4f2"), "sole": Color("#0b1c52"), "eye": Color("#050508"), "ink": Color("#0a1a50"), "roughness": 0.8}

# ------------------------------------------------------------------ solids
static func _moved(g: G.Geo, t: Transform3D) -> G.Geo:
	g.pos = t * g.pos
	var n := t.basis.inverse().transposed()
	for i in g.nor.size(): g.nor[i] = G.normalize0(n * g.nor[i])
	return g
static func block_at(centre: Vector3, size: Vector3) -> G.Geo: return _moved(G.to_non_indexed(G.box(size.x, size.y, size.z, 1, 1, 1)), Transform3D(Basis(), centre))
static func hull(points: Array) -> G.Geo:
	var g := G.Geo.new()
	for t: Array in Hull.hull_triangles(points): var n: Vector3 = (t[1] - t[0]).cross(t[2] - t[0]).normalized(); for p: Vector3 in t: g.pos.append(p); g.nor.append(n)
	return g
static func ball(centre: Vector3, r: float) -> G.Geo: return _moved(G.to_non_indexed(G.sphere(r, 24, 16)), Transform3D(Basis(), centre))
## The turn from +Y onto a -> b (three's setFromUnitVectors).
static func onto(dir: Vector3) -> Basis:
	var d := dir.normalized(); var r := UP.dot(d) + 1.0
	return Basis(Quaternion(0, 0, 1, 0)) if r < 1e-12 else Basis(Quaternion(UP.z * d.y - UP.y * d.z + UP.y * d.z * 2.0 - UP.z * d.y * 2.0, 0.0, -d.x, r).normalized())
static func rod(a: Vector3, b: Vector3, r0: float, r1: float, sides := 24) -> G.Geo: return _moved(G.to_non_indexed(G.cylinder(r1, r0, a.distance_to(b), sides, 1)), Transform3D(onto(b - a), (a + b) * 0.5))

## The corners of a rectangle s = (w, d) around c, square to `axis`: w runs along `side`, d across it.
static func _ring(c: Vector3, s: Vector2, axis: Vector3, side: Vector3) -> Array:
	var u := (side - axis * side.dot(axis)).normalized(); var f := u.cross(axis); return [[-1, -1], [1, -1], [1, 1], [-1, 1]].map(func(k: Array) -> Vector3: return c + u * (k[0] * s.x / 2.0) + f * (k[1] * s.y / 2.0))
static func taper(a: Vector3, b: Vector3, sa: Vector2, sb: Vector2, side := OUT, axis := Vector3.ZERO) -> G.Geo: return loft_box([[a, sa], [b, sb]], side, axis)[0]

## A stack of rectangles joined by flat walls: rings [[centre, (w, d)], ...]. Answers [geo, the middle line of the front walls as pairs of points].
static func loft_box(rings: Array, side := OUT, axis := Vector3.ZERO) -> Array:
	var a := (axis if axis != Vector3.ZERO else rings[-1][0] - rings[0][0] as Vector3).normalized(); var u := (side - a * side.dot(a)).normalized(); var f := u.cross(a); var g := G.Geo.new()
	var corners := rings.map(func(r: Array) -> Array: return _ring(r[0], r[1], a, side))
	var quad := func(p: Vector3, q: Vector3, r: Vector3, t: Vector3, inside: Vector3) -> void:
		var out := (q - p).cross(r - p).dot((p + r) * 0.5 - inside) >= 0.0
		for v: Vector3 in ([p, q, r, p, r, t] if out else [p, r, q, p, t, r]): g.pos.append(v)
	for i in rings.size() - 1:
		var inside: Vector3 = (rings[i][0] + rings[i + 1][0]) * 0.5
		for k in 4: quad.call(corners[i][k], corners[i][(k + 1) % 4], corners[i + 1][(k + 1) % 4], corners[i + 1][k], inside)
	quad.call(corners[0][0], corners[0][1], corners[0][2], corners[0][3], rings[1][0]); quad.call(corners[-1][0], corners[-1][1], corners[-1][2], corners[-1][3], rings[-2][0]); G.compute_normals(g)
	var front := rings.map(func(r: Array) -> Vector3: return r[0] + f * (r[1].y / 2.0 + 0.001)); var line := []
	for i in rings.size() - 1: line.append_array([front[i], front[i + 1]])
	return [g, line]

# ------------------------------------------------------------------ the two hands of the block look
const PALM := 0.019
const KNUCKLE := 0.1
const BREADTH := 0.043

## The half-closed hand: a palm block, the four fingers as one block bent 55 degrees toward the palm, a thumb. at(u, t, z) places a point of the hand.
static func mitten(at: Callable, start: float) -> Array:
	var curl := deg_to_rad(55.0); var fingers := 0.06
	var section := func(u: float, t: float, du: float, dt: float, h: float, b: float) -> Array:
		var out := []
		for i: int in [-1, 1]: for j: int in [-1, 1]: out.append(at.call(u + i * h * du, t + i * h * dt, j * b))
		return out
	var knuckle: Array = section.call(KNUCKLE, 0.0, sin(curl / 2), cos(curl / 2), PALM / cos(curl / 2), BREADTH - 0.001)
	return [hull(section.call(start, 0.0, 0.0, 1.0, PALM, BREADTH) + knuckle), hull(knuckle + section.call(KNUCKLE + fingers * cos(curl), -fingers * sin(curl), sin(curl), cos(curl), 0.014, 0.036)),
		taper(at.call(0.045, -0.006, 0.036), at.call(0.095, -0.022, 0.042), Vector2(0.024, 0.024), Vector2(0.019, 0.02), UP)]

## The fist: one block whose side view is the closed hand, and the thumb laid across the curled fingers.
static func fist(at: Callable, start: float) -> Array:
	var side := [[start, PALM], [KNUCKLE, PALM + 0.003], [KNUCKLE + 0.008, 0.004], [KNUCKLE + 0.004, -0.034], [0.084, -0.052], [0.048, -0.05], [start + 0.008, -0.026], [start, -PALM]]; var pts := []
	for s: Array in side: pts.append(at.call(s[0], s[1], BREADTH)); pts.append(at.call(s[0], s[1], -BREADTH))
	return [hull(pts), taper(at.call(0.062, -0.028, 0.046), at.call(0.094, -0.05, 0.006), Vector2(0.022, 0.024), Vector2(0.018, 0.02), UP)]

# ------------------------------------------------------------------ cube
const CUBE := {"head": [0.2095, 0.224, 0.2023], "head_bottom": 1.535, "neck": [1.48, 1.535], "chest": [0.28, 0.21, 0.2], "arm_top": 0.152, "arm_lift": 0.04, "upper_arm": [Vector2(0.07, 0.07), Vector2(0.062, 0.064)],
	"fore_arm": [Vector2(0.058, 0.06), Vector2(0.085, 0.082)], "elbow_gap": 0.01, "wrist_gap": 0.01, "gap": 0.018}

static func _slab(a: Vector3, b: Vector3, sa: Vector2, sb: Vector2, side := OUT) -> G.Geo: var axis := (b - a).normalized(); return hull(_ring(a, sa, axis, side) + _ring(b, sb, axis, side))

## A flat upright bar with round ends (an eye), facing +Z around `c`; cut into the same triangles as the original's: what is measured on the skin counts
## its corners.
static func _bar(c: Vector3, w: float, l: float) -> G.Geo:
	var r := w / 2; var h := l / 2 - r; var rim := [Vector3(-r, -h, 0)]; var g := G.Geo.new(); var ring := [0]; var k := 0
	for i in 49: var a := PI - PI * i / 48.0; rim.append(Vector3(cos(a) * r, h + sin(a) * r, 0))
	for i in 48: var a := -PI * i / 48.0; rim.append(Vector3(cos(a) * r, -h + sin(a) * r, 0))
	for i in range(rim.size() - 1, 0, -1): ring.append(i)
	# ears are clipped round and round, every second corner
	while ring.size() > 2:
		var n := ring.size()
		for i: int in [ring[(k - 1 + n) % n], ring[k], ring[(k + 1) % n]]: g.pos.append(c + rim[i]); g.nor.append(FRONT)
		ring.remove_at(k); k = (k + 1) % (n - 1)
	return g

static func _cube(S: Dictionary) -> Array:
	var out := []; var gap: float = S.gap; var add := func(joint: String, geo: G.Geo, tone := "body", hand := []) -> void: out.append({"joint": joint, "geo": geo, "tone": tone, "hand": hand, "ink": tone == "body"})
	var H: Array = S.head; var y: float = S.head_bottom + H[1] / 2; var C: Array = S.chest; add.call("Head", block_at(Vector3(0, y, 0), Vector3(H[0], H[1], H[2])))
	for i: int in [-1, 1]: add.call("Head", _bar(Vector3(i * 0.29 * H[0], y + H[1] / 2 - 0.4 * H[1], H[2] / 2 + 0.002), 0.08 * H[0], 0.36 * H[1]), "eye")
	add.call("Neck", block_at(Vector3(0, (S.neck[0] + S.neck[1]) / 2, -0.03), Vector3(0.1, S.neck[1] - S.neck[0], 0.1))); add.call("Spine2", block_at(Vector3(0, 1.375, -0.02), Vector3(C[0], C[1], C[2])))
	add.call("Spine", block_at(Vector3(0, 1.195, 0), Vector3(0.26, 0.11, 0.17))); add.call("Hips", block_at(Vector3(0, 1.07, 0.01), Vector3(0.22, 0.1, 0.16)))
	for side: String in ["Left", "Right"]:
		var k := 1.0 if side == "Left" else -1.0; var elbow := J.rest(side + "ForeArm"); var wrist := J.rest(side + "Hand"); var knee := J.rest(side + "Leg"); var ankle := J.rest(side + "Foot"); var x := J.rest(side + "UpLeg").x
		add.call(side + "Arm", _slab(Vector3(k * S.arm_top, elbow.y + S.arm_lift, elbow.z), elbow - OUT * k * S.elbow_gap, S.upper_arm[0], S.upper_arm[1], UP)); add.call(side + "ForeArm", _slab(elbow + OUT * k * S.elbow_gap, wrist - OUT * k * S.wrist_gap, S.fore_arm[0], S.fore_arm[1], UP))
		var at := func(u: float, t: float, z := 0.0) -> Vector3: return wrist + Vector3(k * u, t, z)
		for g: G.Geo in mitten(at, S.wrist_gap): add.call(side + "Hand", g, "body", [side, "open"])
		for g: G.Geo in fist(at, S.wrist_gap): add.call(side + "Hand", g, "body", [side, "fist"])
		add.call(side + "UpLeg", _slab(Vector3(x, 0.985, 0), Vector3(x, knee.y + gap, knee.z), Vector2(0.078, 0.088), Vector2(0.084, 0.09))); add.call(side + "Leg", _slab(Vector3(x, knee.y - gap, knee.z), Vector3(x, ankle.y + gap, ankle.z), Vector2(0.08, 0.09), Vector2(0.14, 0.125)))
		var foot := []
		for i: int in [-1, 1]: foot.append_array([Vector3(x + i * 0.07, 0.018, -0.085), Vector3(x + i * 0.07, ankle.y - gap, -0.085), Vector3(x + i * 0.061, 0.018, 0.18), Vector3(x + i * 0.061, 0.044, 0.18)])
		add.call(side + "Foot", hull(foot)); add.call(side + "Foot", block_at(Vector3(x, 0.009, 0.047), Vector3(0.152, 0.018, 0.285)), "sole")
	return out

# ------------------------------------------------------------------ block
const MAN := {"head": {"back": 0.083, "face": 0.074, "chin": 0.053, "top": 1.758, "low": 1.56, "front": 0.097, "rear": -0.087, "crown": 0.012}, "neck": [Vector2(0.1, 0.1), Vector2(0.085, 0.09)],
	"chest": [[1.17, -0.006, 0.19, 0.15], [1.375, -0.0085, 0.294, 0.217], [1.505, -0.035, 0.36, 0.21]], "waist": 0.05, "pelvis": {"from": 0.985, "to": 1.12, "low": Vector2(0.29, 0.18), "high": Vector2(0.235, 0.162)},
	"shoulder": {"out": 0.03, "size": 0.104}, "upper_arm": [Vector2(0.05, 0.05), Vector2(0.083, 0.087), Vector2(0.071, 0.075)], "elbow": [0.06, 0.058], "fore_arm": [Vector2(0.069, 0.073), Vector2(0.05, 0.056)], "wrist": [0.04, 0.04, 0.048],
	"hip": 0.05, "thigh": [Vector2(0.14, 0.15), Vector2(0.1, 0.11)], "knee": [0.08, 0.084], "shin": [Vector2(0.1, 0.11), Vector2(0.06, 0.07)], "ankle": [0.048, 0.06, 0.056], "foot": {"toe": 0.172, "heel": Vector2(0.085, 0.09), "tip": Vector2(0.095, 0.035)}}
const CUP := 0.01
const GAP := 0.006

static func _block(S: Dictionary) -> Array:
	var out := []; var add := func(joint: String, geo: G.Geo, tone := "body", hand := [], marks := []) -> void: out.append({"joint": joint, "geo": geo, "tone": tone, "hand": hand, "ink": tone == "body", "marks": marks})
	# the head: cheeks and jaw in front, the top of the back cut off; on the face a centre line and an eye line
	var h: Dictionary = S.head; var at_h := func(k: float) -> float: return h.low + (h.top - h.low) * (k / 0.215)
	var top: float = h.top - h.crown; var cut: float = 0.16 * (h.front - h.rear); var pts := []
	for i: int in [-1, 1]: pts.append_array([Vector3(i * h.face, top, h.front), Vector3(i * h.face, at_h.call(0.08), h.front), Vector3(i * h.chin, h.low, h.front), Vector3(i * (h.back - (h.back - h.face) / (h.front - h.rear) * cut), top, h.rear + cut), Vector3(i * h.back, top - cut, h.rear), Vector3(i * h.back, at_h.call(0.055), h.rear)])
	var cz: float = h.front + 0.001; var eye: float = at_h.call(0.125); add.call("Head", hull(pts), "body", [], [Vector3(0, h.low, cz), Vector3(0, top, cz), Vector3(-h.face, eye, cz), Vector3(h.face, eye, cz)])
	add.call("Neck", taper(Vector3(0, S.chest[-1][0] - 0.005, -0.03), Vector3(0, 1.61, -0.02), S.neck[0], S.neck[1]))
	var chest := loft_box(S.chest.map(func(c: Array) -> Array: return [Vector3(0, c[0], c[1]), Vector2(c[2], c[3])]), OUT, UP); add.call("Spine2", chest[0], "body", [], chest[1])
	add.call("Spine", rod(Vector3(0, 1.1, 0.008), Vector3(0, maxf(1.22, S.chest[0][0] + 0.02), -0.006), S.waist, S.waist), "dark")
	var hips := loft_box([[Vector3(0, S.pelvis.from, 0), S.pelvis.low], [Vector3(0, S.pelvis.to, 0.006), S.pelvis.high]]); add.call("Hips", hips[0], "body", [], hips[1])
	for side: String in ["Left", "Right"]:
		var k := 1.0 if side == "Left" else -1.0; var x := OUT * k; var arm := J.rest(side + "Arm"); var elbow := J.rest(side + "ForeArm"); var wrist := J.rest(side + "Hand"); var hip := J.rest(side + "UpLeg"); var knee := J.rest(side + "Leg"); var ankle := J.rest(side + "Foot")
		var he: float = S.elbow[0] / 2; var hw: float = S.wrist[0] / 2; var hk: float = S.knee[1] / 2; var ha: float = S.ankle[1] / 2; var full := arm + x * 0.065 + UP * 0.03
		add.call("Spine2", block_at(arm + x * S.shoulder.out, Vector3.ONE * S.shoulder.size)); add.call(side + "Arm", taper(arm + UP * 0.012, full, S.upper_arm[0], S.upper_arm[1], UP, x)); add.call(side + "Arm", taper(full, elbow + x * (CUP - he), S.upper_arm[1], S.upper_arm[2], UP, x))
		add.call(side + "ForeArm", block_at(elbow, Vector3(S.elbow[0], S.elbow[1], S.elbow[0]))); add.call(side + "ForeArm", taper(elbow + x * (he + GAP), wrist + x * (CUP - hw), S.fore_arm[0], S.fore_arm[1], UP)); add.call(side + "Hand", block_at(wrist, Vector3(S.wrist[0], S.wrist[1], S.wrist[2])))
		var at := func(u: float, t: float, z := 0.0) -> Vector3: return wrist + Vector3(k * u, t, z)
		for g: G.Geo in mitten(at, hw + GAP): add.call(side + "Hand", g, "body", [side, "open"])
		for g: G.Geo in fist(at, hw + GAP): add.call(side + "Hand", g, "body", [side, "fist"])
		add.call(side + "UpLeg", ball(hip, S.hip), "dark"); add.call(side + "UpLeg", taper(Vector3(hip.x, 0.95, hip.z), knee - UP * (CUP - hk), S.thigh[0], S.thigh[1])); add.call(side + "Leg", block_at(knee, Vector3(S.knee[0], S.knee[1], S.knee[1])))
		var box := ankle + UP * 0.012; add.call(side + "Leg", taper(knee - UP * (hk + GAP), box - UP * (CUP - ha), S.shin[0], S.shin[1])); add.call(side + "Foot", block_at(box, Vector3(S.ankle[0], S.ankle[1], S.ankle[2])))
		add.call(side + "Foot", taper(Vector3(ankle.x, 0.045, ankle.z - 0.06), Vector3(ankle.x, 0.0175, S.foot.toe), S.foot.heel, S.foot.tip))
	return out

# ------------------------------------------------------------------ box, capsule: one table of body parts
const TORSO := [["Hips", Vector3(0, 1.045, 0.005), Vector3(0.3, 0.185, 0.19)], ["Spine", Vector3(0, 1.238, 0), Vector3(0.245, 0.17, 0.16)], ["Spine2", Vector3(0, 1.42, -0.025), Vector3(0.31, 0.165, 0.2)], ["Neck", Vector3(0, 1.548, -0.025), Vector3(0.085, 0.075, 0.085)], ["Head", Vector3(0, 1.7, 0.005), Vector3(0.175, 0.235, 0.2)]]
const KNUCKLES := {"Arm": 0.075, "ForeArm": 0.065, "Hand": 0.055, "UpLeg": 0.105, "Leg": 0.085, "Foot": 0.07}

## Limbs run from joint to joint: [joint, from, to, w, d]; w across the limb's own X once +Y is turned onto it, d across Z.
static func _limbs(side: String) -> Array:
	var r := func(n: String) -> Vector3: return J.rest(side + n)
	return [["Arm", r.call("Arm"), r.call("ForeArm"), 0.09, 0.095], ["ForeArm", r.call("ForeArm"), r.call("Hand"), 0.078, 0.082], ["Hand", r.call("Hand"), J.tip(side + "Hand"), 0.04, 0.095], ["UpLeg", r.call("Leg"), r.call("UpLeg"), 0.13, 0.135], ["Leg", r.call("Foot") - UP * 0.012, r.call("Leg"), 0.1, 0.105]]
static func _foot(side: String) -> Array: var a := J.rest(side + "Foot"); var toe := J.tip(side + "Foot").z; return [Vector3((1.0 if side == "Left" else -1.0) * absf(a.x), 0.04, (toe + a.z - 0.06) / 2), Vector3(0.1, 0.08, toe - a.z + 0.06)]

static func _box() -> Array:
	var out := []; var add := func(joint: String, centre: Vector3, size: Vector3, tone := "body", turn := Basis()) -> void: out.append({"joint": joint, "geo": _moved(G.to_non_indexed(G.box(size.x, size.y, size.z, 1, 1, 1)), Transform3D(turn, centre)), "tone": tone, "hand": [], "ink": false})
	for t: Array in TORSO: add.call(t[0], t[1], t[2])
	var c: Vector3 = TORSO[4][1]; var s: Vector3 = TORSO[4][2]; add.call("Head", c + Vector3(0, s.y * 0.16, s.z / 2 + 0.004), Vector3(s.x * 0.86, s.y * 0.2, 0.012), "dark"); add.call("Head", c + Vector3(0, -s.y * 0.05, s.z / 2 + 0.02), Vector3(0.04, 0.06, 0.045))
	for side: String in ["Left", "Right"]:
		for l: Array in _limbs(side): add.call(side + l[0], (l[1] + l[2]) * 0.5, Vector3(l[3], l[1].distance_to(l[2]) - 0.024, l[4]), "body", onto(l[2] - l[1]))
		var f := _foot(side); add.call(side + "Foot", f[0], f[1]); add.call(side + "Foot", f[0] + Vector3(0, 0, f[1].z / 2 - 0.0355), Vector3(f[1].x + 0.004, f[1].y + 0.004, 0.075), "dark")
		for n: String in KNUCKLES: add.call(side + n, J.rest(side + n), Vector3.ONE * KNUCKLES[n], "dark")
	return out

## three's CapsuleGeometry(r, h, 6, 16) along +Y, squashed to w across X and d across Z.
static func _capsule(w: float, length: float, d: float) -> G.Geo:
	var r := minf(d / 2, length / 2 - 0.001); var h := maxf(0.002, length - r * 2); var ring := []; var g := G.Geo.new()
	for i in 7: var a := PI / 2 * i / 6.0; ring.append(Vector2(r * sin(a), -h / 2 - r * cos(a)))
	for i in 7: var a := PI / 2 * i / 6.0; ring.append(Vector2(r * cos(a), h / 2 + r * sin(a)))
	var at := func(i: int, k: int) -> Vector3: var t := TAU * k / 16.0; return Vector3(-ring[i].x * cos(t) * w / (r * 2), ring[i].y, ring[i].x * sin(t) * d / (r * 2))
	var up := func(i: int, k: int) -> Vector3: var t := TAU * k / 16.0; var y: float = minf(ring[i].y + h / 2, 0.0) if i < 7 else ring[i].y - h / 2; return Vector3(-ring[i].x * cos(t) * r * 2 / w, y, ring[i].x * sin(t) * r * 2 / d).normalized()
	for i in 13: for k in 16: for q: Array in [[i, k], [i, k + 1], [i + 1, k + 1], [i, k], [i + 1, k + 1], [i + 1, k]]: g.pos.append(at.call(q[0], q[1])); g.nor.append(up.call(q[0], q[1]))
	return _tidy(g)
## Triangles without area out, and the rest turned to face the way their normals do.
static func _tidy(g: G.Geo) -> G.Geo:
	var o := G.Geo.new(); var pos := g.pos; var nor := g.nor; var to := 0
	for i in range(0, pos.size(), 3):
		var a := pos[i]; var b := pos[i + 1]; var c := pos[i + 2]; var u := nor[i]; var v := nor[i + 1]; var w := nor[i + 2]; var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-18: continue
		pos[to] = a; nor[to] = u
		if n.dot(u + v + w) >= 0: pos[to + 1] = b; pos[to + 2] = c; nor[to + 1] = v; nor[to + 2] = w
		else: pos[to + 1] = c; pos[to + 2] = b; nor[to + 1] = w; nor[to + 2] = v
		to += 3
	pos.resize(to); nor.resize(to); o.pos = pos; o.nor = nor; return o
static func _egg(centre: Vector3, size: Vector3, ws: int, hs: int) -> G.Geo: return _moved(G.to_non_indexed(G.sphere(0.5, ws, hs)), Transform3D(Basis.from_scale(size), centre))

static func _capsules() -> Array:
	var out := []; var add := func(joint: String, geo: G.Geo, t := Transform3D(), tone := "body") -> void: out.append({"joint": joint, "geo": _moved(geo, t), "tone": tone, "hand": [], "ink": false})
	var lie := Basis(Vector3.RIGHT, PI / 2)
	for t: Array in TORSO.slice(0, 4): add.call(t[0], _capsule(t[2].x, t[2].y + 0.05, t[2].z), Transform3D(Basis(), t[1]))
	var c: Vector3 = TORSO[4][1]; var s: Vector3 = TORSO[4][2]; add.call("Head", _egg(c, Vector3(s.x * 1.08, s.y, s.z * 1.08), 24, 16)); add.call("Head", G.to_non_indexed(G.cylinder(0.0, 0.028, 0.07, 12, 1)), Transform3D(lie, c + Vector3(0, -s.y * 0.03, s.z * 0.54 + 0.02)), "dark")
	for side: String in ["Left", "Right"]:
		for l: Array in _limbs(side): add.call(side + l[0], _capsule(l[3], l[1].distance_to(l[2]) + minf(l[3], l[4]) * 0.55, l[4]), Transform3D(onto(l[2] - l[1]), (l[1] + l[2]) * 0.5))
		var f := _foot(side); add.call(side + "Foot", _capsule(f[1].x, f[1].z, f[1].y), Transform3D(lie, f[0])); add.call(side + "Foot", _egg(f[0] + Vector3(0, 0, f[1].z / 2 - 0.045), Vector3(f[1].x + 0.02, f[1].y + 0.02, 0.1), 16, 12), Transform3D(), "dark")
	return out

## Bones as thin rods with a dot on every joint, and short rods for what a joint's turn alone decides: head top, nose, hands, feet. (The original stretches
## its rods between the joints of each frame; here they hang on the joint they start from, which is the same as long as bones keep their length.)
static func _stick() -> Array:
	var out := []; var head := J.rest("Head"); var line := func(joint: String, a: Vector3, b: Vector3) -> void: out.append({"joint": joint, "geo": rod(a, b, 0.011, 0.011, 8), "tone": "body", "hand": [], "ink": false})
	for n: String in J.names(): out.append({"joint": n, "geo": _moved(G.to_non_indexed(G.sphere(0.026, 12, 8)), Transform3D(Basis(), J.rest(n))), "tone": "dark", "hand": [], "ink": false})
	for n: String in J.names(): var p: String = J.data().parent[n]; if p != "": line.call(p, J.rest(p), J.rest(n))
	line.call("Head", head + Vector3(0, 0.09, 0.02), head + Vector3(0, 0.09, 0.15))
	for n: String in ["Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot"]: line.call(n, J.rest(n), J.tip(n))
	return out

## The edges of a part sharper than 12 degrees (three's EdgesGeometry), as pairs of points.
static func edges(geo: G.Geo, degrees := 12.0) -> PackedVector3Array:
	var out := PackedVector3Array(); var seen := {}; var limit := cos(deg_to_rad(degrees)); var key := func(p: Vector3) -> Vector3i: return Vector3i((p * 1e4).round())
	for i in range(0, geo.pos.size(), 3):
		var t := [geo.pos[i], geo.pos[i + 1], geo.pos[i + 2]]; var k := t.map(key)
		if k[0] == k[1] or k[1] == k[2] or k[2] == k[0]: continue
		var n: Vector3 = (t[1] - t[0]).cross(t[2] - t[0]).normalized()
		for e in 3:
			var a: Vector3i = k[e]; var b: Vector3i = k[(e + 1) % 3]; var there: Variant = seen.get([b, a])
			if there != null: if n.dot(there[0]) <= limit: out.append(t[e]); out.append(t[(e + 1) % 3])
			if there != null: seen[[b, a]] = null
			elif not seen.has([a, b]): seen[[a, b]] = [n, t[e], t[(e + 1) % 3]]
	for e: Array in seen: if seen[e] != null: out.append(seen[e][1]); out.append(seen[e][2])
	return out
