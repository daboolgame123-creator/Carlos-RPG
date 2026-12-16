extends Node2D
## Presentation only: the surface gate in front of the baked mountain face.
## The detached interior still uses its existing veil; no save state is added.

# In lower grades the screen-space vignette has its same single gradient
# and alpha, but is no longer evaluated by each world light. No subdivision.
static var _unshaded_veil: CanvasItemMaterial
static func set_veil_quality(veil: TextureRect, quality: int) -> void:
	if quality==2:
		veil.material=null
		return
	if _unshaded_veil==null:
		_unshaded_veil=CanvasItemMaterial.new()
		_unshaded_veil.light_mode=CanvasItemMaterial.LIGHT_MODE_UNSHADED
	veil.material=_unshaded_veil

static func create_veil() -> TextureRect:
	# A small cached radial gradient shades the view edges below the HUD. It
	# suggests enclosure without obscuring the player, exit or nearby combat.
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0,0.42,1.0])
	gradient.colors = PackedColorArray([Color("#0b151e00"),Color("#0b151e08"),Color("#0b151eaa")])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128; texture.height = 128
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5,0.5); texture.fill_to = Vector2(1.0,0.5)
	var veil := TextureRect.new()
	veil.texture = texture
	veil.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.visible = false
	return veil

func _draw() -> void:
	# Recessed, stepped stone portal with warm existing lamps on either side.
	draw_colored_polygon(PackedVector2Array([Vector2(1090,289),Vector2(1090,255),
		Vector2(1099,244),Vector2(1141,244),Vector2(1150,255),Vector2(1150,289),
		Vector2(1142,289),Vector2(1142,260),Vector2(1135,253),Vector2(1105,253),
		Vector2(1098,260),Vector2(1098,289)]),Color("#252b30"))
	for x in [1090,1143]:
		draw_rect(Rect2(x,260,7,28),Color("#656f70"))
		for y in [265,275,284]: draw_line(Vector2(x,y),Vector2(x+7,y),Color("#3b474e"))
	draw_polyline(PackedVector2Array([Vector2(1093,259),Vector2(1102,248),
		Vector2(1138,248),Vector2(1147,259)]),Color("#87918a"),3)
	draw_rect(Rect2(1117,245,6,10),Color("#a2a38f"))
	for x in [1090,1150]:
		draw_circle(Vector2(x,287),18,Color("#e8aa5010"))
		draw_circle(Vector2(x,287),9,Color("#e8aa5020"))
	draw_rect(Rect2(1098,276,44,17),Color("#3e3430"))
	for x in range(1100,1142,7): draw_rect(Rect2(x,277,5,15),Color("#795840"))
	draw_rect(Rect2(1098,282,44,3),Color("#a57b53"))
