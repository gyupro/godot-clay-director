extends RefCounted
## What a motion spec may say, for whoever writes one: a topic's schema, a valid example and notes. The field lists come from schema/fields.gd, their types from
## schema/types.gd, channels from compiler/vocab.gd, the fixes from fix/index.gd, the skills from skills/info.gd; examples and notes from schema/topics.gd.
##   topic "essentials"      {topic, types: {<topic or shared shape>: type line}, skills: [{name, args (type line), needs, frames, adds}], notes}
##   other topic             {topic, schema (JSON Schema 2020-12 fragment), example, notes}
##   topic "skills"          {topic, skills: [{name, args, needs, frames, adds}]}; with a name {topic, name, schema (its args), example (a use entry), notes}
##   topic "examples"        {topic, examples: [{name, scene, spec}] (whole specs), notes}
## describe_many([{topic, name?}]) answers {topics, more?: [the asks that did not fit]}. An unknown topic or skill answers {"error": …}.
## own = false leaves out what this port added (OWN): then every answer is the original's, letter by letter.
## Ported from CozyClay 3.3.10 src/motion3/describe.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const Fields := preload("res://addons/godot_clay/motion3/schema/fields.gd")
const Types := preload("res://addons/godot_clay/motion3/schema/types.gd")
const Topics := preload("res://addons/godot_clay/motion3/schema/topics.gd")
const Brief := preload("res://addons/godot_clay/motion3/schema/brief.gd")
const Fix := preload("res://addons/godot_clay/motion3/fix/index.gd")
const Skills := preload("res://addons/godot_clay/motion3/skills/index.gd")
const Info := preload("res://addons/godot_clay/motion3/skills/info.gd")
const TOPICS := ["essentials", "spec", "skills", "anchors", "props", "objects", "checks", "goals", "probes", "channels", "refs", "fix", "examples", "fill"]
## Bytes of JSON several answers together may take: the original's 8 KiB receipt less its head.
const BUDGET := 8192 - 768
## Fields, a fix and a finger shape of ours, not CozyClay's.
const OWN := {
	"generators[i]": {"turnFrom": {"type": "number", "default": 0, "description": "m walked straight before the turn begins (ours, not CozyClay's)"}},
	"fix": {"easeGrip": {"oneOf": [{"type": "boolean"}, {"type": "integer", "minimum": 4, "maximum": 12}], "default": false, "description": "fingers close round what the hand takes over so many frames (true = 5) instead of in one (ours, not CozyClay's)"}},
	"fingers": ["rest"],
}
## The parts a first spec is written from: their fields also say what they mean in "essentials".
const MEANT := {"topics": ["objects", "channels"], "skills": ["reachGrip"]}
const SHALLOW := ["checks"]
const FIRST_SPEC_SKIP := ["flip", "hitReaction", "throwObject", "catchObject"]
const FIRST_SPEC_FIX_SKIP := ["ballistic", "spin"]
const WITH_SCHEMA := ["spec", "anchors", "props", "objects", "checks", "goals", "probes", "channels", "refs", "fix"]

## {type: object} with exactly those fields, each typed from `types`.
static func _object(fields: Array, types: Dictionary, table: String, required := [], own := true) -> Dictionary:
	var props := {}; var extra: Dictionary = OWN.get(table, {})
	for f: String in fields:
		if extra.has(f): continue
		if not types.has(f): push_error("describe: %s.%s has no type in schema/types.gd" % [table, f])
		props[f] = types.get(f, {})
	if own: props.merge(extra)
	var out := {"type": "object", "properties": props}; if required.size(): out.required = required
	out.additionalProperties = false; return out

static func _list(items: Dictionary, extra := {}) -> Dictionary: var out := {"type": "array", "items": items}; out.merge(extra, true); return out
static func _titled(title: String, o: Dictionary) -> Dictionary: var out := {"title": title}; out.merge(o, true); return out
static func _one_of(o: Dictionary, names: Array) -> Dictionary: o.oneOf = names.map(func(n: String) -> Dictionary: return {"required": [n]}); return o

static func _local_def(name: String, own: bool) -> Dictionary:
	if name == "key": return _object(Fields.KEY_FIELDS, Types.KEY_TYPES, "key", ["f", "set"], own)
	if name == "walk": return _object(Fields.WALK_FIELDS, Types.WALK_TYPES, "generators[i]", ["type", "f0"], own)
	var o := _object(Fields.USE_FIELDS, Types.USE_TYPES, "use", ["skill", "f0"], own); o.properties.skill = {"enum": Skills.SKILL_NAMES}; return o

