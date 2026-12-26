extends RefCounted
## Point references ("joint:<Bone>", "prop:<prop>.<point>", "anchor:<name>", "landmark:mouth", "object:<id>.top", "person:<id>.<Bone>").
## Ported from CozyClay 3.3.10 src/motion3/refs.js (AGPL-3.0-or-later). m is the motion, f a timeline frame.

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Bones := preload("res://addons/godot_clay/motion3/bones.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Anchors := preload("res://addons/godot_clay/motion3/compiler/anchors.gd")
const People := preload("res://addons/godot_clay/motion3/people.gd")
const Settle := preload("res://addons/godot_clay/motion3/settle.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const Common := preload("res://addons/godot_clay/motion3/compiler/validate_common.gd")
const Fields := preload("res://addons/godot_clay/motion3/schema/fields.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const SYNTAX := {"joint": "joint:<Bone>", "bone": "bone:<Bone>", "prop": "prop:<prop>.<point>", "anchor": "anchor:<name>", "landmark": "landmark:mouth", "object": "object:<id>[.center|.top|.base|.rim]", "person": "person:<id>.<Bone>"}
const OBJECT_POINTS := ["center", "top", "base", "rim"]

static var _shape := RegEx.create_from_string("(?s)^([a-z]+):(.+)$")

## {kind, name, point} of a ref, or null. point is "" when the ref names none.
static func parse(ref: Variant) -> Variant:
	var m := _shape.search(str(ref))
	if m == null: return null
	var kind := m.get_string(1); var rest := m.get_string(2); var dot := rest.rfind(".")
	if kind == "prop": return {"kind": kind, "name": rest.get_slice(".", 0), "point": rest.get_slice(".", 1) if "." in rest else ""}
	if kind == "object": var named := dot > 0 and rest.substr(dot + 1) in OBJECT_POINTS; return {"kind": kind, "name": rest.left(dot) if named else rest, "point": rest.substr(dot + 1) if named else ""}
	if kind == "person": return {"kind": kind, "name": rest.left(dot) if dot > 0 else rest, "point": rest.substr(dot + 1) if dot > 0 else ""}
	return {"kind": kind, "name": rest, "point": ""}

static func _boxes_point(boxes: Array, which: String) -> Vector3:
	var lo := Vector3.INF; var hi := -Vector3.INF
	for b: Dictionary in boxes: for p in Settle.corners(b): lo = lo.min(p); hi = hi.max(p)
	var c := (lo + hi) / 2.0
	return Vector3(c.x, hi.y, c.z) if which == "top" else Vector3(c.x, lo.y, c.z) if which == "base" else c

## The opening of a body or group: the top face of its highest part {o, n, r}, or null.
static func opening_of(boxes: Variant) -> Variant:
	var best: Variant = null
	if boxes != null: for b: Dictionary in boxes:
		var o: Vector3 = b.pos + b.R * Vector3(0, 2.0 * b.half.y, 0)
		if best == null or o.y > best.o.y: best = {"o": o, "n": (b.R as Basis).y, "r": minf(b.half.x, b.half.z)}
	return best

static func _rim_near(op: Dictionary, p: Vector3) -> Vector3:
	var v: Vector3 = p - op.o; var across: Vector3 = v - op.n * v.dot(op.n); var d := across.length()
	return op.o + across * (op.r / d) if d > 1e-6 else op.o

## The world point of ref at frame f, or null. now ({s, diag, c}): frame f while it is being solved.
static func ref_point(m: Motion, f: int, ref: Variant, now: Variant = null) -> Variant:
	var fr: Variant = now if now != null else m.own_frame(f); var r: Variant = parse(ref)
	if fr == null or r == null: return null
	var s: Sk.State = fr.s; var name: String = r.name
	match r.kind:
		"joint", "bone": var bone: String = Bones.resolve_bone(m.sk, name).bone; return s.P[m.sk.index[bone]] if bone != "" else null
		"prop": var p: Variant = fr.diag.get("props", {}).get(name, {}).get(r.point); return p if p is Vector3 else null
		"anchor":
			if not m.spec.get("anchors", {}).has(name): return null
			var d: Dictionary = fr.diag.duplicate(); d.frame = f; return Anchors.resolve_anchor(m, name, s, d, fr.c)
		"landmark": return Sk.bone_point(s, m.sk.index.Head, m.sk.landmarks[name]) if m.sk.landmarks.get(name) is Vector3 else null
		"object": var boxes: Variant = Obj.object_boxes_at(m, name, f); return null if boxes == null else opening_of(boxes).o if r.point == "rim" else _boxes_point(boxes, r.point)
		"person": return People.person_joint(m.scene, name, r.point, f)
	return null

## Metres between refs at frame f, or null. A bare object:<id> means its surface, .rim the edge of its opening nearest the other point.
static func ref_distance(m: Motion, f: int, a: Variant, b: Variant) -> Variant:
	var pa: Variant = parse(a); var pb: Variant = parse(b); var bare := func(r: Variant) -> bool: return r != null and r.kind == "object" and r.point == ""
	if bare.call(pb) or bare.call(pa):
		var p: Variant = ref_point(m, f, a if bare.call(pb) else b); var boxes: Variant = Obj.object_boxes_at(m, (pb if bare.call(pb) else pa).name, f)
		if p == null or boxes == null: return null
		return maxf(0.0, boxes.map(func(box: Dictionary) -> float: return G.sd_box(p, box)).min())
	var rim := func(r: Variant) -> bool: return r != null and r.kind == "object" and r.point == "rim"
	if rim.call(pa) or rim.call(pb):
		var p: Variant = ref_point(m, f, b if rim.call(pa) else a); var op: Variant = opening_of(Obj.object_boxes_at(m, (pa if rim.call(pa) else pb).name, f))
		return p.distance_to(_rim_near(op, p)) if p != null and op != null else null
	var p: Variant = ref_point(m, f, a); var q: Variant = ref_point(m, f, b)
	return p.distance_to(q) if p != null and q != null else null

## Whether props has point `point` on prop `name`.
static func has_point(spec: Dictionary, name: String, point: String) -> bool:
	var p: Variant = JS.field(spec.get("props"), name); return p is Dictionary and (point == "origin" or JS.field(p.get("points"), point) != null)

## The prefixed refs a bare name could mean in this spec, rig and scene (lenient.gd takes the one when there is one).
static func bare_refs(spec: Dictionary, ctx: Dictionary, ref: Variant, kinds: Array = Fields.REF_KINDS) -> Array:
	if not ref is String or ref == "": return []
	var out := []; var scene: Variant = ctx.get("scene"); var dot: int = ref.rfind("."); var id: String = ref.left(dot) if dot >= 0 and ref.substr(dot + 1) in OBJECT_POINTS else ref; var prop: String = ref.get_slice(".", 0); var point: String = ref.get_slice(".", 1) if "." in ref else ""
	if "object" in kinds and scene != null and Obj.parts_of(scene, id).size(): out.append("object:" + ref)
	if ctx.get("sk") != null and ("joint" in kinds or "bone" in kinds): var bone: String = Bones.resolve_bone(ctx.sk, ref).bone; if bone != "": out.append(("joint:" if "joint" in kinds else "bone:") + bone)
	if "anchor" in kinds and JS.has_field(spec.get("anchors"), ref): out.append("anchor:" + ref)
	if "prop" in kinds and has_point(spec, prop, point): out.append("prop:" + ref)
	if "landmark" in kinds and ref == "mouth": out.append("landmark:mouth")
	return out

## Checks ref against the spec, the rig and the scene: one exact message through err, whether the ref is good. ctx: {sk, scene}. A bare name (no
## kind:) is refused with the forms it could mean.
static func check_ref(spec: Dictionary, err: Callable, ctx: Dictionary, at: String, ref: Variant, kinds: Array = Fields.REF_KINDS) -> bool:
	var r: Variant = parse(JS.text(ref)); var tag := "%s \"%s\"" % [at, JS.text(ref)]
	if r == null or not r.kind in kinds:
		var known := bare_refs(spec, ctx, ref, kinds) if r == null else []; var hint := "; did you mean %s?" % " or ".join(PackedStringArray(known.map(func(k: String) -> String: return "\"%s\"" % k))) if known.size() else ""
		err.call("%s must be %s%s" % [tag, ", ".join(PackedStringArray(kinds.map(func(k: String) -> String: return SYNTAX[k]))), hint]); return false
	var name: String = r.name; var why := ""
	match r.kind:
		"joint", "bone": if ctx.get("sk") != null: var b := Bones.resolve_bone(ctx.sk, name); if b.bone == "": why = "unknown bone%s" % b.hint
		"prop": if not has_point(spec, name, r.point): why = "spec.props has no point %s.%s" % [name, r.point]
		"anchor": if not JS.has_field(spec.get("anchors"), name): why = "no anchor \"%s\" in spec.anchors%s" % [name, Vocab.did_you_mean(name, JS.dict(spec.get("anchors")).keys())]
		"landmark": if name != "mouth": why = "the only landmark is \"mouth\""
		"person": if People.person_joint(ctx.get("scene", {}), name, r.point, 0) == null: why = "no person \"%s\" with joint \"%s\" (people with an installed take: %s)" % [name, r.point, People.people_list(ctx.get("scene", {}))]
		"object": return Common.object_ok(err, ctx.get("scene"), tag, name, true)
	if why != "": err.call("%s: %s" % [tag, why])
	return why == ""
