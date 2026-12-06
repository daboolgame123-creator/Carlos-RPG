extends SceneTree
const Store = preload("res://save_store.gd")
const Codec = preload("res://save_codec.gd")
const Mount = preload("res://mount.gd")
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

func _market(game) -> void:
	game.player.position = Vector2(354, 274)
	game.residents[&"salma"].unbind()
	game.residents[&"salma"].position = Vector2(354, 274)

func _fund(game) -> void:
	# Test fixture transfers four existing copper, never creates it.
	game.trade.villages[&"oak"].merchant_copper -= 4
	game.trade.player[&"copper"] += 4

func _roundtrip(game, label: String) -> void:
	var saved: Dictionary = game._snapshot.capture(game)
	var checked: Dictionary = game._snapshot.validate(saved)
	_expect(checked.ok, label + " validation: " + checked.error)
	if not checked.ok: return
	var store := Store.new(game._snapshot.validate, "user://saves/tests/mount-%d/%s" % [Time.get_ticks_usec(), label])
	_expect(store.write(saved).ok, label + " disk write")
	for attempt in 2:
		var next = _game()
		var read: Dictionary = store.read()
		_expect(read.ok and next._snapshot.apply_validated(next, read.state).ok, label + " load")
		_expect(next._snapshot.capture(next) == saved and next.world_audit().valid, label + " changed world or duplicated purchase/rewards")
		_expect(next.player.mounted == saved.extensions[&"mount"].mounted, label + " mounted body not restored")
		next.queue_free()
		await process_frame

func _run() -> void:
	await _ownership()
	await _travel()
	await _restrictions()
	await _legacy()
	if _errors.is_empty(): print("CARLOS_MOUNT PASS checks=%d" % _checks)
	else:
		for error in _errors: printerr(error)
	quit(0 if _errors.is_empty() else 1)

func _ownership() -> void:
	var game = _game()
	_expect(game.mount.state.owner == &"oak" and not game.player.mounted and game.world_audit().horse.count == 1, "finite merchant horse genesis")
	var original: Dictionary = game._snapshot.capture(game)
	_expect(not game.mount.toggle() and game.mount.last_error == &"horse_not_owned", "unowned riding")
	_expect(not game.mount.buy() and game.mount.last_error == &"too_far" and game._snapshot.capture(game) == original, "remote purchase mutated state")
	_market(game)
	_expect(not game.mount.buy() and game.mount.last_error == &"funds", "unfunded horse minted money")
	_fund(game)
	game.clock.hours = 23.0
	_expect(not game.mount.buy() and game.mount.last_error == &"closed", "closed horse merchant")
	game.clock.hours = 7.7
	game.residents[&"salma"].position = Vector2(180, 350)
	_expect(not game.mount.buy() and game.mount.last_error == &"merchant_absent", "absent horse merchant")
	_market(game)
	var cash: int = game.trade.villages[&"oak"].merchant_copper
	var mastery: Dictionary = game.progression.state.duplicate(true)
	_expect(game.mount.buy() and game.trade.player[&"copper"] == 0 and game.trade.villages[&"oak"].merchant_copper == cash + Mount.PRICE, "horse title/cash not transferred atomically")
	_expect(game.economy.ledger[-1].kind == &"horse_buy" and game.mount.state.owner == &"player" and game.world_audit().valid, "horse transaction source/receipt/conservation")
	var bought: Dictionary = game._snapshot.capture(game)
	_expect(not game.mount.buy() and game._snapshot.capture(game) == bought, "duplicate horse purchase")
	_expect(game.progression.state == mastery, "horse purchase changed XP/mastery")
	await _roundtrip(game, "parked-bought")
	game.player.position = Mount.HOME + Vector2(-28, 0)
	await physics_frame
	await physics_frame
	_expect(game.mount.clear_at(Mount.HOME, 10.0), "opening horse inside terrain")
	_expect(game.mount.toggle() and game.player.mounted and not game.mount.view.visible and game.mount.view.collision_layer == 0, "riding did not replace parked body")
	_expect((game.player.get_child(0).shape as CircleShape2D).radius == 10.0, "mounted body did not gain clearance radius")
	await _roundtrip(game, "mounted")
	var anchor: Vector2 = game.player.position
	_expect(game.mount.toggle() and not game.player.mounted and game.mount.state.position == anchor and game.player.position.distance_to(anchor) <= 29, "dismount lost horse position/ownership")
	_expect((game.player.get_child(0).shape as CircleShape2D).radius == 7.0, "on-foot body not restored")
	await _roundtrip(game, "dismounted")
	game.player.position = Vector2(1000, 306)
	_expect(not game.mount.toggle() and game.mount.last_error == &"horse_far", "remote mounting teleported horse")
	for variant in [0,1,2,3,4,5]:
		var bad := bought.duplicate(true)
		match variant:
			0: bad.extensions[&"mount"].owner = &"free"
			1: bad.extensions[&"mount"].position = Vector2(99999, 99999)
			2: bad.extensions[&"mount"].mounted = true
			3: bad.extensions[&"mount"].version = 7
			4:
				bad.extensions[&"mount"].owner = &"oak"
				bad.extensions[&"mount"].position = Vector2(1000,306)
			5: bad.extensions[&"mount"].position = Vector2(NAN, 0)
		var before: Dictionary = game._snapshot.capture(game)
		_expect(not game._snapshot.apply_validated(game, bad).ok and game._snapshot.capture(game) == before, "malformed horse mutated live world")
	game.queue_free()
	await process_frame

