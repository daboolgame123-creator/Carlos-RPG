extends SceneTree
## Scripted Windows playtest: normal walk input, game attack/E input, no direct
## monster damage, inventory edits, XP awards or new resources.
const Scene = preload("res://game.tscn")
const Cave = preload("res://cave_interior.gd")
const Store = preload("res://save_store.gd")
var world
var folder := ""
var errors := []
var trace := []
var images := []

func _initialize() -> void: call_deferred("run")
func goblin() -> Dictionary: return world.combat.threats[4]
func expect(ok: bool, label: String) -> void:
	if not ok: errors.append(label)
func game(state := {}) -> Node:
	var n = Scene.instantiate(); n.boot_mode = &"fresh" if state.is_empty() else &"resume"
	n.incoming_snapshot = state; n.persistence_enabled = false
	root.add_child(n)
	return n
func release_walk() -> void:
	for key in [&"move_left",&"move_right",&"move_up",&"move_down"]: Input.action_release(key)
func drive(target: Vector2) -> void:
	release_walk()
	var offset: Vector2 = target-world.player.position
	if absf(offset.x) > 1: Input.action_press(&"move_right" if offset.x > 0 else &"move_left")
	if absf(offset.y) > 1: Input.action_press(&"move_down" if offset.y > 0 else &"move_up")
func action(id: StringName) -> void:
	var event := InputEventAction.new(); event.action = id; event.pressed = true
	world._unhandled_input(event)
func record(label: String) -> void:
	var g := goblin()
	trace.append({"phase":label,"player_position":str(world.player.position),"player_hp":world.player.hp,
		"goblin_position":str(g.position),"goblin_hp":g.hp,"windup":g.windup,"aim":str(g.aim),
		"xp":world.progression.state.total_xp,"sword_xp":world.progression.state.masteries[&"sword"].xp,
		"iron":world.trade.player[&"iron_ore"],"loot":g.loot,"hour":world.clock.hours})
func shot(label: String) -> void:
	release_walk(); world.set_process(false); world.set_physics_process(false)
	world._update_environment(); world.hud._toast_card.hide()
	world._camera.reset_smoothing(); world._camera.force_update_scroll()
	await process_frame; await process_frame; await RenderingServer.frame_post_draw
	var ok := root.get_texture().get_image().save_png(folder.path_join(label+".png")) == OK
	expect(ok,"image "+label); images.append(label); record(label)
	world.set_process(true); world.set_physics_process(true)
func go(target: Vector2) -> void:
	for tick in 360:
		if world.player.position.distance_to(target) < 3: break
		drive(target); await physics_frame
	release_walk()
	expect(world.player.position.distance_to(target) < 3,"walk blocked "+str(target))
func disk(label: String) -> Dictionary:
	world.set_process(false); world.set_physics_process(false)
	var state: Dictionary = world._snapshot.capture(world)
	var valid: Dictionary = world._snapshot.validate(state)
	expect(valid.ok,"save "+label+": "+valid.error)
	if not valid.ok: return {}
	var directory := "user://saves/tests/07b1-playtest/"+label
	var store = Store.new(world._snapshot.validate,directory)
	expect(store.write(state).ok,"write "+label)
	var readback: Dictionary = store.read()
	expect(readback.ok and readback.state == state,"disk parity "+label)
	if readback.ok:
		DirAccess.make_dir_recursive_absolute(folder.path_join("saves"))
		DirAccess.copy_absolute(ProjectSettings.globalize_path(directory+"/world.carlos"),folder.path_join("saves/"+label+".carlos"))
	world.set_process(true); world.set_physics_process(true)
	return readback.state if readback.ok else {}

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): folder = arg.trim_prefix("--output=")
	if folder.is_empty() or DisplayServer.get_name() == "headless": quit(2); return
	DirAccess.make_dir_recursive_absolute(folder)
	world = game()
	# Only the approach setup is relocated; all following movement/combat is input.
	world.player.position = Cave.RETURN_POINT; world.stream.ensure_region(&"hollow")
	world._update_context(); world._activate_player_camera()
	await shot("outside-empty-gate")
	action(&"interact"); await physics_frame; await physics_frame
	expect(Cave.contains(world.player.position),"E entry")
	for i in 120: await physics_frame
	expect(world.player.hp == 8 and not goblin().engaged,"entry unsafe")
	await shot("safe-entry")
	Input.action_press(&"move_up")
	for i in 360:
		await physics_frame
		if goblin().windup > 0: break
	release_walk()
	expect(goblin().windup > 0,"no natural approach warning")
	var locked: Vector2 = goblin().aim
	var hp: int = world.player.hp
	await shot("attack-warning")
	Input.action_press(&"move_down")
	for i in 34: await physics_frame
	release_walk()
	expect(world.player.hp == hp,"retreat took damage")
	await shot("retreat")
	var wounded := false
	for tick in 900:
		var g := goblin()
		if g.hp == 0: break
		if not Cave.contains(world.player.position): errors.append("defeated during fight"); break
		var target: Vector2 = g.actor.position+Vector2(0,25)
		if world.player.position.distance_to(target) > 3: drive(target)
		else: release_walk()
		if tick%8 == 0:
			world.player.facing = (g.actor.position-world.player.position).normalized()
			action(&"attack")
		await physics_frame
		if not wounded and g.hp < 7 and g.hp > 0:
			wounded = true; await shot("wounded")
			var ignored := disk("wounded")
	release_walk()
	expect(goblin().hp == 0 and world.progression.state.total_xp == 70,"native fight/XP")
	await shot("corpse-uncollected")
	var dead := disk("dead-uncollected")
	action(&"interact"); await physics_frame; await physics_frame
	action(&"interact"); await physics_frame; await physics_frame
	expect(world.trade.player[&"iron_ore"] == 1 and world.progression.state.total_xp == 70,"E collection not once-only")
	await shot("collected")
	var saved := disk("collected")
	if not saved.is_empty():
		world.free(); await process_frame; world = game(saved)
		expect(world.load_result.ok and world._snapshot.capture(world) == saved,"playtest resume parity")
		await shot("resume")
	await go(Cave.ORIGIN+Vector2(480,600)); await go(Cave.ORIGIN+Vector2(480,668))
	action(&"interact"); await physics_frame; await physics_frame
	expect(not Cave.contains(world.player.position) and not is_instance_valid(goblin().actor),"E retreat carried enemy")
	await shot("outside-return")
	action(&"interact"); await physics_frame; await physics_frame
	expect(Cave.contains(world.player.position) and goblin().hp == 0 and not goblin().loot,"return reset corpse")
	await shot("reentry-no-duplicate")
	expect(world.world_audit().valid and world.trade.player[&"iron_ore"] == 1,"playtest resource audit")
	var result := {"errors":errors,"screenshots":images,"trace":trace,"locked_aim":str(locked),"audit":world.world_audit(),"godot":Engine.get_version_info().string}
	var file := FileAccess.open(folder.path_join("playtest.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(result,"\t"))
	world.free(); print("CARLOS_CAVE_PLAYTEST ",JSON.stringify(result)); quit(0 if errors.is_empty() else 1)
