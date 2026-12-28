//! Looks for faults in pictures that follow each other: places that flash up, loose specks, dents in the outline, and sides that are not alike.
//! Pictures come in one after another; each is judged as soon as the three after it are there. A tool for making characters: it has no twin in GDScript, a loop over every point would take minutes there.
//! License: AGPL-3.0-or-later (godot_clay).
use godot::prelude::*;
use std::collections::{HashMap, VecDeque};

const FAR: usize = 3; // pictures looked at on either side
const LINE: u8 = 45; // darker: ground or drawn line
const SKIN: u8 = 150; // darker: something drawn on the skin

struct Pic { name: i64, grey: Vec<u8>, dent: Vec<bool> }

/// Darkest (or lightest) within `r` across and `q` down.
fn extreme(a: &[u8], w: usize, h: usize, r: usize, q: usize, dark: bool) -> Vec<u8> {
	let pick = |x: u8, y: u8| if dark { x.min(y) } else { x.max(y) };
	let mut t = a.to_vec(); let mut o = a.to_vec();
	for y in 0..h { let row = &a[y * w..(y + 1) * w]; let out = &mut t[y * w..(y + 1) * w]; for d in 1..=r.min(w - 1) { for x in 0..w - d { out[x] = pick(out[x], row[x + d]); } for x in d..w { out[x] = pick(out[x], row[x - d]); } } }
	o.copy_from_slice(&t);
	for y in 0..h { for v in y.saturating_sub(q)..(y + q + 1).min(h) { if v != y { let (from, to) = (v * w, y * w); for x in 0..w { o[to + x] = pick(o[to + x], t[from + x]); } } } }
	o
}
/// A mask grown by a disc of radius `r`.
fn grown(m: &[bool], w: usize, h: usize, r: f32) -> Vec<bool> {
	let n = r as i64; let mut o = vec![false; w * h]; let mut sum = vec![0u32; w + 1];
	for y in 0..h {
		for x in 0..w { sum[x + 1] = sum[x] + m[y * w + x] as u32; }
		if sum[w] == 0 { continue; }
		for d in -n..=n { let v = y as i64 + d; if v < 0 || v >= h as i64 { continue; } let k = (r * r - (d * d) as f32).sqrt() as usize; let to = &mut o[v as usize * w..(v as usize + 1) * w]; for (x, t) in to.iter_mut().enumerate() { *t |= sum[(x + k + 1).min(w)] > sum[x.saturating_sub(k)]; } }
	}
	o
}
/// Gaps narrower than the disc are filled. Outside the picture counts as filled when shrinking, so its rim leaves nothing.
fn closed(m: &[bool], w: usize, h: usize, r: f32) -> Vec<bool> { let mut g: Vec<bool> = grown(m, w, h, r).iter().map(|x| !x).collect(); g = grown(&g, w, h, r); g.iter().map(|x| !x).collect() }
/// Connected places: [points, x0, y0, x1, y1, a point of it], and which place every point belongs to (0 none).
fn places(m: &[bool], w: usize, h: usize) -> (Vec<[usize; 6]>, Vec<u32>) {
	let mut of = vec![0u32; w * h]; let mut list = vec![]; let mut todo = vec![];
	for s in 0..w * h {
		if !m[s] || of[s] != 0 { continue; }
		let no = list.len() as u32 + 1; let mut q = [0, w, h, 0, 0, s]; of[s] = no; todo.push(s);
		while let Some(i) = todo.pop() {
			let (x, y) = (i % w, i / w); q[0] += 1; q[1] = q[1].min(x); q[2] = q[2].min(y); q[3] = q[3].max(x + 1); q[4] = q[4].max(y + 1);
			let mut go = |j: usize| if m[j] && of[j] == 0 { of[j] = no; todo.push(j); };
			if x > 0 { go(i - 1); } if x + 1 < w { go(i + 1); } if y > 0 { go(i - w); } if y + 1 < h { go(i + w); }
		}
		list.push(q);
	}
	(list, of)
}
/// Dents in the outline: what a large disc cannot reach from outside. Drawn lines are closed first.
fn dents(g: &[u8], w: usize, h: usize) -> Vec<bool> {
	let m = closed(&g.iter().map(|x| *x > LINE).collect::<Vec<_>>(), w, h, 4.2); let (list, of) = places(&m.iter().map(|x| !x).collect::<Vec<_>>(), w, h);
	let out: Vec<bool> = list.iter().map(|q| q[0] > 400 && (q[1] == 0 || q[2] == 0 || q[3] == w)).collect(); let solid: Vec<bool> = of.iter().map(|k| *k == 0 || !out[*k as usize - 1]).collect();
	closed(&solid, w, h, 7.1).iter().zip(&solid).map(|(a, b)| *a && !b).collect()
}
/// What in `b` is darker or lighter than everything between `lo` and `hi`, evened over (2r+1)^2 points; the strongest place: how much, x, y.
fn beyond(b: &[u8], lo: &[u8], hi: &[u8], w: usize, h: usize, r: usize, skip: Option<[usize; 4]>) -> (f32, usize, usize) {
	let mut s = vec![0u32; (w + 1) * (h + 1)];
	for y in 0..h { let mut row = 0; for x in 0..w { let i = y * w + x; let off = skip.is_some_and(|q| x >= q[0] && y >= q[1] && x < q[2] && y < q[3]); if !off { row += (lo[i].saturating_sub(b[i]) + b[i].saturating_sub(hi[i])) as u32; } s[(y + 1) * (w + 1) + x + 1] = s[y * (w + 1) + x + 1] + row; } }
	let mut best = (0u32, 0, 0); let n = 2 * r + 1;
	if w < n || h < n { return (0.0, 0, 0); }
	for y in 0..=h - n { for x in 0..=w - n { let v = s[(y + n) * (w + 1) + x + n] + s[y * (w + 1) + x] - s[y * (w + 1) + x + n] - s[(y + n) * (w + 1) + x]; if v > best.0 { best = (v, x + r, y + r); } } }
	(best.0 as f32 / (n * n) as f32, best.1, best.2)
}
fn count(w: usize, h: usize, x: usize, y: usize, rx: usize, ry: usize, f: impl Fn(usize) -> bool) -> usize { let mut n = 0; for v in y.saturating_sub(ry)..(y + ry + 1).min(h) { for u in x.saturating_sub(rx)..(x + rx + 1).min(w) { n += f(v * w + u) as usize; } } n }

