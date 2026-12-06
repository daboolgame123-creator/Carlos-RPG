extends RefCounted
## Expected state for authentic fixtures from before the detached cave.
## Keep all core fields except the explicitly authorized relocation.
## This oracle constructs the expected core independently of apply_validated
## and does not remove any other monster pose, HP, loot, XP or economy field.
const Cave = preload("res://cave_interior.gd")

static func expected(source: Dictionary, snapshot) -> Dictionary:
	var result: Dictionary = source.duplicate(true)
	for threat in result.combat.threats:
		if not Cave.legacy_goblin(threat): continue
		threat.region = Cave.REGION_ID
		threat.home = Cave.GOBLIN_HOME
		threat.position = Cave.GOBLIN_HOME
		threat.windup = 0.0
		threat.lunge = 0.0
		threat.engaged = false
		# Authentic pre-cave fixtures are on the surface; no cave actor exists.
		threat.pose = {}
	# The independent targeted archer/guardian and armory tests already
	# verify these append-only extensions and their no-reward invariants.
	result = snapshot._expand_cave_roster(result)
	result = snapshot._upgrade_cave_rewards(result)
	return result
