extends SceneTree
## A mouth that says a line (speech.gd): lips meet where they have to, vowels open and round as they do in a mouth, silence is still, the sound puts every syllable in its place, nothing jumps.
##   godot --headless --path . -s res://tests/motion3/test_speech.gd [-- sound=file.wav text="..."]          with a sound: prints where the syllables lie
const Speech := preload("res://addons/godot_clay/motion3/speech.gd")
const FPS := 24.0
var fails := 0
func _ok(good: bool, what: String) -> void:
	print("[speech] %s  %s" % ["ok  " if good else "FAIL", what]); fails += 0 if good else 1

## Syllables as a voice makes them: a hum of 140 Hz that swells at each moment.
func _voice(times: Array, long: float, wide := 0.055) -> Array:
	var x := PackedFloat32Array(); x.resize(int(long * 16000.0))
	for i in x.size():
		var t := i / 16000.0; var e := 0.0
		for q: float in times: e = maxf(e, exp(-0.5 * pow((t - q) / wide, 2.0)))
		x[i] = 0.5 * e * sin(TAU * 140.0 * t) + 0.004 * sin(i * 12.9898)
	return [x, 16000]

func _largest(sp: Speech, from: float, to: float) -> Array:
	var worst := 0.0; var where := ""; var last := {}
	for f in range(int(from * FPS), int(to * FPS)):
		var now := sp.at(f / FPS)
		for c: String in now: if last.has(c) and absf(now[c] - last[c]) > worst: worst = absf(now[c] - last[c]); where = "%s f%d" % [c, f]
		last = now
	return [worst, where]

func _initialize() -> void:
	var a := {}
	for s: String in OS.get_cmdline_user_args(): var i := s.find("="); if i > 0: a[s.left(i)] = s.substr(i + 1)
	if a.has("sound"): _show(a); return
	var sp := Speech.new(FPS); var bad := sp.say("엄마, 밥 먹고 바빠? 파도 봐!", 1.0, 3.6); var lips := 0; var met := 0; var least := INF
	for s: Array in sp._shapes:
		if s[1] != "lips": continue
		var m: Dictionary = sp.at(roundf(s[0] * FPS) / FPS); lips += 1; least = minf(least, m.mouthPressLeft)
		if m.jawOpen < 0.13 and m.mouthClose > m.jawOpen - 0.005 and m.mouthPressLeft > 0.20 and m.mouthLowerDownLeft < 0.03: met += 1
	_ok(bad == "" and lips >= 9 and met == lips, "lips meet on a picture for every m, b, p: %d of %d (pressed at least %.2f)" % [met, lips, least])
	var top := {}
	for v: String in ["아", "이", "우", "오", "으"]: var q := Speech.new(FPS); q.say(v, 0.0, 0.5); top[v] = q.at(q.said[0][1] - Speech.LEAD)
	_ok(top["아"].jawOpen > 0.33 and top["아"].jawOpen > 2.5 * top["이"].jawOpen and top["아"].mouthPucker < 0.02, "아 opens (%.2f), 이 hardly (%.2f)" % [top["아"].jawOpen, top["이"].jawOpen])
	_ok(top["우"].mouthPucker > 0.45 and top["오"].mouthPucker > 0.30 and top["우"].mouthPucker > top["오"].mouthPucker and top["으"].mouthPucker < 0.02 and top["으"].mouthStretchLeft > 0.12, "우 and 오 round the lips (%.2f, %.2f), 으 draws them wide (%.2f)" % [top["우"].mouthPucker, top["오"].mouthPucker, top["으"].mouthStretchLeft])
	var still := 0.0
	for t: float in [0.2, 0.5, 4.2, 6.0]: for c: String in sp.at(t): if c != "meant": still = maxf(still, sp.at(t)[c])
	_ok(still < 0.01 and not sp.speaks(0.5) and sp.speaks(2.0) and not sp.speaks(4.2), "before and after the line the mouth is at rest (%.4f)" % still)
	var quick := Speech.new(FPS); quick.say("그러니까 내가 어제 말했잖아 거기 가지 말라고", 0.5, 3.4); var j := _largest(quick, 0.0, 4.0); var k := _largest(sp, 0.0, 4.5)
	_ok(maxf(j[0], k[0]) < 0.46, "nothing jumps, quick talk too: at most %.2f a picture (%s), %.2f with many closed lips (%s)" % [j[0], j[1], k[0], k[1]])
	var open := 0
	for f in range(12, 82): if quick.at(f / FPS).jawOpen > 0.15: open += 1
	_ok(open > 20 and open < 60, "quick talk opens and closes: open in %d of 70 pictures" % open)
	var times := [0.42, 0.63, 0.80, 1.42, 1.60, 1.83, 2.07]; var h := Speech.new(FPS); bad = h.say("반가워, 어디 가니", 10.0, 0.0, _voice(times, 2.6)); var off := 0.0
	if bad == "" and h.said.size() == times.size(): for i in times.size(): off = maxf(off, absf(h.said[i][1] - 10.0 - times[i]))
	_ok(bad == "" and h.said.size() == times.size() and off < 0.05, "the sound puts every syllable in its place, a pause too: at most %.0f ms off %s" % [off * 1000.0, bad])
	var again := Speech.new(FPS); again.say("반가워, 어디 가니", 10.0, 0.0, _voice(times, 2.6)); var same := true
	for f in range(230, 310): if again.at(f / FPS) != h.at(f / FPS): same = false
	_ok(same, "the same line twice is the same movement")
	var en := Speech.new(FPS); en.say("Mama, please move the big blue boat.", 0.0, 2.4); var shut := en._shapes.filter(func(s: Array) -> bool: return s[1] == "lips").size()
	_ok(en.said.size() >= 7 and en.said.size() <= 11 and shut == 7, "English: %d syllables, %d closed lips (7)" % [en.said.size(), shut])
	_ok(Speech.new().say("...", 0.0, 1.0) != "" and Speech.new().say("아", 0.0, 0.0) != "" and Speech.new().say("아", 0.0, 0.0, "res://no_such.wav") != "", "nothing to say, no end and no such sound are told")
	var nod := 0.0
	for f in range(20, 100): nod = maxf(nod, sp.head_at(f / FPS).length())
	_ok(nod > 1.0 and nod < 5.0, "the head goes along a little: at most %.1f degrees" % nod)
	print("[speech] FAILS=%d" % fails); quit(fails)

func _show(a: Dictionary) -> void:
	var sp := Speech.new(FPS); var bad := sp.say(a.text, 0.0, 0.0, a.sound)
	if bad != "": print("[speech] ", bad); quit(1); return
	print("[speech] ", " ".join(sp.said.map(func(q: Array) -> String: return "%s %.2f(%.1f)" % q)), "   not said: ", sp.skipped); quit()
