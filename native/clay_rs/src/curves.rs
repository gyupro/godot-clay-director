//! The curves of a take: a keyed channel frame by frame (compiler/channels.gd, Track.frames) and the walk's fits over its frames (compiler/walk_pelvis.gd).
//! License: AGPL-3.0-or-later (godot_clay); after CozyClay 3.3.10 src/motion3/compiler (AGPL-3.0-or-later).
use crate::num::{add, at2, clampf, cs, dot, ln, maxf, minf, scale, sn, sub, D3};
use crate::ClayNative;
use godot::global::{cos, exp, log, pow, sin};
use godot::prelude::*;
use std::f64::consts::PI;

type Row = PackedFloat64Array;

// ---------------------------------------------------------------- channels.gd, overlap.gd

fn slopes(x: &[f64], y: &[f64]) -> Vec<f64> {
	let n = y.len(); let mut m = vec![0.0; n];
	for i in 1..n.saturating_sub(1) {
		let (h0, h1) = (x[i] - x[i - 1], x[i + 1] - x[i]); let (d0, d1) = ((y[i] - y[i - 1]) / h0, (y[i + 1] - y[i]) / h1);
		if d0 * d1 > 0.0 { let (w1, w2) = (2.0 * h1 + h0, h1 + 2.0 * h0); m[i] = (w1 + w2) / (w1 / d0 + w2 / d1); }
	}
	m
}
fn hermite(h: f64, t: f64, y0: f64, m0: f64, y1: f64, m1: f64) -> f64 {
	let t2 = t * t; let t3 = t2 * t;
	(2.0 * t3 - 3.0 * t2 + 1.0) * y0 + (t3 - 2.0 * t2 + t) * h * m0 + (-2.0 * t3 + 3.0 * t2) * y1 + (t3 - t2) * h * m1
}
fn smooth_slopes(x: &[f64], y: &[f64]) -> Vec<f64> {
	let n = y.len(); let mut m = vec![0.0; n];
	for i in 1..n.saturating_sub(1) { if y[i] != y[i - 1] && y[i] != y[i + 1] { m[i] = (y[i + 1] - y[i - 1]) / (x[i + 1] - x[i - 1]); } }
	for i in 0..n.saturating_sub(1) {
		let h = x[i + 1] - x[i]; let (lo, hi) = (minf(y[i], y[i + 1]), maxf(y[i], y[i + 1])); let limit = minf(6.0, 0.15 * (hi - lo));
		for _ in 0..12 {
			let mut over = 0.0;
			for k in 1..16 { let v = hermite(h, ((x[i] + (h * k as f64) / 16.0) - x[i]) / h, y[i], m[i], y[i + 1], m[i + 1]); over = maxf(over, maxf(v - hi, lo - v)); }
			if over <= limit + 1e-9 { break; }
			m[i] *= 0.7; m[i + 1] *= 0.7;
		}
	}
	m
}

/// overlap.gd's Delay; without points there is none.
struct Delay<'a> { x: &'a [f64], lam: &'a [f64], most: f64 }
impl<'a> Delay<'a> {
	fn of(x: &'a [f64], lam: &'a [f64]) -> Option<Self> { if x.is_empty() || x.len() != lam.len() { None } else { Some(Delay { x, lam, most: lam.iter().fold(0.0, |a, &v| maxf(a, v)) }) } }
	fn at(&self, q: f64) -> f64 {
		let (x, lam) = (self.x, self.lam); let n = x.len();
		if q <= x[0] { return lam[0]; }
		if !(q < x[n - 1]) { return lam[n - 1]; }
		let mut i = 0; while q > x[i + 1] { i += 1; }
		lam[i] + ((lam[i + 1] - lam[i]) * (q - x[i])) / (x[i + 1] - x[i])
	}
}

// ---------------------------------------------------------------- walk_pelvis.gd

