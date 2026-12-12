extends SceneTree
## Native inputs, actual scene, synthetic non-persistent save root.
const GAME = preload("res://game.tscn")
const Quality = preload("res://presentation/p8d_slice_quality.gd")
var checked := 0
var errors: Array[String] = []
var shots: Dictionary = {}
var n: Node
var output := ""
var rendered := false

func _initialize() -> void:
	call_deferred("_run")

func expect(ok: bool, label: String) -> void:
	checked += 1
	if not ok: errors.append(label)

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode=code
	event.pressed=true
	n._unhandled_input(event)

func save_picture(name: String) -> void:
	if not rendered: return
	for i in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := output.path_join(name+".png")
	expect(not image.is_empty() and image.save_png(path)==OK,"actual presentation picture "+name)
	shots[name]={"width":image.get_width(),"height":image.get_height(),"sha256":FileAccess.get_sha256(path)}

func scene_at(point: Vector2, hour: float) -> void:
	n.player.position=point
	n.player.velocity=Vector2.ZERO
	n.player.reset_physics_interpolation()
	n.clock.hours=hour
	n._activate_player_camera()
	n._update_context(false)
	n._update_environment()
	n._update_p8_review_presentation(0.24)
	n.hud._toast_card.hide()

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	rendered=DisplayServer.get_name()!="headless"
	if OS.get_environment("CARLOS_P8D_TEST")!="1" or args.is_empty() or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")):
		quit(2); return
	output=args[0]
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK or ("--render" in args and not rendered):
		quit(2);return
	n=GAME.instantiate()
	n.boot_mode=&"fresh"
	n.persistence_enabled=false
	n.character_id="p8dsliceproof"
	n.initial_character_name="رحّال الغابة"
	root.add_child(n)
	current_scene=n
	n.set_process(false)
	n.set_physics_process(false)
	expect(n.session_started and not n.persistence_enabled,"actual scene in non-persistent mode")
	expect(Quality.read()==Quality.FULL and n._slice_quality==Quality.FULL,"isolated product defaults preserve full")
	expect(Quality.normalize("bad")==Quality.FULL and Quality.normalize(-1)==Quality.FULL,"invalid preferences use known default")
	n._update_context(false)
	expect(n.hud._guard_card.visible and n.hud._dodge_card.visible and n.hud._guard_card.modulate.a<0.8 and n.hud._dodge_card.modulate.a<0.8,"quieter banners stay visible and legible during idle travel")
	expect(n.hud._help_rows[-1].text.contains("F7"),"graphics key appears in Arabic help")
	await save_picture("village-day")
	n.hud.set_slice_combat_focus(true)
	n.hud.show_sword_guard(true,true,false)
	n.hud.show_dodge(false,true)
	expect(n.hud._guard_card.visible and n.hud._guard_label.text.contains("مستمر") and n.hud._dodge_card.visible and is_equal_approx(n.hud._guard_card.modulate.a,1.0) and is_equal_approx(n.hud._dodge_card.modulate.a,1.0),"combat guard and dodge keep their visible labels")
	n.hud.set_slice_combat_focus(false)
	n.hud.show_special("قدرة",false,0,1,true,100)
	expect(n.hud._momentum_caption.get_parent().visible and n.hud._momentum_caption.text.contains("Q"),"earned special is discoverable even outside combat")
	n.hud.show_special("قدرة",false,0,1,false,-1)
	expect(n.hud._special_card.visible and n.hud._special_label.text.contains("قليل"),"legacy timed special reports insufficient stamina even outside combat")
	expect(n.stream.ensure_region(&"forest"),"real forest loaded")
	scene_at(Vector2(2311,306),11.0)
	await save_picture("bridge-day-full")
	scene_at(Vector2(2311,306),23.0)
	await save_picture("bridge-night-full")
	var before: Dictionary=n._snapshot.capture(n)
	var art: Node2D=n._p8_bridge_art
	key(KEY_F7)
	expect(n._slice_quality==Quality.LOW and not art.decorative_motion,"native F7 selects low effects")
	n.hud._toast_card.hide()
	await save_picture("bridge-night-low")
	key(KEY_F7)
	expect(n._slice_quality==Quality.BALANCED and art.decorative_motion,"native F7 selects balanced effects")
	key(KEY_F7)
	expect(n._slice_quality==Quality.FULL and art.decorative_motion,"native F7 cycles back to full")
	expect(before==n._snapshot.capture(n),"changing decorative quality did not change save or simulation state")
	expect(not FileAccess.file_exists(Quality.FILE),"synthetic non-persistent test did not write settings")
	expect(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves"))==false,"synthetic run did not write saves")
	n.queue_free()
	await process_frame
	var row:={"checks":checked,"errors":errors,"rendered":rendered,"shots":shots}
	var encoded:=JSON.stringify(row)
	var f:=FileAccess.open(output.path_join("presentation.json"),FileAccess.WRITE)
	if f!=null: f.store_line(encoded)
	print("P8D_PRESENTATION ",encoded)
	quit(0 if not f==null and errors.is_empty() else 1)
