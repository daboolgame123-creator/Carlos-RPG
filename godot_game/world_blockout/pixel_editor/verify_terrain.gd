extends SceneTree
const ROOT = "res://world_blockout/pixel_editor/"
const T = preload(ROOT+"terrain.gd")
const D = preload(ROOT+"design.gd")
const Plan = preload("res://world_blockout/surface_plan.gd")
const N = preload(ROOT+"nature.gd")
const C = T.CENTER
var ui
var count := 0
var failures := []

func _initialize() -> void:
	if not "--terrain-trial" in OS.get_cmdline_user_args():
		printerr("Pass -- --terrain-trial to run against the isolated terrain sample")
		quit(2)
		return
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		failures.append(label)
		printerr("FAIL ",label)

func click(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = ui.world.position+at*ui.zoom
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	ui.board.gui_input.emit(event)

func drag(a: Vector2, b: Vector2) -> void:
	click(a,true)
	var motion := InputEventMouseMotion.new()
	motion.position = ui.world.position+a.lerp(b,.5)*ui.zoom
	ui.board.gui_input.emit(motion)
	click(b,false)

func mode(shape: int, op := 0) -> void:
	ui.tools.terrain.pressed.emit()
	ui.shape.select(shape)
	ui.operation.select(op)
	ui._terrain_options()

func _check_seams() -> void:
	var original := T.new()
	var seam := Vector2(34816,36864)
	var raised := T.new()
	var bank := PackedVector2Array([seam-Vector2(130,0),seam+Vector2(130,0)])
	raised.load_state(original.sculpt(bank,T.BRUSH,T.RAISE,96,72,1.,.6,96),original)
	check(raised.tile_blocks().size() == 4 and raised.height_at(seam)==72, "four-way seam")
	var edited := T.new()
	edited.load_state(raised.sculpt(PackedVector2Array([seam+Vector2(128,112)]),T.BRUSH,T.LOWER,104,56,1.,.54,96),raised)
	var rebuilt := T.new()
	rebuilt.load_state(edited.source)
	check(edited.walls==rebuilt.walls and edited.walls!=raised.walls,"incremental masks equal full reload")
	var reset := T.new()
	reset.load_state(edited.sculpt(PackedVector2Array([seam]),T.BRUSH,T.LEVEL,400,0.,1.,.2,96),edited)
	check(reset.blocks.is_empty() and reset.walls.is_empty(),"last block erases colliders")
	var invalid := raised.sculpt(PackedVector2Array([seam,seam+Vector2(0,104)]),T.RAMP,0,80,0.,1.,1.,96)
	check(invalid==raised.source and not raised.error.is_empty(),"reject steep ramp")
	var copy := D.new()
	copy.data.terrain = raised.source
	var state := copy.copy_for_edit()
	check(is_same(state.terrain,raised.source) and not is_same(state.items,copy.data.items),"non-terrain edits reuse height blocks")

func _check_finishing() -> void:
	var path := PackedVector2Array([C+Vector2(-160,0),C,C+Vector2(0,160)])
	var curved := T.rounded_trace(path,false,80.)
	check(curved[0]==path[0] and curved[-1]==path[-1] and not curved.has(C),"soft freehand join, exact endpoints")
	check(T.rounded_trace(path,false,0.)==path,"zero keeps hard join")
	var rect := Plan.rect_poly(Rect2(C-Vector2(192,128),Vector2(384,256)))
	var empty := T.new()
	var hard := T.new()
	hard.load_state(empty.sculpt(rect,T.BOX,T.RAISE,128.,80.,1.,.5,96.,0.))
	var soft := T.new()
	soft.load_state(empty.sculpt(rect,T.POLYGON,T.RAISE,128.,80.,1.,.5,96.,.9))
	check(soft.height_at(rect[0])<hard.height_at(rect[0]) and soft.height_at(C)==80., "round polygon corners only")
	var corner := PackedVector2Array([rect[0]])
	var gentle := T.new()
	gentle.load_state(hard.sculpt(corner,T.BRUSH,T.EDGE,96.,0.,.25,.6,96.))
	var strong := T.new()
	strong.load_state(hard.sculpt(corner,T.BRUSH,T.EDGE,96.,0.,1.,.6,96.))
	var delta := absf(gentle.height_at(rect[0])-hard.height_at(rect[0]))
	check(delta > 0 and delta < absf(strong.height_at(rect[0])-hard.height_at(rect[0])), "edge brush strength")
	check(strong.height_at(C)==80. and strong.height_at(rect[2])==hard.height_at(rect[2]),"outside edge brush unchanged")
	var middle := PackedVector2Array([C+Vector2(0,128)])
	check(hard.sculpt(middle,T.BRUSH,T.EDGE,72.,0.,1.,.6,96.)==hard.source,"straight cliff stays steep")
	var axis := PackedVector2Array([C+Vector2(0,256),C])
	var linear := T.new()
	linear.load_state(hard.sculpt(axis,T.RAMP,0,96.,0.,1.,.6,96.,0.))
	var ramp := T.new()
	ramp.load_state(hard.sculpt(axis,T.RAMP,0,96.,0.,1.,.6,96.,.9))
	var side := C+Vector2(64,176)
	check(linear.height_at(side)<ramp.height_at(side) and ramp.height_at(side)<ramp.height_at(side-Vector2(64,0)),"feathered ramp shoulders")
	check(ramp.height_at(C+Vector2(0,240))<linear.height_at(C+Vector2(0,240)) and ramp.height_at(C+Vector2(0,16))>linear.height_at(C+Vector2(0,16)),"ease both ramp ends")
	check(ramp.clear_walk(axis[0],axis[1]) and ramp.height_at(C)==80. and ramp.height_at(axis[0])==0., "seam crossing and exact landings")
	axis.reverse()
	check(hard.sculpt(axis,T.RAMP,0,96.,0.,1.,.6,96.,.9)==ramp.source,"reverse ramp equivalence")
	var view = preload("terrain_view.gd").new()
	var walls := ramp.walls.duplicate()
	var data := ramp.source.duplicate(true)
	view.configure(ramp,Rect2(C-Vector2(0,1024),Vector2(2048,2048)),ramp.blocks.keys())
	view.rock.set_shader_parameter("shale",Color.WHITE)
	check(ramp.source==data and ramp.walls==walls and ramp.clear_walk(axis[0],axis[1]), "style has no effect on heights or collision")
	view.free()

func _run() -> void:
	_check_seams()
	_check_finishing()
	ui = load(ROOT+"editor.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	check(ui.design.path == T.TRIAL and ui.tool == "terrain","isolated trial")
	check(ui.relief.clear_walk(T.SPAWN,C+Vector2(0,32)), "seam ramp")
	check(ui.relief.clear_walk(C+Vector2(476,-48),C+Vector2(180,-65)), "east ramp")
	check(ui.relief.clear_walk(C+Vector2(-116,47),C+Vector2(-116,-105)), "summit ramp")
	check(not ui.relief.clear_walk(C+Vector2(128,252),C+Vector2(128,56)), "cliff sweep")
	check(ui.relief.height_at(C+Vector2(-112,-128)) == 116., "summit")
	var initial: Dictionary = ui.design.data
	var blank := {"version":initial.version,"items":[],"strokes":[],"zones":[]}
	ui.design.apply(blank)
	ui._refresh()
	ui.controls.rise.value = 80
	ui.controls["size"].value = 96
	ui.controls.feather.value = 80
	mode(T.BOX)
	drag(C-Vector2(220,120),C+Vector2(220,120))
	check(ui.relief.height_at(C) == 80 and ui.relief.height_at(C-Vector2.RIGHT)==80, "box across two tiles")
	check(ui.layers.size()>=2, "both tiles mounted")
	var face := C+Vector2(0,120)
	check(not N.allowed(ui.plan,"wild_daisy",face), "no planting on cliff")
	check(not ui.plan.is_clear(face,[]), "no landing on cliff")
	var box: Dictionary = ui.design.data
	mode(T.BRUSH,T.EDGE)
	ui.controls.power.value = 72
	var corner := C+Vector2(210,110)
	drag(corner,corner)
	check(ui.design.data.terrain!=box.terrain and not ui.controls.rounding.get_parent().visible,"edge brush via canvas")
	ui._history(false)
	check(ui.design.data==box,"edge brush undo")
	ui.controls.power.value = 100
	mode(T.RAMP)
	ui.controls.width.value = 96
	drag(C+Vector2(0,260),C)
	check(ui.relief.clear_walk(C+Vector2(0,280),C),"ramp walk")
	check(not ui.relief.clear_walk(C+Vector2(90,280),C+Vector2(90,0)), "ramp width")
	var ramp: Dictionary = ui.design.data
	ui._history(false)
	check(ui.design.data == box, "undo ramp")
	ui._history(true)
	check(ui.design.data == ramp, "redo ramp")
	mode(T.BRUSH,T.LOWER)
	ui.controls.power.value = 50
	drag(C-Vector2(120,0),C-Vector2(65,0))
	check(ui.relief.height_at(C-Vector2(96,0)) == 40, "half strength lower")
	mode(T.BRUSH,T.LEVEL)
	ui.controls.level.value = -12
	ui.controls.power.value = 100
	drag(C,C)
	check(ui.relief.height_at(C) == -12, "level below zero")
	var rough: Dictionary = ui.design.data
	mode(T.BRUSH,T.SMOOTH)
	drag(C+Vector2(55,0),C+Vector2(55,0))
	check(rough.terrain != ui.design.data.terrain, "smooth edge")
	mode(T.POLYGON)
	for offset in [Vector2(250,200),Vector2(430,200),Vector2(340,390),Vector2(250,200)]:
		drag(C+offset,C+offset)
	check(ui.relief.height_at(C+Vector2(336,256))==80, "polygon closed")
	ui._set_tool("paint")
	ui._choose_material("gravel")
	var before: Dictionary = ui.design.data.terrain
	drag(C,C+Vector2(50,20))
	check(ui.design.data.strokes.size()==1 and ui.design.data.terrain==before,"material independent of elevation")
	var saved := D.new()
	saved.path = "user://terrain-%d.json"%Time.get_ticks_usec()
	saved.apply(ui.design.data)
	var reopened := D.new()
	check(saved.save() and reopened.read(saved.path) and reopened.data==saved.data, "save and reopen")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(saved.path))
	check(not T.valid({"0,0":[0.0]}), "bad height block")
	ui.design.apply(blank)
	ui._refresh()
	ui._set_tool("place")
	ui._choose_asset("birch")
	var tree := face+Vector2(80,0)
	drag(tree,tree)
	var pinned: Dictionary = ui.design.data
	check(pinned.items.size()==1 and pinned.items[0].pinned, "pin placed")
	mode(T.BOX)
	drag(C-Vector2(220,120),C+Vector2(220,120))
	check(ui.design.data==pinned and ui.status.text.contains("المثبت"), "pin protects entire edit")
	var free := pinned.duplicate(true)
	if free.items.size():
		free.items[0].pinned = false
		ui.design.apply(free)
		ui._refresh()
		drag(C-Vector2(220,120),C+Vector2(220,120))
		check(D.position(ui.design.data.items[0])!=tree and N.allowed(ui.plan,"birch",D.position(ui.design.data.items[0])),"move free tree")
		ui._history(false)
		check(ui.design.data==free,"undo relocations atomically")
	ui.design.apply(initial)
	ui._refresh()
	ui.queue_free()
	await process_frame
	var game = load(ROOT+"play.tscn").instantiate()
	root.add_child(game)
	for i in 35: await physics_frame
	game.set_physics_process(false)
	check(game.player.position.distance_to(T.SPAWN)<2.0,"trial spawn")
	for dir in [Vector2.UP,Vector2.DOWN]:
		for i in 200:
			await physics_frame
			game.step(dir,true,1./60.)
			if dir == Vector2.UP and game.player.position.y <= C.y+28: break
			if dir == Vector2.DOWN and game.player.position.y >= T.SPAWN.y: break
		var h: float = game.player.get_meta(&"elevation",-999)
		print("Ramp ",game.player.position-C," height ",h," z ",game.player.z_index)
		check(h>=70 if dir==Vector2.UP else h==0,"actual up/down")
		check(game.player.visible and game.player.z_index==game.relief.depth(game.player.position),"visible player depth")
	game._set_position(C+Vector2(128,242))
	for i in 95:
		await physics_frame
		game.step(Vector2.UP,true,1./60.)
	var y: float = game.player.position.y-C.y
	print("Cliff stopped y ",y)
	check(y<230 and y>140 and game.player.get_slide_collision_count()>0, "real cliff collision")
	check(game.player.get_slide_collision(0).get_collider().get_parent() in game.mounted.values() if game.player.get_slide_collision_count()>0 else false,"wall belongs to streamed terrain")
	print("WORLD-04 ",count-failures.size(),"/",count," ",failures)
	quit(0 if failures.is_empty() else 1)
