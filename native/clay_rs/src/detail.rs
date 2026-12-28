//! Lumps on a clay surface: the twin of look/sculpt_detail.gd from the welding on, and of noise3 and fbm3 in look/sculpt_noise.gd. After CozyClay 3.2.2 src/sculpt-detail.js and
//! src/sculpt-noise.js.   License: AGPL-3.0-or-later (godot_clay).
use crate::num::{maxf, minf};
use godot::prelude::*;
use std::collections::HashMap;

const MAX_TRIANGLES: usize = 40000;
const CREASE_COS: f64 = 0.42261826174069944;
const PATTERNS: [&[usize]; 8] = [&[0, 1, 2], &[0, 3, 2, 3, 1, 2], &[1, 4, 0, 4, 2, 0], &[3, 1, 4, 0, 3, 4, 0, 4, 2], &[2, 5, 1, 5, 0, 1], &[5, 0, 3, 2, 5, 3, 2, 3, 1], &[4, 2, 5, 1, 4, 5, 1, 5, 0], &[0, 3, 5, 3, 1, 4, 5, 4, 2, 3, 4, 5]];
const GRADIENTS: [f64; 36] = [1., 1., 0., -1., 1., 0., 1., -1., 0., -1., -1., 0., 1., 0., 1., -1., 0., 1., 1., 0., -1., -1., 0., -1., 0., 1., 1., 0., -1., 1., 0., 1., -1., 0., -1., -1.];

