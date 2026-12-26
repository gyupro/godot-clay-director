// What CozyClay draws for each thing: the corners of the six simple shapes, cards, model files stood up, sculpts with repeats, and where the whole tree stands.
//   node ref_nodes.mjs <src> <out.json>      The model files are written here, by hand: no asset is needed.      License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { createRequire } from "node:module"; import { pathToFileURL } from "node:url"; import { rand } from "./rand.mjs"; import { useCsg } from "./csg.mjs"; import { modelFiles } from "./files.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, f)).href);
useCsg(src);
const THREE = await import(pathToFileURL(createRequire(path.join(src, "scene-objects.js")).resolve("three").replace("three.cjs", "three.module.js")).href);
const S = await load("scene-objects.js"), T = await load("object-travel.js"), M = await load("scene-mesh.js"), G = await load("sculpt-geometry.js"), Rc = await load("sculpt-recipe.js"), { cloneMeshGraph } = await load("mesh-graph-clone.js"), { decodeObjText } = M;
const three = f => import(pathToFileURL(path.join(path.dirname(createRequire(path.join(src, "x.js")).resolve("three")), "../examples/jsm", f)).href), { GLTFLoader } = await three("loaders/GLTFLoader.js"), { OBJLoader } = await three("loaders/OBJLoader.js"), { FBXLoader } = await three("loaders/FBXLoader.js");
const R = rand(90210), out = { shapes: {}, cards: [], files: [], models: [], sculpts: [], trees: [] }, copy = v => JSON.parse(JSON.stringify(v ?? null)), list = a => Array.from(a, v => Math.round(v * 1e7) / 1e7);

// --- the simple shapes, as props.jsx places them -------------------------------------------------------------------------
const drawn = (geometry, at, turn = 0) => { geometry.applyMatrix4(new THREE.Matrix4().compose(new THREE.Vector3(...at), new THREE.Quaternion().setFromEuler(new THREE.Euler(turn, 0, 0)), new THREE.Vector3(1, 1, 1))); return { pos: list(geometry.attributes.position.array), nor: list(geometry.attributes.normal.array), idx: Array.from(geometry.index.array) }; };
const jsx = fs.readFileSync(path.join(src, "props.jsx"), "utf8"), said = kind => jsx.slice(jsx.indexOf(`if (kind === "${kind}")`)).match(/position=\{\[([^\]]+)\]\}([^>]*)>\s*<(\w+)Geometry args=\{\[([^\]]+)\]\}/), numbers = s => s.split(",").map(Number);
for (const kind of ["sphere", "capsule", "cylinder", "cone", "plane"]) { const [, at, more, name, args] = said(kind); out.shapes[kind] = drawn(new THREE[name[0].toUpperCase() + name.slice(1) + "Geometry"](...numbers(args)), numbers(at), more.includes("rotation") ? -Math.PI / 2 : 0); }
out.shapes.cube = drawn(new THREE.BoxGeometry(1, 1, 1), [0, 0.5, 0]);
for (let i = 0; i < 8; i += 1) { const o = S.normalizeSceneObject({ id: "c" + i, renderer: "cutout", assetId: "p", height: R.round(0.2, 4), aspect: R.round(0.3, 3), stretch: R.pick([1, 1.5]) }); out.cards.push([copy(o), drawn(new THREE.PlaneGeometry(o.footprint.width, o.height), [0, o.height / 2, 0])]); }

