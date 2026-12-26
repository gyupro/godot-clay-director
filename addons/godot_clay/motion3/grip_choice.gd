extends RefCounted
## The grip a keyed carry keeps, chosen for where its keys take the object (end-state comfort).
## Ported from CozyClay 3.3.10 src/motion3/grip-choice.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Q := preload("res://addons/godot_clay/motion3/compiler/quat.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const AO := preload("res://addons/godot_clay/motion3/compiler/arm_orient.gd")
const Hold := preload("res://addons/godot_clay/motion3/compiler/hold.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Curve3 := preload("res://addons/godot_clay/motion3/object_curve.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const KeyAim := preload("res://addons/godot_clay/motion3/key_aim.gd")
const ROLLS := 4
const KEYS := 8
const STEPS := [30.0, 10.0]
const TRIES := 2
const STEP := 4
const MARGIN := 2.0
const SHARE := 0.1
const COMFORTABLE := 1.5
const REACH := 20.0
const BODY := 4.0
const AXES := ["the fingers' line", "the palm normal", "the knuckle line"]

## The rotation a fraction t of the way from a to b.
static func between(a: Basis, b: Basis, t: float) -> Basis:
	var qa := M.quat_from_mat(a); var qb := M.quat_from_mat(b); return M.mat_from_quat(Q.slerp_q(qa, -qb if qa.dot(qb) < 0 else qb, t))

## The arm's comfort-priced cost of holding palm frame `palm` on pose s (now: its palm frame there).
static func _comfort(sk: Sk, s: Sk.State, side: String, palm: Dictionary, now: Dictionary) -> float:
	var aim := Hold.Aim.new(sk, s, side, palm, now, 1.0, ""); var w := aim.wrist_at(aim.goal); var land := AO.Landscape.new(sk, s, side, aim.goal, w, aim.plane, AO.ELBOW_REST); var arm := land.at(land.softmin())
	var a: int = sk.index[side + "Arm"]; var fa: int = sk.index[side + "ForeArm"]; var h: int = sk.index[side + "Hand"]; var root := s.P[a]
	var fold := maxf(0.0, L.reach_at((s.P[fa] - root).length(), (s.P[h] - s.P[fa]).length(), L.ELBOW_FOLD) - (w - root).length()); var body := Body.body_for(sk); var into := 0.0
	if body: into = maxf(Body.segment_depth(body, sk, s, a, root, arm.elbow), maxf(Body.segment_depth(body, sk, s, fa, arm.elbow, w), Body.segment_depth(body, sk, s, h, w, palm.pos)))
	return AO.comfort_price(arm.need) + REACH * (AO.sq(land.miss * 100.0) + AO.sq(fold * 100.0)) + BODY * AO.sq(into * 100.0)

## True when id is thin (two half sizes under 45 mm); a group by its largest part.
static func thin_body(scene: Dictionary, id: String) -> bool:
	var big: Variant = null; var most := -INF
	for p: String in Obj.parts_of(scene, id):
		var e: Dictionary = scene.objects[p]; var v: float = e.half.x * e.half.y * e.half.z
		if v > most: most = v; big = e
	return big != null and big.thin >= 0

## One choice: the solved plain frames it reads and the prices of a grip.
class Search extends RefCounted:
	const Own := preload("res://addons/godot_clay/motion3/grip_choice.gd")
	var sk: Sk; var side: String; var rest: Dictionary; var plain: Callable; var palm_of: Callable; var map: Callable; var o: Dictionary; var grab: int; var keys: Array; var some := []; var _at := {}

	func at(f: float) -> Dictionary:
		var g := JS.round_i(f)
		if not _at.has(g): var s: Sk.State = plain.call(g); _at[g] = {"s": s, "now": palm_of.call(s)}
		return _at[g]
	func offset_of(r: Basis) -> Dictionary: return Carried.relative({"pos": at(grab).now.pos, "R": r}, rest)
	func price(f: float, a: Dictionary, pose: Dictionary) -> float: var x := at(f); return Own._comfort(sk, x.s, side, Carried.compose(pose, Carried.invert(a)), x.now)

	## The rough cost of one key: a rot key at its rot, an aim key at its roll or the best of ROLLS by the arm's strain.
	func key_cost(key: Dictionary, a: Dictionary) -> float:
		var f: float = map.call(float(key.f)); var pos := M.v3(key.pos)
		if not key.has("aim"): return price(f, a, {"pos": pos, "R": M.mat_from_quat(KeyAim.quat(key.rot))})
		var x := at(f); var aimed := KeyAim.Aimed.new(M.quat_from_mat(Carried.compose(x.now, a).R), V.norm(key.aim)); var best := {}; var least := INF
		if key.has("roll"): return price(f, a, {"pos": pos, "R": M.mat_from_quat(KeyAim.quat(aimed.at(key.roll)))})
		for j in ROLLS:
			var q := aimed.at(j * (360.0 / ROLLS) - 180.0); var strain := Hold.carry_cost(sk, x.s, side, a, key.pos, q, x.now)
			if strain < least: least = strain; best = {"pos": pos, "R": M.mat_from_quat(KeyAim.quat(q))}
		return price(f, a, best)

	func rough(r: Basis) -> float:
		var a := offset_of(r); var sum := price(grab, a, rest)
		for key: Dictionary in some: sum += key_cost(key, a)
		return sum

	## The cost along the keys as the compile resolves them, every STEP frames: {A, cost, worst}.
	func faithful(r: Basis) -> Dictionary:
		var a := offset_of(r); var cost := price(grab, a, rest); var worst := cost
		var held := func(t: float, pos: Array, q: Array, shoulder: bool) -> float: var x := at(t); return Hold.carry_cost(sk, x.s, side, a, pos, q, x.now, shoulder)
		var curve := Curve3.make(o, map, func(t: float) -> Quaternion: return M.quat_from_mat(Carried.compose(at(t).now, a).R), held, 2.0 * rest.half.y if rest.has("half") else 0.0)
		for f in range(JS.round_i(map.call(float(keys[0].f))), JS.round_i(map.call(float(keys[-1].f))) + 1, STEP): var c := price(f, a, curve.at(f)); cost += c; worst = maxf(worst, c)
		return {"A": a, "cost": cost, "worst": worst}

## {offset, name, cost, today}: the grab offset a keyed carry with a free grip keeps. plain(f) solves frame f without keys, palm_of(s)
## is the carry's palm frame on a pose, rest the body's pose at the grab, map(f) the time map.
static func choose_grip(sk: Sk, o: Dictionary, side: String, grab: int, rest: Dictionary, plain: Callable, palm_of: Callable, map: Callable) -> Dictionary:
	var x := Search.new(); x.sk = sk; x.o = o; x.side = side; x.grab = grab; x.rest = rest; x.plain = plain; x.palm_of = palm_of; x.map = map
	x.keys = JS.sorted_by(o.keys, func(k: Dictionary) -> float: return k.f); var n := x.keys.size()
	x.some = x.keys if n <= KEYS else range(KEYS).map(func(i: int) -> Dictionary: return x.keys[JS.round_i(float(i * (n - 1)) / (KEYS - 1))])
	var r0: Basis = x.at(grab).now.R; var today := x.faithful(r0); var cost := JS.round_to(today.cost, 2)
	# today's grip that keeps every frame comfortable stays
	if today.worst <= COMFORTABLE: return {"offset": today.A, "name": "today", "cost": cost, "today": cost}
	var cur := r0; var least := x.rough(r0); var moved := false
	for step: float in STEPS:
		for tries in TRIES:
			var better := false
			for i in 3: for sg: float in [1.0, -1.0]:
				var r := M.axis_rot(cur[i], sg * step) * cur; var c := x.rough(r)
				if c < least - 1e-6: cur = r; least = c; better = true; moved = true
			if not better: break
	var found := x.faithful(cur) if moved else today
	if not found.cost < today.cost - maxf(MARGIN, SHARE * today.cost): return {"offset": today.A, "name": "today", "cost": cost, "today": cost}
	var v := Q.qlog(M.quat_from_mat(r0.transposed() * cur))
	return {"offset": found.A, "name": "today's grip turned %d deg, mostly about %s" % [JS.round_i(rad_to_deg(2.0 * v.length())), AXES[v.abs().max_axis_index()]], "cost": JS.round_to(found.cost, 2), "today": cost}
