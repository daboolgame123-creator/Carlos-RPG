extends Control
## Dedicated surface workspace opened by the existing Carlos editor dock.
const Design = preload("design.gd")
const Nature = preload("nature.gd")
const Ground = preload("ground.gd")
const Plan = preload("../surface_plan.gd")
const Atlas = preload("../surface_overview.gd")
const Backdrop = preload("../surface_backdrop.gd")
const PLAY := "res://world_blockout/pixel_editor/play.tscn"
const MATERIALS := {"grass":"عشب", "soil":"تربة", "gravel":"حصى", "rock":"صخر", "bank":"ضفة", "erase":"ممحاة"}
const TOOLS := {"paint":"رسم", "path":"ممرّ", "nodes":"تعديل ممر", "box":"مستطيل", "poly":"مضلع", "place":"غرس", "select":"تحديد", "play":"تجربة من نقطة"}
const INK := Color("#e7ede2")
const MINT := Color("#94e4c4")
const GOLD := Color("#ffcf83")
const SAMPLE := Design.SAMPLE

var plan := Plan.new()
var design := Design.new()
var board := Control.new()
var world := Node2D.new()
var overlay := Control.new()
var atlas := Atlas.new()
var layers := {}
var pan := SAMPLE
var zoom := 1.0
var pointer := SAMPLE
var tool := "paint"
var kind := "grass"
var active_asset := ""
var group := -1
var selected := -1
var path_index := -1
var handle := -1
var polygon_points := PackedVector2Array()
var drawing := false
var dragging_view := false
var lines := false
var show_zones := false
var show_ground := true
var show_nature := true
var controls := {}
var tools := {}
var palette := {}
var library := {}
var status := Label.new()
var coords := Label.new()
var mode := Label.new()
var dirty := Label.new()
var asset_name := Label.new()
var preset := OptionButton.new()
var zone_picker := OptionButton.new()
var hint := Label.new()
var confirm := ConfirmationDialog.new()
var ground_panel := VBoxContainer.new()
var nature_panel := VBoxContainer.new()
var object_panel := VBoxContainer.new()
const TerrainSource = preload("../authoring/terrain_source.gd")
var tile_data := {}
var grab_offset := Vector2.ZERO
var atlas_marker := Node2D.new()

func _ready() -> void:
	get_window().content_scale_size = Vector2i.ZERO
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().min_size = Vector2i(930, 580)
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280,720).min(DisplayServer.screen_get_size())
	get_window().title = "كارلوس    |    محرر السطح البكسلي"
	get_tree().auto_accept_quit = false
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	theme = _editor_theme()
	_build_ui()
	var backdrop := Backdrop.new()
	backdrop.plan = plan
	world.add_child(backdrop)
	board.resized.connect(_transform_canvas)
	board.gui_input.connect(_canvas_input)
	overlay.draw.connect(_draw_handles)
	_set_tool("paint")
	_choose_material("grass")
	_choose_asset("oak_mature")
	if not design.read():
		_message(design.error, true)
		return
	_refresh()
	_pick_group(group)
	_message("اسحب للرسم  ·  الزر الأوسط أو الأيمن للتحريك  ·  العجلة للتقريب")

func _style(color: Color, radius := 5, margin := 6) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	return style

func _editor_theme() -> Theme:
	var result := Theme.new()
	result.default_font_size = 15
	for name in ["Label", "Button", "CheckBox", "OptionButton"]:
		result.set_color("font_color", name, INK)
	for name in ["Button", "OptionButton"]:
		result.set_stylebox("normal", name, _style(Color("#283c3e")))
		result.set_stylebox("hover", name, _style(Color("#395457")))
		result.set_stylebox("pressed", name, _style(Color("#266c60")))
		result.set_stylebox("hover_pressed", name, _style(Color("#317b70")))
		result.set_stylebox("focus", name, StyleBoxEmpty.new())
		result.set_color("font_pressed_color", name, Color.WHITE)
	result.set_stylebox("panel", "PanelContainer", _style(Color("#192b2e"), 0, 10))
	return result

