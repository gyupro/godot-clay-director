extends RefCounted
## A clay person on the motion3 skeleton: a body made in code (no model file), skinned to the rig's own bones, fingers
## included, dressed in a coat that rides on the hips and legs. License: AGPL-3.0-or-later (godot_clay).
##
##   var fig := Figure.new(sk, {"height": 1.7, "coat": Color("f4c400"), "hair": "long"}); add_child(fig.node); fig.show_pose(quats, hips)
##
## Lengths are the rig's own metres (its rest pose, T, facing +Z); the node is scaled to the asked height. A ring is
## [centre, U, V, weights, open, colour]: a point at angle a is centre + U sin a + V cos a, `open` the half angle left out at V.

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const RIG_HEIGHT := 1.809
const SHADER := """shader_type spatial;
render_mode cull_disabled;
uniform vec3 lining : source_color = vec3(0.3);
vec3 lin(vec3 c) { return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, vec3(lessThan(c, vec3(0.04045)))); }
void fragment() { ALBEDO = FRONT_FACING ? lin(COLOR.rgb) : lining; ROUGHNESS = 0.82; SPECULAR = 0.25; }
"""
## y, half width, half depth, centre z of the head (rest pose)
const HEAD := [[1.543, 0.014, 0.014, 0.078], [1.549, 0.031, 0.030, 0.066], [1.562, 0.045, 0.050, 0.047], [1.582, 0.055, 0.069, 0.029], [1.605, 0.063, 0.082, 0.015],
	[1.632, 0.069, 0.091, 0.006], [1.665, 0.073, 0.096, 0.001], [1.700, 0.0755, 0.099, -0.004], [1.735, 0.0745, 0.097, -0.008], [1.765, 0.066, 0.085, -0.012], [1.788, 0.048, 0.062, -0.014],
	[1.802, 0.026, 0.034, -0.014], [1.807, 0.006, 0.008, -0.014]]
## y, half width, half depth, centre z, open
const COAT := [[1.522, 0.070, 0.066, -0.030, 0.80], [1.500, 0.100, 0.080, -0.031, 0.62], [1.470, 0.152, 0.102, -0.028, 0.50], [1.430, 0.182, 0.120, -0.022, 0.43], [1.360, 0.190, 0.133, -0.014, 0.38],
	[1.260, 0.186, 0.138, -0.006, 0.35], [1.150, 0.184, 0.140, 0.002, 0.33], [1.030, 0.196, 0.147, 0.004, 0.32], [0.900, 0.212, 0.160, 0.0, 0.32], [0.700, 0.234, 0.182, -0.006, 0.33],
	[0.500, 0.254, 0.202, -0.012, 0.34], [0.300, 0.272, 0.220, -0.020, 0.35], [0.180, 0.282, 0.230, -0.022, 0.36]]
const BODY := [[0.900, 0.160, 0.110, 0.006], [0.980, 0.168, 0.118, 0.006], [1.060, 0.156, 0.112, 0.010], [1.150, 0.142, 0.103, 0.010], [1.240, 0.146, 0.107, 0.002], [1.330, 0.134, 0.114, -0.008],
	[1.400, 0.116, 0.108, -0.018], [1.450, 0.104, 0.088, -0.026], [1.485, 0.092, 0.072, -0.030], [1.510, 0.060, 0.058, -0.030]]
const FINGER_R := {"Thumb": [0.0125, 0.0115, 0.0100, 0.0075], "Index": [0.0098, 0.0090, 0.0082, 0.0064], "Middle": [0.0100, 0.0092, 0.0084, 0.0066], "Ring": [0.0096, 0.0088, 0.0080, 0.0062],
	"Pinky": [0.0086, 0.0078, 0.0070, 0.0054]}

var node := Node3D.new()
var skeleton := Skeleton3D.new()
var sk: Sk
var look: Dictionary
var _v := PackedVector3Array(); var _n := PackedVector3Array(); var _c := PackedColorArray(); var _b := PackedInt32Array(); var _w := PackedFloat32Array(); var _i := PackedInt32Array()

