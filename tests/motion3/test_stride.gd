extends SceneTree
## A written walk is a person's walk: every one is made, whoever goes and wherever to; hips that ride over the leg and never stand still between a turn and the first step; knees that never snap; feet and shins that keep clear of each
## other; a stop that dies away and settles; steps as long as the body asks for, and nobody the copy of somebody else. Looks only at the finished bodies, so that it can be run on any version of act.gd, stride.gd and written.gd.
##   $GODOT --headless --path . -s res://tests/motion3/test_stride.gd [-- only=<words> | third=1 | third=2 | third=3 | every]      two minutes and a half: third=1, 2 and 3 take under a minute each; every: all 27 bodies instead of 13      AGPL-3.0-or-later
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Act := preload("res://addons/godot_clay/motion3/act.gd")
const Written := preload("res://addons/godot_clay/motion3/written.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Filmed := preload("res://addons/godot_clay/motion3/filmed.gd")
const Gaze := preload("res://addons/godot_clay/motion3/gaze.gd")
var fails := 0; var sk: Sk; var J: Dictionary; var only := ""; var third := 0; var every := false
func _t(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print(("PASS " if ok else "FAIL ") + what)
## A number that has to lie between two others.
func _in(v: float, low: float, high: float, what: String) -> void: _t(v >= low and v <= high, "%s: %.2f (%s)" % [what, v, "at most %.2f" % high if low == -INF else "at least %.2f" % low if high == INF else "%.2f to %.2f" % [low, high]])

func _initialize() -> void:
	sk = Sk.new(JSON.parse_string(FileAccess.get_file_as_string("res://addons/godot_clay/motion3/rigs/x-bot-tpose.json"))); J = sk.index
	for a in OS.get_cmdline_user_args(): if a.begins_with("only="): only = a.substr(5)
	for a in OS.get_cmdline_user_args(): if a.begins_with("third="): third = int(a.substr(6))
	every = "every" in OS.get_cmdline_user_args()
	for part: Array in [["straight", _straight], ["ways", _ways], ["bodies", _bodies], ["alike", _alike], ["short", _short], ["about", _about], ["hands", _hands], ["cut", _cut], ["keys", _keys], ["back", _back], ["looks", _looks], ["pace", _pace], ["onward", _onward], ["names", _names], ["knees", _knees], ["turning", _turning], ["points", _points], ["quick", _quick], ["arrive", _arrive], ["beside", _beside], ["paces", _paces], ["leads", _leads], ["apart", _apart], ["answers", _answers], ["over", _over], ["sudden", _sudden], ["even", _even], ["begins", _begins], ["slows", _slows], ["aside", _aside], ["leaves", _leaves], ["spot", _spot]]:
		if third != 0 and third != (1 if part[0] in ["straight", "ways", "bodies", "alike", "short", "about", "hands", "cut", "keys"] else 2 if part[0] in ["back", "looks", "pace", "onward", "names", "knees", "turning", "points", "quick"] else 3): continue
		if only == "" or part[0] in only: var t0 := Time.get_ticks_msec(); (part[1] as Callable).call(); print("     %s: %.1f s" % [part[0], (Time.get_ticks_msec() - t0) / 1000.0])
	print("[stride] FAILS=%d" % fails); quit(1 if fails else 0)

# ---------------------------------------------------------------- bodies and what is measured of them

## A body of `tall` m that stands at 0, 0 facing `yaw` and from frame 12 goes to every place of `ways` ([x, z, facing there or NAN], ...).
func _go(tall: float, yaw: float, ways: Array, gen := {}, seed_ := 77, stride := true) -> Dictionary:
	var a := Act.new(sk, tall, 1200); a.stand(0, Vector2.ZERO, yaw); var f := 12.0
	for w: Array in ways: f = a.walk_to(f, Vector2(w[0], w[1]), w[2], 0.9, gen) + 8.0
	return _body(a, int(f) + 26, seed_, stride)

func _body(a: Act, n: int, seed_: int, stride := true) -> Dictionary:
	var m := Written.body(sk, a, n, seed_, {"stride": stride, "life": 0.0}); m.n = n; m.walks = a.walks.duplicate(); m.s = a.s; return m
func _at(m: Dictionary, f: int, j: String) -> Vector3: return (m.P[clampi(f, 0, m.n - 1) * sk.names.size() + J[j]] as Vector3) * float(m.s)
func _knee(m: Dictionary, f: int, k: String) -> float: return rad_to_deg((_at(m, f, k + "Leg") - _at(m, f, k + "UpLeg")).angle_to(_at(m, f, k + "Foot") - _at(m, f, k + "Leg")))
func _flat(v: Vector3) -> Vector2: return Vector2(v.x, v.z)
func _way(a: Vector2) -> float: return rad_to_deg(atan2(a.x, a.y))
func _hips(m: Dictionary, f: int) -> float: var d := _flat(_at(m, f, "LeftUpLeg") - _at(m, f, "RightUpLeg")); return _way(Vector2(-d.y, d.x))
func _chest(m: Dictionary, f: int) -> float: var d := _flat(_at(m, f, "LeftArm") - _at(m, f, "RightArm")); return _way(Vector2(-d.y, d.x))
func _foot(m: Dictionary, f: int, k: String) -> float: return _way(_flat(_at(m, f, k + "ToeBase") - _at(m, f, k + "Foot")))
func _speed(m: Dictionary, f: int) -> float: return _flat(_at(m, f + 1, "Hips") - _at(m, f - 1, "Hips")).length() * 12.0
func _near(m: Dictionary, f: int, a: String, b: String) -> float:
	var c := Geometry3D.get_closest_points_between_segments(_at(m, f, "Left" + a), _at(m, f, "Left" + b), _at(m, f, "Right" + a), _at(m, f, "Right" + b)); return c[0].distance_to(c[1])
## Whether the ball of a foot lies still on the floor.
func _down(m: Dictionary, f: int, k: String) -> bool: return _at(m, f, k + "ToeBase").y < (sk.rest_world_pos[J.LeftToeBase].y + 0.006) * m.s and _at(m, f, k + "ToeBase").distance_to(_at(m, f + 1, k + "ToeBase")) < 0.0035

## [frame, side] of every foot that comes down between two frames; the frame in which it lies flat.
func _lands(m: Dictionary, f0: int, f1: int) -> Array:
	var out := []
	for k: String in ["Left", "Right"]:
		for f in range(f0 + 4, f1 + 6): if _down(m, f, k) and not _down(m, f - 1, k) and not _down(m, f - 2, k) and not _down(m, f - 3, k): out.append([f, k])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0]); return out

## The worst of everything that must never happen, over all walks of a body: small numbers are good, `feet` and `shins` (cm between the middle lines) and `least` (the knee over a foot on the floor) large ones.
func _worst(m: Dictionary, into := {}) -> Dictionary:
	var o := into; for c: String in ["snap", "slide", "under", "leap", "breaks", "falls"]: o[c] = maxf(o.get(c, 0.0), 0.0)
	for c: String in ["feet", "shins", "least"]: o[c] = minf(o.get(c, INF), INF)
	for w: Array in m.walks:
		var f0 := int(w[0]); var f1 := mini(m.n - 3, int(w[1]) + 14); var rest: float = sk.rest_world_pos[J.LeftToeBase].y * m.s
		for f in range(f0 + 1, f1):
			o.feet = minf(o.feet, 100.0 * _near(m, f, "Foot", "ToeBase")); o.shins = minf(o.shins, 100.0 * _near(m, f, "Leg", "Foot"))
			for k: String in ["Left", "Right"]:
				var b := _knee(m, f, k); var by := absf(_knee(m, f + 1, k) - b); if by > o.snap: o.snap = by; o.snap_at = "%s f%d" % [k, f]
				o.under = maxf(o.under, 1000.0 * (rest - _at(m, f, k + "ToeBase").y))
				if _down(m, f, k): o.least = minf(o.least, b); if _down(m, f + 1, k): o.slide = maxf(o.slide, 1000.0 * _flat(_at(m, f + 1, k + "ToeBase") - _at(m, f, k + "ToeBase")).length())
				for j: String in ["Hand", "ForeArm", "Leg", "Foot"]:          # one frame that goes much further than the one before and the one after
					var v := _at(m, f, k + j).distance_to(_at(m, f - 1, k + j)); o.leap = maxf(o.leap, 100.0 * (v - 1.3 * maxf(_at(m, f - 1, k + j).distance_to(_at(m, f - 2, k + j)), _at(m, f + 1, k + j).distance_to(_at(m, f, k + j)))))
		for l: Array in _lands(m, f0, int(w[1])):          # the rear knee never straightens again from the other foot's landing until its own foot leaves
			var o_: String = "Right" if l[1] == "Left" else "Left"
			for f in range(l[0] - 4, l[0] + 2):
				if _at(m, f + 1, o_ + "ToeBase").y > rest + 0.03: break
				if _knee(m, f, o_) - _knee(m, f + 1, o_) > o.breaks: o.breaks = _knee(m, f, o_) - _knee(m, f + 1, o_); o.breaks_at = "%s f%d" % [o_, f]
	return o

func _never(name: String, o: Dictionary) -> void:
	_in(o.feet, 8.5, INF, name + ": feet keep clear of each other, cm between their middle lines"); _in(o.shins, 8.5, INF, name + ": and shins")
	_in(o.snap, -INF, 20.0, name + ": the quickest knee, degrees a frame (%s)" % o.get("snap_at", "")); _in(o.breaks, -INF, 5.0, name + ": the rear knee does not snap straight as the other foot lands, degrees a frame (%s)" % o.get("breaks_at", "")); _in(o.least, 4.0, INF, name + ": no leg at its stop with the foot on the floor, degrees")
	_in(o.leap, -INF, 2.5, name + ": nothing leaps for one frame, cm"); _in(o.slide, -INF, 4.0, name + ": feet that stand do not slide, mm a frame"); _in(o.under, -INF, 6.0, name + ": nor go into the floor, mm")