func _text(parent: Control, value: String, color := INK, size_px := 15) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", size_px)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	parent.add_child(label)
	return label

func _button(parent: Control, value: String, callback: Callable, grow := true) -> Button:
	var button := Button.new()
	button.text = value
	button.focus_mode = FOCUS_NONE
	if grow:
		button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _line(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	return row

func _slider(parent: Control, key: String, title: String, minimum: int, maximum: int, initial: int) -> void:
	var row := _line(parent)
	var caption := _text(row, title)
	caption.custom_minimum_size.x = 62
	var slider := HSlider.new()
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.min_value = minimum
	slider.max_value = maximum
	slider.value = initial
	row.add_child(slider)
	controls[key] = slider
	var number := _text(row, str(initial), MINT, 14)
	number.custom_minimum_size.x = 32
	slider.value_changed.connect(func(v):
		number.text = str(int(v))
		overlay.queue_redraw())

func _tool_row(parent: Control, names: Array) -> void:
	var row := _line(parent)
	for key in names:
		var button := _button(row, TOOLS[key], _set_tool.bind(key))
		button.toggle_mode = true
		tools[key] = button

func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color("#102022")
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	add_child(layout)
	layout.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation", 2)
	var bar := PanelContainer.new()
	layout.add_child(bar)
	var top := _line(bar)
	top.layout_direction = LAYOUT_DIRECTION_RTL
	_text(top, "كارلوس  /  السطح البكسلي", MINT, 18)
	_button(top,"الأطلس",_open_atlas,false)
	_button(top,"ضفة التجربة",_focus.bind(SAMPLE),false)
	_button(top,"تراجع",_history.bind(false),false)
	_button(top,"إعادة",_history.bind(true),false)
	_button(top,"حفظ",_save,false)
	top.add_child(dirty)
	dirty.size_flags_horizontal = SIZE_EXPAND_FILL
	dirty.add_theme_color_override("font_color", GOLD)
	var preview := _button(top,TOOLS.play,_set_tool.bind("play"),false)
	preview.add_theme_stylebox_override("normal",_style(Color("#306e60")))
	var main := _line(layout)
	main.size_flags_vertical = SIZE_EXPAND_FILL
	board.clip_contents = true
	board.size_flags_horizontal = SIZE_EXPAND_FILL
	main.add_child(board)
	board.mouse_filter = MOUSE_FILTER_STOP
	world.z_index = 6
	world.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	board.add_child(world)
	board.add_child(overlay)
	overlay.mouse_filter = MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	overlay.z_index = 30
	var sidebar := PanelContainer.new()
	sidebar.custom_minimum_size.x = 308
	main.add_child(sidebar)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sidebar.add_child(scroll)
	var side := VBoxContainer.new()
	side.layout_direction = LAYOUT_DIRECTION_RTL
	side.add_theme_constant_override("separation", 8)
	side.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(side)
	side.add_child(mode)
	mode.add_theme_color_override("font_color",MINT)
	mode.add_theme_font_size_override("font_size",18)
	mode.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tool_row(side,["paint","path","nodes"])
	_tool_row(side,["box","poly","place","select"])
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.add_theme_font_size_override("font_size",14)
	side.add_child(hint)
	side.add_child(HSeparator.new())
	_build_brush(side)
	_build_nature(side)
	_build_objects(side)
	side.add_child(HSeparator.new())
	_text(side,"طبقات المعاينة",MINT,16)
	var toggles := _line(side)
	_toggle(toggles,"أرض",true,func(v): show_ground = v; _toggle_layers())
	_toggle(toggles,"طبيعة",true,func(v): show_nature = v; _toggle_layers())
	var guides := _line(side)
	_toggle(guides,"حدود الرقع",false,func(v): lines = v; overlay.queue_redraw())
	_toggle(guides,"النطاقات",false,func(v): show_zones = v; overlay.queue_redraw())
	var bottom := PanelContainer.new()
	layout.add_child(bottom)
	var info := _line(bottom)
	info.add_child(coords)
	coords.add_theme_color_override("font_color",MINT)
	info.add_child(status)
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	atlas.plan = plan
	add_child(atlas_marker)
	atlas.player = atlas_marker
	atlas.developer_mode = true
	atlas.visible = false
	atlas.z_index = 40
	atlas.layout_direction = LAYOUT_DIRECTION_LTR
	add_child(atlas)
	atlas.close_requested.connect(_close_atlas)
	atlas.destination_requested.connect(_focus)
	add_child(confirm)
	confirm.title = "مسودة غير محفوظة"
	confirm.dialog_text = "إغلاق المحرر وتجاهل التغييرات؟"
	confirm.ok_button_text = "تجاهل وأغلق"
	confirm.cancel_button_text = "العودة"
	confirm.confirmed.connect(func(): get_tree().quit())

func _toggle(parent: Control, title: String, active: bool, action: Callable) -> void:
	var option := CheckBox.new()
	option.text = title
	option.button_pressed = active
	option.toggled.connect(action)
	parent.add_child(option)

func _build_brush(side: Control) -> void:
	side.add_child(ground_panel)
	ground_panel.add_theme_constant_override("separation", 8)
	_text(ground_panel,"خامة السطح",MINT,16)
	var grid := GridContainer.new()
	grid.columns = 3
	ground_panel.add_child(grid)
	for key in MATERIALS:
		var button := _button(grid, MATERIALS[key], _choose_material.bind(key))
		button.toggle_mode = true
		palette[key] = button
	_slider(ground_panel,"radius","الحجم",6,160,42)
	_slider(ground_panel,"strength","الكثافة",5,100,84)
	_slider(ground_panel,"softness","النعومة",0,100,57)
	_button(ground_panel,"تطبيق خصائص الممر",_restyle_path)
	_button(ground_panel,"حذف الممر المحدد",_remove_path)

func _build_nature(side: Control) -> void:
	side.add_child(nature_panel)
	nature_panel.add_theme_constant_override("separation", 7)
	_text(nature_panel,"قالب البيئة",MINT,16)
	preset.add_item("المرج الطبيعي")
	preset.add_item("ضفة النهر")
	nature_panel.add_child(preset)
	_slider(nature_panel,"density","الكثافة",1,100,72)
	_slider(nature_panel,"spacing","التباعد",12,140,30)
	_slider(nature_panel,"diversity","التنويع",0,100,90)
	nature_panel.add_child(zone_picker)
	zone_picker.item_selected.connect(_pick_group)
	_button(nature_panel,"إعادة توزيع غير المثبّت",_reroll)
	_button(nature_panel,"إزالة النطاق وحفظ المثبّت",_remove_zone)

func _build_objects(side: Control) -> void:
	side.add_child(object_panel)
	var actions := _line(object_panel)
	_button(actions,"تثبيت / فك",_edit.bind("pin"))
	_button(actions,"تدوير",_edit.bind("rotate"))
	_button(actions,"حذف",_edit.bind("delete"))
	object_panel.add_child(asset_name)
	asset_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var grid := GridContainer.new()
	grid.columns = 4
	object_panel.add_child(grid)
	var labels := Nature.library()
	for key in labels:
		var button := _button(grid,"",_choose_asset.bind(key))
		button.tooltip_text = labels[key]
		button.custom_minimum_size = Vector2(54,38)
		button.icon = Nature.texture(key)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.expand_icon = true
		button.toggle_mode = true
		library[key] = button

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if design.changed():
			confirm.popup_centered()
		else:
			get_tree().quit()

func _message(value: String, problem := false) -> void:
	status.text = value
	status.tooltip_text = value
	status.add_theme_color_override("font_color", GOLD if problem else INK)

func _choose_material(key: String) -> void:
	kind = key
	for id in palette:
		palette[id].set_pressed_no_signal(id == key)

func _choose_asset(key: String) -> void:
	active_asset = key
	for id in library:
		library[id].set_pressed_no_signal(id == key)
	asset_name.text = Nature.LABELS[key]

func _cancel() -> void:
	polygon_points.clear()
	handle = -1
	drawing = false
	dragging_view = false
	overlay.queue_redraw()

func _set_tool(key: String) -> void:
	_cancel()
	tool = key
	for id in tools:
		tools[id].set_pressed_no_signal(id == key)
	mode.text = "أداة  /  " + TOOLS[key]
	ground_panel.visible = key in ["paint","path","nodes"]
	nature_panel.visible = key in ["box","poly"]
	object_panel.visible = key in ["place","select"]
	for child in ground_panel.get_children():
		if child is Button:
			child.visible = key == "nodes"
	if key == "path" and kind in ["grass","erase"]:
		_choose_material("soil")
	if key == "nodes" and path_index >= 0:
		_show_style(design.data.strokes[path_index])
	hint.text = {
		"paint":"اسحب للرسم، أو انقر لوضع بصمة. الممحاة تعيد لون الأرض الأساسي.",
		"path":"اسحب لرسم ممر محلي. تحميه أداة التوزيع وتحافظ على شبكة الطرق الأصلية.",
		"nodes":"اسحب نقطة على الممر. اختر خامة أو عرضًا ثم طبّق التغيير.",
		"box":"اسحب من زاوية إلى أخرى. يظهر التوزيع عند الإفلات.",
		"poly":"انقر لرسم الرؤوس ثم اضغط Enter أو انقر أول نقطة للإغلاق.",
		"place":"اختر أصلًا وانقر على أرض خالية. تُثبّت العناصر اليدوية تلقائيًا.",
		"select":"انقر لتحديد عنصر واسحبه لتثبيته. R للتدوير وDelete للحذف.",
		"play":"انقر موضع البداية. تُفتح مسودة اللعب في نافذة مستقلة، وEsc للعودة."
	}[key]
	if key == "place":
		asset_name.text = Nature.LABELS[active_asset]
	overlay.queue_redraw()

func _show_style(stroke: Dictionary) -> void:
	_choose_material(stroke.kind)
	controls.radius.value = stroke.radius
	controls.strength.value = stroke.strength * 100.0
	controls.softness.value = stroke.softness * 100.0

func _pick_group(index: int) -> void:
	group = index
	if index >= 0:
		var zone: Dictionary = design.data.zones[index]
		preset.select(1 if zone.preset == "river" else 0)
		controls.density.value = zone.density * 100.0
		controls.spacing.value = zone.spacing
		controls.diversity.value = zone.diversity * 100.0
		overlay.queue_redraw()

func _open_atlas() -> void:
	_cancel()
	atlas_marker.position = pan
	atlas.visible = true
	atlas.reset_view()
	atlas.set_status("انقر لاختيار رقعة   ·   العجلة للتكبير   ·   اسحب لتحريك الأطلس")

func _close_atlas() -> void:
	atlas.visible = false

func _focus(point: Vector2) -> void:
	_close_atlas()
	pan = point.clamp(Vector2.ZERO,plan.bounds.end - Vector2.ONE)
	pointer = pan
	zoom = 1.0
	_transform_canvas()
	_message("تم الانتقال إلى الرقعة. اسحب بزر الفأرة الأيمن للتنقل.")

func _transform_canvas() -> void:
	world.scale = Vector2.ONE * zoom
	world.position = (board.size * 0.5 - pan * zoom).round()
	_update_visible()
	_update_coords()

func _update_coords() -> void:
	var tile := Plan.tile_at(pointer)
	coords.text = "X %d    Y %d     [%02d, %02d]    %d%%" % [pointer.x,pointer.y,tile.x,tile.y,roundi(zoom*100)]
	overlay.queue_redraw()

func _toggle_layers() -> void:
	for layer in layers.values():
		layer.ground.visible = show_ground
		layer.nature.visible = show_nature
	overlay.queue_redraw()

func _update_visible() -> void:
	var view := Rect2(-world.position / zoom, board.size / zoom).grow(160)
	for tile in layers.keys():
		if not tile_data.has(tile) or not plan.tile_bounds(tile).intersects(view):
			for object in [layers[tile].ground,layers[tile].nature]:
				world.remove_child(object)
				object.queue_free()
			layers.erase(tile)
	for tile in tile_data:
		var rect: Rect2 = plan.tile_bounds(tile)
		if not rect.intersects(view):
			continue
		var entry: Dictionary = tile_data[tile]
		if not layers.has(tile):
			var ground := Ground.new()
			var nature := Nature.new()
			world.add_child(ground)
			world.add_child(nature)
			layers[tile] = {"ground":ground,"nature":nature,"strokes":null,"items":null}
		var layer: Dictionary = layers[tile]
		var mask := Ground.neighbors(tile_data,tile)
		if layer.strokes != entry.strokes or layer.get("mask",-1) != mask:
			layer.ground.configure(plan,rect,entry.strokes,mask)
			layer.mask = mask
			layer.strokes = entry.strokes
		if layer.items != entry.items:
			layer.nature.configure(entry.items,false)
			layer.items = entry.items
	_toggle_layers()

func _refresh() -> void:
	tile_data = Design.tile_index(design.data)
	zone_picker.clear()
	for zone in design.data.zones:
		var title := "المرج" if zone.preset == "meadow" else "الضفة"
		zone_picker.add_item("نطاق %d  ·  %s" % [zone.uid,title])
	if group >= design.data.zones.size():
		group = -1
	if group == -1 and not design.data.zones.is_empty():
		group = design.data.zones.size()-1
	zone_picker.select(group)
	dirty.text = "●  مسودة" if design.changed() else "محفوظ"
	_transform_canvas()

func _commit(next: Dictionary, action: String) -> void:
	design.apply(next)
	_cancel()
	_refresh()
	_message(action + "   ·   %d عنصرًا" % design.data.items.size())

func _history(forward: bool) -> void:
	_cancel()
	if design.history(forward):
		selected = -1
		path_index = -1
		_refresh()
		_pick_group(group)
		_message("إعادة" if forward else "تراجع")
	else:
		_message("لا توجد عملية أخرى")

func _save() -> void:
	if drawing or not polygon_points.is_empty():
		_message("أكمل الرسم أو ألغِه أولًا",true)
		return
	if design.save():
		dirty.text = "محفوظ"
		_message("تم حفظ تصميم السطح داخل المشروع")
	else:
		_message(design.error,true)

func _preview(at: Vector2) -> void:
	var token := Time.get_ticks_usec() + OS.get_process_id() * 1000000000
	var filename := "user://pixel-preview-%d.json" % token
	var file := FileAccess.open(filename,FileAccess.WRITE)
	if file == null:
		_message("تعذر إنشاء معاينة",true)
		return
	file.store_string(JSON.stringify(design.data, "",true,true))
	file.close()
	var pid := OS.create_process(OS.get_executable_path(),["--path",ProjectSettings.globalize_path("res://"),
		"--windowed","--scene",PLAY,"--","--preview=%d,%d,%d" % [at.x,at.y,token]])
	if pid < 0:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(filename))
		_message("تعذر تشغيل اللعبة",true)
	else:
		_message("يمكنك العودة بعد التجربة بمفتاح Esc")