## o: height (m), coat (Color), lining, hair ("long" "wavy" "curls" "bob" "short" "messy"), hair_color, skin, jumper, legs, skirt (bool), glasses, hat, trim (Color), cuffs (Color).
func _init(p_sk: Sk, o := {}) -> void:
	sk = p_sk; look = {"height": 1.75, "coat": Color("777777"), "hair": "short", "hair_color": Color("4a3a2c"), "skin": Color("e3b99c"), "jumper": Color("6d7076"), "legs": Color("2c2d33"), "skirt": false,
		"shirt": Color("f1efe9"), "shoe": Color("17171a")}
	look.merge(o, true)
	if not look.has("lining"): look.lining = (look.coat as Color).darkened(0.45)
	for j in sk.names.size(): skeleton.add_bone(sk.names[j])
	for j in sk.names.size():
		if sk.parent[j] >= 0: skeleton.set_bone_parent(j, sk.parent[j])
		skeleton.set_bone_rest(j, Transform3D(sk.rest_local_rot[j], sk.rest_local_pos[j]))
	skeleton.reset_bone_poses(); node.add_child(skeleton); node.scale = Vector3.ONE * scale_of(look.height)
	_body(); _legs()
	for s: String in ["Left", "Right"]: _arm(s); _hand(s)
	_robe()
	if look.get("glasses"): _glasses()
	if look.get("hat"): _hat()
	_commit("Clothes", look.lining)
	_head(); _commit("Head", look.skin); _hair(); _commit("Hair", (look.hair_color as Color).darkened(0.35))

static func scale_of(height: float) -> float: return height / RIG_HEIGHT

func show_pose(quats: Array, hips: Vector3) -> void:
	for j in sk.names.size(): skeleton.set_bone_pose_rotation(j, quats[j])
	skeleton.set_bone_pose_position(sk.index.Hips, hips)

# ---- the sheet ------------------------------------------------------------------------------------------------------
func _rest(joint: String) -> Vector3: return sk.rest_world_pos[sk.index[joint]]

func _vertex(p: Vector3, colour: Color, weights: Dictionary) -> void:
	_v.append(p); _n.append(Vector3.ZERO); _c.append(colour)
	var names := weights.keys(); names.sort_custom(func(a: String, b: String) -> bool: return weights[a] > weights[b]); var sum := 0.0
	for k in mini(4, names.size()): sum += weights[names[k]]
	for k in 4: var on := k < names.size(); _b.append(sk.index[names[k]] if on else 0); _w.append(weights[names[k]] / sum if on else 0.0)

## Weights are {bone: share} or a Callable(point), the colour a Color or a Callable(point).
func _loft(rings: Array, n: int, cap0 := true, cap1 := true) -> void:
	var from := _v.size(); var first: Array = rings[0]; var closed: bool = first[4] <= 0.0; var cols := n if closed else n + 1
	for r: Array in rings:
		var open: float = r[4]
		for k in cols:
			var a := TAU * k / n if closed else lerpf(open, TAU - open, float(k) / n); var p: Vector3 = r[0] + (r[1] * sin(a) + r[2] * cos(a)) * (r[6].call(a) if r.size() > 6 else 1.0)
			_vertex(p, r[5].call(p) if r[5] is Callable else r[5], r[3].call(p) if r[3] is Callable else r[3])
	var out := 0.0; var tris := PackedInt32Array()
	for i in rings.size() - 1:
		for k in n:
			var a := from + i * cols + k; var b := from + i * cols + (k + 1) % cols; var c := a + cols; var d := b + cols
			tris.append_array([a, b, c, b, d, c]); out += (_v[b] - _v[a]).cross(_v[c] - _v[a]).dot(_v[a] - rings[i][0])
	if closed:
		for end: int in ([0] if cap0 else []) + ([rings.size() - 1] if cap1 else []):
			var r: Array = rings[end]; var mid := _v.size(); _vertex(r[0], r[5].call(r[0]) if r[5] is Callable else r[5], r[3].call(r[0]) if r[3] is Callable else r[3])
			for k in n: var a := from + end * cols + k; var b := from + end * cols + (k + 1) % n; tris.append_array([mid, b, a] if end == 0 else [mid, a, b])
	# Godot draws the side a triangle runs clockwise on
	for t in range(0, tris.size(), 3):
		var a := tris[t]; var b := tris[t + 1]; var c := tris[t + 2]
		if out > 0: var s := b; b = c; c = s
		_i.append_array([a, b, c]); var nrm := (_v[c] - _v[a]).cross(_v[b] - _v[a]); _n[a] += nrm; _n[b] += nrm; _n[c] += nrm

