extends RefCounted
## addons/godot_clay/cam_io.gd — writes the "camera" blocks into a JSON file without touching anything else in it.
## License: AGPL-3.0-or-later (godot_clay).
## The file is spliced as bytes (never re-serialised: Godot would turn every integer into 1199.0), so everything
## outside the "camera" member stays byte-identical. The file may be a project's own sheet with other members.
##   save(path, blocks, sidecar_path)  ->  { ok, msg }
##     <path>.bak            the file as it was before this save
##     <path>.bak_camtool0   the file as it was before the tool's FIRST save (kept, never overwritten)
##     a file that does not exist yet is created as { "camera": [...] }; a file that is a bare JSON array of blocks
##     is rewritten whole; sidecar_path (optional) gets a copy of the blocks as { "camera": [...] }.


static func num(v: float) -> String:
	if is_nan(v) or is_inf(v):
		return "0"
	if absf(v - roundf(v)) < 5e-5 and absf(v) < 1e15:
		return str(int(roundf(v)))
	var s := "%.4f" % v
	s = s.rstrip("0")
	if s.ends_with("."):
		s += "0"
	return s


static func to_json(v: Variant) -> String:
	if v is Dictionary:
		var parts := PackedStringArray()
		for k in v:
			parts.append("%s: %s" % [JSON.stringify(str(k)), to_json(v[k])])
		return "{" + ", ".join(parts) + "}"
	if v is Array:
		var parts2 := PackedStringArray()
		for e in v:
			parts2.append(to_json(e))
		return "[" + ", ".join(parts2) + "]"
	if v is float or v is int:
		return num(float(v))
	if v is bool:
		return "true" if v else "false"
	if v == null:
		return "null"
	return JSON.stringify(str(v))


## the "camera" value: one block per paragraph, one key / rail point per line
static func blocks_json(blocks: Array, nl: String = "\n") -> String:
	var out := PackedStringArray()
	for b in blocks:
		var parts := PackedStringArray()
		for k in b:
			var v: Variant = b[k]
			if (k == "keys" or k == "path") and v is Array and not v.is_empty():
				var rows := PackedStringArray()
				for e in v:
					rows.append("      " + to_json(e))
				parts.append("%s: [%s%s%s    ]" % [JSON.stringify(str(k)), nl, ("," + nl).join(rows), nl])
			else:
				parts.append("%s: %s" % [JSON.stringify(str(k)), to_json(v)])
		out.append("    {" + ", ".join(parts) + "}")
	return "[" + nl + ("," + nl).join(out) + nl + "  ]"


static func _ws(c: int) -> bool:
	return c == 32 or c == 9 or c == 10 or c == 13


## Remove a top-level member `key` from the JSON object text in `src` (if present) and, when `value_json` is not
## empty, add it again as the last member. Returns the new bytes, or null if `src` is not a JSON object.
static func splice(src: PackedByteArray, key: String, value_json: String) -> Variant:
	var n := src.size()
	var i := 0
	if n >= 3 and src[0] == 0xEF and src[1] == 0xBB and src[2] == 0xBF:
		i = 3
	while i < n and _ws(src[i]):
		i += 1
	if i >= n or src[i] != 123:                        # {
		return null
	var depth := 0
	var in_str := false
	var esc := false
	var str_start := -1
	var expect_key := false
	var last_key_start := -1
	var last_key := ""
	var rm_a := -1                                    # span of the member to remove
	var rm_b := -1
	var in_target := false
	var close := -1                                   # the object's closing brace
	var k := i
	while k < n:
		var c := src[k]
		if in_str:
			if esc:
				esc = false
			elif c == 92:
				esc = true
			elif c == 34:
				in_str = false
				if depth == 1 and expect_key:
					last_key = src.slice(str_start + 1, k).get_string_from_utf8()
					last_key_start = str_start
			k += 1
			continue
		if c == 34:
			in_str = true
			str_start = k
		elif c == 123 or c == 91:
			depth += 1
			if depth == 1:
				expect_key = true
		elif c == 125 or c == 93:
			depth -= 1
			if depth == 0:
				if in_target:
					rm_b = k
					in_target = false
				close = k
				break
		elif c == 58 and depth == 1 and expect_key:  # :
			expect_key = false
			if last_key == key:
				rm_a = last_key_start
				in_target = true
		elif c == 44 and depth == 1:                 # ,
			if in_target:
				rm_b = k
				in_target = false
			expect_key = true
		k += 1
	if close < 0:
		return null
	var body := src.slice(0, close)
	var tail := src.slice(close)
	if rm_a >= 0:
		var a := rm_a
		var b := rm_b                                # index of the ',' after the member, or of the closing brace
		if b < close:                                # a member follows: drop "member," and the white space after it
			b += 1
			while b < close and _ws(src[b]):
				b += 1
		else:                                        # last member: drop the ',' before it (and the white space between)
			var q := a - 1
			while q >= 0 and _ws(src[q]):
				q -= 1
			if q >= 0 and src[q] == 44:
				a = q
			else:
				a = q + 1
			b = close
			while b > a and _ws(src[b - 1]):         # keep the white space before the closing brace
				b -= 1
		var nb := src.slice(0, a)
		nb.append_array(src.slice(b, close))
		body = nb
	if value_json != "":
		var nl := "\r\n" if src.find(13) >= 0 else "\n"
		var e := body.size() - 1
		while e >= 0 and _ws(body[e]):
			e -= 1
		var trailing := body.slice(e + 1)            # white space before the closing brace
		var head := body.slice(0, e + 1)
		var sep := "" if (e >= 0 and body[e] == 123) else ","
		head.append_array(("%s%s  %s: %s" % [sep, nl, JSON.stringify(key), value_json]).to_utf8_buffer())
		if trailing.is_empty():
			trailing = nl.to_utf8_buffer()
		head.append_array(trailing)
		body = head
	body.append_array(tail)
	return body


