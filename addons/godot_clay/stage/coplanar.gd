extends RefCounted
## Faces that lie in each other: which thing has to come out on top, so that a strip shared by two of them does not sparkle.
## Ported from CozyClay 3.3.10: src/coplanar-depth.js.   License: AGPL-3.0-or-later (godot_clay).
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const ONE_PLANE := 1e-3
const GAP := 100.0 * 100.0 / (0.1 * 16777216.0)      # what a 24 bit depth picture tells apart 100 m away
const SAME_WAY := 0.9999
const LENS_FLOOR := 0.1
const EDGE := 1e-4
const MOST := 6
const AXES := ["x", "y", "z"]
# axis, side, where along it; flat: 2 x 2 and seen from both sides
const FACES := {"cube": [[0, 1, 0.5], [0, -1, -0.5], [1, 1, 1.0], [1, -1, 0.0], [2, 1, 0.5], [2, -1, -0.5]], "cylinder": [[1, 1, 1.0], [1, -1, 0.0]], "cone": [[1, -1, 0.0]], "plane": [[1, 1, 0.004], [1, -1, 0.004]]}

static func _dot(p: Array, q: Array) -> float: return p[0] * q[0] + p[1] * q[1] + p[2] * q[2]
static func _num(o: Dictionary, k: String, other: float) -> float: var v: Variant = o.get(k); return other if v == null else float(v) if v is float or v is int else NAN
## The flat faces of one thing in the world: {faces, min, max}, {} when it has none that count.
static func _faces(o: Variant) -> Dictionary:
	if not o is Dictionary: return {}
	var kind: Variant = o.get("renderer") if o.get("renderer") != null else o.get("kind"); if not kind is String or not FACES.has(kind) or JS.truthy(o.get("attach")) or JS.same(o.get("hidden"), true): return {}
	var x := _num(o, "rotX", 0.0) * M4.DEG; var y := _num(o, "rot", 0.0) * M4.DEG; var z := _num(o, "rotZ", 0.0) * M4.DEG; var a1 := V64.cs(x); var b1 := V64.sn(x); var c1 := V64.cs(y); var d1 := V64.sn(y); var e1 := V64.cs(z); var f1 := V64.sn(z)
	var axes := [[c1 * e1, a1 * f1 + b1 * e1 * d1, b1 * f1 - a1 * e1 * d1], [-c1 * f1, a1 * e1 - b1 * f1 * d1, b1 * e1 + a1 * f1 * d1], [d1, -b1 * c1, a1 * c1]]
	var size := [_num(o, "scaleX", 1.0), _num(o, "scaleY", 1.0), _num(o, "scaleZ", 1.0)]; var at := [_num(o, "x", 0.0), _num(o, "y", 0.0), _num(o, "z", 0.0)]
	if not (size + at + axes[0]).all(func(v: float) -> bool: return is_finite(v)): return {}
	var flat: bool = kind == "plane"; var half := [1.0, 0.0, 1.0] if flat else [0.5, 0.5, 0.5]; var out := []; var low := [INF, INF, INF]; var high := [-INF, -INF, -INF]
	for f: Array in FACES[kind]:
		var a: int = f[0]; var u := (a + 1) % 3; var v := (a + 2) % 3; var side: float = f[1] * (-1.0 if size[a] < 0.0 else 1.0); var c := [0.0, 0.0, 0.0]
		for i in 3:
			var here: float = f[2] if i == a else 0.0 if flat else [0.0, 0.5, 0.0][i]
			for k in 3: c[k] += axes[i][k] * here * size[i]
		out.append({"side": [a, f[1]], "n": axes[a].map(func(x: float) -> float: return x * side), "c": [c[0] + at[0], c[1] + at[1], c[2] + at[2]], "u": axes[u], "v": axes[v], "hu": half[u] * absf(size[u]), "hv": half[v] * absf(size[v])})
	for f: Dictionary in out: for k in 3: var reach: float = absf(f.u[k]) * f.hu + absf(f.v[k]) * f.hv; low[k] = minf(low[k], f.c[k] - reach); high[k] = maxf(high[k], f.c[k] + reach)
	return {"faces": out, "min": low, "max": high}
