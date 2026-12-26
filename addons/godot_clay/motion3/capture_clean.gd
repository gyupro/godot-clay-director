extends RefCounted
## What a capture of filmed people needs before a body can perform it, for any footage: hands given to the wrong person, guesses behind somebody nearer, readings that jump, the bounce of a walk, where the feet
## stand, eyes and lips. It changes the capture in place.   AGPL-3.0-or-later
##
##   var c := Clean.new(cap); c.seated = {"anna": 0.45}; c.tall = {"anna": 1.62}; c.clean(); c.move(); c.faces()
##
## cap: {people: {who: {eyes, hips, joints, joint_conf, px, head, face, ...}}, camera: [{pos, aim, mm, roll}], shots: [{name, f0, f1}]}, one entry a frame (docs/acting.md writes it).

const Perform := preload("res://addons/godot_clay/motion3/perform.gd")
const Steps := preload("res://addons/godot_clay/motion3/steps.gd")
const Filmed := preload("res://addons/godot_clay/motion3/filmed.gd")
var cap: Dictionary; var fps := 24.0
var seated := {}          # who is said to have a seat, and how high it is (m): their hands stay in the lap, their feet do not walk. Whether they sit is read in each shot (filmed.gd, sits), also of those who are not in here
var tall := {}            # who -> height (m), where it is known
var hidden := {}          # who -> joint -> frames in which somebody stands before it
var raw := {}             # the reader's own points, for the bounce
var wide_eyed := []       # who really has wide open eyes when seen from the side

func _init(p_cap: Dictionary) -> void: cap = p_cap; fps = float(cap.get("fps", 24.0))
func clean() -> void: _whose(); _borrowed(); _behind(); _sane(); _darts()
func move(given: Array = []) -> void: _bounce(); _steps(given)
func faces() -> void: _sides(); _lips()

## Whether somebody sits in a shot; asked once and kept: later repairs move hips and knees.
var _sat := {}
func _sits(id: String, s: Dictionary) -> bool:
	var key := "%s:%d" % [id, int(s.f0)]
	if not _sat.has(key):
		if not tall.has(id): tall[id] = Filmed.height_of(cap.people[id], cap.shots)
		var told: Variant = seated.get(id); _sat[key] = Filmed.sits(cap.people[id], int(s.f0), int(s.f1), float(tall[id]), null if told == null else (0.45 if told is bool else float(told)))
	return _sat[key]
func _sits_at(id: String, f: int) -> bool: return cap.shots.any(func(s: Dictionary) -> bool: return f >= int(s.f0) and f < int(s.f1) and _sits(id, s))

## Somebody whose hips go further than half a metre in the shot walks.
func _walks(id: String, f0: int, f1: int) -> bool:
	var h: Array = (cap.people[id].get("hips", []) as Array).slice(f0, f1).filter(func(v: Variant) -> bool: return v != null)
	return h.size() > 1 and Vector2(h[-1][0] - h[0][0], h[-1][2] - h[0][2]).length() > 0.5
## ... and in a short piece whoever goes that fast that it would be more in a second: a cut out of the middle of a walk is a walk.
const PIECE := 0.25          # m
func _goes(id: String, f0: int, f1: int) -> bool:
	if _walks(id, f0, f1): return true
	var h: Array = cap.people[id].get("hips", []); var on := range(f0, mini(f1, h.size())).filter(func(f: int) -> bool: return h[f] != null); if on.size() < 3: return false
	var far := Vector2(h[on[-1]][0] - h[on[0]][0], h[on[-1]][2] - h[on[0]][2]).length(); return f1 - f0 < fps and far > PIECE and far * fps / (on[-1] - on[0]) > Steps.BRISK

## Whose hand is it?  Where two people's wrists were read at one place of the picture, the reader has given one of them the other's hand: the one who shows that hand hardly anywhere else in the shot and is less
## sure of it. Those frames and the few about them, where the reading slides over, count as not seen.
func _whose() -> void:
	var all := []
	for id: String in cap.people: for k: String in ["l", "r"]: if cap.people[id].get("px", {}).get(k + "_wrist") != null: all.append([id, k])
	var sure := func(x: Array, f: int) -> float: var c: Variant = cap.people[x[0]].joint_conf[x[1] + "_wrist"][f]; return c if c != null else 0.0
	var spot := func(id: String, n: String, f: int) -> Variant: var v: Variant = cap.people[id].px[n][f]; return Vector2(v[0], v[1]) if v != null else null
	var tall := func(id: String, f: int) -> float: var a: Variant = spot.call(id, "neck", f); var b: Variant = spot.call(id, "head", f); return (a as Vector2).distance_to(b) if a != null and b != null else 40.0
	for s: Dictionary in cap.shots:
		for i in all.size():
			for j in range(i + 1, all.size()):
				var a: Array = all[i]; var b: Array = all[j]; var hit := []; var own := [0, 0]; var sum := [0.0, 0.0]
				if a[0] == b[0]: continue
				for f in range(int(s.f0), int(s.f1)):
					var p: Variant = spot.call(a[0], a[1] + "_wrist", f); var q: Variant = spot.call(b[0], b[1] + "_wrist", f); var ca: float = sure.call(a, f); var cb: float = sure.call(b, f)
					if p != null and q != null and minf(ca, cb) > 0.15 and (p as Vector2).distance_to(q) < 0.35 * maxf(tall.call(a[0], f), tall.call(b[0], f)): hit.append(f); sum[0] += ca; sum[1] += cb
					else: own[0] += int(ca > 0.3); own[1] += int(cb > 0.3)
				if hit.size() < 3: continue
				var lose := 0 if own[0] < own[1] else 1
				if own[lose] * 3 > own[1 - lose] or sum[lose] > sum[1 - lose]: continue          # both show that hand: they hold hands
				var x: Array = [a, b][lose]; var p: Dictionary = cap.people[x[0]]; var none := {}
				for f: int in hit: for g in range(maxi(int(s.f0), f - 3), mini(int(s.f1), f + 4)): none[g] = true
				for g: int in none:
					p.joints[x[1] + "_wrist"][g] = null; p.joint_conf[x[1] + "_wrist"][g] = 0.0; p.px[x[1] + "_wrist"][g] = null
					for key: String in ["_fingers", "_fingers_px"]: if p.has(x[1] + key): p[x[1] + key][g] = null
				print("[perform] shot %s f%d-%d: %s's %s hand was read on %s, %d frames left out" % [s.name, hit[0], hit[-1], x[0], {"l": "left", "r": "right"}[x[1]], [b, a][lose][0], none.size()])