static func _write(path: String, bytes: PackedByteArray) -> bool:
	var fw := FileAccess.open(path, FileAccess.WRITE)
	if fw == null:
		return false
	fw.store_buffer(bytes)
	fw.close()
	return true


static func save(sheet_path: String, blocks: Array, sidecar_path: String = "") -> Dictionary:
	if not FileAccess.file_exists(sheet_path):          # a new camera file
		DirAccess.make_dir_recursive_absolute(sheet_path.get_base_dir())
		if not _write(sheet_path, ("{\n  \"camera\": " + blocks_json(blocks, "\n") + "\n}\n").to_utf8_buffer()):
			return {"ok": false, "msg": "카메라 파일에 쓸 수 없습니다: " + sheet_path}
		return {"ok": true, "msg": "새 파일로 저장했습니다 (%d개 구간): %s" % [blocks.size(), sheet_path.get_file()]}
	var src := FileAccess.get_file_as_bytes(sheet_path)
	var before: Variant = JSON.parse_string(src.get_string_from_utf8())
	if not (before is Dictionary or before is Array):
		return {"ok": false, "msg": "카메라 파일을 읽을 수 없습니다 (JSON 오류): " + sheet_path}
	var nl := "\r\n" if src.find(13) >= 0 else "\n"
	var out: Variant = null
	if before is Array:                                  # the file is a bare list of blocks: it is the whole file
		out = (blocks_json(blocks, nl).replace(nl + "    ", nl + "  ").replace(nl + "  ]", nl + "]") + nl).to_utf8_buffer()
		if not (JSON.parse_string((out as PackedByteArray).get_string_from_utf8()) is Array):
			return {"ok": false, "msg": "저장 결과 검증 실패 (JSON 오류). 저장하지 않았습니다."}
	else:
		out = splice(src, "camera", blocks_json(blocks, nl) if not blocks.is_empty() else "")
		if out == null:
			return {"ok": false, "msg": "카메라 파일 형식이 예상과 다릅니다. 저장하지 않았습니다."}
		var after: Variant = JSON.parse_string((out as PackedByteArray).get_string_from_utf8())
		var want: Dictionary = (before as Dictionary).duplicate()
		want.erase("camera")
		if not (after is Dictionary):
			return {"ok": false, "msg": "저장 결과 검증 실패 (JSON 오류). 저장하지 않았습니다."}
		var got: Dictionary = (after as Dictionary).duplicate()
		got.erase("camera")
		if got.hash() != want.hash() or (not blocks.is_empty() and not ((after as Dictionary).get("camera") is Array and after.camera.size() == blocks.size())):
			return {"ok": false, "msg": "저장 결과 검증 실패 (다른 내용이 바뀜). 저장하지 않았습니다."}
	if not FileAccess.file_exists(sheet_path + ".bak_camtool0"):
		_write(sheet_path + ".bak_camtool0", src)
	if not _write(sheet_path + ".bak", src):
		return {"ok": false, "msg": "백업 파일을 쓸 수 없습니다: " + sheet_path + ".bak"}
	if not _write(sheet_path, out):
		return {"ok": false, "msg": "카메라 파일에 쓸 수 없습니다: " + sheet_path}
	if sidecar_path != "":
		if blocks.is_empty():
			if FileAccess.file_exists(sidecar_path):
				DirAccess.remove_absolute(sidecar_path)
		else:
			_write(sidecar_path, ("{\n  \"_doc\": \"Camera blocks saved by the godot_clay camera tool (a copy of the \\\"camera\\\" member of the file it edits).\",\n  \"camera\": " + blocks_json(blocks, "\n") + "\n}\n").to_utf8_buffer())
	return {"ok": true, "msg": "저장했습니다 (%d개 구간). 이전 파일: %s" % [blocks.size(), (sheet_path + ".bak").get_file()]}
