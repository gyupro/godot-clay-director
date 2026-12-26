extends RefCounted
## When the trunk turns the head turns first. Ported from CozyClay 3.3.10 src/motion3/compiler/head-lead.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Steady := preload("res://addons/godot_clay/motion3/compiler/head_steady.gd")
const MAX := 30.0
const TURN := 0.3
const FADE := 8
const STRIDE := 33
static var _no_look := RegEx.create_from_string("\\bwalk(To)? (start|step \\d+|end)$|^use\\[\\d+\\] exitCar$")

## Inside a walk the trunk's heading with each step's sway taken out: the median over about a stride.
static func _heading(trunk: PackedFloat64Array, walks: Array) -> PackedFloat64Array:
	var out := trunk.duplicate(); var half := STRIDE / 2; var n := trunk.size()
	for s: Array in walks:
		for f in range(maxi(0, s[0]), mini(n - 1, s[1]) + 1):
			var w := trunk.slice(maxi(0, f - half), mini(n, f + half + 1)); w.sort(); var c := w.size()
			out[f] = w[(c - 1) / 2] if c % 2 else (w[c / 2 - 1] + w[c / 2]) / 2.0
	return out

static func _join(spans: Array, a: int, b: int) -> void:
	if spans.size() and a <= spans[-1][1] + 1: spans[-1][1] = maxi(spans[-1][1], b)
	else: spans.append([a, b])

## The keys outside walks that move head_yaw during [f0, f1]: those in it and the nearest on either side differ.
static func _looked(keys: Array, f0: int, f1: int) -> bool:
	var looks := JS.sorted_by(keys.filter(func(k: Dictionary) -> bool: return k.set.get("head_yaw") != null and not (k.get("src") is String and _no_look.search(k.src) != null)), func(k: Dictionary) -> float: return k.f)
	var near := []; var before: Variant = null; var after: Variant = null
	for k: Dictionary in looks:
		if k.f < f0: before = k
		elif k.f <= f1: near.append(k)
		elif after == null: after = k
	if before != null: near.push_front(before)
	if after != null: near.append(after)
	return near.any(func(k: Dictionary) -> bool: return float(k.set.head_yaw) != float(near[0].set.head_yaw))

## Adds the turn the trunk makes over the next `lead` frames to the baked head yaw (in place); lead 0 is off.
static func lead_head(baked: Dictionary, keys: Array, n: int, lead := 5) -> void:
	if not lead > 0: return
	var trunk: PackedFloat64Array = baked.yaw.duplicate() if baked.has("yaw") else Steady.zeros(n)
	if baked.has("spine_yaw"): for f in n: trunk[f] += baked.spine_yaw[f]
	var walks := Steady.walk_spans(keys).map(func(s: Array) -> Array: return [ceili(s[0]), floori(s[1])]); trunk = _heading(trunk, walks)
	var spans := walks.duplicate(true)
	for f in n - 1: if absf(trunk[f + 1] - trunk[f]) > TURN: spans.append([maxi(0, f - lead - FADE), mini(n - 1, f + 1 + FADE)])
	var joined := []
	for s: Array in JS.sorted_by(spans, func(s: Array) -> int: return s[0]): _join(joined, s[0], s[1])
	var head := PackedFloat64Array()
	for s: Array in joined:
		if _looked(keys, s[0], s[1]): continue
		if head.is_empty(): head = baked.head_yaw.duplicate() if baked.has("head_yaw") else Steady.zeros(n)
		for f in range(maxi(0, s[0]), mini(n - 1, s[1]) + 1): head[f] += clampf(trunk[mini(n - 1, f + lead)] - trunk[f], -MAX, MAX) * Steady.fade(f, s[0], s[1])
	if head.size(): baked.head_yaw = head
