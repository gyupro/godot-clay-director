//! How near a body comes to itself, the floor and the things around it: body.gd's grids, the elbow plan of fix/self.gd, the fingers of qa/finger_checks.gd, the
//! boxes of qa/geometry.gd and qa/ground.gd. A pose comes in as the scripts keep it: a place per joint and a turn per joint. Vectors are 32 bits, plain numbers 64.
//! License: AGPL-3.0-or-later (godot_clay), after CozyClay 3.3.10 src/motion3/body.js, fix/self.js and qa/*.js (AGPL-3.0-or-later).
use crate::num::{self, clampf, maxf, minf, B, D3, V};
use crate::ClayNative;
use godot::global::{atan2, pow};
use godot::prelude::*;

const FAR: f64 = 0.1;
const OUT_MAX: f64 = 0.25;
const EPS: f64 = 1e-7; // compiler/math.gd

fn norm(a: V) -> V { let l = a.length(); if l > EPS { a.div(l) } else { V::default() } }
fn y_of(v: V) -> f64 { v.1 as f64 }
/// The points of a - b, n of them (geometry.gd seg_points).
fn seg(a: V, b: V, i: usize, n: usize) -> V { a + (b - a).mul(i as f64 / (n - 1) as f64) }

// ------------------------------------------------------------------ the body

struct Grid { b: usize, lo: V, n: [i64; 3], data: Vec<f32>, centre: V, reach: f64, axis: i64 }
struct Limb { radii: Vec<(f64, f64)>, skip: Vec<bool>, root: f64, end: i64 }

/// body.gd's Body: made once for a rig, never changed.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct ClayNativeBody { step: f64, joints: usize, grids: Vec<Grid>, limbs: Vec<Option<Limb>> }

/// A pose as the grids read it: every joint's place, and each grid's bone with its turn and the grid's centre in the world.
pub struct Pose<'a> { pub p: &'a [Vector3], r: Vec<B>, at: Vec<V> }
impl Pose<'_> { fn at(&self, j: usize) -> V { V::of(self.p[j]) } }

pub struct Hit { pub depth: f64, pub into: i64, pub p: V, pub r: f64 }

impl ClayNativeBody {
	/// centres: what body.gd keeps with the pose, as long as there are grids; empty: read now.
	pub fn pose<'a>(&self, p: &'a [Vector3], r: &Array<Basis>, centres: &[Vector3]) -> Option<Pose<'a>> {
		if p.len() < self.joints || r.len() < self.joints { return None; }
		let r: Vec<B> = self.grids.iter().map(|g| B::of(r.at(g.b))).collect();
		let at = if centres.len() == self.grids.len() { centres.iter().map(|&c| V::of(c)).collect() } else { self.grids.iter().zip(&r).map(|(g, r)| V::of(p[g.b]) + r.on(g.centre)).collect() };
		Some(Pose { p, r, at })
	}
	/// The grid's distance at f, in steps from its corner; both of body.gd's _sample and _sample64.
	fn sample(g: &Grid, f: D3) -> f64 {
		let [nx, ny, nz] = g.n;
		if f[0] < 0.0 || f[1] < 0.0 || f[2] < 0.0 || f[0] > (nx - 1) as f64 || f[1] > (ny - 1) as f64 || f[2] > (nz - 1) as f64 { return FAR; }
		let (x, y, z) = ((nx - 2).min(f[0] as i64), (ny - 2).min(f[1] as i64), (nz - 2).min(f[2] as i64));
		let (u, v, w) = (f[0] - x as f64, f[1] - y as f64, f[2] - z as f64); let a = ((x * ny + y) * nz + z) as usize; let nz = nz as usize; let b = a + ny as usize * nz;
		let Some(d) = g.data.get(a..b + nz + 2) else { return FAR }; let d = |i: usize| d[i - a] as f64;
		let c = |k: usize| d(a + k) * (1.0 - u) + d(b + k) * u; let (c00, c01, c10, c11) = (c(0), c(1), c(nz), c(nz + 1));
		(c00 * (1.0 - v) + c10 * v) * (1.0 - w) + (c01 * (1.0 - v) + c11 * v) * w
	}
	/// Signed distance (m) from q to the skin of every bone that `skip` does not name, and that bone, -1 for none.
	pub fn distance(&self, s: &Pose, q: V, skip: impl Fn(usize) -> bool) -> (f64, i64) {
		let mut best = FAR; let mut bone = -1;
		for (i, g) in self.grids.iter().enumerate() {
			if (q - s.at[i]).length() - g.reach > best || skip(g.b) { continue; }
			let d = Self::sample(g, (s.r[i].back(q - s.at(g.b)) - g.lo).div(self.step).wide());
			if d < best { best = d; bone = g.b as i64; }
		}
		(best as f32 as f64, bone) // the script answers in a Vector2
	}
	pub fn normal(&self, s: &Pose, q: V, h: f64, skip: impl Fn(usize) -> bool) -> V {
		let side = |k: usize| { let mut e = [0.0; 3]; e[k] = h; let e = V::new(e[0], e[1], e[2]); self.distance(s, q + e, &skip).0 - self.distance(s, q - e, &skip).0 };
		let g = V::new(side(0), side(1), side(2)); if g.length() > 1e-7 { g.normalized() } else { V::default() }
	}
	pub fn keep_out(&self, s: &Pose, q: V, clear: f64, skip: impl Fn(usize) -> bool) -> V {
		let (d, hb) = self.distance(s, q, &skip); if d >= clear || hb < 0 { return q; }
		let hb = hb as usize; let a = s.at(hb); let end = self.grids.iter().find(|g| g.b == hb).map_or(-1, |g| g.axis);
		let ab = if end >= 0 { s.at(end as usize) } else { a } - a; let t = if ab.dot(ab) > 1e-9 { clampf((q - a).dot(ab) / ab.dot(ab), 0.0, 1.0) } else { 0.0 };
		let off = q - (a + ab.mul(t)); let dir = if off.length() > 1e-4 { off.div(off.length()) } else { self.normal(s, q, 0.01, &skip) };
		if dir == V::default() { return q; }
		let near = |k: f64| self.distance(s, q + dir.mul(k), |b| b != hb).0; let (mut lo, mut hi) = (0.0, 0.02);
		while near(hi) < clear && hi < OUT_MAX { lo = hi; hi = minf(OUT_MAX, hi * 2.0); }
		for _ in 0..10 { let mid = (lo + hi) / 2.0; if near(mid) >= clear { hi = mid; } else { lo = mid; } }
		q + dir.mul(hi)
	}
	fn limb(&self, b: i64) -> Option<&Limb> { self.limbs.get(usize::try_from(b).ok()?)?.as_ref() }
	pub fn segment_depth(&self, s: &Pose, b: i64, a: V, c: V) -> f64 {
		let mut worst = 0.0; let Some(l) = self.limb(b) else { return worst };
		for &(t, r) in &l.radii { if t < l.root { continue; } let d = self.distance(s, a + (c - a).mul(t), |j| l.skip[j]); if d.1 >= 0 { worst = maxf(worst, r - d.0); } }
		worst
	}
	pub fn segment_depth64(&self, s: &Pose, b: i64, a: D3, c: D3) -> f64 {
		let mut worst = 0.0; let Some(l) = self.limb(b) else { return worst };
		for &(t, radius) in &l.radii {
			if t < l.root { continue; }
			let q = [a[0] + (c[0] - a[0]) * t, a[1] + (c[1] - a[1]) * t, a[2] + (c[2] - a[2]) * t]; let p = V::new(q[0], q[1], q[2]); let mut best = FAR;
			for (i, g) in self.grids.iter().enumerate() {
				if (p - s.at[i]).length() - g.reach > best + 1e-6 || l.skip[g.b] { continue; }
				let d = num::sub(q, s.at(g.b).wide()); let r = &s.r[i]; let lo = g.lo.wide(); let f = |k: usize| { let c = r.col(k).wide(); (d[0] * c[0] + d[1] * c[1] + d[2] * c[2] - lo[k]) / self.step };
				best = minf(best, Self::sample(g, [f(0), f(1), f(2)]));
			}
			if best < FAR { worst = maxf(worst, radius - best); }
		}
		worst
	}
	pub fn limb_depth(&self, s: &Pose, b: i64) -> Hit {
		let mut worst = Hit { depth: 0.0, into: -1, p: V::default(), r: 0.0 }; let Some(l) = self.limb(b) else { return worst }; if l.end < 0 { return worst; }
		let a = s.at(b as usize); let axis = s.at(l.end as usize) - a;
		for &(t, r) in &l.radii {
			if t < l.root { continue; }
			let p = a + axis.mul(t); let d = self.distance(s, p, |j| l.skip[j]); let depth = r - d.0; if d.1 >= 0 && depth > worst.depth { worst = Hit { depth, into: d.1, p, r }; }
		}
		worst
	}
}

