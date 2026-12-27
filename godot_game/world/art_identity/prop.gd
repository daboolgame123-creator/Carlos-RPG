@tool
extends Node2D

const Terrain = preload("res://world/art_identity/terrain.gd")
const PIXEL_SCALE := 880.0 / 1536.0
static var editor_terrain: Terrain

@export var source_id := ""
@export var image_rect := Rect2()
@export var atlas_rect := Rect2()
@export var shadow_offsets := PackedVector2Array()
@export var surface_scatter := false
@export var porch_offset := Vector2.INF
@export var porch_layers := PackedVector2Array()

var terrain: Terrain
var _body: Sprite2D
var _shadow: Sprite2D
var _porch: Sprite2D
var _profile := -1


func _ready() -> void:
	if terrain == null:
		if editor_terrain == null:
			editor_terrain = Terrain.new()
		terrain = editor_terrain
	_body = Sprite2D.new()
	_body.centered = false
	_body.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_body.scale = Vector2.ONE * PIXEL_SCALE
	_body.z_index = -1 if surface_scatter else 0
	add_child(_body)
	_shadow = Sprite2D.new()
	_shadow.centered = false
	_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_shadow.scale = Vector2.ONE * PIXEL_SCALE * 2.0
	_shadow.z_index = -2
	add_child(_shadow)
	if not porch_layers.is_empty():
		_porch = Sprite2D.new()
		_porch.centered = false
		_porch.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_porch.scale = Vector2.ONE * PIXEL_SCALE
		_porch.z_index = -3
		var ink := CanvasItemMaterial.new()
		ink.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_porch.material = ink
		add_child(_porch)
	set_notify_local_transform(true)
	set_profile(0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED and is_instance_valid(_body):
		_update_registration()


func set_profile(index: int) -> void:
	if index == _profile or not is_instance_valid(_body):
		return
	_profile = index
	var profile: String = Terrain.PROFILES[index]
	var root := Terrain.ROOT + "rendered/"
	if atlas_rect.has_area():
		var page := source_id.get_slice(":", 0)
		_body.texture = load(root + ("props_%s_%s.png" % [page, profile]))
		_body.region_enabled = true
		_body.region_filter_clip_enabled = true
		_body.region_rect = atlas_rect
	else:
		_body.texture = load(root + ("%s_%s.png" % [source_id, profile]))
	if not shadow_offsets.is_empty():
		var name := source_id.get_slice(":", source_id.get_slice_count(":") - 1)
		_shadow.texture = load(root + ("%s_shadow_%s.png" % [name, profile]))
	if _porch != null:
		_porch.visible = index > 0
		if index > 0:
			_porch.texture = load(root + ("%s_porch_%s.png" % [source_id, profile]))
	_update_registration()


func _update_registration() -> void:
	var world := Terrain.BOUNDS.position + position
	var correction := (terrain.project(world) - world).rotated(-rotation)
	_body.position = correction + image_rect.position * PIXEL_SCALE
	if not shadow_offsets.is_empty():
		_shadow.position = correction + shadow_offsets[_profile] * PIXEL_SCALE
	if _porch != null and _profile > 0:
		_porch.position = correction + porch_layers[_profile - 1] * PIXEL_SCALE


func _get_configuration_warnings() -> PackedStringArray:
	if not is_zero_approx(rotation):
		return PackedStringArray(["اتجاه هذا الأصل مثبّت بتصيير Blender. غيّر موضعه من دون تدوير الجذر."])
	return PackedStringArray()
