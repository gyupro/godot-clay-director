// The stage looks, HDR maps, map files and tone curves of CozyClay itself.
//   node ref_look.mjs <src> <out.json>      License: AGPL-3.0-or-later (godot_clay). Writes map files of its own making beside the reference.
import fs from "node:fs"; import path from "node:path"; import { createRequire } from "node:module"; import { pathToFileURL } from "node:url"; import { rand } from "./rand.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, f)).href), req = createRequire(path.join(src, "scene-objects.js")), three = path.dirname(path.dirname(req.resolve("three")));
const THREE = await import(pathToFileURL(path.join(three, "build", "three.module.js")).href), { EXRExporter, NO_COMPRESSION, ZIP_COMPRESSION } = await import(pathToFileURL(path.join(three, "examples/jsm/exporters/EXRExporter.js")).href), { EXRLoader } = await import(pathToFileURL(path.join(three, "examples/jsm/loaders/EXRLoader.js")).href);
const L = await load("stage-lighting.js"), H = await load("stage-hdr.js"), E = await load("stage-environment.js"), B = await load("stage-hdr-builtins.js"), I = await load("stage-hdr-image.js");
const R = rand(660), copy = v => JSON.parse(JSON.stringify(v ?? null)), dir = path.join(path.dirname(path.resolve(process.argv[3])), "look"); fs.mkdirSync(dir, { recursive: true });
const hex = () => "#" + R.int(0, 0xffffff).toString(16).padStart(6, "0"), color = () => R.pick([hex, hex, hex, () => hex().toUpperCase(), () => null, () => "#abc", () => "red", () => 5])(), n = (a, b) => () => (R.chance(0.1) ? R.odd() : R.round(a, b));
const hdr = () => R.pick([null, ...H.HDR_BUILTINS.map(b => b.id), "hdr-0123456789abcdef0123456789abcdef", "builtin:nothing", "hdr-12", 4]);
const light = (p = 0.5) => R.some({ preset: () => R.pick([...L.LIGHTING_PRESETS, "none", 3]), sky: color, skyTop: color, ambient: n(-1, 4), hemiSky: color, hemiGround: color, fill: n(-1, 4), fog: n(-0.5, 1.5), exposure: n(0, 4), shadowSoftness: n(-0.5, 1.5), envLight: n(-0.5, 2.5), ao: n(-0.5, 1.5), hdr, hdrRotation: n(-800, 800), hdrIntensity: n(-1, 5), hdrBackground: () => R.pick([true, false, null, 1]) }, p);
const key = (p = 0.5) => R.some({ x: n(-40, 40), y: n(-3, 40), z: n(-40, 40), intensity: n(-1, 5), warmth: n(-0.5, 1.5), color }, p), out = { lighting: [], keys: [], recipes: [], looks: [], env: [], maps: [], fields: [], wraps: [], files: [], tones: [], warm: [] };

for (const v of [undefined, null, [], "day", 3]) { out.lighting.push([copy(v), L.normalizeLighting(v)]); out.keys.push([copy(v), L.createKeyLight(v)]); }
for (let i = 0; i < 500; i += 1) { const l = light(), k = key(); out.lighting.push([copy(l), L.normalizeLighting(copy(l))]); out.keys.push([copy(k), L.createKeyLight(copy(k))]); }
for (const p of [...L.LIGHTING_PRESETS, "none"]) for (let i = 0; i < 30; i += 1) { const stage = R.pick([null, { lighting: light(0.8), keyLight: key(0.8) }]), keep = i < 3 ? [[], [...L.LIGHTING_KEEP_PATHS], ["lighting.hdr"]][i] : L.LIGHTING_KEEP_PATHS.filter(() => R.chance(0.3)); let r; try { r = L.applyLightingRecipe(copy(stage), p, keep); } catch { r = {}; } out.recipes.push([copy(stage), p, keep, copy(r)]); }
for (let i = 0; i < 700; i += 1) {
	const r = i < 32 ? L.LIGHTING_RECIPES[L.LIGHTING_PRESETS[i % 8]] : null, a = { lighting: r ? r.lighting : light(R.pick([0.2, 0.5, 1])), keyLight: r ? r.keyLight : key(R.pick([0, 0.5, 1])), theme: r ? ["dark", "light"][i >> 3 & 1] : R.pick(["dark", "light"]), grid: r ? i >= 16 : R.chance(0.3) };
	out.looks.push([copy(a), copy(L.stageLook(a))]);
}
for (const p of L.LIGHTING_PRESETS) { const look = L.stageLook(L.LIGHTING_RECIPES[p]); if (look.env) out.env.push([copy(look.env), Array.from(E.environmentPixels(look.env, 64, 32))]); }
for (const v of [0, 180, -180, 181, 540, -541.5, 359.9996, 12.34567]) out.wraps.push([v, H.wrapDegrees(v)]);
for (const b of H.HDR_BUILTINS) {
	const px = B.builtinEnvironmentPixels(b.id), at = Array.from({ length: 6000 }, () => R.int(0, 1024 * 512 - 1)), map = I.halfMapFromFloats(1024, 512, px);
	out.maps.push({ id: b.id, small: Array.from(B.builtinEnvironmentPixels(b.id, 96, 48)), at, big: at.map(i => [px[i * 4], px[i * 4 + 1], px[i * 4 + 2]]), horizon: I.mapHorizon(map), brightest: I.mapBrightest(map), said: b.brightest, name: b.name, note: b.note });
}

