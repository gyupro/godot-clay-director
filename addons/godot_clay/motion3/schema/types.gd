extends RefCounted
## JSON Schema fragments for the fields of every table in schema/fields.gd, by the field's name: describe.gd walks those lists and looks each field up here.
## Shared shapes are "$ref"s into DEFS. Tables of CozyClay 3.3.10 src/motion3/schema/types.js (AGPL-3.0-or-later), with the numbers of the engine's own
## constants in them (QA limits, springs, capsules); tests/motion3 describe compares them with the original.

const DEFS := {
	"vec3": {"type": "array", "items": {"type": "number"}, "minItems": 3, "maxItems": 3},
	"frameSpan": {"type": "array", "items": {"type": "integer", "minimum": 0}, "minItems": 2, "maxItems": 2, "description": "[f0, f1] inclusive"},
	"ref": {"type": "string", "pattern": "^(joint|bone|prop|anchor|landmark|object|person):.+$", "description": "a point ref (topic refs)"},
	"checkRef": {"type": "string", "pattern": "^(joint|prop|anchor):.+$", "description": "joint:<Bone> | prop:<prop>.<point> | anchor:<name>"},
	"part": {"type": "string", "description": "a body capsule: torso_lo, torso_hi, hips, neck, thigh_l, shin_l, uarm_l, farm_l, hand_l, thigh_r, shin_r, uarm_r, farm_r, hand_r; allow matches a prefix (hand = hand_l and hand_r)"},
	"when": {"oneOf": [{"type": "string", "description": "a weight channel: active where it is > 0.99"}, {"$ref": "#/$defs/frameSpan"}]},
}

const KEY_TYPES := {
	"f": {"type": "integer", "minimum": 0, "description": "frame"},
	"set": {"type": "object", "description": "{ channel: value } (topic channels)"},
	"step": {"type": "array", "items": {"type": "string"}, "description": "channels that jump at f instead of easing in"},
	"src": {"type": "string", "description": "written by the skills expander; leave it out"},
}

const USE_TYPES := {
	"skill": {"type": "string", "description": "a skill name (topic skills)"},
	"args": {"type": "object", "description": "the skill's args (topic skills with name)"},
	"f0": {"type": "integer", "minimum": 0, "description": "first frame"},
}

const WALK_TYPES := {
	"type": {"const": "walk"},
	"f0": {"type": "integer", "minimum": 0, "description": "first frame; needs a standing pose keyed before it"},
	"steps": {"type": "integer", "minimum": 1, "default": 8, "description": "footsteps"},
	"step": {"type": "number", "default": 0.5, "description": "stride, m"},
	"period": {"type": "integer", "default": 20, "description": "frames per step"},
	"swing": {"type": "integer", "default": 14, "description": "frames a foot is in the air"},
	"halfWidth": {"type": "number", "default": 0.08, "description": "feet half-width, m"},
	"lift": {"type": "number", "default": 0.08, "description": "foot lift, m"},
	"heading": {"type": "array", "prefixItems": [{"type": "number"}, {"type": "number"}], "minItems": 2, "maxItems": 2, "description": "[h0, h1] degrees; yaw 0 faces +Z and + turns toward +X"},
	"turnDistance": {"type": "number", "default": 0.4, "description": "m walked while the heading turns h0 -> h1"},
	"pelvisHigh": {"type": "number", "description": "hips offset over the stance foot, m"},
	"pelvisLow": {"type": "number", "description": "hips offset at double support, m"},
	"firstStep": {"type": "number", "default": 0.4, "description": "first stride, m"},
	"armSwing": {"type": "number", "default": 14, "description": "degrees"},
	"vary": {"type": "number", "default": 1, "minimum": 0, "maximum": 2, "description": "0..2, uneven steps as people walk (build-up, slow stop, left/right, turns) around the averages above; 0 = every step period frames, step m"},
}

