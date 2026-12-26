//! math.gd, quat.gd, limbs.gd and the turning of skeleton.gd on a pose held as two plain lists. The order and width of every step is the scripts'.
//! License: AGPL-3.0-or-later (godot_clay); after CozyClay 3.3.10 native/pose-rs and src/motion3/compiler (AGPL-3.0-or-later).
use crate::num::{add, clampf, cs, dot, ln, maxf, scale, sn, sub, B, D3, V};
use std::collections::HashMap;
use std::f64::consts::PI;

// Godot's own, not Rust's: on Windows the engine brings another C library, whose sine, cosine, atan2 and exp are off by one bit in one call of fifty
pub fn sin(x: f64) -> f64 { if x == 0.0 { x } else { godot::global::sin(x) } }
pub fn cos(x: f64) -> f64 { if x == 0.0 { 1.0 } else { godot::global::cos(x) } }
pub fn atan2(y: f64, x: f64) -> f64 { godot::global::atan2(y, x) }
pub fn exp(x: f64) -> f64 { godot::global::exp(x) }
pub fn acos(x: f64) -> f64 { godot::global::acos(x) }
pub fn rad(d: f64) -> f64 { d * (PI / 180.0) }
pub fn deg(r: f64) -> f64 { r * (180.0 / PI) }

pub const ZERO: V = V(0.0, 0.0, 0.0);
pub const UP: V = V(0.0, 1.0, 0.0);
pub const RIGHT: V = V(1.0, 0.0, 0.0);
pub const KNEE_REST: V = V(0.0, 0.0, 1.0);
pub const ELBOW_REST: V = V(0.0, 0.0, -1.0);
const EPS: f64 = 1e-7;

// math.gd
pub fn norm(a: V) -> V { let l = a.length(); if l > EPS { a.div(l) } else { ZERO } }
pub fn rx(d: f64) -> B { let (c, s) = (cos(rad(d)), sin(rad(d))); B::cols(RIGHT, V::new(0.0, c, s), V::new(0.0, -s, c)) }
pub fn ry(d: f64) -> B { let (c, s) = (cos(rad(d)), sin(rad(d))); B::cols(V::new(c, 0.0, -s), UP, V::new(s, 0.0, c)) }
pub fn rz(d: f64) -> B { let (c, s) = (cos(rad(d)), sin(rad(d))); B::cols(V::new(c, s, 0.0), V::new(-s, c, 0.0), KNEE_REST) }
pub fn turn(yaw: f64, pitch: f64, roll: f64) -> B { ry(yaw).times(&rx(pitch).times(&rz(roll))) }
pub fn axis_rot(ax: V, d: f64) -> B {
	let [x, y, z] = norm(ax).wide(); let (c, s) = (cos(rad(d)), sin(rad(d))); let k = 1.0 - c;
	B::cols(V::new(c + x * x * k, y * x * k + z * s, z * x * k - y * s), V::new(x * y * k - z * s, c + y * y * k, z * y * k + x * s), V::new(x * z * k + y * s, y * z * k - x * s, c + z * z * k))
}
pub fn across(v: V, u: V) -> V { let b = v - u.mul(v.dot(u)); let l = b.length(); if l > 2e-6 * v.length() && l > EPS { b.div(l) } else { ZERO } }
pub fn frame(d: V, p: V) -> B {
	let a = norm(d); let mut b = across(p, a);
	if b == ZERO { b = across(UP, a); }
	if b == ZERO { b = across(RIGHT, a); }
	B::cols(a, b, a.cross(b))
}
pub fn align(d0: V, p0: V, d1: V, p1: V) -> B { frame(d1, p1).times(&frame(d0, p0).transposed()) }
pub fn angle(a: V, b: V) -> f64 { let (p, q) = (norm(a), norm(b)); if p == ZERO || q == ZERO { 90.0 } else { deg(atan2(p.cross(q).length(), p.dot(q))) } }

