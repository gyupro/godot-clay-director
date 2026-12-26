extends RefCounted
## Measured, not judged (observations.gait): how a take's walks compare with a person's: steps, cadence, step length, speed, stance and the
## pelvis's motion over each stride. Ported from CozyClay 3.3.10 src/motion3/qa/gait-observe.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Steady := preload("res://addons/godot_clay/motion3/compiler/head_steady.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const PAD := 12
const MIN_STEPS := 4
const RANGES := {"cadence": [80, 140], "stance": [0.55, 0.65], "rotation": [3.7, 15.3], "obliquity": [2.4, 12.4], "vertical": [2.7, 5]}
const GAIT_UNITS := "gait (walks, warnings not QA): cadence [steps/min, normal]; stepLength m; speed m/s; stance [L, R] stride share down; pelvis p-p a stride: rotation, obliquity deg, vertical (range provisional), lateral cm"

## Peak to peak of xs[a..b] less the line from xs[a] to xs[b].
static func _swing(xs: PackedFloat64Array, a: int, b: int) -> float:
	var lo := INF; var hi := -INF
	for f in range(a, b + 1): var v := xs[f] - (xs[a] + (xs[b] - xs[a]) * (f - a) / (b - a)); lo = minf(lo, v); hi = maxf(hi, v)
	return hi - lo

static func _mean(xs: Array) -> float: return xs.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / xs.size()

## observations.gait, or null without a walk; keys are the compiled ones (the walk tags their src).
static func observe_gait(m: Motion, keys: Array) -> Variant:
	var n := m.frames.size(); var x := m.sk.index; var plant: float = Checks.LIMITS.plantH; var spans := []; var sole := {"Left": {}, "Right": {}}
	for s: Array in Steady.walk_spans(keys): var a := maxi(0, JS.round_i(s[0] - m.f0)); var b := mini(n - 1, JS.round_i(s[1] - m.f0) + PAD); if b > a: spans.append([a, b])
	if spans.is_empty(): return null
	for sp: Array in spans: for f in range(sp[0], sp[1] + 1): for side: String in sole: if not sole[side].has(f): sole[side][f] = Ground.ground_sole(m, f, side)
	var yaw := PackedFloat64Array(); var tilt := PackedFloat64Array(); var height := PackedFloat64Array(); var hips := PackedVector3Array(); var was := 0.0
	for f in n:
		var p: PackedVector3Array = m.frames[f].s.P; var v := p[x.RightUpLeg] - p[x.LeftUpLeg]; var at := rad_to_deg(atan2(v.x, v.z)); hips.append(p[x.Hips]); height.append(p[x.Hips].y)
		yaw.append(yaw[f - 1] + (at - was) - 360.0 * JS.round_i((at - was) / 360.0) if f else at); was = at; tilt.append(rad_to_deg(atan2(v.y, Vector2(v.x, v.z).length())))
	var steps := 0; var time := 0.0; var path := 0.0; var stance := {"Left": [], "Right": []}; var pelvis := [[], [], [], []]
	for sp: Array in spans:
		var strikes := []
		for side: String in ["Left", "Right"]:
			var own := []; var foot: Dictionary = sole[side]
			for f in range(sp[0] + 1, sp[1] + 1): if foot[f].heel.y < plant and foot[f - 1].heel.y >= plant: own.append(f)
			strikes.append_array(own)
			for i in range(1, own.size()):
				var a: int = own[i - 1]; var b: int = own[i]; var down := 0; var d := Vector2(hips[b].x - hips[a].x, hips[b].z - hips[a].z); var l := d.length(); var side_way := PackedFloat64Array()
				for f in range(a, b): if minf(foot[f].heel.y, foot[f].ball.y) < plant: down += 1
				stance[side].append(down / float(b - a))
				for p in hips: side_way.append(((p.x - hips[a].x) * d.y - (p.z - hips[a].z) * d.x) / (l if l > 0 else 1.0))
				pelvis[0].append(_swing(yaw, a, b)); pelvis[1].append(_swing(tilt, a, b)); pelvis[2].append(100.0 * _swing(height, a, b)); pelvis[3].append(100.0 * _swing(side_way, a, b))
		strikes.sort()
		if strikes.size() < 2: continue
		steps += strikes.size() - 1; time += (strikes[-1] - strikes[0]) / m.fps
		for i in range(1, strikes.size()): var d := hips[strikes[i]] - hips[strikes[i - 1]]; path += Vector2(d.x, d.z).length()
	if steps < MIN_STEPS or pelvis[0].is_empty(): return {"steps": steps}
	var cadence := JS.round_to(steps / time * 60.0, 1); var st := ["Left", "Right"].map(func(s: String) -> Variant: return JS.round_to(_mean(stance[s]), 2) if stance[s].size() else null)
	var at := {"rotation": JS.round_to(_mean(pelvis[0]), 1), "obliquity": JS.round_to(_mean(pelvis[1]), 1), "vertical": JS.round_to(_mean(pelvis[2]), 2), "lateral": JS.round_to(_mean(pelvis[3]), 2)}; var warnings := []
	var warn := func(name: String, v: float, r: Array) -> void:
		if v < r[0]: warnings.append("%s %s < %s" % [name, JS.num(v), JS.num(r[0])])
		elif v > r[1]: warnings.append("%s %s > %s" % [name, JS.num(v), JS.num(r[1])])
	warn.call("cadence", cadence, RANGES.cadence)
	for i in 2: if st[i] != null: warn.call("stance " + "LR"[i], st[i], RANGES.stance)
	for k: String in ["rotation", "obliquity", "vertical"]: warn.call(k, at[k], RANGES[k])
	return {"steps": steps, "cadence": [cadence, "100-115"], "stepLength": JS.round_to(path / steps, 3), "speed": JS.round_to(path / time, 2), "stance": st, "pelvis": at, "warnings": warnings}
