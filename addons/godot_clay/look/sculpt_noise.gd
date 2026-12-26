extends RefCounted
## addons/godot_clay/look/sculpt_noise.gd — seeded randomness for sculpt surfaces and scatters.
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
##   src/sculpt-noise.js   isMirrorCopy, partSeed (FNV-1a + mix), seededRandom (mulberry32), noise3 (gradient noise), fbm3
## License: AGPL-3.0-or-later (this file and the files that use it, like their source).
##
## The JavaScript works on 32-bit integers (Math.imul, >>>); here every value is kept in 0..2^32-1 with `& M32`, which gives the
## same low 32 bits, so the streams are identical to CozyClay's for the same ids and seeds.

const MIRROR_SUFFIX := ".mirror"
const M32 := 0xFFFFFFFF
const GRADIENTS := [1, 1, 0, -1, 1, 0, 1, -1, 0, -1, -1, 0, 1, 0, 1, -1, 0, 1, 1, 0, -1, -1, 0, -1, 0, 1, 1, 0, -1, 1, 0, 1, -1, 0, -1, -1]


## mulberry32: a uniform [0, 1) stream from a 32-bit seed (an instance per stream; call next()).
class Rng:
	extends RefCounted
	var state: int = 0

	func _init(seed_value: int = 0) -> void:
		state = seed_value & 0xFFFFFFFF

	func next() -> float:
		state = (state + 0x6d2b79f5) & 0xFFFFFFFF
		var t: int = ((state ^ (state >> 15)) * (state | 1)) & 0xFFFFFFFF
		t = (t ^ (t + (((t ^ (t >> 7)) * (t | 61)) & 0xFFFFFFFF))) & 0xFFFFFFFF
		return float((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296.0


## Whether a drawn part is the reflected copy of a `mirror: true` part.
static func is_mirror_copy(part: Dictionary) -> bool:
	return str(part.id).ends_with(MIRROR_SUFFIX)


static func mix(value: int) -> int:
	var v := value & M32
	var h := ((v ^ (v >> 16)) * 0x7feb352d) & M32
	h = ((h ^ (h >> 15)) * 0x846ca68b) & M32
	return (h ^ (h >> 16)) & M32


## A 32-bit seed from the part's source id (FNV-1a) and a recipe seed.
static func part_seed(part: Dictionary, seed_value: int) -> int:
	var id := str(part.id)
	if is_mirror_copy(part):
		id = id.substr(0, id.length() - MIRROR_SUFFIX.length())
	var hash_value := 0x811c9dc5
	for i in id.length():
		hash_value = ((hash_value ^ id.unicode_at(i)) * 0x01000193) & M32
	return mix(hash_value ^ (((seed_value + 1) * 0x9e3779b1) & M32))


static func seeded_random(seed_value: int) -> Rng:
	return Rng.new(seed_value)


static func _fade(t: float) -> float:
	return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)


## Gradient (Perlin) noise, about -1..1, zero on the integer lattice.
static func noise3(x: float, y: float, z: float, seed_value: int) -> float:
	var ix := int(floor(x))
	var iy := int(floor(y))
	var iz := int(floor(z))
	var fx := x - ix
	var fy := y - iy
	var fz := z - iz
	var c: Array[float] = []
	for dz in 2:
		for dy in 2:
			for dx in 2:
				var h := mix(((ix + dx) * 0x8da6b343) ^ ((iy + dy) * 0xd8163841) ^ ((iz + dz) * 0xcb1ab31f) ^ seed_value)
				var g := (h % 12) * 3
				c.append(GRADIENTS[g] * (fx - dx) + GRADIENTS[g + 1] * (fy - dy) + GRADIENTS[g + 2] * (fz - dz))
	var u := _fade(fx)
	var v := _fade(fy)
	var w := _fade(fz)
	# c is indexed dx + 2 * dy + 4 * dz
	return lerpf(
		lerpf(lerpf(c[0], c[1], u), lerpf(c[2], c[3], u), v),
		lerpf(lerpf(c[4], c[5], u), lerpf(c[6], c[7], u), v),
		w)


## Four octaves of noise3: broad lumps with smaller lumps on them, about -1..1.
static func fbm3(x: float, y: float, z: float, seed_value: int) -> float:
	var total := 0.0
	var amplitude := 1.0
	var frequency := 1.0
	for octave in 4:
		total += amplitude * noise3(x * frequency, y * frequency, z * frequency, seed_value + octave)
		amplitude /= 2.0
		frequency *= 2.0
	return total / 1.875