## The hand of somebody nearer that has just been lost sight of is still there, and the reader gives it to whoever stands behind: a wrist that is never read surely in the shot, and turns up, faintly, where that hand was going, is not theirs either. It is
## given back: the one nearer keeps the hand where the picture shows it, as far from the lens as it was last read.
## (Without it somebody who stood behind a raised arm got that arm as their own: it swung up behind their back.)
const FAINTLY := 0.45        # how sure the reader is of such a wrist at most
const LOSES := 12            # frames in which the hand may have gone on
func _borrowed() -> void:
	for s: Dictionary in cap.shots:
		var f0 := int(s.f0); var f1 := int(s.f1)
		for id: String in cap.people:
			var p: Dictionary = cap.people[id]
			for k: String in ["l", "r"]:
				var w := k + "_wrist"; if not p.has("px") or p.px.get(w) == null: continue
				var conf: Array = p.joint_conf[w]; var on := range(f0, f1).filter(func(f: int) -> bool: return p.px[w][f] != null and p.joints[w][f] != null)
				if on.is_empty() or on.any(func(f: int) -> bool: return conf[f] != null and float(conf[f]) > FAINTLY): continue
				for who: String in cap.people:
					if who == id or not cap.people[who].has("px"): continue
					var o: Dictionary = cap.people[who]; var gone := []
					for q: String in ["l_wrist", "r_wrist"]:
						if o.px.get(q) == null: continue
						var seen := range(f0, f1).filter(func(f: int) -> bool: return o.px[q][f] != null and o.joints[q][f] != null and o.joint_conf[q][f] != null and float(o.joint_conf[q][f]) > 0.3)
						if seen.size() < 6 or seen[-1] >= f1 - 1: continue
						var last: int = seen[-1]; var at := Vector2(o.px[q][last][0], o.px[q][last][1]); var neck: Variant = o.px.neck[last]; var head: Variant = o.px.head[last]
						if neck == null or head == null or not _nearer(o, p, last): continue
						var big := Vector2(neck[0] - head[0], neck[1] - head[1]).length()
						var near := on.filter(func(f: int) -> bool: return f > last - LOSES and f <= last + LOSES and Vector2(p.px[w][f][0], p.px[w][f][1]).distance_to(at) < 0.8 * big)
						if near.size() >= 3 and near.size() * 2 >= on.size(): gone = [q, on]
					if gone.is_empty(): continue
					var last: Array = range(f0, f1).filter(func(f: int) -> bool: return o.joints[gone[0]][f] != null); var then: int = last[-1]; var far := _v(o.joints[gone[0]][then]).distance_to(_v(cap.camera[then].pos))
					for f: int in gone[1]:
						if f > then: var c: Dictionary = cap.camera[f]; var B := Basis.looking_at(_v(c.aim) - _v(c.pos)) * Basis(Vector3.BACK, deg_to_rad(c.get("roll", 0.0))); var m: float = c.mm / 36.0 * 1280.0; var q := _v(c.pos) + B * Vector3((p.px[w][f][0] - 640.0) / m, (360.0 - p.px[w][f][1]) / m, -1.0).normalized() * far; o.px[gone[0]][f] = p.px[w][f]; o.joints[gone[0]][f] = [q.x, q.y, q.z]; o.joint_conf[gone[0]][f] = conf[f]
						p.joints[w][f] = null; conf[f] = 0.0; p.px[w][f] = null
						for key: String in ["_fingers", "_fingers_px"]: if p.has(k + key): p[k + key][f] = null
					print("[perform] shot %s: %s's %s hand is the one %s had there, %d frames given back" % [s.name, id, {"l": "left", "r": "right"}[k], who, gone[1].size()]); break
## Does o stand nearer to the lens than p?
func _nearer(o: Dictionary, p: Dictionary, f: int) -> bool:
	if o.eyes[f] == null or p.eyes[f] == null: return false
	var lens := _v(cap.camera[f].pos); return lens.distance_to(_v(o.eyes[f])) + 0.15 < lens.distance_to(_v(p.eyes[f]))

