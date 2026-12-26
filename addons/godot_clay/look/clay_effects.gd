extends Node3D
## addons/godot_clay/look/clay_effects.gd — CozyClay's particle effects (smoke, fire, rain, motion trails) for Godot.
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
##   src/effects/effect-record.js   the record, its presets and clamps (normalizeEffect)
##   src/effects/emitter.js         emitter pose (position + quaternion), rotate()
##   src/effects/simulate.js        evaluateEffects: every particle / ribbon quad at a frame, a pure function of the frame
##   src/effects/effect-meshes.js   the soft sprite atlas, the instanced quads, the particle / ribbon shaders, blending
##   src/effects/EffectsLayer.jsx   how it is driven per frame (set_frame)
## License: AGPL-3.0-or-later (godot_clay), like its source.
##
## The particle set at frame f is a pure function of (records, f, fps, pose_fn): the same integer hashes and seeded randoms,
## the same analytic motion, caps and thinning as simulate.js, so a still of frame f equals the same frame in playback.
## All the maths is done on 64 bit floats / ints (not Vector3), so it matches the JavaScript to ~1e-12.
##
## A record is a Dictionary like CozyClay's object: { id, renderer: "effect" (optional), x, y, z, rotX, rot, rotZ (degrees),
## hidden (optional), effect: { preset, rate, life, size, grow, speed, spread, gravity, wind {x,y,z}, area {x,y,z}, color "#rrggbb",
## opacity, additive, width, seed } } with every effect member optional (normalize() fills the preset in). Units: metres, seconds.
## Particles live in WORLD space (the MultiMeshInstance3Ds are top_level), so a puff already in the air keeps drifting when
## its emitter moves on. The emitter's pose at integer frame s is pose_fn.call(id, s) (a Transform3D, or a Dictionary
## {"p": [x, y, z], "q": [x, y, z, w]} for full double precision), else the record's own x/y/z/rotX/rot/rotZ (static).
## The record's level (emission strength) is 1 and it is always shown, unless record.hidden is true (then it emits nothing).
##
## Per-instance data of the two MultiMeshes (the buffer is written directly; the transform's 12 floats carry the full
## precision data, COLOR / CUSTOM only what half floats can hold):
##   particles  transform column 0 = streak xyz, column 1 = (size, angle, variant), column 2 = (additive 0/1, 0, 0),
##              origin = world position; COLOR = (r, g, b, alpha)
##   ribbons    transform columns 0..2 = a0, b0, a1 and origin = b1 (the quad's four world corners);
##              COLOR = (r, g, b, additive 0/1); CUSTOM = (alpha0, alpha1, 0, 0)

const EFFECT_PARTICLE_CAP := 2000
const EFFECT_SEGMENT_CAP := 512
const TRAIL_SUBSTEPS := 4
const TRAIL_STILL_M := 0.002
const TRAIL_FULL_SPEED := 2.0
const EMISSIVE_COVER := 0.85
const SEED_MAX := 2147483647
const M32 := 0xFFFFFFFF
const DEG := PI / 180.0
## evaluate()'s flat arrays: floats per particle / ribbon quad
##   particle: x y z size angle variant additive r g b alpha sx sy sz emitter s k u
##   segment:  a0(3) b0(3) a1(3) b1(3) alpha0 alpha1 r g b additive emitter
const PSTRIDE := 18
const SSTRIDE := 19
const P_FLOATS := 16      # MultiMesh floats per particle instance: 12 transform + 4 colour
const R_FLOATS := 20      # per ribbon instance: 12 transform + 4 colour + 4 custom
const PARTICLE_SHADER := "res://addons/godot_clay/look/shaders/effect_particle.gdshader"
const RIBBON_SHADER := "res://addons/godot_clay/look/shaders/effect_ribbon.gdshader"

const PRESETS := {
	"smoke": {"rate": 60.0, "life": 2.8, "size": 0.012, "grow": 6.0, "speed": 0.05, "spread": 0.1, "gravity": -0.3, "wind": [0.02, 0.0, 0.0], "color": "#7d8a99", "opacity": 0.42, "additive": false, "area": [0.0, 0.0, 0.0], "width": 0.0},
	"exhale": {"rate": 120.0, "life": 2.4, "size": 0.035, "grow": 8.0, "speed": 0.9, "spread": 0.35, "gravity": -0.35, "wind": [0.02, 0.0, 0.0], "color": "#a3abb4", "opacity": 0.3, "additive": false, "area": [0.01, 0.0, 0.01], "width": 0.0},
	"steam": {"rate": 26.0, "life": 2.0, "size": 0.03, "grow": 4.0, "speed": 0.1, "spread": 0.2, "gravity": -0.45, "wind": [0.02, 0.0, 0.0], "color": "#bcc5ce", "opacity": 0.2, "additive": false, "area": [0.07, 0.0, 0.07], "width": 0.0},
	"fire": {"rate": 140.0, "life": 0.75, "size": 0.12, "grow": 0.3, "speed": 0.4, "spread": 0.15, "gravity": -2.2, "wind": [0.0, 0.0, 0.0], "color": "#ff7a1f", "opacity": 1.0, "additive": true, "area": [0.22, 0.0, 0.22], "width": 0.0},
	"sparks": {"rate": 40.0, "life": 1.0, "size": 0.012, "grow": 0.6, "speed": 2.6, "spread": 0.55, "gravity": 6.0, "wind": [0.0, 0.0, 0.0], "color": "#ff9d33", "opacity": 1.0, "additive": true, "area": [0.05, 0.0, 0.05], "width": 0.0},
	"dust": {"rate": 30.0, "life": 7.0, "size": 0.014, "grow": 1.2, "speed": 0.0, "spread": 1.0, "gravity": 0.01, "wind": [0.04, 0.0, 0.01], "color": "#a89a82", "opacity": 0.55, "additive": false, "area": [3.0, 2.2, 3.0], "width": 0.0},
	"rain": {"rate": 1600.0, "life": 1.2, "size": 0.01, "grow": 1.0, "speed": 0.0, "spread": 0.0, "gravity": 9.8, "wind": [0.0, 0.0, 0.0], "color": "#9aabbd", "opacity": 0.4, "additive": false, "area": [8.0, 5.0, 8.0], "width": 0.0},
	"snow": {"rate": 220.0, "life": 8.0, "size": 0.025, "grow": 1.0, "speed": 0.0, "spread": 0.0, "gravity": 9.8, "wind": [0.1, 0.0, 0.0], "color": "#ffffff", "opacity": 0.85, "additive": false, "area": [8.0, 4.0, 8.0], "width": 0.0},
	"trail": {"rate": 0.0, "life": 0.3, "size": 0.0, "grow": 1.0, "speed": 0.0, "spread": 0.0, "gravity": 0.0, "wind": [0.0, 0.0, 0.0], "color": "#a7b8ca", "opacity": 0.75, "additive": false, "area": [0.0, 0.0, 0.0], "width": 0.5},
}
const LIMITS := {"rate": [0.0, 2000.0], "life": [0.05, 12.0], "size": [0.001, 5.0], "grow": [0.05, 20.0], "speed": [0.0, 60.0], "spread": [0.0, 1.0], "gravity": [-30.0, 30.0], "opacity": [0.0, 1.0], "width": [0.0, 10.0]}
const VEC_LIMITS := {"wind": [-20.0, 20.0], "area": [0.0, 100.0]}

