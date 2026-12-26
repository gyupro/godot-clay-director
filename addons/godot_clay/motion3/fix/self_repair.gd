extends RefCounted
## Self repair (spec.fix.self, after self.gd): an arm part still in the character's own torso, hips, neck, head or thigh past QA's BODY or
## FACE limit moves out, the deepest hit of the take first. Each move (self_moves.gd) is tried on its frame alone, the best TRIES spread
## over the frames around it, eased so nothing pops; an FK move is first held over the whole run of frames with a hit. A move that adds a
## POP or a FLIP to the arm, or takes the hands into each other, is not made. The spans it moved stand only where QA is no worse with them
## (tried together, then in halves); the others get their frames back. The budget is a count of moves and frames, not time.
## Ported from CozyClay 3.3.10 src/motion3/fix/self-repair.js (AGPL-3.0-or-later). j, a, b are indexes of m.frames.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const Verdict := preload("res://addons/godot_clay/motion3/qa/verdict.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const Ease := preload("res://addons/godot_clay/motion3/fix/ease.gd")
const QaOf := preload("res://addons/godot_clay/motion3/fix/qa_of.gd")
const Hits := preload("res://addons/godot_clay/motion3/fix/self_hits.gd")
const Moves := preload("res://addons/godot_clay/motion3/fix/self_moves.gd")
const Guard := preload("res://addons/godot_clay/motion3/fix/self_guard.gd")
const EASE := 10
const MAX_IT := 48
const TRIES := 6
const LEFT_MAX := 6
const RUN_FAILS := 3
const IT_TAKE := 160              # moves tried and frames solved over every search of a take
const SOLVE_TAKE := 40000
const OWN := ["BODY", "FACE"]     # what this repair is about; every other group must not get worse
const KS := ["r", "l"]
const EPS := 1e-7                 # what 32-bit positions read apart where the original's are equal
const GAIN_EPS := 5e-8            # the same between two moves on one window: their edge frames move by tenths of a micron, and that decides

static var _past := RegEx.create_from_string(" (\\d+\\.\\d) cm past the limit")

var _m: Motion
var _body: Body.Body
var _hits := {"l": [], "r": []}    # arm_hit per frame index
var _known: Variant = null        # the subjects QA reported before the repair
var _clock := {}
var _done := {}                   # "<k><j>" that found no move
var _why := {}
var _keyed: Array = []
var _cap := 0
var _it := 0
var _solved := 0
var _broke := false               # a search ran out of moves

static func _other(k: String) -> String: return "l" if k == "r" else "r"
## 1 at the moved frame, 0 at EASE + 1 frames away (smootherstep).
static func _ease_at(d: float) -> float: var t := minf(1.0, d / (EASE + 1.0)); return 1.0 - t * t * t * (t * (6.0 * t - 15.0) + 10.0)

static func _same(a: Variant, b: Variant) -> bool:
	if a is Vector3 and b is Vector3: return (a - b).length() <= 1e-7
	# a channel of maps (finger shapes) is another object on every frame to the original, so an arm with one is never held still
	return JS.is_num(a) and JS.is_num(b) and absf(a - b) <= 1e-9 or typeof(a) == typeof(b) and not a is Dictionary and a == b

func _read(j: int) -> void: for k: String in KS: _hits[k][j] = Hits.arm_hit(_m, _body, j, k, _known)
func _open(k: String, j: int) -> bool: return _hits[k][j] != null and _hits[k][j].past > 0
func _spent() -> bool: return _it >= IT_TAKE or _solved >= SOLVE_TAKE
func _solve(frames: Array) -> void: _solved += frames.size(); Compile.solve(_m, frames)

func _deep_in(a: int, b: int) -> float:
	var most := 0.0
	for k: String in KS: for j in range(a, b + 1): if _open(k, j): most = maxf(most, _hits[k][j].depth)
	return most
func _open_in(a: int, b: int) -> int:
	var n := 0
	for k: String in KS: for j in range(a, b + 1): if _open(k, j): n += 1
	return n
func _any_open() -> bool: return _open_in(0, _m.frames.size() - 1) > 0
func _levers(j: int) -> Dictionary: return {"r": Moves.lever_at(_m, "r", _m.f0 + j), "l": Moves.lever_at(_m, "l", _m.f0 + j)}