## Hands and elbows that were only guessed, because somebody nearer to the lens stands before them (hidden: who -> joint -> frames), count as not seen. Who sits
## keeps them: a hand in the lap stays there.
func _behind() -> void:
	var said := []
	for id: String in cap.people:          # a wrist the reader itself hardly believes in, with no finger seen on it, is a guess as well: it lands on whatever cloth hangs there
		var p: Dictionary = cap.people[id]; var on_seat := {}
		for s: Dictionary in cap.shots: if _sits(id, s): for f in range(int(s.f0), int(s.f1)): on_seat[f] = true
		for k: String in ["l", "r"]:
			var pts: Array = p.get(k + "_fingers_px", []); var j := k + "_wrist"
			for f in (p.joints[j] as Array).size():
				if on_seat.has(f): continue
				if p.joints[j][f] != null and (p.joint_conf[j][f] == null or p.joint_conf[j][f] < 0.25) and (f >= pts.size() or pts[f] == null): p.joints[j][f] = null; p.joint_conf[j][f] = 0.0
	for id: String in hidden:
		if not cap.people.has(id): continue
		var p: Dictionary = cap.people[id]; var n := 0
		for j: String in hidden[id]:
			for f: float in hidden[id][j]:
				if _sits_at(id, int(f)): continue
				p.joints[j][int(f)] = null; p.joint_conf[j][int(f)] = 0.0; n += 1
				if j.ends_with("_wrist"): for key: String in ["_fingers", "_fingers_px"]: if p.has(j[0] + key): p[j[0] + key][int(f)] = null
		said.append("%s %d" % [id, n])
	if said.size(): print("[perform] readings behind somebody nearer, left out: %s" % ", ".join(said))

## Hands a reader made up: one that is small or blurred in the picture turns over from frame to frame. A reading that lies far from the middle of its neighbours and was not sure of itself is taken out,
## and so is what is left standing alone among such.
func _sane() -> void:
	for id: String in cap.people:
		for k: String in ["l", "r"]:
			var p: Dictionary = cap.people[id]; var px: Array = p.get(k + "_fingers_px", []); var conf: Array = p.get(k + "_fingers_conf", []); var out := 0
			if px.is_empty() or conf.is_empty(): continue
			for s: Dictionary in cap.shots:
				var fs := range(int(s.f0), int(s.f1)).filter(func(f: int) -> bool: return px[f] != null); var bad := {}; var sure := func(f: int) -> float: return conf[f] if conf[f] != null else 0.0
				for f: int in fs:
					var near := fs.filter(func(g: int) -> bool: return g != f and absi(g - f) <= 4)
					if near.size() < 2:
						if sure.call(f) < 0.3: bad[f] = true
						continue
					var dev := 0.0; var palms := near.map(func(g: int) -> float: return _palm(px[g])); palms.append(_palm(px[f])); palms.sort(); var w := near.map(func(g: int) -> float: return maxf(0.05, sure.call(g)) * (1.0 - absi(g - f) / 6.0))
					for j in 21:
						var d := Vector2.ZERO
						for a in 2:
							var row := []; for q in near.size(): row.append([px[near[q]][j][a] - px[near[q]][0][a], w[q]])
							row.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0]); var all := 0.0; for x: Array in row: all += x[1]
							var c := 0.0; var m: float = row[-1][0]
							for x: Array in row:
								c += x[1]
								if c >= all * 0.5: m = x[0]; break
							d[a] = px[f][j][a] - px[f][0][a] - m
						dev += d.length() / 21.0
					dev /= maxf(palms[palms.size() / 2], 6.0)
					if (dev > 0.35 and sure.call(f) < 0.45) or (dev > 0.8 and sure.call(f) < 0.7): bad[f] = true
				for f: int in fs:
					var near := fs.filter(func(g: int) -> bool: return absi(g - f) <= 6); var wrong := near.filter(func(g: int) -> bool: return bad.has(g)).size()
					if bad.has(f) or (wrong * 5 >= near.size() * 2 and sure.call(f) < 0.6): px[f] = null; p[k + "_fingers"][f] = null; out += 1
			if out: print("[perform] %s %s hand: %d readings taken out" % [id, k, out])
static func _palm(h: Array) -> float:
	var m := 0.0
	for j: int in [5, 9, 13, 17]: m = maxf(m, Vector2(h[j][0] - h[0][0], h[j][1] - h[0][1]).length())
	return m

