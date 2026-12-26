// CozyClay's own posing by hand on its three.js rigs: solvers, fingers, keys, collision capsules, drags, range pins, the physics review.
// node ref_posing.mjs <src> <out.json> [only]     needs three (tools/fetch_three_ref.sh)      License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, f)).href), only = process.argv[4];
const THREE = await import(pathToFileURL(path.resolve(src, "../../node_modules/three/build/three.module.js")).href);
const Ik = await load("motion/ik.js"), Fi = await load("motion/fingers.js"), Co = await load("motion/fix-collisions.js"), Bl = await load("motion/collision-blockers.js"), Pr = await load("motion/contact-project.js"), Dr = await load("motion/ik-drag.js"), Pin = await load("motion/range-pin.js"),
	Rev = await load("motion/physics-review.js"), Sup = await load("motion/physics-support.js"), Com = await load("motion/center-of-mass.js"), Fk = await load("motion/fix-keys.js"), Fw = await load("motion/fix-weight.js"), Br = await load("motion/pose-breakdown.js"), Pl = await load("motion/placement-keys.js"), Gr = await load("motion/ground.js"), Js = await load("motion/ik-key-json.js");
const { buildRigModel } = await load("rig-model.js"), { primeBindPose } = await load("poses.js");
const V = (...a) => new THREE.Vector3(...a), round = v => (typeof v === "number" ? (Number.isFinite(v) ? Math.round(v * 1e9) / 1e9 : null) : v), out = [];
const put = (kind, name, o) => out.push({ kind, name, ...o });

// numbers that are the same on every run
let seed = 1; const rnd = () => { seed = (seed * 48271) % 2147483647; return seed / 2147483647; }, u = (a, b) => a + (b - a) * rnd(), pick = a => a[Math.floor(rnd() * a.length)];
const axis = () => { let v; do v = V(u(-1, 1), u(-1, 1), u(-1, 1)); while (v.length() < 0.2); return v.normalize(); }, near = (p, r) => p.clone().add(axis().multiplyScalar(u(0, r)));

function body(model, look, o = {}) {
	const rig = buildRigModel(model, look); primeBindPose(rig); rig.scale.setScalar(0.01 * (o.size ?? 1)); rig.position.set(o.x ?? 0, o.y ?? 0, o.z ?? 0); rig.rotation.y = (o.yaw ?? 0) * Math.PI / 180; rig.updateMatrixWorld(true);
	const bones = []; rig.traverse(n => { if (n.isBone) bones.push(n); }); const ik = Ik.resolveIkRig(rig); if (!ik) throw new Error("no ik");
	return { rig, bones, ...ik, id: { model, look, size: o.size ?? 1, x: o.x ?? 0, y: o.y ?? 0, z: o.z ?? 0, yaw: o.yaw ?? 0 }, names: bones.map(b => b.name.replace(/^mixamorig:?/, "")), at: n => Ik.findBone(rig, n).getWorldPosition(V()) };
}
const FINGER = /Hand(Thumb|Index|Middle|Ring|Pinky)/, BENDS = { Hips: 25, Spine: 15, Spine1: 15, Spine2: 15, Neck: 20, Head: 25, Shoulder: 10, Arm: 80, ForeArm: 70, Hand: 40, UpLeg: 55, Leg: 60, Foot: 25, ToeBase: 10 };
/** A pose of some violence: every bone turned from its bind by up to its share, the hips moved. */
function pose(b, much = 1, fingers = false) {
	b.bones.forEach((bone, i) => { const s = b.rig.userData.poseBind.get(bone), n = b.names[i], k = n.replace(/^(Left|Right)/, ""), most = FINGER.test(n) ? (fingers ? 25 : 0) : BENDS[k] ?? 0; bone.position.copy(s.position); bone.quaternion.set(s.x, s.y, s.z, s.w); if (most) bone.quaternion.multiply(new THREE.Quaternion().setFromAxisAngle(axis(), u(0, most * much) * Math.PI / 180)); });
	const h = b.fkJoints.get("hips"); h.bone.position.copy(h.bindPos).add(V(u(-10, 10), u(-20, 6), u(-10, 10)).multiplyScalar(much)); b.rig.updateMatrixWorld(true);
}
/** All bones' local turns and places as they are (cm). */
const state = b => ({ q: b.bones.flatMap(n => n.quaternion.toArray().map(round)), p: b.bones.flatMap(n => n.position.toArray().map(round)) });
/** The same to the last digit, for what the original goes on with here: rounded turns and places would look changed to it. */
const exact = b => ({ q: b.bones.flatMap(n => n.quaternion.toArray()), p: b.bones.flatMap(n => n.position.toArray()) }), rounded = s => ({ q: s.q.map(round), p: s.p.map(round) });
const setState = (b, s) => { b.bones.forEach((n, i) => { n.quaternion.fromArray(s.q, i * 4); n.position.fromArray(s.p, i * 3); }); b.rig.updateMatrixWorld(true); };
/** Where every bone is after a move, and its turn. */
const after = b => { b.rig.updateMatrixWorld(true); return { P: b.bones.flatMap(n => n.getWorldPosition(V()).toArray().map(round)), Q: b.bones.flatMap(n => n.getWorldQuaternion(new THREE.Quaternion()).toArray().map(round)) }; };
/** How far the original itself moves when its input is off by what a 32-bit vector cannot hold (a quarter of a micron, turns by 6e-8): [m, degrees, a value],
 *  nothing when that is less than a tenth of what the comparison allows. run(jog): the move, its target moved by `jog`; answers a list of numbers. */
