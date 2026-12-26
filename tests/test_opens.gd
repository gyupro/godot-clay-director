extends SceneTree
## Every script opens in a project whose compiled part Godot itself has loaded, as it is once somebody opened the project in the editor: no name of ours is one of the library's.
## License: AGPL-3.0-or-later (godot_clay). godot --headless --path . -s res://tests/test_opens.gd
const LIBRARY := "res://addons/godot_clay/native/clay_rs.gdextension"
func _all(d: String, out: Array) -> void:
	for n in DirAccess.get_files_at(d): if n.ends_with(".gd"): out.append(d.path_join(n))
	for n in DirAccess.get_directories_at(d): if not n.begins_with(".") and not n.begins_with("_") and not n.begins_with("people_"): _all(d.path_join(n), out)
func _initialize() -> void:
	var fails := 0; var got := GDExtensionManager.load_extension(LIBRARY); print("[opens] library: ", "loaded" if got in [GDExtensionManager.LOAD_STATUS_OK, GDExtensionManager.LOAD_STATUS_ALREADY_LOADED] else "not here (%d): only the scripts are looked at" % got)
	var list := []; for d in ["res://addons", "res://demo", "res://tests"]: _all(d, list)
	for f: String in list:
		var s: GDScript = load(f)
		if s == null or not s.can_instantiate() and not s.is_abstract(): fails += 1; print("[opens] FAIL ", f)
	print("[opens] DONE fails=%d of %d scripts" % [fails, list.size()]); quit(1 if fails else 0)