# The shape of each preset that is not authored (simulate.js LOOK / LOOKS), snake_case.
const LOOK := {"drag": 1.5, "sway": 0.0, "curl": 0.0, "curl_rate": 2.0, "jitter": 0.0, "fade_in": 0.05, "fade_out": 1.0, "life_var": 0.2, "size_var": 0.3, "grow_pow": 1.0, "spin": 0.0, "streak": 0.0, "flicker": 0.0, "twinkle": 0.0, "lift": 0.0, "droop": 0.0, "tint": "", "clean": false, "volume": false, "top": false}
const LOOKS := {
	"smoke": {"drag": 1.7, "sway": 0.012, "curl": 0.01, "curl_rate": 2.2, "jitter": 0.005, "fade_in": 0.04, "fade_out": 1.0, "life_var": 0.25, "size_var": 0.25, "grow_pow": 0.8, "spin": 0.6},
	"exhale": {"drag": 3.2, "sway": 0.02, "curl": 0.03, "curl_rate": 1.6, "jitter": 0.03, "fade_in": 0.03, "fade_out": 1.5, "life_var": 0.3, "size_var": 0.35, "grow_pow": 0.6, "spin": 0.8, "droop": 0.25},
	"steam": {"drag": 1.8, "sway": 0.03, "curl": 0.025, "curl_rate": 2.5, "jitter": 0.015, "fade_in": 0.12, "fade_out": 1.8, "life_var": 0.3, "size_var": 0.35, "grow_pow": 0.8, "spin": 0.5},
	"fire": {"drag": 3.0, "sway": 0.01, "curl": 0.03, "curl_rate": 5.0, "jitter": 0.03, "fade_in": 0.06, "fade_out": 2.2, "life_var": 0.35, "spin": 1.5, "streak": 0.15, "flicker": 0.35, "lift": 0.5, "tint": "fire", "clean": true},
	"sparks": {"drag": 0.8, "jitter": 0.05, "fade_in": 0.0, "fade_out": 0.7, "life_var": 0.5, "size_var": 0.4, "streak": 0.035, "flicker": 0.5, "tint": "spark", "clean": true},
	"dust": {"drag": 0.8, "curl": 0.04, "curl_rate": 0.7, "jitter": 0.04, "fade_in": 0.2, "fade_out": 0.25, "life_var": 0.3, "size_var": 0.4, "twinkle": 0.4, "clean": true, "volume": true},
	"rain": {"drag": 1.4, "fade_in": 0.04, "fade_out": 0.0, "life_var": 0.0, "size_var": 0.2, "streak": 0.035, "clean": true, "volume": true, "top": true},
	"snow": {"drag": 12.0, "curl": 0.08, "curl_rate": 1.3, "jitter": 0.05, "fade_in": 0.04, "fade_out": 0.1, "life_var": 0.0, "size_var": 0.35, "spin": 1.0, "clean": true, "volume": true, "top": true},
	"trail": {},
}

# ---------------------------------------------------------------------------------------------------------------- the node

## the effect records drawn by set_frame (Dictionaries, see the header)
var records: Array = []
var fps := 24.0
## optional (id: String, frame: int) -> Transform3D | {"p": [..], "q": [..], "level": 1.0} | null; default: the record's own pose
var pose_fn: Callable = Callable()
## the last evaluate() result (set_frame fills it)
var last_eval: Dictionary = {}
## the MultiMesh buffers last written (float32, what the GPU got), for tests and tools
var particle_buffer := PackedFloat32Array()
var ribbon_buffer := PackedFloat32Array()

static var _atlas: ImageTexture

var _pmm: MultiMesh
var _rmm: MultiMesh
var _pmat: ShaderMaterial
var _rmat: ShaderMaterial
var _pnode: MultiMeshInstance3D
var _rnode: MultiMeshInstance3D


## A node (this script) holding the MultiMesh quads for particles and ribbons. Call set_frame(f) to fill them.
static func create(p_records: Array, p_fps := 24.0) -> Node3D:
	var n: Node3D = new()
	n.set("records", p_records)
	n.set("fps", p_fps)
	return n


func _init() -> void:
	name = "ClayEffects"
	particle_buffer.resize(EFFECT_PARTICLE_CAP * P_FLOATS)
	ribbon_buffer.resize(EFFECT_SEGMENT_CAP * R_FLOATS)
	var quad := _quad_mesh()
	var tex := puff_atlas()
	_pmat = _material(PARTICLE_SHADER)
	_pmat.set_shader_parameter("map", tex)
	_rmat = _material(RIBBON_SHADER)
	_pmm = _multimesh(quad, EFFECT_PARTICLE_CAP, false)
	_rmm = _multimesh(quad, EFFECT_SEGMENT_CAP, true)
	_pnode = _instance("Particles", _pmm, _pmat)
	_rnode = _instance("Ribbons", _rmm, _rmat)