// --- files: Radiance (plain and run-length), OpenEXR (plain and zipped), broken and over-large heads ------------------------------------
const rgbe = (r, g, b) => { const v = Math.max(r, g, b); if (v < 1e-32) return [0, 0, 0, 0]; let e = Math.ceil(Math.log2(v)); if (2 ** e <= v) e += 1; const k = 256 / 2 ** e; return [Math.floor(r * k), Math.floor(g * k), Math.floor(b * k), e + 128]; };
const picture = (w, h) => { const sun = [R.next() * w, R.next() * h], tint = [R.num(0.1, 2), R.num(0.1, 2), R.num(0.1, 2)]; return Array.from({ length: w * h }, (_, i) => { const x = i % w, y = Math.floor(i / w), d = Math.hypot(x - sun[0], y - sun[1]) / w, k = 0.05 + (y / h) * 0.8 + 90 * Math.exp(-d * d * 4000); return tint.map(t => t * k * (1 + 0.2 * Math.sin(x * 0.3))); }); };
const radiance = (w, h, px, runs, magic = "#?RADIANCE") => {
	const rows = []; for (let y = 0; y < h; y += 1) { const row = px.slice(y * w, (y + 1) * w).map(c => rgbe(...c)); if (!runs) { rows.push(Buffer.from(row.flat())); continue; } const b = [2, 2, w >> 8, w & 255]; for (let c = 0; c < 4; c += 1) for (let x = 0; x < w;) { let m = 1; while (x + m < w && m < 127 && row[x + m][c] === row[x][c]) m += 1; if (m > 3) { b.push(128 + m, row[x][c]); x += m; } else { const k = Math.min(100, w - x); b.push(k, ...row.slice(x, x + k).map(v => v[c])); x += k; } } rows.push(Buffer.from(b)); }
	return Buffer.concat([Buffer.from(`${magic}\nFORMAT=32-bit_rle_rgbe\n\n-Y ${h} +X ${w}\n`, "latin1"), ...rows]);
};
const save = async (name, bytes, decode) => {
	const u8 = new Uint8Array(bytes), type = H.sniffHdrType(u8), size = H.declaredHdrSize(type, u8), row = { file: path.join(dir, name).replaceAll("\\", "/"), type, size: size ? [size.width, size.height] : [], problem: H.hdrFileProblem(u8.length, type, size) ?? "", id: await H.hdrIdForBytes(u8) }; fs.writeFileSync(row.file, u8);
	if (decode) { const m = decode(u8.buffer), at = Array.from({ length: 1500 }, () => R.int(0, m.width * m.height - 1)); Object.assign(row, { width: m.width, height: m.height, at, pixels: at.map(i => [0, 1, 2].map(c => THREE.DataUtils.fromHalfFloat(m.data[i * 4 + c]))), horizon: m.horizon, brightest: m.brightest }); }
	out.files.push(row);
};
await save("plain.hdr", radiance(64, 32, picture(64, 32), false), I.decodeRadiance); await save("runs.hdr", radiance(256, 128, picture(256, 128), true), I.decodeRadiance); await save("rgbe.hdr", radiance(300, 150, picture(300, 150), true, "#?RGBE"), I.decodeRadiance); await save("wide.hdr", radiance(4200, 60, picture(4200, 60), true), I.decodeRadiance);
for (const [name, compression] of [["plain.exr", NO_COMPRESSION], ["zip.exr", ZIP_COMPRESSION]]) {
	const w = 200, h = 100, px = picture(w, h), t = new THREE.DataTexture(Float32Array.from(px.flatMap(c => [...c, 1])), w, h, THREE.RGBAFormat, THREE.FloatType), bytes = await new EXRExporter().parse(t, { type: THREE.HalfFloatType, compression });
	await save(name, bytes, b => { const d = new EXRLoader().parse(b); return I.analyzedMap(I.fitMap({ width: d.width, height: d.height, data: d.data })); });
}
await save("over.hdr", Buffer.from("#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 5000 +X 10000\n", "latin1")); await save("nosize.hdr", Buffer.from("#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n", "latin1")); await save("text.hdr", Buffer.from("hello, this is text")); await save("cut.exr", Buffer.from([0x76, 0x2f, 0x31, 0x01, 2, 0, 0, 0])); await save("head.png", Buffer.from([0x89, 0x50, 0x4e, 0x47, 13, 10, 26, 10]));
await save("big.bin", Buffer.alloc(33 * 1024 * 1024 + 7, 1));

