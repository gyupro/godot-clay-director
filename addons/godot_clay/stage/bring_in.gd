extends RefCounted
## A picture or a model file brought into a scene: read, measured, given its id, and stood up as a card, a backdrop or a model.
## Ported from CozyClay 3.3.10: src/domains/objects.js (importCommandAsset, spawnCutoutAt, spawnMeshAt), src/scene-assets.js (importImageFile).   License: AGPL-3.0-or-later (godot_clay).
## Nothing is fetched from the net: a picture or model comes as a `data:` address, as a file of this computer (`file`, ours), or by the id of one the scene has (`assetId`).
## A picture over 2048 pixels is made smaller with Godot's filter, not the browser's; Godot reads no GIF.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const ModelFile := preload("res://addons/godot_clay/stage/model_file.gd")
const PICTURES := ["image/png", "image/webp", "image/jpeg", "image/gif"]
const MODELS := ["model/gltf-binary", "application/octet-stream", "model/obj", "model/fbx"]
const ENDS := {"png": "image/png", "webp": "image/webp", "jpg": "image/jpeg", "jpeg": "image/jpeg", "gif": "image/gif", "glb": "model/gltf-binary", "obj": "model/obj", "fbx": "model/fbx"}
const MOST_BYTES := 32 * 1024 * 1024
const MOST_PIXELS := 2048
const BACKDROP := [12.0, 5.0]           # how far away, how high

## The type a data address states, and its bytes: {type, bytes} or {}.
static func _data(address: String) -> Dictionary:
	var comma := address.find(","); if not address.begins_with("data:") or comma < 0: return {}
	var head := address.substr(5, comma - 5).split(";"); var body := address.substr(comma + 1).replace("+", "%2B").uri_decode()          # Godot takes a bare + for a space
	return {"type": head[0], "bytes": Marshalls.base64_to_raw(body) if "base64" in head else body.to_utf8_buffer()}
static func _digest(b: PackedByteArray) -> String: var h := HashingContext.new(); h.start(HashingContext.HASH_SHA256); h.update(b); return h.finish().hex_encode().left(32)
static func _open(b: PackedByteArray) -> Image:
	var img := Image.new(); if b.size() < 12: return null
	var bad := img.load_png_from_buffer(b) if b[0] == 0x89 else img.load_jpg_from_buffer(b) if b[0] == 0xff else img.load_webp_from_buffer(b) if b.slice(0, 4).get_string_from_ascii() == "RIFF" else FAILED
	return img if bad == OK and not img.is_empty() else null
