extends RefCounted
## addons/godot_clay/edit/edit_pick.gd — 3D viewport ray picking and drag-plane math for objects and characters.
## Pure math on scene records and camera parameters so headless tests and the live window pick identically.
## License: AGPL-3.0-or-later (godot_clay).

const Things := preload("res://addons/godot_clay/stage/things.gd")
const Travel := preload("res://addons/godot_clay/stage/travel.gd")
const Attach := preload("res://addons/godot_clay/stage/attach.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")


## Builds a world-space ray `{origin: Vector3, dir: Vector3}` from normalized screen `uv` in [0..1]x[0..1].
## `cam`: `{pos: [x,y,z], look_at: [x,y,z], fov: deg, aspect: w/h}`.
static func ray_from_uv(uv: Vector2, cam: Dictionary) -> Dictionary:
	var p_arr: Array = cam.get("pos", [0.0, 1.6, 5.0])
	var t_arr: Array = cam.get("look_at", [0.0, 0.8, 0.0])
	var origin := Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
	var target := Vector3(float(t_arr[0]), float(t_arr[1]), float(t_arr[2]))
	var fwd := (target - origin).normalized()
	if fwd.length() < 1e-5:
		fwd = Vector3.FORWARD
	var up_ref := Vector3.UP if absf(fwd.y) < 0.999 else Vector3.FORWARD
	var right := fwd.cross(up_ref).normalized()
	var up := right.cross(fwd).normalized()
	var fov_rad := deg_to_rad(clampf(float(cam.get("fov", 35.0)), 5.0, 140.0))
	var aspect := maxf(float(cam.get("aspect", 16.0 / 9.0)), 0.1)
	var half_h := tan(fov_rad * 0.5)
	var half_w := half_h * aspect
	var ndc_x := (uv.x - 0.5) * 2.0
	var ndc_y := (0.5 - uv.y) * 2.0
	var dir := (fwd + right * (ndc_x * half_w) + up * (ndc_y * half_h)).normalized()
	return {"origin": origin, "dir": dir}


## Projects a 3D world point to `{uv: Vector2, depth: float, in_front: bool}` for `cam`.
static func project_point(world_pt: Vector3, cam: Dictionary) -> Dictionary:
	var p_arr: Array = cam.get("pos", [0.0, 1.6, 5.0])
	var t_arr: Array = cam.get("look_at", [0.0, 0.8, 0.0])
	var origin := Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
	var target := Vector3(float(t_arr[0]), float(t_arr[1]), float(t_arr[2]))
	var fwd := (target - origin).normalized()
	if fwd.length() < 1e-5:
		fwd = Vector3.FORWARD
	var up_ref := Vector3.UP if absf(fwd.y) < 0.999 else Vector3.FORWARD
	var right := fwd.cross(up_ref).normalized()
	var up := right.cross(fwd).normalized()
	var rel := world_pt - origin
	var depth := rel.dot(fwd)
	if depth <= 0.02:
		return {"uv": Vector2(-1.0, -1.0), "depth": depth, "in_front": false}
	var fov_rad := deg_to_rad(clampf(float(cam.get("fov", 35.0)), 5.0, 140.0))
	var aspect := maxf(float(cam.get("aspect", 16.0 / 9.0)), 0.1)
	var half_h := tan(fov_rad * 0.5)
	var half_w := half_h * aspect
	var u := 0.5 + 0.5 * (rel.dot(right) / (depth * half_w))
	var v := 0.5 - 0.5 * (rel.dot(up) / (depth * half_h))
	return {"uv": Vector2(u, v), "depth": depth, "in_front": true}


