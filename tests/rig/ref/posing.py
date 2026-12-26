# Reference of tests/rig/test_posing.gd: copied, pasted to the other side, between two keys, relaxed and pushed, by Blender's own tools.   License: AGPL-3.0-or-later (godot_clay).
import os, sys; sys.path.insert(0, os.path.dirname(__file__))
from _lib import *
R = random.Random(4); u = lambda a, b: round(R.uniform(a, b), 4); clear(); names = ["spine", "arm.L", "hand.L", "arm.R", "hand.R"]
o = armature([{"name": n, "head": h, "tail": t, "parent": p} for n, h, t, p in (("spine", [0, 0, 0], [0, .5, 0], ""), ("arm.L", [.1, .5, 0], [.5, .5, 0], "spine"), ("hand.L", [.5, .5, 0], [.7, .5, 0], "arm.L"), ("arm.R", [-.1, .5, 0], [-.5, .5, 0], "spine"), ("hand.R", [-.5, .5, 0], [-.7, .5, 0], "arm.R"))])
bpy.ops.object.mode_set(mode="POSE"); pb = o.pose.bones; sc = bpy.context.scene
for p in pb: p.rotation_mode = "QUATERNION"; p.select = True
def rnd(): 
    for p in pb: p.location = [u(-1, 1) for _ in range(3)]; p.rotation_quaternion = Euler([u(-1.2, 1.2) for _ in range(3)]).to_quaternion(); p.scale = [u(.7, 1.3) for _ in range(3)]
def now(): return {p.name: [list(p.location), list(p.rotation_quaternion), list(p.scale)] for p in pb}
paste = []; steps = []
for i in range(6):
    rnd(); a = now(); bpy.ops.pose.copy(); [setattr(p, "location", (0, 0, 0)) for p in pb]
    only = None if i % 2 == 0 else ["hand.R", "spine"]
    for p in pb: p.select = only is None or p.name in only
    rnd(); b = now(); bpy.ops.pose.paste(flipped=i % 3 != 2, selected_mask=only is not None); paste.append({"from": a, "onto": b, "flipped": i % 3 != 2, "only": only, "want": now()})
    for p in pb: p.select = True
for i in range(6):
    o.animation_data_clear(); lo, hi = 1, 11 + i; ends = []
    for f in (lo, hi): rnd(); ends.append(now()); [p.keyframe_insert(c, frame=f) for p in pb for c in ("location", "rotation_quaternion", "scale")]
    f = R.randrange(3, 10)
    for op in ("breakdown", "relax", "push", "blend_to_neighbor"):
        for k in (.2, .75, 1): sc.frame_set(f); rnd(); a = now(); getattr(bpy.ops.pose, op)(factor=k, prev_frame=lo, next_frame=hi); steps.append({"kind": op, "a": ends[0], "b": ends[1], "share": (f - lo) / (hi - lo), "factor": k, "pose": a, "want": now()})
write({"names": names, "paste": paste, "steps": steps}, "posing: %d pasted, %d between keys" % (len(paste), len(steps)))
