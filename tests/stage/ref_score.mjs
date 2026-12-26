// The command that scores a sculpt against pictures (sculpt.compare): its answer, its refusals and the sheet, by CozyClay's own function.   node ref_score.mjs <src> <out.json>
// The browser's picture reader and PNG writer are handed in: the reader looks the picture up, the writer gives the sheet's checksum and as many letters as its size asks for, so
// that both sides make the sheet smaller at the same point (a real PNG is as long as its packer makes it).   License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import crypto from "node:crypto"; import { registerHooks } from "node:module"; import { pathToFileURL } from "node:url"; import { rand } from "./rand.mjs"; import { sculpt } from "./files.mjs"; import { png } from "./png.mjs"; import { useCsg } from "./csg.mjs";
registerHooks({ resolve(name, context, next) { return ["react", "react-dom"].includes(name) ? { url: "data:text/javascript,export const useState=0,useRef=0,useEffect=0,useMemo=0,useSyncExternalStore=0,useCallback=0;export default {}", shortCircuit: true } : next(name, context); } });
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, f)).href); useCsg(src);
const S = await load("scene-objects.js"), Recipe = await load("sculpt-recipe.js"), Compare = await load("sculpt-compare.js"), Objects = await load("commands/objects.js"), { validateStudioSchema } = await load("studio-agent-protocol.js"), R = rand(733), copy = v => JSON.parse(JSON.stringify(v ?? null));
let objects = []; const shelf = new Map(), files = {}, commands = new Map();
const sculptImages = { decode: async ({ assetId, dataUrl }) => { const image = shelf.get(assetId ?? dataUrl); if (!image) throw new Error(assetId ? `no image asset ${assetId} in this project` : "The source image could not be decoded."); return image; },
	encodePng: async ({ width, height, data }) => "data:image/png;base64," + crypto.createHash("sha256").update(data).digest("hex") + "x".repeat(width * height) };
Objects.register({ register: e => commands.set(e.id, e), registerToolAlias() {} }, { state: () => ({ objects }), storeDomain: () => null, sculptImages });
function picture(recipe, yaw, w, h, ground) {
	const polygons = Compare.sculptViewPolygons(recipe, { yaw, elevation: 0 }), all = polygons.flatMap(p => p.polygon), lo = [0, 1].map(k => Math.min(...all.map(p => p[k]))), hi = [0, 1].map(k => Math.max(...all.map(p => p[k]))), k = 0.8 * Math.min(w / (hi[0] - lo[0] || 1), h / (hi[1] - lo[1] || 1)), data = new Uint8Array(w * h * 4);
	const inside = (q, x, y) => { let on = false; for (let i = 0, j = q.length - 1; i < q.length; j = i++) if ((q[i][1] > y) !== (q[j][1] > y) && x < ((q[j][0] - q[i][0]) * (y - q[i][1])) / (q[j][1] - q[i][1]) + q[i][0]) on = !on; return on; };
	for (let y = 0; y < h; y += 1) for (let x = 0; x < w; x += 1) { const u = (x + 0.5 - w * 0.5) / k + (lo[0] + hi[0]) / 2, v = (h * 0.5 - y - 0.5) / k + (lo[1] + hi[1]) / 2; data.set(polygons.some(p => p.polygon.length > 2 && inside(p.polygon, u, v)) ? [200, 90, 60, 255] : [...ground, 255], (y * w + x) * 4); }
	const bytes = png(w, h, data), id = "img-" + crypto.createHash("sha256").update(bytes).digest("hex").slice(0, 32), dataUrl = "data:image/png;base64," + bytes.toString("base64"), image = { width: w, height: h, data };
	shelf.set(id, image); shelf.set(dataUrl, image); files[id] = bytes.toString("base64"); return R.pick([{ assetId: id }, { dataUrl }]);
}
const recipes = []; while (recipes.length < 12) { const n = Recipe.normalizeSculptRecipe(sculpt(R)); if (n.ok) recipes.push(n.recipe); }
const change = r => { const p = R.pick(r.parts); return R.pick([[{ set: p.id, size: p.size.map(v => +(v * R.num(0.6, 1.5)).toFixed(3)) }], [{ set: p.id, position: [R.round(-0.3, 0.3), R.round(0, 0.5), 0] }], [{ remove: "nobody" }], [{ add: { id: "more", shape: "blob", size: [0.3, 0.3, 0.3], position: [0, 0.6, 0] } }]]); };
const seen = (r, yaw) => picture(R.chance(0.6) ? r : R.pick(recipes), yaw, ...R.pick([[120, 90], [90, 130], [64, 64], [50, 60], [300, 200]]), R.pick([[240, 240, 235], [20, 40, 30]])), out = [];
for (let i = 0; i < 40; i += 1) {
	const r = R.pick(recipes), rows = [S.createSceneObject("cube", [], {}), { ...S.createSculptObject({ recipe: r }, [], {}).object, ...(R.chance(0.2) ? { name: "Tall jug" } : {}) }], id = R.chance(0.08) ? R.pick(["cube", "ghost"]) : rows[1].id, yaw = R.pick([0, 30, -90, 180]);
	const many = R.chance(0.35), args = { id, ...(many ? { views: [0, 90, 180].slice(0, R.int(1, 3)).map(at => ({ yaw: at, reference: seen(r, at), ...(R.chance(0.3) ? { weight: R.pick([0, 0.5, 1]) } : {}) })) } : { reference: seen(r, yaw), ...(R.chance(0.3) ? {} : { yaw }) }),
		...R.some({ elevation: () => 20, candidates: () => Array.from({ length: R.int(1, 12) }, (_, k) => ({ label: "try " + k, edits: change(r) })) }, 0.4), ...(R.chance(0.05) ? { yaw: 200 } : {}) };
	if (R.chance(0.08)) delete args.reference; if (R.chance(0.08)) args[many ? "views" : "reference"] = many ? [{ yaw: 0, reference: { assetId: "img-nobody" } }] : { dataUrl: "data:image/png;base64,AAAA" };
	objects = copy(rows); const entry = commands.get("sculpt.compare"); let said;
	try { said = { answer: copy(await entry.run(validateStudioSchema(entry.input, copy(args), "INVALID_ARGUMENT", "$.args"), {})) }; } catch (e) { said = { refused: e.code ?? "crash", message: e.message }; }
	out.push([copy(rows), args, said]);
}
fs.writeFileSync(process.argv[3], JSON.stringify({ files, cases: out })); const no = out.filter(c => c[2].refused);
console.log(`[ref] score: ${out.length} sculpts beside pictures, ${out.filter(c => c[1].views).length} from several sides, ${out.filter(c => c[2].answer?.output.ranking).length} with candidates, sheets ${[1, 0.5, 0.25, 0.125].map(k => out.filter(c => c[2].answer?.output.sheetDataUrl && (c[2].answer.output.sheetScale ?? 1) === k).length).join("/")} and ${out.filter(c => c[2].answer?.output.sheetOmitted).length} left out; ${no.length} refused: ${[...new Set(no.map(c => c[2].message))].join(" | ")}`.slice(0, 1200));