func _stroke() -> Dictionary:
	var points := []
	for at in polygon_points:
		points.append([at.x,at.y])
	return {"points":points,"kind":kind,"radius":controls.radius.value,
		"strength":controls.strength.value/100.0,"softness":controls.softness.value/100.0,
		"path":tool in ["path","nodes"]}

func _finish_stroke() -> void:
	var stroke := _stroke()
	if stroke.path and (stroke.kind == "erase" or stroke.points.size() < 2):
		_message("اختر خامة وارسم مسارًا بنقطتين على الأقل",true)
		_cancel()
		return
	var next := design.data.duplicate(true)
	if tool == "nodes":
		next.strokes[path_index] = stroke
	else:
		next.strokes.append(stroke)
	if stroke.path:
		for item in next.items:
			if item.pinned and Nature.on_path(Design.position(item),[stroke]):
				_message("الممر يتقاطع مع عنصر مثبّت. انقله أولًا.",true)
				_cancel()
				return
		selected = -1
		next.items = next.items.filter(func(i): return not Nature.on_path(Design.position(i),[stroke]))
		if tool == "path":
			path_index = next.strokes.size()-1
	_commit(next,"تم تعديل الأرضية")

func _restyle_path() -> void:
	if path_index < 0:
		_message("حدد نقطة على الممر أولًا")
		return
	polygon_points = Plan.points(design.data.strokes[path_index].points)
	_finish_stroke()

