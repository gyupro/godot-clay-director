//! Numbers as the scripts have them, to the last bit. 64 bits: motion3/v64.gd (V8's own sine, cosine, tangent, atan2, exp, pow after fdlibm). 32 bits: Godot's
//! Vector3 and Basis, whose parts are f32 while every plain number of a script is f64: a script's `v * k` rounds k to 32 bits first and `a.dot(b)` widens the sum.
//! License: AGPL-3.0-or-later (godot_clay).
#![allow(dead_code)]
use std::f64::consts::PI;

const ATAN_HI: [u64; 4] = [0x3FDDAC670561BB4F, 0x3FE921FB54442D18, 0x3FEF730BD281F69B, 0x3FF921FB54442D18];
const ATAN_LO: [u64; 4] = [0x3C7A2B7F222F65E2, 0x3C81A62633145C07, 0x3C7007887AF0CBBD, 0x3C91A62633145C07];
const ATAN: [u64; 12] = [0x3FD555555555550D, 0xBFC999999998EBC4, 0x3FC24924920083FF, 0xBFBC71C6FE231671, 0x3FB745CDC54C206E, 0xBFB3B0F2AF749A6D, 0x3FB10D66A0D03D51, 0xBFADDE2D52DEFD9A, 0x3FA97B4B24760DEB, 0xBFA2B4442C6A6C2F, 0x3F90AD3AE322DA11, 0x3CA1A62633145C07];
const TRIG: [u64; 25] = [0xBFC5555555555549, 0x3F8111111110F8A6, 0xBF2A01A019C161D5, 0x3EC71DE357B1FE7D, 0xBE5AE5E68A2B9CEB, 0x3DE5D93A5ACFD57C, 0x3FA555555555554C, 0xBF56C16C16C15177, 0x3EFA01A019CB1590, 0xBE927E4F809C52AD, 0x3E21EE9EBDB4B1C4, 0xBDA8FAE9BE8838D4, 0x3FE45F306DC9C883, 0x3FF921FB54400000, 0x3DD0B4611A626331, 0x3DD0B4611A600000, 0x3BA3198A2E037073, 0x3BA3198A2E000000, 0x397B839A252049C1, 0x3FE921FC00000000, 0x4002D97C00000000, 0x3FF921FB00000000, 0x3FF921FC00000000, 0x3FD3333300000000, 0x3FE9000100000000];
const EXPS: [u64; 8] = [0x3FE62E42FEE00000, 0x3DEA39EF35793C76, 0x3FF71547652B82FE, 0x3FC555555555553E, 0xBF66C16C16BEBD93, 0x3F11566AAF25DE2C, 0xBEBBBD41C5D26BF1, 0x3E66376972BEA4D0];
const TANS: [u64; 15] = [0x3FD5555555555563, 0x3FC111111110FE7A, 0x3FABA1BA1BB341FE, 0x3F9664F48406D637, 0x3F8226E3E96E8493, 0x3F6D6D22C9560328, 0x3F57DBC8FEE08315, 0x3F4344D8F2F26501, 0x3F3026F71A8D1068, 0x3F147E88A03792A6, 0x3F12B80F32F0A7E9, 0xBEF375CBDB605373, 0x3EFB2A7074BF7AD4, 0x3FE921FB54442D18, 0x3C81A62633145C07];
const POWS: [u64; 19] = [0x3FE3333333333303, 0x3FDB6DB6DB6FABFF, 0x3FD55555518F264D, 0x3FD17460A91D4101, 0x3FCD864A93C9DB65, 0x3FCA7E284A454EEF, 0x3FC555555555553E, 0xBF66C16C16BEBD93, 0x3F11566AAF25DE2C, 0xBEBBBD41C5D26BF1, 0x3E66376972BEA4D0, 0x3FEEC709E0000000, 0xBE3E2FE0145B01F5, 0x3FEEC709DC3A03FD, 0x3FE2B80340000000, 0x3E4CFDEB43CFD006, 0x3FE62E4300000000, 0x3FE62E42FEFA39EF, 0xBE205C610CA86C39];