## A wrist or an elbow that leaves for a few pictures and is back, while its owner hardly knew which arm it was: the reader took something else for it. Beside the shoulder of its own side it lay in one place before and after (the way between the two
## is followed), and in between it was far off that with two leaps no arm makes, and once: a hand that beats time or waves does it again. Those frames are not seen; what the arm does meanwhile is what arms do.
const DART := 0.07           # m off the way between where it was before and where it is after ...
const LEAPS := 0.075         # ... with a change of speed so great, m a frame a frame, on the way there or back
const QUIET := 0.045         # ... and nowhere else about it so far off, nor by ALIKE of it
const ALIKE := 0.6
func _darts() -> void:
	var told := []
	for id: String in cap.people:
		var p: Dictionary = cap.people[id]
		if not p.has("px"): continue
		for k: String in ["l", "r"]: for j: String in ["wrist", "elbow"]:
			var name := k + "_" + j; var out := 0
			if not p.px.has(name) or not p.px.has(k + "_shoulder"): continue
			for s: Dictionary in cap.shots:
				var f0 := int(s.f0); var f1 := int(s.f1); var at := {}
				for f in range(f0, f1):
					var v: Variant = p.px[name][f]; var o: Variant = p.px[k + "_shoulder"][f]; var q: Variant = p.joints[k + "_shoulder"][f]
					if v == null or o == null or q == null or p.joints[name][f] == null: continue
					var c: Dictionary = cap.camera[f]; var pos := _v(c.pos); var deep := (_v(q) - pos).dot((_v(c.aim) - pos).normalized()); at[f] = Vector2(v[0] - o[0], v[1] - o[1]) * deep / (c.mm / 36.0 * 1280.0)
				var had := at.keys()
				for i in had.size() - 1:          # (a frame or three that were not read lie between the ones beside them)
					var a: int = had[i]; var b: int = had[i + 1]; if b - a < 2 or b - a > 4: continue
					for g in range(a + 1, b): at[g] = (at[a] as Vector2).lerp(at[b], float(g - a) / (b - a))
				var leap := func(f: int) -> float: return ((at[f + 1] as Vector2) - 2.0 * at[f] + at[f - 1]).length() if at.has(f - 1) and at.has(f) and at.has(f + 1) else 0.0
				var off_way := func(f: int, long: int) -> Array:          # how far those frames lie off the way between the ones before and after: [most, least, how far that way goes]
					if not range(f - 3, f + long + 1).all(func(g: int) -> bool: return at.has(g)): return []
					var a := _mid([at[f - 3], at[f - 2], at[f - 1]]); var b := _mid(range(f + long, mini(f1, f + long + 3)).filter(func(g: int) -> bool: return at.has(g)).map(func(g: int) -> Vector2: return at[g])); var most := 0.0; var least := INF
					for g in range(f, f + long): var off := (at[g] as Vector2).distance_to(a.lerp(b, float(g - f + 1) / (long + 1))); most = maxf(most, off); least = minf(least, off)
					return [most, least, a.distance_to(b)]
				var f := f0 + 3
				while f < f1 - 1:
					var found := 0
					for long in [1, 2, 3, 4]:
						if found or f + long >= f1: break
						var m: Array = off_way.call(f, long); if m.is_empty(): break
						var jump := 0.0; for g in range(f - 1, f + long + 1): jump = maxf(jump, leap.call(g))
						if m[0] < DART or m[1] < 0.3 * m[0] or m[0] < 1.5 * m[2] or jump < LEAPS: continue
						if range(f, f + long).any(func(g: int) -> bool: return p.joint_conf[name][g] != null and p.joint_conf[name][g] > 0.7): continue
						if range(maxi(f0 + 3, f - 16), mini(f1 - long, f + long + 16)).any(func(g: int) -> bool: var o: Array = off_way.call(g, long) if g + long < f - 1 or g > f + long + 2 else []; return o.size() > 0 and o[0] > maxf(QUIET, ALIKE * m[0])): continue
						found = long
					if found == 0: f += 1; continue
					for g in range(f, f + found):
						out += int(p.joints[name][g] != null); p.joints[name][g] = null; p.joint_conf[name][g] = 0.0; p.px[name][g] = null; at.erase(g)
						if j == "wrist": for key: String in ["_fingers", "_fingers_px"]: if p.has(k + key): p[k + key][g] = null
					f += found
			if out: told.append("%s %s %d" % [id, name, out])
	if told.size(): print("[perform] readings that left and came back, left out: %s" % ", ".join(told))
static func _mid(v: Array) -> Vector2: var x := v.map(func(q: Vector2) -> float: return q.x); var y := v.map(func(q: Vector2) -> float: return q.y); x.sort(); y.sort(); return Vector2(_middle(x), _middle(y))

## The capture smoothed a walker's bounce (10 to 25 parts of 100 gone). The raw points of the reader (raw: shot number -> who -> frame -> {kp: [[x, y, sure] ...]}, eyes and shoulders) say how much higher or lower the body was in each picture than the capture has it; what is left of that over a third of a second goes back into the whole body.
func _bounce() -> void:
	var told := []
	for n in cap.shots.size():
		var s: Dictionary = cap.shots[n]; var f0 := int(s.f0); var f1 := int(s.f1)
		for id: String in raw.get(str(n), {}):
			if not cap.people.has(id) or f1 - f0 < 24 or not _walks(id, f0, f1): continue
			var p: Dictionary = cap.people[id]; var read: Dictionary = raw[str(n)][id]; var off := []
			for f in range(f0, f1):
				var d := []
				if read.has(str(f)):
					for q: Array in [["l_shoulder", 5], ["r_shoulder", 6]]: var a: Variant = p.px[q[0]][f]; var b: Array = read[str(f)].kp[q[1]]; if a != null and b[2] > 0.6: d.append(b[1] - a[1])
				var sum := 0.0; for x: float in d: sum += x
				off.append(PackedFloat64Array([sum / d.size()]) if d.size() == 2 else null)
			if off.count(null) * 3 > off.size(): continue
			off = Perform._filled(off); var slow: Array = Perform._soft(off, 8.0); off = Perform._fair(range(off.size()).map(func(i: int) -> PackedFloat64Array: return PackedFloat64Array([off[i][0] - slow[i][0]])), 1.2); var most := 0.0
			for f in range(f0, f1):
				if p.eyes[f] == null: continue
				var c: Dictionary = cap.camera[f]; var pos := _v(c.pos); var far: float = (_v(p.eyes[f]) - pos).dot((_v(c.aim) - pos).normalized()); var up: float = clampf(-off[f - f0][0] * far / (c.mm / 36.0 * 1280.0), -0.04, 0.04); most = maxf(most, absf(up))
				p.eyes[f][1] += up; if p.hips[f] != null: p.hips[f][1] += up
				for j: String in p.joints: if not j.ends_with("ankle") and not j.ends_with("knee") and p.joints[j][f] != null: p.joints[j][f][1] += up
			told.append("%s shot %s up to %d mm" % [id, s.name, roundi(most * 1000)])
	if told.size(): print("[perform] bounce given back: ", ", ".join(told))