func _ride_fixture(game) -> void:
	_market(game)
	_fund(game)
	_expect(game.mount.buy(), "travel purchase fixture")
	game.player.position = Mount.HOME + Vector2(-28, 0)
	_expect(game.mount.toggle(), "travel mount fixture")

func _travel() -> void:
	var samples := []
	for rate in [1,4]:
		var game = _game()
		_ride_fixture(game)
		game.player.position = Vector2(1000, 306)
		game.mount.sync()
		game.clock.rate = rate
		await physics_frame
		await physics_frame
		Input.action_press(&"move_right")
		for frame in 60: game._physics_process(1.0 / 60.0)
		Input.action_release(&"move_right")
		_expect(is_equal_approx(game.player.position.x, 1240.0), "mounted speed not 240 real pixels/sec")
		samples.append(game.player.position)
		# A real collider must stop the mounted circle, even at max speed.
		var wall := _wall(game, Vector2(1280,306), Vector2(6,160))
		await physics_frame
		await physics_frame
		Input.action_press(&"move_right")
		for frame in 60: game._physics_process(1.0 / 60.0)
		Input.action_release(&"move_right")
		_expect(game.player.position.x < 1268.0 and game.player.position.x > 1260.0 and game.mount.state.mounted, "horse crossed a terrain body")
		wall.queue_free()
		await physics_frame
		await physics_frame
		# Load the neighbor through the actual stream before crossing its gate.
		game.stream.update_position(Vector2(1510,306))
		# Headless fixed-fps frames can outrun the background IO thread. Wait
		# for the actual mount callback, preserving the production gate path.
		for attempt in 300:
			game.stream.update_position(Vector2(1510,306))
			if game.stream.loaded.has(&"forest"): break
			OS.delay_msec(2)
			await physics_frame
		game.player.position = Vector2(1500,306)
		game.mount.sync()
		await physics_frame
		await physics_frame
		Input.action_press(&"move_right")
		for frame in 30: game._physics_process(1.0 / 60.0)
		Input.action_release(&"move_right")
		_expect(game.player.position.x >= 1619.0 and game.current_region == &"forest", "mounted region crossing blocked or skipped")
		_expect(game.world_audit().valid and game.mount.state.position == game.player.position, "travel broke economy/horse position")
		await _roundtrip(game, "region-crossing-%d" % rate)
		# World border is real terrain; it remains solid while riding.
		game.player.position = Vector2(3055,306)
		game.mount.sync()
		await physics_frame
		await physics_frame
		Input.action_press(&"move_right")
		for frame in 30: game._physics_process(1.0 / 60.0)
		Input.action_release(&"move_right")
		_expect(game.player.position.x < 3072.0, "mounted player escaped world bounds")
		game.queue_free()
		await process_frame
	_expect(samples[0] == samples[1], "x4 accelerated horse movement")

