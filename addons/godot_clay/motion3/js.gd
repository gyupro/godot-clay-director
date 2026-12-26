extends RefCounted
## What the port needs from JavaScript to give the original's results: its rounding, number text, text hash and seeded noise.
## License: AGPL-3.0-or-later (godot_clay).

const U32 := 0xFFFFFFFF

## Math.round: halves go up, also below zero.
static func round_i(x: float) -> int: var whole := floorf(x); return int(whole) + (1 if x - whole >= 0.5 else 0)

## Rounded to `d` decimals as Math.round(x * 10^d) / 10^d.
static func round_to(x: float, d: int) -> float: var k := pow(10.0, d); var y := x * k; var whole := floorf(y); return (whole + 1.0 if y - whole >= 0.5 else whole) / k

static var _numbers := RegEx.create_from_string("\"(?:[^\"\\\\]|\\\\.)*\"|-?\\d+(?:\\.\\d+)?(?:[eE][+-]?\\d+)?")
## JSON.parse with every number to the last bit. Godot's own parser is off by one bit in half of the numbers with a fraction, and the least turn of two
## directions that agree already (a rig import, a refitted body) shows it. null for a text that is no JSON.
static func parse(source: String) -> Variant:
	var j := JSON.new()
	if j.parse(source) != OK: return null
	var list := PackedStringArray()
	for m: RegExMatch in _numbers.search_all(source): var t := m.get_string(); if t[0] != "\"": list.append(t)
	var at := [0]; var out: Variant = _with_numbers(j.data, list, at); return out if at[0] == list.size() else JSON.parse_string(source)
