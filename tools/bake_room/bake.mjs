// tools/bake_room/bake.mjs — bakes the room that CozyClay's reflective presets reflect on a stage with no environment.
//
// CozyClay (src/material-look.js studioReflections) prefilters three.js' RoomEnvironment with PMREMGenerator and uses
// it as the envMap of metal / glass / ceramic / plastic. Godot has neither, so this runs the real three.js code in a
// browser once and saves what the material shader would read: the radiance in every direction at nine roughness
// levels (0, 1/8 .. 1), each a 128 x 64 equirectangular map, row 0 = straight down, as 32 bit floats (RGBA).
//   node tools/bake_room/bake.mjs <folder with node_modules/three> <out.bin> [port]
// then open the printed URL in a Chromium with WebGL2; the script exits when the page has posted the result.
// tools/bake_room/pack.gd turns the .bin into addons/godot_clay/look/room_env.res (an RGBAH ImageTexture).
// License: AGPL-3.0-or-later (godot_clay). three.js and RoomEnvironment.js are MIT (three.js authors).
import { createServer } from "node:http";
import { createReadStream, existsSync, writeFileSync } from "node:fs";
import { extname, join, normalize } from "node:path";
import { fileURLToPath } from "node:url";

const [npmRoot, out, portArg] = process.argv.slice(2);
const here = fileURLToPath(new URL(".", import.meta.url)), three = join(npmRoot, "node_modules", "three"), port = Number(portArg ?? 5199);
const types = { ".html": "text/html", ".js": "text/javascript" };
const server = createServer((req, res) => {
	const url = new URL(req.url, "http://x");
	if (url.pathname === "/result") {
		const chunks = [];
		req.on("data", (c) => chunks.push(c)).on("end", () => {
			res.end("ok");
			if (url.searchParams.get("error")) { console.error("bake failed:", url.searchParams.get("error")); process.exit(1); }
			writeFileSync(out, Buffer.concat(chunks));
			console.log("baked", url.searchParams.get("info"), "->", out);
			process.exit(0);
		});
		return;
	}
	const file = url.pathname.startsWith("/three/") ? join(three, normalize(url.pathname.slice(7))) : join(here, "bake.html");
	if (!existsSync(file)) { res.statusCode = 404; res.end(); return; }
	res.setHeader("content-type", types[extname(file)] ?? "application/octet-stream");
	createReadStream(file).pipe(res);
});
server.listen(port, "127.0.0.1", () => console.log(`open http://127.0.0.1:${port}/ in Chromium`));
