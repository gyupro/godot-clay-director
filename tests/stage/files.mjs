// Model files written by hand, so that no asset is needed: GLB (plain, turned, tall, tiny, skinned, with an extension), OBJ, FBX, and broken ones.      License: AGPL-3.0-or-later (godot_clay).
import { Buffer } from "node:buffer";
export function modelFiles(THREE) {
const pad = (b, n, fill) => Buffer.concat([b, Buffer.alloc((n - (b.length % n)) % n, fill)]);
function glb(json, bin) { const j = pad(Buffer.from(JSON.stringify(json)), 4, 0x20), b = pad(bin, 4, 0), head = Buffer.alloc(12), c = (n, k) => { const h = Buffer.alloc(8); h.writeUInt32LE(n, 0); h.writeUInt32LE(k, 4); return h; }; head.writeUInt32LE(0x46546c67, 0); head.writeUInt32LE(2, 4); head.writeUInt32LE(28 + j.length + b.length, 8); return Buffer.concat([head, c(j.length, 0x4e4f534a), j, c(b.length, 0x004e4942), b]); }
function boxGlb({ size = [1, 2, 0.5], shift = [0.3, 0.7, 0], nodes, skin = false, more = {} }) {
	const g = new THREE.BoxGeometry(...size); g.translate(...shift); const pos = g.attributes.position.array, nor = g.attributes.normal.array, idx = new Uint16Array(g.index.array), n = pos.length / 3, parts = [pos, nor, idx], min = [0, 1, 2].map(k => Math.min(...pos.filter((_, i) => i % 3 === k))), max = [0, 1, 2].map(k => Math.max(...pos.filter((_, i) => i % 3 === k)));
	const acc = [{ bufferView: 0, componentType: 5126, count: n, type: "VEC3", min: [...min].map(Math.fround), max: [...max].map(Math.fround) }, { bufferView: 1, componentType: 5126, count: n, type: "VEC3" }, { bufferView: 2, componentType: 5123, count: idx.length, type: "SCALAR" }], attributes = { POSITION: 0, NORMAL: 1 }, json = { asset: { version: "2.0" }, scene: 0, scenes: [{ nodes: nodes.roots }], nodes: nodes.list, materials: [{ pbrMetallicRoughness: { baseColorFactor: [0.8, 0.2, 0.1, 1], metallicFactor: 0.2, roughnessFactor: 0.6 } }], ...more };
	if (skin) {
		// the lower half hangs on the first joint, the upper half on the second, which is bent
		const joints = new Uint8Array(n * 4), weights = new Float32Array(n * 4), bind = new Float32Array(32); for (let i = 0; i < n; i += 1) { const up = pos[i * 3 + 1] > shift[1]; joints[i * 4] = up ? 1 : 0; weights[i * 4] = 1; } new THREE.Matrix4().toArray(bind, 0); new THREE.Matrix4().makeTranslation(0, -shift[1], 0).toArray(bind, 16);
		parts.push(joints, weights, bind); acc.push({ bufferView: 3, componentType: 5121, count: n, type: "VEC4" }, { bufferView: 4, componentType: 5126, count: n, type: "VEC4" }, { bufferView: 5, componentType: 5126, count: 2, type: "MAT4" }); Object.assign(attributes, { JOINTS_0: 3, WEIGHTS_0: 4 }); json.skins = [{ joints: [1, 2], inverseBindMatrices: 5 }];
	}
	let at = 0; const views = [], bins = parts.map(p => { const b = pad(Buffer.from(p.buffer, p.byteOffset, p.byteLength), 4, 0); views.push({ buffer: 0, byteOffset: at, byteLength: p.byteLength }); at += b.length; return b; });
	return glb({ ...json, meshes: [{ primitives: [{ attributes, indices: 2, material: 0 }] }], accessors: acc, bufferViews: views, buffers: [{ byteLength: at }] }, Buffer.concat(bins));
}
const q = (x, y, z) => new THREE.Quaternion().setFromEuler(new THREE.Euler(x, y, z)).toArray(), fbx = (unit, up = 1) => `; FBX 7.4.0 project file
FBXHeaderExtension:  {
	FBXHeaderVersion: 1003
	FBXVersion: 7400
}
GlobalSettings:  {
	Version: 1000
	Properties70:  {
		P: "UpAxis", "int", "Integer", "",${up}
		P: "UpAxisSign", "int", "Integer", "",1
		P: "FrontAxis", "int", "Integer", "",${up === 1 ? 2 : 1}
		P: "FrontAxisSign", "int", "Integer", "",${up === 1 ? 1 : -1}
		P: "CoordAxis", "int", "Integer", "",0
		P: "CoordAxisSign", "int", "Integer", "",1
		P: "UnitScaleFactor", "double", "Number", "",${unit}
	}
}
Definitions:  {
	Version: 100
	Count: 2
	ObjectType: "Model" {
		Count: 1
	}
	ObjectType: "Geometry" {
		Count: 1
	}
}
Objects:  {
	Geometry: 100, "Geometry::box", "Mesh" {
		Vertices: *24 {
			a: 0,0,0,2,0,0,2,3,0,0,3,0,0,0,1,2,0,1,2,3,1,0,3,1
		}
		PolygonVertexIndex: *24 {
			a: 0,3,2,-2,4,5,6,-8,0,1,5,-5,3,7,6,-3,0,4,7,-4,1,2,6,-6
		}
		GeometryVersion: 124
	}
	Model: 200, "Model::box", "Mesh" {
		Version: 232
		Properties70:  {
			P: "Lcl Translation", "Lcl Translation", "", "A",1,0.5,0
			P: "Lcl Rotation", "Lcl Rotation", "", "A",0,30,0
			P: "Lcl Scaling", "Lcl Scaling", "", "A",1,1.5,1
		}
	}
}
Connections:  {
	C: "OO",200,0
	C: "OO",100,200
}
`;
const two = { roots: [0], list: [{ translation: [0.2, 0.1, 0], rotation: q(0, 0.6, 0.3), scale: [1, 1.5, 1], children: [1] }, { mesh: 0, translation: [0, 0.4, 0.3], rotation: q(0.5, 0, 0) }] }, plain = { roots: [0], list: [{ mesh: 0 }] };
const obj = "\uFEFF# a wedge, a five-cornered plate, corners counted from the end\nv 0 0 0\nv 2 0 0 1 0 0\nv 2 0 1\nv 0 0 1\nv 0 1.2 0\nv\t0 1.2 1\nvt 0 0\nvt 1 0\nvn 0 -1 0\nf 1/1/1 2/2/1 3 4\nf 1 5 2\nf 4 3 6\nf 1 4 6 5\nf -5 -1 -2\nf 2 5 6 3\nf 1 2 3 4 1\n";
return { "a.glb": boxGlb({ nodes: plain }), "turned.glb": boxGlb({ nodes: two }), "tall.glb": boxGlb({ size: [100, 180, 40], nodes: plain }), "tiny.glb": boxGlb({ size: [0.02, 0.04, 0.02], shift: [0, 0, 0], nodes: plain }), "man.glb": boxGlb({ nodes: { roots: [0, 1], list: [{ mesh: 0, skin: 0 }, { children: [2] }, { translation: [0, 0.7, 0], rotation: q(0, 0, -1.2) }] }, skin: true }),
	"packed.glb": boxGlb({ nodes: plain, more: { extensionsUsed: ["KHR_texture_basisu"] } }), "wedge.obj": Buffer.from(obj), "cm.fbx": Buffer.from(fbx(1)), "m.fbx": Buffer.from(fbx(100)), "inch.fbx": Buffer.from(fbx(2.54)), "zup.fbx": Buffer.from(fbx(1, 2)), "old.fbx": Buffer.from(fbx(1).replaceAll("7400", "6100")), "not.glb": Buffer.from(obj), "note.txt": Buffer.from("hello"), "empty.obj": Buffer.from("# nothing\n"), "flat.obj": Buffer.from("v 0 1 0\nv 1 1 0\nv 1 1 1\nf 1 2 3\n"), "bad.fbx": Buffer.from("no"), "renamed.obj": boxGlb({ nodes: two }), "broken.glb": boxGlb({ nodes: plain }).subarray(0, 60) };
}