static func _over(a: Dictionary, b: Dictionary) -> bool:
	var rel := [b.c[0] - a.c[0], b.c[1] - a.c[1], b.c[2] - a.c[2]]
	for x: Array in [a.u, a.v, b.u, b.v]:
		if absf(_dot(x, rel)) >= absf(_dot(x, a.u)) * a.hu + absf(_dot(x, a.v)) * a.hv + (absf(_dot(x, b.u)) * b.hu + absf(_dot(x, b.v)) * b.hv) - EDGE: return false
	return true
static func _between(a: Dictionary, b: Dictionary) -> float: return _dot(a.n, [b.c[0] - a.c[0], b.c[1] - a.c[1], b.c[2] - a.c[2]])
static func _apart(a: Dictionary, b: Dictionary, gap: float) -> bool: return range(3).any(func(k: int) -> bool: return a.min[k] > b.max[k] + gap or b.min[k] > a.max[k] + gap)
## 1: b has to win, -1: a, 0: neither. met: the pairs of faces it is about are put in here.
static func _winner(a: Dictionary, b: Dictionary, met := []) -> int:
	var best := {}
	for fa: Dictionary in a.faces:
		for fb: Dictionary in b.faces:
			if _dot(fa.n, fb.n) <= SAME_WAY: continue
			var gap := _between(fa, fb); if absf(gap) > GAP or not _over(fa, fb): continue
			met.append([fa.side, fb.side]); if absf(gap) <= ONE_PLANE: return 1
			var side := 1 if gap > 0.0 else -1
			if not best.has(side) or fa.n[1] > best[side].up: best[side] = {"up": fa.n[1], "top": maxf(fa.c[1], fb.c[1])}
	if best.size() < 2: return best.keys()[0] if best.size() else 0
	var upper := 1 if best[1].up > best[-1].up else -1; return upper if best[upper].up > SAME_WAY and best[upper].top < LENS_FLOOR else 0
## {id: 1 to 6} of the things that have to win over another, and by how many steps. sides: {id: [[axis, 1 or -1], ..]} of the faces they win with is put in here.
static func ranks(objects: Array, sides := {}) -> Dictionary:
	var shapes := objects.map(_faces); var edges := []; var out := {}
	for j in range(1, objects.size()):
		for i in j:
			if shapes[i].is_empty() or shapes[j].is_empty() or _apart(shapes[i], shapes[j], GAP): continue
			var met := []; var side := _winner(shapes[i], shapes[j], met); if side == 0: continue
			edges.append([i, j] if side > 0 else [j, i]); for m: Array in met: sides.get_or_add(objects[j if side > 0 else i].id, []).append(m[1 if side > 0 else 0])
	var rank := []; rank.resize(objects.size()); rank.fill(0); var changed := edges.size() > 0
	while changed:
		changed = false
		for e: Array in edges:
			var next := mini(MOST, rank[e[0]] + 1); if next > rank[e[1]]: rank[e[1]] = next; changed = true
	for i in rank.size(): if rank[i] > 0: out[objects[i].id] = rank[i]
	return out
## The pairs that share a plane, named: [{a, b, planes: [{face: "tops", axis: "y", at: 1.05}]}].
static func conflicts(objects: Array) -> Array:
	var shapes := objects.map(_faces); var out := []
	for j in range(1, objects.size()):
		for i in j:
			var a: Dictionary = shapes[i]; var b: Dictionary = shapes[j]; if a.is_empty() or b.is_empty() or _apart(a, b, ONE_PLANE): continue
			var planes := []
			for fa: Dictionary in a.faces: for fb: Dictionary in b.faces: if _dot(fa.n, fb.n) > SAME_WAY and absf(_between(fa, fb)) <= ONE_PLANE and _over(fa, fb): planes.append(_named(fa))
			if planes.size(): out.append({"a": objects[i].id, "b": objects[j].id, "planes": planes})
	return out
static func _named(f: Dictionary) -> Dictionary:
	for k in 3:
		if absf(f.n[k]) > SAME_WAY:
			var sign := "+" if f.n[k] > 0.0 else "-"; return {"face": {"y+": "tops", "y-": "bottoms"}.get(AXES[k] + sign, "%s%s faces" % [sign, AXES[k]]), "axis": AXES[k], "at": JS.fixed(f.c[k], 4).to_float()}
	return {"face": "tilted faces", "axis": null, "at": JS.fixed(_dot(f.n, f.c), 4).to_float()}
