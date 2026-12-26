extends RefCounted
## Names of shots, camera keys and waypoints. A list read from a file gets names made from what is in it, so that an old file is repaired the same way every
## time; something new gets one from the clock and a counter.   Ported from CozyClay 3.3.10: src/stable-items.js.
## License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
## A field that is there but holds nothing (an old document, retimed); a missing key otherwise stands for JavaScript's undefined.
const NOTHING := &"undefined"
static var _count := 1
## func(collection: String) -> String, what names something new. A comparison puts a counter here.
static var maker := Callable()

static func make(collection: String) -> String:
	if maker.is_valid(): return maker.call(collection)
	_count += 1; return "%s-%s-%d" % [collection, base36(int(Time.get_unix_time_from_system() * 1000.0)), _count - 1]
static func base36(n: int) -> String:
	var out := ""
	while n > 0: out = "0123456789abcdefghijklmnopqrstuvwxyz"[n % 36] + out; n /= 36
	return out if out != "" else "0"

static func canonical(v: Variant) -> String:
	if v is Array: return "[" + ",".join(PackedStringArray(v.map(canonical))) + "]"
	if v is StringName: return "undefined"
	if not v is Dictionary: return Rec.json(v)
	var keys: Array = v.keys().filter(func(k: Variant) -> bool: return str(k) != "id").map(func(k: Variant) -> String: return str(k)); keys.sort()
	return "{" + ",".join(PackedStringArray(keys.map(func(k: String) -> String: return Rec.quote(k) + ":" + canonical(v[k])))) + "}"
static func usable(id: Variant) -> bool: return id is String and Rec.trim(id) != ""

## The entries, each a copy with a name of its own; `taken` holds the names in use and gets the new ones.
static func normalize(entries: Variant, collection: String, taken := {}) -> Array:
	var counts := {}; var out := []
	for entry: Variant in JS.list(entries):
		var source: Dictionary = entry.duplicate() if entry is Dictionary else {}
		if usable(source.get("id")) and not taken.has(source.id): taken[source.id] = true; out.append(source); continue
		var base := "%s-%s" % [collection, base36(JS.fnv(canonical(source)))]; var n: int = counts.get(base, 0); counts[base] = n + 1; var id := base if n == 0 else "%s-%d" % [base, n + 1]
		while taken.has(id): n = counts[base]; counts[base] = n + 1; id = "%s-%d" % [base, n + 1]
		taken[id] = true; source["id"] = id; out.append(source)
	return out

static func unknown(collection: String, id: Variant) -> Dictionary: return {"error": "Unknown %s ID: %s" % [collection, JS.text(id)]}
## The list with one entry changed by update(entry), or {error}.
static func update(items: Variant, id: Variant, change: Callable, collection: String) -> Variant:
	if Rec.index(JS.list(items), id) < 0: return unknown(collection, id)
	return items.map(func(item: Dictionary) -> Dictionary: return change.call(item) if item.get("id") == id else item)
static func remove(items: Variant, id: Variant, collection: String) -> Variant:
	if Rec.index(JS.list(items), id) < 0: return unknown(collection, id)
	return items.filter(func(item: Dictionary) -> bool: return item.get("id") != id)
static func insert_before(items: Variant, id: Variant, one: Variant, collection: String) -> Variant:
	var at := Rec.index(JS.list(items), id)
	if at < 0: return unknown(collection, id)
	if not one is Dictionary or not usable(one.get("id")) or Rec.index(items, one.id) >= 0: return {"error": "Duplicate %s ID: %s" % [collection, JS.text(one.id) if one is Dictionary and one.get("id") != null else ""]}
	var out: Array = items.duplicate(); out.insert(at, one); return out
