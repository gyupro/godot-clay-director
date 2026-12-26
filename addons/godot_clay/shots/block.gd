extends RefCounted
## The camera instruction of one shot, whole: keys, a camera that follows, or rails with a crane, a head and a lens of their own.
## Ported from CozyClay 3.3.10: src/camera-block.js.   License: AGPL-3.0-or-later (godot_clay).
## {mode: "keys" | "follow" | "rail", followCam: {distance, height, response, lead, railStartMode, pitchOffsetDeg, orbitOffsetDeg}, cameraRail: [{x, z}] | null,
##  railFollow (rail_schedule.gd), craneHeight: {points: [{t, height, yawDeg?, pitchDeg?}]} | null, dollyTiming: {cuts, envelopes} | null,
##  and with rails, each only when it is there: aim: {ids, height?, picked?} | {point}, head (rail_head.gd), focalMm, rollDeg, aimTake: {startFrame, samples: [{yaw, pitch}]}}
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Head := preload("res://addons/godot_clay/shots/rail_head.gd")
const Way := preload("res://addons/godot_clay/stage/way.gd")
const MODES := ["keys", "follow", "rail"]
const FOLLOW := {"distance": 3.0, "height": 1.6, "response": 0.7, "lead": 0.25, "railStartMode": "head", "pitchOffsetDeg": 0.0, "orbitOffsetDeg": 0.0}

## The named fields of a record that has them.
static func only(d: Variant, keys: Array) -> Dictionary:
	var out := {}
	if d is Dictionary: for k: String in keys: if d.has(k): out[k] = d[k]
	return out
static func _aim_take(v: Variant) -> Variant:
	if not v is Dictionary or not JS.is_int(v.get("startFrame")) or v.startFrame < 0 or not v.get("samples") is Array or v.samples.is_empty() or v.startFrame + v.samples.size() > 28800: return null
	if not v.samples.all(func(s: Variant) -> bool: return s is Dictionary and JS.is_num(s.get("yaw")) and JS.is_num(s.get("pitch"))): return null
	return {"startFrame": v.startFrame, "samples": v.samples.map(func(s: Dictionary) -> Dictionary: return {"yaw": s.yaw, "pitch": s.pitch})}
## Heights along the rail, at most eight, the first at its start and the last at its end; an old pair {start, end} is two of them.
static func crane(v: Variant) -> Variant:
	if not v is Dictionary: return null
	var raw: Variant = v.points if v.get("points") is Array else [{"t": 0.0, "height": v.start}, {"t": 1.0, "height": v.end}] if JS.is_num(v.get("start")) and JS.is_num(v.get("end")) else null
	if raw == null: return null
	var from := []
	for p: Variant in raw:
		if not p is Dictionary or not JS.is_num(p.get("t")) or not JS.is_num(p.get("height")): continue
		var mark := {"t": clampf(p.t, 0.0, 1.0), "height": maxf(0.1, p.height)}; mark.merge(Head.mark_turn(p)); from.append(mark)
	from = JS.sorted_by(from, func(p: Dictionary) -> float: return p.t); var out := []
	for i in from.size(): if i == from.size() - 1 or from[i + 1].t - from[i].t > 1e-6: out.append(from[i])
	out = out.slice(0, 8)
	if out.size() < 2: return null
	out[0]["t"] = 0.0; out[-1]["t"] = 1.0; return {"points": out}
static func _rail_follow(v: Variant) -> Variant:
	if not v is Dictionary or not v.get("mode") in ["off", "range"]: return null
	return {"mode": "off"} if v.mode == "off" else {"mode": "range"}.merged(only(v, ["startFrame", "endFrame"]))
static func _aim(v: Variant) -> Variant:
	var ids := JS.list(JS.field(v, "ids")).filter(Rec.text).slice(0, 4)
	if ids.size():
		var out := {"ids": ids}
		if JS.is_num(v.get("height")): out["height"] = v.height
		if v.get("picked") is bool and v.picked: out["picked"] = true
		return out
	var p: Variant = JS.field(v, "point"); return {"point": {"x": p.x, "y": p.y, "z": p.z}} if p is Dictionary and ["x", "y", "z"].all(func(k: String) -> bool: return JS.is_num(p.get(k))) else null
## A roll in degrees, the camera's top to the left of the picture when it is positive, inside -180..180.
static func roll(v: Variant) -> float:
	if not JS.is_num(v): return 0.0
	var w := fmod(fmod(v + 180.0, 360.0) + 360.0, 360.0) - 180.0; return (180.0 if v > 0.0 else -180.0) if w == -180.0 else w + 0.0
## What a block with rails carries besides them.
static func rail_fields(v: Dictionary, rail: Variant) -> Dictionary:
	var out := {}
	if rail == null: return out
	var aim: Variant = _aim(v.get("aim")); var head: Variant = Head.clone(v.get("head")); var r := roll(v.get("rollDeg")); var take: Variant = _aim_take(v.get("aimTake"))
	if aim != null: out["aim"] = aim
	if head != null: out["head"] = head
	if JS.is_num(v.get("focalMm")) and v.focalMm > 0.0: out["focalMm"] = v.focalMm
	if r: out["rollDeg"] = r
	if take != null: out["aimTake"] = take
	return out
static func timing(v: Variant) -> Variant: var t: Variant = Way._timing(v); return null if Way.timing_is_flat(t) else t

## A whole block from a part of one or a stored one.
static func create(input: Variant = null) -> Dictionary:
	var v: Dictionary = input if input is Dictionary else {}; var mode: String = v.mode if v.get("mode") in MODES else "keys"; var follow: Dictionary = FOLLOW.merged(v.followCam, true) if v.get("followCam") is Dictionary else FOLLOW.duplicate()
	var rail: Variant = v.cameraRail.map(func(p: Variant) -> Dictionary: return only(p, ["x", "z"])) if v.get("cameraRail") is Array else null; var heights: Variant = crane(v.get("craneHeight"))
	if heights == null and mode == "rail" and rail != null: heights = {"points": [{"t": 0.0, "height": follow.height}, {"t": 1.0, "height": follow.height}]}
	var out := {"mode": mode, "followCam": follow, "cameraRail": rail, "railFollow": _rail_follow(v.get("railFollow")), "craneHeight": heights, "dollyTiming": timing(v.get("dollyTiming"))}
	out.merge(rail_fields(v, rail)); return out
static func update(camera: Variant, patch: Variant = null) -> Dictionary:
	var now := create(camera); var change: Dictionary = patch if patch is Dictionary else {}; var next := now.merged(change, true)
	next["followCam"] = (now.followCam as Dictionary).merged(change.followCam, true) if change.get("followCam") is Dictionary else now.followCam; return create(next)
## The rails go; a shot that rode them follows freely.
static func without_rail(camera: Variant) -> Dictionary:
	var now := create(camera); return update(now, {"mode": "follow" if now.mode == "rail" else now.mode, "cameraRail": null, "railFollow": null, "craneHeight": null})
