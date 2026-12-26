# tests/rig/ref/_lib.py - shared by the references of tests/rig, run by Blender in the background (numbers only, nothing of its source).
# License: AGPL-3.0-or-later (godot_clay). Blender's axes are turned to Godot's when a value is written: (x, y, z) -> (x, z, -y), so that up is +Y
# and what looks to Blender's front (-Y) looks to +Z. The local axes of a bone stay what they are: Y along the bone. Angles are written in degrees.
import json, math, random, sys
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "ref.json"
TURN = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))
BACK = TURN.inverted()

def num(x): return round(float(x), 9)
def vec(p): return [num(p[0]), num(p[2]), num(-p[1])]                # a point of Blender for Godot
def raw(p): return [num(x) for x in p]                              # as it is (values in a bone's own axes)
def bl(p): return Vector((p[0], -p[2], p[1]))                       # a point of Godot for Blender
def mat(m): return cols(TURN @ m)                                   # a matrix of Blender whose own axes stay (a bone)
def cols(m): return [num(m[r][c]) for c in range(4) for r in range(3)]  # the columns x, y, z and the origin, as they are

def clear():
    if bpy.context.object and bpy.context.object.mode != "OBJECT": bpy.ops.object.mode_set(mode="OBJECT")
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    for a in list(bpy.data.armatures): bpy.data.armatures.remove(a)
    for a in list(bpy.data.meshes): bpy.data.meshes.remove(a)
    for a in list(bpy.data.actions): bpy.data.actions.remove(a)

def link(data, name="o"):
    o = bpy.data.objects.new(name, data); bpy.context.collection.objects.link(o); return o

def active(o):
    if bpy.context.object and bpy.context.object.mode != "OBJECT": bpy.ops.object.mode_set(mode="OBJECT")
    for x in bpy.data.objects: x.select_set(False)
    o.select_set(True); bpy.context.view_layer.objects.active = o

def armature(bones, name="rig"):
    """An armature object from bones in Godot's terms: {name, head, tail, roll (degrees), parent, connected}. It is left in edit mode."""
    o = link(bpy.data.armatures.new(name), name); active(o); bpy.ops.object.mode_set(mode="EDIT")
    for b in bones:
        e = o.data.edit_bones.new(b["name"]); assert e.name == b["name"]
        e.head = bl(b["head"]); e.tail = bl(b["tail"]); e.roll = math.radians(b.get("roll", 0))
        if b.get("parent"): e.parent = o.data.edit_bones[b["parent"]]; e.use_connect = b.get("connected", False)
    return o

def edit_bones(o):
    return [{"name": b.name, "head": vec(b.head), "tail": vec(b.tail), "roll": num(math.degrees(b.roll)), "parent": b.parent.name if b.parent else "",
        "connected": b.use_connect, "rest": mat(b.matrix)} for b in o.data.edit_bones]

def write(data, note=""):
    with open(OUT, "w", encoding="utf-8") as f: json.dump(data, f)
    print("[ref] blender %s %s" % (bpy.app.version_string, note))
