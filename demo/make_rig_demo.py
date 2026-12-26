#!/usr/bin/env python
# demo/make_rig_demo.py - writes demo/rig_demo.json: a plain body that walks, turns on the spot, sits down and lifts both arms.
# License: AGPL-3.0-or-later (godot_clay).    python demo/make_rig_demo.py        writes demo/rig_demo.json and demo/rig_hold.json (hold_demo below)
# Only the goals are made here (feet, knees, hips, arms); the legs are found by the rules "ik" in the file. A foot turns about its heel, then its ball, and
# stands still in between. Metres, degrees, +Y up, facing +Z, the body's left on +X.
import json, math

HIP, KNEE, ANKLE, BALL, FLAT, HEEL, ROUND = .93, .5, .09, .125, .032, -.028, .036       # height of the joints; the ball of the foot: before the ankle and high; the middle of the round heel: behind it and high
THIGH, SHIN = math.hypot(HIP - KNEE, .012), math.hypot(KNEE - ANKLE, .012); LEG = THIGH + SHIN; WIDE = .095
ease = lambda t: (lambda x: x * x * (3 - 2 * x))(min(1., max(0., t)))
mix = lambda a, b, t: a + (b - a) * t
def bones():
    out = [("hips", (0, .96, 0), (0, 1.08, 0), ""), ("spine", (0, 1.08, 0), (0, 1.24, .005), "hips"), ("chest", (0, 1.24, .005), (0, 1.45, -.01), "spine"), ("neck", (0, 1.45, -.01), (0, 1.54, .005), "chest"), ("head", (0, 1.54, .005), (0, 1.75, .02), "neck")]
    a = math.radians(45); up = lambda l: (.17 + l * math.cos(a), 1.42 - l * math.sin(a))
    e, w, h = up(.28), up(.53), up(.7)
    out += [("collar.L", (.03, 1.41, 0), (.17, 1.42, -.01), "chest"), ("upper_arm.L", (.17, 1.42, -.01), (*e, -.018), "collar.L"), ("forearm.L", (*e, -.018), (*w, 0), "upper_arm.L"), ("hand.L", (*w, 0), (*h, .01), "forearm.L"),
        ("thigh.L", (WIDE, HIP, 0), (WIDE, KNEE, .012), "hips"), ("shin.L", (WIDE, KNEE, .012), (WIDE, ANKLE, 0), "thigh.L"), ("foot.L", (WIDE, ANKLE, 0), (WIDE, FLAT, BALL), "shin.L"), ("toe.L", (WIDE, FLAT, BALL), (WIDE, FLAT, BALL + .06), "foot.L"),
        ("foot_goal.L", (WIDE, ANKLE, 0), (WIDE, FLAT, BALL), ""), ("knee_goal.L", (WIDE, KNEE, .7), (WIDE, KNEE, .8), "")]
    return [{"name": n, "head": [round(x, 5) for x in a], "tail": [round(x, 5) for x in b], "parent": p} for n, a, b, p in out]

class Foot:       # where the ankle is, how the foot is pitched (heel up +) and which way it looks, frame by frame
    def __init__(s, side): s.side = side; s.rows = []
    def add(s, x, y, z, pitch, yaw): s.rows.append((x, y, z, pitch, yaw))
def about(ground, pitch, yaw):       # the ankle over a foot whose ankle's shadow is `ground` when it is flat, turned about the joint of the toes (pitch > 0) or rolled on its round heel, which is a little higher than the ball while the foot is flat
    r, up, roll = (BALL, FLAT, 0) if pitch > 0 else (HEEL, ROUND, ROUND); p = math.radians(pitch); f = r + roll * p - r * math.cos(p) + (ANKLE - up) * math.sin(p); y = up + (ANKLE - up) * math.cos(p) + r * math.sin(p) - .0085 * min(1, max(0, -pitch / 12))
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw)); return ground[0] + s * f, y, ground[1] + c * f
def swing(foot, a, b, pa, pb, ya, yb, n, high):
    A, B = about(a, pa, ya), about(b, pb, yb)
    for k in range(1, n + 1):
        t = k / n; e = ease(t); q = mix(pa, pb, ease(t)); foot.add(mix(A[0], B[0], e), mix(A[1], B[1], e) + high * math.sin(math.pi * t) ** (1 + t), mix(A[2], B[2], e), q, mix(ya, yb, e))
def stand(foot, at, yaw, n):
    for _ in range(n): foot.add(*about(at, 0, yaw), 0, yaw)

