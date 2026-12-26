extends RefCounted
## frames: "auto". The spec's length becomes the latest of every skill end, generator end and key, plus 1. Open parameters count at their upper
## bound, so every value the search tries fits. The answer is a copy with the number. Ported from CozyClay 3.3.10
## src/motion3/skills/frames-auto.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Open := preload("res://addons/godot_clay/motion3/open_params.gd")
const Skills := preload("res://addons/godot_clay/motion3/skills/index.gd")
const Info := preload("res://addons/godot_clay/motion3/skills/info.gd")
const MAX_FRAMES := 20000

## {spec} (a copy when frames was "auto", else spec itself) or {error}. opts: sk, scene, lenient.
static func resolve_frames(spec: Variant, opts: Dictionary) -> Dictionary:
	if not spec is Dictionary or not (spec.get("frames") is String and spec.frames == "auto"): return {"spec": spec}
	var refused := []; var params := Open.find_params(spec, refused)
	if refused.size(): return {"error": refused[0]}
	var full := Open.resolve(spec, params, params.map(func(p: Dictionary) -> Variant: return p.hi)); full.frames = MAX_FRAMES
	var r := Skills.expand_use(full, {"sk": opts.sk, "scene": opts.scene, "lenient": opts.get("lenient", false), "auto": true})
	if r.has("error"): return r
	var end := 0.0
	if r.spec.get("keys") is Array: for k: Variant in r.spec["keys"]: if k is Dictionary and JS.is_num(k.get("f")): end = maxf(end, k.f)
	for u: Dictionary in r.used: end = maxf(end, u.end)
	if r.spec.get("generators") is Array: for g: Variant in r.spec.generators: if g is Dictionary and JS.is_num(g.get("f0")): var e: float = Info.walk_end(g); if is_finite(e): end = maxf(end, e)
	return {"spec": spec.merged({"frames": int(end) + 1 if end == floorf(end) else end + 1.0}, true)}
