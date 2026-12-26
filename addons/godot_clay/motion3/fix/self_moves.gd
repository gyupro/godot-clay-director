extends RefCounted
## The levers the self repair moves an arm with, and the moves it tries on one frame. An arm on its IK moves its wrist target
## (m.skin_push) or turns its elbow about the shoulder-wrist line (m.swivel), both asked divided by the arm's IK weight; an arm on FK is
## raised out from the body or bent more or less (m.fk_arm). An arm in between takes both kinds.
## Ported from CozyClay 3.3.10 src/motion3/fix/self-moves.js (AGPL-3.0-or-later). A move is {push?, turn?, out?, bend?}.

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const Hits := preload("res://addons/godot_clay/motion3/fix/self_hits.gd")
const MARGIN := 0.004
const GAIN := 0.002
const PUSH_MAX := 0.2
const WIDE_MAX := 0.3
const TURN_MAX := 180.0
const OUT_MAX := 45.0
const BEND_MAX := 60.0
const FK_MIN := 0.05
const REACH := [0.95, 0.85, 0.75]
const PUSHES := [1.0, 1.75, 2.5]
const TURNS := [15.0, 30.0, 45.0, 60.0, 90.0]
const WIDE := [1.0, 1.75, 2.5]
const WIDE_TURNS := [120.0, 150.0]
const OUTS := [1.0, 1.75, 2.5, 4.0]
const BENDS := [1.0, 2.0, 3.0]
const EPS := 1e-7                 # what 32-bit positions read apart where the original's are equal

## The levers of side k at frame f: its wrist push, elbow turn and FK angles.
static func lever_at(m: Motion, k: String, f: int) -> Dictionary:
	var fk: Dictionary = m.fk_arm[k].get(f, {})
	return {"push": m.skin_push[k].get(f), "turn": m.swivel[k].get(f, 0.0), "out": fk.get("out", 0.0), "bend": fk.get("bend", 0.0)}

static func set_lever(m: Motion, k: String, f: int, v: Dictionary) -> void:
	if v.push != null: m.skin_push[k][f] = v.push
	else: m.skin_push[k].erase(f)
	if v.turn != 0.0: m.swivel[k][f] = v.turn
	else: m.swivel[k].erase(f)
	if v.out != 0.0 or v.bend != 0.0: m.fk_arm[k][f] = {"out": v.out, "bend": v.bend}
	else: m.fk_arm[k].erase(f)

## How far side k's arm is on its IK on index j, and on FK (the FK hand's share of its target).
static func _ik_at(m: Motion, k: String, j: int) -> float: return Pose.turn_weight(m.frames[j].c.get("armw_" + k, 0.0))
static func _fk_at(m: Motion, k: String, j: int) -> float: return 1.0 - clampf(m.frames[j].c.get("armw_" + k, 0.0), 0.0, 1.0)
static func is_fk(mv: Dictionary) -> bool: return mv.has("out") or mv.has("bend")

## Sets move mv on side k at `at` ([[index, share]]) and solves those frames with `solve`; returns what `undo` takes.
static func apply(m: Motion, solve: Callable, k: String, mv: Dictionary, at: Array) -> Array:
	var was := []; var fk_move := is_fk(mv)
	for x: Array in at:
		# a wrist push or an FK move fades with the weight that holds the hand; an elbow turn keeps the hand where it is
		var j: int = x[0]; var f := m.f0 + j; var tw := _ik_at(m, k, j); var ik := tw >= 1e-3; var fk := fk_move and _fk_at(m, k, j) >= 1e-3; var push := mv.has("push"); var t: float = x[1]
		if push or fk: t *= 1.0 - Hits.hand_hold(m.spec, m.frames[j], f, k, Hits.clasp_at(m, j)).held
		var tp := t / tw if push and ik else 0.0; var ti: float = x[1] / tw if mv.has("turn") and ik else 0.0; var tf := t if fk else 0.0
		if not (tp > 0 or ti > 0 or tf > 0): continue
		var v := lever_at(m, k, f); was.append([j, v, m.frames[j]]); v = v.duplicate()
		if push: v.push = (v.push if v.push != null else Vector3.ZERO) + mv.push * tp
		v.turn += mv.get("turn", 0.0) * ti; v.out += mv.get("out", 0.0) * tf; v.bend += mv.get("bend", 0.0) * tf
		set_lever(m, k, f, v)
	solve.call(was.map(func(x: Array) -> int: return m.f0 + x[0]))
	return was