/// Godot's Quaternion, 32 bits a part.
#[derive(Clone, Copy, Debug)]
pub struct Q(pub f32, pub f32, pub f32, pub f32);
impl Q {
	pub fn new(x: f64, y: f64, z: f64, w: f64) -> Q { Q(x as f32, y as f32, z as f32, w as f32) }
	pub fn axis(self) -> V { V(self.0, self.1, self.2) }
	pub fn neg(self) -> Q { Q(-self.0, -self.1, -self.2, -self.3) }
	pub fn conj(self) -> Q { Q(-self.0, -self.1, -self.2, self.3) }
	pub fn times(self, q: Q) -> Q {
		let Q(x, y, z, w) = self;
		Q(w * q.0 + x * q.3 + y * q.2 - z * q.1, w * q.1 + y * q.3 + z * q.0 - x * q.2, w * q.2 + z * q.3 + x * q.1 - y * q.0, w * q.3 - x * q.0 - y * q.1 - z * q.2)
	}
	fn unit(self) -> Q { let l = (self.0 * self.0 + self.1 * self.1 + self.2 * self.2 + self.3 * self.3).sqrt() as f64; if l > 1e-12 { Q::new(self.0 as f64 / l, self.1 as f64 / l, self.2 as f64 / l, self.3 as f64 / l) } else { Q(0.0, 0.0, 0.0, 1.0) } }
	pub fn log(self) -> V {
		let (mut v, mut w) = (self.axis(), self.3 as f64); if w < 0.0 { v = -v; w = -w; }
		let s = v.length(); if s < 1e-9 { v.mul(2.0) } else { v.mul(2.0 * atan2(s, w) / s) }
	}
	pub fn exp(v: V) -> Q {
		let a = v.length(); let [x, y, z] = v.wide(); if a < 1e-9 { return Q::new(x / 2.0, y / 2.0, z / 2.0, 1.0).unit(); }
		let s = sin(a / 2.0) / a; Q::new(x * s, y * s, z * s, cos(a / 2.0))
	}
	pub fn slerp(self, b: Q, t: f64) -> Q { self.times(Q::exp(self.conj().times(b).log().mul(t))) }
	/// quat_from_mat
	pub fn of(r: &B) -> Q {
		let ([m00, m01, m02], [m10, m11, m12], [m20, m21, m22]) = (r.0[0].wide(), r.0[1].wide(), r.0[2].wide()); let tr = m00 + m11 + m22; let (x, y, z, w, s);
		if tr > 0.0 { s = 0.5 / (tr + 1.0).sqrt(); w = 0.25 / s; x = (m21 - m12) * s; y = (m02 - m20) * s; z = (m10 - m01) * s; }
		else if m00 > m11 && m00 > m22 { s = 2.0 * (1.0 + m00 - m11 - m22).sqrt(); w = (m21 - m12) / s; x = 0.25 * s; y = (m01 + m10) / s; z = (m02 + m20) / s; }
		else if m11 > m22 { s = 2.0 * (1.0 + m11 - m00 - m22).sqrt(); w = (m02 - m20) / s; x = (m01 + m10) / s; y = 0.25 * s; z = (m12 + m21) / s; }
		else { s = 2.0 * (1.0 + m22 - m00 - m11).sqrt(); w = (m10 - m01) / s; x = (m02 + m20) / s; y = (m12 + m21) / s; z = 0.25 * s; }
		let l = (x * x + y * y + z * z + w * w).sqrt(); Q::new(x / l, y / l, z / l, w / l)
	}
	/// mat_from_quat
	pub fn mat(self) -> B {
		let (x, y, z, w) = (self.0 as f64, self.1 as f64, self.2 as f64, self.3 as f64);
		B::cols(V::new(1.0 - 2.0 * (y * y + z * z), 2.0 * (x * y + z * w), 2.0 * (x * z - y * w)), V::new(2.0 * (x * y - z * w), 1.0 - 2.0 * (x * x + z * z), 2.0 * (y * z + x * w)), V::new(2.0 * (x * z + y * w), 2.0 * (y * z - x * w), 1.0 - 2.0 * (x * x + y * y)))
	}
}

