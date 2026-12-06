extends SceneTree
## Confirm actual damage-generated sparks survive in the rendered cave at
## 120ms. Toggle only their visibility for a same-scene pixel comparison.
## Fixture damage uses the authoritative path; full attack timing is verified
## in verify_hit_feedback. No human taste/quality claim.
const Scene=preload("res://game.tscn")
const Cave=preload("res://cave_interior.gd")
const Hit=preload("res://hit_feedback.gd")
var world: Node
var folder:=""
var errors: Array[String]=[]
var records: Array[Dictionary]=[]

func _initialize() -> void: call_deferred("run")

func capture(label: String) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img.save_png(folder.path_join(label+".png"))!=OK: errors.append("capture "+label)
	img.convert(Image.FORMAT_RGBA8)
	return img

func changed_pixels(a: Image,b: Image) -> int:
	if a.get_size()!=b.get_size(): return -1
	var x:=a.get_data()
	var y:=b.get_data()
	var count:=0
	for i in range(0,x.size(),4):
		if maxi(absi(int(x[i])-int(y[i])),maxi(absi(int(x[i+1])-int(y[i+1])),absi(int(x[i+2])-int(y[i+2]))))>8:
			count+=1
	return count

func check_cue(threat: Dictionary,style: StringName) -> void:
	var actor: Node=threat.actor
	if not is_instance_valid(actor) or actor.hp<=1:
		errors.append("invalid fixture "+str(style))
		return
	actor.clear_hit_feedback()
	world.player.position=actor.position-Vector2(30,0)
	world.player.reset_physics_interpolation()
	world._activate_player_camera()
	world._update_context()
	world._update_environment()
	world.hud._toast_card.hide()
	actor.facing=Vector2.LEFT
	var old_hp: int=actor.hp
	var old_position: Vector2=actor.position
	world.combat.hit_audio.advance(1.0)
	var damage: int=2 if style==Hit.ARMOR else 1
	var hit: bool=world.combat.damage_threat(threat,actor,damage,&"sword",world.player.position,false,style==Hit.HEAVY)
	if not hit or actor.hp>=old_hp or actor.hit_feedback.kind!=style:
		errors.append("wrong damage cue "+str(style))
		return
	# Exclude unrelated floating damage text from the image comparison.
	if is_instance_valid(actor.damage_numbers):
		actor.damage_numbers.hide()
		actor.damage_numbers.set_process(false)
	world.hud._toast_card.hide()
	await capture(str(style)+"-contact")
	actor.advance_hit_feedback(0.12)
	var overlay: Node2D=actor._hit_spark_view
	if not is_instance_valid(overlay) or not overlay.visible:
		errors.append("missing spark at 120ms "+str(style))
		return
	var on:=await capture(str(style)+"-120ms")
	overlay.hide()
	var off:=await capture(str(style)+"-120ms-no-sparks")
	overlay.show()
	var changed:=changed_pixels(on,off)
	if changed<12 or changed>on.get_width()*on.get_height()*0.01:
		errors.append("spark area not visible/localized "+str(style)+" "+str(changed))
	actor.advance_hit_feedback(1.0)
	await capture(str(style)+"-settled")
	if overlay.visible or actor.hit_feedback.active() or actor.position!=old_position:
		errors.append("effect failed to expire or moved collision "+str(style))
	records.append({"kind":str(style),"changed_pixels_at_120ms":changed,"image_size":str(on.get_size()),"hp_loss":old_hp-actor.hp,"position_unchanged":actor.position==old_position})

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): folder=arg.trim_prefix("--output=")
	if folder.is_empty() or DisplayServer.get_name()=="headless": quit(2); return
	DirAccess.make_dir_recursive_absolute(folder)
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.stream.ensure_region(&"hollow")
	world.player.position=Cave.OUTSIDE_PORTAL
	if not world._cross_cave(true):
		errors.append("cave entry failed")
	else:
		if world._cave_fade_tween!=null and world._cave_fade_tween.is_valid(): world._cave_fade_tween.kill()
		world._cave_fade.modulate.a=0.0
		world.combat.lifecycle.advance(world.clock.hours,world.player.position)
		var goblin: Dictionary=world.combat.threats[4]
		await check_cue(goblin,Hit.NORMAL)
		await check_cue(goblin,Hit.HEAVY)
	world.player.position=Cave.EXIT_POINT+Vector2(0,-24)
	if not world._cross_cave(false):
		errors.append("cave exit failed")
	else:
		if world._cave_fade_tween!=null and world._cave_fade_tween.is_valid(): world._cave_fade_tween.kill()
		world._cave_fade.modulate.a=0.0
		world.combat.lifecycle.advance(world.clock.hours,world.player.position)
		await check_cue(world.combat.extra_threats[1],Hit.ARMOR)
	var proof: Dictionary={"records":records,"errors":errors,"method":"actual damage; same-scene local spark on/off RGB comparison at 120ms; fixed simulation"}
	if records.size()!=3: errors.append("missing cue records")
	var file:=FileAccess.open(folder.path_join("preview.json"),FileAccess.WRITE)
	if file==null: errors.append("preview file")
	else: file.store_string(JSON.stringify(proof,"\t"))
	print("CARLOS_HIT_READABILITY ",JSON.stringify(proof))
	world.free()
	quit(0 if errors.is_empty() else 1)
