extends "res://tests/motion3/lib.gd"
## Posing by hand against CozyClay's own on its three.js rigs (ref_posing.mjs): body measures, limb solvers, fingers, keys laid over a take, collision
## capsules, drags stopped by another body, range pins, poses in between, the physics review.   License: AGPL-3.0-or-later (godot_clay).   only=drag,pins
const PoseRig := preload("res://addons/godot_clay/motion3/posing/pose_rig.gd")
const Contact := preload("res://addons/godot_clay/motion3/posing/contact.gd")
const Ik := preload("res://addons/godot_clay/motion3/posing/ik.gd")
const Fingers := preload("res://addons/godot_clay/motion3/posing/fingers.gd")
const Keys := preload("res://addons/godot_clay/motion3/posing/ik_keys.gd")
const Capsules := preload("res://addons/godot_clay/motion3/posing/capsules.gd")
const Blockers := preload("res://addons/godot_clay/motion3/posing/blockers.gd")
const Drag := preload("res://addons/godot_clay/motion3/posing/ik_drag.gd")
const Pin := preload("res://addons/godot_clay/motion3/posing/range_pin.gd")
const Between := preload("res://addons/godot_clay/motion3/posing/between.gd")
const Review := preload("res://addons/godot_clay/motion3/posing/physics_review.gd")
const POS := 1e-4                # m
const TURN := 0.01               # degrees
const CM := 0.01
const GROUPS := {"solve": ["clamp"], "keys": ["keys", "bake"], "hits": ["hits", "capsules"], "drag": ["drag", "drag keys"], "review": ["review", "sampler"]}      # what a kind of case is counted under

func same(group: String, name: String, got: Variant, want: Variant, tol := 1e-4) -> void:
	var d := differs(got, want, tol, name); seen(group, "v", 0.0 if d == "" else 1.0, 0.5, d.left(400))
static func v3(a: Array) -> Vector3: return Vector3(a[0] if a[0] != null else NAN, a[1] if a[1] != null else NAN, a[2] if a[2] != null else NAN)
## The angle between two turns (degrees), exact also for the smallest: from the chord, not from an arc cosine.
static func apart(q: Quaternion, w: Array) -> float:
	var a := Vector4(q.x - w[0], q.y - w[1], q.z - w[2], q.w - w[3]).length(); var b := Vector4(q.x + w[0], q.y + w[1], q.z + w[2], q.w + w[3]).length(); return rad_to_deg(4.0 * asin(minf(1.0, minf(a, b) / 2.0)))

## A body as the reference has it: `at` its bones in the reference's order.
class Body:
	var rig: PoseRig; var at := []; var ik: Variant
	func _init(id: Dictionary, names: Array) -> void:
		rig = PoseRig.of_rig(id.model, id.look); rig.place = Transform3D(Basis(Vector3.UP, deg_to_rad(id.yaw)).scaled(Vector3.ONE * id.size), Vector3(id.x, id.y, id.z)); at = names.map(func(n: String) -> int: return rig.names.find(n)); assert(not -1 in at); ik = Ik.resolve(rig)
	func pose(s: Dictionary) -> void: for i in at.size(): rig.quat[at[i]] = Quaternion(s.q[i * 4], s.q[i * 4 + 1], s.q[i * 4 + 2], s.q[i * 4 + 3]).normalized(); rig.pos[at[i]] = Vector3(s.p[i * 3], s.p[i * 3 + 1], s.p[i * 3 + 2]) * CM
	## The reference's performance: poses `step` frames apart, blended.
	func perform(list: Array, step: float, f: float) -> void:
		var x := clampf(f / step, 0.0, list.size() - 1 - 1e-9); var i := floori(x); var t := x - i; pose(list[i + 1]); var b := rig.hold(); pose(list[i])
		for k in rig.names.size(): rig.quat[k] = rig.quat[k].slerp(b[1][k], t).normalized(); rig.pos[k] = rig.pos[k].lerp(b[0][k], t)

