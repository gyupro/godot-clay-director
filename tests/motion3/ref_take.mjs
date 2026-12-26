// CozyClay's takes: baked from whole specs, cut, sped up and trimmed, with keys merged in.   node ref_take.mjs <src> <out.json>
// License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url"; import { CASES } from "./cases.mjs"; import { touch } from "./noise.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href);
const { compileMotion } = await load("compiler/compile.js"), { skeletonFor } = await load("rigs/index.js"), { bakeTake, takeHips } = await load("take.js"), E = await load("take-edit.js"), B = await load("take-baked.js");
const plain = t => JSON.parse(JSON.stringify(t, (k, v) => (ArrayBuffer.isView(v) ? Array.from(v) : v))), out = { takes: [], edits: [], patches: [], renders: [] };
let seed = 77; const rnd = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 2 ** 32; }, i = (a, b) => Math.floor(a + (b - a + 1) * rnd());
for (const [n, name] of ["carry", "ball", "falls", "follow", "kit", "rider", "door", "support"].entries()) {
	const rig = n % 2 ? "x-bot-tpose" : "y-bot-tpose", sk = skeletonFor(rig), { scene = { objects: {} }, ...spec } = JSON.parse(JSON.stringify(CASES[name](sk)));
	Object.assign(spec, { schema: "cozyclay.motion-spec.v1", fps: 24, label: name, keys: spec.keys.sort((a, b) => a.f - b.f) });
	if (name === "ball") { spec.objects.ball.visible = "ball_vis"; spec.keys[0].set.ball_vis = 1; spec.keys.push({ f: spec.frames - 6, set: { ball_vis: 0 }, step: ["ball_vis"] }); }
	if (name === "kit") { spec.objects.ghost = { visible: "ghost_vis", level: "ghost_lvl" }; Object.assign(spec.keys[0].set, { ghost_vis: 0, ghost_lvl: 0.2 }); spec.keys.push({ f: 12, set: { ghost_vis: 1, ghost_lvl: 9 }, step: ["ghost_vis"] }); }
	const placement = n % 3 === 1 ? { position: [1.5, 0.2, -2], yaw: 70 } : { position: [0, 0, 0], yaw: 0 }, take = bakeTake(sk, compileMotion(spec, { sk, scene }, { fixes: false }), placement, { label: name });
	// a finger that touches just so lands a whole step of its search aside when the skin moves by half a micron: how far each bone goes then
	const slack = {}; for (const m of [5e-7, -5e-7]) { touch(m); const other = bakeTake(sk, compileMotion(spec, { sk, scene }, { fixes: false }), placement, { label: name }), B_ = take.bones.length; touch(0);
		for (let k = 0; k < take.rot.length; k += 4) { const d = s => Math.max(...[0, 1, 2, 3].map(c => Math.abs(take.rot[k + c] - s * other.rot[k + c]))), x = Math.min(d(1), d(-1)), bone = take.bones[k / 4 % B_]; if (x > 1e-4) slack[bone] = Math.max(slack[bone] ?? 0, x); } }
	out.takes.push({ name, rig, spec, scene, placement, slack, take: plain(take), hips: [-3, 4.4, 1e4].map(f => takeHips(take, f)) });
	// edits of the same take: random cuts, speeds, removals and trims, and the take as each plays it
	let edit = E.createTakeEdit(take.frameCount);
	for (let k = 0; k < 7; k++) {
		const D = E.takeEditDuration(edit), op = k ? i(0, 4) : 0, before = edit, id = edit[i(0, edit.length - 1)].id, a = i(-2, D + 1), b = i(a - 1, D + 1), v = i(-1, 45) / 10; let error = null;
		try { edit = op < 2 ? E.splitTakeEdit(edit, a + 0.4) : op === 2 ? E.setSegmentSpeed(edit, id, v) : op === 3 ? E.removeSegment(edit, id) : E.trimTakeEdit(edit, a, b); } catch (e) { error = e.message; }
		const keys = [9, 3, 3.6, 17].map((f, q) => ({ frame: f, q })), at = [0, D / 3, D - 1, D + 9, -4];
		out.edits.push({ op, before, id, a, b, v, after: edit, error, duration: E.takeEditDuration(edit), layout: E.takeEditLayout(edit), toSource: at.map(f => E.timelineToSource(edit, f)), at, toTimeline: at.map(f => E.sourceToTimeline(edit, f)), keys, remapped: E.remapFrameKeys(keys, before, edit), fit: E.segmentSpeedForFrames(edit[0], b), identity: E.isIdentityEdit(edit, take.frameCount) });
	}
	if (n < 5) { const small = { ...take, edit }; out.renders.push({ i: n, edit, take: plain(E.renderTakeEdit(small)) }); }
	const D = E.takeEditDuration(edit), start = i(0, D - 1), end = i(start, D - 1), bones = ["Hips", "LeftArm", "Nobody"], N = end - start + 1, turns = Array.from({ length: N * 3 }, () => { const q = [rnd() - 0.5, rnd() - 0.5, rnd() - 0.5, rnd() - 0.5], l = Math.hypot(...q); return q.map(x => x / l); }).flat(), hips = n % 2 ? Array.from({ length: N * 3 }, rnd) : null;
	const patch = B.sourcePatch({ bones, start, end, rot: turns, hips }, n % 4 === 3 ? null : edit, take.frameCount);
	out.patches.push({ i: n, bones, start, end, rot: turns, hips, edit: n % 4 === 3 ? null : edit, patch, take: plain(B.applyBaked({ ...take, baked: [patch] })), frames: patch.frames });
}
out.bad = [null, "x", [], [{}], [{ id: "a", sourceStart: 4, sourceEnd: 2, speed: 1 }], [{ id: "a", sourceStart: 0, sourceEnd: 90, speed: 1 }], [{ id: "a", sourceStart: 0, sourceEnd: 9, speed: 9 }], [{ id: "a", sourceStart: 0, sourceEnd: 9.5, speed: 1 }], [{ id: "a", sourceStart: 0, sourceEnd: 9, speed: 0.5 }]].map(v => ({ v, edit: E.normalizeTakeEdit(v, 30), baked: B.normalizeBaked(v) }));
fs.writeFileSync(process.argv[3], JSON.stringify(out)); console.log(`[ref] take: ${out.takes.length} takes, ${out.edits.length} edits (${out.edits.filter(e => e.error).length} refused), ${out.renders.length} played edited, ${out.patches.length} patches`);
