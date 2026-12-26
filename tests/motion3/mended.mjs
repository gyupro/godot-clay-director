// Loads CozyClay with the few lines changed where the port leaves it on purpose, so that everything else can be compared to the last digit.
// License: AGPL-3.0-or-later (godot_clay).
//   overlap.js  an arm's trail is picked by a hash of every digit of its key's frame: once a retime has moved the keys off whole frames the last
//               bit of any sum changes the take. The frame the key was written at is hashed, so a retime changes no key's side (retime.js and
//               channels.js carry it along as `at`; a take with no retime stays as it is).
//   clear.js    a foot nearest a box's top or bottom face has no side to go back out of: the zero move becomes 0 / 0 and the foot's target NaN.
import { registerHooks } from "node:module";
const MENDS = {
	"/motion3/compiler/overlap.js": ["unit(`${seed}|${f}`)", "unit(`${seed}|${Math.round((keyFrames[i].at ?? f) * 100) / 100}`)"],
	"/motion3/compiler/channels.js": [".push({ f: key.f, value,", ".push({ f: key.f, at: key.at ?? key.f, value,"],
	"/motion3/fix/retime.js": ["({ ...k, f: map(k.f) })", "({ ...k, f: map(k.f), at: k.at ?? k.f })"],
	"/motion3/fix/clear.js": ["h = Math.hypot(n[0], n[2]) || 1;", "h = Math.hypot(n[0], n[2]); if (!h) return null;"],
};
registerHooks({ load(url, context, next) {
	const got = next(url, context), mend = Object.entries(MENDS).find(([file]) => url.endsWith(file))?.[1];
	if (!mend) return got;
	const text = Buffer.from(got.source).toString("utf8");
	if (text.split(mend[0]).length !== 2) throw new Error(`${url}: not the line expected: ${mend[0]}`);
	return { ...got, source: text.replace(mend[0], () => mend[1]) };
} });