## A row the original itself does not hold: with its input off by what a 32-bit vector cannot say (0.25 um, turns by 6e-8) it goes as far off (`slack` in
## the reference). Such a row passes only when it is on UNSTABLE, and only as far as the original went.
const UNSTABLE := ["solve: x-bot-tpose {\"size\":1.5,\"z\":2,\"yaw\":75} #34", "solve: y-bot-tpose {\"size\":1.5,\"z\":2,\"yaw\":75} #34",      # a straight arm folded flat: the hand to the shoulder
	"fingers: y-bot-tpose {\"size\":0.5,\"x\":-0.4,\"yaw\":-40} #2", "fingers: y-bot-tpose {\"size\":0.5,\"x\":-0.4,\"yaw\":-40} #4"]      # a ring finger to a place inside itself
var loose := {}
func near(group: String, kind: String, d: float, tol: float, slack: float, row: String, what: String) -> void:
	row = "%s: %s" % [group, row]
	if d > tol and d <= slack and row in UNSTABLE: loose[row] = maxf(loose.get(row, 0.0), d / tol); return
	seen(group, kind, d, tol, what + (" (the original itself %s: not on UNSTABLE)" % String.num(slack, 6) if d <= slack else ""))
static func slack_of(w: Dictionary, i: int) -> float: return w.slack[i] if w.has("slack") else 0.0

func compare(group: String, name: String, b: Body, w: Dictionary, row := "") -> void:
	var p := 0.0; var r := 0.0; var at := ""; var turned := ""
	for i in b.at.size():
		var d := b.rig.at(b.at[i]).distance_to(Vector3(w.P[i * 3], w.P[i * 3 + 1], w.P[i * 3 + 2])); var a := apart(b.rig.rot(b.at[i]), w.Q.slice(i * 4, i * 4 + 4))
		if d > p: p = d; at = b.rig.names[b.at[i]]
		if a > r: r = a; turned = b.rig.names[b.at[i]]
	near(group, "p", p, POS, slack_of(w, 0), row, "%s %s" % [name, at]); near(group, "r", r, TURN, slack_of(w, 1), row, "%s %s" % [name, turned])

## Keys as JSON, their turns by angle, everything else as numbers.
func keys(group: String, name: String, got: Dictionary, want: Dictionary) -> void:
	var a := Keys.to_json(got).duplicate(true); var b := want.duplicate(true)
	for t: String in b: for n: String in ["q", "baseQ"]:
		if not a.get(t, {}).has(n) or not b[t].has(n) or a[t][n].size() != b[t][n].size(): continue
		for i in b[t][n].size(): var q: Dictionary = a[t][n][i]; var w: Dictionary = b[t][n][i]; seen(group, "r", apart(Quaternion(q.x, q.y, q.z, q.w), [w.x, w.y, w.z, w.w]), TURN, "%s %s %s" % [name, t, n])
		a[t].erase(n); b[t].erase(n)
	for t: String in b: for n: String in ["p", "basePos", "chainP"]:
		if a.get(t, {}).has(n) != b[t].has(n) or not b[t].has(n): continue
		var x: Array = a[t][n] if n == "chainP" else [a[t][n]]; var y: Array = b[t][n] if n == "chainP" else [b[t][n]]
		for i in y.size(): seen(group, "p", Vector3(x[i].x - y[i].x, x[i].y - y[i].y, x[i].z - y[i].z).length() * CM, POS, "%s %s %s" % [name, t, n])
		a[t].erase(n); b[t].erase(n)
	same(group, name, a, b)
func layers(group: String, name: String, got: Dictionary, want: Dictionary) -> void:
	same(group, name + " frames", _sorted(got), _sorted(want))
	for f: String in want: if got.has(int(f)): keys(group, "%s f%s" % [name, f], got[int(f)], want[f])
static func _sorted(d: Dictionary) -> Array: var out := d.keys().map(func(k: Variant) -> String: return str(k)); out.sort(); return out
static func layer_of(c: Dictionary) -> Dictionary:
	var l := Keys.layer()
	for f: String in c.layer: l.keys[int(f)] = Keys.from_json(c.layer[f])
	for t: String in c.tracked: Keys.touch(l, t)
	return l

