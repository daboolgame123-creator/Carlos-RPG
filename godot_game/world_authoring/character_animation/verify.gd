extends SceneTree
const Lab = preload("lab.tscn")
const Art = preload("view.gd")
const DELTA := 1.0 / 60.0
var lab
var checks := 0
var errors: Array[String] = []
var contact_drift := {}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors.append(label)

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event)

func sheet(texture: Texture2D, columns: int, idle: bool) -> void:
	var image := texture.get_image()
	check(image.get_size() == Art.CELL * Vector2i(columns, 4) and not image.has_mipmaps(), "atlas dimensions")
	for row in 4:
		var unique := {}
		for column in columns:
			var rect := Rect2i(Vector2i(column, row) * Art.CELL, Art.CELL)
			var cel := image.get_region(rect)
			var bounds := cel.get_used_rect()
			var legal := bounds.position.x > 0 and bounds.position.y > 0 and bounds.end.x < 64 and bounds.end.y < 96
			var binary := true
			for y in Art.CELL.y:
				for x in Art.CELL.x:
					var alpha := cel.get_pixel(x, y).a
					if alpha != 1.0 and alpha != 0.0: binary = false
			check(legal and binary and bounds.size.y >= 53, "transparent cell %s %d %d" % [idle, row, column])
			unique[cel.get_data().hex_encode()] = true
		check(unique.size() == columns, "unique frames %s %d" % [idle, row])

func contacts() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world_authoring/character_animation/poses.json"))
	check(data.origin == [32.0,72.0] and data.cell == [64.0,96.0], "metadata grid")
	for row in 4:
		var heading: Vector2 = lab.DIRECTIONS[row]
		var anchors: Array = data.support_px[row]
		var distance: float = data.cycle_world_px[row]
		check(is_equal_approx(distance, Art.TRAVEL[row]), "playback matches authoring")
		var max_drift := 0.0
		for half in 2:
			var positions: Array[Vector2] = []
			for index in range(half*4, half*4+4):
				var p := Vector2(float(anchors[index][0]), float(anchors[index][1]))
				var cel := Art.WALK.get_image().get_region(Rect2i(Vector2i(index,row)*Art.CELL,Art.CELL))
				# On heel contact the pivot can lie just below the visible toe.
				var near_ink := cel.get_region(Rect2i(Vector2i(p)-Vector2i(2,4),Vector2i(5,6))).get_used_rect().has_area()
				check(near_ink, "foot contact falls on the boot")
				positions.append(heading * (index+0.5) * distance/8.0 + (p-Art.ORIGIN)*0.5)
			for a in positions:
				for b in positions:
					max_drift = maxf(max_drift, a.distance_to(b))
		contact_drift[data.directions[row]] = snappedf(max_drift, 0.01)
		check(max_drift <= (4.0 if row in [0,3] else 0.6), "sampled stance spread")

func route(quality: int, use_candidate: bool) -> PackedVector2Array:
	var path := PackedVector2Array()
	lab.reset()
	lab.set_art(use_candidate)
	lab.stage.set_quality(quality)
	for segment in [Vector2.UP, Vector2.LEFT, Vector2.DOWN, Vector2.RIGHT, Vector2.ZERO]:
		for index in 46:
			await physics_frame
			lab.step(segment, DELTA)
			path.append(lab.player.position)
			if index == 45 and segment.is_zero_approx():
				check(not lab.painted.walking, "stop")
			if segment == Vector2.UP and index > 40:
				check(not lab.painted.walking, "reed wall stops phase")
	return path

func run() -> void:
	lab = Lab.instantiate()
	root.add_child(lab)
	lab.set_physics_process(false)
	await physics_frame
	sheet(Art.WALK, Art.FRAMES, false)
	sheet(Art.IDLE, 3, true)
	contacts()
	check(lab.camera.zoom == Vector2.ONE and lab.painted.sprite.offset == -Art.ORIGIN, "initial view")
	check(lab.painted.sprite.scale == Vector2.ONE*.5 and lab.painted.sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "pixel sampling")
	check(lab.player.uses_classic_player_art() and lab.player.get_child(0) is CollisionShape2D, "real player")
	var base := await route(2, false)
	check(base[1].distance_to(base[0]) > 1.79 and base[1].distance_to(base[0]) < 1.81, "actual 108 world px/s")
	for tier in 3:
		var path := await route(tier, true)
		check(path == base, "same travel, turn and collision across art and tier %d" % tier)
	lab.reset()
	for row in 4:
		lab.step(lab.DIRECTIONS[row], DELTA)
		check(lab.painted.row == row and lab.painted.walking, "walk / turn direction %d" % row)
	lab.step(Vector2.ZERO, DELTA)
	check(not lab.painted.walking and lab.painted.phase == 0.0, "idle without drift")
	key(KEY_N)
	key(KEY_Z)
	key(KEY_Q)
	key(KEY_TAB)
	key(KEY_H)
	key(KEY_X)
	check(lab.stage.night and lab.camera.zoom == Vector2(2,2) and lab.stage.tier == 0, "light, zoom, tier")
	check(not lab.painted.visible and not lab.get_node("Overlay").visible and Engine.time_scale == 0.5, "compare, hide, slow")
	key(KEY_R)
	key(KEY_C)
	var here: Vector2 = lab.player.position
	lab.step(Vector2.RIGHT, DELTA)
	check(not lab.painted.walking and lab.player.position == here, "idle inspection")
	key(KEY_C)
	key(KEY_F)
	lab.step(Vector2.RIGHT, DELTA)
	check(lab.painted.walking and lab.painted.row == 1 and lab.player.position == here, "walk inspection")
	key(KEY_X)
	lab.free()
	check(Engine.time_scale == 1.0, "restore engine clock")
	print("P9_ANIMATION ", JSON.stringify({"checks":checks, "errors":errors, "max_sampled_foot_drift_px":contact_drift}))
	quit(0 if errors.is_empty() else 1)
