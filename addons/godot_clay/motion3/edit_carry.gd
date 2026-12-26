extends RefCounted
## A take's timing edit (take_edit.gd: cuts, speeds, removed segments, a trim) carried onto the next take compiled for the same person, so a new compile does
## not throw the timing away. The segments keep their source frames: with the same frame count the edit stays as it is; on another one a segment that ran
## to the old last frame runs to the new one, one past the new end drops out and one across it is clipped.
## Ported from CozyClay 3.3.10 src/motion3/edit-carry.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const TakeEdit := preload("res://addons/godot_clay/motion3/take_edit.gd")
const RESET := "motion.resetTiming plays the take as compiled"

## null (nothing to carry) or {edit (null: dropped), note}.
static func carry(edit: Variant, old_frames: int, new_frames: int) -> Variant:
	var was := TakeEdit.normalize(edit, old_frames)
	if was.is_empty() or TakeEdit.is_identity(was, old_frames): return null
	if old_frames == new_frames: return {"edit": was, "note": "kept the timing edit of the take it replaced (%d segments); %s" % [was.size(), RESET]}
	var last := new_frames - 1; var next := []
	for i in was.size():
		var s: Dictionary = was[i].duplicate(); s.sourceEnd = last if i == was.size() - 1 and s.sourceEnd == old_frames - 1 else mini(s.sourceEnd, last)
		if s.sourceStart <= s.sourceEnd: next.append(s)
	if next.is_empty() or TakeEdit.is_identity(next, new_frames): return {"edit": null, "note": "dropped the timing edit of the take it replaced: nothing of it is left on the new %d frames (it had %d)" % [new_frames, old_frames]}
	return {"edit": next, "note": "kept the timing edit of the take it replaced (%d segments) on the new %d frames (it had %d); %s" % [next.size(), new_frames, old_frames, RESET]}

## The new take with the old one's timing edit on it: {take, note?}.
static func onto(old: Dictionary, new: Dictionary) -> Dictionary:
	var c: Variant = carry(old.get("edit"), int(old.get("frameCount", 0)), int(new.frameCount)) if old.get("edit") else null
	if c == null: return {"take": new}
	var out := new.duplicate(); if c.edit != null: out["edit"] = c.edit
	return {"take": out, "note": c.note}
