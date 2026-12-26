extends RefCounted
## The body that stands, talks and listens. A written take stands like a bust while its mouth moves; this lays over it what a person does with the rest, for any film:
##   who stands    has a stance of their own (how wide, which foot ahead, toes out) and never stands still: sways a little over the ankles and never the same way twice; every five to fifteen seconds the weight goes to the other
##                 leg: the hips over the standing foot and tipped, the free knee eases, the shoulders tilt against the hips; every ten to twenty-five seconds the freed foot is set somewhere else. The trunk's turn and lean and
##                 the way each arm hangs have times of their own, every two to five seconds. Free hands mostly do nothing. How much they do is the person's own (`restless`, from the seed): most hang or lie in each other for half a
##                 minute, a few are always at something; never the same thing twice in a row (IDLES): one hand takes the other wrist, both lie together low before the body, the arms are crossed, a hand below the other elbow, on the
##                 hip or behind the back, at the sleeve, at the collar, fingers that rub each other. A hold lasts until something ends it: a word, a surprise, somebody who comes, the weight that goes to the other leg.
##                 A hand that lies on the other arm really lies on it: it is laid there again after room.gd has moved the arms
##   who speaks    breathes in and lifts the shoulders before a line; takes a new stance with every phrase (turn, lean, tilt); the chest and the head go down together on the syllable that counts;
##                 on some phrases a free hand says something: the whole arm swings from the shoulder, the forearm after it; the hand leaves its rest in good time and comes up in a bow that runs into the stroke, the stroke
##                 ends on the stressed syllable. Every one has its own kind, way, reach, height and times (POSES, _how). Hands speak in stretches (_words): up once, one to five words of unequal size, held on some for a moment and on
##                 others for a second, then down for a phrase or two; one hand leads a stretch, mostly the same one. When the line is over or somebody else begins, it goes home
##   whose hand    goes anywhere, into a word or into a hold, takes the shoulder, the chest and a little of the weight along, a moment before it (_follows). A hand that the act has at a place of the body (a cup before the chest)
##   goes          is held nearer and further there, tips a little and dips on the words (_carry)
##   who listens   nods after the other's phrases, tilts the head, comes a little nearer with the whole body or takes it back; never in step with the speaker
##   who is met    somebody of the scene who comes up ("others") is answered with the body: it turns to them and the weight changes as they stop
##   what is felt  the expressions that are played move the chest and shoulders too (surprise draws back, sadness sinks), and say how the hands go (_mood): anger big, quick and often, with the trunk behind it; sadness small, low and
##                 seldom; joy wide and with both. A line that is said louder than the others (speech.gd) is said bigger too
## Every movement is a sum of soft pushes (submovements) that begin before the one before has ended, as in real arms: speed runs on through the middle of a gesture and comes to nothing only at rest. Where a hand turns round
## it goes in a loop: what goes to the side is a little ahead of what goes up and down.
## It runs after the body is written (written.gd) and before the eyes (gaze.gd, which keeps the head on its aim). A hand is only used when it hangs (nothing the act holds or reaches with) and the person stands; feet are only
## set anew where the act lets the person stand for a while, and they are back in their places before it lets them walk. Everything is a function of the input, the frame and the seed.   AGPL-3.0-or-later (not in CozyClay)
##
##   var told := Telling.scene(sk, {"iris": take, "finn": take}, frames)          THE ONE ENTRY for a scene, whatever its people do: see there. The same with everything said:
##   var told := Telling.together(sk, {"iris": {"take": take, "speech": own Speech or null, "other": "finn", "feel": [[expression, amount, second, held s], ...], "act": the Act (hands it leads stay),
##         "must": [{"at": second, "kind": "offer", "side": "r", "hold": 1.6}], "seed": hash(id)}, ...}, frames, {"amount": 1.0, "hands": 1.0, "stands": 1.0, "steps": 1.0, "fps": 24.0})
##         everybody of a scene in one call, so that they know of each other: who comes up to whom, never two who change the leg, begin or end something at the same time, or do the same thing. -> {id: Telling}
##   var t := Telling.new(sk, take.scale, hash(id)); t.run(take, frames, {.. the same for one person; "other": a Speech; "avoid": [seconds at which somebody else shifts the weight], "idle_by": what the others' hands do (their
##         idles), "others": [{"hips": their take's hips, "scale": its scale}]})
##   t.strokes -> [{t: second the stroke ends, side, kind, beat: the syllable's second, from, leaves, home}]      t.idles -> [[from, to, what, hand]]      t.shifts -> [seconds at which the weight goes to the other leg]
##   t.steps -> [[from, to, foot]]          the take is changed: {hips, quats, P}
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Life := preload("res://addons/godot_clay/motion3/life.gd")
const Room := preload("res://addons/godot_clay/motion3/room.gd")
const Orient := preload("res://addons/godot_clay/motion3/compiler/arm_orient.gd")
const Limbs := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const LIFT := [0.74, 1.90]  # s a hand takes to come up; every word has its own, and a long way takes longer

const STROKE := [0.28, 0.50]            # s the stroke takes, after a slow lift longer
const LAP := [0.40, 0.48]   # so much of that time is left when its stroke begins: the way bends, it has no corner
const STAY := [0.15, 1.10]  # s the hand stays up after the stroke
const BACK := [1.05, 2.05]  # s from there to rest again
const OVER := [0.02, 0.12]  # m: so high a hand goes over the other one on its way to that wrist and back: as high as it needs
const HOME := 1.0          # the arms' whole way home, against the time in which the hand leaves the wrist
const PAST := 0.026         # m between the middles of two hands that pass each other
const NEXT := 2.3           # s: a hand whose next word comes sooner than that, and in the same talk, waits for it before the belly
const PAUSE := 0.85         # s of silence between two lines that are still one talk
const UP := 4.0             # s: longer than that no hand stays away from its rest, whatever is said
const ROUND := 0.055        # s that what goes to the side is ahead of what goes up and down
const AHEAD := 0.085        # s that the upper arm is ahead of the forearm

const EASY := 0.86          # m/s: no hand of somebody calm goes faster than about this
const WEIGHT := [0.015, 0.032]          # m: how far the hips go over the standing leg from the middle
const LIST := 72.0          # deg the pelvis tips for every metre they go
const LEG := 0.9976         # how long a leg gets at most (8 degrees of knee, as knees.gd has it)
const SHRUG := [19.0, 22.5]             # deg the shoulders go up in a shrug
const WRIST := {"twist": [-80.0, 80.0], "flex": [-38.0, 38.0], "dev": [-22.0, 14.0]}      # deg: a gesture stays where a wrist is at ease
## Where an arm can be, in the chest's own frame, for the LEFT side (x + is out, y up, z ahead): upper arm, forearm, the fingers' way, the way the palm looks. ready = gathered before the stroke, stroke = on the word.
## Every gesture goes its own way about these (_how). HANG: the upper arm of who does nothing.
const HANG := Vector3(0.12, -0.99, 0.03)
const POSES := {
	"beat": {"ready": [Vector3(0.24, -0.95, 0.18), Vector3(-0.22, 0.10, 0.97), Vector3(-0.22, 0.22, 0.95), Vector3(-0.85, 0.40, -0.30)], "stroke": [Vector3(0.18, -0.84, 0.51), Vector3(0.00, -0.24, 0.97), Vector3(0.02, -0.28, 0.96), Vector3(-0.78, 0.60, 0.0)]},
	"open": {"ready": [Vector3(0.24, -0.96, 0.10), Vector3(-0.36, 0.02, 0.93), Vector3(-0.36, 0.10, 0.92), Vector3(-0.58, 0.78, 0.20)], "stroke": [Vector3(0.28, -0.82, 0.50), Vector3(0.38, -0.10, 0.92), Vector3(0.48, -0.15, 0.86), Vector3(-0.18, 0.96, 0.18)]},
	"aside": {"ready": [Vector3(0.24, -0.95, 0.20), Vector3(-0.50, 0.06, 0.86), Vector3(-0.52, 0.10, 0.84), Vector3(-0.60, 0.70, -0.20)], "stroke": [Vector3(0.58, -0.78, 0.24), Vector3(0.62, -0.20, 0.75), Vector3(0.74, -0.22, 0.63), Vector3(-0.10, 0.88, 0.45)]},
	"off": {"ready": [Vector3(0.28, -0.90, 0.34), Vector3(-0.58, 0.06, 0.81), Vector3(-0.58, 0.02, 0.81), Vector3(-0.20, -0.96, 0.0)], "stroke": [Vector3(0.48, -0.80, 0.36), Vector3(0.42, -0.24, 0.87), Vector3(0.56, -0.34, 0.75), Vector3(-0.15, -0.92, 0.25)]},
	"self": {"ready": [Vector3(0.36, -0.92, 0.12), Vector3(-0.30, -0.02, 0.95), Vector3(-0.36, 0.06, 0.93), Vector3(-0.90, 0.20, -0.40)], "stroke": [Vector3(0.38, -0.80, 0.46), Vector3(-0.78, 0.44, 0.44), Vector3(-0.92, 0.30, 0.0), Vector3(-0.15, -0.10, -0.98)]},
	"point": {"ready": [Vector3(0.24, -0.94, 0.24), Vector3(-0.14, 0.18, 0.97), Vector3(-0.12, 0.26, 0.96), Vector3(-0.70, -0.60, 0.20)], "stroke": [Vector3(0.20, -0.74, 0.64), Vector3(0.08, -0.04, 0.99), Vector3(0.09, -0.08, 0.99), Vector3(-0.60, -0.80, 0.0)]},
	"raise": {"ready": [Vector3(0.20, -0.97, 0.14), Vector3(-0.28, 0.00, 0.96), Vector3(-0.28, 0.06, 0.95), Vector3(-0.72, 0.60, -0.30)], "stroke": [Vector3(0.38, -0.80, 0.46), Vector3(0.10, 0.50, 0.86), Vector3(0.10, 0.62, 0.78), Vector3(-0.80, 0.36, -0.40)]},
	"frame": {"ready": [Vector3(0.30, -0.94, 0.14), Vector3(0.22, 0.06, 0.97), Vector3(0.18, 0.14, 0.97), Vector3(-0.96, 0.25, 0.0)], "stroke": [Vector3(0.24, -0.83, 0.50), Vector3(-0.08, -0.10, 0.99), Vector3(-0.10, -0.04, 0.99), Vector3(-0.97, 0.20, -0.05)]},
	"shrug": {"ready": [Vector3(0.18, -0.98, 0.02), Vector3(0.02, -0.26, 0.96), Vector3(0.0, -0.20, 0.98), Vector3(-0.75, 0.66, 0.0)], "stroke": [Vector3(0.36, -0.92, 0.15), Vector3(0.55, -0.06, 0.83), Vector3(0.64, -0.05, 0.77), Vector3(-0.12, 0.98, 0.15)]},
	"low": {"ready": [Vector3(0.16, -0.98, 0.10), Vector3(-0.12, -0.64, 0.76), Vector3(-0.14, -0.62, 0.77), Vector3(-0.95, 0.20, -0.25)], "stroke": [Vector3(0.32, -0.87, 0.37), Vector3(0.38, -0.50, 0.78), Vector3(0.47, -0.50, 0.73), Vector3(-0.42, 0.78, 0.45)]},
	"again": {"ready": [Vector3(0.22, -0.95, 0.20), Vector3(-0.26, -0.12, 0.96), Vector3(-0.28, -0.04, 0.96), Vector3(-0.75, 0.62, 0.0)], "stroke": [Vector3(0.24, -0.85, 0.47), Vector3(0.14, -0.28, 0.95), Vector3(0.20, -0.32, 0.93), Vector3(-0.50, 0.86, 0.05)]},
	"wait": {"stroke": [Vector3(0.20, -0.975, 0.08), Vector3(-0.40, -0.44, 0.80), Vector3(-0.44, -0.46, 0.77), Vector3(-0.86, 0.36, -0.36)]},
	"held": {"stroke": [Vector3(0.24, -0.86, 0.45), Vector3(-0.67, -0.54, 0.51), Vector3(-0.66, -0.64, 0.42), Vector3(-0.30, -0.10, -0.95)]},          # the arm whose wrist the other hand takes, and the other one
	"takes": {"stroke": [Vector3(0.31, -0.83, 0.47), Vector3(-0.62, -0.44, 0.65), Vector3(-0.78, -0.52, 0.32), Vector3(-0.20, -0.15, -0.97)]},
	"low_held": {"stroke": [Vector3(0.05, -0.92, 0.38), Vector3(-0.52, -0.53, 0.65), Vector3(-0.42, -0.86, 0.28), Vector3(-0.30, -0.05, -0.95)]},          # the same low before the body
	"low_takes": {"stroke": [Vector3(0.13, -0.83, 0.54), Vector3(-0.58, -0.46, 0.66), Vector3(-0.62, -0.74, 0.25), Vector3(-0.25, -0.10, -0.96)]},
	"under": {"stroke": [Vector3(0.24, -0.82, 0.52), Vector3(-0.95, -0.17, 0.26), Vector3(-0.95, -0.10, -0.30), Vector3(0.10, 0.20, -0.97)]},          # crossed arms, on the way there: the one below, the one that is laid on it (CROSS says where they lie)
	"over": {"stroke": [Vector3(0.27, -0.76, 0.59), Vector3(-0.97, 0.03, 0.24), Vector3(-0.98, 0.10, -0.05), Vector3(-0.10, -0.60, -0.79)]},
	"elbow_held": {"stroke": [Vector3(0.09, -0.87, 0.48), Vector3(-0.27, -0.79, 0.55), Vector3(-0.22, -0.90, 0.36), Vector3(-0.93, -0.05, -0.36)]},          # the arm that is held below the elbow, and the one that comes across
	"elbow_takes": {"stroke": [Vector3(0.08, -0.84, 0.54), Vector3(-0.93, -0.16, 0.33), Vector3(-0.97, 0.00, -0.22), Vector3(-0.15, -0.45, -0.88)]},
	"hip": {"stroke": [Vector3(0.64, -0.74, -0.20), Vector3(-0.48, -0.86, 0.12), Vector3(-0.30, -0.55, 0.78), Vector3(-0.93, -0.10, -0.35)]},
	"back": {"stroke": [Vector3(0.36, -0.86, -0.36), Vector3(-0.76, -0.50, -0.42), Vector3(-0.86, -0.50, -0.05), Vector3(0.0, 0.10, -0.99)]},
	"collar": {"stroke": [Vector3(0.30, -0.66, 0.69), Vector3(-0.62, 0.66, 0.42), Vector3(-0.70, 0.62, -0.10), Vector3(-0.20, -0.20, -0.96)]},
	"offer": {"ready": [Vector3(0.16, -0.95, 0.24), Vector3(-0.10, -0.14, 0.98), Vector3(-0.10, -0.08, 0.99), Vector3(-0.65, 0.76, 0.0)], "stroke": [Vector3(0.13, -0.82, 0.56), Vector3(-0.04, 0.02, 1.0), Vector3(-0.04, 0.0, 1.0), Vector3(-0.05, 1.0, 0.0)]}}
## Which gesture a phrase gets: how likely each is, and what a feeling makes of that (anger strikes, points and sweeps away, sadness stays low or goes to the own chest, joy gives with both hands).
const CHOICE := {"beat": 20.0, "open": 17.0, "both": 9.0, "aside": 9.0, "off": 8.0, "raise": 9.0, "low": 8.0, "frame": 7.0, "point": 6.0, "self": 6.0, "shrug": 6.0}
const MOODS := {"anger": {"beat": 1.2, "off": 2.0, "point": 3.0, "aside": 1.0, "low": -0.9, "self": -0.5, "shrug": -0.6, "both": -0.3}, "sadness": {"low": 5.0, "self": 0.6, "beat": -0.4, "point": -1.0, "raise": -0.9, "aside": -0.5, "off": -0.5, "frame": -0.6, "both": -0.6},
	"smile": {"both": 1.6, "open": 0.7, "frame": 0.8, "raise": 0.5, "off": -0.7, "point": -0.6}, "surprise": {"both": 1.0, "raise": 1.0, "low": -0.5}, "doubt": {"shrug": 2.0, "aside": 0.8, "point": -0.6}}
const BOTH := ["both", "frame", "shrug"]
## What free hands do while nobody asks them to: how likely, from how many seconds to how many, with both hands? A hold (HOLDS) has only the least time here: it goes on until something ends it (_idles).
const IDLES := {"takes": [1.0, 5.0, 13.0, true], "clasp": [1.2, 6.0, 20.0, true], "cross": [1.0, 7.5, 20.0, true], "elbow": [0.8, 7.0, 15.0, true], "cuff": [0.6, 4.4, 5.8, true], "hip": [0.7, 5.0, 13.0, false], "back": [0.7, 6.0, 16.0, false],
	"collar": [0.5, 5.0, 7.0, false], "fingers": [0.6, 2.4, 6.0, false], "swings": [0.35, 2.0, 3.6, false]}
