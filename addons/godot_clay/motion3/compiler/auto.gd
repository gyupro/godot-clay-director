extends RefCounted
## The walk's automatic rules outside the walk (foot headings, knees, arm swing) and the gaze toward a target (spec.look), on the
## baked channels. Ported from CozyClay 3.3.10 src/motion3/compiler/auto.js (AGPL-3.0-or-later). A rule fills only a channel nobody keys.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const PLANT := 0.25
const STEP := 0.05
const LIFT := 0.03
const SWING_GAIN := 55.0
const SWING_MAX := 22.0
const TRAVEL := 0.15
const TURN := 8.0

static func _on(auto: Variant, rule: String) -> bool:
	if auto is bool and auto == false: return false
	var v: Variant = auto.get(rule) if auto is Dictionary else null
	return not (v is bool and v == false)

static func _wrap(a: float) -> float: return a - 360.0 * floor(a / 360.0 + 0.5)

## The point spec.look names at frame f ([x, y, z]), or null.
static func _look_point(ctx: Variant, at: Variant, f: int) -> Variant:
	if at is Array: return at
	if not at is String: return null
	var kind: String = at.get_slice(":", 0); var id: String = at.substr(kind.length() + 1)
	if kind == "anchor":
		var a: Variant = ctx.spec.get("anchors", {}).get(id)
		if a == null: return null
		if a.get("kind") == "world" and a.get("p") is Array: return a.p
		if not a.get("object"): return null
		id = a.object
	elif kind != "object": return null
	var box: Variant = ctx.objects_at.call(f).get(id)
	if box == null: box = ctx.scene.get("objects", {}).get(id)
	if box == null or box.get("pos") == null: return null
	return V.of(box.center if box.get("center") != null else box.pos)

static func _planted(foot: Array, fps: float, ground_y: float) -> PackedByteArray:
	var n: int = foot[0].size(); var out := PackedByteArray(); out.resize(n)
	for f in n:
		var a := maxi(0, f - 1); var b := mini(n - 1, f + 1); var d := V.ln([foot[0][b] - foot[0][a], foot[1][b] - foot[1][a], foot[2][b] - foot[2][a]])
		out[f] = 1 if d / maxi(1, b - a) < PLANT / fps and foot[1][f] < ground_y + 0.04 else 0
	return out

## Fills the automatic channels into baked. ctx has spec, sk, scene, busy and objects_at. {rules, frames} or null.
static func auto_layer(baked: Dictionary, keys: Array, n: int, fps: float, ctx: Variant) -> Variant:
	var spec: Dictionary = ctx.spec; var auto: Variant = spec.get("auto"); var rest: Array = ctx.sk.rest64; var own := {}; var report := {}
	for k: Dictionary in keys: for ch: String in k.set: own[ch] = true
	var yaw_at := func(f: int) -> float: return Ch.num_at(baked, "yaw", f)
	var ground_y: float = rest[ctx.sk.index.LeftFoot][1]
	if _on(auto, "foot"):
		for k: String in ["l", "r"]:
			if not baked.has("foot_" + k): continue
			var foot: Array = baked["foot_" + k]; var planted := _planted(foot, fps, ground_y); var yaw := PackedFloat64Array(); yaw.resize(n); var f := 0; var held: float = yaw_at.call(0)
			while f < n:
				if planted[f]:
					held = yaw_at.call(f)
					while f < n and planted[f]: yaw[f] = held; f += 1
					continue
				var a := f
				while f < n and not planted[f]: f += 1
				var b := f - 1; var land: float = yaw_at.call(mini(f, n - 1)); var top := 0.0
				for i in range(a, b + 1): top = maxf(top, foot[1][i] - ground_y)
				# a step lifts the foot and travels; a foot slid along the floor keeps the body's heading
				var step := top >= LIFT and V.hyp(foot[0][b] - foot[0][a], foot[2][b] - foot[2][a]) >= STEP
				for i in range(a, b + 1): yaw[i] = held + _wrap(land - held) * JS.smoothstep01((i - a + 0.5) / (b - a + 1)) if step else yaw_at.call(i)
				held = land if step else yaw_at.call(b)
			if not own.has("fyaw_" + k): baked["fyaw_" + k] = yaw
			report.foot = report.get("foot", 0) + planted.count(0)
	if _on(auto, "knee"):
		for k: String in ["l", "r"]:
			if not baked.has("foot_" + k) or own.has("fyaw_" + k): continue
			var pole := [PackedFloat64Array(), PackedFloat64Array(), PackedFloat64Array()]
			for f in n:
				var y: float = yaw_at.call(f); var p := V.ry(clampf(_wrap(Ch.num_at(baked, "fyaw_" + k, f, y) - y), -70, 70), [0.0, 0.0, 1.0])
				for i in 3: pole[i].append(p[i])
			if not own.has("knee_" + k): baked["knee_" + k] = pole
			report.knee = true
	if _on(auto, "arms") and baked.has("root") and baked.has("foot_l") and baked.has("foot_r"):
		for k: String in ["l", "r"]:
			if ctx.busy.get(k) != null or own.keys().any(func(ch: String) -> bool: return ch.ends_with("_" + k) and (ch.left(-2) in ["armw", "hand", "elbow", "aswing", "abend", "wtwist", "wflex"] or Ch.is_weight(ch))): continue
			_swing_arm(baked, k, n, fps, own, report)
	var looks: Array = spec.look.filter(func(l: Variant) -> bool: return l is Dictionary and JS.is_num(l.get("f")) and l.f == floor(l.f)) if _on(auto, "look") and spec.get("look") is Array else []
	if looks.size(): _look(baked, JS.sorted_by(looks, func(l: Dictionary) -> float: return l.f), n, ctx); report.look = looks.size()
	return report if report.size() else null

