extends SceneTree
## tests/golden/gen_golden_cartoon.gd — provenance of tests/golden/rig_golden.json. NOT part of the test run.
## It runs the ORIGINAL engine (godot_cartoon project/camera/cam_rig.gd, the code godot_clay was pulled out of) on a
## stand-in for godot_cartoon's main.gd and writes the framing of every frame. tests/test_rig.gd then asks the
## decoupled engine (addons/godot_clay/cam_rig.gd) for the same frames and expects the same numbers, bit for bit.
##   godot --headless --path <godot_cartoon>/project -s <godot_clay>/tests/golden/gen_golden_cartoon.gd -- out=<godot_clay>/tests/golden/rig_golden.json
## The subject paths below (motion_state) are duplicated in tests/test_rig.gd: change both or neither.

# loaded at run time: this file also sits in godot_clay, where that path does not exist
var Rig: GDScript = load("res://camera/cam_rig.gd")


class Motion extends RefCounted:
	var id := ""

	func state(f: float) -> Dictionary:
		return motion_state(id, f)

	static func motion_state(who: String, f: float) -> Dictionary:
		if who == "walker":                                 # stands, walks +X, turns the corner, walks -Z, stops
			var d := minf(maxf(f - 12.0, 0.0) / 24.0 * 1.3, 9.5)
			var x := 10.0 + minf(d, 5.0)
			var z := -2.0 - maxf(d - 5.0, 0.0)
			return {"pos": Vector3(x, 0.02 * sin(f * 0.7), z), "yaw": PI * 0.5 if d < 5.0 else PI, "lean": 0.1 * sin(f * 0.05), "hips_y": -0.03 * absf(sin(f * 0.35))}
		return {"pos": Vector3(12.5 + 0.3 * sin(f * 0.02), 0.0, -4.0), "yaw": 0.4 * sin(f / 37.0), "lean": 0.0}      # "sitter"


class Actor extends RefCounted:
	var motion: Motion
	var eye_h := 1.52


class Main extends Node:
	var sheet := {}
	var args := {}
	var DATA := "res://__none__/"
	var actors := {}
	var scene_script: Variant = null
	var cam: Camera3D = null


static func sheet_data() -> Dictionary:
	return {
		"cast": {"walker": {"pos": [10, 0, -2]}, "sitter": {"pos": [12.5, 0, -4]}, "statue": {"pos": [14, 0.4, -6.5]}},
		"targets": {"door": [16.0, 1.1, -3.0], "lamp": [9.5, 2.4, -7.0]},
		"camera": [
			{"from": 0, "to": 60, "mode": "keys", "anchor": "sitter", "interp": "dolly", "ease": "inout", "keys": [
				{"f": 0, "pos": [13.4, 1.6, 0.5], "yaw": 8, "pitch": -2, "mm": 28},
				{"f": 30, "pos": [12.9, 1.5, -1.6], "aim": "sitter", "mm": 50, "roll": 3, "ease": "out"},
				{"f": 59, "pos": [11.2, 1.3, -2.4], "aim": [12.5, 1.4, -4.0], "mm": 70}]},
			{"from": 60, "to": 110, "mode": "keys", "interp": "linear", "ease": "smooth", "roll": [0, 12], "aim": {"ids": ["sitter", "walker"], "dy": -0.1}, "keys": [
				{"f": 60, "pos": [8.0, 1.7, 1.0], "yaw": -40, "pitch": -3, "mm": 35},
				{"f": 109, "pos": [9.5, 2.3, 0.2], "yaw": -30, "pitch": -8, "mm": 40}]},
			{"from": 110, "to": 170, "mode": "keys", "interp": "flow", "anchor": "door", "shake": {"amp": 0.02, "rot": 0.5, "freq": 1.6, "seed": 7}, "keys": [
				{"f": 110, "pos": [18.0, 1.2, 0.0], "aim": "door", "mm": 24},
				{"f": 140, "pos": [19.5, 1.8, -2.5], "aim": "door", "mm": 35},
				{"f": 169, "pos": [18.2, 2.6, -5.5], "aim": "statue", "mm": 50}]},
			{"from": 170, "to": 250, "mode": "follow", "who": "walker", "distance": 2.6, "height": 1.45, "orbit": 142, "response": 0.6, "aim_response": 0.3, "lead": 0.2,
				"aim_height": 1.3, "pitch_offset": 3, "max_speed": 2.5, "mm": [40, 55], "shake": 0.8},
			{"from": 250, "to": 300, "mode": "follow", "who": "statue", "mm": 85, "roll": -4},
			{"from": 300, "to": 360, "mode": "rail", "path": [[8, 1], [11, 1.6], [14.5, 0.4], [15.5, -3.5]], "crane": [[0, 1.2], [0.4, 1.9], [0.7, 1.7], [1, 2.6]],
				"who": "walker", "distance": 2.5, "response": 0.5, "max_dolly_speed": 3, "timing": {"cuts": [{"t": 0.5, "d": 0.3}], "envelopes": [[0.2, 1, 1.8], [2, 1, 0.1, 0.4]]}, "mm": 32},
			{"from": 360, "to": 400, "mode": "rail", "path": [[9.0, 1.4, 0.5], [11.5, 1.5, 1.0], [14.0, 2.1, -0.5]], "aim": ["sitter", "lamp"], "ease": "inout", "start": "nearest", "mm": [30, 45], "shake": 0.5},
			{"from": 400, "to": 430, "mode": "rail", "path": [[8, 1], [12, 2], [16, 0]], "height": 1.3, "pitch": -6, "mm": 21},
			{"from": 20, "to": 28, "mode": "keys", "keys": [{"f": 20, "pos": [10.0, 3.0, 2.0], "aim": "walker", "mm": 100}]},
			{"from": 430, "to": 440, "mode": "follow", "who": "nobody"}]}


func _init() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1]
	var main := Main.new()
	var sheet_json := JSON.stringify(sheet_data())            # the engine sees the sheet as parsed JSON, like a real cue sheet
	main.sheet = JSON.parse_string(sheet_json)
	for id in ["walker", "sitter"]:
		var ac := Actor.new()
		ac.motion = Motion.new()
		ac.motion.id = id
		main.actors[id] = ac
	var rig: RefCounted = Rig.new()
	rig.setup(main)
	var frames := []                                          # per frame: the 7 doubles as hex (exact bits), "" = no usable block
	for f in range(-2, 445):
		var fr: Variant = rig.framing_at(f)
		frames.append("" if fr == null else PackedFloat64Array([fr.x, fr.y, fr.z, fr.yaw, fr.pitch, float(fr.get("roll", 0.0)), fr.mm]).to_byte_array().hex_encode())
	var fo := FileAccess.open(a["out"], FileAccess.WRITE)
	fo.store_string(JSON.stringify({"_doc": "Framings of godot_cartoon's original camera engine (project/camera/cam_rig.gd at commit 028a905), written by tests/golden/gen_golden_cartoon.gd. frames[k] = frame first + k: x, y, z, yaw, pitch, roll, mm as 7 little-endian doubles in hex; \"\" = no usable block.",
		"first": -2, "sheet_json": sheet_json, "errors": rig.errors.size(), "frames": frames}, "", false))
	fo.close()
	print("[golden] wrote ", a["out"], ": ", frames.size(), " frames, ", rig.errors.size(), " block error(s)")
	main.free()
	quit()