static func load_file(path: String) -> Variant: return parse(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
static func _with_numbers(v: Variant, list: PackedStringArray, at: Array) -> Variant:
	if v is Dictionary: for k: Variant in v: v[k] = _with_numbers(v[k], list, at)
	elif v is Array: for i in v.size(): v[i] = _with_numbers(v[i], list, at)
	elif v is float or v is int: at[0] += 1; return parse_number(list[at[0] - 1]) if at[0] <= list.size() else v
	return v
## What a * b is short of the product of the two.
static func _rest_of(a: float, b: float) -> float:
	var p := a * b; var c := 134217729.0 * a; var ah := c - (c - a); var al := a - ah; c = 134217729.0 * b; var bh := c - (c - b); var bl := b - bh; return ((ah * bh - p) + ah * bl + al * bh) + al * bl
## The number a decimal text stands for, to the last bit (up to 18 digits; longer ones as Godot reads them).
static func parse_number(t: String) -> float:
	var neg := t.begins_with("-"); var e := t.trim_prefix("-").to_lower().split("e"); var d := e[0].split("."); var digits := (d[0] + (d[1] if d.size() > 1 else "")).lstrip("0"); var k := (d[1].length() if d.size() > 1 else 0) - (int(e[1]) if e.size() > 1 else 0)
	if digits == "": return -0.0 if neg else 0.0
	if digits.length() > 18: var short := digits.rstrip("0"); k -= digits.length() - short.length(); digits = short
	if digits.length() > 18 or k > 300 or k < -22: return t.to_float()
	var m := digits.to_int(); var hi := float(m); var lo := float(m - int(hi)); var out := hi + lo
	if k < 0: var p := _ten(-k); out = hi * p + (_rest_of(hi, p) + lo * p)
	while k > 0: var p := _ten(mini(k, 22)); var q := hi / p; lo = (((hi - q * p) - _rest_of(q, p)) + lo) / p; hi = q; k -= 22; out = hi + lo
	return -out if neg else out
static func _ten(k: int) -> float:
	var p := 1.0
	for i in k: p *= 10.0
	return p

## A number as JavaScript prints it: the shortest digits, an exponent only below 1e-6 and from 1e21.
static func num(x: float) -> String:
	if not is_finite(x): return "NaN" if is_nan(x) else "Infinity" if x > 0.0 else "-Infinity"
	if x == floor(x) and absf(x) < 1e15: return str(int(x))
	var s := String.num_scientific(x)
	if not "e" in s: return _even(_shorter(s, "", absf(x)), absf(x))
	var e := s.get_slice("e", 1).to_int(); var m := _shorter(s.get_slice("e", 0), "e%d" % e, absf(x)); var sg := "-" if m.begins_with("-") else ""; m = m.trim_prefix("-")
	if e < -6 or e >= 21: return "%s%se%s%d" % [sg, m, "+" if e > 0 else "", e]
	var d := m.replace(".", "")
	return _even(sg + ("0." + "0".repeat(-e - 1) + d if e < 0 else d.rpad(e + 1, "0") if d.length() <= e + 1 else d.left(e + 1) + "." + d.substr(e + 1)), absf(x))

# Halfway between two shortest texts (large numbers with a half, a quarter, an eighth behind the point) JavaScript takes the even one.
static func _even(t: String, x: float) -> String:
	var n := t.length() - t.find(".") - 1
	if x < 562949953421312.0 / 8.0 or not "." in t or n > 4: return t
	var q := (x - floorf(x)) * _ten(n); var low := floorf(q); return t if q - low != 0.5 else t.left(-n) + str(int(low + fposmod(low, 2.0))).lpad(n, "0")

# Godot now and then writes a digit more than the number needs (11 of 20,000): the nearer of the two shorter ones that reads back as x, or t as it was.
static func _shorter(t: String, tail: String, x: float) -> String:
	var d := t.trim_prefix("-").replace(".", "").lstrip("0"); var n := t.length() - t.find(".") - 2
	if d.length() < 16 or d.length() > 17 or not "." in t or n < 1: return t
	var low := d.left(-1).to_int(); var up := 1 if d.right(1).to_int() >= 5 else 0
	for k: int in [low + up, low + 1 - up]:
		var s := str(k).lpad(n + 1, "0"); s = s.left(-n) + "." + s.right(n)
		if parse_number(s + tail) == x: return _shorter(("-" if t.begins_with("-") else "") + s.rstrip("0").trim_suffix("."), tail, x)
	return t

## A value as JSON.stringify prints it; fmt cuts it to the 60 characters an error message quotes, got reads it off a field ("undefined" when there is none).
static func json(v: Variant) -> String:
	if v is bool: return "true" if v else "false"
	if v is int or v is float: return num(v) if is_finite(v) else "null"
	if v is Vector3: return json([v.x, v.y, v.z])
	if v is Array: return "[%s]" % ",".join(PackedStringArray(v.map(json)))
	if v is Dictionary: return "{%s}" % ",".join(PackedStringArray(v.keys().map(func(k: Variant) -> String: return JSON.stringify(str(k)) + ":" + json(v[k]))))
	return JSON.stringify(v)
static func fmt(v: Variant) -> String: return json(v).left(60)
static func got(d: Variant, key: Variant) -> String: return fmt(d[key]) if d is Dictionary and d.has(key) else "undefined"
static func raw(d: Variant, key: Variant) -> String: return json(d[key]) if d is Dictionary and d.has(key) else "undefined"
## A value as a template string prints it; said reads it off a field.
static func said(d: Dictionary, key: Variant) -> String: return text(d[key]) if d.has(key) else "undefined"
## A list as JavaScript joins it: null and nothing are empty.
static func joined(v: Array, by: String) -> String: return by.join(PackedStringArray(v.map(func(x: Variant) -> String: return "" if x == null else text(x))))
static func text(v: Variant) -> String: return num(v) if v is int or v is float else "null" if v == null else joined(v, ",") if v is Array else "[object Object]" if v is Dictionary else str(v)

## x.toFixed(d): the nearest decimal to the number's own binary value (1.0345 lies a hair under it: "1.034"), the upper of two that are as near.
static func fixed(x: float, d: int) -> String:
	if not is_finite(x) or absf(x) >= 1e21: return num(x)
	var a := absf(x); var k := _ten(d); var y := a * k; var whole := floorf(y); var part := y - whole - 0.5
	if y >= 4503599627370496.0: return ("%." + str(d) + "f") % x
	if part > 0.0 or (part == 0.0 and _rest_of(a, k) >= 0.0): whole += 1.0
	var s := str(int(whole)); if d > 0: s = s.lpad(d + 1, "0"); s = s.left(-d) + "." + s.right(d)
	return "-" + s if x < 0.0 else s

## A 32-bit value back to the short decimal it was written as (0.9125 kept as 0.91250002).
static func f64(x: float) -> float: return String.num(x, 6).to_float()

## FNV-1a over UTF-16 code units.
static func fnv(text: String) -> int:
	var h := 2166136261
	for i in text.length():
		var u := text.unicode_at(i)
		if u > 0xFFFF:
			u -= 0x10000; h = ((h ^ (0xD800 + (u >> 10))) * 16777619) & U32; u = 0xDC00 + (u & 0x3FF)
		h = ((h ^ u) * 16777619) & U32
	return h

## One mulberry32 output for state a, 0..1.
static func mix(a: int) -> float:
	var t := ((a ^ (a >> 15)) * (a | 1)) & U32
	t = t ^ ((t + (((t ^ (t >> 7)) * (t | 61)) & U32)) & U32)
	return ((t ^ (t >> 14)) & U32) / 4294967296.0

## mulberry32 seeded by a text.
class Rng extends RefCounted:
	const Own := preload("res://addons/godot_clay/motion3/js.gd")
	var a: int
	func _init(text: String) -> void: a = Own.fnv(text)
	func next01() -> float: a = (a + 0x6d2b79f5) & 0xFFFFFFFF; return Own.mix(a)
	func next() -> float: return next01() * 2.0 - 1.0

## arr sorted by key(item), equal keys staying in order (Godot's own sort does not keep it).
static func sorted_by(arr: Array, key: Callable) -> Array:
	var rows := []
	for i in arr.size(): rows.append([key.call(arr[i]), i, arr[i]])
	rows.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0] or (p[0] == q[0] and p[1] < q[1]))
	return rows.map(func(r: Array) -> Variant: return r[2])

