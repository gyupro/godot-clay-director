// What CozyClay's physics overlay has to draw over a stored take (physics-view.js, physics-trail.js, physics-frames.js): the centre of mass and its state, the
// ground the feet hold, the flights beside their parabola and the paths of what swings on a spring, on every frame; and what a whole cast's takes move
// (object-tracks.js). The takes themselves go along, so both sides measure the same one.   node ref_physics.mjs <src> <out.json>      License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url"; import "./mended.mjs"; import { specs } from "./spec_cases.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href);
const { compileSpec } = await load("pipeline.js"), { bakeTake } = await load("take.js"), { skeletonFor } = await load("rigs/index.js"), { motionScene } = await load("scene.js"), Vw = await load("physics-view.js"), Tr = await load("physics-trail.js"), { takeOut } = await load("physics-frames.js"), { objectTracksOf } = await load("object-tracks.js");
const b64 = a => Buffer.from(a.buffer, a.byteOffset, a.byteLength).toString("base64"), deg = v => v * 180 / Math.PI, text = JSON.stringify;
/** Scene records that make the motion scene of a case again (its boxes, turned by the renderer's Euler XYZ, and the groups over them). */
function recordsOf(scene) {
	const list = [], seen = new Set(), pose = (p, R) => ({ x: p[0], y: p[1], z: p[2], rotX: deg(Math.atan2(-R[1][2], R[2][2])), rot: deg(Math.asin(Math.max(-1, Math.min(1, R[0][2])))), rotZ: deg(Math.atan2(-R[0][1], R[0][0])) });
	for (const [id, o] of Object.entries(scene.objects ?? {})) {
		(o.ancestors ?? []).forEach((g, i) => { if (!seen.has(g)) { seen.add(g); list.push({ id: g, renderer: "empty", ...pose(o.ancestorPoses[i].pos, o.ancestorPoses[i].R), ...(o.ancestors[i + 1] ? { parent: o.ancestors[i + 1] } : {}) }); } });
		list.push({ id, name: o.name ?? id, renderer: o.renderer ?? "cube", ...pose(o.pos, o.R), footprint: { width: 2 * o.half[0], depth: 2 * o.half[2] }, height: 2 * o.half[1], ...(o.ancestors?.length ? { parent: o.ancestors[0] } : {}) });
	}
	return list;
}
const rec = o => ({ ...o, x: o.pos?.[0], y: o.pos?.[1], z: o.pos?.[2], footprint: o.size && { width: o.size[0], depth: o.size[2] }, height: o.size?.[1] }), jobs = [], out = { takes: [] };
for (const file of ["sit_stand", "take_hold", "walk_turn"]) { const d = JSON.parse(fs.readFileSync(`demo/moves/${file}.json`)); jobs.push([file, "x-bot-tpose", d.spec, d.scene.map(rec)]); }
const NAMES = ["flipBack", "flipFront", "cartwheel", "hit", "hitFrom", "throw", "tempo", "poses", "kneesWorld", "exit", "walkInto", "example4", "good falls", "good rider", "good door", "good carry", "good ball"];
for (const rig of ["x-bot-tpose", "y-bot-tpose"]) for (const c of specs(skeletonFor(rig), rig)) if (NAMES.includes(c.name) && (rig[0] === "x" || !["exit", "good ball", "walkInto"].includes(c.name))) jobs.push([`${c.name} ${rig[0]}`, rig, c.sent, recordsOf(c.scene)]);
// things on a spring: a lamp on a door, a sign that is thrown, a tail of two boxes under a group; and a hop with the hips held up (a flight that does not fall)
const box = (id, pos, size, more = {}) => ({ id, renderer: "cube", x: pos[0], y: pos[1], z: pos[2], footprint: { width: size[0], depth: size[2] }, height: size[1], ...more }), still = c => specs(skeletonFor("x-bot-tpose"), "x-bot-tpose").find(x => x.name === c).sent;
const key = (f, pos, q = [0, 0, 0, 1]) => ({ f, pos, rot: q }), swing = { stiffness: 60, damping: 0.2 };
jobs.push(["springs", "x-bot-tpose", { ...still("good idle"), frames: 60, checks: { limits: { balance: 0.005 } }, objects: { sign: { keys: [key(0, [1, 1.6, 1]), key(10, [1.6, 1.6, 1]), key(20, [1, 1.6, 1.2]), key(40, [1, 1.9, 1.2])], spring: swing }, tail: { keys: [key(0, [-1, 1.4, 0]), key(8, [-1.5, 1.4, 0.4]), key(30, [-1, 1.2, 0.4])], spring: swing }, plain: { keys: [key(0, [0, 0, 2]), key(20, [0.5, 0, 2])] } } },
	[box("sign", [1, 1.6, 1], [0.4, 0.3, 0.02]), { id: "tail", renderer: "empty", x: -1, y: 1.4, z: 0 }, box("tail_a", [-1, 1.2, 0], [0.05, 0.2, 0.05], { parent: "tail" }), box("tail_b", [-1, 0.9, 0.05], [0.04, 0.3, 0.06], { parent: "tail", rotX: 12 }), box("plain", [0, 0, 2], [0.3, 0.3, 0.3])]]);
