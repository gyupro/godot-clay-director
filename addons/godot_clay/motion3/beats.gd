extends RefCounted
## Which frames of a take tell what happens in it (for a contact sheet), and its curves. All frames are the take's own numbers.
##   grab_releases(timeline, objects)     [{f, why}]: where something is taken and let go
##   action_frames(m, lo, hi, fps)        [{f, why}]: where a body of the scene starts moving and where a hand or foot is fastest: no key names those
##   beat_frames({range, even?, timeline?, groups?, objects?, actions?, count?})   {frames, picks: [{f, why}]}: up to `count` (6) frames, no two within 3
##   of(r, count)                         the same from a compile's answer, all put together
##   trace_series(m, spec, lo, hi)        {range, series: [{name, color, unit, min, minAt, max, maxAt, values}]}: both hands' height, each `near` goal's and
##                                        distance probe's distance, each held thing's distance to its place in the hand; six at most
## Ported from CozyClay 3.3.10 src/motion3/beats.js (AGPL-3.0-or-later); of() is ours.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Refs := preload("res://addons/godot_clay/motion3/refs.gd")
const NEAR := 3
const MAX_SERIES := 6
## A limb past FAST m/s relative to the hips is an action (a kick, a throw); a walk's swinging foot stays under it. Peaks keep PEAK_GAP frames apart so one
## kick is one pick. STILL: below this a body has not started moving (metres or rotation-matrix sum).
const FAST := 2.5
const PEAK_GAP := 12
const MAX_PEAKS := 2
const MAX_STARTS := 2
const STILL := 0.002
const LIMBS := ["LeftHand", "RightHand", "LeftFoot", "RightFoot"]
const COLORS := ["#d1495b", "#2e86ab", "#edae49", "#66a182", "#a06cd5", "#f28f3b"]

static func grab_releases(timeline: Array, objects: Variant) -> Array:
	var rows := []; var own := JS.dict(objects)
	for entry: Dictionary in timeline: for e: Dictionary in JS.list(entry.get("events")): if e.event in ["grab", "release"]: rows.append({"f": e.f, "why": "%s %s" % [e.event, e.object]})
	for id: String in own: for event: String in ["grab", "release"]: if JS.is_num(JS.field(own[id], event)): rows.append({"f": own[id][event], "why": "%s %s" % [event, id]})
	return JS.sorted_by(rows, func(r: Dictionary) -> float: return r.f)

static func _jump(a: Dictionary, b: Dictionary) -> float:
	var d: Vector3 = (a.pos - b.pos).abs(); var out := d.x + d.y + d.z
	for i in 3: var c: Vector3 = (a.R[i] - b.R[i]).abs(); out += c.x + c.y + c.z
	return out

static func action_frames(m: Motion, lo: int, hi: int, fps := 24.0) -> Array:
	var first := maxi(lo, m.f0); var last := mini(hi, m.f0 + m.frames.size() - 1); var rows := []
	if last <= first: return rows
	var moved := {}
	for f in range(first + 1, last + 1):
		if moved.size() >= MAX_STARTS: break
		var was := Obj.objects_at(m, f - 1); var now := Obj.objects_at(m, f)
		for id: String in now:
			if moved.has(id) or now[id].get("carried") or not was.has(id) or was[id].get("carried") or not now[id].has("R") or not was[id].has("R") or _jump(now[id], was[id]) <= STILL: continue
			moved[id] = true; rows.append({"f": f, "why": id + " starts moving"})
	var hips: int = m.sk.index["Hips"]; var peaks := []
	for name: String in LIMBS:
		if not m.sk.index.has(name): continue
		var j: int = m.sk.index[name]; var at := func(f: int) -> Vector3: var p: PackedVector3Array = m.own_frame(f).s.P; return p[j] - p[hips]
		var speed := func(f: int) -> float: return (at.call(f) - at.call(f - 1)).length() * fps
		var before := 0.0; var now: float = speed.call(first + 1)
		for f in range(first + 1, last + 1):
			var next: float = speed.call(f + 1) if f < last else 0.0
			if now >= FAST and now >= before and now > next: peaks.append({"f": f, "speed": now, "why": "%s peaks at %s m/s" % [name, JS.fixed(now, 1)]})
			before = now; now = next
	var kept := []
	for p: Dictionary in JS.sorted_by(peaks, func(q: Dictionary) -> float: return -q.speed): if kept.size() < MAX_PEAKS and kept.all(func(k: Dictionary) -> bool: return absi(k.f - p.f) > PEAK_GAP): kept.append(p)
	return rows + kept.map(func(p: Dictionary) -> Dictionary: return {"f": p.f, "why": p.why})

static func _gap(picks: Array, f: int) -> float: return picks.reduce(func(d: float, p: Dictionary) -> float: return minf(d, absi(p.f - f)), INF)

