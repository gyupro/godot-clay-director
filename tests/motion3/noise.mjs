// Lets a reference ask what the original makes of a take when its joints carry the grain of a 32-bit position: `shake(metres, seed)` adds a hash of the
// frame and the joint to every joint compile.js solves, shake(0) none; a seed over 1000 hashes the joint's place as well, as rounding does: a joint solved anew
// for another elbow then lands a grain beside where it was, where without it the two are the same to the last bit; touch(metres) moves the skin the fingers close until they touch (a bisection of 8
// steps: a finger lands a whole step aside when it touches just so). A take the original itself turns into another by that is a tie, not an answer.
// License: AGPL-3.0-or-later (godot_clay). Import before the original is loaded.
import { registerHooks } from "node:module";
let size = 0, seed = 1;
export const shake = (m, n = 1) => { size = m; seed = n; };
globalThis.__touch = 0;
export const touch = m => { globalThis.__touch = m; };
globalThis.__shake = (s, f) => {
	if (!size) return;
	let h = Math.imul(f + 1, 2654435761) ^ Math.imul(seed, 40503);
	for (const p of s.P) for (let i = 0; i < 3; i++) { if (seed > 1000) h ^= Math.round(p[i] * 1e12) | 0; h = Math.imul(h ^ (h >>> 15), 2246822519) + 3266489917 | 0; p[i] += size * ((h >>> 0) / 2 ** 31 - 1); }
};
const CHANGED = {
	"/motion3/compiler/compile.js": ["diag.frame = f;\n\treturn { s, diag, c };", "diag.frame = f; globalThis.__shake(s, f);\n\treturn { s, diag, c };"],
	"/motion3/compiler/finger-close.js": ["capsuleDepth(e, points[i], points[i + 1], r));", "capsuleDepth(e, points[i], points[i + 1], r) + globalThis.__touch);"],
};
registerHooks({ load(url, context, next) {
	const got = next(url, context), change = Object.entries(CHANGED).find(([file]) => url.endsWith(file))?.[1];
	if (!change) return got;
	const text = Buffer.from(got.source).toString("utf8");
	if (text.split(change[0]).length !== 2) throw new Error(`${url}: not the line expected`);
	return { ...got, source: text.replace(change[0], () => change[1]) };
} });
