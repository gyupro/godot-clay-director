// ref_shots.mjs <CozyClay src> <out.json>: records of shots and cameras, documents of every version and chains of cuts through CozyClay 3.3.10's own code.
// License: AGPL-3.0-or-later (godot_clay).
import fs from "node:fs"; import path from "node:path"; import { pathToFileURL } from "node:url";
import { rand, maker, counted } from "./make.mjs";
const [src, out] = process.argv.slice(2), at = f => import(pathToFileURL(path.resolve(src, f)).href);
const [ids, block, head, rail, perf, optics, review, lens, shot, frame, guides, fps, extent, notes, cuts, doc, three] = await Promise.all(["stable-items.js", "camera-block.js", "camera-rail-head.js", "camera-rail-schedule.js", "camera-performance.js", "camera-optics.js", "shot-review.js", "shot-lens.js", "shot.js", "shot-frame.js", "shot-guides.js", "timeline-fps.js", "timeline-extent.js", "timeline-notes.js", "cuts.js", "shot-authoring.js", "../../node_modules/three/build/three.module.js"].map(at));
const R = rand(20261225), M = maker(R), all = {}, J = JSON.stringify, plain = v => (v === undefined ? undefined : JSON.parse(J(v))), many = (n, f) => Array.from({ length: n }, (_, i) => f(i));
const attempt = f => { try { return f(); } catch (error) { return { error: error.message }; } };

/** A list or a word where the settings of a following camera belong: the original spreads it into keys "0", "1", ..; block.gd leaves it out. */
const named = text => { const v = JSON.parse(text), of = c => { for (const k of Object.keys(c?.followCam ?? {})) if (/^\d+$/.test(k)) delete c.followCam[k]; }; of(v); of(v?.camera); return J(v); };
all.blocks = many(700, i => { const a = plain(M.block()), b = i % 9 ? plain(M.block()) : R.odd(); return { a, b, made: named(J(block.createCameraBlock(a))), next: named(J(block.updateCameraBlock(a, b))), bare: named(J(block.removeCameraRail(a))) }; });
all.rolls = many(200, i => { const v = i < 12 ? [0, 180, -180, 360, 540, -540, 179.9999, 1e6, -1e6, 0.1, -0.1, 181][i] : M.n(-900, 900); return [v, block.cameraRoll(v)]; });
all.heads = many(300, () => { const cam = block.createCameraBlock({ ...M.block(), mode: "rail", cameraRail: [{ x: 0, z: 0 }, { x: 4, z: 1 }] }), sample = { pos: { x: 1, y: 2, z: 3 }, yaw: M.n(-3, 3), pitch: M.n(-1.4, 1.4), s: 2 }, look = { yaw: M.n(-7, 7), pitch: M.n(-1.4, 1.4) }, t = M.n(-0.1, 1.1), hd = cam.head ?? null, turn = head.railTurnAt(cam.craneHeight, t);
	const position = R.pick([{ x: 1, y: 2, z: 3 }, { x: 1.0005, y: 2, z: 3 }, { x: 5, y: 2, z: 3 }]), left = R.pick([null, { position: { x: 5, y: 2, z: 3 }, yaw: look.yaw, pitch: look.pitch }, { position: { x: 5, y: 2, z: 3 }, yaw: 0, pitch: 0 }, { position: { x: 0, y: 2, z: 3 }, yaw: 0, pitch: 0 }]);
	const track = many(60, f => (R.chance(0.2) ? R.pick([null, { yaw: 0, pitch: 0 }]) : { s: f * 0.07, yaw: M.n(-3, 3), pitch: 0 })), shotOf = { startFrame: R.int(0, 30), endFrame: R.int(30, 70) }, length = 4.1;
	return { cam, sample, look, t, position, left, track, shot: shotOf, length, turn: turn ?? null, applied: head.applyRailHead(sample, hd, turn), from: head.headFromLook(hd, sample, look), hand: plain(head.railHandTurn({ camera: sample, head: hd }, position, look, left)), view: head.railViewAt(track, shotOf, { length }, t), shown: head.railShownPitchDeg(cam, 7), toggled: head.toggleRailHeadFollow(hd, sample) }; });
