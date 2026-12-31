extends VBoxContainer
const Atmos = preload("sky.gd")
const Surface = preload("../surface.gd")
const LABELS := {"rays":"الشدة","spread":"الانتشار","blur":"النعومة","spark":"اللمعان",
	"snow_cap":"التراكم","pack":"الكثافة","build":"تراكم ث","melt":"ذوبان ث","dry":"جفاف ث","sheen":"البلل","energy":"الشدة","contrast":"التباين","saturation":"التشبّع","warmth":"الحرارة",
	"angle":"الزاوية","length":"الطول","shade":"القوة","softness":"النعومة",
	"density":"الكثافة","speed":"السرعة","direction":"الاتجاه","wind":"الرياح","fade":"انتقال ث"}
var ui
var scope := OptionButton.new()
var presets := OptionButton.new()
var quality := OptionButton.new()
var tab := OptionButton.new()
var weather := OptionButton.new()
var follow := CheckBox.new()
var title := LineEdit.new()
var sections := []
var local := false
var region := ""
var profile := {}
var pending := false
var syncing := false
var lamp := -1
var lamps := []
var lamp_color := ColorPickerButton.new()
var controls := {}
var time_text: Label
var lamp_bar: HBoxContainer
var play_button: Button
var inherit_button: Button

func _picker(parent: Control, node: OptionButton, options: Array, action: Callable) -> void:
	for label in options:
		node.add_item(label)
	parent.add_child(node)
	node.size_flags_horizontal = SIZE_EXPAND_FILL
	node.item_selected.connect(action)

func _slider(parent: Control, key: String) -> void:
	var limits: Array = Atmos.LIMITS[key]
	ui._slider(parent,"sky_"+key,LABELS[key],limits[0],limits[1],Atmos.DEFAULT[key])
	var control = ui.controls["sky_"+key]
	controls[key] = control
	control.value_changed.connect(func(v): change(key,v))

func setup(editor) -> void:
	ui = editor
	_picker(self,scope,["العالم","الإقليم الحالي"],_scope)
	_picker(self,presets,[],choose)
	presets.fit_to_longest_item = false
	presets.clip_text = true
	var row: HBoxContainer = ui._line(self)
	ui._text(row,"المعاينة")
	var hour := HSlider.new()
	hour.max_value = 1439
	hour.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(hour)
	controls.minute = hour
	hour.value_changed.connect(func(v): change("minute",v))
	time_text = ui._text(row,"12:00",ui.MINT)
	_picker(self,tab,["الطقس والرياح","الضوء والألوان","الظلال","مصادر محلية","القوالب واللعب","أشعة الشمس والماء","الثلج والبلل","درجة الجودة"],_page)
	for i in tab.item_count:
		var section := VBoxContainer.new()
		add_child(section)
		sections.append(section)
	_picker(sections[0],weather,["صافٍ","غائم","مطر","ثلج","ضباب","تلقائي حسب الساعة"],func(i): change("weather",i))
	for key in ["density","speed","direction","wind","fade"]:
		_slider(sections[0],key)
	var colors: HBoxContainer = ui._line(sections[1])
	for key in ["light","ambient"]:
		ui._text(colors,"ضوء" if key=="light" else "محيط")
		var button := ColorPickerButton.new()
		colors.add_child(button)
		button.custom_minimum_size = Vector2(42,34)
		button.edit_alpha = false
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		controls[key] = button
		button.color_changed.connect(func(c): change(key,c.to_html(false)))
	for key in ["energy","contrast","saturation","warmth"]:
		_slider(sections[1],key)
	sections[2].add_child(follow)
	follow.text = "تتبّع الشمس"
	follow.toggled.connect(func(v): change("follow",v))
	for key in ["angle","length","shade","softness"]:
		_slider(sections[2],key)
	lamp_color.color = Color("#ffb963")
	lamp_color.edit_alpha = false
	var tint: HBoxContainer = ui._line(sections[3])
	ui._text(tint,"لون الضوء")
	lamp_color.custom_minimum_size = Vector2(42,34)
	lamp_color.size_flags_horizontal = SIZE_EXPAND_FILL
	tint.add_child(lamp_color)
	ui._slider(sections[3],"lamp_radius","النطاق",24,600,148)
	ui._slider(sections[3],"lamp_power","الشدة",0,200,116)
	for key in ["lamp_radius","lamp_power"]:
		ui.controls[key].value_changed.connect(_preview_lamp)
	lamp_color.color_changed.connect(_preview_lamp)
	lamp_bar = ui._line(sections[3])
	ui._button(lamp_bar,"حذف الضوء",delete_lamp)
	title.placeholder_text = "اسم قالب الأجواء"
	sections[4].add_child(title)
	ui._button(sections[4],"حفظ قالب جديد",store_preset)
	play_button = ui._button(sections[4],"",set_start)
	inherit_button = ui._button(sections[4],"استعادة أجواء العالم للإقليم",inherit_world)
	var row_color: HBoxContainer = ui._line(sections[5])
	ui._text(row_color,"لون الأشعة")
	var beam := ColorPickerButton.new()
	beam.custom_minimum_size = Vector2(84,34)
	beam.edit_alpha = false
	row_color.add_child(beam)
	controls.beam = beam
	beam.color_changed.connect(func(c): change("beam",c.to_html(false)))
	for key in ["rays","spread","blur","spark"]:
		_slider(sections[5],key)
	for key in ["snow_cap","pack","build","melt","sheen","dry"]:
		_slider(sections[6],key)
	_picker(sections[7],quality,["أساسية · إيقاف المؤثرات الثقيلة","متوازنة","عالية"],func(i): change("quality",i))
	var actions: HBoxContainer = ui._line(self)
	ui._button(actions,"تطبيق",commit)
	ui._button(actions,"إلغاء المعاينة",reload_data)
	_page(0)