func check(c: Dictionary) -> void:
	var name: String = c.name; var b: Body = Body.new(c.body, c.names) if c.has("body") else null
	match c.kind:
		"contact":
			var r := Contact.radii(b.rig); var h := Contact.heights(b.rig)
			for j: String in c.radii: seen("contact", "p", absf(r[j] - c.radii[j]), POS, "%s %s radius" % [name, j]); seen("contact", "p", absf(h[j] - c.heights[j]), POS, "%s %s height" % [name, j])
			for i in b.at.size(): seen("contact", "p", b.rig.bind_at(b.at[i]).distance_to(v3(c.bind.slice(i * 3, i * 3 + 3))), POS, "%s %s bind" % [name, c.names[i]]); seen("contact", "p", b.rig.stand_at(b.at[i]).distance_to(v3(c.stand.slice(i * 3, i * 3 + 3))), POS, "%s %s standing" % [name, c.names[i]])
		"solve":
			for i in c.rows.size(): _move(c.rows[i], b, "%s #%d" % [name, i])
			for x: Array in c.clamp: seen("clamp", "p", absf(Ik.over_floor(x[0], Vector3(0.1, x[1], 0.2), Contact.heights(b.rig), 0.03).y - x[2]), POS, "%s %s" % [name, x[0]])
		"exposed": for x: Array in c.rows: var a: Array = x[0].map(func(v: Variant) -> float: return NAN if v is String and v == "NaN" else INF if v is String else v); same("exposed", str(x[0]), Ik.exposed(a[0], a[1], a[2]), x[1])
		"fingers": _fingers(c, b)
		"keys": _keys(c, b)
		"hits": _hits(c, b)
		"things":
			var got := Blockers.things(c.objects).map(func(s: Dictionary) -> Dictionary: return {"id": s.id, "center": [s.center.x, s.center.y, s.center.z], "half": [s.half.x, s.half.y, s.half.z], "yaw": s.yaw}); same("things", "shapes", got, c.shapes, 1e-6); var ground := Contact.ground(c.objects)
			for a: Array in c.asks: same("things", "ground at %s" % [a], ground.call(a[0], a[1], a[2]), a[3], 1e-6)
		"drag": _drag(c, b)
		"pins": _pins(c, b)
		"bad pins":
			for x: Array in c.rows: same("bad pins", str(x[0]).left(80), Pin.normalize(x[0], 33), x[1])
		"between": _between(c, b)
		"review": _review(c, b)

func _move(r: Dictionary, b: Body, name: String) -> void:
	var row := name; b.pose(r.from); var chains: Dictionary = b.ik.chains; var joints: Dictionary = b.ik.joints; var hips: Dictionary = joints.hips; var got: Variant = null; name += " %s %s" % [r.what, r.get("track", "")]
	match r.what:
		"solve":
			var o := {}
			for k: String in r.o: o[{"exactHinge": "exact", "maxExtension": "most", "softening": "soft"}[k]] = r.o[k]
			Ik.solve(chains[r.track], v3(r.to), o)
		"mid": var p := Ik.solve_mid(chains[Ik.MID[r.track]], v3(r.to)); got = [p.x, p.y, p.z]
		"swing": var j: Dictionary = joints[r.track]; var q := b.rig.quat[j.bone]; var over := b.rig.rot_over(j.bone); Ik.swing(j, v3(r.axis), r.angle / 3.0, q, over); Ik.swing(j, v3(r.axis), r.angle, q, over)
		"swing end": var i: int = chains[r.track].bones[2]; Ik.swing_end(chains[r.track], v3(r.axis), r.angle, b.rig.quat[i], b.rig.rot_over(i))
		"hips": Ik.move_hips(hips, v3(r.delta), b.rig.pos[hips.bone])
		"hips floor": Ik.move_hips_over_floor(hips, v3(r.delta), b.rig.pos[hips.bone], Contact.heights(b.rig), Contact.radii(b.rig), r.floor)
		"feet":
			var plants := Ik.plant_feet(chains, r.highest); Ik.move_hips(hips, v3(r.delta), b.rig.pos[hips.bone]); Ik.keep_feet(chains, plants); got = {}
			for k: String in plants: got[k] = [plants[k].x, plants[k].y, plants[k].z]
		"floor": got = Ik.keep_over_floor(chains, 0.0, r.skipFeet)
	same(r.what, name + " answer", got, r.got, maxf(1e-4, slack_of(r, 2)) if "%s: %s" % [r.what, row] in UNSTABLE else 1e-4); compare(r.what, name, b, r, row); worst[r.what].n += 1

