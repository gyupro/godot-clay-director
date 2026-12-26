"""Lays the frames of draw.mjs (left) beside Godot's (right) with their difference (x4), and prints how far they are apart, 0..255.
  python tests/stage/draw/pair.py <three dir> <godot dir> <out dir>      License: AGPL-3.0-or-later (godot_clay)."""
import os, sys
import numpy as np
from PIL import Image
three, ours, out = sys.argv[1:4]
os.makedirs(out, exist_ok=True)
for name in sorted(f for f in os.listdir(three) if f.endswith(".png") and os.path.exists(os.path.join(ours, f))):
    a, b = (np.asarray(Image.open(os.path.join(d, name)).convert("RGB"), dtype=np.float32) for d in (three, ours))
    if a.shape != b.shape:
        print(f"{name[:-4]:16s} sizes differ {a.shape} {b.shape}")
        continue
    d = np.abs(a - b)
    Image.fromarray(np.concatenate([a, b, np.clip(d * 4, 0, 255)], axis=1).astype(np.uint8)).save(os.path.join(out, name))
    print(f"{name[:-4]:16s} mean {d.mean():6.2f}  middle 9x9 three {a[a.shape[0]//2-4:a.shape[0]//2+5, a.shape[1]//2-4:a.shape[1]//2+5].mean():6.1f} ours {b[b.shape[0]//2-4:b.shape[0]//2+5, b.shape[1]//2-4:b.shape[1]//2+5].mean():6.1f}  over 16: {100 * (d.max(axis=2) > 16).mean():5.2f} %")