#[inline(always)] fn f(t: &[u64], i: usize) -> f64 { f64::from_bits(t[i]) }

pub type D3 = [f64; 3];
pub fn add(a: D3, b: D3) -> D3 { [a[0] + b[0], a[1] + b[1], a[2] + b[2]] }
pub fn sub(a: D3, b: D3) -> D3 { [a[0] - b[0], a[1] - b[1], a[2] - b[2]] }
pub fn scale(a: D3, k: f64) -> D3 { [a[0] * k, a[1] * k, a[2] * k] }
pub fn dot(a: D3, b: D3) -> f64 { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
pub fn cross(a: D3, b: D3) -> D3 { [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]] }
pub fn ln(a: D3) -> f64 { (a[0] * a[0] + a[1] * a[1] + a[2] * a[2]).sqrt() }
/// GDScript's clampf, minf and maxf: which of two equal or unordered numbers comes out matters to the last bit.
pub fn clampf(x: f64, lo: f64, hi: f64) -> f64 { if x < lo { lo } else if x > hi { hi } else { x } }
pub fn minf(a: f64, b: f64) -> f64 { if a < b { a } else { b } }
pub fn maxf(a: f64, b: f64) -> f64 { if a > b { a } else { b } }
pub fn hyp(x: f64, y: f64) -> f64 {
	let (mut a, mut b) = (x.abs(), y.abs()); let most = maxf(a, b);
	if most == 0.0 || !(a + b).is_finite() { return a + b; }
	a /= most; b /= most; (a * a + b * b).sqrt() * most
}
pub fn at2(y: f64, x: f64) -> f64 {
	if y == 0.0 || x == 0.0 || !x.is_finite() || !y.is_finite() { return y.atan2(x); }
	let z = atan((y / x).abs()); let c = f(&ATAN, 11);
	if x > 0.0 { return if y < 0.0 { -z } else { z }; }
	if y < 0.0 { (z - c) - PI } else { PI - (z - c) }
}
fn atan(v: f64) -> f64 {
	if v < 7.450580596923828e-09 { return v; }
	let (id, x) = if v >= 2.4375 { (3i32, -1.0 / v) } else if v >= 1.1875 { (2, (v - 1.5) / (1.0 + 1.5 * v)) } else if v >= 0.6875 { (1, (v - 1.0) / (v + 1.0)) } else if v >= 0.4375 { (0, (2.0 * v - 1.0) / (2.0 + v)) } else { (-1, v) };
	let t = |i| f(&ATAN, i); let z = x * x; let w = z * z;
	let s = z * (t(0) + w * (t(2) + w * (t(4) + w * (t(6) + w * (t(8) + w * t(10)))))) + w * (t(1) + w * (t(3) + w * (t(5) + w * (t(7) + w * t(9)))));
	if id < 0 { x - x * s } else { f(&ATAN_HI, id as usize) - ((x * s - f(&ATAN_LO, id as usize)) - x) }
}
pub fn sn(x: f64) -> f64 { let (q, a, b) = quarter(x); match q { 0 => ks(a, b), 1 => kc(a, b), 2 => -ks(a, b), 3 => -kc(a, b), _ => x.sin() } }
pub fn cs(x: f64) -> f64 { let (q, a, b) = quarter(x); match q { 0 => kc(a, b), 1 => -ks(a, b), 2 => -kc(a, b), 3 => ks(a, b), _ => x.cos() } }
fn ks(x: f64, y: f64) -> f64 {
	if x.abs() < 7.450580596923828e-09 { return x; }
	let c = |i| f(&TRIG, i); let z = x * x; let v = z * x; let r = c(1) + z * (c(2) + z * (c(3) + z * (c(4) + z * c(5))));
	if y == 0.0 { x + v * (c(0) + z * r) } else { x - ((z * (0.5 * y - v * r) - y) - v * c(0)) }
}
fn kc(x: f64, y: f64) -> f64 {
	let a = x.abs(); let c = |i| f(&TRIG, i); if a < 7.450580596923828e-09 { return 1.0; }
	let z = x * x; let r = z * (c(6) + z * (c(7) + z * (c(8) + z * (c(9) + z * (c(10) + z * c(11))))));
	if a < c(23) { return 1.0 - (0.5 * z - (z * r - x * y)); }
	let q = if a >= c(24) { 0.28125 } else if a >= 0.5 { (a * 2097152.0).floor() / 8388608.0 } else { (a * 4194304.0).floor() / 16777216.0 };
	(1.0 - q) - ((0.5 * z - q) - (z * r - x * y))
}
fn quarter(x: f64) -> (i64, f64, f64) {
	let t = x.abs(); let c = |i| f(&TRIG, i);
	if t < c(19) { return (0, x, 0.0); }
	if !(t < 823549.0) { return (-1, 0.0, 0.0); }
	let mut n = 1i64; let a; let mut w; let mut left;
	if t < c(20) {
		left = t - c(13); w = c(14);
		if t >= c(21) && t < c(22) { left -= c(15); w = c(16); }
		a = left - w;
	} else {
		n = (t * c(12) + 0.5) as i64; let k = n as f64; left = t - k * c(13); w = k * c(14); let mut g = left - w; let mut p = 1.0;
		while p * 2.0 <= t { p *= 2.0; }
		if g.abs() < p / 65536.0 {
			let mut was = left; w = k * c(15); left = was - w; w = k * c(16) - ((was - left) - w); g = left - w;
			if g.abs() < p / 562949953421312.0 { was = left; w = k * c(17); left = was - w; w = k * c(18) - ((was - left) - w); g = left - w; }
		}
		a = g;
	}
	let b = (left - a) - w; if x > 0.0 { (n & 3, a, b) } else { (-n & 3, -a, -b) }
}
pub fn tn(x: f64) -> f64 { let (q, a, b) = quarter(x); if q < 0 { x.tan() } else { kt(a, b, if q % 2 == 0 { 1.0 } else { -1.0 }) } }
fn high(v: f64) -> f64 { f64::from_bits(v.to_bits() & 0xFFFF_FFFF_0000_0000) }
fn kt(mut x: f64, mut y: f64, way: f64) -> f64 {
	let c = |i| f(&TANS, i); let wide = x.abs() >= 0.6743354797363281; let side = if x < 0.0 { -1.0 } else { 1.0 };
	if x.abs() < 7.450580596923828e-09 { return if way > 0.0 { x } else { -1.0 / (x + y) }; }
	if wide { x = (c(13) - x * side) + (c(14) - y * side); y = 0.0; }
	let mut z = x * x; let mut w = z * z; let mut r = c(1) + w * (c(3) + w * (c(5) + w * (c(7) + w * (c(9) + w * c(11))))); let mut v = z * (c(2) + w * (c(4) + w * (c(6) + w * (c(8) + w * (c(10) + w * c(12))))));
	let s = z * x; r = y + z * (s * (r + v) + y); r += c(0) * s; w = x + r;
	if wide { return side * (way - 2.0 * (x - (w * w / (w + way) - r))); }
	if way > 0.0 { return w; }
	z = high(w); v = r - (z - x); let a = -1.0 / w; let t = high(a); t + a * ((1.0 + t * z) + t * v)
}
pub fn ex(mut x: f64) -> f64 {
	let a = x.abs(); let e = |i| f(&EXPS, i); let mut k = 0i64; let (mut hi, mut lo) = (0.0, 0.0);
	if !(a < 700.0) { return x.exp(); }
	if a >= 0.3465735912322998 {
		if a < 1.0397205352783203 { if x == 1.0 { return x.exp(); } k = if x < 0.0 { -1 } else { 1 }; } else { k = (e(2) * x + if x < 0.0 { -0.5 } else { 0.5 }) as i64; }
		hi = x - k as f64 * e(0); lo = k as f64 * e(1); x = hi - lo;
	} else if a < 3.725290298461914e-09 { return 1.0 + x; }
	let t = x * x; let c = x - t * (e(3) + t * (e(4) + t * (e(5) + t * (e(6) + t * e(7)))));
	if k == 0 { 1.0 - ((x * c) / (c - 2.0) - x) } else { (1.0 - ((lo - (x * c) / (2.0 - c)) - hi)) * two_to(k) }
}
fn two_to(k: i64) -> f64 { if (-1022..=1023).contains(&k) { f64::from_bits(((k + 1023) as u64) << 52) } else { 2f64.powi(k as i32) } }
pub fn pw(x: f64, y: f64) -> f64 {
	if y == 0.0 || x == 1.0 { return 1.0; } if x == 0.0 || y == 1.0 { return x; } if y == 2.0 { return x * x; }
	let c = |i| f(&POWS, i); let hx = (x.to_bits() >> 32) as u32; let j = hx & 0xFFFFF; let mut n = (hx >> 20) as i64 - 0x3FF; let mut ix = j | 0x3FF00000; let mut k = 0u32;
	if j >= 0xBB67A { n += 1; ix -= 0x100000; } else if j > 0x3988E { k = 1; }
	let ax = f64::from_bits((x.to_bits() & 0xFFFF_FFFF) | (ix as u64) << 32); let bp = if k == 1 { 1.5 } else { 1.0 }; let mut u = ax - bp; let mut v = 1.0 / (ax + bp); let ss = u * v; let sh = high(ss);
	let mut th = f64::from_bits(((((ix >> 1) | 0x20000000) + 0x80000 + (k << 18)) as u64) << 32); let mut tl = ax - (th - bp); let sl = v * ((u - sh * th) - sh * tl); let mut s = ss * ss; let mut r = s * s * (c(0) + s * (c(1) + s * (c(2) + s * (c(3) + s * (c(4) + s * c(5))))));
	r += sl * (sh + ss); s = sh * sh; th = high(3.0 + s + r); tl = r - ((th - 3.0) - s); u = sh * th; v = sl * th + tl * ss; let mut ph = high(u + v); let mut pl = v - (ph - u); let dh = if k == 1 { c(14) } else { 0.0 };
	let zh = c(11) * ph; let zl = c(12) * ph + pl * c(13) + if k == 1 { c(15) } else { 0.0 }; let mut t = n as f64; let mut t1 = high(((zh + zl) + dh) + t); let t2 = zl - (((t1 - t) - dh) - zh);
	let y1 = high(y); pl = (y - y1) * t1 + y * t2; ph = y1 * t1; let mut whole = 0.0; let mut z = pl + ph;
	if z.abs() >= 0.500000476837158203125 { whole = z.signum() * (z.abs() + 0.5).floor(); ph -= whole; }
	t = high(pl + ph); u = t * c(16); v = (pl - (t - ph)) * c(17) + t * c(18); z = u + v; let w = v - (z - u); t = z * z;
	t1 = z - t * (c(6) + t * (c(7) + t * (c(8) + t * (c(9) + t * c(10))))); r = (z * t1) / ((t1 - 2.0) - (w + z * w)); (1.0 - (r - z)) * two_to(whole as i64)
}
pub fn seg_seg(p1: D3, q1: D3, p2: D3, q2: D3) -> f64 {
	let (d1, d2, r) = (sub(q1, p1), sub(q2, p2), sub(p1, p2)); let (a, e, g) = (dot(d1, d1), dot(d2, d2), dot(d2, r));
	if a < 1e-12 || e < 1e-12 { return ln(r); }
	let c = dot(d1, r); let b = dot(d1, d2); let den = a * e - b * b;
	let mut t = if den > 1e-12 { clampf((b * g - c * e) / den, 0.0, 1.0) } else { 0.0 }; let mut u = (b * t + g) / e;
	if u < 0.0 { u = 0.0; t = clampf(-c / a, 0.0, 1.0); } else if u > 1.0 { u = 1.0; t = clampf((b - c) / a, 0.0, 1.0); }
	ln(sub(add(p1, scale(d1, t)), add(p2, scale(d2, u))))
}