## Side k's clock over the take: it stops where the keys hold the arm still with its hand on the body (`on`), so that held run is one
## instant to the ease and takes one constant move.
func _clock_of(k: String, on: Callable) -> PackedFloat64Array:
	var n := _m.frames.size(); var t := PackedFloat64Array(); var end := "_" + _other(k); var had := {}; t.resize(n)
	var held := func(j: int) -> bool:
		if not had.has(j): had[j] = on.call(j)
		return had[j]
	for j in range(1, n):
		var a: Dictionary = _m.frames[j - 1].c; var b: Dictionary = _m.frames[j].c; var still: bool = held.call(j - 1) and held.call(j)
		if still: for nm: String in a: if not nm.ends_with(end) and not (b.has(nm) and _same(a[nm], b[nm])): still = false; break
		if still: for nm: String in b: if not nm.ends_with(end) and not a.has(nm): still = false; break
		t[j] = t[j - 1] + (0.0 if still else 1.0)
	return t

## The indexes within EASE of ra..rb on the clock, each with its share: [[j, share]].
func _window_of(clock: PackedFloat64Array, ra: int, rb: int) -> Array:
	var at := []
	for j in clock.size(): var d := maxf(0.0, maxf(clock[ra] - clock[j], clock[j] - clock[rb])); if d <= EASE: at.append([j, _ease_at(d)])
	return at

## How deep side k's hits over the window go past the limit: {most, sum, fresh: subjects QA did not report}.
func _measure(k: String, lo: int, hi: int, now: bool) -> Dictionary:
	var out := {"most": 0.0, "sum": 0.0, "fresh": 0}
	for j in range(lo, hi + 1):
		var h: Variant = Hits.arm_hit(_m, _body, j, k, _known) if now else _hits[k][j]
		if h == null: continue
		var p := maxf(0.0, h.past); out.most = maxf(out.most, p); out.sum += p
		for t: String in h.seen: if not _known.has(t): out.fresh += 1
	return out

func _hands(lo: int, hi: int) -> Array: return range(lo, hi + 1).map(func(j: int) -> float: return Hits.hands_past(_m, j))

## A window to try moves on: its frames, and what it reads before them.
func _window(k: String, at: Array, whole: Dictionary) -> Dictionary:
	var lo: int = at[0][0]; var hi: int = at[-1][0]; var prev := Guard.arm_motion(_m, k, lo - 3, hi + 5)
	return {"at": at, "lo": lo, "hi": hi, "prev": prev, "rest": Guard.pops_outside(whole, prev.lo, prev.hi), "base": _measure(k, lo, hi, false), "hands": _hands(lo, hi)}

## What making move mv on window w would do: "a pop", "a flip", "the hands into each other", or "".
func _worse(k: String, w: Dictionary) -> String:
	var why := Guard.move_worse(w.prev, Guard.arm_motion(_m, k, w.lo - 3, w.hi + 5), w.rest)
	if why != "": return why
	var now := _hands(w.lo, w.hi)
	for n in now.size(): if now[n] > 0 and now[n] > w.hands[n] + EPS: return "the hands into each other"
	return ""

static func _plain(r: Dictionary) -> bool: return r.held and not r.mv.has("bend")
static func _better(r: Dictionary, best: Dictionary) -> bool:
	if r.clean != best.clean: return r.clean
	if r.clear != best.clear: return r.clear
	if not r.clear: return r.gain[0] > best.gain[0] if absf(r.gain[0] - best.gain[0]) > GAIN_EPS else r.gain[1] > best.gain[1] + EPS
	if r.held != best.held: return r.held
	return _plain(r) if _plain(r) != _plain(best) else r.size < best.size - Moves.EPS

