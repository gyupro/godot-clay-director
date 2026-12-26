extends "res://tests/export/doing.gd"
## One camera for a whole take and one that goes along with it, on takes compiled here, against CozyClay 3.3.10's frame_shot (ref_travel.mjs).
## License: AGPL-3.0-or-later (godot_clay). Both sides compile the same specs; positions agree as far as takes do (1e-4 m), counts and words to the letter.
const Travel := preload("res://addons/godot_clay/shots/travel.gd")
const Take := preload("res://addons/godot_clay/motion3/take.gd")

static func _flat(points: PackedVector3Array) -> Array:
	var out := []; for p in points: out.append_array([p.x, p.y, p.z])
	return out
static func _marks(shots: Array) -> Array:
	var out := []
	for s: Dictionary in shots: for e: Array in JS.list(JS.field(JS.field(s.get("camera"), "dollyTiming"), "envelopes")): out += e
	return out
static func _without(shots: Array) -> Array: return shots.map(func(s: Dictionary) -> Dictionary: return s if JS.field(s.get("camera"), "dollyTiming") == null else s.merged({"camera": s.camera.merged({"dollyTiming": s.camera.dollyTiming.merged({"envelopes": s.camera.dollyTiming.envelopes.size()}, true)}, true)}, true))

const UNITS := {"x": "metres", "y": "metres", "z": "metres", "height": "metres", "distance": "metres", "railM": "metres", "distanceM": "metres", "yaw": "degrees", "pitch": "degrees", "fovDeg": "degrees", "askedDeg": "degrees", "chosenDeg": "degrees", "focalMm": "mm of lens", "speedMps": "metres a second", "screenFraction": "picture heights"}
const BY := {"metres": 1e-4, "degrees": 0.01}          # the rest: 1e-4. How many picture heights somebody fills is a ratio and grows without end as the camera nears them (24.5 in scene 7): 1e-4 of itself
## The largest difference in each unit into `far`, {unit: [amount, where]}: a metre is not a radian.
static func _apart(a: Variant, b: Variant, far: Dictionary, where := "", unit := "shares and counts") -> void:
	if a is Dictionary and b is Dictionary: for k: Variant in a: _apart(a[k], b.get(k), far, "%s.%s" % [where, k], UNITS.get(k, unit))
	elif a is Array and b is Array: for i in mini(a.size(), b.size()): _apart(a[i], b[i], far, "%s[%d]" % [where, i], unit)
	elif JS.is_num(a) and JS.is_num(b):
		var off := absf(a - b); if where.ends_with(".yaw") or where.ends_with(".pitch"): off = rad_to_deg(off)
		if not far.has(unit) or off > far[unit][0]: far[unit] = [off, "%s got %s want %s" % [where, a, b], absf(b)]

# ours: motions kept from one question to the next (state.kept) answer as those compiled anew, and are made anew when somebody, a thing or the motion itself is another
func _asked_again(i: int, r: Dictionary, st: Dictionary, takes: Dictionary, specs: Dictionary) -> void:
	var asks: Array = range(r.asks.size()).filter(func(k: int) -> bool: return r.asks[k].has("over") and not JSON.parse_string(r.wants[k]).got.has("error")).map(func(k: int) -> Dictionary: return r.asks[k])
	if asks.is_empty(): return
	var a: Dictionary = asks[-1]; var made := {}; var s := st.duplicate(); s.erase("motion_of"); s["take_of"] = func(c: Dictionary) -> Variant: return made.get(c.id)
	for j in r.cast.size(): var c: Dictionary = r.s.characters[j]; made[c.id] = takes[c.id].merged({"source": {"spec": specs[r.cast[j][0]], "model": "x-bot-tpose", "size": float(r.cast[j][1])}})
	var ask := func(state: Dictionary) -> Array: count_ids(); var since := Time.get_ticks_usec(); var got := Do.run("shot.frame", state, a); return [{"said": got.get("summary"), "error": got.get("error"), "checks": got.get("checks"), "warnings": got.get("warnings"), "shots": Do.shots_of(got.get("state", state))}, (Time.get_ticks_usec() - since) / 1000.0, got]
	var fresh: Array = ask.call(s); var keeps := s.merged({"kept": {}}); var first: Array = ask.call(keeps); var second: Array = ask.call(keeps)
	check("kept", "%d nothing of it is left behind" % i, fresh[2].get("state", {}).has("kept"), false); check("kept", "%d first" % i, first[0], fresh[0], 0.0); check("kept", "%d second" % i, second[0], fresh[0], 0.0); check("kept", "%d is kept" % i, keeps.kept.size() > 0, true)
	print("[travel] scene %d without takes at hand: %.0f ms, asked again %.0f ms" % [i, fresh[1], second[1]])
	var people: Array = s.characters.duplicate(true); people[0].x += 0.31; var other := {"somebody moved": {"characters": people}}
	if s.objects.size(): var things: Array = s.objects.duplicate(true); things[0].x += 0.27; other["a thing moved"] = {"objects": things}
	for what: String in other: check("kept", "%d %s" % [i, what], ask.call(keeps.merged(other[what], true))[0], ask.call(s.merged(other[what], true))[0], 0.0)
	var id: String = r.s.characters[0].id; made[id].source.spec = specs[specs.keys().filter(func(k: String) -> bool: return k != r.cast[0][0])[0]]; check("kept", "%d another motion" % i, ask.call(keeps)[0], ask.call(s)[0], 0.0)

