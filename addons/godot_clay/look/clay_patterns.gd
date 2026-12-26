extends RefCounted
## addons/godot_clay/look/clay_patterns.gd — the procedural detail tiles of the material presets.
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
##   src/material-textures.js   hash, value noise, fbm, Worley cells, the ten patterns, patternPixels
## The same integer hashes and formulas, so every pixel is the byte CozyClay draws (tests/look_parity.mjs compares all
## ten tiles with the original run in Node). This file is AGPL-3.0-or-later like its source.
##
## One seamless 256 x 256 RGBA tile per pattern. Channels, each 0..255: R albedo detail (128 = the authored colour),
## G height (0..255 spans the preset's bump depth), B roughness offset (128 = none), A where a second colour shows
## (brick mortar). u runs across the tile, v along the grain (or up); row 0 is v = 0. R and B are re-centred on their
## mean, so a preset never shifts the colour the author picked.
##
##   ClayPatterns.pixels("wood")  -> PackedByteArray (RGBA8, 256 * 256 * 4)
##   ClayPatterns.texture("wood") -> ImageTexture with mipmaps (made once and shared; the bytes are cached as PNG
##                                   under user://godot_clay/patterns_v1/, generating one takes about a second)

const SIZE := 256
const NAMES: PackedStringArray = ["wood", "straw", "stone", "brick", "concrete", "brushed", "stipple", "weave", "paper", "leaves"]
const M32 := 0xFFFFFFFF
const CACHE_DIR := "user://godot_clay/patterns_v1"

static var _textures := {}


static func _imul(a: int, b: int) -> int:
	return (a * b) & M32


static func hash3(x: int, y: int, s: int) -> float:
	var h := _imul(x & M32, 0x27d4eb2d) ^ _imul(y & M32, 0x165667b1) ^ _imul(s & M32, 0x9e3779b1)
	h = _imul(h ^ (h >> 15), 0x85ebca6b)
	h = _imul(h ^ (h >> 13), 0xc2b2ae35)
	return float(h ^ (h >> 16)) / 4294967296.0


static func _wrap(i: int, n: int) -> int:
	return ((i % n) + n) % n