fn far() -> Vector2 { Vector2::new(FAR as f32, -1.0) }

#[godot_api]
impl ClayNativeBody {
	#[func]
	fn centres(&self, p: PackedVector3Array, r: Array<Basis>) -> PackedVector3Array { self.pose(p.as_slice(), &r, &[]).map(|s| s.at.iter().map(|c| c.to()).collect()).unwrap_or_default() }
	#[func]
	fn distance_at(&self, p: PackedVector3Array, r: Array<Basis>, centres: PackedVector3Array, q: Vector3, skip: VarDictionary) -> Vector2 {
		let Some(s) = self.pose(p.as_slice(), &r, centres.as_slice()) else { return far() }; let d = self.distance(&s, V::of(q), |b| skip.contains_key(b as i64)); Vector2::new(d.0 as f32, d.1 as f32)
	}
	#[func]
	fn normal_at(&self, p: PackedVector3Array, r: Array<Basis>, centres: PackedVector3Array, q: Vector3, skip: VarDictionary, h: f64) -> Vector3 {
		let out = self.named(&skip); self.pose(p.as_slice(), &r, centres.as_slice()).map_or(Vector3::ZERO, |s| self.normal(&s, V::of(q), h, |b| out[b]).to())
	}
	#[func]
	fn kept_out(&self, p: PackedVector3Array, r: Array<Basis>, centres: PackedVector3Array, q: Vector3, clear: f64, skip: VarDictionary) -> Vector3 {
		self.pose(p.as_slice(), &r, centres.as_slice()).map_or(q, |s| self.keep_out(&s, V::of(q), clear, |b| skip.contains_key(b as i64)).to())
	}
	#[func]
	fn segment(&self, p: PackedVector3Array, r: Array<Basis>, centres: PackedVector3Array, b: i64, a: Vector3, c: Vector3) -> f64 { self.pose(p.as_slice(), &r, centres.as_slice()).map_or(0.0, |s| self.segment_depth(&s, b, V::of(a), V::of(c))) }
	#[func]
	fn segment64(&self, p: PackedVector3Array, r: Array<Basis>, centres: PackedVector3Array, b: i64, ends: PackedFloat64Array) -> f64 {
		let &[ax, ay, az, cx, cy, cz] = ends.as_slice() else { return 0.0 }; let (a, c) = ([ax, ay, az], [cx, cy, cz]); self.pose(p.as_slice(), &r, centres.as_slice()).map_or(0.0, |s| self.segment_depth64(&s, b, a, c))
	}
	/// body.gd's limb_depth of each of `bones`, six numbers a bone: depth, into (-1: nothing), the point, its radius.
	#[func]
	fn limbs_in(&self, p: PackedVector3Array, r: Array<Basis>, centres: PackedVector3Array, bones: PackedInt32Array) -> PackedFloat64Array {
		let Some(s) = self.pose(p.as_slice(), &r, centres.as_slice()) else { return PackedFloat64Array::new() };
		bones.as_slice().iter().flat_map(|&b| { let h = self.limb_depth(&s, b as i64); let p = h.p.wide(); [h.depth, h.into as f64, p[0], p[1], p[2], h.r] }).collect()
	}
	/// What every turn of an elbow costs (fix/self.gd _costs). arm: [shoulder, elbow, wrist]; boxes: those in the arm's reach; empty: this frame needs no turn.
	#[func]
	#[allow(clippy::too_many_arguments)]
	fn elbow_costs(&self, p: PackedVector3Array, r: Array<Basis>, centres: PackedVector3Array, arm: PackedInt32Array, cur: f64, tw: f64, wing: f64, boxes: PackedVector3Array, upper: f64, fore: f64, turns: i64) -> PackedFloat64Array {
		let none = PackedFloat64Array::new(); let Some(s) = self.pose(p.as_slice(), &r, centres.as_slice()) else { return none };
		let arm = arm.as_slice(); if arm.len() != 3 || arm.iter().any(|&j| j < 0 || j as usize >= self.joints) { return none; }
		let arm = Arm { body: self, s: &s, a: arm[0] as i64, fa: arm[1] as i64, top: s.at(arm[0] as usize).wide(), e: s.at(arm[1] as usize).wide(), hand: s.at(arm[2] as usize).wide(), boxes: boxes_of(boxes.as_slice()), thick: [upper, fore] };
		if turns == 0 { return PackedFloat64Array::from([arm.turned(0.0, false)[0]]); }
		let base = arm.turned(-cur, true)[1];
		(0..turns).map(|j| {
			let deg = -90.0 + j as f64 * 10.0; let x = arm.turned(deg * tw - cur, true); let cm = maxf(0.0, x[0] - ALLOW) * 100.0;
			let hit = maxf(0.0, x[1] - maxf(base, ALLOW)) * 100.0; let high = maxf(0.0, wing - x[3]) * 100.0; let turn = deg / 10.0;
			DEEP * (cm * cm + hit * hit) + TURN * turn * turn + RISE * pow(x[2] * 100.0, 2.0) + WING_PRICE * high * high
		}).collect()
	}
}
impl ClayNativeBody {
	/// Dictionary keys as a list by bone, for what asks for the same bones many times.
	fn named(&self, skip: &VarDictionary) -> Vec<bool> { let mut out = vec![false; self.joints]; for g in &self.grids { out[g.b] = skip.contains_key(g.b as i64); } out }
}

