# Reference of tests/rig/test_curves.gd: Blender's F-curves: easings, handles, extrapolation, modifiers.   License: AGPL-3.0-or-later (godot_clay).
import os, sys; sys.path.insert(0, os.path.dirname(__file__))
from _lib import *

R = random.Random(21); clear()
o = link(None); o.keyframe_insert("location", index=0, frame=1); BAG = o.animation_data.action.layers[0].strips[0].channelbags[0]
IP = ["CONSTANT", "LINEAR", "BEZIER", "SINE", "QUAD", "CUBIC", "QUART", "QUINT", "EXPO", "CIRC", "BACK", "BOUNCE", "ELASTIC"]
def mods(fc, list_):
    names = {"function": "FNGENERATOR"}
    for m in list_:
        t = m["type"]; f = fc.modifiers.new(names.get(t, t.upper())); setk = lambda **k: [setattr(f, a, v) for a, v in k.items() if v is not None]
        setk(mute=m.get("mute", False))
        if "influence" in m: setk(use_influence=True, influence=m["influence"])
        if m.get("from") is not None: setk(use_restricted_range=True, frame_end=m["to"]); setk(frame_start=m["from"], blend_in=m.get("blend_in", 0), blend_out=m.get("blend_out", 0))
        if t == "generator":
            setk(mode=m.get("mode", "polynomial").upper().replace("FACTORISED", "POLYNOMIAL_FACTORISED"), use_additive=m.get("additive", False)); c = m["coefficients"]
            f.poly_order = len(c) // 2 if m.get("mode") == "factorised" else len(c) - 1
            for i, x in enumerate(c): f.coefficients[i] = x
        elif t == "function": setk(function_type=m["function"].upper(), amplitude=m.get("amplitude"), phase_multiplier=m.get("multiplier"), phase_offset=m.get("offset"), value_offset=m.get("value_offset"), use_additive=m.get("additive", False))
        elif t == "envelope":
            setk(reference_value=m["reference"], default_min=m["low"], default_max=m["high"])
            for x, lo, hi in m["points"]: p = f.control_points.add(x); p.min = lo; p.max = hi
        elif t == "cycles": setk(mode_before=m.get("before", "repeat").upper(), mode_after=m.get("after", "repeat").upper(), cycles_before=m.get("count_before", 0), cycles_after=m.get("count_after", 0))
        elif t == "limits": [setk(**{"use_" + a: True, a: m[a]}) for a in ("min_x", "max_x", "min_y", "max_y") if m.get(a) is not None]
        elif t == "stepped":
            setk(frame_step=m["step"], frame_offset=m.get("offset", 0))
            if m.get("end") is not None: setk(use_frame_end=True, frame_end=m["end"])
            if m.get("start") is not None: setk(use_frame_start=True, frame_start=m["start"])
        elif t == "smooth": setk(sigma=m["sigma"], filter_width=m["width"])
        elif t == "noise": setk(scale=m["scale"], strength=m["strength"], depth=m.get("depth", 0), offset=m.get("offset", 0), phase=m.get("phase", 1), blend_type=m.get("blend", "replace").upper())
def make(keys, ext="constant", smoothing=True, modifiers=()):
    for f in list(BAG.fcurves): BAG.fcurves.remove(f)
    fc = BAG.fcurves.new("location", index=0); fc.auto_smoothing = "CONT_ACCEL" if smoothing else "NONE"; fc.extrapolation = ext.upper(); fc.keyframe_points.add(len(keys))
    for k, d in zip(fc.keyframe_points, keys):
        k.co = (d["frame"], d["value"]); k.interpolation = d.get("interpolation", "bezier").upper(); k.easing = d.get("easing", "auto").upper(); k.back = d.get("back", 1.70158); k.amplitude = d.get("amplitude", 0.8); k.period = d.get("period", 4.1)
        k.handle_left_type = k.handle_right_type = "FREE"; k.handle_left = d.get("left", (d["frame"] - 1, d["value"])); k.handle_right = d.get("right", (d["frame"] + 1, d["value"]))
    for k, d in zip(fc.keyframe_points, keys): k.handle_left_type = d.get("left_type", "auto_clamped").upper(); k.handle_right_type = d.get("right_type", "auto_clamped").upper()
    mods(fc, modifiers); fc.update(); return fc
