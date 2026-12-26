extends "res://tests/motion3/lib.gd"
## views.gd against CozyClay 3.3.10: every camera of random check sheets (eye, target, turn, lens), where a riding one stands on each frame, the paths of the
## trails, the middles for the sight lines, what a point becomes in the picture, and the view that is added so that depth shows.
##   godot --headless --path . -s res://tests/motion3/test_views.gd -- ref=out/test/motion3/views.json       License: AGPL-3.0-or-later (godot_clay).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Views := preload("res://addons/godot_clay/motion3/views.gd")
const Pipe := preload("res://addons/godot_clay/motion3/pipeline.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
var takes := []; var made := []

static func vec(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
func near(group: String, a: Variant, b: Variant, what: String, tol := 1e-4) -> void:
	if a == null or b == null: seen(group, "v", 0.0 if a == b else 1.0, 0.5, what + (" is there" if a != null else " is missing" if b != null else "")); return
	seen(group, "p", (vec(a) - vec(b)).length(), tol, what)
func work(i: int) -> void: made[i] = Pipe.compile_spec(JS.parse(takes[i].spec), Rigs.skeleton_at(takes[i].rig, 1.0), Scene.from_json(JS.parse(takes[i].scene)))

func camera(what: String, got: Dictionary, want: Dictionary) -> void:
	for k: String in ["eye", "target"]: near("cameras", got[k], want[k], "%s %s" % [what, k])
	for k: String in ["right", "up", "back"]: for i in 3: seen("cameras", "r", absf(got[k][i] - want[k][i]), 1e-4, "%s %s" % [what, k])
	var q: Array = got.quaternion; var w: Array = want.quaternion; var same := absf(q[0] * w[0] + q[1] * w[1] + q[2] * w[2] + q[3] * w[3]); seen("cameras", "v", rad_to_deg(2.0 * acos(minf(1.0, same))), 0.01, what + " turn in degrees")
	seen("cameras", "v", absf(got.fovDeg - want.fovDeg), 0.0101, what + " lens"); if absf(got.fovDeg - want.fovDeg) > 1e-6: print("[m3 views] %s: a lens of %s, %s in the original: on the edge of its two decimals" % [what, got.fovDeg, want.fovDeg])
	seen("cameras", "v", 0.0 if got.name == want.name and is_equal_approx(got.aspect, want.aspect) and got.has("ride") == want.has("ride") else 1.0, 0.5, what + " name, aspect or whether it rides")
	for f: String in want.get("ride", {}): near("cameras", got.get("ride", {}).get(int(f)), want.ride[f], "%s rides f%s" % [what, f])

func sheet(name: String, m: Object, a: Dictionary) -> void:
	var paths := range(a.trails.size()).map(func(i: int) -> Dictionary: return {"ref": a.trails[i], "points": Views.trail_points(m, a.trails[i], a.span[0], a.span[1])})
	for i in paths.size():
		var got: Array = paths[i].points; var want: Array = a.paths[i]; seen("trails", "v", 0.0 if got.map(func(q: Dictionary) -> int: return q.f) == want.map(func(q: Dictionary) -> int: return int(q.f)) else 1.0, 0.5, "%s %s frames" % [name, a.trails[i]])
		for k in mini(got.size(), want.size()): near("trails", got[k].p, want[k].p, "%s %s f%d" % [name, a.trails[i], want[k].f])
	var cams := Views.view_cameras(m, a.views, a.frames, a.focus, paths, a.aspect); seen("cameras", "v", absf(cams.size() - a.cams.size()), 0.0, name + " how many")
	for i in mini(cams.size(), a.cams.size()): camera("%s %s" % [name, a.views[i]], cams[i], a.cams[i])
	var own := Views.focus_points(m, int(a.frames[0]), a.focus); seen("focus", "v", 0.0 if own.map(func(w: Dictionary) -> Array: return w.own) == a.own.map(func(w: Dictionary) -> Array: return w.own) else 1.0, 0.5, "%s bodies of %s" % [name, a.focus])
	for i in mini(own.size(), a.own.size()): seen("focus", "p", (own[i].p - vec(a.own[i].p)).length(), 1e-4, "%s %s" % [name, a.focus])
	for i in mini(a.at.size(), cams.size()): for k in a.frames.size():
		var cam := Views.camera_at(cams[i], int(a.frames[k])); var want: Dictionary = a.at[i][k]; near("on a frame", cam.eye, want.eye, name + " eye"); near("on a frame", cam.target, want.target, name + " target"); var there := Views.pose(cam).affine_inverse()
		for n in a.points.size():
			# through the original's own camera: what the two cameras differ by is seen above
			var spot: Variant = want.spots[n]; var at: Variant = Views.project_point(a.cams[i].merged(want, true), a.points[n], 320, 180); var what := "%s f%d point %d" % [name, a.frames[k], n]
			if at == null or spot == null: seen("picture", "v", 0.0 if at == spot else 1.0, 0.5, what + " behind the camera")
			else: seen("picture", "v", Vector2(at[0] - spot[0], at[1] - spot[1]).length(), 0.001, what + " in pixels")
			at = Views.project_point(cam, a.points[n], 320, 180); if at == null: continue
			var on: Vector3 = there * vec(a.points[n]); var tan_v := tan(deg_to_rad(cam.fovDeg / 2.0)); var lens := Vector2((on.x / (-on.z * tan_v * cam.aspect) + 1.0) * 160.0, (on.y / (-on.z * tan_v) + 1.0) * 90.0); seen("ours", "v", lens.distance_to(Vector2(at[0], at[1])), 0.05 / minf(1.0, -on.z), what + ": pose() and fovDeg give another picture")

func _init() -> void:
	var t0 := Time.get_ticks_msec(); var d: Dictionary = load_json(arg("ref")); takes = d.takes; made.resize(takes.size()); for rig: String in ["x-bot-tpose", "y-bot-tpose"]: Rigs.skeleton_at(rig, 1.0)
	for c: Dictionary in d.depth: seen("depth", "v", 0.0 if JS.json(Views.depth_views(c.views)) == c.text else 1.0, 0.5, "%s %s want %s" % [c.views, JS.json(Views.depth_views(c.views)), c.text])
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, takes.size(), threads(), true)); print("[m3 views] %.1f s  takes compiled" % ((Time.get_ticks_msec() - t0) / 1000.0)); t0 = Time.get_ticks_msec(); var asks := 0
	for i in takes.size():
		if made[i].has("error"): seen("cameras", "v", 1.0, 0.5, "%s %s" % [takes[i].name, made[i].error.left(300)]); continue
		for k in takes[i].asks.size(): sheet("%s %d" % [takes[i].name, k], made[i].motion, takes[i].asks[k]); asks += 1
	print("[m3 views] %.1f s  %d sheets" % [(Time.get_ticks_msec() - t0) / 1000.0, asks]); var m: Object = made[0].motion
	for w: Array in [[["front", "top"], true], [["frnt"], false], [[], false], ["front", false], [["front", 3], false], [null, false]]: seen("ours", "v", 0.0 if (Views.wrong(w[0]) == "") == w[1] else 1.0, 0.5, "%s: %s" % [w[0], Views.wrong(w[0])])
	seen("ours", "v", Views.view_cameras(m, ["front"], []).size() + Views.view_cameras(m, [], [0]).size(), 0.0, "no frames or no views, no cameras"); print("[m3 views] ", Views.wrong(["frnt"]))
	done("m3 views")
