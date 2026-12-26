extends RefCounted
## A mouth that says a line: from the text (Korean, simple English) and, when there is one, the sound of it come the mouth's channels, small nods and raised brows. Nothing is filmed and nothing is guessed by a
## model: Hangul says by itself which sounds a syllable has, the sound says when and how loud each one is.   AGPL-3.0-or-later (not in CozyClay)
##
##   var sp := Speech.new(24.0); sp.say("안녕, 반가워.", 1.2, 2.9)                 # said from 1.2 s to 2.9 s
##   sp.say("오늘은 비가 와.", 4.0, 0.0, "res://line2.wav")                         # begins at 4.0 s and lasts as long as the file; the syllables sit where the sound has them
##   sp.at(t) -> {jawOpen: .., mouthPucker: .., ...}    the base an expression goes over: Expressions.over(sp.at(t), t)
##   sp.speaks(t) -> bool (gaze.gd asks that), sp.head_at(t) -> degrees (x down, y turn, z tilt), sp.said -> [[what, second, loudness 0..1], ...]
##
## How it is done: every sound is a shape of the lips with a moment and a strength; at any time the mouth is the mean of the shapes about it, so sounds colour one another as they do in a mouth. Lips that have to
## meet (m, b, p) are stronger than all the rest and are set on a frame, or a film of 24 pictures a second would miss them. The jaw need not shut for them: mouthClose, as much as the jaw is open, brings the
## lips together over it. "speech" (0..1) tells expressions.gd that somebody talks.
const Shapes := {          # the vowels say something about every channel (0 where nothing stands), the consonants only about what stands there. * = Left and Right
	"a": {"jawOpen": 0.44, "mouthLowerDown*": 0.32, "mouthUpperUp*": 0.13}, "eo": {"jawOpen": 0.33, "mouthLowerDown*": 0.20, "mouthUpperUp*": 0.06, "mouthFunnel": 0.12},
	"o": {"jawOpen": 0.16, "mouthPucker": 0.50, "mouthFunnel": 0.20}, "u": {"jawOpen": 0.10, "mouthPucker": 0.62, "mouthFunnel": 0.10}, "eu": {"jawOpen": 0.10, "mouthStretch*": 0.20, "mouthLowerDown*": 0.12},
	"i": {"jawOpen": 0.11, "mouthStretch*": 0.22, "mouthSmile*": 0.10, "mouthLowerDown*": 0.16, "mouthUpperUp*": 0.06}, "e": {"jawOpen": 0.24, "mouthStretch*": 0.14, "mouthLowerDown*": 0.22, "mouthUpperUp*": 0.09},
	"lips": {"jawOpen": 0.07, "mouthPress*": 0.30, "mouthRollLower": 0.08, "mouthRollUpper": 0.06, "mouthLowerDown*": 0.0, "mouthUpperUp*": 0.0, "mouthFunnel": 0.0},
	"teeth": {"jawOpen": 0.06, "mouthLowerDown*": 0.20, "mouthStretch*": 0.10}, "tip": {"jawOpen": 0.11}, "lipteeth": {"jawOpen": 0.05, "mouthRollLower": 0.34, "mouthUpperUp*": 0.14, "mouthLowerDown*": 0.0},
	"hush": {"jawOpen": 0.08, "mouthFunnel": 0.34, "mouthPucker": 0.18}, "er": {"jawOpen": 0.14, "mouthFunnel": 0.18, "mouthPucker": 0.14}}
