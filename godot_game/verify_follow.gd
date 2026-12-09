extends SceneTree
const Mount = preload("res://mount.gd")
const Routes = preload("res://horse_routes.gd")
const Codec = preload("res://save_codec.gd")
const Store = preload("res://save_store.gd")
const Recovery = preload("res://recovery.gd")
var _checks := 0
var _errors: Array[String] = []
var _distance := 0.0
var _plan_max := 0.0

func _initialize() -> void:
	call_deferred("_run")

func _game():
	var game = load("res://game.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	return game

func _own(game) -> void:
	game.player.position = Vector2(354,274)
	game.residents[&"salma"].unbind()
	game.residents[&"salma"].position = Vector2(354,274)
	game.trade.player[&"copper"] += 4
	game.trade.villages[&"oak"].merchant_copper -= 4
	_expect(game.mount.buy(), "finite horse purchase fixture")
	game.player.position = Mount.HOME + Vector2(-28,0)
	_expect(game.mount.toggle() and game.mount.toggle() and game.mount.state.mode == &"follow", "dismount did not enable following")
	_expect(game.mount.view.collision_layer == 0, "owned horse can block the player")

func _run() -> void:
	await _routes_and_motion()
	await _commands_and_roundtrip()
	await _health()
	await _legacy("res://../engineering/evidence/godot06fa/legacy06e.carlos", true)
	if "--owner-copies" in OS.get_cmdline_user_args():
		for name in ["world.carlos", "world.backup.carlos"]:
			await _legacy("res://../.test-preserved-06fa/" + name, false)
	if _errors.is_empty(): print("CARLOS_FOLLOW PASS ", JSON.stringify({"checks": _checks, "travel_distance": _distance, "plan_max_ms": _plan_max, "route_build_ms": Routes.build_ms}))
	else:
		for error in _errors: printerr(error)
	quit(0 if _errors.is_empty() else 1)

func _step(game, frames: int) -> void:
	for frame in frames:
		var before: Vector2 = game.mount.state.position
		game.mount.advance(1.0 / 60.0)
		var after: Vector2 = game.mount.state.position
		var moved := before.distance_to(after)
		_distance += moved
		if moved > Mount.FOLLOW_SPEED / 60.0 + 0.001 or not Routes.segment_clear(before, after):
			_expect(false, "horse teleported or crossed static terrain: %s -> %s" % [before, after])
			break
	_plan_max = maxf(_plan_max, game.mount.plan_max_ms)

func _arrive(game, frames: int, label: String) -> void:
	_step(game, frames)
	_expect(game.mount.state.position.distance_to(game.player.position) <= Mount.FOLLOW_GAP + 0.1, label + " did not arrive: %s -> %s" % [game.mount.state.position, game.player.position])

func _routes_and_motion() -> void:
	var game = _game()
	_own(game)
	_expect(Routes._valid and Routes._obstacles.size() > 200 and Routes._graph.get_point_count() > 100, "terrain geometry or road graph incomplete")
	var blocked := [Vector2(2296,257),Vector2(2336,366),Vector2(2296,280),Vector2(2296,329),Vector2(2703,148),Vector2(2886,-81),Vector2(2836,-79)]
	for point in blocked: _expect(not Routes.segment_clear(point,point), "water/rail missing from collision geometry")
	for pair in [[Vector2(2200,306),Vector2(2420,306)], [Vector2(2861,-120),Vector2(2861,-40)],
		[Vector2(1500,306),Vector2(1600,306)], [Vector2(2436,50),Vector2(2436,-50)], [Vector2(2036,540),Vector2(2036,620)]]:
		_expect(Routes.segment_clear(pair[0],pair[1]), "authored bridge or portal incorrectly blocked")
	# A route around the river must use the bridge, including with only oak
	# rendered: neither a ray through water nor an unloaded-region teleport.
	game.mount.state.position = Vector2(2200,240)
	game.player.position = Vector2(2450,306)
	var river_path: PackedVector2Array = game.mount.routes.path(game.mount.state.position, game.player.position)
	_expect(river_path.size() > 2, "river got a direct path")
	for index in range(river_path.size() - 1): _expect(Routes.segment_clear(river_path[index], river_path[index+1]), "river route has an unsafe leg")
	_arrive(game, 300, "unloaded river bridge")
	_expect(game.stream.loaded.size() == 1 and game.stream.loaded.has(&"oak"), "following loaded the entire world")
	# Long remote resume crosses both real regional portals along known roads.
	game.mount.state.position = Vector2(1400,306)
	game.player.position = Vector2(2436,-270)
	game.mount._reset_path()
	_arrive(game, 650, "oak to forest to willow")
	# The small willow footbridge has rails and a water channel on both sides.
	game.mount.state.position = Vector2(2861,-270)
	game.player.position = Vector2(2861,-45)
	game.mount._reset_path()
	_arrive(game, 120, "willow footbridge")
	game.mount.state.position = Vector2(2036,500)
	game.player.position = Vector2(2074,808)
	game.mount._reset_path()
	_arrive(game, 200, "hollow portal and winding road")
	# Main collision state still stops a newly introduced loaded obstacle.
	game.mount.state.position = Vector2(1250,306)
	game.player.position = Vector2(1370,306)
	game.mount._reset_path()
	var wall := StaticBody2D.new()
	wall.position = Vector2(1300,306)
	wall.collision_layer = 1
	var collider := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(8,50)
	collider.shape = rectangle
	wall.add_child(collider)
	game.add_child(wall)
	await physics_frame
	await physics_frame
	for frame in 120:
		_step(game,1)
		var point: Vector2 = game.mount.state.position
		var closest := Vector2(clampf(point.x,1296,1304),clampf(point.y,281,331))
		_expect(point.distance_to(closest) >= Routes.RADIUS - 0.001, "horse crossed the live obstacle")
	_expect(game.mount.state.position.distance_to(game.player.position) <= 36.1, "horse did not route around a local obstacle")
	wall.queue_free()
	# Returning through the horse's body must not slow or pin the player.
	game.mount.set_following(false)
	game.mount.state.position = Vector2(1000,306)
	game.mount.sync()
	game.player.position = Vector2(970,306)
	await physics_frame
	await physics_frame
	Input.action_press(&"move_right")
	for frame in 30: game._physics_process(1.0 / 60.0)
	Input.action_release(&"move_right")
	_expect(is_equal_approx(game.player.position.x,1024.0), "owned waiting horse impeded player movement")
	# Compare the cached geometry with actual loaded terrain/collision rails.
	for region in [&"forest",&"willow"]:
		game.stream.ensure_region(region)
		game.mount.state.position = Vector2(2200,306) if region == &"forest" else Vector2(2861,-270)
		game.player.position = Vector2(2450,306) if region == &"forest" else Vector2(2861,-45)
		game.mount.set_following(true)
		await physics_frame
		await physics_frame
		_arrive(game,150,"loaded bridge "+str(region))
		var query := PhysicsShapeQueryParameters2D.new()
		var disc := CircleShape2D.new()
		disc.radius = Routes.RADIUS
		query.shape = disc
		query.collision_mask = 1
		query.transform = Transform2D(0.0,game.mount.state.position)
		_expect(game.player.get_world_2d().direct_space_state.intersect_shape(query,1).is_empty(),"horse overlaps a loaded bridge/water collider")
	# A blocked bridge has no legal side detour through the river. Wait for
	# the obstacle to disappear, without switching mode or teleporting.
	game.stream.ensure_region(&"forest")
	game.mount.state.position = Vector2(2240,306)
	game.player.position = Vector2(2380,306)
	game.mount.set_following(true)
	var barrier := StaticBody2D.new()
	barrier.position = Vector2(2296,306)
	barrier.collision_layer = 1
	var block_shape := CollisionShape2D.new()
	var block := RectangleShape2D.new()
	block.size = Vector2(8,50)
	block_shape.shape = block
	barrier.add_child(block_shape)
	game.add_child(barrier)
	await physics_frame
	await physics_frame
	_step(game,180)
	_expect(game.mount.state.position.x <= 2284.96 and game.mount.state.mode == &"follow", "horse bypassed blocked bridge through water")
	barrier.queue_free()
	await physics_frame
	await physics_frame
	_arrive(game,120,"bridge after obstacle removed")
	_expect(game.world_audit().valid, "following changed economy/ownership")
	game.queue_free()
	await process_frame

func _roundtrip(game, label: String) -> void:
	var state: Dictionary = game._snapshot.capture(game)
	var checked: Dictionary = game._snapshot.validate(state)
	_expect(checked.ok, label + " validation: " + checked.error)
	if not checked.ok: return
	var store := Store.new(game._snapshot.validate,"user://saves/tests/follow-%d/%s" % [Time.get_ticks_usec(),label])
	_expect(store.write(state).ok, label + " write")
	for attempt in 2:
		var next = _game()
		var read: Dictionary = store.read()
		_expect(read.ok and next._snapshot.apply_validated(next,read.state).ok, label + " restore")
		_expect(next._snapshot.capture(next) == state and next.world_audit().valid, label + " load advanced horse or duplicated assets/rewards")
		next.queue_free()
		await process_frame

func _commands_and_roundtrip() -> void:
	var samples := []
	for rate in [1,2,4]:
		var game = _game()
		_own(game)
		game.clock.rate = rate
		game.mount.state.position = Vector2(1000,306)
		game.player.position = Vector2(1300,306)
		game.mount._reset_path()
		for frame in 30: game._physics_process(1.0/60.0)
		samples.append(game.mount.state.position)
		_expect(is_equal_approx(game.mount.state.position.x,1110.0), "world speed accelerated horse following")
		await _roundtrip(game,"following-%d" % rate)
		var valid: Dictionary = game._snapshot.capture(game)
		for mode in [&"missing",&"follow"]:
			var bad := valid.duplicate(true)
			bad.extensions[&"mount"].mode = mode
			if mode == &"follow": bad.extensions[&"mount"].owner = &"oak"
			_expect(not game._snapshot.apply_validated(game,bad).ok and game._snapshot.capture(game) == valid,"invalid follow mode changed live world")
		_expect(game.mount.set_following(false), "wait command")
		var parked: Vector2 = game.mount.state.position
		for frame in 120: game._physics_process(1.0/60.0)
		_expect(game.mount.state.position == parked, "waiting horse moved")
		await _roundtrip(game,"waiting-%d" % rate)
		game._toggle_mount_panel()
		game.mount_panel._follow.pressed.emit()
		_expect(game.mount.state.mode == &"follow" and game.mount_panel._follow.text == "انتظر", "resume button did not resume following")
		game.mount_panel.close()
		game.player.hurt(99)
		game._return_to_village()
		_expect(game.mount.state.position == parked and game.mount.state.mode == &"wait" and game.mount.state.owner == &"player", "death moved/deleted the unmounted horse")
		for frame in 120: game._physics_process(1.0/60.0)
		_expect(game.mount.state.position == parked, "horse followed the respawn teleport")
		await _roundtrip(game,"death-wait-%d" % rate)
		game._open_session_menu()
		game.mount.state.mode = &"follow"
		var before: Dictionary = game._snapshot.capture(game)
		for frame in 120: game._physics_process(1.0/60.0)
		_expect(game._snapshot.capture(game) == before, "paused session advances follow/recovery")
		game.queue_free()
		await process_frame
	_expect(samples[0] == samples[1] and samples[0] == samples[2], "following depends on world speed")
	var walking = _game()
	_own(walking)
	walking.player.position = Vector2(1000,306)
	walking.mount.state.position = Vector2(960,306)
	walking.mount._reset_path()
	await physics_frame
	await physics_frame
	Input.action_press(&"move_right")
	Input.action_press(&"run")
	for frame in 120:
		walking._physics_process(1.0/60.0)
		_expect(walking.player.position.distance_to(walking.mount.state.position) <= 44.0,"horse stopped tracking a running player")
	Input.action_release(&"move_right")
	Input.action_release(&"run")
	walking.queue_free()
	await process_frame
	# This representable distance is 36.000122..., but moving its tiny
	# excess rounds back to the same Vector2. The old loop consumed ~30000
	# iterations per frame here, causing 150-300ms stalls at road corners.
	var rounding = _game()
	_own(rounding)
	rounding.player.position = Vector2(2200,306)
	rounding.mount.state.position = Vector2(2236,306.09375)
	var point: Vector2 = rounding.mount.state.position
	var excess := point.distance_to(rounding.player.position) - Mount.FOLLOW_GAP
	_expect(excess > 0.0001 and point.move_toward(rounding.player.position,excess) == point,"roundoff regression fixture did not exercise an unrepresentable step")
	for frame in 120: rounding.mount.advance(1.0/60.0)
	_expect(rounding.mount.state.position == point and rounding.mount.follow_iterations_max <= 8,"near-gap following jittered or repeated subpixel steps")
	rounding.queue_free()
	await process_frame

func _health() -> void:
	var game = _game()
	game.player.hurt(5)
	for frame in 299: game._physics_process(1.0/60.0)
	_expect(game.player.hp == 3, "first recovery before5 seconds")
	await _roundtrip(game,"before-first-health")
	var state: Dictionary = game._snapshot.capture(game)
	var next = _game()
	_expect(next._snapshot.apply_validated(next,state).ok and next.player.hp == 3, "load granted health")
	for world in [game,next]: world._physics_process(1.0/60.0)
	_expect(game.player.hp == 4 and next.player.hp == 4, "first point not at5 seconds")
	# Current recovery v3 is 1.25s (75 physics ticks), not the v2 4s.
	# Preserve the before/on-boundary and save parity checks.
	_expect(Recovery.INTERVAL == 1.25, "unexpected current recovery interval")
	for world in [game,next]:
		for frame in 37: world._physics_process(1.0/60.0)
	await _roundtrip(game,"mid-1p25-second-health")
	for world in [game,next]:
		for frame in 37: world._physics_process(1.0/60.0)
	_expect(game.player.hp == 4 and next.player.hp == 4, "repeat recovery before 1.25 seconds")
	for world in [game,next]: world._physics_process(1.0/60.0)
	_expect(game.player.hp == 5 and next.player.hp == 5 and game.recovery.state == next.recovery.state, "repeat recovery not at 1.25 seconds or load advanced timer")
	for frame in 720: game._physics_process(1.0/60.0)
	_expect(game.player.hp == 8, "recovery failed to reach cap")
	for frame in 300: game._physics_process(1.0/60.0)
	_expect(game.player.hp == 8, "recovery exceeded cap")
	game.player.hurt(1)
	for frame in 600: game.recovery.advance(game.player,1.0/60.0,true)
	_expect(game.player.hp == 7 and game.recovery.state.quiet == 0.0, "combat restored health")
	for bad in [{"version":2,"quiet":5.0,"elapsed":4.0,"started":true}, {"version":2,"quiet":1.0,"elapsed":1.0,"started":false},
		{"version":2,"quiet":2.0,"elapsed":0.0,"started":true}]: _expect(not Recovery.validate(bad), "invalid recovery state accepted")
	game.queue_free()
	next.queue_free()
	await process_frame

func _legacy(path: String, authentic: bool) -> void:
	var bytes := FileAccess.get_file_as_bytes(path)
	if authentic: _expect(FileAccess.get_sha256(path) == "79dfb35b48d5e5d375f3e6c7e54d10ca6c12e160862c25a9b656345451803af6", "genuine06E fixture changed")
	var decoded := Codec.decode(bytes)
	_expect(decoded.ok,"legacy decode")
	if not decoded.ok: return
	var game = _game()
	var result: Dictionary = game._snapshot.apply_validated(game,decoded.state)
	_expect(result.ok,"legacy restore: "+result.error)
	if result.ok:
		for field in ["trade","economy","caravans","news","world"]:
			_expect(game._snapshot.capture(game)[field] == decoded.state[field],"legacy changed "+field)
		_expect(game.progression.state == game._snapshot._expand_cave_roster(decoded.state).extensions[&"progression"] and game.player.hp == decoded.state.player.hp, "legacy reset XP/health")
		if decoded.state.extensions.has(&"mount"):
			_expect(game.mount.state == Mount.upgrade_save(decoded.state.extensions[&"mount"]),"legacy moved horse or changed ownership")
		var expected_recovery: Dictionary = Recovery.upgrade_save(decoded.state.extensions.get(&"recovery",Recovery.new().state))
		_expect(game.recovery.state == expected_recovery,"legacy timer created retroactive health")
		await _roundtrip(game,"legacy-"+str(authentic))
	_expect(FileAccess.get_file_as_bytes(path) == bytes,"legacy source modified")
	game.queue_free()
	await process_frame

func _expect(ok: bool, message: String) -> void:
	_checks += 1
	if not ok: _errors.append(message)
