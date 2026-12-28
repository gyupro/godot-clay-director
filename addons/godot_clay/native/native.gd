extends RefCounted
## The slowest calculations of the movement and of the clay surface, compiled (native/clay_rs, Rust). Where the library is missing, was built for another version of these scripts, or
## CLAY_NATIVE=0 is set, core() is null and the same calculation runs in GDScript: slower, the same movement.   License: AGPL-3.0-or-later (godot_clay).
const LIBRARY := "res://addons/godot_clay/native/clay_rs.gdextension"
const VERSION := 3                    # raised with every change of what is handed over; native/clay_rs/src/lib.rs says the same
static var on := OS.get_environment("CLAY_NATIVE") != "0"
static var _core: Object = null
static var _asked := false

## The library takes the thread it is loaded on for Godot's main one, which often only waits while others make the takes: so it is loaded with this script (12 ms).
static func _static_init() -> void: if on and _on_main(): core()
static func _on_main() -> bool: return OS.get_thread_caller_id() == OS.get_main_thread_id()

## The compiled part, or null. Where this script itself was loaded on another thread, the scripts do the work until the main one has had time to load the library.
static func core() -> Object:
	if not on: return null
	if _asked: return _core
	if not _on_main(): core.call_deferred(); return null
	_core = _load(); _asked = true; return _core

static func _load() -> Object:
	if not ClassDB.class_exists(&"ClayNative"):
		if not _built(): return null
		var got := GDExtensionManager.load_extension(LIBRARY)
		if got != GDExtensionManager.LOAD_STATUS_OK and got != GDExtensionManager.LOAD_STATUS_ALREADY_LOADED or not ClassDB.class_exists(&"ClayNative"): return null
	var made: Object = ClassDB.instantiate(&"ClayNative"); return made if made != null and made.version() == VERSION else null

## Whether a library for this computer lies there: asking Godot for a missing one prints an error.
static func _built() -> bool:
	var f := ConfigFile.new(); if f.load(LIBRARY) != OK: return false
	for tags: String in f.get_section_keys("libraries"):
		if Array(tags.split(".")).all(func(t: String) -> bool: return OS.has_feature(t)): return FileAccess.file_exists(LIBRARY.get_base_dir().path_join(f.get_value("libraries", tags)))
	return false