static func undo(m: Motion, k: String, was: Array) -> void: for x: Array in was: set_lever(m, k, m.f0 + x[0], x[1]); m.frames[x[0]] = x[2]

## The FK moves for hit h on index i: the arm out by the angle that takes the hit's depth off at its distance from the shoulder, the elbow
## bent either way by the angle that does it at its distance from the elbow, and the two together. No bend takes the elbow under 0.
static func _fk_moves(m: Motion, k: String, i: int, h: Dictionary, p: PackedVector3Array, a: int, e: int, was: Dictionary, least: float) -> Array:
	var fkw := _fk_at(m, k, i); var moves := []; var need: float = h.past + MARGIN; var low := minf(least, m.frames[i].c.get("abend_" + k, 0.0) + was.bend)
	var o := rad_to_deg(need) / maxf(0.05, (h.p - p[a]).length()) / fkw; var b := rad_to_deg(need) / maxf(0.05, (h.p - p[e]).length()) / fkw; var upper: bool = h.b == a
	var ok_bend := func(x: float) -> bool: return absf(was.bend + x) <= BEND_MAX and low + x >= 0
	for t: float in OUTS: if was.out + o * t <= OUT_MAX: moves.append({"out": o * t})
	if upper: return moves
	for t: float in BENDS: for sg: float in [1.0, -1.0]: if ok_bend.call(sg * b * t): moves.append({"bend": sg * b * t})
	if was.out + o <= OUT_MAX and ok_bend.call(b): moves.append({"out": o, "bend": b})
	return moves

## A stable sort of a short list by `before(x, y)`.
static func ranked(list: Array, before: Callable) -> Array:
	var out := []
	for x: Dictionary in list:
		var at := out.size()
		while at > 0 and before.call(x, out[at - 1]): at -= 1
		out.insert(at, x)
	return out

## The wrist pushes tried on one frame, as the original lists them.
class Pushes extends RefCounted:
	var now: Vector3; var shoulder: Vector3; var wrist: Vector3; var length: float; var all: Array = []
	## A push that takes the wrist farther from the shoulder than r of the arm's length slides back onto that sphere.
	func reached(v: Vector3, r: float) -> Vector3: var to := wrist + v - shoulder; var d := to.length(); return shoulder + to * (r * length / d) - wrist if d > r * length else v
	func add(list: Array, v: Vector3, most: float) -> void:
		var sum := (now + v).length()
		if most > PUSH_MAX and sum > most: v = (now + v) * (most / sum) - now
		if (now + v).length() > most + EPS or all.any(func(x: Vector3) -> bool: return (x - v).length() < 1e-6): return
		all.append(v); list.append({"push": v})