## How far the speed of the hips has fallen below what it had been before, from where somebody faces the way he goes (within 75 degrees; until then he sways from foot to foot as he turns) until the last but one foot comes down: 0 not
## at all, 1 to a standstill.
func _halts(m: Dictionary, w: Array) -> float:
	var l := _lands(m, int(w[0]), int(w[1])); var top := 0.0; var worst := 0.0; var to: int = int(l[-3][0]) if l.size() > 3 else int(w[1])
	var goes := _way(_flat(_at(m, int(w[1]), "Hips") - _at(m, int(w[0]), "Hips")))
	for f in range(int(w[0]) + 2, to):
		if absf(wrapf(_hips(m, f) - goes, -180.0, 180.0)) > 75.0: top = 0.0; continue
		var v := _speed(m, f); top = maxf(top, v)
		if top > 0.12: worst = maxf(worst, 1.0 - v / top)
	return worst
## ... and how much speed they lose on the whole way that they gather again afterwards: that, and not the slowing down before a stop, is a halt.
func _dips(m: Dictionary, w: Array) -> float:
	var goes := _way(_flat(_at(m, int(w[1]), "Hips") - _at(m, int(w[0]), "Hips"))); var v := []; var worst := 0.0
	for f in range(int(w[0]) + 2, int(w[1])):
		if absf(wrapf(_hips(m, f) - goes, -180.0, 180.0)) > 75.0: v.clear()
		else: v.append(_speed(m, f))
	for i in range(1, v.size() - 1):
		var top := minf(v.slice(0, i).max(), v.slice(i + 1).max())
		if top > 0.12: worst = maxf(worst, 1.0 - v[i] / top)
	return worst
func _mean(v: Array) -> float: return v.reduce(func(t: float, x: float) -> float: return t + x, 0.0) / maxi(1, v.size())

# ---------------------------------------------------------------- what is asked for

## Straight on: heel first, on a leg nearly straight; the pace of the hips breathes with every step; a narrow track, toes a little out; arms against the legs; and a stop that dies away.
func _straight() -> void:
	for q: Array in [[1.75, 4.0], [1.62, 5.2]]:
		var tall: float = q[0]; var name := "%.2f m, straight on" % tall; var m := _go(tall, 90.0, [[q[1], 0.0, NAN]]); var w: Array = m.walks[0]; var l := _lands(m, int(w[0]), int(w[1])); _never(name, _worst(m)); _t(l.size() >= 7, "%s: %d feet come down" % [name, l.size()])
		if l.size() < 7: continue
		var bent := []; var ahead := []; var wide := []; var out := []; var ups := []; var pace := []; var against := 0.0
		for i in range(2, l.size() - 3):
			var f: int = l[i][0]; var k: String = l[i][1]; var o := "Right" if k == "Left" else "Left"; var p := _at(m, f, k + "Foot") - _at(m, l[i - 1][0], o + "Foot"); var sg := 1.0 if k == "Left" else -1.0
			var touch := f; while _at(m, touch, k + "Foot").distance_to(_at(m, touch - 1, k + "Foot")) < 0.05: touch -= 1
			var least := INF
			for z in range(touch - 2, touch + 1): least = minf(least, _knee(m, z, k))
			bent.append(least); ahead.append(100.0 * absf(p.x)); wide.append(100.0 * -p.z * sg); out.append(wrapf(_foot(m, f + 2, k) - 90.0, -180.0, 180.0) * sg); var y := []
			for z in range(f, l[i + 1][0]): y.append(100.0 * _at(m, z, "Hips").y)
			var e: int = l[i + 1][0]; var c: int = (f + e) / 2; pace.append(100.0 * (_mean([_speed(m, f - 1), _speed(m, f), _speed(m, e - 1), _speed(m, e)]) / _mean([_speed(m, c), _speed(m, c + 1)]) - 1.0)); ups.append(y.max() - y.min())
		for f in range(l[1][0], l[-3][0]): against += (_at(m, f, "LeftHand").x - _at(m, f, "RightHand").x) * (_at(m, f, "LeftFoot").x - _at(m, f, "RightFoot").x)
		_in(_mean(bent), 2.5, 17.0, name + ": the knee just before the heel touches, degrees (people who were filmed: 17)"); _in(_mean(ahead) / tall, 36.0, 45.0, name + ": a step, % of the height"); _in(_mean(wide), 7.5, 13.0, name + ": the track, cm"); _in(_mean(out), 3.0, 10.0, name + ": toes out, degrees")
		_in(_mean(pace), 5.0, 24.0, name + ": the hips are quicker as a foot lands than over the standing one, %"); _in(_mean(ups), 2.0, 7.0, name + ": they ride up and down, cm"); _t(against < 0.0, name + ": arms go against the legs")
		_stops(name, m, w, l)
		# the first step is a step too: hips and chest turn against each other in it
		var turn := []
		for f in range(int(w[0]), l[0][0]): turn.append(wrapf(_hips(m, f) - _chest(m, f), -180.0, 180.0))
		_in(turn.max() - turn.min(), 3.0, 30.0, name + ": hips and chest turn against each other in the first step, degrees")

## The end of a walk: no faster in the last steps than before, feet not on a line, turned out a little; the hips still move after the last foot has come down, and little.
func _stops(name: String, m: Dictionary, w: Array, l: Array) -> void:
	var each := []; var end: int = l[-1][0]          # how fast each step was from landing to landing, on average
	for i in range(1, l.size()): each.append(_flat(_at(m, l[i][0], "Hips") - _at(m, l[i - 1][0], "Hips")).length() / (l[i][0] - l[i - 1][0]))
	_in(each.slice(-3).max() / _mean(each.slice(1, -3)), 0.0, 1.03, name + ": the fastest of the last three steps, against the steps before"); _t(each[-1] < each[-2] and each[-2] < each[-3], name + ": and each of them slower than the one before it")
	var f := mini(m.n - 2, end + 13); var a := deg_to_rad(_hips(m, f)); var d := _flat(_at(m, f, "LeftFoot") - _at(m, f, "RightFoot")); _in(100.0 * absf(d.dot(Vector2(sin(a), cos(a)))), 2.5, 13.0, name + ": it stands with one foot ahead of the other, cm")
	for k: String in ["Left", "Right"]: _in(wrapf(_foot(m, f, k) - _hips(m, f), -180.0, 180.0) * (1.0 if k == "Left" else -1.0), 4.0, 14.0, name + ": %s toes out, degrees" % k.to_lower())
	var still := 0.0; for q in range(end + 1, end + 13): still += _flat(_at(m, q, "Hips") - _at(m, q - 1, "Hips")).length()
	_in(100.0 * still, 0.8, 9.0, name + ": the weight settles after the last foot has come down, cm")

## Every kind of way: nothing breaks, nobody stands still between turning and going, everybody ends where he should.
func _ways() -> void:
	for w: Array in [["slowly", 1.75, 0.0, [[0.0, 2.6, NAN]], {"period": 15.0, "step": 0.55}], ["fast", 1.80, 0.0, [[0.0, 4.6, NAN]], {"period": 9.5, "swing": 7.0, "step": 0.80}], ["round a corner", 1.82, 0.0, [[1.6, 3.2, 90.0]], {}], ["round a corner, to the right", 1.82, 0.0, [[-1.6, 3.2, -90.0]], {}],
		["behind, to the left", 1.78, 0.0, [[0.3, -3.0, NAN]], {}], ["behind, to the right", 1.78, 0.0, [[-0.3, -3.0, NAN]], {}], ["to the side", 1.66, 180.0, [[-3.0, 0.0, 0.0]], {}]]:
		var m := _go(w[1], w[2], w[3], w[4]); _never(w[0], _worst(m)); _in(100.0 * _halts(m, m.walks[0]), 0.0, 48.0 if w[0] == "to the side" else 40.0 if w[0] == "fast" else 32.0, w[0] + ": the hips never lose their speed again on the way, %"); _in(100.0 * _dips(m, m.walks[0]), 0.0, 48.0 if w[0] == "to the side" else 26.0, "... nor lose any that they gather again, %")          # (who comes fast takes his speed off over three steps); _there(w[0], m, w[3][-1])
func _there(name: String, m: Dictionary, to: Array) -> void:
	var f: int = m.n - 2; _in(100.0 * _flat((_at(m, f, "LeftFoot") + _at(m, f, "RightFoot")) * 0.5).distance_to(Vector2(to[0], to[1])), 0.0, 5.0, name + ": ends off by, cm"); if not is_nan(to[2]): _in(absf(wrapf(_hips(m, f) - to[2], -180.0, 180.0)), 0.0, 6.0, name + ": and turned off by, degrees")

