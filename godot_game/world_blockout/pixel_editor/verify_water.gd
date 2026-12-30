extends SceneTree
const ROOT = "res://world_blockout/pixel_editor/"
const T = preload(ROOT+"terrain.gd")
const D = preload(ROOT+"design.gd")
const Plan = preload("res://world_blockout/surface_plan.gd")
const N = preload(ROOT+"nature.gd")
const C = T.CENTER
const W = preload(ROOT+"water.gd")
var ui
var count := 0
var failures := []

func _initialize() -> void:
	if not "--water-trial" in OS.get_cmdline_user_args():
		printerr("Pass -- --water-trial to run against the isolated water sample")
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

func _run() -> void:
	ui = load(ROOT+"editor.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	var wt = ui.water_tools
	check(ui.tool=="water" and ui.design.path==W.TRIAL,"trial isolated")
	check(ui.water.bodies.size()==3 and ui.water.bodies[0].falls.size()==2,"two cascade levels")
	var state: Dictionary = ui.design.data
	var reverse: Array = state.waters.duplicate(true)
	reverse[0].points.reverse()
	var checked := W.new()
	checked.build(reverse,ui.relief,ui.plan)
	check(checked.bodies[0].path[0]==ui.water.bodies[0].path[0],"downhill auto orientation")
	var flat := T.new()
	checked.build(reverse,flat,ui.plan)
	check(checked.bodies[0].falls.is_empty(),"rebuild drops on flatten")
	var invalid: Array = reverse.duplicate(true)
	invalid[0].points=[[34816,38288],[34650,37650],[34900,38200]]
	checked.build(invalid,ui.relief,ui.plan)
	check(not checked.error.is_empty(),"uphill rejection")
	invalid[0].width=-2
	check(not W.valid(invalid),"reject invalid document")
	var blank := {"version":1.0,"items":[],"strokes":[],"zones":[]}
	ui.design.apply(blank)
	ui._refresh()
	var start := C+Vector2(-260,0)
	var end := C+Vector2(260,0)
	drag(start,end)
	check(ui.water.bodies.size()==1 and ui.water.hit(C,0.)==0,"draw river")
	check(ui.water.hit(C-Vector2.RIGHT,0.)==0 and ui.water.hit(C+Vector2.RIGHT,0.)==0,"tile seam")
	check(not ui.plan.is_clear(C,[]) and not N.allowed(ui.plan,"birch",C),"placement and landing blocked")
	wt.choose(2)
	drag(C,C)
	check(wt.index==0,"select")
	ui.controls.water_width.value = 124.
	ui.controls.water_bank.value = 31.
	ui.controls.water_speed.value = 67.
	ui.controls.water_depth.value = 85.
	ui.controls.water_opacity.value = 80.
	wt.bank.select(1)
	wt.color.color = Color("#146778")
	wt.apply_style()
	var rec: Dictionary = ui.design.data.waters[0]
	check(rec.width==124. and rec.tint=="146778" and rec.bank==31. and rec.material=="soil" and rec.speed==67. and rec.opacity==80. and rec.depth==85., "apply style")
	drag(C,C+Vector2(0,-132))
	check(ui.water.hit(C,0.)==-1 and ui.water.hit(C-Vector2(0,115),0.)==0,"drag node")
	var moved: Dictionary = ui.design.data
	wt.remove()
	check(ui.water.bodies.is_empty() and ui.plan.is_clear(C,[]),"remove and unblock")
	ui._history(false)
	check(ui.design.data==moved,"undo deletion")
	ui._history(true)
	check(ui.water.bodies.is_empty(),"redo deletion")
	wt.choose(1)
	for p in [Vector2(-146,-130),Vector2(160,-120),Vector2(100,140),Vector2(-146,90),Vector2(-146,-130)]:
		drag(C+p,C+p)
	check(ui.water.hit(C,0.)==0 and ui.water.bodies[0].rec.lake,"free lake")
	var saved := D.new()
	saved.path = "user://water-%d.json"%Time.get_ticks_usec()
	saved.apply(ui.design.data)
	var reopened := D.new()
	check(saved.save() and reopened.read(saved.path) and reopened.data==saved.data,"save and reopen")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(saved.path))
	var trees := blank.duplicate(true)
	trees.items.append({"id":"birch","x":C.x+80,"y":C.y,"angle":0.,"pinned":true,"zone":0})
	ui.design.apply(trees)
	ui._refresh()
	wt.choose(0)
	drag(start,end)
	check(ui.design.data==trees and ui.status.text.contains("مثبّت"),"protect pin")
	var free := trees.duplicate(true)
	free.items[0].pinned=false
	ui.design.apply(free)
	ui._refresh()
	drag(start,end)
	check(ui.water.bodies.size()==1 and N.allowed(ui.plan,"birch",D.position(ui.design.data.items[0])),"relocate free tree")
	ui._history(false)
	check(ui.design.data==free,"atomic vegetation undo")
	var deck: PackedVector2Array = ui.plan.bridges.values()[0]
	drag(deck[0],deck[-1])
	check(ui.water.bodies.is_empty() and ui.status.text.contains("جسر"),"bridge protected")
	ui.queue_free()
	await process_frame
	var game = load(ROOT+"play.tscn").instantiate()
	root.add_child(game)
	for i in 35: await physics_frame
	game.set_physics_process(false)
	check(game.player.position.distance_to(W.SPAWN)<3.,"trial spawn")
	var touched := false
	var crossed := false
	for i in 135:
		await physics_frame
		game.step(Vector2.RIGHT,true,1./60.)
		if game.player.get_slide_collision_count()>0 and game.water.hit(game.player.position,8.)==1:
			touched = true
		if game.water.hit(game.player.position,0.)>=0:
			crossed = true
	print("lake stop ",game.player.position-C)
	check(touched and not crossed and game.player.position.x>C.x+60,"physical lake")
	check(game.water.hit(game.player.position,8.)==1,"feet at shore")
	print("WORLD05 ",count-failures.size(),"/",count," ",failures)
	quit(0 if failures.is_empty() else 1)
