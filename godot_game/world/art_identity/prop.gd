@tool
extends Node2D

const PixelEnvironment = preload("res://world/oak_spring/pixel_environment.gd")
const DepthCover = preload("res://presentation/depth_cover.gd")
const Terrain = preload("res://world/art_identity/terrain.gd")
const AssetCatalog = preload("res://world_authoring/world_asset_catalog.gd")

@export var source_id := ""
@export var image_rect := Rect2()
@export var atlas_rect := Rect2()
@export var shadow_offsets := PackedVector2Array()
@export var surface_scatter := false
@export var porch_offset := Vector2.INF
@export var porch_layers := PackedVector2Array()

var terrain: Terrain
var _catalog: AssetCatalog
var _body: Sprite2D
var _shadow: Sprite2D
var _porch: Sprite2D
var _profile := -1
var _pixel_source: Texture2D
var _depth_cover: DepthCover


func _ready() -> void:
	_body = Sprite2D.new()
	_body.centered = false
	_body.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_body.z_index = -1 if surface_scatter else 0
	add_child(_body)
	_shadow = Sprite2D.new()
	_shadow.centered = false
	_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_shadow.z_index = -2
	add_child(_shadow)
	if not porch_layers.is_empty():
		_porch = Sprite2D.new()
		_porch.centered = false
		_porch.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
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


func configure_projection(projection: Terrain, catalog: AssetCatalog) -> void:
	if terrain == projection and _catalog == catalog:
		return
	terrain = projection
	_catalog = catalog
	var index := maxi(0, _profile)
	_profile = -1
	set_profile(index)
	if Engine.is_editor_hint(): update_configuration_warnings()


func supports_ground_yaw() -> bool:
	return _catalog != null and _catalog.allows_yaw(source_id)


func authoring_issue() -> String:
	if not is_zero_approx(wrapf(rotation, -PI, PI)) and not supports_ground_yaw():
		return "لهذا الأصل اتجاه مصيّر واحد. أعد دوران الأصل إلى صفر."
	return ""


func set_profile(index: int) -> void:
	if _catalog == null or terrain == null or index == _profile or not is_instance_valid(_body):
		return
	_profile = index
	var use_pixels := terrain.uses_pixel_art()
	if use_pixels:
		_pixel_source = PixelEnvironment.texture_for(source_id)
	var filter := CanvasItem.TEXTURE_FILTER_NEAREST if use_pixels else CanvasItem.TEXTURE_FILTER_LINEAR
	_body.texture_filter = filter
	_shadow.texture_filter = filter
	if _pixel_source != null:
		_body.texture = _pixel_source
		_body.region_enabled = false
		_body.self_modulate = PixelEnvironment.LIGHT[index]
		if _porch != null:
			_porch.hide()
		_shadow.hide()
		_update_registration()
		return
	_body.self_modulate = Color.WHITE
	_shadow.show()
	var profile: String = Terrain.PROFILES[index]
	var root := _catalog.textures_directory.trim_suffix("/") + "/"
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


func refresh_projection() -> void:
	_update_registration()


func _update_registration() -> void:
	if terrain == null or _profile < 0:
		return
	var world := terrain.bounds.position + position
	var correction := terrain.project(world) - world
	# Ground yaw is measured before projection. Counter the Node2D's
	# unprojected rotation, then project the layer transform at the foot.
	var anchor := Transform2D(-rotation, Vector2.ZERO) * Transform2D(0.0, correction)
	if supports_ground_yaw() and not is_zero_approx(rotation):
		var plane := Transform2D(Vector2.RIGHT, Vector2(0.0, terrain.view_depth()), Vector2.ZERO)
		anchor *= plane * Transform2D(rotation, Vector2.ZERO) * plane.affine_inverse()
	var pixel_scale := _catalog.pixel_scale
	if _pixel_source != null:
		var size := _pixel_source.get_size()
		var base_width := image_rect.size.x * pixel_scale
		var fit := base_width / size.x
		var offset := Vector2(-base_width * 0.5, image_rect.end.y * pixel_scale - size.y * fit)
		_body.transform = anchor * Transform2D(Vector2(fit, 0), Vector2(0, fit), offset)
		return
	_body.transform = anchor * _layer_transform(image_rect.position, pixel_scale)
	if not shadow_offsets.is_empty():
		_shadow.transform = anchor * _layer_transform(shadow_offsets[_profile], pixel_scale * 2.0)
	if _porch != null and _profile > 0:
		_porch.transform = anchor * _layer_transform(porch_layers[_profile - 1], pixel_scale)


func has_projected_cover() -> bool:
	# Grass and low rock scatter remain on the ground layer.
	return not surface_scatter and image_rect.position.y < -60.0


func update_projected_cover(subjects: Array[Dictionary], delta: float) -> void:
	if _depth_cover == null:
		if subjects.is_empty():
			return
		var area := _body.get_rect()
		if _pixel_source != null:
			area.size.y *= 0.72
		else:
			area.size.y = minf(area.size.y, -image_rect.position.y - 24.0)
		if not area.has_area():
			return
		_depth_cover = DepthCover.new()
		add_child(_depth_cover)
		_depth_cover.configure_sprite(_body, area, source_id.contains("Oak_"), true)
	_depth_cover.advance_subjects(subjects, delta)


func _layer_transform(offset: Vector2, size: float) -> Transform2D:
	return Transform2D(Vector2(size, 0), Vector2(0, size), offset * _catalog.pixel_scale)


func _get_configuration_warnings() -> PackedStringArray:
	var issue := authoring_issue()
	return PackedStringArray() if issue.is_empty() else PackedStringArray([issue])
