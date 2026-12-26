// Scenes with shots, and the editor of CozyClay 3.3.10 round them without its React half: its shot store, its command registry.
// License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url";
import "./stubs.mjs"; import { rand, maker } from "./make.mjs";
export const many = (n, f) => Array.from({ length: n }, (_, i) => f(i)), plain = v => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)));
/** Random scenes from a seed and the editor on them: {R, M, n, ..}. src: the original's sources; dir: where the store's text is written. */
export async function scenes(src, dir, seed) {
const at = f => import(pathToFileURL(path.resolve(src, f)).href), DEG = Math.PI / 180, R = rand(seed), M = maker(R), n = M.n;
const [shot, move, objects, doc, commands, actions, plans, three] = await Promise.all(["shot.js", "camera-move.js", "scene-objects.js", "shot-authoring.js", "commands/shot.js", "studio-actions.js", "studio-agent-commands.js", "../../node_modules/three/build/three.module.js"].map(at));
/** The shot store of the editor (domains/shots.js) without its React half: the text up to the hook, with what it imports from there. One line is mended: a shot of
 * fewer than ten frames whose rail has a range of frames gets a range without numbers there, and the store then refuses every edit of the list; the range stays. */
const store = await (async () => {
	const text = fs.readFileSync(path.join(src, "domains/shots.js"), "utf8"), body = text.slice(text.indexOf("const same = "), text.indexOf("export function useShots"));
	const heads = [...text.slice(0, text.indexOf("const same = ")).matchAll(/import \{[^}]*\} from '([^']+)';/g)].filter(m => /^\.\.?\//.test(m[1]) && !/\.jsx$|playback-frame-store|use-document-store|analytics|locale|ui-refusal|shot-hand-framing/.test(m[1])).map(m => m[0].replace(m[1], pathToFileURL(path.resolve(src, "domains", m[1])).href));
	if (body.split("{ mode: 'range', ...clampRailRange(").length !== 2) throw new Error("not the line expected in domains/shots.js");
	const aim = fs.readFileSync(path.join(src, "controls.jsx"), "utf8").match(/export function aimAt[\s\S]*?\n\}/)[0].replace("export ", "");
	const file = path.resolve(dir, `shots_store_${seed}.mjs`); fs.writeFileSync(file, `${heads.join("\n")}\n${aim}\nconst PRESETS = { medium: { fov: 45 } }, DEFAULT_DURATION_S = 5, TIMELINE_FPS = 24;\n${body.replace("{ mode: 'range', ...clampRailRange(", "{ ...follow, ...clampRailRange(")}\nexport { createShotsDomain };\n`);
	return import(`${pathToFileURL(file).href}?${Date.now()}`);
})();
const film = () => R.pick([{ sensorId: "super35", aspectRatio: 16 / 9 }, { sensorId: "fullFrame", aspectRatio: 2.39 }, { sensorId: "super35", aspectRatio: 9 / 16 }, { sensorId: "fullFrame", aspectRatio: 16 / 9 }]);
const EASE = ["linear", "easeIn", "easeOut", "easeInOut"], SIZE = Object.keys(plans.FRAMING_FRACTIONS), LEVEL = Object.keys(plans.FRAMING_LEVELS), VIEW = Object.keys(plans.FRAMING_ANGLES);
const refused = f => { try { return f(); } catch (error) { return { error: error.message, ...(error.code ? { code: error.code } : {}) }; } };
const framing = (o = {}) => ({ pos: { x: n(-6, 6), y: n(0.1, 4), z: n(-6, 6) }, yaw: n(-7, 7), pitch: n(-1.3, 1.3), fovDeg: n(14, 90), ...o });
const stand = c => { const k = c.scale ?? 1, y = c.y ?? 0; return { min: { x: c.x - 0.28 * k, y, z: c.z - 0.18 * k }, max: { x: c.x + 0.28 * k, y: y + 1.8 * k, z: c.z + 0.18 * k } }; };
const boxOf = c => { const b = stand(c); if (R.chance(0.3)) return b; const points = many(17, () => ({ x: n(b.min.x, b.max.x), y: n(b.min.y, b.max.y), z: n(b.min.z, b.max.z) })), of = (f, a) => f(...points.map(p => p[a])), box = { min: { x: of(Math.min, "x"), y: of(Math.min, "y"), z: of(Math.min, "z") }, max: { x: of(Math.max, "x"), y: of(Math.max, "y"), z: of(Math.max, "z") }, points }; return R.chance(0.2) ? { ...box, radii: points.map(() => R.pick([0, n(0.02, 0.15)])) } : box; };
const people = (count, wild = true) => many(count, k => ({ id: `char-${"abcd"[k]}`, name: `Person ${k}`, model: "x-bot-tpose", x: n(-3, 3), z: n(-3, 3), rot: n(-180, 180), scale: n(0.5, 1.5), ...(R.chance(0.2) ? { y: n(0, 1) } : {}), ...(wild && R.chance(0.08) ? { hidden: true } : {}) }));
const things = (count, who) => { const list = []; for (let k = 0; k < count; k += 1) { const o = { ...objects.createSceneObject("cube", list, { x: n(-4, 4), z: n(-4, 4), rot: n(-180, 180) }), id: `cube-${k}`, y: R.pick([0, 0, n(0, 1)]), scaleX: n(0.3, 4), scaleY: n(0.3, 3), scaleZ: n(0.2, 2), ...(R.chance(0.2) ? { rotX: n(-40, 40), rotZ: n(-40, 40) } : {}), ...(R.chance(0.1) ? { hidden: true } : {}) };
	if (who.length && R.chance(0.1)) o.attach = { characterId: R.pick(who).id, bone: "RightHand" }; list.push(o); } return plain(list); };