## Everybody, small or tall, after a turn to the left or right by 30 to 180 degrees: the walk is made, and it is as good as any other.
func _bodies() -> void:
	var turns := [30, -60, 90, -120, 150, -180, -30, 60, -90, 120, -150, 180, -105]; var i := 0; var all := {}; var halt := 0.0; var where := ""; var left := PackedStringArray(); var knees := []; var steps := []; var talls := []; var off := 0.0
	for tall: float in [1.45, 1.52, 1.58, 1.64, 1.70, 1.76, 1.80, 1.85, 1.90]:
		for q in 3:
			var turn: float = turns[i % turns.size()]; i += 1
			if i % 2 == 1 and not every: continue          # every height and every turn is in the other half too
			var a := deg_to_rad(turn); var m := _go(tall, 0.0, [[sin(a) * 2.7, cos(a) * 2.7, NAN]], {}, i); _worst(m, all); off = maxf(off, _flat((_at(m, m.n - 2, "LeftFoot") + _at(m, m.n - 2, "RightFoot")) * 0.5).distance_to(Vector2(sin(a), cos(a)) * 2.7)); var l := _lands(m, int(m.walks[0][0]), int(m.walks[0][1])); var h := _halts(m, m.walks[0])
			if h > halt: halt = h; where = "%.2f m, %+.0f" % [tall, turn]
			# the leg is nearly straight as a foot is about to land
			var least := INF; var long := 0.0
			for x: Array in l.slice(-4, -1): for f in range(x[0] - 4, x[0]): least = minf(least, _knee(m, f, x[1]))
			if least > 19.0 or l.size() < 4: left.append("%.2f m %+.0f" % [tall, turn])
			for x in range(1, l.size() - 1): long = maxf(long, _flat(_at(m, l[x][0], l[x][1] + "Foot") - _at(m, l[x - 1][0], l[x - 1][1] + "Foot")).length())
			steps.append(100.0 * long / tall)
	_in(100.0 * off, 0.0, 1.0, "all of them: the feet end on both sides of the place they were sent to, off by, cm")
	_t(left.is_empty(), "%d walks of people of 1.45 to 1.90 m, turning by 30 to 180 degrees first: %s" % [steps.size(), "every one lands on a leg nearly straight" if left.is_empty() else "on a bent leg, or with less than four steps: " + ", ".join(left)]); _never("all of them", all)
	_in(100.0 * halt, 0.0, 32.0, "all of them: nobody stands still between turning and going, % of the speed lost (" + where + ")"); _in(steps.max(), 0.0, 47.5, "all of them: the longest step, % of the height"); _in(steps.min(), 34.0, 100.0, "all of them: the shortest of the longest steps, % of the height")

## Two people of one height do not walk alike, nobody takes the same step twice, and the same person walks the same way every time.
func _alike() -> void:
	var all := []; var again := _go(1.75, 90.0, [[4.0, 0.0, NAN]], {}, hash("dan")); var same := 0.0; var apart := INF; var turns := []; var rides := []; var own := INF
	for id: String in ["dan", "eve", "tom", "kim"]:
		var m := _go(1.75, 90.0, [[4.0, 0.0, NAN]], {}, hash(id)); all.append(m); var l := _lands(m, int(m.walks[0][0]), int(m.walks[0][1])); var t := []; var y := []; var go := []
		for f in range(l[1][0], l[-3][0]): t.append(_hips(m, f)); y.append(100.0 * _at(m, f, "Hips").y)
		for i in range(1, l.size() - 2): go.append(100.0 * _flat(_at(m, l[i][0], l[i][1] + "Foot") - _at(m, l[i - 1][0], l[i - 1][1] + "Foot")).length())
		turns.append(t.max() - t.min()); rides.append(y.max() - y.min()); own = minf(own, go.max() - go.min())
	for f in again.n: for j: String in ["Hips", "LeftFoot", "RightFoot", "LeftHand"]: same = maxf(same, _at(all[0], f, j).distance_to(_at(again, f, j)))
	for i in 4:
		for q in i:
			var d := 0.0
			for f in mini(all[i].n, all[q].n): for j: String in ["LeftFoot", "RightFoot", "Hips"]: d = maxf(d, 100.0 * _at(all[i], f, j).distance_to(_at(all[q], f, j)))
			apart = minf(apart, d)
	_t(same < 1e-6, "the same person walks the same way every time"); _in(apart, 2.0, 100.0, "of four people of one height the two most alike part by, cm"); _in(turns.max() - turns.min(), 1.0, 12.0, "... they turn their hips by other amounts, degrees"); _in(rides.max() - rides.min(), 0.2, 4.0, "... and ride up and down by others, cm")
	_in(own, 1.0, 40.0, "no walk is one step over and over: its steps differ by, cm")

## 0.4 m is a small step, taken at once: not a long one on the spot.
func _short() -> void:
	for far: float in [0.15, 0.4, 0.8]:
		var m := _go(1.62, 0.0, [[0.0, far, NAN]]); var name := "%.2f m" % far; var w: Array = m.walks[0]; _never(name, _worst(m)); _there(name, m, [0.0, far, NAN]); var l := _lands(m, int(w[0]), int(w[1]) + 3); var up := 0.0; var moves := 99; var leaves := 99
		for f in range(int(w[0]), int(w[1])):
			for k: String in ["Left", "Right"]:
				up = maxf(up, _knee(m, f, k)); if _at(m, f, k + "Foot").distance_to(_at(m, int(w[0]), k + "Foot")) > 0.03: leaves = mini(leaves, f - int(w[0]))
			if _at(m, f, "Hips").distance_to(_at(m, int(w[0]), "Hips")) > 0.004: moves = mini(moves, f - int(w[0]))
		_in(moves, 0.0, 6.0, name + ": the weight has begun to move after, frames"); _in(leaves, 0.0, 14.0, name + ": the first foot has left after, frames")
		if far == 0.4: _in((l[-1][0] if l.size() else 999) - int(w[0]), 0.0, 35.0, name + ": it stands again after, frames"); _in(up, 0.0, 52.0, name + ": the knee comes up by, degrees")

## Going somewhere and facing about there is one thing: who has begun to turn goes on turning until he faces where he should.
func _about() -> void:
	for w: Array in [["there, and facing back", 1.70, 90.0, [[2.6, 0.0, -90.0], [0.0, 0.0, 90.0]]], ["to the side, and facing as before", 1.66, 0.0, [[2.4, 0.0, 0.0]]]]:
		var m := _go(w[1], w[2], w[3]); _never(w[0], _worst(m)); _there(w[0], m, w[3][-1])
		for q: Array in m.walks:
			var l := _lands(m, int(q[0]), int(q[1])); var still := 0; var run_ := 0; var goes := _way(_flat(_at(m, l[-3][0], "Hips") - _at(m, l[0][0], "Hips"))); var last := _hips(m, l[-1][0] + 12)
			for f in range(l[1][0], l[-1][0]):
				var on := absf(wrapf(_hips(m, f) - goes, -180.0, 180.0)) > 15.0 and absf(wrapf(_hips(m, f) - last, -180.0, 180.0)) > 15.0; run_ = run_ + 1 if on and absf(wrapf(_hips(m, f + 1) - _hips(m, f), -180.0, 180.0)) < 0.7 else 0; still = maxi(still, run_)
			_in(still, 0.0, 1.0, w[0] + ": frames in which the turning stops half way")
			var f: int = mini(m.n - 2, l[-1][0] + 13)
			for k: String in ["Left", "Right"]: _in(wrapf(_foot(m, f, k) - _hips(m, f), -180.0, 180.0) * (1.0 if k == "Left" else -1.0), 2.0, 16.0, w[0] + ": at the end the %s toes point out by, degrees" % k.to_lower())

## A hand that holds something goes along with the body and does not swing; one that is at a place in the room stays there.
func _hands() -> void:
	var both := []; var f := 0.0
	for st in [true, false]:
		var a := Act.new(sk, 1.75, 400); a.stand(0, Vector2.ZERO, 90.0); a.hand_at_body(0, 6, "r", "holds", Vector3(-0.12, 0.25, 0.34)); f = a.walk_to(10, Vector2(3.0, 0.0)); both.append(_body(a, int(f) + 20, 5, st))
	var off := 0.0
	for i in range(30, int(f) - 10): off = maxf(off, (_at(both[0], i, "RightHand") - _at(both[0], i, "Hips")).distance_to(_at(both[1], i, "RightHand") - _at(both[1], i, "Hips")))
	_in(100.0 * off, 0.0, 5.0, "a hand that holds something goes along with the body and does not swing, cm")
	var a := Act.new(sk, 1.75, 400); a.stand(0, Vector2.ZERO, 0.0); a.hand_at(0, 8, "r", "rail", Vector3(-0.25, 1.10, 0.38)); f = a.walk_to(14, Vector2(0.0, 0.30)); var m := _body(a, int(f) + 20, 5); off = 0.0
	for i in range(14, m.n - 2): off = maxf(off, _at(m, i, "RightHand").distance_to(_at(m, 13, "RightHand")))
	_in(100.0 * off, 0.0, 2.0, "a hand on something that stands in the room stays there while the body steps up to it, cm")

## Somebody else takes the body over in the middle of the way: until then it is the same walk.
func _cut() -> void:
	var a := Act.new(sk, 1.70, 400); a.who = "ann"; a.arrive(4, Vector2(0.0, 0.0), 90, 90, 3.4, 0.6, {}, 50); var b := Act.new(sk, 1.70, 400); b.who = "ann"; b.arrive(4, Vector2(0.0, 0.0), 90, 90, 3.4, 0.6); var m := _body(a, 80, 5); var o := _body(b, 110, 5); var off := 0.0
	_in(float(a.walks[-1][1]), 0.0, 50.0, "a walk that is cut ends at frame"); for f in range(4, 38): off = maxf(off, _at(m, f, "Hips").distance_to(_at(o, f, "Hips")))
	_in(100.0 * off, 0.0, 3.0, "until then it is the same walk, cm"); _in(100.0 * _flat(_at(o, 108, "Hips")).length(), 0.0, 6.0, "and one that is not ends at the place, cm")