static func _smooth(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


static func _step(a: float, b: float, x: float) -> float:
	return _smooth(minf(1.0, maxf(0.0, (x - a) / (b - a))))


## Value noise on a px by py lattice over the tile, seamless at its edges.
static func noise(u: float, v: float, px: int, py: int, s: int) -> float:
	var x := u * px
	var y := v * py
	var ix := int(floorf(x))
	var iy := int(floorf(y))
	var fx := _smooth(x - ix)
	var fy := _smooth(y - iy)
	var x0 := _wrap(ix, px)
	var x1 := _wrap(ix + 1, px)
	var y0 := _wrap(iy, py)
	var y1 := _wrap(iy + 1, py)
	var a := hash3(x0, y0, s)
	var b := hash3(x1, y0, s)
	var c := hash3(x0, y1, s)
	var d := hash3(x1, y1, s)
	return a + (b - a) * fx + (c - a) * fy + (a - b - c + d) * fx * fy


static func fbm(u: float, v: float, px: int, py: int, octaves: int, s: int) -> float:
	var sum := 0.0
	var amp := 0.5
	var total := 0.0
	for o in octaves:
		sum += amp * noise(u, v, px << o, py << o, s + o)
		total += amp
		amp /= 2.0
	return sum / total


## Worley cells on an n by n jittered grid, seamless: [nearest distance, second nearest (tile units), the nearest cell's hash].
static func cells(u: float, v: float, n: int, s: int) -> Array:
	var x := u * n
	var y := v * n
	var ix := int(floorf(x))
	var iy := int(floorf(y))
	var f1 := 9.0
	var f2 := 9.0
	var id := 0.0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var cx := ix + dx
			var cy := iy + dy
			var wx := _wrap(cx, n)
			var wy := _wrap(cy, n)
			var ex := cx + hash3(wx, wy, s) - x
			var ey := cy + hash3(wx, wy, s + 1) - y
			var d := sqrt(ex * ex + ey * ey) / n
			if d < f1:
				f2 = f1
				f1 = d
				id = hash3(wx, wy, s + 2)
			elif d < f2:
				f2 = d
	return [f1, f2, id]


## One pattern at (u, v): [albedo, height, roughness, mask].
static func draw(pattern: String, u: float, v: float) -> Array:
	match pattern:
		"wood":   # ten rings across the tile, wandering along it, over fine fibres
			var late := pow(0.5 + 0.5 * sin(TAU * (u * 10.0 + fbm(u, v, 2, 1, 3, 11) * 2.2)), 6.0)
			var fibre := noise(u, v, 128, 4, 12)
			var fleck := fbm(u, v, 16, 2, 2, 13)
			return [0.5 - 0.45 * late + 0.25 * fibre + 0.2 * fleck, 0.6 * fibre - 0.5 * late, 0.5 + 0.4 * late - 0.2 * fibre, 0.0]
		"straw":  # four overlapping courses of strands, thickest at the ragged lower edge, shaded under the course above
			var strand := 0.6 * noise(u, v, 192, 3, 21) + 0.4 * noise(u, v, 96, 2, 22)
			var course := v * 4.0 + 0.12 * noise(u, v, 48, 1, 23)
			var cv := course - floorf(course)
			var shade := _step(0.55, 1.0, cv)
			return [0.5 * strand - 0.45 * shade + 0.1 * fbm(u, v, 6, 2, 2, 24), 0.7 * (1.0 - cv) + 0.3 * strand, 0.5 + 0.2 * shade, 0.0]
		"stone":  # weathered fieldstone: lumpy noise, stones of their own tone, dark joints
			var lump := fbm(u, v, 4, 4, 5, 31)
			var cell := cells(u, v, 5, 32)
			var grain := noise(u, v, 128, 128, 33)
			var edge: float = cell[1] - cell[0]
			var crack := 1.0 - _step(0.0, 0.012, edge)
			return [0.35 * lump + 0.25 * cell[2] + 0.12 * grain - 0.35 * crack, 0.5 * lump + 0.35 * _step(0.0, 0.08, edge) + 0.1 * grain, 0.25 * lump + 0.15 * crack, 0.0]
		"brick":  # running bond: six courses of two bricks on the 0.5 m tile, recessed mortar joints (the mask)
			var row := int(floorf(v * 6.0))
			var cv := v * 6.0 - row
			var across := u * 2.0 + (0.5 if row % 2 != 0 else 0.0)
			var col := int(floorf(across))
			var cu := across - col
			var gap := minf(minf(cu, 1.0 - cu) / 2.0, minf(cv, 1.0 - cv) / 6.0)
			var joint := 0.01
			var grit := noise(u, v, 96, 96, 42)
			var mortar := 1.0 - _step(joint * 0.6, joint, gap)
			return [0.35 * hash3(_wrap(col, 2), row, 41) + 0.15 * grit + 0.15 * fbm(u, v, 8, 8, 3, 43), 0.85 * _step(joint * 0.6, joint * 2.2, gap) + 0.15 * grit, 0.1 * grit + 0.15 * mortar, mortar]
		"concrete":  # cast concrete: soft mottling, fine grit, scattered air pits
			var mottle := fbm(u, v, 3, 3, 5, 51)
			var grit := noise(u, v, 160, 160, 52)
			var pit := _step(0.86, 0.95, noise(u, v, 48, 48, 53))
			return [0.3 * mottle + 0.1 * grit - 0.25 * pit, 0.4 * mottle + 0.25 * grit - 0.6 * pit, 0.2 * mottle, 0.0]
		"brushed":  # brushed metal: fine lines across the tile and faint smudges in the sheen
			var brush := 0.6 * noise(u, v, 3, 220, 61) + 0.4 * noise(u, v, 2, 110, 62)
			var smudge := fbm(u, v, 3, 3, 4, 63)
			return [0.15 * brush + 0.1 * smudge, brush, 0.35 * brush + 0.4 * smudge, 0.0]
		"stipple":
			var fine := noise(u, v, 128, 128, 71)
			var wear := fbm(u, v, 6, 6, 3, 72)
			return [0.2 * wear + 0.1 * fine, fine, 0.3 * wear, 0.0]
		"weave":  # plain weave: 32 threads each way, over and under, each thread its own tone
			var x := u * 32.0
			var y := v * 32.0
			var i := int(floorf(x))
			var j := int(floorf(y))
			var across := sin(PI * (x - i))
			var along := sin(PI * (y - j))
			var warp := (i + j) % 2 == 0
			var height := across * (0.75 + 0.25 * along) if warp else along * (0.75 + 0.25 * across)
			return [0.3 * height + 0.2 * (hash3(i, 0, 81) if warp else hash3(0, j, 82)) + 0.1 * noise(u, v, 256, 256, 83), height, -0.2 * height, 0.0]
		"paper":
			var pulp := fbm(u, v, 8, 8, 4, 91)
			var fibre := noise(u, v, 64, 8, 92) * noise(u, v, 8, 64, 93)
			return [0.12 * pulp + 0.1 * fibre, pulp + 0.5 * fibre, 0.1 * pulp, 0.0]
		"leaves":  # two layers of leaf cells; the leaf nearer its own centre lies on top, a dark gap where neither covers
			var big := cells(u, v, 6, 101)
			var small := cells(u, v, 9, 104)
			var dome_big := maxf(0.0, 1.0 - big[0] * 6.0 * 1.6)
			var dome_small := 0.9 * maxf(0.0, 1.0 - small[0] * 9.0 * 1.6)
			var top: Array = big if dome_big >= dome_small else small
			var dome := maxf(dome_big, dome_small)
			var gap := 1.0 - _step(0.0, 0.15, dome)
			return [0.45 * top[2] + 0.2 * dome - 0.5 * gap + 0.05 * noise(u, v, 64, 64, 107), dome, 0.3 * top[2] + 0.3 * gap, 0.0]
	push_error("godot_clay: unknown material pattern \"%s\"" % pattern)
	return [0.5, 0.0, 0.5, 0.0]


static func _byte(value: float) -> int:
	return int(floorf(255.0 * minf(1.0, maxf(0.0, value)) + 0.5))   # Math.round on a non negative number


## The RGBA bytes of one pattern's tile, SIZE square, row 0 at v = 0. JavaScript keeps the raw values in a
## Float32Array, so they are rounded to 32 bit here too before the means are taken (in double precision, as there).
static func pixels(pattern: String) -> PackedByteArray:
	var count := SIZE * SIZE
	var raw := PackedFloat32Array()
	raw.resize(count * 4)
	for y in SIZE:
		for x in SIZE:
			var px := draw(pattern, (x + 0.5) / SIZE, (y + 0.5) / SIZE)
			var at := (y * SIZE + x) * 4
			raw[at] = px[0]
			raw[at + 1] = px[1]
			raw[at + 2] = px[2]
			raw[at + 3] = px[3]
	var albedo := 0.0
	var rough := 0.0
	var low := INF
	var high := -INF
	for i in count:
		albedo += float(raw[i * 4]) / count
		rough += float(raw[i * 4 + 2]) / count
		low = minf(low, raw[i * 4 + 1])
		high = maxf(high, raw[i * 4 + 1])
	var span := high - low
	if span == 0.0:
		span = 1.0
	var out := PackedByteArray()
	out.resize(count * 4)
	for i in count:
		out[i * 4] = _byte(float(raw[i * 4]) - albedo + 0.5)
		out[i * 4 + 1] = _byte((float(raw[i * 4 + 1]) - low) / span)
		out[i * 4 + 2] = _byte(float(raw[i * 4 + 2]) - rough + 0.5)
		out[i * 4 + 3] = _byte(raw[i * 4 + 3])
	return out


## The tile as an image (RGBA8, no mipmaps). The bytes are kept as a PNG under user://godot_clay/patterns_v1/
## (lossless: the same bytes come back) and read from there the next time.
static func image(pattern: String, use_cache := true) -> Image:
	var path := "%s/%s.png" % [CACHE_DIR, pattern]
	if use_cache and FileAccess.file_exists(path):
		var cached := Image.load_from_file(path)
		if cached != null and cached.get_width() == SIZE and cached.get_height() == SIZE:
			cached.convert(Image.FORMAT_RGBA8)
			return cached
	var img := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, pixels(pattern))
	if use_cache:
		DirAccess.make_dir_recursive_absolute(CACHE_DIR)
		img.save_png(path)
	return img


## The shared texture of a pattern (mipmaps, to be sampled with repeat): made on first use and kept.
static func texture(pattern: String) -> ImageTexture:
	if _textures.has(pattern):
		return _textures[pattern]
	var img := image(pattern)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_textures[pattern] = tex
	return tex