const cameraAt = () => { const position = { x: n(-6, 6), y: n(0.1, 3.5), z: n(-6, 6) }; return { position, lookAt: R.chance(0.04) ? { ...position, y: position.y + R.pick([1, -1]) } : { x: n(-1.5, 1.5), y: n(0.4, 1.8), z: n(-1.5, 1.5) }, focalMm: R.pick([24, 35, 50, 85, n(16, 90)]) }; };
const shotList = (count, frames, who = ["char-a", "char-b", "cube-0", "gone"], rails = 0.5) => { const list = []; let a = R.int(0, 8); for (let k = 0; k < count && a < frames - 2; k += 1) { const b = Math.min(frames - 1, a + R.int(1, 90)), keys = many(R.pick([0, 1, 1, 2, 3, 5]), j => ({ id: `key-${k}-${j}`, frame: Math.min(b, a + j * R.int(3, 15)), framing: framing({ rollDeg: undefined }), ...(R.chance(0.3) ? { ease: R.pick(EASE) } : {}) })), camera = plain(M.block({ frames: b - a }));
	if (!R.chance(rails)) delete camera.cameraRail; list.push(plain({ id: `s${k}`, name: R.pick(["Opening", "Door", `Shot ${k + 1}`, "문"]), startFrame: a, endFrame: b, cameraKeys: keys, camera, ...(R.chance(0.5) ? { subjectIds: R.pick([["char-a"], ["char-a", "char-b"], ["gone"], who.slice(0, 3)]) } : {}), ...(R.chance(0.2) ? { optics: { shiftX: 0.1 } } : {}), ...(R.chance(0.2) ? { review: { comments: [{ id: "c1", frame: a, text: "why" }] } } : {}) })); a = b + 1 + R.pick([0, 0, 0, R.int(1, 60)]); }
	return doc.createShotAuthoringDocument({ shots: list, frameCount: frames }).shots; };
const place = (o = {}) => { const characters = people(R.int(1, 3), o.wild), list = things(R.int(0, 5), characters), frameCount = R.int(60, 400), shots = shotList(R.int(0, 5), frameCount), boxes = Object.fromEntries([...characters.map(c => [c.id, boxOf(c)]), ...list.filter(v => v.attach).map(v => [v.id, { min: { x: v.x, y: 0.5, z: v.z }, max: { x: v.x + 0.4, y: 1.1, z: v.z + 0.2 } }])]);
	// the playhead mostly on a shot, a lens mostly between the widest and the longest of the editor
	const on = R.pick(shots), back = film(), camera = cameraAt(), who = R.pick(characters); if (R.chance(0.6)) camera.lookAt = { x: who.x, y: (who.y ?? 0) + 1.2 * who.scale, z: who.z };
	const fits = mm => { const fov = shot.focalMmToFov(mm, back.sensorId, back.aspectRatio) / DEG; return fov >= 14 && fov <= 90; };
	if (R.chance(0.9) && !fits(camera.focalMm)) camera.focalMm = [24, 35, 50, 85, 18].find(fits);
	return plain({ characters, objects: list, boxes, shots, frameCount, frame: on && R.chance(0.85) ? R.int(on.startFrame, on.endFrame) : R.int(0, frameCount - 1), filmback: back, camera }); };
