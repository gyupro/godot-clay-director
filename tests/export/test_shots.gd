extends "res://tests/export/lib.gd"
## Records of shots and cameras, documents of every version and chains of cuts against CozyClay 3.3.10 (ref_shots.mjs).   License: AGPL-3.0-or-later (godot_clay).
const Block := preload("res://addons/godot_clay/shots/block.gd")
const Head := preload("res://addons/godot_clay/shots/rail_head.gd")
const Rail := preload("res://addons/godot_clay/shots/rail_schedule.gd")
const Timeline := preload("res://addons/godot_clay/shots/timeline.gd")
const Optics := preload("res://addons/godot_clay/shots/optics.gd")
const Review := preload("res://addons/godot_clay/shots/review.gd")
const Lens := preload("res://addons/godot_clay/shots/lens.gd")
const Cuts := preload("res://addons/godot_clay/shots/cuts.gd")
const Doc := preload("res://addons/godot_clay/shots/document.gd")

func _initialize() -> void:
	var ref := reference(); var j := Callable(Rec, "json")
	for i in ref.blocks.size():
		var r: Dictionary = ref.blocks[i]; letters("camera block", "%d" % i, j.call(Block.create(r.a)), r.made); letters("camera block", "%d patched" % i, j.call(Block.update(r.a, r.b)), r.next); letters("camera block", "%d bare" % i, j.call(Block.without_rail(r.a)), r.bare)
	for r: Array in ref.rolls: check("roll", str(r[0]), Block.roll(r[0]), r[1])
	for i in ref.heads.size():
		var r: Dictionary = ref.heads[i]; var head: Variant = r.cam.get("head"); var turn: Variant = Head.turn_at(r.cam.craneHeight, r.t); var w := "%d " % i
		check("rail head", w + "turn", turn, r.turn); check("rail head", w + "applied", Head.apply(r.sample, head, turn), r.applied, 1e-9, false); check("rail head", w + "from", Head.from_look(head, r.sample, r.look), r.from)
		check("rail head", w + "hand", Head.hand_turn({"camera": r.sample, "head": head}, r.position, r.look, r.left), r.hand); check("rail head", w + "view", Head.view_at(r.track, r.shot, {"length": r.length}, r.t), r.view)
		check("rail head", w + "shown", Head.shown_pitch(r.cam, 7.0), r.shown); check("rail head", w + "toggled", Head.toggle_follow(head, r.sample), r.toggled)
	for i in ref.rails.size():
		var r: Dictionary = ref.rails[i]; var s: Variant = Rail.resolve(r.r, r.points, r.count)
		var got := {"whole": Rail.whole(r.count), "anew": Rail.for_new_rail(r.r, r.count), "clamped": Rail.clamped(r.r, r.count), "moved": Rail.moved(r.r, r.delta, r.count), "resized": Rail.resized(r.r, r.edge, r.frame, r.count), "schedule": s, "active": Rail.active_at(s, r.frame), "owner": Rail.owner(r.follow, Rail.usable(r.points), s, r.frame)}
		for k: String in got: check("rail schedule", "%d %s of %s, %s frames" % [i, k, r.r, r.count], got[k], r[k])
	for i in ref.recorded.size(): var r: Dictionary = ref.recorded[i]; letters("recorded keys", "%d" % i, j.call(Timeline.recorded_keys(r.samples, r.startFrame, r.endFrame, r.rate)), r.want)
	for i in ref.optics.size():
		var r: Dictionary = ref.optics[i]; var o: Variant = Optics.repair(r.v); letters("optics", "%d" % i, j.call(o), r.want); check("optics", "%d far" % i, Optics.focus_distance(r.a, r.b), r.far)
		var f := Optics.frustum(r.fov, r.aspect, 0.05, o if o != null else {"shiftX": 0.0, "shiftY": 0.0}); var h: float = f.size          # as Godot builds a picture from the size and the offset of the near plane
		for k: Array in [[0, 0.1 / (h * r.aspect)], [1, 0.1 / h], [2, 2.0 * f.offset.x / (h * r.aspect)], [3, 2.0 * f.offset.y / h]]: seen("lens shift", "v", absf(k[1] - r.matrix[k[0]]), 2e-7 * maxf(1.0, absf(r.matrix[k[0]])), "%d.%d" % [i, k[0]])
	for i in ref.reviews.size():
		var r: Dictionary = ref.reviews[i]; var v: Variant = Review.repair(r.v, 10.0, 40.0); letters("review", "%d" % i, j.call(v), r.want); letters("review", "%d open" % i, j.call(Review.repair(r.v)), r.open); letters("review", "%d on" % i, j.call(Review.at(v, r.f)), r.on)
	for r: Array in ref.codes: letters("timecode", str(r), Review.timecode(r[0], r[1]), r[2])
	for r: Dictionary in ref.lenses: check("lens", str(r), {"height": Lens.used_height(r.id, r.aspect), "focal": Lens.fov_to_mm(r.fov, r.id, r.aspect), "angle": Lens.mm_to_fov(r.mm, r.id, r.aspect), "prime": Lens.nearest_prime(r.fov, r.id, r.aspect)}, {"height": r.height, "focal": r.focal, "angle": r.angle, "prime": r.prime}, 1e-12 * maxf(1.0, r.focal))
	for r: Array in ref.aspects: check("lens", str(r[0]), Lens.aspect_ratio(r[0]), r[1])
	for r: Dictionary in ref.fits: check("frame", str(r.rect), Lens.fit(r.rect, r.aspect), r.want)
	for r: Dictionary in ref.guides: check("frame", r.m, Lens.guide(r.m), r.want); letters("frame", r.m + " next", Lens.next_guide(r.m), r.next)
	for i in ref.lensed.size(): var r: Dictionary = ref.lensed[i]; letters("shot's lens", "%d" % i, j.call(Doc.with_lens(r.s, r.f, r.fov, r.mm)), r.want)
	for r: Array in ref.clock: check("clock", str(r[0]), Timeline.from_old(r[0]), r[1])
	for i in ref.extents.size():
		var r: Dictionary = ref.extents[i]; var e := Timeline.extent(r.people, r.active, r.motion, r.extra); check("length", "%d" % i, e, r.extent); check("length", "%d span" % i, Timeline.span(e, r.shots, r.now), r.span)
		letters("length", "%d moved" % i, j.call(Timeline.follow_take(r.shots.filter(func(s: Variant) -> bool: return JS.truthy(s)), r.end, r.to)), r.moved)
	for i in ref.notes.size():
		var r: Dictionary = ref.notes[i]; check("notes", "%d range" % i, Timeline.note_range(r.f, r.a, r.b, r.count), r.range); letters("notes", "%d made" % i, j.call(Timeline.note("n", r.f, r.count)), r.made); letters("notes", "%d kept" % i, j.call(Timeline.notes(r.list)), r.kept); check("notes", "%d stills" % i, Timeline.note_stills(int(r.still), r.count), r.stills)
	for i in ref.canon.size():
		var r: Dictionary = ref.canon[i]; var used := {}
		for k: String in r.used: used[k] = true
		letters("names", "%d" % i, j.call(Ids.normalize(r.list, "thing", used)), r.want)
	for i in ref.documents.size():
		var r: Dictionary = ref.documents[i]; count_ids(); letters("document", "%d %s" % [i, r.raw.left(60)], j.call(Doc.read(r.raw)), r.want)
		if r.text != null: letters("document", "%d written" % i, Doc.dump(JS.parse(r.raw)), r.text)
	for i in ref.chains.size(): _chain(i, ref.chains[i])
	Ids.maker = Callable()          # a function that outlives its script ends Godot with a crash
	finish("shots")