// v64.gd's turns and matrices (row by row)
pub type M9 = [f64; 9];
fn rad64(d: f64) -> f64 { d * PI / 180.0 }
pub fn rx64(d: f64, v: D3) -> D3 { let (c, s) = (cs(rad64(d)), sn(rad64(d))); [v[0], c * v[1] - s * v[2], s * v[1] + c * v[2]] }
pub fn ry64(d: f64, v: D3) -> D3 { let (c, s) = (cs(rad64(d)), sn(rad64(d))); [c * v[0] + s * v[2], v[1], c * v[2] - s * v[0]] }
pub fn rz64(d: f64, v: D3) -> D3 { let (c, s) = (cs(rad64(d)), sn(rad64(d))); [c * v[0] - s * v[1], s * v[0] + c * v[1], v[2]] }
pub fn to(a: D3) -> V { V::new(a[0], a[1], a[2]) }
pub fn norm64(a: D3) -> D3 { let l = ln(a); if l > 1e-9 { [a[0] / l, a[1] / l, a[2] / l] } else { [0.0; 3] } }
pub fn rows(r: &B) -> M9 { let (a, b, c) = (r.0[0].wide(), r.0[1].wide(), r.0[2].wide()); [a[0], a[1], a[2], b[0], b[1], b[2], c[0], c[1], c[2]] }
pub fn mul(a: &M9, b: &M9) -> M9 { let mut o = [0.0; 9]; for i in 0..3 { for j in 0..3 { o[i * 3 + j] = a[i * 3] * b[j] + a[i * 3 + 1] * b[3 + j] + a[i * 3 + 2] * b[6 + j]; } } o }

// limbs.gd
pub const ELBOW: (f64, f64) = (145.0, 150.0);      // free to fold, eased onto the stop
pub const KNEE: (f64, f64) = (150.0, 160.0);
pub fn flexion_at(a: f64, b: f64, d: f64) -> f64 { deg(acos(clampf((d * d - a * a - b * b) / (2.0 * a * b), -1.0, 1.0))) }
pub fn reach_at(a: f64, b: f64, d: f64) -> f64 { (a * a + b * b + 2.0 * a * b * cos(rad(d))).sqrt() }
pub fn arm_reach(a: f64, b: f64, d: f64, (fold, stop): (f64, f64)) -> f64 {
	let k = reach_at(a, b, fold); if d >= k { return d; }
	let w = k - reach_at(a, b, stop); if d > k - 2.0 * w { d + ((k - d) * (k - d)) / (4.0 * w) } else { k - w }
}
pub fn fold_point64(root: D3, t: D3, a: f64, b: f64, back: V, lim: (f64, f64)) -> D3 {
	let d = ln(sub(t, root)); if d >= reach_at(a, b, lim.0) { return t; }
	let r = arm_reach(a, b, d, lim); let m = scale(back.wide(), reach_at(a, b, lim.1)); let c = add(root, m); let e = sub(t, c);
	let u = if ln(e) > 1e-9 { norm64(e) } else { (-back).wide() }; let em = dot(u, m);
	add(c, scale(u, -em + maxf(0.0, em * em - dot(m, m) + r * r).sqrt()))
}

pub const NONE: usize = usize::MAX;
/// The joints of one side; NONE where a rig may lack one.
pub struct Side { pub s: f64, pub arm: [usize; 3], pub leg: [usize; 3], pub toe: usize, pub toe_end: usize, pub middle1: usize, pub index1: usize, pub pinky1: usize, pub finger: [[usize; 4]; 5], pub arm_len: [f64; 2], pub leg_len: [f64; 2] }
/// One finger preset: curl per phalanx (index, middle, ring, little finger, thumb), the fan and the thumb's wrap where it has them.
#[derive(Default)]
pub struct Preset { pub curl: Option<[[f64; 3]; 5]>, pub fan: Option<[f64; 4]>, pub wrap: Option<[f64; 4]> }
/// What never changes of a skeleton.gd, and limbs.gd's tables of finger presets.
pub struct Rig {
	pub sub: Vec<Vec<usize>>, pub rest_p: Vec<V>, pub rest_r: Vec<B>, pub rest64: Vec<D3>, pub side: [Side; 2],
	pub hips: usize, pub neck: [usize; 2], pub spine: [usize; 2], pub chest: usize, pub presets: HashMap<String, Preset>, pub relaxed: [[f64; 3]; 5],
}
/// Preset weights as a script hands them over, in their order.
pub type Weights = Vec<(String, f64)>;
pub fn shares(w: &Weights) -> Weights {
	let mut sum = 0.0; for (p, v) in w { if p != "relaxed" { sum += v; } }
	if sum <= 1.0 { w.clone() } else { w.iter().map(|(p, v)| (p.clone(), if p == "relaxed" { *v } else { v / sum })).collect() }
}

