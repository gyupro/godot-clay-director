//! What hangs loose on a figure: swing/swing.gd's small steps for locks and sheets, the turning of their bones included. The script lays out who hangs where and
//! where the body is at every small step; here the points move. A sheet that others lie on is worked out for the whole take before them; those that wait for nobody run side by side.
//! License: AGPL-3.0-or-later (godot_clay).
use crate::limb::{sin, Q, RIGHT, UP, ZERO};
use crate::num::{clampf, maxf, minf, B, V};
use crate::ClayNative;
use godot::prelude::*;
use std::f64::consts::PI;
use std::sync::atomic::{AtomicUsize, Ordering::Relaxed};
use std::sync::OnceLock;

const FPS: f64 = 24.0;
const SUB: usize = 8;
const NEAR: usize = 10;
const G: f64 = 9.81;

// ------------------------------------------------------------------ Godot's Quaternion, Basis and Vector3 (4.8), step by step

fn qdot(a: Q, b: Q) -> f32 { a.0 * b.0 + a.1 * b.1 + a.2 * b.2 + a.3 * b.3 }
fn unit(q: Q) -> Q { let k = 1.0 / qdot(q, q).sqrt(); Q(q.0 * k, q.1 * k, q.2 * k, q.3 * k) }
fn sin32(x: f32) -> f32 { sin(x as f64) as f32 }
fn about_up(a: f64) -> Q { let h = a as f32 * 0.5; let (s, c) = (sin32(h), crate::limb::cos(h as f64) as f32); Q(0.0 * s, s, 0.0 * s, c) }
fn slerp(a: Q, b: Q, w: f64) -> Q {
	let w = w as f32; let mut cosom = qdot(a, b); let to = if cosom < 0.0 { cosom = -cosom; b.neg() } else { b };
	let (k0, k1) = if 1.0 - cosom > 0.00001 {
		let omega = crate::limb::acos(cosom as f64) as f32; let sinom = sin32(omega);
		((sin((1.0 - w as f64) * omega as f64) / sinom as f64) as f32, sin32(w * omega) / sinom)
	} else { (1.0 - w, w) };
	Q(k0 * a.0 + k1 * to.0, k0 * a.1 + k1 * to.1, k0 * a.2 + k1 * to.2, k0 * a.3 + k1 * to.3)
}
fn carry(q: Q, v: V) -> V { let u = q.axis(); let uv = u.cross(v); let w = q.3; let c = u.cross(uv); v + V((uv.0 * w + c.0) * 2.0, (uv.1 * w + c.1) * 2.0, (uv.2 * w + c.2) * 2.0) }
fn matrix(q: Q) -> B {
	let s = 2.0 / qdot(q, q); let (xs, ys, zs) = (q.0 * s, q.1 * s, q.2 * s); let (wx, wy, wz) = (q.3 * xs, q.3 * ys, q.3 * zs);
	let (xx, xy, xz) = (q.0 * xs, q.0 * ys, q.0 * zs); let (yy, yz, zz) = (q.1 * ys, q.1 * zs, q.2 * zs);
	B([V(1.0 - (yy + zz), xy - wz, xz + wy), V(xy + wz, 1.0 - (xx + zz), yz - wx), V(xz - wy, yz + wx, 1.0 - (xx + yy))])
}
/// Basis.get_rotation_quaternion()
fn turn_of(b: &B) -> Q {
	let x = b.col(0).normalized(); let y = b.col(1); let y = (y - x.mul(x.dot(y))).normalized(); let z = b.col(2); let z = (z - x.mul(x.dot(z)) - y.mul(y.dot(z))).normalized();
	let m = B::cols(x, y, z).0; let mut m = [[m[0].0, m[0].1, m[0].2], [m[1].0, m[1].1, m[1].2], [m[2].0, m[2].1, m[2].2]];
	if m[0][0] * (m[1][1] * m[2][2] - m[2][1] * m[1][2]) - m[1][0] * (m[0][1] * m[2][2] - m[2][1] * m[0][2]) + m[2][0] * (m[0][1] * m[1][2] - m[1][1] * m[0][2]) < 0.0 { for r in &mut m { for v in r { *v = -*v; } } }
	let trace = m[0][0] + m[1][1] + m[2][2]; let mut t = [0f32; 4];
	if trace > 0.0 {
		let s = (trace + 1.0).sqrt(); t[3] = s * 0.5; let s = 0.5 / s; t[0] = (m[2][1] - m[1][2]) * s; t[1] = (m[0][2] - m[2][0]) * s; t[2] = (m[1][0] - m[0][1]) * s;
	} else {
		let i = if m[0][0] < m[1][1] { if m[1][1] < m[2][2] { 2 } else { 1 } } else if m[0][0] < m[2][2] { 2 } else { 0 }; let (j, k) = ((i + 1) % 3, (i + 2) % 3);
		let s = (m[i][i] - m[j][j] - m[k][k] + 1.0).sqrt(); t[i] = s * 0.5; let s = 0.5 / s; t[3] = (m[k][j] - m[j][k]) * s; t[j] = (m[j][i] + m[i][j]) * s; t[k] = (m[k][i] + m[i][k]) * s;
	}
	Q(t[0], t[1], t[2], t[3])
}
/// Quaternion(from, to), the shortest arc
fn arc(a: V, b: V) -> Q {
	let (a, b) = (a.normalized(), b.normalized()); let d = a.dot(b) as f32;
	let q = if d.abs() > 0.99999975 {
		if d >= 0.0 { return Q(0.0, 0.0, 0.0, 1.0); }
		let x = a.cross(if a.0.abs() <= a.1.abs() && a.0.abs() <= a.2.abs() { RIGHT } else { UP }).normalized(); Q(x.0, x.1, x.2, 0.0)
	} else { let c = a.cross(b); let s = ((1.0 + d) * 2.0).sqrt(); let r = 1.0 / s; Q(c.0 * r, c.1 * r, c.2 * r, s * 0.5) };
	unit(q)
}
fn lerp(a: V, b: V, w: f64) -> V { let w = w as f32; V(a.0 + (b.0 - a.0) * w, a.1 + (b.1 - a.1) * w, a.2 + (b.2 - a.2) * w) }
fn cubic(a: V, b: V, pre: V, post: V, w: f64) -> V {
	let w = w as f32;
	let f = |a: f32, b: f32, p: f32, q: f32| 0.5f32 * ((a * 2.0) + (-p + b) * w + (2.0 * p - 5.0 * a + 4.0 * b - q) * (w * w) + (-p + 3.0 * a - 3.0 * b + q) * (w * w * w));
	V(f(a.0, b.0, pre.0, post.0), f(a.1, b.1, pre.1, post.1), f(a.2, b.2, pre.2, post.2))
}
fn near_same(a: f64, b: f64) -> bool { a == b || (a - b).abs() < maxf(0.00001 * a.abs(), 0.00001) }
fn wrap(x: f64) -> f64 { let r = PI - -PI; let y = x - r * ((x - -PI) / r).floor(); if near_same(y, PI) { -PI } else { y } }
fn smooth(a: f64, b: f64, x: f64) -> f64 { let s = clampf((x - a) / (b - a), 0.0, 1.0); s * s * (3.0 - 2.0 * s) }
fn mix(a: f64, b: f64, w: f64) -> f64 { a + (b - a) * w }
fn sq(v: V) -> f64 { v.dot(v) }
fn w(x: f32) -> f64 { x as f64 }

