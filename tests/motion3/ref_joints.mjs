// Reference values for compiler/math, skeleton and limbs from CozyClay itself.   node ref_joints.mjs <cozyclay>/src <out.json>
// License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href);
const { axisRot } = await load("compiler/math.js"), S = await load("compiler/skeleton.js"), L = await load("compiler/limbs.js"), { skeletonFor } = await load("rigs/index.js");
let seed = 20261223; const rnd = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 2 ** 32; }, r = (a, b) => a + (b - a) * rnd(), vec = k => [r(-k, k), r(-k, k), r(-k, k)];
const cases = [], ARM = ["Arm", "ForeArm", "Hand"], LEG = ["UpLeg", "Leg", "Foot"];
const PRE = ["Hips", "Spine", "Spine2", "Neck", "LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg", "LeftHand", "RightHand"];
function add(rig, op, args, run, posed = true) {
	const sk = skeletonFor(rig), s = S.restState(sk), pre = posed ? Array.from({ length: 5 }, () => [PRE[Math.floor(rnd() * PRE.length)], vec(1), r(-50, 50)]) : [];
	for (const [b, ax, d] of pre) S.rotateSubtree(sk, s, sk.index[b], s.P[sk.index[b]].slice(), axisRot(ax, d));
	const ret = run(sk, s, args);
	cases.push({ rig, op, args, pre, ret: ret ?? null, P: s.P.flat(), R: s.R.flat(2) });
}
for (const rig of ["y-bot-tpose", "x-bot-tpose"]) {
	add(rig, "rest", {}, () => {}, false);
	add(rig, "local", {}, (sk, s) => { const l = S.toLocal(sk, s), b = S.fk(sk, l.quats, l.hips); s.P = b.P; s.R = b.R; return l.quats.flat(); });
	for (let i = 0; i < 48; i++) {
		const leg = i % 2, side = i % 4 < 2 ? "Left" : "Right", names = leg ? LEG : ARM, stop = [null, leg ? "knee" : "elbow"][i % 3 ? 1 : 0];
		// far, ordinary, inside the fold, on the joint, and straight along the pole
		const kind = ["any", "any", "far", "inside", "any", "pole"][i % 6], sk0 = skeletonFor(rig), at = sk0.restWorldPos[sk0.index[side + names[0]]];
		const off = kind === "far" ? vec(3) : kind === "inside" ? vec(0.07) : kind === "pole" ? [0, 0, 0.4] : vec(0.45), pole = kind === "pole" ? [0, 0, 1] : vec(1);
		add(rig, "two_bone", { side, names, target: at.map((v, j) => v + off[j]), pole, bend: leg ? [0, 0, 1] : [0, 0, -1], stop },
			(sk, s, a) => L.twoBone(sk, s, ...a.names.map(n => sk.index[a.side + n]), a.target, a.pole, a.bend, a.stop), kind !== "pole");
	}
	for (let i = 0; i < 12; i++) {
		const side = i % 2 ? "Left" : "Right";
		add(rig, "orient_foot", { side, yaw: r(-180, 180), pitch: r(-60, 90), tilt: i % 4 === 3 ? { yaw: 20, ax: vec(1), deg: r(60, 180) } : null },
			(sk, s, a) => L.orientFoot(sk, s, a.side, a.yaw, a.pitch, a.tilt && { yaw: a.tilt.yaw, R: axisRot(a.tilt.ax, a.tilt.deg) }));
		add(rig, "wrist", { side, twist: r(-100, 100), flex: r(-90, 90) }, (sk, s, a) => L.wrist(sk, s, a.side, a.twist, a.flex));
		add(rig, "swivel", { side, deg: r(-90, 90) }, (sk, s, a) => L.swivelElbow(sk, s, a.side, a.deg));
		add(rig, "limit_fold", { side, deg: r(130, 178) }, (sk, s, a) => { const f = sk.index[a.side + "ForeArm"]; S.rotateSubtree(sk, s, f, s.P[f].slice(), axisRot([0, 1, 0.2], a.deg)); L.limitFold(sk, s, a.side); });
		add(rig, "asked_fold", { side, target: vec(1).map((v, j) => v + (j === 1 ? 1.2 : 0)) }, (sk, s, a) => L.askedFold(sk, s, a.side, a.target));
	}
	const presets = ["relaxed", "fist", "grip", "cigarette", "point", "spherical", "flat", "hook"];
	for (const side of ["Left", "Right"]) for (const w of [null, ...presets.map(p => ({ [p]: 1 })), { fist: 0.4 }, { grip: 0.3, point: 0.5 }, { fist: 1, grip: 1 }, { relaxed: 1, hook: 0.7 }])
		add(rig, "fingers", { side, w }, (sk, s, a) => L.fingers(sk, s, a.side, a.w));
	for (const side of ["Left", "Right"]) for (const g of ["power", "pinch", "hook", "palm", "spherical", "support"]) {
		add(rig, "palm_point", { side, g }, (sk, s, a) => L.palmPoint(sk, a.side, a.g), false);
		add(rig, "finger_reach", { side, g, preset: g === "support" ? "hook" : "flat" }, (sk, s, a) => L.fingerReach(sk, a.side, a.g, a.preset), false);
	}
}
fs.writeFileSync(process.argv[3], JSON.stringify(cases)); console.log(`[ref] joints: ${cases.length} cases`);
