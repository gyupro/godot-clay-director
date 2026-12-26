// CozyClay's drawn figures as three.js builds them: the parts of every look at rest, and the skin on the two rigs.   node ref_figure.mjs <src> <out.json>
// License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url"; import * as THREE from "../../out/ref/node_modules/three/build/three.module.js";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, f)).href), { LOOKS } = await load("lowvis/looks/index.js"), { JOINTS } = await load("lowvis/rig17.js"), { buildRigModel } = await load("rig-model.js");
const r = x => Math.round(x * 1e7) / 1e7, out = { looks: {}, models: [] };
/** What does not depend on how a flat face is cut into triangles: the corners, the area, the volume, the middle of the surface, and the normals' sum. */
function facts(pos, nor, index) {
	const P = i => new THREE.Vector3(pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2]), corners = new Map(); let area = 0, volume = 0; const mid = new THREE.Vector3(), out = new THREE.Vector3(); let face = 0;
	for (let t = 0; t < index.length; t += 3) {
		const [a, b, c] = [P(index[t]), P(index[t + 1]), P(index[t + 2])], n = b.clone().sub(a).cross(c.clone().sub(a)), s = n.length() / 2; area += s; volume += a.dot(b.clone().cross(c)) / 6; mid.addScaledVector(a.clone().add(b).add(c), s / 3);
		if (nor) for (let k = 0; k < 3; k++) { const m = new THREE.Vector3(nor[index[t + k] * 3], nor[index[t + k] * 3 + 1], nor[index[t + k] * 3 + 2]); face += m.dot(n) / 6; }
		if (s > 1e-12) for (const p of [a, b, c]) corners.set(p.toArray().map(x => Math.round(x * 1e5)).join(), p.toArray().map(r));
	}
	return { area: r(area), volume: r(volume), mid: mid.divideScalar(area || 1).toArray().map(r), facing: r(face), corners: [...corners.values()] };
}
for (const [name, make] of Object.entries(LOOKS)) {
	const body = make({}); body.object3D.updateMatrixWorld(true); const parts = [];
	body.object3D.traverse(node => {
		if (!node.isMesh) return;
		let top = node; while (top.parent && top.parent !== body.object3D) top = top.parent;
		const g = node.geometry.clone().applyMatrix4(node.matrixWorld), a = g.attributes, idx = g.index ? [...g.index.array] : [...Array(a.position.count).keys()], joint = body.object3D.children.indexOf(top), m = node.material;
		const col = a.color ? [Math.min(...a.color.array), Math.max(...a.color.array)].map(r) : null;
		parts.push({ joint: JOINTS[joint] ?? null, shown: node.visible, hand: node.userData.hand ?? null, colour: "#" + m.color.getHexString(), roughness: m.roughness ?? null, tones: col, ...facts(a.position.array, a.normal?.array, idx) });
	});
	const lines = []; body.object3D.traverse(node => { if (node.isLineSegments) { let top = node; while (top.parent !== body.object3D) top = top.parent; const p = node.geometry.clone().applyMatrix4(node.matrixWorld).attributes.position; let length = 0; for (let i = 0; i + 1 < p.count; i += 2) length += new THREE.Vector3().fromBufferAttribute(p, i).distanceTo(new THREE.Vector3().fromBufferAttribute(p, i + 1)); lines.push({ joint: JOINTS[body.object3D.children.indexOf(top)], n: p.count / 2, length: r(length) }); } });
	out.looks[name] = { parts, lines };
}
for (const rig of ["x-bot-tpose", "y-bot-tpose"]) for (const look of ["cube", "block", "box", "capsule", "man", "woman"]) {
	const root = buildRigModel(rig, look), meshes = {};
	root.traverse(node => { if (!node.isSkinnedMesh) return; const a = node.geometry.attributes, by = {}; for (let i = 0; i < a.position.count; i += 3) (by[node.skeleton.bones[a.skinIndex.getX(i)].name.replace("mixamorig", "")] ??= []).push(i, i + 1, i + 2);
		meshes[node.name] = Object.fromEntries(Object.entries(by).map(([bone, idx]) => { const f = facts(Float32Array.from(a.position.array, x => x / 100), a.normal.array, idx), box = [0, 1, 2].map(k => [Math.min(...f.corners.map(c => c[k])), Math.max(...f.corners.map(c => c[k]))]); return [bone, { area: f.area, mid: f.mid, box }]; })); });
	out.models.push({ rig, look, meshes });
}
fs.writeFileSync(process.argv[3], JSON.stringify(out)); console.log(`[ref] figure: ${Object.values(out.looks).map(l => l.parts.length).join("+")} parts of ${Object.keys(out.looks).length} looks, ${out.models.length} skins`);
