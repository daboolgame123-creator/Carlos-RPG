extends SceneTree
const CaveMigrationContract = preload("res://test_cave_migration_contract.gd")
const Codec = preload("res://save_codec.gd")
const Feedback = preload("res://operation_feedback.gd")
const HealthRecovery = preload("res://recovery.gd")
const RecoveryStore = preload("res://save_store.gd")
var _checks := 0
var _errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _game():
	var game = load("res://game.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	return game

func _run() -> void:
	await _archer()
	await _swords_and_numbers()
	await _recovery()
	await _repeated_injury()
	await _feedback()
	await _legacy("res://../engineering/evidence/godot06e/legacy06d.carlos")
	if "--owner-copies" in OS.get_cmdline_user_args():
		for name in ["world.carlos", "world.backup.carlos"]:
			await _legacy("res://../.test-preserved-06e/" + name)
	if _errors.is_empty(): print("CARLOS_COMBAT_REPAIRS PASS checks=%d" % _checks)
	else:
		for error in _errors: printerr(error)
	quit(0 if _errors.is_empty() else 1)

func _archer() -> void:
	var game = _game()
	game.lifecycle.advance(game.clock.hours, game.player.position)
	game.stream.ensure_region(&"forest")
	await physics_frame
	await physics_frame
	var archer: Dictionary = game.combat.extra_threats[0]
	var arena: Vector2 = archer.home + Vector2(0, -80)
	for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		archer.actor.position = arena
		game.player.position = arena + direction * 120.0
		archer.windup = 0.0
		archer.cooldown = 0.0
		game.combat._tick_threat(archer, archer.actor, 1.0 / 60.0)
		_expect(archer.windup > 0.0 and archer.aim.dot(direction) > 0.99 and archer.actor.facing.dot(direction) > 0.99, "archer fresh aim in every quadrant")
		game.player.position = arena - direction * 100.0
		for frame in 34: game.combat._tick_threat(archer, archer.actor, 1.0 / 60.0)
		_expect(not game.combat.enemy_shots.is_empty() and game.combat.enemy_shots[-1].direction.dot(direction) > 0.99, "archer homed after windup instead of preserving dodge")
		game.combat.enemy_shots.clear()
	# Retreat faces the target, including when the player has just crossed behind.
	archer.actor.position = archer.home
	archer.windup = 0.0
	archer.cooldown = 1.0
	game.player.position = archer.home + Vector2(0, -45)
	game.combat._tick_threat(archer, archer.actor, 1.0 / 60.0)
	_expect(archer.actor.facing.dot(Vector2.UP) > 0.99 and archer.actor.position.y > archer.home.y, "retreat faces away from player")
	# Put a real body behind the archer; it must shoot with a full, dodgeable tell.
	archer.actor.position = archer.home
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	wall.position = archer.home + Vector2(0, 11)
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(50, 4)
	shape.shape = rect
	wall.add_child(shape)
	game.add_child(wall)
	await physics_frame
	await physics_frame
	archer.cooldown = 0.0
	game.combat._tick_threat(archer, archer.actor, 1.0 / 60.0)
	_expect(is_equal_approx(archer.windup, 0.55) and archer.actor._warn_aim.dot(Vector2.UP) > 0.99, "cornered archer cannot act/readable aim missing")
	game.player.position = archer.home + Vector2(55, 0)
	var hp: int = game.player.hp
	for frame in 110:
		if frame < 34: game.combat._tick_threat(archer, archer.actor, 1.0 / 60.0)
		game.combat._step_enemy_shots(1.0 / 60.0)
	_expect(game.player.hp == hp and game.combat.enemy_shots.is_empty(), "cornered archer tell could not be dodged")
	game.queue_free()
	await process_frame

func _swords_and_numbers() -> void:
	var profiles := []
	for item in [&"starter_sword", &"oak_sword"]:
		var game = _game()
		game.player.position = Vector2(354, 274)
		game.residents[&"salma"].unbind()
		game.residents[&"salma"].position = Vector2(354, 274)
		if item == &"oak_sword": _expect(game.armory.buy(item, &"oak"), "long sword authentic purchase")
		_expect(game.combat.equip(item), "sword equip")
		game.stream.ensure_region(&"forest")
		await physics_frame
		await physics_frame
		var wolf: Dictionary = game.combat.threats[0]
		game.player.position = wolf.home - Vector2(43, 0)
		# Keep target position fixed across the new windup/contact, not just the old instant hit.
		game.combat.road_claims[wolf.id] = 1
		game.combat.attack(Vector2.RIGHT)
		_expect(wolf.hp == 6, "damage before sword contact")
		var profile: Dictionary = game.combat.weapon_profile(&"sword")
		var energy: float=game.combat.resources.state.stamina
		game.combat.attack(Vector2.RIGHT)
		_expect(game.combat.resources.state.stamina==energy and wolf.hp==6, "same-frame cooldown bypass")
		for frame in 7: game.combat.tick(1.0 / 60.0)
		_expect(wolf.hp == (6 if item == &"starter_sword" else 3), "actual sword range/damage at 43 pixels")
		game.player.position = wolf.home - Vector2(30, 0)
		for frame in 13: game.combat.tick(1.0 / 60.0)
		game.combat.attack(Vector2.RIGHT)
		if item == &"oak_sword":
			_expect(game.combat.resources.state.stamina==energy and game.combat.sword_combo.state.move==1 and wolf.hp==3, "long sword started before 0.44 seconds")
			for frame in 7: game.combat.tick(1.0 / 60.0)
			_expect(game.combat.sword_combo.state.move==2 and game.combat.resources.state.stamina==energy-8.0 and wolf.hp==3, "long sword buffered stroke did not commit at recovery")
			for frame in 10: game.combat.tick(1.0 / 60.0)
			_expect(wolf.hp==0, "long sword second contact failed")
		else:
			_expect(game.combat.sword_combo.state.move==1 and game.combat.resources.state.stamina==energy-8.0 and wolf.hp==6, "basic sword not ready at 0.333 seconds")
			for frame in 5: game.combat.tick(1.0 / 60.0)
			_expect(wolf.hp==4, "basic sword contact failed")
			game.combat.damage_threat(wolf, wolf.actor, 99, &"sword")
		var popup = wolf.actor.damage_numbers
		_expect(popup != null and popup.entries.size() == 2 and popup.entries[-1].amount == (4 if item == &"starter_sword" else 3), "actual damage numbers duplicated or overkill displayed")
		game.combat.damage_threat(wolf, wolf.actor, 99, &"sword")
		_expect(popup.entries.size() == 2, "corpse damage number")
		_expect(game.player.strike_reach == profile.range, "sword arc ignores physical reach")
		profiles.append({"profile": profile, "length": game.combat._effect.sword_length()})
		game.player.hurt(99)
		_expect(game.player.damage_numbers.entries.size() == 1 and game.player.damage_numbers.entries[0].amount == 8, "incoming actual damage overkill")
		game.player.hurt(1)
		_expect(game.player.damage_numbers.entries.size() == 1, "dead player number repeated")
		popup._process(1.0)
		_expect(popup.entries.is_empty() and not popup.is_processing(), "damage display unbounded lifetime")
		game.queue_free()
		await process_frame
	_expect(profiles[1].profile.range > profiles[0].profile.range and profiles[1].profile.damage > profiles[0].profile.damage \
		and profiles[1].profile.cooldown > profiles[0].profile.cooldown and profiles[1].length > profiles[0].length, "same mastery physical sword differences")
	var armor_game = _game()
	armor_game.lifecycle.advance(armor_game.clock.hours, armor_game.player.position)
	armor_game.stream.ensure_region(&"hollow")
	var armor: Dictionary = armor_game.combat.extra_threats[1]
	armor.actor.facing = Vector2.UP
	armor_game.combat.damage_threat(armor, armor.actor, 3, &"sword", armor.home + Vector2(0, -25))
	_expect(armor.actor.damage_numbers.entries[0].amount == 2, "armor number shows hypothetical damage")
	armor_game.queue_free()
	await process_frame

func _recovery() -> void:
	var samples := []
	for rate in [1, 2, 4]:
		var game = _game()
		game.clock.rate = rate
		game.player.hurt(3)
		for frame in 299: game._physics_process(1.0 / 60.0)
		_expect(game.player.hp == 5, "recovery before real 5 seconds at x%d" % rate)
		game._physics_process(1.0 / 60.0)
		_expect(game.player.hp == 6, "first recovery not at real 5 seconds at x%d" % rate)
		var saved: Dictionary = game._snapshot.capture(game)
		_expect(game._snapshot.validate(saved).ok, "recovery save invalid")
		var next = _game()
		_expect(next._snapshot.apply_validated(next, saved).ok and next.player.hp == 6 and next.recovery.state == game.recovery.state, "reload granted health or reset recovery")
		for frame in 74: next._physics_process(1.0 / 60.0)
		_expect(next.player.hp == 6, "reload made next point early")
		next._physics_process(1.0 / 60.0)
		_expect(next.player.hp == 7, "reload lost partial real timer")
		var quiet: Dictionary = next.recovery.state.duplicate()
		next._open_session_menu()
		for frame in 1200: next._physics_process(1.0 / 60.0)
		_expect(next.player.hp == 7 and next.recovery.state == quiet, "menu advances recovery")
		next._resume_session()
		next.combat.attack(Vector2.RIGHT)
		_expect(next.recovery.state.quiet == 0.0 and next.recovery.state.elapsed == 0.0, "air swing failed to interrupt quiet timer")
		next.player.hurt(1)
		_expect(next.recovery.state.quiet == 0.0, "incoming damage failed to reset recovery")
		for frame in 1200: next.recovery.advance(next.player, 1.0 / 60.0, true)
		_expect(next.player.hp == 6 and next.recovery.state.quiet == 0.0, "active combat recovers hp")
		var corrupt := saved.duplicate(true)
		corrupt.extensions[&"recovery"].elapsed = 1.25
		_expect(not game._snapshot.validate(corrupt).ok, "invalid recovery timer accepted")
		samples.append(game.player.hp)
		game.queue_free()
		next.queue_free()
		await process_frame
	_expect(samples[0] == samples[1] and samples[0] == samples[2], "world acceleration accelerated recovery")

func _repeated_injury() -> void:
	var game = _game()
	game.player.hurt(3)
	for frame in 240: game._physics_process(1.0 / 60.0)
	_expect(game.player.hp == 5 and is_equal_approx(game.recovery.state.quiet,4.0),"first injury quiet time")
	game.player.hurt(1)
	_expect(game.player.hp == 4 and game.recovery.state.quiet == 0.0,"second injury did not reset waiting")
	for frame in 299: game._physics_process(1.0 / 60.0)
	_expect(game.player.hp == 4,"second injury inherited prior wait")
	game._physics_process(1.0 / 60.0)
	_expect(game.player.hp == 5,"first heal after latest hit")
	for frame in 60: game._physics_process(1.0 / 60.0)
	game.player.hurt(2)
	_expect(game.player.hp == 3 and not game.recovery.state.started and game.recovery.state.elapsed == 0.0,"damage during recovery did not restart delay")
	for frame in 120: game._physics_process(1.0 / 60.0)
	var saved: Dictionary = game._snapshot.capture(game)
	var store = RecoveryStore.new(game._snapshot.validate,"user://saves/tests/recovery-08d6")
	var written: Dictionary = store.write(saved)
	var read: Dictionary = store.read()
	_expect(written.ok and read.ok and read.get("state",{}) == saved,"waiting health timer disk roundtrip")
	if not read.ok:
		game.queue_free(); await process_frame; return
	var restored = _game()
	_expect(restored._snapshot.apply_validated(restored,read.state).ok and restored.player.hp == 3 and restored.recovery.state == game.recovery.state,"restore waiting without free healing")
	for frame in 179: restored._physics_process(1.0 / 60.0)
	_expect(restored.player.hp == 3,"resumed waiting healed early")
	restored._physics_process(1.0 / 60.0)
	_expect(restored.player.hp == 4,"resumed waiting lost remaining delay")
	for frame in 300: restored._physics_process(1.0 / 60.0)
	_expect(restored.player.hp == 8,"four further points at 1.25 seconds each")
	var legacy: Dictionary = saved.duplicate(true)
	legacy.extensions[&"recovery"] = {"version":2,"quiet":5.0,"elapsed":2.0,"started":true}
	var source: Dictionary = legacy.duplicate(true)
	_expect(game._snapshot.validate(legacy).ok,"legacy v2 recovery rejected")
	_expect(restored._snapshot.apply_validated(restored,legacy).ok and restored.player.hp == legacy.player.hp and legacy == source,"v2 recovery migration altered health or source")
	_expect(restored.recovery.state.version == 3 and is_equal_approx(restored.recovery.state.elapsed,0.625),"v2 fractional progress not preserved")
	_expect(HealthRecovery.validate(restored.recovery.state),"migrated recovery timer invalid")
	var v1: Dictionary = {"version":1,"quiet":8.0,"elapsed":9.5}
	_expect(HealthRecovery.validate(v1) and HealthRecovery.upgrade_save(v1) == HealthRecovery.new().state,"v1 migration granted old timer credit")
	game.queue_free(); restored.queue_free(); await process_frame
	print("CARLOS_HEALTH_RECOVERY_08D6 delay=5 interval=1.25 repeat_reset=true disk_roundtrip=true")

func _feedback() -> void:
	var game = _game()
	game._toggle_equipment()
	game.hud._toast_card.hide()
	var button: Button = game.equipment._buy_button
	Feedback.button(button, &"funds")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	button.gui_input.emit(click)
	_expect(game.hud._toast_card.visible and game.hud._toast.text == Feedback.message(&"funds"), "disabled attempt did not show immediate reason")
	_expect(game.hud._toast_card.get_parent().get_parent().layer > game.equipment.layer, "feedback hidden below modal")
	game.hud._toast_card.hide()
	game.combat.equip(&"oak_spear")
	_expect(game.hud._toast_card.visible and game.hud._toast.text == Feedback.message(&"not_owned"), "model rejection delayed")
	# Deliver a real GUI click to a disabled control, not only its callback.
	game.hud._toast_card.hide()
	button.disabled = true
	root.warp_mouse(button.get_global_rect().get_center())
	click.position = button.get_global_rect().get_center()
	root.push_input(click, true)
	_expect(game.hud._toast_card.visible, "physical disabled click ignored")
	game.queue_free()
	await process_frame

func _legacy(path: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(path)
	var decoded := Codec.decode(bytes)
	_expect(decoded.ok, "legacy decode: " + path)
	if not decoded.ok: return
	var game = _game()
	var result: Dictionary = game._snapshot.apply_validated(game, decoded.state)
	_expect(result.ok, "legacy restore: " + result.error)
	if result.ok:
		var current: Dictionary = game._snapshot.capture(game)
		# Region cache membership is presentation only. Owner saves may contain
		# poses from a formerly loaded neighbor which the new stream now unloads.
		var expected: Dictionary = CaveMigrationContract.expected(decoded.state,game._snapshot)
		if expected.extensions.has(&"recovery"): expected.extensions[&"recovery"] = preload("res://recovery.gd").upgrade_save(expected.extensions[&"recovery"])
		if expected.extensions.has(&"mount"): expected.extensions[&"mount"] = preload("res://mount.gd").upgrade_save(expected.extensions[&"mount"])
		for state in [current, expected]:
			for threat in state.combat.threats: threat.pose = {}
			if state.extensions.has(&"lifecycle"):
				for threat in state.extensions[&"lifecycle"].extra: threat.pose = {}
		for field in decoded.state:
			if field != "extensions": _expect(current[field] == expected[field], "legacy core changed: " + _diff(expected[field], current[field], field))
		for key in decoded.state.extensions:
			_expect(current.extensions[key] == expected.extensions[key], "legacy progress changed: " + _diff(expected.extensions[key], current.extensions[key], str(key)))
		var recovery: Dictionary = preload("res://recovery.gd").upgrade_save(decoded.state.extensions.get(&"recovery",preload("res://recovery.gd").new().state))
		_expect(game.recovery.state == recovery, "retroactive recovery")
		current = game._snapshot.capture(game)
		for attempt in 2:
			var next = _game()
			_expect(next._snapshot.apply_validated(next, current).ok and next._snapshot.capture(next) == current, "repeated load changed reward/timer")
			next.queue_free()
			await process_frame
	_expect(FileAccess.get_file_as_bytes(path) == bytes, "legacy source was written")
	game.queue_free()
	await process_frame

func _expect(ok: bool, message: String) -> void:
	_checks += 1
	if not ok: _errors.append(message)

func _diff(a: Variant, b: Variant, path: String) -> String:
	if a is Dictionary and b is Dictionary:
		for key in a:
			if not b.has(key): return path + "/missing:" + str(key)
			if a[key] != b[key]: return _diff(a[key], b[key], path + "/" + str(key))
	elif a is Array and b is Array:
		if a.size() != b.size(): return path + "/size"
		for index in a.size():
			if a[index] != b[index]: return _diff(a[index], b[index], path + "/" + str(index))
	return "%s [%s => %s]" % [path, str(a), str(b)]