## Picks the nearest visible object or character intersected by the screen `uv` ray at `frame`.
static func pick(scene: Dictionary, take: Dictionary, frame: float, uv: Vector2, cam: Dictionary) -> Dictionary:
	var ray := ray_from_uv(uv, cam)
	var ro: Vector3 = ray.origin
	var rd: Vector3 = ray.dir
	var objects: Array = scene.get("objects", [])
	var characters: Array = scene.get("characters", [])
	var things_map := Travel.by_id(objects)
	var best_t := INF
	var best := {}

	for o: Dictionary in objects:
		if Things.is_hidden(o, things_map, characters) or not Travel.shown(o.id, frame, take, things_map):
			continue
		var xf := _object_transform(things_map, o, frame, take)
		var box := _local_aabb(o)
		var t := _ray_obb(ro, rd, xf, box)
		if t >= 0.0 and t < best_t:
			best_t = t
			var hit := ro + rd * t
			var c := xf * (box.position + box.size * 0.5)
			best = {
				"id": str(o.id),
				"kind": "object",
				"renderer": str(o.get("renderer", "cube")),
				"distance": snappedf(t, 0.0001),
				"hit_world": [snappedf(hit.x, 0.0001), snappedf(hit.y, 0.0001), snappedf(hit.z, 0.0001)],
				"center_world": [snappedf(c.x, 0.0001), snappedf(c.y, 0.0001), snappedf(c.z, 0.0001)],
			}

	for c_raw: Variant in characters:
		if not (c_raw is Dictionary) or bool(c_raw.get("hidden", false)):
			continue
		var cid := str(c_raw.get("id", ""))
		if cid == "":
			continue
		var s := maxf(float(c_raw.get("body", c_raw.get("scale", 1.0))), 0.1)
		var pos := Vector3(float(c_raw.get("x", 0.0)), float(c_raw.get("y", 0.0)), float(c_raw.get("z", 0.0)))
		var yaw := deg_to_rad(float(c_raw.get("rot", c_raw.get("yaw", 0.0))))
		var xf_c := Transform3D(Basis(Vector3.UP, yaw), pos)
		var char_box := AABB(Vector3(-0.32 * s, 0.0, -0.24 * s), Vector3(0.64 * s, 1.74 * s, 0.48 * s))
		var tc := _ray_obb(ro, rd, xf_c, char_box)
		if tc >= 0.0 and tc < best_t:
			best_t = tc
			var hit_c := ro + rd * tc
			var mid_c := pos + Vector3(0.0, 0.87 * s, 0.0)
			best = {
				"id": cid,
				"kind": "character",
				"renderer": str(c_raw.get("model", "x-bot-tpose")),
				"distance": snappedf(tc, 0.0001),
				"hit_world": [snappedf(hit_c.x, 0.0001), snappedf(hit_c.y, 0.0001), snappedf(hit_c.z, 0.0001)],
				"center_world": [snappedf(mid_c.x, 0.0001), snappedf(mid_c.y, 0.0001), snappedf(mid_c.z, 0.0001)],
			}
	return best


static func _object_transform(things_map: Dictionary, o: Dictionary, frame: float, take: Dictionary) -> Transform3D:
	var m := Travel.matrix_at(things_map, o.id, frame, take)
	if m.is_empty():
		m = Travel.authored(o)
	if o.get("attach") != null:
		m = Travel.authored(o)
	return M4.to_transform(m)


static func _local_aabb(o: Dictionary) -> AABB:
	var foot: Variant = o.get("footprint", {})
	var w := maxf(float(foot.get("width", 0.4)) if foot is Dictionary else 0.4, 0.24)
	var d := maxf(float(foot.get("depth", 0.4)) if foot is Dictionary else 0.4, 0.24)
	var h := maxf(float(o.get("height", 0.4)), 0.12)
	if str(o.get("renderer", "")) == "plane":
		return AABB(Vector3(-w * 0.5, -0.03, -d * 0.5), Vector3(w, 0.06, d))
	if str(o.get("renderer", "")) in ["light", "empty", "effect"]:
		return AABB(Vector3(-0.2, -0.2, -0.2), Vector3(0.4, 0.4, 0.4))
	return AABB(Vector3(-w * 0.5, 0.0, -d * 0.5), Vector3(w, h, d))


static func _ray_obb(ray_origin: Vector3, ray_dir: Vector3, xf: Transform3D, box: AABB) -> float:
	var inv := xf.affine_inverse()
	var lo := inv * ray_origin
	var ld := (inv.basis * ray_dir)
	var bmin := box.position
	var bmax := box.position + box.size
	var tmin := 0.0
	var tmax := INF
	for axis in 3:
		var o_a := lo[axis]
		var d_a := ld[axis]
		if absf(d_a) < 1e-7:
			if o_a < bmin[axis] or o_a > bmax[axis]:
				return -1.0
		else:
			var t1 := (bmin[axis] - o_a) / d_a
			var t2 := (bmax[axis] - o_a) / d_a
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return -1.0
	return tmin if tmax >= 0.0 else -1.0


## Intersects a ray with a plane through `plane_pt` with `plane_normal`; returns Vector3 or null.
static func plane_hit(ray_origin: Vector3, ray_dir: Vector3, plane_pt: Vector3, plane_normal: Vector3) -> Variant:
	var denom := ray_dir.dot(plane_normal)
	if absf(denom) < 1e-5:
		return null
	var t := (plane_pt - ray_origin).dot(plane_normal) / denom
	if t < 0.0:
		return null
	return ray_origin + ray_dir * t


static func yaw_delta_deg(pivot: Vector3, start_hit: Vector3, cur_hit: Vector3) -> float:
	var a := Vector2(start_hit.x - pivot.x, start_hit.z - pivot.z)
	var b := Vector2(cur_hit.x - pivot.x, cur_hit.z - pivot.z)
	if a.length() < 1e-4 or b.length() < 1e-4:
		return 0.0
	return rad_to_deg(atan2(b.x, b.y) - atan2(a.x, a.y))


static func scale_ratio(pivot: Vector3, start_hit: Vector3, cur_hit: Vector3) -> float:
	var d0 := maxf(Vector2(start_hit.x - pivot.x, start_hit.z - pivot.z).length(), 0.08)
	var d1 := maxf(Vector2(cur_hit.x - pivot.x, cur_hit.z - pivot.z).length(), 0.02)
	return clampf(d1 / d0, 0.1, 10.0)
