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

func _check_nature_tools() -> void:
	var model = ui.design
	var start := Vector2(28900, 38800)
	var finish := Vector2(29300, 39100)
	ui.tools.box.pressed.emit()
	ui.preset.select(2)
	ui._update_library()
	ui.library.red_clover.pressed.emit()
	ui.controls.weight.value = 70
	ui.controls.species_spacing.value = 25
	ui.library.wild_daisy.pressed.emit()
	ui.controls.weight.value = 30
	ui.controls.species_density.value = 80
	ui.controls.density.value = 100
	ui.controls.spacing.value = 14
	var recipe: Dictionary = ui.zone_mix.duplicate(true)
	check(recipe.size() == 2 and recipe.red_clover.spacing == 25 and recipe.wild_daisy.density == 0.8,
		"distinct library selections and per-species controls")
	ui.template_name.text = "مرج الاختبار"
	ui._save_template()
	check(model.data.presets.has("مرج الاختبار"),"save a named preset in design")
	ui.zone_mix.clear()
	ui._load_template(1)
	check(ui.zone_mix == recipe,"reload named preset and copy its mix")
	drag(start,finish)
	var zone: Dictionary = model.data.zones[-1]
	var flowers: Array = model.data.items.filter(func(item): return item.zone == zone.uid)
	check(zone.preset == "custom" and zone.mix == recipe and flowers.size() > 10,
		"custom rectangle uses saved settings")
	check(flowers.all(func(item): return recipe.has(item.id)), "rectangle only places selected species")
	var clover: Array = flowers.filter(func(item): return item.id == "red_clover")
	var min_gap := INF
	for i in clover.size():
		for j in range(i + 1, clover.size()):
			min_gap = minf(min_gap,Design.position(clover[i]).distance_to(Design.position(clover[j])))
	check(clover.size() > 1 and min_gap >= 25.0, "per-species gap respected")
	ui.tools.poly.pressed.emit()
	for at in [Vector2(29200,38550),Vector2(29600,38550),Vector2(29650,38800),Vector2(29200,38550)]:
		gesture(at,true)
		gesture(at,false)
	var poly: Dictionary = model.data.zones[-1]
	var poly_items: Array = model.data.items.filter(func(item): return item.zone == poly.uid)
	check(poly.uid != zone.uid and poly.points.size() == 3 and not poly_items.is_empty() and poly_items.all(
		func(item): return recipe.has(item.id) and Geometry2D.is_point_in_polygon(Design.position(item), Plan.points(poly.points))),
		"custom polygon only populates its boundary and selected types")

	ui.tools.nature.pressed.emit()
	ui.library.red_clover.pressed.emit()
	ui.controls.brush_radius.value = 110
	ui.controls.brush_density.value = 100
	ui.controls.brush_spacing.value = 12
	ui.brush_mode.select(0)
	var a := Vector2(29100,39400)
	var b := Vector2(29400,39400)
	var before: Dictionary = model.data.duplicate(true)
	gesture(a,true)
	move(b)
	ui._preview_brush()
	check(not ui.brush_changes.added.is_empty() and model.data == before, "live brush preview stays transactional")
	gesture(b,false)
	var after: Dictionary = model.data.duplicate(true)
	var additions: Array = after.items.slice(before.items.size())
	check(additions.size() > 10 and additions.all(func(item): return item.id == "red_clover" and not item.pinned), "brush adds only selected type across drag")
	ui._history(false)
	check(model.data == before, "undo whole brush gesture")
	ui._history(true)
	check(model.data == after, "redo reproduces exact brush placements")
	var retained: Dictionary = additions[0].duplicate(true)
	retained.pinned = true
	var other: Dictionary = additions[1].duplicate(true)
	other.id = "wild_daisy"
	var fixture: Dictionary = after.duplicate(true)
	fixture.items[before.items.size()] = retained
	fixture.items[before.items.size() + 1] = other
	model.apply(fixture)
	ui._refresh()
	ui.brush_mode.select(1)
	ui.controls.brush_density.value = 50
	drag(a,b)
	var count: int = model.data.items.size()
	check(count < fixture.items.size() and count > before.items.size()+2, "half density thins without clearing")
	check(model.data.items.has(retained) and model.data.items.has(other), "thinning preserves pin and other type")
	ui.brush_mode.select(2)
	drag(a,b)
	check(model.data.items.size() == before.items.size()+2, "explicit removal clears remaining selected free items")
	check(model.data.items.has(retained) and model.data.items.has(other), "removal protects pin and other type")

