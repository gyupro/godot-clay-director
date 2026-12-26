extends RefCounted
## What a picture and a move are called: size, height, side and lens of a framing, what the camera does between two of them, and the paragraph a video model gets
## with the blocking frame. A crew's own spellings ("MCU", "over 3/4") are read as the words used here.
## Ported from CozyClay 3.3.10: src/shot.js, src/camera-move.js, src/studio-framing-words.js, src/agent-arg-shapes.js.   License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const Lens := preload("res://addons/godot_clay/shots/lens.gd")
const Move := preload("res://addons/godot_clay/shots/move.gd")
## From how much of the height of the picture a body takes, and what such a picture shows.
const SIZES := [[2.8, "extreme close-up", "ultra-realistic skin texture with visible pores and micro-detail, tack-sharp eyes, shallow depth of field"],
	[1.6, "close-up", "ultra-realistic skin texture and fine facial detail, soft background blur, shallow depth of field"],
	[1.15, "medium close-up", "natural skin and fabric texture, clear facial detail, shallow depth of field"],
	[0.8, "medium shot", "balanced detail on the subject and the surrounding space, moderate depth of field"],
	[0.52, "medium-wide shot", "the full figure with the environment clearly visible, deep focus"],
	[0.3, "wide shot", "full body in a richly detailed environment, deep focus"],
	[0.0, "extreme wide shot", "a small figure within a vast, highly detailed environment, epic sense of scale, deep focus"]]
## From how high the lens is above the floor (m).
const LEVELS := [[2.5, "overhead", "a directly overhead bird's-eye view looking down at the subject"],
	[1.8, "high angle", "a high angle looking down at the subject"],
	[1.5, "eye level", "eye level"],
	[1.25, "chest level", "chest level"],
	[0.95, "hip level", "a low hip-level angle"],
	[0.45, "knee level", "a low knee-level angle looking up at the subject"],
	[-INF, "ground level", "a dramatic ground-level angle looking up at the subject"]]
const IMAGE_MODELS := [{"id": "nano_banana_pro", "label": "Nano Banana Pro"},
	{"id": "nano_banana_2", "label": "Nano Banana 2"},
	{"id": "gpt_image_2", "label": "GPT Image 2"},
	{"id": "seedream_5", "label": "Seedream 5.0"},
	{"id": "flux_2", "label": "Flux 2", "numericLens": true, "flavor": "fine film grain, high micro-detail"}]
const VIDEO_MODELS := [{"id": "seedance_2", "label": "Seedance 2.0", "flavor": "one continuous shot"},
	{"id": "kling_3", "label": "Kling 3.0", "flavor": "one continuous shot"},
	{"id": "veo_3_1", "label": "Veo 3.1", "audio": true},
	{"id": "wan_2_7", "label": "Wan 2.7"},
	{"id": "hailuo", "label": "Minimax Hailuo", "flavor": "natural physics and subtle facial emotion"},
	{"id": "grok_1_5", "label": "Grok Imagine 1.5"}]
