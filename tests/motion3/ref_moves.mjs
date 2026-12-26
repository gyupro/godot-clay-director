// The five moves of demo/moves (walk with a turn, turn on the spot, sit and stand, both arms up, take hold) through CozyClay: on both bodies, and with
// everything in the spec and the scene scaled on a body of half and of one and a half size.   node ref_moves.mjs <src> <out.json>
// Every joint of every frame, and what QA says of it.   License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url"; import "./mended.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href);
const { compileSpec } = await load("pipeline.js"), { motionScene } = await load("scene.js"), { skeletonFor, sizedRig, registerRig } = await load("rigs/index.js");
const rec = o => ({ ...o, x: o.pos?.[0], y: o.pos?.[1], z: o.pos?.[2], footprint: o.size && { width: o.size[0], depth: o.size[2] }, height: o.size?.[1] });
const LENGTHS = new Set(["root", "foot_l", "foot_r", "hand_l", "hand_r", "pos", "size", "p", "local", "at", "to", "step", "firstStep", "turnDistance", "by", "tol", "depth"]);
const times = (v, s) => (Array.isArray(v) ? v.map(x => times(x, s)) : typeof v === "number" ? v * s : v);
/** Every length in it times s; `at` is a place in a skill's args and a frame in a goal. */
const scaled = (v, s, key = "") => (Array.isArray(v) ? v.map(x => scaled(x, s, key)) : v && typeof v === "object" ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, LENGTHS.has(k) && !(k === "at" && key !== "args") ? times(x, s) : scaled(x, s, k)])) : v);
const dir = path.resolve("demo/moves"), out = [], t0 = Date.now();
for (const file of fs.readdirSync(dir).filter(f => f.endsWith(".json")).sort()) for (const [model, size] of [["x-bot-tpose", 1], ["y-bot-tpose", 1], ["y-bot-tpose", 0.5], ["x-bot-tpose", 1.5]]) {
	const whole = JSON.parse(fs.readFileSync(path.join(dir, file))), d = size === 1 ? whole : scaled(whole, size); let id = model;
	if (size !== 1) { const s = sizedRig(model, size); registerRig(s.id, s.rig); id = s.id; }
	const sk = skeletonFor(id), r = compileSpec(structuredClone(d.spec), { sk, scene: motionScene(d.scene.map(rec)) }, {});
	out.push({ name: `${file.slice(0, -5)} ${model[0]}${size === 1 ? "" : ` x${size}`}`, move: file.slice(0, -5), model, size, scene: d.scene, spec: d.spec, bones: sk.names, P: r.out.frames.map(f => sk.names.map((_, j) => f.s.P[j].map(v => Math.round(v * 1e6) / 1e6))),
		groups: r.qa.groups.map(g => [g.kind, g.subject, g.count, g.severity]), goals: (r.qa.goals ?? []).map(g => [g.name, g.ok]), fixed: Object.keys(r.out.fixed ?? {}).sort() });
}
fs.writeFileSync(process.argv[3], JSON.stringify(out)); console.log(`[ref] moves: ${out.length} takes, ${out.filter(o => o.groups.length === 0).length} without an issue, ${Date.now() - t0} ms`);