all.rails = many(700, () => { const count = M.odd(R.pick([R.int(0, 12), R.int(10, 300), M.n(5, 90)])), r = M.odd({ startFrame: M.odd(M.n(-9, 200, 1)), endFrame: M.odd(M.n(-9, 300, 1)), mode: R.pick(["range", "off", "range", "x"]) }), delta = M.odd(M.n(-90, 90, 1)), frame = M.odd(M.n(-20, 300, 1)), edge = R.pick(["start", "end", "x"]), points = R.pick([null, [{ x: 1, z: 2 }], [{ x: 1, z: 2 }, { x: 2, z: 2 }], [{ x: 1, z: 2 }, { x: 2 }]]), follow = R.chance(0.8), plain0 = v => (v === undefined ? null : v);
	const both = Number.isFinite(r?.startFrame) && Number.isFinite(r?.endFrame);          // frames that are no numbers: NaN there, null here
	const s = attempt(() => rail.resolveRailSchedule({ railFollow: r, cameraRail: points, frameCount: count }));
	return { count, r, delta, frame, edge, points, follow, whole: plain0(rail.defaultRailRange(count)), anew: plain0(rail.railFollowForNewGeometry(r, count)), clamped: rail.clampRailRange(r, count), moved: both ? rail.moveRailRange(r, delta, count) : null, resized: both ? rail.resizeRailRange(r, edge, frame, count) : null, schedule: s, active: rail.activeAt(s, frame), owner: rail.railCameraOwner({ followEnabled: follow, railUsable: rail.isRailUsable(points), schedule: s, frame }) }; });
all.recorded = many(60, () => { const startFrame = R.int(0, 50), endFrame = startFrame + R.pick([0, 5, 90, 900]), rate = R.pick([24, 24, 30]), samples = many(R.pick([0, 1, 4, 60, 1500]), i => (R.chance(0.03) ? M.odd(null, 0.5) : { seconds: M.odd(i * M.n(0, 0.05), 0.01), framing: R.chance(0.02) ? null : { yaw: i } })); return { samples: plain(samples), startFrame, endFrame, rate, want: J(attempt(() => perf.cameraPerformanceKeys(samples, { startFrame, endFrame, fps: rate }))) }; });
all.optics = many(300, () => { const v = plain(M.optics()) ?? null, fov = M.n(14, 90), aspect = R.pick(Object.values(shot.SHOT_ASPECT_RATIOS)), cam = new three.PerspectiveCamera(fov, aspect, 0.05, 100), good = optics.repairOptics(v); optics.applyCameraOptics(cam, good); const e = cam.projectionMatrix.elements;
	const a = { x: M.n(-9, 9), y: 1, z: M.n(-9, 9) }, b = M.odd({ x: M.n(-9, 9), y: M.n(0, 3), z: M.n(-9, 9) }, 0.1); return { v, want: J(good), fov, aspect, matrix: [e[0], e[5], e[8], e[9]], a, b, far: optics.focusDistance(a, b) }; });
