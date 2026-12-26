// tests/effects_parity.mjs — the expected values for tests/test_effects.gd, computed by CozyClay's own effects code.
// License: AGPL-3.0-or-later (godot_clay).
//   node tests/effects_parity.mjs              write out/test/effects_cases.json, then run tests/test_effects.gd on it (headless)
//   node tests/effects_parity.mjs make <json>  only write the cases
// Env: COZYCLAY = the cozyclay package folder (default <npm root -g>/cozyclay), GODOT = Godot 4 binary (default "godot").
// CozyClay's src/effects (simulate.js, emitter.js, effect-record.js, effect-meshes.js) is imported READ-ONLY and runs unchanged
// in Node. Two things are swapped by a module hook: `three` is resolved to out/npm/node_modules/three (npm install three@0.187
// into out/npm), and ../object-travel.js (the scene's object tracks: level / shown / travel matrix) is replaced by a stub that
// says level 1, shown, and takes the emitter's pose from scene.take.pose(id, frame) when there is one (else the record's own
// x/y/z/rotX/rot/rotZ, which is what the real module falls back to for a plain record).
import fs from "node:fs";
import path from "node:path";
import { execSync, spawnSync } from "node:child_process";
import { register } from "node:module";
import { fileURLToPath, pathToFileURL } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, "..");
let CC = process.env.COZYCLAY;
if (!CC) { try { CC = path.join(execSync("npm root -g", { encoding: "utf8" }).trim(), "cozyclay"); } catch { /* below */ } }
if (!CC || !fs.existsSync(`${CC}/src/effects/simulate.js`)) { console.error(`cozyclay not found (COZYCLAY=${CC})`); process.exit(2); }
const threeUrl = pathToFileURL(path.join(root, "out/npm/node_modules/three/build/three.module.js")).href;
if (!fs.existsSync(fileURLToPath(threeUrl))) { console.error("three not found: cd out/npm && npm install three@0.187"); process.exit(2); }

const stub = `
export const trackLevel = () => 1;
export const trackShown = () => true;
export function sceneObjectTravelMatrixAt(lookup, id, frame, take) {
	const pose = take && take.pose ? take.pose(id, frame) : null;
	if (!pose) return null;
	return { decompose(p, q) { p.set(pose.p[0], pose.p[1], pose.p[2]); q.set(pose.q[0], pose.q[1], pose.q[2], pose.q[3]); } };
}`;
const hooks = `
export async function resolve(specifier, context, next) {
	if (specifier === "three") return { url: ${JSON.stringify(threeUrl)}, shortCircuit: true };
	if (specifier.endsWith("/object-travel.js") && (context.parentURL || "").includes("/effects/")) return { url: "data:text/javascript," + encodeURIComponent(${JSON.stringify(stub)}), shortCircuit: true };
	return next(specifier, context);
}`;
register(`data:text/javascript,${encodeURIComponent(hooks)}`, import.meta.url);

const imp = (f) => import(pathToFileURL(`${CC}/src/${f}`).href);
const sim = await imp("effects/simulate.js"), rec = await imp("effects/effect-record.js"), meshes = await imp("effects/effect-meshes.js");
const THREE = await import(threeUrl);

