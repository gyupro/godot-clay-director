//! The slowest calculations of godot_clay's movement engine. The scripts under addons/godot_clay/motion3, swing/swing.gd and look/sculpt_detail.gd say the same in GDScript and run where this library is
//! missing: whoever changes one changes the other, and tests/motion3/test_native.gd, tests/test_swing.gd and tests/test_detail.gd hold them together to the last bit.
//! License: AGPL-3.0-or-later (godot_clay); parts after CozyClay 3.3.10 native/pose-rs (AGPL-3.0-or-later).
use godot::prelude::*;

mod arm;
mod close;
mod curves;
mod detail;
mod limb;
mod num;
mod picture;
mod pose;
mod swing;
mod touch;

struct ClayRs;

#[gdextension]
unsafe impl ExtensionLibrary for ClayRs {}

/// What addons/godot_clay/native/native.gd hands out as core().
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
struct ClayNative {}

#[godot_api]
impl ClayNative {
	#[func]
	fn version(&self) -> i64 { 3 }

	/// num.rs on one pair of numbers, for the test: [hyp, at2, sn, cs, tn, ex, pw]
	#[func]
	fn num_probe(&self, x: f64, y: f64) -> PackedFloat64Array { PackedFloat64Array::from([num::hyp(x, y), num::at2(y, x), num::sn(x), num::cs(x), num::tn(x), num::ex(y), num::pw(x.abs(), y)]) }

	/// Lumps on a clay surface, look/sculpt_detail.gd: detail.rs says what goes in; [positions, normals] or nothing
	#[func]
	fn detail(&self, corners: PackedVector3Array, say: PackedFloat64Array, seed: i64) -> VarArray { match detail::apply(corners.as_slice(), say.as_slice(), seed) { Some((p, n)) => varray![&PackedVector3Array::from(p), &PackedVector3Array::from(n)], None => varray![] } }

	/// The 32-bit part: a * v, v * a, a * b by columns, v / k, normalized, [length, dot]
	#[func]
	fn basis_probe(&self, a: Basis, b: Basis, v: Vector3, k: f64) -> VarArray { let (p, q, w) = (num::B::of(a), num::B::of(b), num::V::of(v)); varray![p.on(w).to(), p.back(w).to(), p.times(&q).to(), w.div(k).to(), w.normalized().to(), w.length(), w.dot(p.on(w)), w.cross(p.on(w)).to(), p.transposed().to()] }
}
