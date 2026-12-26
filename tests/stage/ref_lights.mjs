// The lamps, glows, shut-in lamps and the key light's shadow box of CozyClay itself, through its own place pass and real three.js lights.
//   node ref_lights.mjs <src> <out.json>      License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { createRequire } from "node:module"; import { pathToFileURL } from "node:url"; import { rand } from "./rand.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, f)).href);
const THREE = await import(pathToFileURL(createRequire(path.join(src, "scene-objects.js")).resolve("three").replace("three.cjs", "three.module.js")).href);
const S = await load("scene-objects.js"), L = await load("object-look.js"), P = await load("scene-light-place.js"), T = await load("object-travel.js"), B = await load("light-blockers.js"), F = await load("stage-shadow-fit.js");
const R = rand(5150), copy = v => JSON.parse(JSON.stringify(v ?? null)), r3 = v => v.toArray(), out = { lights: [], glows: [], picks: [], blocked: [], fits: [], spots: [] };
// the function that makes a record's three.js light is in a .jsx file: its text is taken from there
const text = fs.readFileSync(path.join(src, "scene-lights.jsx"), "utf8"), from = text.indexOf("function makeLight"), makeLight = new Function("THREE", "SHADOW_FAR", text.slice(from, text.indexOf("\n}\n", from) + 3) + "return makeLight;")(THREE, P.SHADOW_FAR);

const place = (g, o, m) => { if (m) m.decompose(g.position, g.quaternion, g.scale); else { g.position.set(o.x, o.y ?? 0, o.z); g.rotation.set((o.rotX ?? 0) * Math.PI / 180, (o.rot ?? 0) * Math.PI / 180, (o.rotZ ?? 0) * Math.PI / 180); g.scale.set(o.scaleX ?? 1, o.scaleY ?? 1, o.scaleZ ?? 1); } g.updateMatrixWorld(true); return g; };
const way = () => ({ points: Array.from({ length: R.int(2, 4) }, (_, i) => ({ x: R.round(-4, 4), y: R.round(0, 2), z: i * 1.5 })), speed: R.pick([0, 2]) }), turn = () => ({ rot: R.round(-180, 180), rotX: R.pick([0, R.round(-90, 90)]), rotZ: R.pick([0, R.round(-90, 90)]) }), spot = () => ({ x: R.round(-5, 5), y: R.round(0, 4), z: R.round(-5, 5) });
const lampOf = (id, more = {}) => S.normalizeSceneObject({ id, renderer: "light", name: "Lamp " + id, ...spot(), ...turn(), light: { type: R.pick(["point", "spot", "directional"]), ...R.some({ color: () => R.pick(["#ff8800", "#88aaff"]), intensity: () => R.round(0, 60), range: () => R.round(0.5, 20), angle: () => R.round(5, 80), softness: () => R.round(0, 1), shadow: () => R.chance(0.6), flicker: () => R.round(0, 1), aim: () => R.pick([null, spot(), { id: "aim" }, { id: "gone" }]) }, 0.6) }, ...more });

// --- 60 lamps, 100 frames each: some travel, some carry a glow, half are switched by a take ----------------------------------------
for (let i = 0; i < 60; i += 1) {
	const aim = S.normalizeSceneObject({ id: "aim", renderer: R.pick(["cube", "cone"]), ...spot(), ...turn(), scaleY: R.pick([1, 2.5]), ...(R.chance(0.4) ? { path: way() } : {}) }), o = lampOf("lamp" + i, R.chance(0.3) ? { path: way() } : R.chance(0.3) ? { scaleX: 2, scaleY: 0.5 } : {});
	const objects = [aim, o], lvl = R.chance(0.5) ? Array.from({ length: 100 }, () => R.round(0, 2)) : null, fps = R.pick([24, 30, 12]), take = { frameCount: 100, fps, ...(lvl ? { objectTracks: new Map([[o.id, { frameCount: 100, lvl }]]) } : {}) }, g = new THREE.Group(), a = new THREE.Group(), light = makeLight(o.light.type, o.light.shadow); g.add(light);
	const rows = []; for (let f = 0; f < 100; f += 1) {
		place(a, aim, T.sceneObjectTravelMatrixAt(objects, "aim", f, take)); place(g, o, T.sceneObjectTravelMatrixAt(objects, o.id, f, take));
		P.placeObjectLook(g, o, f, take, (id, v) => (id === "aim" ? v.set(0, aim.height / 2, 0).applyMatrix4(a.matrixWorld) : null));
		const cam = light.shadow.camera, sun = light.isDirectionalLight, row = { type: o.light.type, color: "#" + light.color.getHexString(), intensity: light.intensity };
		if (!sun) row.distance = light.distance; if (light.isSpotLight) { row.angle = light.angle; row.penumbra = light.penumbra; }
		if (!light.isPointLight) { row.found = light.userData.aimFound; row.target = r3(light.target.position); }
		// a spot's shadow camera takes its far plane from the light's range when it draws (SpotLightShadow.updateMatrices)
		if (light.castShadow) row.shadow = sun ? { near: cam.near, far: cam.far, half: cam.right, radius: light.shadow.radius, normalBias: light.shadow.normalBias } : { near: cam.near, far: light.isSpotLight ? light.distance || cam.far : cam.far };
		rows.push(row);
	}
	out.lights.push([copy(objects), { frameCount: 100, fps, ...(lvl ? { objects: { [o.id]: { frameCount: 100, lvl } } } : {}) }, rows]);
}

