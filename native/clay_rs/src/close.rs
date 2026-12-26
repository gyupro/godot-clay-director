//! finger_close.gd: the fingers close on the shapes a hand holds, with shapes.gd's depth of a chain of capsules in them.
//! License: AGPL-3.0-or-later (godot_clay); after CozyClay 3.3.10 src/motion3/compiler/finger-close.js and shapes.js (AGPL-3.0-or-later).
use crate::limb::*;
use crate::num::{clampf, maxf, minf, B, V};

const TOUCH: f64 = 0.002;
const THUMB_FLEX: f64 = 70.0;

/// shapes.gd's shape_of with the pose of its body. kind: 0 box, 1 sphere, 2 cylinder.
pub struct Shape { pub kind: u8, pub r: f64, pub h: f64, pub half: V, pub pos: V, pub turn: B }
impl Shape {
	fn local(&self, p: V) -> V { self.turn.back(p - self.pos) - V(0.0, self.half.1, 0.0) }
	fn at(&self, q: V) -> f64 {
		if self.kind == 1 { return q.length() - self.r; }
		if self.kind == 2 {
			let [x, y, z] = q.wide(); let radial = (x * x + z * z).sqrt() - self.r; let axial = y.abs() - self.h / 2.0; let (u, v) = (maxf(radial, 0.0) as f32, maxf(axial, 0.0) as f32);
			return (u * u + v * v).sqrt() as f64 + minf(maxf(radial, axial), 0.0);
		}
		let d = V(q.0.abs(), q.1.abs(), q.2.abs()) - self.half; let up = |x: f32| if x > 0.0 { x } else { 0.0 }; let w = d.wide();
		V(up(d.0), up(d.1), up(d.2)).length() + minf(maxf(w[0], maxf(w[1], w[2])), 0.0)
	}
	fn chain_depth(&self, points: &[V], radius: f64) -> f64 {
		let mut near = f64::INFINITY; let mut a = self.local(points[0]);
		for p in &points[1..] { let b = self.local(*p); let d = b - a; for k in 0..9 { near = minf(near, self.at(a + d.mul(k as f64 / 8.0))); } a = b; }
		radius - near
	}
}
fn depth(points: &[V], on: &[Shape], r: f64) -> f64 { let mut d = f64::NEG_INFINITY; for e in on { d = maxf(d, e.chain_depth(points, r)); } d }
fn turned(points: &[V], pivot: V, axis: V, deg: f64) -> Vec<V> { let r = axis_rot(axis, deg); points.iter().map(|&p| pivot + r.on(p - pivot)).collect() }
/// Eight halvings between a turn that is on one side of touching and one on the other.
fn halved(limit: f64, up: impl Fn(f64) -> bool) -> f64 { let (mut lo, mut hi) = (0.0, limit); for _ in 0..8 { let mid = (lo + hi) / 2.0; if up(mid) { hi = mid; } else { lo = mid; } } hi }
fn touch_turn(points: &[V], pivot: V, axis: V, limit: f64, on: &[Shape], r: f64) -> f64 {
	if limit <= 0.0 || depth(points, on, r) >= -TOUCH { return 0.0; }
	if depth(&turned(points, pivot, axis, limit), on, r) < -TOUCH { return -1.0; }
	halved(limit, |mid| depth(&turned(points, pivot, axis, mid), on, r) >= -TOUCH)
}
fn clear_turn(points: &[V], pivot: V, axis: V, limit: f64, on: &[Shape], r: f64) -> f64 {
	let here = depth(points, on, r); if here < -TOUCH { return 0.0; }
	let open = depth(&turned(points, pivot, axis, -limit), on, r); if open >= -TOUCH { return if open < here { limit } else { 0.0 }; }
	halved(limit, |mid| depth(&turned(points, pivot, axis, -mid), on, r) < -TOUCH)
}
fn seg_gap(p1: V, q1: V, p2: V, q2: V) -> f64 {
	let (d1, d2, r) = (q1 - p1, q2 - p2, p1 - p2); let (a, e, f, c, b) = (d1.dot(d1), d2.dot(d2), d2.dot(r), d1.dot(r), d1.dot(d2)); let den = a * e - b * b;
	let mut t = if den > 1e-12 { clampf((b * f - c * e) / den, 0.0, 1.0) } else { 0.0 }; let mut u = if e > 1e-12 { (b * t + f) / e } else { 0.0 };
	if u < 0.0 { u = 0.0; t = clampf(-c / a, 0.0, 1.0); } else if u > 1.0 { u = 1.0; t = clampf((b - c) / a, 0.0, 1.0); }
	((p1 + d1.mul(t)) - (p2 + d2.mul(u))).length()
}

