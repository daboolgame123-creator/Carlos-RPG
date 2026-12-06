extends SceneTree
## Geometry-only acceptance; existing AI playthrough remains a separate gate.
const Cave = preload("res://cave_interior.gd")
const Scene = preload("res://game.tscn")
const Store = preload("res://save_store.gd")
const OLD := [
	Rect2i(12,18,6,4),Rect2i(14,12,2,7),Rect2i(7,5,16,8),
	Rect2i(22,8,4,3),Rect2i(25,6,3,7),Rect2i(4,8,4,4),
	Rect2i(1,1,6,6),Rect2i(6,5,2,2),
]
const OLD_ROCKS := [Vector2i(9,6),Vector2i(20,11),Vector2i(13,8),Vector2i(26,7)]
var checks := 0
var errors: Array[String] = []
var samples := 0

func _initialize() -> void: call_deferred("run")
func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok: errors.append(message)

func game(state := {}) -> Node:
	var n = Scene.instantiate()
	n.boot_mode = &"fresh" if state.is_empty() else &"resume"
	n.incoming_snapshot = state
	n.persistence_enabled = false
	root.add_child(n)
	n.set_process(false); n.set_physics_process(false); n.clock.set_process(false)
	return n

func walk(n: Node, local: Vector2) -> bool:
	var target := Cave.ORIGIN+local
	for i in range(1200):
		var offset: Vector2 = target-n.player.position
		if offset.length() < 2.5: break
		n.player.drive(offset.normalized(),minf(n.progression.walk_speed(),offset.length()*60),1.0/60.0)
		await physics_frame
	var ok: bool = n.player.position.distance_to(target)<3.0 and Cave.contains_floor(n.player.position)
	expect(ok,"blocked physical route to "+str(local)+" actual "+str(n.player.position-Cave.ORIGIN))
	return ok

