extends "res://p4c/verify.gd"
## Real running combat at the shipped 60 FPS cap, separate from the frozen
## renderer comparison and from Movie Maker's offline encoding time.
func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): folder=arg.trim_prefix("--output=")
	if folder.is_empty() or DisplayServer.get_name()=="headless": quit(2); return
	DirAccess.make_dir_recursive_absolute(folder)
	rendered=true
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(1280,720)
	Engine.max_fps=60
	var results:=[]
	for mode in ["A-day","B-day","A-night","B-night"]:
		var n:=make_scene()
		n.set_style(mode.begins_with("B"),mode.ends_with("night"))
		n.set_physics_process(true)
		for i in 120: await process_frame
		n.reset_encounter()
		var times: Array[float]=[]
		var csv:="frame,wall_ms\n"
		var last:=Time.get_ticks_usec()
		for frame in 600:
			if frame%180==0: n.reset_encounter()
			var step:=frame%180
			n.automation_move=Vector2.RIGHT if step<15 else (Vector2.LEFT if step>=65 and step<80 else Vector2.ZERO)
			if step in [28,51,94]:
				n.player.face_aim((n.enemy.position-n.player.position).normalized())
				n.attack_pending=true
			if step==65: n.roll_pending=true
			await process_frame
			var now:=Time.get_ticks_usec()
			var ms:=float(now-last)/1000.0
			last=now
			times.append(ms)
			csv+="%d,%.5f\n" % [frame,ms]
		var sum:=0.0
		var stalls:=0
		for ms in times:
			sum+=ms
			if ms>33.4: stalls+=1
		times.sort()
		var file:=FileAccess.open(folder.path_join("live-"+mode+".csv"),FileAccess.WRITE)
		file.store_string(csv)
		results.append({"mode":mode,"frames":600,"mean_ms":sum/600.0,"fps_from_mean":600000.0/sum,"p50_ms":percentile(times,0.5),"p95_ms":percentile(times,0.95),"p99_ms":percentile(times,0.99),"over_33_4ms":stalls,"hit_events":n.combat.hit_audio.events,"body_warnings":n.cue_count,"distance":n.total_distance,"static_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),"video_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)})
		print("P4C_LIVE ",mode," ",JSON.stringify(results.back()))
		n.free()
		await process_frame
	write_json("live-benchmark.json",{"engine":Engine.get_version_info().string,"gpu":RenderingServer.get_video_adapter_name(),"cap":60,"vsync":DisplayServer.window_get_vsync_mode(),"native":"640x360","window":str(root.size),"method":"normal render + physics; 120 warmup and 600 timed frames each; scripted movement, native attacks/rolls; explicit encounter reset every 180 frames included in timing; no Movie Maker or per-frame GPU queries","results":results})
	quit()