/// What stays the same while one hand closes: `all` is what it holds and the bodies near that, the first `held` of them what it holds.
pub struct Closing<'a> { pub rig: &'a Rig, pub k: usize, pub all: &'a [Shape], pub held: usize, pub weight: f64, pub curl: &'a Weights, pub fist: [[f64; 3]; 5], pub hand: f64 }
impl Closing<'_> {
	fn sg(&self) -> f64 { self.rig.side[self.k].s }
	fn radius(&self) -> f64 { 0.009 * self.hand }
	fn pts(&self, q: &Pose, joints: &[usize]) -> Vec<V> { joints.iter().map(|&j| q.p[j]).collect() }
	fn flexion(&self, q: &Pose, f: usize) -> [f64; 3] {
		let ax = q.palm_axes(self.rig, self.k); let axis = ax[1].mul(self.sg()); let j = &self.rig.side[self.k].finger[f]; let mut dirs = [ax[0], norm(q.p[j[1]] - q.p[j[0]]), norm(q.p[j[2]] - q.p[j[1]]), norm(q.p[j[3]] - q.p[j[2]])];
		for d in &mut dirs { *d = norm(*d - axis.mul(d.dot(axis))); }
		[0, 1, 2].map(|i| deg(atan2(dirs[i].cross(dirs[i + 1]).dot(axis), dirs[i].dot(dirs[i + 1]))))
	}
	fn clear_of_neighbours(&self, q: &Pose, f: usize) -> bool {
		let all = &self.rig.side[self.k].finger; let gap = 0.014 * self.hand; let own = &all[f];
		(0..4).filter(|&g| g != f && !all[g].contains(&NONE)).all(|g| (0..3).all(|a| (0..3).all(|b| !(seg_gap(q.p[own[a]], q.p[own[a + 1]], q.p[all[g][b]], q.p[all[g][b + 1]]) < gap))))
	}
	/// Turns joint i of a chain until it touches; true when it did.
	fn joint(&self, q: &mut Pose, joints: &[usize; 4], i: usize, axis: V, limit: f64, air: bool) -> bool {
		let j = joints[i]; let turn = touch_turn(&self.pts(q, &joints[i..]), q.p[j], axis, limit, self.all, self.radius()); let d = if turn >= 0.0 { turn } else if air { limit } else { 0.0 };
		if d > 0.0 { q.rotate_own(self.rig, j, &axis_rot(axis, d * self.weight)); }
		turn >= 0.0
	}
	fn finger(&self, q: &mut Pose, f: usize) -> bool {
		let joints = self.rig.side[self.k].finger[f]; let sg = self.sg(); let pts = self.pts(q, &joints); let l0 = q.palm_axes(self.rig, self.k)[1].mul(sg); let mut straight = pts.clone(); let curl = |i| self.rig.curl(self.curl, f, i); let mut tip = false;
		for i in 0..3 { let r = axis_rot(l0, -curl(i)); for n in i + 1..4 { straight[n] = straight[i] + r.on(straight[n] - straight[i]); } }
		// a finger the preset curled into the body straightens, joint by joint, when the straight finger is shallower
		let held = &self.all[..self.held]; let here = depth(&pts, held, self.radius()); let opens = here >= -TOUCH && depth(&straight, held, self.radius()) < here;
		for i in 0..3 {
			let axis = q.palm_axes(self.rig, self.k)[1].mul(sg); let c = curl(i); let open = if opens { c } else { 0.0 };
			if open > 0.0 { q.rotate_own(self.rig, joints[i], &axis_rot(axis, -open * self.weight)); }
			tip = self.joint(q, &joints, i, axis, maxf(0.0, self.fist[f][i] - c + open), false);
		}
		tip
	}
	/// close_on_shape: which fingers reached what the hand holds.
	pub fn run(&self, q: &mut Pose) -> [bool; 5] {
		let (rig, k, sg) = (self.rig, self.k, self.sg()); let all = &rig.side[k].finger; let mut touched = [false; 5];
		for f in 0..4 {
			let joints = all[f]; if joints.contains(&NONE) { continue; }
			let (p0, r0) = (q.p.clone(), q.r.clone()); let j0 = joints[0]; let mut tip = self.finger(q, f);
			if !tip && f != 1 {
				// a curl that passes beside what it holds turns toward it at the knuckle and closes again
				let (p1, r1) = (q.p.clone(), q.r.clone()); let ax = q.palm_axes(rig, k); let toward = (self.all[0].pos - p0[j0]).dot(ax[1]); let toward = (if toward > 0.0 { 1.0 } else if toward < 0.0 { -1.0 } else { 0.0 }) * sg; let mut d = 5;
				while d <= 15 && !tip {
					q.p.clone_from(&p0); q.r.clone_from(&r0); q.rotate_own(rig, j0, &axis_rot(ax[2], toward * sg * d as f64 * self.weight)); tip = self.finger(q, f) && self.clear_of_neighbours(q, f); d += 5;
				}
				if !tip { q.p = p1; q.r = r1; }
			}
			// one that still cannot reach it curls with the finger next in toward the middle
			if !tip && f >= 2 {
				let axis = q.palm_axes(rig, k)[1].mul(sg);
				for i in 0..3 { if all[f - 1].contains(&NONE) { break; } let more = self.flexion(q, f - 1)[i] - self.flexion(q, f)[i]; if more > 1.0 { tip = self.joint(q, &joints, i, axis, more, true); } }
			}
			touched[f] = tip;
		}
		let thumb = all[4]; if thumb.contains(&NONE) { return touched; }
		let n = q.palm_axes(rig, k)[2];
		for i in [1, 2] {
			let j = thumb[i]; let axis = norm(norm(q.p[thumb[i + 1]] - q.p[j]).cross(n)).mul(sg); let out = clear_turn(&self.pts(q, &thumb[i..]), q.p[j], axis, THUMB_FLEX, self.all, self.radius());
			if out > 0.0 { q.rotate_own(rig, j, &axis_rot(axis, -out * self.weight)); }
			touched[4] = self.joint(q, &thumb, i, axis, THUMB_FLEX, false);
		}
		touched
	}
}