## Where the feet of somebody who walks stand. A reader of single pictures cannot see how far apart the feet are of one who comes towards the lens, and a coat hides them; when each foot lands is found by steps.gd
## or given: {who, f0, f1, land: [[frame, "l"|"r"], ...], "wide", "ahead"}. The hips' measured way says where each foot stands: under them half way between its landing and the next one; "wide" is how far
## beside their line, "ahead" how far in front.
func _steps(given: Array) -> void:
	var all := given.duplicate(); var told := []
	for s: Dictionary in cap.shots:
		for id: String in cap.people:
			var f0 := int(s.f0); var f1 := int(s.f1); var p: Dictionary = cap.people[id]
			if _sits(id, s) or not p.joints.has("l_ankle") or not p.has("px") or given.any(func(r: Dictionary) -> bool: return r.who == id and r.f0 < f1 and r.f1 > f0): continue
			var parts: Array = Steps.parts(p.eyes, f0, f1, fps)          # who stops and goes on has several walks
			parts = parts.filter(func(q: Array) -> bool: return _goes(id, q[0], q[1])); var read := parts.map(func(q: Array) -> Dictionary: return Steps.landings(p.eyes, p.joints.l_ankle, p.joints.r_ankle, q[0], q[1], fps))
			var beats := read.filter(func(g: Dictionary) -> bool: return g.land.size() >= 3).map(func(g: Dictionary) -> float: return g.beat)          # one walk read well tells the beat of a shaky one
			for w in parts.size():
				var part: Array = parts[w]; var got: Dictionary = read[w]
				if got.land.size() < 3 and beats.size(): got = Steps.landings(p.eyes, p.joints.l_ankle, p.joints.r_ankle, part[0], part[1], fps, beats.reduce(func(t: float, b: float) -> float: return t + b, 0.0) / beats.size())
				var loose := not _shown(p, part[0], part[1]) and not _low(p, part[0], part[1], float(tall.get(id, 1.70)))
				if got.land.is_empty() and loose: got = Steps.usual(p.eyes, _known(p, "l_ankle"), _known(p, "r_ankle"), part[0], part[1], fps, float(tall.get(id, 1.70)))          # nobody who goes at a walker's pace is left on feet that were seen now and then
				var through: bool = got.from <= part[0] or got.to >= part[1]          # (a step or two between two rests are what the feet were seen to do)
				if got.land.size() >= (1 if through and loose else 3) and _rests(p, got.to, part[1]): all.append({"who": id, "f0": part[0], "f1": part[1], "land": got.land, "from": got.from, "to": got.to, "beat": got.beat}); told.append("%s shot %s %d steps, one every %.2f s (%s; left and right %s)" % [id, s.name, got.land.size(), got.beat / fps, "read" if got.share > 0.0 else "as usual at that pace", "clear" if got.sure > 0.5 else "likely" if got.sure > 0.2 else "guessed"])
	if told.size(): print("[perform] steps found: ", ", ".join(told))
	var rests := {}          # who has stopped: [the frame up to which that is known, {l, r: where each foot stands}, the way they came, since when they rest]; the next walk sets off from there
	for r: Dictionary in all:
		if not r.has("land"): continue
		var p: Dictionary = cap.people[r.who]; var f0 := int(r.f0); var f1 := int(r.f1); var land: Array = r.land.duplicate(); var beat: float = (land[-1][0] - land[0][0]) / (land.size() - 1) if land.size() > 2 else float(r.beat); var other := {"l": "r", "r": "l"}
		while land.size() < 2: land.append([land[-1][0] + beat, other[land[-1][1]]])
		var stood: bool = r.get("from", f0) > f0; var stops: bool = r.get("to", f1) < f1
		if stood: for i in 2: land.push_front([land[0][0] - beat, other[land[0][1]]])          # who stood first has both feet there from the first frame on
		else: while land[1][0] > f0: land.push_front([land[0][0] - beat, other[land[0][1]]])          # both feet have stood somewhere before the shot and go on after it
		if not stops: while land[-2][0] < f1: land.append([land[-1][0] + beat, other[land[-1][1]]])
		var seen := range(f0, f1).filter(func(f: int) -> bool: return p.hips[f] != null)
		var wide := maxf(4.0, 0.34 * beat); var at := func(t: float) -> Vector3:          # the hips at a time, averaged over two steps' sway; beyond the shot they go on as they went
			var c := clampf(t, seen[0] + 5.0, seen[-1] - 5.0); var a := Vector3.ZERO; var b := Vector3.ZERO; var m := 0.0; var mm := 0.0; var tt := 0.0; var tb := Vector3.ZERO
			for f: int in seen: var w := exp(-0.5 * ((f - c) / wide) ** 2); var h := _v(p.hips[f]); a += h * w; m += w; mm += w * (f - c); tt += w * (f - c) ** 2; tb += h * w * (f - c)
			b = (tb * m - a * mm) / (tt * m - mm * mm); return (a - b * mm) / m + b * (t - c)
		var before := Vector3.ZERO; var end := Vector3.ZERO
		if stood: before = _rest(p, f0, int(r.from) - 2)
		if stops:          # the last foot comes to stand where the body does, and the other one beside it
			end = _rest(p, int(r.to) + 3, f1); var c: float = land[land.size() / 2][0]; var near: float = 0.35 * (at.call(c) - at.call(c - beat)).length(); var gone := func(i: int) -> bool: var d: Vector3 = at.call(land[i][0] + 0.5 * beat) - end; return Vector2(d.x, d.z).length() > near
			while gone.call(-1) and land[-1][0] + beat < f1 + beat: land.append([land[-1][0] + beat, other[land[-1][1]]])
			if gone.call(-2): land.append([land[-1][0] + beat, other[land[-1][1]]])
		var sight := {"l": [], "r": []}; var stands := {"l": [], "r": []}
		for k: String in ["l", "r"]:
			for f in range(f0, f1): sight[k].append(_sight(p, k + "_ankle", f))
			for f in range(f0, f1): p.joints[k + "_ankle"][f] = null; p.joint_conf[k + "_ankle"][f] = 0.0; p[k + "_down"][f] = false
		var was: Array = rests.get(r.who, [-1, {}, Vector3.ZERO, 0]); var stood_at: Dictionary = was[1] if stood and was[0] == f0 else {}; var stops_at := {}; var went := Vector3.ZERO; var round := false; var laid := []; var ahead := []
		if stood_at.size(): var next: Vector3 = at.call(land[2][0] + 3.0) - at.call(land[2][0] - 3.0); round = Vector2(was[2].x, was[2].z).angle_to(Vector2(next.x, next.z)) > 1.0 or Vector2(was[2].x, was[2].z).angle_to(Vector2(next.x, next.z)) < -1.0          # they turn in the rest: both feet step round
		for i in land.size() if stops else land.size() - 1:
			var k: String = land[i][1]; var first := stood and i < 2; var last := stops and i >= land.size() - 2; var then: float = land[i + 1][0] if i + 1 < land.size() else land[i][0] + beat; var next: float = land[i + 2][0] if i + 2 < land.size() else 2.0 * then - land[i][0]
			var off: float = f1 + 1.0 if last else then + 0.24 * (next - then); var mid: float = (land[i][0] + then) * 0.5; var on: float = land[2][0] if first else land[-2][0] - 0.5 * beat if last else mid          # on: when the way he goes is read
			var way: Vector3 = at.call(on + 3.0) - at.call(on - 3.0); way.y = 0.0; way = way.normalized(); var q: Vector3 = (before if first else end if last else at.call(mid)) + way * r.get("ahead", 0.03) + Vector3.UP.cross(way) * (r.get("wide", 0.05) if k == "l" else -r.get("wide", 0.05))
			var a := f0 if first else ceili(land[i][0]); var b := floori(off); var known: Array = sight[k].slice(clampi(a + 1 - f0, 0, f1 - f0), clampi(b - f0, 0, f1 - f0)); var usual := q; q = _trod(known, q, way)
			if not first and not last and known.any(func(x: Variant) -> bool: return x != null and absf(x[1].dot(way)) > 0.3): ahead.append((q - usual).dot(way))
			if first and not round and stood_at.has(k): q = stood_at[k]
			laid.append([k, a, b, q, way, first, last])
		ahead.sort(); var by := 0.0 if ahead.is_empty() else _middle(ahead); by -= clampf(by, -TRAILS, 0.0)          # what all steps of somebody who comes or goes have in common along the way is no step but the hips read nearer or farther than the feet: nobody walks for long with the feet before the body (taken for steps, somebody sat back into every one of them, and the knees never straightened)
		for l: Array in laid:
			var k: String = l[0]; var a: int = l[1]; var b: int = l[2]; var way: Vector3 = l[4]; var q: Vector3 = l[3] if l[5] or l[6] else l[3] - way * by; var last: bool = l[6]
			if last: stops_at[k] = q; went = way
			stands[k].append([a, b, q, way])
			for f in range(maxi(f0, a), mini(f1, b + 1)): p.joints[k + "_ankle"][f] = [q.x, 0.08, q.z]; p.joint_conf[k + "_ankle"][f] = 1.0; p[k + "_down"][f] = true
		if round: _round(p, stands, stood_at, was[2], int(was[3]), int(r.from), f0)
		if stood: for k: String in stands: _shifts(p, k, stands[k], 1 if round else 0, sight[k], f0)
		if stops_at.size(): rests[r.who] = [f1, stops_at, went, int(r.to)]
		for k: String in stands: for i in stands[k].size() - 1:          # in the air: how far along is known from the two stands, how high and how far beside from the picture
			var A: Array = stands[k][i]; var B: Array = stands[k][i + 1]; var way: Vector3 = (B[2] - A[2]).normalized()
			for f in range(maxi(f0, A[1] + 1), mini(f1, B[0])):
				var u: float = float(f - A[1]) / (B[0] - A[1]); var on: Vector3 = (A[2] as Vector3).lerp(B[2], lerpf(u, smoothstep(0.0, 1.0, u), 0.7)); var x: Variant = sight[k][f - f0]
				if x == null:
					if A[1] < f0 or B[0] >= f1: p.joints[k + "_ankle"][f] = [on.x, 0.08 + 0.11 * pow(sin(PI * u), 1.3), on.z]; p.joint_conf[k + "_ankle"][f] = 0.4          # (a step the shot cuts through: only here is the other end of it known; left open, the foot came down from knee height)
					continue
				var q: Vector3 = x[0] + x[1] * ((on - x[0]).dot(way) / (x[1] as Vector3).dot(way))
				if Vector2(q.x - on.x, q.z - on.z).length() < 0.14 and q.y > 0.03 and q.y < 0.38: p.joints[k + "_ankle"][f] = [q.x, q.y, q.z]; p.joint_conf[k + "_ankle"][f] = 0.6