def hand(fc): return [raw([k.co[0], k.co[1], k.handle_left[0] - k.co[0], k.handle_left[1] - k.co[1], k.handle_right[0] - k.co[0], k.handle_right[1] - k.co[1]]) for k in fc.keyframe_points]
def case(name, keys, ext="constant", smoothing=True, modifiers=(), at=None):
    fc = make(keys, ext, smoothing, modifiers); at = at or [R.uniform(keys[0]["frame"] - 8, keys[-1]["frame"] + 8) for _ in range(60)] + [k["frame"] for k in keys]
    return {"name": name, "keys": keys, "extrapolation": ext, "smoothing": smoothing, "modifiers": list(modifiers), "handles": hand(fc), "at": at, "values": [num(fc.evaluate(x)) for x in at]}
def rnd(n, types, ip=None, step=(1, 2, 3, 5, 8, 13)):
    x = R.randint(-5, 5); out = []
    for i in range(n):
        t = R.choice(types); t = t if isinstance(t, tuple) else (t, t); v = round(R.uniform(-3, 3), 2)
        out.append({"frame": x, "value": v, "left": [x - R.uniform(.2, 3), v + R.uniform(-1, 1)], "right": [x + R.uniform(.2, 3), v + R.uniform(-1, 1)], "left_type": t[0], "right_type": t[1], "interpolation": R.choice(ip) if ip else "bezier"}); x += R.choice(step)
    return out

low = [i.lower() for i in IP]; every = [20 * i / 199 for i in range(200)]; ease = []
for ip in low:
    for e in ("auto", "ease_in", "ease_out", "ease_in_out"):
        k = [{"frame": 0, "value": 1, "interpolation": ip, "easing": e, "right": [6, 3], "right_type": "free", "left_type": "free"}, {"frame": 20, "value": 4, "left": [13, 3.8], "left_type": "free", "right_type": "free"}]; ease.append(case("%s %s" % (ip, e), k, at=every))
for a, p, y in ((5, 4.1, 4), (3, 6, 4), (1.5, 6, 4), (0, 6, 4), (0, 0, 4), (1.5, 6, -2), (6, 7, -2), (2, 0, 9)):
    for e in ("ease_in", "ease_out", "ease_in_out"): ease.append(case("elastic %s %s %s %s" % (e, a, p, y), [{"frame": 0, "value": 1, "interpolation": "elastic", "easing": e, "amplitude": a, "period": p}, {"frame": 20, "value": y}], at=every))
for hr, hl in (((8, 3), (1, 5)), ((14, 3), (8, 5)), ((14, 3), (-3, 5)), ((3, 2), (1, 1)), ((-2, 1), (9, 5)), ((2, 1), (12, 3)), ((0, 2), (10, 1))):      # handles that pass each other, or the other key
    ease.append(case("handles %s %s" % (hr, hl), [{"frame": 0, "value": 0, "right": hr, "right_type": "free", "left_type": "free"}, {"frame": 10, "value": 4, "left": hl, "left_type": "free", "right_type": "free"}], at=[10 * i / 199 for i in range(200)]))

A, C, V, F, L = "auto", "auto_clamped", "vector", "free", "aligned"; handles = []
for name, types in (("auto", [A]), ("clamped", [C]), ("auto and clamped", [A, C]), ("with free", [A, C, F]), ("with vector", [A, C, V]), ("with aligned", [A, C, L]), ("all five", [A, C, V, F, L]), ("two kinds on a key", [A, C, (A, F), (F, A), (A, V), (V, A), (V, F), (F, V)])):
    for i in range(12): handles.append(case(name, rnd(7, types, ["bezier", "bezier", "linear", "sine"] if i % 4 == 3 else None), "linear" if i % 3 == 2 else "constant", i % 2 == 0))
for i in range(12): handles.append(case("going round", rnd(6, [[A], [C], [A, C], [A, V, F, C]][i % 4]), "constant", i % 3 != 2, [{"type": "cycles", "before": "repeat", "after": "repeat_offset" if i % 2 else "repeat"}]))
for i in range(6): handles.append(case("few keys", rnd(1 + i % 3, [C]), "linear" if i % 2 else "constant"))

