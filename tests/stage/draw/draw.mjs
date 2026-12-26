// Pictures of a scene drawn by CozyClay's own modules on real three.js, for comparing ours with them. Nothing leaves this machine: a server on 127.0.0.1 hands out
// the unpacked release, and a headless Chrome (drawing in software by Windows' WARP; Chrome's own SwiftShader lifts a 500 m floor by 9 mm; a profile of its own under out/) draws and hands the frames back.
//   node tests/stage/draw/draw.mjs <src> <scenes.json> <out dir> [name,name]      CHROME=<path of chrome or edge>  RAW=1: the depth of the soft dark too, rows from the bottom up
//   License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import http from "node:http"; import path from "node:path"; import { spawn } from "node:child_process"; import { createRequire } from "node:module"; import { fileURLToPath } from "node:url";
const [src, list, out, only] = [path.resolve(process.argv[2]), process.argv[3], path.resolve(process.argv[4]), process.argv[5]], here = path.dirname(fileURLToPath(import.meta.url));
const modules = path.dirname(path.dirname(path.dirname(createRequire(path.join(src, "x.js")).resolve("three")))), chrome = process.env.CHROME ?? ["C:/Program Files/Google/Chrome/Application/chrome.exe", "C:/Program Files (x86)/Google/Chrome/Application/chrome.exe", "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe", "/usr/bin/google-chrome", "/usr/bin/chromium"].find(p => fs.existsSync(p));
if (!chrome) { console.error("no Chrome or Edge: set CHROME"); process.exit(3); }
const scenes = JSON.parse(fs.readFileSync(list, "utf8")).scenes.filter(s => !only || only.split(",").includes(s.name)); fs.mkdirSync(out, { recursive: true });