func _remove_path() -> void:
	if path_index < 0:
		_message("حدد نقطة على الممر أولًا")
		return
	var next := design.data.duplicate(true)
	next.strokes.remove_at(path_index)
	path_index = -1
	_commit(next,"حُذف الممر")

func _zone_settings(uid: int, seed_value: int, points: Array) -> Dictionary:
	return {"uid":uid,"points":points,"seed":seed_value,"preset":"river" if preset.selected else "meadow",
		"density":controls.density.value/100.0,"spacing":controls.spacing.value,"diversity":controls.diversity.value/100.0}

func _finish_zone(poly: PackedVector2Array) -> void:
	var points := []
	for point in poly:
		points.append([point.x,point.y])
	if poly.size() < 3 or not TerrainSource._simple_polygon(poly) or Geometry2D.triangulate_polygon(poly).is_empty():
		_message("ارسم مضلّعًا مغلقًا غير متقاطع",true)
		_cancel()
		return
	var next := design.data.duplicate(true)
	var uid := 1
	for record in next.zones:
		uid = maxi(uid, int(record.uid)+1)
	var zone := _zone_settings(uid, randi_range(1,2000000000), points)
	if Design.extent(zone).get_area() > 9000000:
		_message("قسّم المساحة إلى نطاقات أصغر لتحسين الاستجابة",true)
		_cancel()
		return
	next.zones.append(zone)
	Design.populate(plan,next,zone)
	group = next.zones.size()-1
	selected = -1
	_commit(next,"أُنشئ نطاق جديد")

