# Reference of tests/rig/test_import.gd: characters of several sizes, builds, rest poses and habits of naming, made and written by Blender (GLB and FBX),
# with where Blender's own skin has every vertex.   License: AGPL-3.0-or-later (godot_clay).
import os, sys; sys.path.insert(0, os.path.dirname(__file__))
from _lib import *
R = random.Random(21); u = R.uniform; DIR = os.path.dirname(os.path.abspath(OUT)).replace("\\", "/")
S3 = ("Left", "Right"); FI = ("Thumb", "Index", "Middle", "Ring", "Pinky")
def names(style):
    sd = lambda s: {"unreal": "_" + s[0].lower(), "rigify": "." + s[0]}.get(style, ""); d = {}
    mid = {"mixamo": ["mixamorig:Hips", "mixamorig:Spine", "mixamorig:Spine1", "mixamorig:Spine2", "mixamorig:Neck", "mixamorig:Head"], "unreal": ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head"], "rigify": ["DEF-hips", "DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-neck", "DEF-head"],
        "vrm": ["J_Bip_C_Hips", "J_Bip_C_Spine", "J_Bip_C_Chest", "J_Bip_C_UpperChest", "J_Bip_C_Neck", "J_Bip_C_Head"], "biped": ["Bip01 Pelvis", "Bip01 Spine", "Bip01 Spine1", "Bip01 Spine2", "Bip01 Neck", "Bip01 Head"], "daz": ["hip", "abdomenLower", "abdomenUpper", "chestLower", "neckLower", "head"]}[style]
    for a, b in zip(("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"), mid): d[a] = b
    limb = {"mixamo": ["Shoulder", "Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot", "ToeBase"], "unreal": ["clavicle", "upperarm", "lowerarm", "hand", "thigh", "calf", "foot", "ball"], "rigify": ["DEF-shoulder", "DEF-upper_arm", "DEF-forearm", "DEF-hand", "DEF-thigh", "DEF-shin", "DEF-foot", "DEF-toe"],
        "vrm": ["Shoulder", "UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot", "ToeBase"], "biped": ["Clavicle", "UpperArm", "Forearm", "Hand", "Thigh", "Calf", "Foot", "Toe0"], "daz": ["Collar", "ShldrBend", "ForearmBend", "Hand", "ThighBend", "Shin", "Foot", "Toe"]}[style]
    for s in S3:
        for a, b in zip(("Shoulder", "Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot", "ToeBase"), limb): d[s + a] = {"mixamo": "mixamorig:" + s + b, "vrm": "J_Bip_%s_%s" % (s[0], b), "biped": "Bip01 %s %s" % (s[0], b), "daz": s[0].lower() + b}.get(style, b + sd(s))
        for f, F in enumerate(FI):
            for k in (1, 2, 3): d["%sHand%s%d" % (s, F, k)] = {"mixamo": "mixamorig:%sHand%s%d" % (s, F, k), "unreal": "%s_%02d%s" % (F.lower(), k, sd(s)), "rigify": "DEF-%s%s.%02d%s" % ("" if f == 0 else "f_", F.lower(), k, sd(s)), "vrm": "J_Bip_%s_%s%d" % (s[0], "Little" if f == 4 else F, k), "biped": "Bip01 %s Finger%d%s" % (s[0], f, "" if k == 1 else k - 1), "daz": "%s%s%d" % (s[0].lower(), "Mid" if f == 2 else F, k)}[style]
    return d
def body(arms, toes, tall):       # places in Blender's axes, facing -Y, its left on +X
    d = {"Hips": (0, 0, .98), "Spine": (0, .01, 1.08), "Spine1": (0, .02, 1.2), "Spine2": (0, .02, 1.33), "Neck": (0, .02, 1.48), "Head": (0, 0, 1.58), "HeadTop": (0, 0, 1.8)}
    for s, x in zip(S3, (1, -1)):
        T = Matrix.Rotation(math.radians(arms) * x, 3, "Y"); at = Vector((x * .18, .03, 1.43)); q = lambda dx, dy, dz: tuple(at + T @ Vector((x * dx, dy, dz)))
        d[s + "Shoulder"] = (x * .04, .02, 1.42); d[s + "Arm"] = tuple(at); d[s + "ForeArm"] = q(.28, .012, 0); d[s + "Hand"] = q(.54, 0, 0)
        for f, F in enumerate(FI):
            for k in (1, 2, 3, 4): d["%sHand%s%d" % (s, F, k)] = q(.57 + .03 * k, -.03 - .012 * k, -.01) if f == 0 else q(.6 + .032 * k, -.055 + .025 * f, 0)
        N = Matrix.Rotation(math.radians(toes) * x, 3, "Z"); a = Vector((x * .1, .02, .09)); d[s + "UpLeg"] = (x * .1, 0, .92); d[s + "Leg"] = (x * .1, -.01, .5); d[s + "Foot"] = tuple(a); d[s + "ToeBase"] = tuple(a + N @ Vector((0, -.13, -.07))); d[s + "Toe_End"] = tuple(a + N @ Vector((0, -.2, -.07)))
    return {k: Vector(v) * tall / 1.8 for k, v in d.items()}