const JOG = 2.5e-7;
function wobble(b, from, run) {
	const look = jog => { const got = run(jog) ?? []; b.rig.updateMatrixWorld(true); return { P: b.bones.map(n => n.getWorldPosition(V())), Q: b.bones.map(n => n.getWorldQuaternion(new THREE.Quaternion())), got }; };
	setState(b, from); const main = look(V()), most = [0, 0, 0], held = seed;
	for (let k = 0; k < 14; k++) {
		setState(b, from); const jog = k < 6 ? V().setComponent(k >> 1, k & 1 ? -JOG : JOG) : axis().multiplyScalar(JOG); if (k >= 6) { b.bones.forEach(n => { const q = n.quaternion; q.set(q.x + u(-6e-8, 6e-8), q.y + u(-6e-8, 6e-8), q.z + u(-6e-8, 6e-8), q.w + u(-6e-8, 6e-8)).normalize(); }); b.rig.updateMatrixWorld(true); }
		const now = look(jog); now.P.forEach((p, i) => { most[0] = Math.max(most[0], p.distanceTo(main.P[i])); }); now.Q.forEach((q, i) => { const w = main.Q[i], d = s => Math.hypot(q.x - s * w.x, q.y - s * w.y, q.z - s * w.z, q.w - s * w.w); most[1] = Math.max(most[1], 4 * Math.asin(Math.min(1, Math.min(d(1), d(-1)) / 2)) * 180 / Math.PI); }); now.got.forEach((x, i) => { most[2] = Math.max(most[2], Math.abs(x - main.got[i])); });
	}
	seed = held; return most[0] > 1e-5 || most[1] > 1e-3 || most[2] > 1e-5 ? { slack: most.map(round) } : {};
}
const arr = v => v.toArray().map(round), obj = m => Object.fromEntries([...m].map(([k, v]) => [k, v]));
const PLACES = [{}, { x: 1.2, z: -0.7, yaw: 130 }, { size: 0.5, x: -0.4, yaw: -40 }, { size: 1.5, z: 2, yaw: 75 }], MODELS = ["x-bot-tpose", "y-bot-tpose"];
const want = k => !only || only.split(",").includes(k), restart = n => { seed = n; };

if (want("contact")) for (const model of MODELS) for (const look of ["cube", "block", "man", "woman"]) { const b = body(model, look, { size: look === "man" ? 1.5 : 1 }); put("contact", `${model} ${look}`, { body: b.id, names: b.names, radii: Object.fromEntries(Object.entries(b.contactRadii).map(([k, v]) => [k, round(v)])), heights: Object.fromEntries(Object.entries(b.contactHeights).map(([k, v]) => [k, round(v)])), bind: b.bones.flatMap(n => arr(Ik.bindWorldPosition(b.rig, n))), stand: b.bones.flatMap(n => arr(Ik.restWorldPosition(b.rig, n))) }); }

