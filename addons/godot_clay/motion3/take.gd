extends RefCounted
## Take v3: what the compiler bakes and the player reads. Bone rotations are LOCAL quaternions of the rig's bones, the hips also carry a position; all in the
## character's placement frame (its base position and yaw), in metres, so moving or turning the character carries the take with it. Scene objects ride along
## in world space, one track per spec.objects key (a group: its root only): a switch bakes only vis and lvl; a follow entry holds on every frame; a carry
## marks the frames it is in hand (`hold`) and those it rides another body after its release (`world`). Plain packed arrays, so a take is saved as it is.
##   {schema, fps, frameCount, rig, bones, rot: 4 per bone per frame, hips: 3 per frame, objects: {id: {pos?, quat?, vis?, hold?, world?, lvl?}}, placement}
## Ported from CozyClay 3.3.10 src/motion3/take.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Free := preload("res://addons/godot_clay/motion3/free_motion.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const SCHEMA := "cozyclay.take.v3"

static func _track(m: Motion, id: String, spec: Dictionary) -> Dictionary:
	var F := m.frames.size(); var carried := Carried.is_carried(spec); var follows := Carried.is_follow(spec); var rides := carried or follows; var moves := not Carried.is_switch(spec); var named := rides or not moves or Free.is_free(spec); var out := {}
	var pos := PackedFloat32Array(); var quat := PackedFloat32Array(); var vis := PackedByteArray(); var hold := PackedByteArray(); var world := PackedByteArray(); var lvl := PackedFloat32Array(); var span: Array = Obj.span_of(m, spec) if carried else [0, 0]
	if moves: pos.resize(F * 3); quat.resize(F * 4); out.pos = pos; out.quat = quat
	if named and spec.get("visible"): vis.resize(F); out.vis = vis
	if rides: hold.resize(F); out.hold = hold
	if carried and Obj.rider_of(m, id) != "": world.resize(F); out.world = world
	if named and spec.get("level"): lvl.resize(F); out.lvl = lvl
	var shown: Variant = m.baked.get(spec.visible) if out.has("vis") else null; var level: Variant = m.baked.get(spec.level) if out.has("lvl") else null
	for f in F:
		var at := f + m.f0
		if out.has("vis"): vis[f] = 1 if shown != null and shown[at] > 0.5 else 0
		if out.has("lvl"): lvl[f] = clampf(level[at] if level != null else 1.0, 0.0, 4.0)
		if not moves: continue
		var o: Variant = Obj.root_pose_at(m, id, at)
		if o == null: continue
		var q := M.quat_from_mat(o.R); var p: Vector3 = o.pos
		for k in 3: pos[f * 3 + k] = p[k]
		quat[f * 4] = q.x; quat[f * 4 + 1] = q.y; quat[f * 4 + 2] = q.z; quat[f * 4 + 3] = q.w
		if rides: hold[f] = 1 if follows or (at >= span[0] and at <= span[1]) else 0
		if out.has("world"): world[f] = 1 if at > span[1] else 0
	# packed arrays are values: what was filled goes back in
	for row: Array in [["pos", pos], ["quat", quat], ["vis", vis], ["hold", hold], ["world", world], ["lvl", lvl]]: if out.has(row[0]): out[row[0]] = row[1]
	return out

## m: a compiled motion; placement {position, yaw} of the character; meta is added to the take.
static func bake(m: Motion, placement := {"position": [0.0, 0.0, 0.0], "yaw": 0.0}, meta := {}) -> Dictionary:
	var sk: Sk = m.sk; var F := m.frames.size(); var B := sk.names.size(); var rot := PackedFloat32Array(); var hips := PackedFloat32Array(); rot.resize(F * B * 4); hips.resize(F * 3)
	var back := M.ry(-float(placement.get("yaw", 0.0))); var base := M.v3(placement.position); var plain := base == Vector3.ZERO and back == Basis.IDENTITY; var objects := {}
	for f in F:
		var s: Sk.State = m.frames[f].s
		if not plain:
			var l := Sk.State.new(); l.P = s.P.duplicate(); l.R = s.R.duplicate(); s = l
			for i in s.P.size(): s.P[i] = back * (s.P[i] - base)
			for i in s.R.size(): s.R[i] = back * s.R[i]
		var local := sk.to_local(s)
		for b in B: var q: Quaternion = local.quats[b]; var i := (f * B + b) * 4; rot[i] = q.x; rot[i + 1] = q.y; rot[i + 2] = q.z; rot[i + 3] = q.w
		for k in 3: hips[f * 3 + k] = local.hips[k]
	var specs: Variant = m.spec.get("objects")
	if specs is Dictionary: for id: String in specs: if specs[id] is Dictionary: objects[id] = _track(m, id, specs[id])
	return {"schema": SCHEMA, "fps": m.fps, "frameCount": F, "rig": sk.model, "bones": sk.names.duplicate(), "rot": rot, "hips": hips, "objects": objects, "placement": placement}.merged(meta, true)

static func is_take(v: Variant) -> bool: return v is Dictionary and v.get("schema") == SCHEMA
static func frame_of(take: Dictionary, f: float) -> int: return clampi(roundi(f), 0, int(take.frameCount) - 1)
static func quat_at(take: Dictionary, f: int, b: int) -> Quaternion: var i: int = (f * take.bones.size() + b) * 4; var r: PackedFloat32Array = take.rot; return Quaternion(r[i], r[i + 1], r[i + 2], r[i + 3])
static func hips_at(take: Dictionary, f: int) -> Vector3: var h: PackedFloat32Array = take.hips; return Vector3(h[f * 3], h[f * 3 + 1], h[f * 3 + 2])

## The rig's own skeleton posed by a take's frame, in the placement frame.
static func pose(take: Dictionary, sk: Sk, f: int) -> Sk.State:
	var quats: Array[Quaternion] = []
	for n in sk.names: var b: int = take.bones.find(n); quats.append(quat_at(take, f, b) if b >= 0 else Quaternion.IDENTITY)
	return sk.fk(quats, hips_at(take, f))

## An object's track at frame f: {pos, quat, visible, level}, null where the take has none.
static func object_at(take: Dictionary, id: String, f: int) -> Dictionary:
	var t: Dictionary = take.objects[id]; var out := {"pos": null, "quat": null, "visible": null, "level": null}
	if t.has("pos"): out.pos = Vector3(t.pos[f * 3], t.pos[f * 3 + 1], t.pos[f * 3 + 2]); out.quat = Quaternion(t.quat[f * 4], t.quat[f * 4 + 1], t.quat[f * 4 + 2], t.quat[f * 4 + 3])
	if t.has("vis"): out.visible = t.vis[f] > 0
	if t.has("lvl"): out.level = t.lvl[f]
	return out