// ------------------------------------------------------------------ what comes in

/// The joints and the body's rounded cones at every tick (or small step), read by all.
struct World {
	ticks: usize, nc: usize, floor: f64, wind: V, fresh: Vec<u8>, early: Vec<f32>, sit: Vec<f32>, at: Vec<Vec<(B, V)>>, yaw: Vec<Vec<f32>>,
	ka: Vec<V>, kd: Vec<V>, kz: Vec<V>, kr: Vec<f32>, km: Vec<f32>, kt: Vec<f32>, ki: Vec<f32>, kq: Vec<f32>, kl: Vec<f32>, kind: Vec<u8>,
}
/// One lock or sheet as it was made.
struct Net {
	rows: usize, cols: usize, n: usize, closed: bool, fixed: bool, upright: bool, sits: bool, inner: bool, sign: f64, joint: usize, follow: usize, pivot: V, on: Vec<usize>,
	keep: f64, stiff: f64, drag: f64, calm: f64, mass: f64, radius: f64, grip: f64, spring: f64, limp: f64, windy: f64,
	form: Vec<V>, rest: Vec<V>, pull: Vec<V>, bend: Vec<V>, bendu: Vec<V>, tan0: Vec<V>, out0: Vec<V>, pins: Vec<V>, face0: Vec<Q>, wt: Vec<f32>, lv: Vec<f32>, lu: Vec<f32>, ls: Vec<f32>, lt: Vec<f32>, low: Vec<f32>, off: Vec<f32>,
	free: Vec<usize>, held: Vec<usize>, loose: Vec<u8>,
}
/// Every tick of one: places, turns, ways out.
struct Out { h: Vec<V>, r: Vec<Q>, n: Vec<V> }
/// Where a point lies over a sheet below it.
#[derive(Clone, Copy)]
struct Lie { cell: i64, lies: bool, j1: usize, j2: usize, fu: f32, fv: f32, past: f32, gap: f32, want: f32, slack: f32, s0: V, s1: V, n0: V, n1: V }

fn vs(d: &VarDictionary, k: &str) -> Option<Vec<V>> { Some(d.get(k)?.try_to::<PackedVector3Array>().ok()?.as_slice().iter().map(|&v| V::of(v)).collect()) }
fn fs(d: &VarDictionary, k: &str) -> Option<Vec<f32>> { Some(d.get(k)?.try_to::<PackedFloat32Array>().ok()?.to_vec()) }
fn bs(d: &VarDictionary, k: &str) -> Option<Vec<u8>> { Some(d.get(k)?.try_to::<PackedByteArray>().ok()?.to_vec()) }
fn is(d: &VarDictionary, k: &str) -> Option<Vec<usize>> { d.get(k)?.try_to::<PackedInt32Array>().ok()?.as_slice().iter().map(|&i| usize::try_from(i).ok()).collect() }
fn f(d: &VarDictionary, k: &str) -> Option<f64> { d.get(k)?.try_to().ok() }
fn i(d: &VarDictionary, k: &str) -> Option<usize> { usize::try_from(d.get(k)?.try_to::<i64>().ok()?).ok() }
fn b(d: &VarDictionary, k: &str) -> Option<bool> { d.get(k)?.try_to().ok() }