## An arm nobody keys swings against its own leg while the hips travel.
static func _swing_arm(baked: Dictionary, k: String, n: int, fps: float, own: Dictionary, report: Dictionary) -> void:
	var root: Array = baked.root; var foot: Array = baked["foot_" + k]; var swing := PackedFloat64Array(); var bend := PackedFloat64Array()
	for f in n:
		var a := maxi(0, f - 1); var b := mini(n - 1, f + 1); var speed := V.hyp(root[0][b] - root[0][a], root[2][b] - root[2][a]) * fps / maxi(1, b - a)
		var free := 1.0 - clampf(Ch.num_at(baked, "armw_" + k, f), 0, 1); var travel := clampf((speed - TRAVEL) / 0.5, 0, 1); var y := (Ch.num_at(baked, "yaw", f) * PI) / 180.0
		var d: float = (foot[0][f] - root[0][f]) * sin(y) + (foot[2][f] - root[2][f]) * cos(y); swing.append(clampf(-SWING_GAIN * d, -SWING_MAX, SWING_MAX) * travel * free); bend.append((10.0 + 0.4 * maxf(0.0, swing[f])) * travel * free)
	if not Array(swing).any(func(v: float) -> bool: return absf(v) > 0.5): return
	if not own.has("aswing_" + k): baked["aswing_" + k] = _avg5(swing)
	if not own.has("abend_" + k): baked["abend_" + k] = _avg5(bend)
	report.arms = true

static func _avg5(a: PackedFloat64Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for f in a.size():
		var s := 0.0; var c := 0
		for i in range(maxi(0, f - 2), mini(a.size() - 1, f + 2) + 1): s += a[i]; c += 1
		out.append(s / c)
	return out

## Turns the head to each look's target, eased over TURN frames between targets; a null target hands it back to its keys.
static func _look(baked: Dictionary, looks: Array, n: int, ctx: Variant) -> void:
	var rel := V.sub(ctx.sk.rest64[ctx.sk.index.Head], ctx.sk.rest64[ctx.sk.index.Hips]); var hy := PackedFloat64Array(); var hp := PackedFloat64Array(); var last := 0; var from := []
	for f in n:
		var at: Variant = null; var here := false
		for l: Dictionary in looks:
			if l.f <= f: at = l.get("at")
			here = here or l.f == f
		if here and f > 0: last = f; from = [hy[f - 1], hp[f - 1]]
		var base := [Ch.num_at(baked, "head_yaw", f), Ch.num_at(baked, "head_pitch", f)]; var p: Variant = _look_point(ctx, at, f) if at != null else null
		if p != null and baked.has("root"):
			var yaw := Ch.num_at(baked, "yaw", f); var dl := V.ry(-yaw, V.sub(p, V.add(Ch.vec64_at(baked, "root", f), V.ry(yaw, rel))))
			base = [clampf((atan2(dl[0], dl[2]) * 180.0) / PI, -75, 75), clampf((atan2(-dl[1], V.hyp(dl[0], dl[2])) * 180.0) / PI - Ch.num_at(baked, "spine_pitch", f) - Ch.num_at(baked, "pitch", f), -45, 70)]
		var u := JS.smoothstep01(minf(1.0, (f - last) / TURN)) if from.size() else 1.0
		hy.append(from[0] + (base[0] - from[0]) * u if from.size() else base[0]); hp.append(from[1] + (base[1] - from[1]) * u if from.size() else base[1])
	baked.head_yaw = hy; baked.head_pitch = hp