// --- the tone curves: three's own shader text, line for line, run as JavaScript ------------------------------------------------------------
const chunk = THREE.ShaderChunk.tonemapping_pars_fragment, nums = name => { const at = chunk.indexOf(`const mat3 ${name} = mat3(`), t = chunk.slice(at, chunk.indexOf(");\n", at) + 1); return [...t.matchAll(/vec3\(\s*(-?[\d.]+),\s*(-?[\d.]+),\s*(-?[\d.]+)/g)].map(m => m.slice(1).map(Number)); };
const inM = nums("ACESInputMat"), outM = nums("ACESOutputMat"), mul = (m, c) => [0, 1, 2].map(r => m[0][r] * c[0] + m[1][r] * c[1] + m[2][r] * c[2]), k3 = [...chunk.slice(chunk.indexOf("vec3 RRTAndODTFit"), chunk.indexOf("return a / b")).matchAll(/\d+\.\d+/g)].map(m => Number(m[0]));
const aces = (c, e) => mul(outM, mul(inM, c.map(v => v * e / 0.6)).map(v => (v * (v + k3[0]) - k3[1]) / (v * (k3[2] * v + k3[3]) + k3[4]))).map(v => Math.min(1, Math.max(0, v)));
const neutral = (c, e) => { const S = 0.8 - 0.04; c = c.map(v => v * e); const x = Math.min(...c), off = x < 0.08 ? x - 6.25 * x * x : 0.04; c = c.map(v => v - off); const peak = Math.max(...c); if (peak < S) return c; const d = 1 - S, top = 1 - d * d / (peak + d - S); c = c.map(v => v * top / peak); const g = 1 - 1 / (0.15 * (peak - top) + 1); return c.map(v => v * (1 - g) + top * g); };
for (let i = 0; i < 400; i += 1) { const c = [0, 0, 0].map(() => R.num(0, 1) ** 3 * R.pick([0.2, 1, 6])), e = R.round(0.2, 3); out.tones.push([c, e, aces(c, e), neutral(c, e)]); }

// --- the warm and cool slider: the text of room.jsx, run ----------------------------------------------------------------------------------------
const room = fs.readFileSync(path.join(src, "room.jsx"), "utf8"), from = room.indexOf("function keyLightColor"), warm = new Function("THREE", room.slice(from, room.indexOf("\n}\n", from) + 3) + "return keyLightColor;")(THREE);
for (let w = -0.1; w < 1.15; w += 0.05) { const c = new THREE.Color(warm(w)); out.warm.push([w, "#" + c.getHexString()]); }
fs.writeFileSync(process.argv[3], JSON.stringify(out)); console.log(`[ref] look: ${out.lighting.length} lightings and keys, ${out.recipes.length} recipes, ${out.looks.length} looks, ${out.maps.length} maps, ${out.files.length} files, ${out.tones.length} colours`);
