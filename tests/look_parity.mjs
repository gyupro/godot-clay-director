// tests/look_parity.mjs — reference values for the look port, from CozyClay's own source run in Node (its pure files).
// node tests/look_parity.mjs <cozyclay folder> <out.json>       License: AGPL-3.0-or-later (godot_clay).
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { join } from "node:path";

const [root, out] = process.argv.slice(2);
const load = (file) => import(pathToFileURL(join(root, "src", file)).href);
const tex = await load("material-textures.js");
const presets = await load("material-presets.js");
const auto = await load("auto-color.js");
const flat = await load("auto-flat.js");
const env = await load("stage-environment.js");
const parts = await load("part-colours.js").catch(() => null);   // imports three: only where three resolves

const patterns = {};
for (const name of tex.PATTERN_NAMES) {
	const px = tex.patternPixels(name), at = 4 * (128 * 256 + 77);
	patterns[name] = { md5: createHash("md5").update(px).digest("hex"), head: [...px.slice(0, 16)], mid: [...px.slice(at, at + 8)] };
}
const ids = ["cube", "cube-1", "cube-2", "sphere", "character-mwoxz3cu-30", "벽", "a", ""];
const report = {
	version: JSON.parse(readFileSync(join(root, "package.json"), "utf8")).version,
	patterns,
	looks: presets.MATERIAL_LOOKS,
	finishes: presets.FINISH_ROUGHNESS,
	tints: Object.fromEntries(presets.MATERIAL_PRESETS.flatMap((p) => [
		[`${p}|`, presets.lookTint(undefined, p)], [`${p}|#c2c6c8`, presets.lookTint("#c2c6c8", p)],
		[`${p}|#C2C6C8`, presets.lookTint("#C2C6C8", p)], [`${p}|#d94a4a`, presets.lookTint("#d94a4a", p)]])),
	auto: Object.fromEntries(ids.map((id) => [id, auto.autoColorHex(id)])),
	autoFlat: flat.autoFlat("#4a7bd9"),
	partColours: parts ? parts.PART_COLOURS : null,
};
// stage-lighting.js needs studio-elements.js (the limits table): the looks are compared when it loads in Node
try {
	const lighting = await load("stage-lighting.js");
	report.stage = {};
	for (const preset of lighting.LIGHTING_PRESETS) for (const theme of ["light", "dark"]) {
		const r = lighting.LIGHTING_RECIPES[preset];
		const look = lighting.stageLook({ lighting: r.lighting, keyLight: r.keyLight, theme });
		const px = look.env ? env.environmentPixels(look.env) : null, at = 4 * (40 * 128 + 90);
		report.stage[`${preset}|${theme}`] = {
			look, key: lighting.createKeyLight(r.keyLight),
			env: px ? { head: [...px.slice(0, 4)], mid: [...px.slice(at, at + 4)], sum: px.reduce((a, b) => a + b, 0) } : null,
		};
	}
	report.stage["studio|grid"] = { look: lighting.stageLook({ lighting: null, keyLight: null, theme: "dark", grid: true }), key: lighting.createKeyLight(null), env: null };
	report.haze = [0, 0.12, 0.5, 1].map((fog) => [fog, lighting.hazeRange(fog)]);
} catch (error) {
	report.stageError = String(error?.message ?? error);
}
writeFileSync(out, JSON.stringify(report));
console.log(`look reference: ${Object.keys(patterns).length} patterns, ${Object.keys(report.tints).length} tints, ${report.stage ? `${Object.keys(report.stage).length} stage looks` : `no stage looks (${report.stageError})`}`);
