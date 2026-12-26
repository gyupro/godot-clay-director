extends RefCounted
## What a take does frame by frame: "contact" (a hand or foot on an anchor, or a goal / contact check that names one there, 2 frames more on both sides),
## "flight" (both feet over 5 cm above the floor for 4 frames or more, 2 more on both sides), else "free". Key thinning reads it: free motion bears few keys.
## Ported from CozyClay 3.3.10 src/motion3/bricks/fill-density.js classifySpans, fill-spans.js floorAnkle, limbContact, fill-src.js isFillKey (AGPL-3.0-or-later).
## The rest of those files places keys for the AI model that fills between them and is not here.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const PAD := 2
const LIFT := 0.05
const FLIGHT_MIN := 4
static var _hand := RegEx.create_from_string("(?i)hand|wrist|finger|thumb|index|palm")
static var _foot := RegEx.create_from_string("(?i)foot|toe|ankle")
static var _left := RegEx.create_from_string("(?i)left")
static var _right := RegEx.create_from_string("(?i)right")
static var _on := RegEx.create_from_string("^w_.+_[lr]$")

## A key an AI fill wrote (src "fill" or "fill#..."), not a person's.
static func is_fill_key(k: Variant) -> bool: return k is Dictionary and k.get("src") is String and (k.src == "fill" or k.src.begins_with("fill#"))

## The ankle height of a foot on the floor in this take: the lowest foot target any of the keys sets, or null.
static func floor_ankle(keys: Array) -> Variant:
	var low: Variant = null
	for k: Variant in keys: for ch: String in ["foot_l", "foot_r"]:
		var v: Variant = JS.dict(JS.field(k, "set")).get(ch)
		if v is Array and v.size() > 1 and JS.is_num(v[1]) and (low == null or v[1] < low): low = v[1]
	return low

static func _up(baked: Dictionary, ch: String, f: int, over: float) -> bool: var t: Variant = baked.get(ch); return t is Array and t.size() > 1 and t[1] is PackedFloat64Array and f >= 0 and f < t[1].size() and t[1][f] > over

## Whether what a goal or check names is a limb in contact over frames a..b: any hand, or a foot that is off the floor there (on a support).
static func limb_contact(refs: Variant, span: Array, baked: Dictionary, ground: Variant) -> bool:
	var text := JS.json(refs if refs != null else "")
	if _hand.search(text) != null: return true
	if _foot.search(text) == null or ground == null: return false
	var l := _left.search(text) != null; var r := _right.search(text) != null; var sides := ["foot_l"] if l and not r else ["foot_r"] if r and not l else ["foot_l", "foot_r"]
	for f in range(maxi(0, ceili(span[0])), floori(span[1]) + 1): if sides.any(func(ch: String) -> bool: return _up(baked, ch, f, ground + LIFT)): return true
	return false

static func _range(at: Variant) -> Variant: return [at[0], at[1]] if at is Array and at.size() > 1 and JS.is_num(at[0]) and JS.is_num(at[1]) else [at, at] if JS.is_num(at) else null

## {kind: ["free" | "flight" | "contact", ...] frame by frame, spans: [{f0, f1, kind}]}. spec: with its goals and checks; baked: the compiled channels.
static func classify(spec: Dictionary, baked: Dictionary, frames: int) -> Dictionary:
	var kind := []; kind.resize(frames); kind.fill("free"); var ground: Variant = floor_ankle(JS.list(spec.get("keys")).filter(func(k: Variant) -> bool: return not is_fill_key(k)))
	if ground != null:
		var start := -1
		for f in frames + 1:
			var up := f < frames and _up(baked, "foot_l", f, ground + LIFT) and _up(baked, "foot_r", f, ground + LIFT)
			if up and start < 0: start = f
			if not up and start >= 0:
				if f - start >= FLIGHT_MIN: for g in range(maxi(0, start - PAD), mini(frames - 1, f - 1 + PAD) + 1): kind[g] = "flight"
				start = -1
	var contact := []
	for ch: String in baked: if _on.search(ch) != null and baked[ch] is PackedFloat64Array: for f in baked[ch].size(): if baked[ch][f] > 0.5: contact.append([f, f])
	for g: Variant in JS.list(spec.get("goals")): var r: Variant = _range(JS.field(g, "at")); if r != null and limb_contact([g.get("near"), g.get("above"), g.get("still")], r, baked, ground): contact.append(r)
	for c: Variant in JS.list(JS.dict(spec.get("checks")).get("contacts")): var r: Variant = _range(JS.field(c, "when")); if r != null and limb_contact(c.get("point"), r, baked, ground): contact.append(r)
	for r: Array in contact: for f in range(maxi(0, int(r[0]) - PAD), mini(frames - 1, int(r[1]) + PAD) + 1): kind[f] = "contact"
	var spans := []
	for f in frames:
		if spans.size() and spans[-1].kind == kind[f]: spans[-1].f1 = f
		else: spans.append({"f0": f, "f1": f, "kind": kind[f]})
	return {"kind": kind, "spans": spans}