## The move for side k's hit h on index i, spread over its window: {mv, at}, or {why} when there is none (null: the budget ran out).
func _best_move(k: String, i: int, h: Dictionary, clock: PackedFloat64Array, wide: bool, strict: bool, whole: Dictionary) -> Dictionary:
	# the run: the frames with a hit around i, across gaps of up to 2 EASE
	var n := _m.frames.size(); var ra := i; var rb := i
	for j in range(i - 1, -1, -1):
		if ra - j > 2 * EASE: break
		if _open(k, j): ra = j
	for j in range(i + 1, n):
		if j - rb > 2 * EASE: break
		if _open(k, j): rb = j
	var at_here := _window_of(clock, i, i); var at_run := _window_of(clock, ra, rb) if ra < rb else []; var least := INF
	for x: Array in at_run if at_run.size() else at_here: least = minf(least, _m.frames[x[0]].c.get("abend_" + k, 0.0) + Moves.lever_at(_m, k, _m.f0 + x[0]).bend)
	var found := Moves.moves_for(_m, _solve, _body, k, i, h, _known, wide, least); var no := {}; var tries: Array = found.moves.slice(0, TRIES); var fk := at_run.size() > 0 and tries.any(func(c: Dictionary) -> bool: return Moves.is_fk(c.mv))
	var here := _window(k, at_here, whole); var run := _window(k, at_run, whole) if fk else {}; var best := {}
	for c: Dictionary in tries:
		for w: Dictionary in [run, here] if Moves.is_fk(c.mv) and fk else [here]:
			if _spent(): return best if best.size() else {"why": null}
			var was := Moves.apply(_m, _solve, k, c.mv, w.at); var worse := _worse(k, w); var now := {}; var clears := false
			if worse == "": now = _measure(k, w.lo, w.hi, true); var hit: Variant = Hits.arm_hit(_m, _body, i, k, _known); clears = hit == null or hit.past <= 0
			Moves.undo(_m, k, was)
			if worse != "" or now.most > w.base.most + EPS: no[worse if worse != "" else "a frame around it deeper"] = true; continue
			var r := {"mv": c.mv, "at": w.at, "held": is_same(w, run), "clean": now.fresh <= w.base.fresh, "clear": clears, "size": c.size, "gain": [w.base.most - now.most, w.base.sum - now.sum]}
			if not (r.clear or r.gain[0] >= Moves.GAIN or r.gain[1] >= Moves.GAIN) or (strict and not r.clean):
				no["a new BODY or FACE subject" if strict and not r.clean else "under %s mm off the frames around it" % JS.num(Moves.GAIN * 1000.0)] = true; continue
			if best.is_empty() or _better(r, best): best = r
			# the moves that clear the frame are sorted by size: none after a clean one that clears it can win
			if best.clean and best.clear and (_plain(best) or not fk): return best
	if best.size(): return best
	var near: Variant = found.nearest; var turned := no.keys(); turned.sort()
	if found.moves.size(): return {"why": "the moves that help on the frame are turned down (%s)" % "; ".join(turned)}
	if found.lifts: return {"why": "the moves that help on the frame lift the elbow"}
	return {"why": "the nearest move on the frame leaves %s into %s %s cm past the limit" % [near.part, near.into, JS.fixed(near.past * 100.0, 1)] if near != null else "no move to try"}

func _run_of(k: String, j: int) -> int:
	while j > 0 and _open(k, j - 1): j -= 1
	return j