UP = {"Spine": "Hips", "Spine1": "Spine", "Spine2": "Spine1", "Neck": "Spine2", "Head": "Neck"}; TO = {"Hips": "Spine", "Spine": "Spine1", "Spine1": "Spine2", "Spine2": "Neck", "Neck": "Head", "Head": "HeadTop"}
for s in S3:
    for a, b, c in (("Shoulder", None, "Arm"), ("Arm", "Shoulder", "ForeArm"), ("ForeArm", "Arm", "Hand"), ("Hand", "ForeArm", "HandMiddle1"), ("UpLeg", None, "Leg"), ("Leg", "UpLeg", "Foot"), ("Foot", "Leg", "ToeBase"), ("ToeBase", "Foot", "Toe_End")): UP[s + a] = s + b if b else "Spine2" if a == "Shoulder" else "Hips"; TO[s + a] = s + c
    for F in FI:
        for k in (1, 2, 3): UP["%sHand%s%d" % (s, F, k)] = s + "Hand" if k == 1 else "%sHand%s%d" % (s, F, k - 1); TO["%sHand%s%d" % (s, F, k)] = "%sHand%s%d" % (s, F, k + 1)
def person(n, style, tall, arms, toes, yaw, across, blank, fbx):
    clear(); P = body(arms, toes, tall); N = names(style); Y = Matrix.Rotation(math.radians(yaw), 3, "Z"); keep = list(TO); map_ = {k: ("bone_%02d" % i if blank else N[k]) for i, k in enumerate(keep)}
    if blank: R.shuffle(keep); map_ = {k: "bone_%02d" % i for i, k in enumerate(keep)}
    o = link(bpy.data.armatures.new("rig"), "rig"); active(o); bpy.ops.object.mode_set(mode="EDIT"); E = o.data.edit_bones; rt = E.new("bone_root" if blank else "root"); rt.head = (0, 0, 0); rt.tail = (0, .2 * tall, 0)
    for k in TO:
        e = E.new(map_[k]); e.head = Y @ P[k]; t = Y @ P[TO[k]]; e.tail = e.head + (t - e.head).cross(Vector((.3, .8, .5))).normalized() * .05 * tall if across else t; e.roll = u(-3, 3) if n % 2 else 0
    for k in TO: E[map_[k]].parent = E[map_[UP[k]]] if k in UP else rt
    bpy.ops.object.mode_set(mode="OBJECT"); verts = []; faces = []; W = []
    for k in TO:       # a box of three rings along each bone; the first ring goes half with the bone before it
        a = Y @ P[k]; b = Y @ P[TO[k]]; d = (b - a).normalized(); x = d.orthogonal().normalized(); y = d.cross(x); r = .012 * tall if "Hand" in k and k[-1].isdigit() else .035 * tall
        for q, sh in enumerate((0, .5, 1)):
            for i in range(4): c = i * math.pi / 2; verts.append(a.lerp(b, sh) + (x * math.cos(c) + y * math.sin(c)) * r * (1 - .3 * sh)); W.append({map_[k]: .5, map_[UP[k]]: .5} if q == 0 and k in UP else {map_[k]: 1})
        z = len(verts) - 12
        for q in (0, 4):
            for i in range(4): faces.append((z + q + i, z + q + (i + 1) % 4, z + q + 4 + (i + 1) % 4, z + q + 4 + i))
        faces += [(z + 3, z + 2, z + 1, z), (z + 8, z + 9, z + 10, z + 11)]
    me = bpy.data.meshes.new("body"); me.from_pydata(verts, [], faces); m = link(me, "body"); m.parent = o; m.modifiers.new("rig", "ARMATURE").object = o
    for k in TO: m.vertex_groups.new(name=map_[k])
    for i, w in enumerate(W): [m.vertex_groups[b].add([i], v, "REPLACE") for b, v in w.items()]
    pb = o.pose.bones; sc = bpy.context.scene; sc.render.fps = 24; sc.frame_start = 1; sc.frame_end = 13; hips = pb[map_["Hips"]]
    for f in (1, 5, 9, 13):
        for p in pb:
            if p.name in ("root", "bone_root"): continue
            p.rotation_mode = "QUATERNION"; p.rotation_quaternion = Euler([u(-.5, .5) for _ in range(3)]).to_quaternion(); p.keyframe_insert("rotation_quaternion", frame=f)
        hips.location = [u(-.1, .1) * tall for _ in range(3)]; hips.keyframe_insert("location", frame=f)
    path = "%s/person%d.%s" % (DIR, n, "fbx" if fbx else "glb"); bpy.ops.object.select_all(action="SELECT")
    if fbx: bpy.ops.export_scene.fbx(filepath=path, add_leaf_bones=n % 3 == 0, bake_anim_simplify_factor=0, bake_anim_use_nla_strips=False, bake_anim_use_all_actions=False)
    else: bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_animation_mode="ACTIVE_ACTIONS", export_force_sampling=True, export_yup=True)
    want = {}
    for f in (1, 4, 9, 13): sc.frame_set(f); ev = m.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); want[str(f)] = [vec(m.matrix_world @ v.co) for v in ev.vertices]
    out.append({"file": path, "style": style, "blank": blank, "tall": tall, "yaw": yaw, "arms": arms, "names": map_, "rest": [vec(Vector(v)) for v in verts], "want": want, "heads": {map_[k]: vec(Y @ P[k]) for k in TO}})
out = []
for n, a in enumerate((("mixamo", 1.8, 0, 0, 0, False, False), ("unreal", 1.1, 45, 12, 90, True, False), ("rigify", 2.6, 20, 0, 180, False, False), ("vrm", 1.5, 0, 5, -60, True, False), ("biped", 1.75, 60, 15, 0, True, False), ("daz", 3.2, 45, 0, 30, False, False), ("mixamo", 1.3, 45, 10, 0, True, True), ("mixamo", 2.0, 0, 0, 140, False, True))):
    for fbx in (False, True): person(len(out), *a, fbx)
write({"people": out}, "import: %d files" % len(out))
