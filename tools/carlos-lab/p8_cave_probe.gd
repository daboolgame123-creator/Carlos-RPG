extends "res://profile_cave_render.gd"
# External lab script only. No writes to settings or saves.
func sample(label: String, n: int, screenshot:=false) -> void:
	for i in 12: await RenderingServer.frame_post_draw
	var times:=PackedFloat64Array()
	var draws:=0.0
	var objects:=0.0
	var primitives:=0.0
	var previous:=Time.get_ticks_usec()
	for i in n:
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		times.append((now-previous)/1000.0)
		previous=now
		draws+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		objects+=Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		primitives+=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	times.sort()
	var row: Dictionary=world.probe._summary(times)
	row.merge({"label":label,"p50_ms":snappedf(world.probe._percentile(times,0.5),0.01),
		"draws":draws/n,"objects":objects/n,"primitives":primitives/n,
		"position":str(world.player.position),"window":str(root.size),"quality":world._slice_quality,
		"regions":str(world.stream.loaded.keys()),"vsync":DisplayServer.window_get_vsync_mode()})
	print("P8_CAVE ",JSON.stringify(row))
	samples.append(row)
	if screenshot:
		capture=root.get_texture().get_image()
		if capture.save_png(folder.path_join(label+".png"))!=OK: failures.append(label)

func place(point: Vector2) -> void:
	world.player.position=point
	world.player.reset_physics_interpolation()
	world._update_environment()
	world._update_context()
	world._activate_player_camera()
	world._camera.reset_smoothing()
	world._camera.force_update_scroll()
	world.hud._toast_card.hide()
	if world._cave_fade_tween and world._cave_fade_tween.is_valid(): world._cave_fade_tween.kill()
	world._cave_fade.modulate.a=0.0

func run() -> void:
	folder=OS.get_environment("P8_OUTPUT")
	if folder.is_empty() or DisplayServer.get_name()=="headless": quit(2); return
	DirAccess.make_dir_recursive_absolute(folder)
	Engine.max_fps=0
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(1366,768)
	world=Scene.instantiate()
	world.boot_mode=&"fresh"
	world.persistence_enabled=false
	root.add_child(world)
	world.stream.ensure_region(&"hollow")
	world.stream.update_position(Cave.OUTSIDE_PORTAL)
	world.set_process(false)
	world.set_physics_process(false)
	world.clock.set_process(false)
	place(Cave.OUTSIDE_PORTAL)
	world.lifecycle.advance(world.clock.hours,world.player.position)
	for quality in 3:
		world._set_slice_quality(quality)
		await sample("outside-"+str(quality),60)
	if not world._cross_cave(true): quit(3); return
	place(Cave.ARRIVAL)
	var cave: Node=world.stream.loaded[Cave.REGION_ID]
	var torches: Array=[]
	var crystals: Array=[]
	for child in cave.get_children():
		if child is PointLight2D and child.visible:
			if child.position in Cave.TORCHES: torches.append(child)
			else: crystals.append(child)
	if torches.size()!=18 or crystals.size()!=4: failures.append("lamp count")
	for view in ["entry","crystals","guardian"]:
		place({"entry":Cave.ARRIVAL,"crystals":Cave.ORIGIN+Vector2(480,366),"guardian":Cave.GUARDIAN_HOME+Vector2(36,0)}[view])
		if view=="guardian":
			world._physics_process(1.0/60.0)
			await physics_frame
			var cue:=false
			for enemy in world.combat.extra_threats:
				if enemy.id==Cave.GUARDIAN_ID: cue=is_instance_valid(enemy.actor) and enemy.actor.is_visible_in_tree() and enemy.actor.guardian_cue_active()
			if not cue: failures.append("guardian tell")
		for quality in 3:
			world._set_slice_quality(quality)
			await sample(view+"-"+str(quality),60,quality==1)
		world._set_slice_quality(1)
		if view=="guardian" and OS.get_environment("P8_VIDEO")=="1":
			DirAccess.make_dir_recursive_absolute(folder.path_join("frames"))
			for frame in 180:
				if frame==9: Input.action_press(&"move_down")
				if frame==44: Input.action_release(&"move_down")
				if frame==66: Input.action_press(&"move_up")
				if frame==98: Input.action_release(&"move_up")
				world._physics_process(1.0/60.0)
				await physics_frame
				if frame%3==0:
					await RenderingServer.frame_post_draw
					if root.get_texture().get_image().save_png(folder.path_join("frames/%03d.png"%int(frame/3)))!=OK: failures.append("video")
		if view!="crystals": continue
		for group in ["torches","crystals","player","all","veil","actors","geometry"]:
			for lamp in torches: lamp.enabled=group not in ["torches","all"]
			for lamp in crystals: lamp.enabled=group not in ["crystals","all"]
			world._cave_player_light.enabled=group not in ["player","all"]
			world._cave_veil.visible=group!="veil"
			world._actors.visible=group!="actors"
			if group=="geometry":
				RenderingServer.canvas_item_clear(cave.get_canvas_item())
				for child in cave.get_children():
					if child is Node2D and child.show_behind_parent: child.hide()
			await sample("without-"+group,40)
		cave.queue_redraw()
		for child in cave.get_children():
			if child is Node2D and child.show_behind_parent: child.show()
		root.size=Vector2i(960,540)
		await sample("reduced",40)
		root.size=Vector2i(1366,768)
		await sample("restored",40)
	place(Cave.EXIT_POINT)
	if not world._cross_cave(false): failures.append("exit")
	place(Cave.RETURN_POINT)
	await sample("return",60)
	if root.get_texture().get_image().get_width()<900: failures.append("render resolution")
	var file:=FileAccess.open(folder.path_join("cave.json"),FileAccess.WRITE)
	if not file: quit(4); return
	file.store_string(JSON.stringify({"adapter":RenderingServer.get_video_adapter_name(),"rows":samples,"errors":failures,"comparisons":comparisons},"\t"))
	file.close()
	print("P8_DONE ",failures)
	world.free()
	quit(0 if failures.is_empty() else 1)
