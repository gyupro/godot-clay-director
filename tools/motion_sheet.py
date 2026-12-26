#!/usr/bin/env python3
"""tools/motion_sheet.py — contact sheets from the stills clay.sh writes (<prefix>_f0123.png), the frame number on each tile.
   python tools/motion_sheet.py <stills dir> <out prefix> [--cols 6] [--width 480] [--per 24]
Writes <out prefix>_1.png, _2.png ... (--per tiles each). License: AGPL-3.0-or-later (godot_clay)."""
import os, re, sys
from PIL import Image, ImageDraw

a = sys.argv[1:]
def opt(name, default):
    if name in a:
        i = a.index(name); v = int(a[i + 1]); del a[i:i + 2]; return v
    return default
cols, width, per = opt("--cols", 6), opt("--width", 480), opt("--per", 24)
src, out = a[0], a[1]
files = sorted(f for f in os.listdir(src) if re.search(r"_f\d+\.(png|webp)$", f))
n = 0
for s in range(0, len(files), per):
    part = files[s:s + per]
    tiles = []
    for f in part:
        im = Image.open(os.path.join(src, f)).convert("RGB")
        im = im.resize((width, round(im.height * width / im.width)), Image.LANCZOS)
        d = ImageDraw.Draw(im)
        label = "f" + str(int(re.search(r"_f(\d+)\.(?:png|webp)$", f).group(1)))
        d.rectangle([0, 0, 8 + 8 * len(label), 16], fill=(20, 20, 22))
        d.text((4, 2), label, fill=(255, 255, 255))
        tiles.append(im)
    w, h = tiles[0].size
    rows = (len(tiles) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * w + (cols - 1) * 4, rows * h + (rows - 1) * 4), (20, 20, 22))
    for i, t in enumerate(tiles):
        sheet.paste(t, ((i % cols) * (w + 4), (i // cols) * (h + 4)))
    n += 1
    name = "%s_%d.png" % (out, n)
    sheet.save(name)
    print(name, sheet.size)
