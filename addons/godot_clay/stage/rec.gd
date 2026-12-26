extends RefCounted
## What the records of a scene need from JavaScript beyond motion3/js.gd: a field that is not there against one that is null, text as JSON writes it, what trim
## and slice cut.  A record is a Dictionary with the original's keys in the original's order; `null` is null, a key that is missing is undefined.
## License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")

## Number(d[key]): NaN when there is no such field.
static func num(d: Variant, key: Variant) -> float: return JS.number(d[key]) if d is Dictionary and d.has(key) else NAN
## typeof d[key] === "number" and finite, or `other`.
static func finite(d: Variant, key: Variant, other: float) -> float: return float(d[key]) if d is Dictionary and JS.is_num(d.get(key)) else other
static func opt(d: Dictionary, key: Variant, other: Variant) -> Variant: var v: Variant = d.get(key); return other if v == null else v
static func text(v: Variant) -> bool: return v is String and v != ""
## Math.min(hi, Math.max(lo, x)), which leaves NaN alone.
static func clampn(x: float, lo: float, hi: float) -> float: return x if is_nan(x) else clampf(x, lo, hi)
static func id_of(d: Variant) -> Variant: return d.get("id") if d is Dictionary else null
static func find(rows: Array, id: Variant) -> Variant:
	for row: Variant in rows: if row is Dictionary and row.get("id") is String and row.id == id: return row
	return null
## Every row under its id, the first of two that share one, as find() answers.
static func by_id(rows: Array) -> Dictionary:
	var out := {}
	for row: Variant in rows: if row is Dictionary and row.get("id") is String and not out.has(row.id): out[row.id] = row
	return out
static func index(rows: Array, id: Variant) -> int:
	for i in rows.size(): if rows[i] is Dictionary and rows[i].get("id") is String and rows[i].id == id: return i
	return -1

## JSON.stringify.
static func quote(s: String) -> String:
	var out := ""; var plain := true
	for i in s.length(): var c := s.unicode_at(i); if c < 32 or c == 34 or c == 92: plain = false; break
	if plain: return "\"" + s + "\""
	for i in s.length():
		var c := s.unicode_at(i)
		match c:
			34: out += "\\\""
			92: out += "\\\\"
			8: out += "\\b"
			12: out += "\\f"
			10: out += "\\n"
			13: out += "\\r"
			9: out += "\\t"
			_: out += "\\u%04x" % c if c < 32 else String.chr(c)
	return "\"" + out + "\""
static func json(v: Variant) -> String:
	if v is String: return quote(v)
	if v is float or v is int: return JS.num(v) if is_finite(v) else "null"
	if v is bool: return "true" if v else "false"
	if v == null: return "null"
	if v is Array: return "[" + ",".join(PackedStringArray(v.map(json))) + "]"
	if v is Dictionary: return "{" + ",".join(PackedStringArray(v.keys().map(func(k: Variant) -> String: return quote(str(k)) + ":" + json(v[k])))) + "}"
	return JSON.stringify(v)
## The same for a field, "undefined" when it is not there: what a refusal quotes.
static func raw(d: Variant, key: Variant) -> String: return json(d[key]) if d is Dictionary and d.has(key) else "undefined"
## Whether two records say the same, as json(a) == json(b) would find (keys in order, 1 and 1.0 alike), without writing either: what both share is not looked at
## again and the first difference ends it, so a scene of many things is not written out for each command.
static func same(a: Variant, b: Variant) -> bool:
	if is_same(a, b): return true
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size(): return false
		var ka: Array = a.keys(); var kb: Array = b.keys()
		for i in ka.size(): if str(ka[i]) != str(kb[i]) or not same(a[ka[i]], b[kb[i]]): return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size(): return false
		for i in a.size(): if not same(a[i], b[i]): return false
		return true
	if a is String and b is String: return a == b
	return json(a) == json(b)

const BLANK := " \t\n\u000b\u000c\r\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000\ufeff"
static func trim(s: String) -> String: return s.lstrip(BLANK).rstrip(BLANK)
## How many units JavaScript counts in a text (two for a character past U+FFFF).
static func units(s: String) -> int:
	var n := s.length()
	for i in s.length(): if s.unicode_at(i) > 0xFFFF: n += 1
	return n
## s.slice(0, most); a character that the cut goes through is left out.
static func cut(s: String, most: int) -> String:
	if s.length() * 2 <= most or units(s) <= most: return s
	var n := 0
	for i in s.length():
		n += 2 if s.unicode_at(i) > 0xFFFF else 1
		if n > most: return s.left(i)
	return s

static var _short := RegEx.create_from_string("^#?([0-9a-fA-F]{3})$")
static var _long := RegEx.create_from_string("^#?([0-9a-fA-F]{6})$")
## "#rgb" or "#rrggbb" in any case, with or without the "#", as "#rrggbb"; "" when it is no colour.
static func hex(v: Variant) -> String:
	if not v is String: return ""
	var t := trim(v); if t.length() > 7: return ""
	var m := _short.search(t)
	if m: var d := m.get_string(1).to_lower(); return "#" + d[0] + d[0] + d[1] + d[1] + d[2] + d[2]
	m = _long.search(t); return "#" + m.get_string(1).to_lower() if m else ""

## Four decimals, without a zero below zero.
static func tidy(x: float) -> float: var r := JS.round_to(x, 4); return 0.0 if r == 0.0 else r
static var _whole := RegEx.create_from_string("^(0|[1-9][0-9]{0,9})\\z")
## The keys of an object in the order JavaScript walks them: whole numbers first, rising.
static func js_keys(d: Dictionary) -> Array:
	var low := []; var rest := []
	for k: Variant in d: (low if _whole.search(str(k)) else rest).append(k)
	low.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a).to_int() < str(b).to_int()); return low + rest
static func swap_first(s: String, what: String, by: String) -> String: var i := s.find(what); return s if i < 0 else s.left(i) + by + s.substr(i + what.length())

static var _token := RegEx.create_from_string("[ \\t\\n\\r]+|\"(?:[^\"\\\\\\x00-\\x1f]|\\\\(?:[\"\\\\/bfnrt]|u[0-9a-fA-F]{4}))*+\"|-?(?:0|[1-9][0-9]*)(?:\\.[0-9]+)?(?:[eE][+-]?[0-9]+)?|true|false|null|[\\[\\]{}:,]")
## Whether JSON.parse takes a text; Godot's own parser also takes commas too many and the like.
static func is_json(t: String) -> bool:
	var at := 0; var open := []; var want := "v"         # v: a value; k: a key; ":"; ",": a comma or the end; a value or key that may be missing: V, K
	for m: RegExMatch in _token.search_all(t):
		if m.get_start() != at: return false
		at = m.get_end(); var s := m.get_string(); var c := s[0]
		if c in " \t\n\r": continue
		if c in "]}":
			if open.is_empty() or open[-1] != ("[" if c == "]" else "{") or not want in ([",", "V"] if c == "]" else [",", "K"]): return false
			open.pop_back(); want = "," if open.size() else "end"
		elif c == ",":
			if want != ",": return false
			want = "v" if open[-1] == "[" else "k"
		elif c == ":":
			if want != ":": return false
			want = "v"
		elif want in "kK":
			if c != "\"": return false
			want = ":"
		elif not want in ["v", "V"]: return false
		elif c in "[{": open.append(c); want = "V" if c == "[" else "K"
		else: want = "," if open.size() else "end"
	return at == t.length() and want == "end"