const HOLDS := ["takes", "clasp", "cross", "elbow", "hip", "back"]
const HANGS := [38.0, 3.6]          # s that free hands do nothing, about: of the quietest and of the most restless person. The times have a long tail
const LASTS := [48.0, 6.5]          # s a hold lasts when nothing ends it before, about: of the same two
const BEFORE := 0.10          # s that the trunk and the shoulder are ahead of the hand they go with
const SHARE := {"turn": 10.0, "out": 6.0, "lean": 7.5, "tilt": 5.5, "up": 18.0, "fore": 37.0, "weight": 0.017}          # what they do for every metre the hand goes: deg (weight: m)
const STRETCH := 3.6          # s between the first and the last word that a hand says before it goes home
const BREAK := 0.7          # s hands hang at least before they go up for a word
const APART := 8.0          # s between the same thing done by two people
const NEAR := 4.0          # m: who stands further off than that is not looked at
## A hand that lies on the own body, for the LEFT side: the bone it goes along with, the wrist's place at rest (rig m), the fingers' way, the palm's, the elbow's.
const PUTS := {"hip": ["Hips", Vector3(0.210, 1.035, -0.030), Vector3(-0.30, -0.55, 0.78), Vector3(-0.93, -0.10, -0.35), Vector3(0.85, 0.0, -0.50)],
	"clasp": ["Hips", Vector3(0.020, 1.045, 0.224), Vector3(-0.42, -0.86, 0.28), Vector3(-0.30, -0.05, -0.95), Vector3(0.72, -0.60, -0.15)],
	"back": ["Hips", Vector3(-0.010, 1.060, -0.205), Vector3(-0.86, -0.50, -0.05), Vector3(0.0, 0.10, -0.99), Vector3(0.75, 0.0, -0.60)],
	"collar": ["Spine2", Vector3(-0.010, 1.318, 0.196), Vector3(-0.66, 0.70, -0.25), Vector3(-0.20, -0.25, -0.95), Vector3(0.50, -0.85, 0.0)]}
## Crossed arms, for the LEFT arm below and the RIGHT one on it (rig m, in the chest's frame at rest): the wrist below, where it waits until the other arm has passed, its fingers' way and its palm's; how far from the elbow the
## other palm lies on that forearm, which way it lies off it, how far, its fingers' way; the way of both elbows, and how far the upper hand goes round before the other one. The hand below ends under the other forearm, both forearms touch where they cross.
const CROSS := {"wrist": Vector3(-0.026, 1.177, 0.186), "waits": Vector3(0.060, 1.130, 0.210), "way": Vector3(-0.930, -0.186, -0.305), "palm": Vector3(0.30, 0.10, -0.95), "at": 0.583, "off": Vector3(0.0, 0.732, 0.682), "lies": 0.069, "over": Vector3(0.930, -0.092, -0.172), "low_elbow": Vector3(0.204, -0.840, 0.500), "elbow": Vector3(-0.187, -0.790, 0.585), "round": 0.05}
const STANCE := {"wide": [0.150, 0.300], "ahead": 0.085, "toes": [-5.0, 11.0]}          # rig m between the ankles, one before the other; deg more or less than the act has them

const FINGERS := {"Index": 0.30, "Middle": 0.46, "Ring": 0.60, "Pinky": 0.66, "Thumb": 0.60}      # how much of the loose hand's curl each finger keeps in an open hand: never a flat board, never a claw
const OPENS := {"beat": 0.55, "open": 1.0, "aside": 1.0, "off": 0.9, "self": 0.75, "point": 0.6, "raise": 0.7, "frame": 0.8, "shrug": 0.9, "low": 0.45, "again": 0.7, "offer": 1.0}          # how far a gesture opens the hand

var sk: Sk; var s: float; var seed_ := 0; var fps := 24.0; var strokes := []; var shifts := []; var idles := []; var steps := []

var liveliness := 0.6; var prefer := "r"; var _tips := 1.0; var _tempo := 1.0; var _lay := {}          # [hand, frame] -> where it lay against the hand it holds, in the chest's frame
var _again := {}; var _pace := 1.0          # how slowly the free hands go about it (who is sad takes longer)
var restless := 0.5          # how often this person's free hands do something: 0 = they hang, or lie in each other, for half a minute and more; 1 = always at something. Three of ten are near 0, two of ten near 1
var crowd := 1          # how many others stand near: the more, the nearer to each other in time may two of them do something
var _rooms := {}          # how far crossed arms have to be before the belly

func _init(skeleton: Sk, scale: float, p_seed: int) -> void:
	sk = skeleton; s = scale; seed_ = p_seed; var rng := _rng("person"); liveliness = rng.randf_range(0.55, 0.9); prefer = "r" if rng.randf() < 0.68 else "l"; _tips = rng.randf_range(0.8, 1.2); _tempo = rng.randf_range(0.86, 1.14)
	var x := _rng("restless").randf(); restless = 0.5 * x if x < 0.30 else 0.30 + 0.85 * (x - 0.30) if x < 0.78 else 0.78 + 1.0 * (x - 0.78)

## THE ONE ENTRY for a scene: lays all this over every written person in it, whatever they do there. Call it once, after the bodies are written (Written.body) and before the eyes (gaze.gd):
##     Telling.scene(sk, {"jo": jo, "sam": sam}, frames)
## people: {name: the take that Written.body gave} is enough; {name: {"take": the take, "act", "speech", "other", "feel", "must", "seed"}} says more (see the top). "act" is worth giving: with it a hand that the act leads stays where
## it is. A take may also carry these itself (take.act = a, take.speech = ...). Who walks is left alone while they walk, who sits keeps the hands where they are, who was not written well is passed over.
## A take is changed once: whoever has been told already (here or by together) is left as they are, so a scene, a base scene and written.gd may all call it. -> {name: Telling}      o: as together
static func scene(skeleton: Sk, people: Dictionary, n: int, o := {}) -> Dictionary:
	var who := {}
	for id: Variant in people:
		var w: Dictionary = people[id]
		if not w.has("take"):
			w = {"take": people[id]}
			for k: String in ["act", "speech", "other", "feel", "must", "seed"]: if people[id].has(k): w[k] = people[id][k]
		if str(w.take.get("error", "")) == "" and w.take.has("quats"): who[id] = w
	return together(skeleton, who, n, o)

## Everybody of a scene, one after the other, each knowing what those near them do and when (see the top). who: {id: {"take", "speech", "other": the id or the Speech of the one listened to (nothing: everybody else), "feel", "act", "must", "seed"}}
static func together(skeleton: Sk, who: Dictionary, n: int, o := {}) -> Dictionary:
	var out := {}; var moved := {}; var did := {}
	for id: Variant in who:
		var w: Dictionary = who[id]; var one := new(skeleton, w.take.scale, int(w.get("seed", hash(id)))); out[id] = one
		if w.take.get("told", false): continue
		var rest := who.keys().filter(func(k: Variant) -> bool: return k != id); var to: Variant = w.get("other")
		if to == null:
			var said := rest.map(func(k: Variant) -> Variant: return who[k].get("speech")).filter(func(x: Variant) -> bool: return x != null)
			to = null if said.is_empty() else said[0] if said.size() == 1 else said[0].get_script().all_of(said)
		elif who.has(to): to = who[to].get("speech")
		var far := {}
		for k: Variant in rest: far[k] = _between_them(w.take, who[k].take, n)
		var near := rest.filter(func(k: Variant) -> bool: return far[k] < NEAR); near.sort_custom(func(a: Variant, b: Variant) -> bool: return far[a] < far[b]); var avoid := []; var by := []          # only those near count, and the two nearest most of all
		for i in near.size(): avoid.append_array(moved.get(near[i], [])); by.append_array(did.get(near[i], []).map(func(q: Array) -> Array: return q + [i < 2]))
		var now := {"speech": w.get("speech"), "other": to, "feel": w.get("feel", []), "act": w.get("act"), "must": w.get("must", []), "avoid": avoid, "idle_by": by, "crowd": maxi(1, near.size()), "others": rest.map(func(k: Variant) -> Dictionary: return {"hips": who[k].take.hips, "scale": who[k].take.scale})}
		now.merge(o); one.run(w.take, n, now); moved[id] = one.shifts; did[id] = one.idles.filter(func(q: Array) -> bool: return q[2] != "says"); w.take.told = true
	return out

## The nearest two people come to each other (m), looked at once a second.
static func _between_them(a: Dictionary, b: Dictionary, n: int) -> float:
	var least := INF
	for f in range(0, mini(n, mini(a.hips.size(), b.hips.size())), 24): var d: Vector3 = a.hips[f] * float(a.scale) - b.hips[f] * float(b.scale); least = minf(least, Vector2(d.x, d.z).length())
	return least

## How long two people keep from each other's moments: `s` seconds for two, less where many stand together, or the last one would never get a turn.
func _apart_by(sec: float) -> float: return sec * minf(1.0, 1.6 / maxf(1.0, crowd))

