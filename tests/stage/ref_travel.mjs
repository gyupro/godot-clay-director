// CozyClay's ways and what travels: 60 ways at 40 frames, dots and speed curves changed by hand, trees of things carried by them and by a take's tracks, copies,
// things on a bone, and effects that come out of things that move.   node ref_travel.mjs <src> <out.json>      License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { createRequire } from "node:module"; import { pathToFileURL } from "node:url"; import { rand } from "./rand.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, f)).href);
const THREE = await import(pathToFileURL(createRequire(path.join(src, "scene-objects.js")).resolve("three").replace("three.cjs", "three.module.js")).href);
const P = await load("object-path.js"), V = await load("speed-envelope.js"), T = await load("object-travel.js"), O = await load("route-owner.js"), S = await load("scene-objects.js"), C = await load("object-copies.js"), A = await load("stage-attach-frames.js"), H = await load("effects/attach-history.js"), E = await load("effects/simulate.js"), { normalizeEffect } = await load("effects/effect-record.js"), { simplifyStroke } = await load("camera-follow.js");
const R = rand(7331), out = { calls: {}, attach: [], effects: [] }, copy = v => JSON.parse(JSON.stringify(v ?? null)), call = (group, args, want) => { (out.calls[group] ??= []).push([copy(args), copy(want)]); return want; };

// --- ways ---------------------------------------------------------------------------------------------------------------
const env = () => Array.from({ length: R.pick([2, 5, 24]) }, () => R.round(0, 3)), timing = () => { const cuts = R.pick([[], [{ t: 0.4, d: 0.7 }], [{ t: 0.2, d: 0.1 }, { t: 0.6, d: 0.65 }]]); return { cuts, envelopes: Array.from({ length: cuts.length + 1 }, env) }; };
const way = () => ({ points: Array.from({ length: R.pick([2, 2, 3, 4, 6, 12]) }, (_, i) => ({ x: R.round(-6, 6), ...(R.chance(0.6) ? { y: R.round(0, 2) } : {}), z: i + R.round(-1, 1) })), ...R.some({ speed: () => R.pick([0, 0.4, 1.5, 6]), loop: () => R.chance(0.5), extend: () => R.chance(0.5), faceTravel: () => R.chance(0.5), timing, marks: () => Array.from({ length: R.int(1, 8) }, () => ({ t: R.round(0, 1), bank: R.pick([0, R.round(-90, 90)]), pitch: R.pick([0, R.round(-40, 40)]) })) }, 0.5) });
const ways = [];
for (let i = 0; i < 60; i += 1) {
	const w = i === 0 ? { points: [{ x: 1, z: 1 }] } : i === 1 ? { points: [{ x: 0, y: 0, z: 0 }, { x: 0, y: 3, z: 0 }] } : way(), take = { frameCount: R.pick([1, 48, 121]), fps: R.pick([24, 30]) }, p = call("way", [w], P.createObjectPath(w)); ways.push(w);
	const frames = Array.from({ length: 40 }, (_, k) => (k < 30 ? Math.round(k * take.frameCount / 29) : R.num(-5, take.frameCount + 40)));
	call("sample", [w, frames, take], frames.map(f => { const at = P.objectTransformAt({ path: w }, f, take); return at && [at.x, at.y, at.z, at.rot, at.bank, at.pitch, P.pathProgressAt(w, f, take)]; }));
	if (!p) continue;
	call("moved", [w, 0.5, 1, -200], P.translateObjectPath(w, { x: 0.5, y: 1, z: -200 })); call("marks", [w], P.pathMarkFractions(w)); for (const t of [0.1, 0.5, 0.97, R.next()]) { call("insert_mark", [w, t], P.insertPathMark(w, t)); call("lean", [w, t], P.pathLeanAt(w, t)); call("point_at", [w, t], P.pathPointAtFraction(w, t)); }
	call("point_between", [w.points, R.int(-1, w.points.length), R.next()], undefined); const last = out.calls.point_between.at(-1); last[1] = copy(P.pathCurvePointBetween(...last[0]));
	const x = R.num(-4, 4), y = R.num(-4, 4), view = q => (q.y > 1.8 ? null : { x: q.x + 0.3 * q.y, y: q.z }), near = P.nearestPathFraction(w, view, x, y); call("nearest", [w, x, y], near);
	const t = V.createTiming(w.timing) ?? V.flatTiming(), u = R.next(); call("timing", [t, u, R.next(), R.num(0, 3)], null); const c = out.calls.timing.at(-1); c[1] = copy({ progress: V.timingProgress(t, u), cut: V.insertCut(t, u), removed: V.removeCut(t, 0), dragged: V.envelopeDrag(t.envelopes[0], c[0][2], c[0][3]) });
}

