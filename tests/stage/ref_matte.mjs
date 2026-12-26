// Backgrounds taken out of made pictures, from the edge and from clicked points, and the editor that marks them by hand: strokes, eraser, zoom, pan, undo.
//   node ref_matte.mjs <src> <out.json>      License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url"; import { rand } from "./rand.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, f)).href), M = await load("matte.js"), { createMatteEditor } = await load("matte-editor.js"), R = rand(1618), out = { pictures: [], paints: [], combined: [], edits: [] };
const packed = b => Buffer.from(b.buffer, b.byteOffset, b.byteLength).toString("base64"), mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t), noise = (x, y) => ((Math.imul(x * 374761393 + y * 668265263, 1274126177) >>> 16) % 21) - 10;
/** ground(x, y) and a thing: how much of a pixel it covers, 0..1, with a soft rim. */
function picture(w, h, ground, things, wobble = 0) {
	const data = new Uint8ClampedArray(w * h * 4); for (let y = 0; y < h; y += 1) for (let x = 0; x < w; x += 1) { let c = [...ground(x, y), 255]; for (const [cover, colour] of things) c = mix(c, [...colour, 255], Math.min(1, Math.max(0, cover(x, y)))); data.set(c.map((v, i) => (i < 3 ? v + wobble * noise(x, y) : v)), (y * w + x) * 4); } return { width: w, height: h, data };
}
const disc = (cx, cy, r) => (x, y) => r - Math.hypot(x - cx, y - cy) + 0.5, ring = (cx, cy, r, inner) => (x, y) => Math.min(disc(cx, cy, r)(x, y), 1 - disc(cx, cy, inner)(x, y)), slab = (x0, y0, x1, y1) => (x, y) => (x >= x0 && x <= x1 && y >= y0 && y <= y1 ? 1 : 0), plain = c => () => c, slope = (a, b, h) => (x, y) => mix(a, b, y / h);
const see = (w, h, things) => { const p = picture(w, h, plain([0, 0, 0]), things); for (let i = 0; i < w * h; i += 1) { const x = i % w, y = (i - x) / w; p.data[i * 4 + 3] = Math.round(255 * Math.min(1, Math.max(0, Math.max(...things.map(([f]) => f(x, y)))))); } return p; };
const made = {
	wall: picture(96, 64, plain([230, 228, 220]), [[disc(48, 32, 18), [180, 60, 50]]]), gradient: picture(96, 64, slope([240, 240, 245], [150, 160, 180], 64), [[disc(40, 30, 16), [40, 60, 90]]]), hole: picture(90, 90, plain([20, 90, 40]), [[ring(45, 45, 32, 14), [210, 190, 60]]]),
	edge: picture(80, 60, plain([245, 245, 245]), [[slab(25, 20, 50, 59), [60, 50, 120]], [disc(38, 16, 9), [220, 170, 140]]]), noise: picture(96, 72, plain([120, 130, 140]), [[disc(50, 40, 20), [230, 80, 20]]], 1), loud: picture(64, 64, plain([120, 130, 140]), [[disc(32, 32, 14), [200, 60, 60]]], 3),
	shadow: picture(96, 64, plain([225, 225, 230]), [[(x, y) => 0.5 * (disc(56, 48, 20)(x, y) / 20), [90, 90, 100]], [disc(48, 30, 15), [40, 120, 60]]]), lines: picture(96, 64, plain([250, 250, 250]), [[slab(0, 0, 95, 0), [10, 10, 10]], [slab(0, 0, 1, 63), [10, 10, 10]], [slab(30, 20, 60, 50), [30, 90, 200]]]), thin: picture(80, 80, plain([255, 255, 255]), [[slab(20, 10, 21, 70), [0, 0, 0]], [slab(30, 10, 32, 70), [0, 0, 0]], [slab(40, 10, 45, 70), [0, 0, 0]], [slab(20, 40, 60, 41), [0, 0, 0]]]),
	same: picture(48, 48, plain([200, 200, 200]), [[disc(24, 24, 10), [205, 198, 203]]]), two: picture(96, 48, (x) => (x < 48 ? [240, 60, 60] : [60, 60, 240]), [[disc(48, 24, 14), [240, 240, 90]]]), clear: see(64, 48, [[disc(32, 24, 15), [200, 100, 50]]]), empty: picture(30, 20, plain([9, 9, 9]), []), dot: picture(1, 1, plain([9, 9, 9]), []), strip: picture(40, 1, plain([200, 200, 200]), [[slab(10, 0, 20, 0), [0, 0, 0]]]),
};
for (const [name, p] of Object.entries(made)) {
	const points = [null, Array.from({ length: R.int(1, 4) }, () => ({ x: R.num(-2, p.width + 2), y: R.num(-2, p.height + 2) }))], rows = [];
	for (const at of points) for (const tolerance of [0.18, R.pick([0.05, 0.4])]) {
		const mask = M.backgroundMask(p, { points: at, tolerance }), within = R.chance(0.4) ? Uint8Array.from({ length: mask.length }, (_, i) => (i % p.width > p.width / 4 ? 1 : 0)) : null, shrink = R.pick([0, 1, 1, 2]), feather = R.pick([0, 1, 1, 2]), done = M.applyMask(p, mask, { shrink, feather });
		rows.push({ points: at, tolerance, seeds: M.borderSeeds(p, at), mask: packed(mask), within: within && packed(within), fenced: within && packed(M.backgroundMask(p, { points: at, tolerance, within })), shrink, feather, data: packed(done.data), removed: done.removed, bounds: M.opaqueBounds(done), crop: M.opaqueBounds(done) && packed(M.cropPixels(done, M.opaqueBounds(done)).data) });
	}
	out.pictures.push([name, p.width, p.height, packed(p.data), rows]);
}
for (let i = 0; i < 40; i += 1) { const size = { width: R.int(1, 40), height: R.int(1, 40) }, layer = Int8Array.from({ length: size.width * size.height }, () => R.pick([-1, 0, 0, 0, 1])), before = [...layer], at = { x: R.num(-3, 43), y: R.num(-3, 43), radius: R.pick([0, 0.4, R.num(0.5, 12)]), value: R.pick([1, 0, -1]) }, n = M.paintMask(layer, size, at); out.paints.push([size, before, at, n, [...layer]]); const w = R.int(1, 50), h = R.int(1, 50), auto = Uint8Array.from({ length: w * h }, () => R.int(0, 1)); out.combined.push([[...auto], [...layer], w, h, size.width, size.height, [...M.combineMask(auto, layer, { width: w, height: h, paintWidth: size.width, paintHeight: size.height })]]); }

