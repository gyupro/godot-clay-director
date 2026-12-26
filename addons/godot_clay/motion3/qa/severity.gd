extends RefCounted
## How bad a group of QA issues is: its count weighted by how far the worst one is past its limit, at most 4 times.
## Ported from CozyClay 3.3.10 src/motion3/qa/severity.js (AGPL-3.0-or-later).
## An issue is {kind, msg, frame, value, limit}; a group {kind, subject, count, worst, worstFrame, first, last, limit, excess, severity}.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
## Kinds whose value must stay above the limit (a cosine, a drop, a clearance).
const LOW_IS_BAD := ["ORIENT", "BELOW", "CLEARANCE"]
## A measurement in a subject: a free-standing number or a frame. Digits that are part of a name stay.
static var _measure := RegEx.create_from_string("(?<![\\w\\-.\\[])[-+]?\\d+(\\.\\d+)?|\\bf\\d+\\b")

static func issue(kind: String, msg: String, frame: int, value: float, limit: float) -> Dictionary:
	return {"kind": kind, "msg": msg, "frame": frame, "value": JS.round_to(value, 4), "limit": limit}

## Appends issues to `out` as push(kind, msg, frame, value, limit).
static func pusher(out: Array) -> Callable:
	return func(kind: String, msg: String, frame: int, value: float, limit: float) -> void: out.append(issue(kind, msg, frame, value, limit))

static func excess_of(g: Dictionary) -> float: return maxf(0.0, g.limit - g.worst if g.kind in LOW_IS_BAD else g.worst - g.limit)
static func weight_of(g: Dictionary) -> float: return g.count * (1.0 + minf(3.0, excess_of(g) / maxf(absf(g.limit), 0.01)))
static func severity_of(g: Dictionary) -> float: return JS.round_to(weight_of(g), 2)

## Kind and subject with every measurement a "#", so one problem at many frames is one group; a "<name>: " head stays whole.
static func group_key(kind: String, subject: String) -> String:
	var cut := subject.find(": "); var head := subject.left(cut + 2) if cut >= 0 else ""; var rest := subject.substr(head.length()); var out := kind + " " + head; var at := 0
	for hit in _measure.search_all(rest): out += rest.substr(at, hit.get_start() - at) + ("f#" if hit.get_string().begins_with("f") else "#"); at = hit.get_end()
	return out + rest.substr(at)
static func key_of(g: Dictionary) -> String: return group_key(g.kind, g.subject)

## Adds excess and severity and orders the groups: goals first, then severity, then count; ties keep their order.
static func rank_groups(groups: Array) -> Array:
	var rows := []
	for i in groups.size(): var g: Dictionary = groups[i]; g.excess = JS.round_to(excess_of(g), 4); g.severity = severity_of(g); rows.append([0.0 if g.kind == "GOAL" else 1.0, -g.severity, -float(g.count), float(i)])
	rows.sort()
	return rows.map(func(r: Array) -> Dictionary: return groups[int(r[3])])

## Issues grouped by key, each with its count, worst value and frame range.
static func summarize(issues: Array) -> Array:
	var groups := {}
	for i: Dictionary in issues:
		var key := group_key(i.kind, i.msg); var g: Variant = groups.get(key)
		if g == null: g = {"kind": i.kind, "subject": i.msg, "count": 0, "worst": i.value, "worstFrame": i.frame, "first": i.frame, "last": i.frame, "limit": i.limit}; groups[key] = g
		g.count += 1; g.first = mini(g.first, i.frame); g.last = maxi(g.last, i.frame)
		if i.value < g.worst if i.kind in LOW_IS_BAD else i.value > g.worst: g.worst = i.value; g.worstFrame = i.frame; g.subject = i.msg
	return rank_groups(groups.values())