fn rad(d: f64) -> f64 { d * PI / 180.0 }
fn rx(d: f64, v: D3) -> D3 { let (c, s) = (cs(rad(d)), sn(rad(d))); [v[0], c * v[1] - s * v[2], s * v[1] + c * v[2]] }
fn ry(d: f64, v: D3) -> D3 { let (c, s) = (cs(rad(d)), sn(rad(d))); [c * v[0] + s * v[2], v[1], c * v[2] - s * v[0]] }
fn rz(d: f64, v: D3) -> D3 { let (c, s) = (cs(rad(d)), sn(rad(d))); [c * v[0] - s * v[1], s * v[0] + c * v[1], v[2]] }
fn smoothstep01(x: f64) -> f64 { x * x * (3.0 - 2.0 * x) }
fn ease01(x: f64) -> f64 { smoothstep01(clampf(x, 0.0, 1.0)) }
fn smoother(t: f64) -> f64 { t * t * t * (t * (6.0 * t - 15.0) + 10.0) }
fn pivot(p: D3, yw: f64, deg: f64, from: D3) -> D3 { add(p, ry(yw, rx(deg, ry(-yw, sub(from, p))))) }
fn at3(r: &[f64], i: usize) -> D3 { [r[i], r[i + 1], r[i + 2]] }

/// Baked channels by their place in a list; one that is not baked is empty and reads 0, as num_at does.
struct Rows(Vec<Row>);
impl Rows {
	/// At least `rows` of them, the first `full` with `n` frames or more.
	fn of(list: &VarArray, rows: usize, full: usize, n: usize) -> Option<Rows> {
		let out: Vec<Row> = list.iter_shared().map(|v| v.try_to::<Row>().ok()).collect::<Option<_>>()?;
		if out.len() < rows || out[..full].iter().any(|r| r.len() < n) { None } else { Some(Rows(out)) }
	}
	fn num(&self, ch: usize, f: i64) -> f64 { if f < 0 { 0.0 } else { self.0[ch].as_slice().get(f as usize).copied().unwrap_or(0.0) } }
	fn vec(&self, ch: usize, f: i64) -> D3 { [self.num(ch, f), self.num(ch + 1, f), self.num(ch + 2, f)] }
	/// Of a list that begins with the root's three, yaw and roll: a hip at frame f.
	fn hip(&self, f: i64, off: D3) -> D3 { add(self.vec(0, f), ry(self.num(3, f), rz(self.num(4, f), off))) }
}

struct Leg { a: f64, b: f64, strike: f64, load: f64, mid: f64, toe_off: f64, power: f64 }
impl Leg {
	fn of(r: &[f64]) -> Leg { Leg { a: r[0], b: r[1], strike: r[2], load: r[3], mid: r[4], toe_off: r[5], power: r[6] } }
	fn reach(&self, deg: f64) -> f64 { (self.a * self.a + self.b * self.b + 2.0 * self.a * self.b * cos((deg * PI) / 180.0)).sqrt() }
	fn trail(&self, u: f64) -> f64 { self.mid + (self.toe_off - self.mid) * pow(clampf(u, 0.0, 1.0), self.power) }
}

/// A span a foot stands, as the script hands it over; without a heel it never comes up.
struct Span { side: usize, a: f64, b: f64, strike: bool, heel: Option<f64>, yw: f64, flat: D3, free: Option<i64> }

struct Spline { x: Vec<f64>, y: Vec<f64>, m: Vec<f64> }
impl Spline {
	fn new(x: Vec<f64>, y: Vec<f64>, d0: f64, dn: f64) -> Spline {
		let n = x.len() - 1; let (mut b, mut c, mut r) = (vec![0.0; n + 1], vec![0.0; n + 1], vec![0.0; n + 1]); let mut m = vec![0.0; n + 1];
		for i in 0..=n {
			let h0 = if i > 0 { x[i] - x[i - 1] } else { 0.0 }; let h1 = if i < n { x[i + 1] - x[i] } else { 0.0 };
			b[i] = 2.0 * (h0 + h1); c[i] = h1; r[i] = 6.0 * ((if i == n { dn } else { (y[i + 1] - y[i]) / h1 }) - (if i == 0 { d0 } else { (y[i] - y[i - 1]) / h0 }));
			if i > 0 { let k = h0 / b[i - 1]; b[i] -= k * c[i - 1]; r[i] -= k * r[i - 1]; }
		}
		m[n] = r[n] / b[n];
		for i in (0..n).rev() { m[i] = (r[i] - c[i] * m[i + 1]) / b[i]; }
		Spline { x, y, m }
	}
	fn at(&self, q: f64) -> f64 {
		let (x, y, m) = (&self.x, &self.y, &self.m); let mut i = 0; let n = x.len() - 1;
		while i + 1 < n && q > x[i + 1] { i += 1; }
		let h = x[i + 1] - x[i]; let (a, b) = ((x[i + 1] - q) / h, (q - x[i]) / h);
		a * y[i] + b * y[i + 1] + ((a * a * a - a) * m[i] + (b * b * b - b) * m[i + 1]) * h * h / 6.0
	}
}

