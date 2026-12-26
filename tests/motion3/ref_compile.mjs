// Whole specs compiled by CozyClay itself, fixes off: every frame's body, diagnostics and object poses.   node ref_compile.mjs <src> <out.json>
// License: AGPL-3.0-or-later (godot_clay). A finger that touches within half a micron of where its bisection turns lands a step aside in the original
// itself: that frame's other pose is kept too (`ties`).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url"; import { CASES } from "./cases.mjs"; import { touch } from "./noise.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href);
const { compileMotion } = await load("compiler/compile.js"), { objectPoseAt } = await load("object-pose.js"), { groupsOf } = await load("scene.js"), { refPoint, refDistance } = await load("refs.js"), { skeletonFor } = await load("rigs/index.js");
const FIX = [undefined, undefined, { grasp: false }, { self: false }, { reach: false }, false], out = [], only = process.argv[4]?.split(",");
const round = v => Math.round(v * 1e8) / 1e8, plain = d => JSON.parse(JSON.stringify(d, (k, v) => (k === "axes" || k === "R" ? undefined : typeof v === "number" ? round(v) : v)));
let n = 0;
for (const rig of ["y-bot-tpose", "x-bot-tpose"]) for (const [name, make] of Object.entries(CASES)) {
	const sk = skeletonFor(rig), { scene = { objects: {} }, ...spec } = JSON.parse(JSON.stringify(make(sk))), fix = rig[0] === "x" ? FIX[n++ % FIX.length] : undefined;
	Object.assign(spec, { schema: "cozyclay.motion-spec.v1", fps: 24, label: name, keys: spec.keys.sort((a, b) => a.f - b.f) }, fix === undefined ? {} : { fix });
	if (only && !only.includes(name)) continue;
	const t0 = Date.now(), m = compileMotion(spec, { sk, scene }, { fixes: false }), ids = [...Object.keys(scene.objects), ...Object.keys(groupsOf(scene))], ms = Date.now() - t0;
	const refs = Object.keys(scene.objects).slice(0, 2).flatMap(id => [`object:${id}.top`, `object:${id}.rim`]);
	// a frame compiled alone: the original's own answer, which for a wheel that turns in the hand is not the whole take's
	const alone = [Math.floor(spec.frames / 3), spec.frames - 2].map(f => ({ f, P: compileMotion(spec, { sk, scene }, { fixes: false, window: [f, f] }).frames[0].s.P.flat().map(round) }));
	const nudged = [5e-7, -5e-7].map(d => { touch(d); const t = compileMotion(spec, { sk, scene }, { fixes: false }); touch(0); return t.frames; });
	const ties = (s, f) => { const other = nudged.map(t => t[f].s).filter(o => o.P.some((p, i) => p.some((v, k) => Math.abs(v - s.P[i][k]) > 1e-5))); return other.length ? { ties: other.map(o => ({ P: o.P.flat().map(round), R: o.R.flat(2).map(round) })) } : {}; };
	out.push({ name, rig, spec, scene, ms, alone, frames: m.frames.map(({ s, diag }, f) => ({ ...ties(s, f), P: s.P.flat().map(round), R: s.R.flat(2).map(round), diag: plain(diag), obj: Object.fromEntries(ids.map(id => { const p = objectPoseAt(m, id, f); return [id, { pos: p.pos.map(round), R: p.R.flat().map(round) }]; })), refs: refs.map(x => refPoint(m, f, x).map(round)), dist: ids.slice(0, 1).map(id => round(refDistance(m, f, "joint:RightHand", `object:${id}`))) })) });
}
fs.writeFileSync(process.argv[3], JSON.stringify(out, (k, v) => (v === Infinity ? 1e99 : v))); console.log(`[ref] compile: ${out.length} specs, ${out.reduce((a, c) => a + c.frames.length, 0)} frames (${out.reduce((a, c) => a + c.frames.filter(f => f.ties).length, 0)} with a finger on a tie), ${out.reduce((a, c) => a + c.ms, 0)} ms compiling`);
