// What CozyClay makes of a sent spec before it compiles it: the corrected spec and its notes, the length, the skills expanded, or the refusal word for
// word.   node ref_spec.mjs <src> <out.json>      License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url"; import { specs } from "./spec_cases.mjs"; import "./mended.mjs";
const src = path.resolve(process.argv[2]), load = f => import(pathToFileURL(path.join(src, "motion3", f)).href);
const { FINGER_PRESETS } = await load("compiler/vocab.js"); if (!FINGER_PRESETS.includes("rest")) FINGER_PRESETS.push("rest"); // the port's own extra preset: it is in the lists the messages print
const { WALK_FIELDS } = await load("schema/fields.js"), { WALK_TYPES } = await load("schema/types.js"); if (!WALK_FIELDS.includes("turnFrom")) { WALK_FIELDS.push("turnFrom"); WALK_TYPES.turnFrom = { type: "number" }; }
const { skeletonFor } = await load("rigs/index.js"), { expandPoses } = await load("poses.js"), { autoSpec, authoredOf } = await load("auto-spec.js"), { prepareSpec } = await load("correct.js"), { liftRequest } = await load("pipeline.js"), { planWalks, applyWalkPlans } = await load("walk-plan.js"), { nameChecks } = await load("qa/check-names.js"), { expandUse } = await load("skills/index.js"), { resolveFrames } = await load("skills/frames-auto.js"), { findParams } = await load("search.js"), { relaxSpec } = await load("lenient.js"), { validateSpec } = await load("compiler/validate.js"), { specIdOf } = await load("spec-store.js");
const INVALID = /^MOTION_SPEC_INVALID/, snap = (p, x) => (p.int ? Math.round(x) : Math.round(x * 1e4) / 1e4), out = [];
function fill(spec, params) { const s = structuredClone(spec); for (const p of params) { let o = s; for (const k of p.path.slice(0, -1)) o = o[k]; o[p.path.at(-1)] = snap(p, (p.lo + p.hi) / 2); } return s; }
// pipeline.js compileSpec up to the compile, an open value at its middle; the walks of `arrive` planned with no trial
function expand(sent, sk, scene) {
	const notes = [], refusals = []; let full = null;
	try {
		sent = autoSpec(expandPoses(sent, sk), sk);
		const { spec, probes } = liftRequest(prepareSpec(sent, { sk, scene }, notes, refusals)), ctx = { sk, scene, problems: refusals, notes }, plans = planWalks(spec, { sk, scene, trial: () => { throw new Error("no trial"); } });
		const framed = spec?.frames === "auto" && plans.length ? { ...spec, frames: resolveFrames(applyWalkPlans(spec, plans), ctx).frames } : resolveFrames(spec, ctx), resolved = fill(framed, findParams(framed));
		const { spec: exp, used } = expandUse(nameChecks(applyWalkPlans(resolved, plans)), ctx); full = relaxSpec(JSON.parse(JSON.stringify(exp)), scene, notes, sk); validateSpec(full, ctx);
		return { spec: resolved, id: specIdOf(resolved), expanded: full, used, notes, plans, probes, authored: authoredOf(resolved) };
	} catch (error) { return INVALID.test(error.message) ? { error: error.message, notes, refusals } : { crash: `${error.message} ${error.stack.split("\n")[1]?.trim().replace(/.*motion3./, "")}`, notes }; }
}
const kinds = { taken: 0, refused: 0, crash: 0 };
for (const rig of ["x-bot-tpose", "y-bot-tpose"]) { const sk = skeletonFor(rig); for (const { name, sent, scene } of specs(sk, rig)) { const r = expand(structuredClone(sent), sk, scene); kinds[r.error ? "refused" : r.crash ? "crash" : "taken"]++; out.push({ name, rig, sent: JSON.stringify(sent) ?? "null", scene: JSON.stringify(scene) ?? "null", ...r }); } }
fs.writeFileSync(process.argv[3], JSON.stringify(out)); console.log(`[ref] spec: ${out.length} specs, ${JSON.stringify(kinds)}`);
if (process.env.SHOW) for (const o of out) if (o[process.env.SHOW]) console.log(`${o.name} ${o.rig[0]}: ${o[process.env.SHOW]}`.slice(0, +(process.env.CUT ?? 300)));