// --- model files ---------------------------------------------------------------------------------------------------------
const files = modelFiles(THREE);
console.warn = () => {};
const parse = async (b, type) => { const a = b.buffer.slice(b.byteOffset, b.byteOffset + b.length); return type === "model/obj" ? new OBJLoader().parse(decodeObjText(b)) : type === "model/fbx" ? new FBXLoader().parse(a, "") : (await new GLTFLoader().parseAsync(a, "")).scene; };
// the original's own function that stands a model up: it is in a .jsx file, so its text is taken from there
const text = fs.readFileSync(path.join(src, "imported-mesh.jsx"), "utf8"), from = text.indexOf("function instantiateMesh"), instantiateMesh = new Function("THREE", "cloneMeshGraph", text.slice(from, text.indexOf("\n}\n", from) + 3) + "return instantiateMesh;")(THREE, cloneMeshGraph);
for (const [name, bytes] of Object.entries(files)) {
	let want; try { const r = await M.importMeshFile({ name, type: "", size: bytes.length, arrayBuffer: async () => bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.length) }); want = { type: r.asset.type, height: r.height, footprint: r.footprint, id: r.asset.id }; } catch (e) { want = { error: e.message }; }
	out.files.push([name, bytes.toString("base64"), want]); if (want.error) continue;
	for (const height of [want.height, 2.4]) {
		const root = instantiateMesh(await parse(bytes, want.type), { height, color: "#4a7bd9", clay: false }); root.updateMatrixWorld(true); const box = new THREE.Box3().setFromObject(root), seen = []; const p = new THREE.Vector3();
		root.traverse(n => { if (!n.isMesh) return; const a = n.geometry.attributes.position; for (let i = 0; i < a.count; i += 1) { n.isSkinnedMesh ? n.getVertexPosition(i, p) : p.fromBufferAttribute(a, i); seen.push(p.clone().applyMatrix4(n.matrixWorld).toArray().map(v => Math.round(v * 1e6) / 1e6)); } });
		out.models.push({ name, height, box: [box.min.toArray(), box.max.toArray()], corners: [...new Set(seen.map(v => v.map(x => (x + 0).toFixed(5)).join(" ")))].sort() });
	}
}

// --- sculpts: each drawn part of a recipe with its copies ------------------------------------------------------------------
const spec = (id, shape, more) => ({ id, shape, size: [R.round(0.1, 1), R.round(0.1, 1), R.round(0.1, 1)], position: [R.round(-0.5, 0.5), R.round(0, 1), R.round(-0.5, 0.5)], rotation: [R.round(-90, 90), R.round(-180, 180), 0], ...more });
const repeat = () => ({ count: R.int(2, 6), step: [R.round(-0.4, 0.4), 0.1, 0], ...R.some({ turn: () => [0, R.round(-60, 60), 10], pivot: () => [R.round(-1, 1), 0, 0], jitter: () => ({ position: 0.03, rotation: 12, scale: 0.2, seed: R.pick([4, "nest"]) }) }, 0.6) });
const kinds = { box: { roundness: 0.3 }, blob: { roundness: 0.6 }, cylinder: { taper: -0.4 }, torus: { size: [0.8, 0.6, 0.2] }, frame: { size: [0.9, 1.1, 0.3], border: 0.05 }, lathe: { profile: [[1, 0], [0.4, 0.5], [0.8, 1]] }, tube: { path: [[-0.4, -0.5, 0], [0.4, 0, 0.3], [-0.2, 0.5, 0]], thickness: 0.05, size: [0.6, 0.8, 0.5] }, extrude: { outline: [[-0.5, -0.5], [0.5, -0.5], [0.2, 0.5], [-0.3, 0.4]] }, loft: { sections: [{ y: 0, points: [[-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5]] }, { y: 1, points: [[-0.2, -0.2], [0.2, -0.2], [0.2, 0.2], [-0.2, 0.2]] }] }, convex: { seed: 5, facetCount: 12 } };
for (const [shape, more] of Object.entries(kinds)) for (const style of [{}, { repeat: repeat() }, { repeat: repeat(), mirror: true, gradient: { color: "#ffcc00" }, material: "wood" }]) {
	const raw = { parts: [spec(shape, shape, { ...more, ...style, color: "#8844cc" })] }, r = Rc.normalizeSculptRecipe(raw); if (r.ok === false || r.error) throw new Error(shape + ": " + (r.error ?? ""));
	const recipe = r.recipe ?? r, group = G.buildSculptGroup(recipe); group.updateMatrixWorld(true);
	out.sculpts.push([copy(recipe), group.children.map(n => { const g = n.geometry, a = g.attributes, step = Math.max(1, Math.floor(a.position.count / 40)), at = []; for (let i = 0; i < a.position.count; i += step) at.push([i, a.position.getX(i), a.position.getY(i), a.position.getZ(i), a.normal.getX(i), a.normal.getY(i), a.normal.getZ(i), ...(a.color ? [a.color.getX(i), a.color.getY(i), a.color.getZ(i)] : [])]); g.computeBoundingBox(); return { id: n.name, corners: a.position.count, triangles: (g.index ? g.index.count : a.position.count) / 3, box: [g.boundingBox.min.toArray(), g.boundingBox.max.toArray()], at, matrix: n.matrixWorld.toArray(), shadow: n.castShadow }; })]);
}

