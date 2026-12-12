extends "res://verify_cave_playthrough.gd"
## Uses Godot's actual imported streams and audio players, with isolated saves.
## Authored arrival points and windup flags make channel checks deterministic.
const Audio = preload("res://presentation/p8d_slice_audio.gd")

func _inputs(n: Node) -> Dictionary:
	return {
		"hours": n.clock.hours, "region": n.current_region, "position": n.player.position,
		"hp": n.player.hp, "velocity": n.player.velocity, "mount": n.mount.state.duplicate(),
		"combat_resources": n.combat.resources.state.duplicate(), "dodge": n.dodge.active(),
		"threats": n.combat.threats.map(func(t: Dictionary) -> Array:
			return [t.id, t.position, t.hp, t.windup, t.engaged, t.cooldown]),
	}

func run() -> void:
	label = "P8D audio"
	var n := game()
	var audio := Audio.new()
	n.add_child(audio)
	if not audio._usable:
		printerr("P8D audio requires a working audio driver; headless Dummy is not an audible mix test.")
		n.free()
		quit(2)
		return
	expect(audio.get_child_count() == 6, "bounded audio players include one dedicated river loop")
	for key in Audio.BEDS:
		var bed: AudioStreamOggVorbis = audio._loop_streams[key]
		expect(bed.loop and bed.get_length() >= 7.98 and bed.get_length() <= 8.02, "loop "+key)
	for key in Audio.SCORES:
		var score: AudioStreamOggVorbis = Audio.SCORES[key]
		expect(not score.loop and is_equal_approx(score.get_length(), 10.0), "bounded musical cue "+key)
	for key in Audio.CUES:
		var cue: AudioStreamOggVorbis = Audio.CUES[key]
		expect(not cue.loop and cue.get_length() >= 0.13 and cue.get_length() <= 0.30, "short cue "+key)

	n.player.position = Vector2(800,306)
	var monitor := AudioEffectCapture.new()
	monitor.buffer_length = 0.25
	var monitor_index := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0,monitor)
	var before := _inputs(n)
	for i in 145: audio.update_scene(n, DT, true)
	expect(audio._score.stream == Audio.SCORES[&"village"] and audio._score_wait > 32.0, "village score plays in native channel")
	expect(&"village" in audio._bed_ids and audio._beds[0].playing, "village bed loops in native channel")
	expect(_inputs(n) == before, "audio writes no monitored character, combat, clock or world state")
	await create_timer(0.08).timeout
	monitor.clear_buffer()
	await create_timer(0.08).timeout
	var highest := 0.0
	for frame_sample in monitor.get_buffer(monitor.get_frames_available()):
		highest = maxf(highest, maxf(absf(frame_sample.x), absf(frame_sample.y)))
	expect(highest > 0.002 and highest < 0.70, "nonzero, unclipped native stereo master samples")
	AudioServer.remove_bus_effect(0,monitor_index)
	audio._score.stop() # Advance the silence schedule without waiting for WallClock playback.
	audio.update_scene(n, 11.0, true)
	expect(not audio._score.playing, "silent musical interval, ambient continues")
	audio.update_scene(n, 0.1, false)
	expect(not audio._score.playing, "modal suppresses new score")

	n.player.velocity = Vector2(110,0)
	for i in 34:
		n.player.position += Vector2(1.05,0)
		audio.update_scene(n, DT, true)
	expect(audio._step_index == 1 and audio._step.stream == Audio.CUES[&"path"], "movement emits separate road footstep")
	var steps: int = audio._step_index
	n.player.position = Vector2(1200,410)
	audio.update_scene(n, DT, true)
	expect(audio._step_index == steps, "teleport contributes no footstep")
	for i in 34:
		n.player.position += Vector2(1.05,0)
		audio.update_scene(n, DT, true)
	expect(audio._step_index == steps+1 and audio._step.stream == Audio.CUES[&"grass"], "grass uses a different genuine sample")
	steps = audio._step_index
	for i in 30: audio.update_scene(n, DT, true)
	expect(audio._step_index == steps, "zero actual displacement emits no steps")
	n.mount.state.mounted = true
	for i in 40:
		n.player.position += Vector2(1.05,0)
		audio.update_scene(n, DT, true)
	expect(audio._step_index == steps, "no simulated bootsteps while mounted")
	n.mount.state.mounted = false

	expect(n.stream.ensure_region(&"forest"), "forest terrain loaded")
	n.player.position = Vector2(2230,306)
	n._update_context(false)
	audio.update_scene(n, DT, true)
	var near_river := Audio.river_gain(&"forest", Vector2(2310,306))
	var along_bank := Audio.river_gain(&"forest", Vector2(2225,306))
	var away := Audio.river_gain(&"forest", Vector2(2100,306))
	expect(audio._river.playing and near_river > along_bank and along_bank > away and away == 0.0
		and Audio.river_gain(&"hollow",Vector2(2378,1005)) == 0.0
		and Audio.score_zone(n.current_region,false)==&"forest", "river loop falls off with distance over the forest bed")
	for i in 34:
		n.player.position += Vector2(1.05,0)
		audio.update_scene(n, DT, true)
	expect(audio._step_index == steps+1 and audio._step.stream == Audio.CUES[&"wood"], "same bridge coordinates emit wooden footstep")
	expect(Audio.surface(&"forest",Vector2(2036,425),[]) == &"stone", "ruins stone surface")
	expect(Audio.ambient_zone(&"forest",Vector2(2100,380),12.0) == &"forest", "forest day bed")
	expect(Audio.ambient_zone(&"forest",Vector2(2100,380),23.0) == &"night", "forest night bed")
	expect(Audio.ambient_zone(&"hollow",Vector2(2180,854),12.0) == &"hollow", "hollow field bed")
	expect(Audio.score_zone(&"hollow",false) == &"hollow", "hollow music")
	expect(Audio.score_zone(&"rock_cave",false) == &"cave", "cave music")
	expect(Audio.score_zone(&"rock_cave",true) == &"boss", "boss cue is differentiated")
	expect(Audio.ambient_zone(&"rock_cave",Vector2.ZERO,22.0) == &"cave", "no cicadas in cave")
	expect(Audio.surface(&"rock_cave",Vector2.ZERO,[]) == &"stone", "cave stone surface")
	expect(Audio.score_zone(&"wind",false) == &"", "unrelated regions have no P8 soundtrack")
	await physics_frame
	var wolf := get_threat(n,&"wolf_road")
	var slime := get_threat(n,&"slime_spring")
	expect(is_instance_valid(wolf.actor) and is_instance_valid(slime.actor), "actual wolf/slime loaded")
	if is_instance_valid(wolf.actor) and is_instance_valid(slime.actor):
		var found := false
		for direction in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
			if not n.combat._blocked(wolf.position+direction*19.0,wolf.position):
				n.player.position = wolf.position+direction*19.0
				found = true
				break
		expect(found,"native wolf position visible to test listener")
		audio._score.volume_db = linear_to_db(Audio.SCORE_GAIN)
		wolf.windup = 0.5
		audio.update_scene(n, DT, true)
		var ducked := audio._score.volume_db <= linear_to_db(Audio.SCORE_GAIN) - 3.0
		expect(audio._enemy_gap > 0.44 and audio._creature.stream == Audio.CUES[&"wolf"] and ducked,
			"windup edge plays wolf cue and ducks an audible score in the same tick")
		audio._creature.stop()
		audio.update_scene(n, 0.5, true)
		expect(not audio._creature.playing, "same windup never retriggers after cooldown")
		found = false
		for direction in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
			if not n.combat._blocked(slime.position+direction*19.0,slime.position):
				n.player.position = slime.position+direction*19.0
				found = true
				break
		expect(found,"native slime position visible to test listener")
		slime.windup = 0.5
		audio.update_scene(n, DT, true)
		expect(audio._enemy_gap > 0.44 and audio._creature.stream == Audio.CUES[&"slime"], "windup edge plays slime cue")
		audio._creature.stop()
		slime.windup = 0.0
		audio.update_scene(n, 0.5, true)
		slime.windup = 0.5
		audio.update_scene(n, DT, false)
		expect(not audio._creature.playing, "modal suppresses creature cue")
	audio.suspend()
	expect(not audio._score.playing and not audio._step.playing and not audio._creature.playing and not audio._river.playing
		and audio._bed_ids == [&"", &""], "suspend clears voices")
	n.free()
	await process_frame; await process_frame
	await create_timer(0.10).timeout
	print(JSON.stringify({"suite":"p8d_slice_audio", "checks":checks, "native_mix_peak_linear":highest,
		"driver":AudioServer.get_driver_name(), "errors":errors}))
	quit(0 if errors.is_empty() else 1)
