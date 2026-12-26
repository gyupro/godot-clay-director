// CozyClay's own repair loop (repair.js, repair-tune.js, hint-check.js) on specs with problems, and its small changes for made-up problems.
// What the last hints say is asked SEEDS times more with the joints of the repaired spec moved by 1 micron (`others`): a severity in a text is a rounded sum.
// node ref_repair.mjs <src> <out.json> [name,...]     License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { fork } from "node:child_process"; import { fileURLToPath, pathToFileURL } from "node:url"; import { specs } from "./spec_cases.mjs"; import "./mended.mjs"; import { shake } from "./noise.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href), only = process.argv[4]?.split(",");
const { FINGER_PRESETS } = await load("compiler/vocab.js"); if (!FINGER_PRESETS.includes("rest")) FINGER_PRESETS.push("rest");
const { WALK_FIELDS } = await load("schema/fields.js"), { WALK_TYPES } = await load("schema/types.js"); if (!WALK_FIELDS.includes("turnFrom")) { WALK_FIELDS.push("turnFrom"); WALK_TYPES.turnFrom = { type: "number" }; }
const { compileSpec } = await load("pipeline.js"), { prepareSpec } = await load("correct.js"), { autoSpec } = await load("auto-spec.js"), { skeletonFor } = await load("rigs/index.js"), { repairSpec } = await load("repair.js"), { tuneCandidates } = await load("repair-tune.js"), { checkHints } = await load("hint-check.js");
const WANT = { y: ["catch", "hit", "tempo", "kneesWorld", "good targets", "good limbs", "good door"], x: ["hitFrom", "idleBody", "tempo", "gripBoth", "throw", "placed", "catch"] };
const SEEDS = 6, JOBS = []; for (const rig of ["x-bot-tpose", "y-bot-tpose"]) { const sk = skeletonFor(rig); for (const c of specs(sk, rig)) if (WANT[rig[0]].includes(c.name) && (!only || only.includes(c.name))) JOBS.push({ name: `${c.name} ${rig[0]}`, rig, sent: c.sent, scene: c.scene }); }
const round = (k, v) => (typeof v === "number" ? (Number.isFinite(v) ? Math.round(v * 1e6) / 1e6 : null) : v), say = qa => ({ groups: (qa.groups ?? []).map(g => [g.kind, g.subject, g.count, g.severity]), goals: (qa.goals ?? []).map(g => g.ok), patches: (qa.groups ?? []).map(g => [g.patch ?? null, g.patchTried ?? null, g.patchChecked ?? null]) });
function run({ rig, sent, scene }) {
	const sk = skeletonFor(rig), notes = [], t0 = Date.now(), seen = new Map(), once = s => { const r = compileSpec(s, { sk, scene }, {}); seen.set(JSON.stringify(s), r.qa); return r; }, start = prepareSpec(autoSpec(structuredClone(sent), sk), { sk, scene }, notes);
	const first = say(compileSpec(structuredClone(start), { sk, scene }, {}).qa), r = repairSpec(start, { rounds: 2, limitMs: 1e9 }, once); checkHints(r.spec, r.result.qa, s => seen.get(JSON.stringify(s)) ?? once(s).qa);
	const others = []; for (let n = 1; n <= SEEDS; n++) { shake(1e-6, n); const q = compileSpec(structuredClone(r.spec), { sk, scene }, {}).qa; checkHints(r.spec, q, s => compileSpec(s, { sk, scene }, {}).qa); others.push(say(q).patches); } shake(0);
	return { others, ms: Date.now() - t0, first, repair: r.repair, spec: r.spec, after: say(r.result.qa) };
}
if (process.env.REPAIR_WORKER) process.on("message", j => { process.send([j, JSON.parse(JSON.stringify(run(JOBS[j]), round))]); });
else {
	// the small changes for problems of every kind on specs of every shape
	const tunes = [], sk = skeletonFor("x-bot-tpose"); for (const c of specs(sk, "x-bot-tpose")) {
		if (only || c.name.startsWith("wrong") || c.name.startsWith("spoiled") || !c.sent || typeof c.sent !== "object" || Array.isArray(c.sent) || tunes.length > 500) continue;
		const s = c.sent, use = s.use ?? [], keys = s.keys ?? [], at = [0, 12, 30.4, 61], groups = [];
		use.forEach((u, i) => { for (const worst of [5.2, 90]) groups.push({ kind: "POP", subject: "LeftFoot", worst, limit: 5, worstFrame: 12, cause: `made by use[${i}] ${u?.skill} at f12` }); }); groups.push({ kind: "SLIDE", subject: "a", worst: 1.1, limit: 1, worstFrame: 3, cause: "use[99] walkTo" });
		if (keys.length > 1) for (const [a, b] of [[0, 1], [keys.length - 2, keys.length - 1]]) for (const patch of [undefined, [{ op: "remove", path: "/keys/0" }]]) groups.push({ kind: "ACC", subject: "x", worst: 1.2, limit: 1, worstFrame: 4, cause: `between keys[${a}] f${keys[a]?.f} and keys[${b}] f${keys[b]?.f}`, ...(patch ? { patch } : {}) });
		for (const f of at) for (const [kind, worst, limit, cause] of [["GOAL", 0.08, 0.02, "the hand is short"], ["GOAL", 0.3, 0.02, "the hand is short"], ["WRIST", 95, 80, "held"], ["WRIST", 95, 80, "fix.self turned it"]]) groups.push({ kind, subject: "g", worst, limit, worstFrame: f, cause });
		groups.push({ kind: "GOAL", subject: "none", worst: 0.03, limit: 0.02 }); tunes.push({ name: c.name, spec: JSON.stringify(s), rows: groups.map(g => [g, tuneCandidates(g, s)]) });
	}
	const t0 = Date.now(), out = [], todo = JOBS.map((_, j) => j); let busy = 0;
	await new Promise(done => { for (let k = 0; k < 4; k++) { const w = fork(fileURLToPath(import.meta.url), process.argv.slice(2), { env: { ...process.env, REPAIR_WORKER: "1" } }), idle = () => { if (todo.length) { busy++; w.send(todo.shift()); } else if (!busy) { w.disconnect(); done(); } else setTimeout(idle, 50); }; w.on("message", ([j, r]) => { busy--; out[j] = r; idle(); }); idle(); } });
	const takes = JOBS.map((c, j) => ({ ...c, sent: JSON.stringify(c.sent), scene: JSON.stringify(c.scene) ?? "null", ...out[j] })); fs.writeFileSync(process.argv[3], JSON.stringify({ tunes, takes }));
	console.log(`[ref] repair: ${tunes.reduce((n, t) => n + t.rows.length, 0)} problems tuned on ${tunes.length} specs; ${takes.length} repairs (${takes.map(t => `${t.name}: ${t.repair.compiles} compiles, ${t.repair.applied.length} kept`).join("; ")}) in ${Date.now() - t0} ms`); process.exit(0);
}