func _fingers(c: Dictionary, b: Body) -> void:
	var f: Dictionary = b.ik.fingers; var ids := f.keys(); ids.sort(); same("fingers", "ids", ids, c.ids)
	for i in c.rows.size():
		var r: Dictionary = c.rows[i]; var row := "%s #%d" % [c.name, i]; var name := "%s %s" % [row, r.finger]; var one: Dictionary = f[r.finger]; b.pose(r.from); seen("fingers", "p", Fingers.tip(one).distance_to(v3(r.tip)), POS, name + " tip"); same("fingers", name + " curl before", Fingers.curl(one), r.before)
		Fingers.gesture(one, v3(r.to) if r.to is Array else r.to); near("fingers", "v", absf(Fingers.curl(one) - r.curl), 1e-4, slack_of(r, 2), row, name + " curl"); compare("fingers", name, b, r, row)
	for s: Dictionary in c.shapes: b.pose(s.from); same("fingers", s.name + " tracks", Fingers.shape(f, s.side, s.name), s.tracks); compare("fingers", s.name + " " + s.side, b, s)
	b.pose(c.straight.from); Fingers.straighten(f); compare("fingers", "straight", b, c.straight)

func _keys(c: Dictionary, b: Body) -> void:
	var l := layer_of(c); var again := Keys.layer(); var last := {}; var made := {}
	for p: Dictionary in c.plays: b.perform(c.take, c.step, maxf(0.0, p.f)); Keys.evaluate(b.ik, l, p.f, p.blend); compare("keys", "%s f%s blend %d" % [c.name, p.f, p.blend], b, p)
	for w: Array in c.weights: same("keys", "%s weight %s f%s" % [c.name, w[0], w[1]], Keys.weight(l.keys, w[0], w[1], 6.0), w[2])
	for i in c.fixes.size(): var w: Array = c.weights[i]; same("keys", "%s fix weight %s f%s" % [c.name, w[0], w[1]], Keys.fix_weight(l.keys, w[0], w[1]), c.fixes[i][0]); same("keys", "%s held %s f%s" % [c.name, w[0], w[1]], Keys.fix_held(l.keys, w[0], w[1]), c.fixes[i][1])
	same("keys", c.name + " parts", Keys.parts(l.keys), c.parts); var whole := {}
	for r: Dictionary in c.whole: whole[str(int(r.frame))] = r.tracks
	layers("keys", c.name + " bands", Keys.bands_to_keys(l.keys, 33), whole)
	# the same bakes: what the last one of each frame and track left, without the marks the reference put on it afterwards
	for k: Dictionary in c.bakes:
		b.pose(k.raw); var o := {}
		if k.base: Keys.evaluate(b.ik, Keys.layer(), k.frame, 6)     # the bones' lengths as the take has them there
		if k.base: o.base_q = {}; for id: String in k.ids: o.base_q[id] = (b.ik.chains[id].bones if b.ik.chains.has(id) else [b.ik.joints[id].bone]).map(func(i: int) -> Quaternion: return b.rig.quat[i])
		if k.hips: o.base_pos = {"hips": b.rig.pos[b.ik.joints.hips.bone]}
		b.pose(k.from); Keys.bake(b.ik, again, int(k.frame), k.ids, o)
	for f: String in c.layer:
		last[f] = {}; made[int(f)] = {}
		for t: String in c.layer[f]:
			var k: Dictionary = c.layer[f][t].duplicate(true)
			if k.get("fix") != null and k.fix.get("rest"): continue
			for n: String in ["fix", "blend", "correctionRange"]: k.erase(n)
			last[f][t] = k; made[int(f)][t] = again.keys[int(f)][t]
	layers("bake", c.name + " baked", made, last)