// --- glow ---------------------------------------------------------------------------------------------------------------------
for (let i = 0; i < 60; i += 1) {
	const kind = R.pick(["cube", "sphere", "cylinder", "light", "empty", "cutout"]), o = S.normalizeSceneObject({ id: "glow" + i, renderer: kind, ...spot(), ...turn(), assetId: "none", height: 1.3, aspect: 0.6, scaleX: R.round(0.1, 3), scaleY: R.round(0.1, 3), scaleZ: R.round(0.1, 3), glow: R.some({ color: () => R.pick(["#ff9a3c", "#3cffee"]), intensity: () => R.round(0, 20), halo: () => R.round(0, 4) }, 0.7), ...(kind === "light" ? { light: { flicker: 0.5 } } : {}) }), lvl = R.chance(0.4) ? Array.from({ length: 20 }, () => R.round(0, 2)) : null, take = { frameCount: 20, fps: 24, ...(lvl ? { objectTracks: new Map([[o.id, { frameCount: 20, lvl }]]) } : {}) };
	const g = place(new THREE.Group(), o), mesh = new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), new THREE.MeshStandardMaterial()); mesh.castShadow = true; g.add(mesh); const rows = [], c = new THREE.Color(), full = new THREE.Color();
	for (let f = 0; f < 20; f += 1) { P.placeObjectLook(g, o, f, take); g.updateMatrixWorld(true); const halo = g.children.find(n => n.isSprite), m = halo.matrixWorld.elements; c.copy(halo.material.color); full.set(o.glow.color); rows.push({ color: "#" + mesh.material.emissive.getHexString(), strength: mesh.material.emissiveIntensity, size: Math.hypot(m[0], m[1], m[2]), at: [m[12], m[13], m[14]], halo: c.r / full.r, seen: halo.visible, shadow: mesh.castShadow, tall: Math.hypot(m[4], m[5], m[6]) }); }
	out.glows.push([copy(o), { frameCount: 20, fps: 24, ...(lvl ? { objects: { [o.id]: { frameCount: 20, lvl } } } : {}) }, rows]);
}

// --- too many lamps, and lamps inside things ---------------------------------------------------------------------------------------
for (let i = 0; i < 40; i += 1) { const objects = Array.from({ length: R.int(0, 24) }, (_, k) => lampOf("l" + k, { hidden: R.chance(0.2) })), s = L.practicalShadows(objects); out.picks.push([copy(objects), { drawn: objects.filter(o => !o.hidden && !s.unlit.includes(o.id)).map(o => o.id), shadows: s.casting, left_out: s.unlit, shadowless: s.capped }]); }
for (let i = 0; i < 120; i += 1) {
	const solids = Array.from({ length: R.int(1, 5) }, (_, k) => S.normalizeSceneObject({ id: "s" + k, name: R.pick(["Pole", "A very long name of a lamp pole that goes on", "s" + k]), renderer: R.pick(["cube", "sphere", "capsule", "cylinder", "cone", "plane", "cutout", "mesh", "sculpt"]), ...spot(), ...turn(), scaleX: R.round(0.3, 3), scaleY: R.round(0.3, 3), scaleZ: R.round(0.3, 3), assetId: "none", height: R.round(0.5, 2), aspect: 0.8, footprint: { width: 0.8, depth: 0.7 }, recipe: { parts: [{ id: "a", shape: "box", size: [1, 1, 1], position: [0, 0.5, 0] }] }, hidden: R.chance(0.1), ...(R.chance(0.1) ? { glow: {} } : {}), ...(R.chance(0.1) ? { attach: { characterId: "x", bone: "head" } } : {}) }));
	const lamps = Array.from({ length: R.int(1, 6) }, (_, k) => { const o = R.pick(solids), p = new THREE.Vector3(R.round(-0.45, 0.45), R.round(0.02, 0.98) * (o.height || 1), R.round(-0.45, 0.45)).applyMatrix4(place(new THREE.Object3D(), o).matrixWorld); return lampOf("l" + k, { x: p.x, y: p.y, z: p.z, light: { type: R.pick(["point", "spot", "directional"]), shadow: R.chance(0.8) } }); }), objects = [...solids, ...lamps], result = { affectedIds: R.pick([[], ["s0"], ["l0", "l1"], objects.map(o => o.id)]), summary: "x", ...(R.chance(0.3) ? { warnings: [{ code: "OLD" }] } : {}) };
	out.blocked.push([copy(objects), copy(result), B.blockedLights(objects).map(p => [p.light.id, p.by.id]), copy(B.withLightWarnings(result, objects))]);
}

