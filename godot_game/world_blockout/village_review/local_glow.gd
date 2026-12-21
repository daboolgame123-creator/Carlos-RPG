extends Sprite2D
## Local glow for inexpensive village preview tiers. Uses the fixture's own texture,
## tint and energy without applying Godot's light shader to intersecting terrain.

static var _additive: CanvasItemMaterial
var _source: PointLight2D

func configure(source: PointLight2D) -> void:
	_source = source
	texture = source.texture
	transform = source.transform
	position += source.offset
	scale *= source.texture_scale
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	z_index = 1
	if _additive == null:
		_additive = CanvasItemMaterial.new()
		_additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_additive.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = _additive
	hide()

func present(use_sprite: bool) -> void:
	_source.visible = not use_sprite
	visible = use_sprite and _source.enabled
	if visible:
		modulate = Color(_source.color, clampf(_source.energy, 0.0, 1.0))