func _shape(s: Dictionary) -> Dictionary: return {"id": s.id, "kind": "box", "center": v3(s.center), "half": v3(s.half), "yaw": s.yaw} if s.kind == "box" else {"id": s.id, "kind": "capsule", "a": v3(s.a), "b": v3(s.b), "radius": s.radius}
func _hits(c: Dictionary, b: Body) -> void:
	var caps := Capsules.build(b.rig); same("capsules", c.name + " allow", caps.allow, c.allow); var radii := {}
	for k: Capsules.Capsule in caps.list: radii[k.id] = k.radius
	same("capsules", c.name + " radii", radii, c.radii)
	for i in c.rows.size():
		var r: Dictionary = c.rows[i]; b.pose(r.from); var hits := Capsules.hits(b.rig, Capsules.build(b.rig), {"blockers": r.shapes.map(_shape)}); var by := {}; var name := "%s #%d" % [c.name, i]
		for h: Dictionary in hits: by[h.a + "|" + h.b] = h
		for w: Dictionary in r.hits:
			var h: Variant = by.get(w.a + "|" + w.b); by.erase(w.a + "|" + w.b)
			if h == null: seen("hits", "v", w.depth - 0.004, POS, "%s misses %s|%s" % [name, w.a, w.b]); continue
			near("hits", "p", absf(h.depth - w.depth), POS, slack_of(w, 0), name, "%s %s|%s" % [name, w.a, w.b]); near("hits", "r", (h.normal as Vector3).distance_to(v3(w.normal)), 1e-3, slack_of(w, 1), name, "%s %s|%s normal" % [name, w.a, w.b])
		for k: String in by: seen("hits", "v", by[k].depth - 0.004, POS, "%s has %s too" % [name, k])
		for k in range(1, hits.size()): seen("hits", "v", 0.0 if hits[k - 1].depth >= hits[k].depth else 1.0, 0.5, name + " order")

func _drag(c: Dictionary, b: Body) -> void:
	var ben := Body.new(c.other.body, c.other.names); ben.pose(c.other.from); b.pose(c.from); var o := {"bodies": {"anna": b.rig, "ben": ben.rig}, "active": "anna"}
	if c.allow != null: o.allow = c.allow
	var drag := Drag.new(b.ik, c.track, o)
	for i in c.moves.size():
		var m: Dictionary = c.moves[i]; var to := drag.to(v3(m.wish), m.through); seen("drag", "p", to.distance_to(v3(m.to)), POS, "%s move %d" % [c.name, i])
		if m.has("P"): compare("drag", "%s move %d" % [c.name, i], b, m)
	same("drag", c.name + " told", drag.hint != "", c.told); b.pose(c.shown); var entry := Drag.bake(b.ik, 5, c.ids, func(_f: int) -> void: b.pose(c.from))
	keys("drag keys", c.name, entry, c.entry); keys("drag keys", c.name + " bare", Drag.bake(b.ik, 5, c.ids), c.bare); layers("drag keys", c.name + " range", Drag.bake_range(b.ik, entry, 9.6, 2.2, c.ids, func(f: int) -> void: b.perform(c.take, c.step, f)), c.span)

func _pins(c: Dictionary, b: Body) -> void:
	var l := layer_of(c); var ball := v3(c.ball); var pin: Dictionary = Pin.normalize(c.pin, 33).pin; same("pins", c.name + " tracks", Pin.tracks_of(pin), c.tracks); var before := l.duplicate(true)
	var raw := func(f: int) -> void: b.perform(c.take, c.step, f)
	var pose := func(f: int) -> void: b.perform(c.take, c.step, f); Keys.evaluate(b.ik, l, f, 6.0)
	var where := func(id: String, f: int) -> Variant: return Transform3D(Basis(Vector3.UP, 0.05 * f).scaled(Vector3.ONE * 1.2), ball + Vector3(0.01 * f, 0.05, 0.0)) if id == "ball" else null
	var r := Pin.apply(b.ik, l, pin, raw, pose, where); same("pins", c.name, r.get("error", ""), "")
	if r.has("error"): return
	layers("pins", c.name, r.entries, c.entries); same("pins", c.name + " left over", r.residuals, c.residuals); seen("pins", "v", 0.0 if l == before else 1.0, 0.5, c.name + " changed the layer")
	same("pins", c.name + " here", Pin.capture(b.ik, c.pin.track, 9, pose).target, c.here); same("pins", c.name + " there", Pin.capture(b.ik, c.pin.track, 9, pose, "ball", where).target, c.there)
	seen("pins", "v", 0.0 if Pin.capture(b.ik, c.pin.track, 9, pose, "moon", where).get("code") == "OBJECT_UNAVAILABLE" else 1.0, 0.5, "a thing that is not there"); Pin.write(l, pin, r.entries)
	for f in range(pin.startFrame, pin.endFrame + 1): pose.call(f); var to: Vector3 = Pin.target_at(pin, f, where); seen("pins", "p", absf(b.rig.at(b.ik.chains[pin.track].bones[2]).distance_to(to) - c.residuals[f - pin.startFrame].errorM), POS, "%s f%d played" % [c.name, f])

