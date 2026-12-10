extends RefCounted

## Guild encounters share the exact monster health and finite loot used by the
## player's combat. Claims only select which AI advances that monster this frame.
const Combat = preload("res://combat.gd")
var _combat: Combat

func configure(combat: Combat) -> void:
	_combat = combat

func threat_ids() -> Array:
	var ids: Array = []
	for threat in _combat.threats:
		ids.append(threat.id)
	return ids

func snapshot_threat(id: StringName) -> Dictionary:
	var threat := _find(id)
	if threat.is_empty():
		return {}
	var actor: Variant = threat.actor
	return {"id": id, "kind": threat.kind, "region": threat.region, "home": threat.home,
		"position": actor.position if is_instance_valid(actor) else threat.position,
		"hp": actor.hp if is_instance_valid(actor) else threat.hp,
		"profile": Combat.SPECIES[threat.kind], "cooldown": threat.cooldown,
		"windup": threat.windup, "aim": threat.aim, "claimed_by": _combat.road_claims.get(id, 0)}

func claim_threat(id: StringName, owner: int) -> bool:
	var current := snapshot_threat(id)
	if current.is_empty() or current.hp <= 0:
		return false
	# Road AI is intentionally bounded to the original home map.
	# Never claim a visiting creature and clamp it across a map edge.
	if Combat.position_region(current.region,current.position)!=current.region:
		return false
	if _combat.road_claims.has(id) and _combat.road_claims[id] != owner:
		return false
	_combat.road_claims[id] = owner
	_combat.ranged_alerts.erase(id)
	_combat.pursuit_memory.erase(id)
	_combat.clear_hammer_stun(id)
	_combat.clear_spear_bleed(id)
	# The road owner takes over synchronously, possibly before another
	# combat tick or save. Player-only interruption must not follow it.
	_combat.goblin_poise.clear(id)
	_combat.goblin_decisions.erase(id)
	var threat:=_find(id)
	_combat.clear_heavy_pursuit(threat)
	if Combat.GoblinTactics.is_melee_kind(threat.kind) and is_instance_valid(threat.actor):
		threat.actor.show_stagger(0.0)
	return true

func apply_road_damage(id: StringName, amount: int, source: Vector2) -> bool:
	var threat := _find(id)
	if threat.is_empty() or not _combat.road_claims.has(id) or amount <= 0 or amount > 32 or not source.is_finite():
		return false
	var current := snapshot_threat(id)
	if current.hp <= 0 or source.distance_to(current.position) > 256.0:
		return false
	var actor: Variant = threat.actor
	if is_instance_valid(actor):
		if _combat._blocked(source, actor.position):
			return false
	return _combat.damage_threat(threat, actor, amount, &"", source)

func hurt_player(amount: int) -> void:
	if amount > 0 and amount <= 32 and _combat.player.hp > 0:
		_combat.player.hurt(amount)
		_combat.inventory_changed.emit()

# Preserve the legacy adapter method for callers without a known source.
# Real road impacts now report the actual damage to the guild's HP cache.
func hurt_player_from(amount: int, source: Vector2) -> int:
	if amount<=0 or amount>32 or not source.is_finite(): return 0
	var dealt := _combat.receive_player_hit(amount,source-_combat.player.global_position)
	_combat.inventory_changed.emit()
	return dealt

func terrain_blocked(from: Vector2, to: Vector2) -> bool:
	var game: Node = _combat.get_parent()
	# Unloaded-road geometry has already been verified by the route probes.
	# A rendering gate must never become a wall in an offscreen encounter.
	if game != null and game.get("stream") != null:
		var first: Resource = game.stream.region_at(from)
		var last: Resource = game.stream.region_at(to)
		if not game.stream.loaded.has(first.id) or not game.stream.loaded.has(last.id):
			return false
	return _combat._blocked(from, to)

func sync_road_state(id: StringName, state: Dictionary) -> void:
	var threat := _find(id)
	if threat.is_empty() or not _combat.road_claims.has(id):
		return
	_combat.clear_heavy_pursuit(threat)
	for key in ["position", "cooldown", "windup", "aim", "engaged"]:
		if state.has(key):
			threat[key] = state[key]
	# Road combat owns this threat while claimed and continues using its
	# original quick profile. Do not leak a player-facing heavy mode into it.
	if Combat.GoblinTactics.is_melee_kind(threat.kind):
		threat.step_clock=0.0
		threat.lunge=0.0
	var actor: Variant = threat.actor
	if not is_instance_valid(actor):
		return
	if Combat.GoblinTactics.is_melee_kind(threat.kind):
		actor.show_guard(false)
		actor.show_evade(-1.0)
	var movement: Vector2 = threat.position - actor.position
	var was_moving: bool = actor.moving
	actor.position = threat.position
	actor.moving = movement.length_squared() > 0.001
	if actor.moving:
		actor.facing = movement.normalized()
		actor.stride = fposmod(actor.stride + movement.length(), 24.0)
	elif was_moving:
		actor.stride = 0.0
	if threat.aim.length_squared() > 0.001:
		actor.facing = threat.aim
	actor.flash = maxf(0, actor.flash - 1.0 / 60.0)
	actor.swing = maxf(0, actor.swing - 1.0 / 60.0)
	var profile: Dictionary = Combat.SPECIES[threat.kind]
	actor.warning_range=profile.reach
	actor.warning_cone=profile.cone
	actor.show_warning(threat.windup, profile.tell, threat.aim)
	if actor.moving or was_moving or actor.flash > 0 or threat.windup > 0:
		actor.queue_redraw()

func release_threat(id: StringName) -> void:
	_combat.ranged_alerts.erase(id)
	_combat.pursuit_memory.erase(id)
	_combat.road_claims.erase(id)
	_combat.clear_hammer_stun(id)
	_combat.clear_spear_bleed(id)
	_combat.goblin_poise.clear(id)
	_combat.goblin_decisions.erase(id)
	var threat := _find(id)
	if not threat.is_empty():
		_combat.clear_heavy_pursuit(threat)
		threat.windup = 0.0
		threat.lunge = 0.0
		threat.engaged = false
		if is_instance_valid(threat.actor):
			if Combat.GoblinTactics.is_melee_kind(threat.kind):
				threat.actor.show_guard(false)
				threat.actor.show_evade(-1.0)
				threat.actor.show_stagger(0.0)
			threat.actor.show_warning(0, 1, threat.aim)

func _find(id: StringName) -> Dictionary:
	for threat in _combat.threats:
		if threat.id == id:
			return threat
	return {}