## Are the feet's own places the better ones? Of somebody who crosses the picture and whose feet are seen it shows where and when each one stands.
func _shown(p: Dictionary, a: int, b: int) -> bool:
	for k: String in ["l", "r"]: if range(a, b).filter(func(f: int) -> bool: var c: Variant = p.joint_conf[k + "_ankle"][f]; return p.joints[k + "_ankle"][f] != null and c != null and float(c) >= Perform.SEEN).size() < 0.7 * (b - a): return false
	var on := range(a, b).filter(func(f: int) -> bool: return p.hips[f] != null); if on.size() < 2: return false
	var way := _v(p.hips[on[-1]]) - _v(p.hips[on[0]]); var ray := (_v(p.hips[on[0]]) + _v(p.hips[on[-1]])) * 0.5 - _v(cap.camera[on[on.size() / 2]].pos); way.y = 0.0; ray.y = 0.0; return absf(way.normalized().dot(ray.normalized())) < 0.7
## Somebody who was on a seat in these frames: the hips go over the feet before anybody walks.
static func _low(p: Dictionary, a: int, b: int, height: float) -> bool: return range(a, b).any(func(f: int) -> bool: return p.hips[f] != null and float(p.hips[f][1]) < Filmed.LOW * height)
const TRAILS := 0.06         # m that the feet of a whole walk may be read farther behind the body than usual