## Redraw every effect at `frame` (what EffectsLayer does per frame). Same frame in, same quads out, whatever came before.
func set_frame(frame: float) -> void:
	last_eval = evaluate(records, frame, fps, pose_fn)
	var pa: PackedFloat64Array = last_eval.particles
	var pn := mini(int(last_eval.particle_count), EFFECT_PARTICLE_CAP)
	var buf := particle_buffer
	for i in pn:
		var o := i * PSTRIDE
		var b := i * P_FLOATS
		# row r of the 3x4 transform = (column 0, column 1, column 2, origin)[r]
		buf[b] = pa[o + 11]; buf[b + 1] = pa[o + 3]; buf[b + 2] = pa[o + 6]; buf[b + 3] = pa[o]
		buf[b + 4] = pa[o + 12]; buf[b + 5] = pa[o + 4]; buf[b + 6] = 0.0; buf[b + 7] = pa[o + 1]
		buf[b + 8] = pa[o + 13]; buf[b + 9] = pa[o + 5]; buf[b + 10] = 0.0; buf[b + 11] = pa[o + 2]
		buf[b + 12] = pa[o + 7]; buf[b + 13] = pa[o + 8]; buf[b + 14] = pa[o + 9]; buf[b + 15] = pa[o + 10]
	particle_buffer = buf
	_pmm.buffer = buf
	_pmm.visible_instance_count = pn
	var sa: PackedFloat64Array = last_eval.segments
	var sn := mini(int(last_eval.segment_count), EFFECT_SEGMENT_CAP)
	var rb := ribbon_buffer
	for i in sn:
		var o := i * SSTRIDE
		var b := i * R_FLOATS
		for r in 3:
			rb[b + r * 4] = sa[o + r]            # a0
			rb[b + r * 4 + 1] = sa[o + 3 + r]    # b0
			rb[b + r * 4 + 2] = sa[o + 6 + r]    # a1
			rb[b + r * 4 + 3] = sa[o + 9 + r]    # b1
		rb[b + 12] = sa[o + 14]; rb[b + 13] = sa[o + 15]; rb[b + 14] = sa[o + 16]; rb[b + 15] = sa[o + 17]
		rb[b + 16] = sa[o + 12]; rb[b + 17] = sa[o + 13]; rb[b + 18] = 0.0; rb[b + 19] = 0.0
	ribbon_buffer = rb
	_rmm.buffer = rb
	_rmm.visible_instance_count = sn


## globalOpacity of both materials (a fade of the whole effects pass)
func set_opacity(value: float) -> void:
	_pmat.set_shader_parameter("global_opacity", value)
	_rmat.set_shader_parameter("global_opacity", value)


## The stage's light for the smoke-like (non additive) particles and ribbons, facing the camera like effectLight() in
## effect-meshes.js: irradiance = ambient + sum of directional colour x (0.55 + 0.45 n.l) + point lights, x base / PI.
## ambient: linear colour x intensity (hemisphere light: pass its average); directionals: [{color: Color, dir: Vector3 world
## direction TOWARD the light}]; points: [{color: Color, pos: Vector3, distance: float (0 = no cutoff), decay: float, and for a spot
## down: Vector3 where it looks, angle and penumbra as three.js has them}]. Without a call the particles are drawn in their own colour (ambient = PI).
func set_lighting(ambient: Color, directionals: Array = [], points: Array = []) -> void:
	_stage_light = [ambient, directionals]
	_light(ambient, directionals, points)


## The scene's own lamps on top of the stage's light, at every frame they change (stage/build/lights.gd place).
func set_lamps(directionals: Array, points: Array) -> void:
	_light(_stage_light[0], _stage_light[1] + directionals, points)


var _stage_light := [Color(PI, PI, PI), []]


func _light(ambient: Color, directionals: Array, points: Array) -> void:
	var dc := PackedVector3Array()
	var dd := PackedVector3Array()
	var pc := PackedVector3Array()
	var pp := PackedVector3Array()
	var pq := PackedVector4Array()
	var pd := PackedVector3Array()
	for d: Dictionary in directionals.slice(0, 8):
		var col: Color = d.get("color", Color.WHITE)
		dc.append(Vector3(col.r, col.g, col.b))
		dd.append((d.get("dir", Vector3.UP) as Vector3).normalized())
	for p: Dictionary in points.slice(0, 16):
		var col: Color = p.get("color", Color.WHITE)
		var angle := float(p.get("angle", 0.0))
		pc.append(Vector3(col.r, col.g, col.b))
		pp.append(p.get("pos", Vector3.ZERO))
		pq.append(Vector4(float(p.get("distance", 0.0)), float(p.get("decay", 2.0)), cos(angle) if p.has("down") else -2.0, cos(angle * (1.0 - float(p.get("penumbra", 0.0))))))
		pd.append(p.get("down", Vector3.DOWN))
	var nd := dc.size()
	var np := pc.size()
	dc.resize(8)
	dd.resize(8)
	for a: Variant in [pc, pp, pq, pd]:
		a.resize(16)
	for m: ShaderMaterial in [_pmat, _rmat]:
		m.set_shader_parameter("ambient_irradiance", Vector3(ambient.r, ambient.g, ambient.b))
		m.set_shader_parameter("dir_count", nd)
		m.set_shader_parameter("dir_color", dc)
		m.set_shader_parameter("dir_to_light", dd)
		m.set_shader_parameter("point_count", np)
		m.set_shader_parameter("point_color", pc)
		m.set_shader_parameter("point_pos", pp)
		m.set_shader_parameter("point_params", pq)
		m.set_shader_parameter("point_down", pd)


## Linear fog like THREE.Fog (smoothstep(near, far, view depth)); additive light fades out, the rest mixes toward `color`.
func set_fog_linear(color: Color, near: float, far: float) -> void:
	_set_fog(1, color, near, far, 0.0)


## Exponential-squared fog like THREE.FogExp2.
func set_fog_exp2(color: Color, density: float) -> void:
	_set_fog(2, color, 0.0, 1.0, density)


func clear_fog() -> void:
	_set_fog(0, Color.BLACK, 0.0, 1.0, 0.0)


func _set_fog(mode: int, color: Color, near: float, far: float, density: float) -> void:
	for m: ShaderMaterial in [_pmat, _rmat]:
		m.set_shader_parameter("fog_mode", mode)
		m.set_shader_parameter("fog_color", Vector3(color.r, color.g, color.b))
		m.set_shader_parameter("fog_near", near)
		m.set_shader_parameter("fog_far", far)
		m.set_shader_parameter("fog_density", density)


func _material(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path) as Shader
	m.render_priority = 5
	return m


