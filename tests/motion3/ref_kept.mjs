// What a take that is kept goes through in CozyClay when nobody says anything about repair: commands/motion3.js repairs it (2 rounds on a character's first
// compile, 1 later, none when the last repair helped nothing and the problems are the same), compile-job.js thins it. Every spec is compiled three times in a row
// as one character's, then once with repair: false.   node ref_kept.mjs <src> <out.json> [name,...]      License: AGPL-3.0-or-later (godot_clay).
// All of it again SEEDS times with every joint moved by 1 micron (noise.mjs): `others`, for the specs whose repair hangs on the last digits.
import fs from "node:fs"; import path from "node:path"; import { fork } from "node:child_process"; import { fileURLToPath, pathToFileURL } from "node:url"; import { specs } from "./spec_cases.mjs"; import "./mended.mjs"; import { stand } from "./cases.mjs"; import { shake } from "./noise.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href), only = process.argv[4]?.split(",");
const { FINGER_PRESETS } = await load("compiler/vocab.js"); if (!FINGER_PRESETS.includes("rest")) FINGER_PRESETS.push("rest");
const { WALK_FIELDS } = await load("schema/fields.js"), { WALK_TYPES } = await load("schema/types.js"); if (!WALK_FIELDS.includes("turnFrom")) { WALK_FIELDS.push("turnFrom"); WALK_TYPES.turnFrom = { type: "number" }; }
const { runCompileJob } = await load("compile-job.js"), { skeletonFor } = await load("rigs/index.js");
const WANT = { x: ["placed", "tempo", "hitFrom", "idleBody"], y: ["tempo", "kneesWorld", "good targets", "good limbs", "good door", "catch"] }, SEEDS = 3, JOBS = [];
for (const rig of ["x-bot-tpose", "y-bot-tpose"]) for (const c of specs(skeletonFor(rig), rig)) if (WANT[rig[0]].includes(c.name) && (!only || only.includes(c.name))) JOBS.push({ name: `${c.name} ${rig[0]}`, rig, sent: c.sent, scene: c.scene });
// specs that lose keys after their repair, or although nothing helped: a goal the hand misses on two sides, a bar out of reach
let seed = 5; const rnd = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 2 ** 32; }, r = (a, b) => Math.round((a + (b - a) * rnd()) * 100) / 100, at = (f, set) => ({ f, set }), free = () => ({ aswing_l: r(-30, 60), abend_l: r(5, 80), spine_pitch: r(-4, 10), head_yaw: r(-30, 30) });
{ const sk = skeletonFor("x-bot-tpose"), add = (name, body) => { if (!only || only.includes(name)) JOBS.push({ name: `${name} x`, rig: "x-bot-tpose", sent: { schema: "cozyclay.motion-spec.v1", fps: 24, ...body }, scene: { objects: {} } }); };
	const lamp = y => ({ frames: 110, goals: [{ name: "hand at the lamp", near: ["RightHand", "anchor:lamp"], tol: 0.05, at: [90, 100] }], anchors: { lamp: { kind: "world", p: [-0.3, y, 0.45] } }, keys: [0, 16, 32, 48, 64, 90, 109].map(f => at(f, { ...stand(sk), ...free(), armw_r: 1, hand_r: f === 90 ? [-0.28, y - 0.06, 0.42] : [-0.3, 1.0, 0.25] })) });
	add("lamp high", lamp(1.4)); add("lamp low", lamp(1.2)); add("bar far", { frames: 120, anchors: { bar: { kind: "world", p: [-0.25, 1.2, 0.72] } }, fits: [{ side: "r", anchor: "bar", effector: { joints: ["RightHandIndex2", "RightHandMiddle2"] } }], keys: [at(0, { ...stand(sk), ...free(), w_bar_r: 0, armw_r: 0 }), at(18, free()), at(36, free()), at(50, { w_bar_r: 0, armw_r: 0 }), at(66, { w_bar_r: 1, armw_r: 1 }), at(84, { w_bar_r: 1, armw_r: 1 }), at(98, { w_bar_r: 0, armw_r: 0 }), at(119, { ...stand(sk), ...free() })] }); }
const round = (k, v) => (typeof v === "number" ? (Number.isFinite(v) ? Math.round(v * 1e6) / 1e6 : null) : v);
function row({ rig, sent, scene }) {
	const compiled = new Set(), fruitless = new Map(), steps = [];
	for (const repair of [undefined, undefined, undefined, false]) {
		// commands/motion3.js, the lines that choose the repair of an installing compile
		const repairWith = repair === false ? undefined : repair ?? { rounds: compiled.has("a") ? 1 : 2, ...(fruitless.has("a") ? { unless: fruitless.get("a") } : {}) }; compiled.add("a");
		const r = runCompileJob({ model: rig, scene, spec: structuredClone(sent), installing: true, thinLimitMs: 1e9, hintLimitMs: 1, ...(repairWith ? { repair: { ...repairWith, limitMs: 1e9 } } : {}) });
		if (r.repair) { if (!r.repair.applied?.length && r.repair.faced?.length) fruitless.set("a", r.repair.faced); else fruitless.delete("a"); }
		steps.push({ asked: repairWith ?? null, repair: r.repair ? [r.repair.rounds, r.repair.compiles, r.repair.rejected, r.repair.faced, r.repair.applied.map(a => [a.kind, a.subject, a.patch]), r.repair.skipped ?? null] : null, removed: r.thinned?.removed ?? null, stored: r.stored, groups: r.qa.groups.map(g => [g.kind, g.subject, g.count]) });
	}
	return steps;
}
const run = j => { const t0 = Date.now(); shake(0, 0); const steps = row(j), others = []; for (let n = 1; n <= SEEDS; n++) { shake(1e-6, n); others.push(row(j)); } shake(0, 0); return { steps, others, ms: Date.now() - t0 }; };
if (process.env.KEPT_WORKER) process.on("message", j => { process.send([j, JSON.parse(JSON.stringify(run(JOBS[j]), round))]); });
else {
	const t0 = Date.now(), out = [], todo = JOBS.map((_, j) => j); let busy = 0;
	await new Promise(done => { for (let k = 0; k < 4; k++) { const w = fork(fileURLToPath(import.meta.url), process.argv.slice(2), { env: { ...process.env, KEPT_WORKER: "1" } }), idle = () => { if (todo.length) { busy++; w.send(todo.shift()); } else if (!busy) { w.disconnect(); done(); } else setTimeout(idle, 50); }; w.on("message", ([j, r]) => { busy--; out[j] = r; idle(); }); idle(); } });
	const takes = JOBS.map((c, j) => ({ ...c, sent: JSON.stringify(c.sent), scene: JSON.stringify(c.scene) ?? "null", ...out[j] })); fs.writeFileSync(process.argv[3], JSON.stringify(takes));
	console.log(`[ref] kept: ${takes.length} characters, ${takes.length * 4} compiles in ${Date.now() - t0} ms: ${takes.map(t => `${t.name} ${t.steps.map(s => (s.repair ? `${s.repair[5] ? "skipped" : `${s.repair[0]}r ${s.repair[4].length} kept`}` : "none") + (s.removed ? ` -${s.removed.length}` : "")).join(", ")}${t.others.some(o => JSON.stringify(o) !== JSON.stringify(t.steps)) ? " (hangs on the last digits)" : ""}`).join("; ")}`); process.exit(0);
}