static func _smooth(a: float, b: float, x: float) -> float: return smoothstep(a, b, x)

static func _dense(rows: Array, step: float) -> Array:
	var out := []
	for i in rows.size() - 1:
		var a: Array = rows[maxi(0, i - 1)]; var b: Array = rows[i]; var c: Array = rows[i + 1]; var d: Array = rows[mini(rows.size() - 1, i + 2)]
		var m := maxi(1, int(ceil(absf(c[0] - b[0]) / step)))
		for k in m:
			var t := float(k) / m; var row := [lerpf(b[0], c[0], t)]
			for q in range(1, b.size()): row.append(cubic_interpolate_in_time(b[q], c[q], a[q], d[q], t, absf(c[0] - b[0]), -absf(b[0] - a[0]) if i > 0 else -absf(c[0] - b[0]), absf(d[0] - b[0]) if i + 2 < rows.size() else 2.0 * absf(c[0] - b[0])))
			out.append(row)
	out.append(rows[-1].duplicate())
	return out

## A tube along points; radii: [across, along `up`] per point.
func _tube(points: Array, radii: Array, weights: Array, colour: Variant, n := 12, up := Vector3.UP, loop := false) -> void:
	var rings := []
	for i in points.size():
		var a: Vector3 = points[maxi(0, i - 1)]; var b: Vector3 = points[mini(points.size() - 1, i + 1)]
		if loop: a = points[posmod(i - 1, points.size() - 1)]; b = points[posmod(i + 1, points.size() - 1)]
		var t := (b - a).normalized(); var u := up.cross(t).normalized(); var v := t.cross(u)
		var r: Array = radii[i] if radii[i] is Array else [radii[i], radii[i]]
		rings.append([points[i], u * r[0], v * r[1], weights[i], 0.0, colour])
	_loft(rings, n, not loop, not loop)

func _ball(at: Vector3, r: Vector3, weights: Dictionary, colour: Color, n := 14) -> void:
	var rings := []
	for i in range(1, 9): var a := PI * i / 9.0; rings.append([at - Vector3(0, cos(a) * r.y, 0), Vector3(r.x * sin(a), 0, 0), Vector3(0, 0, r.z * sin(a)), weights, 0.0, colour])
	_loft(rings, n)

func _commit(title: String, lining: Color) -> void:
	for i in _n.size(): _n[i] = _n[i].normalized()
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX); arrays[Mesh.ARRAY_VERTEX] = _v; arrays[Mesh.ARRAY_NORMAL] = _n; arrays[Mesh.ARRAY_COLOR] = _c; arrays[Mesh.ARRAY_BONES] = _b; arrays[Mesh.ARRAY_WEIGHTS] = _w; arrays[Mesh.ARRAY_INDEX] = _i
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays); var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.name = title
	var shader := Shader.new(); shader.code = SHADER; var mat := ShaderMaterial.new(); mat.shader = shader; mat.set_shader_parameter("lining", lining); mi.material_override = mat
	skeleton.add_child(mi); mi.skin = skeleton.create_skin_from_rest_transforms(); mi.skeleton = NodePath(".."); mi.extra_cull_margin = 2.0
	_v = PackedVector3Array(); _n = PackedVector3Array(); _c = PackedColorArray(); _b = PackedInt32Array(); _w = PackedFloat32Array(); _i = PackedInt32Array()

# ---- weights --------------------------------------------------------------------------------------------------------
static func _mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for k: String in a: out[k] = a[k] * (1.0 - t)
	for k: String in b: out[k] = out.get(k, 0.0) + b[k] * t
	return out

static func _trunk(y: float) -> Dictionary:
	var at := [[1.02, {"Hips": 1.0}], [1.13, {"Hips": 0.4, "Spine": 0.6}], [1.22, {"Spine": 0.5, "Spine1": 0.5}], [1.32, {"Spine1": 0.5, "Spine2": 0.5}], [1.40, {"Spine2": 1.0}], [1.48, {"Spine2": 0.85, "Neck": 0.15}], [1.53, {"Neck": 0.9, "Spine2": 0.1}],
		[1.58, {"Neck": 0.4, "Head": 0.6}], [1.62, {"Head": 1.0}]]
	if y <= at[0][0]: return at[0][1]
	for i in at.size() - 1: if y <= at[i + 1][0]: return _mix(at[i][1], at[i + 1][1], (y - at[i][0]) / (at[i + 1][0] - at[i][0]))
	return at[-1][1]