// --- the shadow box of the key light for 40 cameras ------------------------------------------------------------------------------------
for (let i = 0; i < 40; i += 1) {
	const scene = new THREE.Scene(), key = new THREE.DirectionalLight(), at = R.pick([[6, 9, 4], [R.round(-20, 20), R.round(0.5, 20), R.round(-20, 20)], [0, 12, 0]]), wide = R.pick([3, 12, 60, 200]), balls = Array.from({ length: R.int(1, 14) }, () => [R.round(-wide, wide), R.round(0, 3), R.round(-wide, wide), R.round(0.1, 3)]); key.position.set(...at); scene.add(key); key.castShadow = true; key.userData.shadowRadius = R.pick([1, 4.5, 8]); key.userData.shadowNormalBias = R.pick([0.02, 0.1]); F.followSet(key);
	for (const b of balls) { const g = new THREE.BufferGeometry(); g.boundingSphere = new THREE.Sphere(new THREE.Vector3(b[0], b[1], b[2]), b[3]); const m = new THREE.Mesh(g); m.castShadow = true; scene.add(m); }
	const cam = new THREE.PerspectiveCamera(R.round(15, 70), R.pick([16 / 9, 9 / 16, 1]), 0.05, R.pick([60, 100, 400])); cam.position.set(R.round(-wide, wide), R.round(0.3, 6), R.round(-wide, wide)); cam.lookAt(R.round(-5, 5), 1, R.round(-5, 5)); scene.updateMatrixWorld(true); cam.updateMatrixWorld(true);
	const c = key.shadow.camera, stamp = { left: c.left, near: c.near }; key.shadow.updateMatrices(key, cam); const same = c.left === stamp.left && c.near === stamp.near;
	out.fits.push([{ from: at, balls, camera: { world: cam.matrixWorld.toArray(), fov: cam.fov, aspect: cam.aspect, near: cam.near, far: cam.far }, radius: key.userData.shadowRadius, normalBias: key.userData.shadowNormalBias }, same ? {} : { left: c.left, right: c.right, bottom: c.bottom, top: c.top, near: c.near, far: c.far, radius: key.shadow.radius, normalBias: key.shadow.normalBias, bias: key.shadow.bias, half: (c.right - c.left) / 2 }]);
}

// --- what three.js makes of a lamp on a surface that faces it: brightness by distance and by angle off the cone's middle --------------------
const window3 = (d, cutoff) => { const f = 1 / Math.max(d * d, 0.01); return cutoff > 0 ? f * THREE.MathUtils.clamp(1 - (d / cutoff) ** 4, 0, 1) ** 2 : f; };
for (const [angle, softness] of [[30, 0.3], [12, 0], [60, 1], [45, 0.6]]) out.spots.push([angle, softness, Array.from({ length: 90 }, (_, a) => THREE.MathUtils.smoothstep(Math.cos(a * Math.PI / 180), Math.cos(angle * Math.PI / 180), Math.cos(angle * (1 - softness) * Math.PI / 180)))]);
out.falloff = [0, 5, 20].map(c => [c, [0.05, 0.25, 1, 2, 4, 8, 15].map(d => [d, window3(d, c)])]);
fs.writeFileSync(process.argv[3], JSON.stringify(out));
console.log(`[ref] lights: ${out.lights.length} lamps x 100 frames, ${out.glows.length} glows x 20, ${out.picks.length} lamp counts, ${out.blocked.length} scenes with lamps in things (${out.blocked.reduce((n, b) => n + b[2].length, 0)} shut in), ${out.fits.length} shadow boxes (${out.fits.filter(f => !Object.keys(f[1]).length).length} left alone); ${(fs.statSync(process.argv[3]).size / 1e6).toFixed(1)} MB`);