func _chain(n: int, r: Dictionary) -> void:
	count_ids(); var state: Variant = JS.parse(r.first)
	for k in r.steps.size():
		var s: Dictionary = r.steps[k]; var one: Dictionary = state[int(s.index)] if s.index >= 0 else {}; var keys: Array = one.get("cameraKeys", []); var got: Variant; var before: String = Rec.json(state)
		match s.op:
			"cut": got = Cuts.cut_at(state, s.who, s.f, s.framing)
			"add": got = Cuts.add_at(state, s.f, s.frames, s.framing, s.get("long", Cuts.LONG))
			"grow": got = Cuts.append_growing(state, s.frames, s.framing, 900)
			"resize": got = Cuts.resize(state, s.who, s.edge, s.f, s.frames)
			"remove": got = Cuts.remove(state, s.who)
			"rename": got = Cuts.rename(state, s.who, s.name)
			"reorder": got = Cuts.reorder(state, s.who, s.f, s.frames)
			"duplicate": got = Cuts.copy_of(state, s.who, s.frames)
			"moveKey": got = Cuts.move_key(keys, s.keyId, s.to)
			"removeKey": got = Cuts.remove_key(keys, s.keyId)
			"at": got = Cuts.index_at(state, s.f)
		letters("cuts", "%d.%d %s" % [n, k, s.op], Rec.json(got), r.seen[k]); letters("cuts leave the old", "%d.%d %s" % [n, k, s.op], Rec.json(state), before)
		if s.op == "grow" and got != null: state = got.shots
		elif got is Array and not s.op.ends_with("Key"): state = got
		if worst.cuts.bad.size(): return
