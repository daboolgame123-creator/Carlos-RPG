@tool
extends VBoxContainer

const WorldDefinition = preload("res://world/world_definition.gd")
const INDEX := "res://assets/p9_village/index.json"
const CATEGORIES := {"all":"كل الأصول","nature":"الطبيعة","houses":"المنازل",
	"services":"المباني الخدمية","fences":"الأسوار والبوابات","lighting":"الإضاءة","props":"الأثاث والملحقات",
	"landmarks":"المعالم"}
var _editor: EditorPlugin
var _status: Label
var _filter: OptionButton
var _search: LineEdit
var _results: ItemList
var _rows: Array
var _world: WorldDefinition
var _legacy_mode := true
var _icons := {}
var _art_atlases := {}

func setup(plugin: EditorPlugin, status: Label, world: WorldDefinition = null, legacy_mode := true) -> void:
	_editor = plugin
	_status = status
	_world = world
	_legacy_mode = legacy_mode
	if _legacy_mode:
		_rows = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	elif _world != null and _world.asset_catalog != null:
		_rows = _world.asset_catalog.entries()
	_filter = OptionButton.new()
	for id in CATEGORIES:
		_filter.add_item(CATEGORIES[id])
		_filter.set_item_metadata(_filter.item_count-1,id)
	add_child(_filter)
	_search = LineEdit.new()
	_search.placeholder_text = "بحث بالاسم أو المعرّف (H03)"
	add_child(_search)
	_results = ItemList.new()
	_results.custom_minimum_size.y = 165
	_results.fixed_icon_size = Vector2i(40,34)
	_results.allow_reselect = true
	add_child(_results)
	var buttons := HBoxContainer.new()
	add_child(buttons)
	var append := Button.new()
	append.text = "أضف إلى Props"
	buttons.add_child(append)
	append.pressed.connect(_add)
	var snap := Button.new()
	snap.text = "حاذِ الوصلات"
	buttons.add_child(snap)
	snap.pressed.connect(_snap)
	if not _legacy_mode:
		var rotate := Button.new()
		rotate.text = "دوّر 15°"
		buttons.add_child(rotate)
		rotate.pressed.connect(_rotate)
	_filter.item_selected.connect(func(_index: int) -> void: _refresh())
	_search.text_changed.connect(func(_value: String) -> void: _refresh())
	_results.item_activated.connect(func(_index: int) -> void: _add())
	plugin.scene_changed.connect(func(_root: Node) -> void: _refresh.call_deferred())
	_refresh()

func _refresh() -> void:
	var category: String = _filter.get_selected_metadata()
	var query := _search.text.strip_edges().to_lower()
	_results.clear()
	for row: Dictionary in _rows:
		if category != "all" and row.category != category:
			continue
		if not query.is_empty() and not (str(row.name)+" "+str(row.id)+" "+CATEGORIES[row.category]).to_lower().contains(query):
			continue
		var icon_key: String = row.png + str(row.get("crop", ""))
		if not _icons.has(icon_key):
			var preview := _load_thumbnail(row) if not row.png.is_empty() else null
			if preview != null:
				var factor := minf(40.0 / preview.get_width(),34.0 / preview.get_height())
				preview.resize(maxi(1,roundi(preview.get_width()*factor)),
					maxi(1,roundi(preview.get_height()*factor)),Image.INTERPOLATE_NEAREST)
				_icons[icon_key] = ImageTexture.create_from_image(preview)
			else:
				_icons[icon_key] = null
		var i := _results.add_item(str(row.name),_icons[icon_key])
		_results.set_item_metadata(i,row)
		var usage := " · خامة" if row.scene.is_empty() else ""
		if not _legacy_mode:
			usage = " · يقبل التدوير الأرضي" if row.get("yaw", false) else " · اتجاه مصيّر ثابت"
		_results.set_item_tooltip(i, str(row.id) + usage)

func _target() -> Node2D:
	var current := EditorInterface.get_edited_scene_root()
	if current == null or not current.has_method("footprints"):
		return null
	if not _legacy_mode and (_world == null or _world.authored_region_for(current.scene_file_path) == null):
		return null
	return current.get_node_or_null("Props") as Node2D