if (want("solve")) { restart(11); for (const model of MODELS) for (const at of PLACES) {
	const b = body(model, "cube", at), size = b.id.size, rows = [], tracks = [...b.chains.keys()];
	const row = (what, o, run) => { const from = state(b), was = exact(b); const got = run(); rows.push({ what, ...o, from, got: got ?? null, ...after(b), ...(what === "solve" || what === "mid" ? wobble(b, was, run) : {}) }); };
	for (let i = 0; i < 60; i++) {
		pose(b, i % 5 === 4 ? 0 : u(0.2, 1)); const id = pick(tracks), c = b.chains.get(id), root = c.bones[0].getWorldPosition(V()), reach = c.lengths[0] + c.lengths[1];
		const to = i % 7 === 6 ? root.clone() : root.clone().add(axis().multiplyScalar(u(0.02, 1.4) * reach)), o = [{}, { exactHinge: true }, { maxExtension: u(0.5, 1) * reach }, { maxExtension: u(0.6, 1) * reach, softening: u(0.005, 0.05), exactHinge: true }][i % 4];
		row("solve", { track: id, to: arr(to), o: Object.fromEntries(Object.entries(o).map(([k, v]) => [k, round(v)])) }, jog => { Ik.solveIk(c, jog ? to.clone().add(jog) : to, o); });
	}
	for (let i = 0; i < 24; i++) { pose(b, u(0, 1)); const mid = pick(["leftElbow", "rightElbow", "leftKnee", "rightKnee"]), c = b.chains.get(Ik.MID_TRACKS.find(t => t.id === mid).chain), to = near(c.bones[0].getWorldPosition(V()), 0.8 * size); row("mid", { track: mid, to: arr(to) }, jog => arr(Ik.solveMidJoint(c, jog ? to.clone().add(jog) : to))); }
	for (let i = 0; i < 24; i++) { pose(b, u(0, 1)); const joint = b.fkJoints.get(pick(Ik.FK_TRACKS).id), a = axis(), angle = i === 0 ? 0 : u(-2, 2), q0 = joint.bone.quaternion.clone(), over = joint.bone.parent.getWorldQuaternion(new THREE.Quaternion()); row("swing", { track: joint.track.id, axis: arr(a), angle: round(angle) }, () => { Ik.solveSwingAngle(joint, a, angle / 3, q0, over); Ik.solveSwingAngle(joint, a, angle, q0, over); }); }
	for (let i = 0; i < 12; i++) { pose(b, u(0, 1)); const id = pick(tracks), c = b.chains.get(id), a = axis(), angle = u(-2, 2), q0 = c.bones[2].quaternion.clone(), over = c.bones[1].getWorldQuaternion(new THREE.Quaternion()); row("swing end", { track: id, axis: arr(a), angle: round(angle) }, () => { Ik.solveEffectorSwing(c, a, angle, q0, over); }); }
	for (let i = 0; i < 24; i++) { pose(b, u(0, 1)); const joint = b.fkJoints.get("hips"), d = V(u(-0.4, 0.4), u(-1.2, 0.3), u(-0.4, 0.4)).multiplyScalar(size), from = joint.bone.position.clone(), floor = i % 3 === 0 ? 0.1 : 0; row(i % 2 ? "hips" : "hips floor", { delta: arr(d), floor }, () => { if (i % 2) Ik.solveHipsTranslate(joint, d, from); else Ik.solveHipsTranslateToFloor(joint, d, from, floor, b.contactHeights, b.contactRadii); }); }
	for (let i = 0; i < 16; i++) { pose(b, u(0, 0.6)); const joint = b.fkJoints.get("hips"), d = V(u(-0.2, 0.2), u(-0.4, 0.1), u(-0.2, 0.2)).multiplyScalar(size), s = Ik.createIkState(), from = joint.bone.position.clone(); row("feet", { delta: arr(d), highest: i % 2 ? 0.35 : 0.02 }, () => { Ik.ikPlantFeet(b.chains, s, i % 2 ? 0.35 : 0.02); Ik.solveHipsTranslate(joint, d, from); Ik.ikSolvePlantedFeet(b.chains, s); return Object.fromEntries([...s.plants].map(([k, v]) => [k, arr(v)])); }); }
	for (let i = 0; i < 24; i++) { pose(b, u(0.3, 1)); const joint = b.fkJoints.get("hips"), low = u(0.2, 0.9) * size, skipFeet = i % 3 === 0; Ik.solveHipsTranslate(joint, V(0, -low, 0), joint.bone.position.clone()); row("floor", { skipFeet }, () => Ik.applyBodyContact(b.chains, b.fkJoints, 0, { skipFeet })); }
	const clamp = []; for (const id of [...tracks, "leftElbow", "rightKnee", "hips", "head"]) for (const y of [-0.3, 0.02, 0.9]) clamp.push([id, y, round(Ik.clampIkTargetToFloor(id, V(0.1, y, 0.2), 0.03, b.contactHeights).y)]);
	put("solve", `${model} ${JSON.stringify(at)}`, { body: b.id, names: b.names, rows, clamp });
}
	const seen = [[1, 2, 0.1], [1, 0.95, 0.1], [1, 0.8, 0.1], [0, 1, 0.1], [NaN, 1, 1], [2, Infinity, 0.1]]; put("exposed", "exposed", { rows: seen.map(a => [a.map(x => (Number.isFinite(x) ? x : String(x))), Ik.ikControlIsExposed(...a)]) }); }

if (want("fingers")) { restart(23); for (const model of MODELS) for (const at of [PLACES[0], PLACES[2]]) {
	const b = body(model, "cube", at), rows = [], ids = [...b.fingers.keys()];
	for (let i = 0; i < 80; i++) {
		pose(b, 0.5, i % 2 === 1); const id = pick(ids), f = b.fingers.get(id), from = state(b), was = exact(b), tip = Fi.fingerTip(f), to = i % 2 ? { curl: round(u(-0.2, 1.2)) } : near(tip, 0.05 * b.id.size), before = round(Fi.fingerCurl(f)); Fi.solveFingerGesture(f, to, () => {});
		rows.push({ finger: id, from, to: to.curl === undefined ? arr(to) : to.curl, tip: arr(tip), before, curl: round(Fi.fingerCurl(f)), ...after(b), ...wobble(b, was, jog => { Fi.solveFingerGesture(f, to.curl === undefined ? to.clone().add(jog) : to, () => {}); return [Fi.fingerCurl(f)]; }) });
	}
	const shapes = []; for (const [name, by] of Object.entries(Fi.FINGER_PRESETS)) for (const side of ["left", "right"]) { pose(b, 0.3); const from = state(b), tracks = []; for (const [n, curl] of Object.entries(by)) Fi.solveFingerGesture(b.fingers.get(side + n), { curl }, t => tracks.push(t)); shapes.push({ name, side, from, tracks, ...after(b) }); }
	pose(b, 0.3, true); const bent = state(b); Fi.restFingers(b.fkJoints); put("fingers", `${model} ${JSON.stringify(at)}`, { body: b.id, names: b.names, ids: [...ids].sort(), rows, shapes, straight: { from: bent, ...after(b) } });
} }