const VOWELS := ["a", "eo", "o", "u", "eu", "i", "e"]
const CHANNELS := ["jawOpen", "mouthPucker", "mouthFunnel", "mouthLowerDown*", "mouthUpperUp*", "mouthStretch*", "mouthSmile*", "mouthPress*", "mouthRollLower", "mouthRollUpper"]
# Hangul: 19 first sounds, 21 vowels, 28 last sounds, in the order of the code points
const FIRST := ["", "", "tip", "tip", "tip", "tip", "lips", "lips", "lips", "teeth", "teeth", "", "teeth", "teeth", "teeth", "", "tip", "lips", ""]
const MIDDLE := [["a"], ["e"], ["i", "a"], ["i", "e"], ["eo"], ["e"], ["i", "eo"], ["i", "e"], ["o"], ["o", "a"], ["o", "e"], ["o", "e"], ["i", "o"], ["u"], ["u", "eo"], ["u", "e"], ["u", "i"], ["i", "u"], ["eu"], ["eu", "i"], ["i"]]
const LAST := ["", "", "", "", "tip", "tip", "tip", "tip", "tip", "", "lips", "tip", "tip", "tip", "lips", "tip", "lips", "lips", "lips", "tip", "tip", "", "tip", "tip", "", "tip", "lips", ""]
const HARD_FIRST := [0, 1, 3, 4, 7, 8, 12, 13, 14, 15, 16, 17]          # first and last sounds that stop the breath: the sound breaks off for a moment before them
const HARD_LAST := [1, 2, 3, 7, 17, 18, 19, 20, 22, 23, 24, 25, 26]
const LATIN := [["tion", ["hush", "eo", "tip"]], ["igh", ["a", "i"]], ["oo", ["u"]], ["ou", ["a", "u"]], ["ow", ["a", "u"]], ["ee", ["i"]], ["ea", ["i"]], ["ai", ["e", "i"]], ["ay", ["e", "i"]], ["oy", ["o", "i"]], ["oi", ["o", "i"]], ["au", ["o"]], ["sh", ["hush"]], ["ch", ["hush"]], ["th", ["teeth"]],
	["ph", ["lipteeth"]], ["wh", ["u"]], ["qu", ["u"]], ["ck", []], ["ng", []], ["a", ["a"]], ["e", ["e"]], ["i", ["i"]], ["o", ["o"]], ["u", ["eo"]], ["y", ["i"]], ["w", ["u"]], ["m", ["lips"]], ["b", ["lips"]], ["p", ["lips"]], ["f", ["lipteeth"]], ["v", ["lipteeth"]], ["j", ["hush"]], ["r", ["er"]],
	["s", ["teeth"]], ["z", ["teeth"]], ["c", []], ["x", ["teeth"]], ["t", ["tip"]], ["d", ["tip"]], ["n", ["tip"]], ["l", ["tip"]]]
const LEAD := 0.03           # s: lips are a little ahead of their sound
const REST := 0.10           # what pulls the mouth back to rest, a vowel being 1
const HOP := 0.02            # s: the step in which a sound is listened to
var fps := 24.0; var said := []; var lines := []; var skipped := ""          # characters that say nothing here (figures: write them out)
var _shapes := []            # [second, shape, strength, width in s, how wide the mouth opens]
var _beats := []             # [second, strength, side]: where a phrase has its weight
var _names := {}
var _phrases := []          # what _weight found, for a body that goes along (telling.gd)
var _tops := []             # how loud each line is: [as told, as its sound has it]

func _init(p_fps := 24.0) -> void:
	fps = p_fps
	for n: String in Shapes:
		var d := {}
		for c: String in CHANNELS:
			if Shapes[n].has(c): d[c] = float(Shapes[n][c])
			elif n in VOWELS: d[c] = 0.0
		_names[n] = d

## A line from `from` to `to` (seconds). sound: a WAV file, an AudioStreamWAV or [samples, rate]; then `to` is not needed and the line lies where the sound has it. how: {"wide": 1.0 how far the mouth opens, "nod": 1.0,
## "loud": how loud it is said, 1 = as this person mostly speaks (without it the sounds of the lines are compared)}
func say(text: String, from: float, to := 0.0, sound: Variant = null, how := {}) -> String:
	var list := syllables(text); var heard := _listen(sound) if sound != null else {}
	if sound != null and heard.has("error"): return heard.error
	if list.is_empty(): return "nothing to say in \"%s\"" % text
	if heard.is_empty() and to <= from: return "a line without sound needs an end"
	var at := _spread(list, from, to) if heard.is_empty() else _heard(list, heard, from); var n := list.size(); var wide: float = how.get("wide", 1.0); var loud := PackedFloat64Array()
	for i in n: loud.append(_loud(heard, at[i] - from) if heard.size() else (0.80 if list[i].weight >= 1.0 else 0.65))
	for i in n:
		var before: float = at[i] - at[i - 1] if i > 0 else 0.30; var after: float = at[i + 1] - at[i] if i < n - 1 else 0.30; var own: float = clampf(minf(before, after), 0.09, 0.32); var t: float = at[i] - LEAD; var open: float = wide * lerpf(0.55, 1.12, pow(loud[i], 0.7))
		var v: Array = list[i].vowel; var w := clampf(own * 0.46, 0.05, 0.13)
		if v.size() == 1: _shapes.append([t, v[0], 1.0, w, open])
		else: _shapes.append([t - own * 0.20, v[0], 0.9, w * 0.62, open]); _shapes.append([t + own * 0.16, v[1], 1.0, w * 0.80, open])
		for q: String in list[i].first: var back := minf(0.105, before * 0.46); _consonant(q, _dip(heard, at[i] - from - before * 0.62, at[i] - from - before * 0.22, at[i] - from - back) + from - LEAD * 0.5, own)
		for q: String in list[i].last: _consonant(q, t + minf(0.125, after * 0.50) + LEAD * 0.5, own)
		said.append([list[i].what, at[i], loud[i]])
	_tops.append([float(how.get("loud", 0.0)), float(heard.get("top", 0.0))]); lines.append([at[0] - 0.16, at[n - 1] + 0.22]); _weight(list, at, loud, how.get("nod", 1.0)); return ""

