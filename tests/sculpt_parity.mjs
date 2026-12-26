// tests/sculpt_parity.mjs — numeric check of the GDScript sculpt builder (addons/godot_clay/look/clay_sculpt.gd) against CozyClay itself.
// License: AGPL-3.0-or-later (godot_clay).
//   node tests/sculpt_parity.mjs make <cases.json>   build every recipe below with CozyClay's buildSculptGroup (read-only import) and
//                                                    write the recipes + what came out (per part: transform, counts, box, area, volume, fingerprints)
//   node tests/sculpt_parity.mjs run                 make + run Godot headless (tests/test_sculpt.gd cases=...) + exit with its code
// Env: COZYCLAY = the cozyclay package folder (default: <npm root -g>/cozyclay; .clay.env is read for COZYCLAY and GODOT),
//      SCULPT_NPM = a folder with node_modules/three (0.187), three-bvh-csg, three-mesh-bvh (default: out/npm; npm install three@0.187
//      three-bvh-csg three-mesh-bvh there). The cozyclay package has no `three` next to it, so a loader hook points its imports there;
//      nothing under the cozyclay folder is modified.
import fs from "node:fs";
import path from "node:path";
import { execSync, spawnSync } from "node:child_process";
import { register } from "node:module";
import { fileURLToPath, pathToFileURL } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(here, "..");
const envFile = path.join(repo, ".clay.env");
const fromEnvFile = (name) => {
	try {
		const m = new RegExp(`:\\s*"\\$\\{${name}:=([^}]+)\\}"`).exec(fs.readFileSync(envFile, "utf8"));
		return m ? m[1] : undefined;
	} catch { return undefined; }
};
const CC = process.env.COZYCLAY || fromEnvFile("COZYCLAY") || path.join(execSync("npm root -g").toString().trim(), "cozyclay");
const NPM = process.env.SCULPT_NPM || path.join(repo, "out", "npm");
const [mode, casesPath] = process.argv.slice(2);

if (!fs.existsSync(`${CC}/src/sculpt-geometry.js`)) { console.error(`cozyclay not found (COZYCLAY=${CC})`); process.exit(2); }
if (!fs.existsSync(`${NPM}/node_modules/three/package.json`)) { console.error(`three not found in ${NPM}/node_modules (npm install three@0.187 three-bvh-csg three-mesh-bvh there)`); process.exit(2); }

// ----------------------------------------------------------------------------------------------- the recipes ---

const star = [];
for (let i = 0; i < 10; i += 1) {
	const a = (i / 10) * 2 * Math.PI, r = i % 2 ? 0.2 : 0.5;
	star.push([Math.round(Math.cos(a) * r * 1e4) / 1e4, Math.round(Math.sin(a) * r * 1e4) / 1e4]);
}