## The schema with $schema and the $defs it (transitively) refers to.
static func _rooted(schema: Dictionary, own: bool) -> Dictionary:
	var defs := {}; var names: Array = Types.DEFS.keys() + ["key", "use", "walk"]; var more := true
	while more:
		more = false; var json := JS.json([schema, defs])
		for n: String in names: if not defs.has(n) and "\"#/$defs/%s\"" % n in json: defs[n] = Types.DEFS[n] if Types.DEFS.has(n) else _local_def(n, own); more = true
	var out := {"$schema": "https://json-schema.org/draft/2020-12/schema"}; out.merge(schema, true); if defs.size(): out["$defs"] = defs
	return out

static func _presets(own: bool) -> Array: return Vocab.FINGER_PRESETS.filter(func(p: String) -> bool: return own or not p in OWN.fingers)

static func _channel(ch: String, own: bool) -> Dictionary:
	var twin := ch.trim_suffix("_r") + "_l" if ch.ends_with("_r") else ch
	if twin != ch and (twin in Vocab.VEC_CHANNELS or twin in Vocab.NUM_CHANNELS or twin in Vocab.MAP_CHANNELS): return {"$ref": "#/properties/" + twin}
	if not Vocab.CHANNEL_DOCS.has(Vocab.family(ch)): push_error("describe: channel %s has no entry in CHANNEL_DOCS" % ch)
	var d: String = Vocab.CHANNEL_DOCS.get(Vocab.family(ch), ""); var r: Variant = Vocab.range_of(ch)
	if ch in Vocab.VEC_CHANNELS: return {"$ref": "#/$defs/vec3", "description": d}
	if ch in Vocab.MAP_CHANNELS: return {"type": "object", "propertyNames": {"enum": _presets(own)}, "additionalProperties": {"type": "number", "minimum": 0, "maximum": 1}}
	return {"type": "number", "minimum": r[0], "maximum": r[1], "description": r[2]} if r != null else {"type": "number", "description": d}

static func _schema(topic: String, own: bool, fix_keys := Fix.FIX_KEYS) -> Dictionary:
	match topic:
		"spec": return _object(Fields.SPEC_FIELDS, Types.SPEC_TYPES, "spec", ["schema", "frames"], own)
		"anchors":
			var kinds := []
			for kind: String in Fields.ANCHOR_FIELDS: var types := Types.ANCHOR_TYPES.duplicate(); types.kind = {"const": kind}; kinds.append(_object(["kind"] + Fields.ANCHOR_FIELDS[kind], types, "anchors (%s)" % kind, ["kind"] + Types.ANCHOR_REQUIRED.get(kind, []), own))
			return {"type": "object", "description": "name -> anchor", "additionalProperties": {"oneOf": kinds}}
		"props": return {"type": "object", "properties": {
			"props": {"type": "object", "description": "name -> prop", "additionalProperties": _object(Fields.PROP_FIELDS, Types.PROP_TYPES, "props", ["hand", "origin"], own)},
			"fits": _list(_object(Fields.FIT_FIELDS, Types.FIT_TYPES, "fits", ["side", "anchor", "effector"], own))}}
		"objects":
			var free := Types.OBJECT_TYPES.duplicate(); free.merge(Types.FREE_TYPES, true); var of := []
			for t: Array in [["hinge", Types.OBJECT_TYPES, ["pivot", "channel"]], ["carry", Types.OBJECT_TYPES, ["prop"]], ["switch", Types.OBJECT_TYPES, []], ["follow", Types.OBJECT_TYPES, ["follow"]], ["free", free, []]]:
				of.append(_titled(t[0], _object(Fields.OBJECT_FIELDS[t[0]], t[1], "objects (%s)" % t[0], t[2], own)))
			return {"type": "object", "description": "object or group id -> hinge, carry, switch, follow or free", "additionalProperties": {"oneOf": of}}
		"checks":
			var props := {}
			for f: String in Fields.CHECK_FIELDS: props[f] = _list(_object(Fields.CHECK_ENTRY_FIELDS[f], Types.CHECK_ENTRY_TYPES, "checks." + f, Types.CHECK_REQUIRED[f], own)) if Fields.CHECK_ENTRY_FIELDS.has(f) else Types.CHECKS_TYPES[f]
			return {"type": "object", "properties": props, "additionalProperties": false}
		"goals": return _list(_one_of(_object(Fields.GOAL_FIELDS, Types.GOAL_TYPES, "goals", ["name", "at"], own), ["near", "above", "moved", "still", "speed"]))
		"probes": return _list(_one_of(_object(Fields.PCOAT_FIELDS, Types.PCOAT_TYPES, "probes", ["name"], own), ["distance", "position"]), {"maxItems": 16})
		"channels":
			var chs := {}; for ch: String in Array(Vocab.VEC_CHANNELS) + Array(Vocab.NUM_CHANNELS) + Array(Vocab.MAP_CHANNELS): if not ch in Vocab.SKILL_CHANNELS: chs[ch] = _channel(ch, own)
			return {"type": "object", "description": "key.set: channel -> value", "properties": chs,
				"patternProperties": {"^w_.+_[lr]$": {"type": "number", "minimum": 0, "maximum": 1, "description": Vocab.range_of("w_a_l")[2]}, "_vis$": {"type": "number", "description": "shown > 0.5"}},
				"additionalProperties": {"type": "number", "description": "spec.channels, an object's or a check's when"}}
		"refs": return {"type": "string", "oneOf": Fields.REF_KINDS.map(func(k: String) -> Dictionary: return {"pattern": "^%s:" % k, "description": Types.REF_DOCS[k]})}
	return {"oneOf": [{"const": false}, _object(fix_keys, Types.FIX_TYPES, "fix", [], own)]}