all.reviews = many(300, () => { const v = plain(M.odd(M.review(10, 40))) ?? null, f = R.int(8, 42), good = review.repairReview(v, { startFrame: 10, endFrame: 40 }); return { v, want: J(good), open: J(review.repairReview(v)), f, on: J(review.reviewAtFrame(good, f)) }; });
all.codes = many(80, i => { const f = i < 5 ? [0, 23, 24, 86400, -3][i] : M.n(0, 3e5, 1), rate = R.pick([24, 24, 30, 23.976, 0]); return [f, rate, review.timecodeAt(f, rate)]; });
all.lenses = many(400, () => { const id = R.pick([...Object.keys(shot.SENSOR_FORMATS), "imax", null]), aspect = M.odd(R.pick(Object.values(shot.SHOT_ASPECT_RATIOS)), 0.1), fov = M.n(0.1, 2.4), mm = M.n(8, 200); return { id, aspect, fov, mm, height: shot.usedSensorHeightMm(id, aspect), focal: shot.fovToFocalMm(fov, id, aspect), angle: shot.focalMmToFov(mm, id, aspect), prime: shot.nearestPrime(fov, id, aspect) }; });
all.aspects = ["16:9", "2.39:1", "9:16", "1:1", "4:3", "12:7", "fal 480P", "5:4", null].map(k => [k, shot.shotAspectRatio(k)]);
all.fits = many(60, () => { const rect = { x: M.n(-50, 50), y: M.n(-50, 50), w: M.n(1, 900), h: M.n(1, 900) }, aspect = M.n(0.3, 3); return { rect, aspect, want: frame.fitAspect(rect, aspect) }; });
all.guides = [...guides.GUIDE_MODES, "x"].map(m => ({ m, next: guides.nextGuideMode(m), want: guides.guideGeometry(m) }));
all.lensed = many(200, () => { const s = { cameraKeys: many(R.int(0, 4), i => ({ id: `k${i}`, frame: R.int(0, 6), framing: M.framing() })), camera: JSON.parse(named(J(block.createCameraBlock(M.block())))) }, f = R.int(0, 6), fov = M.n(14, 90), mm = M.n(10, 100); return { s, f, fov, mm, want: named(J(lens.shotWithLens(s, f, fov, mm))) }; });
all.clock = many(300, i => [i, fps.toTimelineFrame(i)]);
all.extents = many(200, () => { const people = many(R.int(0, 4), i => ({ id: `c${i}`, ...(R.chance(0.7) ? { sessionMotion: M.odd({ frames: M.odd(R.int(1, 400)) }, 0.1) } : {}) })), active = R.pick([null, "c0", "c1"]), motion = R.pick([null, { frames: R.int(1, 500) }]), extra = M.odd(R.int(0, 300), 0.2), shots = many(R.int(0, 4), i => M.odd({ id: `s${i}`, startFrame: i * 50, endFrame: M.odd(i * 50 + R.int(0, 49), 0.1) }, 0.1)), now = R.int(24, 400), ends = R.int(0, 90), e = extent.timelineContentExtent(people, active, motion, extra);
	return { people, active, motion, extra, shots: plain(shots), now, extent: e, span: extent.timelineSpan(e, shots, now), end: shots[0]?.endFrame ?? 5, to: ends, moved: J(attempt(() => extent.shotsFollowingTake(shots.filter(Boolean), shots[0]?.endFrame ?? 5, ends))) }; });
all.notes = many(200, i => { const count = M.odd(R.int(0, 200)), f = M.odd(M.n(-9, 210, 1)), a = M.odd(M.n(-9, 210, 1)), b = M.odd(M.n(-9, 210, 1)), list = M.odd(many(R.int(0, 40), () => M.odd({ id: M.odd(`n${R.int(0, 60)}`), frame: M.odd(M.n(0, 99, 1)), frameStart: M.odd(M.n(0, 99, 1)), frameEnd: M.odd(M.n(0, 99, 1)), bone: M.odd("Hips"), takeId: M.odd(null) })));
	return { count, f, a, b, list, range: notes.clampNoteRange(f, a, b, count), made: J(notes.createTimelineNote({ id: "n", frame: f, frameCount: count })), kept: J(notes.normalizeTimelineNotes(list)), still: i % 99, stills: notes.noteStillFrames(i % 99, count) }; });

// documents: broken, old, of the future
all.documents = many(500, i => {
	const version = i % 10 === 9 ? R.pick([undefined, null, 0, 9, "4", 2.5, 1]) : 1 + (i % 8), count = R.pick([undefined, M.odd(R.int(1, 500)), 240, 240, 1e6]); let f = R.int(-3, 20);
	const shots = many(R.int(0, 6), () => { const a = f, b = a + R.int(0, 80); f = b + R.int(-10, 30); return M.odd(M.shot(a, b)); }), waypoints = M.odd(many(R.int(0, 6), () => M.odd({ id: M.odd("w"), frame: M.odd(M.n(-5, 200, 1)), x: M.odd(M.n(-9, 9)), z: M.n(-9, 9), heading: M.odd(M.n(-200, 200)) })));
	const body = { ...(version === undefined ? {} : { version }), ...(count === undefined ? {} : { frameCount: count }), waypoints, ...(R.chance(0.95) ? { shots: M.odd(shots, 0.02) } : {}) };
	if (version <= 2 || version === undefined) Object.assign(body, { followCam: M.odd({ enabled: R.chance(0.7), distance: M.odd(M.n(0, 20)), height: M.n(0, 3) }), cameraRail: M.odd(many(R.int(0, 4), () => ({ x: M.n(-9, 9), z: M.n(-9, 9) }))), railFollow: M.odd({ mode: "range", startFrame: R.int(0, 40), endFrame: R.int(20, 200) }), cameraKeys: M.keys(0, 200) });
	const raw = R.chance(0.02) ? R.pick(["", "{", "[]", "null", "5", "{\"version\":8,}", " {\"version\": 8, \"shots\": []} "]) : J(body);
	return { raw, want: counted(ids.createStableItemId, () => doc.readShotAuthoring(raw)), text: R.chance(0.5) || !raw.startsWith("{\"") || raw.endsWith(",}") ? null : attempt(() => ({ is: doc.serializeShotAuthoring(JSON.parse(raw)) })).is ?? null };
});

