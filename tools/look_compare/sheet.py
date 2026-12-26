"""tools/look_compare/sheet.py — one contact sheet from pair images.
   python tools/look_compare/sheet.py <pairs dir> <out.png> [--cols N] [--scale S] name ...
License: AGPL-3.0-or-later (godot_clay)."""
import os, sys
from PIL import Image

args = sys.argv[1:]
cols, scale = 1, 1.0
if "--cols" in args:
    i = args.index("--cols"); cols = int(args[i + 1]); del args[i:i + 2]
if "--scale" in args:
    i = args.index("--scale"); scale = float(args[i + 1]); del args[i:i + 2]
src, out, names = args[0], args[1], args[2:]
if not names:
    names = sorted(f[:-4] for f in os.listdir(src) if f.endswith(".png"))
tiles = [Image.open(os.path.join(src, n + ".png")) for n in names]
tiles = [t.resize((int(t.width * scale), int(t.height * scale)), Image.LANCZOS) for t in tiles] if scale != 1.0 else tiles
w, h = tiles[0].size
rows = (len(tiles) + cols - 1) // cols
sheet = Image.new("RGB", (cols * w + (cols - 1) * 8, rows * h + (rows - 1) * 8), (20, 20, 22))
for i, t in enumerate(tiles):
    sheet.paste(t, ((i % cols) * (w + 8), (i // cols) * (h + 8)))
sheet.save(out)
print(out, sheet.size)
