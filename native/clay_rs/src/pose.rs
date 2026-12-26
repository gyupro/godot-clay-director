//! One frame of the body (pose.gd) between two hooks: the trunk and the legs in one call, an arm with its hand and fingers in the next, what a hand holds in others.
//! License: AGPL-3.0-or-later (godot_clay); after CozyClay 3.3.10 native/pose-rs and src/motion3/compiler (AGPL-3.0-or-later).
use crate::arm::{self, Ask, Palm, Pin};
use crate::close::{Closing, Shape};
use crate::limb::*;
use crate::num::{add, clampf, ln, maxf, scale, sub, B, D3, V};
use crate::ClayNative;
use godot::prelude::*;
use std::collections::HashMap;

const SIDES: [(&str, &str, f64); 2] = [("l", "Left", -1.0), ("r", "Right", 1.0)];
const FINGERS: [&str; 5] = ["Index", "Middle", "Ring", "Pinky", "Thumb"];
type Points = PackedVector3Array;
type Turns = Array<Basis>;

fn number(v: &Variant) -> Option<f64> { match v.get_type() { VariantType::FLOAT => v.try_to::<f64>().ok(), VariantType::INT => v.try_to::<i64>().ok().map(|x| x as f64), _ => None } }
/// Three plain numbers or more: an array of either kind.
fn numbers(v: &Variant) -> Option<Vec<f64>> { match v.get_type() { VariantType::PACKED_FLOAT64_ARRAY => v.try_to::<PackedFloat64Array>().ok().map(|a| a.to_vec()), VariantType::ARRAY => v.try_to::<VarArray>().ok().and_then(|a| a.iter_shared().map(|x| number(&x)).collect()), _ => None } }
fn three(v: &Variant) -> Option<D3> { if let Ok(p) = v.try_to::<Vector3>() { return Some(V::of(p).wide()); } numbers(v).filter(|a| a.len() > 2).map(|a| [a[0], a[1], a[2]]) }
/// pose.gd's num and vec. The names are kept as Godot's text, made once: a fresh one for each look costs more than the look.
struct Channels<'a> { c: &'a VarDictionary, names: &'a Names }
type Names = HashMap<&'static str, [Variant; 3]>;          // plain, then with "_l" and "_r"
const NAMES: [&str; 21] = ["head_yaw", "head_pitch", "head_roll", "spine_yaw", "spine_pitch", "spine_roll", "chest_yaw", "chest_pitch", "chest_roll", "yaw", "pitch", "roll", "root", "armw", "hangoff", "abend", "aswing", "foot", "knee", "fyaw", "fpitch"];
fn names() -> Names { NAMES.iter().map(|&n| (n, [n.to_variant(), format!("{n}_l").to_variant(), format!("{n}_r").to_variant()])).collect() }
impl Channels<'_> {
	fn at(&self, key: &str, side: usize) -> Variant { self.names.get(key).map_or(Variant::nil(), |n| self.c.get_or_nil(&n[side])) }
	fn side(&self, key: &str, k: usize, d: f64) -> f64 { number(&self.at(key, k + 1)).filter(|x| x.is_finite()).unwrap_or(d) }
	fn num(&self, key: &str, d: f64) -> f64 { number(&self.at(key, 0)).filter(|x| x.is_finite()).unwrap_or(d) }
}
fn vec_or(v: &Variant, d: V) -> V { match v.get_type() { VariantType::VECTOR3 => v.try_to().map_or(d, V::of), VariantType::ARRAY => three(v).map_or(V(f32::NAN, f32::NAN, f32::NAN), to), _ => d } }
fn weights(v: &Variant) -> Weights { v.try_to::<VarDictionary>().map_or(vec![], |d| d.iter_shared().map(|(p, w)| (p.to_string(), number(&w).unwrap_or(0.0))).collect()) }