func _reroll() -> void:
	if group < 0:
		_message("ارسم نطاقًا أولًا")
		return
	var next := design.data.duplicate(true)
	var old: Dictionary = next.zones[group]
	var zone := _zone_settings(int(old.uid), int(old.seed)+1, old.points)
	next.zones[group] = zone
	Design.populate(plan,next,zone)
	selected = -1
	_commit(next,"توزيع جديد مع حفظ المثبّت")

func _remove_zone() -> void:
	if group < 0:
		return
	var next := design.data.duplicate(true)
	var uid := int(next.zones[group].uid)
	next.zones.remove_at(group)
	next.items = next.items.filter(func(i): return i.zone != uid or i.pinned)
	for item in next.items:
		if item.zone == uid:
			item.zone = 0
	selected = -1
	group = -1
	_commit(next,"أزيل النطاق")
	_pick_group(group)

func _select_item() -> void:
	selected = -1
	var nearest := INF
	for i in design.data.items.size():
		var item: Dictionary = design.data.items[i]
		var delta := pointer - Design.position(item)
		if not Nature.visual_rect(item.id).has_point(delta.rotated(-item.angle)) and delta.length() > 6.0:
			continue
		if delta.length() < nearest:
			nearest = delta.length()
			selected = i
	if selected >= 0:
		var item: Dictionary = design.data.items[selected]
		asset_name.text = Nature.LABELS[item.id] + ("   •   مثبّت" if item.pinned else "   •   حر")
		grab_offset = Design.position(item) - pointer
		drawing = true
		polygon_points = PackedVector2Array([pointer])
	else:
		asset_name.text = "انقر على عنصر"
	overlay.queue_redraw()

