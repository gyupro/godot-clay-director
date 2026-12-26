extends RefCounted
## What can be laid over an F-curve without touching its keys: Blender's eight curve modifiers. License: AGPL-3.0-or-later (godot_clay).
##
##   curve.modifiers.append(Modifier.made({"type": "cycles", "before": "repeat", "after": "mirror"})); curve.update()
##
## Every one has: mute, influence (0..1), from and to (frames, null = everywhere), blend_in and blend_out (frames from the ends of that range).
## Those that bend the time (cycles, stepped, limits in x) are asked from the last to the first, then the curve once, then those that change the value from
## the first to the last. Cycles and smooth need the curve itself and so work only as the first one, as in Blender; check() says it otherwise.
## The noise is made here: it is smooth, stays where it is and goes as far as Blender's, but it is not the same noise.

const ALL := {"type": "", "mute": false, "influence": 1.0, "from": null, "to": null, "blend_in": 0.0, "blend_out": 0.0}
const KINDS := {
	"generator": {"mode": "polynomial", "coefficients": [0.0, 1.0], "additive": false},          # c0 + c1 x + c2 x² ... | "factorised": (c0 x + c1)(c2 x + c3) ...
	"function": {"function": "sin", "amplitude": 1.0, "multiplier": 1.0, "offset": 0.0, "value_offset": 0.0, "additive": false},     # sin cos tan sqrt ln sinc
	"envelope": {"reference": 0.0, "low": -1.0, "high": 1.0, "points": []},                    # points: [frame, low, high]
	"cycles": {"before": "repeat", "after": "repeat", "count_before": 0, "count_after": 0},    # none repeat repeat_offset mirror; 0 = without end
	"noise": {"blend": "replace", "scale": 1.0, "strength": 1.0, "phase": 1.0, "offset": 0.0, "depth": 0, "lacunarity": 2.0, "roughness": 0.5},   # replace add subtract multiply
	"limits": {"min_x": null, "max_x": null, "min_y": null, "max_y": null},
	"stepped": {"step": 2.0, "offset": 0.0, "start": null, "end": null},
	"smooth": {"sigma": 0.33, "width": 6}}

static func made(m: Dictionary) -> Dictionary:
	var o := ALL.duplicate(true); o.merge(KINDS.get(m.get("type", ""), {}).duplicate(true), true); o.merge(m, true)
	if o.type == "envelope": o.points.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return o

static func check(m: Dictionary, place: int) -> Array:
	if not KINDS.has(m.type): return ["no modifier called \"%s\"" % m.type]
	var out := []; var one := func(key: String, of: Array) -> void: if not m[key] in of: out.append("modifier %s: no %s called \"%s\"" % [m.type, key, m[key]])
	if m.type in ["cycles", "smooth"] and place != 0: out.append("modifier %s works only as the first one" % m.type)
	match m.type:
		"stepped": if m.step <= 0.0: out.append("modifier stepped: a step above 0")
		"noise": one.call("blend", ["replace", "add", "subtract", "multiply"])
		"generator": one.call("mode", ["polynomial", "factorised"])
		"function": one.call("function", ["sin", "cos", "tan", "sqrt", "ln", "sinc"])
		"cycles": for k in ["before", "after"]: one.call(k, ["none", "repeat", "repeat_offset", "mirror"])
	return out

static func goes_round(m: Dictionary) -> bool:
	return m.type == "cycles" and not m.mute and m.influence == 1.0 and m.from == null and m.to == null and m.before in ["repeat", "repeat_offset"] and m.after in ["repeat", "repeat_offset"] and m.count_before == 0 and m.count_after == 0

## How much of it counts at a frame.
static func strength(m: Dictionary, t: float) -> float:
	if m.mute: return 0.0
	var s: float = m.influence
	if m.from != null:
		if t < m.from: return 0.0
		if m.blend_in > 0.0: s *= minf(1.0, (t - m.from) / m.blend_in)
	if m.to != null:
		if t > m.to: return 0.0
		if m.blend_out > 0.0: s *= minf(1.0, (m.to - t) / m.blend_out)
	return s

static func applied(curve: RefCounted, frame: float) -> float:
	var list: Array[Dictionary] = curve.modifiers; var t := frame; var lift := PackedFloat64Array(); lift.resize(list.size())
	for i in range(list.size() - 1, -1, -1):
		var s := strength(list[i], t)
		if s <= 0.0: continue
		var to := t
		match list[i].type:
			"cycles":
				if i == 0: var r := _cycle(curve, list[i], t); to = r[0]; lift[i] = r[1]
			"stepped": to = _step(list[i], t)
			"limits":
				if list[i].min_x != null: to = maxf(to, list[i].min_x)
				if list[i].max_x != null: to = minf(to, list[i].max_x)
		t = lerpf(t, to, s)
	var y: float = curve.plain(t)
	for i in list.size():
		var s := strength(list[i], t)
		if s <= 0.0: continue
		var m := list[i]; var to := y
		match m.type:
			"generator": to = _generate(m, t) + (y if m.additive else 0.0)
			"function": to = _function(m, t) + (y if m.additive else 0.0)
			"envelope": to = _envelope(m, t, y)
			"cycles": to = y + lift[i]
			"noise": to = _noisy(m, t, y)
			"limits":
				if m.min_y != null: to = maxf(to, m.min_y)
				if m.max_y != null: to = minf(to, m.max_y)
			"smooth": if i == 0: to = _smooth(curve, m, t)
		y = lerpf(y, to, s)
	return y