func _rng(what: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new(); r.seed = hash("%d %s" % [seed_, what]); return r

func run(out: Dictionary, n: int, o := {}) -> void:
	strokes = []; shifts = []; idles = []; steps = []; _rooms = {}; crowd = o.get("crowd", 1); var amount: float = o.get("amount", 1.0); if n < 2 or amount <= 0.0: return
	fps = o.get("fps", 24.0); var J: Dictionary = sk.index; var nj := sk.names.size(); var S: Array[Sk.State] = []
	for f in n:
		var l: Array[Quaternion] = []
		for j in nj: var q := (f * nj + j) * 4; l.append(Quaternion(out.quats[q], out.quats[q + 1], out.quats[q + 2], out.quats[q + 3]).normalized())
		S.append(sk.fk(l, out.hips[f]))
	var ways := _still(S, n); var still: PackedFloat64Array = ways[0]; var calm: PackedFloat64Array = ways[1]; var own: Variant = o.get("speech"); var other: Variant = o.get("other"); var act: Variant = o.get("act"); var led := {"l": [], "r": []}
	for k: String in led: for f in n: led[k].append(clampf(act.led(f, k), 0.0, 1.0) if act != null else 0.0)
	var put := {"l": _put(S, n, act, led.l, "l"), "r": _put(S, n, act, led.r, "r")}          # hands that hold on to something in the world
	var plan := {"lean": [], "turn": [], "tilt": [], "head_x": [], "head_y": [], "head_z": [], "shift": [], "hips": [], "ahead": [], "arm_l": [], "arm_r": [], "bend_l": [], "bend_r": [], "out_l": [], "out_r": [], "go_l": [], "go_r": [], "own_turn": [], "own_lean": [], "own_tilt": [], "own_head": [], "own_shift": [], "own_ahead": [], "met_turn": [], "met_hips": [], "met_ahead": [], "rest_turn": [], "rest_lean": [], "near": [], "high": [], "tip": [], "roll": [], "round": []}      # steps: [[from second, over seconds, value]], each from where the one before left it
	var pulses := {"lean": [], "head_x": [], "up_l": [], "up_r": [], "dip": []}                                            # [second, rise, fall, amount] or [from, to, in, out, amount]
	var holds := {"lean": [], "head_x": [], "head_z": [], "turn": [], "up_l": [], "up_r": []}
	var feel: Array = o.get("feel", []); var ground := _grounds(S, n, calm); var feet := {"l": [], "r": []}
	if o.get("stands", 1.0) > 0.0: _stands(own, other, n / fps, o.get("avoid", []), plan, _met(S, n, o.get("others", out.get("others", [])), plan), ground if o.get("steps", 1.0) > 0.0 else [], feet, put)
	if other != null: _listener(other, own, plan, pulses)
	_felt(feel, holds); var carried := {"l": _carried(n, act, led.l, "l"), "r": _carried(n, act, led.r, "r")}; _carries(own, n / fps, plan, pulses)
	var gest := {"l": {"pose": [], "w": [], "curl": [], "beat": [], "takes": [], "puts": []}, "r": {"pose": [], "w": [], "curl": [], "beat": [], "takes": [], "puts": []}}
	if o.get("hands", 1.0) > 0.0: _hands(S, n, still, led, own, o, gest, plan, pulses, holds)
	if own != null: _speaker(own, plan, pulses, feel)          # (the trunk turns with the hand that speaks)
	if o.get("stands", 1.0) > 0.0 and o.get("hands", 1.0) > 0.0: _idles(S, n, calm, led, own, other, o, gest, plan)
	for l: Array in plan.values(): l.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var all := []; var were := {"l": PackedVector3Array(), "r": PackedVector3Array()}; var are := {"l": PackedVector3Array(), "r": PackedVector3Array()}; var alive: float = o.get("stands", 1.0)
	for f in n:
		var firm := 0.0          # who holds on to something in the world does not go far from it
		for k: String in put: if put[k].has(f): firm = maxf(firm, put[k][f][2])
		var t := f / fps; var st := S[f]; var w := still[f] * amount * (1.0 - 0.5 * firm); var e := calm[f] * amount * alive * (1.0 - 0.5 * firm); var idle := 1.0
		if own != null: for l: Array in own.lines: idle = minf(idle, 1.0 - 0.8 * _soft((t - l[0] + 0.9) / 0.9) * (1.0 - _soft((t - l[1] - 0.2) / 1.0)))          # the words have the trunk while they last
		var v := {}
		for k: String in plan: v[k] = _step(plan[k], t)
		v.ahead += 0.0036 * v.lean          # (what the words push stays in the trunk)
		for k: String in pulses:
			var sum: float = v.get(k, 0.0)
			for p: Array in pulses[k]: sum += p[3] * _bump(t - p[0], p[1], p[2])
			v[k] = sum
		for k: String in holds:
			var sum: float = v.get(k, 0.0)
			for p: Array in holds[k]: sum += p[4] * _soft((t - p[0]) / p[2]) * (1.0 - _soft((t - p[1]) / p[3]))
			v[k] = sum
		# nobody stands still: a slow way over the ankles, the trunk's own small wander, and no two seconds alike
		v.ahead += (0.0205 * _wander(0, t, 1.25, 0.95) + 0.0035 * _wander(1, t, 0.6) + v.own_ahead) * alive + v.met_ahead; v.shift += (0.0070 * _wander(2, t, 1.7) + v.own_shift) * alive; v.hips += v.met_hips
		v.turn += (1.9 * _wander(3, t, 1.7) + v.own_turn + v.rest_turn) * alive * idle + v.met_turn; v.lean += (1.3 * _wander(4, t, 1.4) + v.own_lean + v.rest_lean) * alive * idle; v.tilt += (0.9 * _wander(5, t, 1.6) + v.own_tilt) * alive; v.head_y += 0.9 * _wander(6, t, 1.0) * alive; v.head_z += (0.9 * _wander(7, t, 1.3) + v.own_head) * alive; _follows(v, _goes(gest.l, plan.go_l, 1.0, t + BEFORE), _goes(gest.r, plan.go_r, -1.0, t + BEFORE))
		if e > 0.0: for g: Dictionary in ground: if t >= g.a - 0.01 and t <= g.b + 0.01: v.feet = {"l": _placed(feet.l, t), "r": _placed(feet.r, t), "x": g.x, "z": g.z}
		for k: String in ["l", "r"]: were[k].append(st.P[J[("Left" if k == "l" else "Right") + "Arm"]] * s)
		var stands := _body(st, v, w, e, {"l": 1.0 - led.l[f], "r": 1.0 - led.r[f]}); all.append(v)
		for k: String in put: if put[k].has(f): _held_back(st, "Left" if k == "l" else "Right", put[k][f][0], put[k][f][2], stands)
		for k: String in ["l", "r"]:
			var side := "Left" if k == "l" else "Right"; var sg := 1.0 if k == "l" else -1.0; var up: float = v["up_" + k] * w
			var fore: float = v["fore_" + k] * w
			if absf(up) + absf(fore) > 0.01:          # the shoulder goes up and forward, the arm hangs from it and does not spread like a wing
				var c := _chest(st); var sh: int = J[side + "Shoulder"]; var a: int = J[side + "Arm"]; var hangs: float = 0.9 * (1.0 - led[k][f]); sk.rotate_subtree(st, sh, st.P[sh], Basis(c.y.normalized(), -sg * deg_to_rad(fore)) * Basis(c.z.normalized(), sg * deg_to_rad(up)))
				sk.rotate_subtree(st, a, st.P[a], Basis(c.z.normalized(), -sg * deg_to_rad(up * hangs)) * Basis(c.y.normalized(), sg * deg_to_rad(fore * hangs)))
			are[k].append(st.P[J[side + "Arm"]] * s)
	for k: String in ["l", "r"]:
		var side := "Left" if k == "l" else "Right"; var late := _lags(were[k], are[k], n); var no := 20 if k == "l" else 30
		for f in n:
			var t := f / fps; var free: float = (1.0 - led[k][f]) * calm[f] * amount
			var go: float = all[f]["go_" + k]
			_arm(S[f], side, gest[k], t, late[f] * free, late[maxi(0, f - 2)] * free, (all[f]["arm_" + k] + 1.05 * go + 1.6 * _wander(no, t, 1.5) * alive) * free, (all[f]["bend_" + k] + 0.80 * go + 1.9 * _wander(no + 1, t, 1.3) * alive) * free, (all[f]["out_" + k] - 0.10 * go) * free, no)
			if carried[k][f] > 0.001: _carry(S[f], side, all[f], carried[k][f] * minf(1.0, amount), t)
			if put[k].has(f): var h: Array = put[k][f]; var to: int = J[side + "Hand"]; Life.reach(sk, S[f], J[side + "Arm"], J[side + "ForeArm"], to, S[f].P[to].lerp(h[0], h[2]), Basis(S[f].R[to].orthonormalized().get_rotation_quaternion().slerp((h[1] as Basis).orthonormalized().get_rotation_quaternion(), h[2])))
	_put_hands(S, gest, calm); _hold_wrists(S, gest, calm)
	var P := PackedVector3Array(); var quats := PackedFloat32Array(); var root := PackedVector3Array()
	for st: Sk.State in S:
		var l := sk.to_local(st); root.append(l.hips); P.append_array(st.P)
		for q: Quaternion in l.quats: quats.append_array([q.x, q.y, q.z, q.w])
	out.P = P; out.quats = quats; out.hips = root
	Room.run(sk, out, n, s)
	if gest.l.takes.size() or gest.r.takes.size():          # an arm that was given more room takes its hand along: it goes back on the wrist it held
		quats = out.quats; P = out.P
		for f: int in _hold_wrists([], gest, calm, out):
			var st: Sk.State = _again[f]; var l := sk.to_local(st)
			for j in nj: var q := (f * nj + j) * 4; var x: Quaternion = l.quats[j]; quats[q] = x.x; quats[q + 1] = x.y; quats[q + 2] = x.z; quats[q + 3] = x.w; P[f * nj + j] = st.P[j]
		out.quats = quats; out.P = P; _again = {}

## The stretches in which the person stands: from and to (seconds), whether they walk or step before and after it, which way the feet look there (z, x to its left), how the ankles are apart (rig m).
func _grounds(S: Array[Sk.State], n: int, calm: PackedFloat64Array) -> Array:
	var out := []; var from := -1; var J: Dictionary = sk.index
	for f in n + 1:
		var on := f < n and calm[f] > 0.0
		if on and from < 0: from = f
		if on or from < 0: continue
		var st := S[from]; var z := Vector3.ZERO
		for k: String in ["Left", "Right"]: var d := st.P[J[k + "ToeBase"]] - st.P[J[k + "Foot"]]; z += Vector3(d.x, 0.0, d.z).normalized()
		z = z.normalized(); var x := Vector3.UP.cross(z); var gap := st.P[J.LeftFoot] - st.P[J.RightFoot]
		out.append({"a": from / fps, "b": (f - 1) / fps, "before": from > 0, "after": f < n, "x": x, "z": z, "wide": gap.dot(x), "long": gap.dot(z)}); from = -1
	return out

## Where a foot is at second t against where the act has it: [to its left, ahead (rig m), turned (deg), the heel up (deg), off the floor (rig m), and the first two as the hips follow them]. list: [from, over, left, ahead, turned]
func _placed(list: Array, t: float) -> Array:
	var x := 0.0; var z := 0.0; var turn := 0.0; var peel := 0.0; var up := 0.0; var hx := 0.0; var hz := 0.0
	for q: Array in list:
		if t <= q[0] - 0.25: break
		var u := clampf((t - q[0]) / q[1], 0.0, 1.0); var go := _soft((u - 0.24) / 0.76); var far := Vector2(q[2] - x, q[3] - z).length(); var on := _soft((t - q[0] + 0.25) / 1.35)
		hx = lerpf(hx, q[2], on); hz = lerpf(hz, q[3], on)
		peel = (9.0 + 70.0 * far) * smoothstep(0.0, 0.34, u) * (1.0 - smoothstep(0.34, 0.86, u)); up = (0.010 + 0.12 * far) * pow(sin(PI * clampf((u - 0.24) / 0.76, 0.0, 1.0)), 2.0)
		x = lerpf(x, q[2], go); z = lerpf(z, q[3], go); turn = lerpf(turn, q[4], go)
	return [x, z, turn, peel, up, hx, hz]

## Somewhere else for foot k, near where it is: wider or nearer, more ahead or back, the toes out or in. null: nothing that would be worth the step.
func _other_place(k: String, g: Dictionary, feet: Dictionary, rng: RandomNumberGenerator) -> Variant:
	var sg := 1.0 if k == "l" else -1.0; var now := _placed(feet[k], 1e6); var stays := _placed(feet["r" if k == "l" else "l"], 1e6)
	for tries in 12:
		var wide := rng.randf_range(STANCE.wide[0], STANCE.wide[1]); var ahead := rng.randf_range(-1.0, 1.0) * float(STANCE.ahead); var toes := rng.randf_range(STANCE.toes[0], STANCE.toes[1])
		var to := Vector2(stays[0] + sg * (wide - float(g.wide)), stays[1] + sg * (ahead - float(g.long) * 1.0)); var far := to.distance_to(Vector2(now[0], now[1]))
		if far > 0.040 and far < 0.120: return [to.x, to.y, sg * toes]
	return null

## How much of its arc over the other hand a taking hand has at frame f, on its way there (0) or back (1).
func _over(q: Array, way: int, f: int) -> float: return _bell((f / fps - float(q[2 * way])) / (float(q[1 + 2 * way]) * (1.0 if way == 0 else HOME)))

## How high that arc has to be (m) so that the two hands pass each other. at: (frame, height) -> the state there.
func _high(us: Dictionary, q: Array, way: int, calm: PackedFloat64Array, first: float, at: Callable) -> float:
	var high := first
	for again in 6:
		var lack := 0.0
		for f: int in us: if f % 2 == 0 and _over(q, way, f) > 0.25: lack = maxf(lack, PAST - _apart(at.call(f, calm[f] * high * _over(q, way, f))))
		if lack <= 0.001 or high >= OVER[1]: break
		high = minf(OVER[1], high + maxf(0.012, lack))
	return high

## How far the two hands are from each other (m): the lines through palms and fingers.
func _apart(st: Sk.State) -> float:
	var l := []; var least := INF
	for side: String in ["Left", "Right"]: l.append([["Hand", "HandIndex1"], ["Hand", "HandPinky1"], ["HandIndex1", "HandIndex3"], ["HandMiddle1", "HandMiddle3"], ["HandPinky1", "HandPinky3"]].map(func(x: Array) -> Array: return [st.P[sk.index[side + x[0]]], st.P[sk.index[side + x[1]]]]))
	for a: Array in l[0]:
		for b: Array in l[1]: var c := Geometry3D.get_closest_points_between_segments(a[0], a[1], b[0], b[1]); least = minf(least, c[0].distance_to(c[1]))
	return least * s

## How far a hand is meant to be from where it hangs at second t, in the chest's frame with + x out (m). g: its gestures, go: how its arm swings, sg: 1 left, -1 right.
func _goes(g: Dictionary, go: Array, sg: float, t: float) -> Vector3:
	var out := Vector3(0.0, 0.0, 0.0065 * _step(go, t) * s); var w := _weight_at(g, t)
	if w > 0.0: out = out * (1.0 - w) + (_hand(_pose_at(g, t)) * Vector3(sg, 1.0, 1.0) - _hand([HANG, Vector3(0.05, -0.97, 0.2).normalized()])) * w
	return out

## No arm goes anywhere alone: its shoulder comes forward and up with it, the chest turns and leans after it, the weight follows a little. As far as the hands go and as fast, on every way: into a word, from word to word, into a hold and out of it.
func _follows(v: Dictionary, l: Vector3, r: Vector3) -> void:
	v.turn += _bound(-SHARE.turn * (l.z - r.z) + SHARE.out * (l.x - r.x), 2.4); v.lean += _bound(SHARE.lean * (l.z + r.z), 3.0); v.tilt += SHARE.tilt * (l.y + l.x - r.y - r.x); v.shift += SHARE.weight * (l.x - r.x); v.ahead += 0.7 * SHARE.weight * (l.z + r.z)
	var both := 1.0 + 0.35 * clampf(minf(l.z, r.z) / 0.15, 0.0, 1.0)          # (both arms at once cannot turn the chest: the shoulders do more of it)
	for q: Array in [["l", l], ["r", r]]: var d: Vector3 = q[1]; v["up_" + q[0]] += both * SHARE.up * maxf(-0.05, d.y + 0.4 * d.x); v["fore_" + q[0]] = _bound(both * SHARE.fore * d.z + v.round, 17.0)

## A hand that the act has at a place of the own body (a cup before the chest) has a life of its own there: how much of it, for every frame. Nothing on the way there and back, nothing for a hand that holds on to something in the world.
func _carried(n: int, act: Variant, led: Array, k: String) -> PackedFloat64Array:
	var on := PackedFloat64Array(); on.resize(n)
	if act == null: return on
	var names: Array = act.spec.anchors.keys().filter(func(q: String) -> bool: return act.spec.anchors[q].kind == "body"); var was := {}; var last := -1e6; var next := 1e6; var steady := []
	for f in n:
		if names.is_empty() or led[f] < 0.999: steady.append(false); continue
		var now: Dictionary = act.now(f); var all := 0.0; var same := true
		for q: String in names: var w: float = now.get("w_%s_%s" % [q, k], 0.0); all += w; same = same and absf(w - float(was.get(q, w))) < 1e-4; was[q] = w
		steady.append(all > 0.999 and same)
	for f in n:
		if not steady[f]: last = f
		on[f] = f - last
	for f in range(n - 1, -1, -1):
		if not steady[f]: next = f
		on[f] = _soft((on[f] / fps - 0.1) / 1.0) * _soft(((next - f) / fps - 0.1) / 0.8)
	return on

## What such a hand does: every three to six seconds it is held a little nearer or further, higher or lower, tipped otherwise; and it dips on the words that count.
func _carries(own: Variant, long: float, plan: Dictionary, pulses: Dictionary) -> void:
	var rng := _rng("carries"); var t := -1.0; var at := {"near": 0.0, "high": 0.0, "tip": 0.0, "roll": 0.0}; const MOST := {"near": 0.013, "high": 0.012, "tip": 5.0, "roll": 5.0}
	while t < long:
		for q: String in at: var step := rng.randf_range(0.7, 1.5) * (1.0 if at[q] < -0.3 or (at[q] < 0.3 and rng.randf() < 0.5) else -1.0); at[q] = clampf(at[q] + step, -1.0, 1.0); plan[q].append([t + rng.randf_range(0.0, 0.35), rng.randf_range(1.1, 1.8), at[q] * MOST[q]])
		t += rng.randf_range(2.6, 5.6)
	if own != null: for p: Dictionary in own.phrases(): pulses.dip.append([p.beat + 0.03, 0.20, 0.42, -0.013 * p.strength])

func _carry(st: Sk.State, side: String, v: Dictionary, u: float, t: float) -> void:
	var J: Dictionary = sk.index; var hand: int = J[side + "Hand"]; var c := _chest(st); var free := INF; var sg := 1.0 if side == "Left" else -1.0
	for q: String in ["Hand", "HandMiddle1", "HandMiddle4"]:          # where it lies on the body there is no room for that
		for l: Array in [["Hips", "Neck", 0.13], ["Neck", "Head", 0.10], [side + "UpLeg", side + "Leg", 0.09]]: var p := st.P[J[side + q]]; free = minf(free, p.distance_to(Geometry3D.get_closest_point_to_segment(p, st.P[J[l[0]]], st.P[J[l[1]]])) - l[2])
	u *= smoothstep(0.02, 0.09, free * s)
	if u < 0.001: return
	var off := Vector3(0.007 * _wander(50, t, 2.1), v.high + v.dip + 0.008 * _wander(51, t, 1.5), v.near + 0.007 * _wander(52, t, 1.8)).limit_length(0.032); var ax := (st.P[hand] - st.P[J[side + "ForeArm"]]).normalized()
	var by := Basis(c.x.normalized(), deg_to_rad(v.tip + 2.5 * _wander(53, t, 1.7)) * u) * Basis(ax, deg_to_rad(v.roll + 2.0 * _wander(54, t, 1.9)) * u)
	Life.reach(sk, st, J[side + "Arm"], J[side + "ForeArm"], hand, st.P[hand] + c * off * (u / s), by * st.R[hand], (c * Vector3(sg, -0.2, -0.3)).normalized() * (0.10 * u * (0.5 + 0.5 * _wander(55, t, 2.3))))

## Up and down again, softly, for x from 0 to 1.
func _bell(x: float) -> float: return _soft(x * 2.0) * (1.0 - _soft(x * 2.0 - 1.0))

## Where one hand holds the other arm or both arms are crossed, in the states S, or in those of a finished take (then the changed ones are left in _again). Returns the frames.
func _hold_wrists(S: Array, gest: Dictionary, calm: PackedFloat64Array, out := {}) -> Array:
	var n := calm.size(); var nj := sk.names.size(); _again = {}
	var there := func(f: int) -> Sk.State:
		if S.size(): return S[f]
		if not _again.has(f):
			var l: Array[Quaternion] = []
			for j in nj: var o := (f * nj + j) * 4; l.append(Quaternion(out.quats[o], out.quats[o + 1], out.quats[o + 2], out.quats[o + 3]).normalized())
			_again[f] = sk.fk(l, out.hips[f])
		return _again[f]
	var held := func(q: Array, t: float) -> float: return _soft((t - q[0]) / q[1]) * (1.0 - _soft((t - q[2]) / q[3]))
	for k: String in ["l", "r"]:
		for q: Array in gest[k].takes:
			var us := {}; var room := 0.0; var own := 0 if k == "l" else 1; var kind: String = q[5]; var side := "Left" if k == "l" else "Right"; var o := "Right" if k == "l" else "Left"
			if kind == "cross":          # both arms at once, before and after Room: they lie on each other, not each where it would like to
				var low: Array = q[6]; var from := maxi(0, floori(low[0] * fps)); var to := mini(n, ceili((low[2] + low[3]) * fps) + 1); var key := [k, q[0]]
				if S.size():
					for again in 4:
						for f in range(from, to, 5):
							if held.call(q, f / fps) < 0.97: continue
							var st: Sk.State = S[f].copy(); _crosses(st, k, held.call(low, f / fps) * calm[f], held.call(q, f / fps) * calm[f], room, f / fps, f / fps > q[2]); var g: Array = Room.gaps(sk, st, s); room = minf(0.05, room + 1.1 * maxf(0.0, 0.001 - minf(g[0], g[1])))
					_rooms[key] = room
				for f in range(from, to): var u: float = held.call(low, f / fps) * calm[f]; if u > 0.0005: _crosses(there.call(f), k, u, held.call(q, f / fps) * calm[f], _rooms[key], f / fps, f / fps > q[2])
				continue
			for f in range(maxi(0, floori(q[0] * fps)), mini(n, ceili((q[2] + q[3] * HOME) * fps) + 1)):
				var t := f / fps; var u: float = held.call(q, t) * calm[f]
				if u < 0.0005 and t < q[2]: continue
				us[f] = u; there.call(f)
			var by: int = sk.index[o + ("ForeArm" if kind == "elbow" else "Hand")]          # what its place is told against
			if S.is_empty():          # Room gave the arms their places: the hand goes back to where it lay, and over the other one where the two have come together again
				var hand: int = sk.index[side + "Hand"]
				var back := func(f: int, high: float, st: Sk.State) -> Sk.State:
					var c := _chest(st); var lay: Vector3 = _lay[[k, f]]
					Life.reach(sk, st, sk.index[side + "Arm"], sk.index[side + "ForeArm"], hand, _in_reach(st, side, st.P[hand].lerp(st.P[by] + c * lay, us[f]) + (c * _rises(st, sk.index[o + "Hand"])) * (high / s), us[f]), st.R[hand]); return st
				var more := [0, 1].map(func(way: int) -> float: return _high(us, q, way, calm, 0.0, func(f: int, high: float) -> Sk.State: return back.call(f, high, (_again[f] as Sk.State).copy())))
				for f: int in us: back.call(f, calm[f] * (more[0] * _over(q, 0, f) + more[1] * _over(q, 1, f)), _again[f])
				continue
			for again in 3:          # how far both hands have to be from the belly: one amount for the whole hold, so that it comes and goes with it
				for f: int in us:
					if f % 3 != 0 or us[f] < 0.5: continue
					var st: Sk.State = S[f].copy(); _takes(st, k, _far(q[4], f / fps), us[f], room, 0.0, kind); room = minf(0.075, room + 1.3 * maxf(0.0, 0.005 - float(Room.gaps(sk, st, s)[own])))
			var takes := func(f: int, high: float, st: Sk.State) -> Sk.State: _takes(st, k, _far(q[4], f / fps), us[f], room, high, kind); return st
			var over := [0, 1].map(func(way: int) -> float: return _high(us, q, way, calm, OVER[0], func(f: int, high: float) -> Sk.State: return takes.call(f, high, (S[f] as Sk.State).copy())))
			for f: int in us:
				takes.call(f, calm[f] * (over[0] * _over(q, 0, f) + over[1] * _over(q, 1, f)), S[f]); _lay[[k, f]] = _chest(S[f]).inverse() * (S[f].P[sk.index[side + "Hand"]] - S[f].P[by])
	return _again.keys()

## Crossed arms by CROSS: the arm of the other side lies before the body by `low`, hand k's by u on it, its palm on that forearm and the other hand under its own. Both have one small movement in common. room (m): so far they are before the belly.
func _crosses(st: Sk.State, k: String, low: float, u: float, room: float, t: float, leaves := false) -> void:
	var J: Dictionary = sk.index; var side := "Left" if k == "l" else "Right"; var o := "Right" if k == "l" else "Left"; var sg := -1.0 if k == "l" else 1.0; var flip := Vector3(sg, 1.0, 1.0); var c := _chest(st); var b: int = J.Spine2; var under: int = J[o + "Hand"]; var over: int = J[side + "Hand"]          # (CROSS has the left arm below)
	var live := Vector3(0.4 * _wander(44, t, 2.3), _wander(45, t, 1.9), 0.6 * _wander(46, t, 2.1)) * 0.007 + Vector3(0.0, 0.0, room / s); var at := st.P[b] + c * (((CROSS.waits as Vector3).lerp(CROSS.wrist, u) + live) * flip - sk.rest_world_pos[b])
	Life.reach(sk, st, J[o + "Arm"], J[o + "ForeArm"], under, st.P[under].lerp(at, low), st.R[under], (c * ((CROSS.low_elbow as Vector3) * flip)).normalized() * low); _palm(st, o, c * ((CROSS.way as Vector3) * flip), c * ((CROSS.palm as Vector3) * flip), low)
	if u < 0.0005: return
	var e := st.P[J[o + "ForeArm"]]; var ax := (st.P[under] - e).normalized(); var off := c * ((CROSS.off as Vector3) * flip); off = (off - ax * off.dot(ax)).normalized(); var d := c * ((CROSS.over as Vector3) * flip); d = (d - off * d.dot(off)).normalized()
	var to: Vector3 = e.lerp(st.P[under], CROSS.at) + off * float(CROSS.lies) - d * 0.0475
	Life.reach(sk, st, J[side + "Arm"], J[side + "ForeArm"], over, st.P[over].lerp(to, u) + c.z.normalized() * (float(CROSS.round) * (2.0 if leaves else 1.0) * 4.0 * u * (1.0 - u)), st.R[over], (c * ((CROSS.elbow as Vector3) * flip)).normalized() * u); _palm(st, side, d, -off, u)          # (round the other hand, before it)

## [1 where the person stands, 0 where they walk or step, soft between; the same for what takes its time: it comes over a second and more after the last step, and is gone before the next one. 0 for who sits]
func _still(S: Array[Sk.State], n: int) -> Array:
	var moving := PackedByteArray(); moving.resize(n)
	for f in range(1, n):
		for j: String in ["LeftFoot", "RightFoot", "Hips"]:
			var d: Vector3 = S[f].P[sk.index[j]] - S[f - 1].P[sk.index[j]]
			if Vector2(d.x, d.z).length() * s > (0.0075 if j == "Hips" else 0.004): moving[f] = 1
	var out := []; var since := []; var calm := PackedFloat64Array(); var last := -1e6; var next := 1e6
	for f in n:
		var any := false
		for g in range(maxi(0, f - 7), mini(n, f + 8)): if moving[g]: any = true
		out.append(0.0 if any else 1.0); if moving[f]: last = f
		since.append(f - last)
	calm.resize(n)
	for f in range(n - 1, -1, -1):
		if moving[f]: next = f
		var tall := 1.0
		for k: String in ["Left", "Right"]:
			var a := S[f].P[sk.index[k + "UpLeg"]]; var b := S[f].P[sk.index[k + "Leg"]]; var c := S[f].P[sk.index[k + "Foot"]]; tall = minf(tall, smoothstep(0.86, 0.94, a.distance_to(c) / (a.distance_to(b) + b.distance_to(c))))
		calm[f] = _soft((since[f] / fps - 0.1) / 1.2) * _soft(((next - f) / fps - 0.1) / 1.0) * tall
	return [Life._soft(out, 3.5), calm]

## Hand k in the frames in which the act has it on something that does not move with the body (a rail, a book, a door): {frame: [where it is, how it is turned, how firmly]}. There it stays, however the body stands.
func _put(S: Array[Sk.State], n: int, act: Variant, led: Array, k: String) -> Dictionary:
	var out := {}; var hand: int = sk.index[("Left" if k == "l" else "Right") + "Hand"]
	if act == null: return out
	for f in n:
		if led[f] < 0.001: continue
		var now: Dictionary = act.now(f); var fixed := 0.0; var all := 0.0
		for name: String in act.spec.anchors: var w: float = now.get("w_%s_%s" % [name, k], 0.0); all += w; if act.spec.anchors[name].kind != "body": fixed += w
		if fixed > 0.0: out[f] = [S[f].P[hand], S[f].R[hand], led[f] * fixed / all]
	return out

## A hand that holds on to something holds the body too: it does not go further from there than the arm is long.
func _held_back(st: Sk.State, side: String, at: Vector3, firm: float, feet: Array) -> void:
	var J: Dictionary = sk.index; var up: int = J[side + "Arm"]; var long := (st.P[up].distance_to(st.P[J[side + "ForeArm"]]) + st.P[J[side + "ForeArm"]].distance_to(st.P[J[side + "Hand"]])) * 0.997; var went := Vector3.ZERO
	for i in 4: var way := at - st.P[up] - went; var flat := Vector3(way.x, 0.0, way.z); if way.length() > long and flat.length() > 0.01: went += flat.normalized() * (way.length() - long) * way.length() / flat.length()
	went = went.limit_length(0.05) * firm
	if went.length() < 1e-5: return
	for j in st.P.size(): st.P[j] += went
	for q in 2: var l: String = ["Left", "Right"][q]; Life.reach(sk, st, J[l + "UpLeg"], J[l + "Leg"], J[l + "Foot"], feet[q * 2], feet[q * 2 + 1])

## How somebody stands: a stance, and when it has lasted long enough another one; every now and then the freed foot is set anew (ground: where it may be, feet: what becomes of them); and what goes by its own clock.
func _stands(own: Variant, other: Variant, long: float, avoid: Array, plan: Dictionary, met: Array, ground := [], feet := {}, put := {}) -> void:
	var rng := _rng("stands"); var side := 1.0 if rng.randf() < 0.5 else -1.0; var moments := _moments(own, other, long, avoid); var theirs := _moments(other, own, long, []) if own != null and other != null else []
	for t: float in met:          # the weight changes as somebody comes to stand there, if the other one is not at it just then
		if theirs.all(func(q: float) -> bool: return absf(q - t) >= 1.7) and avoid.all(func(q: float) -> bool: return absf(q - t) >= _apart_by(1.7)):
			moments = moments.filter(func(q: float) -> bool: return absf(q - t) > 4.0); moments.append(t)
			if t > 3.4 and moments.all(func(q: float) -> bool: return q >= t or q < t - 8.0) and avoid.all(func(q: float) -> bool: return absf(q - t + 4.2) >= _apart_by(1.7)): moments.append(t - 4.2)          # (and once before it: who comes was still walking then)
			moments.sort()
	var go := _rng("feet"); var home := {}          # home: second -> the foot that goes back to its place then, because a walk begins
	for g: Dictionary in ground:
		g.next = g.a + go.randf_range(2.0, 7.0) if g.before else go.randf_range(4.0, 13.0); g.last = g.b - 2.6
		if g.b - g.a < (9.0 if g.after else 3.0): g.next = INF; continue
		if not g.before:          # a stance of their own from the first picture on, about the place the act gave them
			var wide := (go.randf_range(STANCE.wide[0], STANCE.wide[1]) - float(g.wide)) * 0.5; var ahead := (go.randf_range(-1.0, 1.0) * float(STANCE.ahead) - float(g.long)) * 0.5
			for k: String in ["l", "r"]: var sg := 1.0 if k == "l" else -1.0; feet[k].append([-9.0, 0.01, sg * wide, sg * ahead, sg * go.randf_range(STANCE.toes[0], STANCE.toes[1])])
		if g.after:
			g.last = g.b - 5.0; var first := "l" if go.randf() < 0.5 else "r"; var one: float = g.b - 3.2; var two: float = g.b - 2.1; moments = moments.filter(func(q: float) -> bool: return q < one - 1.8 or q > g.b)
			home[one] = first; home[two] = "r" if first == "l" else "l"; moments.append_array([one, two]); moments.sort()
	for t: float in [-9.0] + moments:
		side = -side; var far := rng.randf_range(WEIGHT[0], WEIGHT[1]) * (0.35 if t > 3.0 and rng.randf() < 0.14 else 1.0); var over_ := rng.randf_range(1.05, 1.65); var free := ""
		if home.has(t):
			var back: String = home[t]; var at := _placed(feet[back], 1e6)
			if absf(at[0]) + absf(at[1]) + absf(at[2]) < 0.001: side = -side; continue
			free = back; side = 1.0 if free == "r" else -1.0; over_ = 0.85; far = 0.040; feet[free].append([t + 0.42, 0.52, 0.0, 0.0, 0.0])
		else:
			for g: Dictionary in ground:
				if t < maxf(g.a + 0.8, g.next) or t > g.last: continue
				var a := t + over_ * 0.52; var k := "r" if side > 0.0 else "l"
				if range(floori(t * fps), ceili((a + 0.75) * fps) + 1).any(func(f: int) -> bool: return put.values().any(func(p: Dictionary) -> bool: return p.has(f))): continue          # not while a hand holds on to something
				var to: Variant = _other_place(k, g, feet, go)
				if to == null: continue
				free = k; feet[k].append([a, go.randf_range(0.56, 0.74), to[0], to[1], to[2]]); far = maxf(far, 0.036); g.next = t + go.randf_range(9.5, 19.0)
		if t > -1.0: shifts.append(t)
		if free != "": steps.append([feet[free][-1][0], feet[free][-1][0] + feet[free][-1][1], free])
		plan.shift.append([t, over_, side * far * 1.13]); plan.shift.append([t + over_ * 0.78 + (0.45 if free != "" else 0.0), 1.1, side * far * (0.75 if free != "" else 1.0)])          # a little too far, and back
		plan.hips.append([t + 0.06, over_ * 1.15, side * rng.randf_range(0.4, 4.6)]); plan.ahead.append([t + rng.randf_range(0.0, 0.5), rng.randf_range(1.4, 2.1), rng.randf_range(-0.007, 0.010)])
		var turn := side * rng.randf_range(-1.4, 2.6); var lean := rng.randf_range(-0.9, 1.2); var tilt := side * rng.randf_range(-0.8, 0.5); var head := side * rng.randf_range(-1.5, 2.2)
		if own != null and (own.speaks(t) or own.speaks(t + 0.6)): continue          # who speaks has other things to do with the trunk
		plan.turn.append([t + 0.18, over_ * 1.25, turn]); plan.lean.append([t + 0.1, over_ * 1.2, lean]); plan.tilt.append([t + 0.12, over_ * 1.2, tilt]); plan.head_z.append([t + 0.3, over_, head])
	# the trunk and each arm go by clocks of their own, every two to five seconds, and not just when the weight does
	rng = _rng("clocks")
	for c: Array in [["own_turn", 2.6], ["own_lean", 1.5], ["own_tilt", 1.1], ["own_head", 1.6], ["own_shift", 0.0085], ["own_ahead", 0.0160], ["l", 1.0], ["r", 1.0]]:
		var t := rng.randf_range(-1.5, 0.5); var at := rng.randf_range(-1.0, 1.0); var arm: bool = c[0] in ["l", "r"]
		_clock(plan, c, -9.0, 1.0, at, arm, rng)
		while t < long:
			var step := rng.randf_range(0.7, 1.4); at += step if at < -0.4 or (at < 0.4 and rng.randf() < 0.5) else -step; at = clampf(at, -1.0, 1.0); var when := t
			for q: float in moments: if absf(q + 0.2 - when) < 0.5: when = q + 0.9
			_clock(plan, c, when, rng.randf_range(1.1, 1.9), at, arm, rng); t = maxf(t, when) + rng.randf_range(1.7, 4.0)

## One step of one clock: `at` from -1 to 1 of what it can go. An arm hangs further forward and more bent, or further back and straighter, never the one without the other.
func _clock(plan: Dictionary, c: Array, t: float, over_: float, at: float, arm: bool, rng: RandomNumberGenerator) -> void:
	if not arm: plan[c[0]].append([t, over_, at * c[1]]); return
	plan["arm_" + c[0]].append([t, over_, 1.5 + 3.0 * at + rng.randf_range(-0.6, 0.6)]); plan["bend_" + c[0]].append([t + 0.12, over_ * 1.05, clampf(7.0 + 3.8 * at + rng.randf_range(-1.6, 1.6), 0.5, 13.0)]); plan["out_" + c[0]].append([t + 0.05, over_, rng.randf_range(-0.5, 3.5)])

## Who comes up to this one: the seconds at which they stop within three metres. The body turns to them a little, hips less than chest, and sways back as they come near.
func _met(S: Array[Sk.State], n: int, others: Array, plan: Dictionary) -> Array:
	var out := []; var rng := _rng("meets"); var mine: int = sk.index.Hips
	for o: Dictionary in others:
		var h: PackedVector3Array = o.hips; var by: float = o.get("scale", s); var going := 0
		for f in range(6, mini(n, h.size())):
			if Vector2(h[f].x - h[f - 6].x, h[f].z - h[f - 6].z).length() * by * fps / 6.0 > 0.35: going += 1; continue
			if going < 18: going = 0; continue
			going = 0; var way := h[f] * by - S[f].P[mine] * s; way.y = 0.0
			if way.length() > 3.0 or way.length() < 0.2: continue
			var t := (f - 5) / fps; var c := _chest(S[f]); var deg := clampf(rad_to_deg(Vector3(c.z.x, 0.0, c.z.z).signed_angle_to(way, Vector3.UP)), -30.0, 30.0); out.append(t)
			if absf(deg) < 4.0: deg = 4.0 * (1.0 if rng.randf() < 0.5 else -1.0)
			plan.met_turn.append([t - 1.1, 1.5, deg * 0.45]); plan.met_hips.append([t - 0.8, 1.7, deg * 0.30]); plan.met_ahead.append([t - 0.7, 1.1, -0.010]); plan.met_ahead.append([t + 0.5, 1.8, 0.003])
	return out

## When the weight goes to the other leg (seconds), every five to fifteen. Two people who talk to each other are planned together from what both say, so that both get the same plan without knowing of each other,
## and it never falls on the same time; it likes to fall where a line begins or ends. avoid: seconds at which others do it.
func _moments(own: Variant, other: Variant, long: float, avoid: Array) -> Array:
	var out := []; var a: Array = own.spoken_lines() if own != null else []; var b: Array = other.spoken_lines() if other != null else []; var r := _rng("moments")
	if a.is_empty() or b.is_empty():
		var t := r.randf_range(-0.6, 1.2)          # (a film does not begin with everybody at rest)
		while t < long - 0.5:
			while avoid.any(func(q: float) -> bool: return absf(q - t) < _apart_by(1.75)): t += 0.3
			out.append(t); t += r.randf_range(5.0, 10.0)
		return out
	var mine: bool = a[0][0] < b[0][0] or (a[0][0] == b[0][0] and hash(str(a)) < hash(str(b))); var both := [b, a] if mine else [a, b]; r.seed = hash(str(both)); var t := r.randf_range(-0.6, 1.0); var who := r.randi() % 2; var last := [-9.0, -9.0]; var before := -9.0
	while t < long - 0.5:
		var at := t; var near := 0.7
		for l: Array in both[who]:
			for q: float in [l[0] - 0.55, l[1] + 0.35]: if absf(q - t) < near: near = absf(q - t); at = q
		at = maxf(at, maxf(before + 1.9, last[who] + 4.6)); before = at; last[who] = at
		if (who == 1) == mine:
			var then := at          # (a third one of the scene, or one who had to do it as somebody came)
			while avoid.any(func(q: float) -> bool: return absf(q - then) < _apart_by(1.75)): then += 0.3
			if out.is_empty() or then - out[-1] > 4.0: out.append(then)
		t = at + (r.randf_range(2.3, 5.6) if last[1 - who] > -5.0 else 1.9 + r.randf_range(0.0, 0.7)); var next := 1 - who if r.randf() < 0.7 or last[1 - who] < -5.0 else who          # (neither waits long for the first one)
		who = next if t - last[next] >= 4.6 or last[next] <= last[1 - next] else 1 - next
	return out

func _speaker(sp: Variant, plan: Dictionary, pulses: Dictionary, feel := []) -> void:
	var rng := _rng("speaks"); var sign_ := 1.0 if rng.randf() < 0.5 else -1.0; var lines: Array = sp.spoken_lines(); var list: Array = sp.phrases()
	for i in lines.size():
		var l: Array = lines[i]; var from: float = l[0]; var to: float = l[1]; var long := to - from
		# breath in and a gathering before the line, out while it goes on
		pulses.lean.append([from + 0.03, 0.36, minf(1.6, long * 0.7), -1.5]); pulses.up_l.append([from + 0.0, 0.34, minf(1.4, long * 0.6), 3.4]); pulses.up_r.append([from + 0.05, 0.34, minf(1.4, long * 0.6), 2.9])
		plan.ahead.append([from - 0.3, 1.2, rng.randf_range(0.002, 0.013)]); plan.hips.append([from - 0.25, 1.3, sign_ * rng.randf_range(-1.5, 2.5)])          # and towards the one who is told
		var best := -1.0; var at := -1.0
		for p: Dictionary in list:
			if p.from < from - 0.05 or p.from > to: continue
			var m := _mood(feel, p.beat); var much: float = (1.0 + 2.0 * (m.big - 1.0) if m.big > 1.0 else m.big) * lerpf(1.0, p.get("volume", 1.0), 0.6); var over_: float = 0.95 / m.quick          # (the trunk is behind it)
			sign_ = -sign_; var t: float = p.from - 0.32; var bow := 1.0
			for g: Dictionary in strokes: if absf(g.beat - p.beat) < 0.1 and not g.kind in BOTH: sign_ = -1.0 if g.side == "l" else 1.0; bow = -0.6          # the shoulder of the hand that speaks comes forward and does not sink
			plan.turn.append([t, over_, sign_ * rng.randf_range(1.2, 2.3) * much]); plan.lean.append([t, over_, rng.randf_range(0.6, 2.4) * (1.0 if rng.randf() < 0.72 else -0.6) * minf(much, 1.4)]); plan.tilt.append([t + 0.08, over_, bow * sign_ * rng.randf_range(0.5, 1.5)])
			plan.head_z.append([t + 0.14, 0.75, -sign_ * rng.randf_range(1.0, 3.2)]); plan.head_y.append([t + 0.1, 0.7, sign_ * rng.randf_range(0.0, 1.6)]); plan.head_x.append([t + 0.1, 0.75, rng.randf_range(-1.6, 1.6)])
			var v: float = p.strength; pulses.lean.append([p.beat + 0.03, 0.24, 0.55, 1.5 * v * minf(much, 1.8)]); var had: float = p.beat
			for q: Array in p.stresses:          # not on every syllable that is louder than the next, or the body pumps
				if q[1] < 0.72 or absf(q[0] - p.beat) < 0.45 or absf(q[0] - had) < 0.45: continue
				had = q[0]; pulses.lean.append([q[0] + 0.04, 0.20, 0.45, 0.6 * q[1]]); pulses.head_x.append([q[0], 0.15, 0.34, 1.2 * q[1]])
			if v > best: best = v; at = p.beat
		if at >= 0.0: pulses.up_l.append([at - 0.02, 0.22, 0.5, 2.2 * best]); pulses.up_r.append([at - 0.02, 0.22, 0.5, 1.8 * best])
		# let go of the stance after the last word, not all of it
		for k: String in ["turn", "lean", "tilt", "head_z", "head_y", "head_x"]:
			var last: float = plan[k][-1][2] if plan[k].size() else 0.0
			plan[k].append([to + 0.25, 1.4, last * rng.randf_range(0.2, 0.45)])

func _listener(sp: Variant, own: Variant, plan: Dictionary, pulses: Dictionary) -> void:
	var rng := _rng("listens"); var lines: Array = sp.spoken_lines(); var side := 1.0 if rng.randf() < 0.5 else -1.0
	var busy := func(t: float) -> bool: return own != null and (own.speaks(t) or own.speaks(t + 0.25))
	for i in lines.size():
		var l: Array = lines[i]; var from: float = l[0] + rng.randf_range(0.25, 0.65)
		if rng.randf() < 0.75: side = -side
		if not busy.call(from):          # the whole body turns to the words: hips, trunk, and a little nearer or back over the ankles
			plan.head_z.append([from, rng.randf_range(1.0, 1.5), side * rng.randf_range(2.5, 4.5)]); plan.head_y.append([from + 0.1, 1.1, side * rng.randf_range(0.3, 1.5)])
			var near := rng.randf_range(1.0, 2.2) * (1.0 if rng.randf() < 0.7 else -0.7); var when := from + rng.randf_range(0.0, 0.5)
			plan.lean.append([when, rng.randf_range(1.2, 1.7), near]); plan.ahead.append([when, rng.randf_range(1.4, 1.9), near * 0.0045]); plan.hips.append([from + 0.1, 1.6, rng.randf_range(-1.2, 1.2)])
			plan.turn.append([from + 0.2, 1.4, rng.randf_range(-2.0, 2.0)]); plan.tilt.append([from + 0.3, 1.4, side * rng.randf_range(0.3, 1.1)])
		for p: Dictionary in sp.phrases():
			if p.line < 0 or p.from < l[0] - 0.05 or p.from > l[1]: continue
			var t: float = p.to + rng.randf_range(0.22, 0.48); var v := rng.randf_range(3.2, 4.8); var pick := rng.randf(); var last: bool = p.to > l[1] - 0.4
			if busy.call(t) or pick > (0.9 if last else 0.55): continue
			pulses.head_x.append([t, 0.16, 0.30, v]); pulses.lean.append([t + 0.05, 0.2, 0.42, v * 0.22])
			if rng.randf() < 0.45: pulses.head_x.append([t + 0.46, 0.16, 0.34, v * 0.5])
		var after: float = l[1] + rng.randf_range(0.7, 1.2)
		if not busy.call(after): for k: String in ["head_z", "head_y", "lean", "turn", "tilt"]: var was: float = plan[k][-1][2] if plan[k].size() else 0.0; plan[k].append([after, 1.5, was * rng.randf_range(0.25, 0.5)])

## What is felt moves more than the face: [name, amount, second, held s] as given to expressions.gd.
func _felt(feel: Array, holds: Dictionary) -> void:
	var rng := _rng("feels")
	for x: Array in feel:
		if x.size() < 4: continue
		var a: float = x[1]; var from: float = x[2]; var to: float = x[2] + x[3]; var side := 1.0 if rng.randf() < 0.5 else -1.0
		var add := func(k: String, v: float, in_: float, out_: float, late := 0.0) -> void: holds[k].append([from + late, to + late, in_, out_, v * a])
		match str(x[0]):
			"surprise": add.call("lean", -2.6, 0.32, 0.9); add.call("up_l", 6.5, 0.28, 0.8); add.call("up_r", 6.5, 0.28, 0.8)
			"anger": add.call("lean", 2.8, 0.5, 1.0); add.call("up_l", 3.0, 0.5, 0.9); add.call("up_r", 3.0, 0.5, 0.9); add.call("head_x", 2.0, 0.5, 0.9)
			"sadness": add.call("lean", 2.6, 1.0, 1.3); add.call("up_l", -6.8, 0.9, 1.3); add.call("up_r", -6.8, 0.9, 1.3); add.call("head_x", 3.5, 1.0, 1.3, 0.1)
			"doubt": add.call("turn", side * 2.6, 0.6, 0.9); add.call("head_z", -side * 4.0, 0.5, 0.8, 0.08); add.call("up_l" if side > 0.0 else "up_r", 5.0, 0.4, 0.7)
			"smile": add.call("lean", -1.3, 0.7, 1.1); add.call("head_z", side * 1.6, 0.8, 1.1, 0.15)

## What is felt at second t, for the hands and the trunk behind them: {big, quick, often, stay: 1 = as somebody who feels nothing much, and each feeling 0 to 1}. It comes a little before the face is there and lasts on after it.
func _mood(feel: Array, t: float) -> Dictionary:
	var m := {"anger": 0.0, "sadness": 0.0, "smile": 0.0, "surprise": 0.0, "doubt": 0.0}
	for x: Array in feel:
		if x.size() < 4: continue
		var name: String = str(x[0]); var k: String = {"held_smile": "smile", "relief": "smile", "tiredness": "sadness", "contempt": "anger"}.get(name, name)
		if m.has(k): m[k] = maxf(m[k], float(x[1]) * (1.0 if k == name else 0.5) * _soft((t - x[2] + 0.7) / 0.6) * (1.0 - _soft((t - x[2] - x[3] - 0.3) / 1.4)))
	var joy: float = maxf(0.0, m.smile - 0.35)
	m.big = clampf(1.0 + 0.45 * m.anger - 0.48 * m.sadness + 0.35 * joy + 0.12 * m.surprise, 0.5, 1.5); m.quick = clampf(1.0 + 0.50 * m.anger - 0.32 * m.sadness + 0.20 * joy + 0.10 * m.surprise, 0.65, 1.55)
	m.often = clampf(1.0 + 0.6 * m.anger - 0.45 * m.sadness + 0.4 * joy, 0.3, 1.7); m.stay = clampf(1.0 - 0.6 * m.anger + 0.3 * m.sadness, 0.4, 1.3); return m

## Is what is said from line a to line b still one talk: a short pause between them, and nobody else has the word there?
func _one_talk(lines: Array, theirs: Array, a: int, b: int) -> bool:
	if a == b or a < 0 or b < 0: return a == b
	return lines[b][0] - lines[a][1] < PAUSE and not theirs.any(func(l: Array) -> bool: return l[0] > lines[a][1] - 0.3 and l[0] < lines[b][0])

## The words that get a hand, in the order they are said: {beat, kind, side, hold, stresses, size, quick, line, must, row}. What the scene asks for (must); and of what is said, stretches of one to four phrases (row: which stretch): in one
## stretch one hand comes up once and says several words of unequal size, then the hands are down for a phrase or two. How often: as this person talks with the hands, more in anger, less in sadness. Who only throws in a word or two
## mostly leaves the hands where they are. A hand stays up for a moment, and sometimes long: mostly where the speaker pauses.
func _words(own: Variant, o: Dictionary, rng: RandomNumberGenerator) -> Array:
	var wanted := []; var list: Array = own.phrases() if own != null else []; var feel: Array = o.get("feel", []); var hands: float = o.get("hands", 1.0); var theirs: Array = o.other.spoken_lines() if o.get("other") != null else []
	for x: Dictionary in o.get("must", []):
		var t: float = x.at; var near := 0.6
		for p: Dictionary in list: if absf(p.beat - x.at) < near: near = absf(p.beat - x.at); t = p.beat
		var m := _mood(feel, t); wanted.append({"beat": t, "kind": x.kind, "side": x.get("side", prefer), "hold": x.get("hold", 0.4), "stresses": [], "size": 1.0 if x.kind in BOTH or x.kind == "offer" else m.big, "quick": 1.0, "must": true, "line": -1, "row": -1 - wanted.size()})
	var taken := func(p: Dictionary) -> bool: return p.syllables < 3 or wanted.any(func(w: Dictionary) -> bool: return w.must and p.beat > w.beat - 1.6 and p.beat < w.beat + w.hold + 0.9)
	var last := ["", ""]; var rest := 0; var i := 0; var row := 0; var little := rng.randf() < 0.5          # whether the next stretch is only a hand that is lifted for a word, or a long one: mostly by turns
	while i < list.size():
		var p: Dictionary = list[i]; i += 1; var m := _mood(feel, p.beat); var many := rng.randf(); var goes := rng.randf(); var which := rng.randf(); var pause := rng.randf()
		if taken.call(p): continue
		if rest > 0: rest -= 1; continue
		var l: Array = own.lines[p.line]; var short: bool = l[1] - l[0] < 1.7 and not own.lines.any(func(q: Array) -> bool: return q != l and q[0] < l[1] + 1.5 and q[1] > l[0] - 1.5)
		if goes > clampf(1.32 * liveliness * hands * m.often, 0.0, 0.97) * (0.5 if short else 1.0): continue
		var most := (1 if many < 0.92 else 2) if little else 2 if many < 0.30 else 3 if many < 0.75 else 4; most = 1 if m.often < 0.7 else most + 1 if m.often > 1.3 else most; var these := [p]
		while these.size() < most and i < list.size() and not taken.call(list[i]) and list[i].beat - p.beat < STRETCH and _one_talk(own.lines, theirs, these[-1].line, list[i].line): these.append(list[i]); i += 1
		row += 1; rest = (0 if m.often > 1.3 and pause < 0.35 else 1) + (1 if pause > 0.68 else 0); var main := rng.randi() % these.size(); var side := prefer if which < 0.82 else ("l" if prefer == "r" else "r"); var small := rng.randf() < (0.85 if little else 0.15); little = rng.randf() < (0.12 if little else 0.90)
		for j in these.size():
			var q: Dictionary = these[j]; m = _mood(feel, q.beat); var volume: float = q.get("volume", 1.0); var luck := rng.randf(); var hold := rng.randf(); var how_long := rng.randf(); var pick := rng.randf()
			var size_ := (lerpf(0.42, 0.66, luck) if small else lerpf(0.86, 1.20, luck)) if these.size() == 1 else lerpf(1.0, 1.24, luck) if j == main else lerpf(0.52, 0.86, luck)          # one of a stretch counts most; who says a single one often only lifts the hand
			size_ = clampf(size_ * m.big * lerpf(0.94, 1.08, clampf((q.strength - 0.8) / 0.4, 0.0, 1.0)) * lerpf(1.0, volume, 0.5), 0.40, 1.6); var quick: float = clampf(m.quick * lerpf(1.0, volume, 0.2) * (1.10 if size_ < 0.72 else 1.0), 0.6, 1.6)
			var all := 0.0; var chance := {}
			for k: String in CHOICE:
				var c: float = CHOICE[k]
				for f: String in MOODS: c *= maxf(0.0, 1.0 + MOODS[f].get(k, 0.0) * float(m[f]))
				if k == last[0]: c = 0.0
				elif k == last[1]: c *= 0.35
				if k == "self" and these.size() > 1: c = 0.0          # (from the own chest it is too far to the next word)
				if size_ < 0.72 and these.size() == 1: c *= 0.2 if k in BOTH else 2.0 if k in ["low", "beat"] else 0.6
				chance[k] = c; all += c
			if j > 0: chance["again"] = all * 0.35; all *= 1.35          # (from where it is)
			pick *= all; var kind := "beat"
			for k: String in chance:
				if chance[k] <= 0.0: continue
				kind = k; pick -= chance[k]
				if pick <= 0.0: break
			last = [kind, last[0]]; var after: float = (list[i] if j == these.size() - 1 else these[j + 1]).from - q.to if j < these.size() - 1 or i < list.size() else INF          # how long nothing is said after it
			var stay: float = (lerpf(0.55, 1.50, hold) if how_long < ((0.75 if j == these.size() - 1 else 0.55) if after > 0.35 else 0.35 if j == these.size() - 1 else 0.10) and size_ > 0.72 else lerpf(0.08, 0.55, hold * hold)) * m.stay
			if j == these.size() - 1 and j > 0: stay = clampf(lerpf(2.7, 3.5, hold) * m.stay - (q.beat - p.beat) - (0.0 if after > 0.35 else 0.4), 0.10, 1.6)          # (a long stretch is long: the hand stays on its last word, longest where a pause follows)
			if kind == "shrug": stay = minf(0.45, stay)
			if size_ < 0.72 and these.size() == 1: stay = minf(0.25, stay)
			if j < these.size() - 1: stay = clampf(stay, 0.08, maxf(0.08, these[j + 1].beat - q.beat - 0.85 / quick))          # the next word needs its hand
			wanted.append({"beat": q.beat, "kind": kind, "side": side, "hold": stay, "size": size_, "quick": quick, "pace": m.quick, "line": q.line, "must": false, "stresses": q.stresses if size_ > 0.72 else [], "flick": small and these.size() == 1 and m.quick > 0.9, "row": row, "until": these[j + 1].beat - 0.95 / quick if j < these.size() - 1 else INF})
	wanted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.beat < b.beat)
	for j in wanted.size() - 1: if wanted[j + 1].must and not wanted[j].must: wanted[j].hold = clampf(wanted[j].hold, 0.10, maxf(0.10, wanted[j + 1].beat - wanted[j].beat - 0.95))
	return wanted

