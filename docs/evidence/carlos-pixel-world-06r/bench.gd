extends SceneTree
const ROOT = "res://world_blockout/pixel_editor/"
const T = preload(ROOT+"terrain.gd")
const C = T.CENTER
var ui
var play := "--game" in OS.get_cmdline_user_args()

func _initialize():
	if "--light-trial" not in OS.get_cmdline_user_args() or DisplayServer.get_name()=="headless":
		printerr("Use a graphical session and -- --light-trial [--game]")
		quit(2)
		return
	call_deferred("run")

func run():
	var mode := "play" if play else "editor"
	ui = load(ROOT+mode+".tscn").instantiate()
	root.add_child(ui)
	if not play:
		ui.design.read(ROOT+"light_trial.json")
		ui._refresh()
		ui._set_tool("sky")
	if play:
		root.size=Vector2i(1280,720)
	await create_timer(.8).timeout
	if play:
		ui.set_physics_process(false)
	ui.sky.set_profile(preload(ROOT+"sky.gd").sample(1),ui.sky.lamps,true)
	if not play: ui.sky_tools.choose(2)
	for z in [1.,.5,.25]:
		if z<.2 and not play: break
		if play:
			ui.camera.target_zoom=z
			ui.camera.zoom=Vector2.ONE*z
		else:
			ui.zoom=z
			ui.pan=C
			ui._transform_canvas()
		for i in 10: await RenderingServer.frame_post_draw
		for pass_id in 2:
			if play: ui._set_position(C+Vector2(-592,326))
			var start := Time.get_ticks_usec()
			if play or pass_id==0:
				for i in 60:
					if play:
						ui.step(Vector2.RIGHT,pass_id==1,1./60.)
					else:
						ui.pan=C+Vector2(i*5-515,i*2-60)
						ui._transform_canvas()
					await RenderingServer.frame_post_draw
			else:
				for i in 60:
					ui.sky_tools.controls.minute.value=402+i*4
					await RenderingServer.frame_post_draw
			print(mode," ",z," ",pass_id," %.2f fps x=%.1f"%[60000000./(Time.get_ticks_usec()-start),ui.player.position.x-C.x+592 if play else 0.])
	quit()
