// Whole-pose actions as CozyClay's Auto Pose does them (poser/ui/pose-ops.js; no AI model is needed for these): flip, copy and paste between two bodies with
// every option, back to T-pose, each with and without the bones that no key stores held.   node ref_pose_ops.mjs <src> <out.json>      License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "poser", f)).href);
const M = await load("mat3.js"), { makeSkeleton } = await load("skeleton.js"), { characterFromRigJson, mixamoJointToBone } = await load("ybot.js"), { prepareCharacter } = await load("rig.js"), { readPose, quatOf } = await load("retarget.js"), O = await load("ui/pose-ops.js");
let seed = 77; const rnd = () => { seed = (seed * 48271) % 2147483647; return seed / 2147483647; }, u = (a, b) => a + (b - a) * rnd(), pick = a => a[Math.floor(rnd() * a.length)];
const axis = () => { let v, l; do { v = [u(-1, 1), u(-1, 1), u(-1, 1)]; l = Math.hypot(...v); } while (l < 0.2); return v.map(x => x / l); }, sk = makeSkeleton(), out = { rests: [], cases: [] };
const BENDS = { Hips: 70, Spine: 15, Spine1: 15, Spine2: 15, Neck: 20, Head: 25, Shoulder: 10, Arm: 80, ForeArm: 70, Hand: 40, UpLeg: 55, Leg: 60, Foot: 25, ToeBase: 10 };
const bodies = ["x-bot-tpose", "y-bot-tpose"].map(model => { const character = characterFromRigJson(JSON.parse(fs.readFileSync(path.join(src, "motion3/rigs", `${model}.json`)))), facts = prepareCharacter(sk, character, mixamoJointToBone(character.bones.map(b => b.name))); return { model, facts, names: facts.bones.map(b => b.name.split(":").pop()) }; });
/** A pose of some violence, every bone turned from its rest by up to its share, the hips moved: local turns (flat rows) and places (cm). */
function pose(b, much) {
	const { bones } = b.facts, L = [], t = [];
	bones.forEach((bone, i) => { const p = bones[bone.parent], rest = p ? M.mulTA(new Float64Array(9), 0, p.rest, 0, bone.rest, 0) : Float64Array.from(bone.rest), k = b.names[i].replace(/^(Left|Right)/, ""), a = axis(), deg = (/Hand./.test(b.names[i]) ? 40 : BENDS[k] ?? 0) * much;
		L.push(M.mul(new Float64Array(9), 0, M.axisAngle(new Float64Array(9), 0, ...a, u(-deg, deg) * Math.PI / 180), 0, rest, 0)); t.push(p ? M.mulTVec([0, 0, 0], 0, p.rest, 0, M.sub(bone.head, p.head), 0) : bone.head.map((v, k) => v + u(-30, 20) * much * (k === 1 ? 1 : 2))); });
	return { L, t };
}
/** What readPose asks for: each bone in the armature. */
function posed(b, s) { const R = [], t = [], { bones } = b.facts; const at = i => { if (R[i]) return; const p = bones[i].parent; if (p < 0) { R[i] = s.L[i]; t[i] = s.t[i]; return; } at(p); R[i] = M.mul(new Float64Array(9), 0, R[p], 0, s.L[i], 0); t[i] = M.mulVec([0, 0, 0], 0, R[p], 0, s.t[i], 0).map((v, k) => v + t[p][k]); }; bones.forEach((_, i) => at(i)); const by = new Map(bones.map((x, i) => [x.name, i])); return n => ({ R: R[by.get(n)], t: t[by.get(n)] }); }
const read = (b, s) => readPose(sk, b.facts, posed(b, s)), local = (b, s) => new Map(O.HELD_JOINTS.map(([j]) => [j, s.L[b.facts.boneOf[j]]])), flat = s => ({ q: s.L.flatMap(quatOf), p: s.t.flat() });
const said = (b, bones) => bones.map(x => ({ n: x.name.split(":").pop(), q: [...x.quaternion], p: [...x.position] }));
for (const b of bodies) for (const skipHeld of [false, true]) out.rests.push({ model: b.model, skipHeld, bones: said(b, O.restBones(b.facts, { skipHeld })) });
for (let i = 0; i < 160; i++) {
	const a = pick(bodies), b = pick(bodies), from = pose(a, i % 9 === 8 ? 0 : u(0.2, 1)), now = pose(b, i % 11 === 10 ? 0 : u(0.2, 1)), opts = { reversed: rnd() < 0.5, stayInPlace: rnd() < 0.6, faceAsNow: rnd() < 0.4 }, hold = rnd() < 0.5;
	const clip = O.copyPose(a.facts, read(a, from), a.model), pasted = O.pastePose(sk, b.facts, clip, read(b, now), { ...opts, source: b.model }), flipped = O.flipPose(sk, b.facts, read(b, now)), keep = hold ? local(b, now) : null;
	out.cases.push({ from: a.model, to: b.model, a: flat(from), b: flat(now), opts, hold, pasted: said(b, O.bonesForPose(b.facts, pasted, keep)), flipped: said(b, O.bonesForPose(b.facts, flipped, keep)) });
}
out.names = Object.fromEntries(bodies.map(b => [b.model, b.names])); fs.writeFileSync(process.argv[3], JSON.stringify(out));
console.log(`[ref] pose_ops: ${out.cases.length} poses flipped and pasted (${out.cases.filter(c => c.from !== c.to).length} onto the other body, ${out.cases.filter(c => c.hold).length} with bones held), ${out.cases[0].flipped.length} bones each; rests corrected by up to ${Math.max(...bodies.flatMap(b => [...b.facts.correctionDeg])).toFixed(1)} degrees`);