## What the compiler makes of the keys alone is what gaze, hands and room begin with: it has to be the walk that is made in the end, with hips that turn under a chest that does what it was told.
func _keys() -> void:
	var went := []; var a: Act; var f := 0.0
	for looks in [false, true]:
		a = Act.new(sk, 1.72, 400); a.who = "ben"; a.stand(0, Vector2.ZERO, 0.0); f = a.walk_to(10, Vector2(0.0, 3.6))
		if looks: a.look(40, 52, Vector3(4.0, 1.5, 3.0))
		a.spec.frames = int(f) + 20; var m := Filmed.unrolled(sk, Compile.compile_motion(a.spec, sk, Scene.from_json({"objects": {}}), {"fixes": false})); m.n = int(f) + 20; m.s = a.s; m.walks = a.walks; went.append(m)
	var raw: Dictionary = went[0]; var made := _body(a, int(f) + 20, 5); var off := 0.0; var turn := [0.0, 0.0]; var leap := 0.0
	for i in range(12, int(f)):
		off = maxf(off, _at(raw, i, "Hips").distance_to(_at(made, i, "Hips"))); leap = maxf(leap, absf(wrapf(_chest(went[1], i + 1) - _chest(went[1], i), -180.0, 180.0)))
		for q in 2: turn[q] = maxf(turn[q], absf([_hips(raw, i), _chest(raw, i)][q]))
	_in(100.0 * off, 0.0, 3.0, "the keys alone carry the hips where they go in the end, cm"); _in(turn[0], 2.5, 9.0, "the keys alone turn the hips with the steps, degrees"); _in(turn[1], 0.0, 2.5, "... and leave the chest as it was told, degrees")
	_in(leap, 0.0, 4.0, "a chest told to look aside on the way never snaps, degrees a frame"); _in(_chest(went[1], int(f) - 4) - _chest(raw, int(f) - 4), 4.0, 30.0, "... and stays turned, degrees")
	var best := INF; var late := 0
	for by in range(-6, 7):
		var apart := 0.0
		for i in range(34, int(f) - 24): for k: String in ["Left", "Right"]: apart += absf((_at(raw, i + by, k + "Hand") - _at(raw, i + by, k + "Arm") - _at(made, i, k + "Hand") + _at(made, i, k + "Arm")).z)
		if apart < best: best = apart; late = by
	_in(late, -1.0, 1.0, "the arms of the keys swing when those of the walk do, frames later")

# ---------------------------------------------------------------- what somebody who looks closely finds

## How far the body turns to one side and to the other in a walk, against how it stood: [least, most, in the end], deg.
func _turned(m: Dictionary, w: Array) -> Array:
	var y := _hips(m, int(w[0])); var low := 0.0; var high := 0.0; var all := 0.0; var last := y
	for f in range(int(w[0]) + 1, mini(m.n - 2, int(w[1]) + 14)): var h := _hips(m, f); all += wrapf(h - last, -180.0, 180.0); last = h; low = minf(low, all); high = maxf(high, all)
	return [low, high, all]
func _long(m: Dictionary, l: Array) -> Array:          # from foot to foot, % of the height
	var out := []; for i in range(1, l.size()): out.append(100.0 * _flat(_at(m, l[i][0], l[i][1] + "Foot") - _at(m, l[i - 1][0], l[i - 1][1] + "Foot")).length() / (m.s * 1.809))
	return out

## A place some steps behind or beside, facing the same way: nobody turns round for it, and nobody gets there in one lunge. Where it is too far for that, the second turn takes back the first.
func _back() -> void:
	for q: Array in [["0.70 m back", 1.70, 0.0, -0.70, 5], ["1.00 m back", 1.80, 0.0, -1.0, 6], ["0.55 m aside", 1.66, 0.55, 0.0, 5], ["0.55 m aside, to the right", 1.60, -0.55, 0.0, 5], ["aside and back", 1.75, 0.4, -0.5, 6]]:
		var m := _go(q[1], 0.0, [[q[2], q[3], 0.0]]); var w: Array = m.walks[0]; var l := _lands(m, int(w[0]), int(w[1]) + 3); var t := _turned(m, w); _never(q[0], _worst(m)); _there(q[0], m, [q[2], q[3], 0.0])
		_in(maxf(-t[0], t[1]), 0.0, 25.0, q[0] + ": turned away from where he faces by, degrees"); _in(l.size(), 2.0, q[4], q[0] + ": steps"); if l.is_empty(): continue
		_in(100.0 * _flat(_at(m, l[0][0], l[0][1] + "Foot") - _at(m, int(w[0]), l[0][1] + "Foot")).length() / q[1], 5.0, 36.0 if absf(q[2]) > 0.5 else 30.0, q[0] + ": the first foot goes, % of the height")          # (so far aside he goes in one step)
	for q: Array in [["1.8 m back", 0.0, -1.8], ["2.2 m back and aside", 0.5, -2.1]]:
		var m := _go(1.72, 0.0, [[q[1], q[2], 0.0]]); var t := _turned(m, m.walks[0]); _in(absf(t[2]), 0.0, 20.0, q[0] + ", facing as before: turned round in the end by, degrees")

## Who looks at something while he turns about: the head never stands further round against the chest than a neck lets it, lets go of what is behind him and comes back to it without a jerk; and the chest helps.
func _looks() -> void:
	for q: Array in [["left", 0.3, 1.0], ["right", -0.3, -1.0]]:
		var a := Act.new(sk, 1.70, 1200); a.who = "ida"; a.stand(0, Vector2.ZERO, 0.0); var f := a.walk_to(20, Vector2(q[1], -2.8)); f = a.walk_to(f + 10, Vector2(0.0, 0.2), 20.0); var m := _body(a, int(f) + 30, 5); var g := Gaze.new(sk, m.s, 5)
		g.run(m, m.n, [Gaze.look(0, Vector3(0.4 * q[2], 1.5, 3.0), "face"), Gaze.look(70, Vector3(1.4 * q[2], 1.5, -1.2), "face"), Gaze.look(130, Vector3(0.4, 1.5, 3.0), "face")], {"head": true}); var v := _head_on(g, m)
		_in(v[0], 20.0, 65.0, "looking at things while turning about to the %s: the head stands turned against the chest by at most, degrees" % q[0]); _in(v[1], 0.0, 17.0, "... and turns by at most, degrees a frame")
	var a := Act.new(sk, 1.70, 90); a.stand(0, Vector2.ZERO, 0.0); var m := _body(a, 90, 5); var g := Gaze.new(sk, m.s, 5); var was := _chest(m, 80); var hands := [_at(m, 80, "LeftHand"), _at(m, 80, "RightHand")]; g.run(m, m.n, [Gaze.look(0, Vector3(0.0, 1.5, 3.0), "face"), Gaze.look(20, Vector3(3.0, 1.5, 0.4), "face")], {"head": true}); var v := _head_on(g, m)
	_in(v[0], 40.0, 65.0, "somebody 80 degrees to the side: the head turns against the chest by, degrees"); _in(wrapf(_chest(m, 80) - was, -180.0, 180.0), 4.0, 20.0, "... and the chest helps by, degrees"); _in(100.0 * maxf(_at(m, 80, "LeftHand").distance_to(hands[0]), _at(m, 80, "RightHand").distance_to(hands[1])), 0.0, 12.0, "... with arms that go along, cm")
func _head_on(g: Gaze, m: Dictionary) -> Array:
	var most := 0.0; var jerk := 0.0; var last := NAN
	for f in m.n:
		var st := g._state(m, f); var h := g._head(st).z; var c := (st.R[J.Spine2] * sk.rest_world_rot[J.Spine2].transposed()).z; var y := _way(Vector2(h.x, h.z)); most = maxf(most, absf(wrapf(y - _way(Vector2(c.x, c.z)), -180.0, 180.0))); if not is_nan(last): jerk = maxf(jerk, absf(wrapf(y - last, -180.0, 180.0)))
		last = y
	return [most, jerk]

## Who strolls hardly swings his arms, who hurries does; and who hurries goes on legs that come near to straight, and no knee snaps.
func _pace() -> void:
	var arms := {}
	for q: Array in [["strolling", {"step": 0.42, "period": 20.0}, 3.0, [5.0, 19.0], [0.5, 9.5]], ["at the usual pace", {}, 4.2, [19.0, 35.0], [4.0, 15.0]], ["quickly", {"step": 0.80, "period": 9.4}, 5.0, [24.0, 46.0], [6.0, 21.0]], ["in a hurry", {"step": 0.80, "period": 8.5}, 5.0, [24.0, 50.0], [6.0, 23.0]]]:
		var m := _go(1.72, 90.0, [[q[2], 0.0, NAN]], q[1], hash("kim")); var w: Array = m.walks[0]; var l := _lands(m, int(w[0]), int(w[1])); if l.size() < 5: _t(false, "%s: only %d steps" % [q[0], l.size()]); continue
		var swing := []; var against := []; var gives := 0.0; var quick := 0.0; var bent := []
		for k: String in ["Left", "Right"]:
			var v := []; for f in range(l[1][0], l[-3][0]): var d := _at(m, f, k + "Hand") - _at(m, f, k + "Arm"); v.append(rad_to_deg(atan2(d.x, -d.y)))
			swing.append(v.max() - v.min())
		for f in range(l[1][0], l[-3][0]): against.append(wrapf(_chest(m, f) - _hips(m, f), -180.0, 180.0)); for k: String in ["Left", "Right"]: quick = maxf(quick, absf(_knee(m, f + 1, k) - _knee(m, f, k)))
		for i in range(1, l.size() - 3):
			var least := INF; for f in range(l[i][0] + 1, l[i + 1][0]): least = minf(least, _knee(m, f, l[i][1]))
			bent.append(least); for f in range(l[i][0] - 3, l[i][0] + 3): gives = maxf(gives, _knee(m, f + 1, l[i][1]) - _knee(m, f, l[i][1]))
		arms[q[0]] = _mean(swing); _in(_mean(swing), q[3][0], q[3][1], q[0] + ": the arms swing by, degrees"); _in(against.max() - against.min(), q[4][0], q[4][1], q[0] + ": the chest goes against the hips by, degrees")
		_in(bent.max(), 5.0, 24.0, q[0] + ": the knee over the standing foot comes down to, degrees"); _in(gives, 0.0, 13.0, q[0] + ": a knee gives under the weight by at most, degrees a frame"); _in(quick, 0.0, 18.5, q[0] + ": the quickest knee, degrees a frame")
	_in(arms.get("at the usual pace", 0.0) / arms.get("strolling", 1.0), 1.5, 5.0, "the arms of a walk against those of a stroll")

