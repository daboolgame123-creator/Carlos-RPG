@tool
extends EditorPlugin

const Browser = preload("asset_browser.gd")

const Plan = preload("res://world_blockout/surface_plan.gd")
const Catalog = preload("res://world_blockout/authoring/catalog.gd")
const REGIONS := {
	"central": "السهول الوسطى", "west": "الغرب الساحلي", "east": "الشرق الجبلي",
	"south": "الجنوب", "north": "الشمال"
}
const MENU := "تأليف كارلوس · افتح عين السنديان"

var _dock: EditorDock
var _regions: OptionButton
var _parts: OptionButton
var _status: Label
var _tiles := {}

func _enter_tree() -> void:
	_dock = EditorDock.new()
	_dock.name = "CarlosWorldAuthoring"
	_dock.title = "تأليف كارلوس"
	_dock.layout_key = "CarlosSurfaceAuthoring"
	_dock.default_slot = EditorDock.DOCK_SLOT_RIGHT_UL
	var controls := VBoxContainer.new()
	controls.custom_minimum_size.x = 216
	_dock.add_child(controls)
	_button(controls, "عينة عين السنديان", func() -> void: EditorInterface.open_scene_from_path("res://world_blockout/village_review/oak_sample.tscn"))
	_button(controls, "فتح عين السنديان", func() -> void: EditorInterface.open_scene_from_path(Catalog.OAK))
	_regions = OptionButton.new()
	_parts = OptionButton.new()
	_parts.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	controls.add_child(_regions)
	controls.add_child(_parts)
	for id in REGIONS:
		_regions.add_item(REGIONS[id])
		_regions.set_item_metadata(_regions.item_count - 1, id)
	_populate_tiles()
	_regions.item_selected.connect(_list_parts)
	_list_parts(0)
	_button(controls, "فتح الجزء للتأليف", _open_part)
	_button(controls, "فتح تضاريس السطح", func() -> void: EditorInterface.open_scene_from_path(Catalog.TERRAIN))
	_button(controls, "تحقق من التضاريس المفتوحة", _check_terrain)
	_button(controls, "مكتبة الأصول", func() -> void: EditorInterface.get_file_system_dock().navigate_to_path(Catalog.LIBRARY))
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.text = "احفظ المشهد بـ Ctrl+S وشغّله بـ F6 لمعاينة المنطقة."
	controls.add_child(_status)
	var browser := Browser.new()
	controls.add_child(browser)
	browser.setup(self,_status)
	add_dock(_dock)
	add_tool_menu_item(MENU, func() -> void: EditorInterface.open_scene_from_path(Catalog.OAK))

func _exit_tree() -> void:
	remove_tool_menu_item(MENU)
	if is_instance_valid(_dock):
		remove_dock(_dock)
		_dock.queue_free()

func _button(parent: VBoxContainer, text: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = text
	parent.add_child(button)
	button.pressed.connect(callback)

func _populate_tiles() -> void:
	var plan := Plan.new(null, false)
	for id in REGIONS:
		_tiles[id] = []
	var count := Vector2i((plan.bounds.size / Plan.CHUNK).ceil())
	for y in count.y:
		for x in count.x:
			var tile := Vector2i(x, y)
			var rect := plan.tile_bounds(tile)
			var represented := {}
			for offset in [Vector2(0.5, 0.5), Vector2(0.15, 0.15), Vector2(0.85, 0.15),
					Vector2(0.15, 0.85), Vector2(0.85, 0.85)]:
				var at: Vector2 = rect.position + rect.size * offset
				var id := plan.region_at(at)
				if _tiles.has(id) and not represented.has(id) and plan.is_clear(at, []):
					_tiles[id].append({"tile": tile, "bounds": rect})
					represented[id] = true

func _list_parts(index: int) -> void:
	_parts.clear()
	var id: String = _regions.get_item_metadata(index)
	for entry in _tiles[id]:
		var tile: Vector2i = entry.tile
		_parts.add_item("X %02d   Y %02d" % [tile.x, tile.y])
		_parts.set_item_metadata(_parts.item_count - 1, entry)
	if _parts.item_count > 0:
		_parts.select(0)

func _open_part() -> void:
	if _parts.selected < 0:
		return
	var entry: Dictionary = _parts.get_item_metadata(_parts.selected)
	var path := Catalog.path_for(entry.tile)
	if not FileAccess.file_exists(path):
		var err := Catalog.create_tile(path, entry.bounds)
		if err != OK:
			_status.text = "تعذّر إنشاء مشهد الجزء (%d)." % err
			return
		EditorInterface.get_resource_filesystem().update_file(path)
	EditorInterface.open_scene_from_path(path)
	_status.text = "أضف الأصول تحت Props واحفظ المشهد."

func _check_terrain() -> void:
	var current := EditorInterface.get_edited_scene_root()
	if not current or current.scene_file_path != Catalog.TERRAIN:
		_status.text = "افتح مشهد تضاريس السطح أولًا."
		return
	var scene := PackedScene.new()
	if scene.pack(current) != OK:
		_status.text = "تعذّر قراءة التضاريس المفتوحة."
		return
	var plan := Plan.new(scene, false)
	_status.text = "التضاريس صالحة. احفظ المشهد." if plan.edit_issue.is_empty() else "تعديل يحتاج مراجعة · " + plan.edit_issue