// ------------------------------------------------------------------ the elbow's turn, fix/self.gd

const ALLOW: f64 = 0.003;
const DEEP: f64 = 40.0;
const TURN: f64 = 0.05;
const RISE: f64 = 4.0;
const CHANGE: f64 = 2.0;
const LOW: f64 = 0.09;
const WING_PRICE: f64 = 400.0;

struct Arm<'a> { body: &'a ClayNativeBody, s: &'a Pose<'a>, a: i64, fa: i64, top: D3, e: D3, hand: D3, boxes: Vec<Bx>, thick: [f64; 2] }
impl Arm<'_> {
	/// _elbow: skin depth, depth in the boxes, height past LOW, height under the shoulder.
	fn turned(&self, deg: f64, scene: bool) -> [f64; 4] {
		let (top, hand) = (self.top, self.hand); let mut e = self.e;
		if deg != 0.0 {
			let u = { let v = num::sub(hand, top); let l = num::ln(v); if l > 1e-9 { [v[0] / l, v[1] / l, v[2] / l] } else { [0.0; 3] } };
			let h = deg * std::f64::consts::PI / 180.0 / 2.0; let k = num::sn(h); let (x, y, z, w) = (u[0] * k, u[1] * k, u[2] * k, num::cs(h)); let v = num::sub(e, top);
			let row = |m: D3| m[0] * v[0] + m[1] * v[1] + m[2] * v[2];
			e = num::add(top, [row([1.0 - 2.0 * (y * y + z * z), 2.0 * (x * y - z * w), 2.0 * (x * z + y * w)]), row([2.0 * (x * y + z * w), 1.0 - 2.0 * (x * x + z * z), 2.0 * (y * z - x * w)]), row([2.0 * (x * z - y * w), 2.0 * (y * z + x * w), 1.0 - 2.0 * (x * x + y * y)])]);
		}
		let depth = maxf(self.body.segment_depth64(self.s, self.a, top, e), self.body.segment_depth64(self.s, self.fa, e, hand)); let to = |v: D3| V::new(v[0], v[1], v[2]);
		let within = |a: V, b: V, r: f64| { let mut worst = 0.0; for o in &self.boxes { for i in 0..5 { worst = maxf(worst, r - o.sd(seg(a, b, i, 5))); } } worst };
		let hit = if scene && !self.boxes.is_empty() { maxf(within(to(top), to(e), self.thick[0]), within(to(e), to(hand), self.thick[1])) } else { 0.0 };
		[depth, hit, maxf(0.0, e[1] - (top[1] - LOW)), top[1] - e[1]]
	}
}

// ------------------------------------------------------------------ boxes, qa/geometry.gd and qa/ground.gd

/// A thing's box as ground.gd packs it, seven vectors: foot, the three columns of its turn, half its size, its centre, (its reach, 0, 0).
struct Bx { pos: V, r: B, half: V, c: V, reach: f64 }
fn boxes_of(rows: &[Vector3]) -> Vec<Bx> { rows.chunks_exact(7).map(|b| { let v = |i: usize| V::of(b[i]); Bx { pos: v(0), r: B::cols(v(1), v(2), v(3)), half: v(4), c: v(5), reach: b[6].x as f64 } }).collect() }
impl Bx {
	fn sd(&self, p: V) -> f64 {
		let q = self.r.back(p - self.pos).wide(); let h = self.half.wide(); let d = V::new(q[0].abs() - h[0], (q[1] - h[1]).abs() - h[1], q[2].abs() - h[2]).wide();
		V::new(maxf(d[0], 0.0), maxf(d[1], 0.0), maxf(d[2], 0.0)).length() + minf(maxf(d[0], maxf(d[1], d[2])), 0.0)
	}
	/// geometry.gd box_normal.
	fn normal(&self, p: V) -> V {
		let h = self.half; let mut q = self.r.back(p - self.pos); q.1 = (q.1 as f64 - h.1 as f64) as f32; let (q, d) = (q.wide(), V(q.0.abs() - h.0, q.1.abs() - h.1, q.2.abs() - h.2).wide()); let mut n = [0.0; 3];
		let i = if d[0] < d[1] { if d[1] < d[2] { 2 } else { 1 } } else if d[0] < d[2] { 2 } else { 0 }; let sign = |x: f64| if x > 0.0 { 1.0 } else if x < 0.0 { -1.0 } else { 0.0 };
		if d[i] < 0.0 { n[i] = if q[i] == 0.0 { 1.0 } else { sign(q[i]) }; } else { for k in 0..3 { if d[k] > 0.0 { n[k] = sign(q[k]) * d[k]; } } }
		let n = V::new(n[0], n[1], n[2]); self.r.on(if n.length() > 1e-9 { n.div(n.length()) } else { V(0.0, 1.0, 0.0) })
	}
	/// foot_checks.gd foot_depths: how deep points go in through the top and through the sides, and which of them; -INF, -1: none.
	fn depths(&self, points: impl Iterator<Item = V>) -> [f64; 4] {
		let mut out = [f64::NEG_INFINITY, f64::NEG_INFINITY, -1.0, -1.0];
		for (i, p) in points.enumerate() { let d = -self.sd(p); if d <= 0.0 { continue; } let way = if y_of(self.normal(p)) > TOP { 0 } else { 1 }; if d > out[way] { out[way] = d; out[way + 2] = i as f64; } }
		out
	}
	/// ground.gd _top_over: None where the vertical line through p misses the box.
	fn top_over(&self, p: V) -> Option<f64> {
		if V(p.0 - self.c.0, p.2 - self.c.2, 0.0).length() > self.reach { return None; }
		let q = self.r.back(p - self.c).wide(); let half = self.half.wide(); let up = self.r.0[1].wide(); let (mut lo, mut hi) = (f64::NEG_INFINITY, f64::INFINITY);
		for k in 0..3 {
			let (d, h) = (up[k], half[k]); if d.abs() < 1e-7 { if q[k].abs() > h { return None; } continue; }
			let t1 = (-h - q[k]) / d; let t2 = (h - q[k]) / d; lo = maxf(lo, minf(t1, t2)); hi = minf(hi, maxf(t1, t2));
		}
		if lo <= hi { Some(y_of(p) + hi) } else { None }
	}
}
/// ground.gd ground_y: the height of the ground under p, `sink` above it at most.
fn ground_y(boxes: &[Bx], p: V, sink: f64) -> f64 { let mut g = 0.0; for b in boxes { if let Some(top) = b.top_over(p) { if top <= y_of(p) + sink && top > g { g = top; } } } g }

