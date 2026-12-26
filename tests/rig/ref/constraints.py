# Reference of tests/rig/test_constraints.gd: each bone constraint of Blender on 20 seeded poses, whole and at 0.37, and four in a row.
# The numbers are Blender's as they are, axes not turned: a constraint reckons the same in any right-handed frame, only "up" is said (above).
# License: AGPL-3.0-or-later (godot_clay).
import os, sys; sys.path.insert(0, os.path.dirname(__file__))
from _lib import *
R = random.Random(5); clear()
def trs(l, e, s=(1, 1, 1)): return Matrix.LocRotScale(Vector(l), Euler(e), Vector(s))
def u(a, b): return round(R.uniform(a, b), 3)
def raw_armature(bones):
    o = link(bpy.data.armatures.new("rig"), "rig"); active(o); bpy.ops.object.mode_set(mode="EDIT")
    for b in bones:
        e = o.data.edit_bones.new(b["name"]); e.head = b["head"]; e.tail = b["tail"]; e.roll = R.uniform(-3, 3)
        if b["parent"]: e.parent = o.data.edit_bones[b["parent"]]
    bpy.ops.object.mode_set(mode="OBJECT")
    for b in bones: m = o.data.bones[b["name"]].matrix_local; b["roll"] = num(math.degrees(bpy.types.Bone.AxisRollFromMatrix((BACK @ m).to_3x3())[1])); b["rest"] = cols(m)
    return o
BONES = [{"name": "root", "head": [0, 0, 0], "tail": [0, .5, .1], "parent": ""}, {"name": "b", "head": [0, .5, .1], "tail": [.3, .9, 0], "parent": "root"}, {"name": "c", "head": [.3, .9, 0], "tail": [.4, 1.2, .2], "parent": "b"},
    {"name": "k", "head": [1, 0, 0], "tail": [1, .5, .3], "parent": ""}, {"name": "t", "head": [1, .6, .3], "tail": [1.2, 1.0, .1], "parent": "k"}]
rig = raw_armature(BONES); pb = rig.pose.bones; space = link(None, "space"); spot = link(None, "spot"); W = trs((.5, -.3, .2), (.2, .5, -.8)); rig.matrix_world = W
for p in pb: p.rotation_mode = "QUATERNION"
path = [(1.4 * math.cos(i / 9), .9 * math.sin(i / 7) + i / 60, .5 * math.sin(i / 11) + i / 90) for i in range(70)]
cu = bpy.data.curves.new("path", "CURVE"); cu.dimensions = "3D"; sp = cu.splines.new("POLY"); sp.points.add(len(path) - 1)
for p, v in zip(sp.points, path): p.co = (*v, 1); p.radius = 0
way = link(cu, "path")
import bmesh
bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=3, radius=.9); me = bpy.data.meshes.new("ball"); bm.to_mesh(me); bm.free()
for f in me.polygons: f.use_smooth = True
for v in me.vertices: v.co.x *= 1.3; v.co.z *= .7
ball = link(me, "ball"); BALL = trs((.3, .2, .1), (.3, .1, .5)); ball.matrix_world = BALL
act = bpy.data.actions.new("act"); rig.animation_data_create().action = act; AK = {}
def put(n, m): p = pb[n]; p.location, p.rotation_quaternion, p.scale = m if isinstance(m, tuple) else m.decompose()
for f in (3, 9, 20):
    m = (Vector([u(-.5, .5) for _ in range(3)]), Euler([u(-1, 1) for _ in range(3)]).to_quaternion(), Vector([u(.7, 1.4) for _ in range(3)])); put("b", m); AK[f] = [raw(m[0]), raw(m[1]), raw(m[2])]
    for c in ("location", "rotation_quaternion", "scale"): pb["b"].keyframe_insert(c, frame=f)
slot = act.slots[0]; rig.animation_data.action = None

