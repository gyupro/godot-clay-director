extends RefCounted
## The shots of a film on its clock: cards with a first and a last frame that never lie over each other; a gap between two belongs to nobody.
## Ported from CozyClay 3.3.10: src/cuts.js.   License: AGPL-3.0-or-later (godot_clay).
## A shot: {id, name, startFrame, endFrame (counted), cameraKeys: [{id, frame, framing: {pos: {x, y, z}, yaw, pitch, fovDeg, rollDeg?}, ease?}], camera (block.gd),
##  subjectIds?, targetModel?, optics?, review?}.  Every change answers a new list (the same one when nothing changes), or {error} for a name that is not in it.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Ids := preload("res://addons/godot_clay/shots/ids.gd")
const Block := preload("res://addons/godot_clay/shots/block.gd")
const LONG := 40          # frames of a new shot
const FAR := 1 << 53

static func _frame(v: Variant, other := 0) -> int: return JS.round_i(v) if JS.is_num(v) else other
static func _start(s: Dictionary) -> float: return s.startFrame
static func _sorted(shots: Array) -> Array: return JS.sorted_by(shots, _start)
## One key a frame, the later one of two, each inside lo..hi.
static func keys(list: Variant, lo := -FAR, hi := FAR) -> Array:
	var by := {}
	for key: Dictionary in Ids.normalize(list, "camera-key"):
		if not JS.is_num(key.get("frame")) or not JS.has_field(key, "framing"): continue
		var f := clampi(JS.round_i(key.frame), lo, hi); var framing: Variant = key.framing.duplicate() if key.framing is Dictionary else key.framing
		if framing is Dictionary and framing.get("pos") is Dictionary: framing["pos"] = framing.pos.duplicate()
		by[f] = {"id": key.id, "frame": f, "framing": framing}
		if key.has("ease"): by[f]["ease"] = key.ease
	return JS.sorted_by(by.values(), func(k: Dictionary) -> float: return k.frame)
static func _extras(shot: Dictionary) -> Dictionary:
	var out := {}
	if JS.list(shot.get("subjectIds")).size(): out["subjectIds"] = shot.subjectIds.duplicate()
	for k: String in ["optics", "review"]: if JS.has_field(shot, k): out[k] = shot[k].duplicate(true)
	return out
## The recorded aim and the frames on the rail after the shot begins `delta` frames later.
static func _rebased(camera: Variant, delta: int) -> Variant:
	if not JS.has_field(camera, "aimTake") or delta == 0: return camera
	var from: int = int(camera.aimTake.startFrame) - delta; var next: Dictionary = camera.duplicate(); next["aimTake"] = {"startFrame": maxi(0, from), "samples": camera.aimTake.samples.slice(maxi(0, -from))}
	if JS.field(camera.get("railFollow"), "mode") == "range": next["railFollow"] = camera.railFollow.merged({"startFrame": maxf(0.0, camera.railFollow.startFrame - delta), "endFrame": maxf(0.0, camera.railFollow.endFrame - delta)}, true)
	return Block.create(next)

static func create(name: Variant = "Shot", start: Variant = 0, end: Variant = null, camera_keys: Variant = [], camera: Variant = null) -> Dictionary:
	var a := maxi(0, _frame(start)); var b := maxi(a, _frame(end, a) if end != null else _frame(start) + LONG - 1)
	return {"id": Ids.make("shot"), "name": Rec.trim(name) if name is String and Rec.trim(name) != "" else "Shot", "startFrame": a, "endFrame": b, "cameraKeys": keys(camera_keys, a, b), "camera": Block.create(camera)}
## The place in the list of the shot that shows this frame, -1 in a gap.
static func index_at(shots: Variant, frame: Variant) -> int:
	if not shots is Array: return -1
	var f := maxi(0, _frame(frame)); var lo := 0; var hi: int = shots.size() - 1
	while lo <= hi:
		var mid := (lo + hi) / 2
		if f < shots[mid].startFrame: hi = mid - 1
		elif f > shots[mid].endFrame: lo = mid + 1
		else: return mid
	return -1
static func at(shots: Variant, frame: Variant) -> Variant: var i := index_at(shots, frame); return null if i < 0 else shots[i]
static func _over(shots: Array, a: int, b: int, but: Variant = null) -> bool: return shots.any(func(s: Dictionary) -> bool: return s.id != but and a <= s.endFrame and b >= s.startFrame)

## A shot cut in two at a frame, which begins the second one and gets a key there.
static func cut_at(shots: Variant, id: Variant, frame: Variant, framing: Variant) -> Variant:
	if not shots is Array or not JS.truthy(framing): return shots
	var i := Rec.index(shots, id)
	if i < 0: return Ids.unknown("shots", id)
	var from: Dictionary = shots[i]; var f := _frame(frame)
	if f <= from.startFrame or f > from.endFrame: return shots
	var first := from.merged({"endFrame": f - 1, "cameraKeys": keys(from.cameraKeys, int(from.startFrame), f - 1), "camera": Block.create(from.get("camera"))}, true)
	var before: Array = from.cameraKeys.filter(func(k: Dictionary) -> bool: return k.frame <= f); var key := {"id": Ids.make("camera-key"), "frame": f, "framing": framing}
	if before.size() and before[-1].has("ease"): key["ease"] = before[-1].ease
	var second := create("Shot %d" % (shots.size() + 1), f, from.endFrame, from.cameraKeys.filter(func(k: Dictionary) -> bool: return k.frame >= f) + [key], _rebased(from.get("camera"), f - int(from.startFrame)))
	second.merge(_extras(from), true); return shots.slice(0, i) + [first, second] + shots.slice(i + 1)
