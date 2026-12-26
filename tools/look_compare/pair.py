"""tools/look_compare/pair.py — side by side pairs and difference numbers for the look port.
   python tools/look_compare/pair.py <cozyclay dir> <godot dir> <out dir> [name ...]
For every PNG present in both folders: <out>/<name>.png = CozyClay | Godot (labelled), and one line with the mean
absolute difference per channel (0..255), the mean of each picture, and the share of pixels more than 16 apart.
License: AGPL-3.0-or-later (godot_clay)."""
import os, sys
import numpy as np
from PIL import Image, ImageDraw

ref_dir, got_dir, out_dir = sys.argv[1:4]
names = sys.argv[4:] or sorted(f[:-4] for f in os.listdir(ref_dir) if f.endswith(".png") and os.path.exists(os.path.join(got_dir, f)))
os.makedirs(out_dir, exist_ok=True)
for name in names:
    a = Image.open(os.path.join(ref_dir, name + ".png")).convert("RGB")
    b = Image.open(os.path.join(got_dir, name + ".png")).convert("RGB")
    if b.size != a.size:
        b = b.resize(a.size, Image.LANCZOS)
    w, h = a.size
    sheet = Image.new("RGB", (w * 2 + 6, h + 22), (20, 20, 22))
    sheet.paste(a, (0, 22)); sheet.paste(b, (w + 6, 22))
    d = ImageDraw.Draw(sheet)
    d.text((6, 5), "CozyClay 3.2.2  -  " + name, fill=(235, 235, 235)); d.text((w + 12, 5), "godot_clay", fill=(235, 235, 235))
    sheet.save(os.path.join(out_dir, name + ".png"))
    x, y = np.asarray(a, dtype=np.float32), np.asarray(b, dtype=np.float32)
    diff = np.abs(x - y)
    print(f"{name:28s} mean|d| {diff.mean():5.2f}  rgb {diff.mean(axis=(0, 1)).round(2)}  ref mean {x.mean(axis=(0, 1)).round(1)}  godot mean {y.mean(axis=(0, 1)).round(1)}  >16: {100 * (diff.max(axis=2) > 16).mean():4.1f}%")
