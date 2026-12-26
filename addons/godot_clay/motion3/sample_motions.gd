extends RefCounted
## Four motions that need no writing: a walk in, a walk in on a curve, a back flip, a walk in with a flip. Each is a spec made of the compiler's own skills
## around the spot and heading the character stands at; it goes through the same compile and QA as any other. A walk ends where the character stands and comes
## from behind it, so that the take stays in the view that was set up around the character.
##   const Samples := preload("res://addons/godot_clay/motion3/sample_motions.gd")
##   var r := Motion3.compile({"spec": Samples.spec_of("walk_turn", {"x": 0.5, "z": 1.0, "rot": 30})})
## Ported from CozyClay 3.3.10 src/motion/sample-motions.js (AGPL-3.0-or-later): all of its samples; they are CozyClay's own, no recorded motion in them.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const ARRIVE := 100               # the frame the walk before the flip ends at
const SAMPLES := [
	{"id": "walk", "en": "Walk in", "ko": "걸어 들어오기", "zh": "走过来"},
	{"id": "walk_turn", "en": "Walk in on a curve", "ko": "돌아서 걸어오기", "zh": "绕弯走过来"},
	{"id": "back_flip", "en": "Back flip", "ko": "백플립", "zh": "后空翻"},
	{"id": "walk_flip", "en": "Walk in, then flip", "ko": "걸어와서 백플립", "zh": "走过来后空翻"},
]

static func _stand(at: Array, heading: float) -> Dictionary: return {"skill": "standIdle", "f0": 0, "args": {"at": at, "heading": heading}}
static func _walk(to: Array, more := {}) -> Dictionary: return {"skill": "walkTo", "f0": 10, "args": {"to": to}.merged(more)}
static func _flip(f0: int) -> Dictionary: return {"skill": "flip", "f0": f0, "args": {"kind": "back"}}

## The spec of sample `id` for a character that stands at {x, z} turned `rot` degrees; null for an unknown id.
static func spec_of(id: String, place := {}) -> Variant:
	var x := float(place.get("x", 0.0)); var z := float(place.get("z", 0.0)); var h: float = place.get("rot", 0.0) if JS.is_num(place.get("rot", 0.0)) else 0.0; var r := h * PI / 180.0; var at := [x, z]
	# `back` metres behind the character and `left` metres to its left; heading 0 faces +z
	var from := func(back: float, left := 0.0) -> Array: return [JS.fixed(x - sin(r) * back + cos(r) * left, 3).to_float(), JS.fixed(z - cos(r) * back - sin(r) * left, 3).to_float()]
	var use := []
	match id:
		"walk": use = [_stand(from.call(2.0), h), _walk(at)]
		"walk_turn": use = [_stand(from.call(2.0, 1.4), h + 60.0), _walk(at)]
		"back_flip": use = [_stand(at, h), _flip(10)]
		"walk_flip": use = [_stand(from.call(1.5), h), _walk(at, {"arrive": ARRIVE}), _flip(ARRIVE + 6)]
		_: return null
	return {"schema": "cozyclay.motion-spec.v1", "fps": 24, "frames": "auto", "use": use}