func _quad_mesh() -> ArrayMesh:
	# PlaneGeometry(1, 1): corners (+-0.5, +-0.5), the shaders take uv / along / across from VERTEX.xy
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, -0.5, 0.0), Vector3(0.5, -0.5, 0.0), Vector3(0.5, 0.5, 0.0), Vector3(-0.5, 0.5, 0.0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _multimesh(quad: Mesh, capacity: int, custom: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = custom
	mm.mesh = quad
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-5000.0, -5000.0, -5000.0), Vector3(10000.0, 10000.0, 10000.0))   # frustumCulled = false
	return mm


func _instance(node_name: String, mm: MultiMesh, mat: ShaderMaterial) -> MultiMeshInstance3D:
	var n := MultiMeshInstance3D.new()
	n.name = node_name
	n.multimesh = mm
	n.material_override = mat
	n.top_level = true                                    # world space whatever this node's own transform
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(n)
	return n


# ------------------------------------------------------------------------------------------------------------ the record

static func presets() -> PackedStringArray:
	return PackedStringArray(PRESETS.keys())


# JavaScript's Number(v) for the JSON-ish values a record can hold; NAN where it is NaN
static func _js_number(v: Variant) -> float:
	match typeof(v):
		TYPE_INT, TYPE_FLOAT:
			return float(v)
		TYPE_NIL:
			return 0.0
		TYPE_BOOL:
			return 1.0 if v else 0.0
		TYPE_STRING, TYPE_STRING_NAME:
			var t := String(v).strip_edges()
			if t.is_empty():
				return 0.0
			return t.to_float() if t.is_valid_float() else NAN
	return NAN


static func _clamp_to(rng: Array, src: Dictionary, key: String, fallback: float) -> float:
	if not src.has(key):
		return fallback
	var n := _js_number(src[key])
	if is_nan(n) or is_inf(n):
		return fallback
	return minf(float(rng[1]), maxf(float(rng[0]), n))


## normalizeObjectColor: "#rgb" / "rgb" / "#rrggbb" in any case -> "#rrggbb", else ""
static func _norm_color(v: Variant) -> String:
	if not (v is String or v is StringName):
		return ""
	var t := String(v).strip_edges()
	if t.begins_with("#"):
		t = t.substr(1)
	if t.length() != 3 and t.length() != 6:
		return ""
	t = t.to_lower()
	for i in t.length():
		if "0123456789abcdef".find(t[i]) < 0:
			return ""
	if t.length() == 3:
		t = t[0] + t[0] + t[1] + t[1] + t[2] + t[2]
	return "#" + t


## normalizeEffect: the stored effect, the preset filled in and the explicit fields clamped over it.
## The argument is the EFFECT dictionary itself (what record.effect holds), not the object record.
static func normalize(record: Dictionary) -> Dictionary:
	var gp: Variant = record.get("preset")
	var preset := "smoke"
	if (gp is String or gp is StringName) and PRESETS.has(String(gp)):
		preset = String(gp)
	var base: Dictionary = PRESETS[preset]
	var out := {"preset": preset}
	for key: String in LIMITS:
		out[key] = _clamp_to(LIMITS[key], record, key, float(base[key]))
	for key: String in VEC_LIMITS:
		var v: Dictionary = record[key] if record.get(key) is Dictionary else {}
		var b: Array = base[key]
		var o := {}
		var axes := ["x", "y", "z"]
		for i in 3:
			o[axes[i]] = _clamp_to(VEC_LIMITS[key], v, axes[i], float(b[i]))
		out[key] = o
	var col := _norm_color(record.get("color"))
	out["color"] = col if col != "" else String(base["color"])
	out["additive"] = bool(record["additive"]) if record.get("additive") is bool else bool(base["additive"])
	var sd := _js_number(record["seed"]) if record.has("seed") else NAN
	out["seed"] = int(clampf(floorf(sd + 0.5), 0.0, float(SEED_MAX))) if not (is_nan(sd) or is_inf(sd)) else 1
	return out


## three's Quaternion.setFromEuler(Euler(x, y, z, "XYZ")) for degrees: [x, y, z, w]
static func euler_quat_deg(rx: float, ry: float, rz: float) -> PackedFloat64Array:
	var c1 := cos(rx * DEG / 2.0)
	var c2 := cos(ry * DEG / 2.0)
	var c3 := cos(rz * DEG / 2.0)
	var s1 := sin(rx * DEG / 2.0)
	var s2 := sin(ry * DEG / 2.0)
	var s3 := sin(rz * DEG / 2.0)
	return PackedFloat64Array([s1 * c2 * c3 + c1 * s2 * s3, c1 * s2 * c3 - s1 * c2 * s3, c1 * c2 * s3 + s1 * s2 * c3, c1 * c2 * c3 - s1 * s2 * s3])


# ----------------------------------------------------------------------------------------------------------- the hashes

static func _mul32(a: int, b: int) -> int:
	a &= M32
	return ((a & 0xFFFF) * b + ((((a >> 16) * b) & 0xFFFF) << 16)) & M32


static func _mix32(h: int) -> int:
	h &= M32
	var x := h ^ (h >> 16)
	x = ((x & 0xFFFF) * 0x7feb352d + ((((x >> 16) * 0x7feb352d) & 0xFFFF) << 16)) & M32
	x ^= x >> 15
	x = ((x & 0xFFFF) * 0x846ca68b + ((((x >> 16) * 0x846ca68b) & 0xFFFF) << 16)) & M32
	return (x ^ (x >> 16)) & M32


## Uniform [0, 1) for (seed, birth frame, particle, channel); pure.
static func _rnd(seed_v: int, s: int, k: int, c: int) -> float:
	var h := _mix32(seed_v + _mul32(s, 0x27d4eb2f))
	h = _mix32(h ^ _mul32(k + 7, 0x165667b1))
	return float(_mix32(h + c)) / 4294967296.0


static func _hash_text(text: String) -> int:
	var h := 0x811c9dc5
	var u := text.to_utf16_buffer()          # charCodeAt: UTF-16 code units
	for i in range(0, u.size() - 1, 2):
		h = _mul32(h ^ (u[i] | (u[i + 1] << 8)), 0x01000193)
	return h & M32


static func _to_linear(c: float) -> float:
	return c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4)


