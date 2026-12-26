extends RefCounted
## The clock of a film, 24 pictures a second, and how long it runs: as long as its takes, never shorter than its last shot. Notes on a stretch of a take too.
## Ported from CozyClay 3.3.10: src/timeline-fps.js, timeline-defaults.js, timeline-extent.js, timeline-notes.js, src/camera-performance.js (cameraPerformanceKeys).
## License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const FPS := 24
const OLD_FPS := 20          # what the oldest documents counted in
const SECONDS := 15
const FRAMES := [24, 28800]
const NOTE_HALF := 12
const NOTES := 32

static func from_old(frame: float) -> int: return JS.round_i(frame * FPS / OLD_FPS)
## people: [{id, sessionMotion: {frames}}]; the one being worked on may have another take (`active`).
static func extent(people: Array, active_id: Variant = null, active: Variant = null, other: Variant = 0) -> float:
	var out := 0.0
	for p: Dictionary in people:
		var n: Variant = JS.field(active if p.get("id") == active_id else p.get("sessionMotion"), "frames")
		if JS.is_num(n): out = maxf(out, n)
	return out if out > 0.0 else float(other) if JS.is_num(other) else 0.0
static func span(long: float, shots := [], now := 0.0) -> float:
	var end := 0.0
	for s: Variant in shots: if JS.is_num(JS.field(s, "endFrame")): end = maxf(end, s.endFrame + 1.0)
	return maxf(long if long > 0.0 else now, end)
## The shots after a take that ended at old_end ends at new_end: one that ended with it still does.
static func follow_take(shots: Array, old_end: Variant, new_end: float) -> Array:
	return shots if Rec.same(old_end, new_end) else shots.map(func(s: Variant) -> Variant: return s.merged({"endFrame": maxf(s.startFrame, new_end)}, true) if s is Dictionary and s.has("endFrame") and Rec.same(s.endFrame, old_end) else s)

static func _int(v: Variant, other: int) -> int: return JS.round_i(v) if JS.is_num(v) else other
static func note_range(frame: Variant, from: Variant, to: Variant, count: Variant) -> Dictionary:
	var last := maxi(0, _int(count, 1) - 1); var at := clampi(_int(frame, 0), 0, last); return {"frameStart": maxi(0, mini(at, _int(from, at))), "frameEnd": mini(last, maxi(at, _int(to, at)))}
static func note(id: String, frame: Variant, count: Variant, take_id: Variant = null) -> Dictionary:
	var at := clampi(_int(frame, 0), 0, maxi(0, _int(count, 1) - 1)); var out := {"id": id, "frame": at}; out.merge(note_range(at, at - NOTE_HALF, at + NOTE_HALF, count)); out["bone"] = null; out["takeId"] = take_id; return out
static func notes(v: Variant) -> Array:
	var seen := {}; var out := []; var word := func(x: Variant) -> Variant: return x if x is String and x != "" else null
	for n: Variant in JS.list(v):
		if not n is Dictionary or word.call(n.get("id")) == null or seen.has(n.id) or not JS.is_num(n.get("frame")): continue
		seen[n.id] = true; var at := maxi(0, _int(n.frame, 0))
		out.append({"id": n.id, "frame": at, "frameStart": mini(at, maxi(0, _int(n.get("frameStart"), at))), "frameEnd": maxi(at, _int(n.get("frameEnd"), at)), "bone": word.call(n.get("bone")), "takeId": word.call(n.get("takeId"))})
	return out.slice(0, NOTES)
static func note_stills(frame: int, count: Variant) -> Array: var last := maxi(0, _int(count, 1) - 1); return [clampi(frame - 6, 0, last), clampi(frame, 0, last), clampi(frame + 6, 0, last)]

## A camera led by hand, [{seconds, framing}], as keys of the shot: the newest of each frame, both ends there, at most 600.
static func recorded_keys(samples: Variant, start: int, end: int, fps := 24.0) -> Array:
	var by := {}; var all := JS.list(samples)
	for s: Variant in all:
		if s is Dictionary and JS.is_num(s.get("seconds")) and JS.has_field(s, "framing"): by[start + clampi(JS.round_i(s.seconds * fps), 0, end - start)] = s.framing
	if by.is_empty(): return []
	if not by.has(start): for s: Variant in all: if JS.has_field(s, "framing"): by[start] = s.framing; break
	# (the last frame that was put in, not the highest: the original looks at it in this order)
	if by.keys()[-1] < end and JS.has_field(all[-1], "framing"): by[end] = all[-1].framing
	var frames := by.keys(); frames.sort()
	if frames.size() > 600: var n := frames.size() - 1; frames = range(600).map(func(i: int) -> int: return frames[JS.round_i(i * n / 599.0)])
	return frames.map(func(f: int) -> Dictionary: return {"frame": f, "framing": by[f]})
