extends Node
## Read-only presentation: fixed channel count, no saved state/gameplay hooks.
## Call update_scene after terrain/context update. A paused modal ducks audio
## and suppresses footsteps and new cues; moving across teleports does not step.
const Cave = preload("res://cave_interior.gd")
const BED_GAIN := 0.56
const SCORE_GAIN := 0.29
const BATTLE_SCORE_GAIN := 0.13
const WARNING_SCORE_GAIN := 0.065
const SECONDS_BETWEEN_SCORES := 33.0
const BRIDGE_DECK := Rect2(2201, 272, 222, 70)
const RUINS_PATH := Rect2(2019, 405, 34, 50)
const FOREST_ORIGIN := Vector2(1536, 0)
const RIVER_AXIS := [
	Vector2(706, 0), Vector2(738, 61), Vector2(773, 131), Vector2(735, 197),
	Vector2(752, 245), Vector2(768, 285), Vector2(803, 327), Vector2(792, 381),
	Vector2(751, 434), Vector2(760, 499), Vector2(804, 576),
]
const BEDS := {
	&"village": preload("res://assets/p8d_audio/bed_village.ogg"),
	&"forest": preload("res://assets/p8d_audio/bed_forest.ogg"),
	&"bridge": preload("res://assets/p8d_audio/bed_bridge.ogg"),
	&"hollow": preload("res://assets/p8d_audio/bed_hollow.ogg"),
	&"cave": preload("res://assets/p8d_audio/bed_cave.ogg"),
	&"night": preload("res://assets/p8d_audio/bed_night.ogg"),
}
const SCORES := {
	&"village": preload("res://assets/p8d_audio/score_village.ogg"),
	&"forest": preload("res://assets/p8d_audio/score_forest.ogg"),
	&"hollow": preload("res://assets/p8d_audio/score_hollow.ogg"),
	&"cave": preload("res://assets/p8d_audio/score_cave.ogg"),
	&"boss": preload("res://assets/p8d_audio/score_boss.ogg"),
}
const CUES := {
	&"grass": preload("res://assets/p8d_audio/cue_grass.ogg"),
	&"path": preload("res://assets/p8d_audio/cue_path.ogg"),
	&"wood": preload("res://assets/p8d_audio/cue_wood.ogg"),
	&"stone": preload("res://assets/p8d_audio/cue_stone.ogg"),
	&"wolf": preload("res://assets/p8d_audio/cue_wolf.ogg"),
	&"slime": preload("res://assets/p8d_audio/cue_slime.ogg"),
}

var _usable := false
var _beds: Array[AudioStreamPlayer] = []
var _bed_ids: Array[StringName] = [&"", &""]
var _loop_streams := {}
var _score: AudioStreamPlayer
var _step: AudioStreamPlayer
var _creature: AudioStreamPlayer
var _river: AudioStreamPlayer
var _score_zone := &""
var _score_wait := 2.4
var _last_point := Vector2.INF
var _last_region := &""
var _step_distance := 0.0
var _step_index := 0
var _enemy_gap := 0.0
var _windup := {}

func _ready() -> void:
	# Dummy alone has no output or playback cleanup thread; MovieWriter
	# explicitly pulls its mix buffers from Dummy to record the game.
	_usable = AudioServer.get_driver_name() != "Dummy" or not Engine.get_write_movie_path().is_empty()
	if not _usable: return
	_beds = [_player(&"AmbientA"), _player(&"AmbientB")]
	_score = _player(&"Score")
	_step = _player(&"Footsteps")
	_creature = _player(&"CreatureCue")
	_river = _player(&"River")
	for id in BEDS:
		var stream: AudioStreamOggVorbis = BEDS[id].duplicate()
		stream.loop = true
		_loop_streams[id] = stream
	_river.stream = _loop_streams[&"bridge"]

func _player(label: StringName) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.name = label
	voice.volume_db = -80.0
	add_child(voice)
	return voice