## Moves, deepest first, until no hit is left or each is tried (or the budget is spent). `before` gets the levers and solved frame of every
## index moved, as they were. Returns how many moves it made.
func _search(wide: bool, strict: bool, before: Dictionary) -> int:
	var n := _m.frames.size(); var moves := 0; var whole := {}; var tick := _clock; var fails := {}; var moved := {}; var tries := 0
	for k: String in KS: whole[k] = Guard.arm_motion(_m, k, 0, n - 1)
	_done.clear()
	# to the wider moves every run the keys hold an arm still on is one instant, its hand on the body or not
	if wide: tick = {"r": _clock_of("r", func(_j: int) -> bool: return true), "l": _clock_of("l", func(_j: int) -> bool: return true)}
	while true:
		var pick := {}
		for k: String in KS: for j in n: if _open(k, j) and not _done.has(k + str(j)) and (pick.is_empty() or _hits[k][j].past > pick.h.past): pick = {"k": k, "j": j, "h": _hits[k][j]}
		if pick.is_empty(): return moves
		if tries >= _cap or _spent(): _broke = true; return moves
		tries += 1; _it += 1
		var k: String = pick.k; var j: int = pick.j; var id := k + str(j); var run := _run_of(k, j); var best := _best_move(k, j, pick.h, tick[k], wide, strict, whole[k])
		if not best.has("mv"):
			if best.why == null: _broke = true; return moves
			_done[id] = true; _why[id] = best.why; var r := k + str(run); fails[r] = fails.get(r, 0) + 1
			# a run with the hand on the body whose RUN_FAILS deepest frames found no move is not tried further in this search
			if pick.h.hold == "body" and fails[r] >= RUN_FAILS and not moved.has(r):
				for x in range(run, n):
					if not _open(k, x): break
					if not _done.has(k + str(x)): _done[k + str(x)] = true; _why[k + str(x)] = "not tried: the %d deepest frames of its run found no move" % RUN_FAILS
			continue
		moved[k + str(run)] = true
		for x: Array in best.at: if not before.has(x[0]): before[x[0]] = {"fr": _m.frames[x[0]], "v": _levers(x[0])}
		Moves.apply(_m, _solve, k, best.mv, best.at); moves += 1
		for s: String in KS:
			var mo := Guard.arm_motion(_m, s, best.at[0][0] - 3, best.at[-1][0] + 5)
			for q in 2: for f in range(mo.lo, mo.hi + 1): whole[s].pops[q][f] = mo.pops[q][f]
		# the window changed: its frames may take a move again
		for x: Array in best.at: _read(x[0]); _done.erase(k + str(x[0]))
	return moves

func _put(s: Dictionary, from: Dictionary) -> void:
	for x in range(s.a, s.b + 1):
		_m.frames[x] = from[x].fr
		for k: String in KS: Moves.set_lever(_m, k, _m.f0 + x, from[x].v[k])
		_read(x)

## Runs of consecutive numbers with the same why in [[x, why]]: [{a, b, why}].
static func _runs(list: Array) -> Array:
	var out := []
	for x: Array in list:
		if out.size() and out[-1].b == x[0] - 1 and out[-1].why == x[1]: out[-1].b = x[0]
		else: out.append({"a": x[0], "b": x[0], "why": x[1]})
	return out

## Why QA `next` is worse than `base` for a span, or "": the compiler's rule, then any group but BODY, FACE and a hand's KEY that rose.
static func _worse_why(next: Dictionary, base: Dictionary) -> String:
	var held := {}; var was := {}
	for g: Dictionary in next.get("goals", []): if g.ok: held[g.name] = true
	for g: Dictionary in base.get("goals", []): if g.ok and not held.has(g.name): return "goal \"%s\" no longer holds" % g.name
	if not Verdict.no_worse(next, base): var v := Verdict.compare(next, base); return "QA worse (problems %d -> %d, summed severity %s -> %s)" % [v.problems[0], v.problems[1], JS.num(v.sev[0]), JS.num(v.sev[1])]
	for g: Dictionary in base.groups: was[Sev.key_of(g)] = g.get("severity", 0.0)
	for g: Dictionary in next.groups:
		if g.kind in OWN or (g.kind == "KEY" and (g.subject.begins_with("hand_l off its key") or g.subject.begins_with("hand_r off its key"))): continue
		var key := Sev.key_of(g)
		if g.get("severity", 0.0) > was.get(key, 0.0) + 0.01: return "%s %s %s" % [g.kind, g.subject, "worse" if was.has(key) else "new"]
	return ""