const PLACES = [{ position: [0, 0, 0], yaw: 0 }, { position: [1.2, 0, -0.7], yaw: 130 }, { position: [-3, 0.4, 2], yaw: -35 }];
for (const [i, [name, rig, spec, records]] of jobs.entries()) {
	let r; const sk = skeletonFor(rig); try { r = compileSpec(structuredClone(spec), { sk, scene: motionScene(records) }, {}); } catch (e) { console.log(`${name}: ${e.message.slice(0, 160)}`); continue; }
	// where the take was compiled: a take keeps the world it was measured in, so only the character's frame changes; every fifth body is of another scale (its joints then stand elsewhere: another measure)
	const place = PLACES[i % 3], take = bakeTake(sk, r.out, place); take.spec = JSON.parse(text(r.spec)); if (i % 5 === 4) take.scale = i % 2 ? 1.3 : 0.7;
	const v = Vw.physicsView(take, records), o = takeOut(take, records), I = o.ctx.sk.index, rows = [];
	for (let f = 0; f < take.frameCount; f++) { const c = Vw.comAt(v, f); rows.push({ com: c, support: Vw.supportAt(v, f), trails: f % 7 === 0 || f === take.frameCount - 1 ? Tr.tipTrails(v, f) : null, head: o.frames[f].s.P[I.Head], hand: o.frames[f].s.P[I.LeftHand], boxes: f % 9 === 0 ? Object.fromEntries(Object.entries(o.objectsAt(f)).map(([id, b]) => [id, { pos: b.pos, R: b.R }])) : null }); }
	const packed = Object.fromEntries(Object.entries(take.objects).map(([id, t]) => [id, Object.fromEntries(Object.entries(t).map(([k, a]) => [k, { t: a.constructor.name, d: b64(a) }]))]));
	out.takes.push({ name, records: text(records), take: { ...take, rot: b64(take.rot), hips: b64(take.hips), objects: packed, spec: text(take.spec) }, rows, arcs: Vw.airArcs(v), limit: v.limit, odd: [-5, 3.5, 1e9, NaN].map(f => Vw.comAt(v, f).frame), short: Tr.tipTrails(v, 12, 5) });
}
const cast = [out.takes.findIndex(t => t.name === "take_hold"), out.takes.findIndex(t => t.name === "throw x"), out.takes.findIndex(t => t.name === "good ball x")], raw = out.takes; out.cast = cast;
{ const motionFor = id => (id === "none" ? null : id === "old" ? { schema: "cozyclay.take.v2", objects: { x: {} } } : { schema: "cozyclay.take.v3", frameCount: raw[id].take.frameCount, objects: raw[id].take.objects }); out.tracks = [...objectTracksOf({ motionFor }, [...cast, "none", "old"].map(id => ({ id })))].map(([id, t]) => [id, String(t.characterId), t.frameCount, Object.keys(t).sort()]); }
out.none = [null, {}, { schema: "cozyclay.take.v3", frameCount: 0 }, { schema: "cozyclay.take.v2", frameCount: 3 }].map(t => Vw.physicsView(t, []));
fs.writeFileSync(process.argv[3], text(out)); const count = {}; for (const t of out.takes) for (const r of t.rows) count[r.com.state] = (count[r.com.state] ?? 0) + 1;
console.log(`[ref] physics: ${out.takes.length} takes (${out.takes.map(t => t.name).join(", ")}), ${out.takes.reduce((n, t) => n + t.rows.length, 0)} frames ${text(count)}, flights ${out.takes.flatMap(t => t.arcs.map(a => `${t.name} ${a.a}-${a.b}${a.float ? " floats" : ""}`)).join(", ")}, trails ${out.takes.flatMap(t => t.rows[0].trails.map(x => `${t.name}: ${x.id}`)).join(", ")}, tracks ${out.tracks.map(t => t[0]).join(" ")}, limits ${[...new Set(out.takes.map(t => t.limit))].join(" ")}`);