## Which hand says what, and when. gest[hand]: pushes in the order they begin, each [second, how long, where to], adding up while they overlap: "pose" (the directions of the table), "w" (0 = hangs, 1 = in the pose),
## "curl" (of each finger, 1 = as it hangs), and "beat" (small ones besides). A hand stays up from word to word within one stretch (row) only and never longer than UP; then it goes home. One hand leads the whole stretch.
func _hands(S: Array[Sk.State], n: int, still: PackedFloat64Array, led: Dictionary, own: Variant, o: Dictionary, gest: Dictionary, plan: Dictionary, pulses: Dictionary, holds: Dictionary) -> void:
	var rng := _rng("hands"); var lines: Array = own.lines if own != null else []; var theirs: Array = o.other.spoken_lines() if o.get("other") != null else []; var feel: Array = o.get("feel", [])
	var ends := {}          # of each hand: when it is done with its word and when it is home, since when it is up, how many words it has said, in which line, and how much was planned before it was sent home
	for k: String in ["l", "r"]: ends[k] = {"done": -INF, "home": -INF, "up": -INF, "row": 0, "mark": {}}
	var leads := {}          # which hand has the stretch
	for w: Dictionary in _words(own, o, rng):
		var both: bool = w.kind in BOTH; var stop := INF; var more := []; var kind: String = "open" if w.kind == "both" else str(w.kind); var wide := not kind in ["beat", "again"]; var quick: float = w.quick
		if w.line >= 0: stop = float(lines[w.line][1]) + 1.0          # (a pause of one's own is a place to hold it)
		for l: Array in theirs: if l[0] > w.beat and not w.must: stop = minf(stop, minf(l[0] - 0.05, float(lines[w.line][1]) + 0.1) if w.line >= 0 and l[0] < lines[w.line][1] + 1.6 else l[0])
		var last: float = minf(w.beat + w.hold, maxf(stop, w.beat + 0.12))          # when the line is over, so is what the hand has to say
		for q: Array in w.stresses:          # small ones on other strong syllables, none like the one before; a shrug is over when it is said
			if w.kind == "shrug" or q[0] < (more[-1][0] if more.size() else w.beat + 0.08) + 0.52 or q[0] > minf(minf(w.beat + 1.7, w.until), stop) - 0.1 or q[1] < 0.6 or rng.randf() > 0.7: continue
			more.append([q[0], rng.randf_range(0.08, 0.34) * (1.0 if more.size() % 2 == 0 else 0.6)])
		if more.size(): last = maxf(last, more[-1][0] + 0.20)
		var slow := rng.randf() * (0.30 if w.get("flick", false) else 1.0); var little := lerpf(0.62 if w.kind in ["beat", "low", "again"] else 0.84, 1.0, clampf((w.size - 0.4) / 0.5, 0.0, 1.0)); var rise := lerpf(LIFT[0], LIFT[1], slow) * _tempo * little / quick; var long := (lerpf(STROKE[0], STROKE[1], 0.7 * slow + 0.3 * rng.randf()) * (1.0 if wide else 0.85) + 0.03) / quick; var lap := minf(rise * rng.randf_range(LAP[0], LAP[1]), long + 0.11); var wind := rng.randf_range(0.34, 0.52) + 0.10 * slow + 0.30 * clampf((0.80 - w.size) / 0.3, 0.0, 1.0)          # (a small one is hardly gathered)
		var away: float = rng.randf_range(BACK[0], lerpf(BACK[0], BACK[1], 0.35) if w.get("flick", false) else BACK[1]) * (1.2 if w.kind == "offer" else 1.18 if w.kind in ["self", "point", "raise"] else 1.0) * little / quick; var up_at: float = w.beat + 0.02 - 0.86 * long + lap; var easy: float = EASY * clampf(w.get("pace", 1.0), 0.75, 1.5); var can := {"l": rise, "r": rise}
		if w.line >= 0 and theirs.any(func(l: Array) -> bool: return l[0] > w.beat and l[0] < last + 1.0): away = minf(away, 1.35 / quick)          # somebody else has the word
		rise = minf(rise, up_at - 0.05)
		var stays := func(k: String) -> bool:
			var e: Dictionary = ends[k]; if w.beat - e.done >= NEXT: return false
			if w.must: return e.home > up_at - 0.6
			return e.row == w.row and last - e.up < UP
		var able := func(k: String) -> bool:
			var e: Dictionary = ends[k]
			if stays.call(k): return w.beat - e.done >= 0.60 / quick and _free(S, n, still, led[k], k, maxf(0.0, w.beat - 0.6), last + away, last)
			can[k] = minf(rise, up_at - maxf(0.05, e.home - 0.10)); return can[k] > 0.62 / quick and _free(S, n, still, led[k], k, maxf(0.0, up_at - can[k] - 0.05), last + away, last)
		var side: String = leads.get(w.row, w.side)
		if both and not (able.call("l") and able.call("r")): both = false
		if not able.call(side):
			if leads.has(w.row): continue
			side = "l" if side == "r" else "r"
			if not able.call(side): continue
		leads[w.row] = side
		var how := _how(w.size, rng)
		for k: String in ([side, "l" if side == "r" else "r"] if both else [side]):
			var second := both and k != side; var e: Dictionary = ends[k]; var goes_on: bool = stays.call(k); var way := how
			if second: way = _how(w.size * rng.randf_range(0.70, 0.95), rng); way.high = lerpf(how.high, way.high, 0.45); way.out = lerpf(how.out, way.out, 0.6); way.near = lerpf(how.near, way.near, 0.35)
			var g: Dictionary = gest[k]; var lag := rng.randf_range(0.05, 0.13) if second else 0.0; var sg := 1.0 if k == "l" else -1.0
			var hit := _pose(kind, "stroke", k, way, rng); var rest := [HANG * Vector3(sg, 1.0, 1.0), Vector3(0.05 * sg, -0.97, 0.2).normalized(), Vector3(0.05 * sg, -0.97, 0.2).normalized(), Vector3(-sg, 0.0, 0.0)]; var was: Array = g.pose[e.mark.pose - 1][2] if goes_on else rest
			var first := _between(_pose(kind, "ready", k, way, rng), hit, wind * (0.8 if wide else 0.35)); first[0] = _further(first[0], hit[0], rng.randf_range(0.35, 0.6))          # on its way out already while it comes up, the upper arm most of all
			var ready := _bowed(was, first, hit, 0.80 if wide else 0.15)
			var b: float = w.beat + lag; var stroke := clampf(_time(ready, hit, easy), long, 0.72); var start := b + 0.01 - 0.84 * stroke; var from := 0.0; var up := start + (minf(rise * 0.48, stroke) if wide else minf(lap, stroke * 0.6))
			if goes_on:          # it waits before the belly, or goes from the one word to the next
				for q: String in e.mark: g[q].resize(e.mark[q])
				from = e.done + 0.02; var gap := up - from; var low := _pose("wait", "stroke", k, {}, rng); var again := maxf(minf(rise, 0.95 / quick), _time(low, ready, easy))
				if gap > again + 0.75:
					g.pose.append([from, clampf(gap - again + 0.25, 0.75, 1.4), low]); g.curl.append([from + 0.1, 0.8, _curl("wait", 0.45, rng)]); from = up - again; was = low; ready = _bowed(was, first, hit, 0.80 if wide else 0.15)
				elif gap > again + 0.15: var p: Array = was.duplicate(); p[1] = (p[1] + Vector3(-0.10 * sg, -0.16, 0.0)).normalized(); p[2] = (p[2] + Vector3(-0.10 * sg, -0.19, 0.0)).normalized(); g.pose.append([from, gap - again + 0.45, p]); from = up - again          # too short to go down in between
				ready = _within(was, ready, (up - from) / _time(was, ready, easy)); g.pose.append([from, up - from, ready])
				for q: Dictionary in strokes: if q.side == k and q.leaves > e.done - 0.02: q.home = from
				for q: Array in idles: if q[3] == k and q[1] > e.done: q[1] = from
			else:
				var quickest := _time(rest, ready, easy); from = up - minf(maxf(quickest, minf(can[k], minf(stroke * 3.1, quickest * 2.5))), up - maxf(0.05, e.home - 0.10)); ready = _within(rest, ready, (up - from) / _time(rest, ready, easy)); g.pose.append([from - 0.02, 0.02, ready]); g.w.append([from, up - from, 1.0])
			hit = _within(ready, hit, stroke / _time(ready, hit, easy))          # what there is no time for is not done
			var over := hit.duplicate(); over[1] = _further(ready[1], hit[1], 1.06 if wide else 1.09); over[2] = _further(ready[2], hit[2], 1.08 if wide else 1.14)
			g.curl.append([from + 0.1, up - from, _curl("ready", 0.3 * OPENS[kind], rng)]); g.curl.append([start + 0.05, stroke + 0.06, _curl(kind, OPENS[kind], rng)])
			g.pose.append([start, stroke, over])
			for q: Array in more: g.beat.append([q[0] + lag, q[1] * (0.6 if second else 1.0), ready, hit])
			# what is held up sinks and wanders from the moment it is there
			var held := maxf(last, b + 0.15) + (rng.randf_range(-0.05, 0.2) if second else 0.0); var t := b - 0.12; var sink := 0.0; var aside := 0.0
			while true:
				var p := hit.duplicate(); sink += rng.randf_range(0.055, 0.090); aside = rng.randf_range(-0.12, 0.04) * sg; p[0] = (hit[0] + Vector3(0.0, 0.0, -0.75 * sink)).normalized()
				p[1] = (hit[1] + Vector3(aside, -sink, 0.0)).normalized(); p[2] = (hit[2] + Vector3(aside * 1.3, -sink * rng.randf_range(0.6, 1.8), 0.0)).normalized(); p[3] = (hit[3] + Vector3(-0.9 * sink * sg, 0.0, 0.0)).normalized()
				g.pose.append([t, 0.85, p]); t += rng.randf_range(0.36, 0.52)
				if t > held - 0.3: break
			var mark := {"pose": g.pose.size(), "w": g.w.size(), "curl": g.curl.size()}
			var back := maxf(away * rng.randf_range(0.95, 1.10), _time(rest, hit, (0.78 if w.get("flick", false) else 0.60) * maxf(1.0, easy / EASY))); g.pose.append([held, back * 0.92, _pose("low", "stroke", k, {}, rng)]); g.w.append([held + 0.05, back, 0.0]); g.curl.append([held + 0.1, back * 0.8, [1.0, 1.0, 1.0, 1.0, 1.0]])
			ends[k] = {"done": held, "home": held + 0.05 + back, "up": e.up if goes_on else from, "row": w.row, "mark": mark}
			holds["up_" + k].append([b - 0.75, held, 0.8, 1.2, 2.2 * w.size]); idles.append([from, held + 0.05 + back, "says", k])
			if not second:
				strokes.append({"t": b + 0.01, "side": k, "kind": w.kind, "beat": w.beat, "from": from, "leaves": held, "home": held + 0.05 + back, "size": w.size, "row": w.row}); var hot: float = _mood(feel, w.beat).anger
				if not both and hot > 0.05: holds.turn.append([b - 0.7 / quick, held, 0.85 / quick, 1.3, -sg * rng.randf_range(1.8, 4.0) * w.size * hot])          # (the shoulder goes with every hand, see _follows; anger throws it)
				if w.size > 1.05 and pulses.has("lean"): pulses.lean.append([b + 0.02, 0.26, 0.6, 3.0 * (w.size - 1.0) * (1.0 + hot)])          # and the trunk with a big one
		if w.kind == "shrug":          # it is the shoulders that shrug: up a little before the hands are there, slowly down; the neck sinks between them and the head goes to one side
			var top := rng.randf_range(SHRUG[0], SHRUG[1]); var down := rng.randf_range(0.7, 0.95); var to_side := 1.0 if rng.randf() < 0.5 else -1.0; var one := rng.randf_range(-1.0, 1.0)
			holds.up_l.append([w.beat - 0.48, w.beat + 0.20, 0.42, down, top + one]); holds.up_r.append([w.beat - 0.45, w.beat + 0.22, 0.42, down, top - one]); holds.head_z.append([w.beat - 0.40, w.beat + 0.25, 0.45, down, to_side * rng.randf_range(2.5, 5.0)]); holds.head_x.append([w.beat - 0.42, w.beat + 0.1, 0.42, 0.7, -2.0])