// ------------------------------------------------------------------ the skin and the fingers, qa/floor.gd and qa/support.gd

/// hand: whether it is a hand's; of a skin of the feet, whether it is the right one's.
struct Part { b: usize, hand: bool, pts: Vec<V>, reach: f64 }
/// floor.gd's body_skin at one spacing, with the finger joints of both hands. Made once for a rig, never changed.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct ClayNativeSkin { joints: usize, parts: Vec<Part>, fingers: [Vec<usize>; 2], hands: [usize; 2], r: f64, past: f64 }

const NEAR: f64 = 0.05; // qa/support.gd
const HAND_REACH: f64 = 0.25;
const SINK: f64 = 0.05;
const UPRIGHT: f64 = 0.99;
const SKIN_REACH: f64 = 0.2;
const TOP: f64 = 0.7; // qa/foot_checks.gd and qa/finger_collide.gd: a face whose outside looks this far up is a top

impl ClayNativeSkin {
	/// geometry.gd finger_capsules: the ends of each phalanx.
	fn capsules(&self, p: &[Vector3], side: usize) -> Vec<(V, V)> {
		self.fingers[side].chunks_exact(4).flat_map(|j| (0..3).map(move |i| {
			let a = V::of(p[j[i]]); let tip = V::of(p[j[i + 1]]); let ab = tip - a; let l = ab.length();
			(a, if i == 2 && l > 1e-9 { tip - ab.mul(minf(0.9, (self.r - self.past) / l)) } else { tip })
		})).collect()
	}
	/// floor.gd visit_skin in its order: visit(p, r) for the skin and the fingers' axes until it says true. only_hands: hand and finger parts alone.
	fn visit(&self, p: &[Vector3], r: &Array<Basis>, only_hands: bool, mut visit: impl FnMut(V, f64) -> bool) -> bool {
		for e in &self.parts {
			if only_hands && !e.hand { continue; }
			let (o, r) = (V::of(p[e.b]), B::of(r.at(e.b))); for &q in &e.pts { if visit(r.on(q) + o, 0.0) { return true; } }
		}
		(0..2).any(|side| self.capsules(p, side).iter().any(|&(a, b)| (0..3).any(|i| visit(seg(a, b, i, 3), self.r))))
	}
	fn fits(&self, p: &[Vector3], r: &Array<Basis>) -> bool { p.len() >= self.joints && r.len() >= self.joints }
	fn over_top(boxes: &[Bx], b: &Bx, p: V) -> Option<f64> {
		let c = [b.r.col(0).wide(), b.r.col(1).wide(), b.r.col(2).wide()]; let (q, pos, half) = (p.wide(), b.pos.wide(), b.half.wide());
		if !(c[1][1] > UPRIGHT) { let g = ground_y(boxes, p, SINK); return if g > 0.0 { Some(q[1] - g) } else { None }; }
		let (x, z) = (q[0] - pos[0], q[2] - pos[2]); if !((c[0][0] * x + c[0][2] * z).abs() <= half[0] && (c[2][0] * x + c[2][2] * z).abs() <= half[2]) { return None; }
		let top = (b.pos + b.r.col(1).mul(2.0).mul(half[1])).wide(); Some(q[1] - (top[1] - (c[1][0] * (q[0] - top[0]) + c[1][2] * (q[2] - top[2])) / c[1][1]))
	}
}

