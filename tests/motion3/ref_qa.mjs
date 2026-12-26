// CozyClay's own QA of whole specs compiled with the fixes off: every issue, the groups, goals, warnings, blocking and observations.   node ref_qa.mjs <src> <out.json> [name,...]
// License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { fork } from "node:child_process"; import { fileURLToPath, pathToFileURL } from "node:url"; import { ALL } from "./broken.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href), qa = f => load(`qa/${f}.js`);
const { compileMotion } = await load("compiler/compile.js"), { skeletonFor } = await load("rigs/index.js"), { runMotionQa } = await qa("index"), { nameChecks } = await qa("check-names"), { markBlocking } = await qa("blocking"), { groupKey } = await qa("severity");
const { generalChecks, QA_LIMITS } = await qa("checks"), { styleChecks, floatChecks, airRuns, observeMotion, speedExcess } = await qa("style"), { flightChecks } = await qa("flight-checks"), { specChecks } = await qa("spec-checks"), { objectChecks } = await qa("object-checks"), { graspChecks } = await qa("grasp-checks"), { fingerChecks } = await qa("finger-checks"), { loadChecks, observeLoad } = await load("load.js"), { goalChecks } = await qa("goals"), { wristIssues } = await qa("wrist-checks"), { peopleChecks } = await qa("people-checks"), { heldDriftIssues } = await qa("held-drift"), { keyReachIssues } = await qa("key-reach"), { heldReadings } = await qa("key-checks");
const { observeNear } = await qa("near"), { observeWrist } = await qa("wrist-obs"), { observeGait } = await qa("gait-observe"), { observeLife } = await qa("motion-life"), { springPivots } = await qa("spring-pivot"), { observeAsked } = await qa("asked");
const SHARDS = 4, shard = process.env.QA_SHARD, out = [], only = process.argv[4]?.split(","), round = (k, v) => (v === Infinity ? 1e99 : typeof v === "number" ? Math.round(v * 1e6) / 1e6 : v);
// two answers say the same: their numbers within one unit of the last digit
const number = /-?\d+(\.\d+)?/g, digits = s => (s.split(".")[1] ?? "").length, plain = h => JSON.stringify(h).replaceAll("+", "");
const alike = (a, b) => { if (!b) return false; const [p, q] = [plain(a), plain(b)], [x, y] = [p.match(number) ?? [], q.match(number) ?? []]; return p === q || (p.replace(number, "#") === q.replace(number, "#") && x.every((v, i) => Math.abs(v - y[i]) <= 1.01 * 10 ** -Math.max(digits(v), digits(y[i])))); };
let count = 0;
if (shard !== undefined) for (const [name, make, rigs] of ALL) for (const rig of rigs) {
	const sk = skeletonFor(rig), { scene = { objects: {} }, ...raw } = JSON.parse(JSON.stringify(make(sk)));
	Object.assign(raw, { schema: "cozyclay.motion-spec.v1", fps: raw.fps ?? 24, label: name, keys: raw.keys.sort((a, b) => a.f - b.f) });
	// every process makes every spec, so the random ones come out the same, and compiles its own share
	if (count++ % SHARDS !== +shard || (only && !only.includes(name))) continue;
	const spec = nameChecks(raw), checks = spec.checks ?? {}, window = name === "goals" && rig[0] === "x" ? [8, 40] : undefined, t0 = Date.now(), m = compileMotion(spec, { sk, scene }, { fixes: false, window }), ms = Date.now() - t0; for (const [f, j, d] of raw.patch ?? []) m.frames[f].s.P[sk.index[j]] = m.frames[f].s.P[sk.index[j]].map((v, i) => v + d[i]);
	const t1 = Date.now(), qa = runMotionQa(sk, m, spec, { explain: false }), qaMs = Date.now() - t1;
	const used = (raw.generators ?? []).map(g => ({ skill: "walkTo", f0: g.f0, end: g.f0 + g.steps * g.period })), use = used.map(() => ({ skill: "walkTo", args: { to: [2.2, 2.2], heading: [0, 100], steps: 10 } }));
	const read = () => {
		const runs = airRuns(m, checks.supports), goals = goalChecks(m, spec.goals ?? []);
		const issues = [...generalChecks(sk, m, checks), ...specChecks(m, checks), ...objectChecks(sk, m, spec), ...graspChecks(sk, m), ...fingerChecks(sk, m), ...loadChecks(sk, m), ...floatChecks(m, checks, runs), ...flightChecks(m, checks, runs), ...styleChecks(sk, m, checks, { ...QA_LIMITS, ...checks.limits }), ...wristIssues(sk, m), ...peopleChecks(sk, m, checks), ...heldDriftIssues(sk, m), ...keyReachIssues(sk, m, spec), ...goals.issues].map(i => [i.kind, i.msg, i.frame + m.f0, i.value, i.limit]);
		return { runs, issues, goals: spec.goals ? goals.results : undefined, obs: { motion: observeMotion(sk, m, checks), held: heldReadings(m), near: observeNear(sk, m), wrist: observeWrist(sk, m), gait: observeGait(sk, m, m.keys), life: observeLife(sk, m, raw.keys), spring: springPivots(m), load: observeLoad(sk, m), excess: [...speedExcess(sk, m, checks.limits ?? {}, { ...QA_LIMITS, ...checks.limits })], asked: observeAsked(m, { used, use, checks, goals: spec.goals ?? [], results: goals.results }) } };
	};
	const own = read(), explained = () => runMotionQa(sk, m, spec, { userSpec: raw }).groups.slice(0, 16).map(g => [groupKey(g), g.cause ?? null, g.hint ?? null, g.patch ?? null, g.candidates ?? null]), hints = explained(), waver = new Set(), marked = markBlocking(qa.groups, m).map(g => g.blocking), loose = new Set(), shaky = new Set(), frames = m.frames;
	if (own.issues.length !== qa.total) throw new Error(`${name}: ${own.issues.length} issues, QA says ${qa.total}`);
	// what a body moved by 2 microns reads differently is a tie, not an answer: `shaky` issues come or go, `loose` readings change
	const id = i => `${groupKey({ kind: i[0], subject: i[1] })}|${i[2]}`, ids = new Set(own.issues.map(id));
	const looser = (a, b, at) => { if (a && b && typeof a === "object" && typeof b === "object" && !(Array.isArray(a) && a.length !== b.length)) for (const k of new Set([...Object.keys(a), ...Object.keys(b)])) looser(a[k], b[k], Array.isArray(a) ? `${at}[${k}]` : `${at}.${k}`); else if (typeof a === "number" && typeof b === "number" ? Math.abs(a - b) > 0.005 * Math.max(1, Math.abs(a)) : a !== b) loose.add(at); };
	let turn = 9; const jog = () => { turn = (turn * 1664525 + 1013904223) >>> 0; return (turn / 2 ** 32 - 0.5) * 4e-6; };
	// (a foot that rides the hips changes exactly as much as they do: the keyed channels move by 0.2 microns too, the grain of a Vector3)
	const baked = m.baked, grain = v => (typeof v === "number" ? v + jog() * 0.1 : Array.isArray(v) ? v.map(grain) : v);
	for (let k = 0; k < 16; k++) {
		m.frames = frames.map(fr => ({ ...fr, s: { ...fr.s, P: fr.s.P.map(p => p.map(v => v + jog())) } }));
		// the frame of a peak on a flat stretch and the window of a perfect mirror are the likeliest ties, and cheap to ask for often
		looser(own.obs.motion, observeMotion(sk, m, checks), "motion"); looser(own.obs.life, observeLife(sk, m, raw.keys), "life");
		if (k >= 4) continue;
		m.baked = Object.fromEntries(Object.entries(baked).map(([ch, v]) => [ch, Array.isArray(v) && Array.isArray(v[0]) ? v.map(grain) : v]));
		const shaken = read(), now = new Set(shaken.issues.map(id));
		for (const i of ids) if (!now.has(i)) shaky.add(i);
		for (const i of now) if (!ids.has(i)) shaky.add(i);
		const again = new Map(explained().map(h => [h[0], h])); for (const h of hints) if (!alike(h, again.get(h[0]))) waver.add(h[0]);
		looser(own.goals, shaken.goals, "goals"); for (const o of Object.keys(own.obs)) looser(own.obs[o], shaken.obs[o], o);
	}
	m.frames = frames; m.baked = baked;
	out.push({ i: count, name, rig, spec: raw, scene, window, ms, qaMs, qa, marked, ...own, shaky: [...shaky], loose: [...loose], hints, waver: [...waver] });
}
const file = process.argv[3], part = k => `${file}.${k}`;
if (shard !== undefined) fs.writeFileSync(part(shard), JSON.stringify(out, round));
else {
	const t0 = Date.now(), codes = await Promise.all(Array.from({ length: SHARDS }, (_, k) => new Promise(done => fork(fileURLToPath(import.meta.url), process.argv.slice(2), { env: { ...process.env, QA_SHARD: k } }).on("exit", done))));
	if (codes.some(Boolean)) process.exit(1);
	const all = codes.flatMap((_, k) => { const list = JSON.parse(fs.readFileSync(part(k), "utf8")); fs.rmSync(part(k)); return list; }).sort((a, b) => a.i - b.i), kinds = {};
	for (const c of all) for (const g of c.qa.groups) kinds[g.kind] = (kinds[g.kind] ?? 0) + 1;
	fs.writeFileSync(file, JSON.stringify(all)); console.log(`[ref] qa: ${all.length} specs, ${all.reduce((a, c) => a + c.ms, 0)} ms compiling, ${all.reduce((a, c) => a + c.qaMs, 0)} ms of QA, in ${Date.now() - t0} ms; ${all.reduce((a, c) => a + c.shaky.length, 0)} of ${all.reduce((a, c) => a + c.issues.length, 0)} issues and ${all.reduce((a, c) => a + c.loose.length, 0)} readings are ties; ${all.reduce((a, c) => a + c.waver.length, 0)} of ${all.reduce((a, c) => a + c.hints.length, 0)} hints; ${all.reduce((a, c) => a + c.hints.filter(h => h[3]).length, 0)} patches; groups ${JSON.stringify(kinds)}`);
}
