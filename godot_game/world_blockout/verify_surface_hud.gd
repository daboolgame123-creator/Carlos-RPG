extends SceneTree

const Surface = preload("res://world_blockout/surface.tscn")
const LONG_STATUS := "هذه رسالة تشخيص طويلة لاختبار بقاء آخر سطر داخل لوحة التطوير أثناء تغيير حجم نافذة اللعب. "

var game: Node2D
var checks := 0
var failures: Array[String] = []
var measurements: Array[Dictionary] = []
var capture_dir := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			capture_dir = arg.trim_prefix("--capture-dir=")
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.min_size = Vector2i.ZERO
	root.content_scale_size = Vector2i(640, 360)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	root.size = Vector2i(1366, 768)
	game = Surface.instantiate()
	game.preview_spawn = Vector2(33553, 36513)
	root.add_child(game)
	for i in 12:
		await physics_frame
	game.set_physics_process(false)
	game._diagnostics = true
	game.set_developer_mode(true)
	await _sample("1366-default", Vector2i(1366, 768))
	game.message = LONG_STATUS.repeat(8) + "نهاية رسالة التشخيص"
	await _sample("1366-scroll-top", Vector2i(1366, 768))
	var scroll: ScrollContainer = game._hud_scroll
	var bar := scroll.get_v_scroll_bar()
	_check(bar.visible and bar.max_value > bar.page, "long Arabic text provides vertical scrolling")
	var old_zoom: float = game.camera.target_zoom
	_mouse_wheel(scroll.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	await _settle()
	_check(scroll.scroll_vertical > 0 and is_equal_approx(game.camera.target_zoom, old_zoom),
		"wheel scrolls diagnostics without changing camera zoom")
	scroll.scroll_vertical = ceili(bar.max_value - bar.page)
	await _settle()
	_check(absf(bar.value - (bar.max_value - bar.page)) < 1.1 and bar.value > 0.0,
		"last diagnostic line is reachable")
	_check(game._label.get_global_rect().end.y <= scroll.get_global_rect().end.y + 1.0,
		"text bottom fits inside the scrollport at the end of scroll")
	await _capture("1366-scroll-bottom")
	_mouse_wheel(root.get_visible_rect().size * Vector2(0.74, 0.65), MOUSE_BUTTON_WHEEL_UP)
	await _settle()
	_check(game.camera.target_zoom > old_zoom, "wheel still zooms outside diagnostics")
	var hud_before: Rect2 = game._hud.get_global_rect()
	var toolbar_before: Rect2 = game._toolbar.get_global_rect()
	game.camera.position += Vector2(260, 180)
	game.camera.zoom = Vector2.ONE * 2.4
	game.camera.target_zoom = 2.4
	game.camera.force_update_scroll()
	await _settle()
	_check(hud_before.is_equal_approx(game._hud.get_global_rect())
		and toolbar_before.is_equal_approx(game._toolbar.get_global_rect()),
		"camera follow and zoom leave HUD screen bounds unchanged")

	game.camera.position = Vector2.ZERO
	game.camera.reset_view()
	await _sample("1280x720", Vector2i(1280, 720))
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	await _sample("1024x768", Vector2i(1024, 768))
	await _sample("1600x540", Vector2i(1600, 540))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	await _sample("640x224", Vector2i(640, 224))
	scroll.scroll_vertical = 0
	await _sample("320x240", Vector2i(320, 240))
	await _sample("240x160", Vector2i(240, 160))
	await _sample("176x144", Vector2i(176, 144))
	game.message = "رسالة قصيرة بعد تغيير حجم النافذة"
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	await _sample("1366-restored", Vector2i(1366, 768))
	_check(not bar.visible, "scrollbar disappears when the diagnostics fit again")
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	await _sample("1366-full-frame", Vector2i(1366, 768))
	game.message = LONG_STATUS.repeat(8) + "نهاية رسالة التشخيص"
	await _sample("1366-full-scroll", Vector2i(1366, 768))
	scroll.scroll_vertical = ceili(bar.max_value - bar.page)
	await _settle()
	await _capture("1366-full-last-line")
	_check(game._hud.layout_direction == Control.LAYOUT_DIRECTION_RTL
		and game._toolbar.layout_direction == Control.LAYOUT_DIRECTION_RTL, "HUD and primary controls use RTL")
	_check(game._developer_button.global_position.x > game._map_button.global_position.x,
		"RTL places the primary action on the right")
	game._map_button.pressed.emit()
	_check(game._map.visible and not game._hud_root.visible, "map hides diagnostics and toolbar")
	game._map.close_requested.emit()
	_check(game._hud_root.visible and not game._map.visible, "map restores diagnostics and toolbar")
	print("CARLOS_SURFACE_HUD ", "PASS" if failures.is_empty() else "FAIL", " ",
		JSON.stringify({"checks": checks, "errors": failures, "measurements": measurements}))
	quit(0 if failures.is_empty() else 1)

func _sample(name: String, dimensions: Vector2i) -> void:
	root.size = dimensions
	game._next_overlay_refresh_ms = 0
	game._refresh_ui()
	await _settle()
	var viewport := root.get_visible_rect()
	var panel: Rect2 = game._hud.get_global_rect()
	var map_button: Rect2 = game._map_button.get_global_rect()
	var developer_button: Rect2 = game._developer_button.get_global_rect()
	_check(root.size == dimensions, "%s exercises requested physical size" % name)
	_check(viewport.grow(0.1).encloses(panel) and panel.has_area(), "%s full panel is inside the viewport" % name)
	_check(viewport.grow(0.1).encloses(map_button) and viewport.grow(0.1).encloses(developer_button),
		"%s both developer controls are inside the viewport" % name)
	_check(not panel.grow(-0.1).intersects(map_button) and not panel.grow(-0.1).intersects(developer_button),
		"%s toolbar buttons have clear pointer targets" % name)
	measurements.append({"case": name, "screen": str(root.size), "logical": str(viewport.size),
		"panel": str(panel), "scrollable": game._hud_scroll.get_v_scroll_bar().visible})
	await _capture(name)

func _settle() -> void:
	for i in 10:
		await process_frame

func _capture(name: String) -> void:
	if capture_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	# Keep-aspect rendering can leave a single letterbox pixel at 1366x768.
	var difference := root.size - image.get_size()
	_check(difference.x in [0, 1] and difference.y in [0, 1], name + " screenshot records the rendered viewport")
	_check(image.save_png(capture_dir.path_join(name + ".png")) == OK, name + " screenshot saved")

func _mouse_wheel(at: Vector2, button: MouseButton) -> void:
	root.notify_mouse_entered()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = button
	wheel.pressed = true
	wheel.position = at
	wheel.global_position = at
	root.push_input(wheel, true)
	wheel = wheel.duplicate()
	wheel.pressed = false
	root.push_input(wheel, true)

func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures.append(description)
		print("CHECK FAILED: ", description)
