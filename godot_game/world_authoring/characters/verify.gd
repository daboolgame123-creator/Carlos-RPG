extends SceneTree

var lab
var checks := 0
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: errors.append(label)

func press(key: Key, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	event.echo = echo
	root.push_input(event)

func spans(image: Image, y: int) -> int:
	var count := 0
	var solid := false
	for x in image.get_width():
		var pixel := image.get_pixel(x, y).a > 0
		if pixel and not solid: count += 1
		solid = pixel
	return count

func inspect(figure: Node2D, density: int) -> void:
	var label := str(figure.name)
	var body: Sprite2D = figure.get_node("Body")
	var img := body.texture.get_image()
	var size := Vector2i(16,32) * density
	check(img.get_size() == size, label + " grid")
	check(img.get_used_rect().size.y == size.y, label + " full height")
	check(body.scale == Vector2.ONE / density and body.offset * body.scale == Vector2(-8,-32),
		label + " shared origin")
	check(body.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and not img.has_mipmaps(), label + " sampling")
	var binary := true
	var palette := {}
	for y in size.y:
		for x in size.x:
			var color := img.get_pixel(x,y)
			if color.a == 1: palette[color] = true
			elif color.a != 0: binary = false
	check(binary and img.get_used_rect().size.x < size.x, label + " transparent background")
	check(palette.size() <= 16 if density == 1 else palette.size() > 16, label + " palette")
	check(spans(img, 15 * density) == 3, label + " independent hands")
	# On A both soles share the bottom row. B/C place the far sole one source pixel higher.
	var soles := 2 if density == 1 else 1
	check(spans(img, 27 * density) == 2 and spans(img, size.y-1) == soles and spans(img, size.y-2) == 2, label + " boots and grounded sole")
	check(not figure is CollisionObject2D and figure.find_children("*","CollisionObject2D",true,false).is_empty(), label + " art only")
	for slot in ["Head","Chest","Belt","NearHand","FarHand"]:
		var marker: Marker2D = figure.get_node(slot)
		var p := Vector2i(body.to_local(marker.global_position) - body.offset)
		check(img.get_pixelv(p).a == 1, label + " " + slot)
	check(figure.get_node("Contact").z_index < 0 and figure.get_node("Cast").z_index < 0, label + " shadows")
	print(label, " palette ", palette.size(), " bounds ", img.get_used_rect())

func run() -> void:
	lab = preload("review.tscn").instantiate()
	root.add_child(lab)
	await physics_frame
	await physics_frame
	check(lab.lineup.size() == 4 and lab.player.uses_classic_player_art(), "live reference")
	check(not lab.stage.is_physics_processing() and not lab.stage.is_processing_unhandled_key_input(), "no drive or duplicate keys")
	check(lab.camera.zoom == Vector2.ONE and lab.stage.get_node("Props").y_sort_enabled, "initial camera and depth")
	check(lab.get_node("Overlay/Guide").size == Vector2(640,360), "caption area")
	for i in range(1,4):
		inspect(lab.lineup[i], 1 if i == 1 else 2)
	press(KEY_N,true)
	check(not lab.stage.night, "ignore repeats")
	for dark in [false,true]:
		if dark: press(KEY_N)
		check(lab.stage.clock.hours == (22.0 if dark else 12.0) and lab.stage.get_node("Light").color == lab.stage.clock.daylight(), "clock")
		for i in range(1,4):
			var figure: Node2D = lab.lineup[i]
			check(figure.get_node("Body").self_modulate == lab.Ink.visibility_tint(float(dark),0.0), "visibility")
			check(is_equal_approx(figure.get_node("Cast").modulate.a, 0.45 if dark else 1.0), "cast attenuation")
		for place in range(1,4):
			press(KEY_0 + place)
			var home: Node2D = lab.stage.get_node("Props/" + lab.HOMES[place-1])
			check(home.get_node("Windows").visible == dark, "window light")
			var door: Vector2 = home.get_node("Door").global_position
			for index in 4:
				var who: Node2D = lab.lineup[(6-index)%4]
				check(who.global_position == door, "same threshold %s %s" % [home.name, who.name])
				press(KEY_Z)
				check(lab.camera.zoom == Vector2(4,4) and who.global_position == door, "detail anchor")
				press(KEY_Z)
				press(KEY_SPACE)
		press(KEY_0)
		check(lab.camera.zoom == Vector2.ONE and lab.camera.position == lab.stage.get_node("Start").position, "road view")
	press(KEY_S)
	press(KEY_H)
	check(lab.player.self_modulate == Color.BLACK and not lab.get_node("Overlay").visible, "outline and clean mode")
	press(KEY_R)
	check(not lab.stage.night and lab.get_node("Overlay").visible and lab.player.self_modulate == Color.WHITE, "reset")
	for i in 4:
		check(lab.lineup[i].position == Vector2(339+90*i,304), "original lineup")
	print("P9_CHARACTERS ", JSON.stringify({"checks":checks,"errors":errors}))
	quit(0 if errors.is_empty() else 1)