## The spans of frames moved since `before`, each kept only where QA is no worse with it: {spans, kept, qa}.
func _gate(before: Dictionary) -> Dictionary:
	var after := {}; var moved := before.keys(); var rest := []; var out := {"kept": [], "qa": null}; moved.sort()
	for x: int in moved: after[x] = {"fr": _m.frames[x], "v": _levers(x)}
	out.spans = _runs(moved.map(func(x: int) -> Array: return [x, ""])).map(func(s: Dictionary) -> Dictionary: return {"a": s.a, "b": s.b, "depth": [0.0, _deep_in(s.a, s.b)], "open": [0, _open_in(s.a, s.b)], "key": null, "undone": ""})
	for s: Dictionary in out.spans:
		_put(s, before); s.depth[0] = _deep_in(s.a, s.b); s.open[0] = _open_in(s.a, s.b); var was := Guard.key_off(_m, _keyed, s.a, s.b); _put(s, after); var now := Guard.key_off(_m, _keyed, s.a, s.b)
		# the keyed free hand the span pulls farthest off its key
		for q in now.size(): if s.key == null or now[q].d - was[q].d > s.key[1] - s.key[0] + EPS: s.key = [was[q].d, now[q].d]
		# a span that neither takes GAIN off its deepest hit nor clears a frame goes back without asking QA
		if s.depth[0] - s.depth[1] >= Moves.GAIN or s.open[1] < s.open[0]: rest.append(s)
	for s: Dictionary in out.spans: if not rest.any(func(r: Dictionary) -> bool: return is_same(r, s)): _put(s, before); s.undone = "the span's deepest hit did not drop %s mm and no frame cleared" % JS.num(Moves.GAIN * 1000.0)
	if rest.is_empty(): return out
	rest = Moves.ranked(rest, func(p: Dictionary, q: Dictionary) -> bool: return p.depth[0] > q.depth[0])
	for s: Dictionary in rest: _put(s, before)
	out.qa = _settle(rest, QaOf.qa_of(_m), before, after, out.kept)
	return out

## Puts `group` in where QA is no worse than `base` with it, else its halves on top of what stood; returns QA as it stands.
func _settle(group: Array, base: Dictionary, before: Dictionary, after: Dictionary, kept: Array) -> Dictionary:
	for s: Dictionary in group: _put(s, after)
	var q := QaOf.qa_of(_m); var no := _worse_why(q, base)
	if no == "": kept.append_array(group); return q
	for s: Dictionary in group: _put(s, before)
	if group.size() == 1: group[0].undone = no; return base
	var half := group.size() >> 1
	return _settle(group.slice(half), _settle(group.slice(0, half), base, before, after, kept), before, after, kept)

func _snap() -> Dictionary:
	var out := {"frames": _m.frames.duplicate(), "levers": []}
	for map: Dictionary in [_m.skin_push, _m.swivel, _m.fk_arm]: for k: String in KS: out.levers.append(map[k].duplicate())
	return out
func _back(sn: Dictionary) -> void:
	var i := 0
	for map: Dictionary in [_m.skin_push, _m.swivel, _m.fk_arm]: for k: String in KS: map[k] = sn.levers[i].duplicate(); i += 1
	for j in _m.frames.size(): _m.frames[j] = sn.frames[j]; _read(j)

## The moves round the hits, then the wider set on what they leave, gated together; where the gate takes a span of them back, the first moves
## alone are gated too, and the take keeps whichever QA reads no worse. strict: only moves that add no subject QA did not report.
func _attempt(strict: bool) -> Dictionary:
	var before := {}; _search(false, strict, before)
	var made := before.size() > 0; var first := _snap(); var first_before := before.duplicate(); var wider := made and _any_open() and _search(true, strict, before) > 0; var got := _gate(before)
	if wider and not _broke and got.spans.any(func(s: Dictionary) -> bool: return s.undone != ""):
		var both := _snap(); _back(first); var alone := _gate(first_before)
		if alone.kept.size() and (got.kept.is_empty() or not Verdict.no_worse(got.qa, alone.qa)): got = alone
		else: _back(both)
	return got

## The frames still past the limit, grouped by side and why: [{at, side, why, frames}], at most LEFT_MAX groups and one for the rest a side.
static func _left_of(list: Array) -> Array:
	var groups := {}; var out := []
	for x: Dictionary in list:
		var cm := _past.search(x.why); var why: String = _past.sub(x.why, " past the limit"); var g: Dictionary = groups.get_or_add(x.side + " " + why, {"side": x.side, "why": why, "frames": 0, "a": x.f, "b": x.f, "cm": 0.0})
		g.frames += 1; g.b = x.f; g.cm = maxf(g.cm, cm.get_string(1).to_float() if cm != null else 0.0)
	for side: String in KS:
		var mine := Moves.ranked(groups.values().filter(func(g: Dictionary) -> bool: return g.side == side), func(p: Dictionary, q: Dictionary) -> bool: return p.frames > q.frames or (p.frames == q.frames and p.a < q.a)); var rest := mine.slice(LEFT_MAX); mine = mine.slice(0, LEFT_MAX)
		if rest.size():
			var r := {"side": side, "why": "other reasons (%d more)" % rest.size(), "frames": 0, "a": rest[0].a, "b": rest[0].b, "cm": 0.0}
			for g: Dictionary in rest: r.frames += g.frames; r.a = mini(r.a, g.a); r.b = maxi(r.b, g.b)
			mine.append(r)
		for g: Dictionary in mine: out.append({"at": "f%d-f%d" % [g.a, g.b], "side": side, "why": "%s (up to %s cm)" % [g.why, JS.fixed(g.cm, 1)] if g.cm else g.why, "frames": g.frames})
	return out