# ---- the walk -------------------------------------------------------------------------------------------------------
# Planned from the leg: how far the knee is bent (180 = folded) when the heel comes down, when the body is over the foot and when the toes leave. V m a frame,
# PACE frames a step, AIR frames a foot is off the ground, REACH how far before the hips it comes down; the hips go up and down by WAVE about MID and are highest
# TOP frames after a landing. Found by a search for: knee 5 at the heel, 16 to 20 when the weight comes on it, 11 to 14 over the foot, 34 when the toes leave.
V, PACE, AIR, REACH, STEPS = .0519, 12, 10, .2803, 7; MID, WAVE, TOP = .9072, .0174, 5.95; ROLL, RISE, TOES, PEAK = 3, 5, 52, 59       # heel to flat, heel up in frames; degrees: heel up at the end, knee in the air
SWAY, YAW, TILT = .02, 5, 2       # the hips over the standing foot (m), turned with the leg in front, lower on the side of the leg in the air (degrees)
bend = lambda l: 180 - math.degrees(math.acos(max(-1., min(1., (THIGH ** 2 + SHIN ** 2 - l * l) / (2 * THIGH * SHIN))))); reach = lambda k: math.sqrt(THIGH ** 2 + SHIN ** 2 + 2 * THIGH * SHIN * math.cos(math.radians(k)))
def curve(a, da, b, db, t, n): return a * (2 * t ** 3 - 3 * t * t + 1) + da * n * (t ** 3 - 2 * t * t + t) + b * (3 * t * t - 2 * t ** 3) + db * n * (t ** 3 - t * t)
def smooth(v, w):
    out = []
    for i in range(len(v)):
        a = b = 0.
        for k in range(-3 * w, 3 * w + 1): g = math.exp(-.5 * (k / w) ** 2); a += v[min(len(v) - 1, max(0, i + k))] * g; b += g
        out.append(a / b)
    return out
def walk(first, wide):       # {side: [(x, y, z, pitch) of the ankle a frame]}, the hips' z, height and pace (0..1) a frame, the frames of landing
    land = [first + AIR + k * PACE for k in range(STEPS)]; last = land[-2]; end = land[-1] + 8; pace = lambda t, slow: ease((t - first + 2) / 18) * (1 - ease((t - slow) / 15)); lo, hi = last - 14, last + 6
    for _ in range(50): slow = (lo + hi) / 2; lo, hi = (slow, hi) if sum(V * pace(t + .5, slow) for t in range(last, end + 20)) < REACH * .9 else (lo, slow)       # slows down so that the hips come to stand over the last place
    z = [0.] * (end + 21); w = [pace(t, slow) for t in range(end + 21)]
    for t in range(end + 19, -1, -1): z[t] = z[t + 1] - V * pace(t + .5, slow)
    beat = [w[t] * math.cos(math.pi * (t - land[0]) / PACE) for t in range(end + 21)]; over = [w[t] * math.sin(math.pi * (t - land[0]) / PACE) for t in range(end + 21)]       # +1: the left foot comes down in front; the body is over the left foot
    joint = lambda t, side: (side * WIDE + SWAY * over[t], side * WIDE * math.sin(math.radians(TILT * over[t])), z[t] + side * WIDE * math.sin(math.radians(YAW * beat[t])))       # where the thigh hangs, its height from the middle of the hips
    stood, plan = {}, {}
    for side in (1, -1):       # where each foot stands: heel first, flat, then over the ball
        rows = stood[side] = {}; place, x, came = z[0], side * WIDE, None; plan[side] = []
        for t1 in [t for k, t in enumerate(land) if (k % 2 == 0) == (side > 0)] + [None]:
            off = end if t1 is None else t1 - AIR; up = 0 if t1 is None else TOES * mix(.6, 1, w[off])
            for t in range(came or 0, off + 1):
                p = -20 * w[came] ** .5 * (1 - (t - came) / ROLL) ** 1.15 if came is not None and t - came < ROLL else 0.
                if up and t > off - RISE: p = up * ((t - off + RISE) / RISE) ** 2.1
                g = about((x, place), p, 0); rows[t] = (g[0], g[1], g[2], p)
            if t1 is None: break
            x, place = (side * wide, joint(t1, side)[2] + REACH * w[t1] ** .5) if t1 < last else (side * WIDE, 0.); plan[side].append((off, t1)); came = t1
    y = [mix(ANKLE + reach(9), MID + WAVE * math.cos(2 * math.pi * (t - land[0] - TOP) / PACE), w[t] ** 2) - abs(joint(t, 1)[1]) for t in range(end + 1)]
    less = [0.] * (end + 1)       # no higher than a standing leg reaches; what is taken away comes and goes softly
    for side, r in stood.items():
        for t in r: a = joint(t, side); less[t] = max(less[t], y[t] - r[t][1] + a[1] - math.sqrt(reach(4) ** 2 - (r[t][0] - a[0]) ** 2 - (r[t][2] - a[2]) ** 2))
    y = [a - b for a, b in zip(y, smooth([max(less[max(0, t - 3):t + 4]) for t in range(end + 1)], 1))]
    for side, rows in stood.items():       # in the air: the knee folds and opens, the leg swings through from the hip
        def leg(t): a = joint(t, side); d = [rows[t][0] - a[0], y[t] + a[1] - rows[t][1], rows[t][2] - a[2]]; return bend(math.hypot(*d)), math.degrees(math.atan2(d[2], d[1]))
        for off, t1 in plan[side]:
            (k0, q0), (kb, qb), (k1, q1) = leg(off), leg(off - 1), leg(t1); top, a, b, still = mix(48, PEAK, w[off]), rows[off], rows[t1], t1 == land[-1]
            for t in range(off + 1, t1):
                s = (t - off) / AIR; k = curve(k0, k0 - kb, top, 0, s / .36, AIR * .36) if s < .36 else curve(top, 0, k1, -1 if still else -8, (s - .36) / .64, AIR * .64); q = math.radians(curve(q0, q0 - qb, q1, 0 if still else -1.5, s, AIR)); o = joint(t, side); x = mix(a[0], b[0], ease(s)); l = math.sqrt(reach(k) ** 2 - (x - o[0]) ** 2)
                rows[t] = (x, y[t] + o[1] - l * math.cos(q) + (.015 * math.sin(math.pi * s) if still else 0), o[2] + l * math.sin(q), curve(a[3], 3, b[3], 0 if still else -1, s, AIR))
    return stood, z, y, beat, over, w, end + 1

