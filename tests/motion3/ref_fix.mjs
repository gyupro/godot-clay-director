// CozyClay's own auto-fixes on whole specs: every fix on, then each one that did something alone.   node ref_fix.mjs <src> <out.json> [name,...]
// License: AGPL-3.0-or-later (godot_clay). Each take is made once or twice more from keys moved by 2 microns (0.0002 deg): what the original itself
// then makes of them (`slack`) is how far off a port with 32-bit positions may be. The takes of FORKS stand on a tie: the original makes another take of
// them when its joints move by 1 micron, the grain of a 32-bit position after a few sums, so what it makes with such noise (`forks`) is an answer as well. The original's WASM pose gives the same numbers as its JS, faster.
import fs from "node:fs"; import path from "node:path"; import { fork } from "node:child_process"; import { fileURLToPath, pathToFileURL } from "node:url"; import { ALL } from "./broken.mjs"; import "./mended.mjs"; import { shake } from "./noise.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href);
const { compileMotion } = await load("compiler/compile.js"), { skeletonFor } = await load("rigs/index.js"), { runMotionQa } = await load("qa/index.js"), { nameChecks } = await load("qa/check-names.js"), { FIX_KEYS } = await load("fix/index.js"), { qaOf } = await load("fix/qa-of.js");
const JOINTS = ["Hips", "Spine2", "Head", ...["Left", "Right"].flatMap(s => ["Arm", "ForeArm", "Hand", "HandMiddle3", "Leg", "Foot", "ToeBase"].map(j => s + j))], OF = { ground: "slide", reachLegs: "reach", reachBody: "reach", reachArms: "reach", otherHand: "grasp" };
delete process.env.CCLAY_POSE_WASM;
// by take: the noise seeds (noise.mjs) under which the original makes that other take, found by trying 60 to 250 of them; the last two takes come out
// differently under nearly every seed, and theirs are the ones that read the same as the port, or on either side of it
const FORKS = { "door y retime": [2], "chaos6 y all": [16], "arms y self": [52], "chaos3 y self": [42], "arms x self": [1098], "arms y all": [1057], "chaos3 y all": [52], "chaos5 y all": [37, 44, 64, 83] }, GRAIN = 1e-6;
// The slowest takes: jogged once instead of twice, and of a spec whose take with every fix on is one of them the self fix is not run alone.
const SLOW = new Set(["mouth y all", "pickup y all", "cup y self", "crate2 y all", "bat y all", "drift x all", "grabs y all", "bars x all", "bars y all", "bars y retime", "chaos1 x all", "chaos2 y all", "chaos4 x all", "chaos5 y all", "chaos6 x all", "chaos6 y all", "leaps1 y all", "leaps3 y all"]);
const SHARDS = 4, file = process.argv[3], worker = process.env.FIX_WORKER, only = process.argv[4]?.split(","), round = (k, v) => (typeof v === "number" ? (Number.isFinite(v) ? Math.round(v * 1e6) / 1e6 : null) : v);
const JOBS = []; // every process makes every spec, so the random ones come out the same
for (const [name, make, rigs] of ALL) for (const rig of rigs) {
	const sk = skeletonFor(rig), { scene = { objects: {} }, patch, ...raw } = JSON.parse(JSON.stringify(make(sk)));
	if (!patch && (!only || only.includes(name))) JOBS.push({ name, rig, sk, scene, spec: Object.assign(raw, { schema: "cozyclay.motion-spec.v1", fps: raw.fps ?? 24, label: name, keys: raw.keys.sort((a, b) => a.f - b.f) }) });
}
// a value moves by a wave of itself: keys that hold a value still hold it
const jogged = (keys, n) => { const jog = (v, d) => (v === 0 ? 0 : v + d * Math.sin(v * 12345.678 + n)); return keys.map(k => ({ ...k, set: Object.fromEntries(Object.entries(k.set).map(([ch, v]) => [ch, Array.isArray(v) && /^(root|hand|foot)/.test(ch) ? v.map(x => jog(x, 2e-6)) : typeof v === "number" && /yaw|pitch|roll|aswing|abend|wflex|wtwist/.test(ch) ? jog(v, 2e-4) : v])) })); };
/** What take b, from the jogged keys, reads differently from take a: the joints (m), the time map (frames), and the other fields as they are. */
const apart = (a, b) => ({ p: Math.max(...a.P.map((f, i) => Math.max(...f.map((p, j) => Math.hypot(...p.map((v, q) => v - b.P[i][j][q])))))), map: a.map && b.map ? Math.max(...a.map.map((v, i) => Math.abs(v - b.map[i]))) : a.map || b.map ? 1e9 : 0, fixed: b.fixed, groups: b.groups, moved: b.moved, runs: b.runs });
let seed = 9; const rnd = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 2 ** 32; };
const run = ({ sk, scene, spec: raw }, fix, shake) => {
	seed = 9;
	const spec = nameChecks({ ...raw, fix }), t0 = Date.now(), m = compileMotion(spec, { sk, scene }), ms = Date.now() - t0, qa = qaOf(m);
	const list = q => q.groups.map(g => [g.kind, g.subject, g.count, g.severity]), frames = m.frames, shaken = !shake ? [] : Array.from({ length: 4 }, () => { m.frames = frames.map(fr => ({ ...fr, s: { ...fr.s, P: fr.s.P.map(p => p.map(v => v + (rnd() - 0.5) * 4e-6)) } })); return list(qaOf(m)); });
	m.frames = frames;
	return { fix, ms, shaken, fixed: m.fixed, map: m.timeMap ? m.frames.map((_, f) => m.timeMap(f)) : null, moved: Object.fromEntries(Object.entries(m.flightMoved ?? {}).map(([k, v]) => [k, v.size])), runs: m.flightRuns ?? [], P: m.frames.map(fr => JOINTS.map(j => fr.s.P[sk.index[j]])), groups: list(qa), goals: qa.goals ?? null };
};
// [job, fix]: the take with every fix on, or with one of them alone
if (worker) process.on("message", ([j, name]) => {
	const job = JOBS[j], [kind, n, fork] = name.split("~"), fix = kind === "all" ? { penetration: 0.03 } : Object.fromEntries(FIX_KEYS.map(k => [k, k === kind ? (k === "penetration" ? 0.03 : true) : false]));
	shake(fork ? GRAIN : 0, +fork);
	process.send([j, name, JSON.parse(JSON.stringify(run(n ? { ...job, spec: { ...job.spec, keys: jogged(job.spec.keys, +n) } } : job, fix, !n), round))]);
});
else {
	const t0 = Date.now(), runs = JOBS.map(() => ({})), kinds = {}, todo = JOBS.map((_, j) => [j, "all"]), at = (j, name) => `${JOBS[j].name} ${JOBS[j].rig[0]} ${name}`, own = (j, name) => (name.includes("~") ? [] : SLOW.has(at(j, name)) ? [`${name}~1`] : [`${name}~1`, `${name}~2`]), forks = (j, name) => (name.includes("~") ? [] : (FORKS[at(j, name)] ?? []).map(seed => `${name}~~${seed}`));
	let busy = 0;
	await new Promise(done => { for (let k = 0; k < SHARDS; k++) {
		const w = fork(fileURLToPath(import.meta.url), process.argv.slice(2), { env: { ...process.env, FIX_WORKER: "1" } }), idle = () => { if (todo.length) { busy++; w.send(todo.shift()); return true; } if (busy === 0) { w.disconnect(); done(); } else setTimeout(idle, 50); };
		w.on("message", ([j, name, r]) => { busy--; runs[j][name] = r; todo.unshift(...own(j, name).map(x => [j, x])); todo.push(...forks(j, name).map(x => [j, x])); if (name === "all") todo.push(...[...new Set(Object.keys(r.fixed).map(f => OF[f] ?? f))].filter(f => f !== "self" || !SLOW.has(at(j, "all"))).map(f => [j, f])); idle(); }); idle();
	} });
	const ms = runs.reduce((a, r) => a + Object.values(r).reduce((b, x) => b + x.ms, 0), 0);
	runs.forEach((r, j) => { for (const k of Object.keys(r)) if (forks(j, k).length) { r[k].forks = forks(j, k).map(x => ({ ...r[x], seed: +x.split("~~")[1] })); for (const x of forks(j, k)) delete r[x]; } });
	runs.forEach((r, j) => { for (const k of Object.keys(r)) if (!k.includes("~")) { const mine = own(j, k); r[k].slack = mine.map(x => apart(r[k], r[x])); for (const x of mine) delete r[x]; } });
	const all = JOBS.map(({ name, rig, spec, scene }, j) => ({ name, rig, spec, scene, runs: runs[j] })), list = all.flatMap(c => Object.entries(c.runs).map(([k, r]) => [r.ms, `${c.name} ${c.rig[0]} ${k}`])).sort((a, b) => b[0] - a[0]);
	for (const c of all) for (const k of Object.keys(c.runs.all.fixed)) kinds[k] = (kinds[k] ?? 0) + 1;
	fs.writeFileSync(file, JSON.stringify(all)); console.log(`[ref] fix: ${all.length} specs, ${list.length} takes, ${ms} ms, in ${Date.now() - t0} ms; fixes ${JSON.stringify(kinds)}; slowest ${list.slice(0, 6).map(x => x[1] + " " + x[0]).join(", ")}`);
	process.exit(0);
}