// ---- the records ------------------------------------------------------------------------------------------------------
const E = (id, effect, extra = {}) => ({ id, renderer: "effect", effect, ...extra });
const presetRecords = Object.keys(rec.EFFECT_PRESETS).map((p, i) => E(`fx_${p}`, { preset: p, seed: 3 + i }, { x: 0.5 * i, y: 0.8 + 0.1 * i, z: -0.3 * i, rotX: 5 * i, rot: 20 * i, rotZ: -4 * i }));
const moving = (r, i) => ({ ...r, move: { vx: 0.9 + 0.3 * i, vz: -0.5 + 0.4 * i, amp: 0.3 + 0.1 * i, drx: 1.2 * (i - 1), dry: 5 + 3 * i, drz: -0.8 * i } });
const scenarios = [
	...presetRecords.map((r) => ({ name: `preset ${r.effect.preset} (static)`, fps: 24, records: [r], frames: [0, 3, 30, 61.5, 150] })),
	{ name: "moving emitters (stream splitting, rotation)", fps: 24, move: true, frames: [10, 40, 77.25, 120],
		records: [E("m_smoke", { preset: "smoke" }, { x: 1, y: 1, z: 0 }), E("m_exhale", { preset: "exhale", seed: 9 }, { x: 0, y: 1.4, z: 0.5, rot: 40 }),
			E("m_fire", { preset: "fire" }, { x: -1, y: 0.2, z: 0 }), E("m_sparks", { preset: "sparks", rate: 400 }, { x: 0, y: 0.5, z: -1, rotZ: 20 }),
			E("m_trail", { preset: "trail", width: 0.6, life: 0.8 }, { x: 0, y: 1, z: 1 })].map(moving) },
	{ name: "two trails, one saturating the 512 quad cap", fps: 24, move: true, frames: [60, 200],
		records: [E("t_a", { preset: "trail", life: 12, width: 1, additive: true, color: "#33ccff" }, { x: 0, y: 1, z: 0 }), E("t_b", { preset: "trail", life: 1, seed: 5 }, { x: 1, y: 1, z: 1 })].map(moving) },
	{ name: "particle cap thinning (rain + snow + dust + smoke)", fps: 24, frames: [200, 300],
		records: [E("c_rain", { preset: "rain" }, { x: 0, y: 0, z: 0 }), E("c_snow", { preset: "snow" }, { x: 0, y: 0, z: 0 }),
			E("c_dust", { preset: "dust" }, { x: 1, y: 0, z: 0 }), E("c_smoke", { preset: "smoke", rate: 600, life: 6 }, { x: 0, y: 0.5, z: 0 })] },
	{ name: "edge cases (fps 30, odd values, unicode ids, hidden, negative frame)", fps: 30, move: true, frames: [-3, 0, 1, 45.5, 90],
		records: [E("연기 🔥", { preset: "fire", color: "#F80", additive: false, rate: 99999, size: -4 }, { x: 0.1, y: 0.4, z: 0 }),
			E("steam", { preset: "steam", wind: { x: 99, y: "0.5" }, area: [1, 2, 3], seed: 123456789.6, opacity: "0.9" }, { x: 0, y: 0, z: 0, rotX: 90 }),
			E("hid", { preset: "smoke" }, { hidden: true, x: 0, y: 1, z: 0 }),
			{ id: "nopreset", renderer: "effect", effect: { life: 0.5, color: "nope" }, x: 0, y: 1, z: 0 },
			E("snow_hi", { preset: "snow", seed: null, gravity: 2 }, { x: 0, y: 3, z: 0 }), { id: "noeffect", renderer: "effect", x: 0, y: 1, z: 0 },
			{ id: "other", renderer: "box", x: 0, y: 1, z: 0 }].map(moving) },
];

const normalizeCases = [
	{}, { preset: "fire" }, { preset: "nope", rate: 5 }, { preset: "rain", rate: 99999, life: 0, size: "0.5", grow: null, speed: true, spread: "x" },
	{ wind: { x: 30, y: -30 }, area: { z: 500 } }, { wind: 5, area: [1, 2, 3] }, { color: "#ABC" }, { color: "abcdef" }, { color: " #AaBbCc " }, { color: "#12345" }, { color: 7 },
	{ additive: "yes" }, { additive: true, preset: "smoke" }, { additive: false, preset: "fire" }, { seed: 2.5 }, { seed: -4 }, { seed: 1e12 }, { seed: "7" }, { seed: null },
	{ seed: "abc" }, { opacity: 2, gravity: -99, width: 11 }, { preset: "trail", width: 2.25, life: 12.5 },
];

