// What the drawn lights do to somebody and how a frame is exposed: small random scenes of three.js with lamps of every kind, bodies that stand in the way, people with bones
// and a picture of coloured patches, put through CozyClay 3.3.10's own lighting check.
//   node ref_exposure.mjs <src> <out.json>      License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import module, { createRequire } from "node:module"; import { pathToFileURL } from "node:url"; import { rand } from "./rand.mjs"; import { useCsg } from "./csg.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, f)).href); useCsg(src);
// the check asks a module of the page whether an HDR map has loaded; that module wants React's hooks, which nothing here calls
module.registerHooks({ resolve: (s, c, next) => (s === "react" ? { url: "data:text/javascript,export const useEffect=()=>{},useState=()=>[],useMemo=f=>f(),useRef=()=>({}),useSyncExternalStore=()=>null,useLayoutEffect=()=>{};export default {}", format: "module", shortCircuit: true } : next(s, c)) });
const THREE = await import(pathToFileURL(createRequire(path.join(src, "scene-objects.js")).resolve("three").replace("three.cjs", "three.module.js")).href);
const Check = await load("studio-lighting-check.js"), Facts = await load("stage-light-facts.js"), { setStageScene } = await load("stage-scene-ref.js"), { focalMmToFov } = await load("shot.js");
const R = rand(1207), copy = v => JSON.parse(JSON.stringify(v ?? null)), out = { cases: [], frames: [] };
/** A picture of soft patches, some black and some burnt out, bytes as the graphics card hands them over. */
function picture(width, height) {
	const data = new Uint8Array(width * height * 4), n = R.int(2, 5), base = R.pick([3, 20, 60, 140, 250]), patches = Array.from({ length: n }, () => ({ x: R.num(0, width), y: R.num(0, height), r: R.num(8, 60), c: [R.int(-120, 160), R.int(-120, 160), R.int(-120, 160)] }));
	for (let y = 0; y < height; y += 1) for (let x = 0; x < width; x += 1) { const i = (y * width + x) * 4; for (let k = 0; k < 3; k += 1) { let v = base; for (const p of patches) v += p.c[k] * Math.max(0, 1 - Math.hypot(x - p.x, y - p.y) / p.r); data[i + k] = Math.max(0, Math.min(255, Math.round(v + ((x * 7 + y * 13 + k * 5) % 9) - 4))); } data[i + 3] = 255; }
	return { data, width, height };
}
for (let i = 0; i < 40; i += 1) {
	const scene = new THREE.Scene(), bodies = [], lamps = [], objects = [], round = (a, b) => R.round(a, b, 3);
	const characters = Array.from({ length: R.int(1, 3) }, (_, k) => ({ id: "char-" + (k + 1), x: round(-1.5, 1.5), y: 0, z: round(-1, 1), rot: 0, hidden: R.chance(0.1) })), bounds = {};
	const mesh = (owner, geometry, side, casts, takes, place) => {
		const m = new THREE.Mesh(geometry, new THREE.MeshStandardMaterial({ side })); place(m); m.castShadow = casts; m.receiveShadow = takes; if (owner) m.userData[owner.startsWith("char") ? "characterPick" : "sceneObjectId"] = owner; scene.add(m); m.updateMatrixWorld(true);
		const g = geometry.index ? geometry.toNonIndexed() : geometry, tri = [], v = new THREE.Vector3(); for (let j = 0; j < g.attributes.position.count; j += 1) { v.fromBufferAttribute(g.attributes.position, j).applyMatrix4(m.matrixWorld); tri.push(...v.toArray().map(x => Math.fround(x))); } bodies.push({ owner: owner ?? "", tri, casts, seen: true, takes, front: side === THREE.FrontSide });
	};
	for (const c of characters) {
		const p = [[0, 0.95, 0], [0, 1.25, 0], [0, 1.48, 0], [0, 1.7, 0.02], [0.18, 1.42, 0], [0.42, 1.15, 0.1], [-0.18, 1.42, 0], [-0.42, 1.15, 0.1], [0.12, 0.48, 0], [0.12, 0.08, 0], [-0.12, 0.48, 0], [-0.12, 0.08, 0]].map(q => ({ x: c.x + q[0], y: q[1], z: c.z + q[2] }));
		bounds[c.id] = { min: { x: c.x - 0.5, y: 0, z: c.z - 0.15 }, max: { x: c.x + 0.5, y: 1.8, z: c.z + 0.25 }, ...(R.chance(0.85) ? { points: p, bones: [[0, 1], [1, 2], [2, 3], [2, 4], [4, 5], [2, 6], [6, 7], [0, 8], [8, 9], [0, 10], [10, 11]] } : {}) };
		if (!c.hidden) mesh(c.id, new THREE.CapsuleGeometry(0.25, 1.3, 4, 10), THREE.FrontSide, true, R.chance(0.9), m => m.position.set(c.x, 0.9, c.z));
	}
	for (let k = 0; k < R.int(1, 5); k += 1) { const id = "o" + k; objects.push({ id, renderer: "cube", x: 0, z: 0 }); mesh(id, R.pick([new THREE.BoxGeometry(1, 1, 1), new THREE.SphereGeometry(0.5, 10, 8), new THREE.PlaneGeometry(1, 1)]), R.pick([THREE.FrontSide, THREE.FrontSide, THREE.DoubleSide]), R.chance(0.8), true, m => { m.position.set(round(-2.5, 2.5), round(0, 2), round(-2, 2.5)); m.rotation.set(round(-1, 1), round(-3, 3), 0); m.scale.set(round(0.2, 2), round(0.2, 2), round(0.2, 2)); }); }
	if (R.chance(0.7)) mesh(null, new THREE.PlaneGeometry(20, 20), THREE.FrontSide, false, true, m => { m.rotation.x = -Math.PI / 2; });
	const key = { x: round(-6, 6), y: round(2, 8), z: round(-6, 6), intensity: 2 };
	const put = (id, light, at, to, spec) => { light.position.set(...at); if (light.target) { light.target.position.set(...to); scene.add(light.target); light.target.updateMatrixWorld(true); } if (id) { light.userData.sceneObjectId = id; light.userData.sceneLight = true; if (spec.found === false) light.userData.aimFound = false; } scene.add(light); light.updateMatrixWorld(true); lamps.push({ id: id ?? "key", at, to, intensity: light.intensity, casts: light.castShadow, ...spec }); };
	const box = (light, half, far) => { const c = light.shadow.camera; c.left = c.bottom = -half; c.right = c.top = half; c.near = 0.1; c.far = far; c.updateProjectionMatrix(); return { near: 0.1, far, left: -half, right: half, bottom: -half, top: half }; };
	{ const l = new THREE.DirectionalLight("#ffffff", 2); l.castShadow = true; const half = R.pick([1.5, 4, 10]), far = R.pick([6, 25]); put(null, l, [key.x, key.y, key.z], [0, 0, 0], { type: "directional", end: 0, shadow: box(l, half, far) }); }
	for (let k = 0; k < R.int(0, 11); k += 1) {
		const id = "lamp" + k, type = R.pick(["point", "spot", "directional"]), at = [round(-3, 3), round(0.2, 4), round(-3, 3)], to = [round(-1, 1), round(0, 1.5), round(-1, 1)], power = R.pick([0, 5, 20, 20]), range = R.pick([0, 0, round(1, 5)]), casts = R.chance(0.7), found = R.chance(0.9); objects.push({ id, renderer: "light", x: 0, z: 0 }); if (R.chance(0.1)) continue;
		const l = type === "point" ? new THREE.PointLight("#ffffff", power, range) : type === "spot" ? new THREE.SpotLight("#ffffff", power, range, round(0.1, 1.2), 0.3) : new THREE.DirectionalLight("#ffffff", power); l.castShadow = casts; let shadow = null;
		if (type === "directional") shadow = box(l, 10, 30); else { l.shadow.camera.near = 0.03; l.shadow.camera.far = 40; l.shadow.camera.updateProjectionMatrix(); shadow = { near: 0.03, far: type === "spot" ? range || 40 : 40 }; }
		put(id, l, at, to, { type, end: type === "directional" ? 0 : range, shadow, found, ...(type === "spot" ? { angle: l.angle } : {}) });
	}
	const size = R.pick([[96, 54], [160, 90], [64, 80]]), image = picture(...size), state = { objects, characters, frame: 4, camera: { position: { x: round(-4, 4), y: round(0.6, 2.5), z: round(3, 6) }, lookAt: { x: round(-0.5, 0.5), y: 1, z: 0 }, focalMm: R.pick([24, 35, 50, 100]) }, filmback: { sensorId: "fullFrame", aspectRatio: 16 / 9 }, stage: { keyLight: key, lighting: R.pick([null, { preset: "dusk" }, { preset: "night", ao: 0.4 }]) } };
	setStageScene(R.chance(0.95) ? scene : null); const ports = { bounds: ({ entity }) => bounds[entity.id], renderFrameBuffer: () => image }, ids = R.pick([[], ["char-1"], ["char-1", "char-2"], ["o0"]]), drawn = R.chance(0.99);
	const view = new THREE.PerspectiveCamera((focalMmToFov(state.camera.focalMm, "fullFrame", size[0] / size[1]) * 180) / Math.PI, size[0] / size[1], 0.01, 10000); view.position.set(...Object.values(state.camera.position)); view.lookAt(...Object.values(state.camera.lookAt)); view.updateMatrixWorld(true);
	const first = characters[0], b = bounds[first.id], others = scene.children.filter(m => m.isMesh && m.userData.characterPick !== first.id), mask = b.bones ? Facts.bodyMask(b.bones, b.points, { camera: view, width: size[0], height: size[1] }, others) : null, answer = Check.lightingChecks(ids, state, ports);
	out.cases.push({ state: copy(state), bounds, bodies, lamps, ids, image: { data: Buffer.from(image.data).toString("base64"), width: image.width, height: image.height }, mask: mask ? Array.from(mask.keys()).filter(j => mask[j]) : null, told: answer.subjects.some(s => "lights" in s) || answer.lightsNotDrawn != null || answer.aimNotFound != null, want: copy(answer) });
}
for (let i = 0; i < 40; i += 1) { const image = picture(48, 30), boxes = Array.from({ length: 3 }, (_, k) => { const x0 = R.int(0, 47), y0 = R.int(0, 29); return R.pick([{ id: "b" + k, x0, y0, x1: R.int(x0 - 1, 47), y1: R.int(y0, 29) }, { id: "b" + k, x0: 0, y0: 0, x1: 47, y1: 29 }, { id: "b" + k }, { id: "b" + k, x0, y0, x1: Math.min(47, x0 + 9), y1: Math.min(29, y0 + 9) }]); }), r = Check.frameLighting(image, boxes); out.frames.push([{ data: Buffer.from(image.data).toString("base64"), width: 48, height: 30 }, boxes, r, Check.underFloor({ ...r, subjects: r.subjects.map((s, k) => ({ ...s, luma: k ? s.around : 17 })) })]); }
fs.writeFileSync(process.argv[3], JSON.stringify(out)); const rows = out.cases.flatMap(c => c.want.subjects.flatMap(s => s.lights ?? [])), why = k => rows.filter(r => r.why === k).length;
console.log(`[ref] exposure: ${out.cases.length} scenes, ${rows.length} lamps on people (${rows.filter(r => r.shadow).length} with something in the way; none reached: ${["off", "range", "cone", "shadow"].map(k => k + " " + why(k)).join(", ")}), ${out.cases.filter(c => c.want.subjects.some(s => s.luma != null)).length} with a body's own brightness, ${out.frames.length} frames`);