## Why side k is still past the limit on index j.
func _why_left(k: String, j: int, spans: Array) -> String:
	var id := k + str(j); var undone := ""; var hold: String = _hits[k][j].hold
	for s: Dictionary in spans: if s.undone != "" and j >= s.a and j <= s.b: undone = s.undone
	if undone != "": return "undone: " + undone
	if not _done.has(id): return "the take's budget (%d moves tried or %d frames solved)" % [IT_TAKE, SOLVE_TAKE] if _spent() else "the move cap (%d for each run of frames with a hit)" % MAX_IT
	return ("no FK move (the arm out, the elbow bent) clears it within the limits" if hold == "fk" else "the hand stays on its target and no elbow turn clears it" if hold != "" else "no move clears it within the limits") + (": " + _why[id] if _why.has(id) else "")

static func self_repair(m: Motion) -> Variant:
	m.self_keys = []; var body := Body.body_for(m.sk); var r := new()
	if body == null: return null
	r._m = m; r._body = body
	return r._run()

func _run() -> Variant:
	var n := _m.frames.size(); var f0 := _m.f0
	for k: String in KS: _hits[k].resize(n)
	for j in n: _read(j)
	if not _any_open(): return null
	# a hand held on the other arm is on the body where that arm has no hit of its own
	for k: String in KS: _clock[k] = _clock_of(k, func(j: int) -> bool: return Hits.hand_on_body(_m, _body, j, k, not _open(_other(k), j)))
	var worst := _deep_in(0, n - 1); var known := {}
	for k: String in KS:
		_cap += MAX_IT * _runs(range(n).filter(func(j: int) -> bool: return _open(k, j)).map(func(j: int) -> Array: return [j, ""])).size()
		for h: Variant in _hits[k]: if h != null: for t: String in h.seen: known[t] = true
	_known = known; _keyed = Guard.keyed_hands(_m, _body)
	# QA reads a keyed free hand the repair moves off its key, and so does the gate
	_m.self_keys = _keyed.map(func(x: Dictionary) -> Dictionary: return {"j": x.j, "k": x.k, "t": x.t, "d0": x.d0})
	# where the gate takes every span back, the search again with only moves that add no subject, unless a search ran out of moves
	var start := _snap(); var chosen := _attempt(false)
	if not _broke and chosen.kept.is_empty() and chosen.spans.any(func(s: Dictionary) -> bool: return s.undone != ""):
		_back(start); var strict := _attempt(true)
		if strict.kept.size(): chosen = strict
		else: _back(start)
	var kept: Array = Moves.ranked(chosen.kept, func(p: Dictionary, q: Dictionary) -> bool: return p.a < q.a); var still := []; var off := Guard.key_off(_m, _keyed, 0, n - 1)
	for i in off.size(): _m.self_keys[i].d1 = off[i].d
	for k: String in KS: for j in n: if _open(k, j): still.append({"f": f0 + j, "side": k, "why": _why_left(k, j, chosen.spans)})
	var out := {"spans": kept.map(func(s: Dictionary) -> Dictionary:
		var row := {"at": "f%d-f%d" % [f0 + s.a, f0 + s.b], "depth": s.depth.map(Ease.round4)}
		if s.key != null: row.key = s.key.map(Ease.round4)
		return row), "depth": [Ease.round4(worst), Ease.round4(_deep_in(0, n - 1))], "iterations": _it}
	if still.size(): out.left = _left_of(still)
	out.how = "an arm left in the torso, hips, head or thigh moved out, deepest first: on its IK the wrist target out along the skin or the elbow turned, on FK the arm raised out from the body or the elbow bent; eased over the frames around; a span QA reads worse with gets its frames back"
	return out