/// Godot's Vector3.
#[derive(Clone, Copy, PartialEq, Debug, Default)]
pub struct V(pub f32, pub f32, pub f32);
impl V {
	pub fn new(x: f64, y: f64, z: f64) -> V { V(x as f32, y as f32, z as f32) }
	pub fn wide(self) -> D3 { [self.0 as f64, self.1 as f64, self.2 as f64] }
	pub fn dot(self, b: V) -> f64 { (self.0 * b.0 + self.1 * b.1 + self.2 * b.2) as f64 }
	pub fn cross(self, b: V) -> V { V(self.1 * b.2 - self.2 * b.1, self.2 * b.0 - self.0 * b.2, self.0 * b.1 - self.1 * b.0) }
	pub fn length(self) -> f64 { (self.0 * self.0 + self.1 * self.1 + self.2 * self.2).sqrt() as f64 }
	pub fn mul(self, k: f64) -> V { let k = k as f32; V(self.0 * k, self.1 * k, self.2 * k) }
	pub fn div(self, k: f64) -> V { let k = k as f32; V(self.0 / k, self.1 / k, self.2 / k) }
	pub fn normalized(self) -> V { let l = self.0 * self.0 + self.1 * self.1 + self.2 * self.2; if l == 0.0 { V(0.0, 0.0, 0.0) } else { let l = l.sqrt(); V(self.0 / l, self.1 / l, self.2 / l) } }
	pub fn of(v: godot::builtin::Vector3) -> V { V(v.x, v.y, v.z) }
	pub fn to(self) -> godot::builtin::Vector3 { godot::builtin::Vector3::new(self.0, self.1, self.2) }
}
impl std::ops::Add for V { type Output = V; fn add(self, b: V) -> V { V(self.0 + b.0, self.1 + b.1, self.2 + b.2) } }
impl std::ops::Sub for V { type Output = V; fn sub(self, b: V) -> V { V(self.0 - b.0, self.1 - b.1, self.2 - b.2) } }
impl std::ops::Neg for V { type Output = V; fn neg(self) -> V { V(-self.0, -self.1, -self.2) } }