// keys: a layer over a performance (a walk of random poses), played at every quarter frame

/** Skin corners of a part that several bones share whose triangle lies as near to the next of them as to its own, to a micron (and not at the joint between
 *  them, where the order of the bones decides): 32 bits cannot tell whose they are. {bone: corners} */
const { JOINTS } = await load("lowvis/rig17.js"), LOOK = new Set(JOINTS), short = n => n.name.replace(/^mixamorig:?/, "");
function ties(b) {
	const out = {}, line = new THREE.Line3(), inverse = b.rig.matrixWorld.clone().invert(), at = n => Ik.bindWorldPosition(b.rig, n).applyMatrix4(inverse), under = n => n.children.filter(c => c.isBone), kin = n => [...(LOOK.has(short(n)) ? [] : [n.parent]), ...under(n).filter(c => !LOOK.has(short(c)) && under(c).length)];
	const near = (n, p) => { line.set(at(n), at(under(n)[0] ?? n)); return line.closestPointToPoint(p, true, V()); };
	b.rig.traverse(m => { if (!m.isSkinnedMesh) return; const pos = m.geometry.attributes.position, skin = m.geometry.attributes.skinIndex, q = V(); for (let i = 0; i < pos.count; i += 3) { const own = m.skeleton.bones[skin.getX(i)], c = V().fromBufferAttribute(pos, i).add(q.fromBufferAttribute(pos, i + 1)).add(q.fromBufferAttribute(pos, i + 2)).divideScalar(3), a = near(own, c); for (const k of kin(own)) { const z = near(k, c); if (a.distanceTo(z) > 1e-4 && Math.abs(z.distanceTo(c) - a.distanceTo(c)) < 1e-4) for (const n of [own, k]) out[short(n)] = (out[short(n)] ?? 0) + 3; } } });
	return out;
}
const layerJson = s => Object.fromEntries([...s.keys].map(([f, e]) => [f, Object.fromEntries(Object.entries(Js.ikKeyJson(e)).map(([t, k]) => [t, { ...k, ...(e.get(t).fix ? { fix: e.get(t).fix } : {}) }]))]));
const performance = (b, n, step, much = 0.6) => { const list = []; for (let i = 0; i <= n; i++) { pose(b, much); list.push(exact(b)); } return { step, list, at(f) { const x = Math.min(n - 1e-9, Math.max(0, f / step)), i = Math.floor(x), t = x - i, A = list[i], B = list[i + 1]; b.bones.forEach((bone, k) => { bone.quaternion.fromArray(A.q, k * 4).slerp(new THREE.Quaternion().fromArray(B.q, k * 4), t); bone.position.fromArray(A.p, k * 3).lerp(V().fromArray(B.p, k * 3), t); }); b.rig.updateMatrixWorld(true); } }; };
const CUT = 8;
if (want("keys")) { restart(37); for (const model of MODELS) for (let n = 0; n < 6; n++) {
	const b = body(model, "cube", PLACES[n % 4]), over = n % 3 !== 0, take = performance(b, 4, CUT), s = Ik.createIkState(), bakes = [], tracks = ["leftHand", "rightHand", "leftFoot", "rightFoot", "hips", "chest", "head", "neck", "leftIndex2", "rightShoulder"];
	for (let k = 0; k < 9; k++) {
		const frame = Math.floor(u(0, 32)), ids = [...new Set([pick(tracks), pick(tracks)])]; take.at(frame); const raw = state(b), baseQ = new Map(ids.map(id => [id, (b.chains.get(id)?.bones ?? [b.fkJoints.get(id).bone]).map(x => x.quaternion.clone())])), baseP = new Map(over && k % 2 ? [["hips", b.fkJoints.get("hips").bone.position.clone()]] : []);
		if (over) Ik.ikEvaluate(b.chains, s, frame, b.fkJoints, 6); pose(b, 0.7); if (k % 4 === 3) { const c = b.chains.get(ids.find(t => b.chains.has(t))); if (c) c.bones[1].position.multiplyScalar(1.05); b.rig.updateMatrixWorld(true); } const from = state(b); Ik.ikBakeKeyframe(b.chains, s, frame, b.fkJoints, ids, baseP, over ? baseQ : null);
		const e = s.keys.get(frame); for (const id of ids) { const key = e.get(id); if (k % 4 === 1) key.blend = 1 + Math.floor(u(0, 10)); if (k % 4 === 2) key.correctionRange = { start: frame, end: frame + 6 }; if (n === 4 && ["head", "neck", "leftHand"].includes(id)) key.fix = { id: "f" + k, takeId: "t", before: 3, after: 5, ...(k % 2 ? { hold: { in: 2, out: 1 } } : {}) }; if (n === 5) key.fix = { id: "f" + k, takeId: "t", kf: true, ...(k % 3 === 2 ? { rest: true } : {}) }; if (key.fix?.rest) e.set(id, { fix: key.fix }); }
		bakes.push({ frame, ids, raw, from, base: over, hips: baseP.size > 0 });
	}
	const plays = []; for (const blend of over ? [6, 3] : [0]) for (let f = -2; f <= 36; f += 1.25) { take.at(Math.max(0, f)); Ik.ikEvaluate(b.chains, s, f, b.fkJoints, blend); plays.push({ f, blend, ...after(b) }); }
	const weights = [], fixes = []; for (const id of tracks) for (let f = 0; f <= 34; f += 1.5) { weights.push([id, f, round(Ik.correctionWeight(s.keys, id, f, 6))]); const w = Fw.fixWeight(s.keys, id, f); fixes.push([w === null || w === undefined ? null : round(w), Fw.fixHeld(s.keys, id, f)]); }
	const rows = Object.entries(layerJson(s)).map(([f, t]) => ({ frame: +f, tracks: t })); put("keys", `${model} layer ${n}`, { body: b.id, names: b.names, take: take.list, step: CUT, layer: layerJson(s), tracked: [...s.tracked], plays, weights, fixes, parts: Object.fromEntries([...Fk.partKeysOf(rows)]), whole: Fk.convertBandKeys(rows, 33), bakes });
} }

