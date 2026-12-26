// Lets the original's sculpt code find three-bvh-csg 0.0.18 and three-mesh-bvh 0.9.16 (both MIT, Garrett Johnson; the versions its package.json names; fetched by
// tools/fetch_csg_ref.sh) by their module build, which their own package files do not offer to Node.  References only, never part of the addon.
// License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import module, { createRequire } from "node:module"; import path from "node:path"; import { pathToFileURL } from "node:url";
export function useCsg(src) {
	const home = path.dirname(path.dirname(path.dirname(createRequire(path.join(src, "x.js")).resolve("three")))), entry = name => { const at = path.join(home, name); return pathToFileURL(path.join(at, JSON.parse(fs.readFileSync(path.join(at, "package.json"), "utf8")).module)).href; };
	module.registerHooks({ resolve: (s, c, next) => (/^three-(bvh-csg|mesh-bvh)$/.test(s) ? { url: entry(s), format: "module", shortCircuit: true } : next(s, c)) });
}