## The coat: the shoulders ride a little on the arms, below the hips each half goes with its own leg.
static func _cloth(p: Vector3) -> Dictionary:
	if p.y >= 1.02:
		var w := _trunk(p.y); var out := smoothstep(0.10, 0.19, absf(p.x)) * smoothstep(1.24, 1.42, p.y) * 0.45
		return _mix(w, {"LeftArm" if p.x > 0 else "RightArm": 1.0}, out) if out > 0 else w
	var left := smoothstep(-0.13, 0.13, p.x); var leg := smoothstep(1.02, 0.78, p.y) * 0.92; var low := smoothstep(0.66, 0.42, p.y)
	var w := {"Hips": 1.0 - leg}
	for s: Array in [["Left", left], ["Right", 1.0 - left]]: w[s[0] + "UpLeg"] = leg * s[1] * (1.0 - low); w[s[0] + "Leg"] = leg * s[1] * low
	return w

# ---- parts ----------------------------------------------------------------------------------------------------------
func _body() -> void:
	var jumper: Color = look.jumper; var shirt: Color = look.shirt; var tie: Color = look.get("tie", look.lining); var legs: Color = look.legs; var plain: bool = look.get("plain", false)
	var paint := func(p: Vector3) -> Color:
		if p.y < 1.045: return legs
		var v := (p.y - 1.315) * 0.42
		if p.z > 0.0 and p.y > 1.315 and absf(p.x) < v: return tie if absf(p.x) < 0.017 and not plain else shirt
		return shirt if p.y > 1.497 else jumper
	_loft(_dense(BODY, 0.006).map(func(r: Array) -> Array: return [Vector3(0, r[0], r[3]), Vector3(r[1], 0, 0), Vector3(0, 0, r[2]), _trunk(r[0]), 0.0, paint]), 168)
	var skin: Color = look.skin
	_loft([[1.485, 0.056, 0.056, -0.030], [1.515, 0.053, 0.054, -0.026], [1.545, 0.051, 0.054, -0.019], [1.580, 0.052, 0.056, -0.012], [1.615, 0.052, 0.058, -0.008]].map(func(r: Array) -> Array: return [Vector3(0, r[0], r[3]), Vector3(r[1], 0, 0), Vector3(0, 0, r[2]), _trunk(r[0]), 0.0, skin]), 28)
	# shirt collar: a low band, its points in front
	_loft([[1.497, 0.066, 0.066, -0.028, 0.10], [1.515, 0.062, 0.064, -0.025, 0.16], [1.533, 0.0605, 0.063, -0.021, 0.26]].map(func(r: Array) -> Array: return [Vector3(0, r[0], r[3]), Vector3(r[1], 0, 0), Vector3(0, 0, r[2]), _trunk(r[0]), r[4], shirt]), 32)

