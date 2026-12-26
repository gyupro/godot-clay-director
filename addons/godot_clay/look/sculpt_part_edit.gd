extends RefCounted
## One part of a sculpt moved, turned or made larger where it stands in the world, as an edit of its recipe. A mirrored copy is changed through the part it mirrors.
## Ported from CozyClay 3.3.10: src/sculpt-part-edit.js.      License: AGPL-3.0-or-later (godot_clay).
## selected: {partId, mirrored?}. local: {position, rotation (degrees), scale?} in the frame the part's own numbers are written in. world: the thing's matrix, 16 numbers.
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Recipe := preload("res://addons/godot_clay/stage/recipe.gd")
const SAME := 1e-4

static func _reflect(l: Dictionary) -> Dictionary: return {"position": [-l.position[0], l.position[1], l.position[2]], "rotation": [l.rotation[0], -l.rotation[1], -l.rotation[2]]}
static func _wrap(deg: float) -> float: var out := fmod(fmod(deg + 180.0, 360.0) + 360.0, 360.0) - 180.0; return 180.0 if out == -180.0 else out
static func _find(rows: Array, id: Variant) -> Variant: var hit := rows.filter(func(r: Dictionary) -> bool: return r.id == id); return hit[0] if hit.size() else null
## Where the part is drawn: {meshId, parent (16 numbers), position, rotation, size}; null when there is none to take hold of.
static func frame(recipe: Variant, selected: Variant) -> Variant:
	if not JS.has_field(recipe, "parts") or not JS.has_field(selected, "partId"): return null
	var own: Variant = _find(recipe.parts, selected.partId); if own != null and own.has("op"): return null
	var drawn := Recipe.expand(recipe); var id: String = selected.partId + (Recipe.MIRROR if JS.has_field(selected, "mirrored") else ""); var row: Variant = _find(drawn, id); if row == null: return null
	return {"meshId": id, "parent": _find(drawn, row.parent).matrix if row.has("parent") else M4.IDENTITY.duplicate(), "position": row.position.duplicate(), "rotation": row.rotation.duplicate(), "size": row.size.duplicate()}
static func _matrix(l: Dictionary) -> Array: var r: Array = l.rotation; return M4.compose(l.position, M4.quat_euler(r[0] * M4.DEG, r[1] * M4.DEG, r[2] * M4.DEG), l.get("scale", [1.0, 1.0, 1.0]))
static func world_matrix(world: Array, f: Dictionary, local: Variant = null) -> Array: return M4.mul(M4.mul(world, f.parent), _matrix(local if local != null else {"position": f.position, "rotation": f.rotation}))
static func local_from_world(world: Array, f: Dictionary, at: Array) -> Dictionary:
	var d := M4.decompose(M4.mul(M4.inverse(M4.mul(world, f.parent)), at)); return {"position": d[0], "rotation": M4.euler_quat(d[1]).map(func(v: float) -> float: return v / M4.DEG), "scale": d[2]}
## The same scale along every axis: that of the axis which moved farthest from 1.
static func uniform_scale(scale: Array) -> Array:
	var lead := 1.0; for v: float in scale: if absf(v - 1.0) > absf(lead - 1.0): lead = v
	return [lead, lead, lead]
## The edit {set, position?, rotation?, size?} with only what changed, or null when nothing did.
static func edit(recipe: Dictionary, selected: Dictionary, local: Dictionary) -> Variant:
	var f: Variant = frame(recipe, selected); if f == null: return null
	var other := JS.has_field(selected, "mirrored"); var moved := _reflect(local) if other else local; var own: Dictionary = _reflect(f) if other else f; var out := {"set": selected.partId}; var scale: Array = local.get("scale", [1.0, 1.0, 1.0])
	var position: Array = moved.position.map(Rec.tidy); if range(3).any(func(k: int) -> bool: return absf(position[k] - own.position[k]) >= SAME): out.position = position
	var rotation: Array = moved.rotation.map(func(v: float) -> float: return Rec.tidy(_wrap(v))); if range(3).any(func(k: int) -> bool: return absf(_wrap(rotation[k] - own.rotation[k])) >= SAME): out.rotation = rotation
	var size := range(3).map(func(k: int) -> float: return Rec.tidy(f.size[k] * scale[k])); if range(3).any(func(k: int) -> bool: return absf(size[k] - f.size[k]) >= SAME): out.size = size
	return out if out.size() > 1 else null
## While it is being dragged: every drawn part's matrix after the edit and how much larger the edited one is, {id: {matrix, ratio}}, without building it again.
static func preview(recipe: Dictionary, change: Variant) -> Dictionary:
	var parts: Array = recipe.parts.map(func(p: Dictionary) -> Dictionary: return p.merged(change, true) if change != null and p.id == change.get("set") else p); var sizes := {}; for p: Dictionary in recipe.parts: sizes[p.id] = p.size
	var out := {}; for row: Dictionary in Recipe.expand(recipe.merged({"parts": parts}, true)): var before: Array = sizes.get(row.id.trim_suffix(Recipe.MIRROR), row.size); out[row.id] = {"matrix": row.matrix, "ratio": range(3).map(func(k: int) -> float: return row.size[k] / before[k] if before[k] else 1.0)}
	return out
