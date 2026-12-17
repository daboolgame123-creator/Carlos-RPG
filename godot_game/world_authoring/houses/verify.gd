extends SceneTree
## Exercise real player sweeps, including an uninterrupted circuit at walking clearance.
const Review = preload("res://world_authoring/houses/review.tscn")
const House = preload("res://world_authoring/houses/house.gd")
var scene
var checks := 0
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok: errors.append(label)

func sweep(point: Vector2, motion: Vector2, target: Node = null) -> bool:
	var hit := KinematicCollision2D.new()
	var blocked: bool = scene.player.test_move(Transform2D(0,point), motion, hit)
	if target == null: return not blocked
	return blocked and hit.get_collider() == target and hit.get_travel().length() > 1.0

func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event)

func run() -> void:
	scene = Review.instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	await physics_frame
	await physics_frame
	var props: Node2D = scene.get_node("Props")
	expect(props.y_sort_enabled and scene.player.get_parent() == props, "sort group")
	expect(scene.camera.zoom == Vector2.ONE, "game camera")
	press(KEY_N)
	expect(scene.night and scene.get_node("Light").color == scene.clock.daylight(),"toggle night")
	press(KEY_N)
	expect(not scene.night and scene.get_node("Light").color == Color.WHITE,"toggle day")
	press(KEY_Q)
	expect(scene.tier == 0,"cycle quality")
	scene.player.position += Vector2(20,30)
	press(KEY_R)
	expect(scene.player.position == scene.get_node("Start").position,"reset")
	var count := 0
	for item in props.get_children():
		if not item is House: continue
		count += 1
		var house := item as House
		var label := str(house.name)
		var front := house.global_position
		var base: CollisionShape2D = house.get_node("Solid/Footprint")
		var size: Vector2 = base.shape.size
		var half := size * 0.5
		var door: Vector2 = house.get_node("Door").global_position
		var sprite: Sprite2D = house.get_node("Art")
		expect(house.z_index == scene.player.z_index and base.position == Vector2(0,-half.y),label+" anchor")
		expect(sprite.scale == Vector2.ONE and sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,label+" pixels")
		expect(house.get_node("ContactShadow").z_index < 0 and house.get_node("CastShadow").z_index < 0,label+" shadows")
		expect(sweep(door + Vector2(0,30),Vector2(0,-30)),label+" reach door")
		expect(sweep(door, Vector2(0,-15),base.get_parent()),label+" stop at wall")
		for direction: Vector2 in [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]:
			var from := base.global_position + direction * (half + Vector2(16,16))
			expect(sweep(from,-direction*24,base.get_parent()),label+" wall "+str(direction))
		var path := [
			front + Vector2(-half.x-12,12), front + Vector2(half.x+12,12),
			front + Vector2(half.x+12,-size.y-12), front + Vector2(-half.x-12,-size.y-12)]
		for i in 4:
			expect(sweep(path[i], path[(i+1)%4]-path[i]),label+" path "+str(i))
		for tier in 3:
			scene.set_quality(tier)
			for dark in [false,true]:
				scene.set_night(dark)
				expect(house.get_node("Windows").visible == dark,label+" light")
				expect((house.get_node("CastShadow").modulate.a < 0.6) == dark,label+" cast")
				scene.player.position = front - Vector2(0,size.y+10)
				scene.present(0.3)
				expect(house.alpha_at(scene.player.position-front-Vector2(0,16)) < 0.4 and sprite.material == house.ink,label+" behind")
				scene.player.position = door
				scene.present(0.3)
				expect(house.slots.is_empty() and sprite.material == null,label+" in front")
		var copy: Node2D = load(house.scene_file_path).instantiate()
		copy.position = Vector2(480,342)
		props.add_child(copy)
		await physics_frame
		expect(copy.get_node("Door").position == door-front and copy.ink != house.ink,label+" duplicate")
		expect(sweep(copy.get_node("Door").global_position,Vector2(0,-15),copy.get_node("Solid")),label+" duplicate body")
		copy.position += Vector2(280,0)
		await physics_frame
		expect(sweep(copy.get_node("Door").global_position,Vector2(0,-15),copy.get_node("Solid")),label+" translated")
		expect(sweep(copy.get_node("Door").global_position-Vector2(280,0),Vector2(0,-15)),label+" previous spot")
		copy.free()
	expect(count == 3,"three variants")
	print("P9_HOUSES ",JSON.stringify({"checks":checks,"errors":errors}))
	quit(0 if errors.is_empty() else 1)