func _legs() -> void:
	for s: String in ["Left", "Right"]:
		var x := _rest(s + "UpLeg").x; var up := s + "UpLeg"; var lo := s + "Leg"; var ft := s + "Foot"; var tone: Color = look.legs; var rings := []
		for r: Array in _dense([[0.985, 0.080, 0.092, 0.0], [0.90, 0.079, 0.090, 0.0], [0.75, 0.072, 0.080, 0.002], [0.60, 0.060, 0.064, 0.004], [0.532, 0.056, 0.060, 0.004], [0.45, 0.054, 0.060, -0.006], [0.36, 0.053, 0.060, -0.014], [0.20, 0.044, 0.048, -0.022], [0.095, 0.040, 0.044, -0.026]], 0.035):
			var y: float = r[0]; var w := _mix({up: 1.0}, {lo: 1.0}, smoothstep(0.60, 0.465, y))
			rings.append([Vector3(x, y, r[3]), Vector3(r[1], 0, 0), Vector3(0, 0, r[2]), _mix(w, {ft: 1.0}, smoothstep(0.13, 0.08, y) * 0.7), 0.0, tone])
		_loft(rings, 22)
		# the shoe: rings from the heel to the toe
		var shoe := []
		for r: Array in [[-0.078, 0.020, 0.030, 0.034], [-0.070, 0.032, 0.040, 0.041], [-0.045, 0.037, 0.047, 0.048], [-0.010, 0.038, 0.048, 0.049], [0.030, 0.040, 0.041, 0.042], [0.070, 0.045, 0.032, 0.033], [0.110, 0.046, 0.026, 0.027], [0.150, 0.041, 0.023, 0.024], [0.180, 0.030, 0.019, 0.021], [0.194, 0.014, 0.012, 0.016]]:
			shoe.append([Vector3(x, r[3] - 0.006, r[0]), Vector3(r[1], 0, 0), Vector3(0, r[2], 0), _mix({ft: 1.0}, {s + "ToeBase": 1.0}, smoothstep(0.045, 0.105, r[0])), 0.0, look.shoe])
		_loft(shoe, 20)
	if look.skirt:
		var pleats := func(p: Vector3) -> Color: return (look.legs as Color).lightened(0.10 if fposmod(atan2(p.x, p.z) * 14.0 / PI, 1.0) < 0.5 else 0.03)
		_loft(_dense([[1.05, 0.160, 0.116, 0.008], [0.96, 0.178, 0.130, 0.006], [0.80, 0.196, 0.150, 0.004], [0.60, 0.214, 0.170, 0.002]], 0.04).map(func(r: Array) -> Array: return [Vector3(0, r[0], r[3]), Vector3(r[1], 0, 0), Vector3(0, 0, r[2]), _cloth, 0.0, pleats]), 56, false, false)

func _arm(s: String) -> void:
	var sg := 1.0 if s == "Left" else -1.0; var sh := s + "Shoulder"; var ar := s + "Arm"; var fo := s + "ForeArm"; var ha := s + "Hand"
	var share := func(x: float) -> Dictionary:
		if x < 0.19: return _mix({"Spine2": 0.35, sh: 0.65}, {ar: 1.0}, smoothstep(0.095, 0.19, x))
		return _mix({ar: 1.0}, {fo: 1.0}, smoothstep(0.375, 0.485, x)) if x < 0.60 else _mix({fo: 1.0}, {ha: 1.0}, smoothstep(0.685, 0.735, x))
	var ring := func(x: float, ry: float, rz: float, colour: Variant) -> Array: return [Vector3(sg * x, 1.441, -0.055 + 0.020 * smoothstep(0.17, 0.09, x)), Vector3(0, ry, 0), Vector3(0, 0, rz), share.call(x), 0.0, colour]
	# the sleeve of the coat, wide at its end; under it the jumper's cuff
	var coat: Color = look.coat; var trim: Variant = look.get("trim"); var paint := func(p: Vector3) -> Color: return trim if trim != null and absf(p.x) > 0.66 else coat
	_loft(_dense([[0.085, 0.062, 0.070], [0.130, 0.071, 0.074], [0.190, 0.070, 0.072], [0.300, 0.066, 0.068], [0.430, 0.068, 0.072], [0.540, 0.079, 0.086], [0.630, 0.094, 0.102], [0.692, 0.104, 0.112]], 0.022).map(func(r: Array) -> Array: return ring.call(r[0], r[1], r[2], paint)), 28, true, false)
	_loft([[0.40, 0.044, 0.046], [0.52, 0.042, 0.043], [0.62, 0.038, 0.039], [0.700, 0.035, 0.036], [0.706, 0.030, 0.032]].map(func(r: Array) -> Array: return ring.call(r[0], r[1], r[2], look.get("cuffs", look.jumper))), 20)
	if look.has("cuffs"): _loft([[0.672, 0.034, 0.036], [0.700, 0.052, 0.055], [0.722, 0.060, 0.063]].map(func(r: Array) -> Array: return ring.call(r[0], r[1], r[2], look.cuffs)), 24, false, false)