## A time about `middle` seconds with a long tail: mostly near it, now and then twice or three times as long.
static func _about(middle: float, rng: RandomNumberGenerator, wide := 0.55) -> float: return middle * exp(wide * clampf(rng.randfn(), -2.0, 2.4))

## What ends a hold: [second, how likely]: an own line, a small step, somebody who begins to speak after a silence.
func _ends(own: Variant, other: Variant) -> Array:
	var out := []; var rng := _rng("ends"); var was := -9.0
	if own != null: for l: Array in own.spoken_lines(): out.append([l[0] + rng.randf_range(-0.5, 0.4), 0.7])
	if other != null:
		for l: Array in other.spoken_lines():
			if l[0] - was > 3.5: out.append([l[0] + rng.randf_range(0.5, 1.3), 0.35])
			was = maxf(was, l[1])
	for q: Array in steps: out.append([q[0] + rng.randf_range(-0.6, 0.4), 0.4])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0]); return out

## From second a on: until when hand k has nothing else to do (it hangs, the person stands, no gesture comes).
func _free_until(S: Array[Sk.State], n: int, calm: PackedFloat64Array, led: Array, k: String, busy: Array, a: float) -> float:
	var to := INF
	for q: Array in busy: if q[1] > a: to = minf(to, q[0] - BREAK)
	var f := maxi(0, floori(a * fps))
	while f < n and f < to * fps and _hangs(S[f], k) and calm[f] >= 0.9 and led[f] <= 0.05: f += 1
	return to if f >= n else minf(to, f / fps)

