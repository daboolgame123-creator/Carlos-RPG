extends SceneTree
const Design=preload("res://world/wind_plateau_design.gd")
const Preview=preload("res://world/wind_plateau_preview.tscn")
var errors: Array[String]=[]
var checks:=0
var moved:=0.0
var scene: Node2D
var query:=PhysicsShapeQueryParameters2D.new()

func _initialize() -> void:
	call_deferred("run")

func expect(ok: bool,message: String) -> void:
	checks+=1
	if not ok: errors.append(message)

func blocked(p: Vector2) -> bool:
	query.transform=Transform2D(0.0,p)
	return not scene.get_world_2d().direct_space_state.intersect_shape(query,1).is_empty()

func verify_route(route: PackedVector2Array,label: String) -> void:
	for i in range(route.size()-1):
		var a:=route[i]
		var b:=route[i+1]
		var steps:=maxi(1,ceili(a.distance_to(b)/2.0))
		for j in range(steps+1):
			var p:=a.lerp(b,float(j)/steps)
			expect(not blocked(p),label+" blocked at "+str(p))

func walk_route(route: PackedVector2Array,label: String) -> void:
	for i in range(route.size()-1):
		var a:=route[i]
		var b:=route[i+1]
		var steps:=maxi(1,ceili(a.distance_to(b)/3.0))
		for j in range(1,steps+1):
			var next:=a.lerp(b,float(j)/steps)
			var motion: Vector2=next-scene.player.position
			var contact: KinematicCollision2D=scene.player.move_and_collide(motion)
			expect(contact==null and scene.player.position.distance_to(next)<0.05,label+" real body at "+str(next))
			if contact!=null: return
			moved+=motion.length()

func run() -> void:
	scene=Preview.instantiate()
	scene.automated=true
	root.add_child(scene)
	await physics_frame
	await physics_frame
	var disc:=CircleShape2D.new()
	disc.radius=10.05
	query.shape=disc
	query.collision_mask=1
	var main:=Design.main_route()
	var side:=Design.side_route()
	expect(main[0]==Vector2(Design.SOUTH) and main[-1]==Vector2(Design.EAST),"intended approaches")
	expect(side[0]==main[2] and side[-1]==main[4],"connected optional loop")
	expect(scene.design.image().get_size()==Design.SIZE,"native raster dimensions")
	var second:=Design.new()
	second.paint()
	expect(scene.design.image().get_data()==second.image().get_data(),"deterministic image")
	expect(scene.design.solids==second.solids and scene.design.polygon_solids==second.polygon_solids,"deterministic physics geometry")
	verify_route(main,"main horse-sized clearance")
	verify_route(side,"optional horse-sized clearance")
	for x in range(10,Design.SIZE.x,8):
		expect(blocked(Vector2(x,0)) and blocked(Vector2(x,Design.SIZE.y-1)),"sealed horizontal boundary "+str(x))
	for y in range(10,Design.SIZE.y,8):
		expect(blocked(Vector2(0,y)) and blocked(Vector2(Design.SIZE.x-1,y)),"sealed vertical boundary "+str(y))
	for pos: Vector2 in [Vector2(410,180),Vector2(800,275),Vector2(250,420),Vector2(1300,465),Vector2(350,80),Vector2(950,65)]:
		expect(blocked(pos),"solid visual mass "+str(pos))
	expect(not blocked(Vector2(Design.TOWER_VIEW)) and not blocked(Vector2(Design.LOOKOUT)),"reachable landmark approaches")
	# Actual body moves the main road out and optional loop back. No teleport
	# between segments; terrain query also checks a conservative 10px disc.
	walk_route(main,"outbound")
	walk_route(PackedVector2Array([main[-1],main[4]]),"return approach")
	var reverse:=side.duplicate()
	reverse.reverse()
	walk_route(reverse,"return via tower")
	walk_route(PackedVector2Array([main[2],main[1],main[0]]),"return to start")
	expect(scene.player.position.distance_to(Vector2(Design.SOUTH))<0.1 and moved>1000.0,"complete two-way exploration loop")
	var digest:=HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(scene.design.image().get_data())
	var hash:=digest.finish().hex_encode()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			expect(scene.design.image().save_png(folder.path_join("wind-plateau.png"))==OK,"PNG proof")
			var crop: Image=scene.design.image().get_region(Rect2i(245,105,380,285))
			expect(crop.save_png(folder.path_join("watchtower.png"))==OK,"watchtower detail")
			var report:=FileAccess.open(folder.path_join("geometry.json"),FileAccess.WRITE)
			expect(report!=null,"write geometry proof")
			if report!=null: report.store_string(JSON.stringify({"checks":checks,"errors":errors,"raster_sha256":hash,"distance":moved,"rectangles":scene.design.solids.size(),"polygons":scene.design.polygon_solids.size()}))
	print("CARLOS_WIND_PLATEAU ",JSON.stringify({"checks":checks,"errors":errors,"raster_sha256":hash,"distance":moved,"rectangles":scene.design.solids.size(),"polygons":scene.design.polygon_solids.size()}))
	scene.free()
	quit(0 if errors.is_empty() else 1)
