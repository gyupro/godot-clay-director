extends RefCounted
## What each skill takes and does: args (JSON Schema fragments), the required ones, what must come before it (needs), how many frames it runs
## from f0 and what it adds to the spec. `tune` names the numeric args a repair may nudge (arg -> one step), `place` those that set where the
## body stands. An arg not listed here is refused. Ported from CozyClay 3.3.10 src/motion3/skills/info.js (AGPL-3.0-or-later).

const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")

## The last frame of a walk (generator or walkTo): feet together 18 frames after the last step.
static func walk_end(gen: Dictionary) -> float: return gen.f0 + 16 + (gen.steps if gen.get("steps") != null else 8) * (gen.period if gen.get("period") != null else 20) + 18

const SKILLS := {
	"standIdle": {
		"args": {
			"at": {"type": "array", "items": {"type": "number"}, "minItems": 2, "maxItems": 2, "description": "[x, z] world m; default the root keyed before f0, else within reach of the next reachGrip's anchor (output.observations.placed); a stance in a body slides out of it"},
			"heading": {"type": "number", "description": "degrees (yaw); default the keyed yaw"},
			"until": {"type": "integer", "description": "hold the pose to this frame"},
		},
		"needs": "args.at, or a root keyed before f0",
		"frames": "1 (to args.until when given)",
		"adds": ["keys: a standing pose, FK arms down"],
		"example": {"f0": 0, "args": {"at": [0, 0], "heading": 0}},
		"place": {"at": 0.03},
	},
	"walkTo": {
		"args": {
			"to": {"type": "array", "items": {"type": "number"}, "minItems": 2, "maxItems": 2, "description": "[x, z] world m: the heading turns toward it and the steps cover the distance (given steps, the stride or the step count and cadence is fitted to it in a natural gait, or the walk is refused)"},
			"steps": {"type": "integer", "minimum": 1, "default": 8, "description": "footsteps"},
			"step": {"type": "number", "default": 0.5, "description": "stride, m"},
			"period": {"type": "integer", "default": 20, "description": "frames per step"},
			"swing": {"type": "integer", "default": 14, "description": "frames a foot is in the air"},
			"halfWidth": {"type": "number", "default": 0.08, "description": "feet half-width, m"},
			"lift": {"type": "number", "default": 0.08, "description": "foot lift, m"},
			"heading": {"oneOf": [{"type": "number"}, {"type": "array", "prefixItems": [{"type": "number"}, {"type": "number"}], "minItems": 2, "maxItems": 2, "description": "[h0, h1] degrees; yaw 0 faces +Z and + turns toward +X"}], "description": "degrees: h1, or [h0, h1]"},
			"turnDistance": {"type": "number", "default": 0.4, "description": "m walked while the heading turns h0 -> h1"},
			"pelvisHigh": {"type": "number", "description": "hips offset over the stance foot, m"},
			"pelvisLow": {"type": "number", "description": "hips offset at double support, m"},
			"firstStep": {"type": "number", "default": 0.4, "description": "first stride, m"},
			"armSwing": {"type": "number", "default": 14, "description": "degrees"},
			"vary": {"type": "number", "default": 1, "minimum": 0, "maximum": 2, "description": "0..2, uneven steps as people walk (build-up, slow stop, left/right, turns) around the averages above; 0 = every step period frames, step m"},
			"turnFrom": {"type": "number", "default": 0, "description": "m walked straight before the turn begins (ours, not CozyClay's)"},
			"arrive": {"type": "integer", "description": "with to and no steps/period/step/swing: the frame to end by (feet together); the engine picks the cadence (observations.planned)"}
		},
		"needs": "a standing pose keyed before f0",
		"frames": "16 + steps * period + 18",
		"adds": ["keys: a walk ending feet together"],
		"example": {"f0": 10, "args": {"to": [0.5, 1.5]}},
		"tune": {"lift": 0.01, "halfWidth": 0.01, "firstStep": 0.01, "step": 0.01},
		"place": {"firstStep": 0.03, "step": 0.03},
	},
	"reachGrip": {
		"args": {
			"anchor": {"type": "string", "description": "not ending in _l/_r"},
			"side": {"enum": ["l", "r"], "description": "the hand"},
			"reach": {"type": "integer", "default": 20, "description": "frames to reach"},
			"hold": {"type": "integer", "default": 22, "description": "frames held"},
			"release": {"type": "integer", "default": 12, "description": "frames to let go"},
			"elbow": {"$ref": "#/$defs/vec3", "description": "pole"},
			"fingers": {"enum": Vocab.FINGER_PRESETS, "default": "grip"},
			"define": {"type": "object", "description": "an inline anchor"},
			"orient": {"type": "boolean", "description": "false: no grip turn"},
		},
		"required": ["anchor", "side"],
		"needs": "args.anchor in anchors or define",
		"frames": "reach + hold + release (54)",
		"adds": ["props.<anchor>Grip", "fits, checks.contacts: fingers on <anchor>", "checks.allow hand on its object", "keys: w_<anchor>_<side>, fingers_<side>, armw_<side>"],
		"example": {"f0": 10, "args": {"anchor": "bar", "side": "r", "define": {"kind": "world", "p": [-0.2, 1.2, 0.33]}}},
		"tune": {"reach": 2, "release": 2},
	},
	"sitInSeat": {
		"args": {
			"car": {"type": "string", "description": "car prefix: fills <car>_Seat_Driver, _Seat_Driver_Back, _Door_L/R, _Door_Handle, _Steering_Wheel"},
			"seat": {"type": "string", "description": "scene object id (overrides the car default)"},
			"seatBack": {"type": "string", "description": "scene object id (overrides the car default)"},
			"wheel": {"type": "string", "description": "scene object id (overrides the car default)"},
			"offset": {"$ref": "#/$defs/vec3", "description": "hips from the seat top, seat frame", "default": [0, 0.17, 0.02]},
			"floor": {"type": "number", "description": "floor y under the feet, m"},
		},
		"needs": "args.car or args.seat (a scene box)",
		"frames": "1",
		"adds": ["keys: seated, hands at the wheel", "checks.supports seat", "checks.allow seat, back, wheel"],
		"example": {"f0": 0, "args": {"car": "Car"}},
	},
	"exitCar": {
		"args": {
			"car": {"type": "string", "description": "car prefix: fills <car>_Seat_Driver, _Seat_Driver_Back, _Door_L/R, _Door_Handle, _Steering_Wheel"},
			"seat": {"type": "string", "description": "scene object id (overrides the car default)"},
			"door": {"type": "string", "description": "scene object id (overrides the car default)"},
			"handle": {"type": "string", "description": "scene object id (overrides the car default)"},
			"side": {"enum": ["l", "r"], "description": "driver door side, default l"},
			"channel": {"type": "string", "default": "door", "description": "the door hinge channel"},
		},
		"needs": "seated in the car before f0 (sitInSeat); a car on the ground (seat base y 0.4)",
		"frames": "246",
		"adds": ["objects: door and handle hinges", "anchors handle, lthigh, rthigh", "props.grip", "fits, checks.contacts, checks.allow"],
		"example": {"f0": 0, "args": {"car": "Car"}},
	},
	"flip": {
		"args": {
			"kind": {"enum": ["back", "front", "cartwheel"], "default": "back", "description": "a standing back or front tuck, or a cartwheel"},
			"travel": {"type": "number", "description": "back/front: m along the heading at landing (default back -0.25, front 0.4)"},
			"side": {"enum": ["l", "r"], "description": "cartwheel: toward the character's l (default) or r"},
			"heading": {"type": "number", "description": "degrees (yaw); default the keyed yaw"},
		},
		"needs": "a standing pose keyed before f0",
		"frames": "back/front 58 (one turn, the hips 0.5 m up); cartwheel 68",
		"adds": ["keys every frame: back/front crouch, push-off, a ballistic tucked flight turning the whole body (pitch to -360 back, +360 front) and a landing that stands up", "cartwheel: a side step, then the whole body rolls 360 like a wheel on the straddled legs and the arms overhead, the hands planted in turn", "whole-body pitch and roll take full turns in any key (no range); past 60 deg the knee and elbow poles and the feet turn with the body"],
		"example": {"f0": 10, "args": {"kind": "back"}},
	},
	"smokeCigarette": {
		"args": {
			"until": {"type": "integer", "description": "hold to this frame; default the last frame; under f0+264 the beats are paced to fit"},
			"kit": {"type": "object", "properties": {"cig": {"type": "string", "description": "the cigarette kit's rootId (object.createKit)"}, "lighter": {"type": "string", "description": "the lighter kit's rootId"}, "exhale": {"type": "string", "description": "the exhale kit's rootId (or an effect): it follows the mouth"}}, "required": ["cig", "lighter"], "additionalProperties": false, "description": "kits the skill carries and lights: it adds their spec.objects entries itself"},
		},
		"needs": "a stand or squat keyed before f0",
		"frames": "265 nominal; fits 199..264 by pacing",
		"adds": ["anchors lpocket, rpocket, hold, mouth, flame", "props cig, lighter", "channels cig_vis, lit_vis, flame_vis, ember_vis, exhale, ember", "checks contacts, orient, below, appear, mouthPoints"],
		"example": {"f0": 0, "args": {}},
	},
	"hitReaction": {
		"args": {
			"dir": {"type": "array", "items": {"type": "number"}, "minItems": 2, "maxItems": 2, "description": "[x, z] the way the body is thrown"},
			"from": {"type": "string", "description": "or what hits it: object:<id> | person:<id> (thrown away from it)"},
			"speed": {"type": "number", "default": 4, "exclusiveMinimum": 0, "description": "launch speed, m/s (a shove 2, a car at 30 km/h about 8)"},
			"land": {"enum": ["back", "front"], "description": "default: back when hit from the front"},
		},
		"needs": "a pose; dir or from",
		"frames": "~40",
		"adds": ["keys: thrown to rest"],
		"example": {"f0": 10, "args": {"dir": [0, -1], "speed": 3}},
	},
	"throwObject": {
		"args": {
			"object": {"type": "string", "description": "the carried object's id (objects.<id>.prop on the hand's prop)"},
			"side": {"enum": ["l", "r"], "description": "the throwing hand (default r)"},
			"to": {"type": "array", "items": {"type": "number"}, "minItems": 3, "maxItems": 3, "description": "[x, y, z] world m: where it lands"},
			"arc": {"enum": ["low", "high"], "description": "launch angle: low 20 deg, high 50 deg (default low)"},
		},
		"required": ["object", "to"],
		"needs": "the object in that hand (its objects entry on the hand's prop)",
		"frames": "24 (wind-up, swing, release at f0+18, follow-through)",
		"adds": ["keys: wind-up, swing, follow-through", "objects.<id>: release and fall { v: \"hand\" } when the entry leaves them out", "goals: <id> lands at the target"],
		"example": {"f0": 40, "args": {"object": "ball", "to": [0, 0, 5]}},
	},
	"catchObject": {
		"args": {
			"object": {"type": "string", "description": "the flying object's id (objects.<id>.fall { at, v })"},
			"side": {"enum": ["r", "both"], "description": "the right hand, or both (a thing over 1 kg takes both)"},
		},
		"required": ["object"],
		"needs": "the object flying: objects.<id>.fall { at, v }",
		"frames": "to the catch (the first frame in reach, at least 10 from f0) + 14",
		"adds": ["keys: reach, close, give with it", "objects.<id>: prop, grab, grasp when the entry leaves them out", "props.<id>Catch"],
		"example": {"f0": 0, "args": {"object": "ball"}},
	},
}
