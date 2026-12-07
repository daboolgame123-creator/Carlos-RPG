extends SceneTree

const Progression = preload("res://progression.gd")
var _checks := 0
var _errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _game():
	var game = load("res://game.tscn").instantiate()
	game.boot_mode = &"fresh"
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.clock.set_process(false)
	return game

func _run() -> void:
	var worlds := []
	for rate in [1, 2, 4]:
		var game = _game()
		game.clock.rate = rate
		game.player.position = game.economy.player_site(&"mine")
		game.economy.set_player_presence(game.player.position)
		_expect(game.economy.begin_player_work(&"mine", game.clock.hours), "funded deadline fixture")
		# Eliminate this encounter by a real NPC kill. Economic/travel equivalence
		# compares equal world time; combat itself intentionally remains real time.
		var goblin: Dictionary = game.combat.threats[3]
		game.combat.damage_threat(goblin, goblin.actor, 32)
		for frame in int(7200 / rate):
			game._physics_process(1.0 / 60.0)
		var state: Dictionary = game._snapshot.capture(game)
		_expect(game._snapshot.validate(state).ok and game.world_audit().valid, "accelerated world invalid at x%d" % rate)
		_expect(is_equal_approx(game.clock.hours, 13.7) and game.trade.player[&"copper"] == 16 and game.economy.player_job.is_empty(),
			"missed/duplicated funded player deadline at x%d" % rate)
		worlds.append(state)
		game.queue_free()
		await process_frame
	for index in [1, 2]:
		for field in ["clock", "player", "trade", "residents", "economy", "caravans", "combat", "news", "world"]:
			_expect(worlds[index][field] == worlds[0][field], "world partition mismatch x%d / %s" % [[1,2,4][index], field])
		_expect(worlds[index].extensions[&"guild"] == worlds[0].extensions[&"guild"], "guild due/travel mismatch at equal world time")
	var kinds: Array = worlds[0].economy.ledger.map(func(entry: Dictionary): return entry.kind)
	_expect(&"production" in kinds and &"caravan_departure" in kinds, "comparison did not cover actual production/departure events")
	var samples := []
	for rate in [1, 2, 4]:
		var game = _game()
		game.armory.attach_legacy(&"sword")
		game.combat.equip(&"bow")
		game.player.position = Vector2(1000, 306)
		game.clock.rate = rate
		game.lifecycle.advance(game.clock.hours, game.SPAWN)
		await physics_frame
		await physics_frame
		game.combat.enemy_shots.append({"owner": &"archer_ridge", "generation": 0, "position": Vector2(900, 294),
			"direction": Vector2.RIGHT, "range_left": 230.0, "damage": 1})
		Input.action_press(&"move_right")
		game._attack_pending = true
		game._attack_direction = Vector2.RIGHT
		# The bow deliberately walks at 65% speed during its committed
		# 0.18s draw (11 ticks), then at full walk speed for seven ticks.
		# Check both phases separately, not just equality between rates.
		for frame in 10: game._physics_process(1.0 / 60.0)
		_expect(game.combat._pending_weapon==&"bow" and game.combat._shots.is_empty(),"normal bow released early at x%d" % rate)
		game._physics_process(1.0 / 60.0)
		var draw_end: float=game.player.position.x
		_expect(game.combat._pending_weapon==&"" and game.combat._shots.size()==1,"normal bow contact tick at x%d" % rate)
		_expect(absf(draw_end-1012.87)<0.05,"draw movement differs from 65 percent walk at x%d" % rate)
		for frame in 7: game._physics_process(1.0 / 60.0)
		Input.action_release(&"move_right")
		_expect(game.combat._shots.size() == 1 and game.combat.enemy_shots.size() == 1, "projectiles not physically airborne at x%d" % rate)
		var sample := {"position": game.player.position, "hp": game.player.hp, "cooldown": game.combat._attack_cooldown,
			"pending": game.combat._pending_time, "swing": game.combat._effect.time_left,
			"shot": game.combat._shots[0].position if not game.combat._shots.is_empty() else Vector2.INF,
			"enemy": game.combat.enemy_shots[0].position if not game.combat.enemy_shots.is_empty() else Vector2.INF}
		samples.append(sample)
		_expect(absf(game.player.position.x-1025.47)<0.05 and absf(game.player.position.x-draw_end-12.6)<0.05,"post-draw movement rate changed at x%d" % rate)
		print("CARLOS_WORLD_SPEED_BOW ",JSON.stringify({"rate":rate,"draw_ticks":11,"draw_displacement":draw_end-1000.0,"post_draw_ticks":7,"post_draw_displacement":game.player.position.x-draw_end,"total_displacement":game.player.position.x-1000.0}))
		# Pause through the same session guard used by the installed application.
		game._open_session_menu()
		var before: Dictionary = game._snapshot.capture(game)
		game._physics_process(1.0 / 60.0)
		_expect(game._snapshot.capture(game) == before, "paused x%d advanced time/combat" % rate)
		game.queue_free()
		await process_frame
	for index in [1, 2]:
		_expect(samples[index] == samples[0], "world speed accelerated player/combat/projectiles")
	# Verify the bounded arithmetic level lookup at every early boundary and high XP.
	for mastery in [false, true]:
		var total := 0
		for level in range(1, 101):
			var track := Progression.track(total, mastery)
			_expect(track.level == level and track.xp == 0, "level curve boundary")
			if total > 0: _expect(Progression.track(total - 1, mastery).level == level - 1, "level curve lower boundary")
			total += (30 if mastery else 100) + (level - 1) * (20 if mastery else 50)
		_expect(Progression.track(1000000000, mastery).xp < Progression.track(1000000000, mastery).needed, "high XP arithmetic lookup")
	await _guild_resume_at_four()
	if _errors.is_empty(): print("CARLOS_WORLD_SPEED PASS checks=%d world_hours=6 rates=1,2,4" % _checks)
	else:
		for error in _errors: printerr(error)
	quit(0 if _errors.is_empty() else 1)

func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition: _errors.append(message)

func _guild_resume_at_four() -> void:
	var game = _game()
	game.clock.rate = 4
	for frame in 8000:
		game._physics_process(1.0 / 60.0)
		if not game.guild.enemy_ai.is_empty(): break
	_expect(not game.guild.enemy_ai.is_empty(), "x4 did not reach an actual autonomous guild encounter")
	if not game.guild.enemy_ai.is_empty():
		var state: Dictionary = game._snapshot.capture(game)
		_expect(game._snapshot.validate(state).ok, "x4 active guild encounter cannot be saved")
		var next = _game()
		_expect(next._snapshot.apply_validated(next, state).ok and next.clock.rate == 4 \
			and next.guild.enemy_ai == game.guild.enemy_ai, "x4 guild restore lost speed/claim/AI")
		for frame in 120:
			game._physics_process(1.0 / 60.0)
			next._physics_process(1.0 / 60.0)
		_expect(game._snapshot.capture(game) == next._snapshot.capture(next) and game.world_audit().valid and next.world_audit().valid,
			"x4 restored encounter diverged or duplicated settlement")
		next.queue_free()
	game.queue_free()
	await process_frame
