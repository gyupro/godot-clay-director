# Reference of tests/rig/test_armature.gd: rest matrices, and each edit tool as Blender's edit mode does it. License: AGPL-3.0-or-later.
import os, sys; sys.path.insert(0, os.path.dirname(__file__))
from _lib import *

R = random.Random(11)
def p(s=1.0): return [R.uniform(-s, s) for _ in range(3)]
def add(a, b): return [x + y for x, y in zip(a, b)]

# ---- rest: 40 seeded bones, and the ones where the zero of the roll is a matter of choice
dirs = [p() for _ in range(40)] + [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]
for off in (1e-5, 1e-4, 2e-4, 3e-4, 5e-4, 7e-4, 1e-3, 3e-3, 1e-2, 0.03):   # nearly straight forward: the zero of the roll turns over here
    for a in (0.3, 2.1): dirs.append([off * math.cos(a), off * math.sin(a), 1.0])
rest = []
for i, d in enumerate(dirs):
    h = p(); l = math.sqrt(sum(x * x for x in d)); s = R.uniform(0.05, 0.8) / l
    if i >= 46: h = [0, 0, 0]; s = 1.0
    rest.append({"name": "b%d" % i, "head": h, "tail": add(h, [x * s for x in d]), "roll": R.uniform(-180, 180) if i < 40 else (0 if i % 2 else 33)})
clear(); o = armature(rest); rests = edit_bones(o)

# ---- the edit tools
def select(o, names, act=None, tail=False):
    for b in o.data.edit_bones: b.select = b.select_head = b.select_tail = False
    for n in names:
        b = o.data.edit_bones[n]; b.select_tail = True
        if tail: continue
        b.select = b.select_head = True
        if b.use_connect: b.parent.select_tail = True   # one joint: without it Blender lets the bone go again
    o.data.edit_bones.active = o.data.edit_bones[act or names[0]]

def do(o, op):
    k = op[0]; eb = o.data.edit_bones
    if k == "extrude": select(o, [op[1]], tail=True); r = bpy.ops.armature.extrude_move(TRANSFORM_OT_translate={"value": bl(op[2]) - eb[op[1]].tail})
    elif k == "subdivide": select(o, [op[1]]); r = bpy.ops.armature.subdivide(number_cuts=op[2])
    elif k == "symmetrize": select(o, op[1]); r = bpy.ops.armature.symmetrize(direction=op[2])
    elif k == "set_parent": select(o, [op[1], op[2]], op[2]); r = bpy.ops.armature.parent_set(type="OFFSET" if op[3] else "CONNECTED")
    elif k == "set_roll": eb[op[1]].roll = math.radians(op[2]); r = {"FINISHED"}
    elif k == "roll_to": eb[op[1]].align_roll(bl(op[2])); r = {"FINISHED"}
    elif k == "remove": select(o, [op[1]]); r = bpy.ops.armature.delete()
    assert r == {"FINISHED"}, (op, r)

def body():
    def b(n, h, t, r, pa="", c=False): return {"name": n, "head": h, "tail": t, "roll": r, "parent": pa, "connected": c}
    return [b("hips", [0, 1, 0], [0, 1.2, 0.01], 0), b("chest", [0, 1.2, 0.01], [0, 1.5, -0.02], 3, "hips", True), b("arm.L", [0.15, 1.45, -0.02], [0.42, 1.44, -0.03], 12, "chest"),
        b("fore.L", [0.42, 1.44, -0.03], [0.68, 1.43, 0.01], -31, "arm.L", True), b("hand_l", [0.70, 1.43, 0.01], [0.79, 1.42, 0.02], 95, "fore.L"),
        b("clav.L", [0, 1.5, -0.02], [0.12, 1.52, -0.02], 20, "chest", True), b("LeftLeg", [0.1, 1.0, 0], [0.11, 0.5, 0.02], 170, "hips"), b("footLeft", [0.11, 0.08, 0], [0.11, 0.02, 0.16], -100, "LeftLeg")]

def run(start, ops):
    clear(); o = armature(start); first = edit_bones(o); steps = []
    for op in ops: do(o, op); steps.append({"op": op, "bones": edit_bones(o)})
    return {"start": first, "steps": steps}

cases = [run(body(), [["symmetrize", ["arm.L", "fore.L", "hand_l", "LeftLeg", "footLeft"], "POSITIVE_X"], ["extrude", "hand_l", [0.86, 1.40, 0.05]], ["symmetrize", ["hand_l.001"], "POSITIVE_X"],
    ["roll_to", "arm.L", [0, 0, 1]], ["symmetrize", ["arm.L"], "POSITIVE_X"], ["subdivide", "chest", 3], ["remove", "fore.L"], ["symmetrize", ["clav.L"], "POSITIVE_X"], ["extrude", "chest.003", [0.1, 1.9, 0.3]]]),
    run(body(), [["symmetrize", ["fore.L"], "POSITIVE_X"], ["symmetrize", ["arm.L"], "POSITIVE_X"], ["symmetrize", ["fore.L", "chest"], "POSITIVE_X"], ["set_roll", "fore.R", 77.0], ["symmetrize", ["fore.R"], "NEGATIVE_X"]])]
for k in range(12):
    start = []
    for i in range(7):
        pa = "" if i == 0 else "b%d" % R.randrange(i); con = pa != "" and R.random() < 0.5
        h = list(start[int(pa[1:])]["tail"]) if con else p()
        start.append({"name": "b%d" % i, "head": h, "tail": add(h, [x * 0.5 for x in p()]), "roll": R.uniform(-180, 180), "parent": pa, "connected": con})
    clear(); o = armature(start); first = edit_bones(o); steps = []
    for j in range(8):
        names = [b.name for b in o.data.edit_bones]; a = R.choice(names); eb = o.data.edit_bones
        kind = R.choice(["extrude", "extrude", "subdivide", "set_parent", "set_parent", "set_roll", "roll_to", "remove"])
        if kind == "extrude": op = [kind, a, add(vec(eb[a].tail), [x * 0.4 for x in p()])]
        elif kind == "subdivide": op = [kind, a, R.randint(1, 4)]
        elif kind == "set_parent":
            under = {a} | {c.name for c in eb[a].children_recursive}; free = [n for n in names if n not in under and (eb[a].parent is None or eb[a].parent.name != n)]
            if not free: continue
            op = [kind, a, R.choice(free), R.random() < 0.5]
        elif kind == "set_roll": op = [kind, a, R.uniform(-180, 180)]
        elif kind == "roll_to": op = [kind, a, p()]
        else: op = [kind, a]
        do(o, op); steps.append({"op": op, "bones": edit_bones(o)})
    cases.append({"start": first, "steps": steps})

names = ["arm.L", "arm.R", "arm_l", "arm-r", "arm l", "L.arm", "r_arm", "LeftArm", "RightArm", "leftArm", "armLeft", "arm_RIGHT", "LEFTarm", "arm.L.001", "arm.R.012", "Left", "l", "L.", ".L", "arm", "spine.001", "ball", "Lift", "arm.l.x",
    "left_arm.L", "armL", "mixamorig:LeftArm", "aLeftb", "Right.001", "LeftLeft", "rightleft", "arm.L.a", "tail.L.1", "R", "left", "lEft", "bleft", "arm..R", "LEft_a"]
write({"rest": rests, "cases": cases, "flip": [[n, bpy.utils.flip_name(n)] for n in names]}, "armature: %d bones, %d cases" % (len(rests), len(cases)))
