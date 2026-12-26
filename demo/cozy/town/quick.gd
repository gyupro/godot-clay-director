extends "res://demo/cozy/kit/town.gd"
## The kit's set builder for large sets. A stage command looks at every thing that is there already, so the two hundredth costs two seconds; here each command sees only the thing it is about (and what that hangs under).
## License: AGPL-3.0-or-later (godot_clay).
##   var big := Quick.new(); big.house(..); big.give(s)
var _place := {}                       # id: place in scene.objects

func run(id: String, args := {}, quiet := false) -> Dictionary:
	if not id in ["object.add", "object.sculpt", "object.set"]: var whole := super(id, args, quiet); _index(); return whole
	var few := {"id": "few", "objects": [], "stage": {}, "characters": []}
	if id == "object.set":
		_index_new(); few.objects = [scene.objects[_place[args.id]]]; var up: Variant = args.set.get("parent", few.objects[0].get("parent"))
		while up is String and _place.has(up): few.objects.append(scene.objects[_place[up]]); up = few.objects[-1].get("parent")
	var all: Dictionary = scene; scene = few; var out := super(id, args, quiet); few = scene; scene = all
	if not out.ok: return out
	if id == "object.set": for o: Dictionary in few.objects: scene.objects[_place[o.id]] = o
	else: scene.objects.append_array(few.objects)
	return out
func _index() -> void:
	_place.clear(); for i in scene.objects.size(): _place[scene.objects[i].id] = i
func _index_new() -> void: if _place.size() != scene.objects.size() or not _place.has(scene.objects[-1].id): _index()
## Hands everything over to the set of a film.
func give(s) -> void: s.scene.objects.append_array(scene.objects); s._ids.merge(_ids, true); s.said.append_array(said)