## A joint's places in the frames in which the reader was fairly sure of it.
static func _known(p: Dictionary, joint: String) -> Array:
	var v: Array = p.joints[joint]; var c: Array = p.joint_conf[joint]; return range(v.size()).map(func(f: int) -> Variant: return v[f] if v[f] != null and f < c.size() and c[f] != null and float(c[f]) >= Perform.FAINT else null)

## Somebody who has stopped turns round and goes another way: each foot steps from where it stood to where it sets off from, the one on the side they turn to first, about the frame in which the body has half turned.
func _round(p: Dictionary, stands: Dictionary, old: Dictionary, went: Vector3, since: int, till: int, f0: int) -> void:
	var way: Vector3 = stands.l[0][3]; var all := wrapf(rad_to_deg(atan2(way.x, way.z) - atan2(went.x, went.z)), -180.0, 180.0); var half := (since + till) / 2; var from := rad_to_deg(atan2(went.x, went.z))
	for f in range(since, till):
		if p.body_yaw[f] == null: continue
		var done := wrapf(p.body_yaw[f] - from, -180.0, 180.0)
		if absf(done) > 0.5 * absf(all): half = f; break
	var wide := clampi((till - since) / 6, 2, 6); half = clampi(half, since + 2 * wide, maxi(since + 2 * wide, till - 2 * wide))          # frames a foot is in the air, half of them; one foot after the other
	for k: String in ["l", "r"]:
		var mid := half + (wide if (k == "l") != (all > 0.0) else -wide); var q: Vector3 = stands[k][0][2]; stands[k][0][0] = mid + wide
		for f in range(mini(f0, mid - wide), mid + wide):
			var on: bool = f <= mid - wide; var o: Vector3 = old[k]; p.joints[k + "_ankle"][f] = [o.x, 0.08, o.z] if on else null; p.joint_conf[k + "_ankle"][f] = 1.0 if on else 0.0; p[k + "_down"][f] = on
		stands[k].push_front([f0, mid - wide, old[k], went])

## Where the hips rest over some frames; whether somebody who has stopped stays there, or goes on again before the shot ends.
func _rest(p: Dictionary, a: int, b: int) -> Vector3:
	var sum := Vector3.ZERO; var c := 0
	for f in range(a, b): if p.hips[f] != null: sum += _v(p.hips[f]); c += 1
	return sum / maxi(c, 1)
func _rests(p: Dictionary, a: int, f1: int) -> bool:
	if a >= f1: return true
	var d := _rest(p, f1 - 6, f1) - _rest(p, a + 3, a + 9); return Vector2(d.x, d.z).length() < 0.25

## The line of sight to a joint the reader saw in frame f: [the lens, the way (world, one metre deep)]; null where it was not sure or at the picture's edge.
func _sight(p: Dictionary, joint: String, f: int) -> Variant:
	var at: Variant = p.px[joint][f]; var sure: Variant = p.joint_conf[joint][f]
	if at == null or sure == null or sure < 0.3 or at[0] < 6 or at[0] > 1274 or at[1] < 6 or at[1] > 712: return null
	var c: Dictionary = cap.camera[f]; var pos := _v(c.pos); var B := Basis.looking_at(_v(c.aim) - pos) * Basis(Vector3.BACK, deg_to_rad(c.get("roll", 0.0))); var k: float = c.mm / 36.0 * 1280.0
	return [pos, B * Vector3((at[0] - 640.0) / k, (360.0 - at[1]) / k, -1.0), k]

## A foot stands about at q (from the hips' way): seen in three pictures or more it goes where the picture has it, seen in one or two half or three quarters of the way, and not far. Along the way both are weighed (a low lens says little about how far off the floor is), beside it the picture alone counts.
func _trod(seen: Array, q: Vector3, way: Vector3) -> Vector3:
	var all := seen.filter(func(x: Variant) -> bool: return x != null and x[1].y < -0.02)
	seen = all.filter(func(x: Array) -> bool: return absf(x[1].dot(way)) > 0.3)
	if seen.is_empty(): return _passed(all, q)
	var part: float = [0.5, 0.75, 1.0][mini(seen.size(), 3) - 1]; var most := 1.0 if part == 1.0 else 0.5
	var on := seen.map(func(x: Array) -> float: return (x[0] + x[1] * (0.08 - x[0].y) / x[1].y - q).dot(way)); var off: Array = seen.map(func(x: Array) -> float: var far: float = (0.08 - x[0].y) / x[1].y; return 4.0 / x[2] * far * far / (x[0].y - 0.08)); on.sort(); off.sort()
	var w := 1.0 / pow(_middle(off) + 0.02, 2.0); var h := 1.0 / pow(0.06, 2.0); var along: float = clampf(_middle(on), -0.6 * most, 0.6 * most) * part * w / (w + h); var at := q + way * along; var across := Vector3.UP.cross(way)
	var beside := seen.map(func(x: Array) -> float: return (x[0] + x[1] * ((at - x[0]).dot(way) / x[1].dot(way)) - at).dot(across)); beside.sort(); return at + across * clampf(_middle(beside), -0.2 * most, 0.2 * most) * part

