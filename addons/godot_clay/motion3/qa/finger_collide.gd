extends RefCounted
## COLLIDE for the fingers: their phalanx capsules against the scene bodies, as "fingers_<k> x <id>"; on a top they are on the ground.
## Ported from CozyClay 3.3.10 src/motion3/qa/finger-collide.js (AGPL-3.0-or-later).

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Floor := preload("res://addons/godot_clay/motion3/qa/floor.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const TOP := 0.7

static func finger_collide(sk: Sk, s: Sk.State, f: int, spheres: Array, limits: Dictionary, allowed: Callable, push: Callable, packed := PackedVector3Array()) -> void:
	if spheres.is_empty(): return
	var core := Floor.core_skin(sk, Floor.COARSE)
	if core:
		var boxes := packed if packed.size() else Ground.pack(spheres); var by: PackedInt32Array = core.hands_by(s.P, boxes)
		for at in range(0, by.size(), 2):
			var k: String = ["l", "r"][by[at]]; var id: String = spheres[by[at + 1]].id; var own: Variant = allowed.call("fingers_" + k, id)
			if own == null: own = allowed.call("hand_" + k, id)
			var got: PackedFloat64Array = core.fingers_in(s.P, boxes, by[at], by[at + 1], own if own != null else NAN, limits.allow, limits.groundAllow)
			if got[0] > 0: push.call("COLLIDE", "fingers_%s x %s" % [k, id], f, got[1], got[2])
		return
	for side: String in ["Left", "Right"]:
		var caps := G.finger_capsules(sk, s, side)
		if caps.is_empty(): continue
		var k := "l" if side == "Left" else "r"; var wrist := s.P[sk.index[side + "Hand"]]; var reach := 0.0
		for c: Array in caps: reach = maxf(reach, (c[2] - wrist).length() + c[3])
		for b: Dictionary in spheres:
			if (wrist - b.c).length() - b.r > reach: continue
			var own: Variant = allowed.call("fingers_" + k, b.id)
			if own == null: own = allowed.call("hand_" + k, b.id)
			var excess := -INF; var worst := 0.0; var limit := 0.0
			for c: Array in caps: for p in G.seg_points(c[1], c[2], 4):
				var depth: float = c[3] - G.sd_box(p, b.box)
				if depth <= 0: continue
				var most: float = own if own != null else limits.groundAllow if G.box_normal(p, b.box).y > TOP else limits.allow
				if depth - most > excess: excess = depth - most; worst = depth; limit = most
			if excess > 0: push.call("COLLIDE", "fingers_%s x %s" % [k, b.id], f, worst, limit)