const CASES = [
	{ name: "basic", recipe: { parts: [
		{ id: "body", shape: "blob", size: [0.6, 0.8, 0.5], roundness: 0.5, taper: 0.3, color: "#d9a066" },
		{ id: "head", shape: "blob", size: [0.4, 0.4, 0.4], position: [0, 0.55, 0], parent: "body", roundness: 0.9, taper: -0.4, color: "#e8b88a" },
		{ id: "eye", shape: "blob", size: [0.06, 0.08, 0.05], position: [0.1, 0.05, 0.18], rotation: [10, 20, 30], parent: "head", mirror: true, color: "#222" },
		{ id: "crate", shape: "box", size: [0.3, 0.2, 0.25], roundness: 0.3, position: [0.6, -0.3, 0.1], rotation: [0, 45, 0], material: "wood", finish: "gloss" },
		{ id: "sharp", shape: "box", size: [0.2, 0.2, 0.2], roundness: 0, position: [-0.6, -0.3, 0] },
		{ id: "cone", shape: "cylinder", size: [0.3, 0.5, 0.2], taper: 0.5, position: [0, -0.9, 0] },
		{ id: "spike", shape: "cylinder", size: [0.2, 0.3, 0.2], taper: -1, position: [0.4, -0.9, 0] },
		{ id: "ring", shape: "torus", size: [0.5, 0.4, 0.1], position: [0, 1, 0], rotation: [20, 0, 0] },
		{ id: "pane", shape: "frame", size: [0.6, 0.5, 0.1], border: 0.08, position: [1, 0, 0], mirror: true },
		{ id: "pane2", shape: "frame", size: [0.4, 0.3, 0.05], position: [-1, 0, 0] },
	] } },
	{ name: "curved", recipe: { parts: [
		{ id: "vase", shape: "lathe", size: [0.4, 0.8, 0.4], profile: [[0.3, 0], [0.5, 0.2], [0.25, 0.6], [0.35, 0.75], [0.4, 1]], smooth: true },
		{ id: "cup", shape: "lathe", size: [0.3, 0.3, 0.2], position: [0.6, 0, 0], profile: [[0, 0], [0.5, 0], [0.5, 0.7], [0.45, 1]], smooth: false },
		{ id: "rope", shape: "tube", size: [1, 0.6, 0.4], position: [0, 0.8, 0], path: [[-0.5, -0.5, 0], [-0.2, 0.2, 0.3], [0.3, -0.2, -0.2], [0.5, 0.5, 0]], thickness: 0.06, taper: 0.5, mirror: true },
		{ id: "loop", shape: "tube", size: [1, 1, 0.6], position: [0, -0.9, 0], path: [[0.4, 0, 0], [0, 0.4, 0.2], [-0.4, 0, 0], [0, -0.4, -0.2]], thickness: 0.05, closed: true },
		{ id: "star", shape: "extrude", size: [0.6, 0.6, 0.1], position: [1, 0, 0], outline: star, roundness: 0.5 },
		{ id: "sign", shape: "extrude", size: [0.8, 0.5, 0.06], position: [-1, 0, 0], outline: [[-0.5, -0.3], [0.5, -0.3], [0.5, 0.3], [-0.5, 0.3]], holes: [[[-0.2, -0.1], [0.2, -0.1], [0.2, 0.1], [-0.2, 0.1]], [[0.3, -0.05], [0.4, 0.05], [0.3, 0.2]]], roundness: 0.2, mirror: true },
		{ id: "gable", shape: "extrude", size: [0.5, 0.4, 0.2], position: [0, 0, 1], outline: [[-0.5, -0.5], [0.5, -0.5], [0.5, 0], [0, 0.5], [-0.5, 0]], roundness: 0 },
	] } },
	{ name: "loft_convex", recipe: { parts: [
		{ id: "boat", shape: "loft", size: [0.8, 0.4, 0.3], sections: [{ y: 0, w: 0.2, d: 0.5, roundness: 0.5 }, { y: 0.5, w: 0.8, d: 0.9 }, { y: 1, w: 0.4, d: 0.6, x: 0.1 }], smooth: true, mirror: true, position: [0, 0, 0.5] },
		{ id: "loaf", shape: "loft", size: [0.6, 0.5, 0.4], position: [1, 0, 0], sections: [
			{ y: 0, points: [[-0.4, -0.3], [0.4, -0.3], [0.4, 0.3], [-0.4, 0.3]] },
			{ y: 0.5, points: [[-0.5, -0.4], [0.5, -0.4], [0.5, 0.4], [-0.5, 0.4]] },
			{ y: 1, points: [[-0.2, -0.1], [0.3, -0.2], [0.1, 0.3]] }], smooth: false },
		{ id: "wavy", shape: "loft", size: [0.5, 0.6, 0.5], position: [-1, 0, 0], sections: [
			{ y: 0, points: [[-0.4, -0.4], [0.4, -0.4], [0.45, 0], [0.4, 0.4], [-0.4, 0.4], [-0.45, 0]] },
			{ y: 1, w: 0.5, d: 0.5, roundness: 1 }], smooth: true },
		{ id: "rock", shape: "convex", size: [0.5, 0.4, 0.45], seed: 7, facetCount: 20, position: [0, 0, -1], mirror: true },
		{ id: "gem", shape: "convex", size: [0.4, 0.6, 0.4], position: [0.8, 0, -1], points: [[0, 0.5, 0], [0.3, 0.1, 0.05], [0.05, 0.1, 0.32], [-0.31, 0.12, 0], [-0.02, 0.08, -0.3], [0.01, -0.5, 0.02], [0.2, 0.15, -0.2]] },
		{ id: "pebble", shape: "convex", size: [0.3, 0.2, 0.3], position: [-0.8, 0, -1], points: [[0, 0.5, 0], [0.3, 0.1, 0.05], [0.05, 0.1, 0.32], [-0.31, 0.12, 0], [-0.02, 0.08, -0.3], [0.01, -0.5, 0.02]], facets: false },
	] } },
	{ name: "detail_colour", recipe: { parts: [
		{ id: "cloud", shape: "blob", size: [0.8, 0.5, 0.6], color: "#aab6ff", detail: { amount: 0.7, scale: 4, seed: 2 }, gradient: { color: "#ffffff", axis: "y", from: 0.2, to: 0.9 } },
		{ id: "puff", shape: "blob", size: [0.3, 0.3, 0.3], position: [0.6, 0.1, 0], parent: "cloud", color: "#ffd1dc", mirror: true, detail: { amount: 0.5, scale: 3 }, gradient: { color: "#ff6688", axis: "x", from: 0.3, to: 0.8 } },
		{ id: "lump", shape: "box", size: [0.4, 0.4, 0.4], roundness: 0.2, position: [0, -0.7, 0], detail: { amount: 0.5, scale: 3, seed: 9 } },
		{ id: "jar", shape: "cylinder", size: [0.3, 0.4, 0.3], position: [-0.8, 0, 0], color: "#33aa55", gradient: { color: "#ffeeaa", axis: "x", from: 0.3, to: 0.7 } },
		{ id: "mound", shape: "lathe", size: [0.5, 0.3, 0.5], position: [0, 0, 0.9], profile: [[0.5, 0], [0.4, 0.5], [0, 1]], detail: { amount: 0.4, scale: 3 } },
	] } },
	{ name: "scatter", recipe: { parts: [
		{ id: "grass", shape: "scatter", item: "blade", count: 160, size: [1, 0.3, 1], color: "#5a9a3a", gradient: { color: "#c8e070", axis: "y" } },
		{ id: "tufts", shape: "scatter", item: "tuft", count: 30, size: [1, 0.2, 1], position: [1.5, 0, 0], color: "#4a8a2a", seed: 4, mirror: true },
		{ id: "bloom", shape: "scatter", item: "flower", count: 25, size: [0.8, 0.5, 0.8], position: [0, 0, 1.5], color: "#ff88aa", seed: 2 },
		{ id: "crown", shape: "scatter", item: "leaf", count: 60, size: [0.6, 0.6, 0.6], position: [-1.5, 0.5, 0], spread: "shell", color: "#3a7a3a", seed: 5 },
		{ id: "gravel", shape: "scatter", item: "pebble", count: 50, size: [0.8, 0.1, 0.8], position: [0, 0, -1.5], color: "#888888" },
		{ id: "shellrock", shape: "scatter", item: "pebble", count: 40, size: [0.5, 0.5, 0.5], position: [1.5, 0.5, 1.5], spread: "shell", color: "#998877", seed: 6 },
		{ id: "sticks", shape: "scatter", item: "twig", count: 20, size: [0.9, 0.2, 0.9], position: [-1.5, 0, 1.5], color: "#7a5a3a", seed: 3 },
	] } },
	// the cutter case: CozyClay cuts the wall (three-bvh-csg); the GDScript port draws it whole and says so, so only the names are compared
	{ name: "cutters", numeric: false, recipe: { parts: [
		{ id: "wall", shape: "box", size: [1, 0.8, 0.1], roundness: 0, color: "#c9b79c" },
		{ id: "window", shape: "box", size: [0.3, 0.3, 0.3], position: [0.2, 0.05, 0], parent: "wall", op: "subtract" },
		{ id: "roof", shape: "blob", size: [0.5, 0.2, 0.3], position: [0, 0.6, 0] },
	] } },
];