## The same of somebody who crosses the picture: there it is the picture that says where along the way a foot stands, and the floor how far off.
func _passed(seen: Array, q: Vector3) -> Vector3:
	if seen.is_empty(): return q
	var part: float = [0.5, 0.75, 1.0][mini(seen.size(), 3) - 1]; var most := 1.0 if part == 1.0 else 0.5; var beside := []; var far := []; var off := []; var ray := Vector3.ZERO
	for x: Array in seen: ray += x[1]
	ray.y = 0.0; ray = ray.normalized(); var across := Vector3.UP.cross(ray)
	for x: Array in seen: var long: float = (0.08 - x[0].y) / x[1].y; var g: Vector3 = x[0] + x[1] * long - q; beside.append(g.dot(across)); far.append(g.dot(ray)); off.append(4.0 / x[2] * long * long / (x[0].y - 0.08))
	beside.sort(); far.sort(); off.sort(); var w := 1.0 / pow(_middle(off) + 0.02, 2.0); var h := 1.0 / pow(0.06, 2.0)
	return q + across * clampf(_middle(beside), -0.6 * most, 0.6 * most) * part + ray * clampf(_middle(far), -0.2 * most, 0.2 * most) * part * w / (w + h)

## Who stands somewhere shifts a foot before setting off, more so who turns round: where the picture has it in two places, one after the other, it stands in both.
const SHIFTS := 0.15         # m
func _shifts(p: Dictionary, k: String, stands: Array, i: int, seen: Array, f0: int) -> void:
	var A: Array = stands[i]; var a := maxi(f0, int(A[0])); var b := mini(f0 + seen.size(), int(A[1]) + 1); var spot := {}; var least := INF; var cut := -1
	for f in range(a, b):
		var x: Variant = seen[f - f0]
		if x != null and x[1].y < -0.02: var g: Vector3 = x[0] + x[1] * ((0.08 - x[0].y) / x[1].y); spot[f] = Vector2(g.x, g.z)
	for c in range(a + 8, b - 7):
		var u := range(a, c).filter(func(f: int) -> bool: return spot.has(f)).map(func(f: int) -> Vector2: return spot[f]); var w := range(c, b).filter(func(f: int) -> bool: return spot.has(f)).map(func(f: int) -> Vector2: return spot[f])
		if u.size() < 5 or w.size() < 5: continue
		var from := _mid(u); var to := _mid(w); var cost := 0.0
		if from.distance_to(to) < SHIFTS: continue
		for v: Vector2 in u: cost += v.distance_to(from)
		for v: Vector2 in w: cost += v.distance_to(to)
		if cost < least: least = cost; cut = c
	if cut < 0: return
	var one := _trod(seen.slice(a - f0, cut - 4 - f0), A[2], A[3]); var two := _trod(seen.slice(cut + 5 - f0, b - f0), A[2], A[3])
	if one.distance_to(two) < SHIFTS: return
	for f in range(a, b):
		var on := absi(f - cut) >= 5; var o := one if f < cut else two; p.joints[k + "_ankle"][f] = [o.x, 0.08, o.z] if on else null; p.joint_conf[k + "_ankle"][f] = 1.0 if on else 0.0; p[k + "_down"][f] = on
	stands[i] = [A[0], cut - 5, one, A[3]]; stands.insert(i + 1, [cut + 5, A[1], two, A[3]])

static func _middle(v: Array) -> float: return (v[(v.size() - 1) / 2] + v[v.size() / 2]) * 0.5          # of a sorted row

## An eye seen from the side is read as wide open whatever it does. Turned more than 35 degrees from the lens nobody's eyes are wide.
func _sides() -> void:
	for id: String in cap.people:
		var p: Dictionary = cap.people[id]
		if id in wide_eyed or not p.has("face") or not p.face.has("eyeWideLeft"): continue
		for f in p.head.size():
			if p.head[f] == null or p.eyes[f] == null: continue
			var to := (_v(cap.camera[f].pos) - _v(p.eyes[f])).normalized(); var off := rad_to_deg(Perform.head_basis(p.head[f]).z.angle_to(to)); var least := 1.0 - smoothstep(35.0, 50.0, off)
			for ch: String in ["eyeWideLeft", "eyeWideRight"]: if p.face[ch][f] != null: p.face[ch][f] *= least

## Lips at rest: the reader calls a closed full mouth puckered (0.8 all through a shot in which nobody purses anything), and ours would kiss. What a shot holds all along is the shape of the mouth, only what comes on top of it is acting.
func _lips() -> void:
	for id: String in cap.people:
		var own: Array = cap.people[id].get("face", {}).get("mouthPucker", [])
		for s: Dictionary in cap.shots:
			var fs := range(int(s.f0), int(s.f1)).filter(func(f: int) -> bool: return f < own.size() and own[f] != null); var v := fs.map(func(f: int) -> float: return own[f]); v.sort()
			if v.size() < 8: continue
			var rest: float = v[int(v.size() * 0.25)] * 0.85
			for f: int in fs: own[f] = maxf(0.0, own[f] - rest) / maxf(1.0 - rest, 0.3) * minf(1.0, 1.15 - rest)

static func _v(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