#[godot_api]
impl ClayNativeSkin {
	/// floor.gd floor_depths: how deep each part of the skin, then each hand's fingers, goes under the floor; NAN where it cannot be deeper than `past`.
	#[func]
	fn depths(&self, p: PackedVector3Array, r: Array<Basis>, past: f64, reach: f64) -> PackedFloat64Array {
		let p = p.as_slice(); if !self.fits(p, &r) { return PackedFloat64Array::new(); }
		let skin = self.parts.iter().map(|e| {
			let o = p[e.b].y as f64; if e.reach - o <= past { return f64::NAN; }
			let row = B::of(r.at(e.b)).0[1]; let mut low = f64::INFINITY; for &q in &e.pts { low = minf(low, row.dot(q)); }
			-(o + low)
		});
		let hands = (0..2).map(|k| {
			if self.fingers[k].is_empty() || p[self.hands[k]].y as f64 - reach > -past { return f64::NAN; }
			self.capsules(p, k).iter().fold(f64::NEG_INFINITY, |most, (a, b)| maxf(most, self.r - minf(y_of(*a), y_of(*b))))
		});
		skin.chain(hands).collect()
	}
	/// relaxed.gd _read_support: how near those parts of the skin and those hands' fingers come to a box, read until it is under `near`.
	#[func]
	fn gap(&self, p: PackedVector3Array, r: Array<Basis>, only: PackedInt32Array, sides: PackedInt32Array, bx: PackedVector3Array, near: f64) -> f64 {
		let p = p.as_slice(); let mut d = f64::INFINITY; let bx = boxes_of(bx.as_slice()); let Some(b) = bx.first() else { return d }; if !self.fits(p, &r) { return d; }
		for e in only.as_slice().iter().filter_map(|&i| self.parts.get(i as usize)) { let (o, r) = (V::of(p[e.b]), B::of(r.at(e.b))); for &q in &e.pts { d = minf(d, b.sd(r.on(q) + o) - 0.0); if d < near { return d; } } }
		for &side in sides.as_slice() { for (a, c) in self.capsules(p, (side & 1) as usize) { for i in 0..3 { d = minf(d, b.sd(seg(a, c, i, 3)) - self.r); if d < near { return d; } } } }
		d
	}
	/// foot_checks.gd: this skin is that of the feet, `hands` the ankles. Every box a foot's points come near: side, box, depth through its top, through its sides.
	#[func]
	fn feet_in(&self, p: PackedVector3Array, r: Array<Basis>, boxes: PackedVector3Array, far: f64) -> PackedFloat64Array {
		let p = p.as_slice(); if !self.fits(p, &r) { return PackedFloat64Array::new(); }
		let boxes = boxes_of(boxes.as_slice()); let mut out = vec![];
		for side in 0..2 {
			let ankle = V::of(p[self.hands[side]]); let mut probes: Vec<V> = vec![];
			for (n, b) in boxes.iter().enumerate() {
				if (ankle - b.c).length() > b.reach + far { continue; }
				if probes.is_empty() { for e in self.parts.iter().filter(|e| e.hand == (side == 1)) { let (o, r) = (V::of(p[e.b]), B::of(r.at(e.b))); probes.extend(e.pts.iter().map(|&q| r.on(q) + o)); } }
				if probes.iter().all(|&q| (q - b.c).length() > b.reach) { continue; }
				let d = b.depths(probes.iter().copied()); out.extend([side as f64, n as f64, d[0], d[1]]);
			}
		}
		PackedFloat64Array::from(out)
	}
	/// finger_collide.gd: the boxes near a hand with fingers, as pairs of side and box.
	#[func]
	fn hands_by(&self, p: PackedVector3Array, boxes: PackedVector3Array) -> PackedInt32Array {
		let p = p.as_slice(); if p.len() < self.joints { return PackedInt32Array::new(); }
		let boxes = boxes_of(boxes.as_slice()); let mut out = vec![];
		for side in 0..2 {
			let caps = self.capsules(p, side); if caps.is_empty() { continue; }
			let wrist = V::of(p[self.hands[side]]); let reach = caps.iter().fold(0.0, |most, c| maxf(most, (c.1 - wrist).length() + self.r));
			for (n, b) in boxes.iter().enumerate() { if !((wrist - b.c).length() - b.reach > reach) { out.push(side as i32); out.push(n as i32); } }
		}
		PackedInt32Array::from(out)
	}
	/// The fingers of a hand in box n: how far past its limit the worst point is, its depth, that limit. own: the spec's own limit or NAN.
	#[func]
	fn fingers_in(&self, p: PackedVector3Array, boxes: PackedVector3Array, side: i64, n: i64, own: f64, allow: f64, ground: f64) -> PackedFloat64Array {
		let p = p.as_slice(); let mut out = [f64::NEG_INFINITY, 0.0, 0.0]; let boxes = boxes_of(boxes.as_slice()); let Some(b) = boxes.get(n as usize) else { return PackedFloat64Array::from(out) }; if p.len() < self.joints { return PackedFloat64Array::from(out); }
		for (a, c) in self.capsules(p, (side & 1) as usize) { for i in 0..4 {
			let q = seg(a, c, i, 4); let depth = self.r - b.sd(q); if depth <= 0.0 { continue; }
			let most = if !own.is_nan() { own } else if y_of(b.normal(q)) > TOP { ground } else { allow }; if depth - most > out[0] { out = [depth - most, depth, most]; }
		} }
		PackedFloat64Array::from(out)
	}
	/// support.gd skin_carries.
	#[func]
	fn carries(&self, p: PackedVector3Array, r: Array<Basis>, boxes: PackedVector3Array) -> bool {
		let p = p.as_slice(); if !self.fits(p, &r) { return false; }
		let mut low = p.iter().fold(f64::INFINITY, |low, q| minf(low, q.y as f64)); low -= SKIN_REACH;
		if low < NEAR && self.visit(p, &r, false, |q, r| y_of(q) - r < NEAR) { return true; }
		let boxes = boxes_of(boxes.as_slice()); if boxes.is_empty() { return false; }
		let held: Vec<&Bx> = boxes.iter().filter(|b| self.hands.iter().any(|&j| (V::of(p[j]) - b.c).length() < b.reach + HAND_REACH)).collect();
		if !held.is_empty() && self.visit(p, &r, true, |q, r| held.iter().any(|b| b.sd(q) - r < NEAR)) { return true; }
		let mut high = f64::NEG_INFINITY; for b in &boxes { high = maxf(high, y_of(b.c) + b.reach); }
		high += NEAR;
		low < high && self.visit(p, &r, false, |q, r| {
			if !(y_of(q) - r < high) { return false; }
			let q = V(q.0, (y_of(q) - r) as f32, q.2); boxes.iter().any(|b| Self::over_top(&boxes, b, q).is_some_and(|h| h > -SINK && h < NEAR))
		})
	}
}

// ------------------------------------------------------------------ the fingers against each other, qa/finger_checks.gd

const PHALANX: f64 = 0.009;
const PEN: f64 = 0.004;
const ROM: [[f64; 2]; 3] = [[-45.0, 100.0], [-5.0, 115.0], [-20.0, 90.0]];

