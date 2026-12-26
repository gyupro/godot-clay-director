extends RefCounted
## Small helpers the auto-fixes share. Ported from CozyClay 3.3.10 src/motion3/fix/ease.js (AGPL-3.0-or-later).

static func round4(x: float) -> float: return floor(x * 1e4 + 0.5) / 1e4
static func smooth(t: float) -> float: return t * t * (3.0 - 2.0 * t)

## Every frame gets at least its neighbours' amount, eased out over w frames either side.
static func ease_around(values: PackedFloat64Array, w: int) -> PackedFloat64Array:
	var n := values.size(); var out := PackedFloat64Array(); out.resize(n)
	for i in n:
		if not values[i] > 0: continue
		for j in range(maxi(0, i - w - 1), mini(n - 1, i + w + 1) + 1): out[j] = maxf(out[j], values[i] * smooth(1.0 - absi(i - j) / (w + 1.0)))
	return out

## The same for vectors (a Vector3 or null per frame): the strongest nearby one, scaled down.
static func spread(v: Array, w: int) -> Array:
	var n := v.size(); var out := []; out.resize(n)
	for i in n:
		if v[i] == null: continue
		for j in range(maxi(0, i - w - 1), mini(n - 1, i + w + 1) + 1):
			var x: Vector3 = v[i] * smooth(1.0 - absi(i - j) / (w + 1.0))
			if out[j] == null or x.length() > out[j].length(): out[j] = x
	return out