func _hand(s: String) -> void:
	var sg := 1.0 if s == "Left" else -1.0; var fo := s + "ForeArm"; var ha := s + "Hand"; var skin: Color = look.skin
	var palm := []
	for r: Array in [[0.680, 0.021, 0.027, -0.055, 1.441], [0.715, 0.0205, 0.0285, -0.055, 1.441], [0.745, 0.0195, 0.0360, -0.055, 1.440], [0.775, 0.0175, 0.0420, -0.057, 1.439], [0.800, 0.0155, 0.0430, -0.0595, 1.438], [0.816, 0.0120, 0.0400, -0.061, 1.437], [0.824, 0.0060, 0.0350, -0.062, 1.437]]:
		palm.append([Vector3(sg * r[0], r[4], r[3]), Vector3(0, r[1], 0), Vector3(0, 0, r[2]), _mix({fo: 1.0}, {ha: 1.0}, smoothstep(0.69, 0.73, r[0])), 0.0, skin])
	_loft(palm, 24)
	for f: String in FINGER_R:
		var j: Array = range(1, 5).map(func(k: int) -> Vector3: return _rest("%sHand%s%d" % [s, f, k])); var b: Array = range(1, 4).map(func(k: int) -> String: return "%sHand%s%d" % [s, f, k]); var r: Array = FINGER_R[f]
		var pts := []; var rad := []; var w := []
		var put := func(p: Vector3, q: float, share: Dictionary) -> void: pts.append(p); rad.append(q); w.append(share)
		if f == "Thumb": put.call(j[0].lerp(_rest(ha), 0.35), 0.0145, {ha: 1.0})
		else: put.call(j[0] - (j[1] - j[0]) * 0.35, r[0] * 0.95, {ha: 1.0})
		put.call(j[0], r[0] * 1.05, {ha: 0.5, b[0]: 0.5}); put.call(j[0].lerp(j[1], 0.5), r[0], {b[0]: 1.0}); put.call(j[1], r[1] * 1.04, {b[0]: 0.5, b[1]: 0.5}); put.call(j[1].lerp(j[2], 0.5), r[1], {b[1]: 1.0})
		put.call(j[2], r[2] * 1.03, {b[1]: 0.5, b[2]: 0.5}); put.call(j[2].lerp(j[3], 0.6), r[2], {b[2]: 1.0}); put.call(j[3], r[3], {b[2]: 1.0}); put.call(j[3] + (j[3] - j[2]).normalized() * 0.004, r[3] * 0.55, {b[2]: 1.0})
		_tube(pts, rad, w, skin, 12, Vector3(0.1, 0.2, 1).normalized())

func _head() -> void:
	var skin: Color = look.skin; var h := {"Head": 1.0}; var dark: Color = (look.hair_color as Color).darkened(0.25)
	var soft: bool = look.get("soft", look.skirt); var k := 0.74 if soft else 1.0; var e := 1.17 if soft else 1.0
	var up := func(y: float) -> float: return y + maxf(0.0, 1.640 - y) * 0.13 if soft else y
	_loft(_dense(HEAD, 0.008).map(func(r: Array) -> Array: return [Vector3(0, up.call(r[0]), r[3]), Vector3(r[1] * (1.0 - 0.10 * smoothstep(1.64, 1.56, r[0]) if soft else 1.0), 0, 0), Vector3(0, 0, r[2]), h, 0.0, skin]), 40)
	_tube([Vector3(0, 1.695, 0.090), Vector3(0, 1.676, 0.097), Vector3(0, 1.657, 0.106), Vector3(0, 1.645, 0.108), Vector3(0, 1.637, 0.098)], [0.006 * k, 0.008 * k, 0.0105 * k, 0.0125 * k, 0.008 * k], [h, h, h, h, h], skin, 12, Vector3.BACK)
	for sg: float in [1.0, -1.0]:
		_ball(Vector3(sg * 0.0300, 1.6830, 0.0800), Vector3(0.0145, 0.0082 * e, 0.0095) , h, Color("f4f2ee")); _ball(Vector3(sg * 0.0295, 1.6830, 0.0872), Vector3(0.0060 * e, 0.0072 * e, 0.0036), h, Color("1d1a1a"), 10)
		_tube([Vector3(sg * 0.013, 1.7005, 0.0935), Vector3(sg * 0.028, 1.7045, 0.0885), Vector3(sg * 0.044, 1.7000, 0.0765)], [[0.0030, 0.0030], [0.0036, 0.0036], [0.0022, 0.0022]], [h, h, h], dark, 8)
		_ball(Vector3(sg * 0.0755, 1.6650, -0.006), Vector3(0.0085, 0.0270, 0.0165), h, skin)
	_ball(Vector3(0, up.call(1.6085), 0.0905), Vector3(0.0195 if soft else 0.0215, 0.0070 if soft else 0.0058, 0.0075), h, Color("c0605f") if soft else Color("b0685f"))