func _add() -> void:
	var selected := _results.get_selected_items()
	if selected.is_empty():
		return
	var record: Dictionary = _results.get_item_metadata(selected[0])
	if record.scene.is_empty():
		EditorInterface.get_file_system_dock().navigate_to_path(record.png)
		_status.text = "هذه خامة تُختار من خصائص العرض."
		return
	var props := _target()
	if props == null:
		_status.text = "افتح مشهد تأليف مسجّلًا يحتوي Props."
		return
	var root := EditorInterface.get_edited_scene_root()
	var packed := load(record.scene) as PackedScene
	if packed == null:
		return
	var prop := packed.instantiate() as Node2D
	if prop == null:
		return
	prop.position = root.authoring_area().get_center() if not _legacy_mode else root.preview_at
	for selected_node in EditorInterface.get_selection().get_selected_nodes():
		if selected_node.get_parent() == props and selected_node is Node2D:
			prop.position = selected_node.position + Vector2(32,0)
			break
	prop.position = prop.position.snapped(Vector2.ONE)
	var undo := _editor.get_undo_redo()
	undo.create_action("إضافة أصل من مكتبة كارلوس",UndoRedo.MERGE_DISABLE,root)
	undo.add_do_method(props,"add_child",prop,true)
	undo.add_do_method(prop,"set_owner",root)
	undo.add_do_reference(prop)
	undo.add_undo_method(props,"remove_child",prop)
	undo.commit_action()
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(prop)
	_status.text = "حُدد الأصل الجديد. حرّكه ثم احفظ المشهد."

static func sockets(prop: Node2D) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var id := prop.scene_file_path.get_file().get_basename()
	var normals: Array[Vector2] = [Vector2.LEFT,Vector2.RIGHT]
	if id.ends_with("_return"):
		normals = [Vector2.UP,Vector2.DOWN]
	elif id.ends_with("_corner"):
		normals = [Vector2.LEFT,Vector2.DOWN]
	elif id.ends_with("_end"):
		normals = [Vector2.ZERO]
	for i in normals.size():
		var marker := prop.get_node_or_null("Socket%d" % i) as Marker2D
		if marker:
			result.append({"position":marker.global_position,
				"normal":prop.global_transform.basis_xform(normals[i]).normalized()})
	return result

static func snap_delta(prop: Node2D, siblings: Array[Node]) -> Variant:
	var best: Variant = null
	var best_distance := 72.0
	for source in sockets(prop):
		for sibling in siblings:
			if sibling == prop or sibling is not Node2D:
				continue
			for target in sockets(sibling):
				if not source.normal.is_zero_approx() and not target.normal.is_zero_approx() 						and source.normal.dot(target.normal) > -0.95:
					continue
				var delta: Vector2 = target.position-source.position
				if delta.length() < best_distance:
					best_distance = delta.length()
					best = delta
	return best

func _snap() -> void:
	var selected := EditorInterface.get_selection().get_selected_nodes()
	var props := _target()
	if selected.size() != 1 or props == null or selected[0].get_parent() != props or selected[0] is not Node2D:
		_status.text = "حدد قطعة سور أو بوابة واحدة قرب الوصلة المطلوبة."
		return
	var prop := selected[0] as Node2D
	var delta: Variant = snap_delta(prop,props.get_children())
	if delta == null:
		_status.text = "لا توجد وصلة مقابلة قريبة. اختر اتجاه القطعة أولًا."
		return
	var undo := _editor.get_undo_redo()
	undo.create_action("محاذاة وصلات السور",UndoRedo.MERGE_DISABLE,props.owner)
	undo.add_do_property(prop,"position",props.to_local(prop.global_position + delta))
	undo.add_undo_property(prop,"position",prop.position)
	undo.commit_action()
	_status.text = "اصطفت الوصلتان مع بقاء الاتجاه والمقياس."


func _rotate() -> void:
	var selected := EditorInterface.get_selection().get_selected_nodes()
	var props := _target()
	if props == null or selected.size() != 1 or selected[0].get_parent() != props:
		_status.text = "حدد أصلًا واحدًا من Props لتدويره."
		return
	var prop := selected[0] as Node2D
	if prop == null or not prop.has_method("supports_ground_yaw") or not prop.supports_ground_yaw():
		_status.text = "لهذا الأصل اتجاه مصيّر ثابت."
		return
	var undo := _editor.get_undo_redo()
	undo.create_action("تدوير الأصل على الأرض", UndoRedo.MERGE_DISABLE, props.owner)
	undo.add_do_property(prop, "rotation", wrapf(prop.rotation + deg_to_rad(15.0), -PI, PI))
	undo.add_undo_property(prop, "rotation", prop.rotation)
	undo.commit_action()
	_status.text = "دُوّر الأصل. افحص بصمته ثم احفظ المشهد."


func _load_thumbnail(row: Dictionary) -> Image:
	var image := _art_atlases.get(row.png) as Image
	if image == null:
		image = Image.new()
		if image.load_png_from_buffer(FileAccess.get_file_as_bytes(row.png)) != OK:
			return null
		if row.has("crop"):
			_art_atlases[row.png] = image
	return image.get_region(row.crop) if row.has("crop") else image