// lines drawn by hand: smooth, shaky, all corners (more than a way holds), too short
for (let i = 0; i < 40; i += 1) {
	const n = i < 2 ? i : R.pick([2, 3, 30, 200, 400]), shaky = R.pick([0, 0.05, 3]); let x = 0, z = 0, turn = 0;
	const stroke = Array.from({ length: n }, () => { turn += R.num(-0.4, 0.4); x += 0.1 * Math.cos(turn) + R.num(-shaky, shaky); z += 0.1 * Math.sin(turn) + R.num(-shaky, shaky); return { x, z }; }), most = R.pick([64, 64, 5]), epsilon = R.pick([0.12, 1e-6]);
	call("from_stroke", [stroke, most, epsilon], P.strokeToPathPoints(stroke, simplifyStroke, { maxPoints: most, epsilon }));
}

// --- trees that travel --------------------------------------------------------------------------------------------------
const base = (id, renderer, more) => S.normalizeSceneObject({ id, name: id, renderer, ...more }), pose = () => ({ x: R.round(-5, 5), y: R.pick([0, R.round(0, 2)]), z: R.round(-5, 5), rot: R.round(-180, 180), ...R.some({ rotX: () => R.round(-90, 90), rotZ: () => R.round(-90, 90), scaleX: () => R.round(0.2, 3), scaleY: () => R.round(0.2, 3), scaleZ: () => R.round(0.2, 3) }, 0.4) });
function tree() {
	const n = R.int(3, 9), list = [];
	for (let i = 0; i < n; i += 1) list.push(base("o" + i, R.pick(["cube", "empty", "empty", "sphere", "effect", "light"]), { ...pose(), ...(R.chance(0.35) ? { path: way() } : {}), ...(i && R.chance(0.7) ? { parent: "o" + R.int(0, i - 1) } : {}), ...(R.chance(0.1) ? { attach: { characterId: "a", bone: "head" } } : {}), ...(R.chance(0.1) ? { showOnlyInTake: true } : {}), hidden: R.chance(0.1) }));
	return R.chance(0.3) ? list.reverse() : list;
}
/** Tracks as takes have them, each as long as the take it is from (motion3/object-tracks.js): a hinge or a carry (pos, quat), what is in hand or let go of, shown or not, how strong. */
function tracks(list, F) {
	const objects = {};
	for (const o of list) if (R.chance(0.3)) { const t = objects[o.id] = { frameCount: F }; if (R.chance(0.7)) { t.pos = Array.from({ length: F * 3 }, () => Math.fround(R.num(-3, 3))); t.quat = Array.from({ length: F }, () => new THREE.Quaternion(R.num(-1, 1), R.num(-1, 1), R.num(-1, 1), R.num(-1, 1)).normalize().toArray().map(Math.fround)).flat(); if (R.chance(0.5)) t.hold = Array.from({ length: F }, () => R.int(0, 1)); if (R.chance(0.3)) t.world = Array.from({ length: F }, () => R.int(0, 1)); } if (R.chance(0.5)) t.vis = Array.from({ length: F }, () => R.int(0, 1)); if (R.chance(0.4)) t.lvl = Array.from({ length: F }, () => R.pick([0, 0.5, 1, 6])); }
	return objects;
}
const forNode = (objects) => new Map(Object.entries(objects));
for (let i = 0; i < 70; i += 1) {
	const list = tree(), F = 12, moved = i % 2 ? tracks(list, R.pick([F, 7])) : {}, take = { frameCount: F, fps: 24 }, theirs = { ...take, ...(i % 2 ? { objectTracks: forNode(moved) } : {}) }, frames = [0, 5, 11, 3.4], ours = { ...take, objects: moved };
	call("scene_at", [list, frames, ours], frames.map(f => T.sceneObjectsAt(list, f, theirs)));
	call("matrices", [list, frames, ours], frames.map(f => list.map(o => T.sceneObjectTravelMatrixAt(list, o.id, f, theirs)?.toArray() ?? [])));
	call("shown", [list, frames, ours], frames.map(f => list.map(o => [T.trackShown(o.id, f, theirs, list), T.trackLevel(o.id, f, theirs)])));
	call("owners", [list], list.map(o => O.routeOwnerFor(list, o.id)?.id ?? null)); const on = R.pick(list).id; call("carried_point", [list, on, { x: 1, y: 2, z: 3 }, 5, ours], T.carriedPointAt(list, on, { x: 1, y: 2, z: 3 }, 5, theirs));
}

