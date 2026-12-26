extends RefCounted
## What a thing remembers about how it was made, and the rule that an id belongs to one thing for as long as the scene is open: a removed one's id does not
## come back on another.   Ported from CozyClay 3.3.10: src/object-made.js.   License: AGPL-3.0-or-later (godot_clay).
## made: {by, turn?, motion?, prop?, card?} (who asked, in which turn, for which motion's stand-in, a copy of which card); note: what its maker said it is for.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Nfc := preload("res://addons/godot_clay/stage/nfc.gd")
const NOTE_MAX := 120
const TEXT_MAX := 80
static var acting: Variant = null              # {origin, turnId?} of the command that runs now
static var working: Variant = null             # {by, turnId} of the last caller that was not the user, until its turn closes
static var ledger: Variant = null              # {held: {id: true}, turns: {turn id: n}} of the open scene

static func _by(origin: Variant) -> String: return "unknown" if origin == null else "user" if origin is String and origin == "ui" else JS.text(origin)
## What fn does is a command of `actor` {origin, turnId?}.
static func acting_as(actor: Variant, fn: Callable) -> Variant:
	var was: Variant = acting; acting = actor
	if JS.has_field(actor, "origin") and not (actor.origin is String and actor.origin == "ui"): working = {"by": _by(actor.origin), "turnId": actor.get("turnId")}
	var out: Variant = fn.call(); acting = was; return out
static func user_acts() -> bool: return JS.field(acting, "origin") is String and acting.origin == "ui"
static func turn_closed(turn: Variant) -> void: if working != null and Rec.same(working.turnId, turn): working = null
static func turn_number(turn: Variant) -> Variant: return ledger.turns.get(turn) if ledger != null else null

static func new_ledger(objects := [], before: Variant = null) -> Dictionary:
	var held: Dictionary = before.held.duplicate() if before != null else {}
	for o: Variant in objects: if JS.has_field(o, "id"): held[o.id] = true
	return {"held": held, "turns": {}}
static func hold(next: Variant) -> void: ledger = next
static func release(gone: Variant) -> void: if is_same(ledger, gone): ledger = null
static func held(id: String) -> bool: return ledger != null and ledger.held.has(id)
## base, base-2, ...: the first that nothing in the scene has or ever had.
static func fresh_id(base: String, existing := []) -> String:
	var ids := {}; var id := base; var n := 2
	for o: Variant in existing: ids[Rec.id_of(o)] = true
	while ids.has(id) or held(id): id = "%s-%d" % [base, n]; n += 1
	return id

static func _text(v: Variant, most: int) -> Variant: var t := Rec.trim(v) if v is String else ""; return Rec.cut(t, most) if t != "" else null
## made and note as a stored record carries them; {} for one that has none.
static func fields(record: Variant) -> Dictionary:
	var made: Variant = JS.field(record, "made"); var out := {}
	if made is Dictionary:
		var kept := {"by": _text(made.get("by"), 16), "turn": float(made.turn) if JS.is_int(made.get("turn")) and made.turn > 0 and made.turn <= 9007199254740991 else null, "motion": _text(made.get("motion"), TEXT_MAX), "prop": _text(made.get("prop"), TEXT_MAX), "card": _text(made.get("card"), TEXT_MAX)}
		for k: String in kept.keys(): if kept[k] == null: kept.erase(k)
		if kept.size(): out.made = kept
	var note: Variant = _text(JS.field(record, "note"), NOTE_MAX); if note != null: out.note = note
	return out
static func _own_now(made: Dictionary) -> bool:
	return working != null and made.get("by") is String and made.by == working.by and Rec.same(made.get("turn"), turn_number(working.turnId) if JS.truthy(working.turnId) else null)