func _page(i: int) -> void:
	tab.select(i)
	for j in sections.size():
		sections[j].visible = i==j
	if ui.tool=="sky":
		ui.hint.text = [
			"اضبط الساعة أو اختر قالبًا. طبّق لحفظ التعديل في المسودة.",
			"لون الشمس والضوء المحيط يؤثران في الأرض والماء.",
			"أوقف التتبّع لتحديد الزاوية يدويًا.",
			"انقر لإضافة ضوء أو تحديده. اسحب المركز لنقله ثم طبّق.",
			"وقت المعاينة مستقل. زر بدء اللعب يغيّر ساعة البداية للعالم.",
			"اختر وقتًا مشمسًا. اللمعان يضبط انعكاس الشمس على الماء.",
			"اختر الثلج أو المطر ثم غيّر الطقس لمشاهدة الذوبان والجفاف. الأزمنة بالثواني.",
			"تعطّل الأساسية الأشعة والانعكاسات وآثار الأسطح مع إبقاء الطقس والظلال."
		][i]
	ui.overlay.queue_redraw()

func _scope(i: int) -> void:
	commit()
	local = i==1
	scope.select(i)
	reload_data()

func _data() -> Dictionary:
	return ui.design.data.get("sky",{})

func _key() -> String:
	return region if local and region!="" else "world"

func reload_data() -> void:
	var previous := region
	pending = false
	syncing = true
	region = ui.plan.region_at(ui.pan)
	var data := _data()
	var regions: Dictionary = data.get("regions",{})
	scope.set_item_text(1,"إقليم · "+Surface.REGION_NAMES.get(region,"خارج الأقاليم"))
	scope.set_item_disabled(1,region=="")
	if previous!=region and regions.has(region): local = true
	if region=="": local = false
	scope.select(1 if local else 0)
	inherit_button.visible = _key()!="world" and regions.has(region)
	play_button.text = "بدء اللعب بوقت المعاينة  ·  حاليًا "+_time(data.get("start",720))
	lamps = data.get("lamps",[]).duplicate(true)
	lamp = -1
	lamp_bar.hide()
	presets.clear()
	presets.add_item("اختر قالب الأجواء")
	for label in Atmos.NAMES: presets.add_item(label)
	for label in data.get("presets",{}): presets.add_item(label)
	profile = Atmos.resolve(data,_key() if ui.tool=="sky" else region).duplicate()
	syncing = false
	_sync()
	if ui.tool!="sky" and not Atmos.configured(data,region):
		ui.sky.disable(previous!=region)
	else:
		ui.sky.set_profile(profile,lamps,false,previous!=region)
	_page(tab.selected)
	ui.dirty.text = "●  مسودة" if ui.design.changed() else "محفوظ"

