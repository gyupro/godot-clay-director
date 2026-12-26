//! arm_orient.gd, hold.gd and the search of socket_grip.gd: which way the elbow, the forearm and the wrist share a hand's turn.
//! License: AGPL-3.0-or-later (godot_clay); after CozyClay 3.3.10 src/motion3/compiler (AGPL-3.0-or-later).
use crate::limb::*;
use crate::num::{clampf, cross, dot, ln, maxf, minf, scale, sub, B, D3, V};
use std::f64::consts::{PI, TAU};
use std::sync::OnceLock;

const LIMITS: [[f64; 2]; 3] = [[-85.0, 85.0], [-70.0, 70.0], [-35.0, 20.0]];        // twist, flex, dev
const COMFORT: [[f64; 2]; 3] = [[-50.0, 50.0], [-40.0, 40.0], [-25.0, 15.0]];
const FOREARM_SHARE: f64 = 0.5;
const POLES: usize = 72;
const TEMP: f64 = 0.02;
const OVER: f64 = 400.0;
const PULL: f64 = 0.5;
const SWING: f64 = 100.0 / (180.0 / PI);
fn sq(x: f64) -> f64 { x * x }

fn comfort_price(need: [f64; 3]) -> f64 {
	let mut cost = 0.0;
	for k in 0..3 {
		let v = need[k]; let (c, l) = if v >= 0.0 { (COMFORT[k][1], LIMITS[k][1]) } else { (-COMFORT[k][0], -LIMITS[k][0]) }; let a = v.abs();
		cost += if a <= c { sq(a / c) } else { 1.0 + 8.0 * sq((minf(a, l) - c) / maxf(1e-6, l - c)) + if a > l { 400.0 * sq((a - l) / l) } else { 0.0 } };
	}
	cost
}
fn lift_price(down: f64) -> f64 { let el = deg(acos(clampf(down, -1.0, 1.0))); 2.0 * sq(maxf(0.0, el - 70.0) / 30.0) }

/// The turns from neutral (twist, flex, dev) and the axes of the last two.
pub struct Need { pub t: [f64; 3], ax_f: V, ax_d: V }
pub fn wrist_need(neutral: &B, goal: &B, ax_t: V, l: V) -> Need {
	let mut q = Q::of(&goal.times(&neutral.transposed())); if q.3 < 0.0 { q = q.neg(); }
	let twist = 2.0 * atan2(q.axis().dot(ax_t), q.3 as f64); let spin = Q::exp(ax_t.mul(twist)); let swing = q.times(spin.conj()).log(); let lt = spin.mat().on(l);
	let ax_f = norm(lt - ax_t.mul(lt.dot(ax_t))); let ax_d = ax_t.cross(ax_f); Need { t: [deg(twist), deg(swing.dot(ax_f)), deg(swing.dot(ax_d))], ax_f, ax_d }
}
impl Need {
	pub fn clamped(&self) -> [f64; 3] { [0, 1, 2].map(|k| clampf(self.t[k], LIMITS[k][0], LIMITS[k][1])) }
	pub fn turned(&self, got: [f64; 3], ax_t: V, neutral: &B) -> B { axis_rot(self.ax_f.mul(got[1]) + self.ax_d.mul(got[2]), (got[1] * got[1] + got[2] * got[2]).sqrt()).times(&axis_rot(ax_t, got[0])).times(neutral) }
}

/// The poles softmin asks: angle, its cosine and sine, and the angle again as cost() reads it. The same for every arm.
fn poles() -> &'static [[f64; 4]; POLES] {
	static T: OnceLock<[[f64; 4]; POLES]> = OnceLock::new();
	T.get_or_init(|| std::array::from_fn(|i| { let th = TAU * i as f64 / POLES as f64; let (c, s) = (cos(th), sin(th)); [th, c, s, atan2(s, c)] }))
}