const SPEC_TYPES := {
	"schema": {"const": "cozyclay.motion-spec.v1"},
	"fps": {"const": 24},
	"frames": {"oneOf": [{"type": "integer", "minimum": 1, "maximum": 20000}, {"const": "auto", "description": "the last skill end, generator end or key f, plus 1 (open values at their upper bound); the stored spec keeps the number"}]},
	"label": {"type": "string", "description": "a short name for the take"},
	"keys": {"type": "array", "items": {"$ref": "#/$defs/key"}},
	"anchors": {"type": "object", "description": "name -> anchor (topic anchors)"},
	"props": {"type": "object", "description": "name -> held prop (topic props)"},
	"fits": {"type": "array", "description": "topic props"},
	"objects": {"type": "object", "description": "scene object id -> hinge, carry, switch, follow or free (topic objects)"},
	"generators": {"type": "array", "items": {"$ref": "#/$defs/walk"}},
	"checks": {"type": "object", "description": "topic checks"},
	"fix": {"oneOf": [{"const": false}, {"type": "object"}], "description": "topic fix"},
	"use": {"type": "array", "items": {"$ref": "#/$defs/use"}},
	"channels": {"type": "array", "items": {"type": "string"}, "description": "extra numeric channels your keys set"},
	"detourRadius": {"type": "number", "default": 0.25, "description": "m; a hand moving between targets arcs around the torso this far out"},
	"search": {"type": "object", "properties": {"budget": {"type": "integer", "minimum": 1, "maximum": 64, "default": 32, "description": "compiles at most"}}, "additionalProperties": false},
	"goals": {"type": "array", "description": "topic goals"},
	"flow": {"oneOf": [{"const": false}, {"type": "object"}]},
	"idle": {"const": false, "description": "held poses do not breathe"},
	"look": {"type": "array"},
	"auto": {"oneOf": [{"const": false}, {"type": "object"}]},
	"fill": {"type": "boolean", "description": "true: MotionBricks generates the transition between two poses (free spans) in the safe gaps (off by default)"},
}

const ANCHOR_TYPES := {
	"p": {"$ref": "#/$defs/vec3", "description": "world: a world point (m); body: root-relative, body-frame direction (root yaw): +z forward, +x its left, +y up"},
	"bone": {"type": "string", "description": "bone name"},
	"offset": {"$ref": "#/$defs/vec3", "description": "world offset, m"},
	"from": {"type": "string", "description": "bone"},
	"to": {"type": "string", "description": "bone"},
	"t": {"type": "number", "default": 0.5, "description": "0 = from .. 1 = to"},
	"tMin": {"type": "number", "default": 0.15, "description": "with reach: the lowest t to slide back to"},
	"reach": {"enum": ["l", "r"], "description": "slide toward `from` until this arm reaches"},
	"object": {"type": "string", "description": "scene object id"},
	"local": {"$ref": "#/$defs/vec3", "description": "point in the object's frame, m"},
	"name": {"const": "mouth"},
	"prop": {"type": "string", "description": "a prop held by the other hand"},
	"point": {"type": "string", "description": "a point of that prop, or origin"},
	"person": {"type": "string", "description": "a character id"},
	"socket": {"type": "string", "description": "a socket of the object"},
	"grasp": {"enum": ["power", "pinch", "hook", "palm", "spherical", "support"], "description": "the hand takes it by a socket"},
}

const ANCHOR_REQUIRED := {
	"world": ["p"],
	"body": ["p"],
	"bone": ["bone"],
	"segment": ["from", "to"],
	"object": ["object"],
	"landmark": ["name"],
	"prop": ["prop", "point"],
	"person": ["person", "bone"],
}

const PROP_TYPES := {
	"hand": {"enum": ["l", "r"]},
	"origin": {"type": "array", "items": {"type": "string"}, "minItems": 1, "description": "bones whose mean is the prop origin"},
	"points": {"type": "object", "additionalProperties": {"$ref": "#/$defs/vec3", "description": "point: [d, l, n] on the palm axes (d to the middle finger, l to the thumb side, n = d x l), m"}, "description": "name -> point"},
}

const FIT_TYPES := {
	"side": {"enum": ["l", "r"]},
	"anchor": {"type": "string", "description": "an anchor name"},
	"effector": {"oneOf": [{"type": "object", "properties": {"prop": {"type": "string"}, "point": {"type": "string"}}, "required": ["prop", "point"]}, {"type": "object", "properties": {"joints": {"type": "array", "items": {"type": "string"}}}, "required": ["joints"]}], "description": "the hand point fitted onto the anchor"},
	"offset": {"$ref": "#/$defs/vec3", "description": "world offset, m"},
	"orient": {"type": "boolean", "description": "false: no grip turn"},
}

const FREE_TYPES := {
	"keys": {"description": "as carry, any frame"},
	"fall": {"description": "as carry, any frame"},
	"spring": {"description": "as carry, any frame"},
}