/// add(name, picture) for each picture in turn -> what is wrong with one of the pictures before: [name, kind, how much, x, y] again and again. Kinds: 0 flashes up, 1 speck, 2 dent, 3 sides not alike.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
struct ClayNativePicture { w: usize, h: usize, last: VecDeque<Pic>, seen: HashMap<i64, Vec<u8>>, skip: Vec<i32> }

#[godot_api]
impl ClayNativePicture {
	/// Pictures are `w` wide; only their upper `h` rows are looked at.
	#[func]
	fn start(&mut self, w: i64, h: i64) { self.w = w.clamp(0, 8192) as usize; self.h = h.clamp(0, 8192) as usize; self.last.clear(); self.seen.clear(); }

	/// RGBA8. `other` is the name of the picture that should be the mirror image (or -1); `skip` x0 y0 x1 y1: a place that may differ there.
	#[func]
	fn add(&mut self, name: i64, rgba: PackedByteArray, other: i64, skip: PackedInt32Array) -> PackedFloat32Array {
		let (w, h) = (self.w, self.h); let mut out: Vec<f32> = vec![]; let raw = rgba.as_slice();
		if w < 32 || h < 32 || raw.len() < w * h * 4 { return PackedFloat32Array::new(); }
		let grey: Vec<u8> = raw[..w * h * 4].chunks_exact(4).map(|p| ((p[0] as u16 + p[1] as u16 + p[2] as u16) / 3) as u8).collect(); let dent = dents(&grey, w, h);
		if other >= 0 {
			if let Some(o) = self.seen.get(&other) {
				let mut m = vec![0u8; w * h]; for y in 0..h { for x in 1..w { m[y * w + x] = o[y * w + w - x]; } m[y * w] = o[y * w + w - 1]; }
				let s = skip.as_slice(); let s = if s.len() == 4 && s.iter().all(|v| *v >= 0) { Some([s[0] as usize, s[1] as usize, s[2] as usize, s[3] as usize]) } else { None };
				let q = beyond(&grey, &extreme(&m, w, h, 3, 3, true), &extreme(&m, w, h, 3, 3, false), w, h, 4, s); out.extend([name as f32, 3.0, q.0, q.1 as f32, q.2 as f32]);
			}
		}
		self.seen.insert(name, grey.clone()); self.last.push_back(Pic { name, grey, dent }); if self.last.len() > 2 * FAR + 1 { self.last.pop_front(); }
		if self.last.len() == 2 * FAR + 1 { self.judge(&mut out); }
		PackedFloat32Array::from(out)
	}
}
impl ClayNativePicture {
	fn judge(&self, out: &mut Vec<f32>) {
		let (w, h) = (self.w, self.h); let (a, b, c) = (&self.last[FAR - 1], &self.last[FAR], &self.last[FAR + 1]); let name = b.name as f32;
		// something that moves on is found within 13 points beside it, before or after
		let two = |dark: bool| -> Vec<u8> { extreme(&a.grey, w, h, 13, 3, dark).iter().zip(&extreme(&c.grey, w, h, 13, 3, dark)).map(|(p, q)| if dark { *p.min(q) } else { *p.max(q) }).collect() };
		let q = beyond(&b.grey, &two(true), &two(false), w, h, 2, None); out.extend([name, 0.0, q.0, q.1 as f32, q.2 as f32]);
		let (list, of) = places(&b.grey.iter().map(|v| *v <= SKIN).collect::<Vec<_>>(), w, h);
		for (k, s) in list.iter().enumerate() {
			if s[0] < 2 || s[0] > 40 || s[3] - s[1] > 14 || s[4] - s[2] > 14 { continue; }
			let (x, y) = ((s[1] + s[3]) / 2, (s[2] + s[4]) / 2); let there = |p: &Pic| count(w, h, x, y, 9, 9, |i| p.grey[i] < SKIN);
			if (there(a).min(there(c)) as f32) < s[0] as f32 * 0.4 { let mut low = 255; for v in s[2]..s[4] { for u in s[1]..s[3] { if of[v * w + u] as usize == k + 1 { low = low.min(b.grey[v * w + u]); } } } out.extend([name, 1.0, (SKIN - low.min(SKIN)) as f32 * (s[0] as f32).sqrt() / 6.0, x as f32, y as f32]); }
		}
		for s in &places(&b.dent, w, h).0 {
			if s[0] < 8 { continue; }
			let (x, y) = ((s[1] + s[3]) / 2, (s[2] + s[4]) / 2); let usual = [0, 1, 2 * FAR - 1, 2 * FAR].iter().map(|k| count(w, h, x, y, 22, 12, |i| self.last[*k].dent[i])).max().unwrap_or(0);
			if s[0] > usual { out.extend([name, 2.0, (s[0] - usual) as f32, x as f32, y as f32]); }
		}
	}
}
