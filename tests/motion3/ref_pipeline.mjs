// CozyClay's whole compile of sent specs (pipeline.js compileSpec): the take, its QA, observations, timeline, probes, search and notes, or the refusal with
// what was corrected before it.   node ref_pipeline.mjs <src> <out.json> [name,...]      License: AGPL-3.0-or-later (godot_clay).
// Each take is made TURNS times more with its joints moved by 1 micron, the grain of a 32-bit position after a few sums: `others`. A reading that changes in
// one of them is a tie (`loose`), and a take that then turns into another stands on one: the port may make any of them, each to the same tolerances.
import fs from "node:fs"; import path from "node:path"; import { fork } from "node:child_process"; import { fileURLToPath, pathToFileURL } from "node:url"; import { SKILLS, specs } from "./spec_cases.mjs"; import { CASES } from "./cases.mjs"; import "./mended.mjs"; import { shake } from "./noise.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href);
const { FINGER_PRESETS } = await load("compiler/vocab.js"); if (!FINGER_PRESETS.includes("rest")) FINGER_PRESETS.push("rest");
const { WALK_FIELDS } = await load("schema/fields.js"), { WALK_TYPES } = await load("schema/types.js"); if (!WALK_FIELDS.includes("turnFrom")) { WALK_FIELDS.push("turnFrom"); WALK_TYPES.turnFrom = { type: "number" }; }
const { compileSpec } = await load("pipeline.js"), { skeletonFor } = await load("rigs/index.js"), { specIdOf } = await load("spec-store.js");
delete process.env.CCLAY_POSE_WASM;
const JOINTS = ["Hips", "Spine2", "Head", ...["Left", "Right"].flatMap(s => ["Arm", "ForeArm", "Hand", "HandMiddle3", "Leg", "Foot", "ToeBase"].map(j => s + j))], GRAIN = 1e-6, TURNS = 4, SHARDS = 4, only = process.argv[4]?.split(",");
const round = (k, v) => (typeof v === "number" ? (Number.isFinite(v) ? Math.round(v * 1e6) / 1e6 : null) : v), GOOD = ["targets", "limbs", "carry", "ball", "door", "cup", "follow", "pickup"], JOBS = [];
for (const rig of ["x-bot-tpose", "y-bot-tpose"]) { const sk = skeletonFor(rig); for (const c of specs(sk, rig)) {
	const whole = c.name in SKILLS || (rig[0] === "y" && c.name.startsWith("good ") && GOOD.includes(c.name.slice(5))), wrong = c.name.startsWith("wrong ") || c.name.startsWith("spoiled ");
	if ((whole || wrong) && (!only || only.includes(c.name))) JOBS.push({ ...c, rig, sk, whole });
} }
function run({ sk, sent, scene, whole }) {
	const t0 = Date.now(); let r;
	// (a wrong spec is only asked for its refusal: what is taken is stopped before it is compiled)
	const at = whole ? sent : sent && typeof sent === "object" && !Array.isArray(sent) ? { ...structuredClone(sent), probes: [{ position: "no such bone" }] } : sent;
	try { r = compileSpec(structuredClone(at), { sk, scene }); } catch (e) { return /^MOTION_SPEC_INVALID/.test(e.message) ? { error: e.message, ms: Date.now() - t0 } : { crash: e.message, ms: Date.now() - t0 }; }
	const { groups, ...qa } = r.qa;
	return { ms: Date.now() - t0, id: specIdOf(r.spec), P: r.out.frames.map(f => JOINTS.map(j => f.s.P[sk.index[j]])), groups: groups.map(g => [g.kind, g.subject, g.count, g.severity]), read: { qa, fixed: r.fixed, observations: r.observations, timeline: r.timeline, probes: r.probes ?? null, notes: r.notes ?? null, search: r.search && { ...r.search, ms: 0 }, used: r.used } };
}
if (process.env.PIPE_WORKER) process.on("message", ([j, n]) => { shake(n ? GRAIN : 0, n); process.send([j, n, JSON.parse(JSON.stringify(run(JOBS[j]), round))]); });
else {
	const t0 = Date.now(), runs = JOBS.map(() => []), todo = JOBS.flatMap((c, j) => Array.from({ length: c.whole ? 1 + TURNS : 1 }, (_, n) => [j, n]));
	const looser = (a, b, at, out) => { if (a && b && typeof a === "object" && typeof b === "object" && !(Array.isArray(a) && a.length !== b.length)) for (const k of new Set([...Object.keys(a), ...Object.keys(b)])) looser(a[k], b[k], Array.isArray(a) ? `${at}[${k}]` : `${at}.${k}`, out); else if (typeof a === "number" && typeof b === "number" ? Math.abs(a - b) > 0.0011 * Math.max(1, Math.abs(a)) : a !== b) out.add(at); };
	let busy = 0;
	await new Promise(done => { for (let k = 0; k < SHARDS; k++) {
		const w = fork(fileURLToPath(import.meta.url), process.argv.slice(2), { env: { ...process.env, PIPE_WORKER: "1" } }), idle = () => { if (todo.length) { busy++; w.send(todo.shift()); } else if (busy === 0) { w.disconnect(); done(); } else setTimeout(idle, 50); };
		w.on("message", ([j, n, r]) => { busy--; runs[j][n] = r; idle(); }); idle();
	} });
	const out = JOBS.map(({ sk, whole, ...c }, j) => {
		const [own, ...others] = runs[j], loose = new Set(); if (own.read) for (const o of others) if (o.read) for (const k of Object.keys(own.read)) looser(own.read[k], o.read[k], k, loose);
		return { ...c, sent: JSON.stringify(c.sent) ?? "null", scene: JSON.stringify(c.scene) ?? "null", ...own, others, loose: [...loose] };
	}), n = k => out.filter(c => c[k]).length;
	fs.writeFileSync(process.argv[3], JSON.stringify(out)); console.log(`[ref] pipeline: ${out.length} specs, ${n("read")} takes (each ${1 + TURNS} times), ${n("error")} refused, ${n("crash")} break it, ${out.reduce((a, c) => a + c.ms, 0)} ms once, in ${Date.now() - t0} ms; ${out.reduce((a, c) => a + c.loose.length, 0)} readings are ties`);
	for (const c of out) if (c.crash || (c.error && c.name in SKILLS)) console.log(`   ${c.name} ${c.rig[0]}: ${(c.crash ?? c.error).slice(0, 300)}`);
	process.exit(0);
}
