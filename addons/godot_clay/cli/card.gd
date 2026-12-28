extends RefCounted
## The one place that says whether the graphics card does a work that the processor could do as well. Whoever has such a choice asks here.   License: AGPL-3.0-or-later (godot_clay).
## CLAY_GPU in .clay.env: auto (default): the card when it can, else the processor;  0: always the processor.
##   Card.video()     ffmpeg's words for packing a film
static var _packs := -1          # 1: the card packs films, 0: it cannot; -1: not asked yet
## x264, slow: the smallest file.
const PROCESSOR: Array[String] = ["-c:v", "libx264", "-crf", "16", "-preset", "slow", "-pix_fmt", "yuv420p", "-movflags", "+faststart"]
## The packing part of an NVIDIA card: 2.4 times as fast, as near to the drawn picture, files up to twice as large.
const NVIDIA: Array[String] = ["-c:v", "h264_nvenc", "-preset", "p6", "-tune", "hq", "-rc", "vbr", "-cq", "17", "-b:v", "0", "-spatial-aq", "1", "-pix_fmt", "yuv420p", "-movflags", "+faststart"]
static func wanted() -> bool: return not OS.get_environment("CLAY_GPU").to_lower() in ["0", "off", "no", "cpu"]
## A short film of one colour is packed to see whether it works: that ffmpeg knows the word does not say that a card is there.
static func packs() -> bool:
	if not wanted(): return false
	if _packs < 0: _packs = 1 if OS.execute("ffmpeg", ["-loglevel", "quiet", "-f", "lavfi", "-i", "color=s=256x256:d=0.1", "-c:v", "h264_nvenc", "-f", "null", "-"]) == 0 else 0
	return _packs == 1
static func video() -> Array[String]: return NVIDIA if packs() else PROCESSOR