if (want("hits")) { restart(41); for (const model of MODELS) for (const at of PLACES) {
	const b = body(model, "cube", at), rows = [], size = b.id.size;
	for (let i = 0; i < 40; i++) {
		pose(b, u(0.3, 1.2), true); const c = b.at("Spine1"), shapes = i % 2 ? [{ id: "obj:box", kind: "box", center: near(c, 0.6 * size), halfExtents: V(u(0.05, 0.5), u(0.05, 0.5), u(0.05, 0.5)).multiplyScalar(size), yaw: u(-3, 3) }, { id: "char:ben:chest", kind: "capsule", a: near(c, 0.5 * size), b: near(c, 0.7 * size), radius: 0.12 * size }, { id: "bad", kind: "box", center: V(NaN, 0, 0), halfExtents: V(1, 1, 1) }] : [];
		const look = (list = shapes) => Co.detectPenetrations(Co.buildCollisionCapsules(b.rig), { blockers: list }).map(p => [`${p.a.def.id}|${p.b.def?.id ?? p.b.id}`, p.depth, p.normal.clone()]), was = exact(b), main = look(), loose = new Map(), held = seed;
		// how far a hit's normal turns, and its depth goes, when the turns and the things' places are off by what 32 bits cannot hold
		for (let k = 0; k < 8; k++) { setState(b, was); b.bones.forEach(n => { const q = n.quaternion; q.set(q.x + u(-6e-8, 6e-8), q.y + u(-6e-8, 6e-8), q.z + u(-6e-8, 6e-8), q.w + u(-6e-8, 6e-8)).normalize(); }); b.rig.updateMatrixWorld(true); const off = axis().multiplyScalar(JOG), by = p => p && p.clone().add(off), now = new Map(look(shapes.map(s => ({ ...s, center: by(s.center), a: by(s.a), b: by(s.b) }))).map(h => [h[0], h])); for (const [id, depth, n] of main) { const h = now.get(id), m = loose.get(id) ?? [0, 0]; if (h) loose.set(id, [Math.max(m[0], Math.abs(h[1] - depth)), Math.max(m[1], h[2].distanceTo(n))]); } }
		seed = held; setState(b, was); const caps = Co.buildCollisionCapsules(b.rig); rows.push({ from: state(b), shapes: shapes.map(s => (s.kind === "box" ? { id: s.id, kind: s.kind, center: arr(s.center), half: arr(s.halfExtents), yaw: round(s.yaw ?? 0) } : { id: s.id, kind: s.kind, a: arr(s.a), b: arr(s.b), radius: round(s.radius) })), hits: Co.detectPenetrations(caps, { blockers: shapes }).map(p => ({ a: p.a.def.id, b: p.b.def?.id ?? p.b.id, depth: round(p.depth), normal: arr(p.normal) })).map(h => { const m = loose.get(`${h.a}|${h.b}`) ?? [0, 0]; return m[0] > 1e-5 || m[1] > 1e-4 ? { ...h, slack: m.map(round) } : h; }) });
	}
	const caps = Co.buildCollisionCapsules(b.rig); put("hits", `${model} ${JSON.stringify(at)}`, { body: b.id, names: b.names, rows, allow: Object.fromEntries([...caps.pairAllowances].map(([k, v]) => [k, round(v)])), radii: Object.fromEntries([...caps].map(([k, c]) => [k, round(c.radius)])) });
}
	const boxes = [{ id: "table", x: 1, y: 0, z: 2, rot: 30, footprint: { width: 1.2, depth: 0.6 }, height: 0.7 }, { id: "hidden", x: 0, z: 0, footprint: { width: 1, depth: 1 }, height: 1, hidden: true }, { id: "cup", x: 1, y: 0.7, z: 2, footprint: { width: 0.1, depth: 0.1 }, height: 0.1, attach: { character: "a" } }, { id: "step", x: -1, z: 0, rot: 90, footprint: { width: 2, depth: 0.4 }, height: 0.18 }, { id: "flat", x: 0, z: 0, footprint: { width: 1, depth: 1 }, height: 0 }];
	const ground = Gr.createGroundSampler(boxes, { floorY: 0 }), asks = []; for (let i = 0; i < 60; i++) { const x = round(u(-2, 2)), z = round(u(-1.5, 3)), m = pick([1e9, 0.5, 0.1]); asks.push([x, z, m, round(ground(x, z, m))]); }
	put("things", "things", { objects: boxes.map(o => ({ id: o.id, pos: [o.x, o.y ?? 0, o.z], rot: o.rot ?? 0, size: [o.footprint.width, o.height, o.footprint.depth], ...(o.hidden ? { hidden: true } : {}), ...(o.attach ? { attach: o.attach } : {}) })), shapes: Bl.sceneObjectBlockers(boxes).map(s => ({ id: s.id, center: arr(s.center), half: arr(s.halfExtents), yaw: round(s.yaw) })), asks }); }

