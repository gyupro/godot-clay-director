// Which things of a scene have to come out on top of others where their faces lie in each other, by CozyClay itself.
//   node ref_coplanar.mjs <src> <out.json>      License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url"; import { rand } from "./rand.mjs";
const C = await import(pathToFileURL(path.join(path.resolve(process.argv[2]), "coplanar-depth.js")).href), R = rand(77), copy = v => JSON.parse(JSON.stringify(v)), sets = [];
const KINDS = ["cube", "cube", "cube", "cube", "cube", "cylinder", "cone", "plane", "plane", "sphere", "capsule", "mesh", "cutout", "empty"], near = [0, 0.0005, 0.001, 0.0015, 0.003, 0.0059, 0.006, 0.02, -0.0008, -0.004], turns = [0, 0, 0, 90, 180, -90, 45, 30];
for (let i = 0; i < 400; i += 1) {
	const n = R.int(0, 14), list = [], tilt = R.chance(0.3) ? R.round(-180, 180) : 0;
	for (let k = 0; k < n; k += 1) {
		const on = list.length && R.chance(0.7) ? R.pick(list) : null, s = () => R.pick([0.5, 1, 1, 2, 4, -1]), o = { id: `o${k}`, renderer: R.pick(KINDS), x: on ? on.x + R.pick([0, 0.25, 0.5, 1]) + R.pick(near) : R.pick([0, 1, 2]), y: on ? on.y + R.pick([0, 0, 0, 1, on.scaleY ?? 1]) + R.pick(near) : R.pick([0, 0, 0.5, 0.05]), z: on ? on.z + R.pick([0, 0.25, 0.5]) + R.pick(near) : R.pick([0, 1]), scaleX: s(), scaleY: s(), scaleZ: s(), rot: R.pick(turns) + tilt, rotX: R.pick([0, 0, 0, 0, 90, 180, 20]), rotZ: R.pick([0, 0, 0, 0, 0, 90, 180]) };
		if (on && R.chance(0.8)) for (const key of ["rot", "rotX", "rotZ"]) o[key] = on[key]; if (on && R.chance(0.5)) for (const key of ["scaleX", "scaleY", "scaleZ"]) o[key] = on[key];
		for (const key of ["scaleX", "scaleZ", "rot", "rotX", "rotZ"]) if (R.chance(0.15)) delete o[key]; if (R.chance(0.05)) o.hidden = true; if (R.chance(0.05)) o.attach = { characterId: "a" }; if (R.chance(0.02)) o.x = null; if (R.chance(0.05)) { o.kind = o.renderer; delete o.renderer; } list.push(o); if (typeof o.x !== "number") o.x = 0;
	}
	sets.push([copy(list), Object.fromEntries(C.coplanarDepthRanks(list)), copy(C.coplanarConflicts(list))]);
}
fs.writeFileSync(process.argv[3], JSON.stringify({ sets })); console.log(`[ref] coplanar: ${sets.length} sets, ${sets.filter(s => Object.keys(s[1]).length).length} with ranks up to ${Math.max(...sets.flatMap(s => Object.values(s[1])))}, ${sets.reduce((a, s) => a + s[2].length, 0)} pairs in one plane`);