func _edit(action: String) -> void:
	var next := design.data.duplicate(true)
	if action == "place":
		var record := {"id":active_asset,"x":pointer.x,"y":pointer.y,"angle":0.0,"pinned":true,"zone":0}
		if not Design.item_allowed(plan,next,record,pointer):
			_message("الموضع يتداخل مع طريق أو ماء أو عائق أو حد رقعة",true)
			return
		next.items.append(record)
		selected = next.items.size()-1
	elif selected >= 0 and selected < next.items.size():
		var item: Dictionary = next.items[selected]
		match action:
			"delete":
				next.items.remove_at(selected)
				selected = -1
				asset_name.text = "انقر على عنصر"
			"rotate":
				item.angle = wrapf(item.angle + PI/12.0,-PI,PI)
				item.pinned = true
			"pin":
				item.pinned = not item.pinned
			"move":
				var at := (pointer + grab_offset).round()
				if not Design.item_allowed(plan,next,item,at,selected):
					_message("الموضع محمي أو مشغول",true)
					_cancel()
					return
				item.x = at.x
				item.y = at.y
				item.pinned = true
	else:
		_message("حدد عنصرًا أولًا")
		return
	if selected >= 0:
		var active: Dictionary = next.items[selected]
		asset_name.text = Nature.LABELS[active.id] + ("   •   مثبّت" if active.pinned else "   •   حر")
	_commit(next,"تم تحديث الطبيعة")

