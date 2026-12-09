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

# Exact fixture derived from the already verified 02A1 geometry.
# A visual polish must not move, add or remove collision geometry.
func verify_baseline_geometry() -> void:
	var expected: Array[Rect2i]=[
		Rect2i(374,129,72,105),
		Rect2i(357,234,11,10),
		Rect2i(450,234,11,10),
		Rect2i(74,215,16,21),
		Rect2i(137,237,16,21),
		Rect2i(212,200,16,21),
		Rect2i(252,285,16,21),
		Rect2i(84,303,16,21),
		Rect2i(550,230,16,21),
		Rect2i(575,272,16,21),
		Rect2i(952,143,16,21),
		Rect2i(1042,181,16,21),
		Rect2i(1232,190,16,21),
		Rect2i(1332,183,16,21),
		Rect2i(1427,231,16,21),
		Rect2i(582,495,16,21),
		Rect2i(804,511,16,21),
		Rect2i(984,463,16,21),
		Rect2i(1067,505,16,21),
		Rect2i(1082,410,16,21),
		Rect2i(117,535,16,21),
		Rect2i(342,534,16,21),
		Rect2i(300,243,20,10),
		Rect2i(345,274,20,10),
		Rect2i(520,284,20,10),
		Rect2i(590,319,20,10),
		Rect2i(945,292,20,10),
		Rect2i(1170,249,20,10),
		Rect2i(1365,349,20,10),
		Rect2i(745,512,20,10),
		Rect2i(890,456,20,10),
		Rect2i(552,424,20,10),
		Rect2i(130,171,20,10),
		Rect2i(0,0,1536,8),
		Rect2i(0,568,1536,8),
		Rect2i(0,8,8,560),
		Rect2i(1528,8,8,560)
	]
	expect(scene.design.solids==expected,"all 37 rectangle colliders unchanged from 02A1")
	var hulls: Array[PackedVector2Array]=[
		PackedVector2Array([Vector2(65,67),Vector2(205,18),Vector2(560,6),Vector2(720,47),Vector2(720,65),Vector2(700,104),Vector2(530,122),Vector2(230,146),Vector2(105,138),Vector2(65,85)]),
		PackedVector2Array([Vector2(760,72),Vector2(770,12),Vector2(1055,12),Vector2(1190,55),Vector2(1220,108),Vector2(1220,126),Vector2(1090,140),Vector2(830,122),Vector2(760,90)]),
		PackedVector2Array([Vector2(680,235),Vector2(750,205),Vector2(868,217),Vector2(920,256),Vector2(920,274),Vector2(893,323),Vector2(820,348),Vector2(730,332),Vector2(684,292),Vector2(680,253)]),
		PackedVector2Array([Vector2(70,438),Vector2(100,357),Vector2(217,328),Vector2(369,347),Vector2(493,400),Vector2(535,460),Vector2(535,478),Vector2(450,514),Vector2(178,508),Vector2(70,456)]),
		PackedVector2Array([Vector2(1150,396),Vector2(1295,363),Vector2(1410,391),Vector2(1475,469),Vector2(1475,487),Vector2(1440,544),Vector2(1260,535),Vector2(1160,495),Vector2(1150,414)])
	]
	expect(scene.design.polygon_solids.size()==hulls.size(),"five cliff hulls retained")
	for i in range(mini(hulls.size(),scene.design.polygon_solids.size())):
		var actual: PackedVector2Array=scene.design.polygon_solids[i]
		var expected_hull: PackedVector2Array=hulls[i]
		expect(actual.size()==expected_hull.size(),"cliff vertex count "+str(i))
		for v in expected_hull: expect(actual.has(v),"unchanged cliff vertex "+str(i)+":"+str(v))

func verify_art() -> void:
	var raster: Image=scene.design.image()
	var colors: Dictionary={}
	var marker_count:=0
	for y in range(raster.get_height()):
		for x in range(raster.get_width()):
			var c:=raster.get_pixel(x,y)
			if c==Color("#d90195") or c==Color("#d90196"): marker_count+=1
			if x%4==0 and y%4==0: colors[c]=true
	expect(marker_count==0,"no temporary rock masks leak into rendered image")
	expect(colors.size()>=120,"layered palette has mineral, earth, foliage and masonry variation")
	print("CARLOS_WIND_ART ",JSON.stringify({"sampled_colors":colors.size(),"marker_pixels":marker_count}))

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
	verify_baseline_geometry()
	verify_art()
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
			var cliff: Image=scene.design.image().get_region(Rect2i(600,145,460,270))
			expect(cliff.save_png(folder.path_join("cliffs.png"))==OK,"cliff and terrain detail")
			var report:=FileAccess.open(folder.path_join("geometry.json"),FileAccess.WRITE)
			expect(report!=null,"write geometry proof")
			if report!=null: report.store_string(JSON.stringify({"checks":checks,"errors":errors,"raster_sha256":hash,"distance":moved,"rectangles":scene.design.solids.size(),"polygons":scene.design.polygon_solids.size()}))
	print("CARLOS_WIND_PLATEAU ",JSON.stringify({"checks":checks,"errors":errors,"raster_sha256":hash,"distance":moved,"rectangles":scene.design.solids.size(),"polygons":scene.design.polygon_solids.size()}))
	scene.free()
	quit(0 if errors.is_empty() else 1)
