// The cameras of a check sheet as CozyClay places them (views.js): random views, frames, focus refs and trails over takes with things that are carried,
// thrown, opened and driven, where the camera of a riding view stands on each frame, what a point becomes in the picture, and every list of views with the
// one that is added to it.   node ref_views.mjs <src> <out.json>      License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url"; import "./mended.mjs"; import { specs } from "./spec_cases.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href);
const W = await load("views.js"), { compileSpec } = await load("pipeline.js"), { motionScene } = await load("scene.js"), { skeletonFor } = await load("rigs/index.js");
let seed = 20261226; const rnd = () => { seed = (seed + 0x6d2b79f5) | 0; let t = Math.imul(seed ^ (seed >>> 15), 1 | seed); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
const int = (a, b) => a + Math.floor(rnd() * (b - a + 1)), pick = a => a[int(0, a.length - 1)], maybe = p => rnd() < p, text = JSON.stringify, NAMES = ["front", "side", "three-quarter", "top"], out = {};

const lists = [[]]; for (const l of lists) if (l.length < 4) for (const n of NAMES) if (!l.includes(n)) lists.push([...l, n]);
out.depth = [...lists.slice(1), ["front", "front"], ["top", "top"], ["side", "side", "side"]].map(views => ({ views, text: text(W.depthViews(views)) }));

const rec = o => ({ ...o, x: o.pos?.[0], y: o.pos?.[1], z: o.pos?.[2], footprint: o.size && { width: o.size[0], depth: o.size[2] }, height: o.size?.[1] }), jobs = [];
for (const file of fs.readdirSync("demo/moves").filter(f => f.endsWith(".json")).sort()) { const d = JSON.parse(fs.readFileSync(path.join("demo/moves", file))); jobs.push([file.slice(0, -5), "x-bot-tpose", d.spec, motionScene(d.scene.map(rec))]); }
for (const rig of ["x-bot-tpose", "y-bot-tpose"]) for (const c of specs(skeletonFor(rig), rig)) if (["catch", "throw", "good cup", "good flip", "good walk", "good person", "good door", "good kit", "good drive", "stool", "arrive"].includes(c.name)) jobs.push([`${c.name} ${rig[0]}`, rig, c.sent, c.scene]);
out.takes = [];
for (const [name, rig, spec, scene] of jobs) {
	let r; try { r = compileSpec(structuredClone(spec), { sk: skeletonFor(rig), scene }, {}); } catch (e) { console.log(`${name}: ${e.message.slice(0, 200)}`); continue; }
	const o = r.out, sk = o.ctx.sk, f0 = o.f0 ?? 0, last = f0 + o.frames.length - 1, things = Object.entries(scene.objects), props = Object.entries(o.frames[0].diag?.props ?? {});
	const refs = [...things.flatMap(([id]) => ["", "", ".center", ".top", ".base", ".rim"].map(p => `object:${id}${p}`)), ...new Set(things.flatMap(([, b]) => b.ancestors ?? []).map(id => `object:${id}`)), ...props.flatMap(([id, p]) => Object.keys(p).map(k => `prop:${id}.${k}`)),
		...Object.keys(o.spec?.anchors ?? r.spec.anchors ?? {}).map(a => `anchor:${a}`), ...Object.keys(scene.people ?? {}).flatMap(p => [`person:${p}.Head`, `person:${p}.LeftHand`]), "landmark:mouth"], strange = ["joint:Nope", "object:none", "object:none.top", "banana", "prop:none.tip", "anchor:none", "person:none.Head", "bone:lefthand"];
	const ref = () => (maybe(0.06) ? pick(strange) : maybe(0.45) && refs.length ? pick(refs) : `joint:${pick(sk.names)}`), take = { name, rig, spec: text(spec), scene: text(scene), refs: refs.length, asks: [] };
	for (let k = 0; k < 40; k++) {
		const views = Array.from({ length: int(1, 4) }, () => pick(NAMES)), even = maybe(0.4), n = int(1, 6), frames = Array.from({ length: n }, (_, i) => (even ? f0 + Math.round(((last - f0) * i) / Math.max(1, n - 1)) : int(f0, last) + (maybe(0.04) ? 1000 : 0)));
		const focus = Array.from({ length: maybe(0.2) ? 0 : int(1, 3) }, ref), aspect = pick([1, 1, 16 / 9, 9 / 16, 0.4]), lo = int(f0, last), hi = maybe(0.1) ? last + 9 : int(lo, last), trails = Array.from({ length: maybe(0.6) ? 0 : int(1, 2) }, ref);
		const paths = trails.map(t => ({ ref: t, points: W.trailPoints(o, t, [lo, hi]) })), cams = W.viewCameras(o, { views, frames, focus, trails: paths, aspect }), points = Array.from({ length: 4 }, () => [rnd() * 4 - 2, rnd() * 2, rnd() * 4 - 2]);
		take.asks.push({ views, frames, focus, trails, span: [lo, hi], aspect, paths: paths.map(p => p.points), cams, points, own: W.focusPoints(o, frames[0], focus), at: cams.slice(0, 2).map(c => frames.map(f => { const a = W.cameraAt(c, f); return { eye: a.eye, target: a.target, spots: points.map(p => W.projectPoint(a, p, 320, 180)) }; })) });
	}
	out.takes.push(take);
}
fs.writeFileSync(process.argv[3], text(out)); const asks = out.takes.flatMap(t => t.asks), cams = asks.flatMap(a => a.cams);
console.log(`[ref] views: ${out.depth.length} lists of views, ${out.takes.length} takes (${out.takes.map(t => `${t.name} ${t.refs}`).join(", ")}), ${asks.length} sheets, ${cams.length} cameras, ${cams.filter(c => c.ride).length} that ride, ${cams.filter(c => c.fovDeg === 35).length} on the widest lens, ${cams.filter(c => c.fovDeg === 12).length} on the longest, ${asks.filter(a => !a.cams.length).length} sheets without one`);