L, R = Foot(1), Foot(-1); marks = {}
steps, way, high_, beat, over, pace_, end = walk(12, .07)
for foot in (L, R): foot.rows = [(*steps[foot.side][t], 0) for t in range(end)]
body = [(0, way[t], 0) for t in range(end)]; marks["walk"] = [8, end - 6]
# on the spot: small steps round the middle
TURN = 180; seq = [(L, 55), (R, 100), (L, 150), (R, 180), (L, 180)]; yaw = {L: 0, R: 0}; spot = lambda foot, y: (foot.side * WIDE * math.cos(math.radians(y)), -foot.side * WIDE * math.sin(math.radians(y))); start = len(body)
for foot, to in seq:
    other = R if foot is L else L; stand(foot, spot(foot, yaw[foot]), yaw[foot], 2); swing(foot, spot(foot, yaw[foot]), spot(foot, to), 0, 0, yaw[foot], to, 9, .045); stand(other, spot(other, yaw[other]), yaw[other], 11); yaw[foot] = to
stand(L, spot(L, TURN), TURN, 10); stand(R, spot(R, TURN), TURN, 10); y = smooth([(L.rows[f][4] + R.rows[f][4]) / 2 for f in range(start - 20, len(L.rows))] + [TURN] * 20, 4)[20:len(L.rows) - start + 20]
body += [(0, 0, v) for v in y]; marks["turn"] = [start + 1, len(body)]
# down onto the stool behind, a rest, and both arms up
sit = len(body); N = 34 + 14 + 26 + 40; stand(L, spot(L, TURN), TURN, N); stand(R, spot(R, TURN), TURN, N); body += [(0, 0, TURN)] * N; marks["sit"] = [sit + 1, sit + 34]; marks["arms"] = [sit + 49, sit + 74]; n = len(body)
down = [ease((f - sit) / 33) for f in range(n)]; arms = [ease((f - sit - 48) / 26) for f in range(n)]; SEAT, BACK = .455, .36