func _consonant(q: String, t: float, own: float) -> void:
	if q == "lips" or q == "lipteeth": _shapes.append([roundf(t * fps) / fps, q, 26.0, clampf(own * 0.17, 0.026, 0.040), 1.0])          # on a picture of the film
	else: _shapes.append([t, q, 1.4 if q != "tip" else 0.9, clampf(own * 0.24, 0.028, 0.050), 1.0])

## What is said, a syllable each: {what, first: [shapes], vowel: [shapes], last: [shapes], weight (its share of the time), pause (after it, in syllables)}
func syllables(text: String) -> Array:
	var out := []; var word := ""; var hard := false
	for i in text.length() + 1:
		var u := text.unicode_at(i) if i < text.length() else 32; var low := String.chr(u).to_lower()
		if low >= "a" and low <= "z": word += low; continue
		if word != "": out.append_array(_latin(word)); word = ""
		if u >= 0xAC00 and u <= 0xD7A3:
			var c := u - 0xAC00; var f: String = FIRST[c / 588]; var l: String = LAST[c % 28]; out.append({"what": String.chr(u), "first": [f] if f != "" else [], "vowel": MIDDLE[(c % 588) / 28], "last": [l] if l != "" else [], "weight": 1.0 + (0.18 if l != "" else 0.0), "pause": 0.0, "hard": c / 588 in HARD_FIRST or (c / 588 == 11 and hard), "ends": false}); hard = c % 28 in HARD_LAST
		elif out.size() and low in [".", "!", "?", "…", "\n"]: out[-1].pause = maxf(out[-1].pause, 1.9); out[-1].ends = true
		elif out.size() and low in [",", ";", ":", "-", "—", "~"]: out[-1].pause = maxf(out[-1].pause, 1.2); out[-1].ends = true
		elif u <= 32: if out.size(): out[-1].pause = maxf(out[-1].pause, 0.12)
		elif not low in ["'", "\"", "“", "”", "‘", "’", "(", ")"]: skipped += String.chr(u)
	for i in out.size():
		if out[i].get("ends", false) or i == out.size() - 1: out[i].weight *= 1.35          # the end of a phrase is drawn out
		if i > 0 and out[i].first.is_empty() and out[i - 1].last.size() and out[i - 1].pause < 0.1: out[i].first = out[i - 1].last; out[i - 1].last = []          # a last sound goes over to a vowel after it
	if out.size(): out[-1].pause = 0.0
	return out

func _latin(word: String) -> Array:
	var units := []; var i := 0
	if word.length() > 3 and word.ends_with("e"): word = word.left(-1)          # silent
	while i < word.length():
		var hit := false
		for r: Array in LATIN:
			if word.substr(i, r[0].length()) == r[0]:
				if word[i] in "pbtdcjq": units.append("!")
				if i == 0 or r[0].length() > 1 or word[i] != word[maxi(0, i - 1)]: units.append_array(r[1])
				i += r[0].length(); hit = true; break
		if not hit: units.append("!"); i += 1
	var out := []; var first := []; var hard := false
	for q: String in units:
		if q == "!": hard = true
		elif q in VOWELS:
			if out.size() and first.is_empty() and out[-1].last.is_empty() and out[-1].vowel.size() < 2: out[-1].vowel = out[-1].vowel + [q]
			else: out.append({"what": word if out.is_empty() else "·", "first": first, "vowel": [q], "last": [], "weight": 1.0, "pause": 0.0, "hard": hard, "ends": false}); first = []; hard = false
		else: first.append(q)
	if out.is_empty(): return [{"what": word, "first": first, "vowel": ["eu"], "last": [], "weight": 0.7, "pause": 0.0, "hard": true, "ends": false}] if first.size() else []
	out[-1].last = first; return out

