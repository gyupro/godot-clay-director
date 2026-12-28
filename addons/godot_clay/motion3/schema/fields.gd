extends RefCounted
## The motion spec's field tables, the one source the validator, the skills expander and the corrections read. Channels, ranges and
## presets stay in compiler/vocab.gd, FIX_KEYS in fix/index.gd, the QA limits in qa/checks.gd.
## Ported from CozyClay 3.3.10 src/motion3/schema/fields.js (AGPL-3.0-or-later).

const SPEC_FIELDS := ["schema", "fps", "frames", "label", "keys", "anchors", "props", "fits", "objects", "generators", "checks", "fix", "use", "channels", "detourRadius", "search", "goals", "flow", "idle", "fill", "look", "auto"]
## One key: {f, set, step?, src?}; src is written by the skills expander.
const KEY_FIELDS := ["f", "set", "step", "src"]
const USE_FIELDS := ["skill", "args", "f0"]
## Anchor fields by anchor kind, besides `kind`.
const ANCHOR_FIELDS := {"world": ["p"], "body": ["p"], "bone": ["bone", "offset"], "segment": ["from", "to", "t", "tMin", "offset", "reach"],
	"object": ["object", "local", "socket", "grasp"], "landmark": ["name"], "prop": ["prop", "point", "offset"], "person": ["person", "bone", "offset"]}
const PROP_FIELDS := ["hand", "origin", "points"]
const FIT_FIELDS := ["side", "anchor", "effector", "offset", "orient"]
## spec.objects[id]: a hinge or a carry (a body or a group), a switch (any record, moves nothing), a follow (rides a point of the body), a free
## entry (moves by keys and falls).
const OBJECT_FIELDS := {"hinge": ["pivot", "axis", "channel"], "carry": ["prop", "at", "along", "visible", "level", "grab", "release", "keys", "fall", "grasp", "mass", "spring"],
	"switch": ["visible", "level"], "follow": ["follow", "offset", "aim", "visible", "level"], "free": ["keys", "fall", "visible", "level", "spring"]}
const SPRING_FIELDS := ["length", "stiffness", "damping"]
const FALL_FIELDS := ["at", "onto", "bounce", "tumble", "v"]
const OBJECT_KEY_FIELDS := ["f", "pos", "rot", "aim", "roll", "lean"]
## turnFrom is ours (compiler/walk.gd), not CozyClay's.
const WALK_FIELDS := ["type", "f0", "steps", "step", "period", "swing", "halfWidth", "lift", "heading", "turnDistance", "pelvisHigh", "pelvisLow", "firstStep", "armSwing", "vary", "turnFrom"]
const CHECK_FIELDS := ["contacts", "orient", "below", "clearance", "appear", "supports", "allow", "limits", "mouthPoints"]
const CHECK_ENTRY_FIELDS := {
	"contacts": ["name", "point", "target", "tol", "when"], "orient": ["name", "from", "to", "along", "minCos", "when"], "below": ["name", "joint", "ref", "min", "when"],
	"clearance": ["name", "part", "object", "min", "frames"], "appear": ["name", "channel", "joint", "anchor", "tol"], "supports": ["object", "part", "tol"], "allow": ["part", "object", "depth"]}
const GOAL_FIELDS := ["name", "near", "above", "moved", "still", "speed", "tol", "by", "at", "mode", "after", "before"]
const PROBE_FIELDS := ["name", "distance", "position", "frames", "every"]
const REF_KINDS := ["joint", "bone", "prop", "anchor", "landmark", "object", "person"]