fn shank_tilt(hip: D3, ankle: D3, fw: D3, a: f64, b: f64) -> f64 {
	let d = sub(ankle, hip); let l = minf(a + b - 1e-6, maxf((a - b).abs() + 1e-6, ln(d))); let u = scale(d, 1.0 / ln(d)); let mut v = sub(fw, scale(u, dot(fw, u))); let lv = ln(v);
	v = scale(v, 1.0 / (if lv != 0.0 { lv } else { 1.0 }));
	let c = (a * a + l * l - b * b) / (2.0 * a * l); let sh = sub(ankle, add(hip, add(scale(u, a * c), scale(v, a * maxf(0.0, 1.0 - c * c).sqrt()))));
	(at2(-dot(sh, fw), -sh[1]) * 180.0) / PI
}

const PITCH_MAX: f64 = 50.0;
const HEEL_LOW: f64 = 0.025;
/// The swing foot's pitch. Rows of ch: root x y z, yaw, roll, fyaw, fpitch, the foot's x y z.
struct Follow<'a> { ch: &'a Rows, f0: i64, f1: i64, a: f64, b: f64, hip_off: D3, ball: D3, ball_y: f64, heel: D3, off0: f64, off1: f64, prev: f64, heel_prev: f64 }
impl<'a> Follow<'a> {
	fn new(ch: &'a Rows, f0: i64, f1: i64, r: &[f64]) -> Follow<'a> {
		let mut o = Follow { ch, f0, f1, a: r[0], b: r[1], hip_off: at3(r, 2), ball: at3(r, 5), ball_y: r[8], heel: at3(r, 9), off0: 0.0, off1: 0.0, prev: ch.num(6, f0), heel_prev: f64::INFINITY };
		o.off0 = ch.num(6, f0) - o.follow(f0, ch.vec(7, f0)); o.off1 = ch.num(6, f1) - o.follow(f1, ch.vec(7, f1)); o
	}
	fn follow(&self, f: i64, p: D3) -> f64 { shank_tilt(self.ch.hip(f, self.hip_off), p, ry(self.ch.num(5, f), [0.0, 0.0, 1.0]), self.a, self.b) - 3.0 }
	fn y_at(p: D3, off: D3, d: f64) -> f64 { p[1] + rx(d, off)[1] }
	fn pitch(&mut self, f: i64, p: D3) -> f64 {
		let (f0, f1) = (self.f0, self.f1); let span = (f1 - f0) as f64;
		let mut d = minf(PITCH_MAX, self.follow(f, p) + self.off0 * (1.0 - ease01((f - f0) as f64 / (0.35 * span))) + self.off1 * (1.0 - ease01((f1 - f) as f64 / (0.2 * span))));
		let floor_y = self.ball_y + 0.03 * ease01((f - f0).min(f1 - f) as f64 / 3.0);
		if Self::y_at(p, self.ball, d) < floor_y {
			let (mut lo, mut hi) = (-30.0, d);
			for _ in 0..20 { let m = (lo + hi) / 2.0; if Self::y_at(p, self.ball, m) < floor_y { hi = m; } else { lo = m; } }
			d = lo;
		}
		// toes up lowers the heel: it never skims the floor and lands when the keys had it land
		let was = self.ch.num(6, f); let low = minf(0.04, maxf(Self::y_at(p, self.heel, was), HEEL_LOW));
		if d < was && Self::y_at(p, self.heel, d) < low {
			let (mut lo, mut hi) = (d, was);
			for _ in 0..20 { let m = (lo + hi) / 2.0; if Self::y_at(p, self.heel, m) < low { lo = m; } else { hi = m; } }
			d = hi;
		}
		if f > f1 - 3 && Self::y_at(p, self.heel, d) < HEEL_LOW && self.heel_prev - Self::y_at(p, self.heel, d) < 0.001 { let pa = self.ch.num(6, f1); d = minf(maxf(d, minf(self.prev, pa)), maxf(self.prev, pa)); }
		self.prev = d; self.heel_prev = Self::y_at(p, self.heel, d); d
	}
}

/// The hips' height under the limit `low`: a spline through a trough over each strike's loading and a peak between.
fn height(low: &[f64], f0: i64, end: i64, period: f64, spans: &[Span]) -> Vec<f64> {
	const CURVE: f64 = 0.008;
	let at = |f: i64| low[(f as usize).min(low.len() - 1)]; let load_span = 2.max(round_i(0.25 * period)); let mut knots: Vec<(i64, f64)> = vec![(f0, at(f0))];
	let mut order: Vec<i64> = spans.iter().filter(|g| g.strike && g.a > (f0 + 2) as f64 && g.a < (end - 2) as f64).map(|g| g.a as i64).collect(); order.sort_unstable(); order.dedup();
	for (n, &strike) in order.iter().enumerate() {
		let mut t = (knots[knots.len() - 1].0 + 2).max(strike - 2);
		for f in t..=(end - 2).min(strike + load_span) { if at(f) < at(t) { t = f; } }
		if n > 0 {
			let a = knots[knots.len() - 1]; let by = at(t); let span = t - a.0; let mut best: Option<(i64, f64)> = None;
			for c in (a.0 as f64 + 0.25 * span as f64).ceil() as i64..=(a.0 as f64 + 0.5 * span as f64).floor() as i64 {
				let mut top = at(c);
				for f in a.0 + 1..c { let w = smoother((f - a.0) as f64 / (c - a.0) as f64); if w > 1e-6 { top = minf(top, a.1 + (at(f) - a.1) / w); } }
				for f in c + 1..t { let w = smoother((f - c) as f64 / (t - c) as f64); if w < 1.0 - 1e-6 { top = minf(top, (at(f) - by * w) / (1.0 - w)); } }
				if best.is_none_or(|b| top > b.1) { best = Some((c, top)); }
			}
			if let Some(b) = best { if b.1 > maxf(a.1, by) { knots.push(b); } }
		}
		if t > knots[knots.len() - 1].0 { knots.push((t, at(t))); }
	}
	knots.push((end, at(end)));
	// no half-step bends the hips harder than CURVE
	for n in 1..knots.len() - 1 {
		let (p, k, q) = (knots[n - 1], knots[n], knots[n + 1]); let (dp, dq) = ((k.0 - p.0) as f64, (k.0 - q.0) as f64);
		if k.1 > maxf(p.1, q.1) { knots[n].1 = minf(k.1, minf(p.1 + (CURVE * dp * dp) / 2.0, q.1 + (CURVE * dq * dq) / 2.0)); }
	}
	let mut y = vec![0.0; end as usize + 1];
	for _ in 0..30 {
		let mut worst = 0.0; let s = Spline::new(knots.iter().map(|k| k.0 as f64).collect(), knots.iter().map(|k| k.1).collect(), 0.0, 0.0);
		for n in 0..knots.len() - 1 {
			let (a, b) = (knots[n], knots[n + 1]); let mut ex = 0.0;
			for f in a.0..=b.0 { let i = f as usize; y[i] = s.at(f as f64); ex = maxf(ex, y[i] - low[i]); }
			if ex > 0.0003 { let hi = if (a.1 > b.1 && n > 0) || b.0 == end { n } else { n + 1 }; if knots[hi].0 != f0 && knots[hi].0 != end { knots[hi].1 -= ex; worst = maxf(worst, ex); } }
		}
		if worst == 0.0 { break; }
	}
	for f in f0 as usize..=end as usize { y[f] = minf(y[f], low[f]); }
	y
}
fn round_i(x: f64) -> i64 { let whole = x.floor(); whole as i64 + if x - whole >= 0.5 { 1 } else { 0 } }

#[godot_api(secondary)]
impl ClayNative {
	/// Track.frames: the points (x, y) over n frames. holds: per point whether its value stands from the point before on ("step"), empty for none. flowing: read
	/// late by lag and delay, nothing over most frames; the trail counts either way. bumps: start, length, size one after the other.
	#[allow(clippy::too_many_arguments)]
	#[func]
	fn track_frames(&self, x: Row, y: Row, holds: PackedByteArray, n: i64, smooth: bool, flowing: bool, lag: f64, most: f64, gap: Row, delay_x: Row, delay_lam: Row, trail_x: Row, trail_lam: Row, bumps: Row) -> Row {
		let (x, y, holds, gap, bumps) = (x.as_slice(), y.as_slice(), holds.as_slice(), gap.as_slice(), bumps.as_slice()); let count = x.len(); let mut out = Row::new(); if n <= 0 { return out; }
		out.resize(n as usize); if count == 0 || y.len() != count || !holds.is_empty() && holds.len() != count { return out; }
		let (delay, trail) = (Delay::of(delay_x.as_slice(), delay_lam.as_slice()), Delay::of(trail_x.as_slice(), trail_lam.as_slice())); let m = if smooth { smooth_slopes(x, y) } else { slopes(x, y) }; let last = count - 1; let end = (n - 1) as f64;
		let keyed = |f: f64| match &trail { Some(t) => f - t.at(f) * minf(1.0, (end - f) / (2.0 * t.most)), None => f };
		for (q, v) in out.as_mut_slice().iter_mut().enumerate() {
			let mut f = keyed(q as f64);
			if flowing && most > 0.0 {
				let mut d = 0.0; if let Some(t) = &delay { d = t.at(q as f64); if let Some(&g) = gap.get(q) { d = minf(d, 0.5 * g); } }
				f -= (lag + d) * minf(1.0, (end - q as f64) / (2.0 * most));
			}
			if let Some(i) = (1..holds.len()).find(|&i| holds[i] != 0 && f >= x[i - 1] && f < x[i]) { *v = y[i - 1]; continue; }
			*v = if last == 0 || f <= x[0] { y[0] } else if !(f < x[last]) { y[last] } else { let i = x.partition_point(|&a| a < f) - 1; let h = x[i + 1] - x[i]; hermite(h, (f - x[i]) / h, y[i], m[i], y[i + 1], m[i + 1]) };
			if !bumps.is_empty() {
				let mut b = 0.0; for r in bumps.chunks_exact(3) { let u = (f - r[0]) / r[1]; if u > 0.0 && u < 1.0 { let h = u * (1.0 - u); b += r[2] * (64.0 * h * h * h); } }
				*v += b;
			}
		}
		out
	}

