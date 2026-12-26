extends SceneTree
## tests/test_look.gd — the look port against CozyClay's own values (tests/look_parity.mjs writes the reference).
##   godot --headless --path . -s res://tests/test_look.gd -- ref=<look_ref.json>
## Compares: the ten pattern tiles byte for byte (md5), the preset table, finish roughness, tints, auto colours,
## auto-flat, every lighting preset's resolved stage look in both themes (and the environment map's pixels), the haze
## range; then the figure rules that need no renderer. License: AGPL-3.0-or-later (godot_clay).

const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
const StageLook := preload("res://addons/godot_clay/look/stage_look.gd")
const StageLight := preload("res://addons/godot_clay/stage/stage_light.gd")
const Patterns := preload("res://addons/godot_clay/look/clay_patterns.gd")
const ClayFigure := preload("res://addons/godot_clay/look/clay_figure.gd")

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("[look] FAIL ", what)


## Every key of `want` is in `got` with the same value (numbers within eps); returns the first difference or "".
func diff(want: Variant, got: Variant, path: String, eps := 1e-6) -> String:
	if want is Dictionary:
		if not (got is Dictionary):
			return path + ": not a dictionary"
		for k: String in want:
			if not got.has(k):
				if want[k] == null:
					continue
				return path + "." + k + ": missing"
			var d := diff(want[k], got[k], path + "." + k, eps)
			if d != "":
				return d
		return ""
	if want is Array:
		if not (got is Array or got is PackedFloat32Array or got is PackedByteArray) or got.size() != want.size():
			return path + ": array differs"
		for i in want.size():
			var d := diff(want[i], got[i], "%s[%d]" % [path, i], eps)
			if d != "":
				return d
		return ""
	if want is float or want is int:
		if not (got is float or got is int) or absf(float(want) - float(got)) > eps * maxf(1.0, absf(float(want))):
			return "%s: %s != %s" % [path, str(want), str(got)]
		return ""
	if want == null:
		return "" if got == null else "%s: null != %s" % [path, str(got)]
	if want is bool:
		return "" if got is bool and got == want else "%s: %s != %s" % [path, str(want), str(got)]
	return "" if str(want).to_lower() == str(got).to_lower() else "%s: %s != %s" % [path, str(want), str(got)]