static func score_zone(region: StringName, boss_active: bool) -> StringName:
	match region:
		&"oak": return &"village"
		&"forest": return &"forest"
		&"hollow": return &"hollow"
		Cave.REGION_ID: return &"boss" if boss_active else &"cave"
	return &""

static func ambient_zone(region: StringName, _point: Vector2, hour: float) -> StringName:
	if region == Cave.REGION_ID: return &"cave"
	if region not in [&"oak", &"forest", &"hollow"]: return &""
	if hour >= 20.0 or hour < 5.5: return &"night"
	if region == &"oak": return &"village"
	return region

static func river_gain(region: StringName, point: Vector2) -> float:
	if region != &"forest" or not Rect2(2112, 0, 306, 576).grow(100).has_point(point):
		return 0.0
	var local := point - FOREST_ORIGIN
	var distance_squared := INF
	for index in range(1, RIVER_AXIS.size()):
		var nearest := Geometry2D.get_closest_point_to_segment(local, RIVER_AXIS[index - 1], RIVER_AXIS[index])
		distance_squared = minf(distance_squared, local.distance_squared_to(nearest))
	# Strongest over the channel, taper into the trees. The forest bed remains
	# audible beneath the loop, independently of time and graphics quality.
	return 0.56 * (1.0 - smoothstep(24.0, 136.0, sqrt(distance_squared)))

func _river_mix(target: float, delta: float) -> void:
	if target > 0.0 and not _river.playing:
		_river.volume_db = -80.0
		_river.play()
	var gain := move_toward(db_to_linear(_river.volume_db), target, delta * 0.78)
	_river.volume_db = linear_to_db(maxf(0.0001, gain))
	if target == 0.0 and gain <= 0.0001 and _river.playing:
		_river.stop()

static func surface(region: StringName, point: Vector2, roads: Array) -> StringName:
	if region == Cave.REGION_ID or (region == &"forest" and RUINS_PATH.has_point(point)):
		return &"stone"
	if region == &"forest" and BRIDGE_DECK.has_point(point):
		return &"wood"
	for road: PackedVector2Array in roads:
		for i in range(1, road.size()):
			if Geometry2D.get_closest_point_to_segment(point, road[i - 1], road[i]).distance_squared_to(point) <= 324.0:
				return &"path"
	return &"grass"

func update_scene(game: Node, delta: float, allow_actions: bool) -> void:
	if not _usable: return
	var point: Vector2 = game.player.position
	var region: StringName = game.current_region
	var boss := false
	var battle := false
	var cue_played := false
	_enemy_gap = maxf(0.0, _enemy_gap - delta)
	# Iterate the existing arrays separately instead of allocating a union per frame.
	for roster: Array in [game.combat.threats, game.combat.extra_threats]:
		for threat: Dictionary in roster:
			if not is_instance_valid(threat.actor) or threat.hp <= 0:
				_windup.erase(threat.id)
				continue
			var same_region: bool = (threat.region == Cave.REGION_ID) == (region == Cave.REGION_ID)
			var distance: float = threat.position.distance_to(point) if same_region else INF
			var attacks: bool = threat.windup > 0.0
			if threat.engaged and distance < 170.0: battle = true
			if threat.id == Cave.GUARDIAN_ID:
				boss = threat.engaged and distance < 230.0
			elif threat.kind in [&"wolf", &"slime"]:
				var previous: bool = _windup.get(threat.id, false)
				_windup[threat.id] = attacks
				if allow_actions and attacks and not previous and not cue_played and _enemy_gap <= 0.0 and distance < 125.0:
					if not game.combat._blocked(point, threat.position):
						_one_shot(_creature, threat.kind, lerpf(-11.0, -22.0, distance / 125.0))
						_enemy_gap = 0.45
						cue_played = true
	var new_bed := ambient_zone(region, point, game.clock.hour)
	var ambient_gain := (0.59 if battle else 1.0) if allow_actions else 0.38
	var water := river_gain(region, point)
	_ambient(new_bed, delta, ambient_gain * (1.0 - water * 0.47))
	_river_mix(water * ambient_gain, delta)
	_music(score_zone(region, boss), delta, allow_actions, battle, _enemy_gap > 0.0)
	_steps(game, region, point, allow_actions)

