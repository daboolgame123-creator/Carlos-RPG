extends SceneTree
## Isolated visual evidence, also runnable unchanged against35aac2a9.
const Scene = preload("res://game.tscn")
const Cave = preload("res://cave_interior.gd")
const Codec = preload("res://save_codec.gd")
var folder := ""
var shots := []

func _initialize() -> void: call_deferred("run")

func shot(n: Node, label: String) -> void:
	n._update_context(); n._update_environment(); n._process(0)
	n.hud._toast_card.hide()
	n._activate_player_camera()
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(folder.path_join(label+".png"))
	shots.append({"name":label,"position":str(n.player.position),"light":str(n._light.color),"saved":error == OK})

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): folder = arg.trim_prefix("--output=")
	if DisplayServer.get_name() == "headless" or folder.is_empty(): quit(2); return
	DirAccess.make_dir_recursive_absolute(folder)
	var n = Scene.instantiate()
	n.boot_mode = &"fresh"; n.persistence_enabled = false
	root.add_child(n)
	n.set_process(false); n.set_physics_process(false); n.clock.set_process(false)
	await shot(n,"surface-town")
	n.stream.ensure_region(&"hollow"); n.player.position = Cave.RETURN_POINT
	await shot(n,"surface-gate")
	n._camera.offset = Vector2(65,-110)
	await shot(n,"surface-facade")
	n._camera.offset = Vector2.ZERO
	n.player.position = Cave.OUTSIDE_PORTAL; n._interact()
	await shot(n,"interior-entry")
	n.player.position = Cave.ORIGIN+Vector2(480,340)
	await shot(n,"interior-hall")
	# A real base-reader save for compatibility evidence; never the owner slot.
	var state: Dictionary = n._snapshot.capture(n)
	var valid: Dictionary = n._snapshot.validate(state)
	var encoded := Codec.encode(state)
	if valid.ok and encoded.ok:
		var save := FileAccess.open(folder.path_join("interior.carlos"),FileAccess.WRITE)
		save.store_buffer(encoded.bytes)
	n.player.position = Cave.ORIGIN+Vector2(832,336)
	await shot(n,"crystals")
	n._toggle_atlas()
	await shot(n,"atlas")
	n.atlas.close()
	n.player.position = Cave.ORIGIN+Vector2(480,668); n._interact()
	await shot(n,"surface-return")
	var result := {"screenshots":shots,"state_valid":valid.ok,"godot":Engine.get_version_info().string}
	var file := FileAccess.open(folder.path_join("preview.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(result,"\t"))
	n.free()
	quit(0 if valid.ok and shots.all(func(s): return s.saved) else 1)