## "agent t3", "user", "agent t2 stand-in bench of <run>"; "" without one and for what the caller at work made itself in this turn.
static func say(made: Variant) -> String:
	if not made is Dictionary or _own_now(made): return ""
	var out := [JS.text(Rec.opt(made, "by", "unknown"))]
	if JS.truthy(made.get("turn")): out.append("t" + JS.text(made.turn))
	if JS.truthy(made.get("motion")): out.append("stand-in %s of %s" % [Rec.opt(made, "prop", "?"), made.motion])
	return Rec.cut(" ".join(PackedStringArray(out.filter(func(t: String) -> bool: return t != ""))), TEXT_MAX * 2)
static func told(rows: Array) -> Array:
	return rows.map(func(o: Variant) -> Variant:
		if not (o is Dictionary and o.get("made") is Dictionary and _own_now(o.made)): return o
		var rest: Dictionary = o.duplicate(); rest.erase("made"); return rest)
## made and note as a command that makes something asks for them.
static func asked(args: Variant) -> Dictionary:
	var made := {}; var out := {}
	for k: String in ["motion", "prop"]: var t: Variant = _text(JS.field(JS.field(args, "made"), k), TEXT_MAX); if t != null: made[k] = t
	if made.size(): out.made = made
	var note: Variant = _text(JS.field(args, "note"), NOTE_MAX); if note != null: out.note = note
	return out
static func _turn(turn: Variant, rows: Array) -> float:
	if not JS.truthy(turn) or ledger == null: return 0.0
	if not ledger.turns.has(turn): ledger.turns[turn] = 1.0 + (ledger.turns.values() + rows.map(func(o: Dictionary) -> float: return Rec.finite(o.get("made"), "turn", 0.0)) + [0.0]).max()
	return ledger.turns[turn]
## The rows a write leaves, each new one marked with who made it and in which turn when a command runs; every id joins the ledger.
static func stamp(before: Array, next: Array) -> Array:
	var had := {}; var out := next
	for o: Dictionary in before: had[o.get("id")] = true
	var bare := func(o: Dictionary) -> bool: return not had.has(o.get("id")) and not JS.has_field(o.get("made"), "by")
	if acting != null and next.any(bare):
		var by := _by(acting.get("origin")); var turn := _turn(acting.get("turnId"), before)
		out = next.map(func(o: Dictionary) -> Dictionary:
			if not bare.call(o): return o
			var row := o.duplicate(); row.erase("made"); row.erase("note"); row.made = ({"by": by, "turn": turn} if turn else {"by": by}).merged(JS.dict(o.get("made")), true)
			if o.has("note"): row.note = o.note
			return row)
	if ledger != null: for o: Dictionary in out: ledger.held[o.get("id")] = true
	return out
static func without(o: Variant) -> Variant:
	if not (o is Dictionary and (o.has("made") or o.has("note"))): return o
	var rest: Dictionary = o.duplicate(); rest.erase("made"); rest.erase("note"); return rest

static var _run := RegEx.create_from_string("[^\\p{L}\\p{N}_]+")
static func _plain(name: Variant) -> String: return "" if name == null else Rec.trim(Nfc.of(JS.text(name)))
## A name as tools take it: every run of anything but letters, digits and _ is one _ ("Table 1" and "Table_1" are the same).
static func handle(name: Variant) -> String: return _run.sub(_plain(name), "_", true).lstrip("_").rstrip("_")
## The other thing a name would be taken for, or null.
static func name_holder(rows: Array, name: Variant, self_id: Variant = null) -> Variant:
	var exact := _plain(name); var own := handle(name)
	for o: Dictionary in rows: if not (self_id is String and o.get("id") is String and o.id == self_id) and (_plain(o.get("name")) == exact or (own != "" and handle(o.get("name")) == own)): return o
	return null
static func taken_text(name: Variant, holder: Dictionary) -> String:
	return "The name \"%s\" is taken: %s is named \"%s\"%s; give another name or rename that one." % [Rec.cut(JS.text(name), 60), holder.id, Rec.cut(JS.text(holder.name), 60), "" if _plain(JS.text(holder.name)) == _plain(JS.text(name)) else " (the same but for spaces and marks)"]