## From place to place without a stop: whoever is sent on as he arrives never closes his feet, and goes round the corner a little slower; so does who is given all the places at once. Who is sent back stops and turns.
func _onward() -> void:
	for q: Array in [["straight on", [Vector2(2.4, 0.0), Vector2(5.0, 0.3)], 0.75], ["round a corner to the left", [Vector2(3.0, 0.0), Vector2(3.0, -2.6)], 0.6], ["round a corner to the right", [Vector2(3.0, 0.0), Vector2(3.2, 2.6)], 0.6]]:
		var a := Act.new(sk, 1.74, 1200); a.who = "cal"; a.stand(0, Vector2.ZERO, 90.0); var f := 12.0; for p: Vector2 in q[1]: f = a.walk_to(f, p)
		var m := _body(a, int(f) + 26, 5); var l := _lands(m, int(a.walks[0][0]), int(a.walks[-1][1])); var least := INF; var top := 0.0; var to: Vector2 = q[1][-1]; _never(q[0], _worst(m)); _there(q[0], m, [to.x, to.y, NAN])
		for i in range(l[2][0], l[-3][0]): var v := (_speed(m, i - 1) + _speed(m, i) + _speed(m, i + 1)) / 3.0; least = minf(least, v); top = maxf(top, v)
		_in(least, q[2], 2.0, q[0] + ": the hips are never slower on the way than, m/s (at most %.2f)" % top)
		var b: Variant = Act.new(sk, 1.74, 1200); b.who = "cal"; b.stand(0, Vector2.ZERO, 90.0); var e: Variant = b.walk_to(12.0, q[1]); _in(absf(float(e) - f) if e is float else 999.0, 0.0, 0.0, q[0] + ": the same as all places at once, frames")
	var c := Act.new(sk, 1.74, 1200); c.who = "cal"; c.stand(0, Vector2.ZERO, 90.0); var g := c.walk_to(c.walk_to(12.0, Vector2(2.6, 0.0)), Vector2(0.2, 0.2)); var o := _body(c, int(g) + 26, 5); _in(c.walks.size(), 2.0, 2.0, "sent back where he came from he stops first: walks"); _never("sent back", _worst(o))

## Whoever has no name in the scene walks as the one whose id it is: from the same place at the same time no two alike.
func _names() -> void:
	var first := {}; var when := {}; var at := []; var ids := ["one", "two", "three", "four", "five", "six"]
	for id: String in ids:
		var m := _go(1.75, 90.0, [[4.2, 0.0, NAN]], {}, hash(id)); var l := _lands(m, int(m.walks[0][0]), int(m.walks[0][1])); first[l[0][1]] = true; when[str(l.map(func(x: Array) -> Array: return x))] = true; at.append(100.0 * _at(m, 70, "Hips").x)
	_t(first.size() == 2, "six people without a name: some set off with the left foot, some with the right"); _in(when.size(), 5.0, 6.0, "... with so many different ways of coming down on their feet"); at.sort(); _in(at[-1] - at[0], 6.0, 60.0, "... and after two and a half seconds they are apart by, cm")
	var a := Act.new(sk, 1.75, 400); a.stand(0, Vector2.ZERO, 90.0); var f := a.walk_to(12, Vector2(4.2, 0.0)); var kept := a.now(f + 15); var told := f; Written.body(sk, a, int(f) + 30, hash("four"), {"life": 0.0}); var now_ := a.now(f + 15); var off := 0.0
	for ch: String in ["foot_l", "foot_r"]: for i in 3: off = maxf(off, 100.0 * absf(kept[ch][i] - now_[ch][i]))
	_in(off, 0.0, 0.1, "... and stand in the end where the scene was told, cm"); _in(a.walks[0][1], 60.0, told, "... no later than it was told, frame")

## In a walk the knee straightens evenly as the foot goes ahead, and gives softly under the weight: as it does in people who were filmed (at most 7.9 and 3.9 degrees a frame on average).
func _knees() -> void:
	var goes := []; var gives := []
	for q: Array in [["pia", 1.75], ["rob", 1.75], ["sue", 1.64], ["tom", 1.84]]:
		var m := _go(q[1], 90.0, [[5.4, 0.0, NAN]], {}, hash(q[0])); var l := _lands(m, int(m.walks[0][0]), int(m.walks[0][1]))
		for i in range(2, l.size() - 3):
			var k: String = l[i][1]; var f: int = l[i][0]; while _at(m, f, k + "Foot").distance_to(_at(m, f - 1, k + "Foot")) > 0.05 or _at(m, f - 1, k + "Foot").distance_to(_at(m, f - 2, k + "Foot")) < 0.05: f -= 1          # the frame of the first touch
			var a := 0.0; var b := 0.0
			for z in range(f - 8, f): a = maxf(a, _knee(m, z, k) - _knee(m, z + 1, k))
			for z in range(f - 1, f + 5): b = maxf(b, _knee(m, z + 1, k) - _knee(m, z, k))
			goes.append(a); gives.append(b)
	_in(_mean(goes), 4.0, 9.5, "%d steps: the quickest frame of a knee that straightens for the landing, degrees" % goes.size()); _in(_mean(gives), 1.0, 8.0, "... and of one that gives under the weight, degrees"); _in(gives.max(), 1.0, 12.0, "... at most, degrees")

## Out of a turn on the spot the steps grow until they are the usual ones: none much shorter than the one before.
func _turning() -> void:
	var worst := INF; var where := ""; var dips := 0.0; var at := ""
	for q: Array in [[1.62, 150.0], [1.70, -150.0], [1.78, 174.0], [1.78, -174.0], [1.85, 120.0], [1.66, -120.0], [1.74, 135.0]]:
		var a := deg_to_rad(q[1]); var m := _go(q[0], 0.0, [[sin(a) * 3.0, cos(a) * 3.0, NAN]], {}, int(q[0] * 100.0 + q[1])); var w: Array = m.walks[0]; var l := _lands(m, int(w[0]), int(w[1])); var each := _long(m, l); var i := 1
		while i < each.size() - 3 and each[i - 1] < 33.0:
			if each[i] / each[i - 1] < worst: worst = each[i] / each[i - 1]; where = "%.2f m, %+.0f: %s" % [q[0], q[1], " ".join(each.map(func(x: float) -> String: return "%.0f" % x))]
			i += 1
		var top := 0.0; var way := Vector2(sin(a), cos(a))          # and the hips, once they go the new way, do not stop again
		for f in range(l[1][0], l[-3][0]): var v := _flat(_at(m, f + 1, "Hips") - _at(m, f - 1, "Hips")).dot(way) * 12.0; top = maxf(top, v); if top > 0.2 and 1.0 - v / top > dips: dips = 1.0 - v / top; at = "%.2f m, %+.0f f%d" % [q[0], q[1], f]
	_in(worst, 0.82, 5.0, "out of a turn no step is much shorter than the one before it (%s)" % where); _in(100.0 * dips, 0.0, 45.0, "... and the hips keep their new way, % of the speed lost (" + at + ")")

## Knees point where the feet point, also where a written move joins a walk.
func _points() -> void:
	var a := Act.new(sk, 1.70, 1200); a.who = "xan"; a.stand(0, Vector2.ZERO, 0.0); a.move(12, 34, Vector2(0.05, 0.0), 50.0); var f := a.walk_to(40, Vector2(3.0, 1.8)); a.move(f + 4, f + 26, Vector2(3.05, 1.85), 0.0, "r"); var m := _body(a, int(f) + 46, hash("xan")); var worst := 0.0; var at := ""
	for i in m.n:
		var l: Array[Quaternion] = []; var nj := sk.names.size(); for j in nj: var o: int = (i * nj + j) * 4; l.append(Quaternion(m.quats[o], m.quats[o + 1], m.quats[o + 2], m.quats[o + 3]).normalized())
		var st := sk.fk(l, m.hips[i])
		for k: String in ["Left", "Right"]:
			var c: int = J[k + "Foot"]; var axis := (st.P[c] - st.P[J[k + "UpLeg"]]).normalized(); var knee := st.P[J[k + "Leg"]] - st.P[J[k + "UpLeg"]]; knee -= axis * knee.dot(axis); var foot := (st.R[c] * sk.rest_world_rot[c].transposed()).x.cross(Vector3.UP); foot -= axis * foot.dot(axis); var by := absf(rad_to_deg(knee.signed_angle_to(foot, axis)))
			if _knee(m, i, k) > 12.0 and by > worst: worst = by; at = "%s f%d" % [k, i]
	_in(worst, 0.0, 24.0, "a move before and after a walk: a knee points away from its foot by at most, degrees (%s)" % at)

# ---------------------------------------------------------------- what a second look at it found