## A skill's args as this engine takes them, or as the original does.
static func _args(name: String, own: bool) -> Dictionary:
	var out: Dictionary = Info.SKILLS[name].args.duplicate()
	if own: return out
	for a: String in OWN["generators[i]"]: out.erase(a)
	for a: String in out: if out[a].get("enum") == Vocab.FINGER_PRESETS: out[a] = out[a].merged({"enum": _presets(false)}, true)
	return out

static func _skill_args(name: String, own: bool) -> String:
	var args := _args(name, own); var req: Array = Info.SKILLS[name].get("required", [])
	return ", ".join(PackedStringArray(args.keys().map(func(a: String) -> String: return a + ("*" if a in req else "") + ("=" + JS.json(args[a].default) if args[a].has("default") else ""))))

static func _skill(name: String, own: bool) -> Dictionary:
	var info: Dictionary = Info.SKILLS[name]; var schema := {"type": "object", "properties": _args(name, own)}; if info.has("required"): schema.required = info.required
	schema.additionalProperties = false; var example := {"skill": name}; example.merge(info.example, true)
	return {"topic": "skills", "name": name, "schema": _rooted(schema, own), "example": example, "notes": ["needs: " + info.needs, "frames from f0: " + info.frames, "adds: " + "; ".join(PackedStringArray(info.adds))]}

## A shared shape whose fields are mostly a skill's args (walk, walkTo): its own fields and `...<skill> args`.
static func _shape_line(d: Dictionary, own: bool) -> String:
	var props: Dictionary = d.get("properties", {})
	for skill: String in Info.SKILLS:
		var args := _args(skill, own); var mine := {}; for k: String in props: if not args.has(k) or JS.json(args[k]) != JS.json(props[k]): mine[k] = props[k]
		if props.size() - mine.size() <= mine.size(): continue
		var without := args.keys().filter(func(a: String) -> bool: return not props.has(a)); var part := d.duplicate(); part.properties = mine
		var line := Brief.type_line(part); return line.trim_suffix("}") + ", ...%s args%s}" % [skill, " but " + ", ".join(PackedStringArray(without)) if without.size() else ""] if line.ends_with("}") else line
	return Brief.type_line(d) + (" (%s)" % d.description if d.has("description") else "")

## The spec schema with each field a topic spells ("topic anchors") named by that topic's type line: `anchors?: anchors`, `fits?: props.fits`.
static func _pointed(spec: Dictionary, own: bool) -> Dictionary:
	var ends := RegEx.create_from_string("\\btopic (\\w+)\\)?$"); var props := {}
	for f: String in spec.properties:
		var m := ends.search(str(spec.properties[f].get("description", ""))); var t := m.get_string(1) if m != null else ""; props[f] = spec.properties[f]
		if t in WITH_SCHEMA: props[f] = {"$ref": "#/types/" + (t if t == f and not _schema(t, own).get("properties", {}).has(f) else "%s.%s" % [t, f])}
	spec.properties = props; return spec

