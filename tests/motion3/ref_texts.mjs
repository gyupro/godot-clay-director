// What CozyClay says about motions and takes: describe (every topic, every skill, several at once), the answer cut to a size (report.js, with flagged groups
// too), the change between two QAs, "install if clean", the frames of a contact sheet and the curves of a take, what hides the character from a camera and
// the camera that holds still for a whole take.   node ref_texts.mjs <src> <out.json>      License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url"; import "./mended.mjs"; import { specs } from "./spec_cases.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href);
const { describe, describeMany } = await load("describe.js"), R = await load("report.js"), { fitFlagged } = await load("qa/blocking.js"), { deltaOf } = await load("delta.js"), { installVerdict } = await load("install-verdict.js");
const B = await load("beats.js"), S = await load("sightline.js"), F = await load("shot-framing.js"), { compileSpec } = await load("pipeline.js"), { motionScene } = await load("scene.js"), { skeletonFor } = await load("rigs/index.js");
const { MOTION_ACTION_HELP } = await load("docs.js"), { DESCRIBE_TOPICS } = await load("schema/fields.js"), { SKILL_NAMES } = await load("skills/index.js");
let seed = 20261225; const rnd = () => { seed = (seed + 0x6d2b79f5) | 0; let t = Math.imul(seed ^ (seed >>> 15), 1 | seed); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
const int = (a, b) => a + Math.floor(rnd() * (b - a + 1)), pick = a => a[int(0, a.length - 1)], maybe = p => rnd() < p, r2 = v => Math.round(v * 100) / 100, text = JSON.stringify;
const tried = f => { try { return text(f()); } catch (e) { return `error: ${e.message}`; } }, out = {};

// describe
const asks = [...DESCRIBE_TOPICS.map(topic => ({ topic })), ...SKILL_NAMES.map(name => ({ topic: "skills", name })), { topic: "objekts" }, { topic: "goal" }, { topic: "" }, { topic: null }, { topic: 7 }, { topic: "skills", name: "walkto" }, { topic: "skills", name: "zzz" }, { topic: "goals", name: "x" }];
out.describe = asks.map(a => ({ ask: a, text: tried(() => describe(a.topic, a.name)) }));
out.many = Array.from({ length: 60 }, () => Array.from({ length: int(0, 6) }, () => { const a = pick(asks); return maybe(0.9) ? (typeof a.topic === "string" && DESCRIBE_TOPICS.includes(a.topic) && (a.name === undefined || SKILL_NAMES.includes(a.name)) ? a : { topic: "goals" }) : a; })).map(list => ({ list: text(list), text: tried(() => describeMany(list)) }));
out.docs = text(MOTION_ACTION_HELP);

// answers of every size: plain, with goals, probes, a long timeline, warnings, a repair, a delta
const KINDS = ["GOAL", "CONTACT", "SLIDE", "POP", "COLLIDE", "REACH", "FINGER_PEN", "BALANCE", "SUPPORT"], word = n => Array.from({ length: n }, () => pick(["left", "hand", "on", "the", "cup", "über", "f12", "table", "0.05", "m", "손", "knee"])).join(" ");
const group = flag => ({ kind: pick(KINDS), subject: `${maybe(0.4) ? "cup: " : ""}${word(int(1, maybe(0.1) ? 40 : 7))}`, count: int(1, 80), severity: r2(rnd() * 90), first: int(0, 50), last: int(50, 99), worst: r2(rnd()), worstFrame: int(0, 99), limit: 0.05, excess: r2(rnd()), ...(maybe(0.6) ? { hint: word(int(3, 60)) } : {}), ...(maybe(0.3) ? { patch: [{ op: "add", path: "/keys/@f=12/set/hand_l", value: [0.1, r2(rnd()), 0.3] }] } : {}), ...(flag ? { blocking: maybe(0.5) } : {}) });
const goal = i => ({ name: `goal ${i} ${word(2)}`, kind: pick(["near", "above", "moved", "still", "speed"]), ok: maybe(0.5), value: maybe(0.1) ? null : r2(rnd()), at: maybe(0.2) ? null : int(0, 90), need: r2(rnd()) });
const answer = flag => { const groups = Array.from({ length: maybe(0.15) ? 0 : int(1, 40) }, () => group(flag)).sort((a, b) => b.severity - a.severity), a = {};
	if (maybe(0.8)) a.specId = `spec-${int(1, 999)}`; if (maybe(0.7)) a.installed = pick([true, false]); a.frames = int(24, 400); a.fps = 24;
	if (maybe(0.95)) a.qa = { ok: groups.length === 0, total: groups.reduce((n, g) => n + g.count, 0), ...(maybe(0.8) ? { problems: groups.length } : {}), groups, ...(maybe(0.6) ? { goals: Array.from({ length: int(0, 8) }, (_, i) => goal(i)) } : {}), ...(maybe(0.3) ? { warnings: Array.from({ length: int(1, 12) }, () => word(int(5, 30))) } : {}), ...(flag ? { blocking: groups.filter(g => g.blocking).length } : {}) };
	if (maybe(0.7)) a.observations = { ...(maybe(0.7) ? { units: word(20) } : {}), joints: { Hips: [0, 1, 0] }, ...(maybe(0.6) ? { asked: [...Array.from({ length: int(0, 4) }, (_, i) => `use[${i}] ${word(int(4, 40))}`), ...Array.from({ length: int(0, 8) }, () => word(int(4, 40)))] } : {}) };
	if (maybe(0.4)) a.delta = { base: "spec-1", resolved: 1, new: 0, worse: 0, better: 2 };
	if (maybe(0.4)) a.repair = { rounds: 3, applied: Array.from({ length: int(0, 30) }, () => ({ op: "replace", path: `/keys/@f=${int(0, 99)}/set/hand_r`, value: [r2(rnd()), 1, 0], why: word(int(2, 20)) })) };
	if (maybe(0.6)) a.probes = Object.fromEntries(Array.from({ length: int(0, 16) }, (_, i) => [`probe ${i}`, maybe(0.5) ? { min: r2(rnd()), max: 1, mean: 0.5 } : { every: 4, rows: Array.from({ length: int(1, 16) }, (_, k) => [k * 4, r2(rnd()), 1, 0]) }]));
	if (maybe(0.7)) a.timeline = Array.from({ length: int(0, 40) }, (_, i) => ({ beat: word(2), f: [i * 5, i * 5 + 4], ...(maybe(0.7) ? { planted: { l: [[i * 5, i * 5 + 3]], r: [] } } : {}), ...(maybe(0.3) ? { events: [{ f: i * 5, event: "grab", object: "cup" }] } : {}) }));
	for (const [k, v] of [["fixed", { reach: int(1, 90), slide: { frames: 4 } }], ["search", { evals: 12, values: { a: r2(rnd()) } }], ["skills", [{ skill: "walkTo", f0: 0, end: 40 }]], ["ms", int(5, 900)]]) if (maybe(0.7)) a[k] = v;
	return a; };
out.fits = Array.from({ length: 500 }, (_, i) => { const flag = i % 2 === 1, a = answer(flag), budget = pick([6000, 6000, 6000, 3000, 1500, 900, 400, 20000]); return { flag, budget, a: text(a), brief: text(R.briefOf(a)), text: text((flag ? fitFlagged : R.fitOutput)(a, budget)) }; });
out.pages = Array.from({ length: 80 }, () => { const a = answer(false), parts = { groups: a.qa?.groups ?? [], ...(a.timeline ? { timeline: a.timeline } : {}), ...(a.probes ? { probes: a.probes } : {}) }, part = pick(["groups", "timeline", "probes"]), from = int(0, 12), budget = pick([6000, 1500, 200]); return { parts: text(parts), part, from, budget, text: text(R.reportPage(parts, "s", part, from, budget)) }; });
out.pages.push({ parts: "null", part: "groups", from: 0, budget: 6000, text: text(R.reportPage(null, "s", "groups")) });
out.deltas = Array.from({ length: 200 }, () => { const a = Array.from({ length: int(0, 14) }, () => group()), b = a.filter(() => maybe(0.7)).map(g => ({ ...g, severity: maybe(0.3) ? g.severity : r2(g.severity * (0.8 + rnd() * 0.4)) })).concat(Array.from({ length: int(0, 5) }, () => group())); for (const g of [...a, ...b]) if (maybe(0.05)) delete g.severity; return { a: text(a), b: text(b), text: text(deltaOf(a, b, "base")) }; });
out.verdicts = Array.from({ length: 60 }, () => { const on = pick([null, { groups: null }, { groups: Array.from({ length: int(0, 3) }, () => group()) }]), groups = Array.from({ length: int(0, 3) }, () => group()), qa = { ok: groups.length === 0, groups }; return { on: text(on), qa: text(qa), text: text(installVerdict(on, qa)) }; });

// takes: the moves of demo/moves and a few of the skills, each also behind a wall, seen by cameras all round
const box = (id, pos, size) => ({ id, name: id, renderer: "cube", x: pos[0], y: pos[1], z: pos[2], pos, size, footprint: { width: size[0], depth: size[2] }, height: size[1] });
const rec = o => ({ ...o, x: o.pos?.[0], y: o.pos?.[1], z: o.pos?.[2], footprint: o.size && { width: o.size[0], depth: o.size[2] }, height: o.size?.[1] });
// a post, a wall with a doorway, a room without one
const WALLS = [[box("wall", [0.3, 0, 2.2], [1.2, 2.2, 0.1])], [box("wall_a", [-2.4, 0, 2], [4, 3, 0.1]), box("wall_b", [2.4, 0, 2], [4, 3, 0.1]), box("over", [0, 2.1, 2], [0.8, 0.9, 0.1])],
	[box("north", [0, 0, 2.6], [6, 3, 0.1]), box("south", [0, 0, -2.6], [6, 3, 0.1]), box("east", [3, 0, 0], [0.1, 3, 5]), box("west", [-3, 0, 0], [0.1, 1.2, 5])]];
const jobs = []; for (const file of fs.readdirSync("demo/moves").filter(f => f.endsWith(".json")).sort()) { const d = JSON.parse(fs.readFileSync(path.join("demo/moves", file))); for (const [i, w] of WALLS.entries()) jobs.push([`${file.slice(0, -5)} ${["post", "door", "room"][i]}`, d.spec, motionScene([...d.scene.map(rec), ...w])]); }
for (const c of specs(skeletonFor("x-bot-tpose"), "x-bot-tpose")) if (["catch", "throw", "good cup", "good flip", "flip", "hit", "good walk"].includes(c.name)) jobs.push([c.name, c.sent, c.scene]);
out.takes = [];
for (const [name, spec, scene] of jobs) { let r; try { r = compileSpec(structuredClone(spec), { sk: skeletonFor("x-bot-tpose"), scene }, {}); } catch { continue; }
	const o = r.out, last = o.frames.length - 1, sp = r.spec ?? o.spec ?? spec, full = { ...sp, probes: [{ name: "hands", distance: ["joint:LeftHand", "joint:RightHand"] }, { distance: ["joint:Head", "joint:Hips"] }] }, take = { name, spec: text(spec), scene: text(scene), full: text(full), cams: [], beats: [], held: [] };
	take.actions = [[0, last], [5, Math.min(40, last)], [last, last]].map(range => ({ range, text: text(B.actionFrames(o, range)) }));
	for (const [range, count, even] of [[[0, last], 6, []], [[0, last], 12, [0, 10, 20, 30]], [[8, Math.min(60, last)], 4, [8, 9, 60]], [[0, 3], 6, []]]) { const at = { range, count, even, timeline: r.timeline ?? [], groups: r.qa.groups, objects: sp.objects ?? {}, actions: B.actionFrames(o, range) }; take.beats.push({ at: text(at), text: text(B.beatFrames(at)) }); }
	take.trace = [[0, last], [4, 12]].map(range => ({ range, text: text(B.traceSeries(o, full, range)) }));
	for (let k = 0; k < 24; k++) { const f = int(0, last), a = rnd() * 2 * Math.PI, d = 1.5 + rnd() * 5, eye = [Math.sin(a) * d, 0.2 + rnd() * 2.5, Math.cos(a) * d], focus = maybe(0.5) ? [{ p: [rnd() - 0.5, rnd() * 1.5, rnd()], own: maybe(0.3) ? Object.keys(scene.objects).slice(0, 1) : [] }] : []; take.cams.push({ f, eye, focus, ...S.blockersAt(o, eye, f, focus) }); }
	const frames = Array.from({ length: 6 }, (_, i) => Math.round((last * i) / 5));
	for (const [who, opts] of [[null, { asked: 0 }], [null, { asked: 90, mirror: -90, fixedLens: true }], [{ x: 0.4, y: 0, z: 0.2, rot: 35, scale: 1.2 }, { asked: 0, mirror: 180 }], [null, { asked: -30, aspect: 9 / 16 }]]) {
		const all = { tanV: Math.tan((20 * Math.PI) / 180), aspect: 16 / 9, fraction: 0.6, levelShare: 0.6, ...opts }, seen = who ? F.placedOut(o, { position: [0, 0, 0], yaw: 0 }, who) : o, cam = F.fitHeld(seen, frames, all), off = { eye: cam.eye.map((v, i) => v + (i === 0 ? 0.8 : 0)), lookAt: cam.lookAt };
		take.held.push({ frames, who, opts: all, cam, off: F.heldIssues(seen, off, frames, all) }); }
	out.takes.push(take);
}
// the whole specs of topic "examples" (that they compile the same is in the pipeline set): what QA says of them
const sk = skeletonFor("x-bot-tpose"), all = specs(sk, "x-bot-tpose"); out.examples = [1, 2, 3, 4].map(k => { const c = all.find(x => x.name === `example${k}`), r = compileSpec(structuredClone(c.sent), { sk, scene: c.scene }, {}); return { name: c.name, scene: text(c.scene), groups: text(r.qa.groups.map(g => [g.kind, g.subject, g.count])) }; });
fs.writeFileSync(process.argv[3], JSON.stringify(out)); const n = out.takes;
console.log(`[ref] texts: ${out.describe.length} topics and skills, ${out.many.length} calls for several, ${out.fits.length} answers (${out.fits.filter(f => f.text !== f.a && f.text.includes('"more"')).length} cut), ${out.deltas.length} deltas, ${n.length} takes (${n.map(t => t.name).join(", ")}), ${n.reduce((a, t) => a + t.cams.filter(c => c.by.length).length, 0)} of ${n.length * 24} eyes blocked, held cameras ${n.reduce((a, t) => a + t.held.filter(h => h.cam.lensFactor > 1).length, 0)} on a longer lens, ${n.reduce((a, t) => a + t.held.filter(h => h.cam.hidden.length || h.off.outOfFrame.length).length, 0)} that miss something, examples ${out.examples.map(e => JSON.parse(e.groups).length).join(" ")} issues`);
