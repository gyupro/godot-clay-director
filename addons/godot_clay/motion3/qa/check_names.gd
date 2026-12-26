extends RefCounted
## Unnamed checks get a name from their place in the spec ("contacts[0]"), so their QA groups say which check failed.
## Ported from CozyClay 3.3.10 src/motion3/qa/check-names.js (AGPL-3.0-or-later).

const NAMED := ["contacts", "orient", "below", "clearance", "appear"]

static func _unnamed(e: Variant) -> bool: return e is Dictionary and not e.has("name")

## A copy of spec whose unnamed checks are named, or spec itself when there are none.
static func name_checks(spec: Dictionary) -> Dictionary:
	var c: Variant = spec.get("checks")
	if not c is Dictionary or not NAMED.any(func(k: String) -> bool: return c.get(k) is Array and c[k].any(_unnamed)): return spec
	var out := spec.duplicate(); var checks: Dictionary = c.duplicate(); out.checks = checks
	for k: String in NAMED:
		if not c.get(k) is Array: continue
		var list: Array = c[k].duplicate(); checks[k] = list
		for i in list.size(): if _unnamed(list[i]): list[i] = list[i].duplicate(); list[i].name = "%s[%d]" % [k, i]
	return out
