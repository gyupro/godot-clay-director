extends RefCounted
## Compiled specs by their id, so that an edit can name the spec it starts from. The most recently used 64 are kept, in memory. frames: "auto" is an intent
## the stored spec cannot carry (it holds the resolved number): the mark is kept beside the entry and get answers "auto" again, so a patch that adds keys
## past the old end extends the take. Ported from CozyClay 3.3.10 src/motion3/spec-store.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const SIZE := 64

var _entries := {}; var _most: int

func _init(most := SIZE) -> void: _most = maxi(1, most)

## Canonical JSON: object keys sorted at every level.
static func canonical(v: Variant) -> String:
	if v is Array: return "[%s]" % ",".join(PackedStringArray(v.map(canonical)))
	if not v is Dictionary: return JS.json(v)
	# (a key written as spec.frames = 1 is a StringName, and those sort apart from Strings)
	var keys: Array = v.keys().map(func(k: Variant) -> String: return str(k)); keys.sort(); return "{%s}" % ",".join(PackedStringArray(keys.map(func(k: Variant) -> String: return "%s:%s" % [JSON.stringify(str(k)), canonical(v[k])])))

## "spec-" and the first 12 hex digits of the FNV-1a 64-bit hash of the canonical JSON.
static func spec_id(spec: Variant) -> String:
	var h := -3750763034362895579                     # 0xcbf29ce484222325
	for b: int in canonical(spec).to_utf8_buffer(): h = (h ^ b) * 0x100000001b3
	return "spec-" + String.num_uint64(h, 16).lpad(16, "0").left(12)

func _touch(id: String, entry: Dictionary) -> Dictionary:
	_entries.erase(id); _entries[id] = entry
	while _entries.size() > _most: _entries.erase(_entries.keys()[0])
	return entry

## Remembers a compiled spec and answers its id. frames_auto: its length was resolved from "auto".
func put(spec: Dictionary, frames_auto := false) -> String:
	var id := spec_id(spec); var was: Dictionary = _entries.get(id, {}); _touch(id, was.merged({"spec": spec.duplicate(true), "auto": frames_auto or was.get("auto", false)}, true)); return id

## A copy of a remembered spec, or null.
func fetch(id: String) -> Variant:
	if not _entries.has(id): return null
	var e := _touch(id, _entries[id])
	if not e.has("spec"): return null
	var out: Dictionary = e.spec.duplicate(true)
	if e.auto: out.frames = "auto"
	return out

## The whole output parts of a compile ({groups, timeline, probes}), for a later report or comparison.
func keep_parts(id: String, parts: Dictionary) -> void: _touch(id, _entries.get(id, {}).merged({"parts": parts}, true))
func parts(id: String) -> Variant: return _touch(id, _entries[id]).get("parts") if _entries.has(id) else null
