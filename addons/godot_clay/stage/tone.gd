extends RefCounted
## The two tone curves three.js 0.187 (MIT) draws CozyClay's frames with, and the way back: which light comes out as a given colour of the picture.
## three lays the background and the haze over the finished colours, Godot runs its curve over everything; so a stage hands Godot the colour from before the curve.
## Colours are [r, g, b], linear; `exposure` is the stage's own.   License: AGPL-3.0-or-later (godot_clay).
const _IN := [[0.59719, 0.35458, 0.04823], [0.07600, 0.90834, 0.01566], [0.02840, 0.13383, 0.83777]]
const _OUT := [[1.60475, -0.53108, -0.07367], [-0.10208, 1.10813, -0.00605], [-0.00327, -0.07276, 1.07602]]
const START := 0.8 - 0.04
const DESATURATE := 0.15
const TOP := 0.9995                       # a colour at full scale has no light that gives it: this much is as near as it gets

static func _times(m: Array, c: Array) -> Array: return m.map(func(r: Array) -> float: return r[0] * c[0] + r[1] * c[1] + r[2] * c[2])
static func _solve(m: Array, c: Array) -> Array:
	var a: Array = m[0]; var b: Array = m[1]; var d: Array = m[2]; var p := [b[1] * d[2] - b[2] * d[1], a[2] * d[1] - a[1] * d[2], a[1] * b[2] - a[2] * b[1]]; var det: float = a[0] * p[0] + b[0] * p[1] + d[0] * p[2]
	var q := [b[2] * d[0] - b[0] * d[2], a[0] * d[2] - a[2] * d[0], a[2] * b[0] - a[0] * b[2]]; var r := [b[0] * d[1] - b[1] * d[0], a[1] * d[0] - a[0] * d[1], a[0] * b[1] - a[1] * b[0]]
	return [p, q, r].map(func(row: Array) -> float: return (row[0] * c[0] + row[1] * c[1] + row[2] * c[2]) / det)
## ACESFilmicToneMapping: the stock look of a frame.
static func aces(c: Array, exposure := 1.0) -> Array:
	return _times(_OUT, _times(_IN, c.map(func(v: float) -> float: return v * exposure / 0.6)).map(func(v: float) -> float: return (v * (v + 0.0245786) - 0.000090537) / (v * (0.983729 * v + 0.4329510) + 0.238081))).map(func(v: float) -> float: return clampf(v, 0.0, 1.0))
static func aces_back(c: Array, exposure := 1.0) -> Array:
	var fit := func(y: float) -> float: var a := 1.0 - 0.983729 * y; var b := 0.0245786 - 0.4329510 * y; return (-b + sqrt(maxf(0.0, b * b + 4.0 * a * (0.000090537 + 0.238081 * y)))) / (2.0 * a)
	return _solve(_IN, _solve(_OUT, c.map(func(v: float) -> float: return minf(v, TOP))).map(fit)).map(func(v: float) -> float: return v * 0.6 / exposure)
## NeutralToneMapping: under the "toon" finish.
static func neutral(c: Array, exposure := 1.0) -> Array:
	c = c.map(func(v: float) -> float: return v * exposure); var x: float = c.min(); var off := x - 6.25 * x * x if x < 0.08 else 0.04; c = c.map(func(v: float) -> float: return v - off); var peak: float = c.max(); if peak < START: return c
	var d := 1.0 - START; var top := 1.0 - d * d / (peak + d - START); var g := 1.0 - 1.0 / (DESATURATE * (peak - top) + 1.0); return c.map(func(v: float) -> float: return lerpf(v * top / peak, top, g))
static func neutral_back(c: Array, exposure := 1.0) -> Array:
	c = c.map(func(v: float) -> float: return minf(v, TOP)); var top: float = c.max()
	if top >= START: var d := 1.0 - START; var peak := d * d / (1.0 - top) - d + START; var g := 1.0 - 1.0 / (DESATURATE * (peak - top) + 1.0); c = c.map(func(v: float) -> float: return (v - top * g) / (1.0 - g) * peak / top)
	var x: float = c.min(); var off := sqrt(maxf(x, 0.0) / 6.25) - x if x < 0.04 else 0.04; return c.map(func(v: float) -> float: return (v + off) / exposure)
static func linear(c: float) -> float: return c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4)
static func hex(c: String) -> Array: return [linear(c.substr(1, 2).hex_to_int() / 255.0), linear(c.substr(3, 2).hex_to_int() / 255.0), linear(c.substr(5, 2).hex_to_int() / 255.0)]