## y, share: the hair is a shell over the head, `open` in front of the face, longer styles running on down the back.
func _hair() -> void:
	var tone: Color = look.hair_color; var kind: String = look.hair; var rows := []; var rough := {"messy": 0.0075, "curls": 0.010, "wavy": 0.006, "short": 0.0035}.get(kind, 0.0) as float
	var fringe := 1.704 if kind == "bob" else 1.738; var face := 0.86 if kind == "bob" else 1.02; var end := {"short": 1.590, "messy": 1.585, "bob": 1.548, "long": 1.250, "wavy": 1.250, "curls": 1.200}.get(kind, 1.60) as float
	var add := {"short": 0.013, "messy": 0.017, "bob": 0.015, "long": 0.011, "wavy": 0.016, "curls": 0.022}.get(kind, 0.012) as float
	var y := 1.772 if look.get("hat") else 1.8235 + add * 0.4
	while y > end - 0.001:
		var hw := 0.0; var hd := 0.0; var cz := 0.0
		for i in HEAD.size() - 1:
			if y <= HEAD[i + 1][0] and y >= HEAD[i][0]: var t: float = (y - HEAD[i][0]) / (HEAD[i + 1][0] - HEAD[i][0]); hw = lerpf(HEAD[i][1], HEAD[i + 1][1], t); hd = lerpf(HEAD[i][2], HEAD[i + 1][2], t); cz = lerpf(HEAD[i][3], HEAD[i + 1][3], t)
		if y > 1.735: var t := clampf((y - 1.735) / (0.0885 + add * 0.4), 0.0, 1.0); var k := sqrt(maxf(0.0, 1.0 - t * t)); hw = (0.0745 + add) * k; hd = (0.097 + add) * k; cz = lerpf(-0.008, -0.014, t)
		else:
			if y < 1.665: hw = maxf(hw, 0.073); hd = 0.096; cz = 0.001        # below the ears it hangs, it does not follow the jaw
			hw += add; hd += add
		if y < 1.60 and end < 1.5:
			var t := smoothstep(1.60, 1.46, y); hw += 0.030 * t; hd += 0.020 * t; cz -= 0.066 * t
			var low := smoothstep(1.42, end, y); hw *= 1.0 - 0.35 * low; hd *= 1.0 - 0.10 * low
		var open := face * smoothstep(fringe + 0.004, fringe - 0.022, y)
		if kind in ["short", "messy"]: open = maxf(open, lerpf(face, 1.75, smoothstep(1.700, 1.640, y)) if y < 1.700 else open)
		elif end < 1.5: open = maxf(open, lerpf(face, 1.95, smoothstep(1.60, 1.47, y)) if y < 1.60 else open)
		rows.append([y, hw, hd, cz, maxf(open, 0.0005)]); y -= 0.0075
	var rings := []
	for r: Array in rows:
		var w := _mix({"Spine2": 1.0}, _mix({"Neck": 1.0}, {"Head": 1.0}, smoothstep(1.46, 1.57, r[0])), smoothstep(1.34, 1.48, r[0])); var y0: float = r[0]; var size := maxf(0.02, r[1])
		var bump := func(a: float) -> float: return 1.0 + rough / size * (sin(a * 7.0 + y0 * 31.0) + 0.7 * sin(a * 13.0 - y0 * 58.0 + 1.0) + 0.5 * sin(a * 4.0 + y0 * 97.0 + 2.0))
		var strand := func(p: Vector3) -> Color: var a := atan2(p.x, p.z); return tone.lightened(0.07 * (0.5 + 0.5 * sin(a * 23.0 + p.y * 9.0))) if sin(a * 41.0 + 0.7) > 0 else tone.darkened(0.10)
		rings.append([Vector3(0, r[0], r[3]), Vector3(r[1], 0, 0), Vector3(0, 0, r[2]), w, r[4], strand, bump])
	_loft(rings, 96)
	if kind == "bob": return
	# a tuft or a parting over the forehead
	var h := {"Head": 1.0}
	for sg: float in [1.0, -1.0]: _tube([Vector3(sg * 0.004, 1.795, 0.060), Vector3(sg * 0.024, 1.782, 0.086), Vector3(sg * 0.046, 1.752, 0.090), Vector3(sg * 0.068, 1.715, 0.066)], [0.012, 0.016, 0.014, 0.007], [h, h, h, h], tone, 12)

