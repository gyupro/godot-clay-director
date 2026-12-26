// Reference values for the channel layers and the walk from CozyClay itself.   node ref_channels.mjs <cozyclay>/src <out.json>
// License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href);
const C = await load("compiler/channels.js"), { handBusy } = await load("compiler/overlap.js"), I = await load("compiler/idle.js"), { steadyHead } = await load("compiler/head-steady.js"), { leadHead } = await load("compiler/head-lead.js"), { autoLayer } = await load("compiler/auto.js"), { expandGenerators } = await load("compiler/walk.js"), { skeletonFor } = await load("rigs/index.js");
let seed = 99; const rnd = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 2 ** 32; }, r = (a, b) => a + (b - a) * rnd(), ri = (a, b) => Math.floor(r(a, b + 1)), pick = a => a[Math.floor(rnd() * a.length)], vec = k => [r(-k, k), r(-k, k), r(-k, k)], round = (v, d) => Math.round(v * 10 ** d) / 10 ** d;
const cases = [], stand = (sk, x = 0, z = 0) => { const P = sk.restWorldPos, i = sk.index; return { root: [x, round(P[i.Hips][1], 3), z], yaw: 0, foot_l: [x + 0.09, round(P[i.LeftFoot][1], 3), z], foot_r: [x - 0.09, round(P[i.RightFoot][1], 3), z] }; };
function layers(spec, sk, keys, scene) {
	const n = spec.frames, fps = spec.fps ?? 30, flow = C.flowOptions(spec.flow, spec.label ?? "", handBusy(spec)), baked = C.bakeChannels(keys, n, flow), plain = structuredClone(baked);
	steadyHead(baked, keys, n); leadHead(baked, keys, n, flow.headLead);
	const busy = I.busyHands(baked, spec, n, fps), out = { baked, keys, frameCount: n, fps }, auto = autoLayer(out, { spec, sk, scene, busy, objectsAt: () => scene.objects });
	const idle = I.idleLayer(baked, { spec, sk, frameCount: n }), f = Math.floor(n * 0.7), c = I.withIdle(C.channelsAt(baked, f), idle, f);
	return { plain, baked, busy, auto, idle, c };
}
const TIMES = 26;
for (const rig of ["y-bot-tpose", "x-bot-tpose"]) {
	const sk = skeletonFor(rig), scene = { objects: { Ball: { pos: [1.2, 0.8, 2], R: [[1, 0, 0], [0, 1, 0], [0, 0, 1]], half: [0.1, 0.1, 0.1] } } };
	for (let i = 0; i < TIMES; i++) {
		const n = ri(40, 140), spec = { schema: "cozyclay.motion-spec.v1", fps: pick([24, 30]), frames: n, label: `take ${i} 손`, keys: [], anchors: { a: { kind: "world", p: [0.2, 1, 0.4] }, b: { kind: "object", object: "Ball" } } };
		if (i % 5 === 1) spec.flow = pick([false, { overlap: 0.5 }, { lag: 2, headLead: 8 }, { smooth: false }, { overlap: false, lag: { head: 4 } }]);
		if (i % 4 === 2) { spec.objects = { Ball: { prop: "p", grab: ri(10, 20), release: ri(25, 38) } }; spec.props = { p: { hand: pick(["l", "r"]) } }; }
		if (i % 6 === 3) spec.goals = [{ still: "hand_r", at: [12, 20] }];
		if (i % 5 === 4) spec.look = [{ f: 5, at: "object:Ball" }, { f: 20, at: [1, 1, 1] }, { f: 30, at: null }];
		if (i % 7 === 5) spec.auto = pick([false, { arms: false }, { foot: false }]);
		const src = i % 4 === 3 ? ["use[0] flip", "use[1] standIdle", undefined] : [undefined];
		spec.keys.push({ f: 0, set: { ...stand(sk, round(r(-1, 1), 2), round(r(-1, 1), 2)), spine_pitch: 4 } });
		const chans = ["spine_yaw", "spine_pitch", "head_yaw", "head_pitch", "aswing_l", "aswing_r", "abend_l", "abend_r", "wflex_l", "wtwist_r", "yaw", "roll"];
		for (let j = 0, f = 0; j < ri(2, 8); j++) {
			f = Math.min(n - 1, f + ri(3, 26)); const set = {};
			for (const ch of chans) if (rnd() < 0.45) set[ch] = pick([round(r(-40, 60), 1), 10]);
			for (const k of ["l", "r"]) { if (rnd() < 0.3) { set[`armw_${k}`] = pick([0, 1]); set[`hand_${k}`] = vec(0.6).map(v => round(v + 0.6, 2)); set[`elbow_${k}`] = vec(1); } if (rnd() < 0.15) set[`w_a_${k}`] = pick([0, 1]); if (rnd() < 0.3) set[`fingers_${k}`] = { [pick(["grip", "fist", "point"])]: round(rnd(), 2) }; if (rnd() < 0.2 && i % 2) { const s = stand(sk); set[`foot_${k}`] = [s[`foot_${k}`][0] + 0.3 * j, s[`foot_${k}`][1] + pick([0, 0.03, 0.1]), 0.25 * j]; set.root = [0.3 * j, 0.95, 0.25 * j]; } }
			spec.keys.push({ f, set, ...(rnd() < 0.15 ? { step: Object.keys(set).slice(0, 2) } : {}), ...(pick(src) ? { src: pick(src.slice(0, 2)) } : {}) });
		}
		const s2 = JSON.parse(JSON.stringify(spec)), keys = expandGenerators(s2, sk);
		cases.push({ rig, op: "layers", spec: s2, scene, ...layers(s2, sk, keys, scene) });
	}
	const walks = [{}, { steps: 5, step: 0.62, period: 14, swing: 10, heading: [0, 70] }, { steps: 6, step: 0.7, period: 11, swing: 8, vary: 2 }, { steps: 1 }, { steps: 2, vary: 0 }, { steps: 10, step: 0.42, period: 26, swing: 17, heading: [-30.25, -140.123456], turnDistance: 1.2, armSwing: 20 }, { steps: 4, pelvisHigh: -0.01, pelvisLow: -0.04 }, { steps: 7, step: 0.55, period: 17, swing: 12, halfWidth: 0.1, lift: 0.12, firstStep: 0.3, vary: 1.4, f0: 12 }];
	walks.forEach((w, i) => {
		const gen = { type: "walk", f0: 0, ...w }, spec = JSON.parse(JSON.stringify({ schema: "cozyclay.motion-spec.v1", fps: 24, frames: (gen.f0 ?? 0) + 16 + (w.steps ?? 8) * (w.period ?? 20) + 40, label: `walk ${i}`, keys: [{ f: 0, set: { ...stand(sk, 0.123 * i, -0.4), yaw: w.heading?.[0] ?? 0, spine_pitch: 2 } }], generators: [gen] }));
		const keys = expandGenerators(spec, sk);
		cases.push({ rig, op: "walk", spec, scene, keys, ...layers(spec, sk, keys, scene) });
	});
}
fs.writeFileSync(process.argv[3], JSON.stringify(cases, (k, v) => (v === Infinity ? 1e99 : v))); console.log(`[ref] channels: ${cases.length} cases`);