func _ambient(id: StringName, delta: float, gain: float) -> void:
	if id != &"" and id not in _bed_ids:
		var index := 0 if _beds[0].volume_db <= _beds[1].volume_db else 1
		var channel := _beds[index]
		channel.stop()
		channel.volume_db = -80.0
		channel.stream = _loop_streams[id]
		_bed_ids[index] = id
		channel.play()
	for i in range(_beds.size()):
		var player := _beds[i]
		var target := BED_GAIN * gain if id != &"" and _bed_ids[i] == id else 0.0
		var current := db_to_linear(player.volume_db)
		player.volume_db = linear_to_db(maxf(0.0001, move_toward(current, target, delta * 0.48)))
		if target == 0.0 and player.volume_db <= -79.9 and _bed_ids[i] != &"":
			player.stop()
			_bed_ids[i] = &""

func _music(id: StringName, delta: float, allow_actions: bool, battle: bool, warning: bool) -> void:
	if id != _score_zone:
		_score_zone = id
		_score_wait = 0.9 if id == &"boss" else 2.4
	var selected := SCORES.get(id) as AudioStream
	var volume := 0.0
	if allow_actions and selected != null:
		volume = BATTLE_SCORE_GAIN if battle else SCORE_GAIN
		if warning: volume = WARNING_SCORE_GAIN
		_score_wait = maxf(0.0, _score_wait - delta)
	if _score.playing and _score.stream != selected:
		volume = 0.0
	var gain := db_to_linear(_score.volume_db)
	var ramp := 6.0 if warning and gain > volume else (2.0 if battle and gain > volume else 0.65)
	_score.volume_db = linear_to_db(maxf(0.0001, move_toward(gain, volume, delta * ramp)))
	if _score.playing and _score.stream != selected and _score.volume_db <= -79.9:
		_score.stop()
	if allow_actions and not _score.playing and selected != null and _score_wait <= 0.0:
		_score.stream = selected
		_score.play()
		# Ten seconds of score followed by at least twelve seconds without music.
		_score_wait = 22.0 if id == &"boss" else SECONDS_BETWEEN_SCORES

func _steps(game: Node, region: StringName, point: Vector2, allow_actions: bool) -> void:
	var travelled := point.distance_to(_last_point) if _last_point.is_finite() else INF
	var same_region := _last_region == region
	_last_point = point
	_last_region = region
	if not same_region or not allow_actions or travelled > 20.0 or game.player.hp <= 0 or game.mount.state.mounted or game.dodge.active():
		_step_distance = 0.0
		return
	if travelled < 0.04 or game.player.velocity.length_squared() < 100.0: return
	_step_distance += travelled
	var stride := 44.0 if game.player.velocity.length_squared() > 21025.0 else 34.0
	if _step_distance < stride: return
	_step_distance -= stride
	var material := surface(region, point, game.stream.region_at(point).roads)
	_step.pitch_scale = [0.96,1.03,0.99,1.06][_step_index % 4]
	_step_index += 1
	_one_shot(_step, material, -15.0)

func _one_shot(player: AudioStreamPlayer, id: StringName, gain: float) -> void:
	player.stream = CUES[id]
	player.volume_db = gain
	player.play()

func suspend() -> void:
	if not _usable: return
	for player: AudioStreamPlayer in [_beds[0], _beds[1], _score, _step, _creature, _river]:
		player.stop()
	_bed_ids = [&"", &""]
	_score_zone = &""
	_score_wait = 2.4
	_last_point = Vector2.INF
	_last_region = &""
	_step_distance = 0.0
	_enemy_gap = 0.0
	_windup.clear()