## In this order: grabs and releases, actions, the beats' first frames, the worst frame of the two heaviest QA groups, then the `even` frames and any frame,
## each time the one furthest from those picked so far.
static func beat_frames(o: Dictionary) -> Dictionary:
	var lo: int = o.range[0]; var hi: int = o.range[1]; var count: int = o.get("count", 6); var picks := []; var timeline: Array = o.get("timeline", [])
	var offer := func(f: Variant, why: String) -> void:
		if not JS.is_num(f): return
		var at := JS.round_i(f); if picks.size() < count and at >= lo and at <= hi and _gap(picks, at) > NEAR: picks.append({"f": at, "why": why})
	for row: Dictionary in grab_releases(timeline, o.get("objects")): offer.call(row.f, row.why)
	for row: Dictionary in o.get("actions", []): offer.call(row.f, row.why)
	for entry: Dictionary in timeline: var f := JS.list(entry.get("f")); offer.call(f[0] if f.size() else null, "start " + JS.said(entry, "beat"))
	for g: Dictionary in o.get("groups", []).slice(0, 2): offer.call(g.get("worstFrame"), "worst %s %s" % [g.kind, str(g.subject).get_slice(": ", 0)])
	for pool: Array in [o.get("even", []).filter(func(f: float) -> bool: return f >= lo and f <= hi), range(lo, hi + 1)]:
		while picks.size() < count:
			var best := -1; var far := float(NEAR)
			for f: int in pool: var d := _gap(picks, f); if d > far: best = f; far = d
			if best < 0: break
			picks.append({"f": best, "why": "even"})
	picks = JS.sorted_by(picks, func(p: Dictionary) -> float: return p.f); return {"frames": picks.map(func(p: Dictionary) -> int: return p.f), "picks": picks}

## The frames to show of a take clay_motion3.gd compiled.
static func of(r: Dictionary, count := 6) -> Dictionary:
	var last: int = r.motion.frames.size() - 1; var even := range(count).map(func(i: int) -> int: return roundi(last * i / maxf(1.0, count - 1.0)))
	return beat_frames({"range": [0, last], "even": even, "timeline": JS.list(r.get("timeline")), "groups": r.qa.groups, "objects": r.motion.spec.get("objects"), "actions": action_frames(r.motion, 0, last, r.motion.fps), "count": count})

static func _trace_defs(m: Motion, spec: Dictionary) -> Array:
	var y := func(ref: String) -> Callable: return func(f: int) -> Variant: var p: Variant = Refs.ref_point(m, f, ref); return p.y if p != null else null
	var defs := [["hand_l.y", y.call("joint:LeftHand")], ["hand_r.y", y.call("joint:RightHand")]]; var goals := JS.list(spec.get("goals")); var probes := JS.list(spec.get("probes")); var objects := JS.dict(spec.get("objects"))
	var pair := func(name: String, a: Variant, b: Variant) -> void: defs.append([name, func(f: int) -> Variant: return Refs.ref_distance(m, f, a, b)])
	for i in goals.size(): if JS.field(goals[i], "near") is Array: pair.call("near " + (JS.text(goals[i].name) if goals[i].get("name") != null else "goals[%d]" % i), goals[i].near[0], goals[i].near[1])
	for i in probes.size(): if JS.field(probes[i], "distance") is Array: pair.call(JS.text(probes[i].name) if probes[i].get("name") != null else "probes[%d]" % i, probes[i].distance[0], probes[i].distance[1])
	for id: String in objects: if JS.field(objects[id], "prop") is String: pair.call("%s to %s" % [objects[id].prop, id], "prop:%s.origin" % objects[id].prop, "object:" + id)
	return defs.slice(0, MAX_SERIES)

## Series over the frames lo..hi (clamped): values[i] is the value at frame range[0] + i, or null. A series with no value anywhere is left out.
static func trace_series(m: Motion, spec: Dictionary, lo: int, hi: int) -> Dictionary:
	var last := mini(hi, m.f0 + m.frames.size() - 1); var first := maxi(lo, m.f0); var series := []
	for def: Array in _trace_defs(m, spec):
		var values := []; var least := INF; var least_at := -1; var most := -INF; var most_at := -1
		for f in range(first, last + 1):
			var raw: Variant = def[1].call(f); var v: Variant = JS.round_to(raw, 3) if JS.is_num(raw) else null; values.append(v)
			if v == null: continue
			if v < least: least = v; least_at = f
			if v > most: most = v; most_at = f
		if least_at >= 0: series.append({"name": def[0], "color": COLORS[series.size()], "unit": "m", "min": least, "minAt": least_at, "max": most, "maxAt": most_at, "values": values})
	return {"range": [first, last], "series": series}