/// Godot's Basis, by rows. A script's b.x is the first COLUMN: col(0).
#[derive(Clone, Copy, PartialEq, Debug)]
pub struct B(pub [V; 3]);
impl B {
	pub const ONE: B = B([V(1.0, 0.0, 0.0), V(0.0, 1.0, 0.0), V(0.0, 0.0, 1.0)]);
	/// Basis(x, y, z) of a script: from its columns.
	pub fn cols(x: V, y: V, z: V) -> B { B([V(x.0, y.0, z.0), V(x.1, y.1, z.1), V(x.2, y.2, z.2)]) }
	pub fn col(&self, i: usize) -> V { let r = &self.0; match i { 0 => V(r[0].0, r[1].0, r[2].0), 1 => V(r[0].1, r[1].1, r[2].1), _ => V(r[0].2, r[1].2, r[2].2) } }
	pub fn transposed(&self) -> B { B([self.col(0), self.col(1), self.col(2)]) }
	/// b * v
	pub fn on(&self, v: V) -> V { let d = |r: V| r.0 * v.0 + r.1 * v.1 + r.2 * v.2; V(d(self.0[0]), d(self.0[1]), d(self.0[2])) }
	/// v * b, the way back
	pub fn back(&self, v: V) -> V { let d = |c: V| c.0 * v.0 + c.1 * v.1 + c.2 * v.2; V(d(self.col(0)), d(self.col(1)), d(self.col(2))) }
	pub fn times(&self, b: &B) -> B { let c = [b.col(0), b.col(1), b.col(2)]; let r = |r: V| { let d = |c: V| c.0 * r.0 + c.1 * r.1 + c.2 * r.2; V(d(c[0]), d(c[1]), d(c[2])) }; B([r(self.0[0]), r(self.0[1]), r(self.0[2])]) }
	pub fn of(b: godot::builtin::Basis) -> B { B([V::of(b.rows[0]), V::of(b.rows[1]), V::of(b.rows[2])]) }
	pub fn to(self) -> godot::builtin::Basis { godot::builtin::Basis { rows: [self.0[0].to(), self.0[1].to(), self.0[2].to()] } }
}
