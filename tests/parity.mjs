// tests/parity.mjs — numeric check of the GDScript camera port (addons/godot_clay) against CozyClay itself.
// License: AGPL-3.0-or-later (godot_clay).
//   node tests/parity.mjs make  <cases.json>                evaluate the CozyClay modules (read-only import) -> cases + expected values
//   node tests/parity.mjs check <cases.json> <godot.json>   compare with the output of tests/parity.gd
// Env COZYCLAY = the cozyclay package folder (npm install -g cozyclay; default: <npm root -g>/cozyclay, set by tests/parity.sh).
// One command for both steps: bash tests/parity.sh
import fs from "node:fs";
import { pathToFileURL } from "node:url";
const CC = process.env.COZYCLAY;
if (!CC || !fs.existsSync(`${CC}/src/camera-move.js`)) { console.error(`cozyclay not found (COZYCLAY=${CC}). npm install -g cozyclay, or set COZYCLAY to the package folder.`); process.exit(2); }
const imp = (f) => import(pathToFileURL(`${CC}/src/${f}`).href);
const [mode, casesPath, godotPath] = process.argv.slice(2);

if (mode === "make") {
	const mv = await imp("camera-move.js"), shot = await imp("shot.js"), fol = await imp("camera-follow.js");
	const mono = await imp("monotone-cubic.js"), env = await imp("speed-envelope.js");
	const DEG = 180 / Math.PI;
	const toCC = (f) => ({ pos: { x: f.x, y: f.y, z: f.z }, yaw: f.yaw, pitch: f.pitch, fovDeg: shot.focalMmToFov(f.mm) * DEG });
	const flat = (r) => [r.pos.x, r.pos.y, r.pos.z, r.yaw, r.pitch, r.fovDeg];
	const F = (x, y, z, yaw, pitch, mm) => ({ x, y, z, yaw, pitch, mm });
	const pairs = [
		{ a: F(40.2, 1.5, 4.0, 0.1, -0.05, 35), b: F(40.6, 1.45, 1.6, -0.2, -0.02, 85), anchor: [40.3, 0.2] },        // push-in
		{ a: F(3, 1.6, 4, 0.6435, -0.06, 50), b: F(-4, 1.2, 3, -0.9273, 0.04, 50), anchor: [0, 0] },                  // orbit
		{ a: F(121.5, 1.52, -0.87, 2.9, -0.3, 70), b: F(121.5, 2.9, -0.87, 2.9, -0.7, 40), anchor: [121.6, -1.9] },   // crane
		{ a: F(1, 1.5, 3, 3.0, 0, 24), b: F(1.02, 1.5, 3, -3.0, 0.3, 135), anchor: [1, -2] },                         // pan across the +-PI seam + zoom
		{ a: F(0.5, 0.4, 2.5, 0.19, 0.35, 28), b: F(0.4, 1.9, 6.5, 0.06, -0.1, 60), anchor: [0, 0] },                 // pull-out
	];
	const ts = [0, 0.1, 0.25, 0.5, 0.73, 0.9, 1];
	const out = { interp: [], classify: [], moveAt: {}, follow: {}, rail: {}, misc: {} };
	for (const p of pairs) {
		const anchor = { x: p.anchor[0], z: p.anchor[1] };
		out.interp.push({ ...p, ts, expect: ts.map((t) => flat(mv.interpolateFraming(toCC(p.a), toCC(p.b), anchor, t))) });
		const c = mv.classifyMove(toCC(p.a), toCC(p.b), { x: anchor.x, z: anchor.z, rot: 30 }, { durationS: 4 });
		out.classify.push({ a: p.a, b: p.b, anchor: p.anchor, rot: 30, dur: 4, expect: { id: c.id, tempo: c.tempo, from: c.from.sizeLabel, to: c.to.sizeLabel, level: c.from.levelLabel, dr: c.deltas.dr, dAzDeg: c.deltas.dAzDeg, sizeDrift: c.deltas.sizeDrift } });
	}
	const keys = [{ f: 10, fr: pairs[1].a }, { f: 40, fr: pairs[1].b }, { f: 100, fr: F(-1, 2.6, -4, -2.9, -0.4, 35) }];
	const frames = [0, 10, 17, 25, 40, 55, 77, 99, 100, 130];
	out.moveAt = { keys, anchor: [0, 0], frames, expect: frames.map((f) => flat(mv.cameraMoveAt(keys.map((k) => ({ frame: k.f, framing: toCC(k.fr) })), { x: 0, z: 0 }, f))) };

	// a walk: stand, straight, a 90 degree corner, stop
	const subj = [];
	for (let f = 0; f < 150; f += 1) {
		const u = Math.max(0, f - 12) / 24;                                  // seconds walking
		const d = Math.min(u * 1.3, 5.2);                                     // metres
		subj.push(d < 3 ? { x: 10 + d, y: 1.5 + 0.02 * Math.sin(f * 0.7), z: -2 } : { x: 13, y: 1.5 + 0.02 * Math.sin(f * 0.7), z: -2 - (d - 3) });
	}
	const fp = { distance: 2.4, height: 1.45, response: 0.6, aimResponse: 0.3, lead: 0.2, aimHeight: 1.3, pitchOffsetDeg: 3, orbitOffsetDeg: 35, maxSpeed: 2.5, initialDir: { x: 1, z: 0 } };
	out.follow = { subject: subj.map((s) => [s.x, s.y, s.z]), fps: 24, params: { ...fp, initialDir: [1, 0] },
		expect: fol.buildFollowTrack(subj, 24, fp).map((s) => [s.pos.x, s.pos.y, s.pos.z, s.yaw, s.pitch]) };
	const cps = [[8, 1], [11, 1.6], [14.5, 0.4], [15.5, -3.5]];
	const rail = fol.buildRail(cps.map(([x, z]) => ({ x, z })));
	const crane = { points: [{ t: 0, height: 1.2 }, { t: 0.4, height: 1.9 }, { t: 0.7, height: 1.7 }, { t: 1, height: 2.6 }] };
	const rawTiming = { cuts: [{ t: 0.5, d: 0.3 }], envelopes: [[0.2, 1, 1.8], [2, 1, 0.1, 0.4]] };
	const timing = env.createTiming(rawTiming);
	const rp1 = { distance: 2.5, height: 1.5, response: 0.5, aimResponse: 0.3, lead: 0.2, aimHeight: 1.35, maxDollySpeed: 3, craneHeight: crane, dollyTiming: timing };
	const rp2 = { response: 0.8, aimPerFrame: true, distanceInfluence: 0, pitchOffsetDeg: 0, railStartMode: "nearest" };
	const tr = (t) => t.map((s) => [s.pos.x, s.pos.y, s.pos.z, s.yaw, s.pitch, s.s]);
	out.rail = { cps, length: rail.length, npts: rail.points.length, subject: out.follow.subject, fps: 24,
		p1: { ...rp1, craneHeight: crane.points.map((p) => [p.t, p.height]), dollyTiming: rawTiming }, expect1: tr(fol.buildRailFollowTrack(subj, 24, rail, rp1)),
		p2: rp2, expect2: tr(fol.buildRailFollowTrack(subj, 24, rail, rp2)) };
	const kn = [{ t: 0, v: 1 }, { t: 0.2, v: 3 }, { t: 0.5, v: 2.5 }, { t: 0.9, v: 2.6 }, { t: 1, v: 0 }];
	const xs = [0, 0.05, 0.2, 0.33, 0.5, 0.71, 0.95, 1];
	const ff = fol.followFramingFromCamera({ x: 12.2, y: 1.72, z: 0.4 }, -0.11, { x: 10.5, z: -2 }, 1.35, { x: 0.6, z: -0.8 });
	out.misc = { knots: kn.map((k) => [k.t, k.v]), xs, rawTiming, mono: xs.map((x) => mono.monotoneCubicAt(kn, x)), timing: xs.map((x) => env.timingProgress(timing, x)),
		ease: xs.map((x) => mv.easeInOut(x)), fov: [12, 24, 35, 50, 85, 200].map((mm) => shot.focalMmToFov(mm) * DEG),
		arcs: [[3, -3], [-3, 3], [0.1, 6.2], [1, 4.2], [0, Math.PI]].map(([a, b]) => mv.shortestArc(a, b)),
		ffc: { cam: [12.2, 1.72, 0.4], pitch: -0.11, subj: [10.5, -2], aimHeight: 1.35, dir: [0.6, -0.8], expect: [ff.distance, ff.height, ff.pitchOffsetDeg, ff.orbitOffsetDeg] } };
	fs.writeFileSync(casesPath, JSON.stringify(out));
	console.log("wrote", casesPath);
} else {
	const c = JSON.parse(fs.readFileSync(casesPath, "utf8")), g = JSON.parse(fs.readFileSync(godotPath, "utf8"));
	let worst = 0, fails = 0;
	const angle = (i) => i === 3 || i === 4;
	const cmp = (name, a, b, wrap = false) => {
		let m = 0;
		if (a.length !== b.length) m = Infinity;
		a.forEach((row, r) => (Array.isArray(row) ? row : [row]).forEach((v, i) => {
			let d = Math.abs(v - (Array.isArray(b[r]) ? b[r][i] : b[r]));
			if (wrap && angle(i)) d = Math.min(d, Math.abs(d - 2 * Math.PI));
			if (!(d <= m)) m = d;
		}));
		if (Number.isFinite(m)) worst = Math.max(worst, m);
		if (!(m <= 1e-4)) fails += 1;
		console.log(`${m <= 1e-4 ? "ok  " : "FAIL"} ${name.padEnd(50)} max abs diff ${m.toExponential(2)}`);
	};
	c.interp.forEach((p, i) => cmp(`interpolateFraming pair ${i} (7 t values)`, p.expect, g.interp[i], true));
	cmp("cameraMoveAt 3 keys (10 frames)", c.moveAt.expect, g.moveAt, true);
	c.classify.forEach((p, i) => {
		const e = p.expect, r = g.classify[i];
		const same = e.id === r.id && e.tempo === r.tempo && e.from === r.from && e.to === r.to && e.level === r.level;
		if (!same) fails += 1;
		console.log(`${same ? "ok  " : "FAIL"} classifyMove pair ${i}: ${e.id} ${e.tempo}| ${e.from} -> ${e.to} | ${e.level}   (godot: ${r.id} ${r.tempo}| ${r.from} -> ${r.to} | ${r.level})`);
		cmp(`  deltas pair ${i} (dr, dAz, size drift)`, [[e.dr, e.dAzDeg, e.sizeDrift]], [[r.dr, r.dAzDeg, r.sizeDrift]]);
	});
	cmp(`buildFollowTrack (${c.follow.expect.length} frames)`, c.follow.expect, g.follow, true);
	cmp("buildRail (length, sample count)", [c.rail.length, c.rail.npts], [g.rail_length, g.rail_npts]);
	cmp("buildRailFollowTrack crane + timing + distance", c.rail.expect1, g.rail1, true);
	cmp("buildRailFollowTrack aimPerFrame, nearest start", c.rail.expect2, g.rail2, true);
	cmp("monotoneCubicAt", c.misc.mono, g.mono);
	cmp("timingProgress (createTiming)", c.misc.timing, g.timing);
	cmp("easeInOut", c.misc.ease, g.ease);
	cmp("focalMmToFov (degrees)", c.misc.fov, g.fov);
	cmp("shortestArc", c.misc.arcs, g.arcs);
	cmp("followFramingFromCamera", [c.misc.ffc.expect], [g.ffc]);
	console.log(fails ? `PARITY FAILED: ${fails} check(s)` : `PARITY OK: worst abs diff ${worst.toExponential(2)} (limit 1e-4)`);
	process.exit(fails ? 1 : 0);
}