## Where the vowels lie when nobody has said the line yet: by the weights of the syllables and the pauses between them.
func _spread(list: Array, from: float, to: float) -> PackedFloat64Array:
	var all := 0.0; var at := PackedFloat64Array(); var x := 0.0
	for q: Dictionary in list: all += q.weight + q.pause
	for q: Dictionary in list: at.append(from + (to - from) * (x + q.weight * 0.55) / all); x += q.weight + q.pause
	return at

## The loudness of a sound every HOP seconds, 0 to 1, and where it speaks: {loud, first, last (hops)}, or {error}
func _listen(sound: Variant) -> Dictionary:
	var x := PackedFloat32Array(); var rate := 0.0
	if sound is String:
		if not FileAccess.file_exists(sound): return {"error": "no such sound: %s" % sound}
		sound = AudioStreamWAV.load_from_file(sound)
	if sound is AudioStreamWAV:
		var d: PackedByteArray = sound.data; var step := (2 if sound.stereo else 1); rate = sound.mix_rate
		if sound.format == AudioStreamWAV.FORMAT_16_BITS: x.resize(d.size() / (2 * step)); for i in x.size(): x[i] = d.decode_s16(i * 2 * step) / 32768.0
		elif sound.format == AudioStreamWAV.FORMAT_8_BITS: x.resize(d.size() / step); for i in x.size(): x[i] = d.decode_s8(i * step) / 128.0
		else: return {"error": "a sound has to be plain PCM (8 or 16 bits)"}
	elif sound is Array and sound.size() == 2: x = PackedFloat32Array(sound[0]); rate = float(sound[1])
	if x.is_empty() or rate < 4000.0: return {"error": "the sound cannot be read"}
	var hop := int(rate * HOP); var n := x.size() / hop; var e := PackedFloat64Array()
	for i in n:          # voices, not hiss: what changes from sample to sample counts little
		var s := 0.0; var a := i * hop; var last := 0.0
		for j in range(a, a + hop, 2): last += 0.35 * (x[j] - last); s += last * last
		e.append(sqrt(s / (hop / 2)))
	var sorted := Array(e); sorted.sort()
	if sorted.is_empty() or sorted[-1] < 1e-4: return {"error": "the sound is silent"}
	var top: float = sorted[int((n - 1) * 0.95)]; top = maxf(top, sorted[-1] * 0.4); var soft := PackedFloat64Array(); var first := -1; var end := -1
	for i in n: var v := 0.25 * e[maxi(0, i - 1)] + 0.5 * e[i] + 0.25 * e[mini(n - 1, i + 1)]; soft.append(clampf(v / top, 0.0, 1.0))
	for i in n: if soft[i] > 0.12: first = i if first < 0 else first; end = i
	if end - first < 3: return {"error": "the sound is silent"}
	return {"loud": soft, "first": first, "last": end, "top": top}

func _loud(h: Dictionary, t: float) -> float:
	var l: PackedFloat64Array = h.loud; var i := clampi(roundi(t / HOP), 0, l.size() - 1); return maxf(l[i], maxf(l[maxi(0, i - 1)], l[mini(l.size() - 1, i + 1)]))

## The quietest moment between a and b (seconds of the sound): there a mouth is closed. Without sound: as told.
func _dip(h: Dictionary, a: float, b: float, told: float) -> float:
	if h.is_empty(): return told
	var l: PackedFloat64Array = h.loud; var best := told; var least := INF
	for i in range(maxi(0, ceili(a / HOP)), mini(l.size() - 1, floori(b / HOP)) + 1): var v := l[i] + absf(i * HOP - told) * 1.5; if v < least: least = v; best = i * HOP
	return best