def turned_to(d0, p0, d1, p1):       # degrees about x, y, z (y last) that bring direction d0 to d1 and the palm p0 to p1
    def frame(d, p):
        d = [x / math.hypot(*d) for x in d]; k = sum(a * b for a, b in zip(d, p)); p = [a - k * b for a, b in zip(p, d)]; p = [x / math.hypot(*p) for x in p]; return d, p, [d[1] * p[2] - d[2] * p[1], d[2] * p[0] - d[0] * p[2], d[0] * p[1] - d[1] * p[0]]
    A, B = frame(d0, p0), frame(d1, p1); m = [[sum(B[k][i] * A[k][j] for k in range(3)) for j in range(3)] for i in range(3)]; return [math.degrees(v) for v in (math.asin(-m[1][2]), math.atan2(m[0][2], m[2][2]), math.atan2(m[1][0], m[1][1]))]
ARM = next([(b - a) / math.dist(q["head"], q["tail"]) for a, b in zip(q["head"], q["tail"])] for q in bones() if q["name"] == "hand.L")
def bent(a, k):       # the elbow of the arm on side k bent by a degrees, the forearm to the front
    c, q = math.cos(math.radians(a)), math.sin(math.radians(a)); x, y, z = turned_to(ARM, (0, 0, 1), (ARM[0] * c, ARM[1] * c, ARM[2] * c + q), (-ARM[0] * q, -ARM[1] * q, c - ARM[2] * q)); return x, y * k, z * k

keys = {k: [] for k in ("hips", "spine", "chest", "head", "collar.L", "collar.R", "upper_arm.L", "upper_arm.R", "forearm.L", "forearm.R", "hand.L", "hand.R", "toe.L", "toe.R", "foot_goal.L", "foot_goal.R", "knee_goal.L", "knee_goal.R")}
pad = lambda v, late=0: [v[max(0, f - late)] if f < end else 0. for f in range(n)]; walking, side, late, over = pad(pace_), pad(beat), pad(beat, 2), pad(over)       # the forearms and the head come two frames later
lean = [math.sin(math.pi * d) * 34 + 3 * d for d in down]; want = [high_[f] if f < end else mix(high_[-1], SEAT + .09, down[f]) for f in range(n)]; sway = [SWAY * v for v in over]; high = []
def hip(f, s, y):
    x, z, a = body[f]; a = math.radians(a); bx, bz = s * WIDE + sway[f], -BACK * ease(down[f] * 1.15); return x + bx * math.cos(a) + bz * math.sin(a), y, z - bx * math.sin(a) + bz * math.cos(a)
for f in range(n):       # no higher than both legs reach; the walk has its own heights
    y = want[f]
    for foot in (L, R) if f >= end else (): h = hip(f, foot.side, 0); r = foot.rows[f]; flat = math.hypot(h[0] - r[0], h[2] - r[2]); y = min(y, r[1] + math.sqrt(max(.01, (LEG * .9965) ** 2 - flat * flat)))
    high.append(y)
low = [min(high[max(0, f - 3):f + 4]) for f in range(n)]; high = [b if f < end else min(a, b) for f, (a, b) in enumerate(zip(smooth(low, 2), high))]
R3 = lambda *v: [round(float(x), 4) + 0. for x in v]
for f in range(n):
    x, z, yaw_ = body[f]; F = f + 1; w = walking[f]; s = side[f]; d = down[f]; u = arms[f]; h = hip(f, 0, high[f] + .03); add = lambda b, at=None, turn=None: keys[b].append({"f": F, **({"at": R3(*at)} if at else {}), **({"turn": R3(*turn)} if turn else {})})
    add("hips", h, (lean[f] * .55 + 1.5 * w, yaw_ - YAW * s, TILT * over[f])); add("spine", None, (lean[f] * .3 + 1.5 * w, 4 * s, -1.2 * over[f])); add("chest", None, (lean[f] * .25 - 4 * u, 7 * s, -1.2 * over[f])); add("head", None, (-lean[f] * .75 - 6 * u - 2 * w, -6 * late[f], .4 * over[f]))
    for foot, q in ((L, "L"), (R, "R")):
        k = foot.side; r = foot.rows[f]; hang = -34 * k; fwd = 21 * s * k + 1 + w; ball = r[1] - FLAT - (ANKLE - FLAT) * math.cos(math.radians(r[3])) - BALL * math.sin(math.radians(r[3]))       # the arm goes back while the leg of its side is in front; the toes stay flat on the floor and follow the foot as far as it is high enough
        add("foot_goal." + q, r[:3], (r[3], r[4], 0)); add("toe." + q, None, (min(0, math.degrees(math.asin(min(1, max(0, ball - .012) / .085))) - r[3]), 0, 0)); a = math.radians((r[4] + yaw_) / 2); kx = (r[0] + hip(f, k, 0)[0]) / 2; kz = (r[2] + hip(f, k, 0)[2]) / 2; wide = k * .1 * d
        add("knee_goal." + q, (kx + math.sin(a) * .9 + wide * math.cos(a), .55, kz + math.cos(a) * .9 - wide * math.sin(a)))
        lap = d * (1 - u); add("collar." + q, None, (0, 0, k * 22 * u)); add("upper_arm." + q, None, (fwd * (1 - u) - 14 * lap, 0, mix(hang, k * 98, u))); m = ease((f - end) / 20); add("forearm." + q, None, [mix(a, b, m) for a, b in zip(bent(12 + 7 * w - 9 * late[f] * k, k), (0, -k * (14 + 40 * lap) * mix(1, .4, u), 0))]); add("hand." + q, None, (0, 0, k * -4 * (1 - u)))