/// skeleton.gd's State.
pub struct Pose { pub p: Vec<V>, pub r: Vec<B> }
impl Pose {
	pub fn rotate(&mut self, rig: &Rig, b: usize, pivot: V, r: &B) { for &j in &rig.sub[b] { self.p[j] = pivot + r.on(self.p[j] - pivot); self.r[j] = r.times(&self.r[j]); } }
	pub fn rotate_own(&mut self, rig: &Rig, b: usize, r: &B) { self.rotate(rig, b, self.p[b], r); }
	pub fn carried(&self, rig: &Rig, b: usize, rest_dir: V) -> V { self.r[b].on(rig.rest_r[b].transposed().on(rest_dir)) }
	pub fn back_of(&self, rig: &Rig) -> V { self.carried(rig, rig.chest, ELBOW_REST) }
	pub fn flexion_to(&self, limb: [usize; 3], target: V) -> f64 { let (r, e, w) = (self.p[limb[0]], self.p[limb[1]], self.p[limb[2]]); flexion_at((e - r).length(), (w - e).length(), (target - r).length()) }
	pub fn limit_fold(&mut self, rig: &Rig, k: usize) {
		let [a, fa, h] = rig.side[k].arm; let (up, down) = (self.p[fa] - self.p[a], self.p[h] - self.p[fa]); let d = angle(up, down); let n = up.cross(down);
		if d > ELBOW.0 && n.length() > 1e-9 { let (a, b) = (up.length(), down.length()); self.rotate_own(rig, fa, &axis_rot(n, flexion_at(a, b, arm_reach(a, b, reach_at(a, b, d), ELBOW)) - d)); }
	}
	/// stop: the fold limits and the way a folded limb leaves its root, or None.
	#[allow(clippy::too_many_arguments)]
	pub fn two_bone(&mut self, rig: &Rig, [root, mid, end]: [usize; 3], [a, b]: [f64; 2], target: V, pole: V, rest_bend: V, stop: Option<((f64, f64), V)>, rt64: Option<D3>, t64: Option<D3>) -> f64 {
		let rt = rt64.unwrap_or(self.p[root].wide()); let goal = t64.unwrap_or(target.wide()); let w = match stop { Some((lim, back)) => fold_point64(rt, goal, a, b, back, lim), None => goal };
		let inside = ln(sub(w, goal)); let v = sub(w, rt); let d = ln(v); let u = scale(v, 1.0 / maxf(d, 1e-9)); let dc = clampf(d, (a - b).abs() + 1e-4, (a + b) * 0.9995);
		let l = (a * a - b * b + dc * dc) / (2.0 * dc); let h = maxf(a * a - l * l, 0.0).sqrt(); let pv = across(pole, to(u)); let knee = add(scale(u, l), scale(pv.wide(), h));
		let r = align(self.p[mid] - self.p[root], self.carried(rig, root, rest_bend), to(knee), pv); self.rotate_own(rig, root, &r);
		let from = if pv != ZERO { knee } else { sub(self.p[mid].wide(), rt) };
		let r = align(self.p[end] - self.p[mid], self.carried(rig, mid, rest_bend), to(sub(scale(u, dc), from)), pv); self.rotate_own(rig, mid, &r);
		if inside != 0.0 { inside } else { d - dc }
	}
	pub fn arm_to(&mut self, rig: &Rig, k: usize, target: V, pole: V, stops: bool) -> f64 { let back = self.back_of(rig); self.two_bone(rig, rig.side[k].arm, rig.side[k].arm_len, target, pole, ELBOW_REST, if stops { Some((ELBOW, back)) } else { None }, None, None) }
	pub fn orient_foot(&mut self, rig: &Rig, k: usize, yaw: f64, pitch: f64, tilt: Option<&(f64, B)>, steep: bool) {
		let d = &rig.side[k]; let (foot, toe) = (d.leg[2], d.toe); let rest = rig.rest_p[toe] - rig.rest_p[foot]; let pitched = rx(pitch); let tipped = pitched.on(rest); let steep = steep && (tipped.2 as f64) < 0.02 * rest.length();
		let (want, up) = match tilt {
			Some((y, r)) => { let own = ry(yaw - y); (r.on(own.on(tipped)), r.on(if steep { own.on(pitched.on(UP)) } else { UP })) }
			None => { let own = ry(yaw); (own.on(tipped), if steep { own.on(pitched.on(UP)) } else { UP }) }
		};
		let r = align(self.p[toe] - self.p[foot], self.carried(rig, foot, UP), want, up); self.rotate_own(rig, foot, &r);
		if tilt.is_none() && pitch > 0.0 && d.toe_end != NONE {
			let seg = self.p[d.toe_end] - self.p[toe]; let flat = V(seg.0, 0.0, seg.2);
			if flat.length() > 1e-6 { self.rotate_own(rig, toe, &align(seg, UP, flat, UP)); }
		}
	}
	/// Columns: along the hand, toward the first finger, out of the palm.
	pub fn palm_axes(&self, rig: &Rig, k: usize) -> [V; 3] {
		let s = &rig.side[k]; let d = norm(self.p[s.middle1] - self.p[s.arm[2]]); let l = self.p[s.index1] - self.p[s.pinky1]; let l = norm(l - d.mul(l.dot(d))); [d, l, d.cross(l)]
	}
	pub fn swivel_elbow(&mut self, rig: &Rig, k: usize, d: f64) { let [a, _, h] = rig.side[k].arm; let r = axis_rot(self.p[h] - self.p[a], d); self.rotate_own(rig, a, &r); self.rotate_own(rig, h, &r.transposed()); }
	pub fn wrist(&mut self, rig: &Rig, k: usize, twist: f64, flex: f64) {
		if twist == 0.0 && flex == 0.0 { return; }
		let [_, fa, h] = rig.side[k].arm; let ax_t = norm(self.p[h] - self.p[fa]); let l = self.palm_axes(rig, k)[1]; let ax_f = norm(l - ax_t.mul(l.dot(ax_t)));
		self.rotate_own(rig, h, &axis_rot(ax_f, clampf(flex, -70.0, 70.0))); self.rotate_own(rig, h, &axis_rot(ax_t, clampf(twist, -85.0, 85.0)));
	}
	pub fn fingers(&mut self, rig: &Rig, k: usize, given: &Weights) {
		let w = shares(given); let again = shares(&w); let d = &rig.side[k]; let sg = d.s;
		let blend = |of: &dyn Fn(&Preset) -> Option<f64>| { let mut out = 0.0; for (p, v) in &w { if let Some(x) = rig.presets.get(p).and_then(of) { out += v * x; } } out };
		for f in 0..4 {
			let fan = blend(&|p| p.fan.map(|t| t[f])); let j = d.finger[f][0];
			if fan != 0.0 && j != NONE { let n = self.palm_axes(rig, k)[2]; self.rotate_own(rig, j, &axis_rot(n, fan)); }
		}
		for f in 0..5 { for i in 0..3 {
			let j = d.finger[f][i]; if j == NONE { continue; }
			let ax = self.palm_axes(rig, k); let r = axis_rot(if f == 4 && i == 0 { ax[0] } else { ax[1] }, sg * rig.curl(&again, f, i)); self.rotate_own(rig, j, &r);
		} }
		let wrap = [0, 1, 2, 3].map(|i| blend(&|p| p.wrap.map(|t| t[i])));
		if !wrap.iter().any(|&x| x != 0.0) || d.finger[4][0] == NONE { return; }
		let ax = self.palm_axes(rig, k); let thumb = d.finger[4]; self.rotate_own(rig, thumb[0], &axis_rot(ax[0], sg * wrap[0])); self.rotate_own(rig, thumb[0], &axis_rot(ax[2], wrap[1]));
		for i in [2, 3] { let j = thumb[i - 1]; let bend = norm(norm(self.p[thumb[i]] - self.p[j]).cross(ax[2])); self.rotate_own(rig, j, &axis_rot(bend, sg * wrap[i])); }
	}
}
impl Rig {
	/// finger_curl with the weights already shared out.
	pub fn curl(&self, sh: &Weights, f: usize, i: usize) -> f64 {
		let base = self.relaxed[f][i]; let mut out = base;
		for (p, v) in sh { let to = self.presets.get(p).and_then(|p| p.curl).map_or(base, |c| c[f][i]); out += v * (to - base); }
		out
	}
}