if (want("drag")) { restart(53); for (let n = 0; n < 16; n++) {
	const b = body(MODELS[n % 2], "cube", { yaw: 0 }), ben = body("y-bot-tpose", "cube", { z: u(0.35, 0.6), x: u(-0.2, 0.2), yaw: 180 }); pose(b, 0.25); pose(ben, 0.3); const from = exact(b), other = state(ben), kind = n % 4 === 3 ? "mid" : "chain", track = kind === "mid" ? pick(["leftElbow", "rightElbow"]) : pick(["leftHand", "rightHand"]), chain = b.chains.get(kind === "mid" ? Ik.MID_TRACKS.find(t => t.id === track).chain : track);
	const record = Dr.ikDragRecord(null, 5), allow = n % 5 === 4 ? [{ part: "farm", object: "person:ben", depth: 0.05, reason: "x" }, { part: "uarm", object: "person:*", depth: 0.05, reason: "x" }] : null, open = () => ({ rigs: { anna: b.rig, ben: ben.rig }, activeId: "anna", cast: ["anna", "ben"], allow, notify: () => { told = true; } }), moves = []; let told = false, at = b.at(kind === "mid" ? track.replace(/^./, c => c.toUpperCase()).replace("Elbow", "ForeArm") : track[0].toUpperCase() + track.slice(1)); const goal = ben.at(pick(["Spine1", "Head", "LeftArm", "RightForeArm"])).add(V(u(-0.1, 0.1), u(-0.1, 0.1), u(-0.1, 0.4)));
	for (let k = 1; k <= 12; k++) { const p = at.clone().lerp(goal, k / 9), bypass = n % 6 === 5 && k > 8, to = Dr.clampDragTarget({ kind, trackId: track, targetWorld: p, bodyContact: true, chains: b.chains, record, open, bypass }); Dr.solveDragTarget(kind, chain, to); b.rig.updateMatrixWorld(true); moves.push({ wish: arr(p), through: bypass, to: arr(to), ...(k % 4 ? {} : after(b)) }); }
	if (n % 3 === 1) { b.fkJoints.get("chest").bone.quaternion.multiply(new THREE.Quaternion().setFromAxisAngle(axis(), 0.3)); b.rig.updateMatrixWorld(true); } const shown = exact(b), raw = r => { setState(b, from); }, ids = [chain.track.id, "chest"], entry = Dr.bakeIkDragKey(b.chains, b.fkJoints, 5, ids, raw), other_ = performance(b, 2, 6), ends = exact(b); setState(b, shown);
	const span = Dr.bakeIkDragRange(b.chains, b.fkJoints, entry, 9.6, 2.2, ids, (_r, f) => other_.at(f)), bare = Dr.bakeIkDragKey(b.chains, b.fkJoints, 5, ids, null);
	put("drag", `drag ${n} ${track}`, { body: b.id, names: b.names, other: { body: ben.id, names: ben.names, from: other }, from: rounded(from), track, allow, moves, told, shown: rounded(shown), ids, entry: Js.ikKeyJson(entry), bare: Js.ikKeyJson(bare), take: other_.list, step: 6, span: Object.fromEntries([...span].map(([f, e]) => [f, Js.ikKeyJson(e)])) });
} }