## [the frame of the curve that shows, what the value is lifted by].
static func _cycle(curve: RefCounted, m: Dictionary, t: float) -> Array:
	var a: float = curve.first(); var b: float = curve.last(); var span := b - a
	if span <= 0.0 or (t >= a and t <= b): return [t, 0.0]
	var after := t > b; var mode: String = m.after if after else m.before; var count: float = m.count_after if after else m.count_before; var far := (t - b) / span if after else (a - t) / span       # in whole curves past the end
	if mode == "none" or (count > 0.0 and far > count): return [t, 0.0]
	var whole := ceilf(far) - 1.0; var rest := far - whole       # 0 < rest <= 1: a joint shows the end of the curve that comes to it, not the start of the next
	var fwd := after != (mode == "mirror" and int(whole) % 2 == 0)
	return [a + rest * span if fwd else b - rest * span, (whole + 1.0) * (curve.keys[-1].value - curve.keys[0].value) * (1.0 if after else -1.0) if mode == "repeat_offset" else 0.0]

static func _step(m: Dictionary, t: float) -> float:
	if (m.start != null and t < m.start) or (m.end != null and t > m.end): return t
	return float(int((t - m.offset) / m.step)) * m.step + m.offset

static func _generate(m: Dictionary, t: float) -> float:
	var c: Array = m.coefficients; var y := 0.0
	if m.mode == "factorised":
		y = 1.0 if c else 0.0
		for i in range(0, c.size() - 1, 2): y *= c[i] * t + c[i + 1]
		return y
	for i in range(c.size() - 1, -1, -1): y = y * t + c[i]
	return y

## Where the function has no value, it gives 0 and nothing else.
static func _function(m: Dictionary, t: float) -> float:
	var x: float = m.multiplier * t + m.offset; var y := 0.0
	match m.function:
		"sin": y = sin(x)
		"cos": y = cos(x)
		"tan":
			if absf(cos(x)) < 1e-7: return 0.0
			y = tan(x)
		"sqrt":
			if x <= 0.0: return 0.0
			y = sqrt(x)
		"ln":
			if x <= 1.0: return 0.0
			y = log(x)
		"sinc": y = sin(PI * x) / (PI * x) if absf(x) > 1e-4 else 1.0
	return m.amplitude * y + m.value_offset

## The band reference + low .. reference + high is stretched to the band of the points around the frame.
static func _envelope(m: Dictionary, t: float, y: float) -> float:
	var p: Array = m.points
	if p.is_empty() or m.high == m.low: return y
	var a: Array = p[0]; var b: Array = p[0]
	if t >= p[-1][0]: a = p[-1]; b = a
	else: for i in p.size() - 1: if t >= p[i][0] and t < p[i + 1][0]: a = p[i]; b = p[i + 1]
	var f: float = (t - a[0]) / (b[0] - a[0]) if b[0] > a[0] else 0.0; var lo := lerpf(a[1], b[1], f); var hi := lerpf(a[2], b[2], f)
	return lo + (y - m.reference - m.low) / (m.high - m.low) * (hi - lo)

## The mean of the frames around under a bell curve of sigma x width frames, on whole frames; between them straight.
static func _smooth(curve: RefCounted, m: Dictionary, t: float) -> float:
	var f := floorf(t); var a := _bell(curve, m, f); return a if t == f else lerpf(a, _bell(curve, m, f + 1.0), t - f)

static func _bell(curve: RefCounted, m: Dictionary, f: float) -> float:
	var w := int(m.width); var s: float = m.sigma * w; var sum := 0.0; var all := 0.0
	if w < 1 or s <= 0.0: return curve.plain(f)
	for k in range(-w, w + 1): var g := exp(-k * k / (2.0 * s * s)); sum += g * curve.plain(f + k); all += g
	return sum / all

# ---- noise ----------------------------------------------------------------------------------------------------------
static func _noisy(m: Dictionary, t: float, y: float) -> float:
	var x: float = (t - m.offset) / (m.scale if m.scale != 0.0 else 1.0); var n := 0.0; var all := 0.0; var high := 1.0
	for k in int(m.depth) + 1: n += high * _wave(x, float(m.phase) + 17.31 * k); all += high; high *= m.roughness; x *= m.lacunarity
	n = (0.5 + n / all * 0.725) * m.strength
	match m.blend:
		"add": return y + n
		"subtract": return y - n
		"multiply": return y * n
	return y + n - 0.5 * m.strength

## Gradient noise on a grid of time and phase, within -0.7..0.7.
static func _wave(x: float, p: float) -> float:
	var i := floori(x); var j := floori(p); var u := x - i; var v := p - j; var a := u * u * u * (u * (u * 6.0 - 15.0) + 10.0); var b := v * v * v * (v * (v * 6.0 - 15.0) + 10.0)
	return lerpf(lerpf(_lean(i, j, u, v), _lean(i + 1, j, u - 1.0, v), a), lerpf(_lean(i, j + 1, u, v - 1.0), _lean(i + 1, j + 1, u - 1.0, v - 1.0), a), b)

static func _lean(i: int, j: int, u: float, v: float) -> float:
	var h := (i * 374761393 + j * 668265263) & 0xffffffff; h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff; h ^= h >> 16
	var angle := TAU * float(h & 0xffff) / 65536.0; return u * cos(angle) + v * sin(angle)
