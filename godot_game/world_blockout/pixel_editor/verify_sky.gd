extends SceneTree
## godot --headless --path godot_game --script res://world_blockout/pixel_editor/verify_sky.gd -- --sky-trial
const ROOT = "res://world_blockout/pixel_editor/"
const A = preload("sky.gd")
const D = preload("design.gd")
var count := 0
var failures := []

func _initialize() -> void:
	if "--sky-trial" not in OS.get_cmdline_user_args():
		quit(2)
		return
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		failures.append(label)
		printerr("FAIL ",label)

func _run() -> void:
	var ui = load(ROOT+"editor.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	var panel = ui.sky_tools
	var sky = ui.sky
	var original: Dictionary = ui.design.data
	check(ui.design.path==A.Trial and ui.tool=="sky" and sky.active,"isolated editor")
	var hours: float = original.sky.start/60.
	var before: String = FileAccess.get_file_as_string(A.Trial)
	for i in 6:
		panel.choose(i+1)
		check(A.valid({"regions":{"world":panel.profile}}) and sky.clock.hour==panel.profile.minute/60.,"template %d"%i)
	check(not ui.design.changed() and ui.design.data.sky.start/60.==hours,"preview does not write")
	panel.reload_data()
	check(not panel.pending and panel.profile==original.sky.regions.world,"cancel")
	panel.choose(2)
	var morning: Vector4 = sky.sun
	panel.choose(4)
	check(morning.x>0 and sky.sun.x<0,"sun tracking")
	panel.follow.button_pressed = false
	panel.controls.angle.value = 90
	panel.controls.length.value = 120
	panel.controls.softness.value = 90
	check(absf(sky.sun.x)<.001 and is_equal_approx(sky.sun.y,.72) and is_equal_approx(sky.sun.w,.9),"manual projection")
	panel.choose(2)
	sky._process(3.)
	panel.choose(5)
	sky._process(1.)
	check(sky.climate.y>0 and sky.climate.y<sky.target.y,"rain crossfade")
	sky._process(2.)
	check(sky.climate==sky.target and sky.climate.y>0,"rain settled")
	panel.change("weather",5)
	panel.controls.minute.value = 361
	check(sky.target.w>0,"inherited dawn fog")
	panel.controls.minute.value = 760
	check(sky.target==Vector4.ZERO,"inherited clear noon")
	panel.reload_data()
	panel._scope(1)
	var region: String = panel.region
	panel.choose(6)
	panel.commit()
	var data: Dictionary = ui.design.data.sky
	check(A.resolve(data,region).weather==3 and A.resolve(data,"elsewhere")==original.sky.regions.world,"regional override")
	check(not A.configured({"regions":{region:A.sample(4)},"lamps":data.lamps},"elsewhere"),"unconfigured regions")
	check(data.start/60.==hours,"clock independence")
	ui._history(false)
	check(ui.design.data==original,"undo")
	ui._history(true)
	check(panel.profile.weather==3,"redo")
	panel.inherit_world()
	check(not ui.design.data.sky.regions.has(region),"inherit")
	panel._scope(0)
	panel.choose(1)
	panel.title.text = "test-%d"%Time.get_ticks_usec()
	var key: String = panel.title.text
	panel.store_preset()
	panel.choose(2)
	panel.choose(panel.presets.item_count-1)
	check(panel.profile==A.sample(0),"reuse preset")
	panel.set_start()
	check(ui.design.data.sky.start==A.sample(0).minute,"explicit start")
	panel._page(3)
	var n: int = panel.lamps.size()
	ui.pointer = ui.pan
	panel.press()
	ui.pointer += Vector2(27,17)
	panel.move()
	ui.drawing = false
	ui.controls.lamp_radius.value = 203
	panel.commit()
	check(panel.lamps.size()==n+1 and panel.lamps[n].x==ui.pointer.x and panel.lamps[n].radius==203,"lamp drag and edit")
	panel.press()
	ui.drawing = false
	panel.delete_lamp()
	panel.commit()
	check(panel.lamps.size()==n,"lamp delete")
	ui._history(false)
	check(panel.lamps.size()==n+1,"lamp undo")
	var path := "user://sky-check-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(before)
	file.close()
	ui.design.path = path
	check(ui.design.save(),"save copy")
	var restored := D.new()
	check(restored.read(path) and restored.data.sky.presets.has(key) and restored.data.sky.lamps.size()==n+1,"reload copy")
	check(restored.data.items==original.items and restored.data.waters==original.waters and restored.data.terrain==original.terrain,"geometry preserved")
	check(FileAccess.get_file_as_string(A.Trial)==before,"fixture unchanged")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(not A.valid({"lamps":[{"radius":-1}]}) and not A.valid({"regions":{"invalid":{}}}),"reject invalid")
	ui.free()
	var game = load(ROOT+"play.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	check(game.sky.active and game.sky.playing and game.sky.clock.hours>=hours,"play attached")
	var spawn: Vector2 = game.player.position
	game.design.data.sky.regions = {region:A.sample(4)}
	game.player.position = Vector2(-100,-100)
	game._process(0.)
	check(not game.sky.active,"leave regional weather with lights")
	game.player.position = spawn
	game._process(0.)
	check(game.sky.active and game.sky.profile.weather==2,"restore weather on re-entry")
	var current: float = game.sky.clock.hours
	game.sky.set_profile(A.sample(1),[])
	game.sky._process(1.)
	check(is_equal_approx(game.sky.clock.hours,current+.05),"continuous play clock")
	print("WORLD-06 ", count, " checks, failures ", failures)
	quit(0 if failures.is_empty() else 1)
