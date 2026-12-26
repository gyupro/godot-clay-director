extends RefCounted
## The motion compiler's front door: a request in, a take out, and that take on figures.
## License: AGPL-3.0-or-later (godot_clay); a port of CozyClay 3.3.10's motion.compile.
##
##   const Motion3 := preload("res://addons/godot_clay/motion3/clay_motion3.gd")
##   var r := Motion3.compile({"spec": {...}, "scene": [...]})           # or Motion3.compile_file("res://shot.json")
##   if r.has("error"): print(r.error)                                   # what is wrong with the spec, line by line, with the paths of the fields
##   print(Motion3.summary(r))
##   Motion3.store("res://shot.take", {"spec": {...}})                   # compiled to be kept, and written: this one thins the keys (below)
##
## A request: {spec, scene?, model? ("x-bot-tpose"; "y-bot-tpose"; an imported rig's id: player.gd import_character), size? (the body's size, 1: the rig's own),
## placement? {position, yaw} (where the character stands: the spec is written in world space and the take in the character's own), probes?, checks?, lenient?,
## repair? (true, or {rounds 1..8, limitMs, hintLimitMs}: repair.gd tries the patches QA offers and keeps what makes the motion better; `repaired` is the spec then;
## false: never. A take that is to be kept is repaired without being asked, below)}.
## install? (as motion.compile has it: true, "ifClean", or false / "never", the default here: only compiled and measured. A take that is to be kept is repaired
## first, 2 rounds, or 1 when there is one already (`over`), unless `repair` says otherwise or the compile is lenient; `repair` tells what that did. Then it is thinned:
## thin.gd takes out the free keys QA does not miss, `thinned` says which and how far the motion moved by it, and "thin": false keeps every key. "ifClean" asks
## whether the take is better than `over`, the one that is on ({groups}, a take or its file); `installs` {wanted, note?} answers, and a take that is not wanted
## is not thinned),
## thin? (false, or ours, with or without install: {within (m: no key goes that moves the main joints further), protect [frames], limitMs}),
## people? [{id, take (or its file), name?, position?, yaw?, scale?}, ...]: the others in the shot, by the takes they play: their bodies are kept clear of,
## and an anchor may sit on one of them ({"kind": "person", "person": id, "bone": "RightHand"}).
## A file may also be the bare spec. scene: scene.gd read().

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Pipeline := preload("res://addons/godot_clay/motion3/pipeline.gd")
const ArmHints := preload("res://addons/godot_clay/motion3/arm_hints.gd")
const Thin := preload("res://addons/godot_clay/motion3/thin.gd")
const Delta := preload("res://addons/godot_clay/motion3/delta.gd")
const Blocking := preload("res://addons/godot_clay/motion3/qa/blocking.gd")
const KeyEdit := preload("res://addons/godot_clay/motion3/key_edit.gd")
const Take := preload("res://addons/godot_clay/motion3/take.gd")
const People := preload("res://addons/godot_clay/motion3/people.gd")
const Repair := preload("res://addons/godot_clay/motion3/repair.gd")
const AutoSpec := preload("res://addons/godot_clay/motion3/auto_spec.gd")
const Correct := preload("res://addons/godot_clay/motion3/correct.gd")
const HINT_MS := 100000.0         # after so long (hintLimitMs) a repair compiles no more patches to see whether they help; 20 s in the original, see repair.gd
const MODEL := "x-bot-tpose"

static func request_of(v: Variant) -> Dictionary: return v if v is Dictionary and v.get("spec") is Dictionary else {"spec": v}

