// The specs for test_own.gd, which looks at what this port has and CozyClay has not (spec.fix.easeGrip, the arm hints): takes in which a hand holds
// something, and one hand raised by its weight alone. The original is not run.   node ref_own.mjs <src> <out.json>      License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url"; import { specs } from "./spec_cases.mjs";
const src = path.resolve(process.argv[2]), { skeletonFor } = await import(pathToFileURL(path.join(src, "motion3/rigs/index.js")).href), out = [];
const LENGTHS = new Set(["root", "foot_l", "foot_r", "hand_l", "hand_r", "pos", "size", "p", "local", "at", "to", "step", "firstStep", "turnDistance", "by", "tol", "depth"]);
const times = (v, s) => (Array.isArray(v) ? v.map(x => times(x, s)) : typeof v === "number" ? v * s : v);
const scaled = (v, s, key = "") => (Array.isArray(v) ? v.map(x => scaled(x, s, key)) : v && typeof v === "object" ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, LENGTHS.has(k) && !(k === "at" && key !== "args") ? times(x, s) : scaled(x, s, k)])) : v);
const cup = JSON.parse(fs.readFileSync("demo/moves/take_hold.json"));
for (const [model, size] of [["x-bot-tpose", 1], ["y-bot-tpose", 1], ["y-bot-tpose", 0.5], ["x-bot-tpose", 1.5]]) { const d = size === 1 ? cup : scaled(cup, size); out.push({ name: `take_hold ${model[0]}${size === 1 ? "" : ` x${size}`}`, about: "ease", model, size, records: d.scene, spec: d.spec }); }
// the same cup taken at its side, the palm outside it, and not by its axis
const side = structuredClone(cup); side.spec.use.find(u => u.skill === "reachGrip").args.define.local[0] = -0.03;
for (const model of ["x-bot-tpose", "y-bot-tpose"]) {
	out.push({ name: `take_side ${model[0]}`, about: "ease", model, size: 1, records: side.scene, spec: side.spec });
	for (const c of specs(skeletonFor(model), model)) if (["catch", "throw", "good cup", "good carry"].includes(c.name)) out.push({ name: `${c.name} ${model[0]}`, about: "ease", model, size: 1, scene: JSON.stringify(c.scene), spec: c.sent });
	out.push({ name: `raise ${model[0]}`, about: "arm", model, size: 1, records: [], spec: { schema: "cozyclay.motion-spec.v1", fps: 24, frames: 90, use: [{ skill: "standIdle", f0: 0, args: { at: [0, 0], heading: 0 } }],
		keys: [{ f: 8, set: { armw_r: 0, abend_r: 10, aswing_r: 0 } }, { f: 26, set: { armw_r: 1, hand_r: [-0.36, 1.62, 0.24] } }, { f: 56, set: { armw_r: 1, hand_r: [-0.36, 1.62, 0.24] } }, { f: 76, set: { armw_r: 0, abend_r: 10, aswing_r: 0 } }] } });
}
fs.writeFileSync(process.argv[3], JSON.stringify(out)); console.log(`[ref] own: ${out.length} specs`);