## Every vowel onto the sound: loud places, in their order, as far apart as the weights of the syllables ask for. Two things tell more than loudness: a pause (what was said before it ends there, what comes after it
## begins there) and the short break before a sound that stops the breath (b, d, g, j ...). The best of all ways to lay them, not the first good one.
func _heard(list: Array, h: Dictionary, from: float) -> PackedFloat64Array:
	var l: PackedFloat64Array = h.loud; var a: int = h.first; var m: int = h.last - a + 1; var n := list.size(); var talk := PackedInt32Array([0]); var all := 0.0
	for i in m: talk.append(talk[-1] + (1 if l[a + i] > 0.10 else 0))          # hops with a voice in them up to here
	for q: Dictionary in list: all += q.weight
	var pace := maxf(1.0, talk[-1] / all); var cost := []; var by := []; var far := int(pace * 3.5) + 60; var begins := PackedInt32Array(); var ends := PackedInt32Array(); ends.resize(m); var still := 0; var now := 0
	for i in m:          # where the run of speech about each hop began and where it ends; a silence is 0.16 s
		if l[a + i] > 0.10:
			if still >= 8: now = i
			still = 0
		else: still += 1
		begins.append(now)
	still = 0; now = m
	for i in range(m - 1, -1, -1):
		if l[a + i] > 0.10:
			if still >= 8: now = i + 1
			still = 0
		else: still += 1
		ends[i] = now
	for i in n:
		var c := PackedFloat64Array(); var b := PackedInt32Array(); c.resize(m); b.resize(m); c.fill(1e9); b.fill(-1); var before: float = list[i - 1].weight * 0.45 * pace if i > 0 else 0.0; var into: float = list[i].weight * 0.55 * pace; var ask := before + into; var pause: bool = i > 0 and list[i - 1].pause > 1.0
		for j in range(i, m - (n - 1 - i)):
			var peak: float = l[a + j] - 0.5 * (l[a + maxi(0, j - 3)] + l[a + mini(m - 1, j + 3)]); var here := -1.0 * l[a + j] - 1.6 * maxf(peak, -0.2) + (2.0 if l[a + j] < 0.12 else 0.0)
			if i == 0: var d: float = (talk[j] - into) / (0.6 * pace); c[j] = here + 0.5 * d * d; continue
			var least := 1.0
			for k in range(j - 1, maxi(i - 1, j - far) - 1, -1):
				least = minf(least, l[a + k])
				if cost[i - 1][k] > 1e8: continue
				var v: float = cost[i - 1][k] + here + (1.5 * minf(1.0, least / 0.6) if list[i].hard else 0.0)
				if pause and begins[j] > k: var d := (j - begins[j] - into) / (0.45 * pace); var e := (ends[k] - k - before) / (0.6 * pace); v += 0.8 * (d * d + 0.6 * e * e) - 1.0
				else: var d := (talk[j] - talk[k] - ask) / (0.45 * ask); v += 0.8 * d * d + (2.5 if (j - k) - (talk[j] - talk[k]) > 7 and not pause else 0.0) + (3.0 if j - k < 4 else 0.0) + (1.5 if pause else 0.0)
				if v < c[j]: c[j] = v; b[j] = k
		cost.append(c); by.append(b)
	var best := m - 1; var last: PackedFloat64Array = cost[-1]
	for j in m: var d: float = (talk[-1] - talk[j] - list[-1].weight * 0.45 * pace) / (0.6 * pace); last[j] += 0.5 * d * d; if last[j] < last[best]: best = j
	var at := PackedFloat64Array(); at.resize(n)
	for i in range(n - 1, -1, -1): at[i] = from + (a + best + 0.5) * HOP; best = by[i][best] if i > 0 else 0
	return at

## The syllable that carries each phrase: there the head goes down a little and the brows go up.
func _weight(list: Array, at: PackedFloat64Array, loud: PackedFloat64Array, amount: float) -> void:
	var a := 0
	for i in list.size():
		if not (list[i].get("ends", false) or i == list.size() - 1): continue
		var best := a
		for j in range(a, i + 1): if loud[j] * list[j].weight > loud[best] * list[best].weight + 0.02: best = j
		_beats.append([at[best], amount * (0.7 + 0.5 * loud[best]) * (0.8 if i - a < 2 else 1.0), 1.0 if hash("%s%d" % [list[best].what, best]) % 2 == 0 else -1.0])
		var more := []
		for j in range(a, i + 1):          # further stresses of the phrase: louder than the syllables beside them, clear of the one that counts
			var v: float = loud[j] * list[j].weight
			if j != best and absf(at[j] - at[best]) > 0.28 and (j == a or v >= loud[j - 1] * list[j - 1].weight) and (j == i or v > loud[j + 1] * list[j + 1].weight) and (more.is_empty() or at[j] - more[-1][0] > 0.28): more.append([at[j], loud[j]])
		_phrases.append({"from": at[a], "to": at[i], "beat": at[best], "strength": _beats[-1][1], "side": _beats[-1][2], "syllables": i - a + 1, "stresses": more, "line": lines.size() - 1}); a = i + 1