const ports = s => ({ bounds: ({ entity }) => { const b = s.boxes[entity.id]; return b && { ...b, points: b.points }; } });
const seen = s => ({ characters: s.characters, objects: s.objects, shotDocument: { shots: s.shots }, frame: s.frame, frameCount: s.frameCount, filmback: s.filmback, camera: s.camera, ...(s.selectedShotId ? { selectedShotId: s.selectedShotId } : {}) });

/** The editor's own shot store and command registry on a scene; answers what a command gives and the state after it. */
function studio(s, motions = {}) {
	const mounted = new three.PerspectiveCamera(s.fovDeg ?? s.view.fovDeg, 1, 0.1, 100); mounted.position.set(s.view.pos.x, s.view.pos.y, s.view.pos.z);
	const shared = { look: { current: { yaw: s.view.yaw, pitch: s.view.pitch, roll: (s.view.rollDeg ?? 0) * DEG } }, shotCameraPosRef: { current: null }, shotCamRef: { current: mounted }, manualCameraOverrideRef: { current: false }, setCameraPos() {}, markSemanticEdit() {}, railCameraAt: (id, f) => (s.rail && s.rail.id === id ? s.rail.shown : null),
		captureCurrentFraming: () => move.captureFraming({ pos: { ...mounted.position }, yaw: shared.look.current.yaw, pitch: shared.look.current.pitch, fovDeg: domain.state().fovDeg, rollDeg: (shared.look.current.roll * 180) / Math.PI }) };
	const now = { frame: s.frame, selectedShotId: s.selectedShotId ?? null, preset: s.cameraPresetId ?? null }, domains = {}, live = { state: { filmback: s.filmback, timeline: { get currentFrame() { return now.frame; } } } };
	const raw = () => ({ characters: s.characters, objects: s.objects, frameCount: domain.state().frameCount, filmback: s.filmback, camera: domain.state().camera, manual: domain.state().manual, view: { frame: now.frame }, targets: new Map(Object.entries(motions).map(([id, m]) => [id, { motion: m.clip }])), activeCharacterId: s.activeId ?? null, selectedShotId: now.selectedShotId, host: { sceneId: "scene" }, selection: null });
	const stage = { read: () => ({ cameraPresetId: now.preset }), setCameraPresetId: v => { now.preset = v; } }, motion = { motionFor: id => motions[id]?.take ?? null };
	const context = { shared, live, patchLive() {}, patchTimeline() {}, ports: { read: raw, ...ports(s) }, registerStoreDomain: (name, d) => { domains[name] = d; return () => {}; }, storeDomain: name => (name === "stage" ? stage : name === "motion" ? motion : domains[name]), recordAction: (_n, f) => f(), bus: null };
	const domain = store.createShotsDomain(context, { shots: s.shots, frameCount: s.frameCount, camera: s.camera, manual: s.manual ?? false, fovDeg: s.fovDeg });
	const state = () => ({ shots: domain.read(), characters: s.characters, objects: s.objects, frame: now.frame, frameCount: domain.state().frameCount, activeSceneId: "scene" });
	const registry = actions.createStudioActionRegistry({ readState: state });
	registry.registerToolAlias = () => {};
	commands.register(registry, { storeDomain: context.storeDomain, state, readView: raw, publishView: v => { now.frame = v.view.frame; now.selectedShotId = v.shotId; }, bounds: context.ports.bounds });
	return { domain, run(id, args) { let got; const tx = domain.beginAction(); try { got = tx.run(() => registry.run(id, args)); tx.commit(); } catch (error) { tx.cancel(); got = { error: error.message, ...(error.code ? { code: error.code } : {}) }; }
		const d = domain.state(); return plain({ got, after: { shots: d.shots, frameCount: d.frameCount, camera: d.camera, manual: d.manual, fovDeg: d.fovDeg, frame: now.frame, preset: now.preset } }); } };
}
const view = () => ({ ...framing(), ...(R.chance(0.3) ? { rollDeg: n(-30, 30) } : {}) });
return { R, M, n, film, EASE, SIZE, LEVEL, VIEW, refused, framing, boxOf, people, things, cameraAt, shotList, place, ports, seen, studio, view };
}
