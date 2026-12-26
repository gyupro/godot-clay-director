# Reference of tests/rig/test_layers.gd: stacks of strips on tracks, played by Blender.   License: AGPL-3.0-or-later (godot_clay).
import os, sys; sys.path.insert(0, os.path.dirname(__file__))
from _lib import *
R = random.Random(8); u = lambda a, b: round(R.uniform(a, b), 4); clear()
o = armature([{"name": "a", "head": [0, 0, 0], "tail": [0, .4, 0]}, {"name": "b", "head": [0, .4, 0], "tail": [0, .7, .1], "parent": "a"}]); bpy.ops.object.mode_set(mode="POSE"); pb = o.pose.bones; ad = o.animation_data_create(); sc = bpy.context.scene
pb["a"].rotation_mode = "QUATERNION"; pb["b"].rotation_mode = "XYZ"; CH = {"loc": "location", "quat": "rotation_quaternion", "euler": "rotation_euler", "size": "scale"}; acts = []
for n in range(5):
    act = bpy.data.actions.new("act%d" % n); ad.action = act; keys = {}
    for p in pb:
        for f in sorted(R.sample(range(1, 21), 3)):
            p.location = [u(-1, 1) for _ in range(3)]; p.scale = [u(.7, 1.3) for _ in range(3)]; e = [u(-1.5, 1.5) for _ in range(3)]; p.rotation_euler = e; p.rotation_quaternion = Euler(e).to_quaternion()
            for ch in ("loc", "quat" if p.name == "a" else "euler", "size"):
                if n == 3 and ch == "size": continue        # an action that leaves a channel alone
                p.keyframe_insert(CH[ch], frame=f)
    for fc in act.layers[0].strips[0].channelbags[0].fcurves:
        ch = next(k for k, v in CH.items() if fc.data_path.endswith(v)); bone = fc.data_path.split('"')[1]
        for k in fc.keyframe_points: k.interpolation = "LINEAR"
        s = 180 / math.pi if ch == "euler" else 1; keys.setdefault(bone, {}).setdefault(ch, [None] * (4 if ch == "quat" else 3))[fc.array_index] = [[k.co.x, k.co.y * s] for k in fc.keyframe_points]
    acts.append((act, act.slots[0], keys)); ad.action = None
def one(p): p.location = (0, 0, 0); p.scale = (1, 1, 1); p.rotation_quaternion = (1, 0, 0, 0); p.rotation_euler = (0, 0, 0)
def stack(kind, tracks):
    for t in list(ad.nla_tracks): ad.nla_tracks.remove(t)
    out = []
    for strips in tracks:
        t = ad.nla_tracks.new(); row = []; made = []
        for c in strips:
            act, slot, _ = acts[c["action"]]; s = t.strips.new("s", int(c["start"]), act); s.action_slot = slot; made.append(s)
            for k, b in (("from", "action_frame_start"), ("to", "action_frame_end"), ("scale", "scale"), ("repeat", "repeat"), ("reverse", "use_reverse"), ("blend_in", "blend_in"), ("blend_out", "blend_out")):
                if k in c: setattr(s, b, c[k])
            s.blend_type = c.get("blend", "replace").upper(); s.extrapolation = c.get("extrapolation", "hold").upper()
            if "influence" in c:
                s.use_animated_influence = True; fc = s.fcurves.find("influence")
                for f, v in c["influence"]: fc.keyframe_points.insert(f, v)
                for k in fc.keyframe_points: k.interpolation = "LINEAR"
                c["influence"] = [[k.co.x, k.co.y] for k in fc.keyframe_points]      # with the key Blender itself puts there
        for c, s in zip(strips, made): row.append(dict(c, start=s.frame_start, end=s.frame_end, scale=s.scale, repeat=s.repeat, extrapolation=s.extrapolation.lower(), blend_in=s.blend_in, blend_out=s.blend_out, **{"from": s.action_frame_start, "to": s.action_frame_end}))
        out.append({"strips": row})
    want = []; ends = sorted({x for t in out for s in t["strips"] for x in (s["start"], s["end"])})
    for f in sorted({round(R.uniform(-5, 100), 2) for _ in range(16)} | set(ends)):
        for p in pb: one(p)
        sc.frame_set(math.floor(f), subframe=f - math.floor(f)); at = sc.frame_current_final
        want.append([at, {p.name: [list(p.location), list(p.rotation_quaternion if p.name == "a" else p.rotation_euler), list(p.scale)] for p in pb}])
    cases.append({"kind": kind, "tracks": out, "want": want})
cases = []; BL = ("replace", "combine", "add", "subtract", "multiply"); EX = ("hold", "hold_forward", "nothing")
for a in range(5): stack("one strip", [[{"action": a, "start": 5}]])
for i in range(12): stack("scale, repeat, reverse", [[{"action": i % 5, "start": 4, "scale": u(.4, 2.2), "repeat": [1, 2, 2.5, u(1, 4)][i % 4], "reverse": i % 3 == 0, "from": 3 + i % 3, "to": 12 + i % 5}]])
for i in range(9): stack("extrapolation", [[{"action": 0, "start": 6, "extrapolation": EX[i % 3]}, {"action": 1, "start": 45, "extrapolation": EX[i // 3]}]])
for b in BL:
    for i in range(4): stack(b, [[{"action": i, "start": 1}], [{"action": 4, "start": 3 + i, "blend": b, "influence": [[1, u(.1, 1)], [30, u(.1, 1)]]}]])
for i in range(8): stack("blend in and out", [[{"action": 0, "start": 1}], [{"action": 1 + i % 4, "start": 5, "blend": BL[i % 5], "blend_in": u(1, 8), "blend_out": u(1, 8)}]])
for i in range(20): stack("three tracks", [[{"action": R.randrange(5), "start": 1 + 32 * j + R.randrange(6), "scale": u(.5, 1.2), "blend": R.choice(BL) if t else "replace", "blend_in": u(0, 4), "blend_out": u(0, 4), "extrapolation": R.choice(EX), "influence": [[1, u(0, 1)], [60, u(0, 1)], [100, u(0, 1)]]} for j in range(3)] for t in range(3)])
write({"actions": [k for _, _, k in acts], "cases": cases}, "layers: %d stacks" % len(cases))
