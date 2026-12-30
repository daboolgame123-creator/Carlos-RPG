extends VBoxContainer
const Water = preload("water.gd")
const Design = preload("design.gd")
const Plan = preload("../surface_plan.gd")
const Nature = preload("nature.gd")
const BLUE := Color("#9be9ed")
const NAMES := {"width":"العرض","depth":"العمق","opacity":"العتامة","speed":"التدفق",
	"curve":"النعومة","bank":"الضفة","fall_width":"الشلال ٪","foam":"الرغوة","spray":"الرذاذ"}
var ui
var mode := OptionButton.new()
var color := ColorPickerButton.new()
var bank := OptionButton.new()
var edit_row: HBoxContainer
var index := -1
var lake := false
var dragged := false

func setup(editor) -> void:
	ui = editor
	var row: HBoxContainer = ui._line(self)
	for title in ["رسم نهر أو جدول","رسم بحيرة أو بركة","تحرير المياه"]:
		mode.add_item(title)
	row.add_child(mode)
	mode.size_flags_horizontal = SIZE_EXPAND_FILL
	mode.item_selected.connect(choose)
	color.color = Color.from_string(Water.DEFAULTS.tint,Color.TEAL)
	color.edit_alpha = false
	color.custom_minimum_size.x = 55
	color.tooltip_text = "لون المياه"
	row.add_child(color)
	edit_row = ui._line(self)
	ui._button(edit_row,"تطبيق الخصائص",apply_style)
	ui._button(edit_row,"حذف المسطح",remove)
	for key in NAMES:
		var limits: Array = Water.LIMITS[key]
		ui._slider(self,"water_"+key,NAMES[key],limits[0],limits[1],Water.DEFAULTS[key])
		if key=="bank":
			for title in ["ضفة رطبة","ضفة ترابية","ضفة عشبية"]:
				bank.add_item(title)
			add_child(bank)
	choose(0)

func choose(value: int) -> void:
	ui._cancel()
	mode.select(value)
	index = -1
	lake = value==1
	refresh()

func refresh() -> void:
	var editing := mode.selected==2
	edit_row.visible = editing and index>=0
	for key in ["width","fall_width","foam","spray"]:
		ui.controls["water_"+key].get_parent().visible = not lake
	if ui.tool=="water":
		ui.hint.text = [
			"اسحب من المنبع إلى المصب. يتكوّن الشلال عند الجرف، وعرضه نسبة من المجرى.",
			"اسحب حدود البحيرة أو انقر الرؤوس ثم اضغط Enter أو انقر أول نقطة.",
			"انقر الماء لتحديده. اسحب المقابض أو غيّر القيم ثم طبّق. Delete يحذف التحديد."
		][mode.selected]
	ui.overlay.queue_redraw()

func select_body(i: int) -> void:
	index = i
	if i>=0:
		var record: Dictionary = ui.design.data.waters[i]
		lake = record.lake
		for key in NAMES:
			ui.controls["water_"+key].value = record[key]
		bank.select(Water.BANKS.find(record.material))
		color.color = Color.from_string(record.tint,Color.TEAL)
		var count: int = ui.water.bodies[i].falls.size()
		ui._message("تم اختيار بحيرة" if lake else "مجرى محدد  ·  عدد الشلالات %d"%count)
	refresh()

func press() -> void:
	var at: Vector2 = ui.pointer
	dragged = false
	if mode.selected==2:
		if index>=0:
			var points := Plan.points(ui.design.data.waters[index].points)
			for i in points.size():
				if points[i].distance_to(at)*ui.zoom<=11.:
					ui.polygon_points = points
					ui.handle = i
					ui.drawing = true
					return
		select_body(ui.water.hit(at,8./ui.zoom))
		return
	if lake and ui.polygon_points.size()>=3 and at.distance_to(ui.polygon_points[0])*ui.zoom<12.:
		finish()
		return
	if not lake:
		ui.polygon_points.clear()
	if not ui.polygon_points.has(at):
		ui.polygon_points.append(at)
	ui.drawing = true

