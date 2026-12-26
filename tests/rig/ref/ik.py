# Reference of tests/rig/test_ik.gd: chains of 2 to 8 bones that reach for a goal in Blender.   License: AGPL-3.0-or-later (godot_clay).
# The numbers are as they are, axes not turned (see constraints.py).
import os, sys; sys.path.insert(0, os.path.dirname(__file__))
from _lib import *
R = random.Random(12); out = []; u = lambda a, b: round(R.uniform(a, b), 4); v3 = lambda k: [u(-k, k) for _ in range(3)]
def build(n, wide=.08):
    clear(); o = link(bpy.data.armatures.new("rig"), "rig"); active(o); bpy.ops.object.mode_set(mode="EDIT"); p = Vector((0, 0, 0)); B = []; last = None
    for i in range(n):
        q = p + Vector((u(-wide, wide), u(-wide, wide), -u(.2, .4))); e = o.data.edit_bones.new("b%d" % i); e.head = p; e.tail = q; e.roll = R.uniform(-3, 3); e.parent = last; e.use_connect = bool(last); B.append({"name": e.name, "head": raw(p), "tail": raw(q), "parent": last.name if last else ""}); last = e; p = q
    bpy.ops.object.mode_set(mode="OBJECT")
    for b in B: m = o.data.bones[b["name"]].matrix_local; b["roll"] = num(math.degrees(bpy.types.Bone.AxisRollFromMatrix((BACK @ m).to_3x3())[1])); b["rest"] = cols(m); o.pose.bones[b["name"]].rotation_mode = "QUATERNION"
    return o, B
def limits(o, B, ik):
    for b, j in zip(B, ik):
        p = o.pose.bones[b["name"]]; b["ik"] = j
        for k, a in enumerate("xyz"):
            if j.get("lock"): setattr(p, "lock_ik_" + a, j["lock"][k])
            if j.get("min") and j["min"][k] is not None: setattr(p, "use_ik_limit_" + a, True); setattr(p, "ik_min_" + a, math.radians(j["min"][k])); setattr(p, "ik_max_" + a, math.radians(j["max"][k]))
            if j.get("stiffness"): setattr(p, "ik_stiffness_" + a, j["stiffness"][k])
        p.ik_stretch = j.get("stretch", 0)
def case(kind, n, start=.5, far=(.3, .95), ik=None, pole=False, turn=False, rule=None, near=None, wide=.08, hinge=None):
    o, B = build(n, wide); goal = link(None, "goal"); pb = o.pose.bones; r = dict(rule or {}); pose = {}
    if ik: limits(o, B, ik)
    for i, p in enumerate(pb):
        e = [0, 0, 0] if hinge and i else v3(start)
        if hinge and i: e["xyz".index(hinge)] = u(-.1, .1)
        p.rotation_quaternion = Euler(e).to_quaternion(); pose[p.name] = raw(p.rotation_quaternion)
    bpy.context.view_layer.update(); L = sum(p.length for p in pb); tip = pb[-1].tail.copy()
    goal.matrix_world = Matrix.Translation(tip + Vector(v3(near)) if near else Vector([R.gauss(0, 1) for _ in range(3)]).normalized() * L * R.uniform(*far)) @ Euler(v3(1) if turn else (0, 0, 0)).to_matrix().to_4x4()
    c = pb[-1].constraints.new("IK"); c.target = goal; c.use_rotation = turn; c.influence = r.get("influence", 1); c.chain_count = r.get("chain", 0); c.use_tail = r.get("use_tail", True)
    row = {"kind": kind, "bones": B, "pose": pose, "goal": cols(goal.matrix_world)}
    if pole: po = link(None, "pole"); po.location = v3(1.2); c.pole_target = po; r["pole_angle"] = u(-180, 180); c.pole_angle = math.radians(r["pole_angle"]); row["pole"] = raw(po.location)
    bpy.context.view_layer.update(); row.update(rule=r, want=[cols(p.matrix) for p in pb], tip=raw(pb[-1].tail), length=L); out.append(row)
for i in range(20): case("two bones", 2)
for i in range(20): case("two bones, pole", 2, pole=True)
for i in range(10): case("two bones, out of reach", 2, far=(1.02, 1.6), pole=i % 2 == 0)
for i in range(6): case("two bones, nearly there", 2, near=.02)
for n in (3, 4, 5, 8):
    for i in range(8): case("%d bones" % n, n, pole=i % 2 == 1)
