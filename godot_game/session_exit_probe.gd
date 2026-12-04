extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var mode := ""
	var slot := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--case="):
			mode = argument.trim_prefix("--case=")
		elif argument.begins_with("--slot="):
			slot = argument.trim_prefix("--slot=")
	if not slot.begins_with("user://saves/tests/") or mode not in ["write", "read"]:
		quit(2)
		return
	var game = load("res://game.tscn").instantiate()
	game.boot_mode = &"fresh"
	game.test_persistence_override = true
	game.save_directory = slot
	root.add_child(game)
	game._open_session_menu()
	if mode == "write":
		game.clock.hours = 12.0
		game.economy.advance(12.0)
		game.guild.advance(12.0)
		game.economic_recovery.advance(12.0)
		game.player.position = Vector2(354, 274)
		game.residents[&"salma"].unbind()
		game.residents[&"salma"].position = Vector2(354, 274)
		if not game.armory.buy(&"oak_axe", &"oak"):
			quit(1)
			return
		game.combat.equip(&"axe")
		game._update_context()
		var first: Dictionary = game.save_now()
		if not first.ok:
			printerr(first.error)
			quit(1)
			return
		game.player.hurt(2)
		# Exercise the same normal window-close notification as the installed app.
		game.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	else:
		var read: Dictionary = game._save_store.read()
		if not read.ok:
			printerr(read.error)
			quit(1)
			return
		var next: Node = game._replace_session(&"resume", read.state)
		var valid: bool = next != null and next.player.hp == 6 and next.combat.weapon_id == &"axe" \
			and next.player.position == Vector2(354, 274) and next.clock.hours == 12.0 and next.world_audit().valid
		print("CARLOS_NORMAL_EXIT ", valid)
		quit(0 if valid else 1)