if (want("pins")) { restart(67); for (let n = 0; n < 14; n++) {
	const b = body(MODELS[n % 2], "cube", PLACES[n % 4]), size = b.id.size, take = performance(b, 4, CUT, 0.25), s = Ik.createIkState(), track = ["leftHand", "rightHand", "leftFoot", "rightFoot"][n % 4 === 2 ? n % 8 === 2 ? 2 : 3 : n % 2], reach = n % 3 ? "body" : n % 2 ? "limb" : undefined;
	take.at(10); const at = b.chains.get(track).bones[2].getWorldPosition(V()), object = n % 5 === 4, target = object ? { space: "object", objectId: "ball", local: [0.05, 0.1, -0.02] } : { space: "world", position: arr(near(at, (n % 3 === 2 ? 0.35 : 0.12) * size)) };
	const matrix = (id, f) => (id === "ball" ? new THREE.Matrix4().compose(at.clone().add(V(0.01 * f, 0.05, 0)), new THREE.Quaternion().setFromAxisAngle(V(0, 1, 0), 0.05 * f), V(1.2, 1.2, 1.2)) : null);
	pose(b, 0.4); Ik.ikBakeKeyframe(b.chains, s, 14, b.fkJoints, ["chest", track], null, null); if (n % 2) s.keys.get(14).get(track).pin = "p1"; const layer = layerJson(s);
	const pin = Pin.normalizeRangePin({ id: "p1", track, startFrame: 8, endFrame: 8 + 3 * (1 + n % 4), blend: 5, target, ...(reach ? { reach } : {}) }, { clipFrames: 33 }), applyRaw = f => take.at(f), applyLayer = f => { take.at(f); Ik.ikEvaluate(b.chains, s, f, b.fkJoints, 6); b.rig.updateMatrixWorld(true); };
	const r = Pin.applyRangePin({ chains: b.chains, fkJoints: b.fkJoints, ikState: s, pin, applyRaw, applyLayer, objectWorldMatrix: matrix }), here = Pin.captureRangePinTarget({ chains: b.chains, track, frame: 9, applyFrame: applyLayer }), there = Pin.captureRangePinTarget({ chains: b.chains, track, frame: 9, applyFrame: applyLayer, space: "object", objectId: "ball", objectWorldMatrix: matrix });
	put("pins", `pin ${n} ${track} ${reach ?? "-"}${object ? " on a thing" : ""}`, { body: b.id, names: b.names, take: take.list, step: CUT, layer, tracked: [...s.tracked], pin, ball: arr(at), tracks: Pin.rangePinTracks(pin), entries: Object.fromEntries([...r.entries].map(([f, e]) => [f, Js.ikKeyJson(e)])), residuals: r.residuals, here, there });
}
	const good = { id: "p", track: "leftHand", startFrame: 1, endFrame: 4, blend: 6, target: { space: "world", position: [0, 1, 0] } }, bad = [null, 5, { ...good, reach: "arm" }, { ...good, id: "" }, { ...good, id: "x".repeat(65) }, { ...good, track: "head" }, { ...good, startFrame: 1.5 }, { ...good, startFrame: 9 }, { ...good, startFrame: -1 }, { ...good, endFrame: 40 }, { ...good, blend: 0 }, { ...good, blend: 241 }, { ...good, target: null }, { ...good, target: { space: "moon" } }, { ...good, target: { space: "world", position: [1, 2] } }, { ...good, target: { space: "world", position: [1, 2, null] } }, { ...good, target: { space: "object", local: [0, 0, 0] } }, { ...good, target: { space: "object", objectId: "a", local: "no" } }, good];
	put("bad pins", "bad pins", { rows: bad.map(p => { try { return [p, { pin: Pin.normalizeRangePin(p, { clipFrames: 33 }) }]; } catch (e) { return [p, { code: e.code, error: e.message }]; } }) }); }

if (want("between")) { restart(71); const b = body("x-bot-tpose", "cube"), rows = []; for (let i = 0; i < 12; i++) { pose(b, 1, true); const A = state(b), a = Br.snapshotLocalRig(b.rig); pose(b, 1, true); const B = state(b), z = Br.snapshotLocalRig(b.rig), w = round(u(-0.2, 1.2)); Br.applyBreakdownPose(b.rig, a, z, w); rows.push({ a: A, b: B, w, ...after(b) }); }
	const keys = [{ frame: 20, tracks: { placement: Pl.placementTrackKey({ x: 1, z: 2, rot: 350 }) } }, { frame: 4, tracks: { placement: Pl.placementTrackKey({ x: -1, z: 0, rot: 10 }), head: { q: [] } } }, { frame: 31, tracks: { placement: Pl.placementTrackKey({ x: 3, z: 1, rot: -200 }) } }, { frame: 9, tracks: { head: { q: [] } } }], list = Pl.placementRows(keys), at = [-3, 0, 4, 4.5, 12, 20, 25.5, 31, 40];
	put("between", "between", { body: b.id, names: b.names, rows, near: [[[3, 9, 20], 12], [[3, 9, 20], 9], [[3, 9], 20], [[], 4]].map(([k, f]) => [k, f, Br.breakdownNeighbors(k, f)]), keys, list, at: at.map(f => [f, Pl.samplePlacement(list, f)]), mix: Br.breakdownPlacement({ x: 0, z: 1, rot: 10 }, { x: 2, z: 3, rot: 350 }, 0.25) }); }