const OBJECT_TYPES := {
	"pivot": {"$ref": "#/$defs/vec3", "description": "world"},
	"axis": {"$ref": "#/$defs/vec3", "description": "default +Y"},
	"channel": {"type": "string", "description": "angle, deg"},
	"prop": {"type": "string", "description": "spec.props name"},
	"at": {"$ref": "#/$defs/vec3", "description": "palm offset [d, l, n]"},
	"along": {"$ref": "#/$defs/vec3", "description": "+Y on palm"},
	"visible": {"type": "string", "description": "channel: shown > 0.5"},
	"level": {"type": "string", "description": "channel: 0..4"},
	"grab": {"type": "integer", "default": 0, "description": "hand takes it"},
	"release": {"type": "integer", "description": "let go, else end"},
	"keys": {"type": "array", "items": {"type": "object", "properties": {"f": {"type": "integer"}, "pos": {"$ref": "#/$defs/vec3"}, "rot": {"type": "array", "items": {"type": "number"}, "minItems": 4, "maxItems": 4, "description": "quat xyzw"}, "aim": {"$ref": "#/$defs/vec3", "description": "or rot: +Y dir"}, "roll": {"type": "number", "description": "deg about aim"}, "lean": {"type": "number", "minimum": 0, "maximum": 45, "description": "aim tilt"}}, "required": ["f", "pos"], "additionalProperties": false}, "description": "world pose; hand follows"},
	"fall": {"type": "object", "properties": {"at": {"type": "integer"}, "onto": {"type": "string"}, "bounce": {"type": "number", "default": 0.25, "minimum": 0, "maximum": 0.6}, "tumble": {"type": "boolean"}, "v": {"oneOf": [{"$ref": "#/$defs/vec3"}, {"const": "hand"}], "description": "m/s"}}, "required": ["at"], "additionalProperties": false, "description": "or a list"},
	"grasp": {"enum": ["power", "pinch", "hook", "palm", "spherical"]},
	"mass": {"type": "number", "minimum": 0.01, "maximum": 60, "description": "kg"},
	"spring": {"type": "object", "properties": {"length": {"type": "number", "minimum": 0.05, "maximum": 2}, "stiffness": {"type": "number", "minimum": 0, "maximum": 500}, "damping": {"type": "number", "default": 0.5, "minimum": 0, "maximum": 1}}, "additionalProperties": false},
	"follow": {"$ref": "#/$defs/ref"},
	"offset": {"$ref": "#/$defs/vec3"},
	"aim": {"oneOf": [{"enum": ["face", "up"]}, {"$ref": "#/$defs/vec3"}, {"$ref": "#/$defs/ref"}], "default": "up"},
}

const CHECK_ENTRY_TYPES := {
	"name": {"type": "string", "description": "the QA group's name"},
	"point": {"$ref": "#/$defs/checkRef"},
	"target": {"$ref": "#/$defs/checkRef"},
	"tol": {"type": "number", "description": "m; default contacts 0.01, appear 0.035, supports 0.04"},
	"when": {"$ref": "#/$defs/when"},
	"from": {"$ref": "#/$defs/checkRef"},
	"to": {"$ref": "#/$defs/checkRef"},
	"along": {"oneOf": [{"enum": ["face", "up"]}, {"$ref": "#/$defs/vec3"}]},
	"minCos": {"type": "number", "description": "default 0.64"},
	"joint": {"type": "string", "description": "bone"},
	"ref": {"type": "string", "description": "bone"},
	"min": {"type": "number", "description": "m; below default 0.08"},
	"part": {"$ref": "#/$defs/part"},
	"object": {"type": "string", "description": "scene object id"},
	"frames": {"$ref": "#/$defs/frameSpan"},
	"channel": {"type": "string", "description": "a visibility channel"},
	"anchor": {"type": "string", "description": "an anchor name"},
	"depth": {"type": "number", "description": "allowed depth, m"},
}

const CHECK_REQUIRED := {
	"contacts": ["point", "target"],
	"orient": ["from", "to", "along"],
	"below": ["joint", "ref"],
	"clearance": ["part", "object", "min"],
	"appear": ["channel", "joint", "anchor"],
	"supports": ["object"],
	"allow": ["part", "object", "depth"],
}

const CHECKS_TYPES := {
	"limits": {"type": "object", "properties": {"allow": {"type": "number", "default": 0.005}, "groundAllow": {"type": "number", "default": 0.01}, "reach": {"type": "number", "default": 0.01}, "slide": {"type": "number", "default": 0.0015}, "plantH": {"type": "number", "default": 0.012}, "speedCore": {"type": "number", "default": 0.04}, "speedLimb": {"type": "number", "default": 0.16}, "accCore": {"type": "number", "default": 0.015}, "accLimb": {"type": "number", "default": 0.05}, "flip": {"type": "number", "default": 60}, "knee": {"type": "number", "default": 150}, "headAllow": {"type": "number", "default": 0.003}, "self": {"type": "number", "default": 0}, "body": {"type": "number", "default": 0.005}, "skin": {"type": "number", "default": 0.015}, "hands": {"type": "number", "default": 0.01}, "object": {"type": "number", "default": 0.005}, "grab": {"type": "number", "default": 0.03}, "balance": {"type": "number", "default": 0.08}}, "additionalProperties": false},
	"mouthPoints": {"type": "array", "items": {"type": "string", "description": "prop.point"}, "description": "prop points allowed at the mouth"},
}