## What free hands do (IDLES): mostly nothing. How long they hang and how long a hold lasts is this person's (restless, HANGS, LASTS), with a long tail; a hold goes on until something ends it (_ends) or it has been long enough. A film often
## begins with somebody who stands in a hold already. Not what this person did the last two times, not what somebody beside them does within APART seconds; it neither begins nor ends together with something of those near (o.idle_by, o.avoid).
func _idles(S: Array[Sk.State], n: int, calm: PackedFloat64Array, led: Dictionary, own: Variant, other: Variant, o: Dictionary, gest: Dictionary, plan: Dictionary) -> void:
	var rng := _rng("idles"); var long := n / fps; var busy := {"l": [], "r": []}; var had := ["", ""]; var avoid: Array = o.get("avoid", []); var by: Array = o.get("idle_by", []); var likes := {}; var ends := _ends(own, other)
	for k: String in IDLES: likes[k] = IDLES[k][0] * rng.randf_range(0.45, 1.6) * (lerpf(1.2, 0.8, restless) if k in HOLDS else lerpf(0.25, 1.7, restless))
	for q: Array in idles: busy[q[3]].append([q[0], q[1]])
	var clear := func(t: float) -> bool: return t < 0.0 or by.all(func(q: Array) -> bool: return absf(q[0] - t) >= _apart_by(1.2) and absf(q[1] - 1.0 - t) >= _apart_by(0.7))
	var gap: float = HANGS[0] * pow(HANGS[1] / HANGS[0], restless); var last: float = LASTS[0] * pow(LASTS[1] / LASTS[0], restless); var t := _about(gap, rng) * rng.randf()          # (a film begins somewhere in it)
	if rng.randf() < 0.50: t = -rng.randf_range(2.6, 9.0)
	for tries in 200:
		if t > long - 1.0: break
		var first := "l" if rng.randf() < 0.5 else "r"; var second := "r" if first == "l" else "l"; var order := []; var luck := _about(1.0, rng, 0.5); var small := rng.randf(); var a := t; var until := -INF
		for k: String in IDLES: if not k in had and (t >= 0.0 or k in HOLDS): order.append([pow(rng.randf(), 1.0 / likes[k]), k])
		order.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
		while avoid.any(func(q: float) -> bool: return a > 0.0 and absf(q - a) < _apart_by(0.9)) or not clear.call(a): a += 0.3
		var to := {}
		for k: String in ["l", "r"]: to[k] = -INF if busy[k].any(func(q: Array) -> bool: return a < q[1] + 0.3 and a > q[0] - BREAK) else _free_until(S, n, calm, led[k], k, busy[k], a)
		for x: Array in order:
			var k: String = x[1]; var len: Array = IDLES[k]; var hand := first if to[first] >= to[second] or len[3] else second; var most: float = minf(to.l, to.r) if len[3] else to[hand]; var d: float = clampf(last * luck, len[1], 80.0) if k in HOLDS else lerpf(len[1], len[2], small)
			if k in HOLDS:
				for q: Array in ends: if q[0] > maxf(a, 0.0) + len[1] and q[0] < a + d * 1.5 and rng.randf() < q[1]: d = q[0] - a; break
			var b: float = minf(a + d, most)
			while b < most and not clear.call(b - 1.0): b += 0.4
			b = minf(b, most)
			if b < a + len[1] or b < 1.5: continue
			if own != null and ((len[3] and (own.speaks(a) or own.speaks(a + 0.8))) or (k in ["back", "collar"] and own.lines.any(func(q: Array) -> bool: return q[1] > a - 0.4 and q[0] < b))): continue          # (a hold lasts on while one speaks oneself; but who speaks keeps no hand hidden)
			if by.any(func(q: Array) -> bool: return q[2] == k and (a < q[1] + _apart_by(APART) and b > q[0] - _apart_by(APART) if q.size() < 5 or q[4] else absf(q[0] - a) < 2.5)): continue
			_pace = clampf(1.0 / float(_mood(o.get("feel", []), a + 0.5).quick), 0.85, 1.35); _does(k, hand, a, b - a, gest, plan, rng); busy[hand].append([a, b])
			if len[3]: busy[second if hand == first else first].append([a, b]); _settles(a, b, plan, _rng("settles%d" % idles.size()))
			idles.append([a, b, k, second if len[3] else hand]); had = [k, had[0]]; until = b; break
		t = until + maxf(1.6, _about(gap, rng)) if until > -INF else maxf(0.0, t) + rng.randf_range(0.8, 2.5) if t >= 0.0 else _about(gap, rng) * rng.randf()
	for k: String in ["l", "r"]: for q: String in ["pose", "w", "curl"]: gest[k][q].sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])

## Who stands long with both hands together does not stay as they are: every few seconds the trunk settles anew, a little to the other side and back or forward.
func _settles(a: float, b: float, plan: Dictionary, rng: RandomNumberGenerator) -> void:
	var t := a + rng.randf_range(1.8, 2.5); var sg := 1.0 if rng.randf() < 0.5 else -1.0; var fore := 1.0 if rng.randf() < 0.5 else -1.0; var any := false
	while t < b - 2.2: plan.rest_turn.append([t, 1.6, sg * rng.randf_range(2.8, 5.0)]); plan.rest_lean.append([t + rng.randf_range(-0.1, 0.2), 1.7, fore * rng.randf_range(1.4, 2.7)]); sg = -sg; fore = -fore if rng.randf() < 0.75 else fore; any = true; t += rng.randf_range(2.0, 3.6)
	if any: plan.rest_turn.append([b - 1.5, 1.9, 0.0]); plan.rest_lean.append([b - 1.4, 1.9, 0.0])

## One of IDLES, from second a for d seconds; k: the hand that does it, or the one that is held.
func _does(what: String, k: String, a: float, d: float, gest: Dictionary, plan: Dictionary, rng: RandomNumberGenerator) -> void:
	var h := "r" if k == "l" else "l"; var g: Dictionary = gest[k]; var rest := [1.0, 1.0, 1.0, 1.0, 1.0]
	match what:
		"swings": _swings(k, a, d, gest, plan, rng)
		"takes": _wrist(k, a, d, gest, rng, "held", "takes", [rng.randf_range(0.0, 0.30)])
		"clasp":          # both hands low before the body
			_wrist(k, a, d, gest, rng, "low_held", "low_takes", [rng.randf_range(0.0, 0.08)]); g.puts.append({"from": a + 0.1, "up": 1.4, "off": a + d - 1.40, "back": 1.05, "at": "clasp"})
		"cuff":          # a pull at the sleeve, and another one
			var far := rng.randf_range(0.02, 0.10); var t := a + d * 0.46; _wrist(k, a, d, gest, rng, "held", "takes", [far, [t, 0.30, far + rng.randf_range(0.10, 0.16)], [t + 0.34, 0.34, far - 0.02], [t + 0.80, 0.30, far + rng.randf_range(0.08, 0.14)], [t + 1.14, 0.4, far]])
		"cross":          # the arm of hand k comes first and stays below, the other one lies down on it and leaves first
			var late := rng.randf_range(0.80, 1.05) * _pace; var up := rng.randf_range(1.45, 1.70) * _pace; var up2 := up * rng.randf_range(1.12, 1.22); var back := rng.randf_range(1.60, 1.90) * _pace; var back2 := back * rng.randf_range(1.14, 1.26); var off := a + d - back; var off2 := off - rng.randf_range(0.80, 1.05)
			_keeps("under", k, a, up, off, back, 0.35, gest, rng, false); _keeps("over", h, a + late, up2, off2, back2, 0.45, gest, rng, false)
			gest[h].takes.append([a + late, up2 * 1.10, off2 - 0.05, back2, [0.0], "cross", [a, up * 1.08, off - 0.05, back]]); plan.round.append([a + 0.2, up, 8.0]); plan.round.append([off2, back, 0.0])          # (the shoulders close with the arms)
		"elbow": _wrist(k, a, d, gest, rng, "elbow_held", "elbow_takes", [rng.randf_range(0.64, 0.74)], "elbow"); plan.round.append([a + 0.3, 1.4, 4.0]); plan.round.append([a + d - 1.7, 1.7, 0.0])
		"hip", "back", "collar":
			var far := (1.18 if what != "hip" else 1.0) * _pace; var up := minf(rng.randf_range(1.45, 1.90) * far, d * 0.42); var back := minf(rng.randf_range(1.50, 1.90) * far, d * 0.42); _keeps(what, k, a, up, a + d - back, back, {"hip": 0.5, "back": 0.35, "collar": 0.45}[what], gest, rng)
			g.puts.append({"from": a, "up": up * 1.08, "off": a + d - back - 0.05, "back": back, "at": what})
			var t := a + up + rng.randf_range(0.6, 2.5); var go: Array = plan["go_" + h]
			while t < a + d - 2.6: var long := rng.randf_range(1.3, 1.8); go.append([t, long, rng.randf_range(7.0, 16.0)]); t += long + rng.randf_range(0.0, 1.8); go.append([t, 1.5, 0.0]); t += rng.randf_range(2.6, 5.5)          # the other arm does not hang like a post the while
		"fingers":          # the forearm comes up a little and the thumb goes over the fingers
			var go: Array = plan["go_" + k]; go.append([a, minf(1.3, d * 0.4), rng.randf_range(17.0, 27.0)]); go.append([a + d - minf(1.2, d * 0.4), minf(1.2, d * 0.4), 0.0]); var t := a + 0.5; var on := true
			while t < a + d - 1.0:
				var f := rng.randf_range(1.15, 1.40) if on else rng.randf_range(0.80, 1.0); g.curl.append([t, 0.42, [f, f * rng.randf_range(0.95, 1.1), f * 1.05, f, 1.45 if on else 0.75]]); on = not on; t += rng.randf_range(0.34, 0.62)
			g.curl.append([a + d - 0.9, 0.8, rest])