	/// fit_pelvis up to its keys: [x, y, z of the hips per frame, per span the frame they pass over its foot (NaN for none)], empty when something does not fit.
	/// ch: root x y z, yaw, roll, left foot x y z, right foot x y z. spans: side (0 left), a, b, strike, heel or NaN, yw, the flat ankle, nine each. leg: what
	/// Leg holds, then both hip offsets.
	#[func]
	fn walk_pelvis(&self, ch: VarArray, spans: Row, leg: Row, f0: i64, end: i64, period: f64, top: f64) -> VarArray {
		let r = leg.as_slice(); if f0 < 0 || end <= f0 || end > 1_000_000 || r.len() < 13 { return VarArray::new(); }
		let n = end as usize + 1; let Some(ch) = Rows::of(&ch, 11, 3, n) else { return VarArray::new() }; let hips = [at3(r, 7), at3(r, 10)]; let leg = Leg::of(r); let lead = 2.max(round_i(0.35 * period)) as f64;
		let mut spans: Vec<Span> = spans.as_slice().chunks_exact(9).map(|g| Span { side: if g[0] == 0.0 { 0 } else { 1 }, a: g[1], b: g[2], strike: g[3] != 0.0, heel: if g[4].is_nan() { None } else { Some(g[4]) }, yw: g[5], flat: at3(g, 6), free: None }).collect();
		let (mut xs, mut zs) = (ch.0[0].to_vec(), ch.0[2].to_vec()); let gauss: Vec<f64> = (-6i32..=6).map(|d| exp(f64::from(-(d * d)) / 8.0)).collect();
		let edge = |f: i64| smoothstep01(minf(1.0, minf((f - f0) as f64 / 8.0, (end - f) as f64 / 8.0)));
		for _ in 0..2 {
			let (mut nx, mut nz) = (xs.clone(), zs.clone());
			for f in f0 + 1..end {
				let (mut sx, mut sz, mut w) = (0.0, 0.0, 0.0);
				for (i, g) in gauss.iter().enumerate() { let at = (f + i as i64 - 6).clamp(f0, end) as usize; sx += g * xs[at]; sz += g * zs[at]; w += g; }
				let e = edge(f); let i = f as usize; nx[i] = xs[i] + (sx / w - xs[i]) * e; nz[i] = zs[i] + (sz / w - zs[i]) * e;
			}
			xs = nx; zs = nz;
		}
		// the frame the hips pass over each planted foot
		for g in spans.iter_mut() {
			let Some(heel) = g.heel else { continue }; let fw = ry(g.yw, [0.0, 0.0, 1.0]); let mut f = (f0 + 1).max(g.a as i64);
			while (f as f64) < heel && (f as usize) < xs.len() && (xs[f as usize] - g.flat[0]) * fw[0] + (zs[f as usize] - g.flat[2]) * fw[2] < 0.0 { f += 1; }
			g.free = Some(f);
		}
		// the highest the hips may be at each frame, eased in from the pose before the walk and out into the stand after it
		let mut low = vec![0.0; n];
		for f in f0..=end {
			let i = f as usize; let q = f as f64; let ry0 = ch.num(1, f); let (yaw, roll) = (ch.num(3, f), ch.num(4, f)); let mut ys: Vec<f64> = Vec::with_capacity(2);
			for k in 0..2 {
				let Some(g) = spans.iter().find(|g| g.side == k && q >= g.a - if g.strike { lead } else { 0.0 } && q <= g.b) else { continue }; if g.free.is_some_and(|free| f >= free) { continue; }
				let ankle = ch.vec(5 + 3 * k, f); let off = ry(yaw, rz(roll, hips[k]));
				let knee = if q < g.a { leg.strike } else if let Some(heel) = g.heel.filter(|&h| q >= h) { leg.trail((q - heel) / maxf(1.0, g.b - heel)) } else { let u = (q - g.a) / period / 0.4; let base = if u < 0.5 { leg.strike } else { leg.mid }; if g.strike && u < 1.0 { base + (leg.load - base) * sin(PI * u) } else { leg.mid } };
				let d = leg.reach(knee); let dh = crate::num::hyp(xs[i] + off[0] - ankle[0], zs[i] + off[2] - ankle[2]); if dh < d { ys.push(ankle[1] + (d * d - dh * dh).sqrt() - off[1]); }
			}
			if ys.is_empty() { low[i] = top; continue; }
			let m = ys.iter().skip(1).fold(ys[0], |a, &b| if b < a { b } else { a }); let mut sum = 0.0; for y in &ys { sum += exp(-(y - m) / 0.004); }
			low[i] = ry0 + (minf(top, m - 0.004 * log(sum)) - 0.001 - ry0) * edge(f);
		}
		if end - f0 < 3 { return VarArray::new(); }
		let y = height(&low, f0, end, period, &spans); let free: Vec<f64> = spans.iter().map(|g| g.free.map_or(f64::NAN, |f| f as f64)).collect();
		varray![&Row::from(xs.as_slice()), &Row::from(y.as_slice()), &Row::from(zs.as_slice()), &Row::from(free.as_slice())]
	}