## What is wrong with the request's own `install` and `thin`, "" when nothing: a misspelt limit would cost the keys it was meant to keep.
static func _asked_wrong(request: Dictionary) -> String:
	var install: Variant = request.get("install"); var thin: Variant = request.get("thin"); var repair: Variant = request.get("repair")
	if not (repair == null or repair is bool or repair is Dictionary): return "repair must be true, false or {rounds, limitMs}, got %s" % JS.fmt(repair)
	if not (install == null or install is bool or install is String and install in ["ifClean", "never"]): return "install must be true, false, \"ifClean\" or \"never\", got %s" % JS.fmt(install)
	if thin == null or thin is bool: return ""
	if not thin is Dictionary: return "thin must be true, false or {within, protect, limitMs}, got %s" % JS.fmt(thin)
	for k: Variant in thin:
		if not k in ["within", "protect", "limitMs"]: return "thin.%s is unknown (within, protect, limitMs)" % k
		if k == "protect" and not (thin[k] is Array and thin[k].all(JS.is_num)): return "thin.protect must be a list of frames, got %s" % JS.fmt(thin[k])
		if k != "protect" and not (JS.is_num(thin[k]) and thin[k] >= 0): return "thin.%s must be a number, 0 or more, got %s" % [k, JS.fmt(thin[k])]
	return ""

## The take that is on, as Delta reads it: {id, groups} (groups null: it cannot be measured on this scene), or null for none.
static func _on(over: Variant, scene: Dictionary) -> Variant:
	if over == null or over is Dictionary and over.get("groups") is Array: return over
	if over is String and not FileAccess.file_exists(over): return null
	var id := str(over).get_file() if over is String else str(JS.field(over, "label")); var take: Variant = load_take(over) if over is String else over; var from := JS.dict(JS.field(take, "source"))
	var sk := Rigs.skeleton_at(str(from.model), float(from.get("size", 1.0))) if from.get("spec") is Dictionary and from.has("model") else null
	var r := Pipeline.compile_spec(from.spec, sk, scene, {}) if sk != null else {"error": "no spec"}
	return {"id": id, "groups": null if r.has("error") else r.qa.groups}

## {take, motion, qa, observations, spec, expanded, used, fixed, timeline, arms? (arm_hints.gd: what looks wrong about the arms), search?, probes?, notes?,
## thinned?, installs?, ms} or {error, notes}.
static func compile(request: Dictionary) -> Dictionary:
	var model: String = str(request.get("model", MODEL)); var size: Variant = request.get("size", 1.0)
	if not JS.is_num(size) or not size > 0: return {"error": "size must be a number over 0, got %s" % JS.json(size), "notes": []}
	var wrong := _asked_wrong(request)
	if wrong != "": return {"error": wrong, "notes": []}
	var sk := Rigs.skeleton_at(model, size)
	if sk == null: return {"error": "no rig \"%s\": the shipped ones are %s (player.gd import_character makes one of another skeleton)" % [model, ", ".join(PackedStringArray(Rigs.BUILT_IN))], "notes": []}
	var opts := {}
	for k: String in ["probes", "checks", "lenient"]: if request.has(k): opts[k] = request[k]
	var scene := Scene.read(request.get("scene")); var cast: Array = request.people if request.get("people") is Array else []
	scene.people.merge(People.people_of(cast.map(func(c: Variant) -> Variant: return c.merged({"take": load_take(c.take)}, true) if c is Dictionary and c.get("take") is String else c), str(request.get("id", ""))), true)
	var install: Variant = request.get("install"); var keeps: bool = install is String and install == "ifClean" or install is bool and install; var thin: Variant = request.get("thin"); var over: Variant = _on(request.get("over"), scene) if keeps else null
	var less: Variant = thin if thin is Dictionary else {} if keeps and not (thin is bool and not thin) else null
	var repair: Variant = request.get("repair")
	if repair == null and keeps and not JS.truthy(request.get("lenient")): repair = {"rounds": 2 if over == null else 1, "unless": request.get("fruitless")}
	var r := compile_on(request.get("spec"), sk, scene, opts, repair, less, over if install is String else false)
	if r.has("error"): return r
	if keeps:
		var flagged: Dictionary = r.qa.merged({"groups": Blocking.mark_blocking(r.qa.groups, r.motion)}, true); r.installs = Delta.installs(over, flagged) if install is String else {"wanted": true}; var note := Delta.worse(over, flagged) if install is bool else ""
		if note != "": r.installs.note = note
	r.take = Take.bake(r.motion, _placement(request), {"label": str(r.spec.get("label", "")), "source": {"spec": r.spec, "model": model, "size": size}}); var near := People.kept(scene, [r.expanded, r.spec], r.motion)
	if near.size(): r.take.people = near
	var arms := ArmHints.of(r.motion, size)
	if arms.size(): r.arms = arms
	return r