/// arm_orient.gd's Landscape.
pub struct Land { pub miss: f64, s: V, u: V, e1: V, e2: V, along: f64, rad: f64, margin: f64, comfort: bool, ca: f64, sa: f64, h: M9, f: M9, o: D3, ly: f64, lz: f64 }
pub struct Ask { pub margin: f64, pub comfort: bool, pub w: f64, pub toward: Option<V> }
pub const PLAIN: Ask = Ask { margin: 0.0, comfort: false, w: 1.0, toward: None };
pub struct Arm { pub pole: V, pub need: [f64; 3], pub cost: f64, pub miss: f64, pub elbow: V, pub elbow64: D3, pub down: f64 }
impl Land {
	#[allow(clippy::too_many_arguments)]
	pub fn new(rig: &Rig, q: &Pose, k: usize, goal: &M9, w: D3, way: V, rest_bend: V, margin: f64, comfort: bool) -> Land {
		let [ar, fa, h] = rig.side[k].arm; let root = q.p[ar]; let p = root.wide(); let way = way.wide(); let a = (q.p[fa] - root).length(); let b = (q.p[h] - q.p[fa]).length();
		let v = sub(fold_point64(p, w, a, b, q.back_of(rig), ELBOW), p); let d = ln(v); let u = scale(v, 1.0 / maxf(d, 1e-9)); let dc = clampf(d, (a - b).abs() + 1e-4, (a + b) * 0.9995);
		let along = (a * a - b * b + dc * dc) / (2.0 * dc); let rad = maxf(a * a - along * along, 0.0).sqrt(); let miss = maxf(0.0, d - dc);
		let mut e1 = sub(way, scale(u, dot(way, u))); if !(ln(e1) > 1e-6) { e1 = cross(u, if u[1].abs() < 0.9 { [0.0, 1.0, 0.0] } else { [1.0, 0.0, 0.0] }); }
		let e1 = norm64(e1); let e2 = cross(u, e1); let f = [u[0], u[1], u[2], e1[0], e1[1], e1[2], e2[0], e2[1], e2[2]];
		let len = ((dc - along) * (dc - along) + rad * rad).sqrt(); let (ca, sa) = ((dc - along) / len, rad / len);
		let rf = rig.rest_r[fa].transposed(); let rel = rf.times(&rig.rest_r[h]); let f0 = frame(rf.on(rig.rest_p[h] - rig.rest_p[fa]), rf.on(rest_bend));
		let g = mul(goal, &rows(&rel.transposed().times(&f0))); let l = f0.transposed().times(&rel).on(q.r[h].transposed().on(q.palm_axes(rig, k)[1])).wide(); let n = (l[1] * l[1] + l[2] * l[2]).sqrt();
		Land { miss, s: root, u: to(u), e1: to(e1), e2: to(e2), along, rad, margin, comfort, ca, sa, h: mul(&f, &g), f, o: p, ly: if n > 1e-7 { l[1] / n } else { 0.0 }, lz: if n > 1e-7 { l[2] / n } else { 0.0 } }
	}
	/// The wrist's turns for the elbow at the angle of cosine c and sine s.
	fn turns(&self, c: f64, s: f64) -> [f64; 3] {
		let (h, ca, sa) = (&self.h, self.ca, self.sa); let g = if ca < 0.0 { -1.0 } else { 1.0 }; let (ay, az, bx, by, bz, cy, cz) = (-sa * c, -sa * s, g * sa, g * ca * c, g * ca * s, -g * s, g * c);
		let (m00, m01, m02) = (ca * h[0] + ay * h[3] + az * h[6], ca * h[1] + ay * h[4] + az * h[7], ca * h[2] + ay * h[5] + az * h[8]);
		let (m10, m11, m12) = (bx * h[0] + by * h[3] + bz * h[6], bx * h[1] + by * h[4] + bz * h[7], bx * h[2] + by * h[5] + bz * h[8]);
		let (m20, m21, m22) = (cy * h[3] + cz * h[6], cy * h[4] + cz * h[7], cy * h[5] + cz * h[8]); let tr = m00 + m11 + m22;
		let (mut x, mut y, mut z, mut w) = if tr > 0.0 { (m21 - m12, m02 - m20, m10 - m01, tr + 1.0) }
			else if m00 > m11 && m00 > m22 { (1.0 + m00 - m11 - m22, m01 + m10, m02 + m20, m21 - m12) }
			else if m11 > m22 { (m01 + m10, 1.0 + m11 - m00 - m22, m12 + m21, m02 - m20) }
			else { (m02 + m20, m12 + m21, 1.0 + m22 - m00 - m11, m10 - m01) };
		if w < 0.0 { w = -w; x = -x; y = -y; z = -z; }
		let half = atan2(x, w); let (ch, sh) = (cos(half), sin(half)); let sy = y * ch - z * sh; let sz = y * sh + z * ch; let sw = (sy * sy + sz * sz).sqrt();
		let k = if sw < 1e-12 { 0.0 } else { deg(2.0 * atan2(sw, (x * x + w * w).sqrt())) / sw }; let ct = ch * ch - sh * sh; let st = 2.0 * sh * ch; let fy = ct * self.ly - st * self.lz; let fz = st * self.ly + ct * self.lz;
		[deg(2.0 * half), k * (sy * fy + sz * fz), k * (sz * fy - sy * fz)]
	}
	/// The cost at an angle given by its cosine, its sine and atan2 of the two, and the wrist's turns there.
	fn cost_at(&self, c: f64, s: f64, th: f64) -> (f64, [f64; 3]) {
		let t = self.turns(c, s); let z = maxf(0.0, th.abs() / SWING - 1.0);
		let own = if self.comfort { comfort_price(t) + lift_price(self.down(c, s)) } else {
			let (a, b, d, m) = (t[0] / 85.0, t[1] / 70.0, (t[2] + 7.5) / 27.5, self.margin - 1.0); let (oa, ob, od) = (maxf(0.0, a.abs() + m), maxf(0.0, b.abs() + m), maxf(0.0, d.abs() + m));
			a * a + b * b + d * d + OVER * (oa * oa + ob * ob + od * od)
		};
		(own + PULL * (1.0 - c) + OVER * z * z, t)
	}
	fn down(&self, c: f64, s: f64) -> f64 { -(self.f[1] * self.along + (self.f[4] * c + self.f[7] * s) * self.rad) / (self.along * self.along + self.rad * self.rad).sqrt() }
	fn angle_of(&self, x: V) -> f64 { if (x - self.u.mul(x.dot(self.u))).length() > 1e-6 { atan2(x.dot(self.e2), x.dot(self.e1)) } else { 0.0 } }
	pub fn softmin(&self) -> f64 {
		let t = poles(); let mut all = [0.0; POLES]; let (mut low, mut best, mut x, mut y) = (f64::INFINITY, 0, 0.0, 0.0);
		for i in 0..POLES { all[i] = self.cost_at(t[i][1], t[i][2], t[i][3]).0; if all[i] < low { low = all[i]; best = i; } }
		for i in 0..POLES { let e = exp(-(all[i] - low) / TEMP); x += e * t[i][1]; y += e * t[i][2]; }
		if (x * x + y * y).sqrt() > 1e-3 { atan2(y, x) } else { TAU * best as f64 / POLES as f64 }
	}
}
/// arm_orient.gd's swivel.
pub fn swivel(rig: &Rig, q: &Pose, k: usize, goal: &M9, w: D3, way: V, rest_bend: V, ask: &Ask) -> Arm {
	let l = Land::new(rig, q, k, goal, w, way, rest_bend, ask.margin, ask.comfort); let best = match ask.toward { Some(x) => l.angle_of(x), None => l.softmin() };
	let th = ask.w * atan2(sin(best), cos(best)); let (c, s) = (cos(th), sin(th)); let pole = l.e1.mul(c) + l.e2.mul(s); let (cost, need) = l.cost_at(c, s, atan2(s, c)); let (cr, sr) = (c * l.rad, s * l.rad); let f = &l.f;
	Arm { pole, need, cost, miss: l.miss, elbow: l.s + (l.u.mul(l.along) + pole.mul(l.rad)), elbow64: [0, 1, 2].map(|i| l.o[i] + f[i] * l.along + f[3 + i] * cr + f[6 + i] * sr), down: l.down(c, s) }
}