static func linear_rgb(hex: String) -> PackedFloat64Array:
	return PackedFloat64Array([_to_linear(hex.substr(1, 2).hex_to_int() / 255.0), _to_linear(hex.substr(3, 2).hex_to_int() / 255.0), _to_linear(hex.substr(5, 2).hex_to_int() / 255.0)])


static func _smooth(x: float) -> float:
	return 1.0 if x >= 1.0 else (0.0 if x <= 0.0 else x * x * (3.0 - 2.0 * x))


# ------------------------------------------------------------------------------------------------------- the simulation

class Em:
	var id := ""
	var index := 0
	var trail := false
	var hidden := false
	var seed_v := 0
	var rate := 0.0
	var life := 0.0
	var size := 0.0
	var grow := 1.0
	var speed := 0.0
	var spread := 0.0
	var gravity := 0.0
	var opacity := 0.0
	var width := 0.0
	var wx := 0.0
	var wy := 0.0
	var wz := 0.0
	var ax := 0.0
	var ay := 0.0
	var az := 0.0
	var additive := false
	var rgb := PackedFloat64Array([1.0, 1.0, 1.0])
	var phase := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
	var fall_life := INF
	var drag := 1.5
	var sway := 0.0
	var curl := 0.0
	var curl_rate := 2.0
	var jitter := 0.0
	var fade_in := 0.05
	var fade_out := 1.0
	var life_var := 0.2
	var size_var := 0.3
	var grow_pow := 1.0
	var spin := 0.0
	var streak := 0.0
	var flicker := 0.0
	var twinkle := 0.0
	var lift := 0.0
	var droop := 0.0
	var tint := ""
	var clean := false
	var volume := false
	var top := false
	var pose_fn := Callable()
	var authored := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0])
	var poses := {}
	var levels := {}

	## Emission strength at integer frame s: 0 hidden, 1, or the "level" its pose_fn gives with the pose (a take hides or dims an emitter at a frame)
	func level(s: int) -> float:
		if hidden:
			return 0.0
		if not pose_fn.is_valid():
			return 1.0
		pose(s)
		return levels.get(maxi(0, s), 1.0)

	## [px, py, pz, qx, qy, qz, qw] at integer frame s (the pose at frame 0 before it); cached
	func pose(s: int) -> PackedFloat64Array:
		var at := maxi(0, s)
		if poses.has(at):
			return poses[at]
		var made := _make_pose(at)
		poses[at] = made
		return made

	func _make_pose(at: int) -> PackedFloat64Array:
		if pose_fn.is_valid():
			var r: Variant = pose_fn.call(id, at)
			if r is Transform3D:
				var t: Transform3D = r
				var q := t.basis.orthonormalized().get_rotation_quaternion()
				return PackedFloat64Array([t.origin.x, t.origin.y, t.origin.z, q.x, q.y, q.z, q.w])
			if r is Dictionary:
				var p: Variant = r.get("p", [0.0, 0.0, 0.0])
				var qq: Variant = r.get("q", [0.0, 0.0, 0.0, 1.0])
				var pv: Array = [p.x, p.y, p.z] if p is Vector3 else p
				var qv: Array = [qq.x, qq.y, qq.z, qq.w] if qq is Quaternion else qq
				if r.has("level"):
					levels[at] = float(r["level"])
				return PackedFloat64Array([float(pv[0]), float(pv[1]), float(pv[2]), float(qv[0]), float(qv[1]), float(qv[2]), float(qv[3])])
		return authored


static func _is_effect(rec: Dictionary) -> bool:
	return not rec.has("renderer") or rec["renderer"] == "effect"


static func _num0(rec: Dictionary, key: String) -> float:
	var v: Variant = rec.get(key)
	return 0.0 if v == null else _js_number(v)


static func _make_em(record: Dictionary, index: int, pose_fn: Callable) -> Em:
	var em := Em.new()
	em.index = index
	em.id = str(record.get("id", ""))
	em.hidden = record.get("hidden", false) == true
	em.pose_fn = pose_fn
	var raw: Variant = record.get("effect")
	var e := normalize(raw if raw is Dictionary else {})
	var preset: String = e["preset"]
	em.trail = preset == "trail"
	em.rate = e["rate"]
	em.life = e["life"]
	em.size = e["size"]
	em.grow = e["grow"]
	em.speed = e["speed"]
	em.spread = e["spread"]
	em.gravity = e["gravity"]
	em.opacity = e["opacity"]
	em.width = e["width"]
	em.wx = e["wind"]["x"]
	em.wy = e["wind"]["y"]
	em.wz = e["wind"]["z"]
	em.ax = e["area"]["x"]
	em.ay = e["area"]["y"]
	em.az = e["area"]["z"]
	em.additive = e["additive"]
	em.seed_v = _mix32(int(e["seed"]) ^ _hash_text(em.id))
	em.rgb = linear_rgb(e["color"])
	var look: Dictionary = LOOK.duplicate()
	look.merge(LOOKS.get(preset, {}), true)
	em.drag = look["drag"]
	em.sway = look["sway"]
	em.curl = look["curl"]
	em.curl_rate = look["curl_rate"]
	em.jitter = look["jitter"]
	em.fade_in = look["fade_in"]
	em.fade_out = look["fade_out"]
	em.life_var = look["life_var"]
	em.size_var = look["size_var"]
	em.grow_pow = look["grow_pow"]
	em.spin = look["spin"]
	em.streak = look["streak"]
	em.flicker = look["flicker"]
	em.twinkle = look["twinkle"]
	em.lift = look["lift"]
	em.droop = look["droop"]
	em.tint = look["tint"]
	em.clean = look["clean"]
	em.volume = look["volume"]
	em.top = look["top"]
	# Rain and snow fall from the box's top at terminal speed: they are gone once they reach its floor.
	var fall: float = em.gravity / em.drag - em.wy
	em.fall_life = em.ay / fall if em.top and fall > 0.0 else INF
	for c in 4:
		em.phase[c] = TAU * _rnd(em.seed_v, 0, -1, 90 + c)
	var q := euler_quat_deg(_num0(record, "rotX"), _num0(record, "rot"), _num0(record, "rotZ"))
	em.authored = PackedFloat64Array([_num0(record, "x"), _num0(record, "y"), _num0(record, "z"), q[0], q[1], q[2], q[3]])
	return em


