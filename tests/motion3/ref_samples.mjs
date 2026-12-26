// CozyClay's sample motions for characters that stand in many places, and the takes they give.   node ref_samples.mjs <src> <out.json>
// License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url"; import "./mended.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, f)).href);
const { SAMPLE_MOTIONS, sampleMotionSpec } = await load("motion/sample-motions.js"), { compileSpec } = await load("motion3/pipeline.js"), { skeletonFor } = await load("motion3/rigs/index.js");
let seed = 5; const rnd = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 2 ** 32; }, places = [{}, { x: 0, z: 0, rot: 0 }, { x: 1.25, z: -0.5, rot: 90 }, { x: -2, z: 3, rot: -135.5 }, ...Array.from({ length: 40 }, () => ({ x: Math.round((rnd() * 8 - 4) * 1e4) / 1e4, z: rnd() * 8 - 4, rot: Math.round(rnd() * 720 - 360) }))];
const out = { list: JSON.stringify(SAMPLE_MOTIONS.map(({ id, en, ko, zh }) => ({ id, en, ko, zh }))), specs: [], takes: [] };
for (const { id } of [...SAMPLE_MOTIONS, { id: "dance" }]) for (const place of places) out.specs.push({ id, place, text: JSON.stringify(sampleMotionSpec(id, place)) });
for (const { id } of SAMPLE_MOTIONS) for (const model of ["x-bot-tpose", "y-bot-tpose"]) for (const place of places.slice(1, 4)) {
	const sk = skeletonFor(model), r = compileSpec(sampleMotionSpec(id, place), { sk, scene: { objects: {} } }, {});
	out.takes.push({ name: `${id} ${model[0]} at ${place.x} ${place.z} ${place.rot}`, id, model, place, P: r.out.frames.map(f => sk.names.map((_, j) => f.s.P[j].map(v => Math.round(v * 1e6) / 1e6))), groups: r.qa.groups.map(g => [g.kind, g.subject, g.count]) });
}
fs.writeFileSync(process.argv[3], JSON.stringify(out)); console.log(`[ref] samples: ${out.specs.length} specs, ${out.takes.length} takes, ${out.takes.filter(t => !t.groups.length).length} without an issue`);
