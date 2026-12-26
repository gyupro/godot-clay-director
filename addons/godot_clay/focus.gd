extends RefCounted
## Where a lens is sharp when nobody has said it: on the face that fills most of the picture, and it stays there until another one clearly counts for more; then the focus is pulled over, as a camera
## assistant does it. At a cut it is right at once.   AGPL-3.0-or-later (not in CozyClay)
##
##   Focus.track(cams, heads, cuts, faces) -> {"focus": PackedFloat32Array, metres along the view (0 = nobody to see: leave the lens as it is), "who": PackedStringArray}
##   cams: a frame {pos: [x, y, z], aim: [x, y, z], mm, roll}; heads: {who: [a frame: Vector3 or [x, y, z], the place between the eyes, or null]}; cuts: the first frames of the shots
##   faces, may be left out: {who: [a frame: the way the face looks, Vector3 or null]}; who shows the back of the head counts for less
##   aspect: the picture's height over its width.  Focus.focus_f(focus, mm, deep) -> the widest stop at which `deep` metres before and behind the focus are still sharp
const SWITCH := 5.0          # what another face has to gain, added up over the frames, before the focus goes over: twice as important for seven frames
const PULL := 10             # frames of a pull
const CALM := 1.5            # frames: the tremble of a measured head goes
const EDGE := 1.04           # a face that far out of the picture (1 = its edge) is not seen
const AWAY := 0.45           # what is left of a head's importance when it looks away from the lens

static func track(cams: Array, heads: Dictionary, cuts := [], faces := {}, aspect := 0.5625) -> Dictionary:
	var n := cams.size(); var focus := PackedFloat32Array(); var who := PackedStringArray(); focus.resize(n); who.resize(n); var starts := {0: true}
	for c: Variant in cuts: starts[int(c)] = true
	var a := 0
	while a < n:
		var b := a + 1
		while b < n and not starts.has(b): b += 1
		_shot(cams, heads, faces, aspect, a, b, focus, who); a = b
	return {"focus": focus, "who": who}

## The circle that a point `deep` behind the focus becomes on a 36 mm wide picture stays under 1/1000 of its width.
static func focus_f(focus: float, mm: float, deep: float) -> float:
	var m := mm * 0.001; return clampf(m * m * deep / (0.000036 * maxf(focus - m, 0.05) * (focus + deep)), 1.4, 22.0)

static func _v(p: Variant) -> Variant: return p if p == null or p is Vector3 else Vector3(p[0], p[1], p[2])

## [how much this face counts, its distance along the view]; null when it is not in the picture.
static func _seen(cam: Dictionary, head: Variant, way: Variant, aspect: float) -> Variant:
	if head == null: return null
	var pos: Vector3 = _v(cam.pos); var view := Basis.looking_at((_v(cam.aim) as Vector3) - pos) * Basis(Vector3.BACK, deg_to_rad(cam.get("roll", 0.0))); var p := ((_v(head) as Vector3) - pos) * view; var z := -p.z
	if z < 0.12: return null
	var k: float = cam.mm / 18.0 / z; var x := absf(p.x * k); var y := absf(p.y * k) / aspect
	if x > EDGE or y > EDGE: return null
	var counts := 1.0 / z * (1.0 - 0.45 * minf(x * x, 1.0)) * (1.0 - 0.2 * minf(y * y, 1.0))
	if way != null: counts *= lerpf(AWAY, 1.0, smoothstep(-0.3, 0.5, (_v(way) as Vector3).normalized().dot((pos - _v(head)).normalized())))
	return [counts, z]

static func _shot(cams: Array, heads: Dictionary, faces: Dictionary, aspect: float, a: int, b: int, focus: PackedFloat32Array, who: PackedStringArray) -> void:
	var ids := heads.keys(); ids.sort(); var m := ids.size(); var far := []; var cost := []          # cost of a face in a frame: how many times more the best one counts, as a logarithm; one who is not seen costs 3
	for f in range(a, b):
		var row := []; var z := []; var best := 0.0
		for id: String in ids:
			var h: Array = heads[id]; var w: Array = faces.get(id, []); var s: Variant = _seen(cams[f], h[f] if f < h.size() else null, w[f] if f < w.size() else null, aspect)
			row.append(0.0 if s == null else s[0]); z.append(null if s == null else s[1]); best = maxf(best, row[-1])
		far.append(z); cost.append(row.map(func(v: float) -> float: return minf(3.0, log(best / v)) if v > 0.0 else 3.0 if best > 0.0 else 0.0))
	if m == 0: return
	var sum: Array = cost[0].duplicate(); var back := []          # the cheapest way through the shot
	for f in range(1, b - a):
		var from := []; var next := []; var low := 0
		for i in m: if sum[i] < sum[low]: low = i
		for i in m: var stay: bool = sum[i] <= sum[low] + SWITCH; from.append(i if stay else low); next.append((sum[i] if stay else sum[low] + SWITCH) + cost[f][i])
		back.append(from); sum = next
	var on := 0
	for i in m: if sum[i] < sum[on]: on = i
	var path := PackedInt32Array(); path.resize(b - a)
	for f in range(b - a - 1, -1, -1):
		path[f] = on
		if f > 0: on = back[f - 1][on]
	var lines := {}          # each chosen face's distance through the whole shot, also where it is not seen for a while
	for i: int in path:
		if not lines.has(i): lines[i] = _calm(far.map(func(z: Array) -> Variant: return z[i]))
	if lines.values().all(func(l: PackedFloat32Array) -> bool: return l.is_empty()): return
	for f in b - a:
		var here: PackedFloat32Array = lines[path[f]]; var d := here[f] if here.size() else 0.0
		for g in range(maxi(1, f - PULL), mini(b - a, f + PULL + 1)):          # near a change: part of the way between the two
			if path[g] == path[g - 1] or absf(f - g + 0.5) > PULL * 0.5: continue
			var x: PackedFloat32Array = lines[path[g - 1]]; var y: PackedFloat32Array = lines[path[g]]
			if x.size() and y.size(): d = lerpf(x[f], y[f], smoothstep(0.0, 1.0, (f - g + 0.5) / PULL + 0.5))
			break
		focus[a + f] = d; who[a + f] = ids[path[f]]

## Without gaps and without tremble; empty when nothing is known.
static func _calm(v: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array(); var n := v.size(); var full := PackedFloat32Array(); full.resize(n); var last := -1
	for f in n:
		if v[f] == null: continue
		for g in range(last + 1, f): full[g] = v[f] if last < 0 else lerpf(full[last], v[f], float(g - last) / (f - last))
		full[f] = v[f]; last = f
	if last < 0: return out
	for g in range(last + 1, n): full[g] = full[last]
	for f in n:
		var s := 0.0; var w := 0.0
		for d in range(-5, 6): var g := mini(f, n - 1 - f) if absi(d) > mini(f, n - 1 - f) else absi(d); var e := exp(-0.5 * (d / CALM) ** 2) if g == absi(d) else 0.0; s += e * (full[f + d] if e > 0.0 else 0.0); w += e          # as far to one side as to the other
		out.append(s / w)
	return out