// --- copies --------------------------------------------------------------------------------------------------------------
for (let i = 0; i < 90; i += 1) {
	const list = tree().map(o => ({ ...o, id: R.chance(0.5) ? o.id : o.id, name: R.pick([o.name, "Box 3", ""]) })), id = R.chance(0.04) ? "ghost" : R.pick(list).id, group = S.descendantsOf(list, id).length > 0;
	const one = () => ({ x: R.round(-9, 9), z: R.round(-9, 9), ...R.some({ y: () => R.round(0, 2), rot: () => R.round(-360, 360), color: () => R.pick(["#f00", "#123456"]), scale: () => (group ? R.round(0.2, 3) : R.pick([2, [1, 2, 0.5], R.round(0.2, 5)])) }, 0.5) }), copies = i % 11 === 10 ? R.pick([[], null, Array.from({ length: 65 }, one)]) : Array.from({ length: R.int(1, i % 7 ? 6 : 40) }, one);
	if (R.chance(0.35) && Array.isArray(copies) && copies.length) Object.assign(R.pick(copies), R.pick([{ x: 999 }, { z: "1" }, { y: -1 }, { rot: 400 }, { color: "red" }, { scale: 0 }, { scale: [1, 2] }, { scale: [1, 99, 1] }, { scale: 50 }, { scale: "2" }, { x: null }]));
	let r; try { r = C.placeObjectCopies(list, id, copies); r = { ...r, objects: r.objects.slice(list.length) }; } catch (e) { if (!e.code) throw e; r = { error: { code: e.code, message: e.message, path: e.path } }; } call("copies", [list, id, copies], r);
}

