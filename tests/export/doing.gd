extends "res://tests/export/lib.gd"
## Commands of shots done on both sides one after the other (studio.mjs): what is answered and the state after it.   License: AGPL-3.0-or-later (godot_clay).
const Do := preload("res://addons/godot_clay/shots/commands.gd")
const Framing := preload("res://addons/godot_clay/shots/framing.gd")

## The state of a scene of studio.mjs for our side.
func state_of(s: Dictionary) -> Dictionary:
	var boxes: Dictionary = JS.dict(s.get("boxes")); var out := {"characters": s.characters, "objects": s.objects, "shotDocument": {"shots": s.shots}, "frame": int(s.frame), "frameCount": int(s.frameCount), "camera": s.camera, "filmback": s.filmback, "sceneId": "scene", "cameraPresetId": s.get("cameraPresetId"),
		"box_of": func(e: Dictionary, _s: Dictionary) -> Variant: return boxes.get(e.id)}
	for k: String in ["activeId", "fovDeg", "manual", "selectedShotId"]: if s.get(k) != null: out[k] = s[k]
	if s.has("view"): out["view"] = s.view.merged({"fovDeg": s.get("fovDeg", s.view.fovDeg)}, true)
	if s.has("rail"): var rail: Dictionary = s.rail; out["rail_at"] = func(id: Variant, _f: float) -> Variant: return rail.shown if id == rail.id else null
	return out
## What of an answer both sides know: a refusal by its code and words, but the words of the original's argument reader ("$.args…") only by the code.
func answered(group: String, what: String, got: Dictionary, want: Dictionary, tol := 1e-9) -> void:
	if want.has("error") or got.has("error"):
		if not (want.has("error") and got.has("error")): check(group, what + " refused", got.get("error"), want.get("error")); return
		check(group, what + " code", got.get("code"), want.get("code"))
		if not str(want.error).begins_with("$.args"): letters(group, what + " words", got.error, want.error)
		return
	var ours := got.duplicate(); ours.erase("state"); check(group, what, ours, want, tol, false)
func after(group: String, what: String, st: Dictionary, want: Dictionary, tol := 1e-9) -> void:
	var c: Variant = st.get("camera"); check(group, what + " after", {"shots": Do.shots_of(st), "frameCount": st.frameCount, "camera": c, "manual": st.get("manual", false), "fovDeg": st.get("fovDeg"), "frame": st.frame, "preset": st.get("cameraPresetId")}, want, tol, false)
