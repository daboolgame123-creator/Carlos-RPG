extends SceneTree
## Exercises the workshop through the same canvas gestures as a designer.
const EditorScene = preload("res://world_blockout/pixel_editor/editor.tscn")
const Design = preload("res://world_blockout/pixel_editor/design.gd")
const Nature = preload("res://world_blockout/pixel_editor/nature.gd")
const Plan = preload("res://world_blockout/surface_plan.gd")
var ui
var passed := 0
var errors: Array[String] = []
var test_file := "user://world03-check-%d.json" % OS.get_process_id()

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		errors.append(label)

func gesture(at: Vector2, pressed: bool) -> void:
	var click := InputEventMouseButton.new()
	click.position = ui.world.position + at * ui.zoom
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	ui.board.gui_input.emit(click)

func move(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = ui.world.position + at * ui.zoom
	ui.board.gui_input.emit(motion)

func drag(start: Vector2, finish: Vector2) -> void:
	gesture(start,true)
	move(start.lerp(finish,0.5))
	move(finish)
	gesture(finish,false)

func _run() -> void:
	ui = EditorScene.instantiate()
	root.add_child(ui)
	await process_frame
	var model = ui.design
	var baseline := FileAccess.get_sha256(Design.FILE)
	check(ui.plan.bounds.size == Vector2(75000,75000) and ui.plan.regions.size() == 5,"extent and regions")
	check(ui.plan.sites.size()==149,"landmarks")
	check(ui.tile_data.has(Vector2i(13,18)) and ui.tile_data.has(Vector2i(14,18)),"river tiles")
	ui._open_atlas()
	ui.atlas.destination_requested.emit(Vector2(28672,37380))
	check(ui.pan == Vector2(28672,37380) and not ui.atlas.visible,"atlas")
	check(ui.tile_data.size()==2, "only sample tiles")
	var start := Vector2(28600,37426)
	var end := Vector2(28770,37462)
	for id in ui.MATERIALS:
		ui.palette[id].pressed.emit()
		var before: Dictionary = model.data.duplicate(true)
		drag(start,end)
		var index := Design.tile_index(model.data)
		check(index[Vector2i(13,18)].strokes[-1].kind == id and index[Vector2i(14,18)].strokes[-1].kind == id, "stroke on both tiles "+id)
		ui._history(false)
		check(model.data==before,"undo "+id)
		ui._history(true)
		check(model.data.strokes[-1].kind==id and model.data!=before,"redo "+id)
	ui.tools.path.pressed.emit()
	drag(start,end)
	check(model.data.strokes[-1].path,"path")
	ui.tools.nodes.pressed.emit()
	drag(start,start+Vector2.DOWN*20)
	check(Plan.point(model.data.strokes[-1].points[0])==start+Vector2.DOWN*20,"edit path")
	ui._remove_path()
	check(not model.data.strokes[-1].path,"remove path")
	ui.tools.box.pressed.emit()
	ui.preset.select(0)
	var previous: Dictionary = model.data.duplicate(true)
	drag(Vector2(28480,37960),Vector2(28900,38260))
	check(model.data.items.size()>previous.items.size(),"rectangle fill")
	ui._history(false)
	check(model.data==previous,"undo whole fill")
	ui._history(true)
	ui.tools.poly.pressed.emit()
	ui.preset.select(1)
	for at in [Vector2(28720,38130),Vector2(28950,38260),Vector2(28900,38430),Vector2(28720,38130)]:
		gesture(at,true)
		gesture(at,false)
	check(model.data.zones[-1].points.size()==3 and model.data.zones[-1].preset=="river","polygon")
	var uid: int = model.data.zones[-1].uid
	var generated: Array = model.data.items.filter(func(i):return i.zone==uid)
	check(not generated.is_empty(),"river fill")
	if not generated.is_empty():
		ui.tools.select.pressed.emit()
		var pos := Design.position(generated[0])
		drag(pos,pos)
		check(ui.selected>=0,"select item")
		ui._edit("pin")
		ui._edit("rotate")
		var pinned: Dictionary = model.data.items[ui.selected].duplicate(true)
		check(pinned.pinned and pinned.angle != 0.0,"pin and rotate")
		ui._reroll()
		check(model.data.items.has(pinned),"reroll protects pin")
	ui.tools.place.pressed.emit()
	ui.library["oak_sapling"].pressed.emit()
	var free := Vector2(28933,38486)
	for n in 64:
		if Design.item_allowed(ui.plan,model.data,{"id":"oak_sapling"},free) and Design.item_allowed(ui.plan,model.data,{"id":"oak_sapling"},free+Vector2(25,10)):
			break
		free += Vector2(0,8)
	var count: int = model.data.items.size()
	drag(free,free)
	check(model.data.items.size()==count+1,"place")
	ui.tools.select.pressed.emit()
	drag(free,free+Vector2(25,10))
	check(Design.position(model.data.items[-1])==free+Vector2(25,10) and model.data.items[-1].pinned,"move pins")
	ui._edit("delete")
	check(model.data.items.size()==count,"delete")
	check(not Nature.allowed(ui.plan,"oak_mature",Vector2(28260,37285)),"bridge exclusion")
	check(not Nature.allowed(ui.plan,"oak_mature",Vector2(28500,37605)),"river exclusion")
	var protected := true
	for item in model.data.items:
		if not Nature.allowed(ui.plan,item.id,Design.position(item)) or Nature.on_path(Design.position(item),Design.paths(model.data)):
			protected = false
	check(protected,"all placements clear")
	var saved := Design.new()
	saved.path = test_file
	saved.apply(model.data)
	check(saved.save(),"first save")
	var reopened := Design.new()
	check(reopened.read(test_file),"open")
	check(reopened.data==saved.data,"round trip")
	for zone in reopened.data.zones:
		var copy := reopened.data.duplicate(true)
		Design.populate(ui.plan, copy, zone)
		var first := copy.duplicate(true)
		Design.populate(ui.plan, copy, zone)
		check(first==copy, "same seed under unchanged constraints "+str(zone.uid))
	var changed: Dictionary = reopened.data.duplicate(true)
	changed.items.pop_back()
	reopened.apply(changed)
	check(reopened.save(),"replace existing save")
	check(not saved.save(),"concurrent edit rejected")
	check(saved.read(test_file) and saved.data == changed,"reopen after save")
	check(FileAccess.get_sha256(Design.FILE)==baseline,"production design untouched")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_file))
	print("WORLD03_AUTHORING ",passed," passed, failures: ", errors)
	quit(0 if errors.is_empty() else 1)