rows = {k: [v[i] for i in range(len(v)) if i in (0, len(v) - 1) or {a: b for a, b in v[i].items() if a != "f"} != {a: b for a, b in v[i - 1].items() if a != "f"} or {a: b for a, b in v[i].items() if a != "f"} != {a: b for a, b in v[i + 1].items() if a != "f"}] for k, v in keys.items()}
rules = [r for q in "LR" for r in ({"bone": "shin." + q, "type": "ik", "chain": 2, "target": "foot_goal." + q, "pole": "knee_goal." + q, "pole_angle": -90}, {"bone": "foot." + q, "type": "copy_rotation", "target": "foot_goal." + q})]
sheet = {"note": "A plain body for the rigging of godot_clay; made by demo/make_rig_demo.py. bones ending in _goal are what is moved, the rules do the rest.", "name": "body", "fps": 24, "bones": bones(), "symmetrize": True,
    "skin": {"grain": .017, "blend": .009, "also": [[[WIDE, .036, -.028], [WIDE, .036, .05], .03, .026], [[0, 1.63, .025], [0, 1.72, .015], .066, .086]], "sizes": {"hips": [.105, .115, .8], "spine": [.112, .115, .78], "chest": [.12, .1, .75], "neck": [.052, .05], "head": [.05, .06], "collar": [.055, .06], "upper_arm": [.052, .042], "forearm": [.043, .031], "hand": [.034, .03, .75], "thigh": [.082, .06], "shin": [.056, .04], "foot": [.038, .027], "toe": [.027, .024]}},
    "limits": {"shin": {"lock": [False, True, True], "min": [-3, None, None], "max": [150, None, None]}, "thigh": {"min": [-120, -40, -45], "max": [35, 40, 45]}}, "weights": {"kind": "heat", "smooth": 2, "count": 4, "without": ["foot_goal", "knee_goal"]}, "rules": rules,
    "moves": {"all": {"interpolation": "linear", "from": 1, "to": n, "keys": rows}}, "marks": marks, "camera": [{"from": 1, "to": end, "mode": "follow", "who": "body", "distance": 4.6, "height": 1.05, "orbit": 80, "aim_height": .9, "mm": 35}, {"from": end, "to": n + 1, "mode": "keys", "ease": "inout", "keys": [{"f": end, "pos": [4.4, 1.1, .8], "aim": [0, .9, 0], "mm": 35}, {"f": n, "pos": [2.3, 1.15, -3.6], "aim": [0, .85, .15], "mm": 35}]}], "props": [{"kind": "cube", "at": R3(0, 0, BACK + .05), "size": [.42, SEAT - .02, .36], "material": "wood"}]}
def text(sheet): return json.dumps(sheet, separators=(",", ":")).replace('{"name"', '\n{"name"').replace('"skin"', '\n"skin"').replace('"moves"', '\n"moves"').replace(']},"', ']},\n"').replace(':[{"f"', ':[\n{"f"').replace('"marks"', '\n"marks"') + "\n"