// ------------------------------------------------------------------------------------------------- the dump ---

function geomStats(g) {
	const pos = g.getAttribute("position"), nor = g.getAttribute("normal"), col = g.getAttribute("color"), index = g.index;
	const n = pos.count;
	let min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
	const fp = [0, 0, 0, 0];
	for (let i = 0; i < n; i += 1) {
		const x = pos.getX(i), y = pos.getY(i), z = pos.getZ(i);
		min = [Math.min(min[0], x), Math.min(min[1], y), Math.min(min[2], z)];
		max = [Math.max(max[0], x), Math.max(max[1], y), Math.max(max[2], z)];
		fp[0] += Math.sin(7.31 * x + 11.17 * y + 5.53 * z + 0.3);
		fp[1] += Math.cos(3.91 * x - 9.07 * y + 13.3 * z + 1.1);
		if (nor) fp[2] += Math.sin(4.7 * nor.getX(i) + 6.1 * nor.getY(i) + 3.3 * nor.getZ(i) + 9.3 * x + 5.1 * y + 7.7 * z);
		if (col) fp[3] += Math.sin(11 * col.getX(i) + 7 * col.getY(i) + 5 * col.getZ(i) + 3 * x + 2 * y);
	}
	const tris = index ? index.count / 3 : n / 3;
	let area = 0, volume = 0;
	for (let t = 0; t < tris; t += 1) {
		const ids = [0, 1, 2].map((k) => (index ? index.getX(3 * t + k) : 3 * t + k));
		const [a, b, c] = ids.map((i) => [pos.getX(i), pos.getY(i), pos.getZ(i)]);
		const u = [b[0] - a[0], b[1] - a[1], b[2] - a[2]], v = [c[0] - a[0], c[1] - a[1], c[2] - a[2]];
		const cr = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
		area += Math.hypot(...cr) / 2;
		volume += (a[0] * (b[1] * c[2] - b[2] * c[1]) + a[1] * (b[2] * c[0] - b[0] * c[2]) + a[2] * (b[0] * c[1] - b[1] * c[0])) / 6;
	}
	return { verts: n, tris, min, max, area, volume, fp, hasNormal: !!nor, hasColor: !!col };
}