func motion() -> void:
	if ui.handle>=0:
		ui.polygon_points[ui.handle] = ui.pointer
		dragged = true
	elif ui.polygon_points[-1].distance_to(ui.pointer)>=maxf(22.,18./ui.zoom):
		ui.polygon_points.append(ui.pointer)
		dragged = true

func release() -> void:
	if mode.selected==2:
		if dragged:
			ui.polygon_points[ui.handle] = ui.pointer
			finish()
		else:
			ui._cancel()
		return
	if lake and not dragged:
		return
	if not lake and ui.polygon_points[-1]!=ui.pointer:
		ui.polygon_points.append(ui.pointer)
	finish()

func apply_style() -> void:
	if index>=0:
		ui.polygon_points = Plan.points(ui.design.data.waters[index].points)
		finish()

func finish() -> void:
	var points: PackedVector2Array = ui.polygon_points
	if points.size()<(3 if lake else 2):
		ui._message("حدّد ثلاث نقاط على الأقل" if lake else "اسحب لرسم المجرى",true)
		ui._cancel()
		return
	var rec := {"lake":lake,"tint":color.color.to_html(false),"material":Water.BANKS[bank.selected],"points":[]}
	for key in NAMES:
		rec[key] = ui.controls["water_"+key].value
	for at in points:
		rec.points.append([at.x,at.y])
	var records: Array = ui.design.data.get("waters",[]).duplicate()
	if index>=0:
		records[index] = rec
	else:
		records.append(rec)
	_commit(records,false)

func remove() -> void:
	if index<0:
		return
	var records: Array = ui.design.data.waters.duplicate()
	records.remove_at(index)
	_commit(records,true)

func _commit(records: Array, removing: bool) -> void:
	ui._cancel()
	var candidate := Water.new()
	candidate.build(records,ui.relief,ui.plan)
	if candidate.error:
		ui._message(candidate.error,true)
		return
	var next: Dictionary = ui.design.data.duplicate()
	next.waters = records
	next.items = next.items.duplicate()
	if not removing:
		var previous = ui.plan.water
		ui.plan.water = candidate
		var conflict := Nature.clear_surface(ui.plan,next.items,Design.paths(next),true)
		ui.plan.water = previous
		if conflict.is_finite():
			ui._message("عنصر مثبّت أو محصور قرب %d، %d · انقله أولًا"%[conflict.x,conflict.y],true)
			return
	if removing:
		index = -1
		lake = false
	ui.water = candidate
	ui.selected = -1
	ui._commit(next,"حُذف المسطح" if removing else "حُدّثت المياه")
	refresh()

func draw_handles() -> void:
	var trace: PackedVector2Array = ui.polygon_points.duplicate()
	if trace.is_empty() and index>=0:
		trace = Plan.points(ui.design.data.waters[index].points)
	if mode.selected==1 and not trace.is_empty() and not ui.drawing:
		trace.append(ui.pointer)
	if trace.size()>=2:
		var curve := Water.Terrain.rounded_trace(trace,lake,ui.controls.water_curve.value*1.35)
		if not lake:
			ui.overlay.draw_polyline(curve,Color(BLUE,.32),ui.controls.water_width.value)
		ui._outline(curve,BLUE,lake)
		if not lake:
			var uphill: bool = ui.relief.height_at(curve[0]) < ui.relief.height_at(curve[-1])
			var tip := curve[0] if uphill else curve[-1]
			var previous := curve[1] if uphill else curve[-2]
			var back: Vector2 = tip.direction_to(previous)*17./ui.zoom
			for angle in [-.55,.55]:
				ui.overlay.draw_line(tip,tip+back.rotated(angle),BLUE,3./ui.zoom)
	for p in trace:
		ui.overlay.draw_circle(p,4.5/ui.zoom,ui.GOLD)