## `v` turned by the pose's unit quaternion (indices 3..6), into `out`.
static func _rotate(q: PackedFloat64Array, x: float, y: float, z: float, out: PackedFloat64Array) -> void:
	var qx := q[3]
	var qy := q[4]
	var qz := q[5]
	var qw := q[6]
	var ix := qw * x + qy * z - qz * y
	var iy := qw * y + qz * x - qx * z
	var iz := qw * z + qx * y - qy * x
	var iw := -qx * x - qy * y - qz * z
	out[0] = ix * qw + iw * -qx + iy * -qz - iz * -qy
	out[1] = iy * qw + iw * -qy + iz * -qx - ix * -qz
	out[2] = iz * qw + iw * -qz + ix * -qy - iy * -qx


## How many times the births at s are split so a fast emitter still lays a continuous stream.
static func _split_at(em: Em, s: int, per_frame: float) -> float:
	if em.volume or not (em.size > 0.0):
		return 1.0
	var a := em.pose(s)
	var b := em.pose(s - 1)
	var need := sqrt((a[0] - b[0]) * (a[0] - b[0]) + (a[1] - b[1]) * (a[1] - b[1]) + (a[2] - b[2]) * (a[2] - b[2])) / (0.5 * em.size)
	return minf(8.0, maxf(1.0, need / per_frame))


## Every particle alive at `frame`, oldest birth first, as tuples (s, k, u, age, life, split).
static func _live(em: Em, frame: float, fps: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var last := int(floor(frame))
	var s := int(floor(frame - em.life * (1.0 + em.life_var) * fps)) - 1
	if em.hidden or not (em.rate > 0.0):
		return out
	while s <= last:
		var per_frame := em.rate * em.level(s) / fps
		if not (per_frame > 0.0):
			s += 1
			continue
		var split := _split_at(em, s, per_frame)
		var count := int(floor(per_frame * split + _rnd(em.seed_v, s, -1, 0)))
		for k in count:
			var life := minf(em.fall_life, em.life * (1.0 + em.life_var * (2.0 * _rnd(em.seed_v, s, k, 1) - 1.0)))
			var u := _rnd(em.seed_v, s, k, 2)
			var age := (frame - float(s) + u) / fps
			if age >= 0.0 and age <= life:
				out.append(float(s))
				out.append(float(k))
				out.append(u)
				out.append(age)
				out.append(life)
				out.append(split)
		s += 1
	return out


static func _rc(h2: int, c: int) -> float:
	return float(_mix32(h2 + c)) / 4294967296.0


## Particle (s, k) at `frame` into out[o..o+PSTRIDE); false when it is gone (under a volume's floor).
static func _particle_at(em: Em, s: int, k: int, u: float, age: float, life: float, split: float, frame: float, fps: float, out: PackedFloat64Array, o: int, turn: PackedFloat64Array) -> bool:
	var h2 := _mix32(_mix32(em.seed_v + _mul32(s, 0x27d4eb2f)) ^ _mul32(k + 7, 0x165667b1))
	var pose := em.pose(s)
	var a := age / life
	var ox := (_rc(h2, 3) - 0.5) * em.ax
	var oy := (em.ay if em.top else _rc(h2, 4) * em.ay) + em.lift * em.size
	var oz := (_rc(h2, 5) - 0.5) * em.az
	if not em.volume:
		_rotate(pose, ox, oy, oz, turn)
		ox = turn[0]
		oy = turn[1]
		oz = turn[2]
	# Born u frames before frame s (age counts from there), so on the line the emitter swept from s - 1 to s.
	var before := em.pose(s - 1)
	var bx := pose[0] + (before[0] - pose[0]) * u + ox
	var by := pose[1] + (before[1] - pose[1]) * u + oy
	var bz := pose[2] + (before[2] - pose[2]) * u + oz
	# A cone of half-angle spread x 90 deg about the emitter's local +Y.
	var cos_t := 1.0 - _rc(h2, 6) * (1.0 - cos(em.spread * PI / 2.0))
	var sin_t := sqrt(maxf(0.0, 1.0 - cos_t * cos_t))
	var phi := 2.0 * PI * _rc(h2, 7)
	var dx := sin_t * cos(phi)
	var dy := cos_t
	var dz := sin_t * sin(phi)
	if not em.volume:
		_rotate(pose, dx, dy, dz, turn)
		dx = turn[0]
		dy = turn[1]
		dz = turn[2]
	var speed := em.speed * (0.75 + 0.5 * _rc(h2, 8))
	var drag := em.drag
	# Velocity relaxes to the terminal one: the wind plus gravity / drag.
	var tx := em.wx
	var ty := em.wy - em.gravity / drag
	var tz := em.wz
	var v0x := dx * speed + (tx if em.volume else 0.0)
	var v0y := (dy - em.droop) * speed + (ty if em.volume else 0.0)
	var v0z := dz * speed + (tz if em.volume else 0.0)
	var e := exp(-drag * age)
	var f1 := (1.0 - e) / drag
	var x := bx + tx * age + (v0x - tx) * f1
	var y := by + ty * age + (v0y - ty) * f1
	var z := bz + tz * age + (v0z - tz) * f1
	# Drift: a sway frozen at birth, a slow lean of the whole plume, a per-particle curl and a little jitter.
	var tau := (float(s) + u) / fps
	var time := frame / fps
	var rise := age * sqrt(age)
	x += em.sway * (rise * sin(1.7 * tau + em.phase[0]) + 0.6 * age * sin(0.45 * time + em.phase[2]))
	z += em.sway * (rise * sin(1.3 * tau + em.phase[1]) + 0.6 * age * cos(0.37 * time + em.phase[3]))
	var curl := em.curl_rate * age + 2.0 * PI * _rc(h2, 9)
	x += em.curl * age * cos(curl) + em.jitter * age * (2.0 * _rc(h2, 10) - 1.0)
	y += em.jitter * 0.5 * age * (2.0 * _rc(h2, 11) - 1.0)
	z += em.curl * age * sin(curl) + em.jitter * age * (2.0 * _rc(h2, 12) - 1.0)
	# Nothing falls through the deck, and a volume's drops end at its floor.
	if y < 0.0 or (em.volume and y < pose[1]):
		return false
	var size := em.size * (1.0 + em.size_var * (2.0 * _rc(h2, 13) - 1.0)) * (1.0 + (em.grow - 1.0) * pow(a, em.grow_pow))
	var alpha := (em.opacity / split) * (_smooth(a / em.fade_in) if em.fade_in > 0.0 else 1.0) * pow(maxf(0.0, 1.0 - a), em.fade_out)
	if em.twinkle != 0.0:
		alpha *= 1.0 - em.twinkle * (0.5 + 0.5 * sin(3.0 * age + 2.0 * PI * _rc(h2, 17)))
	# Fire: a yellow core that reddens and dims as it rises; sparks cool too.
	var bright := 1.0
	var gg := 1.0
	var bb := 1.0
	var hot := 0.0
	if em.tint == "fire":
		bright = 1.2 * (1.0 - 0.35 * a)
		gg = 1.0 - 0.3 * a
		bb = 1.0 - 0.85 * a
		hot = pow(1.0 - a, 3.0)
	elif em.tint == "spark":
		bright = 1.6 * (1.0 - 0.4 * a)
		gg = 1.0 - 0.3 * a
		bb = 1.0 - 0.6 * a
		hot = 0.5 * pow(1.0 - a, 2.0)
	if em.flicker != 0.0:
		var flick := _rc(h2, 1000 + int(floor(frame)))
		bright *= 1.0 + em.flicker * (2.0 * flick - 1.0)
		size *= 1.0 + 0.3 * em.flicker * (flick - 0.5)
	out[o] = x
	out[o + 1] = y
	out[o + 2] = z
	out[o + 3] = size
	out[o + 4] = 2.0 * PI * _rc(h2, 14) + em.spin * (2.0 * _rc(h2, 15) - 1.0) * age
	out[o + 5] = 0.0 if em.clean else float(1 + int(floor(_rc(h2, 16) * 3.0)))
	out[o + 6] = 1.0 if em.additive else 0.0
	out[o + 7] = em.rgb[0] * bright
	out[o + 8] = (em.rgb[1] * gg + 0.45 * hot) * bright
	out[o + 9] = (em.rgb[2] * bb + 0.12 * hot) * bright
	out[o + 10] = alpha
	out[o + 11] = (tx + (v0x - tx) * e) * em.streak
	out[o + 12] = (ty + (v0y - ty) * e) * em.streak
	out[o + 13] = (tz + (v0z - tz) * e) * em.streak
	out[o + 14] = float(em.index)
	out[o + 15] = float(s)
	out[o + 16] = float(k)
	out[o + 17] = u
	return true


static func _catmull(p0: PackedFloat64Array, p1: PackedFloat64Array, p2: PackedFloat64Array, p3: PackedFloat64Array, base: int, t: float, out: PackedFloat64Array, o: int) -> void:
	for i in 3:
		var a := p0[base + i]
		var b := p1[base + i]
		var c := p2[base + i]
		var d := p3[base + i]
		out[o + i] = 0.5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (3.0 * b - a - 3.0 * c + d) * t * t * t)