impl World {
	fn of(d: &VarDictionary) -> Option<World> {
		let at = d.get("at")?.try_to::<VarArray>().ok()?; let yaw = d.get("yaw")?.try_to::<VarArray>().ok()?;
		let o = World {
			ticks: i(d, "ticks")?, nc: i(d, "nc")?, floor: f(d, "floor")?, wind: V::of(d.get("wind")?.try_to().ok()?), fresh: bs(d, "fresh")?, early: fs(d, "early")?, sit: fs(d, "sit")?,
			at: at.iter_shared().map(|a| Some(a.try_to::<Array<Transform3D>>().ok()?.iter_shared().map(|t| (B::of(t.basis), V::of(t.origin))).collect())).collect::<Option<_>>()?,
			yaw: yaw.iter_shared().map(|a| Some(a.try_to::<PackedFloat32Array>().ok()?.to_vec())).collect::<Option<_>>()?,
			ka: vs(d, "ka")?, kd: vs(d, "kd")?, kz: vs(d, "kz")?, kr: fs(d, "kr")?, km: fs(d, "km")?, kt: fs(d, "kt")?, ki: fs(d, "ki")?, kq: fs(d, "kq")?, kl: fs(d, "kl")?, kind: bs(d, "kind")?,
		};
		let (t, c) = (o.ticks, o.nc); let all = t * SUB * c;
		let good = t > 0 && o.fresh.len() == t && o.fresh[0] == 1 && o.early.len() == t && o.sit.len() == t && o.at.len() == o.yaw.len() && o.at.iter().all(|a| a.len() == t) && o.yaw.iter().all(|a| a.len() == t)
			&& [&o.ka, &o.kd, &o.kz].iter().all(|a| a.len() == all) && [&o.kr, &o.km, &o.kt, &o.ki, &o.kq, &o.kl].iter().all(|a| a.len() == c) && o.kind.len() == c;
		good.then_some(o)
	}
}
impl Net {
	fn of(d: &VarDictionary, wd: &World, count: usize) -> Option<Net> {
		let face = d.get("face0")?.try_to::<Array<Quaternion>>().ok()?;
		let o = Net {
			rows: i(d, "rows")?, cols: i(d, "cols")?, n: i(d, "n")?, closed: b(d, "closed")?, fixed: b(d, "fixed")?, upright: b(d, "upright")?, sits: b(d, "sits")?, inner: b(d, "inner")?, sign: f(d, "sign")?, joint: i(d, "joint")?, follow: i(d, "follow")?,
			pivot: V::of(d.get("pivot")?.try_to().ok()?), on: is(d, "on")?, keep: f(d, "keep")?, stiff: f(d, "stiff")?, drag: f(d, "drag")?, calm: f(d, "calm")?, mass: f(d, "mass")?, radius: f(d, "radius")?, grip: f(d, "grip")?, spring: f(d, "spring")?, limp: f(d, "limp")?, windy: f(d, "windy")?,
			form: vs(d, "form")?, rest: vs(d, "rest")?, pull: vs(d, "pull")?, bend: vs(d, "bend")?, bendu: vs(d, "bendu")?, tan0: vs(d, "tan0")?, out0: vs(d, "out0")?, pins: vs(d, "pins")?, face0: face.iter_shared().map(|q| Q(q.x, q.y, q.z, q.w)).collect(),
			wt: fs(d, "W")?, lv: fs(d, "LV")?, lu: fs(d, "LU")?, ls: fs(d, "LS")?, lt: fs(d, "LT")?, low: fs(d, "low")?, off: fs(d, "off")?, free: is(d, "free")?, held: is(d, "held")?, loose: bs(d, "loose")?,
		};
		let n = o.n;
		let good = o.rows > 1 && o.cols > 0 && n == o.rows * o.cols && o.joint < wd.at.len() && o.follow < wd.at.len() && o.on.iter().all(|&x| x < count) && [&o.form, &o.rest, &o.pull, &o.bend, &o.bendu, &o.tan0, &o.out0].iter().all(|a| a.len() == n)
			&& o.face0.len() == n && [&o.wt, &o.lv, &o.lu, &o.ls, &o.lt, &o.low].iter().all(|a| a.len() == n) && o.off.len() == n * wd.nc && o.free.iter().chain(&o.held).all(|&k| k < n) && o.loose.len() == o.rows && o.pins.len() == wd.ticks * o.held.len()
			&& (o.cols > 1 || o.wt[0] == 0.0) && o.mass > 0.0;
		good.then_some(o)
	}
	fn right(&self, r: usize, c: usize) -> Option<usize> { if c < self.cols - 1 { Some(r * self.cols + c + 1) } else if self.closed { Some(r * self.cols) } else { None } }
	fn left(&self, r: usize, c: usize) -> Option<usize> { if c > 0 { Some(r * self.cols + c - 1) } else if self.closed { Some(r * self.cols + self.cols - 1) } else { None } }
}

// ------------------------------------------------------------------ the movement

struct Mover<'a> {
	wd: &'a World, t: &'a Net, on: Vec<(&'a Net, &'a Out)>, p: Vec<V>, q: Vec<V>, g: Vec<V>, b: Vec<V>, bu: Vec<V>, home: Vec<V>, home0: Vec<V>, near_n: Vec<usize>, near: Vec<usize>,
	t_n: Vec<V>, t_c: Vec<f32>, t_d: Vec<f32>, lie: Vec<Lie>, out: Out,
}