func _between(c: Dictionary, b: Body) -> void:
	for i in c.rows.size(): var r: Dictionary = c.rows[i]; b.pose(r.b); var z := b.rig.hold(); b.pose(r.a); Between.blend(b.rig, b.rig.hold(), z, r.w); compare("between", "blend %d" % i, b, r)
	for x: Array in c.near: same("between", "near %s" % [x], Between.neighbours(x[0], x[1]), x[2] if x[2] != null else {})
	var all := {}
	for k: Dictionary in c.keys: all[int(k.frame)] = Keys.from_json(k.tracks)
	var list := Between.rows(all); same("between", "rows", list, c.list, 1e-6)
	for x: Array in c.at: same("between", "at %s" % x[0], Between.sample(list, x[0]), x[1], 1e-6)
	same("between", "no keys", Between.sample([], 3.0), {}); same("between", "mix", Between.placement({"x": 0.0, "z": 1.0, "rot": 10.0}, {"x": 2.0, "z": 3.0, "rot": 350.0}, 0.25), c.mix)

## Corners the original has more: it cuts a shared part's triangles until no edge is longer than 2 cm, and on this body two of the jacket's edges are 36 cm
## and a hundred-millionth (18.00000007 and 18.000001 cuts), so it makes 19 of them where we, as the original itself on the X Bot, make 18. The surface is
## the same.
const FINER := {"y-bot-tpose block": {"chest": 69, "leftShoulder": 66, "rightShoulder": 87}}
func _review(c: Dictionary, b: Body) -> void:
	var sampler := Review.Sampler.new(b.rig); var ground := Contact.ground([{"id": "step", "pos": [0.0, 0.0, 0.0], "size": [2.0, 0.04, 2.0]}] if c.step_ else []); var rows := []; var hips: int = b.ik.joints.hips.bone; var arr := func(v: Vector3) -> Array: return [v.x, v.y, v.z]
	for f in 24:
		b.perform(c.take, c.step, f)
		if c.lift: b.rig.pos[hips].y += 0.6 * sin(clampf((f - 6) / 12.0, 0.0, 1.0) * PI) * (1.0 - 0.01 * f)
		rows.append(sampler.row(ground))
	for i in c.rows.size():
		var g: Dictionary = rows[i * 6]; var w: Dictionary = c.rows[i]; var name := "%s f%d" % [c.name, i * 6]; same("sampler", name + " sites", _sorted(g.support), _sorted(w.support))
		for id: String in w.support:
			var x: Dictionary = g.support[id]; var y: Dictionary = w.support[id]; seen("sampler", "p", maxf((x.position as Vector3).distance_to(v3(y.position)), absf(x.floor - y.floor)), POS, "%s %s" % [name, id]); seen("sampler", "v", absf(x.vertices + FINER.get("%s %s" % [c.body.model, c.body.look], {}).get(id, 0) - y.vertices), c.ties.get({"abdomen": "Spine", "chest": "Spine1"}.get(id, ""), 0) + 0.5, "%s %s has %d corners, want %d" % [name, id, x.vertices, y.vertices])
		same("sampler", name + " knees", g.knees, w.knees); same("sampler", name + " ground", g.ground, w.ground); same("sampler", name + " com", arr.call(g.com), w.com)
		same("sampler", name + " dynamics", g.dynamics.map(func(s: Dictionary) -> Dictionary: return {"mass": s.mass, "center": arr.call(s.center), "axis": arr.call(s.axis), "length": s.length, "radius": s.radius}), w.dynamics)
	var r := Review.review(rows, 24.0, c.edits); var span := func(s: Dictionary) -> Dictionary: return {"id": s.id, "site": s.site, "start": s.start, "end": s.end, "anchor": arr.call(s.anchor), "manual": s.manual, "wander": s.wander}
	same("review", c.name + " spans", r.spans.map(span), c.spans); same("review", c.name + " rejected", r.rejected.map(span), c.rejected); same("review", c.name + " metrics", r.metrics, c.metrics, 1e-3)
	same("review", c.name + " need", Review.motion(rows, 24.0).map(func(x: Dictionary) -> Dictionary: return {"force": arr.call(x.force), "moment": arr.call(x.moment)}), c.need, 1e-3)
	for i in c.support.frames.size():
		var w: Dictionary = c.support.frames[i]; var g := {}
		for k: String in w: g[k] = r.support.frames[i][k]
		same("review", "%s f%d" % [c.name, i], g, w, 1e-3)
	for k: String in ["unsupportedFrames", "unsupportedGap", "forceResidual", "momentResidual", "unresolved"]: same("review", "%s %s" % [c.name, k], r.support[k], c.support[k], 1e-3)

