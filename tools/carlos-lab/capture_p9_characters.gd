extends SceneTree
## Exercise the same keys as the interactive comparison. Capture the actual window.
const OUT := "res://../docs/evidence/p9-characters/"

func _initialize() -> void:
	run.call_deferred()

func photo(label: String, keys: Array, size := Vector2i(1280,720)) -> void:
	root.size = size
	await process_frame
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = true
		root.push_input(event)
	for i in 8: await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame.get_size() != size or frame.save_png(OUT + label + ".png") != OK:
		push_error(label)
		quit(1)
		return
	print("CAPTURE ", label, " ", size)

func run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	root.mode = Window.MODE_WINDOWED
	await process_frame
	root.size = Vector2i(1280,720)
	await process_frame
	root.add_child(preload("res://world_authoring/characters/review.tscn").instantiate())
	await physics_frame
	await photo("day", [])
	await photo("night", [KEY_N])
	await photo("detail", [KEY_N, KEY_Z])
	await photo("detail-night", [KEY_N])
	await photo("outline", [KEY_N, KEY_S])
	await photo("slate", [KEY_R, KEY_1, KEY_SPACE])
	await photo("gallery", [KEY_R, KEY_2])
	await photo("reed", [KEY_R, KEY_3, KEY_SPACE, KEY_SPACE, KEY_SPACE])
	await photo("small", [KEY_R], Vector2i(640,360))
	quit()