async function makeCases(out) {
	register("data:text/javascript," + encodeURIComponent(`
		const base = ${JSON.stringify(pathToFileURL(`${NPM}/index.mjs`).href)};
		export async function resolve(specifier, context, nextResolve) {
			if (specifier === "three" || specifier.startsWith("three/") || specifier === "three-bvh-csg" || specifier === "three-mesh-bvh") {
				return nextResolve(specifier, { ...context, parentURL: base });
			}
			return nextResolve(specifier, context);
		}`), import.meta.url);
	const imp = (f) => import(pathToFileURL(`${CC}/src/${f}`).href);
	const geo = await imp("sculpt-geometry.js"), rec = await imp("sculpt-recipe.js");
	const cases = [];
	for (const c of CASES) {
		const norm = rec.normalizeSculptRecipe(c.recipe);
		if (!norm.ok) throw new Error(`${c.name}: ${norm.error}`);
		const group = geo.buildSculptGroup(norm.recipe);
		const expect = group.children.map((mesh) => {
			mesh.updateMatrix();
			const entry = { id: mesh.name, shadow: mesh.castShadow, matrix: [...mesh.matrix.elements], instanced: !!mesh.isInstancedMesh, ...geomStats(mesh.geometry) };
			if (mesh.isInstancedMesh) {
				entry.count = mesh.count;
				entry.matrices = Array.from(mesh.instanceMatrix.array);
				entry.colors = mesh.instanceColor ? Array.from(mesh.instanceColor.array) : null;
				entry.bounds = { min: mesh.boundingBox.min.toArray(), max: mesh.boundingBox.max.toArray() };
			}
			return entry;
		});
		cases.push({ name: c.name, numeric: c.numeric !== false, recipe: c.recipe, expect });
		console.log(`[sculpt-parity] ${c.name}: ${expect.length} meshes, ${expect.reduce((s, e) => s + e.tris, 0)} triangles`);
	}
	fs.mkdirSync(path.dirname(out), { recursive: true });
	fs.writeFileSync(out, JSON.stringify({ cozyclay: JSON.parse(fs.readFileSync(`${CC}/package.json`, "utf8")).version, cases }));
}

if (mode === "make") {
	await makeCases(path.resolve(casesPath));
} else if (mode === "run") {
	const out = path.join(repo, "out", "test", "sculpt_cases.json");
	await makeCases(out);
	const godot = process.env.GODOT || fromEnvFile("GODOT") || "godot";
	const r = spawnSync(godot, ["--headless", "--path", repo, "-s", "res://tests/test_sculpt.gd", "--", `cases=${out}`], { stdio: "inherit", timeout: 600000 });
	process.exit(r.status ?? 1);
} else {
	console.error("usage: node tests/sculpt_parity.mjs make <cases.json> | run");
	process.exit(2);
}
