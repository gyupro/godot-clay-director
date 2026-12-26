// ref_travel.mjs <CozyClay src> <out.json>: people who play their takes, seen by one camera that stands for the whole shot or by one on rails that goes along with them,
// through CozyClay 3.3.10's own frame_shot.   License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url";
import "../motion3/mended.mjs"; import { counted } from "./make.mjs"; import { scenes, many, plain } from "./studio.mjs";
const [src, out] = process.argv.slice(2), at = f => import(pathToFileURL(path.resolve(src, f)).href);
const { R, n, film, SIZE, LEVEL, VIEW, framing, boxOf, cameraAt, studio, view } = await scenes(src, path.dirname(out), 20261228);
const [ids, objects, doc, takes, pipeline, scene3, posted] = await Promise.all(["stable-items.js", "scene-objects.js", "shot-authoring.js", "motion3/take.js", "motion3/pipeline.js", "motion3/scene.js", "motion3/rigs/posted.js"].map(at));
const all = {}, J = JSON.stringify;

const walk = to => ({ frames: "auto", use: [{ skill: "standIdle", f0: 0, args: { at: [0, 0], heading: 0 } }, ...to.map((p, i) => ({ skill: "walkTo", f0: 8 + i * 110, args: { to: p } }))] });
const SPECS = { stand: { frames: 60, use: [{ skill: "standIdle", f0: 0, args: { at: [-0.2, 0.4] } }] }, corner: walk([[1.4, 2.6]]), far: walk([[0.5, 7]]), there: walk([[2.4, 2.6], [-1, 4]]) };
all.specs = Object.fromEntries(Object.entries(SPECS).map(([k, v]) => [k, { schema: "cozyclay.motion-spec.v1", fps: 24, ...v }]));
const wall = (list, x, z, rot, w, h, d) => list.push(plain({ ...objects.createSceneObject("cube", list, { x, z, rot }), id: `cube-${list.length}`, y: 0, scaleX: w, scaleY: h, scaleZ: d }));
const compiled = (name, size, list) => pipeline.compileSpec(structuredClone(all.specs[name]), { sk: posted.skeletonAt("x-bot-tpose", size), scene: scene3.motionScene(list) }, { lenient: true }).out;
const marks = shots => shots.flatMap(x => (x.camera?.dollyTiming?.envelopes ?? []).flat()), beside = (a, b) => { const p = marks(a), q = marks(b); return p.length === q.length ? p.reduce((m, v, i) => Math.max(m, Math.abs(v - q[i])), 0) : 1; };
all.travels = many(22, i => {
	const list = [], size = i % 5 === 4 ? 0.7 : 1, name = Object.keys(SPECS)[i % 4]; if (i > 7) for (let k = R.int(1, 3); k > 0; k -= 1) wall(list, n(-4, 4), n(-2, 9), n(-90, 90), n(0.4, 4), n(0.8, 3), 0.1);
	const cast = [[name, size], ...(i % 6 === 5 ? [[R.pick(["stand", "corner"]), 1]] : [])], characters = cast.map(([, k], j) => ({ id: `char-${"ab"[j]}`, name: `Person ${j}`, model: "x-bot-tpose", x: j ? 1.2 : i % 3 ? n(-2, 2) : 0, z: j ? 0.5 : i % 3 ? n(-2, 2) : 0, ...(i % 7 === 6 ? { y: 0.4 } : {}), rot: i % 3 ? n(-180, 180) : 0, scale: i % 9 === 8 ? 1.2 : k }));
	// where the take was made: at the character's place, or somewhere else the character has been moved away from since
	const placements = characters.map(c => (i % 4 === 3 ? { position: [0.5, 0, -1], yaw: 30 } : i % 3 ? { position: [0, 0, 0], yaw: 0 } : { position: [c.x, c.y ?? 0, c.z], yaw: c.rot }));
	const outs = cast.map(([nm, k]) => compiled(nm, k, list)), motions = Object.fromEntries(outs.map((o, j) => { const size = cast[j][1], take = posted.unitTake(takes.bakeTake(posted.skeletonAt("x-bot-tpose", size), o, placements[j], { spec: all.specs[cast[j][0]] }), "x-bot-tpose", size); return [characters[j].id, { clip: take, take }]; }));
	const length = Math.max(...outs.map(o => o.frames.length)), frameCount = length + R.pick([0, 0, 20]), half = Math.floor(frameCount * 0.6), camera = cameraAt();
	const shots = doc.createShotAuthoringDocument({ frameCount, shots: [[{ id: "s0", name: "All", startFrame: 0, endFrame: frameCount - 1 }], [{ id: "s0", name: "One", startFrame: 0, endFrame: half }, { id: "s1", name: "Two", startFrame: half + 1, endFrame: frameCount - 1, cameraKeys: [{ id: "k", frame: half + 3, framing: framing() }, { id: "k2", frame: frameCount - 2, framing: framing() }] }], []][i % 5 === 3 ? 2 : i % 2] }).shots;
	const s = plain({ characters, objects: list, boxes: Object.fromEntries(characters.map(c => [c.id, boxOf(c)])), shots, frameCount, frame: R.int(0, frameCount - 1), filmback: film(), camera, view: view(), fovDeg: 40, manual: false, activeId: "char-a" });
	s.shots = plain(studio(s, motions).domain.read()); const asks = many(8, k => ({ subjectIds: characters.map(c => c.id).slice(0, k % 3 === 2 ? 1 : 2), framing: { intent: { size: R.pick(SIZE.slice(2)), level: R.pick(LEVEL.slice(0, 5)), view: R.pick(VIEW), side: R.pick(["left", "right"]), ...(R.chance(0.4) ? { focalMm: R.pick([24, 35, 50]) } : {}) } }, ...(k === 0 ? {} : { over: k % 2 ? "travel" : "shot" }), ...(R.chance(0.4) && shots.length ? { shotId: R.pick(shots).id } : {}) }));
	asks.push({ subjectIds: ["char-a"], over: "travel", candidates: many(3, () => ({ intent: { size: R.pick(SIZE.slice(3)), level: "eye", view: R.pick(VIEW), side: "left" } })), install: "clear" }, { subjectIds: ["char-a"], over: "travel", framing: { exact: camera } }, { subjectIds: ["char-a"], over: "shot", framing: asks[0].framing, keyAtFrame: 4 });
	const wants = asks.map(args => counted(ids.createStableItemId, () => studio(s, motions).run("shot.frame", args)));
	// the walks turn on the last digits of their numbers (a millionth of a metre elsewhere they take other steps), so the takes themselves go along; how much the speed marks of a rail
	// turn on them is measured: everybody a few millionths of a metre beside
	const own = characters.map(c => { const t = motions[c.id].take, text = a => Buffer.from(a.buffer, a.byteOffset, a.byteLength).toString("base64"); return { frameCount: t.frameCount, bones: t.bones, rot: text(t.rot), hips: text(t.hips) }; });
	const wobble = asks.map((args, k) => (args.over !== "travel" || !JSON.parse(wants[k]).got.checks ? 0 : Math.max(...[3e-6, -3e-6, 8e-6].map(d => beside(JSON.parse(wants[k]).after.shots, JSON.parse(counted(ids.createStableItemId, () => studio({ ...s, characters: characters.map(c => ({ ...c, x: c.x + d, z: c.z - d })) }, motions).run("shot.frame", args))).after.shots)))));
	return { s, cast, placements, joints: outs.map(o => o.frames.filter((_, f) => f % 15 === 0).map(fr => fr.s.P.flat())), own, asks, wants, wobble };
});
fs.writeFileSync(out, J(all)); const got = all.travels.flatMap(t => t.wants.map(w => JSON.parse(w).got));
console.log(`[ref] travel: ${all.travels.length} scenes, ${got.length} framings, ${got.filter(g => g.checks?.travel).length} on rails, ${got.filter(g => g.checks?.held).length} held, ${got.filter(g => g.error).length} refused; speed marks move by up to ${Math.max(...all.travels.flatMap(t => t.wobble)).toExponential(1)}`);