/// The rows of a finger table: one number per finger, or three.
fn row<const N: usize>(d: &VarDictionary, names: [&str; N]) -> Option<[f64; N]> { let mut out = [0.0; N]; for (i, n) in names.iter().enumerate() { out[i] = number(&d.get(*n)?)?; } Some(out) }
fn curls(d: &VarDictionary) -> Option<[[f64; 3]; 5]> { let mut out = [[0.0; 3]; 5]; for (i, n) in FINGERS.iter().enumerate() { out[i] = three(&d.get(*n)?)?; } Some(out) }

/// A skeleton as the compiled part keeps it (sk.cache.native_rig).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
struct ClayNativeRig { rig: Rig, names: Names }

fn build(index: &VarDictionary, subtree: &Array<PackedInt32Array>, rest_p: &Points, rest_r: &Turns, rest64: &VarArray, markers: bool, tables: &VarArray) -> Option<Rig> {
	let n = rest_p.len(); if subtree.len() != n || rest_r.len() != n || rest64.len() != n || tables.len() != 3 { return None; }
	let at = |name: &str| index.get(name).and_then(|v| v.try_to::<i64>().ok()).filter(|&i| i >= 0 && (i as usize) < n).map(|i| i as usize);
	let mut sub = Vec::with_capacity(n);
	for s in subtree.iter_shared() { if s.as_slice().iter().any(|&j| j < 0 || j as usize >= n) { return None; } sub.push(s.as_slice().iter().map(|&j| j as usize).collect::<Vec<_>>()); }
	let rest64: Vec<D3> = rest64.iter_shared().map(|v| three(&v)).collect::<Option<_>>()?; let len = |a: usize, b: usize| ln(crate::num::sub(rest64[b], rest64[a]));
	let side = |i: usize| -> Option<Side> {
		let (_, name, s) = SIDES[i]; let of = |j: &str| at(&format!("{name}{j}")); let (arm, leg) = ([of("Arm")?, of("ForeArm")?, of("Hand")?], [of("UpLeg")?, of("Leg")?, of("Foot")?]);
		let finger = std::array::from_fn(|f| std::array::from_fn(|k| of(&format!("Hand{}{}", FINGERS[f], k + 1)).unwrap_or(NONE)));
		let thumb: &[usize; 4] = &(finger as [[usize; 4]; 5])[4]; if thumb[0] != NONE && thumb.contains(&NONE) { return None; }
		Some(Side { s, arm, leg, toe: of("ToeBase")?, toe_end: of("Toe_End").unwrap_or(NONE), middle1: of("HandMiddle1")?, index1: of("HandIndex1")?, pinky1: of("HandPinky1")?, finger, arm_len: [len(arm[0], arm[1]), len(arm[1], arm[2])], leg_len: [len(leg[0], leg[1]), len(leg[1], leg[2])] })
	};
	let side = [side(0)?, side(1)?]; let (spine, spine1) = (at("Spine")?, at("Spine1")?);
	let mut presets = HashMap::<String, Preset>::new(); let table = |i: usize| tables.at(i).try_to::<VarDictionary>().ok();
	for (p, t) in table(0)?.iter_shared() { presets.entry(p.to_string()).or_default().curl = Some(curls(&t.try_to().ok()?)?); }
	for (p, t) in table(1)?.iter_shared() { presets.entry(p.to_string()).or_default().fan = Some(row(&t.try_to().ok()?, [FINGERS[0], FINGERS[1], FINGERS[2], FINGERS[3]])?); }
	for (p, t) in table(2)?.iter_shared() { let w = numbers(&t)?; presets.entry(p.to_string()).or_default().wrap = Some(w.try_into().ok()?); }
	let relaxed = presets.get("relaxed")?.curl?; let spine = if markers && sub[spine1].is_empty() { [spine, spine] } else { [spine, spine1] };
	Some(Rig { side, hips: at("Hips")?, neck: [at("Neck")?, at("Head")?], spine, chest: at("Spine2")?, sub, rest64, rest_p: rest_p.as_slice().iter().map(|&v| V::of(v)).collect(), rest_r: rest_r.iter_shared().map(B::of).collect(), presets, relaxed })
}