## What a person could give that is not right: nothing may stop with an error.
func broken() -> void:
	var rig: PoseRig = PoseRig.of_rig(); var ik: Dictionary = Ik.resolve(rig); var at := rig.at(ik.chains.leftHand.bones[2]); seen("broken", "v", 0.0 if PoseRig.of_rig("no-such-rig") == null else 1.0, 0.5, "a rig that is not there")
	seen("broken", "v", 0.0 if Ik.resolve(null) == null and Ik.resolve(PoseRig.new()) == null else 1.0, 0.5, "a body without bones"); seen("broken", "v", 0.0 if Capsules.hits(PoseRig.new(), Capsules.build(PoseRig.new())).is_empty() else 1.0, 0.5, "capsules without bones")
	var l := Keys.layer(); Keys.evaluate(ik, l, 3.0); Keys.bake(ik, l, 0, ["leftHand", "no such track"]); seen("broken", "v", 0.0 if l.keys[0].keys() == ["leftHand"] else 1.0, 0.5, "an unknown track"); Keys.evaluate(ik, l, NAN, 6.0); seen("broken", "p", rig.at(ik.chains.leftHand.bones[2]).distance_to(at), POS, "a frame that is no number")
	seen("broken", "v", 0.0 if Fingers.shape(ik.fingers, "left", "claw").is_empty() else 1.0, 0.5, "a hand shape it does not know"); seen("broken", "v", 0.0 if Blockers.things([null, {}, {"id": "a"}, {"id": "b", "size": [1, 1, 1], "parent": "b"}]).size() == 1 else 1.0, 0.5, "things without a size, a parent of itself")
	var none := Drag.new(ik, "tail"); seen("broken", "v", 0.0 if none.chain.is_empty() else 1.0, 0.5, "a handle that is not there"); var empty := Review.review([]); seen("broken", "v", 0.0 if empty.spans.is_empty() and empty.support.frames.is_empty() else 1.0, 0.5, "no frames"); var one := Review.review([Review.Sampler.new(rig).row()]); seen("broken", "v", 0.0 if one.support.frames.size() == 1 else 1.0, 0.5, "one frame")

func _initialize() -> void:
	var only := arg("only").split(",", false)
	for c: Dictionary in load_json(arg("ref")):
		if only.size() and not c.kind in only: continue
		check(c)
		for g: String in GROUPS.get(c.kind, [c.kind]): if worst.has(g): worst[g].n += c.rows.size() if c.has("rows") and g != "sampler" and g != "review" else 1
	if only.is_empty() or "broken" in only: broken()
	for row: String in UNSTABLE: if not loose.has(row): print("[m3 posing] exact now, to be taken off UNSTABLE: ", row)
	done("m3 posing", "   %d rows as unstable in the original (at most %.1f times what is allowed): %s" % [loose.size(), 0.0 if loose.is_empty() else loose.values().max(), ", ".join(PackedStringArray(loose.keys()))])