# A hand that holds on to a post while the body goes down, leans away and comes up again: the arm is led by its goal (IK) until in the middle of the way up it is
# let go (FK), draws back off the post and swings down by its own keys. Few keys with smooth curves; the hand's turn is the one that lays it flat on the post, fingers to the front.
def hold_demo():
    rows = bones(); hand = next(b for b in rows if b["name"] == "hand.L"); rows += [{**hand, "name": "hand_goal.L", "parent": ""}, {"name": "elbow_goal.L", "head": [.6, .95, -.7], "tail": [.6, .95, -.6], "parent": ""}]
    grip = (-.27, .985, .30); d0 = [-(b - a) if k == 0 else b - a for k, (a, b) in enumerate(zip(hand["head"], hand["tail"]))]; flat = turned_to(d0, (1, -1, 0), (.12, -.2, 1), (0, -1, 0)); END, LET = 132, 86
    body = [(1, 0, .915, .0, 4), (12, 0, .915, .0, 4), (40, .02, .70, -.10, 24), (56, .055, .72, -.16, 14), (72, .03, .74, -.10, 20), (98, 0, .92, 0, 3), (END, 0, .92, 0, 2)]       # frame, sideways, height, back and forth, lean
    turn = lambda b, *k: {b: [{"f": f, "turn": R3(*t)} for f, *t in k]}
    keys = {"hips": [{"f": f, "at": R3(x, y + .03, z), "turn": R3(a * .5, 0, -x * 60)} for f, x, y, z, a in body], **turn("spine", *[(f, a * .3, 0, x * 40) for f, x, y, z, a in body]), **turn("chest", *[(f, a * .25, 0, x * 40) for f, x, y, z, a in body]), **turn("head", *[(f, -a * .7, 0, 0) for f, x, y, z, a in body]),
        "hand_goal.R": [{"f": 1, "at": R3(*grip), "turn": R3(*flat)}], "elbow_goal.R": [{"f": 1, "at": [-.75, .95, -.6]}],
        **turn("upper_arm.R", (1, 0, 0, 30), (96, 30, -28, 26), (110, -7, -4, 34), (121, 2, 0, 34), (END, 0, 0, 34)), **turn("forearm.R", (1, *bent(12, -1)), (96, *bent(92, -1)), (110, *bent(20, -1)), (121, *bent(9, -1)), (END, *bent(12, -1))), **turn("hand.R", (1, 0, 0, 4), (104, 0, 0, 4), (END, 0, 0, 4)),
        **turn("upper_arm.L", (1, 0, 0, -34), (12, 0, 0, -34), (40, -32, 0, -26), (56, -46, 0, -14), (72, -34, 0, -24), (100, 4, 0, -34), (112, -2, 0, -34), (END, 0, 0, -34)), **turn("forearm.L", (1, 0, -16, 0), (12, 0, -16, 0), (56, 0, -34, 0), (100, 0, -14, 0), (END, 0, -16, 0))}
    for q, s in (("L", 1), ("R", -1)): keys["foot_goal." + q] = [{"f": 1, "at": R3(s * (WIDE + .02), ANKLE, 0), "turn": [0, s * 8, 0]}]; keys["knee_goal." + q] = [{"f": 1, "at": R3(s * (WIDE + .16), .55, .9)}]
    own = [{"bone": "forearm.R", "type": "ik", "chain": 2, "target": "hand_goal.R", "pole": "elbow_goal.R", "pole_angle": 45}, {"bone": "hand.R", "type": "copy_rotation", "target": "hand_goal.R", "influence": [[LET, 1], [LET + 14, 0]]}]
    post = {"kind": "cylinder", "at": R3(grip[0], 0, grip[2] + .07), "size": [.07, grip[1] - .055, .07], "material": "wood"}
    return {**{k: v for k, v in sheet.items() if k not in ("moves", "marks", "camera", "props")}, "note": "A hand that holds on while the body moves, and lets go on the way up; made by demo/make_rig_demo.py.", "bones": rows, "weights": {**sheet["weights"], "without": ["foot_goal", "knee_goal", "hand_goal", "elbow_goal"]},
        "moves": {"all": {"from": 1, "to": END, "keys": keys, "rules": own, "switch": [{"bone": "forearm.R", "f": LET, "to": "fk"}]}}, "marks": {"hold": [1, LET - 1], "free": [LET, END]},
        "camera": [{"from": 1, "to": END + 1, "mode": "keys", "keys": [{"f": 1, "pos": [-2.9, 1.25, 2.0], "aim": [-.05, .82, .05], "mm": 33}, {"f": END, "pos": [-2.9, 1.25, 2.0], "aim": [-.05, .82, .05], "mm": 33}]}], "props": [post]}

if __name__ == "__main__":
    import pathlib
    for name, s in (("rig_demo", sheet), ("rig_hold", hold_demo())): (pathlib.Path(__file__).parent / (name + ".json")).write_text(text(s), encoding="utf8", newline="\n")
