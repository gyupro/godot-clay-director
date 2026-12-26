extends RefCounted
## A zip archive without compression, the same bytes for the same files (no clock in it).
## Ported from CozyClay 3.3.10: src/zip-store.js.   License: AGPL-3.0-or-later (godot_clay).
const DAY := (2026 - 1980) << 9 | 1 << 5 | 1          # every file is of 2026-01-01 00:00
const NEEDED := 20
const UTF8 := 0x0800

## CRC-32 of the bytes; Godot writes it into the last eight bytes of its gzip.
static func crc(bytes: PackedByteArray) -> int: var z := bytes.compress(FileAccess.COMPRESSION_GZIP) if bytes.size() else PackedByteArray(); return z.decode_u32(z.size() - 8) if z.size() else 0
static func _bytes(row: Array) -> PackedByteArray:          # [bytes wide, value] after each other
	var out := PackedByteArray(); var at := 0; var long := 0
	for r: Array in row: long += r[0]
	out.resize(long)
	for r: Array in row:
		if r[0] == 2: out.encode_u16(at, r[1])
		else: out.encode_u32(at, r[1])
		at += r[0]
	return out
## entries: [{name, data: PackedByteArray | String}] -> the archive
static func build(entries: Array) -> PackedByteArray:
	var out := PackedByteArray(); var list := PackedByteArray()
	for e: Dictionary in entries:
		var name: PackedByteArray = str(e.name).to_utf8_buffer(); var data: PackedByteArray = e.data.to_utf8_buffer() if e.data is String else e.data; var sum := crc(data); var at := out.size()
		var same := [[2, NEEDED], [2, UTF8], [2, 0], [2, 0], [2, DAY], [4, sum], [4, data.size()], [4, data.size()], [2, name.size()], [2, 0]]
		out.append_array(_bytes([[4, 0x04034b50]] + same)); out.append_array(name); out.append_array(data)
		list.append_array(_bytes([[4, 0x02014b50], [2, NEEDED]] + same + [[2, 0], [2, 0], [2, 0], [4, 0], [4, at]])); list.append_array(name)
	var from := out.size(); out.append_array(list); out.append_array(_bytes([[4, 0x06054b50], [2, 0], [2, 0], [2, entries.size()], [2, entries.size()], [4, list.size()], [4, from], [2, 0]])); return out
