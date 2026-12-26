# Run by tests/rig/run.sh after test_import.gd: Blender opens the GLB files Godot wrote and must have every vertex where Godot has it.
# License: AGPL-3.0-or-later (godot_clay).    blender -b --factory-startup --python-exit-code 1 -P tests/rig/after_import.py -- out/test/rig/import_again.json
import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "ref"))
from _lib import *
from mathutils.kdtree import KDTree
worst = {"rest": 0, "moving": 0}; files = 0; bad = []
for say in json.load(open(OUT)):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.context.scene.render.fps = 24; bpy.ops.import_scene.gltf(filepath=say["file"]); sc = bpy.context.scene; files += 1
    rigs = [o for o in bpy.data.objects if o.type == "ARMATURE"]; skins = [o for o in bpy.data.objects if o.type == "MESH" and any(m.type == "ARMATURE" for m in o.modifiers)]
    if len(rigs) != 1 or not skins or not bpy.data.actions: bad.append("%s: %d armatures, %d skins, %d actions" % (os.path.basename(say["file"]), len(rigs), len(skins), len(bpy.data.actions))); continue
    first = min(a.frame_range[0] for a in bpy.data.actions); tree = KDTree(len(say["rest"])); tall = max(p[1] for p in say["rest"]) - min(p[1] for p in say["rest"])
    for i, p in enumerate(say["rest"]): tree.insert(p, i)
    tree.balance(); rigs[0].data.pose_position = "REST"; bpy.context.view_layer.update(); to = {}
    for o in skins:
        ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get()); to[o.name] = []
        for v in ev.to_mesh().vertices: q, i, d = tree.find(vec(ev.matrix_world @ v.co)); to[o.name].append(i); worst["rest"] = max(worst["rest"], d / tall)
    rigs[0].data.pose_position = "POSE"
    for f, places in say["frames"].items():
        sc.frame_set(int(round(first + int(f) - 1)))
        for o in skins:
            ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
            for v, i in zip(ev.to_mesh().vertices, to[o.name]): worst["moving"] = max(worst["moving"], (Vector(vec(ev.matrix_world @ v.co)) - Vector(places[i])).length / tall)
ok = files > 0 and not bad and max(worst.values()) < 2e-4
print("[rig import] blender reads %d files: at rest %.7f, moving %.7f of the body's height off%s" % (files, worst["rest"], worst["moving"], "; " + "; ".join(bad) if bad else "")); print("[rig import] AFTER %s" % ("ok" if ok else "FAIL")); sys.exit(0 if ok else 1)