const CUSTOM := "Custom…"
const MOVES := ["Static / locked-off", "Push-in (dolly in)", "Pull-out (dolly out)", "Pan left", "Pan right", "Tilt up", "Tilt down", "Tracking / follow", "Orbit / arc", "Crane up", "Crane down", "Handheld", "Crash zoom in", "Dolly-zoom (vertigo)", "Whip pan", "Aerial / drone", CUSTOM]
const COUNTS := ["Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]
const PIXELS := {"fal 480P": "832x480"}
const GUIDE := "Use the attached blocking frame ONLY as a camera and staging guide — it fixes the exact framing, this camera angle, the lens, and the subject placement. Its floor grid is a measuring aid that encodes distance and scale: read the subject's depth and size from it, but do NOT draw the grid itself. Replace the entire setting with the described environment and render real people; do NOT reproduce its grey mannequins, grey box set, measurement grid, or flat lighting."
const SPELLED := {"size": {"extreme close-up": ["extreme close up", "extreme closeup", "ecu", "xcu", "bcu", "big close up"], "close-up": ["close up", "closeup", "cu"], "medium close-up": ["medium close up", "medium closeup", "mcu"], "medium shot": ["medium", "mid", "mid shot", "ms", "waist", "waist shot"], "medium-wide shot": ["medium wide", "medium wide shot", "mws", "medium long", "medium long shot", "mls", "cowboy", "cowboy shot", "american", "american shot"], "wide shot": ["wide", "ws", "long", "long shot", "ls", "full", "full shot", "fs", "full body"], "extreme wide shot": ["extreme wide", "extreme long", "extreme long shot", "ews", "els", "xws", "xls", "establishing", "establishing shot"]},
	"view": {"front": ["frontal", "front view", "head on", "facing"], "front three-quarter": ["three quarter", "three quarters", "3/4", "front 3/4", "front three quarter", "front three quarters", "three quarter front", "34"], "profile": ["side", "side view", "profile view"], "rear three-quarter": ["rear three quarter", "rear 3/4", "back three quarter", "back 3/4", "three quarter back", "three quarter rear"], "back": ["rear", "behind", "back view", "from behind"]},
	"level": {"ground": ["ground level", "floor", "floor level", "worm", "worms eye", "worm's eye"], "low": ["low angle", "low level"], "hip": ["hip level", "waist level", "hip height"], "eye": ["eye level", "eye height", "eyeline", "neutral", "straight"], "high": ["high angle", "high level"], "overhead": ["top", "top down", "top-down", "birds eye", "bird's eye", "bird's-eye", "birdseye", "aerial"]},
	"side": {"left": ["l", "camera left"], "right": ["r", "camera right"]}}

static func _row(table: Array, v: float) -> Array:
	for r: Array in table: if v >= r[0]: return r
	return table[-1]
## The picture a camera at `pos` has of a body that stands at `who` {x, z, rot (degrees)}: size, height and side in words, the lens as a prime.
static func picture(pos: Dictionary, who: Dictionary, fov: float, height := Move.SUBJECT, film: Variant = null) -> Dictionary:
	var f := Move.film_of(film); var dx: float = pos.x - who.x; var dz: float = pos.z - who.z; var dy: float = pos.y - Move.PIVOT_Y; var flat := sqrt(dx * dx + dz * dz); var far := maxf(sqrt(flat * flat + dy * dy), 1e-6)
	var share := height / (2.0 * far * tan(fov / 2.0)); var size := _row(SIZES, share); var level := _row(LEVELS, pos.y); var turn: float = who.rot * PI / 180.0; var fx := sin(turn); var fz := cos(turn); var cx := dx / maxf(flat, 1e-6); var cz := dz / maxf(flat, 1e-6)
	var with := fx * cx + fz * cz; var side := "right" if fx * cz - fz * cx >= 0.0 else "left"; var initial := "R" if side == "right" else "L"; var view := ["%s profile" % side, "a %s-side profile view" % side]
	if with > 0.85: view = ["front", "seen from the front, the face toward the camera"]
	elif with < -0.85: view = ["back", "seen from directly behind, the back of the head toward the camera"]
	elif with > 0.34: view = ["front ¾ " + initial, "a three-quarter front view from the %s" % side]
	elif with < -0.34: view = ["rear ¾ " + initial, "a three-quarter rear view from the %s" % side]
	return {"sizeLabel": size[1], "sizeContext": size[2], "levelLabel": level[1], "levelPhrase": level[2], "viewShort": view[0], "viewPhrase": view[1], "focalMm": Lens.nearest_prime(fov, f[0], f[1]), "exactFocalMm": Lens.fov_to_mm(fov, f[0], f[1]),
		"sensorId": Lens.format(f[0]).id, "usedSensorHeightMm": Lens.used_height(f[0], f[1]), "distance": far, "screenFraction": share, "elevationDeg": V64.at2(pos.y - height * 0.94, maxf(flat, 1e-6)) * 180.0 / PI}
## "MEDIUM SHOT · FRONT · EYE LEVEL · 45MM"
static func slate(p: Dictionary) -> String: return " · ".join(PackedStringArray([p.sizeLabel.to_upper(), p.viewShort.to_upper(), p.levelLabel.to_upper(), "%sMM" % JS.num(p.focalMm)]))

# ---------------------------------------------------------------- what the camera does
## Two framings and somebody {x, z, rot}: {id, label, phrase, tempo, from, to (pictures), deltas}.
static func move(a: Dictionary, b: Dictionary, who: Dictionary, seconds := 3.0, height := Move.SUBJECT, film: Variant = null) -> Dictionary:
	var f := Move.film_of(film); var at := {"x": who.x, "z": who.z}; var A := Move.about(a, at, film); var B := Move.about(b, at, film); var pa := picture(a.pos, who, a.fovDeg * PI / 180.0, height, film); var pb := picture(b.pos, who, b.fovDeg * PI / 180.0, height, film)
	var dr: float = B.r - A.r; var arc := Move.arc(A.azimuth, B.azimuth) * (180.0 / PI); var dh: float = B.height - A.height; var zoom: float = B.focalMm - A.focalMm; var zoom24 := zoom * 24.0 / Lens.used_height(f[0], f[1])          # as on a gate 24 mm high
	var pan := Move.arc(a.yaw, b.yaw) * (180.0 / PI); var tilt: float = (b.pitch - a.pitch) * (180.0 / PI); var x: float = b.pos.x - a.pos.x; var y: float = b.pos.y - a.pos.y; var z: float = b.pos.z - a.pos.z; var gone := sqrt(x * x + y * y + z * z); var drift: float = absf(pb.screenFraction - pa.screenFraction) / maxf(pa.screenFraction, 1e-6)
	var round_it: float = absf(arc) / (180.0 / PI) * ((A.r + B.r) / 2.0); var way := sqrt(dr * dr + round_it * round_it + dh * dh); var speed := way / maxf(seconds, 0.1); var tempo := "" if way < 0.12 else "slow " if speed < 0.35 else "fast " if speed > 1.4 else ""
	var still := gone < 0.12; var sizes := "from a %s to a %s" % [pa.sizeLabel, pb.sizeLabel]; var said := ["tracking", "Tracking / follow", "a %stracking move" % tempo]; var lift := "up" if dh > 0.0 else "down"; var craning := ", craning %s as it moves" % lift if absf(dh) >= 0.4 else ""
	if still and absf(pan) < 6.0 and absf(tilt) < 6.0 and absf(zoom24) < 10.0: said = ["static", "Static / locked-off", "static, locked-off shot"]
	elif still and absf(zoom24) >= 10.0: said = ["zoom-in", "Zoom in", "a %szoom in, tightening %s" % [tempo, sizes]] if zoom > 0.0 else ["zoom-out", "Zoom out", "a %szoom out, widening %s" % [tempo, sizes]]
	elif still and absf(pan) >= absf(tilt): var side := "left" if pan > 0.0 else "right"; said = ["pan-" + side, "Pan " + side, "a %span to the %s" % [tempo, side]]
	elif still: var tip := "up" if tilt > 0.0 else "down"; said = ["tilt-" + tip, "Tilt " + tip, "a %stilt %s" % [tempo, tip]]
	elif absf(dr) >= 0.3 and absf(zoom24) >= 8.0 and signf(zoom) == signf(dr) and drift <= 0.15: said = ["dolly-zoom", "Dolly-zoom (vertigo)", "a dolly-zoom (vertigo effect), the camera %s while the lens compensates to hold the subject's size, the background %s" % (["pushing in", "stretching away"] if dr < 0.0 else ["pulling back", "compressing in"])]
	elif absf(arc) >= 20.0: said = ["orbit", "Orbit / arc", "a %sorbit around the subject, arcing %d degrees%s" % [tempo, JS.round_i(absf(arc)), ", closing in as it circles" if dr <= -0.3 else ", drifting wider as it circles" if dr >= 0.3 else ""]]
	elif absf(dh) >= 0.4 and absf(dh) >= absf(dr) * 0.8: said = ["crane-" + lift, "Crane " + lift, "a %scrane %s, the camera %s from %s to %s" % [tempo, lift, "rising" if dh > 0.0 else "sinking", pa.levelLabel, pb.levelLabel]]
	elif dr <= -0.3: said = ["push-in", "Push-in (dolly in)", "a %spush-in (dolly in) %s%s" % [tempo, sizes, craning]]
	elif dr >= 0.3: said = ["pull-out", "Pull-out (dolly out)", "a %spull-out (dolly out) %s%s" % [tempo, sizes, craning]]
	return {"id": said[0], "label": said[1], "phrase": said[2], "tempo": tempo.strip_edges(), "from": pa, "to": pb, "deltas": {"dr": dr, "dAzDeg": arc, "dh": dh, "dFocal": zoom, "dFocal24mm": zoom24, "dYawDeg": pan, "dPitchDeg": tilt, "posDelta": gone, "sizeDrift": drift}}
static func _end(p: Dictionary) -> String: return ("%s %smm" % [p.sizeLabel, JS.num(p.focalMm)]).to_upper()
## "MEDIUM SHOT 35MM → CLOSE-UP 85MM · PUSH-IN (DOLLY IN)", and for moves one after the other each with its end.
static func move_slate(moves: Array) -> String:
	if moves.is_empty(): return ""
	if moves.size() == 1: return "%s → %s · %s" % [_end(moves[0].from), _end(moves[0].to), moves[0].label.to_upper()]
	return " · ".join(PackedStringArray([_end(moves[0].from)] + moves.map(func(m: Dictionary) -> String: return "%s → %s" % [m.label.to_upper(), _end(m.to)])))
static func move_phrase(moves: Array) -> String: return ", then ".join(PackedStringArray(moves.map(func(m: Dictionary) -> String: return m.phrase)))

# ---------------------------------------------------------------- the paragraph for a video or picture model
## o: {mode "image" | "video", model (a row above), shot (a picture), subjects [{description, posePhrase}], environment, style, cameraMove, customMove, hasCharSheet, hasEnvSheet, aspect ("16:9")}
static func compose(o: Dictionary) -> String:
	var p: Dictionary = o.shot; var video: bool = o.get("mode", "image") == "video"; var model: Variant = o.get("model"); var lens := "%smm lens" % JS.num(p.focalMm) + (" at f/2.2" if JS.has_field(model, "numericLens") else "")
	var out := [("Cinematic %s at %s, %s, %s." if video else "Photorealistic cinematic film still, %s at %s, %s, %s.") % [p.sizeLabel, lens, p.levelPhrase, p.viewPhrase]]
	var cast: Array = JS.list(o.get("subjects")); cast = cast if cast.size() else [{"description": "a person", "posePhrase": ""}]; var n := cast.size(); var posed := func(c: Dictionary) -> String: return "%s, %s" % [c.description, c.posePhrase] if JS.has_field(c, "posePhrase") else str(c.description)
	if JS.truthy(o.get("hasCharSheet")): out.append("The subject is the character from the attached character sheet, exactly matching the body pose and placement shown in the blocking frame." if n == 1 else "%s subjects are the characters from the attached character sheet. Each one exactly matches their own body pose and placement shown in the blocking frame." % ("Both" if n == 2 else "All"))
	elif n == 1: out.append("Subject: %s, exactly matching the body pose and placement shown in the blocking frame." % posed.call(cast[0]))
	else: out.append("%s subjects. %s Each subject exactly matches their own body pose and placement shown in the blocking frame." % [COUNTS[n] if n < COUNTS.size() else str(n), " ".join(PackedStringArray(range(n).map(func(i: int) -> String: return "Subject %d: %s." % [i + 1, posed.call(cast[i])])))])
	var filled := func(v: Variant) -> bool: return v is String and Rec.trim(v) != ""
	if JS.truthy(o.get("hasEnvSheet")): out.append("The setting is the location from the attached environment sheet.")
	elif filled.call(o.get("environment")): out.append("Environment: %s." % o.environment)
	out.append("%s, %s." % [o.style, p.sizeContext] if filled.call(o.get("style")) else p.sizeContext.left(1).to_upper() + p.sizeContext.substr(1) + ".")
	if video:
		var said: String = o.get("cameraMove", MOVES[0]); var own := Rec.trim(str(o.get("customMove", ""))); out.append("Camera move: %s." % ((own if own != "" else "static, locked-off shot") if said == CUSTOM else said.to_lower()))
	out.append(GUIDE)
	if JS.has_field(model, "flavor"): out.append(model.flavor)
	if video and (JS.has_field(model, "audio") or JS.has_field(JS.field(model, "capabilities"), "audio")): out.append("Include natural ambient sound.")
	var ratio: String = o.aspect if o.get("aspect") is String else ""
	if RegEx.create_from_string("^\\d+(\\.\\d+)?:\\d+$").search(ratio): out.append(ratio + ".")
	elif PIXELS.has(ratio): out.append(PIXELS[ratio] + ".")
	return " ".join(PackedStringArray(out))

# ---------------------------------------------------------------- how a crew says it
static func _key(s: String) -> String: return Rec.trim(RegEx.create_from_string("[\\s\\x{00a0}\\x{feff}]+").sub(RegEx.create_from_string("[_-]+").sub(s.to_lower(), " ", true), " ", true))
static func _said(field: String, v: Variant) -> Variant:
	if not v is String: return v
	var k := _key(v)
	for word: String in SPELLED[field]: if k == _key(word) or SPELLED[field][word].any(func(s: String) -> bool: return _key(s) == k): return word
	return v
static func intent(framing: Variant) -> Variant:
	if not framing is Dictionary or not framing.get("intent") is Dictionary: return framing
	var words: Dictionary = framing.intent.duplicate()
	for k: String in SPELLED: if words.has(k): words[k] = _said(k, words[k])
	return framing.merged({"intent": words}, true)
## The arguments of shot.frame with its words as they are spelled here, one id or rows with an id as a list of ids, and every candidate read the same way.
static func frame_args(args: Variant) -> Variant:
	if not args is Dictionary: return args
	var out: Dictionary = args.duplicate(); var who: Variant = out.get("subjectIds")
	if who is String and Rec.trim(who) != "": out.subjectIds = [who]
	elif who is Array: out.subjectIds = who.map(func(w: Variant) -> Variant: return w.id if w is Dictionary and w.get("id") is String else w)
	if out.has("framing"): out.framing = intent(out.framing)
	if out.get("candidates") is Array: out.candidates = out.candidates.map(intent)
	return out
## The same arguments with what an intent leaves out: from the front, at eye level, from the left.
static func filled(args: Dictionary) -> Dictionary:
	var whole := func(f: Variant) -> Variant: return f.merged({"intent": f.intent.merged({"view": "front", "level": "eye", "side": "left"})}, true) if f is Dictionary and f.get("intent") is Dictionary else f
	var out := args.duplicate()
	if out.has("framing"): out.framing = whole.call(out.framing)
	if out.get("candidates") is Array: out.candidates = out.candidates.map(whole)
	return out