const GOAL_TYPES := {
	"name": {"type": "string"},
	"near": {"type": "array", "prefixItems": [{"$ref": "#/$defs/ref"}, {"$ref": "#/$defs/ref"}], "minItems": 2, "maxItems": 2, "description": "distance <= tol"},
	"above": {"type": "array", "prefixItems": [{"$ref": "#/$defs/ref"}, {"$ref": "#/$defs/ref"}], "minItems": 2, "maxItems": 2, "description": "a.y - b.y >= by"},
	"moved": {"type": "string", "description": "a ref or an object id: an object's base moves at least `by` from the scene pose; any other point (prop:, joint:, landmark:, anchor:) at least `by` from where it is at at[0] (at: [f0, f1])"},
	"still": {"type": "string", "description": "a ref or an object id: stays within `tol` of where moved measures from (an object: its scene pose; a point: where it is at at[0], at: [f0, f1])"},
	"speed": {"type": "string", "description": "a point ref: its speed reaches `by` m/s (mode any by default)"},
	"tol": {"type": "number", "description": "m; near default 0.05, still 0.01"},
	"by": {"type": "number", "description": "above m, default 0; moved m, default 0.05; speed m/s, needed"},
	"at": {"oneOf": [{"type": "integer", "minimum": 0}, {"$ref": "#/$defs/frameSpan"}], "description": "absolute frame or span"},
	"mode": {"enum": ["all", "any"], "description": "every frame of `at`, or one; default all, speed any"},
	"after": {"type": "string", "description": "a goal's name: at starts after the first frame that goal holds"},
	"before": {"type": "string", "description": "a goal's name: at ends before the first frame that goal holds"},
}

const PROBE_TYPES := {
	"name": {"type": "string", "description": "the key of the answer"},
	"distance": {"type": "array", "prefixItems": [{"$ref": "#/$defs/ref"}, {"$ref": "#/$defs/ref"}], "minItems": 2, "maxItems": 2, "description": "min/max/mean/first/last m"},
	"position": {"$ref": "#/$defs/ref", "description": "world points"},
	"frames": {"$ref": "#/$defs/frameSpan", "description": "absolute, default the whole take"},
	"every": {"type": "integer", "minimum": 1, "description": "position: every n frames (<= 16 rows)"},
}

const FIX_TYPES := {
	"reach": {"type": "boolean", "default": true, "description": "wrist targets past reach go onto it softly; hips lower for near-miss ankles"},
	"clear": {"type": "boolean", "default": true, "description": "a swinging foot in a body lifts over it or backs out; a still foot sunk in a top comes up"},
	"slide": {"type": "boolean", "default": true, "description": "lifts sunk soles; a planted heel or ball drifting under 1 cm stays put; a heel-up foot pivots on its ball"},
	"penetration": {"oneOf": [{"type": "boolean"}, {"type": "number", "minimum": 0, "maximum": 0.05}], "default": 0, "description": "push hands out of boxes up to this depth, m (true = 0.02)"},
	"self": {"type": "boolean", "default": true, "description": "arms kept out of the body's skin (wrists, elbows)"},
	"retime": {"type": "boolean", "default": true, "description": "speed spikes borrow frames from the neighbouring keys; a flight's frames stay as keyed"},
	"stance": {"type": "boolean", "default": true, "description": "a standIdle stance in a scene body slides out of it (observations.placed)"},
	"grasp": {"type": "boolean", "default": true, "description": "fingers close on what the hand holds; it rests in the hand"},
	"person": {"type": "boolean", "default": true, "description": "arms kept out of the other characters (QA PERSON)"},
	"ballistic": {"type": "boolean", "default": true, "description": "in a flight the whole body moves so the centre of mass rides the gravity parabola between takeoff and landing (past 0.5 m, or into what the keyed flight stayed out of: reported)"},
	"spin": {"type": "boolean", "default": true, "description": "in a flight the root's turn is re-timed so the angular momentum stays constant: faster tucked, slower open, the keyed total turn kept"},
}

const REF_DOCS := {
	"joint": "joint:<Bone>",
	"bone": "bone:<Bone> (= joint:)",
	"prop": "prop:<prop>.<point> (origin exists)",
	"anchor": "anchor:<name>",
	"landmark": "landmark:mouth",
	"object": "object:<id>[.center|.top|.base|.rim], a body or group; bare = its surface (distance)",
	"person": "person:<id>.<Bone>",
}
