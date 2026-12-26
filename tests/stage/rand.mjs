// Random numbers and odd values for the stage references, from a fixed seed.   License: AGPL-3.0-or-later (godot_clay).
export function rand(seed) {
	let s = seed >>> 0;
	const next = () => { s = (s + 0x6d2b79f5) >>> 0; let t = Math.imul(s ^ (s >>> 15), s | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
	const R = { next, num: (a, b) => a + (b - a) * next(), int: (a, b) => Math.floor(a + (b - a + 1) * next()), pick: list => list[Math.floor(next() * list.length)], chance: p => next() < p, round: (a, b, d = 2) => Number((a + (b - a) * next()).toFixed(d)),
		some: (o, p = 0.5) => Object.fromEntries(Object.entries(o).filter(() => next() < p).map(([k, v]) => [k, typeof v === "function" ? v() : v])),
		odd: () => R.pick([null, "", "abc", "12", " 7 ", "-3.5", true, false, -1, 0, 1, 1e9, -1e9, [], {}, [3], [1, 2], 0.5, { x: 1 }, "#123", "cube"]) };
	return R;
}