// ---- the evaluations ----------------------------------------------------------------------------------------------------
const DEG = Math.PI / 180;
const poseFor = (rec0) => (id, frame) => {
	const r = rec0.get(id), m = r.move;
	const q = new THREE.Quaternion().setFromEuler(new THREE.Euler(((r.rotX ?? 0) + m.drx * frame) * DEG, ((r.rot ?? 0) + m.dry * frame) * DEG, ((r.rotZ ?? 0) + m.drz * frame) * DEG, "XYZ"));
	return { p: [(r.x ?? 0) + m.vx * frame / 24, (r.y ?? 0) + m.amp * Math.sin(0.11 * frame), (r.z ?? 0) + m.vz * frame / 24], q: [q.x, q.y, q.z, q.w] };
};
const num = (v) => (Number.isFinite(v) ? v : null);
const out = { presets: Object.keys(rec.EFFECT_PRESETS), cap: [sim.EFFECT_PARTICLE_CAP, sim.EFFECT_SEGMENT_CAP], normalize: [], scenarios: [] };
for (const c of normalizeCases) out.normalize.push({ in: c, out: rec.normalizeEffect(c) });
const atlas = meshes.createEffectMeshes();
out.atlas = Buffer.from(atlas.particles.material.uniforms.map.value.image.data).toString("base64");
atlas.dispose();

for (const sc of scenarios) {
	const records = sc.records.map((r) => (r.renderer === "effect" ? { ...r, effect: rec.normalizeEffect(r.effect) } : r));
	// records without an `effect` get normalizeEffect(undefined), as effectFields would
	const byId = new Map(sc.records.map((r) => [r.id, r]));
	const emIndex = new Map(records.filter((r) => r.renderer === "effect").map((r, i) => [r.id, i]));
	const scene = { lookup: new Map(), take: { fps: sc.fps, pose: sc.move ? poseFor(byId) : null }, hidden: new Set(records.filter((r) => r.hidden).map((r) => r.id)) };
	const entry = { name: sc.name, fps: sc.fps, move: !!sc.move, records: sc.records, expect: [] };
	for (const frame of sc.frames) {
		const particles = [], segments = [];
		const stats = sim.evaluateEffects(records, scene, frame, {
			particle: (p, em) => particles.push([p.x, p.y, p.z, p.size, p.angle, p.variant, p.additive ? 1 : 0, p.r, p.g, p.b, p.alpha, p.sx, p.sy, p.sz, emIndex.get(em.id), p.s, p.k, p.u]),
			segment: (sg, em) => segments.push([...sg.a0, ...sg.b0, ...sg.a1, ...sg.b1, sg.alpha0, sg.alpha1, ...em.rgb, em.effect.additive ? 1 : 0, emIndex.get(em.id)]),
		});
		const st = {};
		for (const [id, s] of stats) st[id] = { alive: s.alive, clamped: s.clamped, emitter: s.emitter, min: s.min.map(num), max: s.max.map(num) };
		entry.expect.push({ frame, stats: st, particles, segments });
	}
	out.scenarios.push(entry);
}
const target = process.argv[2] === "make" ? process.argv[3] : path.join(root, "out/test/effects_cases.json");
fs.mkdirSync(path.dirname(target), { recursive: true });
fs.writeFileSync(target, JSON.stringify(out));
const totalP = out.scenarios.reduce((n, s) => n + s.expect.reduce((m, e) => m + e.particles.length, 0), 0);
const totalS = out.scenarios.reduce((n, s) => n + s.expect.reduce((m, e) => m + e.segments.length, 0), 0);
console.log(`wrote ${target}: ${out.scenarios.length} scenarios, ${totalP} particles, ${totalS} ribbon quads, ${out.normalize.length} normalize cases`);
if (process.argv[2] !== "make") {
	const godot = process.env.GODOT || "godot";
	const r = spawnSync(godot, ["--headless", "--path", root, "-s", "res://tests/test_effects.gd", "--", `in=${target}`], { encoding: "utf8", timeout: 120000 });
	process.stdout.write(((r.stdout || "") + "\n" + (r.stderr || "")).split("\n").filter((l) => /^\[fx\]|SCRIPT ERROR|Parse Error|ERROR/.test(l)).join("\n") + "\n");
	process.exit(r.status || (/SCRIPT ERROR|Parse Error/.test(r.stdout + r.stderr) ? 1 : 0));
}