func _named(tall: float, who: String, yaw: float, goes: Callable) -> Dictionary: var a := Act.new(sk, tall, 1200); a.who = who; a.stand(0, Vector2.ZERO, yaw); var f: float = goes.call(a); return _body(a, int(f) + 26, 5)
func _numbers(v: Array) -> String: return " ".join(v.map(func(x: float) -> String: return "%.0f" % x))
## Every step of walk i, from its list of footfalls: [the knee as it takes the weight, the knee of the rear leg as the foot lands, how low the hips ride till the next landing (cm under standing), where the hips are between the two feet as it lands].
func _steps(m: Dictionary, i := 0) -> Array:
	var S: Array = m.walks[i][2].steps; var out := []
	for q in range(1, S.size() - 1):
		var k: String = "Left" if S[q].k == "l" else "Right"; var o: String = "Right" if k == "Left" else "Left"; var a := ceili(S[q].on); var b := ceili(S[q + 1].on); var knee := 0.0; var low := 0.0
		for f in range(a, a + maxi(3, int(0.6 * (b - a)))): knee = maxf(knee, _knee(m, f, k))
		for f in range(a, b + 1): low = maxf(low, 100.0 * (_at(m, 2, "Hips").y - _at(m, f, "Hips").y))
		var R := _flat(_at(m, a, o + "Foot")); var d := _flat(_at(m, a, k + "Foot")) - R; out.append([knee, _knee(m, a, o), low, (_flat(_at(m, a, "Hips")) - R).dot(d) / maxf(0.01, d.length_squared())])
	return out

## Who hurries does so on legs that come near to straight, one as the other, also round a corner; the hips do not sink, and as the last steps land they have left the rear foot well behind.
func _quick() -> void:
	for q: Array in [["round a corner", "ivy", 1.62, [Vector2(3.4, 0.0), Vector2(3.4, -3.4)]], ["round a corner to the left", "abe", 1.76, [Vector2(3.0, 0.0), Vector2(3.2, 2.8)]], ["round a corner that lies within a step", "kim", 1.70, [Vector2(3.0, 0.0), Vector2(3.0, -3.0)]], ["straight on", "leo", 1.80, [Vector2(5.0, 0.0)]], ["a short way", "ida", 1.66, [Vector2(2.6, 0.4)]]]:
		var m := _named(q[2], q[1], 90.0, func(a: Act) -> float: return a.walk_to(12, q[3], NAN, 0.9, {"step": 0.80, "period": 7.7})); var s := _steps(m); var name := "in a hurry, " + str(q[0]); var loads := s.map(func(x: Array) -> float: return x[0]); var uneven := 0.0
		for i in range(1, loads.size()): uneven = maxf(uneven, absf(loads[i] - loads[i - 1]))
		_in(loads.max(), 5.0, 28.0, name + ": the knee that takes the weight gives to, degrees (%s)" % _numbers(loads)); _in(uneven, 0.0, 12.0, "... and no two steps differ in it by more than, degrees"); _in(s.map(func(x: Array) -> float: return x[2]).max(), 0.0, 8.5, "... the hips sink by, cm")
		_in(s[-1][1], 5.0, 42.0, "... the rear knee at the last step before the feet close, degrees"); _in(minf(s[-1][3], s[-2][3]), 0.35, 0.75, "... and the hips are between the feet then, 0 the rear one, 1 the front one")

## Who comes to face elsewhere walks there with his own steps; only the last ones, in which he turns, are short. Round to the left it takes as many as round to the right.
func _arrive() -> void:
	var many := {}
	for q: Array in [["bent in", "uli", 1.77, 90.0, Vector2(3.0, 0.75), -30.0], ["facing as before", "ida", 1.66, 0.0, Vector2(2.4, 0.0), 0.0], ["with his back to it, left", "gwen", 1.70, 0.0, Vector2(0.3, 2.9), 135.0], ["with his back to it, right", "gwen", 1.70, 0.0, Vector2(-0.3, 2.9), -135.0], ["to the side, left", "finn", 1.81, 0.0, Vector2(0.2, 3.1), 90.0], ["to the side, right", "finn", 1.81, 0.0, Vector2(-0.2, 3.1), -90.0]]:
		var m := _named(q[2], q[1], q[3], func(a: Act) -> float: return a.walk_to(12, q[4], q[5])); var pl: Dictionary = m.walks[0][2]; var S: Array = pl.steps; var way := _way(q[4]); var free := []
		for i in range(2, S.size() - 2): if absf(wrapf(S[i].body - way, -180.0, 180.0)) < 25.0 and absf(wrapf(S[i - 1].body - way, -180.0, 180.0)) < 25.0: free.append(100.0 * S[i].at.distance_to(S[i - 1].at) / float(pl.U))
		free.sort(); var name := "to a place, " + str(q[0]); _in(free[free.size() / 2] if free.size() else 0.0, 82.0, 115.0, name + ": the steps on the way, % of his own"); _in(S.size(), 4.0, 9.0, "... steps"); many[q[0]] = S.size()
	for x: String in ["with his back to it", "to the side"]: _in(absf(many[x + ", left"] - many[x + ", right"]), 0.0, 1.0, "to a place, %s: more steps round one way than round the other" % x)

## Some steps back or aside are few and not tiny, on either side.
func _beside() -> void:
	for q: Array in [["1.4 m back", "wyn", 1.81, 180.0, 1.4, 3.1], ["1.5 m back", "ada", 1.70, 180.0, 1.5, 3.2], ["1.1 m to the left", "g11", 1.70, 90.0, 1.1, 3.1], ["1.1 m to the right", "g11", 1.70, -90.0, 1.1, 3.1], ["1.1 m back and to the left", "g11", 1.70, 135.0, 1.1, 2.7], ["1.1 m back and to the right", "g11", 1.70, -120.0, 1.1, 2.8], ["0.8 m to the left", "g8", 1.70, 90.0, 0.8, 2.5]]:
		var a := deg_to_rad(q[3]); var m := _named(q[2], q[1], 0.0, func(b: Act) -> float: return b.walk_to(12, Vector2(sin(a), cos(a)) * float(q[4]), 0.0)); var pl: Dictionary = m.walks[0][2]; var t := _turned(m, m.walks[0])
		_in((pl.last - 12.0) / 24.0, 0.8, q[5], q[0] + ", facing as before: seconds"); _in(maxf(-t[0], t[1]), 0.0, 90.0, "... turned away by, degrees"); _in(pl.steps.size(), 2.0, 6.0, "... steps")
	for q: Array in [["0.5 m ahead", "g5", 0.0, 0.5, 2.0], ["0.3 m back", "g3", 180.0, 0.3, 2.0], ["0.5 m to the left", "g5", 90.0, 0.5, 2.0], ["0.5 m to the right", "g5", -90.0, 0.5, 2.0]]:          # and nobody takes more steps for less of a way
		var a := deg_to_rad(q[2]); var m := _named(1.70, q[1], 0.0, func(b: Act) -> float: return b.walk_to(12, Vector2(sin(a), cos(a)) * float(q[3]), 0.0)); var t := _turned(m, m.walks[0])
		_in(m.walks[0][2].steps.size(), 2.0, q[4], q[0] + ", facing as before: steps"); _in(maxf(-t[0], t[1]), 0.0, 25.0, "... turned away by, degrees")
	for d: float in [90.0, -90.0, 180.0]: var m := _named(1.70, "sam", 0.0, func(a: Act) -> float: return a.walk_to(12, Vector2.ZERO, d)); var pl: Dictionary = m.walks[0][2]; _in((pl.last - 12.0) / 24.0, 0.8, 1.9 if absf(d) < 100.0 else 2.8, "%.0f degrees on the spot: seconds" % d)

## Who is told on the way to go on quicker, or slower, does so from there on, over two or three steps; what he has walked by then stays as it was.
func _paces() -> void:
	for q: Array in [["quicker", {"step": 0.5, "period": 16.0}, {"step": 0.78, "period": 10.0}], ["slower", {}, {"step": 0.45, "period": 18.0}]]:
		var one := _named(1.74, "pam", 90.0, func(a: Act) -> float: return a.walk_to(12, Vector2(3.0, 0.0), NAN, 0.9, q[1])); var m := _named(1.74, "pam", 90.0, func(a: Act) -> float: return a.walk_to(a.walk_to(12, Vector2(3.0, 0.0), NAN, 0.9, q[1]), Vector2(6.5, 0.0), NAN, 0.9, q[2]))
		var A: Array = one.walks[0][2].steps; var B: Array = m.walks[0][2].steps; var off := 0.0; var late := 0.0; var s: float = m.s; var at := 0; var beats := []; var most := 0.0
		for i in A.size() - 3: off = maxf(off, 100.0 * s * A[i].at.distance_to(B[i].at)); late = maxf(late, absf(A[i].on - B[i].on))
		for i in range(1, B.size() - 2): beats.append(B[i].on - B[i - 1].on)
		for i in range(1, beats.size()): most = maxf(most, absf(beats[i] - beats[i - 1]))
		while at < B.size() - 1 and B[at].at.x * s < 3.0: at += 1
		_in(m.walks.size(), 1.0, 1.0, "on his way told to go on %s: one walk" % q[0]); _in(off, 0.0, 10.0, "... the steps before that are where they were, cm"); _in(late, 0.0, 2.5, "... and when they were, frames")
		_in(most, 0.5, 4.5, "... from one step to the next the beat changes by at most, frames (%s)" % " ".join(beats.map(func(x: float) -> String: return "%.1f" % x))); _in(absf(beats[1] - beats[-2]), 3.0, 9.0, "... and by all of it, frames"); var lens := []; for i in range(1, B.size()): lens.append(100.0 * s * B[i].at.distance_to(B[i - 1].at))
		var then: Array = lens.slice(at + 1, lens.size() - 3); var asked := 100.0 * float(q[2].step); _in(then.max() if q[0] == "quicker" else then.min(), 0.86 * asked, 1.14 * asked, "... and his steps come to the length that was asked for then, cm (%s)" % _numbers(lens))