fn run(wd: &World, t: &Net, on: Vec<(&Net, &Out)>) -> Out {
	let n = t.n; let z = vec![ZERO; n];
	let lie = Lie { cell: -1, lies: false, j1: 0, j2: 0, fu: 0.0, fv: 0.0, past: 0.0, gap: 0.0, want: 0.0, slack: 0.0, s0: ZERO, s1: ZERO, n0: ZERO, n1: ZERO };
	let mut m = Mover { wd, t, p: z.clone(), q: z.clone(), g: z.clone(), b: z.clone(), bu: z.clone(), home: z.clone(), home0: z, near_n: vec![0; n], near: vec![0; n * NEAR], t_n: vec![ZERO; t.rows + 1], t_c: vec![0.0; t.rows + 1], t_d: vec![0.0; t.rows + 1],
		lie: vec![lie; n * on.len()], on, out: Out { h: vec![ZERO; wd.ticks * n], r: vec![Q(0.0, 0.0, 0.0, 0.0); wd.ticks * n], n: vec![ZERO; if t.cols > 1 { wd.ticks * n } else { 0 }] } };
	m.drawn(); for l in &mut m.lie { l.cell = -1; }
	for i in 0..wd.ticks {
		if t.fixed { let h = t.held.len(); for k in 0..h { m.out.h[i * n + k] = t.pins[i * h + k]; } } else { m.tick(i); }
		m.turn(i);
	}
	m.out
}

/// _over: the place of a sheet that p lies over.
fn over(l: &mut Lie, s: &Net, h: &[V], p: V, everywhere: bool) {
	let (cn, rn) = (s.cols as i64, s.rows as i64); let mut at = l.cell; l.past = 9.0; let d2 = |j: i64| sq(h[j as usize] - p);
	if at < 0 || everywhere { let mut least = 1e9; for j in 0..s.n as i64 { let x = d2(j); if x < least { least = x; at = j; } } }
	if at < 0 { return; }
	let (mut r, mut c) = (at / cn, at % cn); let mut best = d2(at);
	for _ in 0..6 {
		let (r0, c0) = (r, c);
		for q in 0..4 {
			let rr = r0 + match q { 0 => 1, 1 => -1, _ => 0 }; let mut cc = c0 + match q { 2 => 1, 3 => -1, _ => 0 }; if s.closed { cc = cc.rem_euclid(cn); }
			if rr < 0 || rr >= rn || cc < 0 || cc >= cn { continue; }
			let x = d2(rr * cn + cc); if x < best { best = x; r = rr; c = cc; }
		}
		if r == r0 && c == c0 { break; }
	}
	at = r * cn + c; l.cell = at; if best > 0.04 { return; }
	let at = at as usize; let (ru, cu) = (r as usize, c as usize); let o = h[at]; let e = p - o; let (cr, cl) = (s.right(ru, cu), s.left(ru, cu)); let (mut j1, mut j2) = (at, at); let (mut fu, mut fv, mut out) = (0.0, 0.0, 0.0);
	let to = |j: Option<usize>| j.map_or(ZERO, |j| h[j] - o); let (down, up) = ((ru < s.rows - 1).then(|| at + s.cols), (ru > 0).then(|| at - s.cols)); let (dr, dl, dd, du) = (to(cr), to(cl), to(down), to(up));
	let (er, el, ed, eu) = (e.dot(dr), e.dot(dl), e.dot(dd), e.dot(du));
	if er > 0.0 { fu = er / sq(dr); j1 = cr.unwrap_or(at); } else if el > 0.0 { fu = el / sq(dl); j1 = cl.unwrap_or(at); }
	if ed > 0.0 { fv = ed / sq(dd); j2 = down.unwrap_or(at); } else if eu > 0.0 { fv = eu / sq(du); j2 = up.unwrap_or(at); }
	if fu > 0.0 && fv > 0.0 {
		let (d1, d2) = (h[j1] - o, h[j2] - o); let (aa, bb, cc) = (sq(d1), d1.dot(d2), sq(d2)); let det = aa * cc - bb * bb;
		if det > 0.05 * aa * cc { let (e1, e2) = (e.dot(d1), e.dot(d2)); fu = maxf((e1 * cc - e2 * bb) / det, 0.0); fv = maxf((e2 * aa - e1 * bb) / det, 0.0); }
	}
	if cr.is_none() && el < 0.0 { out = -el / dl.length(); }
	if cl.is_none() && er < 0.0 { out = -er / dr.length(); }
	if r == rn - 1 && eu < 0.0 { out = maxf(out, -eu / du.length()); }
	if r == 0 && ed < 0.0 { out = maxf(out, -ed / dd.length()); }
	l.fu = minf(fu, 1.0) as f32; l.fv = minf(fv, 1.0) as f32; l.j1 = j1; l.j2 = j2; l.past = if out < 0.06 { out as f32 } else { 9.0 };
}
/// Between the four corners of a cell.
fn within(h: &[V], l: &Lie) -> V { let j0 = l.cell as usize; let (u, v) = (w(l.fu), w(l.fv)); lerp(lerp(h[j0], h[l.j1], u), lerp(h[l.j2], h[l.j1 + l.j2 - j0], u), v) }