fn mix(value: i64) -> u32 {
	let v = value as u32; let mut h = (v ^ (v >> 16)).wrapping_mul(0x7feb352d);
	h = (h ^ (h >> 15)).wrapping_mul(0x846ca68b); h ^ (h >> 16)
}
fn fade(t: f64) -> f64 { t * t * t * (t * (t * 6.0 - 15.0) + 10.0) }
fn lerp(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
fn noise3(x: f64, y: f64, z: f64, seed: i64) -> f64 {
	let (bx, by, bz) = (x.floor(), y.floor(), z.floor()); let (ix, iy, iz) = (bx as i64, by as i64, bz as i64); let (fx, fy, fz) = (x - bx, y - by, z - bz);
	let mut c = [0.0; 8];
	for (i, out) in c.iter_mut().enumerate() {
		let (dx, dy, dz) = (i & 1, i >> 1 & 1, i >> 2);
		let h = mix(ix.wrapping_add(dx as i64).wrapping_mul(0x8da6b343) ^ iy.wrapping_add(dy as i64).wrapping_mul(0xd8163841) ^ iz.wrapping_add(dz as i64).wrapping_mul(0xcb1ab31f) ^ seed);
		let g = (h % 12) as usize * 3; *out = GRADIENTS[g] * (fx - dx as f64) + GRADIENTS[g + 1] * (fy - dy as f64) + GRADIENTS[g + 2] * (fz - dz as f64);
	}
	let (u, v, w) = (fade(fx), fade(fy), fade(fz));
	lerp(lerp(lerp(c[0], c[1], u), lerp(c[2], c[3], u), v), lerp(lerp(c[4], c[5], u), lerp(c[6], c[7], u), v), w)
}
fn fbm3(x: f64, y: f64, z: f64, seed: i64) -> f64 {
	let (mut total, mut amplitude, mut frequency) = (0.0, 1.0, 1.0);
	for octave in 0..4 { total += amplitude * noise3(x * frequency, y * frequency, z * frequency, seed.wrapping_add(octave)); amplitude /= 2.0; frequency *= 2.0; }
	total / 1.875
}

/// Which welded point every corner belongs to, and how many of those there are.
fn weld(p: &[f64], eps: f64) -> (Vec<usize>, usize) {
	let mut table: HashMap<[i64; 3], usize> = HashMap::with_capacity(p.len() / 9); let at = |v: f64| (v / eps + 0.5).floor() as i64;
	let ids = p.chunks_exact(3).map(|q| { let n = table.len(); *table.entry([at(q[0]), at(q[1]), at(q[2])]).or_insert(n) }).collect(); (ids, table.len())
}
fn subdivide(mut p: Vec<f64>, max_edge: f64) -> Vec<f64> {
	let limit = max_edge * max_edge;
	for _ in 0..10 {
		let masks: Vec<usize> = p.chunks_exact(9).map(|t| (0..3).fold(0, |m, e| { let (a, b) = (3 * e, 3 * ((e + 1) % 3)); let (x, y, z) = (t[a] - t[b], t[a + 1] - t[b + 1], t[a + 2] - t[b + 2]); if x * x + y * y + z * z > limit { m | 1 << e } else { m } })).collect();
		let next: usize = masks.iter().map(|m| PATTERNS[*m].len() / 3).sum(); if next == masks.len() || next > MAX_TRIANGLES { break; }
		let mut out = Vec::with_capacity(next * 9);
		for (t, m) in p.chunks_exact(9).zip(&masks) { for c in PATTERNS[*m] { let (a, b) = if *c < 3 { (*c, *c) } else { (c - 3, (c - 2) % 3) }; for k in 0..3 { out.push((t[a * 3 + k] + t[b * 3 + k]) / 2.0); } } }
		p = out;
	}
	p
}
fn face_normals(p: &[f64]) -> Vec<f64> {
	let mut out = Vec::with_capacity(p.len() / 3);
	for t in p.chunks_exact(9) { let (ax, ay, az, bx, by, bz) = (t[3] - t[0], t[4] - t[1], t[5] - t[2], t[6] - t[0], t[7] - t[1], t[8] - t[2]); out.extend([ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx]); }
	out
}
fn creased(p: &[f64], ids: &[usize], count: usize) -> Vec<Vector3> {
	let faces = face_normals(p); let mut unit = Vec::with_capacity(faces.len());
	for s in faces.chunks_exact(3) { let l = (s[0] * s[0] + s[1] * s[1] + s[2] * s[2]).sqrt(); let l = if l != 0.0 { l } else { 1.0 }; unit.extend([s[0] / l, s[1] / l, s[2] / l]); }
	let mut start = vec![0usize; count + 1]; for id in ids { start[id + 1] += 1; } for id in 0..count { start[id + 1] += start[id]; }
	let mut fill = start.clone(); let mut around = vec![0usize; ids.len()]; for (v, id) in ids.iter().enumerate() { around[fill[*id]] = v / 3; fill[*id] += 1; }
	ids.iter().enumerate().map(|(v, id)| {
		let o = 3 * (v / 3); let own = [unit[o], unit[o + 1], unit[o + 2]]; let flat = own == [0.0; 3]; let (mut x, mut y, mut z) = (0.0, 0.0, 0.0);
		for n in &around[start[*id]..start[id + 1]] { let g = 3 * n; if !flat && unit[g] * own[0] + unit[g + 1] * own[1] + unit[g + 2] * own[2] < CREASE_COS { continue; } x += faces[g]; y += faces[g + 1]; z += faces[g + 2]; }
		let l = (x * x + y * y + z * z).sqrt(); if l > 0.0 { Vector3::new((x / l) as f32, (y / l) as f32, (z / l) as f32) } else { Vector3::new(0.0, 1.0, 0.0) }
	}).collect()
}

/// corners: three for each triangle, already shrunk by `relief`. say: [weld distance, longest edge, relief, frequency, offset x, y, z, flip]. Gives [positions, normals].
pub fn apply(corners: &[Vector3], say: &[f64], seed: i64) -> Option<(Vec<Vector3>, Vec<Vector3>)> {
	if say.len() != 8 || corners.len() % 3 != 0 { return None; }
	let (eps, max_edge, relief, freq, off, flip) = (say[0], say[1], say[2], say[3], &say[4..7], say[7]);
	let mut p: Vec<f64> = corners.iter().flat_map(|v| [v.x as f64, v.y as f64, v.z as f64]).collect();
	let (ids, count) = weld(&p, eps); let mut first = vec![usize::MAX; count];
	for (v, id) in ids.iter().enumerate() { if first[*id] == usize::MAX { first[*id] = v; } else { for k in 0..3 { p[3 * v + k] = p[3 * first[*id] + k]; } } }
	let mut p = subdivide(p, max_edge); let (ids, count) = weld(&p, eps); let faces = face_normals(&p); let mut normal = vec![0.0; count * 3]; let mut lift = vec![f64::NAN; count];
	for (v, id) in ids.iter().enumerate() {
		for k in 0..3 { normal[3 * id + k] += faces[3 * (v / 3) + k]; }
		if lift[*id].is_nan() { lift[*id] = fbm3(flip * p[3 * v] * freq + off[0], p[3 * v + 1] * freq + off[1], p[3 * v + 2] * freq + off[2], seed).abs(); }
	}
	let (low, high) = lift.iter().fold((f64::INFINITY, f64::NEG_INFINITY), |(a, b), v| (minf(a, *v), maxf(b, *v))); let span = if high - low == 0.0 { 1.0 } else { high - low };
	for (v, id) in ids.iter().enumerate() {
		let n = &normal[3 * id..3 * id + 3]; let l = (n[0] * n[0] + n[1] * n[1] + n[2] * n[2]).sqrt(); if !(l > 0.0) { continue; }
		let push = (relief * (lift[*id] - low)) / span / l; for k in 0..3 { p[3 * v + k] += n[k] * push; }
	}
	let nor = creased(&p, &ids, count); Some((p.chunks_exact(3).map(|q| Vector3::new(q[0] as f32, q[1] as f32, q[2] as f32)).collect(), nor))
}