// --- the editor, driven by the same pointers ----------------------------------------------------------------------------------
globalThis.ImageData = class { constructor(data, width, height) { Object.assign(this, { data, width, height }); } };
for (let i = 0; i < 24; i += 1) {
	const p = i % 8 === 7 ? picture(600, 260, plain([235, 235, 230]), [[disc(300, 130, 90), [150, 50, 60]]]) : made[R.pick(["wall", "gradient", "hole", "edge", "noise", "shadow", "two"])], hear = {}, box = { left: R.pick([0, 12]), top: R.pick([0, 30]), width: R.pick([400, 300.5]), height: R.pick([300, 200]) }, ratio = R.pick([1, 1, 2, 5]), told = []; globalThis.devicePixelRatio = ratio; let last = null;
	const pen = { fillRect() {}, putImageData(img) { last = img; }, drawImage(...a) { pen.at = a.slice(-4); } }, canvas = { width: 1, height: 1, getContext: () => pen, getBoundingClientRect: () => box, addEventListener: (t, f) => { hear[t] = f; }, removeEventListener() {} };
	const editor = createMatteEditor(canvas, { onChange: s => { told.push(s); }, createBitmap: async () => ({ width: p.width, height: p.height }), makeCanvas: () => ({ getContext: () => ({ ...pen, getImageData: (x, y, w, h) => ({ data: w === p.width ? p.data : new Uint8ClampedArray(w * h * 4) }) }) }) }); await editor.load({ bytes: new Uint8Array(1), type: "image/png" });
	const steps = [], at = () => ({ clientX: box.left + R.num(-0.05, 1.05) * box.width, clientY: box.top + R.num(-0.05, 1.05) * box.height, button: 0 });
	for (let k = 0; k < 14; k += 1) {
		const what = R.pick(["stroke", "stroke", "stroke", "erase", "wheel", "wheel", "pan", "auto", "undo", "undo", "redo", "zoom", "fit", "brush", "tolerance", "mask", "clear"]), row = { what }; told.length = 0;
		if (what === "stroke" || what === "erase") { editor.setMode(what === "erase" ? "erase" : "paint"); row.at = Array.from({ length: R.int(1, 5) }, at); hear.pointerdown(row.at[0]); for (const e of row.at.slice(1)) hear.pointermove(e); hear.pointerup({}); }
		else if (what === "wheel") { row.at = [{ ...at(), deltaY: R.pick([-1, -1, 1]) }]; hear.wheel(row.at[0]); } else if (what === "pan") { row.at = [at(), at(), at()]; hear.pointerdown({ ...row.at[0], button: 1 }); hear.pointermove(row.at[1]); hear.pointermove(row.at[2]); hear.pointerup({}); }
		else if (what === "auto") { row.value = R.pick([null, 0.1, 0.3]); row.said = row.value === null ? editor.autoDetect() : editor.autoDetect(row.value); } else if (what === "undo" || what === "redo") row.said = editor[what](); else if (what === "zoom") { row.value = R.pick([2, 0.5, 30]); editor.zoomBy(row.value); } else if (what === "fit") editor.fit(); else if (what === "brush") { row.value = R.pick([0, 4, 60, 900]); editor.setBrush(row.value); } else if (what === "tolerance") { row.value = R.pick([0, 0.05, 0.25, 2]); editor.setTolerance(row.value); } else if (what === "clear") editor.clear();
		else { const mask = Uint8Array.from({ length: p.width * p.height }, (_, j) => (j % 7 === 0 ? 2 : 0)), fits = R.chance(0.6); row.fits = fits; row.said = editor.setMask(fits ? mask : mask.slice(1), p.width, p.height); }
		const o = editor.options(); steps.push({ ...row, stats: told.at(-1) ?? null, tells: told.length, layer: o && packed(o.mask), place: pen.at }); if (k === 13 && p.width < 500) steps.at(-1).picture = packed(last.data);
	}
	out.edits.push([p.width, p.height, packed(p.data), box, ratio, steps]);
}
fs.writeFileSync(process.argv[3], JSON.stringify(out)); console.log(`[ref] matte: ${out.pictures.length} pictures x 4, ${out.paints.length} discs, ${out.edits.length} sittings of 14 steps at the editor`);
