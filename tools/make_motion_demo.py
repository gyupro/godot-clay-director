#!/usr/bin/env python3
"""tools/make_motion_demo.py — writes demo/motion_demo.json: the cue sheet, the furniture and the camera of the motion demo.
License: AGPL-3.0-or-later (godot_clay).   python tools/make_motion_demo.py
The chair and the table are placed from the seat (pos, yaw), so the props, the seat and the reach target cannot drift apart."""
import json, math, os

FPS = 24
SEAT = (1.0, -0.6)          # floor point under the sitter's hips
YAW = 0.45                  # the way the sitter faces (0 = +Z)
SEAT_H = 0.46
fwd = (math.sin(YAW), math.cos(YAW))
left = (math.cos(YAW), -math.sin(YAW))


def at(l, f, y=0.0, base=SEAT):
    return [round(base[0] + left[0] * l + fwd[0] * f, 4), y, round(base[1] + left[1] * l + fwd[1] * f, 4)]


deg = round(math.degrees(YAW), 3)
props = [
    {"id": "chair_seat", "pos": at(0, -0.04, SEAT_H - 0.05), "size": [0.46, 0.05, 0.46], "rot": deg, "material": "wood", "color": "#b98a5a"},
    {"id": "chair_back", "pos": at(0, -0.255, SEAT_H), "size": [0.46, 0.50, 0.04], "rot": deg, "material": "wood", "color": "#b98a5a"},
]
for i, (l, f) in enumerate([(-0.2, 0.16), (0.2, 0.16), (-0.2, -0.24), (0.2, -0.24)]):
    props.append({"id": "chair_leg%d" % i, "pos": at(l, f), "size": [0.045, SEAT_H - 0.05, 0.045], "rot": deg, "material": "wood", "color": "#8a6642"})
TABLE = at(0.66, 0.30)
props.append({"id": "table", "pos": TABLE, "size": [0.46, 0.60, 0.46], "rot": deg, "material": "wood", "color": "#d8c7a8", "surface": True})
props.append({"id": "box", "pos": [TABLE[0], 0.60, TABLE[2]], "size": [0.22, 0.15, 0.22], "rot": deg + 12, "material": "plastic", "color": "#c24a3b", "surface": True})

sheet = {
    "_doc": "godot_clay motion demo (demo/motion_demo.tscn). Written by tools/make_motion_demo.py. Format: docs/reference.md, '모션'. One file holds the cue sheet (cast, seats, targets, cues), the furniture (props) and the camera blocks (camera).",
    "fps": FPS,
    "frames": [0, 470],
    "cast": {"hero": {"pos": [-3.4, 0, 0.8], "yaw": 1.5708, "model": "y-bot-tpose", "tint": "#e9e2d6"}},
    "seats": {"chair": {"pos": [SEAT[0], 0, SEAT[1]], "yaw": YAW, "h": SEAT_H}},
    "targets": {"far": [9.0, 0, 3.0], "lens": [2.2, 1.5, 3.4]},
    "props": props,
    "cues": [
        {"f": 10, "who": "hero", "move": [[-1.2, 0.9], [0.3, 0.2], "chair.front"]},
        {"f": 60, "who": "hero", "look": "surface:box"},
        {"f": 96, "who": "hero", "look": None},
        {"f": 119, "who": "hero", "turn": YAW},
        {"f": 134, "who": "hero", "sit": "chair"},
        {"f": 158, "who": "hero", "look": "surface:box", "dur": 10},
        {"f": 170, "who": "hero", "reach": "L", "to": "surface:box", "contact": "top", "dur": 14, "hold": 26, "out": 16},
        {"f": 212, "who": "hero", "look": "lens", "dur": 10},
        {"f": 224, "who": "hero", "do": "thumbs_up", "dur": 60},
        {"f": 280, "who": "hero", "look": None, "dur": 10},
        {"f": 290, "who": "hero", "stand": True},
        {"f": 320, "who": "hero", "move": [[2.6, 1.3], [5.5, 1.6], "far"], "gait": "run"},
        {"f": 376, "who": "hero", "do": "dance", "until": 471},
    ],
    "shots": [{"id": "walk", "from": 0}, {"id": "sit", "from": 92}, {"id": "run", "from": 312}],
    "camera": [
        {"from": 0, "to": 92, "mode": "follow", "who": "hero", "distance": 5.2, "height": 1.3, "orbit": 105, "aim_height": 0.95, "mm": 32},
        {"from": 92, "to": 312, "mode": "keys", "ease": "inout", "keys": [
            {"f": 92, "pos": [4.3, 1.5, 4.0], "aim": [1.1, 0.88, -0.4], "mm": 32},
            {"f": 311, "pos": [3.3, 1.35, 2.9], "aim": [1.2, 0.9, -0.45], "mm": 36}]},
        {"from": 312, "to": 471, "mode": "follow", "who": "hero", "distance": 5.6, "height": 1.3, "orbit": 150, "aim_height": 0.95, "max_speed": 7, "mm": 32},
    ],
}
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "demo", "motion_demo.json")
with open(out, "w", encoding="utf-8", newline="\n") as fh:
    fh.write(json.dumps(sheet, indent=1, ensure_ascii=False).replace('{\n   "id"', '{"id"') + "\n")
print("wrote", os.path.normpath(out))