## The head goes ahead of a turn also when it was looking somewhere before, and never further round than a neck goes; and who turns begins with the head, at once.
func _leads() -> void:
	var m := _named(1.70, "val", 0.0, func(a: Act) -> float: a.look(4, 12, Vector3(0.0, 1.5, 3.0)); var f := a.walk_to(20, Vector2(-1.45, -2.5)); a.look(f - 26, f - 14, Vector3(0.0, 1.5, 3.0)); a.look(f - 6, f + 8, Vector3(-3.0, 1.4, -5.0)); return f)
	var g := Gaze.new(sk, m.s, 5); var v := _head_on(g, m); _in(v[0], 30.0, 64.0, "looking back over his shoulder on the way: the head against the chest at most, degrees"); _in(_ahead(g, m, 20, 60)[0], 10.0, 45.0, "looking ahead, then turning about: the head goes ahead of the hips by, degrees")
	m = _named(1.70, "sam", 0.0, func(a: Act) -> float: return a.walk_to(12, Vector2.ZERO, 90.0)); var w := _ahead(Gaze.new(sk, m.s, 5), m, 12, 44); _in(w[0], 10.0, 45.0, "turning on the spot: the head goes ahead of the hips by, degrees"); _in(w[1], 1.0, 7.0, "... and is seen to turn after, frames")
func _ahead(g: Gaze, m: Dictionary, a: int, b: int) -> Array:
	var most := 0.0; var first := INF; var y0 := 0.0; var h0 := _hips(m, a); var way := signf(wrapf(_hips(m, b) - h0, -180.0, 180.0))
	for f in range(a, b):
		var h := g._head(g._state(m, f)).z; var y := _way(Vector2(h.x, h.z)); if f == a: y0 = y
		most = maxf(most, (wrapf(y - y0, -180.0, 180.0) - wrapf(_hips(m, f) - h0, -180.0, 180.0)) * way); if first == INF and wrapf(y - y0, -180.0, 180.0) * way > 3.0: first = f - a
	return [most, first]

## Twelve people of one height, sent off at the same time side by side: hardly two of them go in step.
func _apart() -> void:
	var feet := []; var off := []; var pairs := 0
	for n: String in ["ada", "ben", "cleo", "dov", "ema", "flip", "gwen", "hugo", "ines", "jack", "kaya", "lars"]:
		var a := Act.new(sk, 1.70, 400); a.who = n; a.stand(0, Vector2.ZERO, 0.0); a.walk_to(12, Vector2(0.0, 5.0)); var pl: Dictionary = a.walks[0][2]; off.append(pl.steps[0].off); var v := []
		for f in range(20, 80): v.append([a.now(f).foot_l[2], a.now(f).foot_r[2]])
		feet.append(v)
	for i in feet.size():
		for j in i:
			var most := 0.0; for f in feet[i].size(): most = maxf(most, 94.0 * maxf(absf(feet[i][f][0] - feet[j][f][0]), absf(feet[i][f][1] - feet[j][f][1])))
			if most < 15.0: pairs += 1
	_in(pairs, 0.0, 4.0, "twelve people side by side: pairs whose feet are never more than 15 cm apart"); _in(off.max() - off.min(), 2.5, 9.0, "... the first foot leaves the floor within, frames")

## In steps back and aside arms and chest still answer the weight that goes from foot to foot.
func _answers() -> void:
	for q: Array in [["back", Vector2(0.0, -1.3), 4.0, 1.5], ["aside", Vector2(0.62, 0.0), 1.5, 0.4]]:
		var m := _named(1.74, "kim", 0.0, func(a: Act) -> float: return a.walk_to(12, q[1], 0.0)); var pl: Dictionary = m.walks[0][2]; var a := int(pl.steps[0].on); var b := int(pl.steps[-2].on); var swing := 0.0; var chest := []
		for k: String in ["Left", "Right"]:
			var v := []; for f in range(a, b + 1): var d := _at(m, f, k + "Hand") - _at(m, f, k + "Arm"); v.append(rad_to_deg(atan2(d.z, -d.y)))
			swing = maxf(swing, v.max() - v.min())
		for f in range(a, b + 1): chest.append(wrapf(_chest(m, f) - _hips(m, f), -180.0, 180.0))
		_in(swing, q[2], 26.0, "steps %s: an arm swings by, degrees" % q[0]); _in(chest.max() - chest.min(), q[3], 14.0, "... the chest goes against the hips by, degrees")

## Also in people who breathe and shift their weight, before, in and after a walk or a written move, a knee points where its foot does.
func _over() -> void:
	for q: Array in [["with moves about it", 1.70, "xan", func(a: Act) -> float: a.move(12, 34, Vector2(0.05, 0.0), 50.0); var f := a.walk_to(40, Vector2(3.0, 1.8)); a.move(f + 4, f + 26, Vector2(3.05, 1.85), 0.0, "r"); return f + 20.0], ["tall", 2.02, "jon", func(a: Act) -> float: return a.walk_to(12, Vector2(0.4, 3.6), 40.0)], ["facing about", 1.70, "g16", func(a: Act) -> float: return a.walk_to(12, Vector2(0.0, 1.8), 175.0)]]:
		var a := Act.new(sk, q[1], 1200); a.who = q[2]; a.stand(0, Vector2.ZERO, 0.0); var f: float = (q[3] as Callable).call(a); var n := int(f) + 40; var m := Written.body(sk, a, n, hash(q[2]), {}); m.n = n; m.s = a.s; var worst := 0.0; var at := ""; var nj := sk.names.size()
		for i in n:
			var l: Array[Quaternion] = []; for j in nj: var o: int = (i * nj + j) * 4; l.append(Quaternion(m.quats[o], m.quats[o + 1], m.quats[o + 2], m.quats[o + 3]).normalized())
			var st := sk.fk(l, m.hips[i])
			for k: String in ["Left", "Right"]:
				var c: int = J[k + "Foot"]; var axis := (st.P[c] - st.P[J[k + "UpLeg"]]).normalized(); var knee := st.P[J[k + "Leg"]] - st.P[J[k + "UpLeg"]]; knee -= axis * knee.dot(axis); var foot := (st.R[c] * sk.rest_world_rot[c].transposed()).x.cross(Vector3.UP); foot -= axis * foot.dot(axis); var by := absf(rad_to_deg(knee.signed_angle_to(foot, axis)))
				if _knee(m, i, k) > 8.0 and by > worst: worst = by; at = "%s f%d" % [k, i]
		_in(worst, 0.0, 21.0, "somebody who lives, %s: a knee points away from its foot by at most, degrees (%s)" % [q[0], at])

# ---------------------------------------------------------------- what a third look at it found

## The sharpest gain or loss of something from one frame to the next, and where.
func _sharpest(v: Array, a: int, b: int) -> Array:
	var most := 0.0; var at := a
	for f in range(maxi(1, a), mini(v.size() - 1, b)):
		var by := absf(v[f + 1] - 2.0 * v[f] + v[f - 1]); if by > most: most = by; at = f
	return [most, at]
func _heads(g: Gaze, m: Dictionary) -> Array:          # where the head points, deg, all the way round
	var y := []
	for f in m.n: var h := g._head(g._state(m, f)).z; var b := _way(Vector2(h.x, h.z)); y.append(b if y.is_empty() else y[-1] + wrapf(b - y[-1], -180.0, 180.0))
	return y

## Nobody's head begins or stops to turn in one frame: not where a walk opens with a turn after he has stood, not where he is sent on as he arrives, nor where a written move comes after it. It goes ahead of the body all the same.
func _sudden() -> void:
	for q: Array in [["sent behind him after a while", "noa", 28, func(a: Act) -> float: return a.walk_to(28, Vector2(-1.3, -2.3))], ["sent back as he has just arrived", "udo", 0, func(a: Act) -> float: return a.walk_to(a.walk_to(12, Vector2(0.4, 2.4)) + 1.0, Vector2(0.9, 0.1))], ["a written move after a walk", "xan", 0, func(a: Act) -> float: a.move(12, 34, Vector2(0.05, 0.0), 50.0); var f := a.walk_to(40, Vector2(3.0, 1.8)); a.move(f + 4, f + 26, Vector2(3.05, 1.85), 0.0, "r"); return f + 20.0]]:
		var m := _named(1.72, q[1], 0.0, q[3]); var g := Gaze.new(sk, m.s, 5); var w := _sharpest(_heads(g, m), 1, m.n); _in(w[0], 0.1, 3.0, "%s: the turning of the head changes from one frame to the next by at most, degrees (f%d)" % [q[0], w[1]])
		if q[2]: _in(_ahead(g, m, q[2], q[2] + 40)[0], 10.0, 45.0, "... and it goes ahead of the hips by, degrees")
	for q: Array in [["a quarter turn, at once", 1.70, 8, Vector2.ZERO, -90.0], ["round behind him, at once", 1.80, 8, Vector2(-2.3, -1.4), NAN], ["aside, facing as before, at once", 1.70, 8, Vector2(-0.8, 0.0), 0.0], ["back and aside, facing as before", 1.70, 8, Vector2(0.6, -0.6), 0.0]]:          # and it turns there in one go: not a little back on the way, nor out and back while the body still turns
		var m := _named(q[1], "g8", 0.0, func(a: Act) -> float: return a.walk_to(q[2], q[3], q[4])); var y := _heads(Gaze.new(sk, m.s, 5), m); var back := 0.0; var at := 0; var i := 0
		for f in range(1, m.n - 1):
			if (y[f] - y[f - 1]) * (y[f + 1] - y[f]) >= 0.0: continue
			if i > 0 and f - i < 8:          # two turnings about within eight frames, with more on either side
				var by := absf(y[f] - y[i]); if minf(absf(y[i] - y[maxi(0, i - 6)]), absf(y[mini(m.n - 1, f + 6)] - y[f])) > 1.5 * by and by > back: back = by; at = f
			i = f
		_in(back, 0.0, 0.6, "%s: the head goes back on its way by, degrees (f%d)" % [q[0], at])

