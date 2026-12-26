extends RefCounted
## Held-object keys: spec.objects[id].keys on a carry pose the object in the world, and the hand that holds it follows.
## Ported from CozyClay 3.3.10 src/motion3/object-keys.js and hold-plan.js polePlan (AGPL-3.0-or-later). One hook per compile, asked
## with its motion m; plain frames are solved without the keys, so the keys never feed back into the grip they hold.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Hold := preload("res://addons/godot_clay/motion3/compiler/hold.gd")
const AO := preload("res://addons/godot_clay/motion3/compiler/arm_orient.gd")
const Socket := preload("res://addons/godot_clay/motion3/compiler/socket_grip.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Seat := preload("res://addons/godot_clay/motion3/seat.gd")
const Curve3 := preload("res://addons/godot_clay/motion3/object_curve.gd")
const Plan := preload("res://addons/godot_clay/motion3/hold_plan.gd")
const Choice := preload("res://addons/godot_clay/motion3/grip_choice.gd")
const Second := preload("res://addons/godot_clay/motion3/second_hand.gd")
const Lean := preload("res://addons/godot_clay/motion3/face_lean.gd")
const Own := preload("res://addons/godot_clay/motion3/object_keys.gd")
const SIDES := {"l": "Left", "r": "Right"}
const KEY_BLEND := 8
const GRAB_EASE := 12
const OFF_M := 0.01
const OFF_DEG := 5.0

var held := []                    # the ids of the keyed carries
var attaching := {}               # carries whose grab frame is being solved without the keys
var _seated := {}
var _planning := false

static func keyed(spec: Dictionary) -> Array:
	var own: Dictionary = spec.get("objects", {}); return own.keys().filter(func(id: String) -> bool: return Carried.is_carried(own[id]) and (not not own[id].get("keys")))

## The hook of a motion some carry of which has keys, else null.
static func make(m: Motion) -> Own:
	var ids := keyed(m.spec)
	if ids.is_empty(): return null
	var out := Own.new(); out.held = ids
	for id: String in ids: if Seat.seats_in_hand(m.spec, m.spec.objects[id], m.scene, id): out._seated[id] = true
	return out

static func _smooth(x: float) -> float: return x * x * (3.0 - 2.0 * x)
static func _once(store: Dictionary, name: String) -> Dictionary: return store.get_or_add(name, {})

func plain_frame(m: Motion, f: int) -> Dictionary: return Compile.solve_frame(m, Ch.channels_at(m.baked, f), f, false)
func hand(m: Motion, id: String) -> String: return m.spec.get("props", {}).get(m.spec.objects[id].prop, {}).get("hand", "")
func palm_of(m: Motion, id: String, s: Sk.State) -> Dictionary: return Carried.carried_pose(m.sk, m.spec, s, {"prop": m.spec.objects[id].prop}, _seated.has(id))
func _measure(m: Motion, id: String) -> Callable: return func(s: Sk.State) -> Dictionary: return palm_of(m, id, s)
func first_key(m: Motion, id: String) -> int: return JS.round_i(m.mapped_frame(m.spec.objects[id].keys.map(func(k: Dictionary) -> float: return k.f).min()))
func _rest_at(m: Motion, id: String, f: int) -> Dictionary: var at: Variant = Obj.resting_at(m, id, f); return at if at != null else Obj.rest_pose(m.scene, id)

## The entry as the compile holds it: its keys at the mouth leaned, read once per compile on the frames without keys.
func entry(m: Motion, id: String) -> Dictionary:
	var mine := _once(m.cache, "entries")
	if not mine.has(id):
		var mouth := func(f: float) -> Vector3: return Sk.bone_point(plain_frame(m, JS.round_i(m.mapped_frame(f))).s, m.sk.index.Head, m.sk.landmarks.mouth)
		mine[id] = Lean.face_leaned(m.spec.objects[id], _height(m, id), mouth)
	return mine[id]
func _height(m: Motion, id: String) -> float: return 2.0 * m.scene.objects[id].half.y if m.scene.objects.has(id) else 0.0

## The grip a free keyed carry of a thin body keeps ({offset, name, cost, today}), chosen once per compile; null for any other.
func chosen(m: Motion, id: String) -> Variant:
	var mine := _once(m.cache, "choices")
	if mine.has(id): return mine[id]
	mine[id] = null
	var o: Dictionary = m.spec.objects[id]; var k := hand(m, id); var grab := Obj.span_of(m, o)[0]
	if k == "" or o.has("at") or o.has("along") or not (o.has("grab") or not m.scene.objects.has(id)) or not Choice.thin_body(m.scene, id): return null
	for fit: Dictionary in m.spec.get("fits", []): var turn: Variant = fit.get("orient"); if fit.side == k and turn is bool and turn == false: return null
	# keys that start after the grab: the body rides the hand from where it rests, which only today's grip meets
	if Socket.grasped_by(m.spec, m.scene, id, k) or absf(Ch.num_at(m.baked, "wtwist_" + k, grab)) > 1e-3 or absf(Ch.num_at(m.baked, "wflex_" + k, grab)) > 1e-3 or first_key(m, id) > grab: return null
	attaching[id] = true
	mine[id] = Choice.choose_grip(m.sk, entry(m, id), SIDES[k], grab, _rest_at(m, id, grab), func(f: int) -> Sk.State: return plain_frame(m, f).s, _measure(m, id), func(f: float) -> float: return float(JS.round_i(m.mapped_frame(f))))
	attaching.erase(id)
	return mine[id]

## {to: the object in the palm frame, taken: the same as the hand took it, before its seat}, once per bake.
func _attached(m: Motion, id: String) -> Dictionary:
	var mine := _once(m.bake, "attached"); var o: Dictionary = m.spec.objects[id]
	if mine.has(id): return mine[id]
	var picked: Variant = chosen(m, id); var taken: Dictionary; var keeps := Obj.keeps_offset(m.scene, id, o)
	if picked != null and picked.name != "today": taken = picked.offset; keeps = true
	else:
		# the grab frame solved without the keys; a left hand anchored on the object reads it there, at rest
		attaching[id] = true
		var grab := Obj.span_of(m, o)[0]; var s: Sk.State = plain_frame(m, grab).s if keeps else m.sk.rest_state(); attaching.erase(id)
		taken = Carried.relative(palm_of(m, id, s), _rest_at(m, id, grab) if keeps else Carried.carried_pose(m.sk, m.spec, s, o))
	mine[id] = {"to": Seat.seat_offset(m, id, o, taken) if keeps and _seated.has(id) else taken, "taken": taken}
	return mine[id]
func attach(m: Motion, id: String) -> Dictionary: return _attached(m, id).to
## The same at frame f: on the grasp path the hand slides from where it took the object into its seat.
func attach_at(m: Motion, id: String, f: int) -> Dictionary:
	var a := _attached(m, id); return a.to if is_same(a.to, a.taken) else Seat.between(a.taken, a.to, Seat.settle_at(Obj.span_of(m, m.spec.objects[id])[0], f))

func carry_on(m: Motion, id: String, s: Sk.State) -> Dictionary: return Carried.compose(palm_of(m, id, s), attach(m, id))
func strain_on(m: Motion, id: String, s: Sk.State, pos: Array, q: Array, shoulder: bool) -> float:
	return Hold.carry_cost(m.sk, s, SIDES[hand(m, id)], attach(m, id), pos, q, palm_of(m, id, s), shoulder)

## The key curve of carry id, per bake and time map.
func curve_in(m: Motion, id: String) -> Curve3:
	var mine := _once(m.bake, "curves"); var had: Variant = mine.get(id)
	if had != null and had.map == m.time_map: return had.curve
	var solved := {}
	var at := func(t: float) -> Sk.State:
		var f := JS.round_i(t)
		if not solved.has(f): solved[f] = plain_frame(m, f).s
		return solved[f]
	var strain := func(t: float, pos: Array, q: Array, shoulder: bool) -> float: return strain_on(m, id, at.call(t), pos, q, shoulder)
	var c := Curve3.make(entry(m, id), m.mapped, func(t: float) -> Quaternion: return M.quat_from_mat(carry_on(m, id, at.call(t)).R), strain, _height(m, id))
	mine[id] = {"map": m.time_map, "curve": c}
	return c

## 0..1: how much the keys lead the hand at frame f, easing in and out over KEY_BLEND frames.
func _lead_weight(c: Curve3, span: Array[int], f: int) -> float:
	var t0 := c.t[0]; var t1 := c.t[-1]
	if f < span[0] or f > span[1]: return 0.0
	if f >= t0 and f <= t1: return 1.0
	var b := minf(KEY_BLEND, t0 - span[0]) if f < t0 else float(KEY_BLEND); var gap := t0 - f if f < t0 else f - t1
	return _smooth(1.0 - gap / b) if b > 0 and gap < b else 0.0

func _held_at(m: Motion, id: String, f: int) -> Variant:
	var c := curve_in(m, id); var w := _lead_weight(c, Obj.span_of(m, m.spec.objects[id]), f)
	if not w > 0: return null
	return {"w": w, "palm": Carried.compose(c.at(f), Carried.invert(attach_at(m, id, f))), "measure": _measure(m, id), "comfort": entry(m, id).keys.any(func(k: Dictionary) -> bool: return k.get("lean", 0) > 0)}

## The frames the keys of carry id lead.
func _led(m: Motion, id: String) -> Array:
	var span := Obj.span_of(m, m.spec.objects[id]); var c := curve_in(m, id)
	return range(maxi(0, span[0]), mini(m.frame_count - 1, span[1]) + 1).filter(func(f: int) -> bool: return _lead_weight(c, span, f) > 0)

func _planned(m: Motion, name: String, id: String, plan: Callable) -> Dictionary:
	var mine := _once(m.bake, name); var had: Variant = mine.get(id)
	if had == null or had.map != m.time_map: had = {"map": m.time_map, "plan": plan.call()}; mine[id] = had
	return had.plan

## The holding elbow's planned pole per frame the keys lead.
func _poles(m: Motion, id: String) -> Dictionary: return _planned(m, "poles", id, func() -> Dictionary:
	var frames := _led(m, id); var side: String = SIDES[hand(m, id)]; var lands := []; var x0 := PackedFloat64Array(); var out := {}
	for f: int in frames: var land := Hold.hold_landscape(m.sk, plain_frame(m, f).s, side, _held_at(m, id, f)); lands.append(land); x0.append(land.softmin())
	var th := Plan.steady_path(func(i: int, t: float) -> float: return lands[i].cost(t), func(i: int, t: float) -> Vector3: return lands[i].at(t).elbow, x0, func(i: int, t: float) -> Vector3: return lands[i].at(t).pv)
	for i in frames.size(): out[frames[i]] = lands[i].at(th[i]).pv
	return out)

func _grip_at(m: Motion, id: String, s: Sk.State, c: Dictionary) -> Second.Grip: return Second.second_grip(m.sk, m.spec, id, s, c, (carry_on(m, id, s).R as Basis).y)

## The second hand's roll about the object, its gate and its elbow pole per frame, {roll, gate, pole}.
func _rolls(m: Motion, id: String) -> Dictionary: return _planned(m, "rolls", id, func() -> Dictionary:
	var out := {}; var run := []; var last := -2; _planning = true
	for f: int in _led(m, id):
		var solved := Compile.solve_frame(m, Ch.channels_at(m.baked, f), f); var grip := _grip_at(m, id, solved.s, solved.c)
		if (grip == null or f != last + 1) and run.size(): _flush(run, out); run = []
		if grip != null: run.append([f, grip]); last = f
	if run.size(): _flush(run, out)
	_planning = false
	return out)

static func _flush(run: Array, out: Dictionary) -> void:
	var x0 := PackedFloat64Array(); var gates := PackedFloat64Array(); var t0 := PackedFloat64Array(); var arms := []
	for g: Array in run: x0.append(g[1].softmin())
	var x := Plan.smooth_path(func(i: int, r: float) -> float: return run[i][1].cost(r), func(i: int, r: float) -> Vector3: return run[i][1].point(r), x0)
	for i in run.size(): gates.append(Second.grip_gate(run[i][1], x[i])); arms.append(run[i][1].arm(x[i])); t0.append(arms[i].best)
	var gate := Plan.smoothed(gates); var th := Plan.smooth_path(func(i: int, t: float) -> float: return run[i][1].arm_at(arms[i], t).cost, func(i: int, t: float) -> Vector3: return run[i][1].arm_at(arms[i], t).elbow, t0)
	for i in run.size(): out[run[i][0]] = {"roll": x[i], "gate": gate[i], "pole": arms[i].land.at(th[i]).pv}

## Around its keys the hand holds a chosen grip: it turns into it before the grab, keeps it until the keys lead and after them, and
## turns out of it after the release.
func _grip_around(m: Motion, id: String, f: int) -> Variant:
	var pick: Variant = chosen(m, id)
	if pick == null or pick.name == "today": return null
	var c := curve_in(m, id); var t0 := c.t[0]; var t1 := c.t[-1]; var span := Obj.span_of(m, m.spec.objects[id])
	if f >= t0 and f <= t1: return null
	var end := t0 if f < t0 else t1; var grip := Carried.compose(c.at(end), Carried.invert(pick.offset)); var out := {"w": 1.0, "palm": grip, "measure": _measure(m, id), "pole": _poles(m, id).get(JS.round_i(end))}
	if f < span[0] or f > span[1]: out.w = _smooth(maxf(0.0, 1.0 - float(span[0] - f if f < span[0] else f - span[1]) / GRAB_EASE)); return out if out.w > 1e-3 else null
	var h: Variant = _held_at(m, id, f)
	if h != null: out.palm = {"pos": grip.pos * (1.0 - h.w) + h.palm.pos * h.w, "R": Choice.between(grip.R, h.palm.R, h.w)}
	return out

## Whether the grip the keys put the hand on at their start is off where the hand would be there, per bake and time map.
func _off_grip(m: Motion, id: String, grip: Dictionary) -> bool:
	return _planned(m, "off_grips", id, func() -> Dictionary:
		attaching[id] = true
		var palm := palm_of(m, id, plain_frame(m, maxi(Obj.span_of(m, m.spec.objects[id])[0], JS.round_i(curve_in(m, id).t[0]))).s); attaching.erase(id)
		var r: Basis = Carried.relative(palm, grip).R; var deg := rad_to_deg(acos(clampf((r.x.x + r.y.y + r.z.z - 1.0) / 2.0, -1.0, 1.0)))
		return {"off": palm.pos.distance_to(grip.pos) > OFF_M or deg > OFF_DEG}).off

## Keys that lead from the grab (or soon after) with a grip off the hand: it turns onto it over the GRAB_EASE frames before.
func _approach(m: Motion, id: String, f: int) -> Variant:
	var c := curve_in(m, id); var span := Obj.span_of(m, m.spec.objects[id]); var t0 := maxi(span[0], JS.round_i(c.t[0]))
	if not (f < t0 and f >= t0 - GRAB_EASE) or t0 - span[0] >= KEY_BLEND or t0 > span[1]: return null
	var grip := Carried.compose(c.at(t0), Carried.invert(attach(m, id)))
	if not _off_grip(m, id, grip): return null
	var w := _smooth(1.0 - float(t0 - f) / GRAB_EASE)
	return {"w": w, "palm": grip, "measure": _measure(m, id), "pole": _poles(m, id).get(t0)} if w > 1e-3 else null

## The share of the keys left after a release that came before they had eased out, or 0.
func _past_release(m: Motion, id: String, f: int) -> float:
	var t1 := curve_in(m, id).t[-1]; return _smooth(1.0 - (f - t1) / KEY_BLEND) if f > Obj.span_of(m, m.spec.objects[id])[1] and f - t1 < KEY_BLEND else 0.0

func _ease_out(m: Motion, id: String, f: int) -> Variant:
	var w := _past_release(m, id, f); var release := Obj.span_of(m, m.spec.objects[id])[1]
	return {"w": w, "palm": Carried.compose(curve_in(m, id).at(release), Carried.invert(attach(m, id))), "measure": _measure(m, id), "pole": _poles(m, id).get(release)} if w > 0 else null

## What hand k holds at frame f on pose s ({w, palm, measure, pole, ...} for hold.gd), or null.
func lead(m: Motion, k: String, f: int, s: Sk.State, c: Dictionary) -> Variant:
	for id: String in held:
		if hand(m, id) == k:
			for ask: Callable in [_grip_around, _approach, _ease_out]:
				var pre: Variant = ask.call(m, id, f)
				if pre != null: return pre
			var h: Variant = _held_at(m, id, f)
			if h != null: h.pole = _poles(m, id).get(f); return h
		if k != "l" or _planning: continue
		var after := _past_release(m, id, f); var span := Obj.span_of(m, m.spec.objects[id]); var w := _lead_weight(curve_in(m, id), span, f)
		if w == 0: w = after
		var grip: Second.Grip = _grip_at(m, id, s, c) if w > 0 else null
		if grip == null: continue
		var planned: Variant = _rolls(m, id).get(span[1] if after > 0 else f)
		if planned != null: return Second.second_hold(grip, w, planned.roll, planned.gate, planned.pole)
		var roll := grip.softmin()
		return Second.second_hold(grip, w, roll, Second.grip_gate(grip, roll), grip.arm(roll).pole)
	return null

## The grips chosen for the keyed carries: [{id, hand, name, cost, today}].
func grips(m: Motion) -> Array:
	var out := []
	for id: String in held: var p: Variant = chosen(m, id); if p != null: out.append({"id": id, "hand": hand(m, id), "name": p.name, "cost": p.cost, "today": p.today})
	return out