// --- on a bone, and effects from what moves ---------------------------------------------------------------------------------
{
	const { compileSpec } = await load("motion3/pipeline.js"), { motionScene } = await load("motion3/scene.js"), { sizedRig, registerRig, skeletonFor } = await load("motion3/rigs/index.js"), { bakeTake } = await load("motion3/take.js"), { applyTakeFrame } = await load("motion3/playback.js");
	const spec = use => ({ schema: "cozyclay.motion-spec.v1", fps: 24, frames: "auto", label: "attach", use }), rigJson = f => JSON.parse(fs.readFileSync(path.join(src, "motion3/rigs", f), "utf8"));
	const jobs = [["x-bot-tpose", spec([{ skill: "standIdle", f0: 0, args: { at: [0, 0], heading: 0 } }, { skill: "walkTo", f0: 8, args: { to: [0.4, 2.2] } }]), { position: [1, 0, -0.5], yaw: 35 }], ["y-bot-tpose", spec([{ skill: "standIdle", f0: 0, args: { at: [0, 0], heading: 90 } }, { skill: "walkTo", f0: 4, args: { to: [-1.6, 0.5] } }]), { position: [0, 0.3, 0], yaw: -120, scale: 1.25 }]];
	for (const [model, sp, place] of jobs) {
		const sk = skeletonFor(model), r = compileSpec(structuredClone(sp), { sk, scene: motionScene([]) }, {}), take = bakeTake(sk, r.out, place, { label: "attach" }), json = rigJson(model + ".json");
		// the character as the stage has it: a group at its place, the model a hundredth as big, centimetre bones
		const group = new THREE.Group(), rig = new THREE.Group(); group.position.fromArray(place.position); group.rotation.y = place.yaw * Math.PI / 180; group.scale.setScalar(place.scale ?? 1); rig.scale.setScalar(0.01); group.add(rig);
		const bones = json.bones.map(b => { const n = new THREE.Bone(); n.name = "mixamorig" + b.name; return n; });
		json.bones.forEach((b, i) => { const up = b.parent < 0 ? null : json.bones[b.parent], q = new THREE.Quaternion().fromArray(up?.worldQuat ?? [0, 0, 0, 1]).invert(), p = new THREE.Vector3().fromArray(b.worldPos).sub(new THREE.Vector3().fromArray(up?.worldPos ?? [0, 0, 0])).applyQuaternion(q); bones[i].position.copy(p); bones[i].quaternion.copy(q.clone().multiply(new THREE.Quaternion().fromArray(b.worldQuat))); (up ? bones[b.parent] : rig).add(bones[i]); });
		const frames = [30, 2, 47, 11, 0, 38, 7, 21, take.frameCount + 9], now = 19, list = [...S.SCENE_ATTACH_BONES, null], rows = [], own = base("cup", "cube", { x: 0.02, y: 0.1, z: 0, rot: 40, rotX: 20, attach: { characterId: "a", bone: "leftHand" } }); own.y = -0.05;
		for (const bone of list) { applyTakeFrame(rig, take, now); const row = { bone, live: A.attachFrameMatrix(rig, bone).toArray(), at: bone === null ? null : frames.map(f => H.attachFrameAt({ rig, take, model, bone, frame: f, now }).toArray()) }; if (bone === null) row.root = frames.map(f => { applyTakeFrame(rig, take, f); return A.attachFrameMatrix(rig, null).toArray(); }); rows.push(row); }
		applyTakeFrame(rig, take, now); const world = new THREE.Matrix4().compose(new THREE.Vector3(0.3, 1.2, 0.4), new THREE.Quaternion(0.1, 0.4, -0.2, 0.8).normalize(), new THREE.Vector3(1, 0.5, 2)), turnOver = ["leftHand", "head", null].map(bone => [bone, A.attachPlacementPatch(world, { characterId: "a", bone }, (id, b, m) => A.attachFrameMatrix(rig, b, m))]), off = A.attachPlacementPatch(world, null, null);
		out.attach.push({ take: { ...copy({ fps: take.fps, frameCount: take.frameCount, rig: model, bones: take.bones, placement: place }), objects: {}, rot: Array.from(take.rot), hips: Array.from(take.hips) }, frames, now, rows, world: world.toArray(), turnOver, off });
		// smoke from a hand, sparks from the feet, a blade's trail, a puff off the whole body, a fire on a cart that drives and a flame a take puts out
		const F = 60, fx = (id, effect, more) => ({ ...base(id, "effect", more), effect: normalizeEffect(effect) }), hang = (bone, more) => ({ attach: { characterId: "a", bone }, ...more }), records = [fx("smoke", { preset: "smoke", rate: 90 }, hang("leftHand", { x: 0.05, y: 0.1, rotZ: 30 })), fx("sparks", { preset: "sparks" }, hang("rightFoot")), fx("trail", { preset: "trail", width: 0.6, life: 0.6 }, hang("rightHand", { y: 0.3 })), fx("puff", { preset: "steam" }, hang(null, { y: 0.4 })), base("cart", "cube", { x: 2, z: 0, path: { points: [{ x: 2, z: 0 }, { x: 4, z: 3 }, { x: 0, z: 5 }], speed: 1.4 } }), fx("fire", { preset: "fire" }, { x: 2.3, y: 1, z: 0.1, parent: "cart" }), fx("flame", { preset: "fire", rate: 60 }, { x: 0, y: 1, z: 0, showOnlyInTake: true })];
		const objects = { flame: { vis: Array.from({ length: F }, (_, f) => (f > 10 && f < 40 ? 1 : 0)), lvl: Array.from({ length: F }, (_, f) => 0.5 + (f % 7) / 4) }, cart: { lvl: Array.from({ length: F }, () => 1) } }; for (const t of Object.values(objects)) t.frameCount = F; const theirs = { fps: 24, frameCount: F, objectTracks: forNode(objects) }, lookup = new Map(records.map(o => [o.id, o])), a = new THREE.Matrix4();
		for (const frame of [48, 20]) {
			applyTakeFrame(rig, take, frame); const live = (id, m, f) => { const o = lookup.get(id), w = f === frame ? null : H.attachFrameAt({ rig, take, model, bone: o.attach.bone, frame: f, now: frame, out: a }); return m.multiplyMatrices(w ?? A.attachFrameMatrix(rig, o.attach.bone, a), A.sceneObjectMatrix(o)); };
			const particles = [], ribbons = [], index = new Map(records.filter(o => o.renderer === "effect").map((o, i) => [o.id, i])); const stats = E.evaluateEffects(records, { lookup, take: theirs, live }, frame, { particle: (p, em) => particles.push([p.x, p.y, p.z, p.size, p.alpha, index.get(em.id)]), segment: (g, em) => ribbons.push([...g.a0, ...g.b0, ...g.a1, ...g.b1, g.alpha0, g.alpha1, index.get(em.id)]) });
			out.effects.push({ who: out.attach.length - 1, place, records, take: { fps: 24, frameCount: F, objects }, frame, particles, ribbons, emitters: Object.fromEntries([...stats].map(([id, s]) => [id, s.emitter])) });
		}
	}
}
fs.writeFileSync(process.argv[3], JSON.stringify(out));
console.log(`[ref] travel: ${Object.entries(out.calls).map(([k, v]) => `${k} ${v.length}`).join(", ")}; ${out.calls.copies.filter(c => c[1].error).length} copies refused; ${out.attach.length} people, ${out.effects.map(e => `${e.particles.length} particles + ${e.ribbons.length} ribbon pieces`).join(", ")}; ${(fs.statSync(process.argv[3]).size / 1e6).toFixed(1)} MB`);
