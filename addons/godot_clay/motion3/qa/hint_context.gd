extends RefCounted
## What every hint reads: the frames by absolute index, the keys of each channel and what drives a hand. A hint function takes this and an
## issue group and returns {cause: the spec element most responsible, hint: what to change, by how much and at which frame, fix?}, or null.
## Ported from CozyClay 3.3.10 src/motion3/qa/explain.js (AGPL-3.0-or-later).
## fix, for patch.gd: {channel, f, delta | value, hold?} | {path, delta | value} | {ops: func(user_spec) -> [op], candidates?: [ops]}.

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Own := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const SIDES := {"l": "Left", "r": "Right"}
const FILL := " (a MotionBricks fill key: patch the authored key at either end of this gap, or set fill: false; do not nudge fill keys by millimetres)"

var m: Motion
var sk: Sk
var spec: Dictionary
var index: Dictionary
var _table := {}

static func make(motion: Motion, of: Dictionary) -> Own:
	var x := Own.new(); x.m = motion; x.sk = motion.sk; x.spec = of; x.index = motion.sk.index
	for k: Dictionary in motion.keys:
		var step: Variant = k.get("step"); var from: Variant = k.get("src")
		for ch: String in k.get("set", {}): x._table.get_or_add(ch, []).append({"f": float(k.f), "src": from if from != null else "keys", "step": step is Array and ch in step, "fill": not not k.get("fill")})
	for ch: String in x._table: x._table[ch] = JS.sorted_by(x._table[ch], func(k: Dictionary) -> float: return k.f)
	return x

func rel(f: int) -> int: return clampi(f - m.f0, 0, m.frames.size() - 1)
func fr(f: int) -> Dictionary: return m.frames[rel(f)]
func at(f: int) -> PackedVector3Array: return m.frames[rel(f)].s.P
func joint(f: int, name: String) -> Vector3: return m.frames[rel(f)].s.P[index[name]]
func objects() -> Dictionary: return spec.get("objects", {})
func anchor(name: Variant) -> Variant: return spec.get("anchors", {}).get(name) if name is String and name != "" else null
func fix_of(name: String) -> Variant: var fix: Variant = spec.get("fix"); return fix.get(name) if fix is Dictionary else null
## The hand that holds prop `name`, or "".
func hand_of(name: Variant) -> String: var p: Variant = spec.get("props", {}).get(name); return str(p.get("hand", "")) if p is Dictionary else ""
func keys(ch: String) -> Array: return _table.get(ch, [])

## The keys of ch around f: {prev, next}, null where there is none.
func bracket(ch: String, f: float) -> Dictionary:
	var prev: Variant = null
	for k: Dictionary in keys(ch):
		if k.f <= f: prev = k
		else: return {"prev": prev, "next": k}
	return {"prev": prev, "next": null}

## The key of ch within `most` frames of f, the one before it first, or null.
func key_near(ch: String, f: float, most := 2.0) -> Variant:
	var b := bracket(ch, f)
	return b.prev if b.prev != null and f - b.prev.f <= most else b.next if b.next != null and b.next.f - f <= most else null

## "keys[12] f200 hand_r" when a key sits within 2 frames, else the two keys around f.
func cause(ch: String, f: float) -> String:
	var b := bracket(ch, f); var prev: Variant = b.prev; var next: Variant = b.next; var near: Variant = key_near(ch, f)
	if prev == null and next == null: return ch + " (not keyed)"
	if near != null: return "%s f%d %s%s" % [near.src, JS.round_i(near.f), ch, FILL if near.fill else ""]
	if next == null: return "%s held since %s f%d" % [ch, prev.src, JS.round_i(prev.f)]
	if prev == null: return "%s before %s f%d" % [ch, next.src, JS.round_i(next.f)]
	return "%s between %s f%d and %sf%d" % [ch, prev.src, JS.round_i(prev.f), "" if next.src == prev.src else next.src + " ", JS.round_i(next.f)]

## What drives hand k at frame f: {label, ch, anchor ("" for none), fit (its index, -1 for none)}: an anchor's weight, the hand target or the FK arm.
func hand(k: String, f: int) -> Dictionary:
	var c: Dictionary = fr(f).c; var best := {}
	if not c.get("armw_" + k, 0.0) > 0.5: return {"label": "arm %s (FK: aswing_%s/abend_%s, or armw_%s 1 and hand_%s)" % [k, k, k, k, k], "ch": "aswing_" + k, "anchor": "", "fit": -1}
	for ch: String in c: if ch.begins_with("w_") and ch.ends_with("_" + k) and ch.length() > 4 and c[ch] > 0.5 and (best.is_empty() or c[ch] > best.w): best = {"w": c[ch], "anchor": ch.substr(2, ch.length() - 4), "ch": ch}
	if best.is_empty(): return {"label": "hand_" + k, "ch": "hand_" + k, "anchor": "", "fit": -1}
	var fits: Array = spec.get("fits", []); var fit := -1
	for i in fits.size(): if fits[i].anchor == best.anchor and fits[i].side == k: fit = i; break
	return {"label": "anchor " + best.anchor, "ch": best.ch, "anchor": best.anchor, "fit": fit}