if (want("review")) { restart(83); const JUDGE = m => ({ ...m }); for (let n = 0; n < 8; n++) {
	const b = body(MODELS[n % 2], ["cube", "block"][n >> 1 & 1], PLACES[n % 3 === 2 ? 3 : 0]), take = performance(b, 3, CUT, [0.06, 0.2, 0.02, 0.5][n % 4]), surface = Rev.createSupportSampler(b.rig), dynamics = Sup.createDynamicsSampler(b.rig), boxes = n === 5 ? [{ id: "step", x: 0, z: 0, footprint: { width: 2, depth: 2 }, height: 0.04 }] : [], ground = Gr.createGroundSampler(boxes, { floorY: 0 }), rows = [], first = b.at("LeftToeBase").y;
	for (let f = 0; f < 24; f++) { take.at(f); if (n === 6) { b.fkJoints.get("hips").bone.position.y += 60 * Math.sin(Math.min(1, Math.max(0, (f - 6) / 12)) * Math.PI) * (1 - 0.01 * f); b.rig.updateMatrixWorld(true); }
		const support = surface(), toes = {}, knees = {}; for (const side of ["left", "right"]) { const S = side === "left" ? "Left" : "Right"; toes[`${side}Foot`] = b.at(`${S}ToeBase`); const [p, q, r] = b.chains.get(`${side}Foot`).bones.map(x => x.getWorldPosition(V())); knees[`${side}Foot`] = p.sub(q).angleTo(r.sub(q)) * 180 / Math.PI; }
		rows.push({ support, toes, knees, ground: Object.fromEntries(Object.entries(support).map(([k, p]) => [k, ground(p.point.x, p.point.z, p.position.y + 0.001)])), root: b.fkJoints.get("hips").bone.getWorldPosition(V()), com: Com.computeCenterOfMass(b.rig), dynamics: dynamics() }); }
	const edits = n === 3 ? [{ site: "leftFoot", start: 4, end: 9, mode: "plant" }, { site: "rightFoot", start: 0, end: 23, mode: "free" }] : [], c = Rev.supportIntervals(rows, 24, edits, 0), m = Rev.physicsMetrics(rows, c.masks, 24, 0), d = Sup.supportDiagnostics(rows, 24, 0), need = Sup.supportMotion(rows, 24);
	const flat = s => ({ id: s.id, site: s.site, start: s.start, end: s.end, anchor: arr(s.anchor), manual: s.manual, wander: round(s.wander) });
	put("review", `review ${n}`, { body: b.id, names: b.names, take: take.list, step: CUT, ties: ties(b), lift: n === 6, step_: n === 5, edits, rows: rows.filter((_, f) => f % 6 === 0).map(r => ({ support: Object.fromEntries(Object.entries(r.support).map(([k, p]) => [k, { position: arr(p.position), floor: round(p.floor), vertices: p.vertices, patch: p.patch.length }])), knees: r.knees, ground: r.ground, com: arr(r.com), dynamics: r.dynamics.map(s => ({ mass: s.mass, center: arr(s.center), axis: arr(s.axis), length: round(s.length), radius: s.radius })) })),
		spans: c.spans.map(flat), rejected: c.rejected.map(flat), metrics: Object.fromEntries(Object.entries(m).map(([k, v]) => [k, round(v)])), need: need.map(x => ({ force: arr(x.force), moment: arr(x.moment) })), support: { frames: d.frames.map(r => ({ frame: r.frame, clearance: round(r.clearance), flight: r.flight, measured: r.measured, forceResidual: round(r.forceResidual), momentResidual: round(r.momentResidual) })), unsupportedFrames: d.unsupportedFrames, unsupportedGap: round(d.unsupportedGap), forceResidual: round(d.forceResidual), momentResidual: round(d.momentResidual), unresolved: d.unresolved } });
} }

fs.mkdirSync(path.dirname(path.resolve(process.argv[3])), { recursive: true }); fs.writeFileSync(process.argv[3], JSON.stringify(out)); const count = {}; for (const c of out) count[c.kind] = (count[c.kind] ?? 0) + 1;
console.log(`[ref] posing: ${Object.entries(count).map(([k, v]) => `${v} ${k}`).join(", ")}; ${Math.round(fs.statSync(process.argv[3]).size / 1024)} KB`);