## Also in a sharp corner, facing about and in a hurry the steps come evenly: none much shorter in time than the two beside it, and every foot has its time in the air.
func _even() -> void:
	for q: Array in [["round a sharp corner", "moe", 1.79, [Vector2(2.6, 0.0), Vector2(1.8, -2.3)], NAN, {}], ["facing about as he arrives", "hans", 1.80, [Vector2(3.1, 0.2)], 255.0, {}], ["in a hurry round a corner", "kim", 1.76, [Vector2(3.4, 0.0), Vector2(3.4, -3.2)], NAN, {"period": 8.5, "step": 0.85}], ["in a hurry, facing about", "leo", 1.70, [Vector2(3.6, 0.0)], -90.0, {"period": 9.0, "step": 0.80}]]:
		var m := _named(q[2], q[1], 90.0, func(a: Act) -> float: return a.walk_to(14, q[3], q[4], 0.9, q[5])); var S: Array = m.walks[0][2].steps; var T := []; var least := INF; var air := INF; _never(q[0], _worst(m))
		for i in range(1, S.size()): T.append(S[i].on - S[i - 1].on)
		for i in range(1, T.size() - 1): least = minf(least, T[i] / ((T[i - 1] + T[i + 1]) * 0.5))
		for x: Dictionary in S: air = minf(air, (x.on - x.off) / float(x.beat))
		_in(least, 0.80, 1.2, "%s: the shortest step against the ones beside it, in time (%s)" % [q[0], " ".join(T.map(func(x: float) -> String: return "%.1f" % x))]); _in(air, 0.5, 0.95, "... the foot that is shortest in the air, of the time of a step")

## In the first frame of a walk nothing jumps: neither the foot that goes first, nor the hips of somebody whose weight is on one leg.
func _begins() -> void:
	for q: Array in [["to the side ahead", "jil", 1.72, Vector2(-1.2, 1.2), 0.0], ["behind him, to the left", "lou", 1.80, Vector2(0.4, -2.4), 0.0], ["behind him, to the right", "lou", 1.80, Vector2(-0.4, -2.4), 0.0], ["on one leg", "oto", 1.73, Vector2(-1.1, 1.9), -0.045], ["on the other leg", "vic", 1.77, Vector2(-1.4, -2.6), 0.035]]:
		var m := _named(q[2], q[1], 0.0, func(a: Act) -> float:
			if q[4] != 0.0: a.shift(4, 14, q[4], 45.0 * float(q[4]))
			return a.walk_to(15 if q[4] != 0.0 else 16, q[3])); var goes := []; var turns := []; var hips := []; var ankle := 0.0; var yaw := 0.0
		for k: String in ["Left", "Right"]:
			goes = []; turns = []; for f in 30: goes.append(100.0 * _at(m, f, k + "Foot").distance_to(_at(m, maxi(0, f - 1), k + "Foot"))); turns.append(wrapf(_foot(m, f, k) - _foot(m, 0, k), -180.0, 180.0))
			for f in range(15, 19): ankle = maxf(ankle, goes[f] - goes[f - 1])
			yaw = maxf(yaw, _sharpest(turns, 14, 18)[0])
		for f in 30: hips.append(100.0 * _flat(_at(m, f, "Hips") - _at(m, maxi(0, f - 1), "Hips")).length())
		var push := 0.0; for f in range(14, 24): push = maxf(push, absf(hips[f] - hips[f - 1]))
		_in(ankle, 0.0, 0.6, "setting off %s: a foot is quicker by at most in one frame, cm" % q[0]); _in(yaw, 0.0, 2.2, "... and its turning, degrees"); _in(push, 0.0, 0.8, "... and the hips, cm")

## Who comes out of a quick walk makes his steps shorter as he loses his speed: his hips do not sink between long ones.
func _slows() -> void:
	for q: Array in [["quickly, then slowly", "cat", 1.66, 0.74, 9.8, [Vector2(3.2, 0.0), Vector2(5.4, 0.0)], {"period": 17.0, "step": 0.46}, 6.3], ["quickly, then he stops", "ben", 1.80, 0.80, 9.5, [Vector2(5.2, 0.0)], {}, 6.3], ["at the usual pace, then he stops", "ann", 1.70, 0.0, 0.0, [Vector2(4.4, 0.0)], {}, 6.3]]:
		var gen := {} if q[3] == 0.0 else {"step": q[3], "period": q[4]}
		var m := _named(q[2], q[1], 90.0, func(a: Act) -> float: var f := a.walk_to(14, q[5][0], NAN, 0.9, gen); return f if q[5].size() < 2 else a.walk_to(f, q[5][1], NAN, 0.9, q[6])); var S: Array = m.walks[0][2].steps; var rides := []
		for i in range(1, S.size() - 1):
			var y := []; for f in range(ceili(S[i].on), ceili(S[i + 1].on) + 1): y.append(100.0 * _at(m, f, "Hips").y)
			rides.append(y.max() - y.min())
		_in(rides.max(), 1.0, q[7], "%s: the hips ride up and down in a step by at most, cm (%s)" % [q[0], " ".join(rides.map(func(x: float) -> String: return "%.1f" % x))]); _in(_steps(m).map(func(x: Array) -> float: return x[2]).max(), 1.0, 8.4, "... and sink under where he stood by, cm")

## One step aside is one step: the foot of that side opens, the other one closes. The trunk stays over the leg that pushes and comes after, and the arms go out a little.
func _aside() -> void:
	for q: Array in [["to the left", "bea", 1.66, 0.55, 1.0], ["to the right", "pat", 1.78, -0.5, -1.0]]:
		var m := _named(q[2], q[1], 0.0, func(a: Act) -> float: return a.walk_to(14, Vector2(q[3], 0.0), 0.0)); var S: Array = m.walks[0][2].steps; var name := "half a metre %s" % q[0]; _never(name, _worst(m)); _there(name, m, [q[3], 0.0, 0.0]); var low := 0.0; for f in range(14, m.n - 2): low = maxf(low, 100.0 * (_at(m, 2, "Hips").y - _at(m, f, "Hips").y))
		_in(low, 0.0, 5.5, name + ": the hips sink by, cm")
		_in(S.size(), 2.0, 2.0, name + ": steps"); _t(S[0].k == ("l" if q[4] > 0.0 else "r"), "... the foot of that side goes first"); var lean := []; var out := {"Left": [], "Right": []}; var rest: Basis = (sk.rest_world_rot[J.Spine2] as Basis).transposed(); var g := Gaze.new(sk, m.s, 5)
		for f in range(12, int(S[-1].on) + 8):
			var up := (g._state(m, f).R[J.Spine2] * rest).y; lean.append(rad_to_deg(atan2(up.x, up.y)) * q[4])
			for k: String in ["Left", "Right"]: var d := _at(m, f, k + "Hand") - _at(m, f, k + "Arm"); out[k].append(rad_to_deg(atan2(absf(d.x), -d.y)))
		var i := lean.find(lean.min()); _in(-lean.min(), 0.8, 5.0, name + ": the trunk stays behind over the leg that pushes by, degrees"); _in(lean.slice(i).max(), 0.8, 6.0, "... and comes after as he stops by, degrees")
		_in(minf(out.Left.max() - out.Left.min(), out.Right.max() - out.Right.min()), 4.0, 14.0, "... the arms go out by, degrees")

## The rear foot rolls off and is in the air: it does not snatch.
func _leaves() -> void:
	for q: Array in [["at the usual pace", {}, 6.0], ["quickly", {"period": 9.5, "step": 0.80}, 8.4]]:
		var most := 0.0; var at := ""
		for z: Array in [["ben", 1.80], ["pia", 1.66]]:
			var m := _named(z[1], z[0], 90.0, func(a: Act) -> float: return a.walk_to(12, Vector2(4.6, 0.0), NAN, 0.9, q[1]))
			for x: Dictionary in m.walks[0][2].steps.slice(1):
				var k: String = "Left" if x.k == "l" else "Right"; var go := func(f: int) -> float: return 100.0 * _at(m, f, k + "Foot").distance_to(_at(m, f - 1, k + "Foot"))
				for f in range(int(x.off) - 2, int(x.off) + 4): var by: float = go.call(f + 1) - go.call(f); if by > most: most = by; at = "%s %s f%d" % [z[0], k, f]
		_in(most, 1.0, q[2], "%s: a foot that leaves the floor is quicker from one frame to the next by at most, cm (%s)" % [q[0], at])

## A quarter turn on the spot takes three steps, and the arms come a little after the trunk.
func _spot() -> void:
	for q: Array in [["to the left", 90.0, 1.70, "sam"], ["to the right", -90.0, 1.80, "ute"]]:
		var m := _named(q[2], q[3], 0.0, func(a: Act) -> float: return a.walk_to(14, Vector2.ZERO, q[1])); var S: Array = m.walks[0][2].steps; var late := 0.0; var name := "a quarter turn %s" % q[0]; _never(name, _worst(m)); _in(S.size(), 2.0, 3.0, name + ": steps")
		var by := func(f: int) -> float:          # the arms against the chest, round the way he turns: + behind
			var y := deg_to_rad(_chest(m, f)); var on := Vector3(sin(y), 0.0, cos(y)); var v := []
			for k: String in ["Left", "Right"]: var d := _at(m, f, k + "Hand") - _at(m, f, k + "Arm"); v.append(rad_to_deg(atan2(d.dot(on), -d.y)))
			return (v[0] - v[1]) * 0.5 * signf(q[1])
		var still: float = by.call(12); for f in range(14, int(S[-1].on)): late = maxf(late, by.call(f) - still)
		_in(late, 2.0, 12.0, name + ": the arms are behind the trunk by, degrees")