// hold.gd
pub fn orient(rig: &Rig, q: &mut Pose, k: usize, goal: &B) -> [f64; 3] {
	let [_, fa, h] = rig.side[k].arm; let way = q.p[h] - q.p[fa]; let ax_t = way.div(way.length()); let neutral = q.r[fa].times(&rig.rest_r[fa].transposed().times(&rig.rest_r[h]));
	let need = wrist_need(&neutral, goal, ax_t, neutral.on(q.r[h].transposed().on(q.palm_axes(rig, k)[1]))); let got = need.clamped(); let want = need.turned(got, ax_t, &neutral);
	q.rotate_own(rig, fa, &axis_rot(ax_t, FOREARM_SHARE * got[0])); let r = want.times(&q.r[h].transposed()); q.rotate_own(rig, h, &r); need.t
}
/// wrist_clamp.gd
pub fn clamp_wrist(rig: &Rig, q: &mut Pose, k: usize) {
	let [_, fa, h] = rig.side[k].arm; let ax_t = norm(q.p[h] - q.p[fa]); let neutral = q.r[fa].times(&rig.rest_r[fa].transposed().times(&rig.rest_r[h])); let back = q.r[h].transposed();
	let need = wrist_need(&neutral, &q.r[h], ax_t, neutral.on(back.on(q.palm_axes(rig, k)[1]))); let got = need.clamped(); if (0..3).all(|i| (need.t[i] - got[i]).abs() < 1e-6) { return; }
	let r = need.turned(got, ax_t, &neutral).times(&back); q.rotate_own(rig, h, &r);
}
pub fn bend_plane(rig: &Rig, q: &Pose, k: usize) -> V { let [a, fa, h] = rig.side[k].arm; let bend = q.p[fa] - (q.p[a] + q.p[h]).mul(0.5); if bend.length() > 0.005 { bend } else { q.carried(rig, a, ELBOW_REST) } }
#[derive(Clone, Copy, PartialEq)]
pub enum Pin { None, Palm, Wrist }
/// A palm frame: where, and its axes.
#[derive(Clone, Copy)]
pub struct Palm { pub pos: V, pub r: B }
pub struct Aim { pub goal: B, pub plane: V, from: V, local: V, palm: V, w: f64, pin: Pin }
impl Aim {
	pub fn new(rig: &Rig, q: &Pose, k: usize, palm: &Palm, now: &Palm, w: f64, pin: Pin) -> Aim {
		let h = rig.side[k].arm[2]; let inv = q.r[h].transposed(); let local_r = inv.times(&now.r); let goal = Q::of(&q.r[h]).slerp(Q::of(&palm.r.times(&local_r.transposed())), w).mat();
		Aim { goal, plane: bend_plane(rig, q, k), from: q.p[h], local: inv.on(now.pos - q.p[h]), palm: palm.pos, w, pin }
	}
	pub fn wrist_at(&self, r: &B) -> V { if self.pin == Pin::Wrist { return self.from; } let grip = self.palm - r.on(self.local); if self.pin == Pin::Palm { grip } else { self.from + (grip - self.from).mul(self.w) } }
}
/// Where the elbow goes: in the plane it has, toward a pole, or where the search finds it.
pub enum Elbow<'a> { Plane, At(V), Ask(&'a Ask) }
/// What hold_hand and the ends of socket_hand and grip_hand have in common: the elbow goes where the turn costs least (or stays in the plane it had), then the
/// arm is solved and the hand turned `rounds` times. [miss, fold, twist, flex, dev, the elbow's swing]
#[allow(clippy::too_many_arguments)]
pub fn hold(rig: &Rig, q: &mut Pose, k: usize, palm: &Palm, now: &Palm, pin: Pin, way: Elbow, w: f64, rest_bend: V, rounds: i64) -> [f64; 6] {
	let aim = Aim::new(rig, q, k, palm, now, w, pin); let [a, fa, h] = rig.side[k].arm; let (mut miss, mut fold, mut need) = (0.0, 0.0, [0.0; 3]);
	let pole = match way { Elbow::Ask(x) => swivel(rig, q, k, &rows(&aim.goal), aim.wrist_at(&aim.goal).wide(), aim.plane, rest_bend, x).pole, Elbow::Plane => aim.plane, Elbow::At(x) => x };
	for i in 0..rounds {
		let at = aim.wrist_at(if i > 0 { &q.r[h] } else { &aim.goal }); fold = q.flexion_to(rig.side[k].arm, at);
		let back = q.back_of(rig); miss = q.two_bone(rig, rig.side[k].arm, rig.side[k].arm_len, at, pole, rest_bend, Some((ELBOW, back)), None, None); need = orient(rig, q, k, &aim.goal);
	}
	let u = norm(q.p[h] - q.p[a]); let e = q.p[fa] - q.p[a]; [miss, fold, need[0], need[1], need[2], angle(e - u.mul(e.dot(u)), aim.plane - u.mul(aim.plane.dot(u)))]
}