## A picture as it is kept: {id, type, width, height, bytes, name} or {error}.
static func picture(b: PackedByteArray, type: String, name := "") -> Dictionary:
	type = type.to_lower(); if not type in PICTURES: return {"error": "This file is not an image CozyClay can import. Use PNG, WebP, JPEG or GIF."}
	if b.size() > MOST_BYTES: return {"error": "This image is larger than 32 MB."}
	if b.slice(0, 4).get_string_from_ascii() == "GIF8": return {"error": "Godot reads no GIF pictures. Use PNG, WebP or JPEG."}
	var img := _open(b); if img == null: return {"error": "The source image could not be decoded."}
	var most := maxi(img.get_width(), img.get_height())
	if most > MOST_PIXELS:
		var k := float(MOST_PIXELS) / most; img.resize(maxi(1, JS.round_i(img.get_width() * k)), maxi(1, JS.round_i(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
		type = "image/jpeg" if type == "image/jpeg" else "image/png"; b = img.save_jpg_to_buffer(0.92) if type == "image/jpeg" else img.save_png_to_buffer()
	return {"id": "img-" + _digest(b), "type": type, "width": img.get_width(), "height": img.get_height(), "bytes": b, "name": name}
## The picture a command names, {assetId}, {dataUrl} or {file}: an Image, or words that say why there is none.
static func named(ref: Dictionary, files := {}) -> Variant:
	var b: PackedByteArray
	if ref.has("file"):
		if not FileAccess.file_exists(ref.file): return "no such file: %s" % ref.file
		b = FileAccess.get_file_as_bytes(ref.file)
	elif ref.has("dataUrl"): b = _data(ref.dataUrl).get("bytes", PackedByteArray())
	else:
		var kept: Variant = files.get(ref.assetId); if kept == null or not str(ref.assetId).begins_with("img-"): return "no image asset %s in this project" % ref.assetId
		b = kept if kept is PackedByteArray else FileAccess.get_file_as_bytes(str(kept))
	var img := _open(b); return img if img != null else "The source image could not be decoded."
## A model as it is kept: {id, type, bytes, name, tall, footprint} or {error}.
static func model(b: PackedByteArray, name := "") -> Dictionary:
	var m := ModelFile.measure(b, name); if m.has("error"): return m
	return {"id": ModelFile.id_of(b), "type": m.type, "bytes": b, "name": name, "tall": m.height, "footprint": m.footprint}

## The name of a thing made from a stored file: the file's, without its ending.
static func _called(file: String, other: String) -> String: var i := file.rfind("."); var t := Rec.trim(file.left(i) if i >= 0 and i < file.length() - 1 else file); return t if t != "" else other
## One of the scene's own files stood up again: {asset: {}, object} or {error, code}.
static func _again(id: String, kept: Variant, place_as: String, at: Dictionary, rows: Array) -> Dictionary:
	var solid := place_as == "mesh"; var bytes: PackedByteArray = kept if kept is PackedByteArray else FileAccess.get_file_as_bytes(kept) if kept is String else PackedByteArray(); var file: String = kept.get_file() if kept is String else ""
	if bytes.is_empty(): return {"error": "That model is no longer stored." if solid else "That image is no longer stored.", "code": "TARGET_NOT_READY"}
	if solid: var m := model(bytes); return m if m.has("error") else {"asset": {}, "object": Things.create_model({"assetId": id, "height": m.tall, "footprint": m.footprint, "name": _called(file, "Model")}, rows, at)}
	var img := _open(bytes); return {"asset": {}, "object": Things.create_card({"assetId": id, "aspect": float(img.get_width()) / img.get_height() if img != null else 1.0, "height": Things.CARD_HEIGHT, "name": _called(file, "Cutout")}, rows, at)}

## {asset (what the scene has to keep, {} for one it has), object} or {error: words, code?}. camera: {position: [x, y, z], yaw (radians)} of the shot, or {}: things then stand in the middle.
static func bring(args: Dictionary, rows: Array, camera := {}, files := {}) -> Dictionary:
	if args.get("assetId") != null: return _again(args.assetId, files.get(args.assetId), args.placeAs, JS.dict(args.get("placement")), rows)
	var own: bool = args.get("file") is String; var type := ""; var bytes: PackedByteArray; var name: Variant = args.get("name")
	if own:
		if not FileAccess.file_exists(args.file): return {"error": "no such file: %s" % args.file, "code": "TARGET_NOT_READY"}
		bytes = FileAccess.get_file_as_bytes(args.file); type = ENDS.get(args.file.get_extension().to_lower(), ""); if name == null: name = args.file.get_file()
	else: var d := _data(str(args.get("source", ""))); type = d.get("type", ""); bytes = d.get("bytes", PackedByteArray())
	if not name is String or Rec.trim(name) == "": return {"error": "Invalid name"}
	var said: String = args.mimeType if Rec.text(args.get("mimeType")) else type; var kinds := [type.to_lower(), said.to_lower()]; var at := {} if camera.is_empty() else Things.in_front(camera.position, camera.yaw)
	if args.get("placeAs") == "mesh":
		var ending: String = name.get_extension().to_lower()
		if not own and not kinds.any(func(k: String) -> bool: return k in MODELS) and not (ending in ["fbx", "obj"] and "text/plain" in kinds): return {"error": "dataUrl must be a 3D model data URL"}
		var claims: Variant = ENDS.find_key(kinds[1]); var asset := model(bytes, name if ending in ["glb", "obj", "fbx"] or claims == null else "%s.%s" % [name, claims]); if asset.has("error"): return asset
		asset.name = name; if JS.is_num(args.get("x")) or JS.is_num(args.get("z")): at = {"x": Rec.finite(args, "x", 0.0), "z": Rec.finite(args, "z", 0.0)}
		if JS.is_num(args.get("rot")): at.rot = args.rot
		var o := Things.create_model({"assetId": asset.id, "height": asset.tall, "footprint": asset.footprint, "name": name, "clay": args.get("clay") is bool and args.clay}, rows, at)
		if Rec.finite(args, "height", 0.0) > 0.0: o = Things.update([o], o.id, {"height": args.height})[0]
		if JS.is_num(args.get("y")): o.y = args.y
		return {"asset": asset, "object": o}
	if not args.get("placeAs") in ["cutout", "backdrop"]: return {"error": "placeAs must be \"cutout\", \"backdrop\" or \"mesh\""}
	if not own and not type.begins_with("image/"): return {"error": "dataUrl must be an image data URL"}
	var card := picture(bytes, said, name); if card.has("error"): return card
	var back: bool = args.placeAs == "backdrop"; if back: at = {} if camera.is_empty() else Things.in_front(camera.position, camera.yaw, BACKDROP[0]); at.rot = Rec.finite(camera, "yaw", 0.0) * 180.0 / PI
	return {"asset": card, "object": Things.create_card({"assetId": card.id, "aspect": float(card.width) / card.height, "height": BACKDROP[1] if back else Things.CARD_HEIGHT, "name": name}, rows, at)}
