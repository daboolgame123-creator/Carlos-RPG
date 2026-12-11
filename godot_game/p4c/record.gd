extends SceneTree
## Scripted inputs through the playable runtime, recorded by Godot Movie Maker.
const Scene=preload("res://p4c/p4c.tscn")
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(640,360)
	var n:=Scene.instantiate()
	n.automated=true
	root.add_child(n)
	for frame in 360:
		if frame%90==0:
			n.reset_encounter()
			n.set_style(frame in range(90,180) or frame>=270,frame>=180)
			n.player.position=n.enemy.position-Vector2(57,0)
			n.player.facing=Vector2.RIGHT
			n.player.reset_physics_interpolation()
		var local:=frame%90
		n.automation_move=Vector2.RIGHT if local<9 else (Vector2.LEFT if local>=64 and local<76 else Vector2.ZERO)
		if local in [14,31,52]:
			n.player.face_aim((n.enemy.position-n.player.position).normalized())
			n.attack_pending=true
		if local==65: n.roll_pending=true
		await process_frame
	print("P4C_MOVIE ",JSON.stringify({"frames":360,"modes":["A-day","B-day","A-night","B-night"],"native_hit_audio_events":n.combat.hit_audio.events,"footsteps":n.audio.step_events,"body_warnings":n.cue_count}))
	quit()