impl Mover<'_> {
	/// How far off the sheets below each point was drawn.
	fn drawn(&mut self) {
		let t = self.t;
		for x in 0..self.on.len() {
			let s = self.on[x].0; let clear = t.radius + s.radius;
			for k in 0..t.n {
				let l = &mut self.lie[x * t.n + k]; l.gap = clear as f32; if t.wt[k] == 0.0 || !(t.upright && s.upright) { continue; }
				over(l, s, &s.form, t.form[k], true); if l.past > 1.0 { continue; }
				let h = (t.form[k] - within(&s.form, l)).dot(s.out0[l.cell as usize]) + w(l.past);
				l.gap = if h < -0.02 && l.past == 0.0 { -9.0 } else { clampf(h - 0.001, -0.05, clear) as f32 };
			}
		}
	}
	/// _frame: the turn a row hangs in.
	fn frame(&self, i: usize, wt: f64) -> Q {
		let t = self.t; let top = &self.wd.at[t.joint][i].0; if !t.upright { return turn_of(top); }
		let a = w(self.wd.yaw[t.joint][i]); if t.follow == t.joint { return about_up(a); }
		let b = w(self.wd.yaw[t.follow][i]); let y = about_up(b + wrap(a - b) * (1.0 - wt)); if wt > 0.5 { y } else { slerp(turn_of(top), y, clampf(wt * 4.0, 0.0, 1.0)) }
	}
	/// _look: once a tick, which cones are near each point and which place of the sheets below it lies over.
	fn look(&mut self, i: usize) {
		let (wd, t) = (self.wd, self.t); let (nc, n) = (wd.nc, t.n); let base = (i * SUB + SUB / 2) * nc; let fresh = wd.fresh[i] == 1;
		for &k in &t.free {
			let p = self.p[k] + (self.p[k] - self.q[k]).mul(SUB as f64 * 0.5); let mut c0 = 0;
			for c in 0..nc {
				let off = w(t.off[k * nc + c]); let r = w(wd.km[c]) + 0.075 + maxf(off, -0.2); let d = p - wd.ka[base + c]; let far = r + w(wd.kl[c]); if off < -1.0 || sq(d) > far * far { continue; }
				let ax = wd.kd[base + c]; let d = d - ax.mul(clampf(d.dot(ax) * w(wd.ki[c]), 0.0, 1.0)); if sq(d) > r * r || c0 >= NEAR { continue; }
				self.near[k * NEAR + c0] = c; c0 += 1;
			}
			self.near_n[k] = c0;
		}
		for x in 0..self.on.len() {
			let (s, so) = self.on[x]; let a = i * s.n; let a0 = if fresh { a } else { a - s.n }; let again = fresh || i % 12 == 0;
			let (h, nn, h0, nn0) = (&so.h[a..a + s.n], &so.n[a..a + s.n], &so.h[a0..a0 + s.n], &so.n[a0..a0 + s.n]);
			for &k in &t.free {
				let l = &mut self.lie[x * n + k]; l.lies = false; if l.gap < -1.0 { continue; }
				let p = self.p[k] + (self.p[k] - self.q[k]).mul(SUB as f64); over(l, s, h, p, again); if l.past > 1.0 { continue; }
				l.lies = true; l.s1 = within(h, l); l.n1 = within(nn, l).normalized(); l.s0 = within(h0, l); l.n0 = within(nn0, l).normalized();
				let mut wide = maxf(w(l.gap), 0.003); if l.past > 0.0 { wide = mix(wide, w(l.gap) - w(l.past), minf(w(l.past) * 60.0, 1.0)); }
				l.want = wide as f32; let deep = (self.p[k] - l.s0).dot(l.n0) - wide; l.slack = minf(deep, 0.0) as f32; if deep < -0.08 { l.lies = false; }
			}
		}
	}
	/// _tick: from tick i - 1 to tick i.
	fn tick(&mut self, i: usize) {
		let (wd, t) = (self.wd, self.t); let (n, cn, rn, nh, nc) = (t.n, t.cols, t.rows, t.held.len(), wd.nc); let h = 1.0 / (FPS * SUB as f64); let hh = h * h; let sheet = cn > 1; let fresh = wd.fresh[i] == 1; let wt = &t.wt;
		let sit = if t.sits { w(wd.sit[i]) } else { 0.0 }; let mut keep = t.keep * (1.0 - sit);
		if t.follow != t.joint && t.upright { keep *= 1.0 - 0.8 * smooth(0.2, 0.75, wrap(w(wd.yaw[t.joint][i]) - w(wd.yaw[t.follow][i])).abs()); }
		let one = self.frame(i, 1.0); let spring = t.spring * keep * hh; let (jb, jo) = wd.at[t.follow][i]; let pivot = t.pivot; let to = jb.on(pivot) + jo;
		for r in 0..rn {
			let m = matrix(if sheet { one } else { self.frame(i, w(t.low[r])) });
			for c in 0..cn {
				let k = r * cn + c; self.g[k] = lerp(V(0.0, -1.0, 0.0), m.on(t.pull[k]), keep).mul(G * hh); self.b[k] = m.on(t.bend[k]);
				if sheet { self.bu[k] = m.on(t.bendu[k]); self.home0[k] = self.home[k]; self.home[k] = if t.upright { to + m.on(t.form[k] - pivot) } else { jb.on(t.rest[k]) + jo }; }
			}
		}
		if fresh {
			for k in 0..nh { self.p[t.held[k]] = t.pins[i * nh + k]; }
			for k in 0..n { if wt[k] > 0.0 { self.p[k] = if sheet { self.home[k] } else { self.p[k - 1] + matrix(self.frame(i, w(t.low[k]))).on(t.form[k] - t.form[k - 1]) }; } }
			for k in 0..n { self.q[k] = self.p[k]; self.home0[k] = self.home[k]; }
		}
		let i0 = if fresh { i } else { i - 1 }; let ipre = if fresh || wd.fresh[i0] == 1 { i0 } else { i0 - 1 }; let ipost = if i + 1 >= wd.ticks || wd.fresh[i + 1] == 1 { i } else { i + 1 };
		let (b0, j0) = wd.at[t.follow][i0]; let o0 = b0.on(pivot) + j0; let step = (to - o0).div(SUB as f64); let mut dq = unit(turn_of(&jb).times(turn_of(&b0).conj())); if dq.3 < 0.0 { dq = dq.neg(); }
		let spin = dq.axis().mul(2.0).div(SUB as f64); let calm = t.calm * w(wd.early[i]) * h; let air = t.drag / t.mass * h; let kept = 1.0 - calm - air; let dry = 0.10 * hh; let brake = 1.0 / (0.4 * h); let grip = 1.0 - t.grip;
		self.look(i);
		let (stiff, limp, half) = (t.stiff, t.limp, t.limp * 0.5); let last = if t.closed { cn } else { cn - 1 }; let clock = i as f64 / FPS;
		let blow = wd.wind.mul(t.windy).mul(air * h * (0.75 + 0.45 * sin(clock * 1.35) + 0.20 * sin(clock * 3.1 + 1.0))); let blows = blow != ZERO;
		let (p, q, g, b, bu) = (&mut self.p, &mut self.q, &self.g, &self.b, &self.bu); let ranked = |a: usize, c: usize| if c < cn - 1 { a + c + 1 } else { a };
		for s in 0..SUB {
			let u = (s + 1) as f64 / SUB as f64; let base = (i * SUB + s) * nc; let back = if i * SUB + s > 0 { base - nc } else { base }; let from = o0 + step.mul(s as f64); let core = from + step;
			// 1 on they go
			for k in 0..nh { let x = t.held[k]; q[x] = p[x]; p[x] = cubic(t.pins[i0 * nh + k], t.pins[i * nh + k], t.pins[ipre * nh + k], t.pins[ipost * nh + k], u); }
			for &k in &t.free {
				let mut a = p[k]; let v = step + spin.cross(a - from); let mut d = (a - q[k]).mul(kept) + v.mul(calm - 1.0); let mut l = d.length(); if l > 0.05 { d = d.mul(0.05 / l); l = 0.05; }
				d = if l > dry { d.mul((l - dry) / (l * (1.0 + calm * l * brake))) } else { ZERO };
				q[k] = a; a = a + (d + v + g[k]); if spring > 0.0 { a = a + (lerp(self.home0[k], self.home[k], u) - a).mul(spring); }
				p[k] = a;
			}
			// 2 bends
			if blows { for &k in &t.free { let a = p[k]; let [x, y, z] = a.wide(); p[k] = a + blow.mul(0.62 + 0.38 * sin(x * 7.0 + y * 5.0 + z * 6.0 - clock * 5.3) + 0.22 * sin(y * 13.0 - clock * 8.1)); } }
			if stiff > 0.0 {
				for k in cn..n - cn {
					if wt[k] == 0.0 { continue; }
					let e = ((p[k - cn] + p[k + cn]).mul(0.5) - p[k] - b[k]).mul(stiff); p[k] = p[k] + e.mul(0.5); p[k + cn] = p[k + cn] - e.mul(0.25); if wt[k - cn] > 0.0 { p[k - cn] = p[k - cn] - e.mul(0.25); }
				}
				if sheet {
					let (c0, c1) = if t.closed { (0, cn) } else { (1, cn - 1) };
					for r in 1..rn {
						let a = r * cn;
						if t.loose[r] != 0 {
							let (mut pl, mut pk) = if t.closed { (p[a + cn - 1], p[a]) } else { (p[a], p[a + 1]) };
							for c in c0..c1 { let k = a + c; let kn = ranked(a, c); let pn = p[kn]; let e = ((pl + pn).mul(0.5) - pk - bu[k]).mul(stiff); p[if c > 0 { k - 1 } else { a + cn - 1 }] = pl - e.mul(0.25); pl = pk + e.mul(0.5); p[k] = pl; pk = pn - e.mul(0.25); p[kn] = pk; }
							continue;
						}
						for c in c0..c1 {
							let k = a + c; let kl = if c > 0 { k - 1 } else { a + cn - 1 }; let kn = ranked(a, c); let e = ((p[kl] + p[kn]).mul(0.5) - p[k] - bu[k]).mul(stiff);
							p[k] = p[k] + e.mul(0.5 * w(wt[k])); p[kl] = p[kl] - e.mul(0.25 * w(wt[kl])); p[kn] = p[kn] - e.mul(0.25 * w(wt[kn]));
						}
					}
				}
			}
			// 3 the weave across, and aslant one way and the other in turn
			if sheet {
				for r in 1..rn {
					let a = r * cn; let odd = (s + r) & 1 == 1;
					if t.loose[r] != 0 && t.loose[r - 1] != 0 {
						let (mut pk, mut pu) = (p[a], p[a - cn]);
						for c in 0..last {
							let k = a + c; let kn = ranked(a, c); let mut pn = p[kn]; let mut qn = p[kn - cn]; let mut d = pn - pk; let mut l = d.length(); let lk = w(t.lu[k]); d = d.mul((l - lk) / l * if l > lk { 0.45 } else { half }); pk = pk + d; pn = pn - d;
							if odd { d = qn - pk; l = d.length(); d = d.mul((l - w(t.ls[k])) / l * 0.075); pk = pk + d; qn = qn - d; p[kn - cn] = qn; }
							else { d = pn - pu; l = d.length(); d = d.mul((l - w(t.lt[k])) / l * 0.075); pn = pn - d; p[k - cn] = pu + d; }
							p[k] = pk; p[kn] = pn; pk = pn; pu = qn;
						}
						continue;
					}
					for c in 0..last {
						let k = a + c; let kn = ranked(a, c); let mut all = w(wt[k]) + w(wt[kn]); if all == 0.0 { continue; }
						let mut d = p[kn] - p[k]; let mut l = d.length(); let mut lk = w(t.lu[k]); d = d.mul((l - lk) / (l * all) * if l > lk { 0.9 } else { limp }); p[k] = p[k] + d.mul(w(wt[k])); p[kn] = p[kn] - d.mul(w(wt[kn]));
						let (x, y) = if odd { (k, kn - cn) } else { (k - cn, kn) }; all = w(wt[x]) + w(wt[y]); if all == 0.0 { continue; }
						d = p[y] - p[x]; l = d.length(); lk = w(if odd { t.ls[k] } else { t.lt[k] }); d = d.mul((l - lk) / (l * all) * 0.15); p[x] = p[x] + d.mul(w(wt[x])); p[y] = p[y] - d.mul(w(wt[y]));
					}
				}
			}
			for again in 0..if s < SUB - 1 { 1 } else { 3 } {
				// 4 the columns, each in one piece
				for c in 0..cn {
					let mut k = c; let mut pa = p[k]; let mut wa = w(wt[k]); let mut nn = ZERO; let (mut m, mut y) = (0.0, 0.0);
					for r in 1..rn {
						k += cn; let pb = p[k]; let wb = w(wt[k]); let mut d = pb - pa; let l = maxf(d.length(), 1e-7); d = d.div(l); let lo = -wa * nn.dot(d); let x = lo * m; self.t_c[r - 1] = x as f32; let all = wa + wb;
						if all == 0.0 { m = 0.0; y = 0.0; } else { m = 1.0 / (all + 1e-6 - lo * x); y = (l - w(t.lv[k]) - lo * y) * m; }
						self.t_n[r] = d; self.t_d[r] = y as f32; nn = d; pa = pb; wa = wb;
					}
					let mut lam = 0.0; nn = ZERO; self.t_c[rn - 1] = 0.0;
					for r in (1..rn).rev() {
						let x = w(self.t_d[r]) - w(self.t_c[r]) * lam; if wt[k] > 0.0 { let e = nn.mul(lam) - self.t_n[r].mul(x); p[k] = p[k] + e; if again > 0 { q[k] = q[k] + e; } }
						nn = self.t_n[r]; lam = x; k -= cn;
					}
				}
				// 5 off the body, off the sheets below, off the floor
				for &k in &t.free {
					let mut a = p[k]; let mut hit = false;
					for &c in &self.near[k * NEAR..k * NEAR + self.near_n[k]] {
						let ka = wd.ka[base + c]; let ax = wd.kd[base + c]; let mut d = a - ka; let mut f = clampf(d.dot(ax) * w(wd.ki[c]), 0.0, 1.0); d = d - ax.mul(f); let rad = w(wd.kr[c]) + w(wd.kt[c]) * f + w(t.off[k * nc + c]); let mut qc = w(wd.kq[c]); let mut l; let nn;
						if t.inner && wd.kind[c] == 1 && w(ax.1) < -0.5 * ax.length() {
							f = clampf((w(a.1) - w(ka.1)) / w(ax.1), 0.0, 1.0); d = a - ka - ax.mul(f); nn = V::new(w(core.0) - w(ka.0) - w(ax.0) * f, 0.0, w(core.2) - w(ka.2) - w(ax.2) * f).normalized(); qc = d.dot(nn);
							l = rad - (sq(d) - qc * qc) / rad * 0.6 - qc; if l <= 0.0 || l > 0.2 { continue; }
							l = minf(l, if qc > 0.0 { 0.006 } else { 0.003 });
						} else if qc != 1.0 {
							let z = wd.kz[base + c]; d = d + z.mul(d.dot(z) * (qc - 1.0)); l = sq(d); if l >= rad * rad || l < 1e-10 { continue; }
							l = l.sqrt(); let x = (d + z.mul(d.dot(z) * (qc - 1.0))).div(l); let gl = x.length(); nn = x.div(gl); l = (rad - l) / gl;
						} else {
							l = sq(d); if l >= rad * rad || l < 1e-10 { continue; }
							l = l.sqrt(); nn = d.div(l); l = rad - l;
						}
						l = minf(l, 0.012); let v = ka - wd.ka[back + c] + (ax - wd.kd[back + c]).mul(f); a = push(a, &mut q[k], v, nn, l, grip); hit = true;
					}
					for x in 0..self.on.len() {
						let y = &self.lie[x * n + k]; if !y.lies { continue; }
						let nn = lerp(y.n0, y.n1, u); let l = w(y.want) + w(y.slack) * (1.0 - 0.4 * u) - (a - lerp(y.s0, y.s1, u)).dot(nn); if l <= 0.0 { continue; }
						a = push(a, &mut q[k], (y.s1 - y.s0).div(SUB as f64), nn, minf(l, 0.010), grip); hit = true;
					}
					if w(a.1) < wd.floor + 0.01 { a.1 = (wd.floor + 0.01) as f32; hit = true; }
					if hit { p[k] = a; }
				}
			}
		}
		for k in cn..n { if wt[k] > 0.0 { let d = p[k] - p[k - cn]; let l = d.length(); let to = clampf(l, w(t.lv[k]) * 0.985, w(t.lv[k]) * 1.014); if l != to { let d = d.mul(to / l - 1.0); p[k] = p[k] + d; q[k] = q[k] + d; } } }
		self.out.h[i * n..(i + 1) * n].copy_from_slice(p);
	}
	/// _turn: every bone's turn from its neighbours, and the way out of a sheet at every point.
	fn turn(&mut self, i: usize) {
		let t = self.t; let (cn, n) = (t.cols, t.n); let a = i * n; let top = turn_of(&self.wd.at[t.joint][i].0);
		if cn == 1 {
			for k in 0..n {
				let mut q = if t.wt[k] == 0.0 { top } else { let f = self.frame(i, w(t.low[k])); let h = &self.out.h; arc(carry(f, t.tan0[k]), (h[a + if k < n - 1 { k + 1 } else { k }] - h[a + k - 1]).normalized()).times(f) };
				if k > 0 && qdot(q, self.out.r[a + k - 1]) < 0.0 { q = q.neg(); }
				self.out.r[a + k] = q;
			}
			return;
		}
		for k in 0..n {
			let (r, c) = (k / cn, k % cn); let h = &self.out.h[a..a + n]; let tu = h[t.right(r, c).unwrap_or(k)] - h[t.left(r, c).unwrap_or(k)]; let tv = h[if r < t.rows - 1 { k + cn } else { k }] - h[if r > 0 { k - cn } else { k }];
			self.out.n[a + k] = tu.cross(tv).normalized().mul(t.sign); if t.fixed { continue; }
			let q = if t.wt[k] > 0.0 { unit(face(tu, tv).times(t.face0[k].conj())) } else { top }; let was = if i > 0 { self.out.r[a + k - n] } else { q }; self.out.r[a + k] = if qdot(q, was) >= 0.0 { q } else { q.neg() };
		}
	}
}
/// A push first stops the way in; it never throws.
fn push(a: V, q: &mut V, v: V, nn: V, l: f64, grip: f64) -> V {
	let mut rel = a - *q - v; let into = rel.dot(nn); rel = (rel - nn.mul(into)).mul(grip); if into > 0.0 { rel = rel + nn.mul(into); }
	let a = a + nn.mul(l); *q = a - v - rel; a
}
fn face(u: V, v: V) -> Q { let n = u.cross(v); if sq(n) < 1e-14 { return Q(0.0, 0.0, 0.0, 1.0); } let (n, v) = (n.normalized(), v.normalized()); turn_of(&B::cols(v.cross(n), v, n)) }

