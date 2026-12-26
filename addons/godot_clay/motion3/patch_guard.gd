extends RefCounted
## Two looks at a patch before it is compiled: too_broad says when it changes too much at once to tell what helped (more than 6 operations, or anchors or fix
## together with keys), and small_key tells a small move of one key (under 3 cm, 5 degrees, 0.1 on a pole or an arm's weight).
## Ported from CozyClay 3.3.10 src/motion3/patch-guard.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Spans := preload("res://addons/godot_clay/motion3/spans.gd")
const Thin := preload("res://addons/godot_clay/motion3/thin.gd")
const MAX_OPS := 6
const POSITION := 0.03
const ANGLE := 5.0
const POLE := 0.1
const WEIGHT := 0.1

static func _head(op: Variant) -> String: var p: Variant = JS.field(op, "path"); var parts := (JS.text(p) if p != null else "").split("/"); return parts[1] if parts.size() > 1 else ""

## The note for a patch (a list of JSON patch operations), or null.
static func too_broad(patch: Variant) -> Variant:
	if not patch is Array: return null
	var heads: Array = patch.map(_head); var mixed := ["anchors", "fix"].filter(func(h: String) -> bool: return h in heads) if "keys" in heads else []; var why := PackedStringArray()
	if patch.size() > MAX_OPS: why.append("%d ops" % patch.size())
	if mixed.size(): why.append("/%s mixed with key edits" % " and /".join(PackedStringArray(mixed)))
	return "PATCH_TOO_BROAD %s: applied, but a fix touches only the key and channel the group's cause names, at most 2 ops per round; anchors or fix changes go in their own round" % "; ".join(why) if why.size() else null

static func _small(ch: String, a: Variant, b: Variant) -> bool:
	if a is Array and b is Array and a.size() == b.size() and a.all(JS.is_num) and b.all(JS.is_num): return Thin.dist(a, b) < (POLE if ch.begins_with("knee_") or ch.begins_with("elbow_") else POSITION)
	return JS.is_num(a) and JS.is_num(b) and absf(a - b) < (WEIGHT if ch.begins_with("armw_") else ANGLE)
static func _with(d: Dictionary, key: String, v: Variant) -> Dictionary: var out := d.duplicate(); out[key] = v; return out

## True when `after` differs from `before` only in the channels of one key of a person's, each by a little.
static func small_key(before: Variant, after: Variant) -> bool:
	if not JS.field(before, "keys") is Array or not JS.field(after, "keys") is Array: return false
	var ka: Array = before["keys"]; var kb: Array = after["keys"]; var changed := []
	if ka.size() != kb.size() or not JS.same(_with(before, "keys", 0), _with(after, "keys", 0)): return false
	for i in ka.size(): if not JS.same(ka[i], kb[i]): changed.append([ka[i], kb[i]])
	if changed.size() != 1: return false
	var a: Variant = changed[0][0]; var b: Variant = changed[0][1]; if not a is Dictionary or not b is Dictionary: return false
	var sa := JS.dict(a.get("set")); var sb := JS.dict(b.get("set"))
	if Spans.is_fill_key(a) or not JS.same(_with(a, "set", 0), _with(b, "set", 0)): return false
	return sa.merged(sb).keys().all(func(ch: String) -> bool: return sa.has(ch) and sb.has(ch) and (JS.same(sa[ch], sb[ch]) or _small(ch, sa[ch], sb[ch])))

## {kept, keys, note} when a small patch on one key keeps the fill keys beside it, else null (only a spec with AI fill keys has any).
static func kept_fill(before: Variant, after: Variant) -> Variant:
	var fill := JS.list(JS.field(after, "keys")).filter(Spans.is_fill_key)
	return {"kept": true, "keys": fill.size(), "note": "a small patch on one authored key keeps the fill keys beside it (no re-fill)"} if fill.size() and small_key(before, after) else null
