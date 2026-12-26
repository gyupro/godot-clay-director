// A picture's bytes (four a pixel, rows from the top) as a PNG file, for the references.      License: AGPL-3.0-or-later (godot_clay).
import zlib from "node:zlib";
const crc = b => { let c = ~0; for (const x of b) { c ^= x; for (let k = 0; k < 8; k += 1) c = c & 1 ? (c >>> 1) ^ 0xedb88320 : c >>> 1; } return ~c >>> 0; };
const chunk = (name, data) => { const n = Buffer.alloc(4), c = Buffer.alloc(4), d = Buffer.concat([Buffer.from(name), data]); n.writeUInt32BE(data.length); c.writeUInt32BE(crc(d)); return Buffer.concat([n, d, c]); };
export function png(w, h, data) {
	const head = Buffer.alloc(13), rows = Buffer.alloc((w * 4 + 1) * h); head.writeUInt32BE(w, 0); head.writeUInt32BE(h, 4); head[8] = 8; head[9] = 6;
	for (let y = 0; y < h; y += 1) rows.set(data.subarray(y * w * 4, (y + 1) * w * 4), y * (w * 4 + 1) + 1);
	return Buffer.concat([Buffer.from([0x89, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", head), chunk("IDAT", zlib.deflateSync(rows)), chunk("IEND", Buffer.alloc(0))]);
}
