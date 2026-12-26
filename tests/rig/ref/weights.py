# Reference of tests/rig/test_weights.gd: Blender's automatic and envelope weights, its weight tools, and a bent mesh.   License: AGPL-3.0-or-later.
import os, sys; sys.path.insert(0, os.path.dirname(__file__))
from _shapes import *

R = random.Random(5)
def b(n, h, t, p="", c=False): return {"name": n, "head": h, "tail": t, "roll": 0, "parent": p, "connected": c}
two = [b("a", [0, 0, 0], [0, .5, 0]), b("b", [0, .5, 0], [0, 1, 0], "a", True)]
U = capsules([([0, 0, 0], [0, .8, 0], .05, .05), ([.15, 0, 0], [.15, .8, 0], .05, .05), ([0, 0, 0], [.15, 0, 0], .05, .05)], 0.03)
post = capsules([([0, 0, 0], [0, .8, 0], .05, .05)], 0.03); ball = capsules([([.2, .5, 0], [.2, .6, 0], .04, .04)], 0.03); core = capsules([([0, .5, 0], [0, .55, 0], .015, .015)], 0.012)
post_bones = [b("a", [0, 0, 0], [0, .4, 0]), b("b", [0, .4, 0], [0, .8, 0], "a", True)]
heat = []
def case(name, mesh, bones):
    mo, ao = bind(mesh[0], mesh[1], bones); heat.append({"name": name, "mesh": shape(*mesh), "bones": bones, "groups": groups(mo)})
case("tube", tube(40, 12, 0.06, 1), two)
case("tube, uneven", tube(40, 12, 0.06, 1, 0.006), two)
case("tube, coarse", tube(12, 20, 0.15, 1, 0.01), two)
case("tube, slivers", tube(20, 10, 0.1, 1, 0.02), two)
case("body", body(), body_bones())
case("behind a wall", U, [b("a", [0, 0, 0], [0, .8, 0]), b("b", [.15, 0, 0], [.15, .2, 0])])
case("bone outside", U, [b("a", [0, 0, 0], [0, .8, 0]), b("b", [.15, 0, 0], [.15, .2, 0]), b("c", [.3, 0, 0], [.3, .8, 0])])
case("three pieces", join(post, core, ball), post_bones + [b("c", [.2, .5, 0], [.2, .6, 0], "b")])
case("open tube", tube(20, 12, 0.06, 1, 0.003, False), [b("a", [0, 0.1, 0], [0, .4, 0]), b("b", [0, .4, 0], [0, .8, 0], "a", True)])
case("unseen piece", join(post, ball), post_bones)

# envelopes around seeded bones, for a cloud of places
bones = [b("a", [0, 0, 0], [.1, .5, .05]), b("b", [.1, .5, .05], [.4, .5, .1], "a", True), b("c", [.4, 0, .1], [.4, -.3, .1], "a")]
radii = {"a": (.2, .1, .25, 1), "b": (.17, .03, .4, 1), "c": (.05, .12, .2, .5)}
cloud = [tuple(R.uniform(-.7, .7) for _ in range(3)) for _ in range(500)]
mo, ao = bind(cloud, [], bones, "ARMATURE_ENVELOPE", radii); radii = {x.name: (x.head_radius, x.tail_radius, x.envelope_distance, x.envelope_weight) for x in ao.data.bones}   # a joint has one radius: read back
envelope = {"mesh": shape(cloud, []), "bones": bones, "radii": radii, "groups": groups(mo)}

# the tools, on seeded weights
V, F = tube(8, 8, 0.1, 1, 0, False); V = [(x, y, z) for x, y, z in V]; names = ["arm.L", "arm.R", "middle"]
start = [[(R.random() if R.random() > 0.35 else 0.0) for _ in V] for _ in names]
def fresh():
    clear(); mo = mesh_object(V, F); active(mo)
    for n, row in zip(names, start):
        g = mo.vertex_groups.new(name=n)
        for i, x in enumerate(row):
            if x > 0: g.add([i], x, "REPLACE")
    return mo
def smooth(f, n):
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=f, repeat=n, expand=0); bpy.ops.object.mode_set(mode="OBJECT")
def mirror(mo):
    for v in mo.data.vertices: v.select = v.co.x < -1e-4
    mo.data.use_paint_mask_vertex = True; bpy.ops.object.vertex_group_mirror(mirror_weights=True, flip_group_names=True, all_groups=True, use_topology=False)
tools = []
for op, act in ((["smooth", 1, 0.5], lambda m: smooth(0.5, 1)), (["smooth", 5, 0.3], lambda m: smooth(0.3, 5)), (["smooth", 2, 1.0], lambda m: smooth(1.0, 2)), (["mirror"], mirror),
        (["limit", 2], lambda m: bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=2)), (["limit", 1], lambda m: bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=1)),
        (["clean", 0.3], lambda m: bpy.ops.object.vertex_group_clean(group_select_mode="ALL", limit=0.3)), (["normalize"], lambda m: bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False))):
    mo = fresh(); act(mo); tools.append({"op": op, "groups": groups(mo)})
start_groups = groups(fresh())

# the body bent: where Blender's armature puts its places
mo, ao = bind(*body(), body_bones()); pose = {}; before = [tuple(v.co) for v in mo.data.vertices]
for p in ao.pose.bones:
    p.rotation_mode = "QUATERNION"; q = Euler([R.uniform(-.7, .7) for _ in range(3)]).to_quaternion(); p.rotation_quaternion = q; s = [R.uniform(.8, 1.2) if p.name in ("spine", "arm.L") else 1.0 for _ in range(3)]; p.scale = s
    at = [R.uniform(-.1, .1) for _ in range(3)] if p.name == "hips" else [0, 0, 0]; p.location = at; pose[p.name] = {"rot": raw([q.x, q.y, q.z, q.w]), "size": s, "loc": at}
dg = bpy.context.evaluated_depsgraph_get(); dg.update(); e = mo.evaluated_get(dg).data
write({"heat": heat, "envelope": envelope, "tools": {"mesh": shape(V, F), "bones": names, "start": start_groups, "steps": tools}, "bent": {"pose": pose, "frames": {p.name: mat(p.matrix) for p in ao.pose.bones}, "verts": [x for v in e.vertices for x in vec(v.co)]}},
    "weights: %d meshes, %d tools" % (len(heat), len(tools)))