K = [{"frame": x, "value": y, "left_type": A, "right_type": A} for x, y in ((0, 0), (10, 5), (14, 6), (30, 2), (36, 9))]
one = {"generator": [{"coefficients": [1, .2, -.01]}, {"coefficients": [.1, .3, .05, -.2], "mode": "factorised"}, {"coefficients": [1, .2], "additive": True}],
    "function": [{"function": f, "amplitude": 2, "multiplier": .3, "offset": .4, "value_offset": .7, "additive": i % 2 == 1} for i, f in enumerate(("sin", "cos", "tan", "sqrt", "ln", "sinc"))],
    "envelope": [{"reference": 1, "low": -2, "high": 3, "points": [[5, -1, 1], [12, 0, 4], [25, -3, 2]]}, {"reference": 0, "low": -1, "high": 1, "points": [[12, 0, 4]]}],
    "cycles": [{"before": a, "after": b, "count_before": n, "count_after": m} for a, b, n, m in (("repeat", "repeat", 0, 0), ("repeat_offset", "repeat_offset", 0, 0), ("mirror", "mirror", 0, 0), ("none", "repeat", 0, 1), ("repeat_offset", "mirror", 1, 2), ("repeat", "repeat_offset", 2, 1), ("mirror", "none", 1, 0))],
    "limits": [{"min_x": 8, "max_x": 20, "max_y": 5.5}, {"min_y": 1, "max_y": 5}, {"min_x": 3}],
    "stepped": [{"step": 4}, {"step": 4, "offset": 1}, {"step": 3.5, "offset": 1, "start": 8, "end": 20}],
    "smooth": [{"sigma": 1.0, "width": 6}, {"sigma": .33, "width": 6}, {"sigma": 2.0, "width": 1}]}
wide = [-90 + 230 * i / 199 for i in range(200)] + [-72, -36, 0, 36, 72, 108]; modifiers = []
def pick(kind=None):
    kind = kind or R.choice(["generator", "function", "envelope", "cycles", "limits", "stepped"]); m = dict(R.choice(one[kind]), type=kind); return m
for kind, list_ in one.items():
    for m in list_:
        m = dict(m, type=kind)      # a stepped one with its own start and end cannot be given a range too by script: the names are the same
        modifiers.append(case(kind, K, "linear" if kind in ("limits", "stepped") else "constant", True, [m], wide))
        if not m.get("end"): modifiers.append(case(kind + ", partly", K, "constant", True, [dict(m, **{"influence": .6, "from": 6, "to": 60, "blend_in": 5, "blend_out": 12})], wide))
for i in range(24):
    s = [pick("cycles" if i % 3 == 0 else "smooth" if i % 3 == 1 else None)] + [pick() for _ in range(2 if i % 2 else 1)]
    for m in s:
        if R.random() < .4: m["influence"] = round(R.uniform(.2, .9), 2)
        if R.random() < .3 and not m.get("end"): m.update({"from": 4, "to": 50, "blend_in": 6, "blend_out": 9})
        if R.random() < .1: m["mute"] = True
    modifiers.append(case("stack %s" % "+".join(m["type"] for m in s), K, "constant", True, s, wide))
noise = []
for d in (0, 1, 3):
    fc = make([{"frame": 0, "value": 0}], modifiers=[{"type": "noise", "scale": 4, "strength": 1, "depth": d}]); v = [fc.evaluate(x / 3) for x in range(-3000, 3000)]; m = sum(v) / len(v)
    noise.append({"depth": d, "mean": m, "spread": math.sqrt(sum((x - m) ** 2 for x in v) / len(v)), "low": min(v), "high": max(v), "steepest": max(abs(a - b) * 3 for a, b in zip(v, v[1:]))})

# keys put in and taken out
steps = []; fc = make(rnd(5, [A, C]), "constant", True); start = [{"frame": k.co[0], "value": k.co[1], "left": list(k.handle_left), "right": list(k.handle_right), "left_type": k.handle_left_type.lower(), "right_type": k.handle_right_type.lower()} for k in fc.keyframe_points]
for i in range(14):
    if i % 3 == 2: k = R.choice(list(fc.keyframe_points)); op = ["remove", num(k.co[0])]; fc.keyframe_points.remove(k)
    else: op = ["insert", R.choice([k.co[0] for k in fc.keyframe_points]) if i % 4 == 0 else R.randint(-10, 40), round(R.uniform(-3, 3), 2)]; fc.keyframe_points.insert(op[1], op[2])
    fc.update(); steps.append({"op": op, "handles": hand(fc)})
write({"ease": ease, "handles": handles, "modifiers": modifiers, "noise": noise, "edit": {"keys": start, "steps": steps}}, "curves: %d easings, %d sets of handles, %d modifiers" % (len(ease), len(handles), len(modifiers)))