func _init() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else ""
	var ref: Variant = JSON.parse_string(FileAccess.get_file_as_string(a.get("ref", "out/test/look_ref.json")))
	if not (ref is Dictionary):
		print("[look] no reference file")
		quit(2)
		return

	# pattern tiles: every byte
	for name: String in ref["patterns"]:
		var px := Patterns.pixels(name)
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_MD5)
		ctx.update(px)
		var md5 := ctx.finish().hex_encode()
		ok(md5 == ref["patterns"][name]["md5"], "pattern %s md5 %s != %s (head %s vs %s)" % [name, md5, ref["patterns"][name]["md5"], str(px.slice(0, 8)), str(ref["patterns"][name]["head"].slice(0, 8))])

	# the preset table, finishes, tints
	ok(ClayLook.LOOKS.size() == ref["looks"].size(), "preset count")
	var d := diff(ref["looks"], ClayLook.LOOKS, "looks")
	ok(d == "", d)
	d = diff(ref["finishes"], ClayLook.FINISH_ROUGHNESS, "finishes")
	ok(d == "", d)
	for key: String in ref["tints"]:
		var parts := key.split("|")
		var got: String = ClayLook.look_tint(null if parts[1] == "" else parts[1], parts[0])
		ok(got.to_lower() == str(ref["tints"][key]).to_lower(), "tint %s: %s != %s" % [key, got, ref["tints"][key]])

	# auto colour, auto-flat
	for id: String in ref["auto"]:
		ok(ClayLook.auto_color_hex(id) == ref["auto"][id], "auto colour '%s': %s != %s" % [id, ClayLook.auto_color_hex(id), ref["auto"][id]])
	var flat: ShaderMaterial = ClayLook.auto_flat_material("#4a7bd9")
	var af: Dictionary = ref["autoFlat"]
	ok(is_equal_approx(flat.get_shader_parameter("roughness"), af["roughness"]) and is_equal_approx(flat.get_shader_parameter("emissive_intensity"), af["emissiveIntensity"])
		and (flat.get_shader_parameter("emissive") as Color).to_html(false) == str(af["emissive"]).trim_prefix("#").to_lower()
		and (flat.get_shader_parameter("base_color") as Color).to_html(false) == str(af["color"]).trim_prefix("#").to_lower(), "auto-flat material")

	# stage looks: those of 3.3 are stage/stage_light.gd, those before (our own shots) look/stage_look.gd. The reference says which it is.
	var made_by := (str(ref.get("version", "0")) + ".0").split("."); var of_33 := int(made_by[0]) * 100 + int(made_by[1]) >= 303
	if ref.has("stage"):
		for key: String in ref["stage"]:
			var parts := key.split("|")
			var want: Dictionary = ref["stage"][key]
			var grid := parts[1] == "grid"
			var rec := StageLight.apply_recipe({}, parts[0]) if of_33 else StageLook.recipe(parts[0])
			var bright: Variant = null if grid else rec["lighting"]
			var sun: Variant = null if grid else rec["keyLight"]
			var theme := "dark" if grid else parts[1]
			var look := StageLight.look(bright, sun, theme, grid) if of_33 else StageLook.stage_look(bright, sun, theme, grid)
			d = diff(want["look"], look, "stage[%s]" % key, 1e-5)
			ok(d == "", d)
			d = diff(want["key"], StageLight.key_light(sun) if of_33 else StageLook.create_key_light(sun), "key[%s]" % key)
			ok(d == "", d)
			if want["env"] != null:
				var px := StageLook.environment_pixels(look["env"])
				var at := 4 * (40 * 128 + 90)
				var sum := 0.0
				for v in px:
					sum += v
				ok(diff(want["env"]["head"], Array(px.slice(0, 4)), "env head", 1e-5) == "" and diff(want["env"]["mid"], Array(px.slice(at, at + 4)), "env mid", 1e-5) == ""
					and absf(sum - want["env"]["sum"]) < 1e-4 * absf(want["env"]["sum"]), "environment map of %s (sum %f vs %f)" % [key, sum, want["env"]["sum"]])
		for pair: Array in ref["haze"]:
			d = diff(pair[1], StageLight.haze(pair[0]) if of_33 else StageLook.haze_range(pair[0]), "haze[%s]" % str(pair[0]))
			ok(d == "", d)
	else:
		ok(false, "the reference has no stage looks: " + str(ref.get("stageError")))

	# figures: the rules that need no renderer
	ok(ClayFigure.part_for_bone("mixamorig:LeftForeArm") == "leftForeArm" and ClayFigure.part_for_bone("mixamorig_RightHandIndex1") == "rightHand"
		and ClayFigure.part_for_bone("mixamorigSpine2") == "torso" and ClayFigure.part_for_bone("HeadTop_End") == "head" and ClayFigure.part_for_bone("Tail") == "", "part for bone")
	ok(ClayFigure.normalize_bone_name("mixamorig:Left_Arm") == "mixamorigleftarm", "bone name normalisation")
	ok(ClayFigure.PART_COLOURS.size() == 14 and ClayFigure.POSE_BONES.size() == 20, "figure tables")
	var q := ClayFigure._euler_quat([1.5632, 0.1164, -0.2889])
	# poses.js qFromEuler(1.5632, 0.1164, -0.2889)
	var c1 := cos(1.5632 / 2); var c2 := cos(0.1164 / 2); var c3 := cos(-0.2889 / 2)
	var s1 := sin(1.5632 / 2); var s2 := sin(0.1164 / 2); var s3 := sin(-0.2889 / 2)
	var want_q := Quaternion(s1 * c2 * c3 + c1 * s2 * s3, c1 * s2 * c3 - s1 * c2 * s3, c1 * c2 * s3 + s1 * s2 * c3, c1 * c2 * c3 - s1 * s2 * s3)
	ok(q.is_equal_approx(want_q) or q.is_equal_approx(-want_q), "pose Euler order")
	for posture: String in ["stand", "sit", "lie"]:
		var fig := ClayFigure.build({"model": "proxy-figure", "posture": posture, "position": [1, 0, 2], "rot": 90})
		var body: Node3D = fig.get_node("Body")
		ok(body.get_child_count() == (3 if posture == "sit" else 2) and fig.position == Vector3(1, 0, 2)
			and is_equal_approx(fig.rotation.y, ClayFigure.proxy_yaw(90, posture)), "proxy figure " + posture)
		var torso: MeshInstance3D = body.get_node("Torso")
		ok(is_equal_approx((torso.mesh as CapsuleMesh).height, 0.85 if posture == "sit" else 1.45) and is_equal_approx(body.get_node("Head").position.y, (0.85 if posture == "sit" else 1.45) + 0.13), "proxy sizes " + posture)
		fig.free()
	ok(ClayLook.presets().size() == 14 and ClayLook.lighting_presets().size() == 8, "preset lists")
	var prim := ClayLook.primitive("capsule", {"material": "glass"})
	var pm: MeshInstance3D = prim.get_node("Mesh")
	ok(pm.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and pm.material_override.get_meta("clay_transmission"), "glass casts no shadow")
	prim.free()

	print("[look] %d checks, %d fails" % [checks, fails])
	quit(1 if fails > 0 else 0)