fn wrap180(a: f64) -> f64 { a - 360.0 * (a / 360.0 + 0.5).floor() }
/// tilt_frame: the yaw and the frame poles and feet are read in.
fn tilt_frame(yaw: f64, pitch: f64, roll: f64) -> Option<(f64, B)> {
	let (p, r) = (wrap180(pitch), wrap180(roll)); let u = (maxf(p.abs(), r.abs()) - 60.0) / (120.0 - 60.0); if u <= 0.0 { return None; }
	let w = if u >= 1.0 { 1.0 } else { u * u * (3.0 - 2.0 * u) }; Some((yaw, turn(yaw, p * w, r * w)))
}
fn spread(q: &mut Pose, rig: &Rig, bones: &[usize], yaw: f64, pitch: f64, roll: f64, k: f64) { if yaw == 0.0 && pitch == 0.0 && roll == 0.0 { return; } let r = turn(yaw / k, pitch / k, roll / k); for &b in bones { q.rotate_own(rig, b, &r); } }
fn bow(q: &Pose, rig: &Rig, k: usize, out: f64, hang: f64, bend: f64) -> V {
	let ([a, fa, h], sg) = (rig.side[k].arm, rig.side[k].s); let r = &rig.rest64; let up = rz64(sg * out, sub(r[fa], r[a])); let low = rx64(-bend, rz64(sg * hang, rz64(sg * out, sub(r[h], r[fa]))));
	let turn = q.r[a].times(&rig.rest_r[a].transposed()).times(&rz(-sg * out)); let bow = turn.on(to(scale(sub(up, low), 0.5))); let seen = q.p[fa] - (q.p[a] + q.p[h]).mul(0.5); if (bow - seen).length() < 5e-6 { bow } else { seen }
}

impl ClayNativeRig {
	/// The joints an arm's work reads and moves; None where the lists are not this rig's.
	fn load(&self, p: &Points, r: &Turns, k: usize) -> Option<Pose> {
		let n = self.rig.rest_p.len(); if p.len() != n || r.len() != n || k > 1 { return None; }
		let mut q = Pose { p: p.as_slice().iter().map(|&v| V::of(v)).collect(), r: vec![B::ONE; n] }; for &j in self.rig.sub[self.rig.side[k].arm[0]].iter().chain([&self.rig.chest]) { q.r[j] = B::of(r.at(j)); } Some(q)
	}
	fn store(&self, q: &Pose, mut p: Points, mut r: Turns, k: usize) -> Points { let to = p.as_mut_slice(); for &j in &self.rig.sub[self.rig.side[k].arm[0]] { to[j] = q.p[j].to(); r.set(j, q.r[j].to()); } p }
}