static func smoothstep01(x: float) -> float: return x * x * (3.0 - 2.0 * x)
## What JavaScript counts with when it is handed anything in place of a number: null is 0, true 1, a text its number or NaN, a list of one its item.
static func number(x: Variant) -> float:
	if x is float or x is int: return x
	if x == null: return 0.0
	if x is bool: return 1.0 if x else 0.0
	if x is String: var t: String = x.strip_edges(); return 0.0 if t == "" else t.to_float() if t.is_valid_float() else NAN
	if x is Array: return 0.0 if x.is_empty() else number(x[0]) if x.size() == 1 else NAN
	return NAN
## The first three of whatever stands for a vector, as numbers; what is not there is NaN.
static func numbers3(v: Variant) -> Array: return range(3).map(func(i: int) -> float: return number(v[i]) if v is Array and i < v.size() else NAN)
static func is_num(x: Variant) -> bool: return (x is float or x is int) and is_finite(x)
## A name with case, spaces, "_" and "-" left out.
static func squash(s: String) -> String: return s.to_lower().replace(" ", "").replace("_", "").replace("-", "").replace("\t", "").replace("\n", "")
static func is_int(x: Variant) -> bool: return is_num(x) and x == floor(x)
## [x, y, z] of three finite numbers.
static func is_vec3(v: Variant) -> bool: return v is Array and v.size() == 3 and v.all(is_num)
static func same(a: Variant, b: Variant) -> bool: return json(a) == json(b)
## What the original's `?.` and Object.entries read of a value of any kind: a field or null, the pairs, the list.
static func field(v: Variant, key: Variant) -> Variant: return v.get(key) if v is Dictionary else null
## Whether a value counts as there (`if (v)`): an empty list or object does, "", 0, NaN, false and null do not.
static func truthy(v: Variant) -> bool: return true if v is Dictionary or v is Array else false if v is float and is_nan(v) else true if v else false
static func has_field(v: Variant, key: Variant) -> bool: return truthy(field(v, key))
static func dict(v: Variant) -> Dictionary:
	if v is Dictionary: return v
	var out := {}
	if v is Array: for i in v.size(): out[str(i)] = v[i]
	return out
static func list(v: Variant) -> Array: return v if v is Array else []