/** A random sculpt made of what sets are made of: slabs, posts, a ring, a turned foot, a pane of glass, a bowl, now and then repeated or mirrored. */
export function sculpt(R) {
	const at = () => [R.round(-0.5, 0.5), R.round(0, 1), R.round(-0.5, 0.5)], shapes = {
		box: () => ({ size: [R.round(0.1, 1.2), R.round(0.04, 0.6), R.round(0.1, 1)] }), cylinder: () => ({ size: [0.1, R.round(0.3, 1), 0.1], taper: R.pick([0, -0.4]) }), sphere: () => ({ size: [0.4, 0.3, 0.4] }), torus: () => ({ size: [0.8, 0.6, 0.2] }), frame: () => ({ size: [0.9, 1.1, 0.2], border: 0.06 }),
		lathe: () => ({ size: [0.5, 0.5, 0.5], profile: [[1, 0], [0.4, 0.5], [0.8, 1]] }), extrude: () => ({ size: [0.7, 0.6, 0.3], outline: [[-0.5, -0.5], [0.5, -0.5], [0.2, 0.5], [-0.3, 0.4]] }) };
	const parts = Array.from({ length: R.int(1, 5) }, (_, i) => { const shape = R.pick(Object.keys(shapes)); return { id: "p" + i, shape, position: at(), rotation: R.chance(0.4) ? [R.round(-60, 60), R.round(-180, 180), 0] : [0, 0, 0], color: R.pick(["#8844cc", "#ffffff", "#c4b8a8", "#101010"]), ...(R.chance(0.35) ? { material: R.pick(["glass", "wood", "metal", "glass"]) } : {}), ...(R.chance(0.2) ? { finish: R.pick(["matte", "glossy"]) } : {}), ...(R.chance(0.2) ? { repeat: { count: R.int(2, 4), step: [0.3, 0.1, 0] } } : {}), ...(R.chance(0.15) ? { mirror: true } : {}), ...shapes[shape]() }; });
	return { parts };
}
