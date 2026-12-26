// Random shots, cameras and people for the references of tests/export, from a fixed seed.   License: AGPL-3.0-or-later (godot_clay).
import { rand } from "../stage/rand.mjs";
export { rand };
/** Everything a camera block can hold, now and then something odd; R: rand(seed). */
export function maker(R) {
	const odd = (v, p = 0.04) => (R.chance(p) ? R.odd() : v), n = (a, b, d = 3) => R.round(a, b, d);
	const framing = () => ({ pos: { x: n(-9, 9), y: n(0.1, 5), z: n(-9, 9) }, yaw: n(-7, 7), pitch: n(-1.6, 1.6), fovDeg: n(14, 90), ...(R.chance(0.3) ? { rollDeg: odd(n(-400, 400)) } : {}) });
	const timing = () => { const cuts = []; let t = 0, d = 0; while (R.chance(0.45) && cuts.length < 4) { t = n(t, 1); d = n(d, 1); cuts.push({ t: odd(t), d: odd(d) }); }
		return { cuts, envelopes: Array.from({ length: R.int(0, cuts.length + 1) }, () => (R.chance(0.1) ? R.odd() : Array.from({ length: R.int(1, 30) }, () => odd(n(0, 3))))) }; };
	const crane = () => (R.chance(0.15) ? { start: odd(n(0, 4)), end: odd(n(0, 4)) } : { points: Array.from({ length: R.int(0, 10) }, () => odd({ t: odd(R.pick([0, 1, 0.5, n(-0.2, 1.2)])), height: odd(n(-0.5, 5)), ...(R.chance(0.3) ? { yawDeg: odd(n(-400, 400)) } : {}), ...(R.chance(0.3) ? { pitchDeg: odd(n(-120, 120)) } : {}) })) });
	const block = (o = {}) => { const long = o.frames ?? 200, a = R.int(-5, long); return R.some({ mode: () => odd(R.pick(["keys", "follow", "rail", "rail", "rail"])),
		followCam: () => odd(R.some({ distance: () => odd(n(0, 20)), height: () => odd(n(0, 5)), response: () => odd(n(0, 4)), lead: () => odd(n(-1, 2)), railStartMode: () => R.pick(["head", "nearest", "tail"]), pitchOffsetDeg: () => odd(n(-200, 200)), orbitOffsetDeg: () => odd(n(-200, 200)) }), 0.03),
		cameraRail: () => (R.chance(0.1) ? R.pick([null, [], [{ x: 1, z: 2 }], "rail"]) : Array.from({ length: R.int(2, 7) }, () => (R.chance(0.03) && o.wild ? R.pick([null, { x: 1 }, { x: "a", z: 1 }, 5]) : { x: n(-9, 9), z: n(-9, 9), ...(R.chance(0.1) ? { y: 3 } : {}) }))),
		railFollow: () => odd(R.pick([{ mode: "range", startFrame: a, endFrame: a + R.int(-3, long) }, { mode: "range", startFrame: a, endFrame: a + R.int(-3, long) }, { mode: "off" }, null, { mode: "range", startFrame: 2.6 }, { mode: "x" }]), 0.03),
		craneHeight: () => odd(crane()), dollyTiming: () => odd(timing()), aim: () => odd(R.pick([{ ids: ["char-a"] }, { ids: ["char-a", "", 5, "cube-1", "b", "c", "d"], height: odd(n(0, 3)) }, { ids: ["char-b"], picked: odd(true, 0.3) }, { point: { x: n(-3, 3), y: n(0, 3), z: odd(n(-3, 3)) } }, { ids: [] }])),
		head: () => odd(R.pick([{ yawDeg: odd(n(-500, 500)), pitchDeg: odd(n(-200, 200)) }, { follow: false, yawDeg: n(-200, 200), pitchDeg: n(-100, 100) }, { follow: true }, { follow: false }, { yawDeg: 0.04 }])),
		focalMm: () => odd(n(-5, 135)), rollDeg: () => odd(R.pick([180, -180, 540, n(-400, 400)])), aimTake: () => odd({ startFrame: odd(R.int(-1, 30)), samples: Array.from({ length: R.int(0, 40) }, () => ({ yaw: n(-3, 3), pitch: odd(n(-1, 1), 0.002), roll: 1 })) }) }, 0.6); };
	const keys = (a, b, many = 6) => Array.from({ length: R.int(0, many) }, () => odd({ ...(R.chance(0.7) ? { id: odd(R.pick(["k1", "k2", `key-${R.int(0, 99)}`, " "])) } : {}), frame: odd(R.chance(0.9) ? R.int(a - 5, b + 5) : n(a, b)), framing: odd(R.chance(0.03) ? { ...framing(), pos: null } : framing(), 0.03), ...(R.chance(0.4) ? { ease: odd(R.pick(["easeInOut", "linear", "easeIn", "easeOut", "bounce", "toString"]), 0.1) } : {}) }, 0.03));
	const names = ["Shot 1", "  Opening ", "", "문을 여는 지훈", "a \"b\" \\ c", "line\nbreak", "🎬 두 사람", "a/b:c*d?", "Close-Up — Mina’s face", " ", "\t", "é e\u0301", "<b>&amp;</b>", "x".repeat(90)];
	const review = (a, b) => ({ burnIn: odd(R.chance(0.5)), comments: Array.from({ length: R.int(0, 4) }, () => odd({ id: odd(R.pick(["c1", " c2 ", undefined])), frame: odd(R.int(a - 3, b + 3)), text: odd(R.pick(names)), resolved: odd(true, 0.4) })),
		annotations: Array.from({ length: R.int(0, 3) }, () => odd({ id: odd("s1"), frame: odd(R.int(a - 3, b + 3)), color: odd(R.pick(["#ff0000", "#FFaa00", "red", "#12"])), points: odd(Array.from({ length: R.int(0, 6) }, () => odd([n(-0.1, 1), n(0, 1.1)]))) })) });
	const optics = () => odd({ shiftX: odd(n(-0.8, 0.8)), shiftY: odd(R.pick([0, n(-0.8, 0.8)])), focusTargetId: odd(R.pick([null, "char-a", " cube-1 ", ""])) });
	const shot = (a, b, o = {}) => ({ ...R.some({ id: () => odd(R.pick(["shot-a", "shot-b", `s${R.int(0, 9)}`, ""])), name: () => odd(R.pick(names)), endFrame: () => odd(b), subjectIds: () => odd(R.pick([["char-a"], ["char-a", "char-a", " ", 4, "char-b"], []])), targetModel: () => odd(R.pick(["veo-3", "kling-2", "seedance-2.5", "none"])), optics, review: () => odd(review(a, b)), kind: () => "board", caption: () => "old" }, 0.6),
		startFrame: odd(a), cameraKeys: odd(keys(a, b)), camera: odd(block({ frames: b - a, wild: true, ...o })) });
	return { R, odd, n, framing, timing, crane, block, keys, names, review, optics, shot };
}
/** Ids made while f runs, counted from 1: the clock stands still. */
export function counted(createStableItemId, f) {
	const real = Date.now; Date.now = () => 0;
	try { const base = Number(createStableItemId("x").split("-").at(-1)), out = f(); return JSON.stringify(out, null, 0)?.replace(/(shot|camera-key)-0-(\d+)/g, (_, k, i) => `${k}-new-${i - base}`); } finally { Date.now = real; }
}