## Every topic's schema and every skill's args as one type line each, and the shared shapes they name.
static func _essentials(own: bool) -> Dictionary:
	var types := {}; var shared := {}
	for topic: String in TOPICS:
		if not topic in WITH_SCHEMA: continue
		var schema := _rooted(_pointed(_schema("spec", own), own) if topic == "spec" else _schema(topic, own, Fix.FIX_KEYS.filter(func(k: String) -> bool: return not k in FIRST_SPEC_FIX_SKIP)), own)
		var defs: Dictionary = schema.get("$defs", {}); schema.erase("$defs"); types[topic] = Brief.type_line(schema, {"means": topic in MEANT.topics, "depth": 1 if topic in SHALLOW else -1}); shared.merge(defs, true)
	# use.skill without the enum: the skills list below names them
	if shared.has("use"): shared.use = _object(Fields.USE_FIELDS, Types.USE_TYPES, "use", ["skill", "f0"], own)
	var skills := []
	for n: String in Skills.SKILL_NAMES:
		if n in FIRST_SPEC_SKIP: continue
		var info: Dictionary = Info.SKILLS[n]; skills.append({"name": n, "args": Brief.type_line({"type": "object", "properties": _args(n, own), "required": info.get("required", [])}, {"means": n in MEANT.skills}), "needs": info.needs, "frames": info.frames, "adds": info.adds})
	# the shared shapes a line names as a type (": vec3", "| frameSpan", "[ref, ref]")
	var more := true
	while more:
		more = false
		for name: String in shared:
			if not types.has(name) and RegEx.create_from_string("(?:[:|] |[\\[(])%s\\b" % name).search(JS.json([types, skills.map(func(k: Dictionary) -> String: return k.args)])) != null: types[name] = _shape_line(shared[name], own); more = true
	return {"topic": "essentials", "types": types, "skills": skills, "notes": Topics.NOTES.essentials}

## The answer for one topic (see the table above).
static func describe(topic: Variant, name: Variant = null, own := true) -> Dictionary:
	if not topic in TOPICS: return {"error": "MOTION_SPEC_INVALID: topic \"%s\" is not a describe topic%s (topics: %s)" % [JS.text(topic), Vocab.did_you_mean(JS.text(topic), TOPICS), ", ".join(PackedStringArray(TOPICS))]}
	var out := {}
	if topic == "essentials": out = _essentials(own)
	elif topic == "examples": out = {"topic": topic, "examples": Topics.SPEC_EXAMPLES, "notes": Topics.EXAMPLE_NOTES}
	elif topic == "fill": out = {"topic": topic, "notes": Topics.NOTES.fill}
	elif topic != "skills": out = {"topic": topic, "schema": _rooted(_schema(topic, own), own), "example": Topics.EXAMPLES[topic], "notes": Topics.NOTES[topic]}
	elif name == null: out = {"topic": topic, "skills": Skills.SKILL_NAMES.map(func(n: String) -> Dictionary: return {"name": n, "args": _skill_args(n, own), "needs": Info.SKILLS[n].needs, "frames": Info.SKILLS[n].frames, "adds": Info.SKILLS[n].adds})}
	elif not name in Skills.SKILL_NAMES: return {"error": "MOTION_SPEC_INVALID: skill \"%s\" is not a skill%s (skills: %s)" % [JS.text(name), Vocab.did_you_mean(JS.text(name), Skills.SKILL_NAMES), ", ".join(PackedStringArray(Skills.SKILL_NAMES))]}
	else: out = _skill(name, own)
	return out.duplicate(true)

static func _bytes(v: Variant) -> int: return JS.json(v).to_utf8_buffer().size()

## The answers in order while they fit BUDGET (the first always does), each ask once; the rest are named in `more` for another call.
static func describe_many(asks: Array, own := true) -> Dictionary:
	var seen := {}; var wanted := []; var topics := []
	for a: Dictionary in asks: var key := "%s %s" % [JS.text(a.get("topic")), JS.text(a.name) if a.get("name") != null else ""]; if not seen.has(key): seen[key] = true; wanted.append(a)
	for i in wanted.size():
		var answer := describe(wanted[i].get("topic"), wanted[i].get("name"), own); if answer.has("error"): return answer
		if topics.size() and _bytes({"topics": topics + [answer], "more": wanted.slice(i + 1)}) > BUDGET: return {"topics": topics, "more": wanted.slice(i)}
		topics.append(answer)
	return {"topics": topics}