// --- a tree of things on the stage: where each group of props.jsx stands, and whether it is seen -----------------------------
const way = () => ({ points: Array.from({ length: R.int(2, 5) }, (_, i) => ({ x: R.round(-6, 6), y: R.round(0, 2), z: i + R.round(-1, 1) })), speed: R.pick([0, 1.5]), marks: R.pick([[], [{ t: 0.4, bank: 30, pitch: -10 }]]) }), KINDS = ["cube", "sphere", "capsule", "cylinder", "cone", "plane", "empty", "light", "effect", "cutout", "mesh", "sculpt"];
for (let i = 0; i < 40; i += 1) {
	const objects = Array.from({ length: 12 }, (_, k) => S.normalizeSceneObject({ id: "t" + k, renderer: KINDS[(k + i) % 12], name: "T" + k, x: R.round(-5, 5), y: R.round(0, 2), z: R.round(-5, 5), rot: R.round(-180, 180), rotX: R.pick([0, R.round(-90, 90)]), rotZ: R.pick([0, R.round(-90, 90)]), scaleX: R.pick([1, R.round(0.2, 3)]), scaleY: R.pick([1, R.round(0.2, 3)]), scaleZ: R.pick([1, R.round(0.2, 3)]), assetId: "none", height: 1.3, aspect: 0.7, footprint: { width: 0.8, depth: 0.6 }, recipe: { parts: [{ id: "a", shape: "box", size: [1, 1, 1], position: [0, 0.5, 0] }] }, hidden: R.chance(0.12), ...(R.chance(0.2) ? { path: way() } : {}), ...(k && R.chance(0.6) ? { parent: "t" + R.int(0, k - 1) } : {}), ...(R.chance(0.15) ? { opacity: 0.4 } : {}) })), take = { frameCount: 96, fps: 24 }, frames = [0, 37, 95];
	out.trees.push([copy(objects), take, frames.map(frame => { const shown = T.sceneObjectsAt(objects, frame, take); return shown.map(o => { const travelled = T.sceneObjectTravelMatrixAt(objects, o.id, frame, take), g = new THREE.Group(), a = objects.find(b => b.id === o.id); if (travelled) travelled.decompose(g.position, g.quaternion, g.scale); else { g.position.set(a.x, a.y ?? 0, a.z); g.rotation.set((a.rotX ?? 0) * Math.PI / 180, a.rot * Math.PI / 180, (a.rotZ ?? 0) * Math.PI / 180); g.scale.set(a.scaleX ?? 1, a.scaleY ?? 1, a.scaleZ ?? 1); } g.updateMatrixWorld(true); return [o.id, !S.isEffectivelyHidden(o, objects, []) && T.trackShown(o.id, frame, take, objects), list(g.matrixWorld.toArray())]; }); })]);
}
fs.writeFileSync(process.argv[3], JSON.stringify(out));
console.log(`[ref] nodes: ${Object.keys(out.shapes).length} shapes, ${out.cards.length} cards, ${out.files.length} files (${out.files.filter(f => f[2].error).length} refused), ${out.models.length} models stood up, ${out.sculpts.length} sculpts, ${out.trees.length} trees of 12 at 3 frames; ${(fs.statSync(process.argv[3]).size / 1e6).toFixed(1)} MB`);