## The same on a skeleton and a scene that are read already, without a take: pipeline.gd's answer, with `repair` {repair, repaired} too, with `thin` (thin.gd's
## options, {} for the original's thinning, null for none) {thinned}. over: the take that is on ({groups} or null) when only a better one goes on, else false.
static func compile_on(spec: Variant, sk: Object, scene: Dictionary, opts := {}, repair: Variant = null, thin: Variant = null, over: Variant = false) -> Dictionary:
	var asked: Variant = repair is Dictionary and not (JS.is_num(repair.get("rounds")) and repair.rounds == 0) or repair is bool and repair; var slim: bool = thin is Dictionary and not JS.truthy(opts.get("lenient"))
	if not asked or not spec is Dictionary:
		var one := _once(spec, sk, scene, opts); var less: Variant = _thinned(one, AutoSpec.auto_spec(spec, sk), thin, func(s: Dictionary) -> Dictionary: return _once(s, sk, scene, opts), over) if slim and spec is Dictionary else null
		return one if less == null else less.result
	# the patches address the spec as it is corrected, so a repair starts from that
	var notes := []; var start: Variant = AutoSpec.auto_spec(spec, sk); var t0 := Time.get_ticks_msec(); var seen := {}
	if not opts.get("lenient"): start = Correct.prepare_spec(start, {"sk": sk, "scene": scene}, notes, [])
	var once := func(s: Dictionary) -> Dictionary: var r := _once(s, sk, scene, opts); seen[JS.json(s)] = r; return r
	var out := Repair.repair_spec(start, repair, once); var r: Dictionary = out.result; var most: Variant = repair.get("hintLimitMs") if repair is Dictionary else null; var limit: float = most if JS.is_num(most) else HINT_MS
	if r.has("error"): return r
	var less: Variant = _thinned(r, out.spec, thin, once, over) if slim else null
	if less != null: out.spec = less.spec; r = less.result
	Repair.check_hints(out.spec, r.qa, func(s: Dictionary) -> Variant: return seen[JS.json(s)] if seen.has(JS.json(s)) else null if Time.get_ticks_msec() - t0 > limit else once.call(s))
	r.repair = out.repair; r.repaired = out.spec; r.ms.repair = Time.get_ticks_msec() - t0
	if notes.size(): r.notes = notes + r.get("notes", [])
	return r

## A spec without `fps` gets the timeline's 24 in the spec that is stored, but only once something else in it was filled in or corrected: as the original has it.
static func _once(spec: Variant, sk: Object, scene: Dictionary, opts: Dictionary) -> Dictionary:
	if not spec is Dictionary or spec.has("fps"): return Pipeline.compile_spec(spec, sk, scene, opts)
	var r := Pipeline.compile_spec({"fps": 24}.merged(spec), sk, scene, opts)
	if r.has("error"): return r
	var as_sent: Dictionary = Pipeline.lift_request(spec).spec
	if JS.same(r.spec, {"fps": 24}.merged(as_sent)): r.spec = as_sent
	return r

static func _thinned(r: Dictionary, spec: Variant, thin: Dictionary, compile: Callable, over: Variant) -> Variant:
	if r.has("error") or not over is bool and not Delta.verdict(over, r.qa).wanted: return null
	var t: Variant = Thin.thin_spec(spec, r, compile, thin) if spec is Dictionary else null
	if t != null: t.result.thinned = t.thinned
	return t

## One key of an object that the motion moves, set by hand: {request (with the key in its spec; compile it next), keyed} or {error}. r: compile's answer to
## `request`; args: {objectId, frame, pos, aim or rot, roll?} for a carried object, {objectId, frame, angle or rot} for a hinge, remove? (key_edit.gd).
static func key_object(request: Dictionary, r: Dictionary, args: Dictionary) -> Dictionary:
	if r.has("error"): return {"error": r.error}
	var whole := request_of(request); var out := KeyEdit.key_object(r.spec, Scene.read(whole.get("scene")), args, JS.dict(r.expanded.get("objects")))
	return out if out.has("error") else {"request": whole.merged({"spec": out.spec}, true), "keyed": out.keyed}

