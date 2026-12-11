extends SceneTree
## Movie Maker uses the playable scene and normal physics. Cuts only reset or
## place the encounter fixture; controls between cuts use the sample's runtime.
const Scene=preload("res://p4c/p4c.tscn")
const CUTS: Array[int]=[0,120,240,360]
const MODES: Array[String]=["A-day","B-day","A-night","B-night"]
const STARTS: Array[Vector2]=[Vector2(72,168),Vector2(322,251),Vector2(223,168),Vector2(318,261)]

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(640,360)
	var n:=Scene.instantiate()
	n.automated=true
	root.add_child(n)
	var section:=0
	var rolls_seen: Array[int]=[]
	var peak_cover:=0.0
	var ran:=false
	for frame in 540:
		var new_section:=CUTS.find(frame)
		if new_section>=0:
			section=new_section
			n.reset_encounter()
			n.set_style(MODES[section].begins_with("B"),MODES[section].ends_with("night"))
			n.player.position=n.ORIGIN+STARTS[section]
			n.player.face_aim(Vector2.LEFT if section==2 else Vector2.RIGHT)
			n.player.reset_physics_interpolation()
			n.automation_sprint=false
		var local:=frame-CUTS[section]
		match section:
			0:
				n.automation_move=Vector2.RIGHT if local<42 else (Vector2.DOWN if local<65 else Vector2.ZERO)
			1:
				n.automation_sprint=local<37
				n.automation_move=Vector2.UP if local<38 else (Vector2.RIGHT if local<74 else Vector2.ZERO)
			2:
				n.automation_move=Vector2.LEFT if local<47 else (Vector2.DOWN if local<79 else Vector2.ZERO)
			3:
				n.automation_move=Vector2.RIGHT if local<9 else (Vector2.LEFT if local>=64 and local<76 else Vector2.ZERO)
				if local in [14,31,52]:
					n.player.face_aim((n.enemy.position-n.player.position).normalized())
					n.attack_pending=true
				if local==65: n.roll_pending=true
		await process_frame
		var key: int=n.views[0].key_pose
		if key>=0 and key not in rolls_seen: rolls_seen.append(key)
		peak_cover=maxf(peak_cover,n.props[0].cover_strength.x)
		ran=ran or (section==1 and n.combat.resources.state.stamina<99.0)
	print("P4C_MOVIE ",JSON.stringify({"frames":540,"fps":30,"cuts":CUTS,"modes":MODES,
		"native_hit_audio_events":n.combat.hit_audio.events,"footsteps":n.audio.step_events,
		"body_warnings":n.cue_count,"cover_peak":peak_cover,"sprint_spent_stamina":ran,
		"recorded_roll_poses":rolls_seen}))
	quit(0 if peak_cover>=0.99 and ran and rolls_seen.has(2) and n.cue_count>0 and n.combat.hit_audio.events>0 else 1)