func run() -> void:
	expect(Cave.ORIGIN == Vector2(8192,4096),"saved anchor changed")
	expect(Cave.BOUNDS == Rect2(7936,3712,1536,1152) and Cave.GRID == Vector2i(48,36),"approved bounds")
	var previous := {}
	for rect in OLD:
		for y in range(rect.position.y,rect.end.y):
			for x in range(rect.position.x,rect.end.x):
				var cell := Vector2i(x,y)
				if cell not in OLD_ROCKS: previous[cell] = true
	for cell in previous:
		expect(Cave.walkable_cell(cell),"old floor removed "+str(cell))
	for cell in OLD_ROCKS:
		expect(not Cave.walkable_cell(cell),"old rock removed "+str(cell))
	var all := {}
	for y in range(Cave.CELL_MIN.y,Cave.CELL_END.y):
		for x in range(Cave.CELL_MIN.x,Cave.CELL_END.x):
			var cell := Vector2i(x,y)
			if Cave.walkable_cell(cell):
				all[cell] = true
				expect(x>Cave.CELL_MIN.x and x<Cave.CELL_END.x-1 and y>Cave.CELL_MIN.y and y<Cave.CELL_END.y-1,"unsealed perimeter "+str(cell))
	expect(all.size() >= 2*previous.size(),"expansion too small")
	var reached := {}
	var frontier: Array[Vector2i] = [Vector2i(15,20)]
	while not frontier.is_empty():
		var cell: Vector2i = frontier.pop_back()
		if reached.has(cell) or not all.has(cell): continue
		reached[cell] = true
		for offset in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			frontier.append(cell+offset)
	expect(reached.size()==all.size(),"disconnected floor")
	for point in [Cave.ARRIVAL,Cave.EXIT_POINT,Cave.GOBLIN_HOME,Cave.ARCHER_HOME,Cave.GUARDIAN_HOME,Cave.CHEST_POINT,Cave.INSCRIPTION_POINT]:
		expect(Cave.contains_floor(point),"legacy point lost "+str(point))
	for lamp in Cave.TORCHES:
		expect(Cave.contains_floor(Cave.ORIGIN+lamp),"torch in solid rock "+str(lamp))
	var n = game()
	n.stream.ensure_region(&"hollow")
	n.player.position = Cave.OUTSIDE_PORTAL
	n._update_context()
	n._interact()
	await physics_frame
	await physics_frame
	expect(n.current_region==Cave.REGION_ID and n.stream.loaded.size()==1,"detached cave entry")
	expect(n.stream.loaded[Cave.REGION_ID].position==Cave.ORIGIN and n.stream.INTERIOR.bounds==Cave.BOUNDS,"canonical scene anchor")
	expect(n._camera.limit_left==int(Cave.BOUNDS.position.x) and n._camera.limit_top==int(Cave.BOUNDS.position.y) and n._camera.limit_right==int(Cave.BOUNDS.end.x) and n._camera.limit_bottom==int(Cave.BOUNDS.end.y),"camera mismatch")
	var query := PhysicsShapeQueryParameters2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 3.0
	query.shape = shape
	query.collision_mask = 1
	for y in range(Cave.CELL_MIN.y,Cave.CELL_END.y):
		for x in range(Cave.CELL_MIN.x,Cave.CELL_END.x):
			var cell := Vector2i(x,y)
			var local := Vector2(cell*Cave.TILE)+Vector2(16,16)
			query.transform = Transform2D(0.0,Cave.ORIGIN+local)
			var solid: bool = not n.player.get_world_2d().direct_space_state.intersect_shape(query,1).is_empty()
			var expected := not Cave.walkable_cell(cell) or Cave.GATE.has_point(local) or Cave.SECRET_GATE.has_point(local)
			expect(solid==expected,"physics/map mismatch "+str(cell))
			samples += 1
	# Actual player movement, with stationary enemies only for geometry.
	var route := [Vector2(480,400),Vector2(352,400),Vector2(352,336),Vector2(-144,336),Vector2(-144,-48),
		Vector2(128,-48),Vector2(128,-176),Vector2(128,-48),Vector2(528,-48)]
	var completed := true
	for point in route:
		if not await walk(n,point):
			completed = false
			break
	expect(completed,"west/north walk")
	n.player.velocity = Vector2.ZERO
	n._update_context(false)
	n._toggle_atlas()
	expect(n.atlas._map._world==Cave.BOUNDS and n.atlas._map._player==n.player.position,"expanded atlas")
	expect(n.atlas._map._near_place(n.atlas._map._from_world(Cave.EXIT_POINT))==Cave.REGION_ID,"exit atlas marker")
	n.atlas.close()
	var state: Dictionary = n._snapshot.capture(n)
	var valid: Dictionary = n._snapshot.validate(state)
	expect(valid.ok and n.world_audit().valid,"expanded position save and conservation")
	if valid.ok:
		var store = Store.new(n._snapshot.validate,"user://saves/tests/07d1-"+str(Time.get_ticks_usec()))
		expect(store.write(state).ok,"expanded room disk write")
		var readback: Dictionary = store.read()
		expect(readback.ok and readback.state==state,"expanded room disk parity")
		if readback.ok:
			root.remove_child(n); n.free()
			n = game(readback.state)
			expect(n.load_result.ok and n._snapshot.capture(n)==state,"expanded room resume parity")
			await physics_frame
			await physics_frame
	var east := [Vector2(976,-48),Vector2(1008,-48),Vector2(1008,144),Vector2(1120,304),Vector2(1008,208),Vector2(880,208),Vector2(880,304),Vector2(608,304),Vector2(608,400),Vector2(480,400),Vector2(480,644),Vector2(480,668)]
	for point in east:
		if not await walk(n,point):
			completed = false
			break
	expect(completed,"east/return walk")
	n._interact()
	expect(n.player.position==Cave.RETURN_POINT and not n.stream.loaded.has(Cave.REGION_ID) and n.world_audit().valid,"return surface")
	n.free()
	var report := {"checks":checks,"errors":errors,"old_walkable_tiles":previous.size(),"expanded_walkable_tiles":all.size(),"physics_samples":samples,"connected":reached.size(),"full_physical_loop":completed,"godot":Engine.get_version_info().string}
	print("CARLOS_CAVE_EXPANSION ",JSON.stringify(report))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder := arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file := FileAccess.open(folder.path_join("expansion.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(report,"\t"))
	quit(0 if errors.is_empty() else 1)