#[godot_api]
impl ClayNativeRig {
	/// pose() up to the arms. given: how far the arms hang, the forearms' turn back, then out and bend of either arm's lever.
	/// [P, R, [miss, fold] of either leg, the frame the elbows' poles are read in, the bend of either arm]
	#[func]
	fn body(&self, c: VarDictionary, exact: VarDictionary, given: PackedFloat64Array, steep: bool) -> VarArray {
		let g = given.as_slice(); if g.len() != 6 { return varray![]; }
		let (rig, c) = (&self.rig, Channels { c: &c, names: &self.names }); let mut q = Pose { p: rig.rest_p.clone(), r: rig.rest_r.clone() }; let (down, hang) = (g[0], g[1]); let lever = [(g[2], g[3]), (g[4], g[5])]; let mut hung = [0.0; 2]; let mut bent = [0.0; 2];
		for k in 0..2 {
			let [a, fa, _] = rig.side[k].arm; let sg = rig.side[k].s; hung[k] = hang * (1.0 - clampf(c.side("armw", k, 0.0) + c.side("hangoff", k, 0.0), 0.0, 1.0));
			q.rotate_own(rig, a, &rz(sg * (down - lever[k].0))); if hung[k] != 0.0 { q.rotate_own(rig, fa, &rz(sg * hung[k])); }
		}
		for k in 0..2 {
			let [a, fa, _] = rig.side[k].arm; bent[k] = c.side("abend", k, 0.0) + lever[k].1; let sw = c.side("aswing", k, 0.0);
			if bent[k] != 0.0 { q.rotate_own(rig, fa, &rx(-bent[k])); q.limit_fold(rig, k); }
			if sw != 0.0 { q.rotate_own(rig, a, &rx(-sw)); }
		}
		spread(&mut q, rig, &rig.neck, c.num("head_yaw", 0.0), c.num("head_pitch", 0.0), c.num("head_roll", 0.0), 2.0);
		let (sy, sp, sr) = (c.num("spine_yaw", 0.0), c.num("spine_pitch", 0.0), c.num("spine_roll", 0.0)); spread(&mut q, rig, &rig.spine, sy, sp, sr, 3.0);
		spread(&mut q, rig, &[rig.chest], c.num("chest_yaw", sy), c.num("chest_pitch", sp), c.num("chest_roll", sr), 3.0);
		let hips = rig.hips; let (yaw, pitch, roll) = (c.num("yaw", 0.0), c.num("pitch", 0.0), c.num("roll", 0.0)); let at = q.p[hips]; q.rotate(rig, hips, at, &turn(yaw, pitch, roll));
		// as Transform3D * points adds it up
		let o = vec_or(&c.at("root", 0), at) - at; for v in &mut q.p { *v = V(1.0 * v.0 + 0.0 * v.1 + 0.0 * v.2 + o.0, 0.0 * v.0 + 1.0 * v.1 + 0.0 * v.2 + o.1, 0.0 * v.0 + 0.0 * v.1 + 1.0 * v.2 + o.2); }
		let sharp = Channels { c: &exact, names: &self.names }; let root64 = three(&sharp.at("root", 0)).unwrap_or(q.p[hips].wide()); let tilt = tilt_frame(yaw, pitch, roll); let body = tilt.map_or_else(|| ry(yaw), |t| t.1); let mut legs = PackedFloat64Array::new();
		for k in 0..2 {
			let foot = c.at("foot", k + 1); if foot.is_nil() { legs.push(0.0); legs.push(0.0); continue; }
			let d = &rig.side[k]; let target = vec_or(&foot, ZERO); let hip = add(root64, ry64(yaw, rx64(pitch, rz64(roll, sub(rig.rest64[d.leg[0]], rig.rest64[hips]))))); let up = q.carried(rig, hips, UP);
			legs.push(q.two_bone(rig, d.leg, d.leg_len, target, body.on(vec_or(&c.at("knee", k + 1), KNEE_REST)), KNEE_REST, Some((KNEE, up)), Some(hip), three(&sharp.at("foot", k + 1))));
			legs.push(q.flexion_to(d.leg, target)); q.orient_foot(rig, k, c.side("fyaw", k, yaw), c.side("fpitch", k, 0.0), tilt.as_ref(), steep);
		}
		let bows = [0, 1].map(|k| bow(&q, rig, k, down - lever[k].0, hung[k], bent[k]).to()); let p: Points = q.p.iter().map(|v| v.to()).collect(); let r: Turns = q.r.iter().map(|b| b.to()).collect();
		varray![&p, &r, &legs, body.to(), bows[0], bows[1]]
	}

