// Reference values for body, arm-orient, wrist-clamp and hold from CozyClay itself.   node ref_hands.mjs <cozyclay>/src <out.json>
// License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href);
const { axisRot, mul } = await load("compiler/math.js"), S = await load("compiler/skeleton.js"), L = await load("compiler/limbs.js"), B = await load("body.js");
const H = await load("compiler/hold.js"), { clampWrist } = await load("compiler/wrist-clamp.js"), { skeletonFor } = await load("rigs/index.js");
let seed = 777; const rnd = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 2 ** 32; }, r = (a, b) => a + (b - a) * rnd(), vec = k => [r(-k, k), r(-k, k), r(-k, k)], pick = a => a[Math.floor(rnd() * a.length)];
const cases = [], PRE = ["Hips", "Spine", "Spine2", "Neck", "LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg", "LeftHand", "RightHand"];
const palm = (sk, s, side) => { const { d, l, n } = L.palmAxes(sk, s, side); return { pos: s.P[sk.index[side + "HandMiddle1"]].slice(), R: [0, 1, 2].map(i => [d[i], l[i], n[i]]) }; };
const goalOf = (sk, s, side, a) => ({ pos: a.pos, R: mul(axisRot(a.ax, a.deg), palm(sk, s, side).R) });
function add(rig, op, args, run) {
	const sk = skeletonFor(rig), s = S.restState(sk), down = [["LeftArm", [0, 0, 1], -60], ["RightArm", [0, 0, 1], 60], ["LeftForeArm", [1, 0, 0], -50], ["RightForeArm", [1, 0, 0], -50]];
	const pre = [...down, ...Array.from({ length: 5 }, () => [pick(PRE), vec(1), r(-35, 35)])];
	for (const [b, ax, d] of pre) S.rotateSubtree(sk, s, sk.index[b], s.P[sk.index[b]].slice(), axisRot(ax, d));
	const a = typeof args === "function" ? args(sk, s) : args;
	cases.push({ rig, op, args: a, pre, ret: run(sk, s, a) ?? null, P: s.P.flat(), R: s.R.flat(2) });
}
const near = (sk, s, k) => { const p = s.P[Math.floor(rnd() * sk.names.length)]; return p.map((v, i) => v + vec(k)[i]); };
for (const rig of ["y-bot-tpose", "x-bot-tpose"]) {
	for (let i = 0; i < 6; i++) add(rig, "distance", (sk, s) => ({ pts: Array.from({ length: 150 }, () => near(sk, s, 0.12)) }), (sk, s, a) => { const b = B.bodyFor(sk); return a.pts.map(p => { const h = B.bodyDistance(b, s, p); return [h.d, h.bone]; }); });
	for (let i = 0; i < 6; i++) add(rig, "keep_out", (sk, s) => ({ pts: Array.from({ length: 40 }, () => near(sk, s, 0.08)) }), (sk, s, a) => { const w = B.wristBody(sk); return a.pts.map(p => B.keepOut(w.body, sk, s, p, B.HAND_CLEAR, w.skip)); });
	for (let i = 0; i < 6; i++) add(rig, "limb_depth", {}, (sk, s) => { const b = B.bodyFor(sk); return [...b.skip.keys()].sort((x, y) => x - y).map(k => { const d = B.limbDepth(b, sk, s, k); return [d.depth, d.into]; }); });
	for (let i = 0; i < 16; i++) {
		const side = i % 2 ? "Left" : "Right", front = (sk, s) => { const p = s.P[sk.index[side + "Arm"]]; return { side, pos: [p[0] + r(-0.3, 0.3), p[1] + r(-0.5, 0.35), p[2] + r(0.05, i % 5 === 4 ? 1.2 : 0.55)], ax: vec(1), deg: r(0, 120) }; };
		add(rig, "clamp_wrist", { side, ax: vec(1), deg: r(20, 150) }, (sk, s, a) => { const h = sk.index[side + "Hand"]; S.rotateSubtree(sk, s, h, s.P[h].slice(), axisRot(a.ax, a.deg)); const o = clampWrist(sk, s, side); return o && ["twist", "flex", "dev"].flatMap(k => [o.need[k], o.got[k]]); });
		add(rig, "hold_hand", (sk, s) => ({ ...front(sk, s), w: i % 3 ? 1 : r(0.2, 0.9), pole: i % 4 === 3 ? vec(1) : null, pin: [null, null, "wrist", "palm"][i % 4], comfort: i % 5 === 1 }), (sk, s, a) => {
			const diag = { arm_miss_x: 0.01 }; H.holdHand(sk, s, side, { w: a.w, palm: goalOf(sk, s, side, a), measure: q => palm(sk, q, side), ...(a.pole ? { pole: a.pole } : {}), ...(a.pin ? { pin: a.pin } : {}), comfort: a.comfort }, [0, 0, -1], diag, "x");
			const d = diag.hold_x; return [d.miss, d.twist, d.flex, d.dev, d.swivel, d.fold ?? -1, diag.arm_miss_x]; });
		add(rig, "hold_cost", (sk, s) => ({ ...front(sk, s), shoulder: i % 2 === 0 }), (sk, s, a) => [H.holdCost(sk, s, side, goalOf(sk, s, side, a), palm(sk, s, side), { shoulder: a.shoulder })]);
	}
}
fs.writeFileSync(process.argv[3], JSON.stringify(cases)); console.log(`[ref] hands: ${cases.length} cases`);