AX = "xyz"; ax = lambda s, pre: pre + ("NEGATIVE_" if s[0] == "-" else "") + s[-1].upper(); SP = {"world": "WORLD", "pose": "POSE", "local_with_parent": "LOCAL_WITH_PARENT", "local": "LOCAL", "custom": "CUSTOM"}
def add(o, infl):
    t = o["type"]; KIND = {"track_to": "TRACK_TO", "transformation": "TRANSFORM"}; c = pb["b"].constraints.new(KIND.get(t, t.upper())); s = lambda **k: [setattr(c, a, v) for a, v in k.items()]; g = lambda k, d=None: o.get(k, d); s(influence=infl)
    def flags(name, key, d=(True, True, True)): [setattr(c, name + "_" + a, bool(x)) for a, x in zip(AX, g(key, d))]
    if not hasattr(c, "head_tail"): o.pop("head_tail", None)
    if g("target") == "t": s(target=rig, subtarget="t"); g("head_tail") and s(head_tail=o["head_tail"])
    elif g("target"): s(target=spot)
    if hasattr(c, "owner_space") and g("owner_space"): s(owner_space=SP[o["owner_space"]])
    if hasattr(c, "target_space") and g("target_space"): s(target_space=SP[o["target_space"]])
    if "custom" in (g("owner_space"), g("target_space")): s(space_object=space)
    if t in ("copy_location", "copy_rotation"): flags("use", "use"); flags("invert", "invert", (False,) * 3)
    if t == "copy_location": s(use_offset=g("offset", False))
    if t == "copy_rotation": s(mix_mode=g("mix", "replace").upper(), euler_order=g("order", "xyz").upper())
    if t == "copy_scale": flags("use", "use"); s(power=g("power", 1), use_offset=g("offset", False), use_add=g("add", False), use_make_uniform=g("uniform", False))
    if t == "copy_transforms": s(mix_mode=g("mix", "replace").upper())
    if t == "limit_distance": s(limit_mode={"inside": "LIMITDIST_INSIDE", "outside": "LIMITDIST_OUTSIDE", "surface": "LIMITDIST_ONSURFACE"}[o["mode"]], distance=o["distance"])
    if t in ("limit_location", "limit_scale"):
        for e in ("min", "max"):
            for a, x in zip(AX, o[e]):
                if x is not None: setattr(c, "use_%s_%s" % (e, a), True); setattr(c, "%s_%s" % (e, a), x)
    if t == "limit_rotation":
        s(euler_order=g("order", "xyz").upper())
        for a, lo, hi in zip(AX, o["min"], o["max"]):
            if lo is not None: setattr(c, "use_limit_" + a, True); setattr(c, "min_" + a, math.radians(lo)); setattr(c, "max_" + a, math.radians(hi))
    if t in ("damped_track", "locked_track", "track_to"): s(track_axis=ax(o["track"], "TRACK_"))
    if t == "locked_track": s(lock_axis=ax(o["lock"], "LOCK_"))
    if t == "track_to": s(up_axis=ax(o["up"], "UP_"), use_target_z=g("target_up", False))
    if t == "stretch_to":
        s(rest_length=o["rest_length"], bulge=g("bulge", 1), volume={"xz": "VOLUME_XZX", "x": "VOLUME_X", "z": "VOLUME_Z", "none": "NO_VOLUME"}[g("volume", "xz")], keep_axis=g("keep", "plane_x").upper(), bulge_smooth=g("bulge_smooth", 0))
        for e in ("min", "max"):
            if g("bulge_" + e) is not None: setattr(c, "use_bulge_" + e, True); setattr(c, "bulge_" + e, o["bulge_" + e])
    if t == "child_of": flags("use_location", "use_location"); flags("use_rotation", "use_rotation"); flags("use_scale", "use_scale"); c.inverse_matrix = Matrix([[o["inverse"][q * 3 + r] for q in range(4)] for r in range(3)] + [[0, 0, 0, 1]])
    if t == "floor": s(floor_location=ax(o["side"], "FLOOR_"), offset=o["offset"], use_rotation=g("use_rotation", False))
    if t == "clamp_to": s(target=way, main_axis="CLAMPTO_" + g("axis", "auto").upper(), use_cyclic=g("cyclic", False))
    if t == "follow_path": s(target=way, use_fixed_location=True, offset_factor=o["factor"], use_curve_follow=g("follow", False), forward_axis=("TRACK_NEGATIVE_" if g("forward", "y")[0] == "-" else "FORWARD_") + g("forward", "y")[-1].upper(), up_axis=ax(g("up", "z"), "UP_"))
    if t == "transformation":
        S = {"location": "", "rotation": "_rot", "scale": "_scale"}; f = math.radians if o["from"] == "rotation" else float; h = math.radians if o["to"] == "rotation" else float; s(map_from=o["from"].upper(), map_to=o["to"].upper(), use_motion_extrapolate=g("extrapolate", False))
        for i, a in enumerate(AX): setattr(c, "from_min_" + a + S[o["from"]], f(o["from_min"][i])); setattr(c, "from_max_" + a + S[o["from"]], f(o["from_max"][i])); setattr(c, "to_min_" + a + S[o["to"]], h(o["to_min"][i])); setattr(c, "to_max_" + a + S[o["to"]], h(o["to_max"][i])); setattr(c, "map_to_%s_from" % a, o["map"][i].upper())
        setattr(c, "mix_mode" + S[o["to"]], o["mix"].upper())
    if t == "maintain_volume": s(mode=o["mode"].upper(), free_axis="SAMEVOL_" + o["axis"].upper(), volume=o["volume"])
    if t == "pivot": s(offset=o["offset"], use_relative_location=g("relative", False), rotation_range={"always": "ALWAYS_ACTIVE"}.get(o["when"], ("N" if o["when"][0] == "-" else "") + o["when"][-1].upper()))
    if t == "armature":
        for n, w in o["targets"]: x = c.targets.new(); x.target = rig; x.subtarget = n; x.weight = w
    if t == "shrinkwrap":
        s(target=ball, shrinkwrap_type=o["mode"].upper(), wrap_mode=g("wrap", "on_surface").upper(), distance=g("distance", 0))
        if o["mode"] == "project": s(project_axis=("NEG_" if o["axis"][0] == "-" else "POS_") + o["axis"][-1].upper(), project_axis_space="LOCAL", project_limit=g("limit", 0))
        if g("track_normal"): s(use_track_normal=True, track_axis=ax(o["track_normal"], "TRACK_"))
    if t == "action":
        CH = {"location": "LOCATION_", "rotation": "ROTATION_", "scale": "SCALE_"}; f = math.radians if False else float; s(target=rig, subtarget="t", action=act, frame_start=int(o["from"]), frame_end=int(o["to"]), mix_mode=g("mix", "before_split").upper())
        c.action_slot = slot
        if g("share") is not None: s(use_eval_time=True, eval_time=o["share"])
        else: s(transform_channel=CH[o["channel"][:-2]] + o["channel"][-1].upper(), min=o["min"], max=o["max"])