## A new shot at the frame, or in the free time after the shot that is there; the same list when there is none.
static func add_at(shots: Variant, frame: Variant, count: Variant, framing: Variant, long: Variant = LONG) -> Array:
	var list := JS.list(shots); var n := maxi(1, _frame(count, 1)); var f := clampi(_frame(frame), 0, n - 1); var inside := index_at(list, f); var most := maxi(1, _frame(long, LONG)); var end := 0
	if inside >= 0:
		f = _free(list, most, n, int(list[inside].endFrame) + 1); end = f + most - 1
		if f < 0: return list
	else:
		var next := n
		for s: Dictionary in list: if s.startFrame > f: next = int(s.startFrame); break
		end = mini(mini(n - 1, next - 1), f + most - 1)
		if end < f or _over(list, f, end): return list
	var own := [{"id": Ids.make("camera-key"), "frame": f, "framing": framing}] if JS.truthy(framing) else []; return _sorted(list + [create("Shot %d" % (list.size() + 1), f, end, own)])
static func _free(shots: Array, long: int, count: int, wish: int) -> int:
	for a: int in [wish, 0] + shots.map(func(s: Dictionary) -> int: return int(s.endFrame) + 1): if a >= 0 and a + long <= count and not _over(shots, a, a + long - 1): return a
	return -1
## The film grows by a shot at its end: {shots, frameCount}, null past `most` frames.
static func append_growing(shots: Variant, count: Variant, framing: Variant, most: int) -> Variant:
	var list := JS.list(shots); var f := _frame(count, 1)
	for s: Dictionary in list: f = maxi(f, int(s.endFrame) + 1)
	return null if f + LONG > most else {"shots": add_at(list, f, f + LONG, framing), "frameCount": f + LONG}
static func resize(shots: Array, id: Variant, edge: Variant, frame: Variant, count: Variant) -> Variant:
	var i := Rec.index(shots, id)
	if i < 0: return Ids.unknown("shots", id)
	if not edge in ["start", "end"]: return shots
	var s: Dictionary = shots[i]; var a := int(s.startFrame); var b := int(s.endFrame); var f := clampi(_frame(frame, a if edge == "start" else b), 0, maxi(1, _frame(count, 1)) - 1)
	if edge == "start": a = mini(f, b)
	else: b = maxi(f, a)
	if (a == s.startFrame and b == s.endFrame) or _over(shots, a, b, id): return shots
	return _sorted(Ids.update(shots, id, func(e: Dictionary) -> Dictionary: return e.merged({"startFrame": a, "endFrame": b, "camera": _rebased(e.get("camera"), a - int(e.startFrame)), "cameraKeys": keys(e.cameraKeys, a, b)}, true), "shots"))
static func remove(shots: Variant, id: Variant) -> Variant: return Ids.remove(shots, id, "shots")
static func rename(shots: Array, id: Variant, name: Variant) -> Variant:
	if Rec.index(shots, id) < 0: return Ids.unknown("shots", id)
	return shots if not name is String or Rec.trim(name) == "" else Ids.update(shots, id, func(s: Dictionary) -> Dictionary: return s.merged({"name": Rec.trim(name)}, true), "shots")
## The card with its keys to another time.
static func reorder(shots: Array, id: Variant, start: Variant, count: Variant) -> Variant:
	var i := Rec.index(shots, id)
	if i < 0: return Ids.unknown("shots", id)
	var s: Dictionary = shots[i]; var long: int = int(s.endFrame) - int(s.startFrame) + 1; var a := maxi(0, mini(maxi(1, _frame(count, 1)) - long, _frame(start, int(s.startFrame)))); var by: int = a - int(s.startFrame)
	if by == 0 or _over(shots, a, a + long - 1, id): return shots
	var moved: Array = s.cameraKeys.map(func(k: Dictionary) -> Dictionary: return k.merged({"frame": k.frame + by}, true)); return _sorted(Ids.update(shots, id, func(e: Dictionary) -> Dictionary: return e.merged({"startFrame": a, "endFrame": a + long - 1, "cameraKeys": keys(moved, a, a + long - 1)}, true), "shots"))
static func copy_of(shots: Array, id: Variant, count: Variant) -> Variant:
	var i := Rec.index(shots, id)
	if i < 0: return Ids.unknown("shots", id)
	var s: Dictionary = shots[i]; var long: int = int(s.endFrame) - int(s.startFrame) + 1; var a := _free(shots, long, maxi(1, _frame(count, 1)), int(s.endFrame) + 1)
	if a < 0: return shots
	var copy := create(s.name + " copy", a, a + long - 1, s.cameraKeys.map(func(k: Dictionary) -> Dictionary: return k.merged({"id": Ids.make("camera-key"), "frame": k.frame + a - s.startFrame}, true)), s.get("camera")); copy.merge(_extras(s), true); return _sorted(shots + [copy])
static func move_key(list: Array, id: Variant, frame: float) -> Variant:
	if Rec.index(list, id) < 0: return Ids.unknown("cameraKeys", id)
	if list.any(func(k: Dictionary) -> bool: return k.id != id and k.frame == frame): return list
	return JS.sorted_by(Ids.update(list, id, func(k: Dictionary) -> Dictionary: return k.merged({"frame": frame}, true), "cameraKeys"), func(k: Dictionary) -> float: return k.frame)
static func remove_key(list: Variant, id: Variant) -> Variant: return Ids.remove(list, id, "cameraKeys")
