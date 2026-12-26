// Lets the original's command files load without its editor: a package that is not here or a React file becomes a module whose functions say so when they are
// called. No call of the comparisons gets that far.   License: AGPL-3.0-or-later (godot_clay).
import { registerHooks } from "node:module"; import fs from "node:fs";
registerHooks({
	resolve(name, context, next) { try { if (/\.jsx$/.test(name)) throw 0; return next(name, context); } catch { return { url: `stub:${encodeURIComponent(name)}?${encodeURIComponent(context.parentURL)}`, shortCircuit: true }; } },
	load(url, context, next) {
		if (!url.startsWith("stub:")) return next(url, context);
		const [name, from] = url.slice(5).split("?").map(decodeURIComponent), names = new Set();
		for (const m of fs.readFileSync(new URL(from), "utf8").matchAll(/import\s+(?:\w+\s*,\s*)?\{([^}]*)\}\s*from\s*["']([^"']+)["']/g)) if (m[2] === name) for (const n of m[1].split(",")) if (n.trim()) names.add(n.trim().split(/\s+as\s+/)[0]);
		return { format: "module", shortCircuit: true, source: `export default null;\n${[...names].map(n => `export function ${n}() { throw new Error("${n} is not here"); }`).join("\n")}` };
	},
});
