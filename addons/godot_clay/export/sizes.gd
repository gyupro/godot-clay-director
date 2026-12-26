extends RefCounted
## How large each export is written for the picture format of a film, and the cells of a sheet.
## Ported from CozyClay 3.3.10: src/export-frame-size.js, src/stage-startup-defaults.js (SHOT_ASPECT_PRESETS), src/blurmove-ref.js (sizes), src/studio-contact-sheet.js (grids).
## License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Lens := preload("res://addons/godot_clay/shots/lens.gd")
const OF := {"16:9": [1920, 1080], "2.39:1": [2390, 1000], "9:16": [1080, 1920], "1:1": [1080, 1080], "4:3": [1440, 1080], "12:7": [1536, 896], "fal 480P": [1664, 960]}
const REFERENCE := 1280          # pixels across of the clip for a video model
const COLUMNS := 3
const ROWS := 2
const SIDE := 1600          # longest side of a sheet
const VIEWS_HIGH := 900

static func clip(width: float, height: float) -> Dictionary: return {"width": REFERENCE, "height": maxi(2, JS.round_i(REFERENCE * (height / width if width > 0.0 and height > 0.0 else 9.0 / 16.0) / 2.0) * 2)}
static func output(kind: String, size: Dictionary) -> Dictionary: return clip(size.width, size.height) if kind == "ai_reference" else size
## The size of the video, the depth video and the reference for a format; an unknown one is 16:9.
static func of(aspect: Variant) -> Dictionary:
	var key: String = aspect if aspect is String and OF.has(aspect) else "16:9"; var size := {"width": OF[key][0], "height": OF[key][1]}
	return {"label": key, "video": size, "depth": size, "aiReference": clip(size.width, size.height)}
## The cells of a sheet: 3 x 2, 4 x 2 for more than six pictures; with views of its own a column a frame and a row a view.
static func grid(frames: int, views := 0) -> Dictionary:
	if views > 1 or views == 1 and frames <= 3: return {"columns": frames, "rows": views, "layout": "%dx%d row-major, a row per view" % [frames, views]}
	return {"columns": COLUMNS, "rows": ROWS, "layout": "3x2 row-major"} if frames <= COLUMNS * ROWS else {"columns": 4, "rows": 2, "layout": "4x2 row-major"}
static func view_side(g: Dictionary, most := SIDE) -> int: return maxi(1, floori(minf(float(most) / g.columns, float(VIEWS_HIGH) / g.rows)))
## How large a picture lies on a sheet of columns x rows whose longest side is at most `most`.
static func cell(width: int, height: int, columns := COLUMNS, rows := ROWS, most := SIDE) -> Array:
	var k := minf(1.0, float(most) / maxi(width * columns, height * rows)); return [maxi(1, floori(width * k)), maxi(1, floori(height * k))]
