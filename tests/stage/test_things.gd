extends "res://tests/stage/lib.gd"
## The records of things (stage/things.gd, thing_look.gd, words.gd, made.gd, retired.gd, elements.gd, nfc.gd) against CozyClay's own.
##   godot --headless --path . -s res://tests/stage/test_things.gd -- ref=out/stage/things.json      License: AGPL-3.0-or-later (godot_clay).
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Look := preload("res://addons/godot_clay/stage/thing_look.gd")
const Words := preload("res://addons/godot_clay/stage/words.gd")
const Made := preload("res://addons/godot_clay/stage/made.gd")
const Retired := preload("res://addons/godot_clay/stage/retired.gd")
const El := preload("res://addons/godot_clay/stage/elements.gd")
const Nfc := preload("res://addons/godot_clay/stage/nfc.gd")
const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")

func nothing(d: Dictionary) -> Variant: return null if d.is_empty() else d
func run(name: String, a: Array) -> Variant:
	match name:
		"create": return nothing(Things.create(a[0], a[1], a[2], a[3]))
		"create_card": return nothing(Things.create_card(a[0], a[1], a[2]))
		"create_model": return nothing(Things.create_model(a[0], a[1], a[2]))
		"create_sculpt": return Things.create_sculpt(a[0], a[1], a[2])
		"options_of": return Things.options_of(a[0])
		"normalize": return Things.normalize(a[0])
		"retire": return Retired.retire(a[0])
		"load": return Things.load(a[0])
		"dump": return Things.dump(a[0])
		"patch_fields": return Things.patch_fields(a[0])
		"descendants": return Things.descendants(a[0], a[1]).map(func(o: Dictionary) -> String: return o.id)
		"support_height": return Things.support_height(a[0])
		"floor_box": return Things.floor_box(a[0])
		"translate_patch": return nothing(Things.translate_patch(a[0], a[1], a[2], a[3]))
		"rotate_patch": return nothing(Things.rotate_patch(a[0], a[1], a[2], a[3]))
		"scale_patch": return nothing(Things.scale_patch(a[0], a[1], a[2], a[3]))
		"screen_rotate_patch": return nothing(Things.screen_rotate_patch(a[0], a[1], a[2], a[3]))
		"in_front": return Things.in_front(a[0], a[1])
		"drop_to_surface": return nothing(Things.drop_to_surface(a[0], a[1], a[2]))
		"is_hidden": return Things.is_hidden(a[0], a[1], a[2])
		"light_shadows": return Look.shadows(a[0])
		"capped": return Look.capped(a[0])
		"cap_warnings": return Look.with_warnings({"affectedIds": a[1] if a[1] != null else a[0].map(func(o: Dictionary) -> String: return o.id), "warnings": [{"code": "X"}]}, a[0])
		"flicker": return Look.flicker(a[0], a[1], a[2], a[3])
		"remember_color": return Look.remember_color(a[0], a[1])
		"words": return Words.patch(a[0], a[1])
		"words_layout": return Words.layout(a[0]).merged({"solid": Words.is_solid(a[0])})
		"name_holder": return Made.name_holder(a[0], a[1], a[2])
		"taken_text": return Made.taken_text(a[0], a[1])
		"made_asked": return Made.asked(a[0])
		"nfc": return Nfc.of(a[0])
		"constants": return constants()
	return "no such call: " + name
func constants() -> Dictionary:
	var world := func(k: String) -> Dictionary: return Things.El.WORLDS[k]
	var pair := func(lo: Variant, hi: Variant) -> Dictionary: return {"min": lo, "max": hi}
	var xyz := func(x: float, y: float, z: float) -> Dictionary: return {"x": x, "y": y, "z": z}
	var limits := {"object.position": pair.call(xyz.call(-240.0, 0.0, -240.0), xyz.call(240.0, 240.0, 240.0)), "object.rotation": pair.call(xyz.call(-180.0, -180.0, -180.0), xyz.call(180.0, 180.0, 180.0)), "object.scale": pair.call(xyz.call(0.01, 0.01, 0.01), xyz.call(100.0, 100.0, 100.0))}
	for k: String in El.STAGE: limits["stage." + k] = pair.call(El.STAGE[k][0], El.STAGE[k][1])
	return {"materials": ClayLook.LOOKS.keys(), "finishes": ClayLook.FINISH_ROUGHNESS.keys(), "bones": Things.BONES, "menu": Things.menu(), "colors": Look.COLORS, "worlds": {"room": world.call("room"), "large": world.call("large")}, "lightCap": Look.LIGHT_CAP, "shadowCap": Look.SHADOW_CAP, "unit": Look.INTENSITY_SCALE, "limits": limits}

func _initialize() -> void:
	var ref := reference()
	for name: String in ref.calls: for i in ref.calls[name].size(): var c: Array = ref.calls[name][i]; check(name, "#%d %s: " % [i, JS.json(c[0]).left(160)], run(name, c[0]), c[1])
	for c: Dictionary in ref.chains:
		var now: Array = c.start
		for i: int in c.steps.size():
			var s: Array = c.steps[i]; var a: Array = s[1]; var next: Array = now
			match s[0]:
				"update": next = Things.update(now, a[0], a[1])
				"set_parent": next = Things.set_parent(now, a[0], a[1])
				"set_attach": next = Things.set_attach(now, a[0], a[1])
				"remove": next = Things.remove(now, a[0])
				"group": next = Things.group(now, a[0]).get("objects", now)
			var was := {}; var rows := []
			for o: Dictionary in now: was[o.id] = o
			for o: Dictionary in next: if not is_same(was.get(o.id), o): rows.append(o)
			check(c.name, "#%d %s %s: " % [i, s[0], JS.json(a).left(200)], [is_same(next, now), next.map(func(o: Dictionary) -> String: return o.id), rows], [s[2], s[3], s[4]]); now = next
	var rows: Array = ref.made.start; Made.hold(Made.new_ledger(rows)); var n := 0.0
	for i: int in ref.made.steps.size():
		var s: Dictionary = ref.made.steps[i]; n += 1.0; var id := Made.fresh_id("cube", rows); var next := rows.filter(func(r: Dictionary) -> bool: return s.gone == null or r.id != s.gone) + [{"id": id}.merged(s.more).merged({"v": n})]; var before := rows
		var after: Array = Made.acting_as(s.actor, func() -> Array: return Made.stamp(before, next)) if s.actor != null else Made.stamp(rows, next)
		if s.close != null: Made.turn_closed(s.close)
		check("made", "#%d: " % i, {"id": id, "after": after, "texts": after.map(func(r: Dictionary) -> String: return Made.say(r.get("made"))), "told": Made.told(after), "turn": Made.turn_number("t1")}, {"id": s.id, "after": s.after, "texts": s.texts, "told": s.told, "turn": s.turn}); rows = after
	finish("things")