func _check_corridors() -> void:
	var original: Dictionary = ui.design.data
	var a := Vector2(32425, 37407)
	var b := Vector2(33115, 37407)
	var fixture := original.duplicate(true)
	var tree := {"id":"oak_mature","x":32755.0,"y":37407.0,"angle":0.4,"pinned":false,"zone":0}
	var edge := {"id":"moss_boulder","x":32890.0,"y":37465.0,"angle":0.0,"pinned":false,"zone":0}
	var far := {"id":"wild_daisy","x":32890.0,"y":37960.0,"angle":0.0,"pinned":false,"zone":0}
	fixture.items.append_array([tree, edge, far])
	ui.design.apply(fixture)
	ui._refresh()
	ui._set_tool("path")
	ui._choose_material("soil")
	ui.controls.radius.value = 20
	drag(a,b)
	var narrow: Dictionary = ui.design.data
	check(narrow.items[-3]!=tree and narrow.items[-2]==edge and narrow.items[-1]==far,"only corridor conflicts relocated")
	check(narrow.items.size()==fixture.items.size(),"placements conserved at seam")
	ui._set_tool("nodes")
	ui.controls.radius.value = 56
	ui._restyle_path()
	var wide: Dictionary = ui.design.data
	var stroke: Dictionary = wide.strokes[-1]
	var paths := Nature.prepare_paths([stroke])
	check(wide.items[-2]!=edge and wide.items[-1]==far,"widening rechecks footprint and safety margin")
	check(wide.items.all(func(item): return not Nature.on_path(Design.position(item),paths,item.id)),
		"expanded path clear on both tiles")
	ui.controls.radius.value = 12
	ui._restyle_path()
	check(ui.design.data.items==wide.items,"narrowing preserves unaffected positions")
	ui._history(false)
	check(ui.design.data==wide,"undo narrower path")
	ui._history(false)
	check(ui.design.data==narrow,"undo widening with placements")
	ui._history(true)
	check(ui.design.data==wide,"redo widening with placements")
	var snapshot := Design.new()
	snapshot.path = test_file + ".road"
	snapshot.apply(wide)
	var readback := Design.new()
	check(snapshot.save() and readback.read(snapshot.path) and readback.data==wide,"save and reopen relocated items")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(snapshot.path))

	var box := [[32430,37200],[33100,37200],[33100,37630],[32430,37630]]
	var polygon := [[32430,37200],[33100,37200],[33050,37630],[32640,37590],[32430,37630]]
	var mix := {"moss_boulder":{"weight":1.0,"density":1.0,"spacing":16.0}}
	var settings := {"uid":20,"seed":317,"preset":"custom","density":1.0,"diversity":0.45,
		"spacing":18.0,"points":box,"mix":mix,"paths":paths}
	for shape in [box,polygon]:
		settings.points = shape
		for placements in [Nature.generate_mix(ui.plan,settings,[]),Nature.generate(ui.plan,settings,[])]:
			check(not placements.is_empty() and placements.all(func(item):
				return not Nature.on_path(Design.position(item),paths,item.id)), "zone avoids corridor including footprint")
	var changes := Design.brush_changes(ui.plan,wide,PackedVector2Array([a,b]),settings,0,170.0)
	check(not changes.added.is_empty() and changes.added.all(func(item):
		return not Nature.on_path(Design.position(item),paths,item.id)), "brush excludes path and margins")
	check(not Design.item_allowed(ui.plan,wide,tree,Vector2(32600,37470)), "manual placement rejects footprint overlap")
	ui.design.apply(original)
	ui.path_index = -1
	ui._refresh()

func _run() -> void:
	ui = EditorScene.instantiate()
	root.add_child(ui)
	await process_frame
	var model = ui.design
	var baseline := FileAccess.get_sha256(Design.FILE)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		check(model.read(args[0]),"load published fixture without modifying the working design")
		ui._refresh()
		ui._pick_group(ui.group)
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
		check(model.data.items == before.items, "ground leaves nature intact " + id)
		var index := Design.tile_index(model.data)
		check(index[Vector2i(13,18)].strokes[-1].kind == id and index[Vector2i(14,18)].strokes[-1].kind == id, "stroke on both tiles "+id)
		ui._history(false)
		check(model.data==before,"undo "+id)
		ui._history(true)
		check(model.data.strokes[-1].kind==id and model.data!=before,"redo "+id)
	ui.tools.path.pressed.emit()
	ui.palette.bank.pressed.emit()
	var originals: Array = model.data.items.duplicate(true)
	var crossing: Dictionary = model.data.duplicate(true)
	crossing.items.append({"id":"red_clover","x":start.x,"y":start.y,"angle":0.0,"pinned":false,"zone":0})
	crossing.items.append({"id":"wild_daisy","x":end.x,"y":end.y,"angle":0.0,"pinned":true,"zone":0})
	model.apply(crossing)
	ui._refresh()
	var untouched: Array = model.data.items.duplicate(true)
	drag(start,end)
	check(model.data.strokes[-1].path and model.data.strokes[-1].kind == "bank","bank path")
	check(model.data.items[-1] == untouched[-1] and ui.status.text.contains("مثبّت"),"pinned conflict warned")
	check(model.data.items[-2] != untouched[-2],"free conflict moved")
	check(not Nature.on_path(Design.position(model.data.items[-2]),Design.paths(model.data),"red_clover"),"free item clears path")
	ui.tools.nodes.pressed.emit()
	drag(start,start+Vector2.DOWN*20)
	check(Plan.point(model.data.strokes[-1].points[0])==start+Vector2.DOWN*20,"edit path")
	ui._remove_path()
	check(not model.data.strokes[-1].path,"remove path")
	var restored: Dictionary = model.data.duplicate(true)
	restored.items = originals
	model.apply(restored)
	ui._refresh()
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
	_check_corridors()
	_check_nature_tools()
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