## The moves of side k on index i for its hit h, each tried on that frame alone, best first: {moves: [{mv, clear, size, gain}], nearest, lifts}.
## `least`: the least elbow bend over the frames a bend is eased or held on.
static func moves_for(m: Motion, solve: Callable, body: Body.Body, k: String, i: int, h: Dictionary, known: Dictionary, wider := false, least := INF) -> Dictionary:
	var x := m.sk.index; var side: String = Pose.SIDES[k]; var fr: Dictionary = m.frames[i]; var s: Sk.State = fr.s; var was := lever_at(m, k, m.f0 + i); var a: int = x[side + "Arm"]; var e: int = x[side + "ForeArm"]; var w: int = x[side + "Hand"]
	var p := s.P; var rise := maxf(0.0, p[e].y - p[a].y); var tw := _ik_at(m, k, i); var moves := []; var wide := []; var by := Pushes.new()
	by.now = (was.push if was.push != null else Vector3.ZERO) * tw; by.shoulder = p[a]; by.wrist = p[w]; by.length = (p[e] - p[a]).length() + (p[w] - p[e]).length()
	if tw >= 0.05 and h.hold == "":
		var nrm := Body.body_normal(body, s, h.p, body.skip[h.b]); var need: float = h.past + MARGIN
		if nrm != Vector3.ZERO: for t: float in PUSHES: for r: float in REACH: by.add(moves, by.reached(nrm * (t * need), r), PUSH_MAX)
		# the wider set, for what the moves above leave: over the skin rather than into it, by the depth times the lever from the shoulder
		if wider:
			var turn := M.ry(fr.c.get("yaw", 0.0)); var fwd := turn * Vector3(0, 0, 1); var lat := turn * Vector3(1.0 if k == "l" else -1.0, 0, 0); var lever := minf(3.0, by.length / maxf(0.1, (h.p - p[a]).length())); var up := Vector3(0, 1, 0)
			for t: float in WIDE: for d: Vector3 in [nrm, fwd, up, lat, M.norm(fwd + up), M.norm(fwd + lat)]: if d != Vector3.ZERO: for r: float in REACH: by.add(wide, by.reached(d * (t * lever * need), r), WIDE_MAX)
	if tw >= 0.05:
		for d: float in TURNS: for sg: float in [1.0, -1.0]: if absf(was.turn * tw + sg * d) <= TURN_MAX: moves.append({"turn": sg * d})
		if wider: for d: float in WIDE_TURNS: for sg: float in [1.0, -1.0]: if absf(was.turn * tw + sg * d) <= TURN_MAX: wide.append({"turn": sg * d})
	# a hand the take holds keeps its place: no FK move
	if _fk_at(m, k, i) >= FK_MIN and h.hold in ["", "fk"]: moves.append_array(_fk_moves(m, k, i, h, p, a, e, was, least))
	var out := {"nearest": null, "lifts": false}; var ok := _tried(m, solve, body, k, i, h, known, moves, [a, e, w], rise, out)
	if wider and not ok.any(func(r: Dictionary) -> bool: return r.clear): ok.append_array(_tried(m, solve, body, k, i, h, known, wide, [a, e, w], rise, out))
	# those that clear by the smaller move, then the others by the larger gain; ties keep the order tried
	out.moves = ranked(ok, func(u: Dictionary, v: Dictionary) -> bool:
		if u.clear != v.clear: return u.clear
		if not u.clear and absf(u.gain - v.gain) > EPS: return u.gain > v.gain
		return u.size < v.size - EPS)
	return out

## Tries each move on index i alone: those that keep the elbow down and clear the hit or take GAIN off it. out.nearest is the least hit the
## others left, out.lifts whether one that would help lifts the elbow.
static func _tried(m: Motion, solve: Callable, body: Body.Body, k: String, i: int, h: Dictionary, known: Dictionary, moves: Array, arm: Array, rise: float, out: Dictionary) -> Array:
	var ok := []; var p0: PackedVector3Array = m.frames[i].s.P
	for mv: Dictionary in moves:
		var was := apply(m, solve, k, mv, [[i, 1.0]]); var p: PackedVector3Array = m.frames[i].s.P; var hit: Variant = Hits.arm_hit(m, body, i, k, known); undo(m, k, was)
		var past: float = hit.past if hit != null else -INF; var gain: float = h.past - past; var helps := past <= 0 or gain >= GAIN
		if p[arm[1]].y - p[arm[0]].y > rise + EPS: out.lifts = out.lifts or helps; continue
		if hit != null and hit.has("part") and (out.nearest == null or past < out.nearest.past): out.nearest = {"part": hit.part, "into": hit.into, "past": past}
		if helps: ok.append({"mv": mv, "clear": past <= 0, "size": (p[arm[1]] - p0[arm[1]]).length() + (p[arm[2]] - p0[arm[2]]).length(), "gain": gain})
	return ok