/// Signed degrees from a to b about the unit axis.
fn turn(a: V, b: V, axis: V) -> f64 { let p = norm(a - axis.mul(a.dot(axis))); let q = norm(b - axis.mul(b.dot(axis))); atan2(p.cross(q).dot(axis), p.dot(q)) * (180.0 / std::f64::consts::PI) }
/// One hand of one pose: j its wrist and 16 finger joints (four a finger, index to pinky); a row for everything wrong: what (0 bent back, 1 curled past its
/// range, 2 in another finger), finger, phalanx or the other finger, both phalanges, value, limit.
fn hand_rows(p: &[Vector3], j: &[i32], side: f64, k: f64, mut row: impl FnMut([f64; 7])) {
	let at = |i: usize| V::of(p[j[i] as usize]); let f = |f: usize, i: usize| at(1 + f * 4 + i);
	let d = norm(f(1, 0) - at(0)); let l = f(0, 0) - f(3, 0); let l = norm(l - d.mul(l.dot(d))); let knuckle = l.mul(side);
	for n in 0..4 {
		let mut prev = d; let flex = [0, 1, 2].map(|i| { let bone = norm(f(n, i + 1) - f(n, i)); let x = turn(prev, bone, knuckle); prev = bone; x });
		for i in 0..3 { let (x, w) = (flex[i], n as f64); if x < ROM[i][0] { row([0.0, w, i as f64, 0.0, 0.0, -x, -ROM[i][0]]); } else if x > ROM[i][1] { row([1.0, w, i as f64, 0.0, 0.0, x, ROM[i][1]]); } }
	}
	let touch = 2.0 * PHALANX * k; let pen = PEN * k;
	for n in 0..4 { for o in n + 1..4 {
		let mut worst = pen; let mut who = None;
		for a in 0..3 { for b in 0..3 {
			let (q, s) = (f(n, a), f(o, b)); if (q - s).length() > touch - worst + 0.12 * k { continue; }
			let overlap = touch - num::seg_seg(q.wide(), f(n, a + 1).wide(), s.wide(), f(o, b + 1).wide()); if overlap > worst { worst = overlap; who = Some((a, b)); }
		} }
		if let Some((a, b)) = who { row([2.0, n as f64, o as f64, a as f64, b as f64, worst, pen]); }
	} }
}

/// geometry.gd seg_dist: how near p1-q1, on nine points, comes to p2-q2.
fn seg_dist(p1: V, q1: V, p2: V, q2: V) -> f64 {
	let d2 = q2 - p2; let dd = d2.dot(d2);
	(0..9).fold(f64::INFINITY, |best, i| { let a = seg(p1, q1, i, 9); let u = if dd < 1e-12 { 0.0 } else { clampf((a - p2).dot(d2) / dd, 0.0, 1.0) }; minf(best, (a - (p2 + d2.mul(u))).length()) })
}
/// compiler/math.gd angle: degrees between two directions, 90 when one is none.
fn angle(a: V, b: V) -> f64 { let (p, q) = (norm(a), norm(b)); if p == V::default() || q == V::default() { 90.0 } else { atan2(p.cross(q).length(), p.dot(q)) * (180.0 / std::f64::consts::PI) } }
/// The places of all frames of a take, or None where one has fewer joints than `joints` names.
fn takes(frames: &VarArray, joints: &[i32]) -> Option<Vec<PackedVector3Array>> {
	let most = joints.iter().copied().max().unwrap_or(-1); if joints.iter().any(|&j| j < 0) { return None; }
	frames.iter_shared().map(|p| vecs(&p).filter(|p| p.len() as i64 > most as i64)).collect()
}
/// floor.gd and foot_checks.gd keep one point of the skin a cube of `spacing`.
#[derive(Default)]
struct Cubes(std::collections::HashSet<[i32; 3]>);
impl Cubes { fn fresh(&mut self, q: D3, spacing: f64) -> bool { self.0.insert(q.map(|x| (x / spacing).floor() as i32)) } }

fn vecs(v: &Variant) -> Option<PackedVector3Array> { v.try_to::<PackedVector3Array>().ok() }

#[godot_api(secondary)]
impl ClayNative {
	/// body.gd's Body. grids: [bone, corner, dims, metres, centre, reach, the joint its axis ends at] each; limbs: [bone, [t, r, ..], the bones it may touch, root,
	/// the joint its axis ends at]. null for what this does not foresee.
	#[func]
	fn touch_body(&self, step: f64, joints: i64, grids: VarArray, limbs: VarArray) -> Option<Gd<ClayNativeBody>> {
		let joints = usize::try_from(joints).ok()?; let bone = |v: Option<Variant>| -> Option<usize> { usize::try_from(v?.try_to::<i64>().ok()?).ok().filter(|&b| b < joints) }; let end = |v: Option<Variant>| -> Option<i64> { v?.try_to::<i64>().ok().filter(|&b| b < joints as i64) };
		let grids = grids.iter_shared().map(|g| -> Option<Grid> {
			let g = g.try_to::<VarArray>().ok()?; let d = g.get(2)?.try_to::<Vector3i>().ok()?; let data = g.get(3)?.try_to::<PackedFloat32Array>().ok()?;
			if d.x < 2 || d.y < 2 || d.z < 2 || data.len() != d.x as usize * d.y as usize * d.z as usize { return None; }
			let v = |i: usize| -> Option<V> { Some(V::of(g.get(i)?.try_to::<Vector3>().ok()?)) };
			Some(Grid { b: bone(g.get(0))?, lo: v(1)?, n: [d.x as i64, d.y as i64, d.z as i64], data: data.as_slice().to_vec(), centre: v(4)?, reach: g.get(5)?.try_to_relaxed::<f64>().ok()?, axis: end(g.get(6))? })
		}).collect::<Option<Vec<_>>>()?;
		let mut all: Vec<Option<Limb>> = (0..joints).map(|_| None).collect();
		for l in limbs.iter_shared() {
			let l = l.try_to::<VarArray>().ok()?; let radii = l.get(1)?.try_to::<PackedFloat64Array>().ok()?; let mut skip = vec![false; joints];
			for &b in l.get(2)?.try_to::<PackedInt32Array>().ok()?.as_slice() { if b >= 0 && (b as usize) < joints { skip[b as usize] = true; } }
			all[bone(l.get(0))?] = Some(Limb { radii: radii.as_slice().chunks_exact(2).map(|t| (t[0], t[1])).collect(), skip, root: l.get(3)?.try_to_relaxed::<f64>().ok()?, end: end(l.get(4))? });
		}
		Some(Gd::from_object(ClayNativeBody { step, joints, grids, limbs: all }))
	}