## Hand k in one pose of the table from second a, there after `up` seconds, until `off`, home after `back` more; it is never quite still there.
func _keeps(pose: String, k: String, a: float, up: float, off: float, back: float, open: float, gest: Dictionary, rng: RandomNumberGenerator, moves := true) -> void:
	var g: Dictionary = gest[k]; var p := _pose(pose, "stroke", k, {}, rng, 0.5); var t := a + up * 0.85
	g.pose.append([a - 0.02, 0.02, p]); g.w.append([a, up, 1.0]); g.curl.append([a + 0.15, up, _curl("held", open, rng)])
	while moves and t < off - 0.5: g.pose.append([t, 1.6, [(p[0] + Vector3(rng.randf_range(-0.08, 0.08), 0.0, rng.randf_range(-0.14, 0.12))).normalized(), (p[1] + Vector3(rng.randf_range(-0.11, 0.11), rng.randf_range(-0.20, 0.13), 0.0)).normalized(), p[2], p[3]]]); t += rng.randf_range(0.9, 1.9)
	g.w.append([off, back, 0.0]); g.curl.append([off, back * 0.8, [1.0, 1.0, 1.0, 1.0, 1.0]])

## A forearm swings before the thigh and back, once or once more and less; the fingers close and open the while.
func _swings(k: String, a: float, d: float, gest: Dictionary, plan: Dictionary, rng: RandomNumberGenerator) -> void:
	var go: Array = plan["go_" + k]; var far := rng.randf_range(9.0, 19.0); var twice := rng.randf() < 0.4; var g: Dictionary = gest[k]
	go.append([a, d * 0.40, far])
	if twice: go.append([a + d * 0.36, d * 0.26, far * 0.45]); go.append([a + d * 0.55, d * 0.24, far * 0.8])
	go.append([a + d * (0.70 if twice else 0.45), d * (0.30 if twice else 0.52), 0.0])
	var shut := rng.randf_range(1.15, 1.45); var wide := rng.randf_range(0.55, 0.8)
	g.curl.append([a + d * 0.12, d * 0.3, [shut, shut, shut * 0.95, shut * 0.95, 1.1]]); g.curl.append([a + d * 0.38, d * 0.3, [wide * 0.9, wide, wide, wide * 1.05, 0.8]]); g.curl.append([a + d * 0.66, d * 0.34, [1.0, 1.0, 1.0, 1.0, 1.0]])

## One hand comes before the body, and when it is there the other takes its wrist (or its sleeve further up) and lets go again before it goes down. k: the one that is held; slide: [how far up the arm, then [second, over seconds, how far] when that changes].
func _wrist(k: String, a: float, d: float, gest: Dictionary, rng: RandomNumberGenerator, held := "held", takes := "takes", slide := [0.1], kind := "wrist") -> void:
	var h := "r" if k == "l" else "l"; var late := rng.randf_range(0.22, 0.34); var up := rng.randf_range(1.25, 1.50); var wide := 0.45 if kind == "elbow" else 0.0; var up2 := (2.43 + wide - late) / 1.07; var back := rng.randf_range(1.20, 1.36) + 0.5 * wide; var back2 := rng.randf_range(1.72, 1.86) + wide; var off := a + d - 1.65 - wide          # (it is a long way to the other elbow)
	_keeps(held, k, a, up, a + d - back, back, 0.35, gest, rng); _keeps(takes, h, a + late, up2, off, back2, 0.45, gest, rng); var t := a + late + up2 + rng.randf_range(1.5, 4.0)
	while slide.size() < 2 or (slide[-1] as Array).size() == 4:          # now and then the hand takes hold a little further up or down
		if t > off - 1.2: break
		slide.append([t, rng.randf_range(0.7, 1.2), clampf(slide[0] + rng.randf_range(-0.14, 0.16), 0.0, 0.34) if kind == "wrist" else slide[0] + rng.randf_range(-0.06, 0.05), 0]); t += rng.randf_range(2.5, 6.0)
	gest[h].takes.append([a + late, up2 * 1.07, off - 0.10, back2 + 0.10, slide, kind])

## The hands that lie on the own body (PUTS), in the states S.
func _put_hands(S: Array[Sk.State], gest: Dictionary, calm: PackedFloat64Array) -> void:
	var J: Dictionary = sk.index
	for k: String in ["l", "r"]:
		var side := "Left" if k == "l" else "Right"; var sg := 1.0 if k == "l" else -1.0; var flip := Vector3(sg, 1.0, 1.0); var hand: int = J[side + "Hand"]
		for q: Dictionary in gest[k].puts:
			for f in range(maxi(0, floori(q.from * fps)), mini(S.size(), ceili((q.off + q.back) * fps) + 1)):
				var t := f / fps; var u: float = _soft((t - q.from) / q.up) * (1.0 - _soft((t - q.off) / q.back)) * calm[f]
				if u < 0.0005: continue
				var st := S[f]; var c := _chest(st); var p: Array = PUTS.get(q.at, []); var live := Vector3(_wander(41, t, 1.9), _wander(42, t, 1.7), 0.3 * _wander(43, t, 2.1)) * 0.018
				var b: int = J[p[0]]; var by := (st.R[b] * sk.rest_world_rot[b].transposed()).orthonormalized(); var to := st.P[b] + by * (((p[1] as Vector3) + live) * flip - sk.rest_world_pos[b])
				Life.reach(sk, st, J[side + "Arm"], J[side + "ForeArm"], hand, st.P[hand].lerp(to, u) + c * Vector3(sg * 0.36 * u * (1.0 - u) if q.at == "back" else 0.0, 0.0, 0.0), st.R[hand], (by * ((p[4] as Vector3) * flip)).normalized() * (0.85 * u)); _palm(st, side, by * ((p[2] as Vector3) * flip), by * ((p[3] as Vector3) * flip), u)

## Hand k lies on the front of the other arm, `far` of the way from its wrist to its elbow, by u: palm to the body, the fingers round it. `room` (m): so far both come forward, where the belly leaves no way behind.
func _takes(st: Sk.State, k: String, far: float, u: float, room := 0.0, over := 0.0, kind := "wrist") -> void:
	var J: Dictionary = sk.index; var side := "Left" if k == "l" else "Right"; var o := "Right" if k == "l" else "Left"; var sg := 1.0 if k == "l" else -1.0; var c := _chest(st); var hand: int = J[side + "Hand"]
	var held: int = J[o + "Hand"]; Life.reach(sk, st, J[o + "Arm"], J[o + "ForeArm"], held, _in_reach(st, o, st.P[held] + (c * Vector3(0.0, 0.0, 1.0)).normalized() * (room * u / s), u), st.R[held], (c * Vector3(-0.50 * sg, -0.80, -0.15)).normalized() * (0.55 * u))          # (its elbow hangs)
	
	var at := st.P[held]; var ax := st.P[J[o + "ForeArm"]] - at; var front := c * Vector3(0.0, 0.35, 0.94); front = (front - ax * front.dot(ax) / ax.length_squared()).normalized(); var d := (c * (Vector3(-0.98 * sg, -0.02, -0.20) if kind == "elbow" else Vector3(-0.78 * sg, -0.58, 0.05))).normalized(); d = (d - front * d.dot(front) + front * 0.06).normalized()
	var to := at + ax * maxf(0.03, far) + front * (0.041 / s) - d * (0.072 / s)
	to = _in_reach(st, side, st.P[hand].lerp(to, u) + (c * _rises(st, held)) * (over / s) + c.z.normalized() * (0.05 * 4.0 * u * (1.0 - u) if kind == "elbow" else 0.0), u); var out := (c * (Vector3(0.40 * sg, -1.0, 0.20) if kind == "elbow" else Vector3(0.60 * sg, -0.76, -0.08 + 4.0 * room))).normalized(); var turned := st.R[hand]          # the elbow a little out, and forward where the belly needs the room
	Life.reach(sk, st, J[side + "Arm"], J[side + "ForeArm"], hand, to, turned, out * ((0.85 if kind == "elbow" else 0.60) * u))
	_palm(st, side, d, -front, u)

## Which way a hand goes over the other one, in the chest's frame: before it at the belly, and more from above where that one hangs low.
func _rises(st: Sk.State, held: int) -> Vector3: var low := 1.0 - smoothstep(0.02, 0.14, st.P[held].y - st.P[sk.index.Hips].y); return Vector3(0.0, lerpf(0.35, 0.70, low), lerpf(0.94, 0.71, low))

## A place that this arm reaches without being quite straight (by u): a straight arm has no elbow, and it would leap from one side to the other.
func _in_reach(st: Sk.State, side: String, to: Vector3, u: float) -> Vector3:
	var J: Dictionary = sk.index; var a := st.P[J[side + "Arm"]]; var e := st.P[J[side + "ForeArm"]]; var most := (a.distance_to(e) + e.distance_to(st.P[J[side + "Hand"]])) * 0.972; var v := to - a; var far := v.length(); var free := most * 0.96
	return to if far <= free else to.lerp(a + v / far * (free + (most - free) * (1.0 - exp(-(far - free) / (most - free)))), minf(1.0, u * 3.0))

## How far up the other arm a hand has it at second t.
func _far(slide: Array, t: float) -> float:
	var v: float = slide[0]
	for q: Array in slide.slice(1):
		if t <= q[0]: break
		v = lerpf(v, q[2], _soft((t - q[0]) / q[1]))
	return maxf(0.0, v) + 0.05 * _wander(40, t, 1.6)

## Where a hand is in a pose, against its shoulder (m); how long it takes from one pose to another at `easy` m/s at the most, and with an even turn of the hand; as much of that way as there is time for.
func _hand(p: Array) -> Vector3: var J: Dictionary = sk.index; return (p[0] * sk.rest_world_pos[J.LeftArm].distance_to(sk.rest_world_pos[J.LeftForeArm]) + p[1] * sk.rest_world_pos[J.LeftForeArm].distance_to(sk.rest_world_pos[J.LeftHand])) * s
func _time(a: Array, b: Array, easy: float) -> float: return maxf(0.05, maxf(_hand(a).distance_to(_hand(b)) * 1.9 / easy, sqrt(rad_to_deg(maxf((a[2] as Vector3).angle_to(b[2]), (a[3] as Vector3).angle_to(b[3]))) * 0.0042) * EASY / easy))
static func _within(a: Array, b: Array, share: float) -> Array: return b if share >= 1.0 else _between(a, b, share)

## The place from which a hand sets out for its word, so near to `ready` as may be, that its way there from `was` and on to `hit` is a bow: the cosine of the bend about `even`.
func _bowed(was: Array, ready: Array, hit: Array, even: float) -> Array:
	var best := ready; var most := -INF; var a := _hand(was); var c := _hand(hit)
	for high: float in [0.0, -9.0, 9.0, -18.0, 18.0, -27.0, 27.0, -36.0, -46.0]:
		for out: float in [0.0, -12.0, 12.0, -24.0, 24.0, -36.0, 36.0]:
			var f: Vector3 = ready[1]; var lift := Basis(Vector3.UP, deg_to_rad(out)) * Basis(Vector3(f.x, 0.0, f.z).cross(Vector3.UP).normalized(), deg_to_rad(high)); var p := [ready[0], lift * f, lift * (ready[2] as Vector3), lift * (ready[3] as Vector3)]; var fold := rad_to_deg((p[0] as Vector3).angle_to(p[1])); var b := _hand(p)
			if fold > 106.0 or fold < 15.0 or b.distance_to(c) < 0.09 or b.distance_to(a) < 0.09: continue
			var v := minf((b - a).normalized().dot((c - b).normalized()), even) - 0.004 * (absf(high) + absf(out)) - 5.0 * maxf(0.0, minf(a.y, c.y) + (0.04 if a.y > -0.48 * s else 0.0) - b.y)          # (and not down in between)
			if v > most: most = v; best = p
	return best

## How this one gesture is made, never twice the same: how far the upper arm swings out (1 = as in the table), how much higher (deg) and further out the forearm goes, how the palm rolls, how near it is made
## (0 = with a long arm, 1 = close, the elbow well bent and the hand higher). Big words go further and higher.
func _how(size_: float, rng: RandomNumberGenerator) -> Dictionary:
	return {"swing": clampf(rng.randf_range(0.78, 1.34) * (size_ if size_ > 1.0 else sqrt(size_)), 0.35, 1.75), "high": rng.randf_range(-27.0, 8.0) + (26.0 if size_ > 1.0 else 44.0) * (size_ - 1.0), "out": rng.randf_range(-13.0, 13.0), "roll": rng.randf_range(-26.0, 26.0), "near": maxf(0.0, rng.randf_range(-0.40, 1.0))}

## A pose of the table for one side, made as `how` says; loose: how much chance goes in besides.
func _pose(kind: String, phase: String, k: String, how: Dictionary, rng: RandomNumberGenerator, loose := 1.0) -> Array:
	var p: Array = POSES[kind][phase]; var sg := 1.0 if k == "l" else -1.0; var by := Vector3(rng.randf_range(-0.06, 0.06), rng.randf_range(-0.06, 0.06), 0.0) * loose; var turn := rng.randf_range(-0.14, 0.14) * loose
	var near: float = how.get("near", 0.0) * (0.35 if kind in ["low", "self", "raise", "shrug", "offer"] else 0.7 if kind in ["frame", "point"] else 1.0) * (0.50 if phase == "ready" else 1.0)          # (what is made close has the elbow further before the body)
	var u: Vector3 = _further(HANG, p[0], how.get("swing", 1.0) * (1.0 + 0.34 * near)); var f := ((p[1] as Vector3).normalized() + by).normalized(); var d := ((p[2] as Vector3).normalized() + by * 0.6).normalized(); var palm := (p[3] as Vector3).normalized() + Vector3(turn, 0.0, turn * 0.4)
	var high := deg_to_rad(how.get("high", 0.0) + 34.0 * near); var out := deg_to_rad(how.get("out", 0.0) - 9.0 * near); var lift := Basis(Vector3.UP, out) * Basis((Vector3(f.x, 0.0, f.z).cross(Vector3.UP)).normalized(), high)
	f = lift * f; d = lift * d; palm = (lift * palm).rotated(d, deg_to_rad(how.get("roll", 0.0)))
	for i in 9:          # an elbow neither folds further than one does with ease nor bends the wrong way
		var fold := rad_to_deg(u.angle_to(f))
		if fold > 106.0: f = f.slerp(u, 0.06)
		elif fold < 20.0 or f.y < u.y: f = f.rotated(Vector3.LEFT, 0.09)
		else: break
	return [u, f, d, palm].map(func(v: Vector3) -> Vector3: return Vector3(v.x * sg, v.y, v.z).normalized())

## The curl of the five fingers (thumb last) in a hand that opens by `open`: each hand and each time another. A hand that points has the first finger out and the others in.
func _curl(kind: String, open: float, rng: RandomNumberGenerator) -> Array:
	if kind == "point": var l := rng.randf_range(0.9, 1.15); return [0.22 * l, 1.15 * l, 1.35 * l, 1.4 * l, 1.1]
	var all := rng.randf_range(0.85, 1.12); return FINGERS.keys().map(func(k: String) -> float: return lerpf(1.0, FINGERS[k] * all * rng.randf_range(0.8, 1.2), open))

static func _between(a: Array, b: Array, u: float) -> Array: return [_further(a[0], b[0], u), _further(a[1], b[1], u), _further(a[2], b[2], u), _further(a[3], b[3], u)]

static func _further(a: Vector3, b: Vector3, by: float) -> Vector3:
	var c := a.cross(b); return a.normalized() if c.length() < 1e-5 else a.normalized().rotated(c.normalized(), a.angle_to(b) * by)

## May hand k be used from a to b (seconds)? The film may end while it goes home, not before (needs). It has to hang, the person has to stand, and the act must not lead it.
func _free(S: Array[Sk.State], n: int, still: PackedFloat64Array, led: Array, k: String, a: float, b: float, needs: float) -> bool:
	if a < 0.0 or needs * fps > n - 1: return false
	for f in range(floori(a * fps), mini(n, ceili(b * fps) + 1)):
		var st := S[f]
		if still[f] < 0.9 or led[f] > 0.05 or not _hangs(st, k): return false
	return true

func _hangs(st: Sk.State, k: String) -> bool:
	var side := "Left" if k == "l" else "Right"; var e := st.P[sk.index[side + "ForeArm"]]; return (e - st.P[sk.index[side + "Arm"]]).normalized().y < -0.82 and (st.P[sk.index[side + "Hand"]] - e).normalized().y < -0.55

## How far a hand is in its gesture at second t, 0 to 1; and its pose there.
func _weight_at(g: Dictionary, t: float) -> float: return clampf(_sum(g.w, t), 0.0, 1.0)
static func _sum(steps: Array, t: float) -> float:
	var v := 0.0; var was := 0.0
	for q: Array in steps:
		if t <= q[0]: break
		v += (q[2] - was) * _soft((t - q[0]) / q[1]); was = q[2]
	return v