static func _placement(request: Dictionary) -> Dictionary:
	var p := JS.dict(request.get("placement")); return {"position": p.position if JS.is_vec3(p.get("position")) else [0.0, 0.0, 0.0], "yaw": float(p.get("yaw", 0.0)) if JS.is_num(p.get("yaw", 0.0)) else 0.0}

static func read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path): return null
	return JS.load_file(path)
## A request file compiled; `more` goes over what the file asks for, e.g. {"repair": true}.
static func compile_file(path: String, more := {}) -> Dictionary: var v: Variant = read_json(path); return compile(request_of(v).merged(more, true)) if v != null else {"error": "no JSON at %s" % path, "notes": []}

## A take as one file: Godot's own binary form of plain data (no objects are read back).
static func save_take(path: String, take: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return false
	f.store_var(take, false); f.close(); return true
static func load_take(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return {}
	var v: Variant = f.get_var(false); return v if Take.is_take(v) else {}

## A request compiled to be kept, and its take written to `path`: compile's answer with `stored`. "ifClean" in the request: only when it is better than the take
## `path` holds already. A take that cannot be written is an {error}. No file at `path` is the first compile of that character (2 rounds of repair, then 1).
## What the last repair faced when nothing helped (`fruitless`) is kept in the take: the same problems are not repaired again unless asked for.
static func store(path: String, request: Dictionary) -> Dictionary:
	var clean: bool = JS.same(request.get("install"), "ifClean"); var ask := request.merged({"install": "ifClean" if clean else true}, true); var was: Dictionary = load_take(path) if FileAccess.file_exists(path) else {}
	if not ask.has("over") and FileAccess.file_exists(path): ask.over = path
	if was.get("fruitless") is Array and not ask.has("fruitless"): ask.fruitless = was.fruitless
	var r := compile(ask)
	if r.has("error"): return r
	r.stored = r.installs.wanted; var last: Variant = r.get("repair"); var nothing: Variant = was.get("fruitless") if last == null else last.faced if last.applied.is_empty() and last.faced.size() else null
	if nothing is Array: r.take.fruitless = nothing
	return {"error": "cannot write %s" % path, "notes": []} if r.stored and not save_take(path, r.take) else r

## An answer in one line: "265 frames, 3 issues in 2 groups (worst: SLIDE foot_l), 1 of 2 goals met", or what is wrong with the spec.
static func summary(r: Dictionary) -> String:
	if r.has("error"): return str(r.error)
	var q: Dictionary = r.qa; var goals: Array = q.get("goals", []); var out := "%d frames, " % int(r.take.frameCount)
	out += "no issues" if q.ok else "%d issues in %d groups (worst: %s %s)" % [q.total, q.problems, q.groups[0].kind, q.groups[0].subject]
	out += ", %d of %d goals met" % [goals.filter(func(g: Dictionary) -> bool: return g.ok).size(), goals.size()] if goals.size() else ""
	var mended := Repair.say(r.repair) if r.has("repair") else ""
	return out + ("; " + mended if mended != "" else "") + ("; " + r.thinned.note if r.has("thinned") else "") + ("; not stored: the take that is there is better" if r.has("installs") and not r.installs.wanted else "")

## The whole answer as plain JSON: {ok, summary, frames, fps, model, spec, qa {ok, total, problems, groups, goals, warnings}, fixed, observations, timeline, ms,
## arms?, search?, probes?, notes?} or {ok: false, error, notes}.
static func report(r: Dictionary) -> Dictionary:
	if r.has("error"): return {"ok": false, "error": r.error, "notes": r.get("notes", [])}
	var out := {"ok": true, "summary": summary(r), "frames": r.take.frameCount, "fps": r.take.fps, "model": r.take.rig, "spec": r.spec, "qa": r.qa, "fixed": r.fixed, "observations": r.observations, "timeline": r.timeline, "ms": r.ms}
	for k: String in ["arms", "search", "probes", "notes", "repair", "repaired", "thinned", "installs"]: if r.get(k): out[k] = r[k]
	return out
