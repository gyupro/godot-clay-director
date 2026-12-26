// Reference values for compiler/pose, finger-close, shapes and qa/geometry from CozyClay itself.   node ref_pose.mjs <cozyclay>/src <out.json>
// License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href);
const { axisRot, mul } = await load("compiler/math.js"), L = await load("compiler/limbs.js"), P = await load("compiler/pose.js"), B = await load("body.js"), G = await load("qa/geometry.js"), Sh = await load("shapes.js"), { skeletonFor } = await load("rigs/index.js");
let seed = 4242; const rnd = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 2 ** 32; }, r = (a, b) => a + (b - a) * rnd(), vec = k => [r(-k, k), r(-k, k), r(-k, k)], pick = a => a[Math.floor(rnd() * a.length)], maybe = (p, f) => (rnd() < p ? f() : undefined);
const cases = [], palm = (sk, s, side) => { const { d, l, n } = L.palmAxes(sk, s, side); return { pos: s.P[sk.index[side + "HandMiddle1"]].slice(), R: [0, 1, 2].map(i => [d[i], l[i], n[i]]) }; };
const FING = ["relaxed", "fist", "grip", "cigarette", "point", "spherical", "flat", "hook"];
function channels(sk, i) {
	const hipY = sk.restWorldPos[sk.index.Hips][1], root = [r(-1, 1), hipY - (i % 3 ? r(0, 0.12) : r(0.1, 0.6)), r(-1, 1)], yaw = r(-200, 200), a = yaw * Math.PI / 180, at = (x, y, z) => [root[0] + x * Math.cos(a) + z * Math.sin(a), y, root[2] - x * Math.sin(a) + z * Math.cos(a)];
	const tip = i % 7 === 6, c = { root, yaw, pitch: tip ? r(-200, 200) : r(-10, 20), roll: tip ? r(-90, 90) : r(-8, 8), arm_rest: maybe(0.5, () => r(30, 85)), arm_hang: maybe(0.6, () => r(0, 1)), hangoff_l: maybe(0.3, () => r(0, 1)) };
	for (const p of ["spine", "chest", "head"]) if (p !== "chest" || i % 2) for (const q of ["yaw", "pitch", "roll"]) c[`${p}_${q}`] = r(-25, 25);
	for (const [k, sg] of [["l", 1], ["r", -1]]) Object.assign(c, { [`foot_${k}`]: i % 11 === 10 ? undefined : at(sg * 0.1 + r(-0.1, 0.1), r(0.09, 0.3), r(-0.3, 0.3)), [`knee_${k}`]: maybe(0.4, () => [r(-0.5, 0.5), r(-0.3, 0.3), 1]), [`fyaw_${k}`]: maybe(0.6, () => yaw + r(-30, 30)), [`fpitch_${k}`]: maybe(0.5, () => r(-30, 60)),
		[`aswing_${k}`]: r(-50, 80), [`abend_${k}`]: i % 5 ? r(0, 90) : r(120, 175), [`armw_${k}`]: pick([0, 1, r(0, 1)]), [`elbow_${k}`]: maybe(0.5, () => vec(1)), [`wtwist_${k}`]: maybe(0.5, () => r(-100, 100)), [`wflex_${k}`]: maybe(0.5, () => r(-80, 80)), [`fingers_${k}`]: maybe(0.7, () => ({ [pick(FING)]: r(0, 1), [pick(FING)]: r(0, 1) })) });
	return JSON.parse(JSON.stringify(c));
}
const entry = (at, i) => { const kind = pick(["sphere", "cylinder", "box"]), h = kind === "sphere" ? Array(3).fill(r(0.025, 0.05)) : kind === "cylinder" ? (q => [q, r(0.04, 0.12), q])(r(0.015, 0.04)) : [r(0.02, 0.05), r(0.02, 0.05), r(0.02, 0.05)]; return { renderer: kind, pos: at.map(v => v + r(-0.03, 0.03)), R: axisRot(vec(1), i % 3 ? r(0, 180) : 0), half: h }; };
for (const rig of ["y-bot-tpose", "x-bot-tpose"]) {
	const sk = skeletonFor(rig);
	for (let i = 0; i < 60; i++) {
		const c = channels(sk, i), plain = P.poseJs(sk, c, {}).s, h = i % 3 ? {} : null;
		if (h) for (const [k, side] of [["l", "Left"], ["r", "Right"]]) {
			const sh = plain.P[sk.index[side + "Arm"]], hd = plain.P[sk.index[side + "Hand"]], far = i % 4 === 1 ? 0.7 : 0.45;
			h[k] = { target: sh.map((v, j) => v + r(-far, far)), push: maybe(0.3, () => vec(0.03)), skin: maybe(0.3, () => vec(0.03)), swivel: maybe(0.4, () => r(-60, 60)), fk: maybe(0.3, () => ({ out: r(0, 15), bend: r(0, 20) })),
				hold: maybe(0.35, () => ({ w: pick([1, r(0, 1)]), pos: hd.map(v => v + r(-0.15, 0.15)), ax: vec(1), deg: r(0, 60) })), grasp: maybe(0.5, () => ({ entries: [entry(plain.P[sk.index[side + "HandMiddle2"]], i)], weight: pick([1, r(0.2, 1)]), preset: { [pick(["grip", "spherical", "hook", "relaxed"])]: 1 } })) };
		}
		const opts = { soft: i % 2 === 0, keep: i % 4 < 2, foldFree: i % 9 === 8 }, wb = B.wristBody(sk);
		const run = (hk) => P.poseJs(sk, c, !hk ? {} : { handTarget: k => hk[k].target, push: k => hk[k].push, skinPush: k => hk[k].skin, swivel: k => hk[k].swivel, fkArm: k => hk[k].fk, softReach: opts.soft, foldFree: opts.foldFree,
			...(opts.keep ? { keepOut: (k, s, t) => B.keepOut(wb.body, sk, s, t, B.HAND_CLEAR, wb.skip) } : {}), hold: (k, s) => { const o = hk[k].hold, side = P.SIDES[k]; return o ? { w: o.w, palm: { pos: o.pos, R: mul(axisRot(o.ax, o.deg), palm(sk, s, side).R) }, measure: q => palm(sk, q, side) } : null; },
			heldShapes: k => hk[k].grasp ?? null });
		// one hook set back from JSON, so both sides start from the same decimals
		const hk = h && JSON.parse(JSON.stringify(h)), out = run(hk), d = out.diag;
		cases.push({ rig, op: h ? (["l", "r"].some(k => h[k].grasp) ? "pose+grasp" : "pose+hooks") : "pose", c, h: hk, opts, P: out.s.P.flat(), R: out.s.R.flat(2), diag: Object.fromEntries(Object.entries(d).map(([k, v]) => [k, k.startsWith("hold_") ? [v.miss, v.twist, v.flex, v.dev, v.swivel] : v])) });
	}
	for (let i = 0; i < 6; i++) {
		const c = channels(sk, i), s = P.poseJs(sk, c, {}).s, es = Array.from({ length: 6 }, () => entry(s.P[Math.floor(rnd() * 40)], i)), pts = Array.from({ length: 12 }, () => es[0].pos.map(v => v + r(-0.1, 0.1))), head = s.P[sk.index.Head];
		const ret = [...["Left", "Right"].flatMap(q => Object.values(G.solePoints(sk, s, q)).flat()), ...G.fingerCapsules(sk, s, "Left").flatMap(f => [...f[1], ...f[2], f[3]]), G.ankleY(sk), G.headDepth(sk, s, head.map(v => v + 0.03)), G.segDist(s.P[5], s.P[9], s.P[20], s.P[30]),
			...es.flatMap(e => pts.flatMap(p => [Sh.signedDistance(e, p), ...Sh.normalAt(e, p), ...Sh.closestPoint(e, p), G.sdBox(p, e)]))];
		cases.push({ rig, op: "geometry", c, es, pts, ret, P: s.P.flat(), R: s.R.flat(2) });
	}
}
fs.writeFileSync(process.argv[3], JSON.stringify(cases)); console.log(`[ref] pose: ${cases.length} cases`);
