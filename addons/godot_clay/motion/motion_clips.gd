extends RefCounted
## addons/godot_clay/motion/motion_clips.gd — the clip library: finds the downloaded animation files, opens them at run
## time and hands out clips baked for a figure's skeleton (motion_retarget.gd). License: AGPL-3.0-or-later (godot_clay).
##
## The files are not part of the addon: tools/fetch_anims.sh downloads them (CC0, see THIRD_PARTY.md) into
## <project>/assets_src/anim. Looked for in: the dirs given to setup(), the project setting godot_clay/anim_dir, the
## environment variable CLAY_ANIM_DIR, res://assets_src/anim. A missing file is not an error: its clips are just not
## there (has() is false) and the motion system plays its procedural layers on the rest pose.
## The files are read as data (GLTFDocument); nothing in them is run.

const Retarget := preload("res://addons/godot_clay/motion/motion_retarget.gd")
const CATALOG := "res://addons/godot_clay/motion/clips.json"

var catalog := {}            # clips.json
var dirs: PackedStringArray = []
var sources := {}            # source id -> { sk: Skeleton3D, map: BoneMap, player: AnimationPlayer, scene: Node } | { missing: true }
var baked := {}              # "<target key>|<clip>" -> bake() result + metrics
var notes: PackedStringArray = []


func _init(extra_dirs: Array = []) -> void:
	var txt := FileAccess.get_file_as_string(CATALOG)
	var parsed: Variant = JSON.parse_string(txt)
	catalog = parsed if parsed is Dictionary else {"sources": {}, "aliases": {}, "clips": {}}
	for d in extra_dirs:
		dirs.append(str(d))
	if ProjectSettings.has_setting("godot_clay/anim_dir"):
		dirs.append(str(ProjectSettings.get_setting("godot_clay/anim_dir")))
	if OS.has_environment("CLAY_ANIM_DIR"):
		dirs.append(OS.get_environment("CLAY_ANIM_DIR"))
	dirs.append(ProjectSettings.globalize_path("res://assets_src/anim"))


func free_sources() -> void:
	for id in sources:
		var s: Dictionary = sources[id]
		if s.has("scene") and is_instance_valid(s.scene):
			s.scene.free()
	sources.clear()


static func _find(node: Node, type: String) -> Node:
	if node.is_class(type):
		return node
	for c in node.get_children():
		var r := _find(c, type)
		if r != null:
			return r
	return null


func _source(id: String) -> Dictionary:
	if sources.has(id):
		return sources[id]
	var out := {"missing": true}
	var spec: Dictionary = catalog.sources.get(id, {})
	var file := ""
	for d in dirs:
		var f := d.path_join(str(spec.get("file", "")))
		if spec.has("file") and FileAccess.file_exists(f):
			file = f
			break
	if file == "":
		notes.append("clip source '%s' not found (bash tools/fetch_anims.sh downloads it)" % id)
	else:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var scene: Node = doc.generate_scene(state) if doc.append_from_file(file, state) == OK else null
		var sk := _find(scene, "Skeleton3D") as Skeleton3D if scene != null else null
		var player := _find(scene, "AnimationPlayer") as AnimationPlayer if scene != null else null
		if sk == null or player == null:
			notes.append("clip source '%s': %s has no skeleton with animations" % [id, file])
			if scene != null:
				scene.free()
		else:
			out = {"sk": sk, "map": Retarget.bone_map(sk), "player": player, "scene": scene, "file": file}
	sources[id] = out
	return out


## cue name -> the clip's own name ("" = unknown)
func resolve(name: String) -> String:
	var n: String = str(catalog.aliases.get(name, name))
	if catalog.clips.has(n):
		return n
	for id in catalog.sources:                # a clip of a source file that the catalogue does not list
		var s := _source(id)
		if not s.has("missing") and s.player.has_animation(n):
			return n
	return ""


func info(name: String) -> Dictionary:
	return catalog.clips.get(resolve(name), {})


func names() -> PackedStringArray:
	return PackedStringArray(catalog.clips.keys())


## Is the clip there to play (its source file downloaded)?
func has(name: String) -> bool:
	var n := resolve(name)
	if n == "":
		return false
	var e: Dictionary = catalog.clips.get(n, {})
	if e.has("src"):
		var s := _source(str(e.src))
		return not s.has("missing") and s.player.has_animation(n)
	return true


## The clip baked for a skeleton: motion_retarget.bake()'s dictionary plus
##   name, loop (catalogue), root_motion (bool), speed (m/s the feet walk at when it plays at 1x: looping gaits),
##   contact: { L, R: seconds at which that foot is furthest forward (lands) }.
## null when the clip is not there. target_key names the skeleton kind (one bake serves every figure of that model).
func clip(name: String, tgt: Skeleton3D, tgt_map: BoneMap, tgt_path: String, target_key: String) -> Variant:
	var n := resolve(name)
	if n == "":
		return null
	var key := target_key + "|" + n
	if baked.has(key):
		return baked[key]
	var e: Dictionary = catalog.clips.get(n, {})
	var src := {"missing": true}
	if e.has("src"):
		src = _source(str(e.src))
	else:
		for id in catalog.sources:
			if not _source(id).has("missing") and _source(id).player.has_animation(n):
				src = _source(id)
	if src.has("missing") or not src.player.has_animation(n):
		baked[key] = null
		return null
	var c: Dictionary = Retarget.bake(src.sk, src.map, src.player.get_animation(n), tgt, tgt_map, tgt_path)
	c["name"] = n
	c["loop"] = bool(e.get("loop", c.loop))
	c.anim.loop_mode = Animation.LOOP_LINEAR if c.loop else Animation.LOOP_NONE
	c["root_motion"] = c.root != null and str(e.get("root", "motion")) == "motion"
	_gait(c)
	baked[key] = c
	return c


# speed and foot contacts of a cycle, read off the baked feet (the clip plays on the spot: a standing foot slides back)
func _gait(c: Dictionary) -> void:
	var n: int = c.keys
	var lo := 1.0e9
	for s in ["L", "R"]:
		for p: Vector3 in c.feet[s]:
			lo = minf(lo, p.y)
	var sum := 0.0
	var cnt := 0
	var contact := {}
	for s in ["L", "R"]:
		var a: PackedVector3Array = c.feet[s]
		var best := 0
		for i in n - 1:
			if a[i].y < lo + 0.035 and a[i + 1].y < lo + 0.035:
				sum += (a[i].z - a[i + 1].z) / float(c.step)
				cnt += 1
			if a[i].z > a[best].z:
				best = i
		contact[s] = best * float(c.step)
	c["speed"] = maxf(sum / maxi(cnt, 1), 0.0)
	c["contact"] = contact