	/// floor.gd's skin. parts: [bone, whether it is a hand's, points, reach] each; hands: both wrists; fingers: 20 joints a hand, thumb to pinky, or none.
	#[func]
	fn touch_skin(&self, joints: i64, parts: VarArray, hands: PackedInt32Array, left: PackedInt32Array, right: PackedInt32Array, r: f64, past: f64) -> Option<Gd<ClayNativeSkin>> {
		let joints = usize::try_from(joints).ok()?; let known = |l: &PackedInt32Array| -> Option<Vec<usize>> { l.as_slice().iter().map(|&b| usize::try_from(b).ok().filter(|&b| b < joints)).collect() };
		let parts = parts.iter_shared().map(|e| -> Option<Part> {
			let e = e.try_to::<VarArray>().ok()?; let b = usize::try_from(e.get(0)?.try_to::<i64>().ok()?).ok().filter(|&b| b < joints)?;
			Some(Part { b, hand: e.get(1)?.try_to::<bool>().ok()?, pts: vecs(&e.get(2)?)?.as_slice().iter().map(|&q| V::of(q)).collect(), reach: e.get(3)?.try_to_relaxed::<f64>().ok()? })
		}).collect::<Option<Vec<_>>>()?;
		let hands = known(&hands)?; Some(Gd::from_object(ClayNativeSkin { joints, parts, fingers: [known(&left)?, known(&right)?], hands: [*hands.first()?, *hands.get(1)?], r, past }))
	}

	/// finger_checks.gd over a take. frames: the joints' places on each; hands: 17 joints for each hand (hand_rows), sides: -1 left, 1 right; nine numbers a row:
	/// frame, which of the hands, then hand_rows.
	#[func]
	fn finger_rows(&self, frames: VarArray, hands: PackedInt32Array, sides: PackedFloat64Array, k: f64) -> PackedFloat64Array {
		let mut out: Vec<f64> = vec![]; let most = hands.as_slice().iter().copied().max().unwrap_or(-1); if hands.as_slice().iter().any(|&j| j < 0) { return PackedFloat64Array::new(); }
		for (f, p) in frames.iter_shared().enumerate() {
			let Some(p) = vecs(&p) else { continue }; let p = p.as_slice(); if p.len() as i64 <= most as i64 { continue; }
			for (h, (j, &side)) in hands.as_slice().chunks_exact(17).zip(sides.as_slice()).enumerate() { hand_rows(p, j, side, k, |r| { out.push(f as f64); out.push(h as f64); out.extend(r); }); }
		}
		PackedFloat64Array::from(out)
	}