/// Everybody, on at most `threads` threads: who lies on others comes after them. None: they lie on each other in a ring.
fn all(wd: &World, nets: &[Net], threads: usize) -> Option<Vec<Out>> {
	let done: Vec<OnceLock<Out>> = nets.iter().map(|_| OnceLock::new()).collect(); let mut left: Vec<usize> = (0..nets.len()).collect(); left.sort_by_key(|&x| std::cmp::Reverse(nets[x].n));
	while !left.is_empty() {
		let (now, later): (Vec<usize>, Vec<usize>) = left.iter().partition(|&&x| nets[x].on.iter().all(|&s| done[s].get().is_some())); if now.is_empty() { return None; }
		let next = AtomicUsize::new(0);
		let work = || while let Some(&x) = now.get(next.fetch_add(1, Relaxed)) { let on = nets[x].on.iter().filter_map(|&s| Some((&nets[s], done[s].get()?))).collect(); let _ = done[x].set(run(wd, &nets[x], on)); };
		std::thread::scope(|s| for _ in 0..threads.clamp(1, now.len()) { s.spawn(work); });
		left = later;
	}
	done.into_iter().map(OnceLock::into_inner).collect()
}

#[godot_api(secondary)]
impl ClayNative {
	/// swing.gd's _run for all nets: [places, turns] a net, every tick one after the other. Empty: something is missing, the script does it.
	#[func]
	fn swing(&self, world: VarDictionary, nets: VarArray, threads: i64) -> VarArray {
		let made = || -> Option<Vec<Out>> {
			let wd = World::of(&world)?; let count = nets.len(); let list = nets.iter_shared().map(|d| Net::of(&d.try_to::<VarDictionary>().ok()?, &wd, count)).collect::<Option<Vec<Net>>>()?;
			all(&wd, &list, threads.clamp(1, 64) as usize)
		};
		let mut out = VarArray::new();
		for o in made().unwrap_or_default() {
			let h: PackedVector3Array = o.h.iter().map(|v| v.to()).collect(); let r: PackedVector4Array = o.r.iter().map(|q| Vector4::new(q.0, q.1, q.2, q.3)).collect(); out.push(&varray![&h, &r].to_variant());
		}
		out
	}
}