pick = R.choice; tri = lambda p=.6: [R.random() < p for _ in range(3)]; spaces = lambda: {"owner_space": pick(list(SP)), "target_space": pick(list(SP))}; side = lambda: pick(["x", "y", "z", "-x", "-y", "-z"]); at = lambda: {"target": pick(["t", "t", "spot"]), "head_tail": pick([0, 0, .4, 1])}
def two(lo, hi, p=.7): m = [None if R.random() > p else (u(lo, (lo + hi) / 2), u((lo + hi) / 2, hi)) for _ in range(3)]; return {"min": [x and x[0] for x in m], "max": [x and x[1] for x in m]}
def some(m): return {k: [x if R.random() < .8 else None for x in v] for k, v in m.items()}
def track_two(a, b):
    x = side(); y = pick([q for q in "xyz" if q != x[-1]]); return {a: x, b: y}
def transformation():
    f, t = pick(["location", "rotation", "scale"]), pick(["location", "rotation", "scale"]); r = {"location": (-1, 1), "rotation": (-90, 90), "scale": (.7, 1.4)}; lo = [u(*r[f]) for _ in range(3)]; wide = lambda x: x + pick([-1, 1]) * u(.2, .8) * (r[f][1] - r[f][0])      # 32 bits need some width
    return {"from": f, "to": t, "from_min": lo, "from_max": [round(wide(x), 3) for x in lo], "to_min": [u(*r[t]) for _ in range(3)], "to_max": [u(*r[t]) for _ in range(3)], "map": [pick(AX) for _ in range(3)], "mix": pick({"location": ["add", "replace"], "rotation": ["add", "replace", "before", "after"], "scale": ["multiply", "replace"]}[t]), "extrapolate": R.random() < .5}
