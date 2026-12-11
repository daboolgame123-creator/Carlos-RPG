extends RefCounted
## Separate clock and policy; applying direct damage never implies a status.
## The shipped spear keeps its save format and original two-tick cadence.
const EPS:=0.000001
const RULES: Dictionary={
	&"bleed":{"duration":1.5,"interval":0.75,"damage":1,"speed":1.0},
	&"burn":{"duration":2.0,"interval":1.0,"damage":1,"speed":1.0},
	&"poison":{"duration":3.0,"interval":1.0,"damage":1,"speed":1.0},
	&"slow":{"duration":1.0,"interval":0.0,"damage":0,"speed":0.8},
}

static func ticks(kind: StringName,before: float,after: float) -> int:
	if not RULES.has(kind) or not is_finite(before) or not is_finite(after) or before<=after or after<0.0 or before>float(RULES[kind].duration)+EPS: return 0
	var rule: Dictionary=RULES[kind]
	if rule.interval<=0.0: return 0
	var count:=0
	for i in range(roundi(rule.duration/rule.interval)):
		var boundary: float=i*rule.interval
		if before>boundary+EPS and after<=boundary+EPS: count+=1
	return count