## One ribbon edge pair [ax ay az bx by bz] at integer frame s (the emitter's pose, its local Y spanning the width).
static func _edge(em: Em, edges: Dictionary, last: int, s: int, half: float) -> PackedFloat64Array:
	var at := mini(last, s)
	if edges.has(at):
		return edges[at]
	var pose := em.pose(at)
	var off := PackedFloat64Array([0.0, 0.0, 0.0])
	_rotate(pose, 0.0, half, 0.0, off)
	var e := PackedFloat64Array([pose[0] - off[0], pose[1] - off[1], pose[2] - off[2], pose[0] + off[0], pose[1] + off[1], pose[2] + off[2]])
	edges[at] = e
	return e


static func _dist(a: PackedFloat64Array, ao: int, b: PackedFloat64Array, bo: int) -> float:
	var dx := a[ao] - b[bo]
	var dy := a[ao + 1] - b[bo + 1]
	var dz := a[ao + 2] - b[bo + 2]
	return sqrt(dx * dx + dy * dy + dz * dz)


## The trail ribbon at `frame` as SSTRIDE rows, older end first; clamped_out[0] = quads dropped by the cap.
static func _segments(em: Em, frame: float, fps: float, cap: int, clamped_out: Array) -> PackedFloat64Array:
	var half := em.width / 2.0
	var span := em.life * fps
	var last := int(floor(frame))
	var first := int(floor(frame - span))
	var edges := {}
	var res := PackedFloat64Array()
	var drawn := 0
	var clamped := 0
	var seg := PackedFloat64Array()
	seg.resize(12)
	for s in range(first, last):
		var e0 := _edge(em, edges, last, s, half)
		var e1 := _edge(em, edges, last, s + 1, half)
		var level := minf(em.level(s), em.level(s + 1))
		var move := maxf(_dist(e0, 0, e1, 0), _dist(e0, 3, e1, 3))
		if not (level > 0.0) or move < TRAIL_STILL_M:
			continue
		var fast := minf(1.0, (move * fps) / TRAIL_FULL_SPEED)
		var before := _edge(em, edges, last, s - 1, half)
		var after := _edge(em, edges, last, s + 2, half)
		for j in TRAIL_SUBSTEPS:
			var t0 := float(j) / TRAIL_SUBSTEPS
			var t1 := float(j + 1) / TRAIL_SUBSTEPS
			var alpha0 := em.opacity * level * pow(maxf(0.0, 1.0 - (frame - float(s) - t0) / span), 1.5) * fast
			var alpha1 := em.opacity * level * pow(maxf(0.0, 1.0 - (frame - float(s) - t1) / span), 1.5) * fast
			if alpha0 <= 0.0 and alpha1 <= 0.0:
				continue
			if drawn >= cap:
				clamped += 1
				continue
			drawn += 1
			_catmull(before, e0, e1, after, 0, t0, seg, 0)
			_catmull(before, e0, e1, after, 3, t0, seg, 3)
			_catmull(before, e0, e1, after, 0, t1, seg, 6)
			_catmull(before, e0, e1, after, 3, t1, seg, 9)
			res.append_array(seg)
			res.append(alpha0)
			res.append(alpha1)
			res.append(em.rgb[0])
			res.append(em.rgb[1])
			res.append(em.rgb[2])
			res.append(1.0 if em.additive else 0.0)
			res.append(float(em.index))
	clamped_out[0] = clamped
	return res