for i in range(10): case("chain in a chain", 5, rule={"chain": 2 + i % 3})
for i in range(8): case("influence", 2 + i % 3, rule={"influence": u(.1, .9)}, pole=i >= 4)
for i in range(6): case("use_tail off", 4, rule={"use_tail": False, "chain": [0, 3][i % 2]})
free = {"lock": [False] * 3}
for i in range(20): a = "xz"[i % 2]; case("hinges", 2 + i % 3, ik=[free] + [{"lock": [q != a for q in "xyz"]}] * 3, hinge=a, wide=.02 if i % 4 < 2 else .08)
for i in range(20): a = "xz"[i % 2]; m = [None if q != a else 0 for q in "xyz"]; case("hinges with limits", 2 + i % 3, ik=[free] + [{"lock": [q != a for q in "xyz"], "min": [x if x is None else u(-60, -10) for x in m], "max": [x if x is None else u(10, 70) for x in m]}] * 3, hinge=a)
for i in range(16): case("limits on all axes", 3, start=.15, ik=[free] + [{"min": [u(-60, -15) for _ in range(3)], "max": [u(15, 60) for _ in range(3)]} for _ in range(2)])
for i in range(12): lock = [[True, False, False], [False, True, False], [False, False, True]][i % 3]; case("two free axes", 3, start=0, ik=[free] + [{"lock": lock}] * 2)
for i in range(12): case("stiffness", 3, ik=[{"stiffness": [u(0, .9) for _ in range(3)]} for _ in range(3)])
for i in range(12): case("turned goal", 3 + i % 2, near=.1, turn=True)
for i in range(8): case("stretch", 3, far=(1.05, 1.4), ik=[{"stretch": u(.2, .9)} for _ in range(3)])
R.seed(77)       # more of the hardest kind, not looked at while the solver was made
for i in range(24): case("limits on all axes, more", 3 + i % 2, start=.15, ik=[free] + [{"min": [u(-60, -15) for _ in range(3)], "max": [u(15, 60) for _ in range(3)]} for _ in range(3)])

# along a path
path = [Vector((.1 + .9 * math.sin(i / 22), .5 * math.sin(i / 15), -1.3 * i / 60)) for i in range(61)]; spline = []
for i in range(24):
    o, B = build(4); pb = o.pose.bones; cu = bpy.data.curves.new("path", "CURVE"); cu.dimensions = "3D"; sp = cu.splines.new("POLY"); sp.points.add(60); pose = {}
    for p, q in zip(sp.points, path): p.co = (*q, 1)
    co = link(cu, "path")
    for p in pb: p.rotation_quaternion = Euler(v3(.4)).to_quaternion(); pose[p.name] = raw(p.rotation_quaternion)
    r = [{}, {"even": True}, {"fit": "length"}, {"thickness": "volume"}, {"thickness": "inverse"}, {"offset": True}, {"thickness": "own"}, {"influence": .4}][i % 8]; c = pb[-1].constraints.new("SPLINE_IK"); c.target = co; c.chain_count = 4
    c.use_even_divisions = r.get("even", False); c.y_scale_mode = "NONE" if r.get("fit") == "length" else "FIT_CURVE"; c.use_chain_offset = r.get("offset", False); c.influence = r.get("influence", 1); c.xz_scale_mode = {"none": "NONE", "own": "BONE_ORIGINAL", "volume": "VOLUME_PRESERVE", "inverse": "INVERSE_PRESERVE"}[r.get("thickness", "none")]
    bpy.context.view_layer.update(); spline.append({"kind": "path" + ("" if not r else ", " + list(r)[0]), "bones": B, "pose": pose, "rule": r, "want": [cols(p.matrix) for p in pb]})
# a goal that goes 1 cm a step along a line, for chains with limits on every axis: where the joints and the end are each time
R.seed(41); tracks = []
for i in range(8):
    o, B = build(3); limits(o, B, [free] + [{"min": [u(-60, -15) for _ in range(3)], "max": [u(15, 60) for _ in range(3)]} for _ in range(2)]); goal = link(None, "goal"); pb = o.pose.bones; pose = {}
    for p in pb: p.rotation_quaternion = Euler(v3(.15)).to_quaternion(); pose[p.name] = raw(p.rotation_quaternion)
    c = pb[-1].constraints.new("IK"); c.target = goal; far = sum(p.length for p in pb); a = Vector([R.gauss(0, 1) for _ in range(3)]).normalized() * far * R.uniform(.4, .8); d = Vector([R.gauss(0, 1) for _ in range(3)]).normalized() * .01; steps = []
    for k in range(60):
        goal.location = a + d * (k - 30); bpy.context.view_layer.update(); steps.append([raw(goal.location)] + [raw(p.head) for p in pb] + [raw(pb[-1].tail)])
    tracks.append({"bones": B, "pose": pose, "steps": steps})
write({"tracks": tracks, "cases": out, "path": [raw(p) for p in path], "spline": spline}, "ik: %d chains, %d along a path" % (len(out), len(spline)))