	/// fit_trail over one span: the ankle and the pitch, four numbers for each frame from free to b. ch: root x y z, yaw, roll. span: free, b, heel, yw, ball,
	/// the flat ankle. leg: what Leg holds, then the hip's offset.
	#[func]
	fn walk_trail(&self, ch: VarArray, span: Row, leg: Row) -> Row {
		let (g, r) = (span.as_slice(), leg.as_slice()); if g.len() < 10 || r.len() < 10 || !(g[1] - g[0]).is_finite() { return Row::new(); }
		let (free, b, heel, yw, ball, flat) = (g[0] as i64, g[1], g[2], g[3], at3(g, 4), at3(g, 7)); let Some(ch) = Rows::of(&ch, 5, 0, 0) else { return Row::new() }; let hip_off = at3(r, 7); let leg = Leg::of(r);
		let mut rows: Vec<(D3, f64)> = vec![]; let mut need: Vec<f64> = vec![]; let mut prev = 0.0;
		for f in free..=b as i64 {
			let hip = ch.hip(f, hip_off); let want = leg.reach(leg.trail((f as f64 - heel) / maxf(1.0, b - heel))); let far = |p: f64| ln(sub(hip, pivot(ball, yw, p, flat))) - want;
			let (mut lo, mut hi) = (prev, PITCH_MAX);
			if far(lo) <= 0.0 { hi = lo; } else if far(hi) <= 0.0 { for _ in 0..24 { let m = (lo + hi) / 2.0; if far(m) > 0.0 { lo = m; } else { hi = m; } } }
			prev = hi; need.push(hi); rows.push((hip, want));
		}
		let c = need.len(); let mut pitch: Vec<f64> = (0..c).map(|i| { let mut p = f64::NEG_INFINITY; for j in i..c { p = maxf(p, need[j] - (j - i) as f64 * 15.0); } p }).collect();
		for _ in 0..2 { pitch = (0..c).map(|i| maxf(need[i], ((if i > 0 { pitch[i - 1] } else { 0.0 }) + pitch[i] + (if i + 1 < c { pitch[i + 1] } else { pitch[i] })) / 3.0)).collect(); }
		let mut out: Vec<f64> = Vec::with_capacity(4 * c);
		for (i, &(hip, want)) in rows.iter().enumerate() {
			let mut ankle = pivot(ball, yw, pitch[i], flat); let d = ln(sub(hip, ankle)); let gap = d - want; if gap > 0.0 { ankle = add(ankle, scale(sub(hip, ankle), gap / d)); }
			out.extend_from_slice(&[ankle[0], ankle[1], ankle[2], pitch[i]]);
		}
		Row::from(out.as_slice())
	}