## (What goes to the side is ROUND seconds ahead of what goes up and down: a hand that turns back goes round and not to and fro.)
func _pose_at(g: Dictionary, t: float) -> Array:
	var p: Array = (g.pose[0][2] as Array).duplicate(); var was: Array = p.duplicate()
	for q: Array in g.pose:
		if t + ROUND <= q[0]: break
		var u := _soft((t - q[0]) / q[1]); var x := _soft((t + ROUND - q[0]) / q[1])
		for j in 4: var d: Vector3 = q[2][j] - was[j]; p[j] += Vector3(d.x * x, d.y * u, d.z * u)
		was = q[2]
	for q: Array in g.beat:          # up a little and down on the syllable, round and not on the same way
		var u: float = q[1] * (_soft((t - q[0] + 0.62) / 0.38) - _soft((t - q[0] + 0.27) / 0.34)); var x: float = q[1] * (_soft((t - q[0] + 0.62 + 1.5 * ROUND) / 0.38) - _soft((t - q[0] + 0.27 + 1.5 * ROUND) / 0.34))
		if u > 0.0 or x > 0.0: for j in 4: var d: Vector3 = q[2][j] - q[3][j]; p[j] += Vector3(d.x * x, d.y * u, d.z * u)
	return p.map(func(v: Vector3) -> Vector3: return v.normalized())

func _chest(st: Sk.State) -> Basis: var b: int = sk.index.Spine2; return (st.R[b] * sk.rest_world_rot[b].transposed()).orthonormalized()

## The stance, the trunk and the head for one frame. v: metres of weight (shift, + to its left; ahead), degrees (hips: the pelvis' turn; lean + forward, turn + to its left, tilt + to its right, head_x + down), feet: where they are set;
## w: how much of what is said and heard, e: how much of the stance; hangs: how far each arm hangs. Returns where the feet are: [left ankle, its turn, right ankle, its turn].
func _body(st: Sk.State, v: Dictionary, w: float, e: float, hangs: Dictionary) -> Array:
	var J: Dictionary = sk.index; var stand := [st.P[J.LeftFoot], st.R[J.LeftFoot], st.P[J.RightFoot], st.R[J.RightFoot]]
	if w < 0.001 and e < 0.001: return stand
	var c := _chest(st); var x := Vector3(c.x.x, 0.0, c.x.z).normalized(); var z := x.cross(Vector3.UP); var head := st.R[J.Head]; var arms := []; var list := 0.0; var yaw := 0.0; var pitch := 0.0
	for k: String in ["Left", "Right"]: arms.append([(st.P[J[k + "ForeArm"]] - st.P[J[k + "Arm"]]).normalized(), (st.P[J[k + "Hand"]] - st.P[J[k + "ForeArm"]]).normalized()])
	if e > 0.0005:
		var h := st.R[J.Hips] * sk.rest_world_rot[J.Hips].transposed(); var hx := Vector3(h.x.x, 0.0, h.x.z).normalized(); var hz := hx.cross(Vector3.UP); var legs := []; var turned := [0.0, 0.0]; var base := Vector3.ZERO
		if v.has("feet"):
			for q in 2:
				var at: Array = v.feet["l" if q == 0 else "r"]; var side: String = ["Left", "Right"][q]; base += ((v.feet.x as Vector3) * at[5] + (v.feet.z as Vector3) * at[6]) * 0.5
				if absf(at[0]) + absf(at[1]) + absf(at[2]) + at[3] + at[4] < 1e-6: continue
				var ball := st.P[J[side + "ToeBase"]]; var toes := ball - st.P[J[side + "Foot"]]; var across := Vector3.UP.cross(Vector3(toes.x, 0.0, toes.z).normalized()); turned[q] = deg_to_rad(at[2]); var by := Basis(Vector3.UP, turned[q]) * Basis(across, deg_to_rad(at[3]))          # over the ball of the foot
				stand[q * 2] = ball + (v.feet.x as Vector3) * at[0] + (v.feet.z as Vector3) * at[1] + Vector3.UP * at[4] - by * toes; stand[q * 2 + 1] = by * (stand[q * 2 + 1] as Basis)
			for j in st.P.size(): st.P[j] += base
		for q in 2:
			var k: String = ["Left", "Right"][q]; var a: int = J[k + "UpLeg"]; var b: int = J[k + "Leg"]; var d: int = J[k + "Foot"]; var way := (st.P[d] - st.P[a]).normalized(); var knee := st.P[b] - st.P[a]; knee -= way * knee.dot(way); var full := st.P[a].distance_to(st.P[b]) + st.P[b].distance_to(st.P[d])
			legs.append([a, b, d, stand[q * 2], stand[q * 2 + 1], knee.normalized(), full * LEG])
		var had: float = (st.P[J.Hips] - (legs[0][3] + legs[1][3]) * 0.5).dot(hx); var most: float = maxf(0.03, absf((legs[0][3] - legs[1][3]).dot(hx)) * 0.5 * 0.66)          # never out over the foot, whatever the act does already
		var go: float = _bound(had + v.shift * e / s, most) - _bound(had, most); var ahead: float = v.ahead * e / s; var low := _lacks(st, legs)
		list = deg_to_rad(LIST * _tips) * go * s; yaw = deg_to_rad(v.hips * e); pitch = ahead / 0.95
		for j in st.P.size(): st.P[j] += hx * go + hz * ahead
		sk.rotate_subtree(st, J.Hips, st.P[J.Hips], Basis(Vector3.UP, yaw) * Basis(hx, pitch) * Basis(hz, list))
		var down := _lacks(st, legs) - low * (1.0 - e)          # a leg that would have to be longer than it is takes the hips down with it, or its foot would slide
		for j in st.P.size(): st.P[j].y -= down
		for q in 2: var l: Array = legs[q]; Life.reach(sk, st, l[0], l[1], l[2], l[3], l[4], Basis(Vector3.UP, yaw * 0.6 + turned[q] * 0.5) * (l[5] as Vector3))
	var lean := deg_to_rad(v.lean * w * 0.85) - pitch * 0.35; var turn := deg_to_rad(v.turn * w) - yaw * 0.55; var tilt := deg_to_rad(v.tilt * w)
	for q: Array in [["Spine", 0.25, 0.10], ["Spine1", 0.35, 0.35], ["Spine2", 0.40, 0.55]]:          # the shoulders tilt against the hips, and the bend sits high
		var b: int = J[q[0]]; sk.rotate_subtree(st, b, st.P[b], Basis(Vector3.UP, turn * q[1]) * Basis(x, lean * q[1]) * Basis(z, tilt * q[1] - 1.5 * list * q[2]))
	# the head stays with most of what it was on, and has its own way
	var keep := Quaternion.IDENTITY.slerp((head * st.R[J.Head].transposed()).orthonormalized().get_rotation_quaternion(), 0.6)
	sk.rotate_subtree(st, J.Neck, st.P[J.Neck], Basis(keep))
	var R := (st.R[J.Head] * sk.rest_world_rot[J.Head].transposed()).orthonormalized()
	for part: Array in [["Neck", 0.4], ["Head", 0.6]]:
		var A := Basis(R.x, deg_to_rad(v.head_x * w * part[1])) * Basis(R.y, deg_to_rad(v.head_y * w * part[1])) * Basis(R.z, deg_to_rad(v.head_z * w * part[1])); var b: int = J[part[0]]; sk.rotate_subtree(st, b, st.P[b], A)
	for q in 2:          # an arm that hangs stays hanging, whatever the chest does
		var k: String = ["Left", "Right"][q]; var free: float = 0.85 * hangs["l" if q == 0 else "r"]; var by := Basis(Vector3.UP, turn + yaw)
		for part: Array in [[J[k + "Arm"], J[k + "ForeArm"], 0], [J[k + "ForeArm"], J[k + "Hand"], 1]]:
			var is_ := (st.P[part[1]] - st.P[part[0]]).normalized(); sk.rotate_subtree(st, part[0], st.P[part[0]], Basis(Quaternion.IDENTITY.slerp(Life._arc(is_, (by * (arms[q][part[2]] as Vector3)).normalized()), free)))
	return stand

## How much lower the hips have to be for both feet to stay where they are; soft where one leg takes over from the other.
func _lacks(st: Sk.State, legs: Array) -> float:
	const K := 0.001; var sum := 1.0
	for l: Array in legs:
		var hip := st.P[l[0]]; var foot: Vector3 = l[3]; var flat := Vector2(hip.x - foot.x, hip.z - foot.z).length(); sum += exp(clampf((hip.y - foot.y - sqrt(maxf(0.0, l[6] * l[6] - flat * flat))) / K, -60.0, 60.0))
	return K * log(sum)

## What a hanging arm lags behind its shoulder: a pendulum of its own weight, driven by what the stance does to the shoulder (life.gd did the same for the rest). A sidewards shift of the arm's direction, one a frame.
func _lags(were: PackedVector3Array, are: PackedVector3Array, n: int) -> PackedVector3Array:
	var out := PackedVector3Array(); var y := Vector3.ZERO; var u := Vector3.ZERO; const SUB := 4; var dt := 1.0 / fps / SUB; var pace := Life.HANG; var d := func(i: int) -> Vector3: var q := clampi(i, 0, n - 1); return are[q] - were[q]
	for f in n:
		var acc: Vector3 = (d.call(f + 1) - 2.0 * d.call(f) + d.call(f - 1)) * fps * fps if f > 0 and f < n - 1 else Vector3.ZERO; acc = Vector3(acc.x, 0.0, acc.z).limit_length(3.0)
		for q in SUB: u += (-y * pace * pace - u * 2.0 * Life.LOOSE * pace - acc / 0.36) * dt; y += u * dt
		out.append(y.limit_length(0.12))
	return out

## One arm for one frame: how it hangs (late: its lag, swing: degrees the upper arm hangs further forward, off: ... off the body, bend: the forearm), then towards the gesture's pose by its weight. The upper arm leads (AHEAD), the wrist and then the fingers come after.
func _arm(st: Sk.State, side: String, g: Dictionary, t: float, late: Vector3, later: Vector3, swing: float, bend: float, off: float, no: int) -> void:
	var J: Dictionary = sk.index; var up: int = J[side + "Arm"]; var fore: int = J[side + "ForeArm"]; var hand: int = J[side + "Hand"]; var sg := 1.0 if side == "Left" else -1.0
	var w := _weight_at(g, t); var early := _weight_at(g, t + AHEAD); var hw := _weight_at(g, t - 0.07); var c := _chest(st)
	if w < 0.9999:
		var x := c.x.normalized(); sk.rotate_subtree(st, up, st.P[up], Basis(c.z.normalized(), sg * deg_to_rad(off * (1.0 - early))) * Basis(x, -deg_to_rad(swing * (1.0 - early)))); sk.rotate_subtree(st, fore, st.P[fore], Basis(x, -deg_to_rad(bend * (1.0 - w))))
		for q: Array in [[up, fore, late * (1.0 - early)], [fore, hand, (later * 1.5 - late * 0.5) * (1.0 - w)]]: var is_ := (st.P[q[1]] - st.P[q[0]]).normalized(); sk.rotate_subtree(st, q[0], st.P[q[0]], Basis(Life._arc(is_, (is_ + (q[2] as Vector3)).normalized())))
	if w > 0.0002 or early > 0.0002 or hw > 0.0002:
		var p := _pose_at(g, t); var first := _pose_at(g, t + AHEAD); var fp := _pose_at(g, t - 0.07)
		# held up is not held still
		var a := Vector3(_wander(no + 2, t, 1.1) * 0.04, 0.0, _wander(no + 3, t, 1.3) * 0.07); var b := Vector3(_wander(no + 4, t, 0.8) * 0.080 + _wander(no + 9, t, 0.45) * 0.030, _wander(no + 5, t, 0.9) * 0.095 + _wander(no + 10, t, 0.5) * 0.035, 0.0); var h := Vector3(_wander(no + 6, t, 0.8) * 0.080, _wander(no + 7, t, 0.9) * 0.090, 0.0)
		for q: Array in [[up, fore, first[0] + a, early], [fore, hand, p[1] + b, w]]:
			var is_ := (st.P[q[1]] - st.P[q[0]]).normalized(); var want: Vector3 = c * (q[2] as Vector3)
			sk.rotate_subtree(st, q[0], st.P[q[0]], Basis(Quaternion.IDENTITY.slerp(Life._arc(is_, want.normalized()), q[3])))
		_palm(st, side, c * ((fp[2] as Vector3) + b * 0.6 + h), c * (fp[3] as Vector3), hw)
	if g.curl.is_empty(): return
	var names := FINGERS.keys()
	for q in 5:
		var k := 1.0; var was := 1.0
		for x: Array in g.curl:
			if t - 0.05 <= x[0]: break
			k += (x[2][q] - was) * _soft((t - 0.05 - x[0]) / x[1]); was = x[2][q]
		if absf(k - 1.0) < 0.001: continue
		k *= 1.0 + 0.10 * _wander(no + 8, t + q * 0.12, 0.9) * minf(1.0, absf(k - 1.0) * 4.0)
		for i in [1, 2, 3]:
			var j: int = sk.at("%sHand%s%d" % [side, names[q], i])
			if j < 0: continue
			var parent := sk.parent[j]; var bind := (sk.rest_world_rot[parent].transposed() * sk.rest_world_rot[j]).orthonormalized().get_rotation_quaternion(); var is_ := (st.R[parent].transposed() * st.R[j]).orthonormalized().get_rotation_quaternion()
			var want := bind.slerp(is_, k); sk.rotate_subtree(st, j, st.P[j], (st.R[parent] * Basis(want) * st.R[j].transposed()).orthonormalized())

## A hand turns by u towards: the fingers along d, the palm looking along `palm`, as far as a wrist goes at ease. It runs into its limits softly, and the forearm takes its share of the roll.
func _palm(st: Sk.State, side: String, d: Vector3, palm: Vector3, u: float) -> void:
	var J: Dictionary = sk.index; var fore: int = J[side + "ForeArm"]; var hand: int = J[side + "Hand"]; d = d.normalized(); palm = (palm - d * palm.dot(d)).normalized()
	var d0 := Vector3(1.0 if side == "Left" else -1.0, 0, 0); var p0 := Vector3(0, -1, 0)          # the hand at bind: fingers out to the side, palm down
	var goal := Basis(d, palm, d.cross(palm)) * Basis(d0, p0, d0.cross(p0)).transposed() * sk.rest_world_rot[hand]
	var target := Basis(st.R[hand].orthonormalized().get_rotation_quaternion().slerp(goal.orthonormalized().get_rotation_quaternion(), u))
	var rel := sk.rest_world_rot[fore].transposed() * sk.rest_world_rot[hand]; var neutral := (st.R[fore] * rel).orthonormalized(); var axis := (st.P[hand] - st.P[fore]).normalized()
	var lateral := Limbs.palm_axes(sk, sk.rest_state(), side).y
	var need := Orient.wrist_need(neutral, target, axis, (st.R[fore] * sk.rest_world_rot[fore].transposed() * lateral).normalized()); var got := {}
	for k: String in WRIST: var v: float = need[k]; got[k] = lerpf(v, _bound(v, WRIST[k][1] if v > 0.0 else -WRIST[k][0]), minf(1.0, u * 4.0))
	var final := Orient.turned(need, got, axis, neutral)
	sk.rotate_subtree(st, fore, st.P[fore], Basis(axis, deg_to_rad(got.twist * Orient.FOREARM_SHARE)))
	sk.rotate_subtree(st, hand, st.P[hand], (final * st.R[hand].transposed()).orthonormalized())

## The value of a run of steps at second t: each step goes softly from where the one before had got to.
static func _step(steps: Array, t: float) -> float:
	var v := 0.0
	for q: Array in steps:
		if t <= q[0]: break
		v = lerpf(v, q[2], _soft((t - q[0]) / q[1]))
	return v

## From 0 to 1 as a hand goes from place to place: speed and push both start and end at nothing.
static func _soft(u: float) -> float: u = clampf(u, 0.0, 1.0); return u * u * u * (u * (6.0 * u - 15.0) + 10.0)

## 0, up within `rise` seconds to 1 at 0, back within `fall`.
static func _bump(t: float, rise: float, fall: float) -> float: var d := t / (rise if t < 0.0 else fall); return exp(-1.6 * d * d)

## As far as it is up to seven tenths of the most, then ever less.
static func _bound(v: float, most: float) -> float: var x := absf(v); var free := most * 0.7; return v if x <= free else signf(v) * (free + (most - free) * (1.0 - exp(-(x - free) / (most - free))))

## A slow way between about -0.8 and 0.8 that never comes back on itself: chance values `every` so many seconds, with a smooth curve among them. k: which one; least: every other value is at least so far from
## the middle of its neighbours, so it never comes to rest because three of them happen to be alike.
func _wander(k: int, t: float, every: float, least := 0.0) -> float:
	var u := t / every + 64.0; var i := floori(u); u -= i; var v := 1.0 - u
	return (v * v * v * _at(k, i, least) + (3.0 * u * u * u - 6.0 * u * u + 4.0) * _at(k, i + 1, least) + (3.0 * v * v * v - 6.0 * v * v + 4.0) * _at(k, i + 2, least) + u * u * u * _at(k, i + 3, least)) / 6.0
func _at(k: int, i: int, least: float) -> float:
	var x := _luck(k, i)
	if least <= 0.0 or i % 2 == 0: return x
	var mid := (_luck(k, i - 1) + _luck(k, i + 1)) * 0.5
	return x if absf(x - mid) >= least else mid + (least if x >= mid and mid + least <= 1.2 or mid - least < -1.2 else -least)
func _luck(k: int, i: int) -> float: return float(hash(Vector3i(seed_ & 0x7fffffff, k * 7919 + 13, i)) & 0xffff) / 32767.5 - 1.0