## Every effect record's particles and ribbons at `frame` (simulate.js evaluateEffects).
## Returns { emitters: [ids in order], particles: PackedFloat64Array (PSTRIDE per particle, oldest birth first per emitter),
## particle_count, segments: PackedFloat64Array (SSTRIDE per quad), segment_count,
## stats: { id: { alive, clamped, emitter: [x, y, z], min: [..], max: [..] } } }.
static func evaluate(records: Array, frame: float, fps: float, pose_fn: Callable = Callable()) -> Dictionary:
	var fps_v := fps if fps > 0.0 else 24.0
	var ems: Array = []
	for rec: Variant in records:
		if rec is Dictionary and _is_effect(rec):
			ems.append(_make_em(rec, ems.size(), pose_fn))
	var lives: Array = []
	var total := 0
	var trails := 0
	for em: Em in ems:
		var live := PackedFloat64Array()
		if em.trail:
			trails += 1
		else:
			live = _live(em, frame, fps_v)
		lives.append(live)
		total += live.size() / 6
	var trail_cap := EFFECT_SEGMENT_CAP / maxi(1, trails)
	var keeps: Array = []
	var max_out := 0
	for i in ems.size():
		var cnt: int = (lives[i] as PackedFloat64Array).size() / 6
		var kp := (cnt * EFFECT_PARTICLE_CAP) / total if total > EFFECT_PARTICLE_CAP else cnt
		keeps.append(kp)
		max_out += kp
	var particles := PackedFloat64Array()
	particles.resize(max_out * PSTRIDE)
	var segments := PackedFloat64Array()
	var pn := 0
	var sn := 0
	var stats := {}
	var turn := PackedFloat64Array([0.0, 0.0, 0.0])
	var ids: Array = []
	for i in ems.size():
		var em: Em = ems[i]
		ids.append(em.id)
		var pe := em.pose(maxi(0, int(floor(frame))))
		var st := {"alive": 0, "clamped": 0, "emitter": [pe[0], pe[1], pe[2]], "min": [INF, INF, INF], "max": [-INF, -INF, -INF]}
		stats[em.id] = st
		var mn: Array = st["min"]
		var mx: Array = st["max"]
		if em.trail:
			var cl := [0]
			var seg := _segments(em, frame, fps_v, trail_cap, cl)
			st["clamped"] = cl[0]
			var m := seg.size() / SSTRIDE
			st["alive"] = m
			for q in m:
				var sb := q * SSTRIDE
				for pt in 4:
					for c in 3:
						var sv := seg[sb + pt * 3 + c]
						mn[c] = minf(mn[c], sv)
						mx[c] = maxf(mx[c], sv)
			segments.append_array(seg)
			sn += m
			continue
		var live: PackedFloat64Array = lives[i]
		var n := live.size() / 6
		var keep: int = keeps[i]
		st["clamped"] = n - keep
		var alive := 0
		for idx in n:
			if keep < n and ((idx + 1) * keep) / n == (idx * keep) / n:
				continue
			var o := pn * PSTRIDE
			var b := idx * 6
			if not _particle_at(em, int(live[b]), int(live[b + 1]), live[b + 2], live[b + 3], live[b + 4], live[b + 5], frame, fps_v, particles, o, turn) or particles[o + 10] < 5e-4:
				continue
			pn += 1
			alive += 1
			var half := particles[o + 3] / 2.0
			for c in 3:
				mn[c] = minf(mn[c], particles[o + c] - half)
				mx[c] = maxf(mx[c], particles[o + c] + half)
		st["alive"] = alive
	particles.resize(pn * PSTRIDE)
	return {"emitters": ids, "particles": particles, "particle_count": pn, "segments": segments, "segment_count": sn, "stats": stats}


# ---------------------------------------------------------------------------------------------------- the sprite atlas

static func _hash(x: float, y: float, v: float) -> float:
	var h := sin(x * 127.1 + y * 311.7 + v * 74.7) * 43758.5453
	return h - floorf(h)


static func _noise(x: float, y: float, v: float) -> float:
	var ix := floorf(x)
	var iy := floorf(y)
	var fx := x - ix
	var fy := y - iy
	var sx := fx * fx * (3.0 - 2.0 * fx)
	var sy := fy * fy * (3.0 - 2.0 * fy)
	var top := _hash(ix, iy, v) + (_hash(ix + 1.0, iy, v) - _hash(ix, iy, v)) * sx
	var bottom := _hash(ix, iy + 1.0, v) + (_hash(ix + 1.0, iy + 1.0, v) - _hash(ix, iy + 1.0, v)) * sx
	return top + (bottom - top) * sy


## puffAtlas(): RGBA8 bytes of the 128x128 2x2 atlas of soft puffs (cell 0 a clean round falloff, cells 1-3 seeded wisps).
static func puff_atlas_data() -> PackedByteArray:
	var size := 128
	var cell := 64
	var data := PackedByteArray()
	data.resize(size * size * 4)
	for v in 4:
		for y in cell:
			for x in cell:
				var nx := (float(x) + 0.5) / cell * 2.0 - 1.0
				var ny := (float(y) + 0.5) / cell * 2.0 - 1.0
				var r := sqrt(nx * nx + ny * ny)
				var a := exp(-r * r * 4.2) * (1.0 - minf(1.0, maxf(0.0, (r - 0.82) / 0.18)))
				if v > 0:
					var fbm := 0.55 * _noise(nx * 3.0 + 5.0, ny * 3.0, v) + 0.3 * _noise(nx * 6.0, ny * 6.0 + 3.0, v) + 0.15 * _noise(nx * 12.0 + 1.0, ny * 12.0, v)
					a *= minf(1.0, maxf(0.0, 1.6 * fbm - 0.25))
				var i := (((v >> 1) * cell + y) * size + (v & 1) * cell + x) * 4
				var byte := int(floor(255.0 * minf(1.0, a) + 0.5))
				data[i] = byte
				data[i + 1] = byte
				data[i + 2] = byte
				data[i + 3] = byte
	return data


## The sprite texture (mipmapped, linear), generated like effect-meshes.js puffAtlas(); no image files.
static func puff_atlas() -> ImageTexture:
	if _atlas == null:
		var img := Image.create_from_data(128, 128, false, Image.FORMAT_RGBA8, puff_atlas_data())
		img.generate_mipmaps()
		_atlas = ImageTexture.create_from_image(img)
	return _atlas
