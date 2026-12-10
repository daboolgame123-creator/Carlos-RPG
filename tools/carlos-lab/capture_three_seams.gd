extends "res://world/lab_profile_open.gd"
## Fixed camera checkpoints in the actual expanded candidate.
func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): folder=arg.trim_prefix("--output=")
	if folder.is_empty() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(folder)
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(1280,720)
	world=Game.instantiate()
	world.boot_mode=&"fresh"
	world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.clock.set_process(false)
	await view("07-wind-oak-road",&"wind",Vector2(700,-24))
	await view("08-wind-oak-land",&"oak",Vector2(960,24))
	await view("09-oak-forest-road",&"oak",Vector2(1510,306))
	await view("10-oak-forest-land",&"forest",Vector2(1562,96))
	await view("11-central-junction",&"oak",Vector2(1500,26))
	print("CARLOS_THREE_SEAMS_VISUAL ",JSON.stringify({"views":samples.size(),"errors":errors,"method":"actual Godot viewport; frozen checkpoints, not human play"}))
	world.free()
	world=null
	for i in range(4): await process_frame
	quit(0 if samples.size()==5 and errors.is_empty() else 1)