func _robe() -> void:
	var coat: Color = look.coat; var edge: Color = look.get("trim", look.lining)
	var rings := []
	for r: Array in _dense(COAT, 0.03):
		var side: float = r[1] * sin(r[4])
		var paint := func(p: Vector3) -> Color: return edge if p.z > 0.0 and absf(p.x) < side + 0.022 else coat
		rings.append([Vector3(0, r[0], r[3]), Vector3(r[1], 0, 0), Vector3(0, 0, r[2]), _cloth, r[4], paint])
	_loft(rings, 72)
	if look.get("plain"): _loft([[1.500, 0.078, 0.076, -0.030, 0.55], [1.535, 0.076, 0.078, -0.026, 0.62], [1.565, 0.084, 0.088, -0.022, 0.75]].map(func(r: Array) -> Array: return [Vector3(0, r[0], r[3]), Vector3(r[1], 0, 0), Vector3(0, 0, r[2]), _trunk(minf(r[0], 1.50)), r[4], edge]), 40); return
	# the hood, folded down: thin over the collar bones, full at the back
	var pts := []; var rad := []; var w := []
	for i in 25:
		var a := lerpf(0.42, TAU - 0.42, i / 24.0); var back := 0.5 - 0.5 * cos(a); var p := Vector3(0.108 * sin(a), 1.468 + 0.028 * sin(back * PI) - 0.020 * back * back, -0.030 + 0.094 * cos(a) - 0.018 * back)
		pts.append(p); rad.append([lerpf(0.012, 0.034, back), lerpf(0.016, 0.046, back)]); w.append(_trunk(1.42))
	_tube(pts, rad, w, look.lining if not look.get("trim") else coat, 14)

func _glasses() -> void:
	var h := {"Head": 1.0}; var ink := Color("151515")
	for sg: float in [1.0, -1.0]:
		var pts := []; var w := []; var r := []
		for i in 21: var a := TAU * i / 20.0; pts.append(Vector3(sg * 0.0305 + 0.0195 * cos(a), 1.6815 + 0.0180 * sin(a), 0.0985 - 0.010 * absf(0.0195 * cos(a) * sg + 0.0305) / 0.05)); w.append(h); r.append(0.0021)
		_tube(pts, r, w, ink, 8, Vector3.BACK, true)
		_tube([Vector3(sg * 0.050, 1.684, 0.088), Vector3(sg * 0.074, 1.684, 0.050), Vector3(sg * 0.081, 1.680, 0.002)], [0.0019, 0.0019, 0.0019], [h, h, h], ink, 6)
	_tube([Vector3(-0.0115, 1.6845, 0.0965), Vector3(0, 1.687, 0.0990), Vector3(0.0115, 1.6845, 0.0965)], [0.0019, 0.0019, 0.0019], [h, h, h], ink, 6)

func _hat() -> void:
	var h := {"Head": 1.0}; var tone: Color = look.coat; var trim: Color = look.get("trim", look.lining); var lean := Vector3(-0.10, 0, -0.06)
	var ring := func(y: float, r: float, off: float, colour: Color) -> Array: return [Vector3(0, y, -0.018) + lean * off, Vector3(r * 0.93, 0, 0), Vector3(0, 0, r * 1.05), h, 0.0, colour]
	_loft([ring.call(1.756, 0.158, 0.0, trim), ring.call(1.750, 0.166, 0.0, trim), ring.call(1.758, 0.160, 0.0, tone), ring.call(1.764, 0.120, 0.0, tone), ring.call(1.768, 0.098, 0.0, trim), ring.call(1.790, 0.095, 0.0, trim), ring.call(1.793, 0.093, 0.0, tone), ring.call(1.840, 0.078, 0.10, tone),
		ring.call(1.890, 0.058, 0.32, tone), ring.call(1.935, 0.038, 0.62, tone), ring.call(1.965, 0.020, 0.95, tone), ring.call(1.980, 0.005, 1.20, tone)], 36)