// socket_grip.gd
const ROLLS: usize = 12;
const TILT: f64 = 40.0;
const STEADY: f64 = 0.3;
/// The palm frame a socket grasp takes: the roll (radians) and the tilt (degrees) the arm holds most easily.
#[allow(clippy::too_many_arguments)]
pub fn pick(rig: &Rig, q: &Pose, k: usize, point: V, now: &Palm, base: &B, rolls: bool, tilts: bool) -> (B, f64, f64) {
	let strain = |r: &B| { let t = Aim::new(rig, q, k, &Palm { pos: point, r: *r }, now, 1.0, Pin::Palm); swivel(rig, q, k, &rows(&t.goal), t.wrist_at(&t.goal).wide(), t.plane, ELBOW_REST, &PLAIN).cost };
	let turned = |th: f64| axis_rot(base.col(1), deg(th)).times(base); let (mut roll, mut tilt) = (0.0, 0.0);
	if rolls {
		let th = |i: usize| TAU * i as f64 / ROLLS as f64 - PI; let (mut all, mut low, mut x, mut y) = ([0.0; ROLLS], f64::INFINITY, 0.0, 0.0);
		for i in 0..ROLLS { all[i] = strain(&turned(th(i))) + 0.3 * (1.0 - cos(th(i))); low = minf(low, all[i]); }
		for i in 0..ROLLS { let e = exp(-(all[i] - low) / 0.05); x += e * cos(th(i)); y += e * sin(th(i)); }
		roll = atan2(y, x);
	}
	let rolled = turned(roll); let tip = |x: f64| axis_rot(rolled.col(2), x).times(&rolled);
	if tilts {
		let all = [-TILT, -TILT / 2.0, 0.0, TILT / 2.0, TILT].map(|x| (x, strain(&tip(x)) + 1.0 * (x / TILT) * (x / TILT))); let (mut low, mut sum, mut w) = (f64::INFINITY, 0.0, 0.0);
		for x in &all { low = minf(low, x.1); }
		for x in &all { let e = exp(-(x.1 - low) / STEADY); sum += x.0 * e; w += e; }
		tilt = sum / w;
	}
	(tip(tilt), roll, tilt)
}