func _restrictions() -> void:
	var game = _game()
	_ride_fixture(game)
	# Own each tested family through legacy custody + genuine finite sales.
	_market(game)
	game.armory.attach_legacy(&"sword")
	game.trade.player[&"copper"] += 11
	game.trade.villages[&"oak"].merchant_copper -= 11
	_expect(game.armory.buy(&"oak_spear", &"oak") and game.armory.buy(&"oak_dagger", &"oak"), "mounted family test real ownership")
	game.mount.sync()
	for family in [&"sword", &"axe", &"bow", &"spear", &"dagger"]:
		_expect(game.combat.equip(family), "mounted family equip fixture")
		var before: Dictionary = game._snapshot.capture(game)
		game.combat.attack(Vector2.RIGHT)
		_expect(game.combat.last_error == &"mounted_combat" and game.combat._attack_cooldown == 0.0 and game.combat._shots.is_empty(), "mounted attack permitted: " + str(family))
		_expect(game._snapshot.capture(game) == before, "refused mounted attack awarded XP or mutated state")
	game._begin_work(&"mine", false)
	_expect(game.economy.player_job.is_empty() and game.hud._toast.text.contains("الحصان"), "mounted work allowed")
	# Enclose all landing spots without moving the mounted body through a wall.
	var origin: Vector2 = game.player.position
	var walls := [_wall(game, origin + Vector2(25,0), Vector2(6,65)), _wall(game, origin + Vector2(-25,0), Vector2(6,65)),
		_wall(game, origin + Vector2(0,25), Vector2(65,6)), _wall(game, origin + Vector2(0,-25), Vector2(65,6))]
	await physics_frame
	await physics_frame
	_expect(not game.mount.toggle() and game.mount.last_error == &"no_landing" and game.player.position == origin and game.player.mounted, "blocked dismount teleported through a wall")
	for wall in walls: wall.queue_free()
	await physics_frame
	await physics_frame
	_expect(game.mount.toggle(), "dismount remained blocked after obstacle removed")
	game.combat.attack(Vector2.RIGHT)
	_expect(not game.mount.toggle() and game.mount.last_error == &"in_combat", "mounted during attack")
	game.combat._clear_attacks()
	game.combat._attack_cooldown = 0.0
	game.economy.player_job = {"fixture": true}
	_expect(not game.mount.toggle() and game.mount.last_error == &"work_pending", "mounted during work")
	game.economy.player_job = {}
	game.combat.threats[0].engaged = true
	_expect(not game.mount.toggle() and game.mount.last_error == &"in_combat", "mounted during enemy threat")
	game.combat.threats[0].engaged = false
	_expect(game.mount.toggle(), "mount after work/attack ended")
	origin = game.player.position
	game.player.hurt(99)
	game._return_to_village()
	_expect(not game.player.mounted and game.mount.state.owner == &"player" and game.mount.state.position == origin and game.player.position == game.SPAWN, "defeat teleported or deleted owned horse")
	game._toggle_mount_panel()
	_expect(game.mount_panel.is_open() and game.mount_panel._ride.disabled and not game.mount_panel._ride.tooltip_text.is_empty(), "transport panel lacks disabled reason")
	game._toggle_equipment()
	_expect(not game.mount_panel.is_open(), "transport modal remains over equipment")
	game.queue_free()
	await process_frame

func _legacy() -> void:
	var bytes := FileAccess.get_file_as_bytes("res://../engineering/evidence/godot06e/legacy06d.carlos")
	_expect(FileAccess.get_sha256("res://../engineering/evidence/godot06e/legacy06d.carlos") == "97310db2c0fcc681a4507a372efa710fb412a23c59da8fecac270b134205cb0c", "authentic06D fixture changed")
	var decoded := Codec.decode(bytes)
	var game = _game()
	_expect(game._snapshot.apply_validated(game, decoded.state).ok and game.world_audit().valid, "06D horse migration failed")
	_expect(game.mount.state.owner == &"oak" and game.mount.state.position == Mount.HOME and not game.player.mounted, "old save invented owned horse")
	_expect(game.trade.player == decoded.state.trade.player and game.armory.state == game._snapshot._upgrade_cave_rewards(decoded.state).extensions[&"armory"] \
		and game.progression.state == game._snapshot._expand_cave_roster(decoded.state).extensions[&"progression"] and game.clock.rate == 4 and game.player.hp == 6, "horse migration reset world/progress/recovery")
	await _roundtrip(game, "authentic06D")
	game.queue_free()
	await process_frame

func _wall(game, position: Vector2, size: Vector2) -> StaticBody2D:
	var wall := StaticBody2D.new()
	wall.position = position
	wall.collision_layer = 1
	var collider := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	collider.shape = rect
	wall.add_child(collider)
	game.add_child(wall)
	return wall

func _expect(ok: bool, message: String) -> void:
	_checks += 1
	if not ok: _errors.append(message)
