# tests/rig/ref/_shapes.py - meshes and skeletons the references of tests/rig share, in Godot's terms.   License: AGPL-3.0-or-later (godot_clay).
import bmesh
from _lib import *

def tube(rings, seg, r, h, jitter=0.0, cap=True, seed=3):
    """A standing tube of triangles, places and faces as Blender has them."""
    R = random.Random(seed); V = []; F = []; j = lambda: R.uniform(-jitter, jitter) if jitter else 0.0
    for i in range(rings + 1):
        for k in range(seg): a = 2 * math.pi * k / seg; V.append((r * math.cos(a) + j(), r * math.sin(a) + j(), h * i / rings + (j() if 0 < i < rings else 0)))
    for i in range(rings):
        for k in range(seg): a = i * seg + k; b = i * seg + (k + 1) % seg; F += [(a, b, b + seg), (a, b + seg, a + seg)]
    if cap:
        c = len(V); V += [(0, 0, 0), (0, 0, h)]
        for k in range(seg): F += [(c, (k + 1) % seg, k), (c + 1, rings * seg + k, rings * seg + (k + 1) % seg)]
    return V, F

def capsules(caps, cell):
    """One closed skin around capsules [from, to, radius, radius] (Godot's axes), of triangles about `cell` metres wide."""
    clear(); bm = bmesh.new()
    for a, b, r0, r1 in caps:
        a = bl(a); b = bl(b); d = b - a; m = Matrix.Translation((a + b) / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=20, radius1=r0, radius2=r1, depth=d.length, matrix=m)
        for p, r in ((a, r0), (b, r1)): bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=r, matrix=Matrix.Translation(p))
    me = bpy.data.meshes.new("c"); bm.to_mesh(me); o = link(me, "c"); active(o)
    r = o.modifiers.new("r", "REMESH"); r.mode = "VOXEL"; r.voxel_size = cell; s = o.modifiers.new("s", "SMOOTH"); s.iterations = 4; o.modifiers.new("t", "TRIANGULATE")
    e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    return [tuple(v.co) for v in e.vertices], [tuple(p.vertices) for p in e.polygons]

def join(*meshes):
    V = []; F = []
    for v, f in meshes: F += [tuple(i + len(V) for i in t) for t in f]; V += v
    return V, F

def body_bones():
    L = [("hips", [0, 1.0, 0], [0, 1.12, 0], ""), ("spine", [0, 1.12, 0], [0, 1.3, 0], "hips"), ("chest", [0, 1.3, 0], [0, 1.48, 0], "spine"), ("neck", [0, 1.48, 0], [0, 1.58, 0], "chest"), ("head", [0, 1.58, 0], [0, 1.8, 0], "neck")]
    for s, x in (("L", 1), ("R", -1)):
        L += [("clav." + s, [0.02 * x, 1.44, 0], [0.16 * x, 1.45, 0], "chest"), ("arm." + s, [0.16 * x, 1.45, 0], [0.44 * x, 1.45, -0.01], "clav." + s), ("fore." + s, [0.44 * x, 1.45, -0.01], [0.70 * x, 1.45, 0], "arm." + s),
            ("hand." + s, [0.70 * x, 1.45, 0], [0.86 * x, 1.45, 0], "fore." + s), ("thigh." + s, [0.10 * x, 0.98, 0], [0.11 * x, 0.52, 0.01], "hips"), ("shin." + s, [0.11 * x, 0.52, 0.01], [0.11 * x, 0.10, -0.01], "thigh." + s),
            ("foot." + s, [0.11 * x, 0.10, -0.01], [0.11 * x, 0.04, 0.17], "shin." + s)]
    out = []; end = {}
    for n, h, t, p in L: out.append({"name": n, "head": h, "tail": t, "roll": 0, "parent": p, "connected": p != "" and end[p] == h}); end[n] = t
    return out

GIRTH = {"hips": .13, "spine": .12, "chest": .13, "neck": .06, "head": .09, "clav": .07, "arm": .055, "fore": .045, "hand": .045, "thigh": .08, "shin": .055, "foot": .045}
def body(cell=0.035):
    return capsules([(b["head"], b["tail"], GIRTH[b["name"].split(".")[0]], GIRTH[b["name"].split(".")[0]] * 0.9) for b in body_bones()], cell)

def shape(V, F):   # Godot draws the side a triangle runs clockwise on
    return {"verts": [x for p in V for x in vec(p)], "tris": [i for f in F for i in (f[0], f[2], f[1])]}

def mesh_object(V, F, name="mesh"):
    me = bpy.data.meshes.new(name); me.from_pydata(V, [], F); me.update(); return link(me, name)

def bind(V, F, bones, kind="ARMATURE_AUTO", radii=None):
    """The mesh bound to the skeleton by Blender's own tool; [mesh object, armature object]."""
    clear(); mo = mesh_object(V, F); ao = armature(bones)
    for b in bones:
        if radii: e = ao.data.edit_bones[b["name"]]; e.head_radius, e.tail_radius, e.envelope_distance, e.envelope_weight = radii[b["name"]]
    bpy.ops.object.mode_set(mode="OBJECT"); mo.select_set(True); ao.select_set(True); bpy.context.view_layer.objects.active = ao; bpy.ops.object.parent_set(type=kind); return mo, ao

def groups(mo):
    """{group: [place, weight, place, weight ...]}, zeros left out."""
    out = {g.name: [] for g in mo.vertex_groups}
    for v in mo.data.vertices:
        for g in v.groups:
            if g.weight > 0: out[mo.vertex_groups[g.group].name] += [v.index, num(g.weight)]
    return out