MIX = ["replace", "before_full", "after_full", "before", "after", "before_split", "after_split"]
make = {
    "copy_location": lambda: {**at(), **spaces(), "use": tri(), "invert": tri(.3), "offset": R.random() < .5},
    "copy_rotation": lambda: {**at(), **spaces(), "use": tri(), "invert": tri(.3), "mix": pick(["replace", "add", "before", "after"]), "order": pick(["xyz", "xzy", "yxz", "yzx", "zxy", "zyx"])},
    "copy_scale": lambda: {**at(), **spaces(), "use": tri(), "power": pick([1, .5, 2]), "offset": R.random() < .5, "add": R.random() < .3, "uniform": R.random() < .3},
    "copy_transforms": lambda: {**at(), **spaces(), "mix": pick(MIX)},
    "limit_distance": lambda: {**at(), "mode": pick(["inside", "outside", "surface"]), "distance": u(.3, 1.6)},
    "limit_location": lambda: {"owner_space": pick(list(SP)), **some(two(-.5, .5))}, "limit_rotation": lambda: {"owner_space": pick(list(SP)), "order": pick(["xyz", "zyx", "yzx"]), **two(-150, 150)}, "limit_scale": lambda: {"owner_space": pick(["world", "local"]), **some(two(.8, 1.2))},
    "damped_track": lambda: {**at(), "track": side()}, "locked_track": lambda: {**at(), **track_two("track", "lock")}, "track_to": lambda: {**at(), **track_two("track", "up"), "above": [0, 0, 1], "target_up": R.random() < .4},
    "stretch_to": lambda: {**at(), "rest_length": u(.4, 2), "bulge": u(0, 2), "volume": pick(["xz", "x", "z", "none"]), "keep": pick(["plane_x", "plane_z", "swing_y"]), "bulge_min": pick([None, .8]), "bulge_max": pick([None, 1.3]), "bulge_smooth": pick([0, .5])},
    "child_of": lambda: {"target": "t", "inverse": cols(trs([u(-1, 1) for _ in range(3)], [u(-1, 1) for _ in range(3)], [u(.8, 1.2) for _ in range(3)])), "use_location": pick([[True] * 3, tri()]), "use_rotation": pick([[True] * 3, tri()]), "use_scale": pick([[True] * 3, tri()])},
    "floor": lambda: {**at(), "side": side(), "offset": u(-.3, .3), "use_rotation": R.random() < .5},
    "clamp_to": lambda: {"axis": pick(["auto", "x", "y", "z"]), "cyclic": False}, "follow_path": lambda: {"factor": u(0, 1)}, "follow_path, turned": lambda: {"factor": u(0, 1), "follow": True, "forward": "y", "up": "z", "above": [0, 0, 1]},
    "transformation": lambda: {**at(), **spaces(), **transformation()}, "maintain_volume": lambda: {"owner_space": pick(["world", "local"]), "mode": pick(["strict", "uniform", "single_axis"]), "axis": pick(AX), "volume": u(.6, 1.6)},
    "pivot": lambda: {**({"target": "t"} if R.random() < .5 else {}), "offset": [u(-.5, .5) for _ in range(3)], "relative": R.random() < .5, "when": pick(["always", "always", "x", "-x", "y", "-z"])},
    "armature": lambda: {"targets": pick([[["t", 1]], [["t", .7], ["k", .6]], [["k", .2], ["t", .3], ["root", 1]]])},
    "shrinkwrap": lambda: {"mode": "nearest_surface", "wrap": pick(["on_surface", "inside", "outside", "outside_surface"]), "distance": pick([0, .05, .2])},
    "shrinkwrap, other": lambda: pick([{"mode": "nearest_vertex", "distance": .1}, {"mode": "project", "axis": side(), "distance": .1}, {"mode": "project", "axis": side(), "limit": .6}]),
    "shrinkwrap, by the normal": lambda: pick([{"mode": "nearest_surface", "wrap": "above_surface", "distance": .2}, {"mode": "nearest_surface", "track_normal": side()}]),
    "action": lambda: {"channel": pick(["location_x", "location_y", "rotation_x", "rotation_z", "scale_y"]), "target": "t", "target_space": pick(["local", "world"]), "from": 3, "to": 20, "mix": pick(MIX[1:]), **pick([{}, {}, {"share": u(0, 1)}])}}
