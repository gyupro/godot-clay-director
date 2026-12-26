extends RefCounted
## The bodies a motion can be compiled for, by character model id: rigs/index.gd (shipped rigs, other sizes, imported ones) under the name the people of
## this engine load it by.   License: AGPL-3.0-or-later (godot_clay).

const Index := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const DIR := Index.DIR
const SHIPPED := Index.BUILT_IN

## The skeleton for a model id, or null for a body motion3 cannot drive. It keeps caches: motions compiled side by side on threads need
## a skeleton of their own each (Index.new_skeleton).
static func skeleton_for(model: String) -> Sk: return Index.skeleton_for(model)
## The skeleton a take plays on, also when it was read from a file; or null.
static func skeleton_of(take: Dictionary) -> Sk: return Index.skeleton_of(take)