## The phrases said, in time: {from, to (seconds of the first and last syllable), beat (of the syllable that counts), strength (about 1), side, syllables, stresses: [[second, loudness]], line, volume (of the line, 1 = as mostly)}
func phrases() -> Array:
	var out := _phrases.duplicate(true); out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.from < y.from)
	for p: Dictionary in out: p.volume = volume(p.line)
	return out
## How loud a line is against the others of the same person: as told, or as the sounds have it.
func volume(line: int) -> float:
	if line < 0 or line >= _tops.size(): return 1.0
	var own: Array = _tops[line]; var all := _tops.map(func(x: Array) -> float: return x[1]).filter(func(x: float) -> bool: return x > 0.0); all.sort()
	return clampf(own[0] if own[0] > 0.0 else own[1] / all[all.size() / 2] if own[1] > 0.0 else 1.0, 0.5, 1.8)
## What several people say as if one said it: for somebody who listens to all of them (telling.gd). It has no mouth.
static func all_of(list: Array) -> RefCounted:
	var out: RefCounted = list[0].get_script().new(list[0].fps)
	for x: RefCounted in list:
		for p: Dictionary in x._phrases: var q := p.duplicate(true); q.line += out.lines.size(); out._phrases.append(q)
		out.lines.append_array(x.lines.duplicate(true)); out._tops.append_array(x._tops.duplicate(true))
	return out
## [from, to] of every line, seconds, in time.
func spoken_lines() -> Array:
	var out := lines.duplicate(true); out.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0]); return out

func at(t: float) -> Dictionary:
	var sum := {}; var all := {}; var out := {}; var shut := 0.0
	for c: String in CHANNELS: sum[c] = 0.0; all[c] = REST
	for s: Array in _shapes:
		var d: float = absf(t - s[0]) / s[3]
		if d > 4.0: continue
		var w: float = s[2] * (exp(-0.5 * d * d) if s[2] < 5.0 else exp(-0.5 * pow(maxf(0.0, d - 0.55), 2.0) * 1.7)); var sh: Dictionary = _names[s[1]]
		if s[1] == "lips": shut = maxf(shut, w / s[2])
		for c: String in sh: sum[c] += w * sh[c] * (s[4] if c in ["jawOpen", "mouthLowerDown*", "mouthUpperUp*"] else 1.0); all[c] += w
	for l: Array in lines: var d: float = (t - l[0]) / 0.09; if absf(d) < 4.0: sum.jawOpen += 0.35 * exp(-0.5 * d * d) * 0.07; all.jawOpen += 0.35 * exp(-0.5 * d * d)          # the breath before it
	for c: String in CHANNELS:
		var v: float = sum[c] / all[c]
		if c.ends_with("*"): out[c.left(-1) + "Left"] = v; out[c.left(-1) + "Right"] = v
		else: out[c] = v
	out.mouthClose = shut * out.jawOpen; out.speech = 0.0
	for l: Array in lines: out.speech = maxf(out.speech, smoothstep(l[0] - 0.10, l[0] + 0.05, t) * (1.0 - smoothstep(l[1] - 0.05, l[1] + 0.10, t)))
	var up := 0.0
	for b: Array in _beats: up += b[1] * _bump(t - b[0] + 0.05, 0.10, 0.30)
	if up > 0.001: out.browInnerUp = 0.10 * up; out.browOuterUpLeft = 0.13 * up; out.browOuterUpRight = 0.13 * up
	out.meant = 1.0; return out

func speaks(t: float) -> bool: return lines.any(func(l: Array) -> bool: return t >= l[0] and t <= l[1])

## Down on the syllable that counts, a little to one side, and back slowly: three to five degrees on a strong one. The chest goes along (telling.gd).
func head_at(t: float) -> Vector3:
	var out := Vector3.ZERO
	for b: Array in _beats: var u: float = b[1] * _bump(t - b[0], 0.11, 0.34); out += Vector3(3.6, 1.3 * b[2], 1.1 * b[2]) * u; out.x -= 0.8 * b[1] * _bump(t - b[0] + 0.26, 0.10, 0.12)          # it comes up a little before
	return out

## 0, up within `rise` seconds to 1 at 0, back within `fall`.
static func _bump(t: float, rise: float, fall: float) -> float: var d := t / (rise if t < 0.0 else fall); return exp(-1.6 * d * d)
