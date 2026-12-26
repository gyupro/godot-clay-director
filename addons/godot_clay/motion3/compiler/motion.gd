extends RefCounted
## One compile: what was asked, its baked channels and its solved frames (the original's `out` and `ctx` in one object).
## License: AGPL-3.0-or-later (godot_clay). Nothing in here points back at the motion, so it is freed with its last reader.

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")

var sk: Sk
var spec: Dictionary
var scene: Dictionary
var fps := 30.0
var frame_count := 0
var f0 := 0                         # the timeline frame frames[0] is (a windowed compile)
var frames: Array = []              # {s, diag, c} per frame
var keys: Array = []
var baked: Dictionary = {}
var auto: Variant = null            # what the automatic rules did
var fixed: Dictionary = {}          # what each auto-fix did
var time_map: Variant = null        # Callable(f) -> f after a retime, or null
var hold: RefCounted = null         # object_keys.gd's hook while some carry has keys

# the fixes' options, and what they add to the arms per hand: {"l": {frame: value}, "r": {...}}
var grasp := true
var soft_reach := true
var keep_out: Variant = null        # {body, skip} while the arms are kept out of the body
var push := {"l": {}, "r": {}}
var swivel := {"l": {}, "r": {}}
var skin_push := {"l": {}, "r": {}}
var fk_arm := {"l": {}, "r": {}}

# what the fixes leave for QA to read
var flight_runs: Array = []         # the flights the flight fixes moved, [[a, b]] indexes of frames
var flight_pops: Dictionary = {}     # the POP issues of the frames before them, by "<joint> <index>"
var flight_moved: Dictionary = {}    # channel -> {frame: Vector3} they moved it by
var self_keys: Array = []            # {j, k, t, d0, d1?}: hand keys the self repair moved the hand off

# read off the baked channels, renewed by each rebake
var busy: Dictionary = {}
var idle: Array = []
var bake: Dictionary = {}           # caches that live as long as these baked channels

# picked once per compile
var sockets: Dictionary = {}
var rims: Dictionary = {}
var supports: Dictionary = {}
var cache: Dictionary = {}          # caches that live as long as the compile
var nest := 0
var error := ""                     # the first thing that cannot be compiled, in the original's words

func fail(message: String) -> void:
	if error == "": error = "MOTION_SPEC_INVALID: " + message

## A spec frame on the final timeline.
func mapped(f: float) -> float: return time_map.call(f) if time_map != null else f
func mapped_frame(f: float) -> float: return floor(time_map.call(f) + 0.5) if time_map != null else f

## The solved frame at timeline frame f inside the window, or null.
func own_frame(f: int) -> Variant: return frames[f - f0] if f >= f0 and f - f0 < frames.size() else null