func _canvas_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		pointer = ((event.position - world.position) / zoom).round().clamp(Vector2.ZERO,plan.bounds.end-Vector2.ONE)
		_update_coords()
	if event is InputEventMouseMotion:
		if dragging_view:
			pan = (pan - event.relative / zoom).clamp(Vector2.ZERO,plan.bounds.end)
			_transform_canvas()
		elif drawing:
			if tool in ["paint","path"]:
				var gap := 26.0 if tool == "path" else maxf(3.0,controls.radius.value*0.25)
				if polygon_points[-1].distance_to(pointer) >= gap:
					polygon_points.append(pointer)
			elif tool == "nodes" and handle >= 0:
				polygon_points[handle] = pointer
	if not event is InputEventMouseButton:
		return
	if event.button_index in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]:
		dragging_view = event.pressed
		return
	if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		var factor := 1.2 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/1.2
		zoom = clampf(zoom * factor,0.25,3.0)
		pan = (pointer - (event.position - board.size*0.5)/zoom).clamp(Vector2.ZERO,plan.bounds.end)
		_transform_canvas()
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_press()
	elif drawing:
		drawing = false
		match tool:
			"box":
				_finish_zone(Plan.rect_poly(Rect2(polygon_points[0],pointer-polygon_points[0]).abs()))
			"paint","nodes","path":
				if tool in ["paint","path"] and pointer != polygon_points[-1]:
					polygon_points.append(pointer)
				_finish_stroke()
			"select":
				if pointer.distance_to(polygon_points[0]) > 2:
					_edit("move")
				_cancel()

func _press() -> void:
	if tool == "nodes":
		handle = -1
	if tool in ["paint","nodes","path"] and not show_ground or tool in ["place","box","poly","select"] and not show_nature:
		_message("أظهر الطبقة أولًا",true)
		return
	match tool:
		"play": _preview(pointer)
		"place": _edit("place")
		"select": _select_item()
		"paint","path","box":
			drawing = true
			polygon_points = PackedVector2Array([pointer])
		"poly":
			if polygon_points.size() >= 3 and polygon_points[0].distance_to(pointer)*zoom < 12:
				_finish_zone(polygon_points)
			elif not polygon_points.has(pointer):
				polygon_points.append(pointer)
		"nodes":
			var distance := 13.0
			for index in design.data.strokes.size():
				var stroke: Dictionary = design.data.strokes[index]
				if not stroke.path:
					continue
				var points := Plan.points(stroke.points)
				for j in points.size():
					var d := points[j].distance_to(pointer)*zoom
					if d < distance:
						distance = d
						path_index = index
						handle = j
						polygon_points = points
						drawing = true
						_show_style(stroke)

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or confirm.visible:
		return
	var key: int = event.physical_keycode if event.physical_keycode else event.keycode
	if atlas.visible:
		if key in [KEY_ESCAPE,KEY_M]:
			_close_atlas()
		return
	if event.ctrl_pressed:
		match key:
			KEY_Z: _history(event.shift_pressed)
			KEY_Y: _history(true)
			KEY_S: _save()
		return
	match key:
		KEY_ESCAPE: _cancel()
		KEY_ENTER,KEY_KP_ENTER:
			if tool == "poly" and polygon_points.size() >= 3:
				_finish_zone(polygon_points)
		KEY_R:
			if tool == "select": _edit("rotate")
		KEY_DELETE:
			if tool == "select": _edit("delete")
			if tool == "nodes": _remove_path()
		KEY_HOME: _focus(SAMPLE)
		KEY_M: _open_atlas()
		KEY_P: _preview(pointer)