func _time(value: int) -> String:
	return "%02d:%02d"%[floori(value/60.),value%60]

func _sync() -> void:
	syncing = true
	for key in controls:
		if controls[key] is ColorPickerButton:
			controls[key].color = Color.from_string(profile[key],Color.WHITE)
		else:
			controls[key].value = profile[key]
	follow.button_pressed = profile.follow
	controls.angle.editable = not profile.follow
	weather.select(profile.weather)
	quality.select(profile.quality)
	time_text.text = _time(profile.minute)
	syncing = false

func choose(i: int) -> void:
	if i<=0: return
	presets.select(i)
	profile = Atmos.sample(i-1) if i<=Atmos.NAMES.size() else Atmos.DEFAULT.merged(_data().presets[presets.get_item_text(i)],true)
	_sync()
	_preview()

func change(key: String, value: Variant) -> void:
	if syncing: return
	profile[key] = value
	presets.select(0)
	controls.angle.editable = not profile.follow
	time_text.text = _time(profile.minute)
	_preview()

func _preview() -> void:
	pending = true
	ui.sky.set_profile(profile,lamps)
	ui.dirty.text = "●  معاينة"
	ui.overlay.queue_redraw()

func _write(data: Dictionary, message: String) -> void:
	var next: Dictionary = ui.design.data.duplicate()
	next.sky = data
	pending = false
	ui._commit(next,message)

func commit() -> void:
	if not pending: return
	var data := _data().duplicate(true)
	if not data.has("regions"): data.regions = {}
	data.regions[_key()] = profile.duplicate()
	data.lamps = lamps.duplicate(true)
	_write(data,"طُبّقت الأجواء")

func inherit_world() -> void:
	commit()
	var data := _data().duplicate(true)
	data.regions.erase(region)
	_write(data,"استُعيدت أجواء العالم")

func set_start() -> void:
	var minute: int = profile.minute
	commit()
	var data := _data().duplicate(true)
	data.start = minute
	_write(data,"حُدّدت ساعة بدء اللعب")

func store_preset() -> void:
	var label := title.text.strip_edges()
	if label.length()>30 or label.is_empty() or label in Atmos.NAMES or _data().get("presets",{}).has(label):
		ui._message("أدخل اسمًا جديدًا للقالب",true)
		return
	var saved := profile.duplicate()
	commit()
	var data := _data().duplicate(true)
	if not data.has("presets"): data.presets = {}
	data.presets[label] = saved
	title.clear()
	_write(data,"حُفظ القالب في المسودة")

func _preview_lamp(_value: Variant) -> void:
	if syncing or lamp<0: return
	lamps[lamp].color = lamp_color.color.to_html(false)
	lamps[lamp].radius = ui.controls.lamp_radius.value
	lamps[lamp].power = ui.controls.lamp_power.value
	_preview()

func press() -> void:
	if tab.selected!=3: return
	lamp = -1
	for i in lamps.size():
		var item: Dictionary = lamps[i]
		if ui.pointer.distance_to(Vector2(item.x,item.y))*ui.zoom<13.:
			lamp = i
			break
	if lamp<0:
		lamp = lamps.size()
		lamps.append({"x":ui.pointer.x,"y":ui.pointer.y})
		_preview_lamp(0)
	else:
		syncing = true
		lamp_color.color = Color.from_string(lamps[lamp].color,Color.WHITE)
		ui.controls.lamp_radius.value = lamps[lamp].radius
		ui.controls.lamp_power.value = lamps[lamp].power
		syncing = false
	lamp_bar.show()
	ui.drawing = true

func move() -> void:
	if lamp>=0:
		lamps[lamp].x = ui.pointer.x
		lamps[lamp].y = ui.pointer.y
		_preview()

func delete_lamp() -> void:
	if lamp<0 or tab.selected!=3: return
	lamps.remove_at(lamp)
	lamp = -1
	lamp_bar.hide()
	_preview()

func handles() -> void:
	if tab.selected!=3: return
	for i in lamps.size():
		var item: Dictionary = lamps[i]
		var pos := Vector2(item.x,item.y)
		ui.overlay.draw_circle(pos,5./ui.zoom,ui.GOLD)
		if i==lamp:
			ui.overlay.draw_arc(pos,item.radius,0.,TAU,64,ui.GOLD,1./ui.zoom)