	/// geometry.gd seg_dist over a take: four joints a pair of segments, a number a pair on every frame.
	#[func]
	fn seg_dists(&self, frames: VarArray, joints: PackedInt32Array) -> PackedFloat64Array {
		let j = joints.as_slice(); let Some(all) = takes(&frames, j) else { return PackedFloat64Array::new() };
		all.iter().flat_map(|p| { let p = p.as_slice(); j.chunks_exact(4).map(move |j| { let v = |i: usize| V::of(p[j[i] as usize]); seg_dist(v(0), v(1), v(2), v(3)) }) }).collect()
	}
	/// The angle between a-b and c-d over a take: four joints an angle, a number an angle on every frame.
	#[func]
	fn angles(&self, frames: VarArray, joints: PackedInt32Array) -> PackedFloat64Array {
		let j = joints.as_slice(); let Some(all) = takes(&frames, j) else { return PackedFloat64Array::new() };
		all.iter().flat_map(|p| { let p = p.as_slice(); j.chunks_exact(4).map(move |j| { let v = |i: usize| V::of(p[j[i] as usize]); angle(v(1) - v(0), v(3) - v(2)) }) }).collect()
	}
	/// How far each joint's bone leaves its length at rest over a take, at most; 0 for a joint without a parent.
	#[func]
	fn stretch(&self, frames: VarArray, parents: PackedInt32Array, rest: PackedVector3Array) -> PackedFloat64Array {
		let (up, rest) = (parents.as_slice(), rest.as_slice()); if rest.len() < up.len() { return PackedFloat64Array::new(); }
		let most = up.iter().copied().max().unwrap_or(0).max(up.len() as i32 - 1); let Some(all) = takes(&frames, &[most]) else { return PackedFloat64Array::new() };
		up.iter().enumerate().map(|(j, &u)| {
			let Some(&r) = usize::try_from(u).ok().and_then(|u| rest.get(u)) else { return 0.0 }; let least = (V::of(rest[j]) - V::of(r)).length();
			all.iter().fold(0.0, |drift, p| { let p = p.as_slice(); maxf(drift, ((V::of(p[j]) - V::of(p[u as usize])).length() - least).abs()) })
		}).collect()
	}
	/// geometry.gd head_depth of n points from a to b; head: the bone's place, its turn, the ellipsoid's centre in it and its radii.
	#[func]
	#[allow(clippy::too_many_arguments)]
	fn head_depths(&self, a: Vector3, b: Vector3, n: i64, place: Vector3, turn: Basis, centre: Vector3, radii: Vector3) -> PackedFloat64Array {
		let (r, turn, n) = (V::of(radii), B::of(turn), n.clamp(2, 64) as usize); let c = V::of(place) + turn.on(V::of(centre)); let w = r.wide(); let least = minf(w[0], minf(w[1], w[2]));
		(0..n).map(|i| { let q = turn.back(seg(V::of(a), V::of(b), i, n) - c); (1.0 - V(q.0 / r.0, q.1 / r.1, q.2 / r.2).length()) * least }).collect()
	}
	/// body.gd _decode: millimetres as signed bytes, in metres.
	#[func]
	fn metres(&self, raw: PackedByteArray) -> PackedFloat32Array { raw.as_slice().iter().map(|&v| ((v as i8) as f64 / 1000.0) as f32).collect() }
	/// floor.gd _on_skin: the cells within half a step of the skin, moved onto it.
	#[func]
	fn on_skin(&self, data: PackedFloat32Array, dims: Vector3i, lo: PackedFloat64Array, step: f64, spacing: f64) -> PackedVector3Array {
		let d = data.as_slice(); let lo = lo.as_slice(); let (nx, ny, nz) = (dims.x.max(0) as usize, dims.y.max(0) as usize, dims.z.max(0) as usize); let mut out = PackedVector3Array::new(); if d.len() != nx * ny * nz || lo.len() != 3 { return out; }
		let mm = |i: usize| (d[i] as f64 * 1000.0).round(); let mut seen = Cubes::default(); let half = step / 2.0;
		for i in 1..nx.max(1) - 1 { for j in 1..ny.max(1) - 1 { for k in 1..nz.max(1) - 1 {
			let a = (i * ny + j) * nz + k; let v = mm(a) / 1000.0; if v.abs() > half { continue; }
			let g = [(mm(a + ny * nz) - mm(a - ny * nz)) / 1000.0, (mm(a + nz) - mm(a - nz)) / 1000.0, (mm(a + 1) - mm(a - 1)) / 1000.0]; let l = num::ln(g); if l < 1e-9 { continue; }
			let t = v / l; let q = [lo[0] + i as f64 * step - g[0] * t, lo[1] + j as f64 * step - g[1] * t, lo[2] + k as f64 * step - g[2] * t]; if seen.fresh(q, spacing) { out.push(Vector3::new(q[0] as f32, q[1] as f32, q[2] as f32)); }
		} } }
		out
	}
	/// foot_checks.gd _foot_skin of one grid: the cells within half a step of the skin.
	#[func]
	fn by_skin(&self, data: PackedFloat32Array, dims: Vector3i, lo: PackedFloat64Array, step: f64, spacing: f64) -> PackedVector3Array {
		let d = data.as_slice(); let lo = lo.as_slice(); let (nx, ny, nz) = (dims.x.max(0) as usize, dims.y.max(0) as usize, dims.z.max(0) as usize); let mut out = PackedVector3Array::new(); if d.len() != nx * ny * nz || lo.len() != 3 { return out; }
		let mut seen = Cubes::default();
		for (n, &v) in d.iter().enumerate() {
			if ((v as f64 * 1000.0).round() / 1000.0).abs() > step / 2.0 { continue; }
			let q = [lo[0] + (n / (ny * nz)) as f64 * step, lo[1] + (n / nz % ny) as f64 * step, lo[2] + (n % nz) as f64 * step]; if seen.fresh(q, spacing) { out.push(Vector3::new(q[0] as f32, q[1] as f32, q[2] as f32)); }
		}
		out
	}
	/// checks.gd world_checks: capsules against boxes, those that may be more than `least` in one: capsule, box, the most it can be in, its distance on nine points.
	/// ends: two joints a capsule.
	#[func]
	fn capsules_in(&self, p: PackedVector3Array, ends: PackedInt32Array, radii: PackedFloat64Array, boxes: PackedVector3Array, least: f64) -> PackedFloat64Array {
		let p = p.as_slice(); let boxes = boxes_of(boxes.as_slice()); let mut out = vec![];
		for (c, (j, &r)) in ends.as_slice().chunks_exact(2).zip(radii.as_slice()).enumerate() {
			let (Some(&a), Some(&b)) = (p.get(j[0] as usize), p.get(j[1] as usize)) else { continue }; let (a, b) = (V::of(a), V::of(b)); let mid = (a + b).mul(0.5); let reach = r + (b - a).length() / 2.0;
			for (n, o) in boxes.iter().enumerate() {
				let bound = reach - ((mid - o.c).length() - o.reach); if bound <= least { continue; }
				let near = (0..9).fold(f64::INFINITY, |near, i| minf(near, o.sd(seg(a, b, i, 9)))); out.extend([c as f64, n as f64, bound, near]);
			}
		}
		PackedFloat64Array::from(out)
	}
	/// foot_checks.gd foot_depths of one box (ground.gd pack): through the top, through the sides, and which points.
	#[func]
	fn depths_in(&self, points: PackedVector3Array, bx: PackedVector3Array) -> PackedFloat64Array { let b = boxes_of(bx.as_slice()); PackedFloat64Array::from(b.first().map_or([f64::NEG_INFINITY, f64::NEG_INFINITY, -1.0, -1.0], |b| b.depths(points.as_slice().iter().map(|&q| V::of(q))))) }
	/// ground.gd ground_y of each point.
	#[func]
	fn grounds(&self, points: PackedVector3Array, boxes: PackedVector3Array) -> PackedFloat64Array { let b = boxes_of(boxes.as_slice()); points.as_slice().iter().map(|&q| ground_y(&b, V::of(q), SINK)).collect() }

	/// The dearest-first search of fix/self.gd _plan: costs of every turn a frame (empty: only `zero` is free), at most `reach` steps a frame; the eased path in degrees.
	#[func]
	fn elbow_path(&self, costs: VarArray, turns: i64, zero: i64, reach: i64) -> PackedFloat64Array {
		let (n, turns) = (costs.len(), turns.max(1) as usize); let deg = |j: usize| -90.0 + j as f64 * 10.0; let mut acc = vec![0.0; turns]; let mut back: Vec<Vec<usize>> = Vec::with_capacity(n);
		if n == 0 { return PackedFloat64Array::new(); }
		for c in costs.iter_shared() {
			let c = c.try_to::<PackedFloat64Array>().unwrap_or_default(); let c = c.as_slice(); let mut from = vec![0; turns]; let mut next = vec![0.0; turns];
			for j in 0..turns {
				let (mut best, mut arg) = (f64::INFINITY, zero.max(0) as usize);
				for p in (j as i64 - reach).max(0) as usize..=(turns - 1).min(j + reach.max(0) as usize) { let d = j as f64 - p as f64; let v = acc[p] + CHANGE * d * d; if v < best { best = v; arg = p; } }
				from[j] = arg; next[j] = best + if c.is_empty() { if j as i64 == zero { 0.0 } else { f64::INFINITY } } else { c.get(j).copied().unwrap_or(f64::INFINITY) };
			}
			back.push(from); acc = next;
		}
		let mut at = 0; for j in 0..turns { if acc[j] < acc[at] { at = j; } }
		let mut path = vec![0.0; n]; for i in (0..n).rev() { path[i] = deg(at); at = back[i][at].min(turns - 1); }
		(0..n).map(|i| (path[i.max(1) - 1] + 2.0 * path[i] + path[(i + 1).min(n - 1)]) / 4.0).collect()
	}
}