func _outline(points: PackedVector2Array, color: Color, closed: bool) -> void:
	if points.size() < 2:
		return
	var outline := points.duplicate()
	if closed:
		outline.append(points[0])
	overlay.draw_polyline(outline,color,2.0/zoom,true)

func _draw_handles() -> void:
	overlay.draw_set_transform(world.position,0,Vector2.ONE*zoom)
	if lines:
		var rect := Rect2(-world.position/zoom,board.size/zoom)
		var first := Plan.tile_at(rect.position)
		var last := Plan.tile_at(rect.end)
		for x in range(first.x,last.x+1):
			for y in range(first.y,last.y+1):
				var tile := Vector2i(x,y)
				var bounds := plan.tile_bounds(tile)
				if bounds.has_area():
					overlay.draw_rect(bounds,Color(MINT,0.8),false,1.5/zoom)
		overlay.draw_rect(plan.tile_bounds(Plan.tile_at(pointer)),Color(GOLD,0.08))
	if show_zones or tool in ["box","poly"]:
		for i in design.data.zones.size():
			_outline(Plan.points(design.data.zones[i].points),GOLD if i == group else MINT,true)
	if tool == "nodes":
		for i in design.data.strokes.size():
			var stroke: Dictionary = design.data.strokes[i]
			if stroke.path:
				var points := polygon_points if i == path_index and drawing else Plan.points(stroke.points)
				_outline(points, MINT,false)
				for point in points:
					overlay.draw_circle(point,5.0/zoom,GOLD if i == path_index else INK)
	if tool in ["paint","path"]:
		var radius: float = controls.radius.value
		if drawing:
			var preview := polygon_points.duplicate()
			preview.append(pointer)
			overlay.draw_polyline(preview,Color(GOLD,0.45),radius*2.0)
		overlay.draw_arc(pointer,radius,0,TAU,64,INK,1.5/zoom,true)
	elif tool == "box" and drawing:
		var rect := Rect2(polygon_points[0],pointer-polygon_points[0]).abs()
		overlay.draw_rect(rect,Color(MINT,0.18))
		overlay.draw_rect(rect,MINT,false,2.0/zoom)
	elif tool == "poly" and not polygon_points.is_empty():
		var poly := polygon_points.duplicate()
		poly.append(pointer)
		_outline(poly,INK,true)
		for point in polygon_points:
			overlay.draw_circle(point,4/zoom,GOLD)
	elif tool == "place":
		overlay.draw_texture_rect(Nature.texture(active_asset),Rect2(pointer+Nature.visual_rect(active_asset).position,Nature.visual_rect(active_asset).size),false,Color(1,1,1,0.68))
	elif tool == "select" and show_nature:
		for i in design.data.items.size():
			var item: Dictionary = design.data.items[i]
			var at := Design.position(item)
			if item.pinned:
				overlay.draw_circle(at,4/zoom,GOLD)
			if i == selected:
				if drawing:
					at = pointer + grab_offset
				overlay.draw_set_transform(at*zoom + world.position,item.angle,Vector2.ONE*zoom)
				var bounds := Nature.visual_rect(item.id)
				if drawing:
					overlay.draw_texture(Nature.texture(item.id),bounds.position,Color(1,1,1,0.7))
				overlay.draw_rect(bounds,MINT,false,2.0/zoom)
				overlay.draw_set_transform(world.position,0,Vector2.ONE*zoom)