out = []
def case(kind, i, stack):
    for o in stack:
        if o.get("target") == "spot" and o.get("target_space") in ("pose", "local_with_parent"): o["target_space"] = "local"      # what is no bone has no such space
    even = i % 4 != 3; pose = {}
    for n in pb.keys(): m = (Vector([u(-.4, .4) for _ in range(3)]), Euler([u(-1.5, 1.5) for _ in range(3)]).to_quaternion(), Vector([1, 1, 1]) if even else Vector([u(.8, 1.25) for _ in range(3)])); put(n, m); pose[n] = raw(m[0]) + raw(m[1]) + raw(m[2])
    space.matrix_world = trs([u(-1, 1) for _ in range(3)], [u(-1, 1) for _ in range(3)]); spot.matrix_world = trs([u(-1, 1) for _ in range(3)], [u(-1, 1) for _ in range(3)]); want = {}
    for infl in (1.0, .37):
        for c in list(pb["b"].constraints): pb["b"].constraints.remove(c)
        for o in stack: add(o, infl)
        way.update_tag(); cu.update_tag()       # a curve already worked out has no path until it is worked out again
        bpy.context.view_layer.update(); want[str(infl)] = [cols(pb["b"].matrix), cols(pb["c"].matrix)]
    out.append({"kind": kind + ("" if even else ", uneven"), "pose": pose, "space": cols(space.matrix_world), "spot": cols(spot.matrix_world), "rules": stack, "want": want})
for kind, f in make.items():
    for i in range(20):
        o = dict(f(), type=kind.split(",")[0])
        if o["type"] == "action" and "share" not in o: lo, hi = {"l": (-.5, .5), "r": (-70, 70), "s": (.8, 1.2)}[o["channel"][0]]; o["min"], o["max"] = lo, hi
        case(kind, i, [o])
for i in range(20): case("four in a row", i, [dict(make[k](), type=k) for k in (pick(["copy_location", "copy_transforms", "child_of"]), pick(["copy_rotation", "transformation"]), pick(["limit_location", "limit_distance", "floor"]), pick(["damped_track", "locked_track", "stretch_to", "limit_rotation"]))])
verts = [raw(BALL @ v.co) for v in me.vertices]
write({"bones": BONES, "object": cols(W), "path": [raw(p) for p in path], "ball": {"verts": verts, "tris": [list(f.vertices) for f in me.polygons]}, "action": AK, "cases": out}, "constraints: %d cases" % len(out))