	/// fit_swing over one swing: the ankle between the first and the last of xs, four numbers a frame with the pitch, three without `body`. ch: root x y z, yaw,
	/// roll, fyaw, fpitch, the foot's x y z. body: thigh, shank, the hip's offset, the ball's, the ball's height, the heel's offset.
	#[func]
	fn walk_swing(&self, ch: VarArray, xs: Row, body: Row) -> Row {
		let x = xs.as_slice(); if x.len() < 2 || !x.windows(2).all(|w| w[0] < w[1]) || !body.is_empty() && body.len() < 12 { return Row::new(); }
		let Some(ch) = Rows::of(&ch, 10, 0, 0) else { return Row::new() }; let last = ch.0[7].len() as i64 - 1; if last < 0 || ch.0[8].len() as i64 <= last || ch.0[9].len() as i64 <= last { return Row::new(); }
		let (f0, f1) = (x[0] as i64, x[x.len() - 1] as i64);
		let axes: Vec<Spline> = (7..10).map(|i| { let at = |f: i64| ch.num(i, f.clamp(0, last)); Spline::new(x.to_vec(), x.iter().map(|&f| at(f as i64)).collect(), at(f0) - at(f0 - 1), at(f1 + 1) - at(f1)) }).collect();
		let mut fit = if body.is_empty() { None } else { Some(Follow::new(&ch, f0, f1, body.as_slice())) }; let mut out: Vec<f64> = Vec::with_capacity(4 * (f1 - f0).max(0) as usize);
		for f in f0 + 1..f1 { let q = f as f64; let p = [axes[0].at(q), axes[1].at(q), axes[2].at(q)]; out.extend_from_slice(&p); if let Some(fit) = &mut fit { out.push(fit.pitch(f, p)); } }
		Row::from(out.as_slice())
	}
}