func _initialize() -> void:
	var ref := reference(); var part := arg("part").split("/"); var clock := Time.get_ticks_msec(); var here := 0; var theirs := 0; var far := {}; var marks := {}; var slow := [0, ""]          # part=2/4: the second quarter of the scenes
	for i in ref.travels.size():
		if part.size() == 2 and i % part[1].to_int() != part[0].to_int() - 1: continue
		var r: Dictionary = ref.travels[i]; var st := state_of(r.s); var takes := {}; var played := {}
		for j in r.cast.size():
			var c: Dictionary = r.s.characters[j]; var at: Dictionary = r.placements[j]; var from := {"spec": ref.specs[r.cast[j][0]], "model": "x-bot-tpose", "size": float(r.cast[j][1])}; var own: Dictionary = r.own[j]
			# compiled again from the spec the take keeps; where our walk takes other steps (theirs do too, a millionth of a metre further on) the original's take, as a stored one
			var got: Variant = Travel._played(c, {"objects": r.s.objects, "take_of": func(_c: Dictionary) -> Dictionary: return {"source": from, "placement": at}})
			var same: bool = got != null and got.motion.frames.size() == own.frameCount and range(r.joints[j].size()).all(func(k: int) -> bool: return parts(_flat(got.motion.frames[k * 15].s.P), r.joints[j][k], 1e-4) == "")
			var take := {"schema": Take.SCHEMA, "fps": 24.0, "frameCount": int(own.frameCount), "rig": "x-bot-tpose", "bones": own.bones, "rot": Marshalls.base64_to_raw(own.rot).to_float32_array(), "hips": Marshalls.base64_to_raw(own.hips).to_float32_array(), "objects": {}, "placement": at}
			if same: here += 1
			else: theirs += 1; got = Travel._played(c, {"objects": r.s.objects, "take_of": func(_c: Dictionary) -> Dictionary: return take})
			if got == null: check("compiled", "%d %s" % [i, c.id], "nothing", "a motion"); continue
			played[c.id] = got; takes[c.id] = take
		st["take_of"] = func(c: Dictionary) -> Variant: return takes.get(c.id)
		st["motion_of"] = func(c: Dictionary) -> Variant: return played.get(c.id)
		for k in r.asks.size():
			var a: Dictionary = r.asks[k]; count_ids(); var want: Dictionary = JSON.parse_string(r.wants[k]); var since := Time.get_ticks_msec(); var got := Do.run("shot.frame", st, a); since = Time.get_ticks_msec() - since; var how: String = "refused" if want.got.has("error") else "goes along" if JS.dict(want.got.get("checks")).has("travel") else "stands" if a.has("over") else "one pose"; var name := "%d.%d" % [i, k]
			if since > slow[0]: slow = [since, "%s %s: %s" % [name, how, a]]
			if arg("times") != "": print("[travel] %s %s %d ms" % [name, how, since])
			answered(how, name, got, want.got, 1e-4); var now: Dictionary = got.get("state", st).duplicate(); var said := {"shots": _without(want.after.shots)}
			# three steps beside are few: half as much again is let through
			check("speed marks", name, _marks(Do.shots_of(now)), _marks(want.after.shots), maxf(1e-4, 1.5 * r.wobble[k])); now["shotDocument"] = {"shots": _without(Do.shots_of(now))}; after(how, name, now, want.after.merged(said, true), 1e-4); _apart(now.shotDocument, said, far, name); _apart(got.get("checks"), want.got.get("checks"), far, name + " checks"); _apart(_marks(Do.shots_of(got.get("state", st))), _marks(want.after.shots), marks, name)
		if i % 6 == 5: _asked_again(i, r, st, takes, ref.specs)
		print("[travel] scene %d of %d, %d asked, %.1f s" % [i, ref.travels.size(), r.asks.size(), (Time.get_ticks_msec() - clock) / 1000.0])
	for unit: String in far: near("in " + unit, far[unit][1], far[unit][0], 0.0, 1e-4 * maxf(1.0, far[unit][2]) if unit == "picture heights" else BY.get(unit, 1e-4)); print("[travel] in %s at most %s: %s" % [unit, String.num_scientific(far[unit][0]), far[unit][1]])
	print("[travel] slowest: %d ms, %s" % slow); print("[travel] %d takes compiled here, %d walks with other steps as the original's own; the speed marks at most %.7f beside it" % [here, theirs, marks.values().reduce(func(m: float, v: Array) -> float: return maxf(m, v[0]), 0.0)]); Ids.maker = Callable(); finish("travel")