	/// An arm from its wrist target to its fingers. how: [weight, reached at all, eased onto its reach, stopped at the elbow's limits, wrist twist and flex,
	/// fingers too]. [P, [miss, whether it was eased, how far past the reach, the elbow's fold asked]]
	#[func]
	#[allow(clippy::too_many_arguments)]
	fn arm(&self, p: Points, r: Turns, k: i64, target: Vector3, bow: Vector3, pole: Vector3, how: PackedFloat64Array, fingers: Variant) -> VarArray {
		let (k, h) = (k as usize, how.as_slice()); let (7, Some(mut q)) = (h.len(), self.load(&p, &r, k)) else { return varray![] }; let rig = &self.rig; let w = h[0]; let (mut target, mut out) = (V::of(target), [0.0; 4]);
		if h[1] != 0.0 {
			let s = &rig.side[k];
			if h[2] != 0.0 {
				// up to 5 cm beyond the reach is pulled onto the sphere of the reach through a soft knee
				let len = s.arm_len[0] + s.arm_len[1]; let v = target - q.p[s.arm[0]]; let d = v.length(); let k0 = 0.99 * len; let w = (0.9995 - 0.99) * len;
				if !(d <= k0 || d - 0.9995 * len > 0.05) { out[1] = 1.0; out[2] = maxf(0.0, d - 0.9995 * len); target = q.p[s.arm[0]] + v.mul((k0 + w * (1.0 - exp(-(d - k0) / w))) / d); }
			}
			out[0] = q.arm_to(rig, k, target, norm(V::of(bow)).mul(1.0 - w) + V::of(pole).mul(w), h[3] != 0.0); out[3] = q.flexion_to(s.arm, target);
		}
		if h[6] != 0.0 { q.wrist(rig, k, h[4], h[5]); q.fingers(rig, k, &weights(&fingers)); }
		varray![&self.store(&q, p, r, k), &PackedFloat64Array::from(out)]
	}

	/// The hand takes palm frame (at, turn) from the one it has. how: [weight, pinned: 0 no 1 at the palm 2 at the wrist, comfort, rounds,
	/// elbow: 0 stays in its plane, 1 searched (toward `pole` where given), 2 toward `pole`]. [P, [miss, fold, twist, flex, dev, the elbow's swing]]
	#[func]
	#[allow(clippy::too_many_arguments)]
	fn hold(&self, p: Points, r: Turns, k: i64, at: Vector3, turn: Basis, now_at: Vector3, now: Basis, how: PackedFloat64Array, pole: Variant, rest_bend: Vector3) -> VarArray {
		let (k, h) = (k as usize, how.as_slice()); let (5, Some(mut q)) = (h.len(), self.load(&p, &r, k)) else { return varray![] }; let toward = pole.try_to::<Vector3>().ok().map(V::of);
		let ask = Ask { margin: 0.0, comfort: h[2] != 0.0, w: h[0], toward }; let pin = if h[1] == 1.0 { Pin::Palm } else if h[1] == 2.0 { Pin::Wrist } else { Pin::None };
		let way = if h[4] == 2.0 { arm::Elbow::At(toward.unwrap_or(ZERO)) } else if h[4] == 1.0 { arm::Elbow::Ask(&ask) } else { arm::Elbow::Plane };
		let got = arm::hold(&self.rig, &mut q, k, &Palm { pos: V::of(at), r: B::of(turn) }, &Palm { pos: V::of(now_at), r: B::of(now) }, pin, way, h[0], V::of(rest_bend), h[3] as i64); varray![&self.store(&q, p, r, k), &PackedFloat64Array::from(got)]
	}

	/// socket_grip.gd's pick: [the palm frame, its roll in radians, its tilt in degrees]
	#[func]
	#[allow(clippy::too_many_arguments)]
	fn pick(&self, p: Points, r: Turns, k: i64, point: Vector3, now_at: Vector3, now: Basis, base: Basis, rolls: bool, tilts: bool) -> VarArray {
		let Some(q) = self.load(&p, &r, k as usize) else { return varray![] }; let (b, roll, tilt) = arm::pick(&self.rig, &q, k as usize, V::of(point), &Palm { pos: V::of(now_at), r: B::of(now) }, &B::of(base), rolls, tilts); varray![b.to(), roll, tilt]
	}