/** Top-level declarations of a .jsx file by name: its plain functions run without React. */
function parts(file, names) {
	const text = fs.readFileSync(path.join(src, file), "utf8").replaceAll("\r\n", "\n");
	return names.map(name => { const from = text.search(new RegExp(`^(export )?(async )?(function|const|let) ${name}\\b`, "m")); if (from < 0) throw new Error(`${file} has no ${name}`); const line = text.slice(from, text.indexOf("\n", from)), end = /;\s*(\/\/.*)?$/.test(line) ? text.indexOf("\n", from) : text.slice(from).search(/^[})\]]+;?$/m) + from; return text.slice(from, text.indexOf("\n", end)).replace(/^export /, ""); }).join("\n") + `\nexport { ${names.join(", ")} };\n`;
}
const three = 'import * as THREE from "three";\n', made = {
	"/src/dualview.jsx": () => parts("dualview.jsx", ["PLAN_LAYER", "SHOT_LAYER", "POSER_LAYER", "GIZMO_LAYER", "SHOT_ASPECT"]),
	"/made/room.mjs": () => three + parts("room.jsx", ["FLOOR", "FLOOR_LIGHT", "FLOOR_LIGHT_GLOW", "STAGE_SIZE", "TILE_M", "GRID_INK", "makeDeckMaterial", "keyLightColor"]),
	"/made/sky.mjs": () => three + 'import { ENV_HEIGHT, ENV_WIDTH, environmentPixels } from "/src/stage-environment.js";\n' + parts("stage-sky.jsx", ["SKY_ROWS", "rgb", "gradientSky", "environmentMap", "prefiltered"]),
	"/made/lamp.mjs": () => three + 'import { SHADOW_FAR } from "/src/scene-light-place.js";\n' + parts("scene-lights.jsx", ["makeLight"]),
	"/made/model.mjs": () => three + 'import { cloneMeshGraph } from "/src/mesh-graph-clone.js";\n' + parts("imported-mesh.jsx", ["instantiateMesh"]),
	"/made/words.mjs": () => three + parts("text/text-object.jsx", ["FLAT_FAMILY", "CAP_PER_EM", "CAP_PIXELS", "flatTexture"]),
	"/made/none.mjs": () => "const no = () => {}; export { no as useEffect, no as useLayoutEffect, no as useMemo, no as useRef, no as useState, no as useThree, no as useFrame, no as useSyncExternalStore, no as useCallback }; export default {};",
};
const map = { imports: { three: "/npm/three/build/three.module.js", "three/examples/jsm/": "/npm/three/examples/jsm/", "three/addons/": "/npm/three/examples/jsm/", "three-bvh-csg": "/npm/three-bvh-csg/src/index.js", "three-mesh-bvh": "/npm/three-mesh-bvh/src/index.js", react: "/made/none.mjs", "@react-three/fiber": "/made/none.mjs", "@react-three/drei": "/made/none.mjs" } };
const TYPES = { ".js": "text/javascript", ".mjs": "text/javascript", ".jsx": "text/javascript", ".json": "application/json", ".wasm": "application/wasm", ".png": "image/png", ".jpg": "image/jpeg" }, inside = (root, p) => { const at = path.resolve(root, "." + p); return at.startsWith(path.resolve(root) + path.sep) ? at : null; };
let child, got = 0, bad = 0; const finish = code => { clearTimeout(limit); child?.kill(); server.close(); server.closeAllConnections?.(); setTimeout(() => process.exit(code), 300); };
const server = http.createServer((req, res) => {
	const url = decodeURIComponent(new URL(req.url, "http://x").pathname), send = (type, body) => { res.writeHead(200, { "content-type": type }); res.end(body); };
	if (req.method === "POST") { const body = []; req.on("data", b => body.push(b)); req.on("end", () => { const data = Buffer.concat(body); send("text/plain", "ok"); if (url.startsWith("/raw/")) fs.writeFileSync(path.join(out, path.basename(url) + "_small.bin"), data); else if (url.startsWith("/shot/")) { fs.writeFileSync(path.join(out, path.basename(url) + ".png"), data); got += 1; } else if (url === "/say") { bad += 1; console.error("[three] " + data.toString().slice(0, 1500)); } else if (url === "/note") console.log("[three] " + data); else if (url === "/done") finish(bad || got !== scenes.length ? 1 : (console.log(`[three] ${got} pictures in ${out}`), 0)); }); return; }
	try {
		if (url === "/") return send("text/html", `<!doctype html><script type="importmap">${JSON.stringify(map)}</script><script>const say = t => fetch("/say", { method: "POST", body: String(t) }); addEventListener("error", e => say(e.message + " " + (e.filename ?? "") + ":" + e.lineno)); addEventListener("unhandledrejection", e => say(e.reason?.stack ?? e.reason)); const old = console.error; console.error = (...a) => { say(a.join(" ")); old(...a); };</script><script type="module" src="/page.mjs"></script>`);
		if (url === "/scenes") return send("application/json", JSON.stringify(process.env.RAW ? scenes.map(s => ({ ...s, raw: true })) : scenes)); if (made[url]) return send("text/javascript", made[url]());
		const file = url === "/page.mjs" ? path.join(here, "page.mjs") : url.startsWith("/npm/") ? inside(modules, url.slice(4)) : url.startsWith("/src/") ? inside(src, url.slice(4)) : url.startsWith("/files/") ? inside(path.dirname(path.resolve(list)), url.slice(6)) : null;
		if (!file || !fs.existsSync(file)) { res.writeHead(404); return res.end(); } send(TYPES[path.extname(file)] ?? "application/octet-stream", fs.readFileSync(file));
	} catch (e) { console.error("[server] " + url + " " + e.message); res.writeHead(500); res.end(); }
});
const limit = setTimeout(() => { console.error("[three] no answer in time"); finish(2); }, Number(process.env.LIMIT ?? 150) * 1000);
server.listen(0, "127.0.0.1", () => {
	const profile = path.resolve("out/run/chrome"); fs.mkdirSync(profile, { recursive: true });
	child = spawn(chrome, ["--headless=new", ...(process.platform === "win32" ? ["--use-angle=d3d11-warp"] : ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"]), "--ignore-gpu-blocklist", `--user-data-dir=${profile}`, "--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE 127.0.0.1", "--no-first-run", "--no-default-browser-check", "--disable-background-networking", "--disable-sync", "--disable-component-update", "--disable-default-apps", "--disable-extensions", "--mute-audio", `http://127.0.0.1:${server.address().port}/`], { stdio: "ignore" });
});