// chains of what somebody does to the cards
all.chains = many(60, i => {
	const count = R.int(60, 600); let state = i % 3 ? doc.createShotAuthoringDocument({ shots: many(R.int(1, 5), k => M.shot(k * 70, k * 70 + R.int(5, 60))), frameCount: count }).shots : [], frames = count; const first = J(state), steps = [];
	const id = () => (R.chance(0.04) || !state.length ? "nobody" : R.pick(state).id), key = s => (R.chance(0.05) || !s?.cameraKeys.length ? "no-key" : R.pick(s.cameraKeys).id);
	const text = counted(ids.createStableItemId, () => {
		const seen = [];
		for (let k = 0; k < 24; k += 1) {
			const f = M.odd(R.pick([R.int(-5, frames + 5), M.n(0, frames, 1)]), 0.03), framing = R.chance(0.06) ? null : plain(M.framing()), who = id(), name = M.odd(R.pick(M.names)), edge = R.pick(["start", "end", "start", "end", "middle"]), one = state.find(s => s.id === who), keyId = key(one), to = R.pick([5, 30, one?.startFrame ?? 0]), long = R.pick([undefined, 12, 90]);
			const op = R.pick(["cut", "cut", "add", "add", "add", "grow", "resize", "resize", "remove", "rename", "reorder", "reorder", "duplicate", "moveKey", "removeKey", "at"]);
			const got = attempt(() => ({ cut: () => cuts.cutAtFrame(state, who, f, framing), add: () => cuts.addShotAtFrame(state, f, frames, framing, long), grow: () => cuts.appendShotGrowingTake(state, frames, framing, 900), resize: () => cuts.resizeShot(state, who, edge, f, frames), remove: () => cuts.removeShot(state, who), rename: () => cuts.renameShot(state, who, name),
				reorder: () => cuts.reorderShot(state, who, f, frames), duplicate: () => cuts.duplicateShot(state, who, frames), moveKey: () => cuts.moveCameraKey(one?.cameraKeys ?? [], keyId, to), removeKey: () => cuts.removeCameraKey(one?.cameraKeys ?? [], keyId), at: () => cuts.shotIndexAtFrame(state, f) })[op]());
			const step = { op, who, f, framing, edge, name, keyId, to, ...(long === undefined ? {} : { long }), frames, index: state.findIndex(s => s.id === who) }; steps.push(step); seen.push(got);
			if (got && !got.error && op === "grow") { state = got.shots; frames = got.frameCount; } else if (Array.isArray(got) && !op.endsWith("Key")) state = got;
		}
		return { steps, seen };
	});
	const all = JSON.parse(text); return { first, steps: all.steps, seen: all.seen.map(v => J(v)) };
});
all.canon = many(200, () => { const list = plain(M.odd(many(R.int(0, 6), () => M.odd(R.pick([M.block(), { id: "a", b: 1 }, { b: 1, a: { id: 3, c: [1, null, "x"] } }]))))) ?? null, used = R.pick([[], ["a"]]); return { list, used, want: J(ids.normalizeStableItems(list, "thing", new Set(used))) }; });
fs.writeFileSync(out, J(all)); console.log(`[ref] shots: ${Object.entries(all).map(([k, v]) => `${k} ${v.length}`).join(", ")}`);