	/// The elbow turned about the shoulder-wrist line, and the wrist that leaves clamped where `clamp` says so: P
	#[func]
	fn turn(&self, p: Points, r: Turns, k: i64, deg: f64, clamp: bool) -> Points {
		let k = k as usize; let Some(mut q) = self.load(&p, &r, k) else { return p }; q.swivel_elbow(&self.rig, k, deg); if clamp { arm::clamp_wrist(&self.rig, &mut q, k); } self.store(&q, p, r, k)
	}

	/// finger_close.gd's close_on_shape. shapes: 18 numbers each, kind (0 box, 1 sphere, 2 cylinder), r, h, half, pos and the three columns of its turn; the first `held`
	/// are what the hand holds. Which of index, middle, ring, little finger and thumb reached it: [P, [0 or 1, ...]]
	#[func]
	#[allow(clippy::too_many_arguments)]
	fn close(&self, p: Points, r: Turns, k: i64, shapes: PackedFloat64Array, held: i64, weight: f64, preset: Variant, hand: f64) -> VarArray {
		let all: Vec<Shape> = shapes.as_slice().chunks_exact(18).map(|x| { let v = |i: usize| V::new(x[i], x[i + 1], x[i + 2]); Shape { kind: x[0] as u8, r: x[1], h: x[2], half: v(3), pos: v(6), turn: B::cols(v(9), v(12), v(15)) } }).collect();
		let (k, held) = (k as usize, held as usize); let (Some(mut q), Some(fist)) = (self.load(&p, &r, k), self.rig.presets.get("fist").and_then(|p| p.curl)) else { return varray![] }; if held == 0 || held > all.len() { return varray![]; }
		let touched = Closing { rig: &self.rig, k, all: &all, held, weight, curl: &shares(&weights(&preset)), fist, hand }.run(&mut q); varray![&self.store(&q, p, r, k), &PackedByteArray::from(touched.map(|t| t as u8))]
	}

	/// arm_orient.gd's swivel. goal and wrist in 64 bits; how: [margin, comfort, weight]. [pole, [twist, flex, dev, cost, miss, down, the elbow in 64 bits], elbow]
	#[func]
	#[allow(clippy::too_many_arguments)]
	fn swivel(&self, p: Points, r: Turns, k: i64, goal: PackedFloat64Array, wrist: PackedFloat64Array, plane: Vector3, rest_bend: Vector3, how: PackedFloat64Array, toward: Variant) -> VarArray {
		let (g, w, h) = (goal.as_slice(), wrist.as_slice(), how.as_slice()); let (9, 3, 3, Some(q)) = (g.len(), w.len(), h.len(), self.load(&p, &r, k as usize)) else { return varray![] };
		let ask = Ask { margin: h[0], comfort: h[1] != 0.0, w: h[2], toward: toward.try_to::<Vector3>().ok().map(V::of) }; let mut m = [0.0; 9]; m.copy_from_slice(g);
		let a = arm::swivel(&self.rig, &q, k as usize, &m, [w[0], w[1], w[2]], V::of(plane), V::of(rest_bend), &ask); let e = a.elbow64; varray![a.pole.to(), &PackedFloat64Array::from([a.need[0], a.need[1], a.need[2], a.cost, a.miss, a.down, e[0], e[1], e[2]]), a.elbow.to()]
	}
}

#[godot_api(secondary)]
impl ClayNative {
	/// The compiled rig of a skeleton.gd, or null for one the compiled part does not foresee (that one is posed in GDScript). tables: limbs.gd's finger presets.
	#[func]
	fn rig(&self, index: VarDictionary, subtree: Array<PackedInt32Array>, rest_p: Points, rest_r: Turns, rest64: VarArray, markers: bool, tables: VarArray) -> Option<Gd<ClayNativeRig>> { build(&index, &subtree, &rest_p, &rest_r, &rest64, markers, &tables).map(|rig| Gd::from_object(ClayNativeRig { rig, names: names() })) }
}
